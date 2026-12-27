// Opt in with GRAIN_TRACE. No paths, queries, asset identifiers or photo data in the log.
static BOOL trace, failed;
void gr_fail(const uint8_t *s, size_t n) {
  if (getenv("GRAIN_VERIFY")) {
    fprintf(stderr, "FAILED %.*s\n", (int)n, s);
    failed = YES;
  }
}
static double actionStart, actionDone;
static char action[48];
void gr_trace(const uint8_t *s, size_t n) {
  size_t len = MIN(n, sizeof action - 1);
  memcpy(action, s, len);
  action[len] = 0;
  actionStart = now();
}
void gr_handled(void) { actionDone = now(); }
static void traceFrame(id<MTLCommandBuffer> cb, id<CAMetalDrawable> dr, double wait, double begin) {
  const uint32_t frame = gFrames;
  const double t = now(), start = actionStart ? actionStart : begin;
  if (actionStart || !frame) {
    fprintf(stderr, "ACTION %u %s %.5f %.5f %.5f\n", frame, actionStart ? action : "startup",
            actionStart ? (actionDone - start) * 1000 : 0., (t - start - wait) * 1000, wait * 1000);
    [dr addPresentedHandler:^(id<MTLDrawable> d) {
      if (d.presentedTime > 0)
        fprintf(stderr, "PRESENT %u %.5f\n", frame, (d.presentedTime - start) * 1000);
    }];
  }
  [cb addCompletedHandler:^(id<MTLCommandBuffer> c) {
    fprintf(stderr, "FRAME %u %.5f %.5f %.5f %.5f\n", frame, (t - begin - wait) * 1000,
            (c.GPUEndTime - c.GPUStartTime) * 1000, (c.GPUEndTime - start) * 1000, wait * 1000);
  }];
  actionStart = 0;
}
void gr_finish(void) {
  if (failed)
    exit(3);
  if (!trace)
    return;
  for (int i = 0; i < 3; i++)
    dispatch_semaphore_wait(gSem, DISPATCH_TIME_FOREVER);
}
