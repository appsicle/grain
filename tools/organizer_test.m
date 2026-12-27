// Compile the native organizer with a hard stop in place of the real Photos library.
#import <AppKit/AppKit.h>
#import <Photos/Photos.h>
#import <AVKit/AVKit.h>
#import "../native/bridge.h"
#include <assert.h>
#include <stdatomic.h>
@interface NoLibrary : NSObject
+ (PHPhotoLibrary *)sharedPhotoLibrary;
@end
@implementation NoLibrary
+ (PHPhotoLibrary *)sharedPhotoLibrary {
  abort();
}
@end
@interface ReadOnly : NSObject
- (BOOL)canPerformEditOperation:(NSInteger)op;
@end
@implementation ReadOnly
- (BOOL)canPerformEditOperation:(NSInteger)op {
  return NO;
}
@end

static BOOL gDev_, trace;
static NSArray *gAssets;
static NSView *gView;
static NSWindow *gWin;
static PHImageManager *gIM;
static dispatch_queue_t gLoadQ;
static GrEvent last;
enum { EvDeleted = 14 };
static void push(GrEvent e) { last = e; }
static void pushAsync(GrEvent e) { push(e); }
static void wake(void) {}
static NSString *idOf(uint32_t i) { abort(); }
static BOOL grHasPhotos(void) { abort(); }
static BOOL grReviewGoogle(uint32_t op, const uint32_t *ix, size_t n, BOOL cleanup) { return NO; }
#define PHPhotoLibrary NoLibrary
#include "../native/organizer.m"
#undef PHPhotoLibrary

static void expect(uint32_t op, uint32_t status) {
  uint32_t index = 0;
  last = (GrEvent){0};
  gr_bulk(op, &index, 1);
  dispatch_sync(gLoadQ, ^{
                });
  assert(last.kind == 17 && last.mods == op && last.a == status);
}

int main(void) {
  @autoreleasepool {
    unsetenv("GRAIN_SCRIPT");
    unsetenv("GRAIN_BENCH");
    gLoadQ = dispatch_queue_create("test", DISPATCH_QUEUE_SERIAL);
    ReadOnly *blocked = [ReadOnly new];
    gAssets = @[ blocked ];
    currentAlbum = (id)blocked;
    expect(2, 5);
    expect(3, 5);
    expect(5, 5);
    expect(6, 5);
    confirmDelete(gAssets, YES);
    dispatch_sync(gLoadQ, ^{
                  });
    assert(last.kind == EvDeleted && last.a == 0 && last.b == 3);
    gDev_ = YES;
    expect(5, 3);
    uint32_t indices[] = {0, 1};
    gr_bulk(5, indices, 2);
    assert(last.kind == 17 && last.mods == 5 && last.a == 2);
    puts("7 edit guards passed");
  }
}
