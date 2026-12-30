#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// iOS's color picker, for a widget color other than the named ones
@interface RCColorPicker : NSObject
// changed: at each change, with "#rrggbb". settled: shortly after the last one, to save it.
+ (void)showFrom:(UIViewController *)presenter source:(UIView *)source color:(UIColor *)color changed:(void (^)(NSString *tint))changed settled:(void (^)(void))settled;
@end

NS_ASSUME_NONNULL_END
