#import <AVFoundation/AVFoundation.h>
#import <AppKit/AppKit.h>
#import <CoreText/CoreText.h>
#import <ImageIO/ImageIO.h>
#import <Metal/Metal.h>
#import <Photos/Photos.h>
#import <QuartzCore/QuartzCore.h>
#import <Vision/Vision.h>
#include <mach/mach_time.h>
#include <stdatomic.h>
#include "bridge.h"
#include "updates.m"

// ---------- events
#define QN 4096
static GrEvent gQ[QN];
static _Atomic uint32_t gW, gR;
static NSLock *gQL;
static void wake(void) {
  NSEvent *e = [NSEvent otherEventWithType:NSEventTypeApplicationDefined
                                  location:NSZeroPoint
                             modifierFlags:0
                                 timestamp:0
                              windowNumber:0
                                   context:nil
                                   subtype:0
                                     data1:0
                                     data2:0];
  [NSApp postEvent:e atStart:NO];
}
static void push(GrEvent e) {
  [gQL lock];
  uint32_t w = gW;
  if (w - gR < QN) {
    gQ[w % QN] = e;
    gW = w + 1;
  }
  [gQL unlock];
}
static void pushAsync(GrEvent e) {
  push(e);
  dispatch_async(dispatch_get_main_queue(), ^{
    wake();
  });
}
enum {
  EvMove = 1,
  EvDown,
  EvUp,
  EvScroll,
  EvPinch,
  EvKey,
  EvChar,
  EvResize,
  EvMid,
  EvBig,
  EvLib,
  EvQuit,
  EvIndex,
  EvDeleted
};

// ---------- window
@interface GrWin : NSWindow
@end
@implementation GrWin
// Intercept arrows at the window so native video controls cannot seek
// instead of navigating the current results. Never intercept a modal sheet.
- (void)sendEvent:(NSEvent *)e {
  if (!self.attachedSheet && (e.type == NSEventTypeKeyDown || e.type == NSEventTypeKeyUp) &&
      e.keyCode >= 123 && e.keyCode <= 126 && (e.type == NSEventTypeKeyUp ||
      !(e.modifierFlags & (NSEventModifierFlagCommand | NSEventModifierFlagControl | NSEventModifierFlagOption)))) {
    if (e.type == NSEventTypeKeyUp) push((GrEvent){21,0,e.keyCode});
    else if (!e.isARepeat) push((GrEvent){EvKey,0,e.keyCode});
    return;
  }
  [super sendEvent:e];
}
- (void)resignKeyWindow {
  push((GrEvent){21});
  [super resignKeyWindow];
}

