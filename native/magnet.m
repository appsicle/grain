// Magnet never writes to the Photos library. Store the stable asset IDs,
// layer order and normalized positions, never a copy of a picture.
typedef struct {
  uint32_t id, slot;
  float x, y;
} GrPrint;
_Static_assert(sizeof(GrPrint) == 16, "Print layout");
static NSMutableDictionary *sampleBoard;
static id boardRead(NSString *key) {
  if (gDev_)
    return sampleBoard[key];
  return [NSUserDefaults.standardUserDefaults objectForKey:key];
}
static void boardWrite(NSString *key, id value) {
  if (gDev_) {
    if (!sampleBoard)
      sampleBoard = [NSMutableDictionary new];
    sampleBoard[key] = value;
  } else if (value)
    [NSUserDefaults.standardUserDefaults setObject:value forKey:key];
  else
    [NSUserDefaults.standardUserDefaults removeObjectForKey:key];
}

uint32_t gr_board_page(uint32_t key) {
  if (key)
    boardWrite(@"magnet.page", @(key));
  return [boardRead(@"magnet.page") unsignedIntValue];
}

uint32_t gr_board_style(uint32_t op) {
  if (op)
    boardWrite(@"classicHome", @(op == 2));
  gMagnet = getenv("GRAIN_DEV") ? getenv("GRAIN_MAGNET") != NULL : ![boardRead(@"classicHome") boolValue];
  if (op)
    gMagnet = op == 1;
  return gMagnet;
}

// Development samples reuse files to simulate larger libraries. Rows are
// distinct for the life of that process. Photos supplies permanent IDs.
static id boardAssetID(uint32_t i) {
  if (gDev_ && gRows.length)
    return @(i);
  return idOf(i);
}

uint32_t gr_board_pins(uint32_t *ids, size_t cap) {
  @autoreleasepool {
    NSArray *pins = boardRead(@"pinnedPrints");
    if (!pins.count)
      return 0;
    uint32_t count = 0;
    if (gDev_ && gRows.length) {
      for (NSNumber *index in pins)
        if (count < cap && index.unsignedIntValue < gAssets.count)
          ids[count++] = index.unsignedIntValue;
      return count;
    }
    NSSet *wanted = [NSSet setWithArray:pins];
    cap = MIN(cap, wanted.count);
    for (uint32_t j = 0; j < gAssets.count && count < cap; j++)
      if ([wanted containsObject:idOf(j)])
        ids[count++] = j;
    return count;
  }
}
void gr_board_store(uint32_t op, const uint8_t *k, size_t bytes, GrPrint *prints, size_t count) {
  @autoreleasepool {
    if (!count || count > 6)
      return;
    NSString *name = [[NSString alloc] initWithBytes:k length:bytes encoding:NSUTF8StringEncoding];
    NSString *key = [@"magnet.v1." stringByAppendingString:name];
    if (op == 1 || op == 3) {
      NSMutableArray *items = [NSMutableArray new];
      for (size_t j = 0; j < count; j++) {
        GrPrint p = prints[j];
        if (p.id >= gAssets.count)
          return;
        id uid = boardAssetID(p.id);
        if (op == 3)
          [items addObject:uid];
        else
          [items addObject:@[ uid, @(p.slot), @(p.x), @(p.y) ]];
      }
      if (op == 3) {
        boardWrite(@"pinnedPrints", items);
        boardWrite(key, nil);
      } else
        boardWrite(key, items);
    } else if (op == 2)
      boardWrite(key, nil);
    else {
      NSArray *items = boardRead(key);
      GrPrint restored[6];
      BOOL used[6] = {0};
      size_t at = 0;
      // Reserve exact IDs first, then reuse empty slots as new photos arrive.
      // Membership always comes from the current, live library.
      NSMutableSet *live = [NSMutableSet new];
      for (size_t j = 0; j < count; j++)
        if (prints[j].id < gAssets.count)
          [live addObject:boardAssetID(prints[j].id)];
      for (NSArray *saved in items) {
        if (saved.count != 4 || at == count)
          continue;
        float x = [saved[2] floatValue], y = [saved[3] floatValue];
        if (!isfinite(x) || !isfinite(y))
          continue;
        for (size_t j = 0; j < count; j++) {
          if (used[j] || prints[j].id >= gAssets.count)
            continue;
          id uid = boardAssetID(prints[j].id);
          if (![saved[0] isEqual:uid]) {
            if ([live containsObject:saved[0]] || prints[j].slot != [saved[1] unsignedIntValue])
              continue;
            BOOL reserved = NO;
            for (NSArray *item in items)
              if (item.count == 4 && [item[0] isEqual:uid])
                reserved = YES;
            if (reserved)
              continue;
          }
          restored[at] = prints[j];
          restored[at].x = x;
          restored[at].y = y;
          at++;
          used[j] = YES;
          break;
        }
      }
      // Newly added prints go behind the ones already arranged by hand.
      memmove(restored + count - at, restored, at * sizeof *prints);
      at = 0;
      for (size_t j = 0; j < count; j++)
        if (!used[j])
          restored[at++] = prints[j];
      memcpy(prints, restored, count * sizeof *prints);
    }
  }
}

