#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// A button widget: its name, and its buttons in one line that scrolls, whatever sizes it's placed in, or
// the widget as it looks in one size
@interface RCWidgetStripCell : UITableViewCell
@property (nonatomic, assign) NSInteger slot;
@property (nonatomic, copy, nullable) void (^onTap)(void); // on the buttons, where the table gets no taps
- (void)showSlot:(NSDictionary<NSString *, id> *)slotDict values:(NSDictionary<NSString *, NSString *> *)values;
@property (nonatomic, copy, nullable) NSString *detail; // instead of how many items it has; set before showSlot:
@property (nonatomic, strong, nullable) NSNumber *size; // draws it in this size (as RCWidgetStore has them); set before showSlot:
// A checkmark on the chosen one, instead of the arrow
- (void)setChoice:(BOOL)choice chosen:(BOOL)chosen;
@end

NS_ASSUME_NONNULL_END