- (BOOL)canBecomeKeyWindow {
  return YES;
}
- (BOOL)canBecomeMainWindow {
  return YES;
}
@end
@interface GrView : NSView <NSTextInputClient>
@end
static GrWin *gWin;
static GrView *gView;
static CAMetalLayer *gLayer;
static BOOL gGrip, gMagnet;
void gr_window(uint32_t op);
static id<MTLDevice> gDev;
static id<MTLCommandQueue> gCQ;
static id<MTLRenderPipelineState> gPSO, gGridPSO, gTilePSO;
static id<MTLTexture> gHi, gSmall, gMid, gGlyph, gArt[8], gBig[4], emptyBig;
static uint32_t gOverviewEdge = 64;
static CGColorSpaceRef gCS;
static NSString *gRes;
static NSString *gData;
static double gStart, gLast;
static float gCpu;
static _Atomic float gGpu;
static uint32_t gFrames;
static double gBusy0;
static id<CAMetalDrawable> readyDrawable;
static dispatch_semaphore_t gSem;
static id<MTLBuffer> gBuf[3], glyphBuffer;
static uint32_t gBufI;
static double now(void) {
  static mach_timebase_info_data_t t;
  if (!t.denom)
    mach_timebase_info(&t);
  return mach_absolute_time() * (double)t.numer / t.denom / 1e9;
}
#include "profile.h"
#include "media_trace.h"
static uint32_t mods(NSEvent *e) {
  NSEventModifierFlags f = e.modifierFlags;
  return (f & NSEventModifierFlagShift ? 1 : 0) | (f & NSEventModifierFlagCommand ? 2 : 0) |
         (f & NSEventModifierFlagOption ? 4 : 0) | (f & NSEventModifierFlagControl ? 8 : 0);
}
@implementation GrView
- (BOOL)isFlipped {
  return YES;
}
- (BOOL)acceptsFirstResponder {
  return YES;
}
- (BOOL)acceptsFirstMouse:(NSEvent *)e {
  return YES;
}
- (BOOL)wantsUpdateLayer {
  return YES;
}
- (CALayer *)makeBackingLayer {
  return gLayer;
}
- (void)at:(NSEvent *)e kind:(uint32_t)k dx:(float)dx dy:(float)dy a:(uint32_t)a {
  NSPoint p = [self convertPoint:e.locationInWindow fromView:nil];
  push((GrEvent){k, mods(e), a, 0, p.x, p.y, dx, dy});
}
- (void)updateTrackingAreas {
  for (NSTrackingArea *t in self.trackingAreas)
    [self removeTrackingArea:t];
  [self addTrackingArea:[[NSTrackingArea alloc]
                            initWithRect:self.bounds
                                 options:NSTrackingMouseMoved | NSTrackingMouseEnteredAndExited |
                                         NSTrackingActiveAlways | NSTrackingInVisibleRect
                                   owner:self
                                userInfo:nil]];
}
- (void)mouseMoved:(NSEvent *)e {
  [self at:e kind:EvMove dx:e.deltaX dy:e.deltaY a:0];
}
- (void)mouseDragged:(NSEvent *)e {
  [self at:e kind:EvMove dx:e.deltaX dy:e.deltaY a:1];
}
- (void)mouseExited:(NSEvent *)e {
  push((GrEvent){EvMove, 0, 2, 0, -999, -999, 0, 0});
}
- (void)rightMouseDown:(NSEvent *)e {
  if (gMagnet)
    [self at:e kind:22 dx:0 dy:0 a:1];
  else
    [super rightMouseDown:e];
}
- (void)mouseDown:(NSEvent *)e {
  if (gGrip) {
    [self at:e kind:EvMove dx:0 dy:0 a:0];
    if (e.clickCount == 2)
      gr_window(2);
    else
      [gWin performWindowDragWithEvent:e];
    return;
  }
  [self at:e kind:EvDown dx:0 dy:0 a:(uint32_t)e.clickCount];
}
- (void)mouseUp:(NSEvent *)e {
  [self at:e kind:EvUp dx:0 dy:0 a:(uint32_t)e.clickCount];
}
- (void)scrollWheel:(NSEvent *)e {
  float k = e.hasPreciseScrollingDeltas ? 1 : 12;
  [self at:e
      kind:EvScroll
        dx:e.scrollingDeltaX * k
        dy:e.scrollingDeltaY * k
         a:e.momentumPhase != NSEventPhaseNone];
}
- (void)magnifyWithEvent:(NSEvent *)e {
  [self at:e kind:EvPinch dx:e.magnification dy:0 a:(uint32_t)e.phase];
}
- (void)smartMagnifyWithEvent:(NSEvent *)e {
  [self at:e kind:EvPinch dx:0 dy:1 a:0];
}
- (void)keyDown:(NSEvent *)e {
  push((GrEvent){EvKey, mods(e), e.keyCode, e.isARepeat, 0, 0, 0, 0});
  if (!(e.modifierFlags & (NSEventModifierFlagCommand | NSEventModifierFlagControl)))
    [self interpretKeyEvents:@[ e ]];
}
- (void)doCommandBySelector:(SEL)s {
}
- (void)insertText:(id)t replacementRange:(NSRange)r {
  NSString *s = [t isKindOfClass:NSAttributedString.class] ? [t string] : t;
  [s enumerateSubstringsInRange:NSMakeRange(0, s.length)
                        options:NSStringEnumerationByComposedCharacterSequences
                     usingBlock:^(NSString *c, NSRange a, NSRange b, BOOL *q) {
                       UTF32Char u = 0;
                       [c getBytes:&u
                                maxLength:4
                               usedLength:NULL
                                 encoding:NSUTF32LittleEndianStringEncoding
                                  options:0
                                    range:NSMakeRange(0, c.length)
                           remainingRange:NULL];
                       if (u >= 32 && u < 0xF700)
                         push((GrEvent){EvChar, 0, u, 0, 0, 0, 0, 0});
                     }];
}
- (void)setMarkedText:(id)s selectedRange:(NSRange)a replacementRange:(NSRange)b {
}
- (void)unmarkText {
}
- (NSRange)selectedRange {
  return NSMakeRange(NSNotFound, 0);
}
- (NSRange)markedRange {
  return NSMakeRange(NSNotFound, 0);
}
- (BOOL)hasMarkedText {
  return NO;
}
- (NSAttributedString *)attributedSubstringForProposedRange:(NSRange)r actualRange:(NSRangePointer)a {
  return nil;
}
- (NSArray *)validAttributesForMarkedText {
  return @[];
}
- (NSRect)firstRectForCharacterRange:(NSRange)r actualRange:(NSRangePointer)a {
  return NSZeroRect;
}
- (NSUInteger)characterIndexForPoint:(NSPoint)p {
  return 0;
}
- (void)setFrameSize:(NSSize)s {
  [super setFrameSize:s];
  CGFloat k = self.window.backingScaleFactor ?: 2;
  gLayer.contentsScale = k;
  gLayer.drawableSize = CGSizeMake(s.width * k, s.height * k);
  push((GrEvent){EvResize});
}
- (void)viewDidChangeBackingProperties {
  [self setFrameSize:self.frame.size];
}
- (BOOL)isAccessibilityElement {
  return YES;
}
- (NSAccessibilityRole)accessibilityRole {
  return NSAccessibilityGroupRole;
}
- (NSString *)accessibilityLabel {
  return @"Grain photo library";
}
@end
void gr_settings(void);
static void grGoogleLibrary(void);
@interface GrApp : NSObject <NSApplicationDelegate>
@end
@implementation GrApp
- (void)showSources:(id)sender {gr_settings();}
- (void)showGoogle:(id)sender {grGoogleLibrary();}
- (void)showMagnet:(id)sender {
  push((GrEvent){EvKey, 2, 18}); // Command-1
  wake();
}
- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)a {
  push((GrEvent){EvQuit});
  wake();
  return NSTerminateCancel;
}
- (BOOL)applicationShouldHandleReopen:(NSApplication *)a hasVisibleWindows:(BOOL)v {
  [gWin deminiaturize:nil];
  [gWin makeKeyAndOrderFront:nil];
  return YES;
}
@end
static GrApp *gApp;

