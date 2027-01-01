#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Which widgets share a widget's place in Control Center, and their order
@interface RCWidgetStackViewController : UITableViewController
- (instancetype)initWithSlot:(NSInteger)slot stack:(NSArray<NSNumber *> *)stack;
@property (nonatomic, copy, nullable) void (^onChange)(NSArray<NSNumber *> *stack);
@end

NS_ASSUME_NONNULL_END
