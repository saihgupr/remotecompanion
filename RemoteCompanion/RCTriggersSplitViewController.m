#import "RCTriggersSplitViewController.h"
#import "RCTriggersViewController.h"
#import "RCActionsViewController.h"
#import "RCConfigManager.h"
#import "RCActionTile.h"

// Defined in RCAppDelegate.m: keeps the large title in landscape. The pane never uses it (it
// overrides traitCollection to force a regular vertical size class, which would give the pane
// a large title and a tall bar in a short landscape window), so it is only built for the list.
@interface RCLargeTitleNavigationController : UINavigationController
@end

// Dual Panels' handle: a drag to set the widths, or VoiceOver's swipe up/down
@interface RCSplitHandleView : UIView
@property (nonatomic, copy) void (^onIncrement)(void);
@property (nonatomic, copy) void (^onDecrement)(void);
@end

@implementation RCSplitHandleView
- (void)accessibilityIncrement { if (self.onIncrement) self.onIncrement(); }
- (void)accessibilityDecrement { if (self.onDecrement) self.onDecrement(); }
@end

// Dual Panels: the list and the actions each sit in a rounded card on a lighter surface, with
// dark space between them and a draggable handle that sets their widths.
static const CGFloat RCSplitPanelCornerRadius = 22.0;
static const CGFloat RCSplitPanelMargin = 8.0;
static const CGFloat RCSplitDualGap = 16.0;
static const CGFloat RCSplitHandleWidth = 28.0;
static const CGFloat RCSplitHandleHeight = 64.0;
static const CGFloat RCSplitHandlePillWidth = 4.0;
static const CGFloat RCSplitHandlePillHeight = 40.0;
static const CGFloat RCSplitDualMinLeft = 240.0;
static const CGFloat RCSplitDualMinRight = 240.0;
static const CGFloat RCSplitDualDefaultFraction = 0.44;
static NSString *const RCSplitDualFractionKey = @"RCLandscapeDualSplitFraction";
// Motion
static const NSTimeInterval RCSplitOpenDuration = 0.32;
static const CGFloat RCSplitOpenDamping = 0.86;
static const NSTimeInterval RCSplitSwapDuration = 0.20;
static const NSTimeInterval RCSplitCloseDuration = 0.26;
static const NSTimeInterval RCSplitFadeDuration = 0.25;
static const CGFloat RCSplitSwapDrift = 10.0;

@interface RCTriggersSplitViewController () <UINavigationControllerDelegate>
@property (nonatomic, strong) RCTriggersViewController *triggersVC;
@property (nonatomic, strong, readwrite) UINavigationController *primaryNavigationController;
@property (nonatomic, strong) UINavigationController *paneNavigationController;
// The trigger shown in the pane (nil: closed)
@property (nonatomic, copy) NSString *paneTriggerKey;
// The soft edges: the sidebar's (or left panel's) under the list, the pane's under the pane
@property (nonatomic, strong) UIView *sidebarShadow;
@property (nonatomic, strong) UIView *shadow;
// Dual Panels: the grabber in the gap between the cards
@property (nonatomic, strong) UIView *handle;
@property (nonatomic, strong) UIView *handlePill;
@property (nonatomic, assign) CGFloat dualSplitFraction;
@property (nonatomic, assign) CGFloat dragStartSplitFraction;
@property (nonatomic, assign) CGFloat dragStartLeftWidth;
@property (nonatomic, assign) BOOL draggingHandle;
@property (nonatomic, assign) BOOL dragHitLimit;
@property (nonatomic, assign) BOOL dragWillCollapse;
// The one running open, swap or close, stopped when another takes over
@property (nonatomic, strong) UIViewPropertyAnimator *animator;
@property (nonatomic, assign) BOOL paneShown;
// During a rotation the decision comes from the target size, not the scene's orientation
@property (nonatomic, assign) BOOL rotating;
@property (nonatomic, assign) BOOL rotationLandscape;
@end

@implementation RCTriggersSplitViewController

