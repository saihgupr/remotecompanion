#import <UIKit/UIKit.h>

// A button widget inside Control Center, or several to swipe between (controlCenterStack in RCWidgetStore). The module (rc-ccmodule) is a separate bundle that finds this
// class by name, since the widget's settings, icons and actions are here in the tweak.
@interface RCControlCenterWidgetView : UIView
- (instancetype)initWithSlot:(NSInteger)slot;
// Reads the widget's settings again
- (void)reload;
@end

// Its object is the number of the widget whose place it is, and "widget" the one to show there now
extern NSNotificationName const RCControlCenterWidgetShownNotification;

// From Tweak.x: the widgets in a widget's place, and the one shown there last; and a swipe to another
NSArray<NSNumber *> *RCControlCenterWidgetStack(NSInteger slot, NSInteger *shown);
void RCControlCenterWidgetShown(NSInteger slot, NSInteger shown);
// A widget's settings (as RCWidgetStore keeps them), and a tap on one of its buttons
// with what its values show; `opened` when Control Center just opened, which reads them again.
NSDictionary *RCControlCenterWidgetSettings(NSInteger slot, BOOL opened);
void RCControlCenterWidgetTapped(NSInteger slot, NSString *buttonId);
