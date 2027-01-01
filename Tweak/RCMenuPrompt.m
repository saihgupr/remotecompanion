#import "RCMenuPrompt.h"
#import <UIKit/UIKit.h>
#import <objc/message.h>

extern void SRLog(NSString *format, ...);
extern void RCMenuWakeScreenIfOff(void);

// Drawn while the phone is locked too: only secure windows show on the lock screen
@interface RCMenuWindow : UIWindow
@end
@implementation RCMenuWindow
- (BOOL)_shouldCreateContextAsSecure { return YES; }
@end

// A plain blur of what's behind it, no tint: Control Center's backdrop
@interface RCMenuBackdropView : UIView
@end
@implementation RCMenuBackdropView
+ (Class)layerClass { return NSClassFromString(@"CABackdropLayer") ?: [CALayer class]; }
@end

static UIView *RCMenuPlainBlurView(CGRect frame) {
    Class backdropClass = NSClassFromString(@"CABackdropLayer");
    Class filterClass = NSClassFromString(@"CAFilter");
    SEL withType = NSSelectorFromString(@"filterWithType:");
    if (!backdropClass || ![filterClass respondsToSelector:withType]) return nil;
    @try {
        id blur = ((id (*)(id, SEL, NSString *))objc_msgSend)(filterClass, withType, @"gaussianBlur");
        id saturate = ((id (*)(id, SEL, NSString *))objc_msgSend)(filterClass, withType, @"colorSaturate");
        if (!blur || !saturate) return nil;
        [blur setValue:@30 forKey:@"inputRadius"];
        [blur setValue:@YES forKey:@"inputNormalizeEdges"];
        [saturate setValue:@1.4 forKey:@"inputAmount"];
        RCMenuBackdropView *view = [[RCMenuBackdropView alloc] initWithFrame:frame];
        if (![view.layer isKindOfClass:backdropClass]) return nil;
        [view.layer setValue:@[blur, saturate] forKey:@"filters"];
        [view.layer setValue:@0.25 forKey:@"scale"]; // blur at quarter resolution, as CC does
        return view;
    } @catch (NSException *e) {
        return nil;
    }
}

static UIWindowScene *RCMenuWindowScene(void) {
    id app = [UIApplication sharedApplication];
    SEL wsmSel = NSSelectorFromString(@"windowSceneManager");
    id wsm = [app respondsToSelector:wsmSel] ? ((id (*)(id, SEL))objc_msgSend)(app, wsmSel) : nil;
    SEL embeddedSel = NSSelectorFromString(@"embeddedDisplayWindowScene");
    id scene = [wsm respondsToSelector:embeddedSel] ? ((id (*)(id, SEL))objc_msgSend)(wsm, embeddedSel) : nil;
    if ([scene isKindOfClass:[UIWindowScene class]]) return scene;
    for (UIScene *s in [UIApplication sharedApplication].connectedScenes) {
        if ([s isKindOfClass:[UIWindowScene class]]) return (UIWindowScene *)s;
    }
    return nil;
}

@interface RCMenuCard : NSObject
@property (nonatomic) BOOL glass;
@property (nonatomic) BOOL numbers;
@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) UILabel *countdown;
@property (nonatomic, copy) void (^onPick)(NSInteger index);
@property (nonatomic) double deadline; // CFAbsoluteTime, 0 for none
@property (nonatomic, strong) NSTimer *ticker;
@end

@implementation RCMenuCard

- (UIButton *)rowWithTitle:(NSString *)title icon:(NSString *)icon tag:(NSInteger)tag cancel:(BOOL)cancel {
    UIButton *row = [UIButton buttonWithType:UIButtonTypeSystem];
    row.tag = tag;
    row.translatesAutoresizingMaskIntoConstraints = NO;
    row.contentHorizontalAlignment = cancel ? UIControlContentHorizontalAlignmentCenter : UIControlContentHorizontalAlignmentLeft;
    row.contentEdgeInsets = UIEdgeInsetsMake(0, 16, 0, 16);
    row.titleLabel.font = cancel ? [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold] : [UIFont systemFontOfSize:17];
    row.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [row setTitle:title forState:UIControlStateNormal];
    [row setTitleColor:cancel ? [UIColor secondaryLabelColor] : [UIColor labelColor] forState:UIControlStateNormal];
    UIImage *image = icon.length ? [UIImage systemImageNamed:icon withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightMedium]] : nil;
    if (image && !cancel) {
        [row setImage:image forState:UIControlStateNormal];
        row.tintColor = self.glass ? UIColor.whiteColor : UIColor.systemBlueColor;
        row.titleEdgeInsets = UIEdgeInsetsMake(0, 10, 0, -10);
    }
    row.accessibilityLabel = title;
    [row addTarget:self action:@selector(rowTapped:) forControlEvents:UIControlEventTouchUpInside];
    [row.heightAnchor constraintEqualToConstant:50].active = YES;
    return row;
}

