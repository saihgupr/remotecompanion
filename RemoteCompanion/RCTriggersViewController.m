#import "RCTriggerCatalog.h"
#import "RCTriggersViewController.h"
#import "RCConfigManager.h"
#import "RCSectionCardView.h"
#import "RCActionsViewController.h"
#import "RCNewTriggerViewController.h"
#import "RCNotificationTapTriggerViewController.h"
#import "RCSettingsViewController.h"
#import "RCFocusTriggerViewController.h"
#import "RCControlCenterTriggerViewController.h"
#import "RCWidgetButtonTriggerViewController.h"
#import "RCWidgetStore.h"
#import "RCAddOnCatalog.h"
#import "RCAddOnTriggersViewController.h"
#import "RCNFCTriggerViewController.h"
#import <notify.h>
#import "RCWiFiTriggerViewController.h"
#import "RCLocationTriggerViewController.h"
#import "RCBluetoothTriggerViewController.h"
#import "RCAudioOutputTriggerViewController.h"
#import "RCBatteryTriggerViewController.h"
#import "RCSequenceEditedTriggerViewController.h"
#import "RCWrapSizing.h"
#import "RCAppPickerViewController.h"
#import "RCAppMenuItemViewController.h"
#import "RCNotificationTriggerViewController.h"
#import "RCChainTriggerViewController.h"
#import "RCScheduledTriggerViewController.h"
#import "RCMQTTTriggerViewController.h"
#import "RCCategoryBar.h"
#import "RCSectionIndexBar.h"
#import "RCActionTile.h"
#import "RCTriggersGrid.h"
#import "RCTriggerIcons.h"
#import "RCServerClient.h"
#import "RCToastPill.h"
#import "RCSSHHostEditorViewController.h"
#import "RCSSHSettingsViewController.h"
#import "RCDevicePickerViewController.h"

#define kSimulateNotificationPrefix "com.pizzaman.rc.simulate."

// Grows to show the whole title and subtitle, never below the usual row height
@interface RCTriggerCell : UITableViewCell
@end

@implementation RCTriggerCell
- (CGSize)systemLayoutSizeFittingSize:(CGSize)targetSize withHorizontalFittingPriority:(UILayoutPriority)horizontalFittingPriority verticalFittingPriority:(UILayoutPriority)verticalFittingPriority {
    if (![[NSUserDefaults standardUserDefaults] boolForKey:@"RCWrapLongNamesEnabled"]) return CGSizeMake(targetSize.width, 64.0);
    return CGSizeMake(targetSize.width, RCWrappedCellHeight(self, targetSize.width, 64.0));
}
@end

// Sits in self.view above the scroll view (never inside UITableView at negative y, which caused
// UIKit first-responder auto-scroll to add a blank gap when tapping the search field). Passes
// non-control drags through to the scroll view underneath unless pinned over filtered rows.
@interface RCTopHeaderView : UIView
@property (nonatomic, weak) UIView *searchFieldContainer;
@property (nonatomic, weak) UIControl *searchField;
@property (nonatomic, assign) BOOL absorbsTouches;
@end

@implementation RCTopHeaderView
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    if (!hit) return nil;
    if ([hit isKindOfClass:[UIControl class]]) return hit;
    if (self.searchFieldContainer && (hit == self.searchFieldContainer || [hit isDescendantOfView:self.searchFieldContainer])) {
        return self.searchField ?: hit;
    }
    return self.absorbsTouches ? hit : nil;
}
@end

#pragma mark - Empty state

static UIFont *RCEmptyTitleFont(CGFloat size) {
    UIFont *font = [UIFont systemFontOfSize:size weight:UIFontWeightBold];
    if (@available(iOS 13.0, *)) {
        UIFontDescriptor *descriptor = [font.fontDescriptor fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded];
        if (descriptor) return [UIFont fontWithDescriptor:descriptor size:size];
    }
    return font;
}

static UIFont *RCEmptyScaledFont(UIFont *font) {
    if (@available(iOS 11.0, *)) return [[UIFontMetrics defaultMetrics] scaledFontForFont:font];
    return font;
}

// The Triggers screen with nothing added yet: a short invitation and a button to start.
@interface RCEmptyTriggersView : UIView
@property (nonatomic, copy) void (^onAdd)(void);
@property (nonatomic, weak) UINavigationBar *navigationBar;
@end

@implementation RCEmptyTriggersView {
    UIImageView *_iconView;
    UILabel *_eyebrowLabel;
    UILabel *_titleLabel;
    UILabel *_bodyLabel;
    UIButton *_addButton;
    CAGradientLayer *_glowLayer;
    BOOL _introPlayed;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;

        // A soft blue halo behind the icon, so the empty screen has depth instead of a flat gap
        _glowLayer = [CAGradientLayer layer];
        _glowLayer.type = kCAGradientLayerRadial;
        _glowLayer.startPoint = CGPointMake(0.5, 0.5);
        _glowLayer.endPoint = CGPointMake(1.0, 1.0);
        [self.layer addSublayer:_glowLayer];

        _iconView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"hand.tap.fill"]];
        _iconView.contentMode = UIViewContentModeCenter;
        _iconView.tintColor = [UIColor systemBlueColor];
        _iconView.backgroundColor = [[UIColor systemBlueColor] colorWithAlphaComponent:0.12];
        _iconView.layer.cornerRadius = 34;
        _iconView.layer.cornerCurve = kCACornerCurveContinuous;
        [_iconView setPreferredSymbolConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:34 weight:UIImageSymbolWeightRegular]];
        [self addSubview:_iconView];

        _eyebrowLabel = [[UILabel alloc] init];
        _eyebrowLabel.attributedText = [[NSAttributedString alloc] initWithString:@"GET STARTED" attributes:@{
            NSFontAttributeName: [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold],
            NSForegroundColorAttributeName: [UIColor systemBlueColor],
            NSKernAttributeName: @1.4
        }];
        _eyebrowLabel.textAlignment = NSTextAlignmentCenter;
        [self addSubview:_eyebrowLabel];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.text = @"Add your first trigger";
        _titleLabel.font = RCEmptyScaledFont(RCEmptyTitleFont(25));
        _titleLabel.textColor = [UIColor labelColor];
        _titleLabel.textAlignment = NSTextAlignmentCenter;
        _titleLabel.numberOfLines = 0;
        _titleLabel.adjustsFontForContentSizeCategory = YES;
        [self addSubview:_titleLabel];

        _bodyLabel = [[UILabel alloc] init];
        _bodyLabel.text = @"Pick a button, gesture, app, or schedule, then choose the action it runs.";
        _bodyLabel.font = RCEmptyScaledFont([UIFont systemFontOfSize:15.5]);
        _bodyLabel.textColor = [UIColor secondaryLabelColor];
        _bodyLabel.textAlignment = NSTextAlignmentCenter;
        _bodyLabel.numberOfLines = 0;
        _bodyLabel.adjustsFontForContentSizeCategory = YES;
        [self addSubview:_bodyLabel];

        _addButton = [UIButton buttonWithType:UIButtonTypeSystem];
        [_addButton setTitle:@"Add a Trigger" forState:UIControlStateNormal];
        [_addButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        _addButton.titleLabel.font = RCEmptyScaledFont([UIFont systemFontOfSize:17 weight:UIFontWeightSemibold]);
        _addButton.titleLabel.adjustsFontForContentSizeCategory = YES;
        _addButton.backgroundColor = [UIColor systemBlueColor];
        _addButton.layer.cornerCurve = kCACornerCurveContinuous;
        [_addButton addTarget:self action:@selector(addTapped) forControlEvents:UIControlEventTouchUpInside];
        _addButton.accessibilityLabel = @"Add a Trigger";
        [self addSubview:_addButton];
    }
    return self;
}

- (void)addTapped {
    if (self.onAdd) self.onAdd();
}

- (void)setHidden:(BOOL)hidden {
    [super setHidden:hidden];
    if (hidden) _introPlayed = NO;
}

// Only the button takes touches; everything else falls through to the Triggers screen and
// the + button underneath (the copy is decoration)
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    return hit == self ? nil : hit;
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    BOOL relayout = NO;
    if (@available(iOS 13.0, *)) {
        if ([self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection]) relayout = YES;
    }
    if (previousTraitCollection && self.traitCollection.preferredContentSizeCategory != previousTraitCollection.preferredContentSizeCategory) relayout = YES;
    if (relayout) [self setNeedsLayout];
}

// A staggered entrance for the copy and button, and one soft pop for the icon. Skipped
// when Reduce Motion is on.
- (void)playIntro {
    if (_introPlayed) return;
    _introPlayed = YES;
    BOOL reduceMotion = UIAccessibilityIsReduceMotionEnabled();
    if (reduceMotion) {
        for (UIView *view in @[_iconView, _eyebrowLabel, _titleLabel, _bodyLabel, _addButton]) {
            view.alpha = 1;
            view.transform = CGAffineTransformIdentity;
        }
        _glowLayer.opacity = 1;
        return;
    }

    for (UIView *view in @[_eyebrowLabel, _titleLabel, _bodyLabel, _addButton]) {
        view.alpha = 0;
        view.transform = CGAffineTransformMakeTranslation(0, 10);
    }
    _iconView.alpha = 0;
    _iconView.transform = CGAffineTransformMakeScale(0.86, 0.86);
    _glowLayer.opacity = 0;

    CABasicAnimation *glow = [CABasicAnimation animationWithKeyPath:@"opacity"];
    glow.fromValue = @0;
    glow.toValue = @1;
    glow.duration = 0.38;
    glow.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    _glowLayer.opacity = 1;
    [_glowLayer addAnimation:glow forKey:@"intro"];

    [UIView animateWithDuration:0.38 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        self->_iconView.alpha = 1;
        self->_iconView.transform = CGAffineTransformIdentity;
    } completion:nil];

    NSArray *copyViews = @[_eyebrowLabel, _titleLabel, _bodyLabel, _addButton];
    [copyViews enumerateObjectsUsingBlock:^(UIView *view, NSUInteger index, __unused BOOL *stop) {
        [UIView animateWithDuration:0.32 delay:0.08 + index * 0.06 options:UIViewAnimationOptionCurveEaseOut animations:^{
            view.alpha = 1;
            view.transform = CGAffineTransformIdentity;
        } completion:nil];
    }];
}

- (void)layoutSubviews {
    [super layoutSubviews];

    CGFloat width = CGRectGetWidth(self.bounds);
    CGFloat side = MIN(320, width - 48);
    CGRect navFrame = self.navigationBar ? [self.navigationBar convertRect:self.navigationBar.bounds toView:self] : CGRectMake(0, 0, width, 0);
    CGFloat navBottom = CGRectGetMaxY(navFrame);

    CGSize eyebrowSize = [_eyebrowLabel sizeThatFits:CGSizeMake(side, CGFLOAT_MAX)];
    CGSize titleSize = [_titleLabel sizeThatFits:CGSizeMake(side, CGFLOAT_MAX)];
    CGSize bodySize = [_bodyLabel sizeThatFits:CGSizeMake(side, CGFLOAT_MAX)];
    UIFont *buttonFont = _addButton.titleLabel.font;
    CGFloat buttonHeight = MAX(46, ceil(buttonFont.lineHeight + 24));
    CGFloat buttonWidth = MIN(side, MAX(184, ceil([_addButton.titleLabel sizeThatFits:CGSizeMake(side, CGFLOAT_MAX)].width + 48)));

    CGFloat total = 68 + 14 + eyebrowSize.height + 8 + titleSize.height + 10 + bodySize.height + 22 + buttonHeight;
    CGFloat top = navBottom + 56;
    CGFloat bottomRoom = CGRectGetHeight(self.bounds) - 48;
    if (top + total > bottomRoom) top = navBottom + 24;
    CGFloat y = top + MAX(0, (bottomRoom - top - total) * 0.25);
    CGFloat centerX = CGRectGetMidX(self.bounds);

    BOOL light = NO;
    if (@available(iOS 13.0, *)) light = self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleLight;
    UIColor *blue = [UIColor systemBlueColor];
    _glowLayer.colors = @[
        (id)[blue colorWithAlphaComponent:(light ? 0.10 : 0.20)].CGColor,
        (id)[blue colorWithAlphaComponent:0].CGColor
    ];
    _glowLayer.frame = CGRectMake(centerX - 96, y + 34 - 96, 192, 192);

    _iconView.frame = CGRectMake(centerX - 34, y, 68, 68);
    y += 68 + 14;
    _eyebrowLabel.frame = CGRectMake(centerX - side / 2, y, side, eyebrowSize.height);
    y += eyebrowSize.height + 8;
    _titleLabel.frame = CGRectMake(centerX - side / 2, y, side, titleSize.height);
    y += titleSize.height + 10;
    _bodyLabel.frame = CGRectMake(centerX - side / 2, y, side, bodySize.height);
    y += bodySize.height + 22;
    _addButton.frame = CGRectMake(centerX - buttonWidth / 2, y, buttonWidth, buttonHeight);
    _addButton.layer.cornerRadius = buttonHeight / 2;
}

@end

static const CGFloat RCSearchBarHeight = 52.0;
static const CGFloat RCSearchTopTolerance = 2.0;
static const CGFloat RCSearchRevealPullThreshold = 44.0;
static const CGFloat RCInlineTitleHeight = 46.0;
static const CGFloat RCPullRefreshThreshold = 74.0;
static const CGFloat RCPullRefreshIndicatorHeight = 44.0;

static void RCAppendSearchableString(id value, NSMutableArray<NSString *> *parts) {
    if (![value isKindOfClass:[NSString class]]) return;
    NSString *trimmed = [(NSString *)value stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length > 0) [parts addObject:trimmed];
}

static void RCAppendSearchableActionObject(id object, RCConfigManager *config, NSMutableArray<NSString *> *parts, BOOL formatStrings, NSUInteger depth) {
    if (!object || depth > 16) return;
    if ([object isKindOfClass:[NSString class]]) {
        RCAppendSearchableString(object, parts);
        if (formatStrings && config) {
            RCAppendSearchableString([config nameForCommand:object truncate:NO], parts);
        }
        return;
    }
    if ([object isKindOfClass:[NSArray class]]) {
        for (id item in (NSArray *)object) {
            RCAppendSearchableActionObject(item, config, parts, formatStrings, depth + 1);
        }
        return;
    }
    if ([object isKindOfClass:[NSDictionary class]]) {
        NSDictionary *dict = (NSDictionary *)object;
        if (config && (dict[@"command"] || dict[@"type"])) {
            RCAppendSearchableString([config nameForCommand:dict truncate:NO], parts);
        }
        static NSSet<NSString *> *textFields;
        static NSSet<NSString *> *nestedActionKeys;
        static dispatch_once_t onceToken;
        dispatch_once(&onceToken, ^{
            textFields = [NSSet setWithArray:@[@"command", @"conditionTitle", @"expectedTitle", @"name", @"title"]];
            nestedActionKeys = [NSSet setWithArray:@[@"actions", @"then", @"else", @"commands", @"steps", @"items", @"body", @"elseActions", @"thenActions"]];
        });
        for (NSString *field in textFields) {
            id value = dict[field];
            if ([value isKindOfClass:[NSString class]]) {
                RCAppendSearchableString(value, parts);
            } else if ([value isKindOfClass:[NSDictionary class]] || [value isKindOfClass:[NSArray class]]) {
                RCAppendSearchableActionObject(value, config, parts, [field isEqualToString:@"command"], depth + 1);
            }
        }
        for (id key in dict) {
            if ([textFields containsObject:key]) continue;
            id value = dict[key];
            if ([value isKindOfClass:[NSDictionary class]] || [value isKindOfClass:[NSArray class]]) {
                BOOL isActionList = [key isKindOfClass:[NSString class]] && [nestedActionKeys containsObject:key];
                RCAppendSearchableActionObject(value, config, parts, isActionList, depth + 1);
            }
        }
    }
}

@interface RCTriggersViewController () <RCTriggersGridSource, UITextFieldDelegate>
// Compact: the grid, its pull-to-refresh, and the bar buttons without Edit
@property (nonatomic, strong) RCTriggersGrid *grid;
@property (nonatomic, strong) UIRefreshControl *gridRefresh;
@property (nonatomic, assign) BOOL pausedByAction; // Resume shows at the top left
@property (nonatomic, strong) UIBarButtonItem *resumeItem;
@property (nonatomic, assign) UITableViewStyle tableStyle;
@property (nonatomic, strong) NSArray<NSArray<NSString *> *> *allSections;
@property (nonatomic, strong) NSArray<NSString *> *allSectionTitles;
@property (nonatomic, strong) NSArray<NSArray<NSString *> *> *sections;
@property (nonatomic, strong) NSArray<NSString *> *sectionTitles;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSString *> *triggerSectionByKey;
@property (nonatomic, strong) NSSet<NSString *> *favoriteKeySet;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSString *> *searchTextCache;
@property (nonatomic, copy) NSString *searchText;
@property (nonatomic, assign) BOOL needsInitialScrollOffset;
@property (nonatomic, assign) CGFloat lastSettledOffsetFromOpen;
@property (nonatomic, assign) BOOL shouldTuckSearchOnReturn;
@property (nonatomic, assign) BOOL leaving; // sliding out under a trigger being opened
@property (nonatomic, assign) CGFloat leavingOffset;
@property (nonatomic, assign) BOOL dragStartedAtTop;
@property (nonatomic, assign) BOOL dragStartedWithSearchOpen;
@property (nonatomic, assign) BOOL refreshLatched;
@property (nonatomic, strong) UILabel *navTitleLabel;
@property (nonatomic, strong) RCTopHeaderView *topHeaderView;
@property (nonatomic, strong) UIView *inlineTitleView;
@property (nonatomic, strong) UILabel *inlineTitleLabel;
@property (nonatomic, strong) UIView *searchBarContainer;
@property (nonatomic, strong) UIView *searchFieldContainer;
@property (nonatomic, strong) UIImageView *searchIconView;
@property (nonatomic, strong) UITextField *searchField;
@property (nonatomic, strong) UIButton *searchClearButton;
@property (nonatomic, strong) UIButton *searchCancelButton;
@property (nonatomic, strong) UIView *searchBottomLine;
@property (nonatomic, weak) UIScrollView *headerInsetScrollView;
@property (nonatomic, assign) CGFloat headerInsetAmount;
@property (nonatomic, strong) UIView *pullIndicatorView;
@property (nonatomic, strong) UIActivityIndicatorView *pullSpinner;
@property (nonatomic, assign) BOOL pullTrackingActive;
@property (nonatomic, assign) BOOL isRefreshing;
@property (nonatomic, weak) UIScrollView *refreshInsetScrollView;
@property (nonatomic, assign) BOOL refreshInsetApplied;
@property (nonatomic, strong) UIImpactFeedbackGenerator *pullLightFeedback;
@property (nonatomic, strong) UIImpactFeedbackGenerator *pullMediumFeedback;
@property (nonatomic, strong) UIView *noMatchesView;
@property (nonatomic, strong) UIImageView *noMatchesIconView;
@property (nonatomic, strong) UILabel *noMatchesTitleLabel;
@property (nonatomic, strong) UILabel *noMatchesBodyLabel;
@property (nonatomic, strong) UIButton *noMatchesClearButton;
@property (nonatomic, assign) CGFloat keyboardOverlapHeight;
// Category bar: the section shown on its own, or nil for all. Kept by title because
// sections come and go (Favorites, NFC, Wi-Fi, ... only appear when they have triggers).
@property (nonatomic, strong) RCCategoryBar *categoryBar;
// The section index down the left edge of the list (not the Compact grid)
@property (nonatomic, strong) RCSectionIndexBar *sectionIndexBar;
@property (nonatomic, copy) NSString *selectedCategoryTitle;
// The width the visible cells' card backgrounds were drawn for
@property (nonatomic, assign) CGFloat cardStyleWidth;
// Shown when no trigger has been added yet, over the list and the navigation bar
@property (nonatomic, strong) RCEmptyTriggersView *emptyView;
// The name and version footer under the list and the grid
@property (nonatomic, strong) UIView *tableFooterView;
@property (nonatomic, strong) UIView *gridFooterView;
@property (nonatomic, strong) RCToastPillView *shareToastPill;
@property (nonatomic, assign) NSUInteger shareToastGeneration;
- (void)updateSectionIndexBarAnimated:(BOOL)animated;
- (void)layoutSectionIndexBar;
@end

@implementation RCTriggersViewController

- (instancetype)initWithStyle:(UITableViewStyle)style {
    self = [super initWithNibName:nil bundle:nil];
    if (self) _tableStyle = style;
    return self;
}

