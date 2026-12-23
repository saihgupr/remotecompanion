#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface RCWidgetEditorViewController : UIViewController <UITableViewDataSource, UITableViewDelegate>
- (instancetype)initWithSlot:(NSInteger)slot;
@end

NS_ASSUME_NONNULL_END
