// A catalog entry has a stable identity and a provider-specific handle. Only
// PhotoKit rows are editable. File rows never get imported into Apple Photos.
#import <CoreServices/CoreServices.h>
#import <CommonCrypto/CommonDigest.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#include <sys/stat.h>

@interface GRItem : NSObject {
@public
  GrAsset value;
}
@property(nonatomic, strong) id handle;
@property(nonatomic, copy) NSString *key, *revision, *words;
@property(nonatomic, copy) NSURL *googleURL;
@property BOOL conflictingLinks;
@property(nonatomic, strong) NSDate *date;
@end
@implementation GRItem
@end

static NSString *const grLinksKey = @"grain.sources.v1";
static NSString *const grUseApple = @"grain.sources.apple";
static NSString *const grDidSetup = @"grain.sources.ready";

static BOOL grHasPhotos(void) {
  PHAuthorizationStatus s = [PHPhotoLibrary authorizationStatusForAccessLevel:PHAccessLevelReadWrite];
  return s == PHAuthorizationStatusAuthorized || s == PHAuthorizationStatusLimited;
}

static void grItemDate(GRItem *item, NSDate *date) {
  item.date = date ?: [NSDate dateWithTimeIntervalSince1970:0];
  item->value.t =
      item.date.timeIntervalSince1970 + [NSTimeZone.localTimeZone secondsFromGMTForDate:item.date];
}

static GRItem *grAppleItem(PHAsset *a) {
  GRItem *item = [GRItem new];
  item.handle = a;
  item.key = a.localIdentifier;
  item.revision = [NSString
      stringWithFormat:@"%@/%.3f/%d", item.key, a.modificationDate.timeIntervalSince1970, a.favorite];
  grItemDate(item, a.creationDate);
  GrAsset *g = &item->value;
  g->w = (uint32_t)a.pixelWidth;
  g->h = (uint32_t)a.pixelHeight;
  if (a.mediaType == PHAssetMediaTypeVideo) {
    g->flags |= FVideo;
    g->pad = (uint32_t)ceil(a.duration);
  }
  if (a.location) {
    g->lat = a.location.coordinate.latitude;
    g->lon = a.location.coordinate.longitude;
    g->flags |= FGps;
  }
  if (a.mediaSubtypes & PHAssetMediaSubtypePhotoScreenshot)
    g->flags |= FShot;
  if (a.favorite)
    g->flags |= FFav;
  return item;
}

// A Takeout export can include the same original in several album folders.
// Use a streaming content digest, cached by file identity and modification time.
static NSString *grDigest(NSURL *url) {
  FILE *in = fopen(url.fileSystemRepresentation, "rb");
  if (!in)
    return nil;
  CC_SHA256_CTX sha;
  CC_SHA256_Init(&sha);
  uint8_t buf[65536], hash[CC_SHA256_DIGEST_LENGTH];
  size_t n;
  while ((n = fread(buf, 1, sizeof buf, in)))
    CC_SHA256_Update(&sha, buf, (CC_LONG)n);
  BOOL ok = !ferror(in);
  fclose(in);
  if (!ok)
    return nil;
  CC_SHA256_Final(hash, &sha);
  return [@"file/" stringByAppendingString:[[NSData dataWithBytes:hash length:sizeof hash]
                                               base64EncodedStringWithOptions:0]];
}

static NSString *grString(id value) { return [value isKindOfClass:NSString.class] ? value : @""; }
static double grNumber(id value) {
  return [value isKindOfClass:NSNumber.class] || [value isKindOfClass:NSString.class] ? [value doubleValue]
                                                                                      : 0;
}

static NSDictionary *grSidecar(NSURL *url, NSString **stamp) {
  for (NSString *suffix in @[ @"supplemental-metadata.json", @"json" ]) {
    NSURL *file = [url URLByAppendingPathExtension:suffix];
    struct stat st;
    if (lstat(file.fileSystemRepresentation, &st) || !S_ISREG(st.st_mode) ||
        (st.st_flags & SF_DATALESS) || st.st_size > 2097152)
      continue;
    *stamp = [NSString stringWithFormat:@"%lld/%ld/%lld", (long long)st.st_mtimespec.tv_sec,
                                        st.st_mtimespec.tv_nsec, st.st_size];
    NSData *data = [NSData dataWithContentsOfURL:file];
    id v = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    if ([v isKindOfClass:NSDictionary.class])
      return v;
  }
  return @{};
}

