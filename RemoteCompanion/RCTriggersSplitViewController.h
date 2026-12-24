#import <UIKit/UIKit.h>

@class RCTriggersViewController;

// Landscape Split View: the Triggers list on the left, the selected trigger's actions in a
// navigation controller of its own on the right. The container owns the app's navigation: the
// primary (a large title navigation controller around the Triggers screen) and the pane, built
// the first time a trigger is shown in it. Portrait is not re-plumbed: nothing splits there.
@interface RCTriggersSplitViewController : UIViewController
- (instancetype)initWithTriggersViewController:(RCTriggersViewController *)triggersVC;
@property (nonatomic, readonly) UINavigationController *primaryNavigationController;
@property (nonatomic, readonly) RCTriggersViewController *triggersViewController;
// YES when the trigger was shown in the pane; NO (and nothing changed) in portrait or when the
// setting is off, so the caller pushes the actions screen as it always did.
- (BOOL)openTriggerInPane:(NSString *)triggerKey;
- (void)closePaneAnimated:(BOOL)animated;
@end
