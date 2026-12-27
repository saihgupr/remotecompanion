#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface RCWidgetEditorViewController : UIViewController <UITableViewDataSource, UITableViewDelegate>
- (instancetype)initWithSlot:(NSInteger)slot;
// Asks first. Its buttons go with it, not the triggers they run.
+ (void)confirmRemovingSlot:(NSInteger)slot from:(UIViewController *)presenter completion:(void (^)(BOOL removed))completion;
@end

NS_ASSUME_NONNULL_END
