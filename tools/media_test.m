// Exercise the real window event route and media queue with synthetic assets.
// Never initialize the Photos library or display a window.
#import "../native/bridge.m"
#include <assert.h>
@interface FakeManager : NSObject
@property NSUInteger local, remote, cancellations;
@property CGSize target;
@property CGSize localTarget;
@property PHImageRequestOptionsDeliveryMode delivery;
@end
@implementation FakeManager
- (PHImageRequestID)requestImageForAsset:(id)asset
                              targetSize:(CGSize)size
                             contentMode:(PHImageContentMode)mode
                                 options:(PHImageRequestOptions *)options
                           resultHandler:(void (^)(NSImage *, NSDictionary *))result {
  if (options.networkAccessAllowed) {
    self.target = size;
    self.remote++;
  } else {
    self.localTarget = size;
    self.delivery = options.deliveryMode;
    self.local++;
  }
  return (PHImageRequestID)(self.local + self.remote);
}
- (void)cancelImageRequest:(PHImageRequestID)request {
  self.cancellations++;
}
@end
@interface OfflineAsset : NSObject
@end
@implementation OfflineAsset
- (BOOL)isKindOfClass:(Class)c { return c == PHAsset.class || [super isKindOfClass:c]; }
- (NSString *)localIdentifier { return @"offline"; }
@end

static void testOverview(void) {
  assert(overviewEdge(16384) == 64 && overviewEdge(16385) == 32);
  assert(overviewEdge(65536) == 32 && overviewEdge(65537) == 16);
  assert(overviewEdge(262144) == 16 && overviewEdge(262145) == 8);
  gOverviewEdge = overviewEdge(1000000);
  assert(overviewBytes() == 256 && fitsOverview(999999));
  assert(!fitsOverview(1048576) && !fitsOverview(UINT32_MAX));
  gOverviewEdge = 64;
  // Simulate a local cache miss. A second, network-enabled pass would
  // silently start downloading the entire collection.
  FakeManager *manager = [FakeManager new];
  gIM = (id)manager;
  gAssets = [@[ [OfflineAsset new] ] mutableCopy];
  gRows = [NSMutableData dataWithLength:sizeof(GrAsset)];
  gThumbQ = dispatch_queue_create("test.overview", DISPATCH_QUEUE_SERIAL);
  buildThumbs();
  dispatch_sync(gThumbQ, ^{});
  assert(manager.local == 1 && manager.remote == 0 && !(row(0)->flags & FThumb));
  puts("Offline index made no iCloud requests. Million-item overview uses 256 bytes per tile.");
}
static NSEvent *arrow(NSEventType type, BOOL repeat) {
  return [NSEvent keyEventWithType:type
                          location:NSZeroPoint
                     modifierFlags:0
                         timestamp:0
                      windowNumber:gWin.windowNumber
                           context:nil
                        characters:@"\uf703"
       charactersIgnoringModifiers:@"\uf703"
                         isARepeat:repeat
                           keyCode:124];
}
static void testMagnet(void) {
  gDev_ = YES;
  gAssets = [@[ @"bay", @"peak", @"lake" ] mutableCopy];
  GrPrint prints[] = {{1, 1, -1, -1}, {0, 0, .27, .3}};
  const uint8_t *key = (const uint8_t *)"test";
  gr_board_store(1, key, 4, prints, 2);
  gr_board_store(3, (const uint8_t *)"pins", 4, prints, 2);
  [gAssets exchangeObjectAtIndex:0 withObjectAtIndex:2];
  GrPrint actual[] = {{2, 0, -1, -1}, {1, 1, -1, -1}};
  gr_board_store(0, key, 4, actual, 2);
  assert(actual[0].id == 1 && actual[1].id == 2 && fabs(actual[1].x - .27) < .0001);
  uint32_t pins[6] = {};
  assert(gr_board_pins(pins, 6) == 2 && pins[0] == 1 && pins[1] == 2);
  [gAssets removeLastObject];
  assert(gr_board_pins(pins, 6) == 1 && pins[0] == 1);
  gr_board_store(2, key, 4, actual, 2);
  assert(!boardRead(@"magnet.v1.test"));
  gr_board_page(16);
  assert(gr_board_page(0) == 16);
  // Two items can use the same local picture in a sample.
  gAssets = [@[ @"bay", @"bay", @"peak" ] mutableCopy];
  gRows = [NSMutableData dataWithLength:3 * sizeof(GrAsset)];
  GrPrint duplicate = {1, 0, .3, .7};
  gr_board_store(3, (const uint8_t *)"pins", 4, &duplicate, 1);
  assert(gr_board_pins(pins, 6) == 1 && pins[0] == 1);
  gr_board_store(1, key, 4, &duplicate, 1);
  GrPrint twins[] = {{0, 1, -1, -1}, {1, 0, -1, -1}};
  gr_board_store(0, key, 4, twins, 2);
  assert(twins[1].id == 1 && fabs(twins[1].y - .7) < .0001 && twins[0].x == -1);
  gRows = nil;
  sampleBoard = nil;
  gDev_ = NO;
  gAssets = nil;
}

