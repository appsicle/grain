// Google exposes no media trash operation. Keep cloud changes in the
// signed-in browser. Opening a URL is never a successful library mutation.
typedef NS_ENUM(uint32_t, GRReviewStatus) {
  GRReviewClosed = 0,
  GRReviewMissing = 6,
  GRReviewMixed = 7,
  GRReviewOpened = 8,
  GRReviewFailed = 9,
};

static NSArray<GRItem *> *grGoogleBatch(NSArray<GRItem *> *catalog, const uint32_t *ix, size_t n,
                                        GRReviewStatus *error) {
  *error = GRReviewClosed;
  NSMutableArray *items = [NSMutableArray new];
  NSMutableSet *seen = [NSMutableSet new];
  BOOL other = NO;
  for (size_t k = 0; k < n; k++) {
    if (ix[k] >= catalog.count) {
      *error = GRReviewFailed;
      return nil;
    }
    GRItem *item = catalog[ix[k]];
    if (!(item->value.flags & FGoogle)) {
      other = YES;
      continue;
    }
    if (!item.googleURL) {
      *error = GRReviewMissing;
      continue;
    }
    if (![seen containsObject:item.googleURL]) {
      [items addObject:item];
      [seen addObject:item.googleURL];
    }
  }
  if (other && (items.count || *error))
    *error = GRReviewMixed;
  return *error || !items.count ? nil : items;
}

// Keep the selection frozen while the user returns from Google. Only the
// current item opens, even if thousands of items are queued.
@interface GRGoogleReview : NSObject
@property(nonatomic, copy) NSArray<GRItem *> *items;
@property(nonatomic, strong) NSTextField *name, *position;
@property(nonatomic, strong) NSButton *previous, *next;
@property NSUInteger index;
- (NSAlert *)build:(BOOL)deleting;
@end

@implementation GRGoogleReview
- (void)refresh {
  self.name.stringValue = [self.items[self.index].handle lastPathComponent];
  self.position.stringValue = [NSString
      stringWithFormat:@"%lu of %lu", (unsigned long)self.index + 1, (unsigned long)self.items.count];
  self.previous.enabled = self.index > 0;
  self.next.enabled = self.index + 1 < self.items.count;
}
- (void)move:(NSButton *)sender {
  if (sender == self.previous && self.index > 0)
    self.index--;
  if (sender == self.next && self.index + 1 < self.items.count)
    self.index++;
  [self refresh];
}
- (void)open:(id)sender {
  if (simulated())
    return;
  if (![NSWorkspace.sharedWorkspace openURL:self.items[self.index].googleURL])
    self.position.stringValue = @"Couldn’t open browser";
  else
    [self refresh];
}
- (NSAlert *)build:(BOOL)deleting {
  NSAlert *alert = [NSAlert new];
  alert.messageText = deleting ? @"Delete in Google Photos" : @"Manage in Google Photos";
  alert.informativeText =
      deleting ? @"Check the account and photo in Google Photos. Choose Move to trash there to delete from "
                 @"the cloud and synced devices. Your export stays on this Mac."
               : @"Use the star or album controls in Google Photos. Your export won’t update automatically.";
  if (self.items.count > 1) {
    alert.informativeText =
        deleting ? @"For a bulk delete, select the items again in Google Photos and choose Move to trash. "
                   @"This affects synced devices. The export stays on your Mac."
                 : @"Select the items again in Google Photos to change favorites or albums. "
                   @"The export won’t update automatically.";
  }
  NSView *box = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 354, 72)];
  self.name = [NSTextField labelWithString:@""];
  self.name.lineBreakMode = NSLineBreakByTruncatingMiddle;
  self.name.font = [NSFont systemFontOfSize:13 weight:NSFontWeightSemibold];
  self.name.frame = NSMakeRect(0, 44, 350, 22);
  self.position = [NSTextField labelWithString:@""];
  self.position.frame = NSMakeRect(40, 10, 126, 18);
  self.position.font = [NSFont monospacedDigitSystemFontOfSize:12 weight:NSFontWeightRegular];
  self.position.alignment = NSTextAlignmentCenter;
  self.previous = [NSButton buttonWithTitle:@"‹" target:self action:@selector(move:)];
  self.previous.accessibilityLabel = @"Previous item";
  self.previous.frame = NSMakeRect(0, 2, 40, 32);
  self.next = [NSButton buttonWithTitle:@"›" target:self action:@selector(move:)];
  self.next.accessibilityLabel = @"Next item";
  self.next.frame = NSMakeRect(166, 2, 40, 32);
  self.previous.hidden = self.next.hidden = self.items.count == 1;
  NSButton *open = [NSButton buttonWithTitle:@"Open item ↗" target:self action:@selector(open:)];
  open.frame = NSMakeRect(215, 2, 139, 32);
  for (NSView *view in @[ self.name, self.position, self.previous, self.next, open ])
    [box addSubview:view];
  [self refresh];
  alert.accessoryView = box;
  [alert addButtonWithTitle:@"Done"];
  if (self.items.count > 1)
    [alert addButtonWithTitle:@"Open library ↗"];
  return alert;
}
@end

static BOOL grReviewGoogle(uint32_t op, const uint32_t *ix, size_t n, BOOL cleanup) {
  if (simulated())
    return NO;
  GRReviewStatus status;
  NSArray *items = grGoogleBatch(gCatalog, ix, n, &status);
  if (!items && !status && op != 7)
    return NO;
  void (^finish)(GRReviewStatus) = ^(GRReviewStatus result) {
    if (cleanup)
      pushAsync((GrEvent){EvDeleted, 0, 0, result});
    else
      doneBulk(op, result, 0);
  };
  if (status == GRReviewMissing && !gWin.attachedSheet) {
    NSAlert *alert = [NSAlert new];
    alert.messageText = @"Can’t match every original";
    alert.informativeText =
        @"This export has missing or conflicting links. Select the originals in Google Photos.";
    [alert addButtonWithTitle:@"Cancel"];
    [alert addButtonWithTitle:@"Open library ↗"];
    [alert beginSheetModalForWindow:gWin
                  completionHandler:^(NSModalResponse response) {
                    if (response == NSAlertSecondButtonReturn)
                      grGoogleLibrary();
                    finish(GRReviewClosed);
                  }];
    return YES;
  }
  if (!items || gWin.attachedSheet) {
    finish(status ?: GRReviewFailed);
    return YES;
  }
  if (op == 7 && items.count == 1) {
    GRItem *item = items.firstObject;
    finish([NSWorkspace.sharedWorkspace openURL:item.googleURL] ? GRReviewOpened : GRReviewFailed);
    return YES;
  }
  GRGoogleReview *review = [GRGoogleReview new];
  review.items = items;
  NSAlert *alert = [review build:op == 5];
  [alert beginSheetModalForWindow:gWin
                completionHandler:^(NSModalResponse response) {
                  // Button targets are weak. Hold the frozen selection until dismissal.
                  review.items = nil;
                  if (response == NSAlertSecondButtonReturn)
                    grGoogleLibrary();
                  finish(GRReviewClosed);
                }];
  return YES;
}
