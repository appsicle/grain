// PhotoKit access. Batch edits and the video player live in organizer.m.
#include <fcntl.h>
#include <sys/mman.h>
#include <sys/stat.h>
enum { FThumb = 1, FShot = 2, FFav = 4, FGps = 8, FTags = 16, FVideo = 32, FFile = 128, FGoogle = 256 };
#include "catalog.m"
static NSArray<GRItem *> *gCatalog;
static _Atomic BOOL gDraining;
static BOOL gTagStarted;
static NSMutableArray *gAssets; // PHAsset, or a read-only file path
static NSMutableData *gRows;    // GrAsset per photo, in time order
static NSMutableArray<NSString *> *gTags;
static NSMutableDictionary<NSString *, NSMutableDictionary *> *gIdx;
static NSLock *gLL;
static _Atomic uint32_t gState;
static int gFd = -1;
static uint32_t gNextRow;
static dispatch_queue_t gLoadQ, gThumbQ, gTagQ;
static NSOperationQueue *gMidQ;
static dispatch_queue_t gRequests;
static _Atomic uint32_t gWant[1024 + 128];
static PHCachingImageManager *gIM;
static _Atomic uint32_t gThumbDone, gTagDone;
static _Atomic BOOL gDirty;
static BOOL gDev_;
#include "search.m"

// Publish a complete snapshot on the event thread. Queries only touch memory.
static GRSearch *gSearch;
static void startLibrarySearch(void) {
  if (gDev_ || !gAssets.count || ![NSUserDefaults.standardUserDefaults boolForKey:grUseApple] ||
      [PHPhotoLibrary authorizationStatusForAccessLevel:PHAccessLevelReadWrite] != PHAuthorizationStatusAuthorized)
    return;
  NSArray *assets = gAssets;
  dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
    @autoreleasepool {
      NSMutableArray *ids = [NSMutableArray arrayWithCapacity:assets.count];
      for(id a in assets) [ids addObject:[a isKindOfClass:PHAsset.class] ? [a localIdentifier] : @""];
      if (!ids.count || [ids indexOfObjectPassingTest:^BOOL(NSString *s, NSUInteger k, BOOL *stop){return s.length>0;}] == NSNotFound) return;
      NSString *directory = grPhotosDirectory();
      GRSearch *index = [[GRSearch alloc] initWithDirectory:directory identifiers:ids];
      // Aggregate counts help diagnose an unavailable or changed Photos index.
      NSDictionary *status = @{@"visible": @(ids.count), @"searchable": @(index.matchedItems),
          @"people": @(index.namedPeople), @"namedItems": @(index.namedItems),
          @"objects": @(index.sceneItems), @"text": @(index.textItems)};
      [status writeToFile:[gData stringByAppendingPathComponent:@"search-status.plist"] atomically:YES];
      if (!index) return;
      dispatch_async(dispatch_get_main_queue(), ^{
        if (gDraining || assets != gAssets || [PHPhotoLibrary authorizationStatusForAccessLevel:PHAccessLevelReadWrite] !=
            PHAuthorizationStatusAuthorized) return;
        gSearch = index;
        push((GrEvent){23});
        wake();
      });
    }
  });
}
uint32_t gr_search_ready(void) { return gSearch != nil; }
uint32_t gr_search_term(const uint8_t *q, size_t bytes, uint32_t field, uint8_t *mask, size_t n) {
  if (!gSearch || !bytes || bytes > 4096) return GRFallback;
  NSString *term = [[NSString alloc] initWithBytes:q length:bytes encoding:NSUTF8StringEncoding];
  return [gSearch match:term field:field mask:mask count:n];
}
int64_t gr_today(void) {
  NSDate *now = NSDate.date;
  return (int64_t)floor((now.timeIntervalSince1970 + [NSTimeZone.localTimeZone secondsFromGMTForDate:now])/86400.);
}

