#import <UIKit/UIKit.h>

// A button widget inside Control Center. The module (rc-ccmodule) is a separate bundle that finds this
// class by name, since the widget's settings, icons and actions are here in the tweak.
@interface RCControlCenterWidgetView : UIView
- (instancetype)initWithSlot:(NSInteger)slot;
// Reads the widget's settings again
- (void)reload;
@end

// From Tweak.x: a widget's settings (as RCWidgetStore keeps them), and a tap on one of its buttons
NSDictionary *RCControlCenterWidgetSettings(NSInteger slot);
void RCControlCenterWidgetTapped(NSInteger slot, NSString *buttonId);
