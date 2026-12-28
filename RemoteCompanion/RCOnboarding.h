#import <UIKit/UIKit.h>

// First-run onboarding: five swipeable slides that show the core loop, each with a small demo
// of its own. The demos only animate inside the slide: nothing is written to the config and no
// trigger runs. Shown in place of the Welcome card on a first install, and again from Settings.
@interface RCOnboarding : NSObject

// NO once the flow has been finished or skipped
+ (BOOL)needsToShow;
+ (void)showFrom:(UIViewController *)host;
// For Settings > Replay Onboarding; presents full screen
+ (UIViewController *)onboardingViewController;

@end