// The table (List) fills the view; the grid (Compact) is added beside it in viewDidLoad
- (void)loadView {
    UIView *view = [[UIView alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.tableView = [[UITableView alloc] initWithFrame:view.bounds style:self.tableStyle];
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [view addSubview:self.tableView];
    self.view = view;
}

// Helper to get short friendly names for command strings
- (NSString *)nameForCommand:(NSString *)cmd truncate:(BOOL)shouldTruncate {
    return [[RCConfigManager sharedManager] nameForCommand:cmd truncate:shouldTruncate];
}

+ (NSString *)iconNameForTrigger:(NSString *)triggerKey {
    if (RCRuleIsEventKey(triggerKey)) {
        return [triggerKey isEqualToString:RCRuleEventCLICommandKey] ? @"terminal.fill" : @"doc.text.magnifyingglass";
    }
    if ([triggerKey hasPrefix:RCControlCenterButtonKeyPrefix]) {
        NSString *iconKey = [RCControlCenterTriggerViewController buttonKeyForTriggerKey:triggerKey] ?: triggerKey;
        NSString *icon = [[RCConfigManager sharedManager] triggerDataForKey:iconKey][@"icon"];
        return [icon isKindOfClass:[NSString class]] && icon.length ? icon : @"switch.2";
    }
    if ([triggerKey hasPrefix:RCWidgetButtonKeyPrefix]) {
        NSString *icon = [[RCConfigManager sharedManager] triggerDataForKey:triggerKey][@"icon"];
        return [icon isKindOfClass:[NSString class]] && icon.length ? icon : @"bolt.fill";
    }
    if ([triggerKey hasPrefix:@"app_menu_"]) {
        NSString *icon = [[RCConfigManager sharedManager] triggerDataForKey:triggerKey][@"icon"];
        return [icon isKindOfClass:[NSString class]] && icon.length ? icon : @"bolt.fill";
    }
    RCMultiFingerKind multiKind;
    NSInteger multiFingers = 0;
    if (RCMultiFingerParseKey(triggerKey, &multiKind, &multiFingers)) {
        if (multiKind == RCMultiFingerKindTap) return @"hand.tap";
        if (multiKind == RCMultiFingerKindRotateClockwise) return @"arrow.clockwise";
        if (multiKind == RCMultiFingerKindRotateCounterClockwise) return @"arrow.counterclockwise";
        return @"hand.draw";
    }
    if ([triggerKey isEqualToString:@"volume_up_then_down"] || [triggerKey isEqualToString:@"volume_down_then_up"]) return @"arrow.up.and.down.circle.fill";
    if ([triggerKey hasPrefix:@"trigger_statusbar_swipe_down"]) return @"chevron.compact.down";
    if ([triggerKey hasPrefix:@"trigger_bottom_swipe_up"]) return @"chevron.compact.up";
    if ([triggerKey hasPrefix:@"trigger_bottom_swipe_down"]) return @"chevron.compact.down";
    if ([triggerKey hasPrefix:@"trigger_bottombar"]) return @"square.stack.3d.up.fill";
    if ([triggerKey containsString:@"volume"]) return @"speaker.wave.2.fill";
    if ([triggerKey containsString:@"power"]) return @"power";
    if ([triggerKey containsString:@"statusbar"]) return @"hand.draw"; // Status bar / screen gestures
    if ([triggerKey containsString:@"home"]) return @"circle.circle"; // Home button
    if ([triggerKey containsString:@"ringer"]) return @"bell.fill";
    if ([triggerKey isEqualToString:@"trigger_watch_face"] || [triggerKey hasPrefix:@"trigger_watch_face_"]) {
        if (@available(iOS 14.0, *)) {
            if ([UIImage systemImageNamed:@"applewatch.watchface"]) return @"applewatch.watchface";
        }
        return @"applewatch";
    }
    if ([triggerKey isEqualToString:@"trigger_watch_connect"]) {
        if (@available(iOS 14.0, *)) return @"applewatch.radiowaves.left.and.right";
        return @"applewatch";
    }
    if ([triggerKey isEqualToString:@"trigger_watch_disconnect"]) {
        if (@available(iOS 15.0, *)) return @"applewatch.slash";
        return @"applewatch";
    }
    if ([triggerKey isEqualToString:@"trigger_watch_charging_start"]) return @"bolt.fill";
    if ([triggerKey isEqualToString:@"trigger_watch_charging_stop"]) return @"bolt.slash.fill";
    if ([triggerKey hasPrefix:@"trigger_watch_battery_above_"]) return @"battery.100";
    if ([triggerKey hasPrefix:@"trigger_watch_battery_below_"]) return @"battery.25";
    if ([triggerKey hasPrefix:@"trigger_watch_ping"]) {
        if (@available(iOS 14.0, *)) return @"applewatch.radiowaves.left.and.right";
        return @"bell.fill";
    }
    if ([triggerKey containsString:@"edge"]) {
        if (@available(iOS 14.2, *)) return @"iphone.homebutton.radiowaves.left.and.right";
        return @"hand.draw";
    }
    if ([triggerKey containsString:@"touchid"]) return @"touchid";
    if ([triggerKey hasPrefix:@"nfc_"]) return @"wave.3.right.circle.fill";
    if ([triggerKey hasPrefix:@"wifi_"]) return @"wifi";
    if ([triggerKey hasPrefix:@"loc_arrive_"]) return @"location.fill";
    if ([triggerKey hasPrefix:@"loc_leave_"]) return @"location.slash.fill";
    if ([triggerKey hasPrefix:@"trigger_device_focus_on"]) return @"moon.fill";
    if ([triggerKey hasPrefix:@"trigger_device_focus_off"]) return @"moon";
    if ([triggerKey hasPrefix:@"bt_"]) return @"bolt.horizontal.fill";
    if ([triggerKey hasPrefix:@"output_"]) return @"airplayaudio";
    if ([triggerKey hasPrefix:@"trigger_device_battery_above_"]) return @"battery.100";
    if ([triggerKey hasPrefix:@"trigger_device_battery_below_"]) return @"battery.25";
    if ([RCAddOnCatalog isAddOnTriggerKey:triggerKey]) return [RCAddOnCatalog iconForTriggerKey:triggerKey] ?: @"puzzlepiece.extension";
    if ([triggerKey hasPrefix:@"app_launch_"]) return @"app.badge";
    if ([triggerKey hasPrefix:@"app_exit_"]) return [UIImage systemImageNamed:@"rectangle.portrait.and.arrow.right"] ? @"rectangle.portrait.and.arrow.right" : @"arrow.right.square"; // iOS 15+
    if ([triggerKey hasPrefix:@"app_hold_"]) return @"hand.tap";
    if ([triggerKey hasPrefix:@"notiftap_"] || [triggerKey hasPrefix:@"notifbtn_"]) return @"bell.fill";
    if ([triggerKey hasPrefix:@"notif_"] || [triggerKey hasPrefix:@"notify_"]) return @"bell.badge.fill";
    if ([triggerKey hasPrefix:@"sched_"]) return @"clock.fill";
    if ([triggerKey hasPrefix:@"chain_"]) return @"link";
    if ([triggerKey hasPrefix:@"mqtt_"] || [triggerKey hasPrefix:@"mqtt_sub_"]) return @"antenna.radiowaves.left.and.right";
    if ([triggerKey isEqualToString:@"shake"]) return @"waveform.path.ecg";
    if ([triggerKey isEqualToString:@"trigger_power_connect"]) return @"bolt.fill";
    if ([triggerKey isEqualToString:@"trigger_power_disconnect"]) return @"bolt.slash.fill";
    if ([triggerKey isEqualToString:@"trigger_device_airplane_on"]) return @"airplane.circle.fill";
    if ([triggerKey isEqualToString:@"trigger_device_airplane_off"]) return @"airplane.circle";
    if ([triggerKey isEqualToString:@"trigger_device_camera_on"]) return @"camera.fill";
    if ([triggerKey isEqualToString:@"trigger_device_camera_off"]) return @"camera";
    if ([triggerKey isEqualToString:@"trigger_device_findmy_sound"]) return @"location.circle.fill";
    if ([triggerKey isEqualToString:@"trigger_carplay_connect"]) return @"car.fill";
    if ([triggerKey isEqualToString:@"trigger_carplay_disconnect"]) return @"car";
    if ([triggerKey isEqualToString:@"trigger_device_rotated_landscape"]) return @"iphone.landscape";
    if ([triggerKey isEqualToString:@"trigger_device_rotated_portrait"]) return @"iphone";
    // Physical orientation: arrows, since a symbol can't show the phone turned (the Triggers list
    // draws it instead: RCTriggerIcons). Apple's Landscape Left is the Home button on the right.
    if ([triggerKey isEqualToString:@"trigger_device_orientation_portrait_up"]) return @"arrow.up";
    if ([triggerKey isEqualToString:@"trigger_device_orientation_landscape_left"]) return @"arrow.left";
    if ([triggerKey isEqualToString:@"trigger_device_orientation_landscape_right"]) return @"arrow.right";
    if ([triggerKey isEqualToString:@"trigger_device_orientation_portrait_upside_down"]) return @"arrow.down";
    if ([triggerKey isEqualToString:@"trigger_device_lock"]) return @"lock.fill";
    if ([triggerKey isEqualToString:@"trigger_device_unlock"]) return @"lock.open.fill";
    if ([triggerKey isEqualToString:@"trigger_device_lock_screen_shown"]) return @"lock.square";
    if ([triggerKey isEqualToString:@"trigger_media_play"]) return @"play.fill";
    if ([triggerKey isEqualToString:@"trigger_media_pause"]) return @"pause.fill";
    if ([triggerKey isEqualToString:@"trigger_media_track_change"]) return @"forward.fill";
    if ([triggerKey isEqualToString:@"trigger_device_call_incoming"]) return @"phone.arrow.down.left";
    if ([triggerKey isEqualToString:@"trigger_device_call_start"]) return @"phone.fill";
    if ([triggerKey isEqualToString:@"trigger_device_call_end"]) return @"phone.down.fill";
    if ([triggerKey isEqualToString:@"trigger_sequence_edited"]) return @"square.and.pencil";
    return @"hand.tap"; // Default
}

- (void)viewDidLoad {
    [super viewDidLoad];
    
    self.navigationController.navigationBar.tintColor = [UIColor labelColor];
    
    // Keep prefersLargeTitles on the navigation bar for pushed screens, while rendering
    // the Triggers screen title inline inside the scroll view so the search bar sits above it.
    self.navigationController.navigationBar.prefersLargeTitles = YES;
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.title = @"";
    self.navTitleLabel = [[UILabel alloc] init];
    self.navTitleLabel.text = @"RemoteCompanion";
    self.navTitleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    self.navTitleLabel.textColor = [UIColor labelColor];
    self.navTitleLabel.textAlignment = NSTextAlignmentCenter;
    [self.navTitleLabel sizeToFit];
    self.navTitleLabel.alpha = 0.0;
    self.navTitleLabel.hidden = YES;
    self.navTitleLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    // Wrap the label so UINavigationBar push/pop transitions cannot animate its alpha back to 1
    UIView *navTitleContainer = [[UIView alloc] initWithFrame:self.navTitleLabel.bounds];
    navTitleContainer.userInteractionEnabled = NO;
    self.navTitleLabel.frame = navTitleContainer.bounds;
    [navTitleContainer addSubview:self.navTitleLabel];
    self.navigationItem.titleView = navTitleContainer;
    
    // Use default appearance for translucent blur
    // We do NOT set standardAppearance/scrollEdgeAppearance to opaque here anymore
    
    self.view.backgroundColor = [UIColor systemBackgroundColor];
    
    UIBarButtonItem *settingsItem = [[UIBarButtonItem alloc]
        initWithImage:[UIImage systemImageNamed:@"gear"]
        style:UIBarButtonItemStylePlain
        target:self
        action:@selector(openSettings)];

    UIBarButtonItem *addItem = [[UIBarButtonItem alloc]
        initWithImage:[UIImage systemImageNamed:@"plus"]
        style:UIBarButtonItemStylePlain
        target:self
        action:@selector(addNewItem)];
    addItem.accessibilityLabel = @"Add Trigger";
    addItem.accessibilityIdentifier = @"RCAddTriggerButton";

    self.navigationItem.rightBarButtonItems = @[settingsItem, addItem];
    
    // Long names (a device or app name, a chain of actions) wrap, and the row grows with them
    self.tableView.rowHeight = [[NSUserDefaults standardUserDefaults] boolForKey:@"RCWrapLongNamesEnabled"] ? UITableViewAutomaticDimension : 64.0;
    self.tableView.estimatedRowHeight = 64;
    self.tableView.alwaysBounceVertical = YES;
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    if (@available(iOS 15.0, *)) {
        // Spacing above headers is built into the header views instead (see
        // heightForHeaderInSection:), so the first one can sit close to the category bar
        self.tableView.sectionHeaderTopPadding = 0;
    }
    self.tableView.contentInset = UIEdgeInsetsMake(0, 0, 0, 0); // Reset inset since we have large titles handling spacing better now
    
    self.categoryBar = [[RCCategoryBar alloc] initWithWidth:self.view.bounds.size.width screen:RCLayoutTriggers];
    __weak typeof(self) weakSelf = self;
    self.categoryBar.onSelect = ^(NSInteger index) {
        weakSelf.selectedCategoryTitle = (index >= 0 && index < (NSInteger)weakSelf.sectionTitles.count) ? weakSelf.sectionTitles[index] : nil;
        [weakSelf.tableView reloadData];
        [weakSelf.grid reload];
        [weakSelf updateSectionIndexBarAnimated:YES];
    };
    [self.categoryBar attachToTableView:self.tableView];

    // The section index down the left edge: built by reloadTableData once the
    // sections are known, laid out with the view
    self.sectionIndexBar = [[RCSectionIndexBar alloc] initWithFrame:CGRectZero];
    self.sectionIndexBar.tableView = self.tableView;
    [self.view addSubview:self.sectionIndexBar];

    // Keep refreshControl unattached so UIKit doesn't fire refresh on a light pull;
    // our two-stage pull reveals search first and triggers handleRefresh deeper.
    self.refreshControl = [[UIRefreshControl alloc] init];
    self.refreshControl.tintColor = [UIColor systemGrayColor];

    self.pullLightFeedback = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    self.pullMediumFeedback = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];

    [self setupNoMatchesView];
    [self setupSearchBar];
    [self setupPullIndicator];
    self.needsInitialScrollOffset = YES;

    // Edit button will be shown/hidden based on favorites

    UILongPressGestureRecognizer *longPress = [[UILongPressGestureRecognizer alloc] 
        initWithTarget:self action:@selector(handleLongPress:)];
    longPress.minimumPressDuration = 0.5;
    [self.tableView addGestureRecognizer:longPress];
    
    self.navigationController.toolbarHidden = YES;
    
    // Listen for config changes
    [[NSNotificationCenter defaultCenter] addObserver:self 
                                             selector:@selector(handleConfigChanged:) 
                                                 name:RCConfigChangedNotification 
                                               object:nil];
                                               
    [[NSNotificationCenter defaultCenter] addObserver:self 
                                             selector:@selector(handleTweaksChanged:) 
                                                 name:@"RCConfigTweaksChangedNotification" 
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(wrapLongNamesSettingChanged:) name:@"RCWrapLongNamesSettingChanged" object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(keyboardWillChangeFrame:) name:UIKeyboardWillChangeFrameNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(keyboardWillHide:) name:UIKeyboardWillHideNotification object:nil];
                                               
    [self setupFooterView];
    self.tableFooterView = self.tableView.tableFooterView;
    [self setupGrid];
    [self applyTweaks];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

#pragma mark - Layout (List or Compact)

- (BOOL)compactLayout {
    return RCLayoutIsCompact(RCLayoutTriggers);
}

- (UIScrollView *)activeScrollView {
    return [self compactLayout] ? self.grid.collectionView : self.tableView;
}

- (void)setupGrid {
    self.grid = [[RCTriggersGrid alloc] initWithSource:self];
    self.grid.selectedKey = self.highlightedTriggerKey;
    self.grid.splitMaxPerRow = self.splitPaneOpen ? 3 : 0;
    __weak typeof(self) weakSelf = self;
    self.grid.onLayoutRestored = ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || ![self compactLayout] || [self isSearchFiltering]) return;
        // Past the search bar from the start, not once the list has slid in
        self.needsInitialScrollOffset = YES;
        [self applyInitialScrollOffsetIfNeeded];
    };
    UICollectionView *collection = self.grid.collectionView;
    collection.frame = self.view.bounds;
    collection.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    collection.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    [self.view addSubview:collection];
    // Keep gridRefresh unattached so two-stage pull owns search reveal and refresh.
    self.gridRefresh = [[UIRefreshControl alloc] init];
    self.gridRefresh.tintColor = [UIColor systemGrayColor];
    // The same footer (name and version) under the grid
    UIView *tableFooter = self.tableView.tableFooterView;
    [self setupFooterView];
    self.gridFooterView = self.tableView.tableFooterView;
    self.grid.footerView = self.gridFooterView;
    self.tableView.tableFooterView = tableFooter;
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(layoutSettingChanged:) name:RCLayoutChangedNotification object:nil];
    [self applyLayout];
}

#pragma mark - Search & refresh

- (UIImage *)iconForSectionTitle:(NSString *)title {
    return RCTriggerCategoryIcon(title);
}

- (NSArray<NSString *> *)searchTokens {
    NSString *trimmed = [self.searchText stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length == 0) return @[];
    NSArray<NSString *> *rawTokens = [trimmed componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSMutableArray<NSString *> *tokens = [NSMutableArray arrayWithCapacity:rawTokens.count];
    for (NSString *token in rawTokens) {
        if (token.length > 0) [tokens addObject:token];
    }
    return tokens;
}

- (BOOL)isSearchFiltering {
    return [self searchTokens].count > 0;
}

- (NSString *)searchableTextForTriggerKey:(NSString *)key {
    if (!key.length) return @"";
    if (!self.searchTextCache) self.searchTextCache = [NSMutableDictionary dictionary];
    NSString *cached = self.searchTextCache[key];
    if (cached) return cached;

    RCConfigManager *config = [RCConfigManager sharedManager];
    NSMutableArray<NSString *> *parts = [NSMutableArray array];

    RCAppendSearchableString([config displayNameForTrigger:key], parts);
    RCAppendSearchableString([config defaultNameForTrigger:key], parts);
    RCAppendSearchableString([config customNameForTrigger:key], parts);
    RCAppendSearchableString(self.triggerSectionByKey[key], parts);
    if ([self.favoriteKeySet containsObject:key]) [parts addObject:@"Favorites"];
    RCAppendSearchableString(key, parts);

    NSDictionary *data = [config triggerDataForKey:key];
    id apps = [data isKindOfClass:[NSDictionary class]] ? data[@"apps"] : nil;
    if ([apps isKindOfClass:[NSArray class]] && [(NSArray *)apps count] > 0) {
        RCAppendSearchableString(RCAppNamesForBundleIds(apps), parts);
    }

    NSArray *actions = [config actionsForTrigger:key];
    if ([actions isKindOfClass:[NSArray class]]) {
        for (id action in actions) {
            RCAppendSearchableActionObject(action, config, parts, YES, 0);
        }
    }

    NSString *haystack = [parts componentsJoinedByString:@"\n"];
    self.searchTextCache[key] = haystack;
    return haystack;
}

- (BOOL)haystack:(NSString *)haystack matchesTokens:(NSArray<NSString *> *)tokens {
    if (tokens.count == 0) return YES;
    NSStringCompareOptions options = NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch;
    for (NSString *token in tokens) {
        if ([haystack rangeOfString:token options:options].location == NSNotFound) {
            return NO;
        }
    }
    return YES;
}

- (void)applyActiveFilter {
    NSArray<NSString *> *tokens = [self searchTokens];
    if (tokens.count == 0) {
        self.sections = self.allSections ?: @[];
        self.sectionTitles = self.allSectionTitles ?: @[];
    } else {
        NSMutableArray<NSArray<NSString *> *> *filteredSections = [NSMutableArray array];
        NSMutableArray<NSString *> *filteredTitles = [NSMutableArray array];
        NSMutableSet<NSString *> *seenKeys = [NSMutableSet set];

        for (NSUInteger i = 0; i < self.allSections.count; i++) {
            NSString *title = self.allSectionTitles[i];
            NSMutableArray<NSString *> *matches = [NSMutableArray array];
            for (NSString *key in self.allSections[i]) {
                if ([seenKeys containsObject:key]) continue;
                if ([self haystack:[self searchableTextForTriggerKey:key] matchesTokens:tokens]) {
                    [seenKeys addObject:key];
                    [matches addObject:key];
                }
            }
            if (matches.count > 0) {
                [filteredSections addObject:matches];
                [filteredTitles addObject:title];
            }
        }

        self.sections = filteredSections;
        self.sectionTitles = filteredTitles;
    }

    // Category bar chips always track the full trigger sections so exiting search restores selection cleanly
    NSMutableArray *chipTitles = [NSMutableArray array];
    NSMutableArray *chipIcons = [NSMutableArray array];
    for (NSString *title in self.allSectionTitles) {
        [chipTitles addObject:[title hasSuffix:@" Triggers"] ? [title substringToIndex:title.length - 9] : title];
        [chipIcons addObject:[self iconForSectionTitle:title] ?: [NSNull null]];
    }
    [self.categoryBar setChipTitles:chipTitles icons:chipIcons];
    NSUInteger selected = self.selectedCategoryTitle ? [self.allSectionTitles indexOfObject:self.selectedCategoryTitle] : NSNotFound;
    if (selected == NSNotFound) self.selectedCategoryTitle = nil;
    self.categoryBar.selectedIndex = (selected == NSNotFound) ? -1 : (NSInteger)selected;

    // Index bar follows the currently displayed sections
    NSMutableArray *indexIcons = [NSMutableArray arrayWithCapacity:self.sectionTitles.count];
    for (NSString *title in self.sectionTitles) {
        [indexIcons addObject:[self iconForSectionTitle:title] ?: [NSNull null]];
    }
    [self.sectionIndexBar setSectionTitles:self.sectionTitles icons:indexIcons];
    [self updateSectionIndexBarAnimated:NO];
}

- (void)setupSearchBar {
    self.topHeaderView = [[RCTopHeaderView alloc] initWithFrame:CGRectZero];
    self.topHeaderView.clipsToBounds = YES;

    self.searchBarContainer = [[UIView alloc] initWithFrame:CGRectZero];

    self.searchFieldContainer = [[UIView alloc] initWithFrame:CGRectZero];
    self.searchFieldContainer.layer.cornerRadius = 10.0;
    self.searchFieldContainer.layer.cornerCurve = kCACornerCurveContinuous;
    self.searchFieldContainer.layer.borderWidth = 1.0;

    self.searchIconView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"magnifyingglass"]];
    self.searchIconView.contentMode = UIViewContentModeCenter;
    [self.searchIconView setPreferredSymbolConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightMedium]];

    self.searchField = [[UITextField alloc] initWithFrame:CGRectZero];
    self.searchField.delegate = self;
    self.searchField.autocapitalizationType = UITextAutocapitalizationTypeNone;
    self.searchField.autocorrectionType = UITextAutocorrectionTypeNo;
    self.searchField.spellCheckingType = UITextSpellCheckingTypeNo;
    self.searchField.returnKeyType = UIReturnKeySearch;
    self.searchField.clearButtonMode = UITextFieldViewModeNever;
    self.searchField.font = [UIFont systemFontOfSize:16 weight:UIFontWeightRegular];
    self.searchField.accessibilityIdentifier = @"RCTriggersSearchField";
    self.searchField.accessibilityLabel = @"Search triggers and actions";
    [self.searchField addTarget:self action:@selector(searchFieldTextChanged:) forControlEvents:UIControlEventEditingChanged];

    self.searchClearButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.searchClearButton setImage:[UIImage systemImageNamed:@"xmark.circle.fill"] forState:UIControlStateNormal];
    [self.searchClearButton setPreferredSymbolConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightRegular] forImageInState:UIControlStateNormal];
    self.searchClearButton.hidden = YES;
    self.searchClearButton.accessibilityLabel = @"Clear Search";
    self.searchClearButton.accessibilityIdentifier = @"RCTriggersSearchClearButton";
    [self.searchClearButton addTarget:self action:@selector(clearSearchText) forControlEvents:UIControlEventTouchUpInside];

    self.searchCancelButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.searchCancelButton setTitle:@"Cancel" forState:UIControlStateNormal];
    self.searchCancelButton.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightRegular];
    self.searchCancelButton.hidden = YES;
    self.searchCancelButton.accessibilityLabel = @"Cancel Search";
    self.searchCancelButton.accessibilityIdentifier = @"RCTriggersSearchCancelButton";
    [self.searchCancelButton addTarget:self action:@selector(cancelSearchTapped) forControlEvents:UIControlEventTouchUpInside];

    self.searchBottomLine = [[UIView alloc] initWithFrame:CGRectZero];

    self.inlineTitleView = [[UIView alloc] initWithFrame:CGRectZero];
    self.inlineTitleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.inlineTitleLabel.text = @"RemoteCompanion";
    self.inlineTitleLabel.font = [UIFont systemFontOfSize:34 weight:UIFontWeightBold];
    self.inlineTitleLabel.adjustsFontSizeToFitWidth = YES;
    self.inlineTitleLabel.minimumScaleFactor = 0.75;

    [self.searchFieldContainer addSubview:self.searchIconView];
    [self.searchFieldContainer addSubview:self.searchField];
    [self.searchFieldContainer addSubview:self.searchClearButton];
    [self.searchBarContainer addSubview:self.searchFieldContainer];
    [self.searchBarContainer addSubview:self.searchCancelButton];
    [self.searchBarContainer addSubview:self.searchBottomLine];
    [self.inlineTitleView addSubview:self.inlineTitleLabel];
    [self.topHeaderView addSubview:self.searchBarContainer];
    [self.topHeaderView addSubview:self.inlineTitleView];
    self.topHeaderView.searchFieldContainer = self.searchFieldContainer;
    self.topHeaderView.searchField = self.searchField;
    [self.view addSubview:self.topHeaderView];
}

- (void)setupPullIndicator {
    self.pullIndicatorView = [[UIView alloc] initWithFrame:CGRectZero];
    self.pullIndicatorView.userInteractionEnabled = NO;
    self.pullIndicatorView.hidden = YES;
    self.pullIndicatorView.alpha = 0.0;

    self.pullSpinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    self.pullSpinner.hidesWhenStopped = YES;
    [self.pullIndicatorView addSubview:self.pullSpinner];
    [self.view addSubview:self.pullIndicatorView];
}

- (void)setupNoMatchesView {
    self.noMatchesView = [[UIView alloc] initWithFrame:CGRectZero];
    self.noMatchesView.hidden = YES;
    self.noMatchesView.backgroundColor = [UIColor clearColor];

    self.noMatchesIconView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"magnifyingglass"]];
    self.noMatchesIconView.contentMode = UIViewContentModeCenter;
    [self.noMatchesIconView setPreferredSymbolConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:30 weight:UIImageSymbolWeightRegular]];

    self.noMatchesTitleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.noMatchesTitleLabel.text = @"No Matches";
    self.noMatchesTitleLabel.font = [UIFont systemFontOfSize:20 weight:UIFontWeightSemibold];
    self.noMatchesTitleLabel.textAlignment = NSTextAlignmentCenter;
    self.noMatchesTitleLabel.numberOfLines = 0;

    self.noMatchesBodyLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.noMatchesBodyLabel.text = @"Try another trigger, action, or app name.";
    self.noMatchesBodyLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightRegular];
    self.noMatchesBodyLabel.textAlignment = NSTextAlignmentCenter;
    self.noMatchesBodyLabel.numberOfLines = 0;

    self.noMatchesClearButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.noMatchesClearButton setTitle:@"Clear Search" forState:UIControlStateNormal];
    self.noMatchesClearButton.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    self.noMatchesClearButton.layer.cornerRadius = 16.0;
    self.noMatchesClearButton.layer.cornerCurve = kCACornerCurveContinuous;
    [self.noMatchesClearButton addTarget:self action:@selector(clearSearchText) forControlEvents:UIControlEventTouchUpInside];

    [self.noMatchesView addSubview:self.noMatchesIconView];
    [self.noMatchesView addSubview:self.noMatchesTitleLabel];
    [self.noMatchesView addSubview:self.noMatchesBodyLabel];
    [self.noMatchesView addSubview:self.noMatchesClearButton];
    [self.view addSubview:self.noMatchesView];
}