// Lettering and die-cut stickers are rendered only when changing boards.
// The photos themselves always come from the existing Metal thumbnail cache.
static id<MTLTexture> magnetImage(int w, int h, void (^paint)(CGContextRef)) {
  void *data = calloc(4 * w * h, 4);
  if (!data)
    return nil;
  CGContextRef c = bmp(w * 2, h * 2, data);
  if (!c) {
    free(data);
    return nil;
  }
  CGContextScaleCTM(c, 2, 2);
  [NSGraphicsContext saveGraphicsState];
  NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithCGContext:c flipped:NO];
  paint(c);
  [NSGraphicsContext restoreGraphicsState];
  CGContextRelease(c);
  id<MTLTexture> t = tex(w * 2, h * 2, 0, MTLPixelFormatBGRA8Unorm, YES);
  [t replaceRegion:MTLRegionMake2D(0, 0, w * 2, h * 2) mipmapLevel:0 withBytes:data bytesPerRow:w * 8];
  free(data);
  mips(t);
  return t;
}
static NSColor *boardColor(unsigned rgb) {
  return [NSColor colorWithSRGBRed:((rgb >> 16) & 255) / 255.0
                             green:((rgb >> 8) & 255) / 255.0
                              blue:(rgb & 255) / 255.0
                             alpha:1];
}
static void decalText(NSString *text, NSFont *font, NSColor *ink, CGFloat x, CGFloat y, CGFloat limit) {
  NSDictionary *attrs = @{NSFontAttributeName : font, NSForegroundColorAttributeName : ink};
  CGFloat width = [text sizeWithAttributes:attrs].width;
  NSAffineTransform *m = [NSAffineTransform transform];
  [m translateXBy:x yBy:y];
  [m scaleXBy:MIN(1, limit / MAX(1, width)) yBy:1];
  [NSGraphicsContext saveGraphicsState];
  [m concat];
  [text drawAtPoint:NSZeroPoint withAttributes:attrs];
  [NSGraphicsContext restoreGraphicsState];
}
static void boardStar(CGContextRef c) {
  const CGPoint pts[] = {{69, 6},    {81, 37}, {115, 19}, {105, 48}, {132, 57}, {106, 73},
                         {123, 102}, {86, 87}, {72, 114}, {55, 86},  {18, 101}, {30, 73},
                         {6, 58},    {34, 47}, {23, 20},  {55, 36}};
  CGContextTranslateCTM(c, 6, 129);
  CGContextScaleCTM(c, 1, -1);
  CGContextSetLineJoin(c, kCGLineJoinRound);
  CGContextSetLineCap(c, kCGLineCapRound);
  CGContextSetShadowWithColor(c, CGSizeMake(2, -4), 4, boardColor(0x25314d).CGColor);
  CGContextAddLines(c, pts, 16);
  CGContextClosePath(c);
  CGContextSetLineWidth(c, 6);
  CGContextSetStrokeColorWithColor(c, NSColor.whiteColor.CGColor);
  CGContextSetFillColorWithColor(c, boardColor(0xf9422e).CGColor);
  CGContextDrawPath(c, kCGPathFillStroke);
  CGContextSetShadowWithColor(c, CGSizeZero, 0, NULL);
  CGContextMoveToPoint(c, 57, 50);
  CGContextAddLineToPoint(c, 57, 56);
  CGContextMoveToPoint(c, 80, 50);
  CGContextAddLineToPoint(c, 80, 56);
  CGContextMoveToPoint(c, 48, 67);
  CGContextAddQuadCurveToPoint(c, 68, 89, 89, 66);
  CGContextStrokePath(c);
}
static void boardTitle(CGContextRef c, NSString *title) {
  NSFont *f = [NSFont systemFontOfSize:70 weight:NSFontWeightBlack];
  NSDictionary *attr = @{NSFontAttributeName : f, NSKernAttributeName : @(-2.7)};
  CGFloat width = [title sizeWithAttributes:attr].width;
  CGFloat scale = MIN(1, 320 / MAX(1, width));
  CGContextTranslateCTM(c, (370 - width * scale) / 2 - 6, 14);
  CGContextConcatCTM(c, CGAffineTransformMake(scale, 0, .18, 1, 0, 0));
  CGContextSetLineJoin(c, kCGLineJoinRound);
  CGContextSetShadowWithColor(c, CGSizeMake(2, -5), 5,
                              [boardColor(0x151934) colorWithAlphaComponent:.47].CGColor);
  for (int i = 0; i < 3; i++) {
    NSMutableDictionary *a = [attr mutableCopy];
    a[NSForegroundColorAttributeName] = i == 2 ? boardColor(0x173bbb) : NSColor.whiteColor;
    a[NSStrokeColorAttributeName] = i == 1 ? boardColor(0x172b64) : NSColor.whiteColor;
    a[NSStrokeWidthAttributeName] = @(i == 0 ? -26 : i == 1 ? -13 : -5);
    [title drawAtPoint:NSZeroPoint withAttributes:a];
    CGContextSetShadowWithColor(c, CGSizeZero, 0, NULL);
  }
  // A sharp horizon reflection across the enamel face of the letters.
  for (int i = 0; i < 2; i++) {
    CGContextSaveGState(c);
    CGContextClipToRect(c, CGRectMake(-8, i ? 37 : -5, width + 16, i ? 20 : 26));
    NSMutableDictionary *a = [attr mutableCopy];
    a[NSForegroundColorAttributeName] = boardColor(i ? 0x4588ff : 0x376bf8);
    [title drawAtPoint:NSZeroPoint withAttributes:a];
    CGContextRestoreGState(c);
  }
}
static void boardTicket(CGContextRef c, NSString *title, NSString *date, uint32_t count) {
  NSRect paper = NSMakeRect(10, 14, 324, 100);
  NSBezierPath *stub = [NSBezierPath bezierPathWithRoundedRect:paper xRadius:5 yRadius:5];
  CGContextSetShadowWithColor(c, CGSizeMake(1, -5), 8,
                              [boardColor(0x121633) colorWithAlphaComponent:.48].CGColor);
  [boardColor(0xf9faff) setFill];
  [stub fill];
  CGContextSetShadowWithColor(c, CGSizeZero, 0, NULL);
  [stub addClip];
  [boardColor(0xef3c22) setFill];
  NSRectFill(NSMakeRect(249, 14, 85, 100));
  // The perforation and punch-outs are part of the ticket, including at a tilt.
  CGContextClearRect(c, CGRectMake(248, 14, 1, 100));
  CGContextSaveGState(c);
  CGContextAddEllipseInRect(c, CGRectMake(243, 8, 12, 12));
  CGContextAddEllipseInRect(c, CGRectMake(243, 108, 12, 12));
  CGContextClip(c);
  CGContextClearRect(c, paper);
  CGContextRestoreGState(c);
  [NSColor.whiteColor setFill];
  for (int y = 21; y < 106; y += 6)
    NSRectFill(NSMakeRect(248, y, 2, 3));
  for (int x = 265; x < 319;) {
    int w = 1 + (x * 13 % 4);
    NSRectFill(NSMakeRect(x, 62, w, 31));
    x += w + 1 + x % 3;
  }
  NSFont *mono = [NSFont monospacedSystemFontOfSize:12 weight:NSFontWeightMedium];
  NSColor *ink = boardColor(0x212944);
  const CGPoint plane[] = {{28, 94},  {25, 99}, {28, 99}, {32, 96}, {38, 96}, {34, 104},
                           {37, 104}, {44, 96}, {50, 96}, {52, 94}, {50, 92}, {44, 92},
                           {37, 84},  {34, 84}, {38, 92}, {32, 92}, {28, 89}, {25, 89}};
  CGContextAddLines(c, plane, sizeof(plane) / sizeof(*plane));
  CGContextClosePath(c);
  CGContextSetFillColorWithColor(c, ink.CGColor);
  CGContextFillPath(c);
  decalText(@"GRAIN   /   OPEN SET   →", mono, ink, 62, 87, 170);
  decalText(title, [NSFont systemFontOfSize:28 weight:NSFontWeightHeavy], ink, 26, 49, 205);
  decalText(date, mono, ink, 27, 25, 206);
  NSString *num = [NSString stringWithFormat:@"%03u", count];
  decalText(num, mono, NSColor.whiteColor, 265, 36, 60);
}
void gr_board_art(const uint8_t *name, size_t nameLen, const uint8_t *date, size_t dateLen, uint32_t count) {
  @autoreleasepool {
    NSString *title = [[NSString alloc] initWithBytes:name length:nameLen encoding:NSUTF8StringEncoding];
    NSString *when = [[NSString alloc] initWithBytes:date length:dateLen encoding:NSUTF8StringEncoding];
    // Rendering the two stickers takes longer than a frame on some Macs.
    // Swap the pair together on the UI thread, only if the page is still current.
    static NSCache *cache;
    static dispatch_queue_t queue;
    static uint64_t revision;
    if (!cache) {
      cache = [NSCache new];
      cache.countLimit = 6;
      queue = dispatch_queue_create(
          "grain.stickers",
          dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INITIATED, 0));
      dispatch_async(queue, ^{
        @autoreleasepool {
          id<MTLTexture> star = magnetImage(150, 140, ^(CGContextRef c) {
            boardStar(c);
          });
          dispatch_async(dispatch_get_main_queue(), ^{
            if (star)
              gArt[6] = star;
            wake();
          });
        }
      });
    }
    uint64_t current = ++revision;
    NSArray *key = @[ title, when, @(count) ];
    NSArray *cached = [cache objectForKey:key];
    if (cached) {
      gArt[4] = cached[0];
      gArt[5] = cached[1];
      return;
    }
    gArt[4] = gArt[5] = emptyBig;
    dispatch_async(queue, ^{
      @autoreleasepool {
        id<MTLTexture> nameplate = magnetImage(370, 110, ^(CGContextRef c) {
          boardTitle(c, title.uppercaseString);
        });
        id<MTLTexture> ticket = magnetImage(346, 124, ^(CGContextRef c) {
          boardTicket(c, title, when, count);
        });
        if (!nameplate || !ticket)
          return;
        dispatch_async(dispatch_get_main_queue(), ^{
          [cache setObject:@[ nameplate, ticket ] forKey:key];
          if (revision != current)
            return;
          gArt[4] = nameplate;
          gArt[5] = ticket;
          wake();
        });
      }
    });
  }
}
