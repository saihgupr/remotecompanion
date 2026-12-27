#import <UIKit/UIKit.h>

// One item of an app icon's long-press menu: the label the menu shows, its SF Symbol, and the apps
// whose menu it appears in. Saving opens the item's actions.
@interface RCAppMenuItemViewController : UITableViewController

// nil when adding
- (instancetype)initWithTriggerKey:(NSString *)triggerKey;

@end