- (void)applySearchStyling {
    if (!self.searchBarContainer) return;
    RCConfigManager *cm = [RCConfigManager sharedManager];
    UIColor *mainBg = [cm tweakColorForKey:@"mainBackground" defaultVal:0.09];
    UIColor *fieldBg = [cm tweakColorForKey:@"blockBackground" defaultVal:0.12];
    UIColor *border = [cm tweakColorForKey:@"borders" defaultVal:0.14];
    UIColor *sep = [cm tweakColorForKey:@"separators" defaultVal:0.30];

    self.topHeaderView.backgroundColor = mainBg;
    self.searchBarContainer.backgroundColor = mainBg;
    self.inlineTitleView.backgroundColor = mainBg;
    self.inlineTitleLabel.textColor = [UIColor labelColor];
    self.navTitleLabel.textColor = [UIColor labelColor];
    self.searchFieldContainer.backgroundColor = fieldBg;
    if (@available(iOS 13.0, *)) {
        self.searchFieldContainer.layer.borderColor = [[border resolvedColorWithTraitCollection:self.traitCollection] colorWithAlphaComponent:0.85].CGColor;
    } else {
        self.searchFieldContainer.layer.borderColor = [border colorWithAlphaComponent:0.85].CGColor;
    }
    self.searchBottomLine.backgroundColor = [sep colorWithAlphaComponent:0.55];
    self.searchIconView.tintColor = [UIColor secondaryLabelColor];
    self.searchField.textColor = [UIColor labelColor];
    self.searchField.tintColor = [UIColor labelColor];
    self.searchField.attributedPlaceholder = [[NSAttributedString alloc] initWithString:@"Search triggers and actions"
                                                                               attributes:@{ NSForegroundColorAttributeName: [UIColor secondaryLabelColor] }];
    self.searchClearButton.tintColor = [UIColor secondaryLabelColor];
    self.searchCancelButton.tintColor = [UIColor labelColor];

    self.pullSpinner.color = [UIColor secondaryLabelColor];

    self.noMatchesIconView.tintColor = [UIColor secondaryLabelColor];
    self.noMatchesTitleLabel.textColor = [UIColor labelColor];
    self.noMatchesBodyLabel.textColor = [UIColor secondaryLabelColor];
    self.noMatchesClearButton.backgroundColor = fieldBg;
    [self.noMatchesClearButton setTitleColor:[UIColor labelColor] forState:UIControlStateNormal];
    self.noMatchesClearButton.layer.borderWidth = 1.0;
    self.noMatchesClearButton.layer.borderColor = self.searchFieldContainer.layer.borderColor;
}

- (CGFloat)navigationBarBottomInView {
    UINavigationBar *navBar = self.navigationController.navigationBar;
    if (navBar && navBar.window && !navBar.hidden) {
        CGRect navFrame = [navBar convertRect:navBar.bounds toView:self.view];
        if (CGRectGetHeight(navFrame) > 0) return CGRectGetMaxY(navFrame);
    }
    return self.view.safeAreaInsets.top;
}

- (BOOL)showsInlineTitle {
    return ![self isSearchFiltering] && self.allSections.count > 0;
}

- (CGFloat)desiredHeaderInsetHeight {
    if (![self showsInlineTitle]) return RCSearchBarHeight;
    return RCSearchBarHeight + RCInlineTitleHeight;
}

- (CGFloat)activeCategoryBarHeight {
    UIScrollView *active = [self activeScrollView];
    return (self.categoryBar.superview == active) ? [self.categoryBar height] : 0.0;
}

- (void)applyHeaderInset:(CGFloat)amount toScrollView:(UIScrollView *)scrollView {
    if (!scrollView) return;
    if (self.headerInsetScrollView == scrollView && fabs(self.headerInsetAmount - amount) < 0.01) return;
    if (self.headerInsetScrollView && self.headerInsetScrollView != scrollView) {
        [self removeHeaderInsetFromCurrentScrollView];
    }
    CGFloat delta = amount - self.headerInsetAmount;
    UIEdgeInsets inset = scrollView.contentInset;
    inset.top = MAX(0.0, inset.top + delta);
    scrollView.contentInset = inset;
    if (@available(iOS 13.0, *)) {
        UIEdgeInsets indicators = scrollView.verticalScrollIndicatorInsets;
        indicators.top = MAX(0.0, indicators.top + delta);
        scrollView.verticalScrollIndicatorInsets = indicators;
    }
    self.headerInsetScrollView = scrollView;
    self.headerInsetAmount = amount;
}

- (void)removeHeaderInsetFromCurrentScrollView {
    if (!self.headerInsetScrollView || self.headerInsetAmount <= 0.0) {
        self.headerInsetScrollView = nil;
        self.headerInsetAmount = 0.0;
        return;
    }
    UIScrollView *scrollView = self.headerInsetScrollView;
    UIEdgeInsets inset = scrollView.contentInset;
    inset.top = MAX(0.0, inset.top - self.headerInsetAmount);
    scrollView.contentInset = inset;
    if (@available(iOS 13.0, *)) {
        UIEdgeInsets indicators = scrollView.verticalScrollIndicatorInsets;
        indicators.top = MAX(0.0, indicators.top - self.headerInsetAmount);
        scrollView.verticalScrollIndicatorInsets = indicators;
    }
    self.headerInsetScrollView = nil;
    self.headerInsetAmount = 0.0;
}

- (void)applyRefreshInsetToScrollView:(UIScrollView *)scrollView {
    if (!scrollView) return;
    if (self.refreshInsetApplied && self.refreshInsetScrollView == scrollView) return;
    [self removeRefreshInsetFromCurrentScrollView];
    UIEdgeInsets inset = scrollView.contentInset;
    inset.top += RCPullRefreshIndicatorHeight;
    scrollView.contentInset = inset;
    if (@available(iOS 13.0, *)) {
        UIEdgeInsets indicators = scrollView.verticalScrollIndicatorInsets;
        indicators.top += RCPullRefreshIndicatorHeight;
        scrollView.verticalScrollIndicatorInsets = indicators;
    }
    self.refreshInsetApplied = YES;
    self.refreshInsetScrollView = scrollView;
}

- (void)removeRefreshInsetFromCurrentScrollView {
    if (!self.refreshInsetApplied) return;
    UIScrollView *scrollView = self.refreshInsetScrollView;
    if (scrollView) {
        UIEdgeInsets inset = scrollView.contentInset;
        inset.top = MAX(0.0, inset.top - RCPullRefreshIndicatorHeight);
        scrollView.contentInset = inset;
        if (@available(iOS 13.0, *)) {
            UIEdgeInsets indicators = scrollView.verticalScrollIndicatorInsets;
            indicators.top = MAX(0.0, indicators.top - RCPullRefreshIndicatorHeight);
            scrollView.verticalScrollIndicatorInsets = indicators;
        }
    }
    self.refreshInsetApplied = NO;
    self.refreshInsetScrollView = nil;
}

- (BOOL)isInNavigationTransition {
    UINavigationController *nav = self.navigationController;
    if (nav && nav.topViewController != self) return YES;
    id<UIViewControllerTransitionCoordinator> coordinator = self.transitionCoordinator;
    if (!coordinator) return NO;
    UIViewController *from = [coordinator viewControllerForKey:UITransitionContextFromViewControllerKey];
    UIViewController *to = [coordinator viewControllerForKey:UITransitionContextToViewControllerKey];
    return from && to && from != to;
}

- (void)layoutSearchBar {
    if (!self.topHeaderView) return;
    UIScrollView *active = [self activeScrollView];
    if (!active) return;
    if (self.topHeaderView.superview != self.view) {
        [self.view addSubview:self.topHeaderView];
    }

    CGFloat navBottom = [self navigationBarBottomInView];
    CGFloat width = CGRectGetWidth(self.view.bounds);
    UIEdgeInsets safe = self.view.safeAreaInsets;
    CGFloat leftPad = safe.left + 16.0;
    CGFloat rightPad = safe.right + 16.0;
    BOOL showTitle = [self showsInlineTitle];
    BOOL filtering = [self isSearchFiltering];
    CGFloat headerHeight = showTitle ? (RCSearchBarHeight + RCInlineTitleHeight) : RCSearchBarHeight;
    CGFloat catHeight = [self activeCategoryBarHeight];
    CGFloat offsetFromOpen = active.contentOffset.y + active.adjustedContentInset.top;

    CGFloat originY;
    if (filtering) {
        // Keep the search bar pinned directly below the compact nav bar while browsing results
        originY = navBottom;
    } else {
        // Track the scroll position 1:1 in self.view coordinates so the search bar sits above
        // RemoteCompanion (hidden behind the opaque nav bar on load) without living at negative y
        // inside UITableView.
        originY = navBottom - offsetFromOpen;
    }

    BOOL inNavTransition = [self isInNavigationTransition];
    if (!inNavTransition) {
        self.lastSettledOffsetFromOpen = offsetFromOpen;
    }

    self.topHeaderView.absorbsTouches = filtering;
    self.topHeaderView.hidden = (!filtering && self.allSections.count == 0);
    self.topHeaderView.frame = CGRectMake(0, originY, width, headerHeight);
    self.searchBarContainer.hidden = (self.shouldTuckSearchOnReturn && !filtering && inNavTransition && self.navigationController.topViewController == self);
    self.searchBarContainer.frame = CGRectMake(0, 0, width, RCSearchBarHeight);

    BOOL showCancel = self.searchField.isFirstResponder || self.searchField.text.length > 0;
    self.searchCancelButton.hidden = !showCancel;
    CGFloat cancelWidth = 0.0;
    if (showCancel) {
        CGSize cancelSize = [self.searchCancelButton sizeThatFits:CGSizeMake(120.0, RCSearchBarHeight)];
        cancelWidth = ceil(cancelSize.width) + 4.0;
    }
    CGFloat fieldHeight = 36.0;
    CGFloat fieldY = (RCSearchBarHeight - fieldHeight) * 0.5;
    CGFloat fieldWidth = MAX(40.0, width - leftPad - rightPad - (showCancel ? (cancelWidth + 10.0) : 0.0));

    self.searchFieldContainer.frame = CGRectMake(leftPad, fieldY, fieldWidth, fieldHeight);
    self.searchIconView.frame = CGRectMake(8.0, 0, 22.0, fieldHeight);
    self.searchClearButton.frame = CGRectMake(fieldWidth - 30.0, 0, 28.0, fieldHeight);
    CGFloat textRight = self.searchClearButton.hidden ? (fieldWidth - 10.0) : (fieldWidth - 32.0);
    self.searchField.frame = CGRectMake(32.0, 0, MAX(10.0, textRight - 32.0), fieldHeight);
    if (showCancel) {
        self.searchCancelButton.frame = CGRectMake(CGRectGetMaxX(self.searchFieldContainer.frame) + 10.0, 0, cancelWidth, RCSearchBarHeight);
    }

    CGFloat displayScale = (self.traitCollection.displayScale > 0) ? self.traitCollection.displayScale : UIScreen.mainScreen.scale;
    CGFloat hairline = 1.0 / MAX(1.0, displayScale);
    self.searchBottomLine.hidden = showTitle;
    self.searchBottomLine.frame = CGRectMake(0, RCSearchBarHeight - hairline, width, hairline);

    self.inlineTitleView.hidden = !showTitle;
    if (showTitle) {
        self.inlineTitleView.frame = CGRectMake(0, RCSearchBarHeight, width, RCInlineTitleHeight);
        self.inlineTitleLabel.frame = CGRectMake(leftPad, 0, MAX(40.0, width - leftPad - rightPad), RCInlineTitleHeight - 2.0);
    }
    // Keep the compact nav title unchanged while a nav transition is resizing the bar
    // (active.safeAreaInsets.top jumps by the large-title height on push and pop).
    if (!inNavTransition) {
        CGFloat titleAlpha = 1.0;
        if (showTitle) {
            // Fade compact nav bar title in once the inline title scrolls underneath it
            CGFloat scrolledPast = active.contentOffset.y + active.safeAreaInsets.top + catHeight + 24.0;
            titleAlpha = MIN(1.0, MAX(0.0, scrolledPast / 20.0));
        }
        self.navTitleLabel.alpha = titleAlpha;
        self.navTitleLabel.hidden = (titleAlpha <= 0.001);
    }

    if (!self.pullIndicatorView.hidden) [self.view bringSubviewToFront:self.pullIndicatorView];
}

- (void)layoutPullIndicatorForDistance:(CGFloat)pullDistance {
    if (!self.pullIndicatorView) return;
    CGFloat width = CGRectGetWidth(self.view.bounds);
    CGFloat topY = [self navigationBarBottomInView];
    CGFloat centerY = self.isRefreshing
        ? (topY + RCPullRefreshIndicatorHeight * 0.5)
        : (topY + MIN(MAX(0.0, pullDistance) * 0.35, 24.0));
    self.pullIndicatorView.frame = CGRectMake(0, centerY - 18.0, width, 36.0);
    self.pullSpinner.center = CGPointMake(width * 0.5, 18.0);
}

- (void)layoutPullIndicator {
    if (!self.pullIndicatorView || self.pullIndicatorView.hidden) return;
    UIScrollView *active = [self activeScrollView];
    CGFloat pull = active ? -(active.contentOffset.y + active.adjustedContentInset.top) : 0.0;
    [self layoutPullIndicatorForDistance:pull];
}

- (void)layoutNoMatchesView {
    if (!self.noMatchesView) return;
    CGFloat topY = [self navigationBarBottomInView] + RCSearchBarHeight;
    CGFloat bottomInset = MAX(self.view.safeAreaInsets.bottom, self.keyboardOverlapHeight);
    CGFloat width = CGRectGetWidth(self.view.bounds);
    CGFloat height = CGRectGetHeight(self.view.bounds);
    CGFloat usableHeight = MAX(140.0, height - topY - bottomInset);
    self.noMatchesView.frame = CGRectMake(0, topY, width, usableHeight);

    CGFloat side = MIN(300.0, MAX(120.0, width - self.view.safeAreaInsets.left - self.view.safeAreaInsets.right - 48.0));
    CGFloat centerX = width * 0.5;
    CGSize titleSize = [self.noMatchesTitleLabel sizeThatFits:CGSizeMake(side, CGFLOAT_MAX)];
    CGSize bodySize = [self.noMatchesBodyLabel sizeThatFits:CGSizeMake(side, CGFLOAT_MAX)];
    CGFloat buttonWidth = 132.0;
    CGFloat buttonHeight = 36.0;
    CGFloat total = 44.0 + 10.0 + titleSize.height + 6.0 + bodySize.height + 18.0 + buttonHeight;
    CGFloat y = MAX(18.0, (usableHeight - total) * 0.38);

    self.noMatchesIconView.frame = CGRectMake(centerX - 22.0, y, 44.0, 44.0);
    y += 54.0;
    self.noMatchesTitleLabel.frame = CGRectMake(centerX - side * 0.5, y, side, titleSize.height);
    y += titleSize.height + 6.0;
    self.noMatchesBodyLabel.frame = CGRectMake(centerX - side * 0.5, y, side, bodySize.height);
    y += bodySize.height + 18.0;
    self.noMatchesClearButton.frame = CGRectMake(centerX - buttonWidth * 0.5, y, buttonWidth, buttonHeight);
}

- (void)applyInitialScrollOffsetIfNeeded {
    if (!self.needsInitialScrollOffset) return;
    UIScrollView *active = [self activeScrollView];
    if (!active || !active.window) return;
    if ([self isSearchFiltering]) {
        self.needsInitialScrollOffset = NO;
        return;
    }
    // Start scrolled just past the 52pt search bar so it sits hidden above RemoteCompanion on load
    CGFloat tuckedY = -active.adjustedContentInset.top + RCSearchBarHeight;
    [active setContentOffset:CGPointMake(active.contentOffset.x, tuckedY) animated:NO];
    self.needsInitialScrollOffset = NO;
    [self layoutSearchBar];
    if (self.categoryBar.superview == active) [self.categoryBar layoutInScrollView:active];
    [self layoutSectionIndexBar];
}

- (void)syncCategoryBarAndInsets {
    UIScrollView *active = [self activeScrollView];
    UIScrollView *other = [self compactLayout] ? (UIScrollView *)self.tableView : self.grid.collectionView;
    if (other) [self.categoryBar detachFromScrollView:other];

    CGFloat headerHeight = [self desiredHeaderInsetHeight];
    BOOL showCategoryBar = (self.allSections.count > 0) && ![self isSearchFiltering];
    self.categoryBar.headerInsetAbove = showCategoryBar ? headerHeight : 0.0;

    if (showCategoryBar && active) {
        if (self.categoryBar.superview != active) {
            [self.categoryBar attachToScrollView:active];
        }
        self.categoryBar.hidden = (self.categoryBar.rows <= 0);
        [self.categoryBar layoutInScrollView:active];
    } else {
        if (active) [self.categoryBar detachFromScrollView:active];
        self.categoryBar.hidden = YES;
    }

    [self applyHeaderInset:headerHeight toScrollView:active];

    if (self.isRefreshing) {
        [self applyRefreshInsetToScrollView:active];
        [self.view bringSubviewToFront:self.pullIndicatorView];
    } else {
        [self removeRefreshInsetFromCurrentScrollView];
    }

    [self applyInitialScrollOffsetIfNeeded];
    [self layoutSearchBar];
    [self layoutPullIndicator];
    [self layoutSectionIndexBar];
    [self layoutNoMatchesView];
}

- (void)updatePullIndicatorForDistance:(CGFloat)pullDistance {
    if (self.isRefreshing) {
        self.pullIndicatorView.hidden = NO;
        self.pullIndicatorView.alpha = 1.0;
        self.pullSpinner.transform = CGAffineTransformIdentity;
        if (!self.pullSpinner.isAnimating) [self.pullSpinner startAnimating];
        [self layoutPullIndicatorForDistance:pullDistance];
        [self.view bringSubviewToFront:self.pullIndicatorView];
        return;
    }

    CGFloat showStart = 20.0;
    if (!self.pullTrackingActive || pullDistance <= showStart) {
        self.pullIndicatorView.hidden = YES;
        self.pullIndicatorView.alpha = 0.0;
        [self.pullSpinner stopAnimating];
        return;
    }

    CGFloat progress = MIN(1.0, MAX(0.0, (pullDistance - showStart) / MAX(1.0, RCPullRefreshThreshold - showStart)));
    self.pullIndicatorView.hidden = NO;
    self.pullIndicatorView.alpha = progress;
    if (!self.pullSpinner.isAnimating) [self.pullSpinner startAnimating];
    CGFloat scale = 0.72 + 0.28 * progress;
    self.pullSpinner.transform = CGAffineTransformMakeScale(scale, scale);
    [self layoutPullIndicatorForDistance:pullDistance];
    [self.view bringSubviewToFront:self.pullIndicatorView];
}

- (void)triggerTwoStageRefreshOnScrollView:(UIScrollView *)scrollView {
    if (self.isRefreshing) return;
    self.isRefreshing = YES;
    self.pullTrackingActive = NO;
    self.refreshLatched = NO;
    [self applyRefreshInsetToScrollView:scrollView];
    [self updatePullIndicatorForDistance:RCPullRefreshIndicatorHeight];
    if (scrollView.window) {
        [UIView animateWithDuration:0.2 animations:^{
            scrollView.contentOffset = CGPointMake(scrollView.contentOffset.x, -scrollView.adjustedContentInset.top);
        }];
    }
    [self handleRefresh];
}

- (void)endTwoStageRefresh {
    if (!self.isRefreshing) return;
    self.isRefreshing = NO;
    if (![self isSearchFiltering] && self.searchField.isFirstResponder) {
        [self.searchField resignFirstResponder];
    }
    UIScrollView *scrollView = self.refreshInsetScrollView ?: [self activeScrollView];
    BOOL wasNearTop = scrollView ? ((scrollView.contentOffset.y + scrollView.adjustedContentInset.top) <= 60.0) : NO;
    [UIView animateWithDuration:0.22 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        [self removeRefreshInsetFromCurrentScrollView];
        self.pullIndicatorView.alpha = 0.0;
        if (wasNearTop && scrollView && scrollView.window) {
            CGFloat restingY = -scrollView.adjustedContentInset.top + ([self isSearchFiltering] ? 0.0 : RCSearchBarHeight);
            scrollView.contentOffset = CGPointMake(scrollView.contentOffset.x, restingY);
        }
        [self layoutSearchBar];
        [self layoutSectionIndexBar];
    } completion:^(__unused BOOL finished) {
        if (!self.isRefreshing) {
            [self.pullSpinner stopAnimating];
            self.pullIndicatorView.hidden = YES;
        }
    }];
}

- (void)searchFieldTextChanged:(UITextField *)textField {
    BOOL wasFiltering = [self isSearchFiltering];
    self.searchText = textField.text ?: @"";
    BOOL nowFiltering = [self isSearchFiltering];
    self.searchClearButton.hidden = (textField.text.length == 0);

    [self applyActiveFilter];
    if (wasFiltering != nowFiltering) {
        [self syncCategoryBarAndInsets];
        UIScrollView *active = [self activeScrollView];
        if (active && active.window) {
            active.contentOffset = CGPointMake(active.contentOffset.x, -active.adjustedContentInset.top);
        }
    }
    [self updateEmptyState];
    [self.tableView reloadData];
    [self.grid reload];
    [self layoutSearchBar];
    [self layoutSectionIndexBar];
    [self layoutNoMatchesView];
}

- (void)clearSearchText {
    self.searchField.text = @"";
    [self searchFieldTextChanged:self.searchField];
    if (!self.searchField.isFirstResponder) {
        [self.searchField becomeFirstResponder];
    }
}

- (void)cancelSearchTapped {
    BOOL wasFiltering = [self isSearchFiltering];
    self.searchField.text = @"";
    self.searchText = @"";
    self.searchClearButton.hidden = YES;
    [self.searchField resignFirstResponder];

    if (wasFiltering) {
        [self applyActiveFilter];
    }
    [self syncCategoryBarAndInsets];
    [self updateEmptyState];
    if (wasFiltering) {
        [self.tableView reloadData];
        [self.grid reload];
    }
    UIScrollView *active = [self activeScrollView];
    if (active && active.window) {
        CGFloat tuckedY = -active.adjustedContentInset.top + RCSearchBarHeight;
        [active setContentOffset:CGPointMake(active.contentOffset.x, tuckedY) animated:YES];
    }
    [self layoutSearchBar];
    [self layoutSectionIndexBar];
    [self layoutNoMatchesView];
}

- (void)textFieldDidBeginEditing:(UITextField *)textField {
    [self layoutSearchBar];
    UIScrollView *active = [self activeScrollView];
    if (active && active.window && ![self isSearchFiltering]) {
        CGFloat openY = -active.adjustedContentInset.top;
        if (fabs(active.contentOffset.y - openY) > 0.5) {
            [active setContentOffset:CGPointMake(active.contentOffset.x, openY) animated:YES];
        }
    }
}

- (void)textFieldDidEndEditing:(UITextField *)textField {
    [self layoutSearchBar];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    return YES;
}