// Only the zoomed-out overview shrinks. Keep the viewer, filmstrip and
// detail requests independent of library size. Disk rows never wrap.
enum { MaxOverviewBytes = 256 * 1024 * 1024, FullThumbBytes = 64 * 64 * 4 };
static uint32_t overviewEdge(uint64_t count) {
  uint32_t edge = 64;
  while (edge > 8 && count > MaxOverviewBytes / (edge * edge * 4))
    edge /= 2;
  return edge;
}
static uint32_t overviewBytes(void) { return gOverviewEdge * gOverviewEdge * 4; }
static BOOL fitsOverview(uint64_t r) { return r < MaxOverviewBytes / overviewBytes(); }
static GrAsset *row(uint32_t i) { return (GrAsset *)gRows.mutableBytes + i; }
static NSString *idOf(uint32_t i) {
  if (i<gCatalog.count) return gCatalog[i].key;
  id a = gAssets[i];
  return [a isKindOfClass:PHAsset.class] ? [a localIdentifier] : a;
}
static void squareInto(CGImageRef im, uint32_t s, void *px) {
  CGContextRef c = bmp(s, s, px);
  CGContextSetInterpolationQuality(c, kCGInterpolationHigh);
  double w = CGImageGetWidth(im), h = CGImageGetHeight(im), k = s / MIN(w, h);
  CGContextDrawImage(c, CGRectMake((s - w * k) / 2, (s - h * k) / 2, w * k, h * k), im);
  CGContextRelease(c);
}
static void describe(const uint8_t *px, GrAsset *a) {
  uint32_t r = 0, g = 0, b = 0;
  for (int i = 0; i < 4096; i++) {
    b += px[i * 4];
    g += px[i * 4 + 1];
    r += px[i * 4 + 2];
  }
  a->rgb = (r >> 12) << 16 | (g >> 12) << 8 | (b >> 12);
  int m[9][8];
  for (int y = 0; y < 8; y++)
    for (int x = 0; x < 9; x++) {
      int s = 0;
      for (int j = 0; j < 8; j++)
        for (int i = 0; i < 7; i++) {
          const uint8_t *p = px + ((y * 8 + j) * 64 + x * 7 + i) * 4;
          s += p[0] + 2 * p[1] + p[2];
        }
      m[x][y] = s;
    }
  uint64_t h = 0;
  for (int y = 0; y < 8; y++)
    for (int x = 0; x < 8; x++)
      h = h << 1 | (m[x][y] < m[x + 1][y]);
  a->hash = h;
}
static void putSmall(uint32_t i, const void *px) {
  uint8_t c[FullThumbBytes];
  memcpy(c, px, overviewBytes());
  putCell(gSmall, gOverviewEdge, i, c);
}
// A File Provider can evict a file between the scan and a prefetch.
static BOOL localFile(NSString *path) {
  struct stat st;
  return path.length && stat(path.fileSystemRepresentation, &st) == 0 && S_ISREG(st.st_mode) &&
         !(st.st_flags & SF_DATALESS);
}
static void fetchLocal(id a, uint32_t px, void (^done)(CGImageRef, BOOL last)) {
  if (![a isKindOfClass:PHAsset.class]) {
    if (!localFile(a)) {
      done(NULL, YES);
      return;
    }
    CGImageRef im = NULL;
    if ([[UTType typeWithFilenameExtension:[a pathExtension]] conformsToType:UTTypeMovie]) {
      AVAssetImageGenerator *gen = [[AVAssetImageGenerator alloc]
          initWithAsset:[AVURLAsset URLAssetWithURL:[NSURL fileURLWithPath:a] options:nil]];
      gen.appliesPreferredTrackTransform = YES;
      gen.maximumSize = CGSizeMake(px, px);
      im = [gen copyCGImageAtTime:kCMTimeZero actualTime:NULL error:nil];
    } else
      im = [a length] ? loadImage(a, px ? px : 8192) : NULL;
    done(im, YES);
    if (im)
      CGImageRelease(im);
    return;
  }
  PHImageRequestOptions *o = [PHImageRequestOptions new];
  o.networkAccessAllowed = NO;
  o.resizeMode = PHImageRequestOptionsResizeModeFast;
  o.deliveryMode = PHImageRequestOptionsDeliveryModeFastFormat;
  o.synchronous = YES;
  CGSize sz = px ? CGSizeMake(px, px) : PHImageManagerMaximumSize;
  [gIM requestImageForAsset:a
                 targetSize:sz
                contentMode:PHImageContentModeAspectFill
                    options:o
              resultHandler:^(NSImage *im, NSDictionary *info) {
                CGImageRef c = [im CGImageForProposedRect:NULL context:nil hints:nil];
                done(c, ![info[PHImageResultIsDegradedKey] boolValue]);
              }];
}
static void saveIdx(void) {
  [gLL lock];
  NSData *d = [NSPropertyListSerialization dataWithPropertyList:gIdx
                                                         format:NSPropertyListBinaryFormat_v1_0
                                                        options:0
                                                          error:nil];
  [gLL unlock];
  [d writeToFile:[gData stringByAppendingPathComponent:gDev_ ? @"dev-index.plist" : @"index.plist"]
      atomically:YES];
  gDirty = NO;
}
static NSMutableDictionary *entry(NSString *k) {
  NSMutableDictionary *e = gIdx[k];
  if (!e) {
    e = [NSMutableDictionary dictionaryWithObject:@(gNextRow++) forKey:@"r"];
    gIdx[k] = e;
  }
  return e;
}
static void keepThumb(uint32_t i, CGImageRef im) {
  if (!im)
    return;
  uint8_t px[FullThumbBytes] = {};
  squareInto(im, 64, px);
  [gLL lock];
  describe(px, row(i));
  NSMutableDictionary *e = entry(idOf(i));
  uint32_t r = [e[@"r"] unsignedIntValue];
  [gLL unlock];
  // Rank at 64px so Clean Up gives the same result in a large library.
  for (uint32_t edge = 64; edge > gOverviewEdge; edge /= 2)
    halveCell(px, edge);
  uint32_t bytes = overviewBytes();
  BOOL saved = fitsOverview(r) && pwrite(gFd, px, bytes, (off_t)r * bytes) == bytes;
  putSmall(i, px);
  [gLL lock];
  if (saved) {
    e[@"c"] = @(row(i)->rgb);
    e[@"h"] = @(row(i)->hash);
    e[@"edge"] = @(gOverviewEdge);
  }
  row(i)->flags |= FThumb;
  [gLL unlock];
  gDirty = YES;
}
static void buildThumbs(void) {
  uint32_t n = (uint32_t)gAssets.count;
  dispatch_async(gThumbQ, ^{
    // Never walk iCloud on a cache miss. Visible tiles can request a
    // larger image in requestMid, and only the active viewer loads detail.
    NSMutableIndexSet *missing = [NSMutableIndexSet new];
    for (uint32_t i = 0; i < n; i++)
      if (!(row(i)->flags & FThumb) && idOf(i).length)
        [missing addIndex:i];
    uint32_t count = (uint32_t)missing.count;
    dispatch_semaphore_t gate = dispatch_semaphore_create(12);
    dispatch_group_t group = dispatch_group_create();
    [missing enumerateIndexesWithOptions:NSEnumerationReverse usingBlock:^(NSUInteger idx, BOOL *stop) {
      if (gDraining) { *stop = YES; return; }
      dispatch_semaphore_wait(gate, DISPATCH_TIME_FOREVER);
      dispatch_group_async(group, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
          fetchLocal(gAssets[idx], 200, ^(CGImageRef im, BOOL last) {
            keepThumb((uint32_t)idx, im);
          });
          uint32_t d = ++gThumbDone;
          if (d % 64 == 0 || d == count)
            pushAsync((GrEvent){EvIndex, 0, d, count});
        }
        dispatch_semaphore_signal(gate);
      });
    }];
    dispatch_group_wait(group, DISPATCH_TIME_FOREVER);
    if (gDirty)
      saveIdx();
    if (!gDraining) pushAsync((GrEvent){EvLib, 0, 2});
  });
}
static void openAssets(NSArray *list, GrAsset * (^fill)(id, GrAsset *)) {
  uint32_t n = (uint32_t)list.count;
  gAssets = [list mutableCopy];
  gRows = [NSMutableData dataWithLength:MAX(1, n) * sizeof(GrAsset)];
  gTags = [NSMutableArray arrayWithCapacity:n];
  NSString *ip = [gData stringByAppendingPathComponent:gDev_ ? @"dev-index.plist" : @"index.plist"];
  NSData *d = [NSData dataWithContentsOfFile:ip];
  gIdx = d ? [NSPropertyListSerialization propertyListWithData:d
                                                       options:NSPropertyListMutableContainers
                                                        format:NULL
                                                         error:nil]
           : nil;
  if (!gIdx)
    gIdx = [NSMutableDictionary new];
  gNextRow = 0;
  for (NSDictionary *e in gIdx.objectEnumerator)
    gNextRow = MAX(gNextRow, [e[@"r"] unsignedIntValue] + 1);
  gOverviewEdge = overviewEdge(MAX(n, gNextRow));
  uint32_t bytes = overviewBytes(), cells = 4096 / gOverviewEdge;
  uint32_t layers = MAX(1, ((uint64_t)n + cells * cells - 1) / (cells * cells));
  if (gDraining || gSmall.arrayLength != layers)
    gSmall = sheet(layers);
  if (gFd >= 0)
    close(gFd);
  // Separate files keep existing 64px caches compatible and make a size
  // change crash-safe. Never reinterpret rows written at another size.
  NSString *name = gOverviewEdge == 64 ? @"thumbs.raw" :
      [NSString stringWithFormat:@"thumbs-%u.raw", gOverviewEdge];
  if (gDev_) name = [@"dev-" stringByAppendingString:name];
  gFd = open([gData stringByAppendingPathComponent:name].fileSystemRepresentation, O_RDWR | O_CREAT, 0600);
  struct stat st = {};
  fstat(gFd, &st);
  uint8_t *m = st.st_size ? mmap(NULL, st.st_size, PROT_READ, MAP_SHARED, gFd, 0) : MAP_FAILED;
  for (uint32_t i = 0; i < n; i++) {
    GrAsset *a = fill(list[i], row(i));
    NSDictionary *e = gIdx[idOf(i)];
    uint64_t r = [e[@"r"] unsignedLongLongValue];
    uint32_t edge = e[@"edge"] ? [e[@"edge"] unsignedIntValue] : 64;
    if (idOf(i).length && e[@"c"] && e[@"r"] && edge == gOverviewEdge && fitsOverview(r) &&
        m != MAP_FAILED && (r + 1) * bytes <= st.st_size) {
      a->rgb = [e[@"c"] unsignedIntValue];
      a->hash = [e[@"h"] unsignedLongLongValue];
      a->flags |= FThumb;
      putSmall(i, m + r * bytes);
    }
    if (e[@"t"])
      a->flags |= FTags;
    if (e[@"q"])
      a->score = [e[@"q"] floatValue];
    [gTags addObject:e[@"t"] ?: @""];
  }
  if (m != MAP_FAILED)
    munmap(m, st.st_size);
  gThumbDone = 0;
  gTagDone = 0; gTagStarted = NO; gDraining = NO;
  gState = 2;
  pushAsync((GrEvent){EvLib, 0, 1});
  startLibrarySearch();
  buildThumbs();
}
#include "sources.m"
void gr_lib_start(void) {
  @autoreleasepool {
    gLL = [NSLock new];
    gLoadQ = dispatch_queue_create("grain.load", DISPATCH_QUEUE_SERIAL);
    gThumbQ = dispatch_queue_create("grain.thumb", DISPATCH_QUEUE_SERIAL);
    gTagQ = dispatch_queue_create(
        "grain.tag", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_UTILITY, 0));
    gRequests = dispatch_queue_create(
        "grain.requests",
        dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INITIATED, 0));
    gMidQ = [NSOperationQueue new];
    gMidQ.maxConcurrentOperationCount = 4;
    gMidQ.qualityOfService = NSQualityOfServiceUserInitiated;
    memset(gWant, 255, sizeof gWant);
    const char *dev = getenv("GRAIN_DEV");
    if (dev) {
      gDev_ = YES;
      NSString *dir = @(dev);
      dispatch_async(gLoadQ, ^{
        NSMutableArray *l = [NSMutableArray new];
        NSMutableData *v = [NSMutableData new];
        for (NSString *s in
             [[NSString stringWithContentsOfFile:[dir stringByAppendingPathComponent:@"list.tsv"]
                                        encoding:NSUTF8StringEncoding
                                           error:nil] componentsSeparatedByString:@"\n"]) {
          NSArray<NSString *> *c = [s componentsSeparatedByString:@"\t"];
          if (c.count < 9)
            continue;
          GrAsset a = {c[0].doubleValue,
                       strtoull(c[7].UTF8String, NULL, 10),
                       c[1].floatValue,
                       c[2].floatValue,
                       c[3].intValue,
                       c[4].intValue,
                       c[5].intValue,
                       c[6].intValue,
                       0,
                       0};
          if (c.count > 9)
            a.pad = c[9].intValue;
          [v appendBytes:&a length:sizeof a];
          [l addObject:c[8].length ? [dir stringByAppendingPathComponent:c[8]] : @""];
        }
        __block uint32_t k = 0;
        openAssets(l, ^GrAsset *(id x, GrAsset *g) {
          *g = ((GrAsset *)v.bytes)[k++];
          return g;
        });
      });
      return;
    }
    grStartSources();
  }
}
uint32_t gr_lib_state(void) { return gState; }
uint32_t gr_lib_count(void) { return gState == 2 ? (uint32_t)gAssets.count : 0; }
uint32_t gr_lib_read(GrAsset *o, size_t n) {
  n = MIN(n, gAssets.count);
  [gLL lock]; memcpy(o, gRows.bytes, n * sizeof(GrAsset)); [gLL unlock];
  return (uint32_t)n;
}
// A sharper square copy of photo `i`: slots below 1024 are 256 px, the rest 512 px. Dropped if the slot was
// given away meanwhile.
static void requestMid(uint32_t i, uint32_t slot) {
  if (gWant[slot] != i)
    return;
  id a = gAssets[i];
  BOOL big = slot >= 1024;
  uint32_t res = big ? 512 : 256;
  NSOperation *op = [NSBlockOperation blockOperationWithBlock:^{
    @autoreleasepool {
      if (gWant[slot] != i)
        return;
      void (^put)(CGImageRef) = ^(CGImageRef im) {
        if (!im || gWant[slot] != i)
          return;
        uint8_t *px = calloc(res * 4, res);
        squareInto(im, res, px);
        putCell(big ? gHi : gMid, res, big ? slot - 1024 : slot, px);
        free(px);
        pushAsync((GrEvent){EvMid, 0, i, slot, 0, 0, 0, 0});
      };
      if (![a isKindOfClass:PHAsset.class]) {
        fetchLocal(a, res * 4 / 3, ^(CGImageRef im, BOOL l) {
          put(im);
        });
        return;
      }
      PHImageRequestOptions *o = [PHImageRequestOptions new];
      o.synchronous = YES;
      o.resizeMode = PHImageRequestOptionsResizeModeFast;
      o.deliveryMode = PHImageRequestOptionsDeliveryModeHighQualityFormat;
      __block BOOL got = NO;
      [gIM requestImageForAsset:a
                     targetSize:CGSizeMake(res, res)
                    contentMode:PHImageContentModeAspectFill
                        options:o
                  resultHandler:^(NSImage *im, NSDictionary *q) {
                    CGImageRef c = [im CGImageForProposedRect:NULL context:nil hints:nil];
                    if (c && MIN(CGImageGetWidth(c), CGImageGetHeight(c)) >= res * 3 / 4) {
                      got = YES;
                      put(c);
                    }
                  }];
      if (got || gWant[slot] != i)
        return;
      fetchLocal(a, res, ^(CGImageRef im, BOOL l) {
        put(im);
      });
      o.networkAccessAllowed = YES;
      if (gWant[slot] == i)
        [gIM requestImageForAsset:a
                       targetSize:CGSizeMake(res, res)
                      contentMode:PHImageContentModeAspectFill
                          options:o
                    resultHandler:^(NSImage *im, NSDictionary *q) {
                      put([im CGImageForProposedRect:NULL context:nil hints:nil]);
                    }];
    }
  }];
  op.queuePriority = big ? NSOperationQueuePriorityHigh : NSOperationQueuePriorityNormal;
  [gMidQ addOperation:op];
}
// The open photo: a local copy at once, then the full original (from iCloud if needed). a = photo, b = place,
// x = 1 when final. Reopening a recent shot reuses its existing texture, including for rapid arrow-key
// reversals.
static uint32_t readyBig[4] = {UINT32_MAX, UINT32_MAX, UINT32_MAX, UINT32_MAX};
static bool finalBig[4];
// Submit the new frame before the decoder or PhotoKit can contend for
// resources. Coalesce rapid key presses into the most recent request per slot.
typedef struct {
  uint32_t index, slot;
} MidRequest;
typedef struct {
  MidRequest mid[64];
  uint32_t count;
} DecodeBatch;
static DecodeBatch pending;
void gr_mid(uint32_t i, uint32_t slot) {
  if (slot >= 1152 || i >= gAssets.count)
    return;
  gWant[slot] = i;
  pending.mid[pending.count++] = (MidRequest){i, slot};
  if (pending.count == 64)
    flushRequests();
}
#include "media.m"
static void flushRequests(void) {
  flushMedia();
  if (!pending.count) return;
  DecodeBatch batch = pending;
  pending.count = 0;
  if (batch.count)
    dispatch_async(gRequests, ^{
      @autoreleasepool {
        for (uint32_t i = 0; i < batch.count; i++)
          requestMid(batch.mid[i].index, batch.mid[i].slot);
      }
    });
}
// ---------- on-device recognition, slowly in the background
void gr_tags_start(void) {
  if (gTagStarted || gDev_ || getenv("GRAIN_SHOT"))
    return;
  gTagStarted = YES;
  uint32_t n = (uint32_t)gAssets.count;
  dispatch_async(gTagQ, ^{
    for (uint32_t k = 0; k < n && !gDraining; k++) {
      uint32_t i = n - 1 - k;
      @autoreleasepool {
        gTagDone++;
        if (row(i)->flags & FTags || !idOf(i).length)
          continue;
        fetchLocal(gAssets[i], 700, ^(CGImageRef im, BOOL last) {
          if (!im)
            return;
          VNImageRequestHandler *h = [[VNImageRequestHandler alloc] initWithCGImage:im options:@{}];
          VNClassifyImageRequest *c = [VNClassifyImageRequest new];
          VNRecognizeTextRequest *t = [VNRecognizeTextRequest new];
          t.recognitionLevel = VNRequestTextRecognitionLevelFast;
          VNDetectFaceRectanglesRequest *f = [VNDetectFaceRectanglesRequest new];
          NSMutableArray *rq = [@[ c, t, f ] mutableCopy];
          VNCalculateImageAestheticsScoresRequest *q = nil;
          if (@available(macOS 15, *)) {
            q = [VNCalculateImageAestheticsScoresRequest new];
            [rq addObject:q];
          }
          if (![h performRequests:rq error:nil])
            return;
          NSMutableString *s = [NSMutableString new];
          for (VNClassificationObservation *o in c.results)
            if ([o hasMinimumRecall:.01 forPrecision:.85])
              [s appendFormat:@"%@ ", [o.identifier stringByReplacingOccurrencesOfString:@"_"
                                                                              withString:@" "]];
          if (f.results.count)
            [s appendString:f.results.count > 1 ? @"face people " : @"face person "];
          NSUInteger tl = 0;
          for (VNRecognizedTextObservation *o in t.results) {
            NSString *w = [o topCandidates:1].firstObject.string;
            if ((tl += w.length) < 400)
              [s appendFormat:@"%@ ", w];
          }
          float sc = q ? [(VNImageAestheticsScoresObservation *)q.results.firstObject overallScore] : 0;
          NSString *l = s.lowercaseString;
          [gLL lock];
          NSMutableDictionary *e = entry(idOf(i));
          e[@"t"] = l;
          e[@"q"] = @(sc);
          gTags[i] = l;
          row(i)->score = sc;
          row(i)->flags |= FTags;
          [gLL unlock];
        });
        if (gTagDone % 40 == 0)
          pushAsync((GrEvent){EvIndex, 1, gTagDone, n, 0, 0, 0, 0});
        if (gTagDone % 800 == 0)
          saveIdx();
        usleep(4000);
      }
    }
    saveIdx();
    pushAsync((GrEvent){EvIndex, 1, n, n, 0, 0, 0, 0});
  });
}
uint32_t gr_tags(uint32_t i, uint8_t *o, size_t n) {
  if (i >= gTags.count)
    return 0;
  [gLL lock];
  NSString *s = gTags[i];
  [gLL unlock];
  if(i<gCatalog.count && gCatalog[i].words.length)
    s = [gCatalog[i].words stringByAppendingFormat:@" %@", s];
  const char *u = s.UTF8String;
  size_t l = strlen(u);
  if (l > n) {
    l = n;
    while (l && ((uint8_t)u[l] & 0xC0) == 0x80)
      l--;
  }
  memcpy(o, u, l);
  return (uint32_t)l;
}
#include "organizer.m"
#include "google.m"
void gr_delete(const uint32_t *ix, size_t n) {
  NSMutableArray *items = [NSMutableArray arrayWithCapacity:n];
  for (size_t k = 0; k < n; k++)
    if (ix[k] < gAssets.count)
      [items addObject:gAssets[ix[k]]];
  if (!n || items.count != n) {
    push((GrEvent){EvDeleted, 0, 0, 2});
    return;
  }
  for (id item in items) {
    if (![item isKindOfClass:PHAsset.class]) {
      if (grReviewGoogle(5, ix, n, YES))
        return;
      break;
    }
  }
  confirmDelete(items, YES);
}
uint32_t gr_path(uint32_t which, uint8_t *o, size_t n) {
  NSString *p = which ? gData : gRes;
  const char *u = p.UTF8String;
  size_t l = MIN(strlen(u), n);
  memcpy(o, u, l);
  return (uint32_t)l;
}
uint32_t gr_env(const uint8_t *k, size_t kn, uint8_t *o, size_t n) {
  char b[64] = {0};
  memcpy(b, k, MIN(kn, 63));
  const char *v = getenv(b);
  if (!v)
    return 0;
  size_t l = MIN(strlen(v), n);
  memcpy(o, v, l);
  return (uint32_t)l;
}
