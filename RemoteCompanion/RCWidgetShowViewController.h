#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Edits the action that turns a widget stack to another widget: "widget show <widget> --on <stack>",
// "widget next --on <stack>" and "widget previous --on <stack>"
@interface RCWidgetShowViewController : UITableViewController
- (instancetype)initWithCommand:(nullable NSString *)command;
@property (nonatomic, copy, nullable) void (^onSave)(NSString *command);
+ (BOOL)canEditCommand:(nullable NSString *)command;
+ (nullable NSString *)titleForCommand:(nullable NSString *)command;
@end

NS_ASSUME_NONNULL_END