// Treat exports as untrusted. Never guess an account or match photos by date.
static NSURL *grGoogleURL(NSDictionary *side, NSString *filename) {
  NSString *name = grString(side[@"title"]);
  if (name.length && ![name isEqualToString:filename])
    return nil;
  NSString *s = grString(side[@"url"]);
  if (!s.length || s.length > 512)
    return nil;
  static NSRegularExpression *pattern;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    pattern = [NSRegularExpression regularExpressionWithPattern:
        @"\\Ahttps://photos[.]google[.]com/(?:u/[0-9]+/)?photo/[a-zA-Z0-9_-]+\\z" options:0 error:nil];
  });
  return [pattern firstMatchInString:s options:0 range:NSMakeRange(0, s.length)]
             ? [NSURL URLWithString:s] : nil;
}

static NSDictionary *grFileMetadata(NSURL *url, BOOL video) {
  uint32_t w = 0, h = 0, duration = 0;
  double lat = 0, lon = 0;
  NSDate *date;
  if (video) {
    AVURLAsset *movie = [AVURLAsset URLAssetWithURL:url options:nil];
    AVAssetTrack *track = [movie tracksWithMediaType:AVMediaTypeVideo].firstObject;
    if (!track)
      return nil;
    CGSize size = CGSizeApplyAffineTransform(track.naturalSize, track.preferredTransform);
    w = (uint32_t)fabs(size.width);
    h = (uint32_t)fabs(size.height);
    double seconds = CMTimeGetSeconds(movie.duration);
    if (isfinite(seconds) && seconds > 0)
      duration = (uint32_t)ceil(seconds);
    date = movie.creationDate.dateValue;
    for (AVMetadataItem *tag in movie.commonMetadata) {
      if ([tag.commonKey isEqual:AVMetadataCommonKeyLocation]) {
        const char *str = tag.stringValue.UTF8String;
        if (str && sscanf(str, "%lf%lf", &lat, &lon) != 2)
          lat = lon = 0;
      }
    }
  } else {
    CGImageSourceRef src = CGImageSourceCreateWithURL((__bridge CFURLRef)url, NULL);
    if (!src)
      return nil;
    NSDictionary *p = CFBridgingRelease(CGImageSourceCopyPropertiesAtIndex(src, 0, NULL));
    CFRelease(src);
    w = [p[(__bridge NSString *)kCGImagePropertyPixelWidth] unsignedIntValue];
    h = [p[(__bridge NSString *)kCGImagePropertyPixelHeight] unsignedIntValue];
    if ([p[(__bridge NSString *)kCGImagePropertyOrientation] intValue] >= 5) {
      uint32_t t = w;
      w = h;
      h = t;
    }
    NSDictionary *exif = p[(__bridge NSString *)kCGImagePropertyExifDictionary];
    NSString *when = grString(exif[(__bridge NSString *)kCGImagePropertyExifDateTimeOriginal]);
    if (when.length) {
      static NSDateFormatter *fmt;
      static dispatch_once_t once;
      dispatch_once(&once, ^{
        fmt = [NSDateFormatter new];
        fmt.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        fmt.dateFormat = @"yyyy:MM:dd HH:mm:ss";
      });
      date = [fmt dateFromString:when];
    }
    NSDictionary *gps = p[(__bridge NSString *)kCGImagePropertyGPSDictionary];
    lat = grNumber(gps[@"Latitude"]) * ([gps[@"LatitudeRef"] isEqual:@"S"] ? -1 : 1);
    lon = grNumber(gps[@"Longitude"]) * ([gps[@"LongitudeRef"] isEqual:@"W"] ? -1 : 1);
  }
  if (!w || !h)
    return nil;
  NSString *key = grDigest(url);
  if (!key)
    return nil;
  return @{
    @"key" : key,
    @"date" : @(date.timeIntervalSince1970),
    @"w" : @(w),
    @"h" : @(h),
    @"duration" : @(duration),
    @"lat" : @(lat),
    @"lon" : @(lon)
  };
}