- (UIButton *)glassRowWithTitle:(NSString *)title icon:(NSString *)icon tag:(NSInteger)tag {
    UIButton *row = [UIButton buttonWithType:UIButtonTypeCustom];
    row.tag = tag;
    row.translatesAutoresizingMaskIntoConstraints = NO;
    row.isAccessibilityElement = YES;
    row.accessibilityTraits = UIAccessibilityTraitButton;
    row.accessibilityLabel = title;
    [row addTarget:self action:@selector(rowTapped:) forControlEvents:UIControlEventTouchUpInside];
    [row.heightAnchor constraintEqualToConstant:51.5].active = YES;

    UIImage *image = icon.length ? [UIImage systemImageNamed:icon withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:13.5 weight:UIImageSymbolWeightRegular]] : nil;
    if (image) {
        UIImageView *iconView = [[UIImageView alloc] initWithImage:image];
        iconView.translatesAutoresizingMaskIntoConstraints = NO;
        iconView.userInteractionEnabled = NO;
        iconView.contentMode = UIViewContentModeScaleAspectFit;
        iconView.tintColor = UIColor.whiteColor;
        [row addSubview:iconView];
        [NSLayoutConstraint activateConstraints:@[
            [iconView.centerXAnchor constraintEqualToAnchor:row.leadingAnchor constant:23],
            [iconView.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        ]];
    }

    UILabel *label = [[UILabel alloc] init];
    label.translatesAutoresizingMaskIntoConstraints = NO;
    label.userInteractionEnabled = NO;
    label.text = title;
    label.font = [UIFont systemFontOfSize:17 weight:UIFontWeightRegular];
    label.textColor = UIColor.whiteColor;
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    [row addSubview:label];
    [NSLayoutConstraint activateConstraints:@[
        [label.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:image ? 46 : 20],
        [label.trailingAnchor constraintEqualToAnchor:row.trailingAnchor constant:-16],
        [label.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
    ]];

    return row;
}

- (void)showTitle:(NSString *)title options:(NSArray<NSDictionary *> *)options timeout:(double)timeout {
    UIWindowScene *scene = RCMenuWindowScene();
    UIWindow *window = scene ? [[RCMenuWindow alloc] initWithWindowScene:scene] : [[RCMenuWindow alloc] init];
    window.frame = [UIScreen mainScreen].bounds;
    window.windowLevel = UIWindowLevelAlert + 2600.0; // over apps, the lock screen and Control Center
    window.backgroundColor = [UIColor clearColor];
    UIViewController *root = [[UIViewController alloc] init];
    window.rootViewController = root;
    UIView *view = root.view;

    // The dim behind the card: a tap there is Cancel
    UIButton *dim = [UIButton buttonWithType:UIButtonTypeCustom];
    dim.frame = view.bounds;
    dim.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    dim.backgroundColor = [UIColor colorWithWhite:0 alpha:0.45];
    dim.tag = RCMenuPromptCancelled;
    dim.accessibilityLabel = @"Cancel";
    [dim addTarget:self action:@selector(rowTapped:) forControlEvents:UIControlEventTouchUpInside];
    [view addSubview:dim];

    UIView *card = [[UIView alloc] init];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.backgroundColor = [UIColor secondarySystemBackgroundColor];
    card.layer.cornerRadius = 16;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    card.clipsToBounds = YES;
    if (self.glass) {
        window.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
        card.layer.cornerRadius = 42;
        if (!UIAccessibilityIsReduceTransparencyEnabled()) {
            dim.backgroundColor = [UIColor clearColor];
            UIView *backdrop = RCMenuPlainBlurView(dim.bounds);
            if (!backdrop) {
                backdrop = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialDark]];
            }
            backdrop.frame = dim.bounds;
            backdrop.autoresizingMask = dim.autoresizingMask;
            backdrop.userInteractionEnabled = NO;
            [view insertSubview:backdrop belowSubview:dim];
            card.backgroundColor = [UIColor clearColor];
            UIVisualEffectView *material = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialDark]];
            material.frame = card.bounds;
            material.autoresizingMask = dim.autoresizingMask;
            material.contentView.backgroundColor = [UIColor colorWithWhite:0 alpha:0.45];
            [card addSubview:material];
        }
    }
    [view addSubview:card];

    UIStackView *stack = [[UIStackView alloc] init];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:stack];

    UIStackView *head = [[UIStackView alloc] init];
    head.axis = UILayoutConstraintAxisVertical;
    head.alignment = UIStackViewAlignmentCenter;
    head.spacing = 2;
    head.layoutMarginsRelativeArrangement = YES;
    head.layoutMargins = UIEdgeInsetsMake(14, 16, 10, 16);
    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.text = title.length ? title : @"Choose";
    titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    titleLabel.textColor = [UIColor labelColor];
    titleLabel.numberOfLines = 2;
    titleLabel.textAlignment = NSTextAlignmentCenter;
    if (self.glass) {
        head.layoutMargins = UIEdgeInsetsMake(15, 20, 18, 20);
    }
    [head addArrangedSubview:titleLabel];
    if (timeout > 0) {
        self.countdown = [[UILabel alloc] init];
        self.countdown.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightRegular];
        self.countdown.textColor = [UIColor secondaryLabelColor];
        [head addArrangedSubview:self.countdown];
    }
    [stack addArrangedSubview:head];

    // Long lists scroll; the card stays at most 70% of the screen tall
    UIScrollView *scroll = [[UIScrollView alloc] init];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    UIStackView *rows = [[UIStackView alloc] init];
    rows.axis = UILayoutConstraintAxisVertical;
    rows.translatesAutoresizingMaskIntoConstraints = NO;
    [scroll addSubview:rows];
    [options enumerateObjectsUsingBlock:^(NSDictionary *option, NSUInteger i, BOOL *stop) {
        NSString *name = [option[@"name"] description].length ? [option[@"name"] description] : [NSString stringWithFormat:@"Option %lu", (unsigned long)i + 1];
        // Its own icon, or its number in a circle when Number Icons is on
        NSString *icon = [option[@"icon"] description];
        if (!icon.length || ![UIImage systemImageNamed:icon]) {
            icon = !self.numbers ? @"" : i < 50 ? [NSString stringWithFormat:@"%lu.circle.fill", (unsigned long)i + 1] : @"circle.fill";
        }
        UIView *line = [[UIView alloc] init];
        line.backgroundColor = self.glass ? [UIColor colorWithWhite:1 alpha:0.2] : [UIColor separatorColor];
        [line.heightAnchor constraintEqualToConstant:0.5].active = YES;
        if (self.glass && i > 0) {
            UIView *divider = [[UIView alloc] init];
            divider.translatesAutoresizingMaskIntoConstraints = NO;
            divider.backgroundColor = [UIColor colorWithWhite:1 alpha:0.2];
            line.backgroundColor = UIColor.clearColor;
            [line addSubview:divider];
            [NSLayoutConstraint activateConstraints:@[
                [divider.leadingAnchor constraintEqualToAnchor:line.leadingAnchor constant:(icon.length ? 46 : 20)],
                [divider.trailingAnchor constraintEqualToAnchor:line.trailingAnchor],
                [divider.topAnchor constraintEqualToAnchor:line.topAnchor],
                [divider.bottomAnchor constraintEqualToAnchor:line.bottomAnchor]
            ]];
        }
        [rows addArrangedSubview:line];
        [rows addArrangedSubview:self.glass ? [self glassRowWithTitle:name icon:icon tag:(NSInteger)i] : [self rowWithTitle:name icon:icon tag:(NSInteger)i cancel:NO]];
    }];
    [stack addArrangedSubview:scroll];
    UIView *line = [[UIView alloc] init];
    line.backgroundColor = self.glass ? [UIColor colorWithWhite:1 alpha:0.2] : [UIColor separatorColor];
    [line.heightAnchor constraintEqualToConstant:0.5].active = YES;
    [stack addArrangedSubview:line];
    if (self.glass) {
        UIView *padding = [[UIView alloc] init];
        [padding.heightAnchor constraintEqualToConstant:24].active = YES;
        [stack addArrangedSubview:padding];
    } else {
        [stack addArrangedSubview:[self rowWithTitle:@"Cancel" icon:nil tag:RCMenuPromptCancelled cancel:YES]];
    }

    NSLayoutConstraint *fit = [scroll.heightAnchor constraintEqualToAnchor:rows.heightAnchor];
    fit.priority = UILayoutPriorityDefaultHigh;
    [NSLayoutConstraint activateConstraints:@[
        [card.centerXAnchor constraintEqualToAnchor:view.centerXAnchor],
        [card.centerYAnchor constraintEqualToAnchor:view.centerYAnchor],
        [card.widthAnchor constraintEqualToConstant:self.glass ? MIN(360, view.bounds.size.width * 0.84) : MIN(300, view.bounds.size.width - 48)],
        [card.heightAnchor constraintLessThanOrEqualToAnchor:view.heightAnchor multiplier:0.7],
        [stack.topAnchor constraintEqualToAnchor:card.topAnchor],
        [stack.bottomAnchor constraintEqualToAnchor:card.bottomAnchor],
        [stack.leadingAnchor constraintEqualToAnchor:card.leadingAnchor],
        [stack.trailingAnchor constraintEqualToAnchor:card.trailingAnchor],
        [rows.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor],
        [rows.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor],
        [rows.leadingAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.leadingAnchor],
        [rows.trailingAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.trailingAnchor],
        fit,
    ]];

    self.window = window;
    window.hidden = NO;
    window.alpha = 0;
    card.transform = CGAffineTransformMakeScale(1.08, 1.08);
    if (self.glass) {
        card.transform = UIAccessibilityIsReduceMotionEnabled() ? CGAffineTransformIdentity : CGAffineTransformMakeScale(0.91, 0.91);
        [UIView animateWithDuration:0.32 delay:0 usingSpringWithDamping:0.84 initialSpringVelocity:0 options:0 animations:^{
            window.alpha = 1;
            card.transform = CGAffineTransformIdentity;
        } completion:nil];
    } else {
        [UIView animateWithDuration:0.2 animations:^{ window.alpha = 1; card.transform = CGAffineTransformIdentity; }];
    }
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];

    if (timeout > 0) {
        self.deadline = CFAbsoluteTimeGetCurrent() + timeout;
        [self tick];
        __weak typeof(self) weakSelf = self;
        self.ticker = [NSTimer scheduledTimerWithTimeInterval:0.25 repeats:YES block:^(NSTimer *t) { [weakSelf tick]; }];
    }
}

