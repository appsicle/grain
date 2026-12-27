// The signed-in browser owns the Google session and all cloud changes.
static void grGoogleLibrary(void) {
  if (gDev_ || getenv("GRAIN_SCRIPT") || getenv("GRAIN_BENCH") || getenv("GRAIN_SHOT"))
    return;
  [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:@"https://photos.google.com/"]];
}

// A real window sheet, so folder and Photos approval stay inside macOS.
static NSColor *grInk(unsigned rgb) {
  return [NSColor colorWithSRGBRed:((rgb >> 16) & 255) / 255.0
                             green:((rgb >> 8) & 255) / 255.0
                              blue:(rgb & 255) / 255.0
                             alpha:1];
}
static void grRound(NSRect r, CGFloat radius, NSColor *fill) {
  [fill setFill];
  [[NSBezierPath bezierPathWithRoundedRect:r xRadius:radius yRadius:radius] fill];
}

// Use the bundled variable font. Explicit weights keep small captions legible.
static NSFont *grConnectFont(CGFloat size, NSInteger weight) {
  static CTFontRef face;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    NSURL *url = [NSURL fileURLWithPath:[gRes stringByAppendingPathComponent:@"PlusJakartaSans.ttf"]];
    NSArray *faces = CFBridgingRelease(CTFontManagerCreateFontDescriptorsFromURL((__bridge CFURLRef)url));
    if (faces.count)
      face = CTFontCreateWithFontDescriptor((__bridge CTFontDescriptorRef)faces.firstObject, 15, NULL);
  });
  if (!face)
    return [NSFont systemFontOfSize:size];
  NSDictionary *axes = @{@(0x77676874) : @(weight)};
  NSFontDescriptor *d = [((__bridge NSFont *)face).fontDescriptor
      fontDescriptorByAddingAttributes:@{NSFontVariationAttribute : axes}];
  return [NSFont fontWithDescriptor:d size:size] ?: [NSFont systemFontOfSize:size];
}

// AppKit otherwise dims the default button twice in an inactive sheet.
// Keep the native button's keyboard, focus and accessibility behavior.
@interface GRSourceButton : NSButton
@property BOOL primary;
@end
@implementation GRSourceButton
- (void)drawRect:(NSRect)dirty {
  BOOL down = self.highlighted, enabled = self.enabled;
  NSRect r = NSInsetRect(self.bounds, 1, 1);
  CGFloat radius = NSHeight(r) / 2;
  BOOL footer = self.frame.origin.y > 300;
  BOOL menu = [self.title isEqualToString:@"Manage"];
  unsigned bg = self.primary ? (enabled ? (down ? 0x004ea4 : 0x0065d6) : 0xdfe1e6)
                : down       ? 0xd9dbe0
                : footer     ? 0xffffff
                             : 0xededf1;
  NSColor *ink = grInk(self.primary ? (enabled ? 0xffffff : 0x50535c) : 0x1d1d1f);
  if (footer && enabled) {
    [NSGraphicsContext saveGraphicsState];
    NSShadow *shadow = [NSShadow new];
    shadow.shadowBlurRadius = 3;
    shadow.shadowOffset = NSMakeSize(0, -1);
    shadow.shadowColor = [NSColor.blackColor colorWithAlphaComponent:.13];
    [shadow set];
    grRound(r, radius, grInk(bg));
    [NSGraphicsContext restoreGraphicsState];
  } else
    grRound(r, radius, grInk(bg));
  NSDictionary *attrs = @{NSFontAttributeName : self.font, NSForegroundColorAttributeName : ink};
  NSSize size = [self.title sizeWithAttributes:attrs];
  CGFloat left = round(NSMidX(r) - size.width / 2) - (menu ? 7 : 0);
  [self.title drawAtPoint:NSMakePoint(left, round(NSMidY(r) - size.height / 2) + (down ? 1 : 0))
           withAttributes:attrs];
  if (menu) {
    NSImage *arrow = [NSImage imageWithSystemSymbolName:@"chevron.down" accessibilityDescription:nil];
    arrow = [arrow imageWithSymbolConfiguration:[NSImageSymbolConfiguration
                                                    configurationWithPointSize:10
                                                                        weight:NSFontWeightSemibold]];
    [arrow drawInRect:NSMakeRect(left + size.width + 5, NSMidY(r) - 5 + (down ? 1 : 0), 11, 10)
              fromRect:NSZeroRect
             operation:NSCompositingOperationSourceOver
              fraction:.83
        respectFlipped:YES
                 hints:nil];
  }
}
@end

