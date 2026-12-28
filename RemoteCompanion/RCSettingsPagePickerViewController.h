#import <UIKit/UIKit.h>

// The pages of the Settings app, for the Open Settings Page action. Shows a Cancel button when it's
// the root of a presented navigation stack.
@interface RCSettingsPagePickerViewController : UITableViewController
// The page's name in the action now, which gets a tick
@property (nonatomic, copy) NSString *currentPage;
// command: "open settings <page>". The caller closes the picker.
@property (nonatomic, copy) void (^onSelected)(NSString *command);
@end
