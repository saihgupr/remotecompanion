#import <UIKit/UIKit.h>
#import <objc/runtime.h>

// A back swipe made while the last screen was still sliding away could lock up the app: the
// navigation controller held the second swipe until the first slide ended, and by then the finger
// was up, so nothing was left to finish the transition it started. Taps are ignored during a
// transition, so the screen stayed dead until the app was left and reopened.
//
// Every navigation controller the app makes refuses a back swipe while a screen is still moving.
// All other questions go to the delegate the system gave the swipe, which keeps its own rules.
@interface RCBackSwipeGuard : NSObject <UIGestureRecognizerDelegate>
@property (nonatomic, weak) UINavigationController *navigationController;
@property (nonatomic, weak) id<UIGestureRecognizerDelegate> systemDelegate;
@end

@implementation RCBackSwipeGuard

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gesture {
    if (self.navigationController.transitionCoordinator) {
        NSLog(@"[RemoteCompanion] Back swipe ignored: a screen is still moving");
        return NO;
    }
    if (self.navigationController.viewControllers.count < 2) return NO; // nothing to go back to
    id<UIGestureRecognizerDelegate> system = self.systemDelegate;
    return [system respondsToSelector:_cmd] ? [system gestureRecognizerShouldBegin:gesture] : YES;
}

- (BOOL)respondsToSelector:(SEL)selector {
    return [super respondsToSelector:selector] || [self.systemDelegate respondsToSelector:selector];
}

- (id)forwardingTargetForSelector:(SEL)selector {
    id system = self.systemDelegate;
    return [system respondsToSelector:selector] ? system : [super forwardingTargetForSelector:selector];
}

@end

static const void *RCBackSwipeGuardKey = &RCBackSwipeGuardKey;

static void RCGuardBackSwipe(UINavigationController *nav) {
    // Only the app's own: the system's subclasses (a photo picker, say) are left alone
    if (nav.class != UINavigationController.class && ![NSStringFromClass(nav.class) hasPrefix:@"RC"]) return;
    UIGestureRecognizer *swipe = nav.interactivePopGestureRecognizer;
    id<UIGestureRecognizerDelegate> current = swipe.delegate;
    if (!current || [(NSObject *)current isKindOfClass:[RCBackSwipeGuard class]]) return;
    RCBackSwipeGuard *guard = [RCBackSwipeGuard new];
    guard.navigationController = nav;
    guard.systemDelegate = current;
    objc_setAssociatedObject(nav, RCBackSwipeGuardKey, guard, OBJC_ASSOCIATION_RETAIN_NONATOMIC); // the swipe's delegate is weak
    swipe.delegate = guard;
}

@implementation UINavigationController (RCBackSwipeGuard)

+ (void)load {
    SEL selector = @selector(viewDidAppear:);
    Method method = class_getInstanceMethod(self, selector);
    void (*original)(id, SEL, BOOL) = (void (*)(id, SEL, BOOL))method_getImplementation(method);
    IMP guarded = imp_implementationWithBlock(^(UINavigationController *nav, BOOL animated) {
        original(nav, selector, animated);
        RCGuardBackSwipe(nav);
    });
    // Added to this class when it only inherits the method, so other screens are not changed
    class_replaceMethod(self, selector, guarded, method_getTypeEncoding(method));
}

@end
