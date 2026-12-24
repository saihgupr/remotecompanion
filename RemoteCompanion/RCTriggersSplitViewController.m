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

// Half and half: the list takes half the window's width, the pane the rest, less the 1 pt divider
static const CGFloat RCSplitDividerWidth = 1.0;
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
// The seam: a hairline and the pane's leading shadow
@property (nonatomic, strong) UIView *divider;
@property (nonatomic, strong) UIView *shadow;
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

    UINavigationController *primary = self.primaryNavigationController;
    primary.view.frame = self.view.bounds;
    primary.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self addChildViewController:primary];
    [self.view addSubview:primary.view];
    [primary didMoveToParentViewController:self];

    // The shadow sits over the list, under the pane; its path is the pane's rectangle, so the
    // soft edge falls on the list beside it
    self.shadow = [[UIView alloc] initWithFrame:CGRectZero];
    self.shadow.userInteractionEnabled = NO;
    self.shadow.hidden = YES;
    self.shadow.backgroundColor = [UIColor clearColor];
    self.shadow.layer.shadowColor = [UIColor blackColor].CGColor;
    self.shadow.layer.shadowOpacity = 0.22;
    self.shadow.layer.shadowRadius = 12.0;
    self.shadow.layer.shadowOffset = CGSizeZero;
    [self.view addSubview:self.shadow];

    self.divider = [[UIView alloc] initWithFrame:CGRectZero];
    self.divider.userInteractionEnabled = NO;
    self.divider.hidden = YES;
    [self.view addSubview:self.divider];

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
    if (self.rotating || self.animator) return;
    [self layoutPanes];
}

- (UIViewController *)childForStatusBarStyle {
    return self.primaryNavigationController;
}

#pragma mark - Appearance

- (void)applyTweaks {
    RCConfigManager *cm = [RCConfigManager sharedManager];
    self.view.backgroundColor = [cm tweakColorForKey:@"mainBackground" defaultVal:0.09];
    self.divider.backgroundColor = [[cm tweakColorForKey:@"separators" defaultVal:0.30] colorWithAlphaComponent:0.6];
    if (self.paneNavigationController) self.paneNavigationController.view.backgroundColor = self.view.backgroundColor;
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

- (CGFloat)listWidthForWidth:(CGFloat)width {
    return round(width / 2.0);
}

// Places the two panes for the current state: the list full width, or the split with the
// divider and the shadow between them
- (void)layoutPanes {
    CGRect bounds = self.view.bounds;
    UINavigationController *paneNav = self.paneNavigationController;
    if (!self.paneShown || !paneNav) {
        self.primaryNavigationController.view.frame = bounds;
        self.divider.hidden = YES;
        self.shadow.hidden = YES;
        return;
    }
    CGFloat width = bounds.size.width, height = bounds.size.height;
    CGFloat left = [self listWidthForWidth:width];
    CGRect paneFrame = CGRectMake(left + RCSplitDividerWidth, 0, MAX(0, width - left - RCSplitDividerWidth), height);
    self.primaryNavigationController.view.frame = CGRectMake(0, 0, left, height);
    paneNav.view.frame = paneFrame;
    self.divider.frame = CGRectMake(left, 0, RCSplitDividerWidth, height);
    self.divider.hidden = NO;
    self.shadow.frame = paneFrame;
    self.shadow.hidden = NO;
    self.shadow.layer.shadowPath = [UIBezierPath bezierPathWithRect:self.shadow.bounds].CGPath;
}

// Shows or hides the pane's views for the current state, without moving anything
- (void)applyPaneVisibility {
    UINavigationController *paneNav = self.paneNavigationController;
    BOOL shown = self.paneShown && paneNav != nil;
    if (paneNav) paneNav.view.hidden = !shown;
    self.divider.hidden = !shown;
    self.shadow.hidden = !shown;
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
    self.divider.hidden = YES;
    self.shadow.hidden = YES;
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
    CGFloat width = bounds.size.width;
    BOOL reduceMotion = UIAccessibilityIsReduceMotionEnabled();
    self.divider.alpha = 0;
    self.shadow.alpha = 0;
    self.divider.hidden = NO;
    self.shadow.hidden = NO;
    paneView.hidden = NO;
    if (reduceMotion) {
        // Reduce Motion: the new widths apply straight away and the pane only fades in
        paneView.alpha = 0;
        [self layoutPanes];
        __weak typeof(self) weakSelf = self;
        [self animateSplit:RCSplitFadeDuration damping:1.0 animations:^{
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) return;
            self.paneNavigationController.view.alpha = 1;
            self.divider.alpha = 1;
            self.shadow.alpha = 1;
        } completion:nil];
    } else {
        // The pane starts at the trailing edge and the list at full width, then they slide apart
        CGRect paneFrame = CGRectMake(width, 0, MAX(0, width - [self listWidthForWidth:width] - RCSplitDividerWidth), bounds.size.height);
        self.primaryNavigationController.view.frame = bounds;
        paneView.frame = paneFrame;
        paneView.transform = CGAffineTransformIdentity;
        __weak typeof(self) weakSelf = self;
        [self animateSplit:RCSplitOpenDuration damping:RCSplitOpenDamping animations:^{
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) return;
            [self layoutPanes];
            self.divider.alpha = 1;
            self.shadow.alpha = 1;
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
        self.divider.hidden = NO;
        self.shadow.hidden = NO;
        self.divider.alpha = 1;
        self.shadow.alpha = 1;
        [self animateSplit:RCSplitFadeDuration damping:1.0 animations:^{
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) return;
            paneView.alpha = 0;
            self.divider.alpha = 0;
            self.shadow.alpha = 0;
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
        CGFloat width = bounds.size.width;
        self.primaryNavigationController.view.frame = bounds;
        CGRect frame = paneView.frame;
        frame.origin.x = width;
        paneView.frame = frame;
        CGRect shadowFrame = self.shadow.frame;
        shadowFrame.origin.x = width;
        self.shadow.frame = shadowFrame;
        CGRect dividerFrame = self.divider.frame;
        dividerFrame.origin.x = width;
        self.divider.frame = dividerFrame;
        self.divider.alpha = 0;
        self.shadow.alpha = 0;
    } completion:^(BOOL finished) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || !finished) return; // another tap took over
        [self tearDownPane];
        [self layoutPanes];
    }];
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
    self.divider.hidden = YES;
    self.shadow.hidden = YES;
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
