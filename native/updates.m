// Only distribution builds embed Sparkle. Load the signed framework from
// inside this app, so Blood builds and offline tests don't need an SDK.
@protocol GRUpdater <NSObject>
@property(nonatomic) BOOL automaticallyChecksForUpdates;
@end

@protocol GRUpdateController <NSObject>
- (instancetype)initWithStartingUpdater:(BOOL)start updaterDelegate:(id)delegate userDriverDelegate:(id)driver;
@property(nonatomic, readonly) id<GRUpdater> updater;
- (void)checkForUpdates:(id)sender;
@end

@interface GRUpdates : NSObject
@property(nonatomic, strong) id<GRUpdateController> controller;
- (void)installInMenu:(NSMenu *)menu;
@end

static GRUpdates *grUpdates;
static uint32_t grRestartState;

@implementation GRUpdates
- (void)installInMenu:(NSMenu *)menu {
  if (getenv("GRAIN_DEV") || getenv("GRAIN_SHOT") || getenv("GRAIN_SCRIPT") || getenv("GRAIN_BENCH"))
    return;
  NSURL *url = [NSBundle.mainBundle.privateFrameworksURL URLByAppendingPathComponent:@"Sparkle.framework"];
  if (!url || ![NSFileManager.defaultManager fileExistsAtPath:url.path])
    return;
  NSBundle *bundle = [NSBundle bundleWithURL:url];
  NSError *error = nil;
  Class cls = [bundle loadAndReturnError:&error] ? [bundle classNamed:@"SPUStandardUpdaterController"] : Nil;
  if (!cls) {
    NSLog(@"Cannot load Grain updater: %@", error);
    [menu addItemWithTitle:@"Download Latest Grain…" action:@selector(download:) keyEquivalent:@""].target = self;
    return;
  }
  self.controller = [(id<GRUpdateController>)[cls alloc] initWithStartingUpdater:YES
                                                               updaterDelegate:self
                                                            userDriverDelegate:nil];
  [menu addItemWithTitle:@"Check for Updates…" action:@selector(checkForUpdates:) keyEquivalent:@""].target =
      self.controller;
  NSMenuItem *toggle = [menu addItemWithTitle:@"Automatically Check for Updates"
                                       action:@selector(toggleChecks:) keyEquivalent:@""];
  toggle.target = self;
  toggle.state = self.controller.updater.automaticallyChecksForUpdates ? NSControlStateValueOn : NSControlStateValueOff;
  [menu addItem:NSMenuItem.separatorItem];
}

- (void)download:(id)sender {
  [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:@"https://getgrain.pages.dev/"]];
}

- (void)toggleChecks:(NSMenuItem *)item {
  id<GRUpdater> updater = self.controller.updater;
  updater.automaticallyChecksForUpdates = !updater.automaticallyChecksForUpdates;
  item.state = updater.automaticallyChecksForUpdates ? NSControlStateValueOn : NSControlStateValueOff;
}

// Sparkle asks just before restarting. Never interrupt an export or a Photos write.
- (BOOL)updaterShouldRelaunchApplication:(id)updater {
  BOOL busy = grRestartState == 2 || NSApp.mainWindow.attachedSheet != nil;
  if (!busy && grRestartState == 0)
    return YES;
  NSAlert *alert = [NSAlert new];
  if (busy) {
    alert.messageText = @"Finish your current task first";
    alert.informativeText = @"Choose Check for Updates again when you’re done.";
    [alert runModal];
    return NO;
  }
  alert.messageText = @"Restart Grain now?";
  alert.informativeText = @"Restarting clears your selection and Clean Up picks. Your photos stay as they are.";
  [alert addButtonWithTitle:@"Keep Working"];
  [alert addButtonWithTitle:@"Restart"];
  return [alert runModal] == NSAlertSecondButtonReturn;
}
@end