- (void)keyboardWillChangeFrame:(NSNotification *)note {
    if (!self.isViewLoaded || !self.view.window) return;
    CGRect endFrame = [note.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    CGRect localFrame = [self.view convertRect:endFrame fromView:nil];
    CGFloat overlap = MAX(0.0, CGRectGetMaxY(self.view.bounds) - CGRectGetMinY(localFrame));
    NSTimeInterval duration = [note.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    UIViewAnimationCurve curve = (UIViewAnimationCurve)[note.userInfo[UIKeyboardAnimationCurveUserInfoKey] integerValue];
    self.keyboardOverlapHeight = overlap;
    [UIView animateWithDuration:duration delay:0 options:(UIViewAnimationOptions)(curve << 16) animations:^{
        [self layoutNoMatchesView];
    } completion:nil];
}

- (void)keyboardWillHide:(NSNotification *)note {
    NSTimeInterval duration = [note.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    UIViewAnimationCurve curve = (UIViewAnimationCurve)[note.userInfo[UIKeyboardAnimationCurveUserInfoKey] integerValue];
    self.keyboardOverlapHeight = 0.0;
    [UIView animateWithDuration:duration delay:0 options:(UIViewAnimationOptions)(curve << 16) animations:^{
        [self layoutNoMatchesView];
    } completion:nil];
}

- (void)handleScrollViewWillBeginDragging:(UIScrollView *)scrollView {
    if (scrollView != [self activeScrollView]) return;
    if (scrollView == self.tableView) [self.sectionIndexBar cancelScrollAnimation];
    CGFloat startOffsetFromOpen = scrollView.contentOffset.y + scrollView.adjustedContentInset.top;
    self.dragStartedAtTop = (startOffsetFromOpen <= RCSearchBarHeight + RCSearchTopTolerance);
    self.dragStartedWithSearchOpen = (startOffsetFromOpen < RCSearchBarHeight * 0.5);
    if (!self.isRefreshing) {
        self.pullTrackingActive = YES;
        self.refreshLatched = NO;
        [self.pullMediumFeedback prepare];
    }
}

- (void)handleScrollViewDidScroll:(UIScrollView *)scrollView {
    if (scrollView == [self activeScrollView]) {
        [self keepOffsetWhileLeaving];
        [self keepSearchTuckedOnReturn];
    }
    if (scrollView != [self activeScrollView]) return;
    if (self.categoryBar.superview == scrollView) {
        [self.categoryBar scrollViewDidScroll:scrollView];
    }
    [self layoutSearchBar];
    if (![self isSearchFiltering]) {
        [self layoutSectionIndexBar];
    }
    if (self.isRefreshing) {
        [self layoutPullIndicatorForDistance:RCPullRefreshIndicatorHeight];
        return;
    }

    if (self.pullTrackingActive && scrollView.isDragging) {
        CGFloat pull = -(scrollView.contentOffset.y + scrollView.adjustedContentInset.top);
        BOOL nowRefresh = (pull >= RCPullRefreshThreshold);
        if (nowRefresh && !self.refreshLatched) {
            [self.pullMediumFeedback impactOccurred];
        }
        self.refreshLatched = nowRefresh;
        [self updatePullIndicatorForDistance:pull];
    } else if (!self.pullIndicatorView.hidden) {
        self.pullIndicatorView.hidden = YES;
        self.pullIndicatorView.alpha = 0.0;
        [self.pullSpinner stopAnimating];
    }
}

- (void)handleScrollViewWillEndDragging:(UIScrollView *)scrollView withVelocity:(CGPoint)velocity targetContentOffset:(inout CGPoint *)targetContentOffset {
    if (scrollView != [self activeScrollView] || [self isSearchFiltering] || self.refreshLatched) return;
    // Settle cleanly either fully showing or fully hiding the static search bar slot above the title
    CGFloat searchOpenY = -scrollView.adjustedContentInset.top;
    CGFloat searchHiddenY = searchOpenY + RCSearchBarHeight;
    if (targetContentOffset->y >= searchHiddenY) return;

    if (!self.dragStartedAtTop) {
        // Momentum scrolling up from below the top should settle with search tucked away
        targetContentOffset->y = searchHiddenY;
        return;
    }

    if (self.dragStartedWithSearchOpen) {
        if (targetContentOffset->y > searchOpenY) {
            targetContentOffset->y = (targetContentOffset->y < (searchOpenY + RCSearchBarHeight * 0.5))
                ? searchOpenY
                : searchHiddenY;
        }
        return;
    }

    // Started at the top with search tucked: require a deliberate downward pull past the search field before opening
    CGFloat currentOffsetFromOpen = scrollView.contentOffset.y + scrollView.adjustedContentInset.top;
    CGFloat revealMaxOffsetFromOpen = RCSearchBarHeight - RCSearchRevealPullThreshold;
    CGFloat dismissMidpointY = searchOpenY + RCSearchBarHeight * 0.5;
    if (currentOffsetFromOpen <= revealMaxOffsetFromOpen && targetContentOffset->y < dismissMidpointY) {
        targetContentOffset->y = searchOpenY;
    } else {
        targetContentOffset->y = searchHiddenY;
    }
}

- (void)handleScrollViewDidEndDragging:(UIScrollView *)scrollView willDecelerate:(BOOL)decelerate {
    if (scrollView != [self activeScrollView]) return;
    BOOL shouldRefresh = self.refreshLatched;
    self.pullTrackingActive = NO;
    self.refreshLatched = NO;
    self.dragStartedAtTop = NO;
    self.dragStartedWithSearchOpen = NO;

    if (shouldRefresh) {
        [self triggerTwoStageRefreshOnScrollView:scrollView];
        return;
    }

    if (!self.pullIndicatorView.hidden && !self.isRefreshing) {
        [UIView animateWithDuration:0.15 animations:^{
            self.pullIndicatorView.alpha = 0.0;
        } completion:^(__unused BOOL finished) {
            if (!self.pullTrackingActive && !self.isRefreshing) {
                [self.pullSpinner stopAnimating];
                self.pullIndicatorView.hidden = YES;
            }
        }];
    }
}

- (void)handleScrollViewDidEndDecelerating:(UIScrollView *)scrollView {
    if (scrollView != [self activeScrollView]) return;
    [self layoutSearchBar];
}

// The top left: Edit in Compact, and Resume while button triggers are paused by the action
- (void)updateLeftItems {
    NSMutableArray *items = [NSMutableArray array];
    if ([self compactLayout] && self.grid) [items addObject:self.editButtonItem];
    if (self.pausedByAction) {
        if (!self.resumeItem) self.resumeItem = [[UIBarButtonItem alloc] initWithTitle:@"Resume" style:UIBarButtonItemStylePlain target:self action:@selector(resumeButtonTriggers)];
        [items addObject:self.resumeItem];
    }
    self.navigationItem.leftBarButtonItems = items;
}

// The grid's columns and margins follow a rotation (and the Dynamic Island in landscape)
- (void)viewWillTransitionToSize:(CGSize)size withTransitionCoordinator:(id<UIViewControllerTransitionCoordinator>)coordinator {
    [super viewWillTransitionToSize:size withTransitionCoordinator:coordinator];
    [coordinator animateAlongsideTransition:^(__unused id<UIViewControllerTransitionCoordinatorContext> context) {
        [self.grid.collectionView.collectionViewLayout invalidateLayout];
        [self layoutSearchBar];
        [self layoutPullIndicator];
        [self layoutNoMatchesView];
        if (self.categoryBar.superview == [self activeScrollView]) {
            [self.categoryBar layoutInScrollView:[self activeScrollView]];
        }
        [self layoutSectionIndexBar];
    } completion:^(__unused id<UIViewControllerTransitionCoordinatorContext> context) {
        [self.grid reload];
        [self syncCategoryBarAndInsets];
    }];
}

- (void)layoutSettingChanged:(NSNotification *)note {
    if (![note.object isEqual:RCLayoutTriggers]) return;
    NSString *option = note.userInfo[RCLayoutOptionKey];
    if ([option isEqualToString:RCLayoutOptionCompact]) [self applyLayout];
    else if ([option isEqualToString:RCLayoutOptionIndexBar]) [self.sectionIndexBar reloadStyle]; // the rail restyles itself
    else if (![option isEqualToString:RCLayoutOptionBarLines]) { // the category bar follows that one itself
        [self.grid.collectionView.collectionViewLayout invalidateLayout];
        [self.grid reload];
    }
}

// Shows the table or the grid, with the category bar on it; Edit comes with the grid
- (void)applyLayout {
    BOOL compact = [self compactLayout];
    // Edit ends on both: the setting has already changed, so setEditing: alone would end the wrong one
    if (self.editing) [super setEditing:NO animated:NO];
    self.grid.editing = NO;
    [self.tableView setEditing:NO animated:NO];
    UIScrollView *active = compact ? self.grid.collectionView : self.tableView;
    UIScrollView *other = compact ? (UIScrollView *)self.tableView : self.grid.collectionView;
    [self.categoryBar detachFromScrollView:other];
    active.hidden = NO;
    other.hidden = YES;
    // The large title follows the first scroll view
    [self.view sendSubviewToBack:other];
    [self.view sendSubviewToBack:active];
    if (@available(iOS 15.0, *)) [self setContentScrollView:active forEdge:NSDirectionalRectEdgeAll];
    [self updateLeftItems];
    [self updateEmptyState];
    if (![self isSearchFiltering]) self.needsInitialScrollOffset = YES;
    [self.tableView reloadData];
    [self.grid reload];
    [self syncCategoryBarAndInsets];
    [self updateSectionIndexBarAnimated:YES];
    [self layoutSectionIndexBar];
}

- (void)handleTweaksChanged:(NSNotification *)note {
    [self applyTweaks];
}

- (void)wrapLongNamesSettingChanged:(NSNotification *)note {
    self.tableView.rowHeight = [[NSUserDefaults standardUserDefaults] boolForKey:@"RCWrapLongNamesEnabled"] ? UITableViewAutomaticDimension : 64.0;
    [self.tableView reloadData];
}

// Split View: beside the pane the list sits on the floating sidebar's lighter surface
- (void)applyBackgroundColors {
    RCConfigManager *cm = [RCConfigManager sharedManager];
    UIColor *mainBg = self.splitPaneOpen ? RCLandscapeSplitPanelColor() : [cm tweakColorForKey:@"mainBackground" defaultVal:0.09];
    self.view.backgroundColor = mainBg;
    self.navigationController.navigationBar.backgroundColor = self.splitPaneOpen ? mainBg : [cm tweakColorForKey:@"navBar" defaultVal:0.09];
    // Keep this screen's nav bar seamless with mainBackground so starting scrolled past the
    // hidden search bar doesn't trigger the lighter blurred standardAppearance strip.
    UINavigationBarAppearance *appearance = [[UINavigationBarAppearance alloc] init];
    [appearance configureWithOpaqueBackground];
    appearance.backgroundColor = mainBg;
    appearance.backgroundEffect = nil;
    appearance.shadowColor = [UIColor clearColor];
    appearance.titleTextAttributes = @{ NSForegroundColorAttributeName: [UIColor labelColor] };
    self.navigationItem.standardAppearance = appearance;
    self.navigationItem.scrollEdgeAppearance = appearance;
    self.navigationItem.compactAppearance = appearance;
    if (@available(iOS 15.0, *)) {
        self.navigationItem.compactScrollEdgeAppearance = appearance;
    }
    self.tableView.backgroundColor = mainBg;
    self.grid.collectionView.backgroundColor = mainBg;
}

- (void)applyTweaks {
    RCConfigManager *cm = [RCConfigManager sharedManager];
    [self applyBackgroundColors];
    self.tableView.separatorColor = [cm tweakColorForKey:@"separators" defaultVal:0.30];
    [self applySearchStyling];
    [self.tableView reloadData];
    [self.grid reload];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (@available(iOS 13.0, *)) {
        if ([self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection]) {
            [self applyTweaks];
        }
    }
}

- (void)setupFooterView {
    UIView *footerView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 60)];
    footerView.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    
    // App Title Label
    UILabel *appTitleLabel = [[UILabel alloc] init];
    appTitleLabel.translatesAutoresizingMaskIntoConstraints = NO;
    appTitleLabel.textAlignment = NSTextAlignmentCenter;
    appTitleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    appTitleLabel.textColor = [UIColor secondaryLabelColor]; // Match opacity of Volume Buttons header
    appTitleLabel.text = @"RemoteCompanion";
    
    // Version Label
    UILabel *versionLabel = [[UILabel alloc] init];
    versionLabel.translatesAutoresizingMaskIntoConstraints = NO;
    versionLabel.textAlignment = NSTextAlignmentCenter;
    versionLabel.font = [UIFont systemFontOfSize:13];
    versionLabel.textColor = [UIColor secondaryLabelColor];
    
    NSDictionary *infoDict = [[NSBundle mainBundle] infoDictionary];
    NSString *version = [infoDict objectForKey:@"CFBundleShortVersionString"];
    versionLabel.text = [NSString stringWithFormat:@"v%@", version];
    
    [footerView addSubview:appTitleLabel];
    [footerView addSubview:versionLabel];
    
    // Add Tap Gesture to Footer Labels
    appTitleLabel.userInteractionEnabled = YES;
    versionLabel.userInteractionEnabled = YES;
    
    UITapGestureRecognizer *titleTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(openGitHub)];
    [appTitleLabel addGestureRecognizer:titleTap];
    
    UITapGestureRecognizer *versionTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(openGitHub)];
    [versionLabel addGestureRecognizer:versionTap];
    
    [NSLayoutConstraint activateConstraints:@[
        // Stack Title on top of Version
        [appTitleLabel.centerXAnchor constraintEqualToAnchor:footerView.centerXAnchor],
        [appTitleLabel.topAnchor constraintEqualToAnchor:footerView.topAnchor constant:10],
        [appTitleLabel.heightAnchor constraintEqualToConstant:20],
        
        [versionLabel.centerXAnchor constraintEqualToAnchor:footerView.centerXAnchor],
        [versionLabel.topAnchor constraintEqualToAnchor:appTitleLabel.bottomAnchor constant:0],
        [versionLabel.heightAnchor constraintEqualToConstant:16]
    ]];
    
    self.tableView.tableFooterView = footerView;
}
- (void)handleConfigChanged:(NSNotification *)note {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self updateLeftItems];
        // Only reload if we're the visible VC; if we're buried in the stack
        // during an animated transition, skip — viewWillAppear will reload on return.
        if (self.isViewLoaded && self.view.window && self.navigationController.topViewController == self) {
            [self reloadTableData];
        }
    });
}

- (void)handleRefresh {
    [[RCConfigManager sharedManager] loadConfig];
    [[NSNotificationCenter defaultCenter] postNotificationName:RCConfigChangedNotification object:nil];
    
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self.refreshControl endRefreshing];
        [self.gridRefresh endRefreshing];
        [self endTwoStageRefresh];
    });
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    self.leaving = NO;
    UIViewController *fromVC = [self.transitionCoordinator viewControllerForKey:UITransitionContextFromViewControllerKey];
    if ([fromVC isKindOfClass:[RCNewTriggerViewController class]]) {
        self.shouldTuckSearchOnReturn = NO;
    }
    [self reloadTableData];
    [self updatePauseState];
    [self keepSearchTuckedOnReturn];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self syncCategoryBarAndInsets];
    [self keepSearchTuckedOnReturn];
    self.shouldTuckSearchOnReturn = NO;
}

// Coming back from a trigger, the list starts past the search bar, also when the bar was showing before.
// It's moved before the list slides in: afterwards, the title would jump over the empty space.
- (void)keepSearchTuckedOnReturn {
    if (!self.shouldTuckSearchOnReturn || [self isSearchFiltering] || self.navigationController.topViewController != self) return;
    UIScrollView *active = [self activeScrollView];
    if ((!active.window && active.safeAreaInsets.top <= 0) || active.isTracking) return; // its insets aren't known yet
    CGFloat tuckedY = -active.adjustedContentInset.top + RCSearchBarHeight;
    if (active.contentOffset.y >= tuckedY - 0.5) return;
    [active setContentOffset:CGPointMake(active.contentOffset.x, tuckedY) animated:NO];
    [self layoutSearchBar];
    if (self.categoryBar.superview == active) [self.categoryBar layoutInScrollView:active];
    [self layoutSectionIndexBar];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    // The invitation belongs to this screen, not to the editor pushed above it
    self.emptyView.hidden = YES;
    if (self.navigationController && self.navigationController.topViewController != self && ![self isSearchFiltering]) {
        if (self.searchField.isFirstResponder) [self.searchField resignFirstResponder];
        self.shouldTuckSearchOnReturn = (self.lastSettledOffsetFromOpen <= RCSearchBarHeight + 1.0);
        UIScrollView *active = [self activeScrollView];
        self.leavingOffset = active.contentOffset.y;
        self.leaving = active != nil && !active.isDecelerating;
    }
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    self.leaving = NO;
}

// iOS 17 scrolls the list to its very top as a trigger opens, which showed as the title moving down
// while the list slid out
- (void)keepOffsetWhileLeaving {
    if (!self.leaving) return;
    UIScrollView *active = [self activeScrollView];
    if (active.isTracking || fabs(active.contentOffset.y - self.leavingOffset) < 0.5) return;
    [active setContentOffset:CGPointMake(active.contentOffset.x, self.leavingOffset) animated:NO];
}

// Paused button triggers (the Button Triggers action, or another tweak): a line above the title,
// and Resume when it's the action's pause. The states are the tweak's (see RC_TriggersPaused).
- (void)updatePauseState {
    static int untilToken = -1, tweakToken = -1;
    static dispatch_once_t once;
    __weak typeof(self) weakSelf = self;
    dispatch_once(&once, ^{
        notify_register_check("com.pizzaman.rc.pause_buttons_until", &untilToken);
        notify_register_check("com.pizzaman.rc.pause_triggers", &tweakToken);
        int t1, t2;
        notify_register_dispatch("com.pizzaman.rc.pause_buttons_until", &t1, dispatch_get_main_queue(), ^(int t) { [weakSelf updatePauseState]; });
        notify_register_dispatch("com.pizzaman.rc.pause_triggers", &t2, dispatch_get_main_queue(), ^(int t) { [weakSelf updatePauseState]; });
    });
    uint64_t until = 0, byTweak = 0;
    if (untilToken != -1) notify_get_state(untilToken, &until);
    if (tweakToken != -1) notify_get_state(tweakToken, &byTweak);
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
    if (until != UINT64_MAX && until <= (uint64_t)now) until = 0;

    NSString *prompt = nil;
    if (until == UINT64_MAX) {
        prompt = @"Button triggers paused";
    } else if (until) {
        NSString *time = [NSDateFormatter localizedStringFromDate:[NSDate dateWithTimeIntervalSince1970:until] dateStyle:NSDateFormatterNoStyle timeStyle:NSDateFormatterShortStyle];
        prompt = [NSString stringWithFormat:@"Button triggers paused until %@", time];
        // Clear the line when the pause runs out
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((until - now + 1) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [weakSelf updatePauseState]; });
    } else if (byTweak) {
        prompt = @"Button triggers paused by another tweak";
    }
    self.navigationItem.prompt = prompt;
    self.pausedByAction = until != 0;
    [self updateLeftItems];
}

- (void)resumeButtonTriggers {
    [[RCServerClient sharedClient] executeCommand:@"button triggers resume" completion:^(NSString *output, NSError *error) {}];
}

