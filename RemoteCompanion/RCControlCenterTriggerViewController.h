#import <UIKit/UIKit.h>

// Creates or edits a Control Center Button trigger: a button in Control Center with an icon of
// its own that runs the trigger's actions when tapped, and optionally a paired long-press trigger.
// Keys: trigger_cc_button_<id> (and trigger_cc_button_hold_<id> for long press), exposed
// dynamically to CCSupport via RCCCButtonProvider (Tweak/rc-ccmodule); the button data is
// name, optional customName, icon (SF Symbol), actions.
extern NSString *const RCControlCenterButtonKeyPrefix;
extern NSString *const RCControlCenterButtonHoldKeyPrefix;

@interface RCControlCenterTriggerViewController : UITableViewController
+ (BOOL)isHoldTriggerKey:(NSString *)triggerKey;
+ (NSString *)buttonKeyForTriggerKey:(NSString *)triggerKey;
+ (NSString *)holdKeyForButtonKey:(NSString *)buttonKey;
- (instancetype)initWithTriggerKey:(NSString *)triggerKey;
@end
