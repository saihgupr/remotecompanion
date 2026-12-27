#import <UIKit/UIKit.h>

// RC commands that answer with a value (a level or a state), for Set Variable's RC Command.
// Each row shows the command's answer on this phone right now. Push it onto a navigation stack.
@interface RCCommandPickerViewController : UITableViewController

- (instancetype)initWithSelectedCommand:(NSString *)selected;

// For a widget's value: also variables, texts and a command of one's own
@property (nonatomic, assign) BOOL forWidget;
// With a None row, which picks @""
@property (nonatomic, assign) BOOL allowsNone;

// @{ title, command, icon, fallbackIcon? } for a command, its own text as the title when it isn't listed
+ (NSDictionary *)rowForCommand:(NSString *)command;

// Called with the picked command, and whether its answer is best kept as a number; then goes back
@property (nonatomic, copy) void (^onPick)(NSString *command, BOOL number);

@end