static id<MTLTexture> tex(uint32_t w, uint32_t h, uint32_t layers, MTLPixelFormat f, BOOL mip) {
  MTLTextureDescriptor *d = [MTLTextureDescriptor new];
  d.textureType = layers ? MTLTextureType2DArray : MTLTextureType2D;
  d.pixelFormat = f;
  d.width = w;
  d.height = h;
  d.arrayLength = layers ? layers : 1;
  d.mipmapLevelCount = mip ? 1 + (uint32_t)floor(log2(MAX(w, h))) : 1;
  d.usage = MTLTextureUsageShaderRead;
  d.storageMode = MTLStorageModeShared;
  return [gDev newTextureWithDescriptor:d];
}
static id<MTLTexture> sheet(uint32_t layers) {
  MTLTextureDescriptor *d = [MTLTextureDescriptor new];
  d.textureType = MTLTextureType2DArray;
  d.pixelFormat = MTLPixelFormatBGRA8Unorm;
  d.width = d.height = 4096;
  d.arrayLength = layers;
  d.mipmapLevelCount = 4;
  d.usage = MTLTextureUsageShaderRead;
  d.storageMode = MTLStorageModeShared;
  return [gDev newTextureWithDescriptor:d];
}
static void halveCell(uint8_t *px, uint32_t s) {
  for (uint32_t j = 0; j < s / 2; j++)
    for (uint32_t i = 0; i < s / 2; i++)
      for (int c = 0; c < 4; c++) {
        const uint8_t *p = px + (j * 2 * s + i * 2) * 4 + c;
        px[(j * (s / 2) + i) * 4 + c] = (p[0] + p[4] + p[s * 4] + p[s * 4 + 4] + 2) >> 2;
      }
}
// Writes a square picture and its three half-size copies into a sheet. Destroys `px`.
static void putCell(id<MTLTexture> t, uint32_t res, uint32_t slot, uint8_t *px) {
  uint32_t n = 4096 / res, z = slot / (n * n), x = slot % n, y = slot / n % n;
  for (uint32_t l = 0, s = res; l < 4; l++, s /= 2) {
    [t replaceRegion:MTLRegionMake2D(x * s, y * s, s, s)
          mipmapLevel:l
                slice:z
            withBytes:px
          bytesPerRow:s * 4
        bytesPerImage:s * s * 4];
    if (l < 3) halveCell(px, s);
  }
}
static void mips(id<MTLTexture> t) {
  if (t.mipmapLevelCount < 2)
    return;
  id<MTLCommandBuffer> c = [gCQ commandBuffer];
  id<MTLBlitCommandEncoder> b = [c blitCommandEncoder];
  [b generateMipmapsForTexture:t];
  [b endEncoding];
  [c commit];
}
static CGContextRef bmp(uint32_t w, uint32_t h, void *px) {
  return CGBitmapContextCreate(px, w, h, 8, w * 4, gCS,
                               kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
}
static id<MTLTexture> imageTexture(CGImageRef im, uint32_t cap, BOOL raw) {
  double k = MIN(1.0, (double)cap / MAX(CGImageGetWidth(im), CGImageGetHeight(im)));
  uint32_t w = MAX(1, CGImageGetWidth(im) * k), h = MAX(1, CGImageGetHeight(im) * k);
  void *px = calloc(w * 4, h);
  CGContextRef c;
  if (raw) {
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    c = CGBitmapContextCreate(px, w, h, 8, w * 4, space,
                              kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    CGColorSpaceRelease(space);
  } else
    c = bmp(w, h, px);
  CGContextSetInterpolationQuality(c, kCGInterpolationHigh);
  CGContextDrawImage(c, CGRectMake(0, 0, w, h), im);
  id<MTLTexture> t = tex(w, h, 0, MTLPixelFormatBGRA8Unorm, YES);
  [t replaceRegion:MTLRegionMake2D(0, 0, w, h) mipmapLevel:0 withBytes:px bytesPerRow:w * 4];
  CGContextRelease(c);
  free(px);
  mips(t);
  return t;
}
static id<MTLTexture> texFromImage(CGImageRef im, uint32_t cap) { return imageTexture(im, cap, NO); }
static CGImageRef loadImage(NSString *p, uint32_t maxpx) {
  CGImageSourceRef s = CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:p], NULL);
  if (!s)
    return NULL;
  CGImageRef im = maxpx ? CGImageSourceCreateThumbnailAtIndex(
                              s, 0, (__bridge CFDictionaryRef) @{
                                (id)kCGImageSourceCreateThumbnailFromImageAlways : @YES,
                                (id)kCGImageSourceCreateThumbnailWithTransform : @YES,
                                (id)kCGImageSourceThumbnailMaxPixelSize : @(maxpx)
                              })
                        : CGImageSourceCreateImageAtIndex(s, 0, NULL);
  CFRelease(s);
  return im;
}