- (void)reloadTableData {
    NSMutableArray *sections = [NSMutableArray array];
    NSMutableArray *titles = [NSMutableArray array];

    RCConfigManager *config = [RCConfigManager sharedManager];

    // Only a trigger that has been added is listed. A trigger is added when it has an
    // entry in the config: the + menu makes one, and deleting removes it.
    // A trigger that's only a Chained Trigger's step (no actions of its own) isn't listed: the
    // chain is what it's there for.
    NSPredicate *added = [NSPredicate predicateWithBlock:^BOOL(NSString *key, NSDictionary *bindings) {
        return [config triggerDataForKey:key] != nil && ![config isChainStepOnly:key];
    }];

    // Get ordered favorites from config
    // A trigger that was deleted isn't shown, even if it was left in Favorites
    NSArray *allFavorites = [[config orderedFavorites] filteredArrayUsingPredicate:added];

    // Add Favorites section at top if there are any
    if (allFavorites.count > 0) {
        [sections addObject:[allFavorites mutableCopy]];
        [titles addObject:@"Favorites"];
    }

    // Helper to add section. A favorite is listed under Favorites and in its own
    // section too, so picking a category (Apple Watch) still shows it.
    void (^addSection)(NSArray *, NSString *, BOOL) = ^(NSArray *keys, NSString *title, BOOL hideIfEmpty) {
        NSArray *filtered = [keys filteredArrayUsingPredicate:added];
        if (filtered.count > 0 || !hideIfEmpty) {
            [sections addObject:filtered];
            [titles addObject:title];
        }
    };

    // Standard Sections
    addSection(RCTriggerKeysForSection(@"Volume Buttons"), @"Volume Buttons", YES);
    addSection(RCTriggerKeysForSection(@"Power Button"), @"Power Button", YES);
    addSection(RCTriggerKeysForSection(@"Status Bar"), @"Status Bar", YES);
    addSection(RCTriggerKeysForSection(@"Edge Gestures"), @"Edge Gestures", YES);
    addSection(RCTriggerKeysForSection(@"Bottom Bar Gestures"), @"Bottom Bar Gestures", YES);
    // Multi-Finger Gestures Section (Only show if added)
    NSMutableArray *multiFingerKeys = [NSMutableArray array];
    for (NSString *key in [RCConfigManager multiFingerTriggerKeys]) {
        if ([[RCConfigManager sharedManager] triggerDataForKey:key]) [multiFingerKeys addObject:key];
    }
    addSection(multiFingerKeys, @"Multi-Finger Gestures", YES);
    if ([RCConfigManager hasHomeButton]) {
        addSection(RCTriggerKeysForSection(@"Home Button"), @"Home Button", YES);
    }
    addSection(RCTriggerKeysForSection(@"Ringer Switch"), @"Ringer Switch", YES);
    // Apple Watch Section (Only show if added)
    NSMutableArray *watchKeys = [NSMutableArray array];
    for (NSString *key in @[@"trigger_watch_ping", @"trigger_watch_ping_hold", @"trigger_watch_connect", @"trigger_watch_disconnect", @"trigger_watch_charging_start", @"trigger_watch_charging_stop", @"trigger_watch_face"]) {
        if ([[RCConfigManager sharedManager] triggerDataForKey:key]) [watchKeys addObject:key];
    }
    for (NSString *key in [[RCConfigManager sharedManager] allConfiguredTriggerKeys]) {
        if ([key hasPrefix:@"trigger_watch_face_"]) [watchKeys addObject:key];
    }
    NSMutableArray *watchBatteryKeys = [NSMutableArray array];
    for (NSString *key in [[RCConfigManager sharedManager] allConfiguredTriggerKeys]) {
        if ([key hasPrefix:@"trigger_watch_battery_"]) [watchBatteryKeys addObject:key];
    }
    [watchBatteryKeys sortUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        NSString *(^level)(NSString *) = ^NSString *(NSString *key) {
            return key.length > 28 ? [key substringFromIndex:28] : @"";
        };
        NSComparisonResult byLevel = [@([level(a) integerValue]) compare:@([level(b) integerValue])];
        return byLevel != NSOrderedSame ? byLevel : [b compare:a]; // "below" before "above"
    }];
    [watchKeys addObjectsFromArray:watchBatteryKeys];
    addSection(watchKeys, @"Apple Watch", YES);
    // Device State Section (Only show if configured, hide if empty)
    NSMutableArray *deviceStateKeys = [NSMutableArray array];
    // Focus triggers, by name, On before Off
    NSMutableArray *focusKeys = [NSMutableArray array];
    for (NSString *key in [[RCConfigManager sharedManager] allConfiguredTriggerKeys]) {
        if ([key hasPrefix:@"trigger_device_focus_"]) [focusKeys addObject:key];
    }
    [focusKeys sortUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        NSString *(^focus)(NSString *) = ^NSString *(NSString *key) {
            NSRange r = [key rangeOfString:@"_" options:0 range:NSMakeRange(21, key.length - 21)];
            return r.location == NSNotFound ? @"" : [key substringFromIndex:r.location + 1];
        };
        NSComparisonResult byName = [focus(a) localizedCaseInsensitiveCompare:focus(b)];
        return byName != NSOrderedSame ? byName : [b compare:a]; // "on" before "off"
    }];
    [deviceStateKeys addObjectsFromArray:focusKeys];
    NSArray *configuredKeys = [[RCConfigManager sharedManager] allConfiguredTriggerKeys];
    // Battery Level triggers, lowest level first
    NSMutableArray *batteryKeys = [NSMutableArray array];
    for (NSString *key in configuredKeys) {
        if ([key hasPrefix:@"trigger_device_battery_"]) [batteryKeys addObject:key];
    }
    [batteryKeys sortUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        NSComparisonResult byLevel = [@([[a substringFromIndex:29] integerValue]) compare:@([[b substringFromIndex:29] integerValue])];
        return byLevel != NSOrderedSame ? byLevel : [b compare:a]; // "below" before "above"
    }];
    [deviceStateKeys addObjectsFromArray:batteryKeys];
    if ([configuredKeys containsObject:@"trigger_device_lock"]) {
        [deviceStateKeys addObject:@"trigger_device_lock"];
    }
    if ([configuredKeys containsObject:@"trigger_device_unlock"]) {
        [deviceStateKeys addObject:@"trigger_device_unlock"];
    }
    if ([configuredKeys containsObject:@"trigger_device_lock_screen_shown"]) {
        [deviceStateKeys addObject:@"trigger_device_lock_screen_shown"];
    }
    if ([configuredKeys containsObject:@"trigger_power_connect"]) {
        [deviceStateKeys addObject:@"trigger_power_connect"];
    }
    if ([configuredKeys containsObject:@"trigger_power_disconnect"]) {
        [deviceStateKeys addObject:@"trigger_power_disconnect"];
    }
    for (NSString *key in @[@"trigger_device_airplane_on", @"trigger_device_airplane_off", @"trigger_device_camera_on", @"trigger_device_camera_off"]) {
        if ([configuredKeys containsObject:key]) [deviceStateKeys addObject:key];
    }
    for (NSString *key in @[@"trigger_device_rotated_landscape", @"trigger_device_rotated_portrait"]) {
        if ([configuredKeys containsObject:key]) [deviceStateKeys addObject:key];
    }
    if ([configuredKeys containsObject:@"trigger_carplay_connect"]) {
        [deviceStateKeys addObject:@"trigger_carplay_connect"];
    }
    if ([configuredKeys containsObject:@"trigger_carplay_disconnect"]) {
        [deviceStateKeys addObject:@"trigger_carplay_disconnect"];
    }
    if ([configuredKeys containsObject:@"trigger_device_findmy_sound"]) {
        [deviceStateKeys addObject:@"trigger_device_findmy_sound"];
    }
    if ([configuredKeys containsObject:@"trigger_media_play"]) {
        [deviceStateKeys addObject:@"trigger_media_play"];
    }
    if ([configuredKeys containsObject:@"trigger_media_pause"]) {
        [deviceStateKeys addObject:@"trigger_media_pause"];
    }
    if ([configuredKeys containsObject:@"trigger_media_track_change"]) {
        [deviceStateKeys addObject:@"trigger_media_track_change"];
    }
    for (NSString *key in @[@"trigger_device_call_incoming", @"trigger_device_call_start", @"trigger_device_call_end"]) {
        if ([configuredKeys containsObject:key]) [deviceStateKeys addObject:key];
    }
    addSection(deviceStateKeys, @"Device State", YES);
    // Physical orientation: how the phone is held, whatever the screen does (rotation lock
    // included). Its own section, so the rotated triggers above stay about the screen.
    NSMutableArray *orientationKeys = [NSMutableArray array];
    for (NSString *key in @[@"trigger_device_orientation_portrait_up", @"trigger_device_orientation_landscape_left", @"trigger_device_orientation_landscape_right", @"trigger_device_orientation_portrait_upside_down"]) {
        if ([configuredKeys containsObject:key]) [orientationKeys addObject:key];
    }
    addSection(orientationKeys, @"Physical Orientation", YES);
    // Control Center buttons, by number
    NSMutableArray *ccButtonKeys = [NSMutableArray array];
    for (NSString *key in [[RCConfigManager sharedManager] allConfiguredTriggerKeys]) {
        if ([key hasPrefix:RCControlCenterButtonKeyPrefix]) [ccButtonKeys addObject:key];
    }
    [ccButtonKeys sortUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        BOOL aHold = [RCControlCenterTriggerViewController isHoldTriggerKey:a];
        BOOL bHold = [RCControlCenterTriggerViewController isHoldTriggerKey:b];
        NSString *aBase = [RCControlCenterTriggerViewController buttonKeyForTriggerKey:a] ?: a;
        NSString *bBase = [RCControlCenterTriggerViewController buttonKeyForTriggerKey:b] ?: b;
        NSComparisonResult baseCmp = [aBase compare:bBase options:NSNumericSearch];
        if (baseCmp != NSOrderedSame) return baseCmp;
        if (aHold == bHold) return NSOrderedSame;
        return aHold ? NSOrderedDescending : NSOrderedAscending;
    }];
    addSection(ccButtonKeys, @"Control Center Buttons", YES);
    // Widget buttons, by number
    NSMutableArray *widgetButtonKeys = [NSMutableArray array];
    for (NSString *key in [[RCConfigManager sharedManager] allConfiguredTriggerKeys]) {
        if ([key hasPrefix:RCWidgetButtonKeyPrefix]) [widgetButtonKeys addObject:key];
    }
    [widgetButtonKeys sortUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        return [a compare:b options:NSNumericSearch];
    }];
    addSection(widgetButtonKeys, @"Widget Triggers", YES);
    addSection(@[@"shake"], @"Motion Gestures", YES);

    // Dynamic Sections (Hide if empty)
    addSection([[RCConfigManager sharedManager] nfcTriggerKeys], @"NFC Tags", YES);
    addSection([[RCConfigManager sharedManager] notificationTapTriggerKeys], @"Notifications", YES);

    // WiFi Section
    NSMutableArray *wifiKeys = [NSMutableArray array];
    for (NSString *key in [[RCConfigManager sharedManager] allConfiguredTriggerKeys]) {
        if ([key hasPrefix:@"wifi_"]) [wifiKeys addObject:key];
    }
    addSection(wifiKeys, @"WiFi Network Triggers", YES);

    // Location Section: each place's arriving, then its leaving
    NSMutableArray *locationKeys = [NSMutableArray array];
    for (NSString *key in [[RCConfigManager sharedManager] allConfiguredTriggerKeys]) {
        if ([key hasPrefix:@"loc_arrive_"] || [key hasPrefix:@"loc_leave_"]) [locationKeys addObject:key];
    }
    [locationKeys sortUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        return [[[RCConfigManager sharedManager] displayNameForTrigger:a] localizedStandardCompare:[[RCConfigManager sharedManager] displayNameForTrigger:b]];
    }];
    addSection(locationKeys, @"Location Triggers", YES);

    // Bluetooth Section
    NSMutableArray *btKeys = [NSMutableArray array];
    for (NSString *key in [[RCConfigManager sharedManager] allConfiguredTriggerKeys]) {
        if ([key hasPrefix:@"bt_"]) [btKeys addObject:key];
    }
    addSection(btKeys, @"Bluetooth Device Triggers", YES);

    // Add-on triggers (ADDONS.md)
    NSMutableArray *addOnKeys = [NSMutableArray array];
    for (NSString *key in [[RCConfigManager sharedManager] allConfiguredTriggerKeys]) {
        if ([RCAddOnCatalog isAddOnTriggerKey:key]) [addOnKeys addObject:key];
    }
    addSection(addOnKeys, @"Add-on Triggers", YES);

    NSMutableArray *outputKeys = [NSMutableArray array];
    for (NSString *key in [[RCConfigManager sharedManager] allConfiguredTriggerKeys]) {
        if ([key hasPrefix:@"output_"]) [outputKeys addObject:key];
    }
    addSection(outputKeys, @"Audio Output Triggers", YES);

    // Notification Triggers Section
    NSMutableArray *notifKeys = [NSMutableArray array];
    for (NSString *key in [[RCConfigManager sharedManager] allConfiguredTriggerKeys]) {
        if ([key hasPrefix:@"notif_"] || [key hasPrefix:@"notify_"]) [notifKeys addObject:key];
    }
    addSection(notifKeys, @"Notification Triggers", YES);

    // App Launch Section
    NSMutableArray *appKeys = [NSMutableArray array];
    for (NSString *key in [[RCConfigManager sharedManager] allConfiguredTriggerKeys]) {
        if ([key hasPrefix:@"app_launch_"]) [appKeys addObject:key];
    }
    addSection(appKeys, @"App Launch Triggers", YES);

    NSMutableArray *appExitKeys = [NSMutableArray array];
    for (NSString *key in [[RCConfigManager sharedManager] allConfiguredTriggerKeys]) {
        if ([key hasPrefix:@"app_exit_"]) [appExitKeys addObject:key];
    }
    addSection(appExitKeys, @"App Exit Triggers", YES);

    NSMutableArray *appHoldKeys = [NSMutableArray array];
    for (NSString *key in [[RCConfigManager sharedManager] allConfiguredTriggerKeys]) {
        if ([key hasPrefix:@"app_hold_"]) [appHoldKeys addObject:key];
    }
    addSection(appHoldKeys, @"App Long Press Triggers", YES);

    NSMutableArray *appMenuKeys = [NSMutableArray array];
    for (NSString *key in [[RCConfigManager sharedManager] allConfiguredTriggerKeys]) {
        if ([key hasPrefix:@"app_menu_"]) [appMenuKeys addObject:key];
    }
    addSection(appMenuKeys, @"App Menu Item Triggers", YES);

    // Scheduled Triggers Section
    NSMutableArray *schedKeys = [NSMutableArray array];
    for (NSString *key in [[RCConfigManager sharedManager] allConfiguredTriggerKeys]) {
        if ([key hasPrefix:@"sched_"]) [schedKeys addObject:key];
    }
    addSection(schedKeys, @"Scheduled Triggers", YES);

    // Chained Triggers Section
    NSMutableArray *chainKeys = [NSMutableArray array];
    for (NSString *key in [[RCConfigManager sharedManager] allConfiguredTriggerKeys]) {
        if ([key hasPrefix:@"chain_"]) [chainKeys addObject:key];
    }
    addSection(chainKeys, @"Chained Triggers", YES);

    // MQTT Subscription Triggers Section
    NSMutableArray *mqttKeys = [NSMutableArray array];
    for (NSString *key in [[RCConfigManager sharedManager] allConfiguredTriggerKeys]) {
        if ([key hasPrefix:@"mqtt_sub_"] || [key hasPrefix:@"mqtt_"]) [mqttKeys addObject:key];
    }
    addSection(mqttKeys, @"MQTT Subscription Triggers", YES);

    // Configuration Section
    NSMutableArray *configKeys = [NSMutableArray array];
    if ([[RCConfigManager sharedManager] triggerDataForKey:@"trigger_sequence_edited"]) [configKeys addObject:@"trigger_sequence_edited"];
    addSection(configKeys, @"Configuration", YES);

    // Favorites stays pinned at the top; the rest go alphabetical, so the list,
    // the category chips and the letter rail all agree on where a category is
    NSUInteger firstSortable = 0;
    if (titles.count > 0 && [titles[0] isEqualToString:@"Favorites"]) firstSortable = 1;
    if (titles.count - firstSortable > 1) {
        NSMutableArray<NSNumber *> *order = [NSMutableArray arrayWithCapacity:titles.count - firstSortable];
        for (NSUInteger i = firstSortable; i < titles.count; i++) [order addObject:@(i)];
        [order sortUsingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) {
            return [titles[a.unsignedIntegerValue] localizedCaseInsensitiveCompare:titles[b.unsignedIntegerValue]];
        }];

        NSMutableArray *sortedSections = [NSMutableArray arrayWithCapacity:titles.count];
        NSMutableArray *sortedTitles = [NSMutableArray arrayWithCapacity:titles.count];
        for (NSUInteger i = 0; i < firstSortable; i++) {
            [sortedSections addObject:sections[i]];
            [sortedTitles addObject:titles[i]];
        }
        for (NSNumber *index in order) {
            [sortedSections addObject:sections[index.unsignedIntegerValue]];
            [sortedTitles addObject:titles[index.unsignedIntegerValue]];
        }
        sections = sortedSections;
        titles = sortedTitles;
    }

    self.allSections = sections;
    self.allSectionTitles = titles;

    NSMutableDictionary<NSString *, NSString *> *sectionByKey = [NSMutableDictionary dictionary];
    NSMutableSet<NSString *> *favoritesSet = [NSMutableSet set];
    for (NSUInteger i = 0; i < sections.count; i++) {
        NSString *title = titles[i];
        BOOL isFavorites = [title isEqualToString:@"Favorites"];
        for (NSString *key in sections[i]) {
            if (isFavorites) {
                [favoritesSet addObject:key];
            } else if (!sectionByKey[key]) {
                sectionByKey[key] = title;
            }
        }
    }
    self.triggerSectionByKey = sectionByKey;
    self.favoriteKeySet = favoritesSet;
    [self.searchTextCache removeAllObjects];

    [self applyActiveFilter];

    [self updatePauseState]; // the left button is Resume while paused, otherwise none

    [self updateEmptyState];
    [self.tableView reloadData];
    [self.grid reload];
    [self syncCategoryBarAndInsets];
}

#pragma mark - Onboarding

// The left rail belongs to the full list: the Compact grid, a single category
// and an empty screen all leave nothing to scrub.
- (void)updateSectionIndexBarAnimated:(BOOL)animated {
    BOOL show = !self.compactLayout && (self.selectedCategoryTitle == nil || [self isSearchFiltering]) && self.sectionTitles.count > 1;
    [self.sectionIndexBar setShown:show animated:animated];
}

// The rail starts below the navigation bar, the large title, search bar (if shown)
// and category bar (one to three lines, per Settings > Layout). The table's adjusted inset
// is exactly the top of its first visible row.
- (void)layoutSectionIndexBar {
    UIScrollView *active = [self activeScrollView];
    CGFloat minChrome = [self navigationBarBottomInView] + ([self isSearchFiltering] ? RCSearchBarHeight : 0.0);
    CGFloat rowZeroScreenY = active ? (-active.contentOffset.y) : minChrome;
    self.sectionIndexBar.topChrome = MAX(minChrome, rowZeroScreenY);
    [self.sectionIndexBar layoutInView:self.view];
}

// With no trigger added (and not searching), show the invitation. Empty search results
// use a separate no-matches view so RCEmptyTriggersView stays reserved for first run.
- (void)updateEmptyState {
    [self updateSectionIndexBarAnimated:NO];
    BOOL filtering = [self isSearchFiltering];
    BOOL hasAnyTriggers = self.allSections.count > 0;
    BOOL showEmpty = !filtering && !hasAnyTriggers;
    BOOL showNoMatches = filtering && self.sections.count == 0;
    BOOL wasEmptyHidden = self.emptyView.hidden || self.emptyView.superview == nil;

    if (filtering || !hasAnyTriggers) {
        self.categoryBar.hidden = YES;
    } else {
        self.categoryBar.hidden = (self.categoryBar.rows <= 0);
    }

    BOOL hideFooter = showEmpty || showNoMatches || (!hasAnyTriggers && !filtering);
    self.tableView.tableFooterView = hideFooter ? nil : self.tableFooterView;
    self.grid.footerView = hideFooter ? nil : self.gridFooterView;

    if (showNoMatches) {
        self.noMatchesView.hidden = NO;
        [self layoutNoMatchesView];
        [self.view bringSubviewToFront:self.noMatchesView];
    } else {
        self.noMatchesView.hidden = YES;
    }

    if (!showEmpty) {
        self.emptyView.hidden = YES;
        return;
    }
    if (!self.emptyView) {
        self.emptyView = [[RCEmptyTriggersView alloc] initWithFrame:CGRectZero];
        __weak typeof(self) weakSelf = self;
        self.emptyView.onAdd = ^{ [weakSelf addNewItem]; };
    }
    // Above the list and the grid, below the navigation bar
    UIView *host = self.view;
    self.emptyView.navigationBar = self.navigationController.navigationBar;
    if (self.emptyView.superview != host) [host addSubview:self.emptyView];
    self.emptyView.frame = host.bounds;
    [host bringSubviewToFront:self.emptyView];
    self.emptyView.hidden = NO;
    [self.emptyView setNeedsLayout];
    [self.emptyView layoutIfNeeded];
    if (wasEmptyHidden) [self.emptyView playIntro];
}


- (void)setEditing:(BOOL)editing animated:(BOOL)animated {
    [super setEditing:editing animated:animated];
    if ([self compactLayout]) self.grid.editing = editing;
    else [self.tableView setEditing:editing animated:animated];
    UIImpactFeedbackGenerator *haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
    [haptic impactOccurred];
}

- (void)openSettings {
    RCSettingsViewController *settingsVC = [[RCSettingsViewController alloc] init];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:settingsVC];
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)openTriggerWithKey:(NSString *)triggerKey {
    [self showTriggerKey:triggerKey];
}

// Opens a trigger's actions: in the pane when Split View takes it, else pushed as before
- (BOOL)showTriggerKey:(NSString *)triggerKey {
    if (!triggerKey.length) return NO;
    if (self.splitTriggerHandler && self.splitTriggerHandler(triggerKey)) return YES;
    RCActionsViewController *actionsVC = [[RCActionsViewController alloc] initWithTriggerKey:triggerKey];
    [self.navigationController pushViewController:actionsVC animated:YES];
    return YES;
}

// YES when the container took the trigger into the pane (the screen was pushed over the list)
+ (BOOL)splitTookTriggerKey:(NSString *)triggerKey fromScreen:(UIViewController *)screen {
    UINavigationController *nav = screen.navigationController;
    if (!nav || !triggerKey.length) return NO;
    UIViewController *root = nav.viewControllers.firstObject;
    if (![root isKindOfClass:[RCTriggersViewController class]]) return NO;
    RCTriggersViewController *triggers = (RCTriggersViewController *)root;
    return triggers.splitTriggerHandler && triggers.splitTriggerHandler(triggerKey);
}

// A flow screen that replaces itself with the new trigger's actions screen
+ (void)replaceFlowScreen:(UIViewController *)screen withTriggerKey:(NSString *)triggerKey {
    if (!triggerKey.length) return;
    UINavigationController *nav = screen.navigationController;
    if (!nav) return;
    if ([self splitTookTriggerKey:triggerKey fromScreen:screen]) return;
    NSMutableArray *vcs = [nav.viewControllers mutableCopy];
    if (vcs.lastObject == screen) [vcs removeLastObject];
    [vcs addObject:[[RCActionsViewController alloc] initWithTriggerKey:triggerKey]];
    [nav setViewControllers:vcs animated:YES];
}

// A flow screen that opens the new trigger's actions on top of itself
+ (void)openFromFlowScreen:(UIViewController *)screen withTriggerKey:(NSString *)triggerKey {
    if (!triggerKey.length) return;
    UINavigationController *nav = screen.navigationController;
    if (!nav) return;
    if ([self splitTookTriggerKey:triggerKey fromScreen:screen]) return;
    [nav pushViewController:[[RCActionsViewController alloc] initWithTriggerKey:triggerKey] animated:YES];
}

// A picker's result (an app, a watch face): the trigger it made opens in place of the picker,
// or in the pane when Split View takes it (the container pops back to the list)
- (void)finishPickerWithTriggerKey:(NSString *)triggerKey {
    if (!triggerKey.length) return;
    if (self.splitTriggerHandler && self.splitTriggerHandler(triggerKey)) return;
    UINavigationController *nav = self.navigationController;
    NSMutableArray *vcs = [nav.viewControllers mutableCopy];
    if (vcs.count > 1) [vcs removeLastObject]; // the picker
    [vcs addObject:[[RCActionsViewController alloc] initWithTriggerKey:triggerKey]];
    [nav setViewControllers:vcs animated:YES];
}

// Split View: the trigger shown in the pane (nil: none). List redraws just the two rows; the
// Compact grid is told which tile to ring
- (void)setHighlightedTriggerKey:(NSString *)highlightedTriggerKey {
    NSString *key = [highlightedTriggerKey copy];
    if (key == _highlightedTriggerKey || [key isEqualToString:_highlightedTriggerKey]) return;
    NSString *old = _highlightedTriggerKey;
    _highlightedTriggerKey = key;
    if (self.grid) self.grid.selectedKey = key;
    if (!self.isViewLoaded) return;
    [self reloadTriggerRowForHighlight:old];
    [self reloadTriggerRowForHighlight:key];
}

// The row a trigger has in the list as shown (nil when it is filtered out or not listed)
- (NSIndexPath *)indexPathForTriggerKey:(NSString *)triggerKey {
    if (!triggerKey.length) return nil;
    NSInteger displaySections = [self displaySectionCount];
    for (NSInteger s = 0; s < displaySections; s++) {
        NSInteger real = [self realSectionForDisplaySection:s];
        if (real < 0 || real >= (NSInteger)self.sections.count) continue;
        NSArray<NSString *> *keys = self.sections[real];
        NSUInteger row = [keys indexOfObject:triggerKey];
        if (row == NSNotFound) continue;
        if (s < (NSInteger)[self.tableView numberOfSections] && (NSInteger)row < [self.tableView numberOfRowsInSection:s]) {
            return [NSIndexPath indexPathForRow:(NSInteger)row inSection:s];
        }
        return nil;
    }
    return nil;
}

- (void)reloadTriggerRowForHighlight:(NSString *)triggerKey {
    NSIndexPath *path = [self indexPathForTriggerKey:triggerKey];
    if (path) [self.tableView reloadRowsAtIndexPaths:@[path] withRowAnimation:UITableViewRowAnimationNone];
}

- (BOOL)isHighlightedIndexPath:(NSIndexPath *)indexPath {
    if (!self.highlightedTriggerKey.length) return NO;
    return [[self triggerKeyAtIndexPath:indexPath] isEqualToString:self.highlightedTriggerKey];
}

// Split View: beside the pane, Compact caps at three tiles per row whatever the 2-4 setting
- (void)setSplitPaneOpen:(BOOL)splitPaneOpen {
    if (splitPaneOpen == _splitPaneOpen) return;
    _splitPaneOpen = splitPaneOpen;
    // The list sits on the floating sidebar's lighter surface while the pane is open
    if (self.isViewLoaded) [self applyBackgroundColors];
    if (!self.grid) return;
    self.grid.splitMaxPerRow = splitPaneOpen ? 3 : 0;
    [self.grid.collectionView.collectionViewLayout invalidateLayout];
    [self.grid reload];
}