- (instancetype)initWithTriggersViewController:(RCTriggersViewController *)triggersVC {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _triggersVC = triggersVC;
        _primaryNavigationController = [[RCLargeTitleNavigationController alloc] initWithRootViewController:triggersVC];
        _primaryNavigationController.delegate = self;
        __weak typeof(self) weakSelf = self;
        triggersVC.splitTriggerHandler = ^BOOL(NSString *triggerKey) {
            return [weakSelf openTriggerInPane:triggerKey];
        };
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (RCTriggersViewController *)triggersViewController {
    return _triggersVC;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor systemBackgroundColor];

    // The sidebar's shadow sits under the list; the pane's sits over the list and under the
    // pane, so its soft edge falls on the list beside it
    self.sidebarShadow = [self makeShadowView];
    [self.view addSubview:self.sidebarShadow];

    UINavigationController *primary = self.primaryNavigationController;
    primary.view.frame = self.view.bounds;
    primary.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self addChildViewController:primary];
    [self.view addSubview:primary.view];
    [primary didMoveToParentViewController:self];

    self.shadow = [self makeShadowView];
    [self.view addSubview:self.shadow];

    // Dual Panels: the handle in the gap between the cards, dragged sideways to set their widths
    RCSplitHandleView *handle = [[RCSplitHandleView alloc] initWithFrame:CGRectZero];
    handle.backgroundColor = [UIColor clearColor];
    handle.hidden = YES;
    handle.isAccessibilityElement = YES;
    handle.accessibilityLabel = @"Resize Panels";
    handle.accessibilityHint = @"Swipe up or down to change the width of each panel.";
    handle.accessibilityTraits = UIAccessibilityTraitAdjustable;
    __weak typeof(self) weakSelf = self;
    handle.onIncrement = ^{ [weakSelf nudgeDualSplitBy:24.0]; };
    handle.onDecrement = ^{ [weakSelf nudgeDualSplitBy:-24.0]; };
    UIView *pill = [[UIView alloc] initWithFrame:CGRectMake((RCSplitHandleWidth - RCSplitHandlePillWidth) / 2.0,
                                                           (RCSplitHandleHeight - RCSplitHandlePillHeight) / 2.0,
                                                           RCSplitHandlePillWidth, RCSplitHandlePillHeight)];
    pill.userInteractionEnabled = NO;
    pill.layer.cornerRadius = RCSplitHandlePillWidth / 2.0;
    [handle addSubview:pill];
    [handle addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePanned:)]];
    self.handle = handle;
    self.handlePill = pill;
    [self.view addSubview:handle];

    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self selector:@selector(splitSettingChanged:) name:RCLandscapeSplitChangedNotification object:nil];
    [center addObserver:self selector:@selector(configChanged:) name:RCConfigChangedNotification object:nil];
    [center addObserver:self selector:@selector(tweaksChanged:) name:@"RCConfigTweaksChangedNotification" object:nil];
    // A backstop only: viewWillTransitionToSize: is the real signal
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    [center addObserver:self selector:@selector(orientationBackstop:) name:UIApplicationDidChangeStatusBarOrientationNotification object:nil];
#pragma clang diagnostic pop
    [self applyTweaks];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    // The rotation's coordinator and the running animation place the panes; a layout pass in
    // the middle of either would snap them to their end
    if (self.rotating || self.animator || self.draggingHandle) return;
    [self layoutPanes];
}

- (UIViewController *)childForStatusBarStyle {
    return self.primaryNavigationController;
}

#pragma mark - Appearance

- (UIView *)makeShadowView {
    UIView *shadow = [[UIView alloc] initWithFrame:CGRectZero];
    shadow.userInteractionEnabled = NO;
    shadow.hidden = YES;
    shadow.backgroundColor = [UIColor clearColor];
    shadow.layer.shadowColor = [UIColor blackColor].CGColor;
    shadow.layer.shadowOpacity = 0.22;
    shadow.layer.shadowRadius = 12.0;
    shadow.layer.shadowOffset = CGSizeZero;
    return shadow;
}

- (void)applyTweaks {
    RCConfigManager *cm = [RCConfigManager sharedManager];
    self.view.backgroundColor = [cm tweakColorForKey:@"mainBackground" defaultVal:0.09];
    self.handlePill.backgroundColor = [[UIColor labelColor] colorWithAlphaComponent:0.35];
    if (!self.animator && !self.rotating) [self layoutPanes];
}

- (void)tweaksChanged:(NSNotification *)note {
    [self applyTweaks];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (@available(iOS 13.0, *)) {
        if ([self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection]) [self applyTweaks];
    }
}

#pragma mark - Geometry

// The pane's width at rest: the scene's orientation, or the target size while rotating
- (BOOL)inLandscape {
    if (self.rotating) return self.rotationLandscape;
    UIWindowScene *scene = self.view.window.windowScene;
    if (!scene) return [UIScreen mainScreen].bounds.size.width > [UIScreen mainScreen].bounds.size.height;
    UIInterfaceOrientation orientation = scene.interfaceOrientation;
    if (orientation == UIInterfaceOrientationLandscapeLeft || orientation == UIInterfaceOrientationLandscapeRight) return YES;
    if (orientation == UIInterfaceOrientationPortrait || orientation == UIInterfaceOrientationPortraitUpsideDown) return NO;
    CGSize size = scene.coordinateSpace.bounds.size;
    return size.width > size.height;
}

// A panel's frame with the rounded card look (radius 0: plain full-width screen)
- (void)applyCardStyleToView:(UIView *)view panel:(BOOL)panel radius:(CGFloat)radius {
    RCConfigManager *cm = [RCConfigManager sharedManager];
    view.backgroundColor = panel ? RCLandscapeSplitPanelColor() : [cm tweakColorForKey:@"mainBackground" defaultVal:0.09];
    view.layer.cornerRadius = radius;
    view.layer.cornerCurve = kCACornerCurveContinuous;
    view.clipsToBounds = radius > 0.0;
}

- (void)placeShadow:(UIView *)shadow behindView:(UIView *)view radius:(CGFloat)radius {
    shadow.frame = view.frame;
    shadow.hidden = NO;
    shadow.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:shadow.bounds cornerRadius:radius].CGPath;
}

// The Dual Panels' left width range and usable width for the current bounds
- (void)dualPanelRangeMin:(CGFloat *)outMin max:(CGFloat *)outMax usable:(CGFloat *)outUsable {
    CGRect bounds = self.view.bounds;
    UIEdgeInsets safe = self.view.safeAreaInsets;
    CGFloat usable = MAX(0.0, bounds.size.width - safe.left - safe.right - 2.0 * RCSplitPanelMargin - RCSplitDualGap);
    CGFloat minLeft = MIN(RCSplitDualMinLeft, usable * 0.5);
    CGFloat maxLeft = MAX(minLeft, usable - MIN(RCSplitDualMinRight, usable * 0.5));
    if (outMin) *outMin = minLeft;
    if (outMax) *outMax = maxLeft;
    if (outUsable) *outUsable = usable;
}