@interface GRBackdrop : NSView
@end
@implementation GRBackdrop
- (BOOL)isFlipped {
  return YES;
}
- (void)drawRect:(NSRect)dirty {
  NSRect b = self.bounds;
  [grInk(0xf5f5f7) setFill];
  NSRectFill(b);
  NSRect panel = NSMakeRect(0, 0, 310, b.size.height);
  [[[NSGradient alloc]
      initWithColors:@[ grInk(0xa6c1f4), grInk(0xe4f4ff), grInk(0xaccfff), grInk(0xb2beff), grInk(0x80b5ff) ]]
      drawInRect:panel
           angle:54];
  for (int y = 0; y < b.size.height; y += 2) {
    [[NSColor.whiteColor colorWithAlphaComponent:0.13] setFill];
    NSRectFill(NSMakeRect(0, y, 310, 1));
  }
  for (int j = 0; j < 3; j++) {
    [NSGraphicsContext saveGraphicsState];
    NSAffineTransform *tr = [NSAffineTransform transform];
    [tr translateXBy:(CGFloat[]){102, 210, 150}[j] yBy:(CGFloat[]){109, 173, 226}[j]];
    [tr scaleBy:.83];
    [tr rotateByDegrees:(CGFloat[]){-14, 14, -5}[j]];
    [tr concat];
    NSRect paper = NSMakeRect(-80, -89, 160, 178);
    [NSGraphicsContext saveGraphicsState];
    NSShadow *sh = [NSShadow new];
    sh.shadowColor = [grInk(0x081b49) colorWithAlphaComponent:0.38];
    sh.shadowBlurRadius = 15;
    sh.shadowOffset = NSMakeSize(0, -7);
    [sh set];
    grRound(paper, 2, NSColor.whiteColor);
    [NSGraphicsContext restoreGraphicsState];
    NSString *name = @[ @"intro-7.jpg", @"intro-15.jpg", @"intro-10.jpg" ][j];
    NSImage *photo = [[NSImage alloc] initWithContentsOfFile:[gRes stringByAppendingPathComponent:name]];
    CGFloat w = photo.size.width, h = photo.size.height, s = MIN(w, h);
    [photo drawInRect:NSMakeRect(-73, -82, 146, 146)
              fromRect:NSMakeRect((w - s) / 2, (h - s) / 2, s, s)
             operation:NSCompositingOperationSourceOver
              fraction:1
        respectFlipped:YES
                 hints:nil];
    if (j == 2) {
      for (int i = 0; i < 3; i++) {
        NSBezierPath *stripe = [NSBezierPath bezierPath];
        [stripe moveToPoint:NSMakePoint(-70 + i * 5, 81)];
        [stripe lineToPoint:NSMakePoint(-66 + i * 5, 71)];
        [grInk(0x1349ff) setStroke];
        stripe.lineWidth = 3;
        [stripe stroke];
      }
      for (int i = 0; i < 37; i += 2)
        grRound(NSMakeRect(33 + i, 71, (i % 3 == 0 ? 2 : 1), 10), 0, grInk(0x213049));
    }
    if (j == 0)
      grRound(NSMakeRect(-33, -96, 66, 18), 1, [grInk(0x2453fe) colorWithAlphaComponent:0.86]);
    if (j == 2) {
      NSBezierPath *pin = [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(-12, -96, 24, 24)];
      [NSGraphicsContext saveGraphicsState];
      sh.shadowBlurRadius = 4;
      sh.shadowOffset = NSMakeSize(0, -4);
      [sh set];
      [pin fill];
      [NSGraphicsContext restoreGraphicsState];
      [[[NSGradient alloc]
          initWithColors:@[ NSColor.whiteColor, grInk(0xff485e), grInk(0xf4001d), grInk(0xa50017) ]]
                drawInBezierPath:pin
          relativeCenterPosition:NSMakePoint(-0.3, -0.62)];
    }
    [NSGraphicsContext restoreGraphicsState];
  }
  grRound(NSMakeRect(339, 84, 474, 207), 18, grInk(0xdfe0e5));
  grRound(NSMakeRect(339.5, 84.5, 473, 206), 17.5, NSColor.whiteColor);
  for (int j = 0; j < 3; j++) {
    CGFloat y = 87.5 + 69 * j;
    if (j) {
      [grInk(0xd6d6db) setFill];
      NSRectFill(NSMakeRect(406, y - 3.5, 389, .5));
    }
    if (j == 0) {
      NSImage *icon = [NSWorkspace.sharedWorkspace iconForFile:@"/System/Applications/Photos.app"];
      [icon drawInRect:NSMakeRect(350, y + 9, 44, 44)
                fromRect:NSZeroRect
               operation:NSCompositingOperationSourceOver
                fraction:1
          respectFlipped:YES
                   hints:nil];
    } else if (j == 1) {
      for (int k = 0; k < 4; k++) {
        [NSGraphicsContext saveGraphicsState];
        NSAffineTransform *tr = [NSAffineTransform transform];
        [tr translateXBy:372 yBy:y + 31];
        [tr rotateByDegrees:90 * k];
        [tr concat];
        NSBezierPath *petal = [NSBezierPath bezierPath];
        [petal moveToPoint:NSMakePoint(0, 0)];
        [petal appendBezierPathWithArcWithCenter:NSMakePoint(0, -9)
                                          radius:9
                                      startAngle:90
                                        endAngle:270
                                       clockwise:NO];
        [petal closePath];
        [grInk((unsigned[]){0xfab905, 0xea4335, 0x4285f4, 0x34a853}[k]) setFill];
        [petal fill];
        [NSGraphicsContext restoreGraphicsState];
      }
    } else {
      grRound(NSMakeRect(354, y + 16, 17, 10), 3, grInk(0x3086f6));
      grRound(NSMakeRect(354, y + 20, 36, 25), 4, grInk(0x3086f6));
      NSBezierPath *front = [NSBezierPath bezierPathWithRoundedRect:NSMakeRect(354, y + 23, 36, 23)
                                                            xRadius:4
                                                            yRadius:4];
      [[[NSGradient alloc] initWithStartingColor:grInk(0x85e1ff)
                                     endingColor:grInk(0x259ffd)] drawInBezierPath:front angle:90];
    }
  }
}
@end

