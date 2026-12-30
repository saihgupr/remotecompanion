#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface RCWidgetEditorViewController : UIViewController <UITableViewDataSource, UITableViewDelegate>
- (instancetype)initWithSlot:(NSInteger)slot;
// Asks first. Its buttons go with it, not the triggers they run.
+ (void)confirmRemovingSlot:(NSInteger)slot from:(UIViewController *)presenter completion:(void (^)(BOOL removed))completion;
// Two rows of color dots, the tint's one ticked. A dot's tag is its place in RCWidgetStore's availableTintNames,
// and the last one, a rainbow, comes after those: it's for any other color (see RCColorPicker).
+ (void)addColorGridToCell:(UITableViewCell *)cell tint:(NSString *)tint target:(id)target action:(SEL)action;
@end

NS_ASSUME_NONNULL_END
