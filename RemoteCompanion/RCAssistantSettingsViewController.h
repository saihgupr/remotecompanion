#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Settings > RemoteCompanion Assistant: default music player, unlock permission, and custom voice routines.
@interface RCAssistantSettingsViewController : UIViewController <UITableViewDelegate, UITableViewDataSource>

@property (nonatomic, copy, nullable) NSString *highlightRowID;

+ (NSArray<NSDictionary<NSString *, NSString *> *> *)searchEntries;

@end

NS_ASSUME_NONNULL_END
