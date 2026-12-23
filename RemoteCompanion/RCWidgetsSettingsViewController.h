#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface RCWidgetsSettingsViewController : UIViewController <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, copy, nullable) NSString *highlightRowID;
+ (NSArray<NSDictionary<NSString *, NSString *> *> *)searchEntries;
@end

NS_ASSUME_NONNULL_END
