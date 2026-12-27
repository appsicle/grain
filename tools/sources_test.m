// Run only against synthetic, isolated directories. No real Photos access.
#import "../native/bridge.m"
#include <assert.h>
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
    dispatch_sync(gThumbQ, ^{
                  });
    assert([fm removeItemAtURL:base error:nil]);
    puts("Sources passed · folders, Takeout, dedup, export, live add, remove and reload");
  }
}
