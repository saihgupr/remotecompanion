#import <UIKit/UIKit.h>

// Icon and color of a widget button, for the action that changes them: "widget icon|color|reset <button> ...".
// Shows a Cancel button when it's the root of a presented navigation stack.
@interface RCWidgetLookViewController : UITableViewController
- (instancetype)initWithCommand:(NSString *)command; // nil for a new action
// The caller closes the screen
@property (nonatomic, copy) void (^onSave)(NSString *command);

// NO for other commands, and ones with variables, which only text can show
+ (BOOL)canEditCommand:(NSString *)command;
// "Widget Icon and Color: Front Door", or nil for other commands
+ (NSString *)titleForCommand:(NSString *)command;
@end