@interface GRConnect : NSObject
@property(nonatomic, strong) NSPanel *sheet;
@property(nonatomic, strong) NSMutableArray<NSDictionary *> *links;
@property(nonatomic, strong) NSTextField *message, *appleInfo;
@property(nonatomic, strong) NSButton *appleButton, *done;
@property(nonatomic, strong) NSArray<NSButton *> *folders;
@property(nonatomic, strong) NSMutableArray<NSImageView *> *marks;
- (NSMenu *)menuForGoogle:(BOOL)google;
@property BOOL apple;
- (void)refresh;
- (void)build;
@end
static GRConnect *gConnect;
static void grRefreshLinks(void) { [gConnect refresh]; }

@implementation GRConnect
- (NSTextField *)label:(NSString *)text
                     x:(int)x
                     y:(int)y
                 width:(int)w
                  size:(CGFloat)size
                weight:(CGFloat)weight
                 color:(unsigned)color {
  NSTextField *f = [NSTextField labelWithString:text];
  f.font = grConnectFont(size, weight >= NSFontWeightBold       ? 800
                               : weight >= NSFontWeightSemibold ? 700
                               : weight >= NSFontWeightMedium   ? 600
                                                                : 500);
  f.textColor = grInk(color);
  f.frame = NSMakeRect(x, y, w, ceil(1.4 * size) + 2);
  f.lineBreakMode = NSLineBreakByTruncatingTail;
  [self.sheet.contentView addSubview:f];
  return f;
}
- (NSButton *)button:(NSString *)text x:(int)x y:(int)y width:(int)w action:(SEL)sel {
  GRSourceButton *b = [GRSourceButton buttonWithTitle:text target:self action:sel];
  b.primary = sel == @selector(save:);
  b.bezelStyle = NSBezelStyleRounded;
  b.frame = NSMakeRect(x, y, w, y > 300 ? 38 : 32);
  b.font = grConnectFont(13, 600);
  [self.sheet.contentView addSubview:b];
  return b;
}
- (void)build {
  self.sheet =
      [[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, 842, 382)
                                 styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskFullSizeContentView
                                   backing:NSBackingStoreBuffered
                                     defer:NO];
  self.sheet.titlebarAppearsTransparent = YES;
  self.sheet.titleVisibility = NSWindowTitleHidden;
  self.sheet.title = @"Grain sources";
  self.sheet.appearance = [NSAppearance appearanceNamed:NSAppearanceNameAqua];
  self.sheet.contentView = [[GRBackdrop alloc] initWithFrame:NSMakeRect(0, 0, 842, 382)];
  NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
  self.links = [[defaults arrayForKey:grLinksKey] mutableCopy] ?: [NSMutableArray new];
  self.apple = [defaults boolForKey:grUseApple];
  BOOL first = ![defaults boolForKey:grDidSetup];
  [self label:@"///  Grain" x:26 y:320 width:260 size:28 weight:NSFontWeightBlack color:0x172644];
  [self label:first ? @"Set up your library" : @"Your sources"
            x:337
            y:28
        width:474
         size:28
       weight:NSFontWeightBold
        color:0x1d1d1f];
  self.marks = [NSMutableArray new];
  for (int j = 0; j < 3; j++) {
    NSTextField *name = [self label:@[ @"Apple Photos", @"Google Photos", @"Folders" ][j]
                                  x:404
                                  y:108 + 69 * j
                              width:j == 1 ? 146 : 237
                               size:16
                             weight:NSFontWeightSemibold
                              color:0x1d1d1f];
    if (!j)
      self.appleInfo = name;
    NSImageView *mark = [[NSImageView alloc] initWithFrame:NSMakeRect(653, 110 + 69 * j, 17, 17)];
    mark.imageScaling = NSImageScaleProportionallyUpOrDown;
    [self.marks addObject:mark];
    [self.sheet.contentView addSubview:mark];
  }
  self.appleButton = [self button:@"Connect" x:691 y:103 width:105 action:@selector(toggleApple:)];
  NSButton *web = [self button:@"Open ↗" x:555 y:172 width:88 action:@selector(openGoogle:)];
  web.accessibilityLabel = @"Open Google Photos in browser";
  web.toolTip = @"Browse and edit in Google Photos without downloading your library";
  self.folders = @[
    [self button:@"Import…" x:691 y:172 width:105 action:@selector(google:)], [self button:@"Add folder…"
                                                                                         x:691
                                                                                         y:241
                                                                                     width:105
                                                                                    action:@selector(folder:)]
  ];
  self.message = [self label:@"" x:340 y:292 width:470 size:12 weight:NSFontWeightSemibold color:0x952242];
  [self button:first ? @"Not now" : @"Cancel" x:577 y:315 width:96 action:@selector(cancel:)].keyEquivalent =
      @"\e";
  self.done = [self button:first ? @"Open Grain" : @"Save & refresh"
                         x:683
                         y:315
                     width:130
                    action:@selector(save:)];
  self.done.controlSize = NSControlSizeLarge;
  self.done.frame = NSMakeRect(683, 315, 130, 38);
  self.done.keyEquivalent = @"\r";
  self.done.font = grConnectFont(13, 600);
  [self refresh];
}
- (void)refresh {
  if (!self.sheet)
    return;
  BOOL blocked = self.apple && !grHasPhotos();
  self.appleButton.title = self.apple ? @"Disconnect" : @"Connect";
  self.appleInfo.stringValue = blocked ? @"Apple Photos  ·  Access off" : @"Apple Photos";
  self.message.stringValue = @"";

  self.done.enabled =
      self.apple || self.links.count || [NSUserDefaults.standardUserDefaults boolForKey:grDidSetup];
  [self showMark:0 connected:self.apple warning:blocked];
  for (NSUInteger i = 0; i < 2; i++) {
    BOOL google = i == 0, connected = NO, warning = NO;
    for (NSDictionary *link in self.links) {
      if ([link[@"google"] boolValue] != google)
        continue;
      connected = YES;
      NSURL *url = grResolve(link);
      warning |= !url || [gSourceCounts[url.path][@"skipped"] integerValue] > 0;
    }
    [self showMark:i + 1 connected:connected warning:warning];
    NSButton *button = self.folders[i];
    button.title = connected ? @"Manage" : google ? @"Import…" : @"Add folder…";
    button.action = connected ? @selector(manage:) : google ? @selector(google:) : @selector(folder:);
    button.tag = google;
    button.accessibilityLabel =
        connected ? (google ? @"Manage Google Photos" : @"Manage folders") : button.title;
  }
}
- (void)showMark:(NSUInteger)i connected:(BOOL)connected warning:(BOOL)warning {
  NSImageView *mark = self.marks[i];
  mark.hidden = !connected;
  NSString *title = warning ? @"Check access" : i == 1 ? @"Takeout export" : @"Connected";
  mark.image =
      [NSImage imageWithSystemSymbolName:warning ? @"exclamationmark.circle.fill" : @"checkmark.circle.fill"
                accessibilityDescription:title];
  mark.contentTintColor = grInk(warning ? 0xa55b0a : 0x169c52);
  mark.toolTip = title;
}
- (NSMenu *)menuForGoogle:(BOOL)google {
  NSMenu *menu = [NSMenu new];
  [menu addItemWithTitle:google ? @"Add export…" : @"Add folder…"
                  action:google ? @selector(google:) : @selector(folder:)
           keyEquivalent:@""]
      .target = self;
  [menu addItem:NSMenuItem.separatorItem];
  for (NSUInteger i = 0; i < self.links.count; i++) {
    NSDictionary *link = self.links[i];
    if ([link[@"google"] boolValue] != google)
      continue;
    NSURL *url = grResolve(link);
    NSString *path = url.path ?: link[@"path"];
    NSDictionary *counts = url ? gSourceCounts[path] : nil;
    NSString *status = !url     ? @"Offline"
                       : counts ? [NSString stringWithFormat:@"%@ items", counts[@"count"]]
                                : @"Ready";
    if ([counts[@"skipped"] integerValue])
      status = [status stringByAppendingFormat:@" · %@ skipped", counts[@"skipped"]];
    NSMenuItem *item =
        [menu addItemWithTitle:[NSString stringWithFormat:@"%@   ·   %@", path.lastPathComponent, status]
                        action:nil
                 keyEquivalent:@""];
    item.toolTip = path;
    item.submenu = [NSMenu new];
    NSMenuItem *remove = [item.submenu addItemWithTitle:@"Disconnect"
                                                 action:@selector(remove:)
                                          keyEquivalent:@""];
    remove.target = self;
    remove.tag = i;
    remove.toolTip = path;
  }
  return menu;
}
- (void)manage:(NSButton *)sender {
  [[self menuForGoogle:sender.tag] popUpMenuPositioningItem:nil
                                                 atLocation:NSMakePoint(0, sender.bounds.size.height + 2)
                                                     inView:sender];
}
- (void)remove:(NSMenuItem *)sender {
  if (sender.tag >= 0 && sender.tag < self.links.count)
    [self.links removeObjectAtIndex:sender.tag];
  [self refresh];
}
- (void)toggleApple:(id)sender {
  if (self.apple || grHasPhotos()) {
    self.apple = !self.apple;
    [self refresh];
    return;
  }
  if ([PHPhotoLibrary authorizationStatusForAccessLevel:PHAccessLevelReadWrite] !=
      PHAuthorizationStatusNotDetermined) {
    [NSWorkspace.sharedWorkspace
        openURL:[NSURL
                    URLWithString:@"x-apple.systempreferences:com.apple.preference.security?Privacy_Photos"]];
    self.appleInfo.stringValue = @"Apple Photos  ·  Access off";
    return;
  }
  [PHPhotoLibrary requestAuthorizationForAccessLevel:PHAccessLevelReadWrite
                                             handler:^(PHAuthorizationStatus status) {
                                               dispatch_async(dispatch_get_main_queue(), ^{
                                                 self.apple = grHasPhotos();
                                                 [self refresh];
                                                 if (!self.apple)
                                                   self.appleInfo.stringValue =
                                                       @"Apple Photos  ·  Access off";
                                               });
                                             }];
}
- (void)addFolder:(BOOL)google {
  NSOpenPanel *panel = [NSOpenPanel openPanel];
  panel.canChooseDirectories = YES;
  panel.canChooseFiles = NO;
  panel.allowsMultipleSelection = YES;
  panel.prompt = @"Connect";
  panel.message = google ? @"Choose the unzipped Google Photos folder. Keep JSON files beside your photos."
                         : @"Choose folders available on this Mac. Download cloud files first.";
  [panel beginSheetModalForWindow:self.sheet
                completionHandler:^(NSModalResponse result) {
                  if (result != NSModalResponseOK)
                    return;
                  BOOL skipped = NO;
                  for (NSURL *picked in panel.URLs) {
                    NSURL *url = picked.URLByResolvingSymlinksInPath;
                    NSString *path = url.path;
                    BOOL valid = grAllowedRoot(url) && ![gData isEqual:path] &&
                                 ![gData hasPrefix:[path stringByAppendingString:@"/"]];
                    for (NSDictionary *l in self.links) {
                      NSString *prior = grResolve(l).path ?: l[@"path"];
                      if ([path isEqual:prior] || [path hasPrefix:[prior stringByAppendingString:@"/"]] ||
                          [prior hasPrefix:[path stringByAppendingString:@"/"]])
                        valid = NO;
                    }
                    NSData *data = valid ? [url bookmarkDataWithOptions:NSURLBookmarkCreationMinimalBookmark
                                               includingResourceValuesForKeys:nil
                                                                relativeToURL:nil
                                                                        error:nil]
                                         : nil;
                    if (data)
                      [self.links addObject:@{@"bookmark" : data, @"google" : @(google), @"path" : path}];
                    else
                      skipped = YES;
                  }
                  [self refresh];
                  if (skipped) {
                    self.message.stringValue = @"Folder unavailable or already connected.";
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC),
                                   dispatch_get_main_queue(), ^{
                                     [self refresh];
                                   });
                  }
                }];
}
- (void)folder:(id)sender {
  [self addFolder:NO];
}
- (void)openGoogle:(id)sender { grGoogleLibrary(); }
- (void)google:(id)sender {
  NSAlert *a = [NSAlert new];
  a.messageText = @"Import a Google Photos export";
  a.informativeText = @"Choose just the albums you want in Google Takeout. Unzip them and keep the JSON "
                      @"files beside your photos. Edits in Google won’t update these copies.";
  [a addButtonWithTitle:@"Choose export folder…"];
  [a addButtonWithTitle:@"Open Google Takeout ↗"];
  [a addButtonWithTitle:@"Cancel"];
  [a beginSheetModalForWindow:self.sheet
            completionHandler:^(NSModalResponse result) {
              if (result == NSAlertFirstButtonReturn)
                [self addFolder:YES];
              if (result == NSAlertSecondButtonReturn)
                [NSWorkspace.sharedWorkspace
                    openURL:[NSURL
                                URLWithString:@"https://takeout.google.com/settings/takeout/custom/photos"]];
            }];
}
- (void)cancel:(id)sender {
  [gWin endSheet:self.sheet];
}
- (void)save:(id)sender {
  NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
  [d setBool:self.apple forKey:grUseApple];
  [d setObject:self.links forKey:grLinksKey];
  [d setBool:YES forKey:grDidSetup];
  [self cancel:nil];
  grUpdateSources();
}
@end

void gr_settings(void) {
  if (gDev_ || gConnect || gWin.attachedSheet || !gWatch)
    return;
  gConnect = [GRConnect new];
  [gConnect build];
  [gWin beginSheet:gConnect.sheet
      completionHandler:^(NSModalResponse result) {
        gConnect = nil;
      }];
}