uint32_t gr_open(float w, float h) {
  @autoreleasepool {
    trace = getenv("GRAIN_TRACE") != NULL;
    gQL = [NSLock new];
    gStart = now();
    gLast = gBusy0 = gStart;
    gSem = dispatch_semaphore_create(3);
    gCS = CGColorSpaceCreateWithName(kCGColorSpaceDisplayP3);
    gRes = NSBundle.mainBundle.resourcePath;
    if (![NSFileManager.defaultManager fileExistsAtPath:[gRes stringByAppendingPathComponent:@"grain.metal"]])
      gRes = [NSFileManager.defaultManager.currentDirectoryPath stringByAppendingPathComponent:@"assets"];
    gData =
        [NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject
            stringByAppendingPathComponent:@"Grain"];
    [NSFileManager.defaultManager createDirectoryAtPath:gData
                            withIntermediateDirectories:YES
                                             attributes:@{
                                               NSFilePosixPermissions : @0700
                                             }
                                                  error:nil];
    [NSApplication sharedApplication];
    (void)NSCursor.closedHandCursor;
    (void)NSCursor.pointingHandCursor;
    NSApp.activationPolicy = NSApplicationActivationPolicyRegular;
    gApp = [GrApp new];
    NSApp.delegate = gApp;
    NSMenu *bar = [NSMenu new], *m = [NSMenu new];
    NSMenuItem *i = [NSMenuItem new];
    [bar addItem:i];
    [m addItemWithTitle:@"About Grain" action:@selector(orderFrontStandardAboutPanel:) keyEquivalent:@""];
    grUpdates = [GRUpdates new];
    [grUpdates installInMenu:m];
    [m addItemWithTitle:@"Sources…" action:@selector(showSources:) keyEquivalent:@","].target = gApp;
    [m addItem:NSMenuItem.separatorItem];
    [m addItemWithTitle:@"Hide Grain" action:@selector(hide:) keyEquivalent:@"h"];
    [m addItemWithTitle:@"Quit Grain" action:@selector(terminate:) keyEquivalent:@"q"];
    i.submenu = m;
    NSMenuItem *viewItem = [NSMenuItem new];
    [bar addItem:viewItem];
    NSMenu *viewMenu = [[NSMenu alloc] initWithTitle:@"View"];
    [viewMenu addItemWithTitle:@"Show Magnet" action:@selector(showMagnet:) keyEquivalent:@"1"].target = gApp;
    [viewMenu addItemWithTitle:@"Open Google Photos ↗" action:@selector(showGoogle:) keyEquivalent:@""].target = gApp;
    viewItem.submenu = viewMenu;
    NSMenuItem *wi = [NSMenuItem new];
    [bar addItem:wi];
    NSMenu *wm = [[NSMenu alloc] initWithTitle:@"Window"];
    [wm addItemWithTitle:@"Minimize" action:@selector(performMiniaturize:) keyEquivalent:@"m"];
    wi.submenu = wm;
    NSApp.mainMenu = bar;
    gDev = MTLCreateSystemDefaultDevice();
    if (!gDev)
      return 0;
    gCQ = [gDev newCommandQueue];
    NSError *er = nil;
    NSString *src = [NSString stringWithContentsOfFile:[gRes stringByAppendingPathComponent:@"grain.metal"]
                                              encoding:NSUTF8StringEncoding
                                                 error:&er];
    id<MTLLibrary> lib = src ? [gDev newLibraryWithSource:src options:nil error:&er] : nil;
    if (!lib) {
      NSLog(@"shader: %@", er);
      return 0;
    }
    MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
    d.vertexFunction = [lib newFunctionWithName:@"vs"];
    d.fragmentFunction = [lib newFunctionWithName:@"fs"];
    MTLRenderPipelineColorAttachmentDescriptor *c = d.colorAttachments[0];
    c.pixelFormat = MTLPixelFormatBGRA8Unorm;
    c.blendingEnabled = YES;
    c.sourceRGBBlendFactor = MTLBlendFactorOne;
    c.sourceAlphaBlendFactor = MTLBlendFactorOne;
    c.destinationRGBBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
    c.destinationAlphaBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
    gPSO = [gDev newRenderPipelineStateWithDescriptor:d error:&er];
    if (!gPSO) {
      NSLog(@"pipeline: %@", er);
      return 0;
    }
    d.fragmentFunction = [lib newFunctionWithName:@"gridFS"];
    gGridPSO = [gDev newRenderPipelineStateWithDescriptor:d error:&er];
    d.fragmentFunction = [lib newFunctionWithName:@"tileFS"];
    gTilePSO = [gDev newRenderPipelineStateWithDescriptor:d error:&er];
    if (!gGridPSO || !gTilePSO) {
      NSLog(@"strip shader: %@", er);
      return 0;
    }
    gLayer = [CAMetalLayer layer];
    gLayer.device = gDev;
    gLayer.pixelFormat = MTLPixelFormatBGRA8Unorm;
    gLayer.opaque = NO;
    gLayer.colorspace = gCS;
    gLayer.framebufferOnly = YES;
    gLayer.maximumDrawableCount = 2;
    gLayer.contentsGravity = kCAGravityTopLeft;
    NSRect vis = NSScreen.mainScreen.visibleFrame;
    w = MIN(w, vis.size.width - 20);
    h = MIN(h, vis.size.height - 20);
    int sampleWidth, sampleHeight;
    BOOL sampleSize = getenv("GRAIN_DEV") && getenv("GRAIN_SHOT") && getenv("GRAIN_SIZE") &&
        sscanf(getenv("GRAIN_SIZE"), "%dx%d", &sampleWidth, &sampleHeight) == 2;
    if (sampleSize) {
      w = MIN(2400, MAX(860, sampleWidth));
      h = MIN(1600, MAX(600, sampleHeight));
    }
    gWin = [[GrWin alloc] initWithContentRect:NSMakeRect(0, 0, w, h)
                                    styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskResizable |
                                              NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskClosable
                                      backing:NSBackingStoreBuffered
                                        defer:NO];
    gWin.opaque = NO;
    gWin.backgroundColor = NSColor.clearColor;
    gWin.hasShadow = YES;
    gWin.title = @"Grain";
    gWin.minSize = NSMakeSize(860, 600);
    gWin.releasedWhenClosed = NO;
    gWin.collectionBehavior = NSWindowCollectionBehaviorFullScreenAuxiliary;
    gView = [[GrView alloc] initWithFrame:NSMakeRect(0, 0, w, h)];
    gView.wantsLayer = YES;
    gView.layerContentsRedrawPolicy = NSViewLayerContentsRedrawNever;
    gWin.contentView = gView;
    [gWin makeFirstResponder:gView];
    [gView setFrameSize:NSMakeSize(w, h)];
    [gWin center];
    if (!sampleSize)
      [gWin setFrameAutosaveName:(getenv("GRAIN_DEV") ? @"grain-test" : @"grain")];
    gSmall = sheet(2);
    gMid = sheet(4);
    gHi = sheet(2);
    glyphBuffer = [gDev newBufferWithLength:2048 * 2048 options:MTLResourceStorageModeShared];
    MTLTextureDescriptor *atlas =
        [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatR8Unorm
                                                           width:2048
                                                          height:2048
                                                       mipmapped:NO];
    atlas.usage = MTLTextureUsageShaderRead;
    atlas.storageMode = MTLStorageModeShared;
    gGlyph = [glyphBuffer newTextureWithDescriptor:atlas offset:0 bytesPerRow:2048];
    id<MTLTexture> one = tex(4, 4, 0, MTLPixelFormatBGRA8Unorm, NO);
    for (int k = 0; k < 8; k++)
      gArt[k] = one;
    emptyBig = one;
    for (int k = 0; k < 4; k++)
      gBig[k] = one;
    for (NSString *f in @[ @"Oxanium.ttf" ])
      CTFontManagerRegisterFontsForURL(
          (__bridge CFURLRef)[NSURL fileURLWithPath:[gRes stringByAppendingPathComponent:f]],
          kCTFontManagerScopeProcess, NULL);
    if (!getenv("GRAIN_SHOT")) {
      if (getenv("GRAIN_DEV") && (trace || getenv("GRAIN_BENCH"))) {
        // Keep the real Retina drawable visible to the compositor while the
        // scripted sample runs, without stealing focus or intercepting clicks.
        gWin.ignoresMouseEvents = YES;
        gWin.collectionBehavior =
            NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary;
        gWin.level = NSFloatingWindowLevel;
        gWin.alphaValue = .04;
        gWin.hasShadow = NO;
        [gWin orderFrontRegardless];
      } else {
        [gWin makeKeyAndOrderFront:nil];
        [NSApp activateIgnoringOtherApps:YES];
      }
    }
    [NSApp finishLaunching];
    return 1;
  }
}
// Wait for the next frame. `animate` keeps the display link rate; otherwise sleep until something happens.
uint32_t gr_poll(uint32_t animate, uint32_t restart, GrEvent *ev, size_t cap, GrFrame *f) {
  @autoreleasepool {
    grRestartState = restart;
    gCpu = (float)((now() - gBusy0) * 1000);
    // Wait for the display *before* sampling input, so a redraw uses the
    // freshest pointer position instead of queuing behind two stale frames.
    BOOL active =
        animate == 1 && !getenv("GRAIN_SHOT") && (gWin.occlusionState & NSWindowOcclusionStateVisible);
    if (active)
      readyDrawable = [gLayer nextDrawable];
    // Keep scripted offscreen media runs on a real clock when the display sleeps.
    if (trace && getenv("GRAIN_DEV") && getenv("GRAIN_SHOT") && getenv("GRAIN_MEDIA")) {
      double remaining = 1.0 / 120 - (now() - gLast);
      if (remaining > 0)
        usleep((useconds_t)(remaining * 1000000));
    }
    BOOL idle = animate != 1 && gW == gR;
    NSDate *until = !idle          ? NSDate.distantPast
                    : animate == 2 ? [NSDate dateWithTimeIntervalSinceNow:.3125]
                                   : NSDate.distantFuture;
    NSEvent *e;
    while ((e = [NSApp nextEventMatchingMask:NSEventMaskAny
                                   untilDate:until
                                      inMode:NSDefaultRunLoopMode
                                     dequeue:YES])) {
      [NSApp sendEvent:e];
      until = NSDate.distantPast;
      if (gW - gR >= cap)
        break;
    }
    uint32_t n = 0;
    [gQL lock];
    while (gR != gW && n < cap)
      ev[n++] = gQ[gR++ % QN];
    [gQL unlock];
    double t = now();
    f->dt = idle ? 1.f / 120 : (float)MIN(.05, t - gLast);
    gLast = t;
    f->time = t - gStart;
    f->w = gView.bounds.size.width;
    f->h = gView.bounds.size.height;
    f->scale = gLayer.contentsScale;
    f->focused = gWin.isKeyWindow;
    f->frames = gFrames;
    f->cpu_ms = gCpu;
    f->gpu_ms = gGpu;
    gBusy0 = now();
    return n;
  }
}
static NSString *gShot;
static float gLoupe[4];
void gr_loupe(float x, float y, float r) {
  gLoupe[0] = x;
  gLoupe[1] = y;
  gLoupe[2] = r;
}
static void flushRequests(void);
static void releaseUnusedSlots(uint32_t visible);
void gr_draw(const GrInst *in, size_t n, const uint8_t *mask, size_t count, uint32_t selecting, float bottom) {
  @autoreleasepool {
    if (!n)
      return;
    if (!gShot && !getenv("GRAIN_SHOT") && !(gWin.occlusionState & NSWindowOcclusionStateVisible)) {
      flushRequests();
      readyDrawable = nil;
      if (getenv("GRAIN_DEV") && (trace || getenv("GRAIN_BENCH")) && gFrames > 4) {
        fprintf(stderr, "No visible drawable. Discarding run.\n");
        exit(4);
      }
      usleep(8000);
      return;
    }
    double begin = gBusy0, wait = now();
    dispatch_semaphore_wait(gSem, DISPATCH_TIME_FOREVER);
    wait = now() - wait;
    gBufI = (gBufI + 1) % 3;
    size_t len = n * sizeof(GrInst);
    if (!selecting)
      count = 0;
    if (gBuf[gBufI].length < len + count)
      gBuf[gBufI] = [gDev newBufferWithLength:(len + count) * 3 / 2 + 65536
                                      options:MTLResourceStorageModeShared];
    memcpy(gBuf[gBufI].contents, in, len);
    if (count)
      memcpy((uint8_t *)gBuf[gBufI].contents + len, mask, count);
    float busy = (float)((now() - gBusy0) * 1000);
    id<CAMetalDrawable> dr = nil;
    id<MTLTexture> target;
    if (gShot || getenv("GRAIN_SHOT")) {
      MTLTextureDescriptor *td =
          [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm
                                                             width:gLayer.drawableSize.width
                                                            height:gLayer.drawableSize.height
                                                         mipmapped:NO];
      td.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead;
      td.storageMode = MTLStorageModeShared;
      static id<MTLTexture> off;
      if (!off || off.width != td.width || off.height != td.height)
        off = [gDev newTextureWithDescriptor:td];
      target = off;
    } else {
      dr = readyDrawable;
      readyDrawable = nil;
      if (!dr || dr.texture.width != gLayer.drawableSize.width ||
          dr.texture.height != gLayer.drawableSize.height)
        dr = [gLayer nextDrawable];
      if (!dr) {
        flushRequests();
        dispatch_semaphore_signal(gSem);
        return;
      }
      target = dr.texture;
    }
    wait += now() - (begin + busy / 1000);
    gBusy0 = now() - busy / 1000;
    MTLRenderPassDescriptor *p = [MTLRenderPassDescriptor new];
    p.colorAttachments[0].texture = target;
    p.colorAttachments[0].loadAction = MTLLoadActionClear;
    p.colorAttachments[0].storeAction = MTLStoreActionStore;
    p.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0);
    id<MTLCommandBuffer> cb = [gCQ commandBuffer];
    id<MTLRenderCommandEncoder> r = [cb renderCommandEncoderWithDescriptor:p];
    struct {
      float vx, vy, t, s, l[4];
      uint32_t overviewEdge;
      float bottom;
      uint32_t padding[2];
    } u = {gView.bounds.size.width,
           gView.bounds.size.height,
           (float)(now() - gStart),
           gLayer.contentsScale,
           {gLoupe[0], gLoupe[1], gLoupe[2], count ? (float)n : 0}, gOverviewEdge, bottom};
    [r setRenderPipelineState:gPSO];
    [r setVertexBuffer:gBuf[gBufI] offset:0 atIndex:0];
    [r setFragmentBuffer:gBuf[gBufI] offset:0 atIndex:0];
    [r setVertexBytes:&u length:sizeof u atIndex:1];
    [r setFragmentBytes:&u length:sizeof u atIndex:1];
    [r setFragmentTexture:gSmall atIndex:0];
    [r setFragmentTexture:gMid atIndex:1];
    [r setFragmentTexture:gGlyph atIndex:2];
    [r setFragmentTexture:gHi atIndex:15];
    for (int k = 0; k < 8; k++)
      [r setFragmentTexture:gArt[k] atIndex:3 + k];
    for (int k = 0; k < 4; k++)
      [r setFragmentTexture:gBig[k] atIndex:11 + k];
    // Split out long runs of photos. Use the compact fragment program for
    // these runs and keep the deck, lettering, effects etc. in a single batch.
    uint32_t visibleSlots = 0;
    size_t first = 0;
    for (size_t i = 0; i < n;) {
      uint32_t kind = in[i].kind;
      if ((kind & 255) == 6)
        visibleSlots |= 1u << ((kind >> 8) & 3);
      if (kind != 0 && kind != 10) {
        i++;
        continue;
      }
      size_t end = i + 1;
      while (end < n && in[end].kind == kind)
        end++;
      if (end - i >= 8) {
        if (i != first)
          [r drawPrimitives:MTLPrimitiveTypeTriangle
                vertexStart:0
                vertexCount:6
              instanceCount:i - first
               baseInstance:first];
        [r setRenderPipelineState:kind == 10 ? gGridPSO : gTilePSO];
        [r drawPrimitives:MTLPrimitiveTypeTriangle
              vertexStart:0
              vertexCount:6
            instanceCount:end - i
             baseInstance:i];
        [r setRenderPipelineState:gPSO];
        first = end;
      }
      i = end;
    }
    if (first < n)
      [r drawPrimitives:MTLPrimitiveTypeTriangle
            vertexStart:0
            vertexCount:6
          instanceCount:n - first
           baseInstance:first];
    [r endEncoding];
    dispatch_semaphore_t sem = gSem;
    [cb addCompletedHandler:^(id<MTLCommandBuffer> c) {
      gGpu = gGpu * .9f + (float)((c.GPUEndTime - c.GPUStartTime) * 1000) * .1f;
      dispatch_semaphore_signal(sem);
    }];
    if (trace) {
      traceFrame(cb, dr, wait, begin);
      traceMediaFrame(cb, dr, in, n);
    }
    if (dr)
      [cb presentDrawable:dr];
    [cb commit];
    releaseUnusedSlots(visibleSlots);
    flushRequests();
    gFrames++;
    if (gShot) {
      [cb waitUntilCompleted];
      size_t w = target.width, h = target.height;
      uint8_t *px = malloc(w * h * 4);
      [target getBytes:px bytesPerRow:w * 4 fromRegion:MTLRegionMake2D(0, 0, w, h) mipmapLevel:0];
      CGContextRef c = bmp((uint32_t)w, (uint32_t)h, px);
      CGImageRef im = CGBitmapContextCreateImage(c);
      CGImageDestinationRef ds = CGImageDestinationCreateWithURL(
          (__bridge CFURLRef)[NSURL fileURLWithPath:gShot], CFSTR("public.png"), 1, NULL);
      CGImageDestinationAddImage(ds, im, NULL);
      CGImageDestinationFinalize(ds);
      CFRelease(ds);
      CGImageRelease(im);
      CGContextRelease(c);
      free(px);
      gShot = nil;
    }
    if (gFrames == 3)
      [gWin invalidateShadow];
  }
}
void gr_shot(const uint8_t *p, size_t n) {
  gShot = [[NSString alloc] initWithBytes:p length:n encoding:NSUTF8StringEncoding];
}
void gr_window(uint32_t op) {
  if (op >= 4 && op <= 8) {
    if (getenv("GRAIN_SCRIPT") || getenv("GRAIN_BENCH"))
      return;
    static uint32_t last;
    if (op == last)
      return;
    last = op;
  }
  if (op == 10 || op == 11)
    gGrip = op == 10;
  else if (op == 1)
    [gWin miniaturize:nil];
  else if (op == 2) {
    static NSRect old;
    NSRect v = gWin.screen.visibleFrame;
    if (NSEqualRects(gWin.frame, v))
      [gWin setFrame:old display:YES animate:YES];
    else {
      old = gWin.frame;
      [gWin setFrame:v display:YES animate:YES];
    }
  } else if (op == 3)
    [NSHapticFeedbackManager.defaultPerformer performFeedbackPattern:NSHapticFeedbackPatternAlignment
                                                     performanceTime:NSHapticFeedbackPerformanceTimeNow];
  else if (op == 4)
    [NSCursor.pointingHandCursor set];
  else if (op == 5)
    [NSCursor.arrowCursor set];
  else if (op == 6)
    [NSCursor.openHandCursor set];
  else if (op == 7)
    [NSCursor.closedHandCursor set];
  else if (op == 8)
    [NSCursor.IBeamCursor set];
  else if (op == 9)
    [gWin invalidateShadow];
}

