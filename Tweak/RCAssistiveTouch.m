// RCAssistiveTouch is loaded into com.apple.assistivetouchd by RCAssistiveTouch.plist.
//
// Settings > iOS Tweaks > Hide AssistiveTouch Button hides the floating nub while AssistiveTouch
// keeps running, so a connected accessory's gestures still work. SpringBoard owns the switch and
// publishes it as the state of the Darwin notification below, the way Keep Audio is published for
// RCBackgroundAudio. The daemon reads that state instead of the config file.
//
// The nub is an HNDRocker, a UIView in this process (its accessibility identifier is
// AssistiveTouchNubbit). While the switch is on the rocker's alpha is forced to 0 and it stops
// taking touches; when the switch goes off it is restored. The nub is made again when an accessory
// disconnects, so didMoveToWindow and a one-second rescan catch new rockers.

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <notify.h>
#import <objc/message.h>
#import <objc/runtime.h>

#define kRCHideAssistiveTouchButton "com.pizzaman.rc.hide_assistive_touch"

static Class gRCRockerClass = Nil;
static BOOL gRCHiding = NO;
static int gRCStateToken = NOTIFY_TOKEN_INVALID;
static NSHashTable<UIView *> *gRCRockers = nil;
static void (*gRCOriginalSetAlpha)(id, SEL, CGFloat) = NULL;
static void (*gRCOriginalDidMoveToWindow)(id, SEL) = NULL;
static dispatch_source_t gRCScanTimer = nil;

static void RCApplyToRocker(UIView *rocker) {
    if (!rocker) return;
    @synchronized (gRCRockers) {
        [gRCRockers addObject:rocker];
    }
    rocker.userInteractionEnabled = !gRCHiding;
    // Bypass the setAlpha: hook so this cannot recurse; the hook enforces the same value while
    // hiding, and lets the system's own fades through while showing.
    if (gRCOriginalSetAlpha) gRCOriginalSetAlpha(rocker, @selector(setAlpha:), gRCHiding ? 0.0 : 1.0);
}

static void RCScanView(UIView *view) {
    if (!view) return;
    if ([view isKindOfClass:gRCRockerClass]) RCApplyToRocker(view);
    for (UIView *subview in view.subviews) RCScanView(subview);
}

static void RCScanWindows(void) {
    if (!gRCRockerClass) return;
    UIApplication *application = [UIApplication sharedApplication];
    NSMutableArray<UIWindow *> *windows = [NSMutableArray array];
    if (@available(iOS 13.0, *)) {
        for (UIScene *scene in application.connectedScenes) {
            if ([scene isKindOfClass:[UIWindowScene class]]) {
                [windows addObjectsFromArray:((UIWindowScene *)scene).windows];
            }
        }
    }
    [windows addObjectsFromArray:application.windows];
    for (UIWindow *window in windows) RCScanView(window);
}

// Windows are the normal path, but the nub can be made before the switch state is read, and this
// daemon may not put its HNDWindow in UIApplication.windows. The weak set keeps every rocker that
// didMoveToWindow has seen, so apply the state to those too.
static void RCApplyToKnownRockers(void) {
    NSArray<UIView *> *rockers = nil;
    @synchronized (gRCRockers) {
        rockers = gRCRockers.allObjects;
    }
    for (UIView *rocker in rockers) RCApplyToRocker(rocker);
}

static void RCStartScanTimer(void) {
    if (gRCScanTimer) return;
    gRCScanTimer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
    dispatch_source_set_timer(gRCScanTimer, dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), NSEC_PER_SEC, 100 * NSEC_PER_MSEC);
    dispatch_source_set_event_handler(gRCScanTimer, ^{
        RCScanWindows();
        RCApplyToKnownRockers();
    });
    dispatch_resume(gRCScanTimer);
}

static void RCStopScanTimer(void) {
    if (!gRCScanTimer) return;
    dispatch_source_cancel(gRCScanTimer);
    gRCScanTimer = nil;
}

static void RCApplyHidingState(BOOL hiding) {
    if (gRCHiding == hiding) {
        if (hiding) {
            RCScanWindows();
            RCApplyToKnownRockers();
        }
        return;
    }
    gRCHiding = hiding;
    NSLog(@"[RCAssistiveTouch] %@ (HNDRocker %@)", hiding ? @"hiding" : @"showing", gRCRockerClass ? @"found" : @"missing");
    if (hiding) {
        RCStartScanTimer();
        RCScanWindows();
        RCApplyToKnownRockers();
        return;
    }
    RCStopScanTimer();
    RCApplyToKnownRockers();
}