// The New Trigger menu's entries: {title, icon, section, handler, and "key" for a built-in trigger or
// "kind" (its keys' prefix) for one that's created, such as an NFC tag}. push opens a screen over
// the menu; replace opens one in its place.
- (NSMutableArray<NSDictionary *> *)newTriggerItemsPushing:(void (^)(UIViewController *))push replacing:(void (^)(UIViewController *))replaceMenuWith {
    __weak typeof(self) weakSelf = self;
    NSMutableArray *items = [@[
        @{ @"title": @"NFC Tag", @"icon": @"wave.3.right", @"section": @"Nearby", @"handler": ^{ push([[RCNFCTriggerViewController alloc] init]); } },
        @{ @"title": @"Wi-Fi Network", @"icon": @"wifi", @"section": @"Nearby", @"handler": ^{ push([[RCWiFiTriggerViewController alloc] init]); } },
        @{ @"title": @"Location", @"icon": @"location.fill", @"section": @"Nearby", @"handler": ^{ push([[RCLocationTriggerViewController alloc] init]); } },
        @{ @"title": @"Bluetooth Device", @"icon": @"dot.radiowaves.left.and.right", @"image": RCBluetoothIcon(20), @"section": @"Nearby", @"handler": ^{ push([[RCBluetoothTriggerViewController alloc] init]); } },
        @{ @"title": @"Audio Output", @"icon": @"airplayaudio", @"section": @"Nearby", @"handler": ^{ push([[RCAudioOutputTriggerViewController alloc] init]); } },
        @{ @"title": @"App Launch", @"icon": @"square.grid.2x2", @"section": @"Apps", @"handler": ^{
            RCAppPickerViewController *vc = [[RCAppPickerViewController alloc] init];
            vc.allowsMultipleApps = YES;
            vc.suppressAutoPop = YES; // We handle navigation ourselves
            vc.onAppsSelected = ^(NSArray<NSString *> *names, NSArray<NSString *> *bundleIds) {
                __strong typeof(weakSelf) self = weakSelf;
                if (!self) return;
                NSString *triggerKey = [[RCConfigManager sharedManager] saveAppTriggerWithPrefix:@"app_launch_" names:names bundleIds:bundleIds replacing:nil];

                // Push actionsVC, then let the app picker pop (leaving [TriggersVC, ActionsVC])
                [self finishPickerWithTriggerKey:triggerKey];
            };
            push(vc);
        } },
        @{ @"title": @"App Exit", @"icon": @"square.grid.2x2", @"section": @"Apps", @"handler": ^{
            RCAppPickerViewController *vc = [[RCAppPickerViewController alloc] init];
            vc.allowsMultipleApps = YES;
            vc.suppressAutoPop = YES; // We handle navigation ourselves
            vc.onAppsSelected = ^(NSArray<NSString *> *names, NSArray<NSString *> *bundleIds) {
                __strong typeof(weakSelf) self = weakSelf;
                if (!self) return;
                NSString *triggerKey = [[RCConfigManager sharedManager] saveAppTriggerWithPrefix:@"app_exit_" names:names bundleIds:bundleIds replacing:nil];

                // Push actionsVC, then let the app picker pop (leaving [TriggersVC, ActionsVC])
                [self finishPickerWithTriggerKey:triggerKey];
            };
            push(vc);
        } },
        @{ @"title": @"Long Press App Icon", @"icon": @"hand.tap", @"section": @"Apps", @"handler": ^{
            RCAppPickerViewController *vc = [[RCAppPickerViewController alloc] init];
            vc.allowsMultipleApps = YES;
            vc.suppressAutoPop = YES; // We handle navigation ourselves
            vc.onAppsSelected = ^(NSArray<NSString *> *names, NSArray<NSString *> *bundleIds) {
                __strong typeof(weakSelf) self = weakSelf;
                if (!self) return;
                NSString *triggerKey = [[RCConfigManager sharedManager] saveAppTriggerWithPrefix:@"app_hold_" names:names bundleIds:bundleIds replacing:nil];

                // Push actionsVC, then let the app picker pop (leaving [TriggersVC, ActionsVC])
                [self finishPickerWithTriggerKey:triggerKey];
            };
            push(vc);
        } },
        @{ @"title": @"App Menu Item", @"icon": @"contextualmenu.and.cursorarrow", @"section": @"Apps", @"handler": ^{ push([[RCAppMenuItemViewController alloc] init]); } },
        @{ @"title": @"Notification", @"icon": @"bell.badge", @"section": @"Apps", @"handler": ^{ push([[RCNotificationTriggerViewController alloc] init]); } },
        @{ @"title": @"Notification Tap", @"icon": @"hand.tap", @"image": RCTriggerIconImage(@"notiftap_", 22), @"section": @"Apps", @"handler": ^{ push([[RCNotificationTapTriggerViewController alloc] init]); } },
        @{ @"title": @"Scheduled Trigger", @"icon": @"calendar.badge.clock", @"section": @"Time", @"handler": ^{ push([[RCScheduledTriggerViewController alloc] init]); } },
        @{ @"title": @"Chained Trigger", @"icon": @"link", @"section": @"Combinations", @"handler": ^{ push([[RCChainTriggerViewController alloc] initWithTriggerKey:nil]); } },
        @{ @"title": @"Battery Level", @"icon": [UIImage systemImageNamed:@"battery.50"] ? @"battery.50" : @"battery.25", @"section": @"Device State", @"handler": ^{ push([[RCBatteryTriggerViewController alloc] init]); } },
        @{ @"title": @"Focus", @"icon": @"moon.fill", @"section": @"Device State", @"handler": ^{ push([[RCFocusTriggerViewController alloc] init]); } },
    ] mutableCopy];
    // Watch triggers only make sense where the Apple Watch app is installed
    if ([RCConfigManager watchFeaturesAvailable]) {
        [items addObject:@{ @"title": @"Watch Battery Level", @"icon": ([UIImage systemImageNamed:@"battery.50"] ? @"battery.50" : @"battery.25"), @"section": @"Apple Watch", @"handler": ^{
            push([[RCBatteryTriggerViewController alloc] initWithTriggerKey:nil isWatch:YES]);
        } }];
        [items addObject:@{ @"title": @"Watch Face", @"icon": ([UIImage systemImageNamed:@"applewatch.watchface"] ? @"applewatch.watchface" : @"applewatch"), @"section": @"Apple Watch", @"handler": ^{
            RCDevicePickerViewController *vc = [[RCDevicePickerViewController alloc] initWithKind:RCDevicePickerKindWatchFace title:@"Watch Face Trigger"];
            vc.includeAnyOption = YES;
            vc.onDeviceSelected = ^(NSDictionary *device) {
                __strong typeof(weakSelf) self = weakSelf;
                if (!self) return;
                NSString *target = device[@"target"] ?: @"";
                NSString *name = device[@"name"] ?: @"Watch Face";
                NSString *triggerKey = @"trigger_watch_face";
                NSString *triggerName = @"Watch Face: Any";
                if (![target isEqualToString:@"__ANY__"]) {
                    NSRange hash = [target rangeOfString:@" # "];
                    NSString *uuid = (hash.location != NSNotFound) ? [target substringToIndex:hash.location] : target;
                    triggerKey = [NSString stringWithFormat:@"trigger_watch_face_%@", uuid];
                    triggerName = [NSString stringWithFormat:@"Watch Face: %@", name];
                }
                RCConfigManager *cm = [RCConfigManager sharedManager];
                if (![cm triggerDataForKey:triggerKey]) {
                    [cm updateTrigger:triggerKey withData:@{ @"name": triggerName, @"enabled": @YES, @"actions": @[] }];
                }
                [self finishPickerWithTriggerKey:triggerKey];
            };
            push(vc);
        } }];
    }
    if ([RCConfigManager supportsControlCenterButtons]) {
        [items addObject:@{ @"title": @"Control Center Button", @"icon": @"switch.2", @"section": @"Device State", @"handler": ^{ push([[RCControlCenterTriggerViewController alloc] init]); } }];
    }
    [items addObject:@{ @"title": @"Widget Trigger", @"icon": @"square.grid.2x2.fill", @"section": @"Device State", @"handler": ^{ push([[RCWidgetButtonTriggerViewController alloc] init]); } }];

    // A trigger over the config itself: its settings screen adds it (and is where the debounce
    // lives), then opens the action list
    NSString *sequenceKey = @"trigger_sequence_edited";
    NSMutableDictionary *sequenceItem = [@{ @"title": @"Action Sequence Edited",
                                             @"icon": @"square.and.pencil",
                                             @"section": @"Configuration",
                                             @"handler": ^{
        NSString *existing = [[RCConfigManager sharedManager] triggerDataForKey:sequenceKey] ? sequenceKey : nil;
        push([[RCSequenceEditedTriggerViewController alloc] initWithTriggerKey:existing]);
    } } mutableCopy];
    if ([[RCConfigManager sharedManager] triggerDataForKey:sequenceKey]) sequenceItem[@"detail"] = @"Added";
    [items addObject:sequenceItem];

    // MQTT is only worth offering once it is set up in Integrations. A topic added while it
    // was on stays in the trigger list after it is turned off; it just cannot be added again.
    if ([RCConfigManager sharedManager].mqttEnabled) {
        [items addObject:@{ @"title": @"MQTT Topic", @"icon": @"antenna.radiowaves.left.and.right", @"section": @"Integrations", @"handler": ^{ push([[RCMQTTTriggerViewController alloc] init]); } }];
    }

    // Every built-in trigger is added from here. It can only be added once: when it is
    // already in the list, its menu entry opens it instead.
    void (^addBuiltIn)(NSString *, NSString *) = ^(NSString *key, NSString *section) {
        RCConfigManager *config = [RCConfigManager sharedManager];
        NSString *title = [config defaultNameForTrigger:key];
        NSMutableDictionary *item = [@{ @"title": title,
                                        @"key": key, // What's New finds it by this
                                        @"icon": [RCTriggersViewController iconNameForTrigger:key],
                                        @"section": section,
                                        @"handler": ^{
            // A new trigger starts enabled, so it is ready as soon as an action is added.
            // Opening one that already exists leaves its state alone.
            if (![config triggerDataForKey:key]) {
                [config updateTrigger:key withData:@{ @"name": title, @"enabled": @YES, @"actions": @[], @"added": @YES }];
            }
            replaceMenuWith([[RCActionsViewController alloc] initWithTriggerKey:key]);
        } } mutableCopy];
        if ([config triggerDataForKey:key]) item[@"detail"] = @"Added";
        // Compact: the icon it has in the Triggers list
        UIImage *compactImage = RCTriggerIconImage(key, 26) ?: RCTriggerSymbolImage([RCTriggersViewController iconNameForTrigger:key], 26);
        if (compactImage) item[@"compactImage"] = compactImage;
        [items addObject:item];
    };

    // A gesture with several versions, by name only: tapping it asks which one, so a row never reads
    // "Added" for a version that was not chosen. It is changed later on the trigger's page.
    void (^addVariants)(NSString *, NSString *, NSString *, NSString *, NSString *, NSString *, NSString *) =
        ^(NSString *key, NSString *drawing, NSString *title, NSString *section, NSString *subtitle, NSString *keywords, NSString *question) {
        NSMutableDictionary *item = [@{ @"title": title,
                                        @"key": key, // What's New finds it by this
                                        @"icon": [RCTriggersViewController iconNameForTrigger:key],
                                        @"section": section,
                                        // What it can be added as: under the name in the list, and for searching
                                        @"subtitle": subtitle,
                                        @"keywords": keywords,
                                        @"handler": ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) return;
            [self chooseVariantOfTrigger:key title:title question:question replaceMenuWith:replaceMenuWith];
        } } mutableCopy];
        // Compact: a drawing as in the Triggers list
        UIImage *compactImage = RCTriggerIconImage(drawing, 26) ?: RCTriggerSymbolImage([RCTriggersViewController iconNameForTrigger:key], 26);
        if (compactImage) item[@"compactImage"] = compactImage;
        [items addObject:item];
    };

    for (NSString *section in @[@"Volume Buttons", @"Power Button"]) {
        for (NSString *key in RCTriggerKeysForSection(section)) addBuiltIn(key, section);
    }
    // A bar's gesture, asking where on the bar
    void (^addBarGesture)(RCBarKind, NSString *) = ^(RCBarKind kind, NSString *section) {
        NSArray<NSString *> *keys = RCBarKeysForKind(kind);
        NSMutableArray *names = [NSMutableArray array]; // every version's own name finds it
        for (NSString *key in keys) [names addObject:RCTriggerBuiltInTitle(key)];
        // A drawing without a part of the bar in it: Anywhere's, or one of its own
        NSString *drawing = kind == RCBarKindStatusTap ? @"statusbar_gesture_tap"
                          : kind == RCBarKindStatusHold ? @"statusbar_gesture_hold"
                          : RCBarKey(kind, RCBarPositionAnywhere) ?: RCBarKey(kind, RCBarPositionCenter);
        addVariants(keys.firstObject, drawing, RCBarLabel(kind), section,
                    [NSString stringWithFormat:@"%lu Positions", (unsigned long)keys.count],
                    [names componentsJoinedByString:@" "],
                    [NSString stringWithFormat:@"Where on the %@?", RCBarName(kind).lowercaseString]);
    };
    for (RCBarKind kind = 0; kind <= RCBarKindTopSwipeDown; kind++) addBarGesture(kind, @"Status Bar");
    for (NSString *key in RCTriggerKeysForSection(@"Edge Gestures")) addBuiltIn(key, @"Edge Gestures");
    for (NSString *key in [RCConfigManager bottomBarTriggerKeys]) {
        RCBarKind kind;
        if (!RCBarParseKey(key, &kind, NULL)) addBuiltIn(key, @"Bottom Bar Gestures");
        else if ([key isEqualToString:RCBarKeysForKind(kind).firstObject]) addBarGesture(kind, @"Bottom Bar Gestures");
    }
    for (RCMultiFingerKind kind = 0; kind < RCMultiFingerKindCount; kind++) {
        NSString *key = RCMultiFingerKey(kind, RCMultiFingerCountMin);
        addVariants(key, key, RCMultiFingerLabel(kind), @"Multi-Finger Gestures",
                    [NSString stringWithFormat:@"%d–%d Fingers", RCMultiFingerCountMin, RCMultiFingerCountMax],
                    @"2-finger 3-finger 4-finger 5-finger two-finger three-finger four-finger five-finger", @"How many fingers?");
    }
    if ([RCConfigManager hasHomeButton]) {
        for (NSString *key in RCTriggerKeysForSection(@"Home Button")) {
            addBuiltIn(key, @"Home Button");
        }
    }
    for (NSString *key in RCTriggerKeysForSection(@"Ringer Switch")) {
        addBuiltIn(key, @"Ringer Switch");
    }
    addBuiltIn(@"shake", @"Motion Gestures");

    for (NSString *key in @[@"trigger_device_lock", @"trigger_device_unlock", @"trigger_device_lock_screen_shown", @"trigger_power_connect", @"trigger_power_disconnect", @"trigger_device_airplane_on", @"trigger_device_airplane_off", @"trigger_device_camera_on", @"trigger_device_camera_off", @"trigger_device_rotated_landscape", @"trigger_device_rotated_portrait", @"trigger_carplay_connect", @"trigger_carplay_disconnect", @"trigger_device_findmy_sound"]) {
        addBuiltIn(key, @"Device State");
    }
    for (NSString *key in @[@"trigger_device_orientation_portrait_up", @"trigger_device_orientation_landscape_left", @"trigger_device_orientation_landscape_right", @"trigger_device_orientation_portrait_upside_down"]) {
        addBuiltIn(key, @"Physical Orientation");
    }
    for (NSString *key in @[@"trigger_media_play", @"trigger_media_pause", @"trigger_media_track_change"]) {
        addBuiltIn(key, @"Media");
    }
    for (NSString *key in @[@"trigger_device_call_incoming", @"trigger_device_call_start", @"trigger_device_call_end"]) {
        addBuiltIn(key, @"Calls");
    }
    // Watch connection and ping triggers only make sense where the Apple Watch app is installed
    if ([RCConfigManager watchFeaturesAvailable]) {
        for (NSString *key in @[@"trigger_watch_ping", @"trigger_watch_ping_hold", @"trigger_watch_connect", @"trigger_watch_disconnect", @"trigger_watch_charging_start", @"trigger_watch_charging_stop"]) {
            addBuiltIn(key, @"Apple Watch");
        }
    }

    // Add-ons: a row for each one that has triggers, opening its list (last, so they come after
    // the built-in sections)
    for (NSDictionary *group in [RCAddOnCatalog addOnTriggerGroups]) {
        NSString *prefix = [NSString stringWithFormat:@"addon_%@_", group[@"id"]];
        NSUInteger added = 0;
        for (NSString *key in [[RCConfigManager sharedManager] allConfiguredTriggerKeys]) if ([key hasPrefix:prefix]) added++;
        NSMutableDictionary *item = [@{ @"title": group[@"title"], @"icon": group[@"icon"], @"image": group[@"image"], @"section": @"Add-ons", @"handler": ^{
            push([[RCAddOnTriggersViewController alloc] initWithAddOn:group[@"id"] title:group[@"title"]]);
        } } mutableCopy];
        if (added) {
            item[@"detail"] = [NSString stringWithFormat:@"%lu added", (unsigned long)added];
            item[@"addedCount"] = @(added); // Compact: a count on the tile
        }
        [items addObject:item];
    }
    // Compact: each kind with the icon its triggers have in the Triggers list (a key of that kind
    // picks it), and an add-on with its own picture
    NSDictionary<NSString *, NSString *> *sampleKeys = @{ @"NFC Tag": @"nfc_", @"Wi-Fi Network": @"wifi_", @"Location": @"loc_arrive_", @"Bluetooth Device": @"bt_",
                                                          @"Audio Output": @"output_", @"App Launch": @"app_launch_", @"App Exit": @"app_exit_",
                                                          @"Long Press App Icon": @"app_hold_", @"App Menu Item": @"app_menu_",
                                                          @"Notification": @"notif_", @"Scheduled Trigger": @"sched_",
                                                          @"Battery Level": @"trigger_device_battery_below_", @"Focus": @"trigger_device_focus_on",
                                                          @"Watch Battery Level": @"trigger_watch_battery_below_", @"Watch Face": @"trigger_watch_face",
                                                          @"MQTT Topic": @"mqtt_" };
    for (NSUInteger i = 0; i < items.count; i++) {
        NSDictionary *item = items[i];
        if (item[@"compactImage"]) continue;
        UIImage *compactImage = nil;
        if ([item[@"section"] isEqualToString:@"Add-ons"]) {
            compactImage = [item[@"image"] isKindOfClass:[UIImage class]] ? item[@"image"] : RCTriggerSymbolImage(item[@"icon"], 26);
        } else if (sampleKeys[item[@"title"]]) {
            // A drawing for the kind itself (its bare key) when there is one, else its triggers' symbol
            compactImage = RCTriggerIconImage(sampleKeys[item[@"title"]], 26) ?: RCTriggerSymbolImage([RCTriggersViewController iconNameForTrigger:sampleKeys[item[@"title"]]], 26);
        }
        if (!compactImage) continue;
        NSMutableDictionary *withImage = [item mutableCopy];
        withImage[@"compactImage"] = compactImage;
        items[i] = withImage;
    }
    // Each created kind's prefix, for Test Kit > Coverage
    for (NSUInteger i = 0; i < items.count; i++) {
        NSString *kind = sampleKeys[items[i][@"title"]];
        if (!kind || items[i][@"key"]) continue;
        NSMutableDictionary *withKind = [items[i] mutableCopy];
        withKind[@"kind"] = kind;
        items[i] = withKind;
    }
    return items;
}

// Which version of a gesture to add. One that already has its trigger opens that one instead of
// adding another, so "Added" only ever appears against a version that was chosen.
- (void)chooseVariantOfTrigger:(NSString *)anyKey title:(NSString *)gesture question:(NSString *)question replaceMenuWith:(void (^)(UIViewController *))replaceMenuWith {
    RCConfigManager *config = [RCConfigManager sharedManager];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:gesture
                                                                 message:question
                                                          preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSString *key in RCTriggerVariantKeys(anyKey)) {
        BOOL added = [config triggerDataForKey:key] != nil;
        NSString *title = [RCTriggerVariantTitle(key) stringByAppendingString:added ? @" — Added" : @""];
        [sheet addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            // A new trigger starts enabled, so it is ready as soon as an action is added
            if (![config triggerDataForKey:key]) {
                [config updateTrigger:key withData:@{ @"name": [config defaultNameForTrigger:key], @"enabled": @YES, @"actions": @[], @"added": @YES }];
            }
            replaceMenuWith([[RCActionsViewController alloc] initWithTriggerKey:key]);
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    // A sheet on iPad presents from a popover, which needs somewhere to point from
    UIViewController *presenter = self.navigationController ?: self;
    sheet.popoverPresentationController.sourceView = presenter.view;
    sheet.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(presenter.view.bounds), CGRectGetMidY(presenter.view.bounds), 1, 1);
    [presenter presentViewController:sheet animated:YES completion:nil];
}

+ (NSArray<NSDictionary *> *)newTriggerCatalog {
    RCTriggersViewController *list = [[RCTriggersViewController alloc] initWithStyle:UITableViewStyleInsetGrouped];
    void (^none)(UIViewController *) = ^(UIViewController *vc) {};
    NSMutableArray *catalog = [NSMutableArray array];
    for (NSDictionary *item in [list newTriggerItemsPushing:none replacing:none]) {
        NSMutableDictionary *entry = [NSMutableDictionary dictionary];
        for (NSString *field in @[@"title", @"section", @"key", @"kind", @"icon"]) if (item[field]) entry[field] = item[field];
        // Every part of a bar is a trigger of its own to test
        if (RCBarParseKey(item[@"key"], NULL, NULL)) {
            for (NSString *key in RCTriggerVariantKeys(item[@"key"])) {
                entry[@"key"] = key;
                entry[@"title"] = RCTriggerBuiltInTitle(key);
                [catalog addObject:[entry copy]];
            }
            continue;
        }
        [catalog addObject:entry];
    }
    return catalog;
}

- (void)addNewItem {
    __weak typeof(self) weakSelf = self;
    void (^push)(UIViewController *) = ^(UIViewController *vc) {
        [weakSelf.navigationController pushViewController:vc animated:YES];
    };

    // Opens a trigger's action list in place of the New Trigger menu, in a single transition (letting
    // the menu be removed after the push left the bar buttons half-faded)
    void (^replaceMenuWith)(UIViewController *) = ^(UIViewController *vc) {
        // An actions screen for a trigger just made: the pane shows it when Split View takes it
        // (the container pops back to the list), else it opens in place of the menu
        if ([vc isKindOfClass:[RCActionsViewController class]] &&
            weakSelf.splitTriggerHandler &&
            weakSelf.splitTriggerHandler(((RCActionsViewController *)vc).triggerKey)) return;
        UINavigationController *nav = weakSelf.navigationController;
        NSMutableArray *vcs = [nav.viewControllers mutableCopy];
        if ([vcs.lastObject isKindOfClass:[RCNewTriggerViewController class]]) [vcs removeLastObject];
        [vcs addObject:vc];
        [nav setViewControllers:vcs animated:YES];
    };

    NSMutableArray *items = [self newTriggerItemsPushing:push replacing:replaceMenuWith];
    [self.navigationController pushViewController:[[RCNewTriggerViewController alloc] initWithItems:items] animated:YES];
}

- (void)startNFCScan {
    RCNFCTriggerViewController *vc = [[RCNFCTriggerViewController alloc] init];
    [self.navigationController pushViewController:vc animated:YES];
}

- (void)openGitHub {
    [[UIApplication sharedApplication] openURL:[NSURL URLWithString:@"https://github.com/saihgupr/RemoteCompanion"] options:@{} completionHandler:nil];
}

- (void)applySectionCardStyleToCell:(UITableViewCell *)cell atIndexPath:(NSIndexPath *)indexPath {
    RCConfigManager *config = [RCConfigManager sharedManager];
    UIColor *fillColor = [config tweakColorForKey:@"blockBackground" defaultVal:0.12];
    UIColor *selectedFillColor = [config tweakColorForKey:@"selectionHighlight" defaultVal:0.15];
    UIColor *borderColor = [config tweakColorForKey:@"borders" defaultVal:0.14];
    
    NSInteger rowCount = [self.tableView numberOfRowsInSection:indexPath.section];
    if (rowCount < 1) {
        return;
    }
    
    BOOL isSingle = (rowCount == 1);
    BOOL isFirst = (indexPath.row == 0);
    BOOL isLast = (indexPath.row == rowCount - 1);
    
    CGFloat lineWidth = 1.0;
    CGFloat cornerRadius = 12.0;

    RCSectionCardPosition position = RCSectionCardPositionMiddle;
    if (isSingle) {
        position = RCSectionCardPositionSingle;
    } else if (isFirst) {
        position = RCSectionCardPositionFirst;
    } else if (isLast) {
        position = RCSectionCardPositionLast;
    }

    // The cards are reused with their cell, so a row configured again only
    // updates the colours. Each view rebuilds its shape from its own bounds,
    // which is what keeps the card the right width after a rotation.
    RCSectionCardView *normalCard = [cell.backgroundView isKindOfClass:[RCSectionCardView class]]
        ? (RCSectionCardView *)cell.backgroundView
        : [[RCSectionCardView alloc] initWithFrame:cell.bounds];
    [normalCard configureWithFillColor:fillColor
                           borderColor:borderColor
                           borderWidth:lineWidth
                          cornerRadius:cornerRadius
                              position:position];

    RCSectionCardView *selectedCard = [cell.selectedBackgroundView isKindOfClass:[RCSectionCardView class]]
        ? (RCSectionCardView *)cell.selectedBackgroundView
        : [[RCSectionCardView alloc] initWithFrame:cell.bounds];
    [selectedCard configureWithFillColor:selectedFillColor
                             borderColor:borderColor
                             borderWidth:lineWidth
                            cornerRadius:cornerRadius
                                position:position];

    cell.backgroundColor = [UIColor clearColor];
    cell.contentView.backgroundColor = [UIColor clearColor];
    // Split View: the trigger shown in the pane stays drawn as the selected row (the list's own
    // selection is cleared as before, so a second tap still reaches didSelectRowAtIndexPath:)
    BOOL highlighted = [self isHighlightedIndexPath:indexPath];
    if (highlighted) {
        RCSectionCardView *highlightCard = [[RCSectionCardView alloc] initWithFrame:cell.bounds];
        [highlightCard configureWithFillColor:selectedFillColor
                                  borderColor:borderColor
                                  borderWidth:lineWidth
                                 cornerRadius:cornerRadius
                                     position:position];
        cell.backgroundView = highlightCard;
        cell.accessibilityTraits |= UIAccessibilityTraitSelected;
    } else {
        cell.backgroundView = normalCard;
        cell.accessibilityTraits &= ~UIAccessibilityTraitSelected;
    }
    cell.selectedBackgroundView = selectedCard;
}

- (void)handleLongPress:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state != UIGestureRecognizerStateBegan) return;
    
    CGPoint point = [gesture locationInView:self.tableView];
    NSIndexPath *indexPath = [self.tableView indexPathForRowAtPoint:point];
    
    if (!indexPath) return;
    
    NSString *triggerKey = [self triggerKeyAtIndexPath:indexPath];
    [self runTriggerNow:triggerKey view:[self.tableView cellForRowAtIndexPath:indexPath]];
}

// Off: it stays in the list with its actions, and does nothing until it's turned on again
- (void)toggleTrigger:(NSString *)triggerKey {
    RCConfigManager *config = [RCConfigManager sharedManager];
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    [config setTriggerEnabled:[config isTriggerTurnedOff:triggerKey] forTrigger:triggerKey];
    [self reloadTableData];
}

// Long press: runs the trigger now (as if it had fired), showing it on its row or tile
- (void)runTriggerNow:(NSString *)triggerKey view:(UIView *)view {
    
    RCConfigManager *config = [RCConfigManager sharedManager];
    NSArray *actions = [config actionsForTrigger:triggerKey];
    
    if (actions.count == 0) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"No Actions"
            message:@"No actions configured for this trigger. Tap to add actions first."
            preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    
    if ([config isTriggerTurnedOff:triggerKey]) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Trigger Is Off" message:nil preferredStyle:UIAlertControllerStyleAlert];
        __weak typeof(self) weakSelf = self;
        [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
        [alert addAction:[UIAlertAction actionWithTitle:@"Turn On" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            [weakSelf toggleTrigger:triggerKey];
        }]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }

    UIImpactFeedbackGenerator *haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
    [haptic impactOccurred];
    
    if ([view isKindOfClass:[UITableViewCell class]]) {
        UITableViewCell *cell = (UITableViewCell *)view;
        [cell setHighlighted:YES animated:YES];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [cell setHighlighted:NO animated:YES];
        });
    } else {
        [UIView animateWithDuration:0.15 animations:^{ view.alpha = 0.5; } completion:^(BOOL done) {
            [UIView animateWithDuration:0.25 animations:^{ view.alpha = 1; }];
        }];
    }
    
    NSString *notificationName = [NSString stringWithFormat:@"%s%@", kSimulateNotificationPrefix, triggerKey];
    
    // Slight delay to ensure haptic plays before the app is potentially obscured (e.g., by Control Center or another App)
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        notify_post([notificationName UTF8String]);
    });
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    [self handleScrollViewDidScroll:scrollView];
}

