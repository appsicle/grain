// Video time is the first app frame where AVKit reports a drawable frame,
// plus a second check for actual transport progress. Neither is play() time.
static void traceMediaFrame(id<MTLCommandBuffer> cb, id<CAMetalDrawable> dr, const GrInst *in, size_t n) {
  if (!mediaStart)
    return;
  double started = mediaStart;
  NSString *label = mediaLabel;
  if (row(mediaIndex)->flags & FVideo) {
    if (!dr || !movie.isReadyForDisplay)
      return;
    AVPlayerItem *item = movie.player.currentItem;
    CGSize size = item.presentationSize;
    if (item.status != AVPlayerItemStatusReadyToPlay || !size.width || !size.height)
      return;
    double ms = (now() - started) * 1000;
    if (!firstVideoFrame) {
      fprintf(stderr, "MEDIA %s video %.0f %.0f %.3f\n", label.UTF8String, size.width, size.height, ms);
      firstVideoFrame = YES;
    }
    if (CMTimeGetSeconds(item.currentTime) >= 1.0 / 30.0) {
      fprintf(stderr, "MEDIA %s moving %.0f %.0f %.3f\n", label.UTF8String, size.width, size.height, ms);
      mediaStart = 0;
    }
    return;
  }
  if (readyBig[mediaSlot] != mediaIndex ||
      (measureOriginal ? !finalBig[mediaSlot] : longEdge(gBig[mediaSlot]) < screenEdge(mediaIndex)))
    return;
  for (size_t j = 0; j < n; j++) {
    if (in[j].kind != (6 | (mediaSlot << 8)) || in[j].mix < 0.999f || in[j].a < 0.999f)
      continue;
    NSUInteger w = gBig[mediaSlot].width, h = gBig[mediaSlot].height;
    const char *stage = measureOriginal ? "photo" : "fit";
    void (^report)(const char *, double) = ^(const char *kind, double t) {
      if (t > started)
        fprintf(stderr, "%s %s %s %lu %lu %.3f\n", kind, label.UTF8String, stage, (unsigned long)w,
                (unsigned long)h, (t - started) * 1000);
    };
    if (dr)
      [dr addPresentedHandler:^(id<MTLDrawable> d) {
        report("MEDIA", d.presentedTime);
      }];
    else
      [cb addCompletedHandler:^(id<MTLCommandBuffer> c) {
        if (c.status == MTLCommandBufferStatusCompleted)
          report("OFFSCREEN", c.GPUEndTime);
      }];
    mediaStart = 0;
    break;
  }
}

void gr_scan_log(uint32_t count, uint32_t phase) {
  if (!trace)
    return;
  static double began;
  static uint32_t frame;
  if (phase) {
    began = now();
    frame = gFrames;
    return;
  }
  fprintf(stderr, "SCAN %u %.3f %u\n", count, (now() - began) * 1000, gFrames - frame);
}
