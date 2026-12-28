#import <UIKit/UIKit.h>

@interface RCActionPickerViewController : UICollectionViewController

@property (nonatomic, copy) void (^onActionSelected)(NSString *action);
// Actions that lead to another screen: the picker stays open under it (Cancel there comes back
// here), and whoever opened the picker closes it once the action is added
@property (nonatomic, copy) BOOL (^staysOpenFor)(NSString *action);

// Leaves out what only makes sense among other actions, like If or Delay
@property (nonatomic, assign) BOOL singleAction;

// The action catalog this picker shows (sections of @{name, command, icon}), for other screens
- (NSArray<NSArray<NSDictionary *> *> *)catalogSections;
- (NSArray<NSString *> *)catalogSectionTitles;

// Opens the picker already targeting this Remote RC client, so a pick becomes
// "rc-run <clientId> <command>"
- (void)startInRemoteModeWithClient:(NSDictionary *)client;
- (void)enterRemoteModeWithClient:(NSDictionary *)client;

@end