// The frames of the split: the list, the pane and the handle between them
- (void)splitFramesList:(CGRect *)outList pane:(CGRect *)outPane handle:(CGRect *)outHandle {
    CGRect bounds = self.view.bounds;
    UIEdgeInsets safe = self.view.safeAreaInsets;
    CGFloat width = bounds.size.width, height = bounds.size.height;
    CGFloat leftX = safe.left + RCSplitPanelMargin;
    CGFloat rightEdge = width - safe.right - RCSplitPanelMargin;
    CGFloat top = safe.top + RCSplitPanelMargin;
    CGFloat panelHeight = MAX(0.0, height - safe.top - safe.bottom - 2.0 * RCSplitPanelMargin);
    CGFloat minLeft = 0.0, maxLeft = 0.0, usable = 0.0;
    [self dualPanelRangeMin:&minLeft max:&maxLeft usable:&usable];
    CGFloat leftWidth = round(usable * self.dualSplitFraction);
    leftWidth = MAX(minLeft, MIN(maxLeft, leftWidth));
    CGRect list = CGRectMake(leftX, top, leftWidth, panelHeight);
    CGFloat paneX = CGRectGetMaxX(list) + RCSplitDualGap;
    CGRect pane = CGRectMake(paneX, top, MAX(0.0, rightEdge - paneX), panelHeight);
    CGRect handle = CGRectMake(CGRectGetMaxX(list) + (RCSplitDualGap - RCSplitHandleWidth) / 2.0,
                               top + (panelHeight - RCSplitHandleHeight) / 2.0,
                               RCSplitHandleWidth, RCSplitHandleHeight);
    if (outList) *outList = list;
    if (outPane) *outPane = pane;
    if (outHandle) *outHandle = handle;
}

// Places the two panes for the current state: the list full width, or the two cards and the
// handle between them
- (void)layoutPanes {
    CGRect bounds = self.view.bounds;
    UINavigationController *paneNav = self.paneNavigationController;
    UINavigationController *primary = self.primaryNavigationController;
    if (!self.paneShown || !paneNav) {
        primary.view.frame = bounds;
        [self applyCardStyleToView:primary.view panel:NO radius:0.0];
        self.shadow.hidden = YES;
        self.sidebarShadow.hidden = YES;
        self.handle.hidden = YES;
        return;
    }
    CGRect listFrame, paneFrame, handleFrame;
    [self splitFramesList:&listFrame pane:&paneFrame handle:&handleFrame];
    primary.view.frame = listFrame;
    paneNav.view.frame = paneFrame;
    [self applyCardStyleToView:primary.view panel:YES radius:RCSplitPanelCornerRadius];
    [self applyCardStyleToView:paneNav.view panel:YES radius:RCSplitPanelCornerRadius];
    [self placeShadow:self.sidebarShadow behindView:primary.view radius:RCSplitPanelCornerRadius];
    [self placeShadow:self.shadow behindView:paneNav.view radius:RCSplitPanelCornerRadius];
    self.handle.frame = handleFrame;
    self.handle.hidden = NO;
    // Above both cards: the pane is built after the handle, so a drag at its edge still lands
    [self.view bringSubviewToFront:self.handle];
}

// Shows or hides the pane's views for the current state, without moving anything
- (void)applyPaneVisibility {
    UINavigationController *paneNav = self.paneNavigationController;
    BOOL shown = self.paneShown && paneNav != nil;
    if (paneNav) paneNav.view.hidden = !shown;
    self.shadow.hidden = !shown;
    self.sidebarShadow.hidden = !shown;
    self.handle.hidden = !shown;
}

#pragma mark - Motion

// One animator at a time: a new request stops the last one where it is and starts from what is
// on screen, so quick taps never queue stale animations
- (void)animateSplit:(NSTimeInterval)duration damping:(CGFloat)damping animations:(void (^)(void))animations completion:(void (^)(BOOL finished))completion {
    if (self.animator) {
        [self.animator stopAnimation:NO];
        [self.animator finishAnimationAtPosition:UIViewAnimatingPositionCurrent];
        self.animator = nil;
    }
    UIViewPropertyAnimator *animator = [[UIViewPropertyAnimator alloc] initWithDuration:duration dampingRatio:damping animations:animations];
    self.animator = animator;
    __weak typeof(self) weakSelf = self;
    [animator addCompletion:^(UIViewAnimatingPosition position) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        if (self.animator == animator) self.animator = nil;
        if (completion) completion(position == UIViewAnimatingPositionEnd);
    }];
    [animator startAnimation];
}

#pragma mark - Pane

// The actions screen in the pane: no back chevron, an inline title, and the pane closes when
// the trigger is deleted from it
- (RCActionsViewController *)actionsControllerForTriggerKey:(NSString *)triggerKey {
    RCActionsViewController *actionsVC = [[RCActionsViewController alloc] initWithTriggerKey:triggerKey];
    actionsVC.embeddedInSplit = YES;
    actionsVC.splitSurfaceColor = RCLandscapeSplitPanelColor();
    __weak typeof(self) weakSelf = self;
    actionsVC.onTriggerDeleted = ^(NSString *key) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        if ([self.paneTriggerKey isEqualToString:key]) [self closePaneAnimated:YES];
    };
    return actionsVC;
}