- (void)tick {
    if (!self.deadline) return;
    double left = MAX(0, self.deadline - CFAbsoluteTimeGetCurrent());
    self.countdown.text = [NSString stringWithFormat:@"Closes in %.0f s", ceil(left)];
}

- (void)rowTapped:(UIButton *)sender {
    if (self.onPick) self.onPick(sender.tag);
    self.onPick = nil;
}

- (void)close {
    [self.ticker invalidate];
    self.ticker = nil;
    UIWindow *window = self.window;
    self.window = nil;
    [UIView animateWithDuration:0.15 animations:^{ window.alpha = 0; } completion:^(BOOL finished) { window.hidden = YES; }];
}

@end

NSInteger RCMenuPromptRun(NSString *title, NSArray<NSDictionary *> *options, double timeout, BOOL glass, BOOL numbers, BOOL (^stopped)(void)) {
    if ([NSThread isMainThread]) return RCMenuPromptCancelled; // it waits; the main thread can't
    __block NSInteger picked = RCMenuPromptTimedOut;
    __block BOOL done = NO;
    dispatch_semaphore_t pickedSignal = dispatch_semaphore_create(0);
    __block RCMenuCard *card = nil;
    RCMenuWakeScreenIfOff();
    dispatch_sync(dispatch_get_main_queue(), ^{
        card = [[RCMenuCard alloc] init];
        card.glass = glass;
        card.numbers = numbers;
        card.onPick = ^(NSInteger index) {
            if (done) return;
            done = YES;
            picked = index;
            dispatch_semaphore_signal(pickedSignal);
        };
        [card showTitle:title options:options timeout:timeout];
    });
    CFAbsoluteTime deadline = timeout > 0 ? CFAbsoluteTimeGetCurrent() + timeout : 0;
    while (YES) {
        if (dispatch_semaphore_wait(pickedSignal, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC))) == 0) break;
        if (stopped && stopped()) { picked = RCMenuPromptCancelled; break; }
        if (deadline && CFAbsoluteTimeGetCurrent() >= deadline) { picked = RCMenuPromptTimedOut; break; }
    }
    dispatch_sync(dispatch_get_main_queue(), ^{
        done = YES;
        [card close];
        card = nil;
    });
    return picked;
}
