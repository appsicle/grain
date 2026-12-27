// Scripted sample runs only. Capture the exact navigating action and keep it
// separate from subsequent scroll/zoom events. Never log paths or Photos IDs.
static double mediaStart;
static NSString *mediaLabel;
static uint32_t mediaIndex, mediaSlot;
static BOOL firstVideoFrame, measureOriginal;
static void beginMedia(uint32_t index, uint32_t slot, BOOL original) {
  if (!trace || !getenv("GRAIN_DEV") || !getenv("GRAIN_MEDIA") || !actionStart || slot >= 3)
    return;
  measureOriginal = original;
  mediaStart = actionStart;
  mediaLabel = [NSString stringWithUTF8String:action];
  mediaIndex = index;
  mediaSlot = slot;
  firstVideoFrame = NO;
}
static void traceMediaFrame(id<MTLCommandBuffer> cb, id<CAMetalDrawable> dr, const GrInst *in, size_t n);
