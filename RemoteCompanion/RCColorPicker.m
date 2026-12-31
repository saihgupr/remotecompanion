#import "RCColorPicker.h"
#import <objc/runtime.h>

@interface RCColorPicker () <UIColorPickerViewControllerDelegate>
@property (nonatomic, copy) void (^changed)(NSString *tint);
@property (nonatomic, copy) void (^settled)(void);
@property (nonatomic, copy) NSString *tint;
@end

@implementation RCColorPicker

+ (void)showFrom:(UIViewController *)presenter source:(UIView *)source color:(UIColor *)color changed:(void (^)(NSString *))changed settled:(void (^)(void))settled {
    RCColorPicker *delegate = [[RCColorPicker alloc] init];
    delegate.changed = changed;
    delegate.settled = settled;
    UIColorPickerViewController *picker = [[UIColorPickerViewController alloc] init];
    picker.supportsAlpha = NO;
    picker.selectedColor = [color resolvedColorWithTraitCollection:presenter.traitCollection];
    delegate.tint = [self tintOfColor:picker.selectedColor];
    picker.delegate = delegate;
    objc_setAssociatedObject(picker, @selector(showFrom:source:color:changed:settled:), delegate, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    picker.modalPresentationStyle = UIModalPresentationPopover; // a sheet on iPhone
    picker.popoverPresentationController.sourceView = source;
    picker.popoverPresentationController.sourceRect = source.bounds;
    [presenter presentViewController:picker animated:YES completion:nil];
}

+ (NSString *)tintOfColor:(UIColor *)color {
    CGFloat red = 0, green = 0, blue = 0;
    [color getRed:&red green:&green blue:&blue alpha:NULL];
    // A wide color goes past 0 and 1
    long (^byte)(CGFloat) = ^long(CGFloat part) { return lround(MAX(0.0, MIN(1.0, part)) * 255.0); };
    return [NSString stringWithFormat:@"#%02lx%02lx%02lx", byte(red), byte(green), byte(blue)];
}

- (void)colorPickerViewControllerDidSelectColor:(UIColorPickerViewController *)picker {
    NSString *tint = [RCColorPicker tintOfColor:picker.selectedColor];
    if ([tint isEqualToString:self.tint]) return;
    self.tint = tint;
    self.changed(tint);
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(settle) object:nil];
    [self performSelector:@selector(settle) withObject:nil afterDelay:0.4];
}

- (void)settle {
    self.settled();
}

@end