// Marks every actions screen in the pane's stack as embedded, so a delete closes the pane
- (void)preparePaneStack:(NSArray<UIViewController *> *)stack {
    __weak typeof(self) weakSelf = self;
    for (UIViewController *vc in stack) {
        if (![vc isKindOfClass:[RCActionsViewController class]]) continue;
        RCActionsViewController *actionsVC = (RCActionsViewController *)vc;
        actionsVC.embeddedInSplit = YES;
        actionsVC.splitSurfaceColor = RCLandscapeSplitPanelColor();
        actionsVC.onTriggerDeleted = ^(NSString *key) {
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) return;
            if ([self.paneTriggerKey isEqualToString:key]) [self closePaneAnimated:YES];
        };
    }
}

// The screens leaving the pane: an open inline editor saves, and they lose the pane's chrome
- (void)releasePaneStack:(NSArray<UIViewController *> *)stack {
    for (UIViewController *vc in stack) {
        if (![vc isKindOfClass:[RCActionsViewController class]]) continue;
        RCActionsViewController *actionsVC = (RCActionsViewController *)vc;
        [actionsVC prepareToLeaveSplit];
        actionsVC.embeddedInSplit = NO;
        actionsVC.splitSurfaceColor = nil;
        actionsVC.onTriggerDeleted = nil;
    }
}

// Builds the pane's navigation controller once (plain: no large title in a short landscape
// window), or replaces the stack of the one that already exists
- (UINavigationController *)buildPaneWithStack:(NSArray<UIViewController *> *)stack {
    UINavigationController *paneNav = self.paneNavigationController;
    if (!paneNav) {
        paneNav = [[UINavigationController alloc] initWithRootViewController:stack.firstObject];
        if (stack.count > 1) [paneNav setViewControllers:stack animated:NO];
        paneNav.view.backgroundColor = self.view.backgroundColor;
        paneNav.view.hidden = YES;
        [self addChildViewController:paneNav];
        [self.view addSubview:paneNav.view];
        [paneNav didMoveToParentViewController:self];
        self.paneNavigationController = paneNav;
    } else {
        [paneNav setViewControllers:stack animated:NO];
    }
    return paneNav;
}

// Drops the pane for good: the list takes the full width and the pane is built again next time
- (void)tearDownPane {
    UINavigationController *paneNav = self.paneNavigationController;
    if (!paneNav) return;
    [self releasePaneStack:paneNav.viewControllers];
    [paneNav willMoveToParentViewController:nil];
    [paneNav.view removeFromSuperview];
    [paneNav removeFromParentViewController];
    self.paneNavigationController = nil;
    self.paneShown = NO;
    self.shadow.hidden = YES;
    self.sidebarShadow.hidden = YES;
    self.handle.hidden = YES;
    self.shadow.alpha = 1;
    self.sidebarShadow.alpha = 1;
    self.handle.alpha = 1;
}

// Shows the trigger in the pane, sliding it in when the pane was closed, or replacing a hidden
// pane's content and sliding the new one in
- (void)openPaneWithTriggerKey:(NSString *)triggerKey {
    if (!triggerKey.length) return;
    UINavigationController *paneNav = self.paneNavigationController;
    if (paneNav) {
        [self releasePaneStack:[paneNav.viewControllers copy]];
        [paneNav setViewControllers:@[[self actionsControllerForTriggerKey:triggerKey]] animated:NO];
    } else {
        paneNav = [self buildPaneWithStack:@[[self actionsControllerForTriggerKey:triggerKey]]];
    }
    self.paneTriggerKey = triggerKey;
    self.triggersVC.highlightedTriggerKey = triggerKey;
    self.paneShown = YES;
    self.triggersVC.splitPaneOpen = YES;

    UIView *paneView = paneNav.view;
    CGRect bounds = self.view.bounds;
    BOOL reduceMotion = UIAccessibilityIsReduceMotionEnabled();
    self.shadow.alpha = 0;
    self.sidebarShadow.alpha = 0;
    self.handle.alpha = 0;
    self.sidebarShadow.hidden = NO;
    paneView.hidden = NO;
    paneView.alpha = 1;
    if (reduceMotion) {
        // Reduce Motion: the new widths apply straight away and the pane only fades in
        paneView.alpha = 0;
        [self layoutPanes];
        __weak typeof(self) weakSelf = self;
        [self animateSplit:RCSplitFadeDuration damping:1.0 animations:^{
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) return;
            self.paneNavigationController.view.alpha = 1;
            self.shadow.alpha = 1;
            self.sidebarShadow.alpha = 1;
            self.handle.alpha = 1;
        } completion:nil];
    } else {
        // The list starts full width and the pane at the trailing edge, then they settle into
        // the two cards with the handle between them
        CGRect listFrame, paneFrame, handleFrame;
        [self splitFramesList:&listFrame pane:&paneFrame handle:&handleFrame];
        self.primaryNavigationController.view.frame = bounds;
        self.primaryNavigationController.view.layer.cornerRadius = 0.0;
        self.primaryNavigationController.view.clipsToBounds = YES;
        paneView.frame = CGRectMake(bounds.size.width, paneFrame.origin.y, paneFrame.size.width, paneFrame.size.height);
        paneView.transform = CGAffineTransformIdentity;
        self.handle.frame = handleFrame;
        __weak typeof(self) weakSelf = self;
        [self animateSplit:RCSplitOpenDuration damping:RCSplitOpenDamping animations:^{
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) return;
            [self layoutPanes];
            self.paneNavigationController.view.alpha = 1;
            self.shadow.alpha = 1;
            self.sidebarShadow.alpha = 1;
            self.handle.alpha = 1;
        } completion:nil];
    }
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
}

