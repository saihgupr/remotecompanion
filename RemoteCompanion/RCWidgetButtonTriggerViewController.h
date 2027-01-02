#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Creates or edits a Widget Trigger: a button placed in a Home Screen widget
// with its own name, SF Symbol, tint color, and full RemoteCompanion action sequence.
// Keys: trigger_widget_button_<N>.
@interface RCWidgetButtonTriggerViewController : UITableViewController
- (instancetype)initWithTriggerKey:(nullable NSString *)triggerKey;
// What a new one starts with
- (void)startWithName:(NSString *)name icon:(NSString *)icon tint:(NSString *)tint;
// The key the next widget button gets
+ (NSString *)nextTriggerKey;

@property (nonatomic, copy, nullable) void (^onCreated)(NSString *triggerKey, NSString *name, NSString *icon, NSString *tint);
@end

NS_ASSUME_NONNULL_END