static void RCReadHidingState(void) {
    if (gRCStateToken == NOTIFY_TOKEN_INVALID) return;
    uint64_t state = 0;
    if (notify_get_state(gRCStateToken, &state) != NOTIFY_STATUS_OK) return;
    RCApplyHidingState(state != 0);
}

// The nub's alpha is animated by AssistiveTouch itself (an idle fade, a menu transition), so force
// it while hiding rather than setting it once and hoping it stays.
static void RCSetAlpha(id self, SEL _cmd, CGFloat alpha) {
    if (gRCHiding) alpha = 0.0;
    if (gRCOriginalSetAlpha) gRCOriginalSetAlpha(self, _cmd, alpha);
}

static void RCDidMoveToWindow(id self, SEL _cmd) {
    if (gRCOriginalDidMoveToWindow) gRCOriginalDidMoveToWindow(self, _cmd);
    if (gRCRockerClass && [self isKindOfClass:gRCRockerClass]) {
        if (gRCHiding) RCApplyToRocker((UIView *)self);
        else @synchronized (gRCRockers) { [gRCRockers addObject:(UIView *)self]; }
    }
}

static void RCInstallHooks(void) {
    gRCRockerClass = NSClassFromString(@"HNDRocker");
    if (!gRCRockerClass) return;

    // setAlpha: comes from UIView, so add an override of our own to HNDRocker instead of changing
    // every view in the process.
    Method setAlphaMethod = class_getInstanceMethod([UIView class], @selector(setAlpha:));
    if (setAlphaMethod) {
        gRCOriginalSetAlpha = (void (*)(id, SEL, CGFloat))method_getImplementation(setAlphaMethod);
        if (!class_addMethod(gRCRockerClass, @selector(setAlpha:), (IMP)RCSetAlpha, "v@:d")) {
            Method rockerSetAlpha = class_getInstanceMethod(gRCRockerClass, @selector(setAlpha:));
            if (rockerSetAlpha) {
                gRCOriginalSetAlpha = (void (*)(id, SEL, CGFloat))method_getImplementation(rockerSetAlpha);
                method_setImplementation(rockerSetAlpha, (IMP)RCSetAlpha);
            }
        }
    }

    // Catch the newly made nub before it paints. Like setAlpha:, add our own method to HNDRocker
    // rather than changing the inherited UIView method that every view in the process uses.
    Method didMoveMethod = class_getInstanceMethod(gRCRockerClass, @selector(didMoveToWindow));
    if (didMoveMethod) {
        gRCOriginalDidMoveToWindow = (void (*)(id, SEL))method_getImplementation(didMoveMethod);
        if (!class_addMethod(gRCRockerClass, @selector(didMoveToWindow), (IMP)RCDidMoveToWindow, method_getTypeEncoding(didMoveMethod))) {
            Method rockerDidMove = class_getInstanceMethod(gRCRockerClass, @selector(didMoveToWindow));
            if (rockerDidMove) {
                gRCOriginalDidMoveToWindow = (void (*)(id, SEL))method_getImplementation(rockerDidMove);
                method_setImplementation(rockerDidMove, (IMP)RCDidMoveToWindow);
            }
        }
    }
}

__attribute__((constructor)) static void RCAssistiveTouchInit(void) {
    @autoreleasepool {
        gRCRockers = [NSHashTable weakObjectsHashTable];
        RCInstallHooks();

        int token = NOTIFY_TOKEN_INVALID;
        if (notify_register_check(kRCHideAssistiveTouchButton, &token) == NOTIFY_STATUS_OK) {
            gRCStateToken = token;
        }
        int dispatchToken = NOTIFY_TOKEN_INVALID;
        notify_register_dispatch(kRCHideAssistiveTouchButton, &dispatchToken, dispatch_get_main_queue(), ^(int t) {
            RCReadHidingState();
        });

        // The daemon can be up before AssistiveTouch's views are made, and HNDRocker may not be
        // registered yet in an early process.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (!gRCRockerClass) RCInstallHooks();
            RCReadHidingState();
        });
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (!gRCRockerClass) RCInstallHooks();
            RCReadHidingState();
        });
    }
}