// Another trigger tapped with the pane open: only the pane's content changes, the list keeps
// its place and the highlight moves
- (void)swapPaneToTriggerKey:(NSString *)triggerKey {
    UINavigationController *paneNav = self.paneNavigationController;
    if (!paneNav || !self.paneShown) {
        [self openPaneWithTriggerKey:triggerKey];
        return;
    }
    UIView *paneView = paneNav.view;
    UIView *snapshot = [paneView snapshotViewAfterScreenUpdates:NO];
    [self releasePaneStack:[paneNav.viewControllers copy]];
    [paneNav setViewControllers:@[[self actionsControllerForTriggerKey:triggerKey]] animated:NO];
    self.paneTriggerKey = triggerKey;
    self.triggersVC.highlightedTriggerKey = triggerKey;
    if (snapshot) {
        snapshot.frame = paneView.frame;
        [self.view addSubview:snapshot];
    }
    BOOL reduceMotion = UIAccessibilityIsReduceMotionEnabled();
    __weak typeof(self) weakSelf = self;
    if (reduceMotion) {
        paneView.alpha = 0;
        [self animateSplit:RCSplitSwapDuration damping:1.0 animations:^{
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) return;
            self.paneNavigationController.view.alpha = 1;
            snapshot.alpha = 0;
        } completion:^(__unused BOOL finished) {
            [snapshot removeFromSuperview];
        }];
    } else {
        paneView.alpha = 0;
        paneView.transform = CGAffineTransformMakeTranslation(RCSplitSwapDrift, 0);
        [self animateSplit:RCSplitSwapDuration damping:1.0 animations:^{
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) return;
            snapshot.alpha = 0;
            snapshot.transform = CGAffineTransformMakeTranslation(RCSplitSwapDrift + 2, 0);
            self.paneNavigationController.view.alpha = 1;
            self.paneNavigationController.view.transform = CGAffineTransformIdentity;
        } completion:^(__unused BOOL finished) {
            [snapshot removeFromSuperview];
        }];
    }
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
}

// Undoes the split: the list widens back to full width and the pane slides out
- (void)closePaneAnimated:(BOOL)animated {
    UINavigationController *paneNav = self.paneNavigationController;
    BOOL wasShown = self.paneShown;
    self.paneTriggerKey = nil;
    self.triggersVC.highlightedTriggerKey = nil;
    self.paneShown = NO;
    self.triggersVC.splitPaneOpen = NO;
    if (!paneNav) return;
    if (!wasShown || !animated) {
        [self tearDownPane];
        [self layoutPanes];
        return;
    }
    UIView *paneView = paneNav.view;
    CGRect bounds = self.view.bounds;
    __weak typeof(self) weakSelf = self;
    if (UIAccessibilityIsReduceMotionEnabled()) {
        // Reduce Motion: the list takes its full width straight away and the pane fades out
        [self layoutPanes];
        paneView.hidden = NO;
        paneView.alpha = 1;
        self.shadow.hidden = NO;
        self.handle.hidden = NO;
        self.sidebarShadow.hidden = NO;
        self.shadow.alpha = 1;
        self.sidebarShadow.alpha = 1;
        self.handle.alpha = 1;
        [self animateSplit:RCSplitFadeDuration damping:1.0 animations:^{
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) return;
            paneView.alpha = 0;
            self.shadow.alpha = 0;
            self.sidebarShadow.alpha = 0;
            self.handle.alpha = 0;
        } completion:^(BOOL finished) {
            __strong typeof(weakSelf) self = weakSelf;
            if (!self || !finished) return; // another tap took over
            [self tearDownPane];
            [self layoutPanes];
        }];
        return;
    }
    [self animateSplit:RCSplitCloseDuration damping:RCSplitOpenDamping animations:^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        self.primaryNavigationController.view.frame = bounds;
        self.primaryNavigationController.view.layer.cornerRadius = 0.0;
        CGRect frame = paneView.frame;
        frame.origin.x = bounds.size.width;
        paneView.frame = frame;
        self.shadow.alpha = 0;
        self.sidebarShadow.alpha = 0;
        self.handle.alpha = 0;
    } completion:^(BOOL finished) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || !finished) return; // another tap took over
        [self tearDownPane];
        [self layoutPanes];
    }];
}

#pragma mark - Dual Panels handle

- (CGFloat)dualSplitFraction {
    if (_dualSplitFraction <= 0.0) {
        double saved = [[NSUserDefaults standardUserDefaults] doubleForKey:RCSplitDualFractionKey];
        if (saved < 0.2 || saved > 0.7) saved = RCSplitDualDefaultFraction;
        _dualSplitFraction = (CGFloat)saved;
    }
    return _dualSplitFraction;
}

