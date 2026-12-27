// Presentation and source subscriptions live on the main thread. Scans build
// immutable snapshots off-thread. Only Blood can decide when row IDs can change.
static NSArray<GRItem *> *gNextCatalog;
static NSArray *gRevisions;
static NSDictionary *gSourceCounts;
static BOOL gScanning, gRescan;
static NSUInteger gConfiguration;
static FSEventStreamRef gFiles;
static void grScan(void);
static void grRefreshLinks(void);
static void grUpdateSources(void);

@interface GRWatch : NSObject <PHPhotoLibraryChangeObserver>
@property(nonatomic, strong) NSTimer *timer;
@property BOOL apple;
- (void)changed;
@end
static GRWatch *gWatch;
@implementation GRWatch
- (void)changed {
  if (self.timer.valid)
    return;
  self.timer = [NSTimer scheduledTimerWithTimeInterval:1.2
                                               repeats:NO
                                                 block:^(NSTimer *t) {
                                                   grScan();
                                                 }];
}
- (void)photoLibraryDidChange:(PHChange *)change {
  dispatch_async(dispatch_get_main_queue(), ^{
    [gWatch changed];
  });
}
- (void)mounted:(NSNotification *)n {
  grUpdateSources();
}
- (void)active:(NSNotification *)n {
  BOOL allowed = [NSUserDefaults.standardUserDefaults boolForKey:grUseApple] && grHasPhotos();
  if (self.apple != allowed)
    grUpdateSources();
}
@end

static void grChanged(ConstFSEventStreamRef stream, void *ctx, size_t n, void *paths,
                      const FSEventStreamEventFlags flags[], const FSEventStreamEventId ids[]) {
  for (NSUInteger i = 0; i < n; i++) {
    if (flags[i] & kFSEventStreamEventFlagRootChanged) {
      grUpdateSources();
      return;
    }
  }
  [gWatch changed];
}

// We persist user-selected folder bookmarks. An offline drive stays listed
// until the user removes it. Do not repoint it at another disk with the same name.
static NSURL *grResolve(NSDictionary *link) {
  NSData *bookmark = link[@"bookmark"];
  if (![bookmark isKindOfClass:NSData.class])
    return nil;
  NSURL *url = [NSURL
      URLByResolvingBookmarkData:bookmark
                         options:NSURLBookmarkResolutionWithoutUI | NSURLBookmarkResolutionWithoutMounting
                   relativeToURL:nil
             bookmarkDataIsStale:NULL
                           error:nil];
  return grAllowedRoot(url) && [url checkResourceIsReachableAndReturnError:nil] ? url : nil;
}
static NSArray *gRoots;

static void grLoad(NSArray<GRItem *> *items) {
  gCatalog = items;
  __block NSUInteger j = 0;
  openAssets([items valueForKey:@"handle"], ^GrAsset *(id ignored, GrAsset *g) {
    *g = items[j++]->value;
    return g;
  });
}

static void grScan(void) {
  if (gScanning) {
    gRescan = YES;
    return;
  }
  gScanning = YES;
  NSUInteger config = gConfiguration;
  NSArray *roots = gRoots;
  BOOL apple = gWatch.apple;
  dispatch_async(gLoadQ, ^{
    @autoreleasepool {
      NSMutableDictionary *counts = [NSMutableDictionary new];
      NSArray *files = grScanFiles(roots, [gData stringByAppendingPathComponent:@"folders.plist"], counts);
      NSArray *photos = @[];
      if (apple && grHasPhotos()) {
        if (!gIM)
          gIM = [PHCachingImageManager new];
        PHFetchOptions *o = [PHFetchOptions new];
        o.predicate = [NSPredicate predicateWithFormat:@"mediaType == %d OR mediaType == %d",
                                                       PHAssetMediaTypeImage, PHAssetMediaTypeVideo];
        PHFetchResult *r = [PHAsset fetchAssetsWithOptions:o];
        photos = [r objectsAtIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, r.count)]];
        counts[@"apple"] = @(photos.count);
      }
      NSArray *items = grCombine(files, photos);
      NSArray *revisions = [items valueForKey:@"revision"];
      dispatch_async(dispatch_get_main_queue(), ^{
        gScanning = NO;
        if (config == gConfiguration) {
          gSourceCounts = counts;
          grRefreshLinks();
          if (![gRevisions isEqual:revisions]) {
            gRevisions = revisions;
            if (gState < 2) {
              gState = 3;
              dispatch_async(gLoadQ, ^{
                grLoad(items);
              });
            } else {
              gNextCatalog = items;
              pushAsync((GrEvent){24});
            }
          }
        }
        if (gRescan) {
          gRescan = NO;
          grScan();
        }
      });
    }
  });
}

static void grUpdateSources(void) {
  gConfiguration++;
  NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
  BOOL apple = [defaults boolForKey:grUseApple] && grHasPhotos();
  if (apple != gWatch.apple) {
    if (apple)
      [PHPhotoLibrary.sharedPhotoLibrary registerChangeObserver:gWatch];
    else
      [PHPhotoLibrary.sharedPhotoLibrary unregisterChangeObserver:gWatch];
    gWatch.apple = apple;
  }
  if (gFiles) {
    FSEventStreamStop(gFiles);
    FSEventStreamInvalidate(gFiles);
    FSEventStreamRelease(gFiles);
    gFiles = NULL;
  }
  NSMutableArray *roots = [NSMutableArray new], *paths = [NSMutableArray new];
  for (NSDictionary *link in [defaults arrayForKey:grLinksKey]) {
    NSURL *url = grResolve(link);
    if (!url)
      continue;
    [roots addObject:@{@"url" : url, @"google" : link[@"google"]}];
    [paths addObject:url.path];
  }
  gRoots = roots;
  if (paths.count) {
    gFiles =
        FSEventStreamCreate(NULL, grChanged, NULL, (__bridge CFArrayRef)paths, kFSEventStreamEventIdSinceNow,
                            0.5, kFSEventStreamCreateFlagWatchRoot | kFSEventStreamCreateFlagIgnoreSelf);
    if (gFiles) {
      FSEventStreamSetDispatchQueue(gFiles, dispatch_get_main_queue());
      FSEventStreamStart(gFiles);
    }
  }
  if (gState < 2) {
    gState = 0;
    pushAsync((GrEvent){EvLib});
  }
  grScan();
}

#include "connect.m"
static void grStartSources(void) {
  gWatch = [GRWatch new];
  NSNotificationCenter *ws = NSWorkspace.sharedWorkspace.notificationCenter;
  for (NSNotificationName note in @[ NSWorkspaceDidMountNotification, NSWorkspaceDidUnmountNotification ])
    [ws addObserver:gWatch selector:@selector(mounted:) name:note object:nil];
  [NSNotificationCenter.defaultCenter addObserver:gWatch
                                         selector:@selector(active:)
                                             name:NSApplicationDidBecomeActiveNotification
                                           object:nil];
  if ([NSUserDefaults.standardUserDefaults boolForKey:grDidSetup])
    grUpdateSources();
  else {
    gState = 1;
    push((GrEvent){EvLib});
    gr_settings();
  }
}
