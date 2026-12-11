#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Settings > Smart Assistant: default music player, unlock permission, and custom voice aliases.
@interface RCAssistantSettingsViewController : UIViewController <UITableViewDelegate, UITableViewDataSource>

@property (nonatomic, copy, nullable) NSString *highlightRowID;

+ (NSString *)titleForMusicPlayer:(NSString *)player;
+ (NSArray<NSDictionary<NSString *, NSString *> *> *)searchEntries;

@end

NS_ASSUME_NONNULL_END