static GRItem *grFileItem(NSURL *url, NSDictionary *info, BOOL video, BOOL google, NSDictionary *old,
                          NSMutableDictionary *cache) {
  struct stat st;
  if (lstat(url.fileSystemRepresentation, &st) || !S_ISREG(st.st_mode) || !st.st_size ||
      (st.st_flags & SF_DATALESS))
    return nil;
  NSString *stamp = [NSString stringWithFormat:@"%d/%llu/%lld/%lld/%ld", st.st_dev, st.st_ino, st.st_size,
                                               (long long)st.st_mtimespec.tv_sec, st.st_mtimespec.tv_nsec];
  NSDictionary *meta = old[stamp] ?: cache[stamp] ?: grFileMetadata(url, video);
  if (!meta)
    return nil;
  cache[stamp] = meta;
  NSString *sideStamp = @"";
  NSDictionary *side = google ? grSidecar(url, &sideStamp) : @{};
  NSDictionary *taken = side[@"photoTakenTime"];
  double time = [taken isKindOfClass:NSDictionary.class] ? grNumber(taken[@"timestamp"]) : 0;
  if (!isfinite(time) || time <= 0 || time > 32503680000.)
    time = grNumber(meta[@"date"]);
  NSDate *date=time?[NSDate dateWithTimeIntervalSince1970:time]:info[NSURLCreationDateKey] ?: info[NSURLContentModificationDateKey];
  GRItem *item = [GRItem new];
  item.handle = url.path;
  item.key = meta[@"key"];
  grItemDate(item, date);
  item.revision = [NSString stringWithFormat:@"%@/%@/%@/%@/%d", item.key, stamp, sideStamp, url.path, google];
  item->value.w = [meta[@"w"] unsignedIntValue];
  item->value.h = [meta[@"h"] unsignedIntValue];
  item->value.flags = FFile;
  if (video) {
    item->value.flags |= FVideo;
    item->value.pad = [meta[@"duration"] unsignedIntValue];
  }
  if (google) {
    item->value.flags |= FGoogle;
    item.googleURL = grGoogleURL(side, url.lastPathComponent);
  }
  double lat = grNumber(meta[@"lat"]), lon = grNumber(meta[@"lon"]);
  for (NSString *geo in @[ @"geoData", @"geoDataExif" ]) {
    NSDictionary *loc = side[geo];
    if (![loc isKindOfClass:NSDictionary.class])
      continue;
    double y = grNumber(loc[@"latitude"]), x = grNumber(loc[@"longitude"]);
    if ((y || x) && fabs(y) <= 90 && fabs(x) <= 180) {
      lat = y;
      lon = x;
      break;
    }
  }
  if ((lat || lon) && fabs(lat) <= 90 && fabs(lon) <= 180) {
    item->value.flags |= FGps;
    item->value.lat = lat;
    item->value.lon = lon;
  }
  NSMutableString *words =
      [NSMutableString stringWithFormat:@"%@ %@ %@ %@", url.lastPathComponent.stringByDeletingPathExtension,
                                        url.URLByDeletingLastPathComponent.lastPathComponent,
                                        grString(side[@"title"]), grString(side[@"description"])];
  if ([side[@"people"] isKindOfClass:NSArray.class])
    for (id person in side[@"people"])
      if ([person isKindOfClass:NSDictionary.class])
        [words appendFormat:@" %@", grString(person[@"name"])];
  NSString *clean = [[words.lowercaseString
      componentsSeparatedByCharactersInSet:NSCharacterSet.alphanumericCharacterSet.invertedSet]
      componentsJoinedByString:@" "];
  item.words =
      clean.length > 1000
          ? [clean substringWithRange:[clean rangeOfComposedCharacterSequencesForRange:NSMakeRange(0, 1000)]]
          : clean;
  return item;
}

