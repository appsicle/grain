// Instantiate the same menu and controller in a temporary app. A probe
// consults Sparkle without downloading, installing or accessing Photos.
#import <AppKit/AppKit.h>
#import <Sparkle/Sparkle.h>
#include "../native/updates.m"

@interface GRProbe : GRUpdates <SPUUpdaterDelegate>
@property(nonatomic) BOOL loaded;
@end
@implementation GRProbe
- (void)updater:(SPUUpdater *)updater didFinishLoadingAppcast:(SUAppcast *)appcast {
  self.loaded = appcast.items.count > 0;
}
- (void)updater:(SPUUpdater *)updater didFindValidUpdate:(SUAppcastItem *)item {
  printf("Offered build %s from %s\n", item.versionString.UTF8String, item.fileURL.absoluteString.UTF8String);
  exit(self.loaded && [item.versionString isEqualToString:NSProcessInfo.processInfo.environment[@"EXPECTED_BUILD"]] ? 0 : 1);
}
- (void)updaterDidNotFindUpdate:(SPUUpdater *)updater error:(NSError *)error {
  NSLog(@"No update (%ld): %@", (long)error.code, error.localizedDescription);
  exit(self.loaded && error.code == SUNoUpdateError && !NSProcessInfo.processInfo.environment[@"EXPECTED_BUILD"] ? 0 : 1);
}
- (void)updater:(SPUUpdater *)updater didAbortWithError:(NSError *)error {
  NSLog(@"Probe failed: %@", error);
  exit(2);
}
@end

int main(void) {
  @autoreleasepool {
    [NSApplication sharedApplication];
    NSApp.activationPolicy = NSApplicationActivationPolicyProhibited;
    NSMenu *menu = [NSMenu new];
    grUpdates = [GRProbe new];
    [grUpdates installInMenu:menu];
    [NSApp finishLaunching];
    NSMenuItem *check = [menu itemWithTitle:@"Check for Updates…"];
    NSMenuItem *toggle = [menu itemWithTitle:@"Automatically Check for Updates"];
    assert(check.target && check.target == grUpdates.controller && check.action == @selector(checkForUpdates:));
    assert(toggle.target == grUpdates && toggle.action == @selector(toggleChecks:));
    SPUUpdater *updater = (SPUUpdater *)grUpdates.controller.updater;
    assert(!updater.allowsAutomaticUpdates && !updater.sendsSystemProfile);
    assert(updater.updateCheckInterval == 86400);
    assert([grUpdates updaterShouldRelaunchApplication:updater]);
    if (getenv("TEST_TOGGLE")) {
      assert(toggle.state == NSControlStateValueOn);
      [menu performActionForItemAtIndex:[menu indexOfItem:toggle]];
      assert(toggle.state == NSControlStateValueOff && !updater.automaticallyChecksForUpdates);
      [menu performActionForItemAtIndex:[menu indexOfItem:toggle]];
      assert(toggle.state == NSControlStateValueOn && updater.automaticallyChecksForUpdates);
      puts("Update menu and daily check switch passed");
      return 0;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{
      [updater checkForUpdateInformation];
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 35 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
      fputs("Probe timed out\n", stderr);
      exit(3);
    });
    [NSApp run];
    return 4;
  }
}