// ---------- text: each string is drawn once into a shared sheet
// Keep the font objects alive and check a small direct-mapped cache before
// constructing any Foundation strings. All glyph access is on the UI thread.
typedef struct {
  uint64_t key;
  uint32_t size, weight;
  size_t len;
  char *utf8;
  GrText text;
} Label;
static Label labels[4096];
static uint32_t gTX = 1, gTY = 1, gTH;
static CTFontRef fonts[64];
static uint32_t fontKeys[64];
static CTFontRef fontFor(uint32_t key, float size, float weight) {
  unsigned slot = (key * 2654435761u) >> 26;
  if (fonts[slot] && fontKeys[slot] == key)
    return fonts[slot];
  if (fonts[slot])
    CFRelease(fonts[slot]);
  if (gMagnet) {
    NSFontWeight w = weight >= 800 ? NSFontWeightHeavy : weight >= 700 ? NSFontWeightBold :
                     weight >= 600 ? NSFontWeightSemibold : NSFontWeightMedium;
    fonts[slot] = (CTFontRef)CFBridgingRetain([NSFont systemFontOfSize:size weight:w]);
    fontKeys[slot] = key;
    return fonts[slot];
  }
  CTFontRef base = CTFontCreateWithName(CFSTR("Oxanium"), size, NULL);
  CTFontDescriptorRef desc = CTFontDescriptorCreateWithAttributes(
      (__bridge CFDictionaryRef)
          @{(id)kCTFontVariationAttribute : @{@(0x77676874) : @(weight)}});
  fonts[slot] = CTFontCreateCopyWithAttributes(base, size, NULL, desc);
  fontKeys[slot] = key;
  CFRelease(base);
  CFRelease(desc);
  return fonts[slot];
}
void gr_text(const uint8_t *s, size_t n, float size, float weight, GrText *out) {
  @autoreleasepool {
    *out = (GrText){0};
    if (!n)
      return;
    float k = gLayer.contentsScale;
    uint32_t sizeKey = (uint32_t)roundf(size * k * 16), fontKey = (sizeKey << 12) | (uint32_t)weight | (gMagnet ? (1u<<31) : 0);
    uint64_t key = fontKey ^ ((uint64_t)k << 48);
    for (size_t i = 0; i < n; i++)
      key = (key ^ s[i]) * 1099511628211ull;
    // Nearby slots keep two common labels with the same hash from redrawing
    // each other on every frame.
    size_t slot = (key ^ (key >> 23)) & 4095;
    Label *label = &labels[slot];
    for (int offset = 0; offset < 4; offset++) {
      Label *entry = &labels[(slot + offset) & 4095];
      if (!entry->len) {
        label = entry;
        break;
      }
      if (entry->key == key && entry->size == sizeKey && entry->weight == (uint32_t)weight &&
          entry->len == n && !memcmp(entry->utf8, s, n)) {
        *out = entry->text;
        return;
      }
    }
    NSString *str = [[NSString alloc] initWithBytes:s length:n encoding:NSUTF8StringEncoding];
    if (!str)
      return;
    CTFontRef f = fontFor(fontKey, size * k, weight);
    NSAttributedString *a = [[NSAttributedString alloc]
        initWithString:str
            attributes:@{
              (id)kCTFontAttributeName : (__bridge id)f,
              (id)kCTForegroundColorAttributeName : (__bridge id)CGColorGetConstantColor(kCGColorWhite)
            }];
    CTLineRef l = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)a);
    CGFloat as, de, le;
    double tw = CTLineGetTypographicBounds(l, &as, &de, &le);
    uint32_t w = (uint32_t)ceil(tw) + 4, h = (uint32_t)ceil(as + de) + 4;
    if (w > 2040)
      w = 2040;
    if (gTX + w >= 2048) {
      gTX = 1;
      gTY += gTH + 1;
      gTH = 0;
    }
    if (gTY + h >= 2048) {
      for (int i = 0; i < 4096; i++)
        labels[i].len = 0;
      gTX = gTY = 1;
      gTH = 0;
    }
    uint8_t *px = calloc(w, h);
    CGColorSpaceRef g = CGColorSpaceCreateDeviceGray();
    CGContextRef c = CGBitmapContextCreate(px, w, h, 8, w, g, (CGBitmapInfo)kCGImageAlphaNone);
    CGContextSetTextPosition(c, 2, de + 2);
    CTLineDraw(l, c);
    for (uint32_t j = 0; j < h; j++)
      memcpy((uint8_t *)glyphBuffer.contents + (j + gTY) * 2048 + gTX, px + j * w, w);
    CGContextRelease(c);
    CGColorSpaceRelease(g);
    free(px);
    CFRelease(l);
    *out = (GrText){gTX / 2048.f, gTY / 2048.f, (gTX + w) / 2048.f, (gTY + h) / 2048.f, w / k, h / k};
    gTX += w + 1;
    gTH = MAX(gTH, h);
    free(label->utf8);
    *label = (Label){key, sizeKey, (uint32_t)weight, n, malloc(n), *out};
    memcpy(label->utf8, s, n);
  }
}