int main(void) {
  @autoreleasepool {
    [NSApplication sharedApplication];
    testMagnet();
    gQL = [NSLock new];
    gWin = [[GrWin alloc] initWithContentRect:NSMakeRect(0, 0, 200, 120)
                                    styleMask:NSWindowStyleMaskBorderless
                                      backing:NSBackingStoreBuffered
                                        defer:YES];
    [gWin sendEvent:arrow(NSEventTypeKeyDown, NO)];
    [gWin sendEvent:arrow(NSEventTypeKeyDown, YES)];
    [gWin sendEvent:arrow(NSEventTypeKeyUp, NO)];
    assert(gW == 2 && gQ[0].kind == EvKey && gQ[1].kind == 21 && gQ[1].a == 124);
    [[GrApp new] showMagnet:nil];
    assert(gW == 3 && gQ[2].kind == EvKey && gQ[2].mods == 2 && gQ[2].a == 18);
    testOverview();

    FakeManager *manager = [FakeManager new];
    gIM = (id)manager;
    gAssets = [@[ @0, @1, @2, @3 ] mutableCopy];
    gRows = [NSMutableData dataWithLength:4 * sizeof(GrAsset)];
    for (int i = 0; i < 4; ++i) {
      row(i)->w = 4032;
      row(i)->h = 3024;
    }
    gr_viewport(2208, 1060);
    assert(screenEdge(0) == 1536);
    row(1)->w = 3024;
    row(1)->h = 4032;
    assert(screenEdge(1) == 1280);
    gr_viewport(3840, 2160);
    assert(screenEdge(0) >= 2880 && screenEdge(0) < 4032);
    gr_viewport(2208, 1060);
    gr_nearby(0, 2);
    flushMedia();
    assert(manager.local == 2 && manager.remote == 0);
    assert(manager.localTarget.width == 1024 && manager.delivery == PHImageRequestOptionsDeliveryModeHighQualityFormat);
    GrMedia *stale = windowJobs[@0];
    GrMedia *missing = windowJobs[@2];
    finishImage(missing, nil);
    assert(!missing->requested && manager.remote == 0);
    gr_big(2, 1);
    gr_nearby(1, 3);
    flushMedia();
    assert(front == missing && manager.remote == 1 && windowJobs.count == 3);
    assert(stale->cancelled && manager.cancellations);
    assert(manager.target.width == 1536 && !front->full);
    gr_clear_media();
    flushMedia();
    assert(!front && windowJobs.count == 0 && missing->cancelled);
    gr_quick(3, 2);
    flushMedia();
    assert(manager.remote == 1 && !front->requested && front->posterStarted);
    gr_clear_media();
    uint32_t ids[] = {0, 1, 2, 3};
    gr_prefetch(ids, 4);
    flushMedia();
    assert(warmPhotos.count == 4);
    assert(windowJobs[@0]->requested && windowJobs[@1]->requested && !windowJobs[@2]->requested);
    finishImage(windowJobs[@0], nil);
    assert(windowJobs[@2]->requested && manager.remote == 1);
    gr_quick(1, 1);
    flushMedia();
    finishImage(front, nil);
    assert(manager.remote == 1); // a local miss while scanning must stay offline
    gr_big(1, 1);
    flushMedia();
    assert(manager.remote == 2 && manager.target.width == 1280);
    gDev = MTLCreateSystemDefaultDevice();
    id<MTLTexture> fit = tex(960, 1280, 0, MTLPixelFormatBGRA8Unorm, YES);
    finishImage(front, fit);
    assert(sharp(front) && !front->full && !finalBig[1]);
    assert(gr_big(1, 2) == 1 && gBig[2] == fit);
    gr_detail(1);
    flushMedia();
    assert(manager.remote == 3 && CGSizeEqualToSize(manager.target, PHImageManagerMaximumSize));
    assert(front->texture == fit);
    id<MTLTexture> detail = tex(3024, 4032, 0, MTLPixelFormatBGRA8Unorm, YES);
    finishImage(front, detail);
    publish(front, fit, NO);
    assert(gBig[2] == detail && finalBig[2]);
    gr_big(0, 0);
    flushMedia();
    assert(windowJobs[@1]->texture == fit && !windowJobs[@1]->full);
    releaseUnusedSlots(1 << 2);
    assert(gBig[2] == detail);
    releaseUnusedSlots(0);
    assert(gBig[2] == emptyBig && readyBig[2] == UINT32_MAX);
    photoBudget = 1;
    gr_prefetch(ids, 4);
    flushMedia();
    assert(warmPhotos.count == 0 && windowJobs.count == 1);
    gr_clear_media();
    flushMedia();
    photoBudget = 128ull << 20;
    NSUInteger requests = manager.remote;
    // An optimized library has a 1024px copy but the next size needs iCloud.
    // Load previews before refinements. Never request a remote neighbor.
    gr_prefetch(ids, 3);
    flushMedia();
    GrMedia *portrait = windowJobs[@1];
    id<MTLTexture> preview = tex(768, 1024, 0, MTLPixelFormatBGRA8Unorm, YES);
    finishImage(portrait, preview);
    assert(windowJobs[@2]->requested && !portrait->requested);
    finishImage(windowJobs[@0], nil);
    assert(portrait->requested && portrait->attempted == 1280 && manager.remote == requests);
    finishImage(portrait, nil);
    assert(gr_big(1, 3) == 2 && gBig[3] == preview);
    flushMedia();
    assert(manager.remote == requests + 1 && manager.target.width == 1280);
    gr_big(0, 3);
    flushMedia();
    assert(portrait->cancelled && windowJobs[@1]->texture == preview);
    finishImage(portrait, detail);
    assert(gr_quick(1, 3) == 2 && gBig[3] == preview);
    requests = manager.remote;
    flushMedia();
    assert(manager.remote == requests && !front->requested);
    assert(gr_big(1, 3) == 2);
    flushMedia();
    finishImage(front, fit);
    assert(gr_big(1, 3) == 1 && gBig[3] == fit && !front->full);
    flushMedia();
    assert(!front->requested && manager.remote == requests + 1);
    puts("Window keys, display sizing, local preloads, burst previews, zoom, cancellation and budget passed");
  }
}
