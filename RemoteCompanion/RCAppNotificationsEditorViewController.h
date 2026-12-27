#import <UIKit/UIKit.h>

// Editor for the App Notifications Mute / Unmute / Toggle action (`app-notifications {...}`).
@interface RCAppNotificationsEditorViewController : UITableViewController
@property (nonatomic, copy) NSArray *variableActions;
@property (nonatomic, copy) void (^onSave)(NSString *command);
- (instancetype)initWithCommand:(NSString *)command;
@end