// A finger on the list takes over from a section glide still running
- (void)scrollViewWillBeginDragging:(UIScrollView *)scrollView {
    [self handleScrollViewWillBeginDragging:scrollView];
}

- (void)scrollViewWillEndDragging:(UIScrollView *)scrollView withVelocity:(CGPoint)velocity targetContentOffset:(inout CGPoint *)targetContentOffset {
    [self handleScrollViewWillEndDragging:scrollView withVelocity:velocity targetContentOffset:targetContentOffset];
}

- (void)scrollViewDidEndDragging:(UIScrollView *)scrollView willDecelerate:(BOOL)decelerate {
    [self handleScrollViewDidEndDragging:scrollView willDecelerate:decelerate];
}

- (void)scrollViewDidEndDecelerating:(UIScrollView *)scrollView {
    [self handleScrollViewDidEndDecelerating:scrollView];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (self.categoryBar.superview == [self activeScrollView]) {
        [self.categoryBar layoutInScrollView:[self activeScrollView]];
    }
    [self applyInitialScrollOffsetIfNeeded];
    [self keepSearchTuckedOnReturn];
    [self layoutSearchBar];
    [self layoutPullIndicator];
    [self layoutSectionIndexBar];
    [self layoutNoMatchesView];

    // Keep the invitation below the navigation bar when its height changes
    if (!self.emptyView.hidden) [self.emptyView setNeedsLayout];

    // The card backgrounds are drawn for the cell's width when it's displayed: redraw the
    // visible ones when the width changes (rotation), or they keep the old width
    CGFloat width = CGRectGetWidth(self.tableView.bounds);
    if (width != self.cardStyleWidth) {
        self.cardStyleWidth = width;
        for (NSIndexPath *indexPath in self.tableView.indexPathsForVisibleRows) {
            UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:indexPath];
            if (cell) [self applySectionCardStyleToCell:cell atIndexPath:indexPath];
        }
    }
}

#pragma mark - Display model

// The sections the table shows: all of them, or just the selected category
- (NSInteger)realSectionForDisplaySection:(NSInteger)section {
    if ([self isSearchFiltering] || !self.selectedCategoryTitle) return section;
    NSUInteger idx = [self.sectionTitles indexOfObject:self.selectedCategoryTitle];
    return idx == NSNotFound ? section : (NSInteger)idx;
}

- (NSInteger)displaySectionCount {
    if ([self isSearchFiltering]) return self.sections.count;
    if (self.selectedCategoryTitle) {
        return [self.sectionTitles indexOfObject:self.selectedCategoryTitle] != NSNotFound ? 1 : 0;
    }
    return self.sections.count;
}

- (NSString *)triggerKeyAtIndexPath:(NSIndexPath *)indexPath {
    return self.sections[[self realSectionForDisplaySection:indexPath.section]][indexPath.row];
}

#pragma mark - Table View Data Source

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return [self displaySectionCount];
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    NSString *title = _sectionTitles[[self realSectionForDisplaySection:section]];
    CGFloat height = [self tableView:tableView heightForHeaderInSection:section];
    UIView *headerView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, tableView.bounds.size.width, height)];
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(20, height - 25, tableView.bounds.size.width - 40, 20)];
    label.text = [title uppercaseString];
    label.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];

    // Yellow text for Favorites section
    if ([title isEqualToString:@"Favorites"]) {
        label.textColor = [UIColor colorWithRed:242/255.0 green:195/255.0 blue:80/255.0 alpha:1.0];
    } else {
        label.textColor = [UIColor secondaryLabelColor];
    }

    // The section's icon before its title, in the title's colour
    UIImage *icon = [self iconForSectionTitle:title];
    if (icon) {
        UIImageView *iconView = [[UIImageView alloc] initWithImage:icon];
        iconView.preferredSymbolConfiguration = [UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightSemibold];
        iconView.contentMode = UIViewContentModeScaleAspectFit;
        iconView.tintColor = label.textColor;
        iconView.frame = CGRectMake(20, CGRectGetMinY(label.frame) + 1, 18, 18);
        [headerView addSubview:iconView];
        CGRect frame = label.frame;
        frame.origin.x += 24;
        frame.size.width -= 24;
        label.frame = frame;
    }

    [headerView addSubview:label];
    return headerView;
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    // The first section sits just below the category bar. The others keep their old
    // spacing, including the 15pt sectionHeaderTopPadding they had on iOS 15+.
    if (section == 0) return 29.0f;
    CGFloat topPadding = 0;
    if (@available(iOS 15.0, *)) topPadding = 15;
    return 40.0f + topPadding;
}

// The physical orientation triggers follow the way the phone is held; the rotated ones, the
// screen. Said once, under their section.
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    NSInteger real = [self realSectionForDisplaySection:section];
    if (real < (NSInteger)self.sectionTitles.count && [self.sectionTitles[real] isEqualToString:@"Physical Orientation"]) {
        return @"Follows how the phone is held, even with rotation lock on.";
    }
    return nil;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.sections[[self realSectionForDisplaySection:section]].count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSString *triggerKey = [self triggerKeyAtIndexPath:indexPath];
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"TriggerCell"];
    if (!cell) {
        cell = [[RCTriggerCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"TriggerCell"];
    }

    BOOL wrapLongNames = [[NSUserDefaults standardUserDefaults] boolForKey:@"RCWrapLongNamesEnabled"];
    cell.textLabel.numberOfLines = wrapLongNames ? 0 : 1;
    cell.detailTextLabel.numberOfLines = wrapLongNames ? 0 : 1;
    
    RCConfigManager *config = [RCConfigManager sharedManager];
    
    cell.textLabel.text = [config displayNameForTrigger:triggerKey];
    cell.textLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightMedium];
    cell.textLabel.textColor = [UIColor labelColor];
    
    // Add Icon with tint based on section or type?
    // Using dark gray tint for a "premium" but subtle look
    UIImage *custom = [RCAddOnCatalog isAddOnTriggerKey:triggerKey] ? [RCAddOnCatalog imageForTriggerKey:triggerKey] : nil;   // an add-on's image icon
    // The trigger's own picture: its app's icon, the phone drawing, or its symbol with a letter
    cell.imageView.image = custom ?: [RCTriggersViewController chainRowIconForTrigger:triggerKey size:22] ?: [self appIconForTrigger:triggerKey side:29] ?: RCTriggerIconImageWithLetter(triggerKey, [[RCConfigManager sharedManager] letterTagForTrigger:triggerKey], 22) ?: [self symbolIconForTrigger:triggerKey size:22];
    cell.imageView.tintColor = custom ? nil : [UIColor systemGrayColor];

    cell.accessoryView = nil;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    
    // Action names joined by >
    NSArray *actions = [config actionsForTrigger:triggerKey];
    if (actions.count > 0) {
        if (actions.count == 1) {
            cell.detailTextLabel.text = [self nameForCommand:actions.firstObject truncate:NO];
        } else {
            NSMutableArray *shortNames = [NSMutableArray array];
            for (NSString *action in actions) {
                [shortNames addObject:[self nameForCommand:action truncate:YES]];
            }
            cell.detailTextLabel.text = [shortNames componentsJoinedByString:@" > "];
        }
        cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
        // Use Monospace font for commands for better readability of code/IDs
        cell.detailTextLabel.font = [UIFont monospacedSystemFontOfSize:13 weight:UIFontWeightRegular];
    } else {
        cell.detailTextLabel.text = @"Tap to add actions";
        cell.detailTextLabel.textColor = [UIColor tertiaryLabelColor];
        cell.detailTextLabel.font = [UIFont systemFontOfSize:13]; // Regular font for placeholder
    }
    
    // A menu item's name is the label its menu shows, so its apps say where it is
    if ([triggerKey hasPrefix:@"app_menu_"]) {
        NSArray *apps = [config triggerDataForKey:triggerKey][@"apps"];
        if ([apps isKindOfClass:[NSArray class]] && apps.count) {
            cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ · %@", RCAppNamesForBundleIds(apps), cell.detailTextLabel.text ?: @""];
        }
    }

    // A name of the user's own: its default name leads the line under it, except an NFC
    // tag's hex id, which says nothing in the list
    if ([config customNameForTrigger:triggerKey] && ![triggerKey hasPrefix:@"nfc_"]) {
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ · %@", [config defaultNameForTrigger:triggerKey], cell.detailTextLabel.text ?: @""];
    }

    // A trigger whose integration is switched off stays listed and editable, dimmed, so it is
    // clear why it does nothing until the integration comes back
    NSString *offIntegration = [config offIntegrationNameForTrigger:triggerKey];
    if (offIntegration) {
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ off · %@", offIntegration, cell.detailTextLabel.text ?: @""];
        cell.detailTextLabel.textColor = [UIColor tertiaryLabelColor];
    }
    BOOL off = [config isTriggerTurnedOff:triggerKey];
    if (off) {
        cell.detailTextLabel.text = [@"Off · " stringByAppendingString:cell.detailTextLabel.text ?: @""];
        cell.detailTextLabel.textColor = [UIColor tertiaryLabelColor];
    }
    cell.contentView.alpha = (offIntegration || off) ? 0.5 : 1.0;

    [self applySectionCardStyleToCell:cell atIndexPath:indexPath];

    return cell;
}

- (void)tableView:(UITableView *)tableView willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)indexPath {
    [self applySectionCardStyleToCell:cell atIndexPath:indexPath];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [self showTriggerKey:[self triggerKeyAtIndexPath:indexPath]];
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView leadingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSString *triggerKey = [self triggerKeyAtIndexPath:indexPath];

    RCConfigManager *config = [RCConfigManager sharedManager];
    BOOL isFavorite = [config isTriggerFavorite:triggerKey];

    UIContextualAction *favoriteAction = [UIContextualAction
        contextualActionWithStyle:UIContextualActionStyleNormal
        title:isFavorite ? @"Unfavorite" : @"Favorite"
        handler:^(UIContextualAction * _Nonnull action, __kindof UIView * _Nonnull sourceView, void (^ _Nonnull completionHandler)(BOOL)) {
            UIImpactFeedbackGenerator *haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
            [haptic impactOccurred];
            [config setTriggerFavorite:!isFavorite forTrigger:triggerKey];
            [self reloadTableData];
            completionHandler(YES);
        }];

    favoriteAction.backgroundColor = isFavorite ? [UIColor systemGrayColor] : [UIColor colorWithRed:242/255.0 green:195/255.0 blue:80/255.0 alpha:1.0];
    favoriteAction.image = [UIImage systemImageNamed:isFavorite ? @"star.slash.fill" : @"star.fill"];

    __weak typeof(self) weakSelf = self;
    UIContextualAction *shareAction = [UIContextualAction
        contextualActionWithStyle:UIContextualActionStyleNormal
        title:@"Share"
        handler:^(UIContextualAction * _Nonnull action, __kindof UIView * _Nonnull sourceView, void (^ _Nonnull completionHandler)(BOOL)) {
            UIView *anchorView = [tableView cellForRowAtIndexPath:indexPath] ?: sourceView;
            completionHandler(YES);
            [weakSelf shareTrigger:triggerKey sourceView:anchorView];
        }];

    shareAction.backgroundColor = [UIColor systemBlueColor];
    shareAction.image = [UIImage systemImageNamed:@"square.and.arrow.up"];

    UISwipeActionsConfiguration *configuration = [UISwipeActionsConfiguration configurationWithActions:@[favoriteAction, shareAction]];
    configuration.performsFirstActionWithFullSwipe = NO;
    return configuration;
}

#pragma mark - Share Trigger Over SSH

- (NSString *)displayNameForSSHHost:(NSDictionary *)host {
    NSString *name = [host[@"name"] isKindOfClass:[NSString class]]
        ? [host[@"name"] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]
        : @"";
    if (name.length > 0) return name;
    NSString *address = [host[@"host"] isKindOfClass:[NSString class]]
        ? [host[@"host"] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]
        : @"";
    return address.length > 0 ? address : @"SSH Device";
}

- (void)hideShareToastAnimated:(BOOL)animated {
    self.shareToastGeneration += 1;
    RCToastPillView *pill = self.shareToastPill;
    if (!pill) return;
    self.shareToastPill = nil;
    if (!animated) {
        [pill removeFromSuperview];
        return;
    }
    [UIView animateWithDuration:0.2 animations:^{
        pill.alpha = 0.0;
        pill.transform = CGAffineTransformMakeTranslation(0, -10.0);
    } completion:^(__unused BOOL finished) {
        [pill removeFromSuperview];
    }];
}

- (void)showShareToastWithTitle:(NSString *)title iconName:(NSString *)iconName autoHideDelay:(NSTimeInterval)delay {
    UIView *container = self.navigationController.view ?: self.view;
    if (!container) return;

    self.shareToastGeneration += 1;
    NSUInteger generation = self.shareToastGeneration;

    CGFloat maxWidth = [RCToastPillView maxPillWidthForScreenWidth:CGRectGetWidth(container.bounds)];
    CGSize pillSize = [RCToastPillView sizeForTitle:title message:nil iconName:iconName wrapsMessage:NO maxWidth:maxWidth];
    CGFloat topY = container.safeAreaInsets.top + 8.0;
    CGRect targetFrame = CGRectMake((CGRectGetWidth(container.bounds) - pillSize.width) / 2.0,
                                    topY,
                                    pillSize.width,
                                    pillSize.height);

    if (self.shareToastPill && self.shareToastPill.superview == container) {
        self.shareToastPill.pillTitle = title;
        self.shareToastPill.pillMessage = nil;
        self.shareToastPill.pillIconName = iconName;
        [UIView animateWithDuration:0.2 animations:^{
            self.shareToastPill.frame = targetFrame;
            self.shareToastPill.alpha = 1.0;
            self.shareToastPill.transform = CGAffineTransformIdentity;
        }];
    } else {
        [self.shareToastPill removeFromSuperview];
        RCToastPillView *pill = [[RCToastPillView alloc] initWithTitle:title message:nil iconName:iconName];
        pill.frame = targetFrame;
        pill.alpha = 0.0;
        pill.transform = CGAffineTransformMakeTranslation(0, -12.0);
        pill.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleBottomMargin;
        [container addSubview:pill];
        self.shareToastPill = pill;
        [UIView animateWithDuration:0.24 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
            pill.alpha = 1.0;
            pill.transform = CGAffineTransformIdentity;
        } completion:nil];
    }

    if (delay > 0) {
        __weak typeof(self) weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (!self || self.shareToastGeneration != generation) return;
            [self hideShareToastAnimated:YES];
        });
    }
}