// Lays out the split while dragging past maxLeft so the list widens and the pane slides off
// toward the right edge (keeping its minimum width instead of squishing its contents).
- (void)layoutSplitWithLeftWidth:(CGFloat)leftWidth paneAlpha:(CGFloat)paneAlpha {
    UINavigationController *paneNav = self.paneNavigationController;
    UINavigationController *primary = self.primaryNavigationController;
    if (!paneNav) return;
    CGRect bounds = self.view.bounds;
    UIEdgeInsets safe = self.view.safeAreaInsets;
    CGFloat leftX = safe.left + RCSplitPanelMargin;
    CGFloat rightEdge = bounds.size.width - safe.right - RCSplitPanelMargin;
    CGFloat top = safe.top + RCSplitPanelMargin;
    CGFloat panelHeight = MAX(0.0, bounds.size.height - safe.top - safe.bottom - 2.0 * RCSplitPanelMargin);
    CGFloat minLeft = 0.0, maxLeft = 0.0, usable = 0.0;
    [self dualPanelRangeMin:&minLeft max:&maxLeft usable:&usable];
    CGFloat paneWidth = MAX(0.0, rightEdge - (leftX + maxLeft + RCSplitDualGap));
    CGRect listFrame = CGRectMake(leftX, top, leftWidth, panelHeight);
    CGFloat paneX = CGRectGetMaxX(listFrame) + RCSplitDualGap;
    CGRect paneFrame = CGRectMake(paneX, top, paneWidth, panelHeight);
    CGFloat handleX = MIN(rightEdge - RCSplitHandleWidth, CGRectGetMaxX(listFrame) + (RCSplitDualGap - RCSplitHandleWidth) / 2.0);
    CGRect handleFrame = CGRectMake(handleX,
                                    top + (panelHeight - RCSplitHandleHeight) / 2.0,
                                    RCSplitHandleWidth, RCSplitHandleHeight);
    primary.view.frame = listFrame;
    paneNav.view.frame = paneFrame;
    paneNav.view.alpha = paneAlpha;
    [self applyCardStyleToView:primary.view panel:YES radius:RCSplitPanelCornerRadius];
    [self applyCardStyleToView:paneNav.view panel:YES radius:RCSplitPanelCornerRadius];
    [self placeShadow:self.sidebarShadow behindView:primary.view radius:RCSplitPanelCornerRadius];
    [self placeShadow:self.shadow behindView:paneNav.view radius:RCSplitPanelCornerRadius];
    self.shadow.alpha = paneAlpha;
    self.handle.frame = handleFrame;
    self.handle.hidden = NO;
    [self.view bringSubviewToFront:self.handle];
}