static BOOL grAllowedRoot(NSURL *url) {
  if (!url.fileURL || url.path.length < 2)
    return NO;
  for (NSString *part in url.path.pathComponents)
    if ([@[ @"photoslibrary", @"photolibrary", @"aplibrary" ]
            containsObject:part.pathExtension.lowercaseString])
      return NO;
  return YES;
}

static NSArray<GRItem *> *grScanFiles(NSArray<NSDictionary *> *roots, NSString *cachePath,
                                      NSMutableDictionary *report) {
  NSDictionary *old = [NSDictionary dictionaryWithContentsOfFile:cachePath] ?: @{};
  NSMutableDictionary *cache = [NSMutableDictionary new], *byID = [NSMutableDictionary new];
  NSArray *props = @[
    NSURLIsRegularFileKey, NSURLIsSymbolicLinkKey, NSURLContentTypeKey, NSURLCreationDateKey,
    NSURLContentModificationDateKey
  ];
  for (NSDictionary *root in roots) {
    NSURL *dir = root[@"url"];
    if (!grAllowedRoot(dir))
      continue;
    __block NSUInteger failed = 0;
    NSUInteger seen = 0;
    NSDirectoryEnumerator *it =
        [NSFileManager.defaultManager enumeratorAtURL:dir
                           includingPropertiesForKeys:props
                                              options:NSDirectoryEnumerationSkipsHiddenFiles |
                                                      NSDirectoryEnumerationSkipsPackageDescendants
                                         errorHandler:^BOOL(NSURL *u, NSError *e) {
                                           failed++;
                                           return YES;
                                         }];
    for (NSURL *url in it)
      @autoreleasepool {
        NSDictionary *info = [url resourceValuesForKeys:props error:nil];
        if (![info[NSURLIsRegularFileKey] boolValue] || [info[NSURLIsSymbolicLinkKey] boolValue])
          continue;
        UTType *type = info[NSURLContentTypeKey];
        BOOL video = [type conformsToType:UTTypeMovie];
        if (!video && ![type conformsToType:UTTypeImage])
          continue;
        GRItem *item = grFileItem(url, info, video, [root[@"google"] boolValue], old, cache);
        if (!item) {
          failed++;
          continue;
        }
        seen++;
        GRItem *prior = byID[item.key];
        // Two Google originals can have identical bytes. A deduplicated
        // tile must never silently target one of two different cloud IDs.
        if (prior && (prior->value.flags & FGoogle) && (item->value.flags & FGoogle)) {
          BOOL conflict = prior.conflictingLinks ||
              (prior.googleURL && item.googleURL && ![prior.googleURL isEqual:item.googleURL]);
          NSURL *link = conflict ? nil : (item.googleURL ?: prior.googleURL);
          prior.googleURL = item.googleURL = link;
          prior.conflictingLinks = item.conflictingLinks = conflict;
        }
        if (!prior || ((item->value.flags & FGoogle) && !(prior->value.flags & FGoogle)) ||
            ((item->value.flags & FGoogle) == (prior->value.flags & FGoogle) &&
             [item.handle compare:prior.handle] == NSOrderedAscending))
          byID[item.key] = item;
      }
    report[dir.path] = @{@"count" : @(seen), @"skipped" : @(failed)};
  }
  if (![old isEqual:cache])
    [cache writeToFile:cachePath atomically:YES];
  for (GRItem *item in byID.allValues) {
    if (item.googleURL)
      item.revision = [item.revision stringByAppendingString:item.googleURL.absoluteString];
  }
  return byID.allValues;
}

static NSArray<GRItem *> *grCombine(NSArray<GRItem *> *files, NSArray<PHAsset *> *photos) {
  NSMutableArray<GRItem *> *items = [files mutableCopy];
  for (PHAsset *a in photos)
    [items addObject:grAppleItem(a)];
  [items sortUsingComparator:^NSComparisonResult(GRItem *x, GRItem *y) {
    NSComparisonResult order = [x.date compare:y.date];
    return order == NSOrderedSame ? [x.key compare:y.key] : order;
  }];
  return items;
}