- (void)showShareAlertWithTitle:(NSString *)title message:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)shareTrigger:(NSString *)triggerKey sourceView:(UIView *)sourceView {
    if (!triggerKey.length) return;
    RCConfigManager *config = [RCConfigManager sharedManager];
    NSArray<NSDictionary *> *hosts = config.sshHosts;

    __weak typeof(self) weakSelf = self;
    if (hosts.count == 0) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"No SSH Devices"
                                                                       message:nil
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"Add Device" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) return;
            if (![RCSSHSettingsViewController ensureSSHInstalledInViewController:self requireSSHPass:NO]) {
                return;
            }
            RCSSHHostEditorViewController *editor = [[RCSSHHostEditorViewController alloc] initWithHost:nil];
            editor.onSave = ^(NSDictionary *savedHost) {
                __strong typeof(weakSelf) innerSelf = weakSelf;
                if (!innerSelf || !savedHost) return;
                [innerSelf shareTrigger:triggerKey toSSHHost:savedHost];
            };
            UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:editor];
            [self presentViewController:nav animated:YES completion:nil];
        }]];
        [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }

    NSString *lastHostId = [[NSUserDefaults standardUserDefaults] stringForKey:@"RCLastSharedSSHHostId"];
    NSMutableArray<NSDictionary *> *sortedHosts = [hosts mutableCopy];
    if (lastHostId.length > 0 && sortedHosts.count > 1) {
        NSUInteger matchIdx = [sortedHosts indexOfObjectPassingTest:^BOOL(NSDictionary *obj, __unused NSUInteger idx, __unused BOOL *stop) {
            return [obj isKindOfClass:[NSDictionary class]] && [obj[@"id"] isEqualToString:lastHostId];
        }];
        if (matchIdx != NSNotFound && matchIdx > 0) {
            NSDictionary *lastHost = sortedHosts[matchIdx];
            [sortedHosts removeObjectAtIndex:matchIdx];
            [sortedHosts insertObject:lastHost atIndex:0];
        }
    }

    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:nil
                                                                   message:nil
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSDictionary *host in sortedHosts) {
        if (![host isKindOfClass:[NSDictionary class]]) continue;
        NSString *title = [self displayNameForSSHHost:host];
        [sheet addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            [weakSelf shareTrigger:triggerKey toSSHHost:host];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];

    UIPopoverPresentationController *popover = sheet.popoverPresentationController;
    if (popover) {
        UIView *anchor = (sourceView && sourceView.window) ? sourceView : self.view;
        popover.sourceView = anchor;
        popover.sourceRect = (anchor == sourceView && sourceView)
            ? sourceView.bounds
            : CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1);
    }
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)shareTrigger:(NSString *)triggerKey toSSHHost:(NSDictionary *)host {
    NSString *hostId = [host[@"id"] isKindOfClass:[NSString class]] ? host[@"id"] : @"";
    NSString *hostName = [self displayNameForSSHHost:host];
    if (hostId.length == 0) {
        [self showShareAlertWithTitle:@"Share Failed" message:@"Selected SSH device is missing an ID."];
        return;
    }

    BOOL needsPass = ![host[@"authType"] isEqualToString:@"key"] && [host[@"password"] length] > 0;
    if (![RCSSHSettingsViewController ensureSSHInstalledInViewController:self requireSSHPass:needsPass]) {
        return;
    }

    [self showShareToastWithTitle:[NSString stringWithFormat:@"Sending to %@…", hostName]
                         iconName:@"square.and.arrow.up"
                    autoHideDelay:0];

    __weak typeof(self) weakSelf = self;
    NSString *command = [NSString stringWithFormat:@"ssh-share-trigger %@ %@", hostId, triggerKey];
    [[RCServerClient sharedClient] executeCommand:command timeout:25.0 completion:^(NSString *output, NSError *error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        if (error) {
            [self hideShareToastAnimated:NO];
            [self showShareAlertWithTitle:@"Share Failed" message:(error.localizedDescription ?: [NSString stringWithFormat:@"Couldn’t send to %@.", hostName])];
            return;
        }
        NSString *text = [output stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if ([text.lowercaseString hasPrefix:@"error"]) {
            NSString *detail = text;
            if ([detail.lowercaseString hasPrefix:@"error:"]) {
                detail = [[detail substringFromIndex:6] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            } else if (detail.length > 5) {
                detail = [[detail substringFromIndex:5] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            }
            [self hideShareToastAnimated:NO];
            [self showShareAlertWithTitle:@"Share Failed" message:(detail.length > 0 ? detail : [NSString stringWithFormat:@"Couldn’t send to %@.", hostName])];
        } else if ([text hasPrefix:@"Shared "]) {
            [[NSUserDefaults standardUserDefaults] setObject:hostId forKey:@"RCLastSharedSSHHostId"];
            if ([text containsString:@". Reload "]) {
                [self hideShareToastAnimated:NO];
                [self showShareAlertWithTitle:@"Shared" message:[NSString stringWithFormat:@"Sent to %@. Reload app or respring to apply.", hostName]];
            } else {
                [self showShareToastWithTitle:[NSString stringWithFormat:@"Sent to %@", hostName]
                                     iconName:@"checkmark.circle.fill"
                                autoHideDelay:2.0];
            }
        } else {
            [self hideShareToastAnimated:NO];
            [self showShareAlertWithTitle:@"Share Failed" message:(text.length > 0 ? text : @"No response from SSH.")];
        }
    }];
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return YES;
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSString *triggerKey = [self triggerKeyAtIndexPath:indexPath];

    NSMutableArray<UIContextualAction *> *swipes = [NSMutableArray array];
    RCConfigManager *config = [RCConfigManager sharedManager];
    if ([config actionsForTrigger:triggerKey].count > 0) { // nothing to turn off without any
        BOOL off = [config isTriggerTurnedOff:triggerKey];
        __weak typeof(self) weakSelf = self;
        UIContextualAction *powerAction = [UIContextualAction
            contextualActionWithStyle:UIContextualActionStyleNormal
            title:off ? @"Turn On" : @"Turn Off"
            handler:^(UIContextualAction * _Nonnull action, __kindof UIView * _Nonnull sourceView, void (^ _Nonnull completionHandler)(BOOL)) {
                [weakSelf toggleTrigger:triggerKey];
                completionHandler(YES);
            }];
        powerAction.backgroundColor = off ? [UIColor systemGreenColor] : [UIColor systemGrayColor];
        powerAction.image = [UIImage systemImageNamed:@"power"];
        [swipes addObject:powerAction];
    }

    // Only allow delete for NFC, WiFi, BT, App, Notif, Sched, MQTT, Device State, Multi-Finger triggers
    if (![self canDeleteTrigger:triggerKey]) {
        return [UISwipeActionsConfiguration configurationWithActions:swipes];
    }

    UIContextualAction *deleteAction = [UIContextualAction
        contextualActionWithStyle:UIContextualActionStyleDestructive
        title:@"Delete"
        handler:^(UIContextualAction * _Nonnull action, __kindof UIView * _Nonnull sourceView, void (^ _Nonnull completionHandler)(BOOL)) {
            [[RCConfigManager sharedManager] removeTrigger:triggerKey];
            [self reloadTableData];
            completionHandler(YES);
        }];

    deleteAction.image = [UIImage systemImageNamed:@"trash.fill"];
    [swipes insertObject:deleteAction atIndex:0]; // at the edge, and the one a full swipe does
    return [UISwipeActionsConfiguration configurationWithActions:swipes];
}

- (UITableViewCellEditingStyle)tableView:(UITableView *)tableView editingStyleForRowAtIndexPath:(NSIndexPath *)indexPath {
    return UITableViewCellEditingStyleNone;
}

- (BOOL)tableView:(UITableView *)tableView shouldIndentWhileEditingRowAtIndexPath:(NSIndexPath *)indexPath {
    return NO;
}

- (BOOL)tableView:(UITableView *)tableView canMoveRowAtIndexPath:(NSIndexPath *)indexPath {
    if ([self isSearchFiltering]) return NO;
    if (_sectionTitles.count > 0 && [_sectionTitles[[self realSectionForDisplaySection:indexPath.section]] isEqualToString:@"Favorites"]) {
        return YES;
    }
    return NO;
}

- (NSIndexPath *)tableView:(UITableView *)tableView targetIndexPathForMoveFromRowAtIndexPath:(NSIndexPath *)sourceIndexPath toProposedIndexPath:(NSIndexPath *)proposedDestinationIndexPath {
    if (sourceIndexPath.section != proposedDestinationIndexPath.section) {
        NSInteger row = (proposedDestinationIndexPath.section < sourceIndexPath.section) ? 0 : [self.sections[[self realSectionForDisplaySection:sourceIndexPath.section]] count] - 1;
        return [NSIndexPath indexPathForRow:row inSection:sourceIndexPath.section];
    }
    return proposedDestinationIndexPath;
}

- (void)tableView:(UITableView *)tableView moveRowAtIndexPath:(NSIndexPath *)sourceIndexPath toIndexPath:(NSIndexPath *)destinationIndexPath {
    NSMutableArray *favorites = [[RCConfigManager sharedManager] orderedFavorites].mutableCopy;
    NSString *movedItem = favorites[sourceIndexPath.row];
    [favorites removeObjectAtIndex:sourceIndexPath.row];
    [favorites insertObject:movedItem atIndex:destinationIndexPath.row];
    [[RCConfigManager sharedManager] setOrderedFavorites:favorites];

    NSInteger realSection = [self realSectionForDisplaySection:sourceIndexPath.section];
    NSMutableArray *sectionData = [_sections[realSection] mutableCopy];
    [sectionData removeObjectAtIndex:sourceIndexPath.row];
    [sectionData insertObject:movedItem atIndex:destinationIndexPath.row];

    NSMutableArray *mutableSections = [_sections mutableCopy];
    mutableSections[realSection] = sectionData;
    _sections = mutableSections;
}

#pragma mark - Deleting, app icons

// Every trigger in the list was added on purpose, so every one can be deleted. Removing
// it puts the built-in triggers back in the New Trigger menu.
- (BOOL)canDeleteTrigger:(NSString *)triggerKey {
    return YES;
}

// A created trigger's letter, telling NFC tags, networks and devices of one kind apart: the first
// of the user's name for it, else of its network, device or topic. None for an unnamed NFC tag or
// schedule (their default names don't say anything a letter could).
+ (NSString *)letterForTrigger:(NSString *)triggerKey {
    // A letter tag of the user's own (the trigger's More menu), on any trigger
    NSString *tag = [[RCConfigManager sharedManager] letterTagForTrigger:triggerKey];
    if (tag) return tag;
    BOOL created = NO;
    for (NSString *prefix in @[@"nfc_", @"wifi_", @"bt_", @"output_", @"notif_", @"notify_", @"sched_", @"mqtt_", @"notiftap_", @"notifbtn_", @"loc_arrive_", @"loc_leave_"]) {
        if ([triggerKey hasPrefix:prefix]) { created = YES; break; }
    }
    if (!created) return nil;
    RCConfigManager *config = [RCConfigManager sharedManager];
    NSString *source = [config customNameForTrigger:triggerKey];
    if (!source && [triggerKey hasPrefix:@"loc_"]) {
        // The place's name
        NSString *place = [config triggerDataForKey:triggerKey][@"place"][@"name"];
        source = [place isKindOfClass:[NSString class]] && place.length ? place : nil;
    }
    if (!source) {
        NSString *name = [config defaultNameForTrigger:triggerKey];
        if ([triggerKey hasPrefix:@"wifi_"] || [triggerKey hasPrefix:@"bt_"] || [triggerKey hasPrefix:@"output_"]) {
            // "Connected to Home WiFi", "Disconnected from AirPods Pro": what comes after
            for (NSString *joint in @[@" to ", @" from "]) {
                NSRange range = [name rangeOfString:joint];
                if (range.location != NSNotFound) { source = [name substringFromIndex:NSMaxRange(range)]; break; }
            }
        } else if ([triggerKey hasPrefix:@"notifbtn_"]) {
            // "Aerial › Verify": the button
            NSRange arrow = [name rangeOfString:@" › "];
            source = arrow.location != NSNotFound ? [name substringFromIndex:NSMaxRange(arrow)] : name;
        } else if ([triggerKey hasPrefix:@"mqtt_"] || [triggerKey hasPrefix:@"notif_"] || [triggerKey hasPrefix:@"notify_"] || [triggerKey hasPrefix:@"notiftap_"]) {
            // "MQTT: home/door (OPEN)": the topic; "Tap: Aerial": the notification's title; a name
            // given when it was made: that name
            NSRange colon = [name rangeOfString:@": "];
            source = colon.location != NSNotFound ? [name substringFromIndex:NSMaxRange(colon)] : name;
        }
    }
    for (NSUInteger i = 0; i < source.length; i++) {
        unichar c = [source characterAtIndex:i];
        if ([[NSCharacterSet alphanumericCharacterSet] characterIsMember:c]) return [[source substringWithRange:NSMakeRange(i, 1)] uppercaseString];
    }
    return nil;
}

// A trigger's icon anywhere it's listed (Running, Stop Trigger): an add-on's picture, an app's
// icon, the phone drawing, or its symbol with a created trigger's letter
// A chained trigger's steps (nil for a chain of fewer than two) and its letter
+ (NSArray<NSString *> *)chainStepsForTrigger:(NSString *)triggerKey {
    if (![triggerKey hasPrefix:@"chain_"]) return nil;
    NSDictionary *chain = [[RCConfigManager sharedManager] triggerDataForKey:triggerKey][@"chain"];
    NSArray *steps = [chain isKindOfClass:[NSDictionary class]] && [chain[@"steps"] isKindOfClass:[NSArray class]] ? chain[@"steps"] : nil;
    return steps.count >= 2 ? steps : nil;
}

+ (NSCache *)chainIconCache {
    static NSCache *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [[NSCache alloc] init]; });
    return cache;
}

// "+3", drawn in black (the icons are templates) centered in a box
static void RCDrawChainMore(NSUInteger count, CGRect box) {
    NSString *more = [NSString stringWithFormat:@"+%lu", (unsigned long)count];
    NSDictionary *attributes = @{ NSFontAttributeName: [UIFont systemFontOfSize:box.size.height * 0.42 weight:UIFontWeightHeavy],
                                  NSForegroundColorAttributeName: [UIColor blackColor] };
    CGSize textSize = [more sizeWithAttributes:attributes];
    [more drawAtPoint:CGPointMake(CGRectGetMidX(box) - textSize.width / 2, CGRectGetMidY(box) - textSize.height / 2) withAttributes:attributes];
}

// A chained trigger's icon where one icon fits: its steps one at a time, each at full size, sliding
// left to the next and round again; with Reduce Motion, all of them at once in a small grid. Its
// letter sits in the corner.
+ (UIImage *)chainIconForTrigger:(NSString *)triggerKey size:(CGFloat)size {
    NSArray<NSString *> *steps = [RCTriggersViewController chainStepsForTrigger:triggerKey];
    if (!steps) return nil;
    BOOL still = UIAccessibilityIsReduceMotionEnabled();
    NSString *letter = [RCTriggersViewController letterForTrigger:triggerKey];
    NSString *cacheKey = [NSString stringWithFormat:@"%@|%@|%d@%.1f", [steps componentsJoinedByString:@","], letter ?: @"", still, size];
    UIImage *cached = [[RCTriggersViewController chainIconCache] objectForKey:cacheKey];
    if (cached) return cached;
    UIImage *icon = still ? [RCTriggersViewController chainGridIconForSteps:steps size:size letter:letter]
                          : [RCTriggersViewController chainSlidingIconForSteps:steps size:size letter:letter];
    if (icon) [[RCTriggersViewController chainIconCache] setObject:icon forKey:cacheKey];
    return icon;
}

+ (UIImage *)chainSlidingIconForSteps:(NSArray<NSString *> *)steps size:(CGFloat)size letter:(NSString *)letter {
    NSMutableArray<UIImage *> *icons = [NSMutableArray array];
    for (NSString *step in steps) {
        UIImage *icon = [RCTriggersViewController iconImageForTrigger:step size:size];
        if (!icon) return nil;
        [icons addObject:icon];
    }
    CGFloat side = ceil(size * 1.45);
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
    format.scale = MIN(format.scale, 2.0); // many frames: 2x is sharp enough at these sizes
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(side, side) format:format];
    UIImage *(^frame)(NSUInteger, CGFloat) = ^UIImage *(NSUInteger index, CGFloat progress) {
        UIImage *drawn = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
            CGFloat shift = side * progress;
            [icons[index] drawInRect:CGRectMake(-shift, 0, side, side)];
            if (progress > 0) [icons[(index + 1) % icons.count] drawInRect:CGRectMake(side - shift, 0, side, side)];
        }];
        return RCTriggerImageAddingLetter([drawn imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate], letter);
    };
    // Each step held a second, then a quarter of a second sliding to the next (frames 0.05 s apart)
    const NSUInteger holdFrames = 20, slideFrames = 5;
    NSMutableArray<UIImage *> *frames = [NSMutableArray array];
    for (NSUInteger i = 0; i < icons.count; i++) {
        UIImage *held = frame(i, 0);
        for (NSUInteger f = 0; f < holdFrames; f++) [frames addObject:held];
        for (NSUInteger f = 1; f <= slideFrames; f++) {
            CGFloat t = (CGFloat)f / (slideFrames + 1);
            [frames addObject:frame(i, t * t * (3 - 2 * t))]; // eased
        }
    }
    UIImage *animated = [UIImage animatedImageWithImages:frames duration:frames.count * 0.05];
    return [animated imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

// Two side by side, three in a triangle, four in a square; from five on, three and "+N"
+ (UIImage *)chainGridIconForSteps:(NSArray<NSString *> *)steps size:(CGFloat)size letter:(NSString *)letter {
    NSUInteger shown = steps.count > 4 ? 3 : steps.count;
    NSMutableArray<UIImage *> *icons = [NSMutableArray array];
    for (NSUInteger i = 0; i < shown; i++) {
        UIImage *icon = [RCTriggersViewController iconImageForTrigger:steps[i] size:size * 0.5];
        if (!icon) return nil;
        [icons addObject:icon];
    }
    CGFloat side = ceil(size * 1.45);
    CGFloat gap = side * 0.04;
    CGFloat tile = (side - gap) / 2; // the tiles meet with a little room between, never over each other
    CGFloat near = 0, far = side - tile, middle = (side - tile) / 2;
    NSArray<NSValue *> *spots;
    if (shown == 2) {
        spots = @[@(CGPointMake(near, middle)), @(CGPointMake(far, middle))];
    } else if (shown == 3 && steps.count == 3) {
        spots = @[@(CGPointMake(middle, near)), @(CGPointMake(near, far)), @(CGPointMake(far, far))];
    } else {
        spots = @[@(CGPointMake(near, near)), @(CGPointMake(far, near)), @(CGPointMake(near, far)), @(CGPointMake(far, far))];
    }
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(side, side)];
    UIImage *icon = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        for (NSUInteger i = 0; i < icons.count; i++) {
            CGPoint at = spots[i].CGPointValue;
            [icons[i] drawInRect:CGRectMake(at.x, at.y, tile, tile)];
        }
        if (steps.count > 4) {
            CGPoint at = spots[3].CGPointValue;
            RCDrawChainMore(steps.count - 3, CGRectMake(at.x, at.y, tile, tile));
        }
    }];
    return RCTriggerImageAddingLetter([icon imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate], letter);
}

// A chained trigger's icon in a list row: its steps left to right, each at full size, up to three;
// a longer chain scrolls along them three at a time, a step at a time, a space between its last
// step and its first (with Reduce Motion: the first three and "+N"). Its letter is on the right.
+ (UIImage *)chainRowIconForTrigger:(NSString *)triggerKey size:(CGFloat)size {
    NSArray<NSString *> *steps = [RCTriggersViewController chainStepsForTrigger:triggerKey];
    if (!steps) return nil;
    BOOL still = UIAccessibilityIsReduceMotionEnabled();
    NSString *letter = [RCTriggersViewController letterForTrigger:triggerKey];
    NSString *cacheKey = [NSString stringWithFormat:@"row|%@|%@|%d@%.1f", [steps componentsJoinedByString:@","], letter ?: @"", still, size];
    UIImage *cached = [[RCTriggersViewController chainIconCache] objectForKey:cacheKey];
    if (cached) return cached;
    NSMutableArray<UIImage *> *icons = [NSMutableArray array];
    for (NSString *step in steps) {
        UIImage *icon = [RCTriggersViewController iconImageForTrigger:step size:size];
        if (!icon) return nil;
        [icons addObject:icon];
    }
    const NSUInteger window = 3;
    BOOL scrolls = icons.count > window && !still;
    NSUInteger shown = MIN(icons.count, window);
    CGFloat side = ceil(size * 1.45);
    CGFloat spacing = side * 0.08;
    CGFloat pitch = side + spacing;
    CGFloat moreWidth = (!scrolls && icons.count > shown) ? side * 0.8 : 0;
    CGFloat width = shown * side + (shown - 1) * spacing + (moreWidth > 0 ? spacing + moreWidth : 0);
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
    if (scrolls) format.scale = MIN(format.scale, 2.0); // many frames: 2x is sharp enough at these sizes
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(width, side) format:format];
    CGRect lastSquare = CGRectMake((shown - 1) * pitch, 0, side, side);
    UIImage *icon;
    if (!scrolls) {
        icon = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
            for (NSUInteger i = 0; i < shown; i++) [icons[i] drawInRect:CGRectMake(i * pitch, 0, side, side)];
            if (moreWidth > 0) RCDrawChainMore(icons.count - shown, CGRectMake(shown * pitch, 0, moreWidth, side));
            RCTriggerDrawLetterBadge(context.CGContext, lastSquare, letter);
        }];
        icon = [icon imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    } else {
        // The loop: the steps, then an empty place, then round again
        NSMutableArray *loop = [icons mutableCopy];
        [loop addObject:[NSNull null]];
        NSUInteger count = loop.count;
        UIImage *(^frame)(NSUInteger, CGFloat) = ^UIImage *(NSUInteger start, CGFloat progress) {
            UIImage *drawn = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
                for (NSUInteger slot = 0; slot <= window; slot++) {
                    id step = loop[(start + slot) % count];
                    if ([step isKindOfClass:[UIImage class]]) [step drawInRect:CGRectMake((slot - progress) * pitch, 0, side, side)];
                }
                RCTriggerDrawLetterBadge(context.CGContext, lastSquare, letter);
            }];
            return [drawn imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        };
        // Each place held a second, then a quarter of a second moving along a step (frames 0.05 s apart)
        const NSUInteger holdFrames = 20, slideFrames = 5;
        NSMutableArray<UIImage *> *frames = [NSMutableArray array];
        for (NSUInteger start = 0; start < count; start++) {
            UIImage *held = frame(start, 0);
            for (NSUInteger f = 0; f < holdFrames; f++) [frames addObject:held];
            for (NSUInteger f = 1; f <= slideFrames; f++) {
                CGFloat t = (CGFloat)f / (slideFrames + 1);
                [frames addObject:frame(start, t * t * (3 - 2 * t))];
            }
        }
        icon = [[UIImage animatedImageWithImages:frames duration:frames.count * 0.05] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    }
    [[RCTriggersViewController chainIconCache] setObject:icon forKey:cacheKey];
    return icon;
}

+ (UIImage *)listIconForTrigger:(NSString *)triggerKey size:(CGFloat)size {
    UIImage *addOnImage = [RCAddOnCatalog isAddOnTriggerKey:triggerKey] ? [RCAddOnCatalog imageForTriggerKey:triggerKey] : nil;
    return addOnImage ?: [RCTriggersViewController iconImageForTrigger:triggerKey size:size];
}

+ (UIImage *)iconImageForTrigger:(NSString *)triggerKey size:(CGFloat)size {
    UIImage *custom = [RCTriggersViewController chainIconForTrigger:triggerKey size:size];
    if (custom) return custom;
    for (NSString *prefix in @[@"app_launch_", @"app_exit_", @"app_hold_"]) {
        if ([triggerKey hasPrefix:prefix]) {
            UIImage *app = RCAppTriggerIconImage([triggerKey substringFromIndex:prefix.length], size + 7, [prefix isEqualToString:@"app_exit_"]);
            if (app) return app;
        }
    }
    return RCTriggerIconImageWithLetter(triggerKey, [[RCConfigManager sharedManager] letterTagForTrigger:triggerKey], size) ?: RCTriggerLetterImage([RCTriggersViewController drawnIconNameForTrigger:triggerKey], [RCTriggersViewController letterForTrigger:triggerKey], size);
}

// A trigger's plain symbol, with its letter when it's a created one
- (UIImage *)symbolIconForTrigger:(NSString *)triggerKey size:(CGFloat)size {
    return RCTriggerLetterImage([RCTriggersViewController drawnIconNameForTrigger:triggerKey], [RCTriggersViewController letterForTrigger:triggerKey], size);
}

// The symbol drawn for a trigger: its symbol, or the Bluetooth logo (no symbol has it)
+ (NSString *)drawnIconNameForTrigger:(NSString *)triggerKey {
    if ([triggerKey hasPrefix:@"bt_"]) return RCBluetoothIconName;
    return [RCTriggersViewController iconNameForTrigger:triggerKey];
}

// A trigger's own picture (an add-on's), or nil
- (UIImage *)customIconForTrigger:(NSString *)triggerKey {
    return nil;
}

// An App Launch, App Exit or App Long Press trigger's app icon (its first app's) with its launch,
// exit or hold badge, or nil
- (UIImage *)appIconForTrigger:(NSString *)triggerKey side:(CGFloat)side {
    for (NSString *prefix in @[@"app_launch_", @"app_exit_", @"app_hold_"]) {
        if ([triggerKey hasPrefix:prefix]) return RCAppTriggerIconImage([triggerKey substringFromIndex:prefix.length], side, [prefix isEqualToString:@"app_exit_"]);
    }
    return nil;
}

#pragma mark - Compact grid

// Compact Sections: Hide (and no category picked) shows every trigger in one grid, without titles
- (BOOL)gridIsOneSection {
    return RCLayoutSectionsHidden(RCLayoutTriggers) && !self.selectedCategoryTitle && ![self isSearchFiltering];
}

- (NSInteger)gridSectionCount {
    if ([self gridIsOneSection]) return self.sections.count ? 1 : 0;
    return [self displaySectionCount];
}

- (NSString *)gridTitleForSection:(NSInteger)section {
    if ([self gridIsOneSection]) return @"";
    return self.sectionTitles[[self realSectionForDisplaySection:section]];
}

- (NSArray<NSString *> *)gridKeysInSection:(NSInteger)section {
    if ([self gridIsOneSection]) {
        // One grid: each trigger once, even though a favorite sits in two sections
        NSMutableArray *all = [NSMutableArray array];
        NSMutableSet *seen = [NSMutableSet set];
        for (NSArray *keys in self.sections) {
            for (NSString *key in keys) {
                if ([seen containsObject:key]) continue;
                [seen addObject:key];
                [all addObject:key];
            }
        }
        return all;
    }
    NSInteger real = [self realSectionForDisplaySection:section];
    return real < (NSInteger)self.sections.count ? self.sections[real] : @[];
}

- (BOOL)gridSectionIsFavorites:(NSInteger)section {
    return [[self gridTitleForSection:section] isEqualToString:@"Favorites"];
}

- (NSString *)gridNameForTrigger:(NSString *)key {
    return [[RCConfigManager sharedManager] displayNameForTrigger:key];
}

- (NSString *)gridDetailForTrigger:(NSString *)key {
    RCConfigManager *config = [RCConfigManager sharedManager];
    // Not an NFC tag's hex id, which says nothing in the list
    if ([key hasPrefix:@"nfc_"]) return nil;
    return [config customNameForTrigger:key] ? [config defaultNameForTrigger:key] : nil;
}

- (NSString *)gridIconForTrigger:(NSString *)key {
    return [RCTriggersViewController iconNameForTrigger:key];
}

// A Chained Trigger's steps across its tile (not with an icon of the user's own)
- (NSArray<UIImage *> *)gridStepImagesForTrigger:(NSString *)key {
    NSArray<NSString *> *steps = [RCTriggersViewController chainStepsForTrigger:key];
    if (!steps || [self customIconForTrigger:key]) return nil;
    CGFloat size = RCLayoutNamesHidden(RCLayoutTriggers) ? 52 : 26;
    NSMutableArray *images = [NSMutableArray array];
    for (NSString *step in steps) {
        UIImage *image = [RCTriggersViewController iconImageForTrigger:step size:size];
        if (image) [images addObject:image];
    }
    return images;
}

// Its letter tag alone, in the corner of an icon-sized square, to sit over the scrolling steps
- (UIImage *)gridStepsLetterForTrigger:(NSString *)key {
    NSString *letter = [RCTriggersViewController letterForTrigger:key];
    if (!letter.length) return nil;
    CGFloat side = ceil((RCLayoutNamesHidden(RCLayoutTriggers) ? 52 : 26) * 1.45);
    UIImage *blank = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(side, side)] imageWithActions:^(UIGraphicsImageRendererContext *context) {}];
    return RCTriggerImageAddingLetter(blank, letter);
}

- (UIImage *)gridImageForTrigger:(NSString *)key {
    UIImage *custom = [self customIconForTrigger:key];
    if (custom) return custom;
    // A chain's tile shows its steps scrolling (gridStepImagesForTrigger:): this only holds the icon's place
    NSArray<NSString *> *chainSteps = [RCTriggersViewController chainStepsForTrigger:key];
    if (chainSteps) return [RCTriggersViewController iconImageForTrigger:chainSteps.firstObject size:RCLayoutNamesHidden(RCLayoutTriggers) ? 52 : 26];
    UIImage *addOnImage = [RCAddOnCatalog isAddOnTriggerKey:key] ? [RCAddOnCatalog imageForTriggerKey:key] : nil;
    // Compact Titles: Hide shows the icons alone and larger, so they're drawn larger too
    BOOL large = RCLayoutNamesHidden(RCLayoutTriggers);
    return addOnImage ?: [RCTriggersViewController chainIconForTrigger:key size:large ? 52 : 26] ?: [self appIconForTrigger:key side:large ? 60 : 30] ?: RCTriggerIconImageWithLetter(key, [[RCConfigManager sharedManager] letterTagForTrigger:key], large ? 52 : 26) ?: [self symbolIconForTrigger:key size:large ? 52 : 26];
}

- (NSInteger)gridActionCountForTrigger:(NSString *)key {
    return (NSInteger)[[RCConfigManager sharedManager] actionsForTrigger:key].count;
}

- (NSString *)gridOffIntegrationForTrigger:(NSString *)key {
    return [[RCConfigManager sharedManager] offIntegrationNameForTrigger:key];
}

- (BOOL)gridTriggerIsFavorite:(NSString *)key {
    return [[RCConfigManager sharedManager] isTriggerFavorite:key];
}

- (BOOL)gridTriggerIsOff:(NSString *)key {
    return [[RCConfigManager sharedManager] isTriggerTurnedOff:key];
}

- (void)gridToggleTrigger:(NSString *)key {
    [self toggleTrigger:key];
}

- (void)gridShareTrigger:(NSString *)key fromView:(UIView *)view {
    [self shareTrigger:key sourceView:view];
}

- (BOOL)gridCanDeleteTrigger:(NSString *)key {
    return [self canDeleteTrigger:key];
}

- (void)gridOpenTrigger:(NSString *)key {
    [self showTriggerKey:key];
}

- (void)gridRunTrigger:(NSString *)key fromView:(UIView *)view {
    [self runTriggerNow:key view:view];
}

- (void)gridToggleFavorite:(NSString *)key {
    RCConfigManager *config = [RCConfigManager sharedManager];
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    [config setTriggerFavorite:![config isTriggerFavorite:key] forTrigger:key];
    [self reloadTableData];
}

// Asks first: deleting a trigger takes its actions with it
- (void)gridDeleteTrigger:(NSString *)key fromView:(UIView *)view {
    NSString *name = [[RCConfigManager sharedManager] displayNameForTrigger:key];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"Delete “%@”?", name]
                                                                   message:@"Its actions are deleted too."
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"Delete Trigger" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *a) {
        [[RCConfigManager sharedManager] removeTrigger:key];
        [weakSelf reloadTableData];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    alert.popoverPresentationController.sourceView = view ?: self.view;
    alert.popoverPresentationController.sourceRect = view ? view.bounds : CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1);
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)gridMoveFavoriteFrom:(NSInteger)from to:(NSInteger)to {
    if ([self isSearchFiltering]) return;
    // The favorites as shown (Favorites is the first section when there are any)
    NSUInteger section = [self.sectionTitles indexOfObject:@"Favorites"];
    if (section == NSNotFound) return;
    NSMutableArray *favorites = [self.sections[section] mutableCopy];
    if (from < 0 || from >= (NSInteger)favorites.count || to < 0 || to >= (NSInteger)favorites.count) return;
    NSString *moved = favorites[from];
    [favorites removeObjectAtIndex:from];
    [favorites insertObject:moved atIndex:to];
    [[RCConfigManager sharedManager] setOrderedFavorites:favorites];
    [self reloadTableData];
}

- (BOOL)gridAllowsFavoriteReordering {
    return ![self isSearchFiltering];
}

- (void)gridDidScroll:(UIScrollView *)scrollView {
    [self handleScrollViewDidScroll:scrollView];
}

- (void)gridWillBeginDragging:(UIScrollView *)scrollView {
    [self handleScrollViewWillBeginDragging:scrollView];
}

- (void)gridWillEndDragging:(UIScrollView *)scrollView withVelocity:(CGPoint)velocity targetContentOffset:(inout CGPoint *)targetContentOffset {
    [self handleScrollViewWillEndDragging:scrollView withVelocity:velocity targetContentOffset:targetContentOffset];
}

- (void)gridDidEndDragging:(UIScrollView *)scrollView willDecelerate:(BOOL)decelerate {
    [self handleScrollViewDidEndDragging:scrollView willDecelerate:decelerate];
}

- (void)gridDidEndDecelerating:(UIScrollView *)scrollView {
    [self handleScrollViewDidEndDecelerating:scrollView];
}

@end
