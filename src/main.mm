// language: Objective-C++, file: src/main.mm
// dylib entry. waits for il2cpp to answer, then installs the menu and starts
// the single displaylink that drives every feature on the main thread.
#import <UIKit/UIKit.h>
#import "core.h"
#import "config.h"
#import "unity_api.h"
#import "il2cpp_api.h"

@interface OCDMenuController : NSObject
+ (instancetype)shared;
- (void)install;
- (void)tick:(CADisplayLink*)link;
@end

static CADisplayLink* g_link = nil;

static void ocd_start_ticker(void) {
    if (g_link) return;
    g_link = [CADisplayLink displayLinkWithTarget:[OCDMenuController shared]
                                         selector:@selector(tick:)];
    [g_link addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
}

static void ocd_try_boot(void);

static void ocd_retry(int attempts) {
    if (attempts >= 240) {                     // ~2 minutes of patience
        NSLog(@"[OCD] boot gave up -- il2cpp never answered");
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        ocd_try_boot();
    });
}

static void ocd_try_boot(void) {
    static int attempts = 0;
    attempts++;

    if (ocd::il2cpp_ready() && unity::init()) {
        ocd::settings_load();
        ocd::settings_save();
        hooks::install_camera();
        [[OCDMenuController shared] install];
        ocd_start_ticker();
        NSLog(@"[OCD] v%s booted after %d attempts, camera hook=%s",
              OCD_VERSION, attempts, hooks::camera_hooked() ? "on" : "off");
        return;
    }
    ocd_retry(attempts);
}

__attribute__((constructor)) static void ocd_entry(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            ocd_try_boot();
        });
    });
}