// ---------- sound
static dispatch_queue_t gAudio;
static AVAudioEngine *gAE;
static NSMutableArray<AVAudioPCMBuffer *> *gSnd;
static NSMutableArray<AVAudioPlayerNode *> *gPl;
static NSMutableArray<AVAudioUnitVarispeed *> *gVs;
static uint32_t gPi;
static float gVol = 1;
uint32_t gr_sound_load(const uint8_t *name, size_t n) {
  @autoreleasepool {
    if (getenv("GRAIN_SHOT") || getenv("GRAIN_MUTE"))
      return 0;
    if (!gAE) {
      gAudio = dispatch_queue_create(
          "grain.sound",
          dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INTERACTIVE, 0));
      gAE = [AVAudioEngine new];
      gSnd = [NSMutableArray new];
      gPl = [NSMutableArray new];
      gVs = [NSMutableArray new];
    }
    NSString *p = [gRes stringByAppendingPathComponent:[[NSString alloc] initWithBytes:name
                                                                                length:n
                                                                              encoding:NSUTF8StringEncoding]];
    AVAudioFile *f = [[AVAudioFile alloc] initForReading:[NSURL fileURLWithPath:p] error:nil];
    if (!f)
      return 0;
    AVAudioPCMBuffer *b = [[AVAudioPCMBuffer alloc] initWithPCMFormat:f.processingFormat
                                                        frameCapacity:(AVAudioFrameCount)f.length];
    [f readIntoBuffer:b error:nil];
    [gSnd addObject:b];
    if (!gPl.count) {
      for (int i = 0; i < 14; i++) {
        AVAudioPlayerNode *pl = [AVAudioPlayerNode new];
        AVAudioUnitVarispeed *v = [AVAudioUnitVarispeed new];
        [gAE attachNode:pl];
        [gAE attachNode:v];
        [gAE connect:pl to:v format:b.format];
        [gAE connect:v to:gAE.mainMixerNode format:b.format];
        [gPl addObject:pl];
        [gVs addObject:v];
      }
    }
    return (uint32_t)gSnd.count;
  }
}
void gr_sound(uint32_t id, float gain, float rate, float pan) {
  if (!gAE || !id || id > gSnd.count || gVol <= 0)
    return;
  float volume = gain * gVol;
  dispatch_async(gAudio, ^{
    @autoreleasepool {
      if (!gAE.isRunning && ![gAE startAndReturnError:nil])
        return;
      gPi = (gPi + 1) % gPl.count;
      AVAudioPlayerNode *p = gPl[gPi];
      [p stop];
      p.volume = volume;
      p.pan = pan;
      gVs[gPi].rate = rate;
      [p scheduleBuffer:gSnd[id - 1] completionHandler:nil];
      [p play];
    }
  });
}
void gr_volume(float v) { gVol = v; }
#include "library.m"
#include "magnet.m"
#include "themes.m"
#include "ranking.m"

#include "media_trace.m"