- (void)handlePanned:(UIPanGestureRecognizer *)pan {
    if (!self.paneShown) return;
    CGFloat minLeft = 0.0, maxLeft = 0.0, usable = 0.0;
    [self dualPanelRangeMin:&minLeft max:&maxLeft usable:&usable];
    if (usable <= 0.0) return;
    if (pan.state == UIGestureRecognizerStateBegan) {
        self.dragStartSplitFraction = self.dualSplitFraction;
        self.dragStartLeftWidth = round(usable * self.dualSplitFraction);
        self.draggingHandle = YES;
        self.dragHitLimit = NO;
        self.dragWillCollapse = NO;
    }
    CGFloat proposed = self.dragStartLeftWidth + [pan translationInView:self.view].x;
    CGFloat collapseDistance = MIN(96.0, MAX(48.0, (usable - maxLeft) * 0.4));
    CGFloat collapseThreshold = maxLeft + collapseDistance;

    if (proposed <= minLeft) {
        self.dualSplitFraction = minLeft / usable;
        [self layoutPanes];
        self.paneNavigationController.view.alpha = 1.0;
        self.shadow.alpha = 1.0;
        if (!self.dragHitLimit) [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
        self.dragHitLimit = YES;
        self.dragWillCollapse = NO;
    } else if (proposed < maxLeft) {
        self.dualSplitFraction = proposed / usable;
        [self layoutPanes];
        self.paneNavigationController.view.alpha = 1.0;
        self.shadow.alpha = 1.0;
        self.dragHitLimit = NO;
        self.dragWillCollapse = NO;
    } else {
        CGFloat overDrag = proposed - maxLeft;
        CGFloat visualLeftWidth = MIN(usable + RCSplitDualGap, proposed);
        CGFloat progress = collapseDistance > 0.0 ? MIN(1.0, overDrag / collapseDistance) : 1.0;
        CGFloat paneAlpha = 1.0 - (progress * 0.45);
        [self layoutSplitWithLeftWidth:visualLeftWidth paneAlpha:paneAlpha];
        BOOL willCollapse = (proposed >= collapseThreshold);
        if (willCollapse && !self.dragWillCollapse) {
            [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
        } else if (!willCollapse && !self.dragHitLimit) {
            [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
        }
        self.dragWillCollapse = willCollapse;
        self.dragHitLimit = YES;
    }

    if (pan.state == UIGestureRecognizerStateEnded || pan.state == UIGestureRecognizerStateCancelled || pan.state == UIGestureRecognizerStateFailed) {
        BOOL shouldCollapse = (pan.state == UIGestureRecognizerStateEnded) && self.dragWillCollapse;
        self.draggingHandle = NO;
        self.dragWillCollapse = NO;
        self.dragHitLimit = NO;
        if (shouldCollapse) {
            // Keep the user's preferred split width for the next trigger they tap;
            // the Landscape Split setting itself stays enabled.
            self.dualSplitFraction = self.dragStartSplitFraction;
            [self closePaneAnimated:YES];
        } else if (proposed >= maxLeft) {
            self.dualSplitFraction = maxLeft / usable;
            [[NSUserDefaults standardUserDefaults] setDouble:self.dualSplitFraction forKey:RCSplitDualFractionKey];
            __weak typeof(self) weakSelf = self;
            [self animateSplit:0.22 damping:RCSplitOpenDamping animations:^{
                __strong typeof(weakSelf) self = weakSelf;
                if (!self) return;
                [self layoutPanes];
                self.paneNavigationController.view.alpha = 1.0;
                self.shadow.alpha = 1.0;
            } completion:nil];
        } else {
            self.paneNavigationController.view.alpha = 1.0;
            self.shadow.alpha = 1.0;
            [[NSUserDefaults standardUserDefaults] setDouble:self.dualSplitFraction forKey:RCSplitDualFractionKey];
        }
    }
}

- (void)nudgeDualSplitBy:(CGFloat)dx {
    if (!self.paneShown) return;
    CGFloat minLeft = 0.0, maxLeft = 0.0, usable = 0.0;
    [self dualPanelRangeMin:&minLeft max:&maxLeft usable:&usable];
    if (usable <= 0.0) return;
    CGFloat left = round(usable * self.dualSplitFraction) + dx;
    left = MAX(minLeft, MIN(maxLeft, left));
    self.dualSplitFraction = left / usable;
    [[NSUserDefaults standardUserDefaults] setDouble:self.dualSplitFraction forKey:RCSplitDualFractionKey];
    [self layoutPanes];
}

#pragma mark - Opening and hand-offs

// The single entrance: a tap on a row or tile, a creation flow, or a URL route. YES when the
// pane took it; NO when the split is not in use here.
- (BOOL)openTriggerInPane:(NSString *)triggerKey {
    if (!triggerKey.length) return NO;
    if (!RCLandscapeSplitEnabled() || ![self inLandscape]) return NO;
    UINavigationController *primary = self.primaryNavigationController;
    BOOL wasShown = self.paneShown;
    // A creation flow (New Trigger menu, a picker) sits above the list: pop back to it so the
    // pane can show the trigger that was made
    if (primary.viewControllers.count > 1) [primary popToRootViewControllerAnimated:NO];
    NSString *shownKey = self.paneTriggerKey;
    BOOL sameKey = shownKey.length > 0 && [shownKey isEqualToString:triggerKey];
    if (!shownKey.length) {
        [self openPaneWithTriggerKey:triggerKey];
    } else if (sameKey && wasShown) {
        [self closePaneAnimated:YES];
    } else if (sameKey) {
        // The pane was kept alive under a creation flow: show it again
        [self showPaneAgain];
    } else {
        [self swapPaneToTriggerKey:triggerKey];
    }
    return YES;
}

- (void)showPaneAgain {
    if (!self.paneTriggerKey.length || !self.paneNavigationController) return;
    self.paneShown = YES;
    self.triggersVC.splitPaneOpen = YES;
    [self layoutPanes];
    [self applyPaneVisibility];
}

// The list is back on top: the split shows again with the trigger in the pane (if there is one)
- (void)updateSplitForNavChangeAnimated:(BOOL)animated {
    BOOL atList = self.primaryNavigationController.topViewController == self.triggersVC;
    BOOL want = RCLandscapeSplitEnabled() && [self inLandscape] && atList &&
                self.paneTriggerKey.length > 0 && self.paneNavigationController != nil;
    if (want == self.paneShown) return;
    self.paneShown = want;
    self.triggersVC.splitPaneOpen = want;
    id<UIViewControllerTransitionCoordinator> coordinator = self.primaryNavigationController.transitionCoordinator;
    if (coordinator) {
        __weak typeof(self) weakSelf = self;
        [coordinator animateAlongsideTransition:^(__unused id<UIViewControllerTransitionCoordinatorContext> context) {
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) return;
            [self layoutPanes];
            [self applyPaneVisibility];
        } completion:nil];
    } else {
        [self layoutPanes];
        [self applyPaneVisibility];
    }
}

// The actions screen (and anything pushed over it) sitting above the list moves into the pane
- (void)movePrimaryStackToPane {
    UINavigationController *primary = self.primaryNavigationController;
    NSArray<UIViewController *> *stack = primary.viewControllers;
    if (stack.count < 2 || ![stack[1] isKindOfClass:[RCActionsViewController class]]) return;
    RCActionsViewController *actionsVC = (RCActionsViewController *)stack[1];
    NSString *triggerKey = actionsVC.triggerKey;
    if (!triggerKey.length) return;
    NSArray<UIViewController *> *moved = [stack subarrayWithRange:NSMakeRange(1, stack.count - 1)];
    [self preparePaneStack:moved];
    self.paneTriggerKey = triggerKey;
    self.triggersVC.highlightedTriggerKey = triggerKey;
    self.paneShown = YES;
    self.triggersVC.splitPaneOpen = YES;
    [self buildPaneWithStack:moved];
    [primary setViewControllers:@[self.triggersVC] animated:NO];
}

// The pane's screens move onto the primary stack (to portrait, or the setting turned off), so
// the user lands on exactly the screen they had
- (void)movePaneStackToPrimary {
    UINavigationController *paneNav = self.paneNavigationController;
    if (!paneNav) return;
    NSArray<UIViewController *> *screens = [paneNav.viewControllers copy];
    [self releasePaneStack:screens];
    NSMutableArray<UIViewController *> *stack = [NSMutableArray arrayWithObject:self.triggersVC];
    [stack addObjectsFromArray:screens];
    self.paneNavigationController = nil;
    self.paneShown = NO;
    self.paneTriggerKey = nil;
    self.triggersVC.highlightedTriggerKey = nil;
    self.triggersVC.splitPaneOpen = NO;
    self.shadow.hidden = YES;
    self.sidebarShadow.hidden = YES;
    self.handle.hidden = YES;
    [paneNav willMoveToParentViewController:nil];
    [paneNav.view removeFromSuperview];
    [paneNav removeFromParentViewController];
    [self.primaryNavigationController setViewControllers:stack animated:NO];
}

// The split goes away: the pane's screens go up onto the list's navigation controller, or the
// pane was hidden under a screen above the list and just closes
- (void)collapsePane {
    if (self.paneTriggerKey.length) {
        if (self.paneShown && self.primaryNavigationController.topViewController == self.triggersVC) {
            [self movePaneStackToPrimary];
        } else {
            [self tearDownPane];
        }
    }
    self.paneShown = NO;
    self.paneTriggerKey = nil;
    self.triggersVC.highlightedTriggerKey = nil;
    self.triggersVC.splitPaneOpen = NO;
}

#pragma mark - Rotation

- (void)viewWillTransitionToSize:(CGSize)size withTransitionCoordinator:(id<UIViewControllerTransitionCoordinator>)coordinator {
    [super viewWillTransitionToSize:size withTransitionCoordinator:coordinator];
    if (!self.view.window) return;
    BOOL landscape = size.width > size.height;
    self.rotating = YES;
    self.rotationLandscape = landscape;
    __weak typeof(self) weakSelf = self;
    [coordinator animateAlongsideTransition:^(__unused id<UIViewControllerTransitionCoordinatorContext> context) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        [self rotateToLandscape:landscape];
    } completion:^(__unused id<UIViewControllerTransitionCoordinatorContext> context) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        self.rotating = NO;
        [self layoutPanes];
        [self applyPaneVisibility];
    }];
}

