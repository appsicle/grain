// Decode the chosen finish first. Warm all other finishes outside the event loop.
static id<MTLTexture> shells[5], parts[5];
static uint32_t requested;
static id<MTLTexture> artwork(NSString *name) {
  CGImageRef im = loadImage([gRes stringByAppendingPathComponent:name], 0);
  if (!im)
    return nil;
  id<MTLTexture> t = imageTexture(im, 8192, [name isEqualToString:@"earthdata.jpg"]);
  CGImageRelease(im);
  return t;
}
uint32_t gr_theme(uint32_t i) {
  if (i >= 5)
    return 0;
  requested = i;
  if (!shells[i] || !parts[i])
    return 0;
  gArt[0] = shells[i];
  gArt[1] = parts[i];
  if (!getenv("GRAIN_DEV"))
    [NSUserDefaults.standardUserDefaults setInteger:i forKey:@"finish"];
  return 1;
}
uint32_t gr_finishes(void) {
  @autoreleasepool {
    NSArray *names = @[ @"ice", @"black", @"holo", @"cobalt", @"ruby" ];
    uint32_t chosen =
        getenv("GRAIN_DEV") ? 0 : (uint32_t)[NSUserDefaults.standardUserDefaults integerForKey:@"finish"];
    if (chosen >= 5)
      chosen = 0;
    for (uint32_t k = 0; k < 5; k++) {
      uint32_t i = (k + chosen) % 5;
      void (^load)(void) = ^{
        @autoreleasepool {
          id<MTLTexture> shell = artwork([names[i] stringByAppendingString:@"_shell.png"]);
          id<MTLTexture> part = artwork([names[i] stringByAppendingString:@"_parts.png"]);
          if (i == chosen) {
            shells[i] = shell;
            parts[i] = part;
            gr_theme(i);
          } else
            dispatch_async(dispatch_get_main_queue(), ^{
              shells[i] = shell;
              parts[i] = part;
              if (i == requested) {
                push((GrEvent){16, 0, i});
                wake();
              }
            });
        }
      };
      if (!k)
        load();
      else
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), load);
    }
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
      id<MTLTexture> earth = artwork(@"earth.jpg"), data = artwork(@"earthdata.jpg");
      dispatch_async(dispatch_get_main_queue(), ^{
        if (earth && data) {
          gArt[2] = earth;
          gArt[3] = data;
          wake();
        }
      });
    });
    return chosen;
  }
}
