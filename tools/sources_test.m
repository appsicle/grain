// Run only against synthetic, isolated directories. No real Photos access.
#import "../native/bridge.m"
#include <assert.h>
static void checkGoogle(void) {
  NSString *url = @"https://photos.google.com/photo/AF1Qip_987-ab";
  assert([grGoogleURL(@{@"url" : url}, @"lake.jpg").absoluteString isEqual:url]);
  assert(!grGoogleURL(@{@"url" : url, @"title" : @"other.jpg"}, @"lake.jpg"));
  for (id bad in @[
         NSNull.null, @1, @"http://photos.google.com/photo/asset",
         @"https://photos.google.com@evil.com/photo/asset", @"https://photos.google.com.bad.org/photo/asset",
         @"https://photos.google.com/share/asset", @"https://photos.google.com/photo/../trash",
         @"https://photos.google.com/photo/x?next=example.com", @"file:///tmp/secret"
       ])
    assert(!grGoogleURL(@{@"url" : bad}, @"lake.jpg"));
  GRItem *one = [GRItem new], *two = [GRItem new], *other = [GRItem new];
  one->value.flags = FGoogle | FFile;
  two->value.flags = FGoogle | FFile | FVideo;
  one.googleURL = grGoogleURL(@{@"url" : url}, @"lake.jpg");
  one.handle = @"lake.jpg";
  two.handle = @"clip.mp4";
  NSArray *items = @[ one, two, other ];
  GRReviewStatus status;
  uint32_t batch[] = {0, 1, 0, 2, 4};
  assert(!grGoogleBatch(items, batch, 2, &status) && status == GRReviewMissing);
  two.googleURL = grGoogleURL(@{@"url" : @"https://photos.google.com/u/1/photo/second"}, @"clip.mp4");
  assert(!grGoogleBatch(items, batch, 4, &status) && status == GRReviewMixed);
  assert(!grGoogleBatch(items, batch, 5, &status) && status == GRReviewFailed);
  GRGoogleReview *review = [GRGoogleReview new];
  review.items = grGoogleBatch(items, batch, 3, &status);
  assert(status == GRReviewClosed && review.items.count == 2);
  NSAlert *sheet = [review build:YES];
  assert(sheet.buttons.count == 2 && !review.previous.enabled && review.next.enabled);
  assert([review.name.stringValue isEqual:@"lake.jpg"]);
  [review move:review.next];
  assert([review.name.stringValue isEqual:@"clip.mp4"] && !review.next.enabled);
  [review move:review.previous];
  assert(!review.previous.enabled && review.index == 0);
  assert(simulated() && !grReviewGoogle(5, batch, 3, NO));
  puts("Google links, untrusted paths, mixed batches, videos and review navigation passed");
}
static void spinUntil(BOOL (^test)(void)) {
  NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:12];
  while (!test() && limit.timeIntervalSinceNow > 0)
    [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.04]];
  assert(test());
}
int main(void) {
  @autoreleasepool {
    unsetenv("GRAIN_DEV");
    setenv("GRAIN_SHOT", "1", 1);
    NSFileManager *fm = NSFileManager.defaultManager;
    NSURL *base =
        [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString]
                   isDirectory:YES];
    NSURL *local = [base URLByAppendingPathComponent:@"Local" isDirectory:YES];
    NSURL *google = [base URLByAppendingPathComponent:@"Takeout" isDirectory:YES];
    for (NSURL *dir in @[ local, google ])
      assert([fm createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:nil]);
    NSURL *photo = [google URLByAppendingPathComponent:@"lake.jpg"];
    NSURL *second = [local URLByAppendingPathComponent:@"blue.jpg"];
    NSURL *other = [local URLByAppendingPathComponent:@"duplicate.jpg"];
    assert([fm copyItemAtPath:@"assets/intro-7.jpg" toPath:photo.path error:nil]);
    assert([fm copyItemAtPath:@"assets/intro-10.jpg" toPath:second.path error:nil]);
    assert([fm copyItemAtURL:photo toURL:other error:nil]);
    NSDictionary *json = @{
      @"url" : @"https://photos.google.com/photo/first-item",
      @"title" : @"lake.jpg",
      @"photoTakenTime" : @{@"timestamp" : @"1234567890"},
      @"geoData" : @{@"latitude" : @34, @"longitude" : @135},
      @"people" : @[ @{@"name" : @"Scout"} ],
      @"description" : @"Coral cliffs"
    };
    NSData *data = [NSJSONSerialization dataWithJSONObject:json options:0 error:nil];
    assert([data writeToURL:[photo URLByAppendingPathExtension:@"supplemental-metadata.json"]
                 atomically:YES]);
    assert(!grAllowedRoot([NSURL fileURLWithPath:@"/a/Photos.photoslibrary/resources"]));
    NSMutableArray *links = [NSMutableArray new];
    for (NSURL *url in @[ local, google ]) {
      NSData *b = [url bookmarkDataWithOptions:NSURLBookmarkCreationMinimalBookmark
                includingResourceValuesForKeys:nil
                                 relativeToURL:nil
                                         error:nil];
      [links addObject:@{@"bookmark" : b, @"path" : url.path, @"google" : @([url isEqual:google])}];
    }
    NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
    [d setVolatileDomain:@{grDidSetup : @NO, grUseApple : @NO, grLinksKey : @[]} forName:NSArgumentDomain];
    assert(gr_open(1280, 860));
    checkGoogle();
    NSURL *twin = [google URLByAppendingPathComponent:@"another.jpg"];
    NSURL *twinJSON = [twin URLByAppendingPathExtension:@"json"];
    assert([fm copyItemAtURL:photo toURL:twin error:nil]);
    assert([@"{\"url\":\"https://photos.google.com/photo/different\"}" writeToURL:twinJSON
                                                                       atomically:YES
                                                                         encoding:NSUTF8StringEncoding
                                                                            error:nil]);
    NSArray *duplicates = grScanFiles(
        @[
          @{@"url" : google,
            @"google" : @YES}
        ],
        [base.path stringByAppendingPathComponent:@"twins.plist"], [NSMutableDictionary new]);
    GRItem *merged = duplicates.firstObject;
    assert(duplicates.count == 1 && merged.conflictingLinks && !merged.googleURL);
    assert([fm removeItemAtURL:twin error:nil]);
    assert([fm removeItemAtURL:twinJSON error:nil]);
    gData = base.path;
    GRConnect *screen = [GRConnect new];
    [screen build];
    assert([screen.done.font.familyName isEqual:@"Plus Jakarta Sans"]);
    for (int connected = 0; connected < 2; connected++) {
      if (connected) {
        screen.links = [links mutableCopy];
        [screen refresh];
      }
      assert(screen.done.enabled == connected);
      assert(screen.marks[1].hidden == !connected && screen.marks[2].hidden == !connected);
      if (connected) {
        assert([[screen menuForGoogle:YES] numberOfItems] == 3);
        assert([[screen menuForGoogle:NO] numberOfItems] == 3);
        assert(screen.folders[0].action == @selector(manage:));
      }
      if (getenv("GRAIN_CAPTURE_SHEET")) {
        NSView *v = screen.sheet.contentView;
        [v layoutSubtreeIfNeeded];
        NSBitmapImageRep *image = [v bitmapImageRepForCachingDisplayInRect:v.bounds];
        [v cacheDisplayInRect:v.bounds toBitmapImageRep:image];
        assert([[image representationUsingType:NSBitmapImageFileTypePNG properties:@{}]
            writeToFile:connected ? @"out/linked.png" : @"out/connect.png"
             atomically:YES]);
      }
    }
    [d removeVolatileDomainForName:NSArgumentDomain];
    [d setVolatileDomain:@{grDidSetup : @YES, grUseApple : @NO, grLinksKey : links} forName:NSArgumentDomain];
    gr_lib_start();
    spinUntil(^BOOL {
      return gState == 2;
    });
    assert(gAssets.count == 2);
    assert(gCatalog[0]->value.flags & FGoogle);
    assert([gCatalog[0].googleURL.absoluteString isEqual:json[@"url"]]);
    assert(gCatalog[0].date.timeIntervalSince1970 == 1234567890);
    assert(gCatalog[0]->value.lat == 34 && gCatalog[0]->value.lon == 135);
    assert([gCatalog[0].words containsString:@"scout"]);
    assert([gCatalog[0].words containsString:@"coral cliffs"]);
    assert(gCatalog[1]->value.flags & FFile);
    assert(saveOriginal(gAssets[1], base, 1));
    NSString *key = idOf(0);
    NSURL *added = [local URLByAppendingPathComponent:@"street.jpg"];
    // Use a second process so this exercises the real watcher.
    NSTask *copy = [NSTask launchedTaskWithLaunchPath:@"/bin/cp"
                                            arguments:@[ @"assets/intro-15.jpg", added.path ]];
    [copy waitUntilExit];
    spinUntil(^BOOL {
      return gNextCatalog.count == 3;
    });
    assert(gr_swap_sources());
    spinUntil(^BOOL {
      return gState == 2;
    });
    assert(gAssets.count == 3 && [idOf(0) isEqual:key]);
    assert([fm removeItemAtURL:photo error:nil]);
    grScan();
    spinUntil(^BOOL {
      return gNextCatalog.count == 3;
    });
    assert(gr_swap_sources());
    spinUntil(^BOOL {
      return gState == 2;
    });
    // /var and /private/var can identify the same folder. Compare the actual file.
    NSUInteger slot = [[gCatalog valueForKey:@"key"] indexOfObject:key];
    assert(slot != NSNotFound);
    struct stat expected, actual;
    assert(!stat(other.fileSystemRepresentation, &expected));
    assert(!stat([gAssets[slot] fileSystemRepresentation], &actual));
    assert(expected.st_dev == actual.st_dev && expected.st_ino == actual.st_ino);
    assert(!(gCatalog[slot]->value.flags & FGoogle));
    assert(!gCatalog[slot].googleURL);
    dispatch_sync(gThumbQ, ^{
                  });
    // Exercise actual Metal placement and disk layout at every density.
    CGImageRef image = loadImage(@"assets/intro-7.jpg", 200);
    assert(image);
    close(gFd);
    gFd = open([[base.path stringByAppendingPathComponent:@"compact.raw"] fileSystemRepresentation],
               O_CREAT | O_RDWR | O_TRUNC, 0600);
    uint64_t hash = 0;
    uint32_t i = (uint32_t)slot;
    for (gOverviewEdge = 64; gOverviewEdge >= 8; gOverviewEdge /= 2) {
      assert(ftruncate(gFd, 0) == 0);
      keepThumb(i, image);
      if (gOverviewEdge == 64)
        hash = row(i)->hash;
      assert(row(i)->hash == hash && hash && (row(i)->flags & FThumb));
      uint32_t offset = [gIdx[idOf(i)][@"r"] unsignedIntValue] * overviewBytes();
      assert(lseek(gFd, 0, SEEK_END) == offset + overviewBytes());
      uint8_t raw[FullThumbBytes], texels[FullThumbBytes];
      assert(pread(gFd, raw, overviewBytes(), offset) == overviewBytes());
      [gSmall getBytes:texels
            bytesPerRow:gOverviewEdge * 4
          bytesPerImage:overviewBytes()
             fromRegion:MTLRegionMake2D(i * gOverviewEdge, 0, gOverviewEdge, gOverviewEdge)
            mipmapLevel:0
                  slice:0];
      assert(!memcmp(raw, texels, overviewBytes()));
    }
    CGImageRelease(image);
    close(gFd);
    gFd = -1;
    assert([fm removeItemAtURL:base error:nil]);
    puts("Sources passed · folders, Takeout, dedup, export, live add, remove and reload");
  }
}