// Moves the screen the user is on between the two navigation controllers: nothing is
// recreated, so edits and scroll positions are kept
- (void)rotateToLandscape:(BOOL)landscape {
    if (landscape) {
        if (RCLandscapeSplitEnabled()) {
            // Portrait → landscape: an actions screen above the list (with anything pushed over
            // it) moves into the pane, and its trigger is selected
            [self movePrimaryStackToPane];
            // A pane kept alive under a screen above the list shows again once the list is on top
            if (!self.paneShown && self.paneTriggerKey.length && self.paneNavigationController &&
                self.primaryNavigationController.topViewController == self.triggersVC) {
                self.paneShown = YES;
                self.triggersVC.splitPaneOpen = YES;
            }
        }
    } else {
        [self collapsePane];
    }
    [self layoutPanes];
    [self applyPaneVisibility];
}

- (void)orientationBackstop:(NSNotification *)note {
    if (self.rotating) return;
    [self updateSplitForNavChangeAnimated:NO];
}

#pragma mark - Notifications

- (void)splitSettingChanged:(NSNotification *)note {
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        if (RCLandscapeSplitEnabled()) {
            // On, in landscape: an actions screen sitting on the list's stack moves into the pane
            if ([self inLandscape]) {
                [self movePrimaryStackToPane];
                if (self.paneTriggerKey.length && self.paneNavigationController &&
                    self.primaryNavigationController.topViewController == self.triggersVC) {
                    self.paneShown = YES;
                    self.triggersVC.splitPaneOpen = YES;
                }
            }
            [self layoutPanes];
            [self applyPaneVisibility];
        } else {
            // Off: closes with the same hand-off as rotating to portrait
            [self collapsePane];
            [self layoutPanes];
            [self applyPaneVisibility];
        }
    });
}

- (void)configChanged:(NSNotification *)note {
    if (!self.paneTriggerKey.length) return;
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        if (!self.paneTriggerKey.length) return;
        RCConfigManager *cm = [RCConfigManager sharedManager];
        if (![cm triggerDataForKey:self.paneTriggerKey]) {
            // The trigger shown in the pane was deleted: the pane closes and the selection clears
            [self closePaneAnimated:self.view.window != nil];
            return;
        }
        // Its key moved (a multi-finger count): the highlight follows it
        UIViewController *root = self.paneNavigationController.viewControllers.firstObject;
        if (![root isKindOfClass:[RCActionsViewController class]]) return;
        NSString *key = ((RCActionsViewController *)root).triggerKey;
        if (key.length && ![key isEqualToString:self.paneTriggerKey]) {
            self.paneTriggerKey = key;
            self.triggersVC.highlightedTriggerKey = key;
        }
    });
}

#pragma mark - Primary navigation

- (void)navigationController:(UINavigationController *)navigationController willShowViewController:(UIViewController *)viewController animated:(BOOL)animated {
    if (navigationController != self.primaryNavigationController) return;
    [self updateSplitForNavChangeAnimated:animated];
}

@end
