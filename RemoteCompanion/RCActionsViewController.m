#import "RCTriggerCatalog.h"
#import "RCActionsViewController.h"
#import "RCToastEditorViewController.h"
#import "RCSettingsPageViewController.h"
#import "RCTriggerAppExclusions.h"
#import "RCConfigManager+AppExclusions.h"
#import "RCSetupShortcuts.h"
#import "RCMenuEditorViewController.h"
#import "RCScreenActions.h"
#import "RCAddOnCatalog.h"
#import "RCAppDelegate.h"
#import "RCNotificationTapTriggerViewController.h"
#import "RCNotificationEditorViewController.h"
#import "RCNotifyCommand.h"
#import "RCClearNotificationsCommand.h"
#import "RCClearNotificationsEditorViewController.h"
#import "RCToneCommand.h"
#import "RCToneEditorViewController.h"
#import "RCAppNotificationsCommand.h"
#import "RCAppNotificationsEditorViewController.h"
#import "RCHapticPattern.h"
#import "RCHapticPatternViewController.h"
#import "RCTimerCommand.h"
#import "RCFocusDuration.h"
#import "RCTimerEditorViewController.h"
#import "RCConfigManager.h"
#import "RCSectionCardView.h"
#import "RCActionPickerViewController.h"
#import "RCSSHActionEditorViewController.h"
#import "RCTerminalCommandEditorViewController.h"
#import "RCRemoteActionEditorViewController.h"
#import "RCHTTPRequestEditorViewController.h"
#import "RCHTTPAction.h"
#import "RCDevAnnotateAction.h"
#import "RCDevAnnotateEditorViewController.h"
#import "RCShortcutPickerViewController.h"
#import "RCAppPickerViewController.h"
#import "RCConditionPickerViewController.h"
#import "RCTextInputViewController.h"
#import "RCTimeRangeViewController.h"
#import "RCSetVariableViewController.h"
#import "RCVariableConditionViewController.h"
#import "RCNumberSettingViewController.h"
#import "RCInlineRowItem.h"
#import "RCInlineRowEditor.h"
#import "RCInlineRowChip.h"
#import "RCVariableEditorParts.h"
#import "RCVariableIcon.h"
#import "RCSymbolPickerViewController.h"
#import "RCServerClient.h"
#import "RCRunningViewController.h"
#import "RCRunHistoryViewController.h"
#import "RCScheduledTriggerViewController.h"
#import "RCChainTriggerViewController.h"
#import "RCNotificationTriggerViewController.h"
#import "RCWiFiTriggerViewController.h"
#import "RCLocationTriggerViewController.h"
#import "RCActionsViewController+Selection.h"
#import "RCBluetoothTriggerViewController.h"
#import "RCAudioOutputTriggerViewController.h"
#import "RCBatteryTriggerViewController.h"
#import "RCWrapSizing.h"
#import "RCToastPill.h"
#import "RCNFCTriggerViewController.h"
#import "RCDevicePickerViewController.h"
#import "RCGesturesViewController.h"
#import "RCPlayGestureViewController.h"
#import "RCFocusPickerViewController.h"
#import "RCWidgetLookViewController.h"
#import "RCWidgetShowViewController.h"
#import "RCSettingsPagePickerViewController.h"
#import "RCSettingsPages.h"
#import "RCTriggerPickerViewController.h"
#import "RCKMMacroPickerViewController.h"
#import "RCHAEntityPickerViewController.h"
#import <notify.h>
#import <objc/runtime.h>
#import "RCFocusTriggerViewController.h"
#import "RCControlCenterTriggerViewController.h"
#import "RCWidgetButtonTriggerViewController.h"
#import "RCWidgetStore.h"
#import "RCAppMenuItemViewController.h"
#import "RCSequenceEditedTriggerViewController.h"

#define kSimulateNotificationPrefix "com.pizzaman.rc.simulate."

static void rc_parse_km_cmd(NSString *cmd, NSString **outMacro, NSString **outParam) {
    if (!cmd || ![cmd isKindOfClass:[NSString class]]) {
        if (outMacro) *outMacro = @"";
        if (outParam) *outParam = @"";
        return;
    }
    NSString *raw = [cmd hasPrefix:@"km "] ? [cmd substringFromIndex:3] : cmd;
    raw = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *macro = nil;
    NSString *param = nil;
    if ([[raw lowercaseString] hasPrefix:@"trigger "]) {
        NSString *after = [[raw substringFromIndex:8] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if ([after hasPrefix:@"\""]) {
            NSRange endQ = [after rangeOfString:@"\"" options:0 range:NSMakeRange(1, after.length - 1)];
            if (endQ.location != NSNotFound) {
                macro = [after substringWithRange:NSMakeRange(1, endQ.location - 1)];
                NSString *rem = [[after substringFromIndex:endQ.location + 1] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
                if (rem.length > 0) {
                    if ([rem hasPrefix:@"\""] && [rem hasSuffix:@"\""] && rem.length >= 2) {
                        param = [rem substringWithRange:NSMakeRange(1, rem.length - 2)];
                    } else {
                        param = rem;
                    }
                }
            }
        }
        if (!macro) {
            NSArray *parts = [after componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            NSMutableArray *cp = [NSMutableArray array];
            for (NSString *p in parts) { if (p.length > 0) [cp addObject:p]; }
            if (cp.count > 0) {
                macro = cp[0];
                if (cp.count > 1) {
                    param = [[cp subarrayWithRange:NSMakeRange(1, cp.count - 1)] componentsJoinedByString:@" "];
                }
            }
        }
    } else {
        macro = raw;
    }
    if (outMacro) *outMacro = macro ?: @"";
    if (outParam) *outParam = param ?: @"";
}

// Favorite icons, shown first in the icon picker. Any other icon can be
// picked from its categories or typed by name, and is stored verbatim.
static NSArray<NSDictionary *> *RCToastIconChoices(void) {
    return @[
        @{ @"name": @"Info", @"symbol": @"info.circle" },
        @{ @"name": @"Done", @"symbol": @"checkmark.circle.fill" },
        @{ @"name": @"Warning", @"symbol": @"exclamationmark.triangle.fill" },
        @{ @"name": @"Bell", @"symbol": @"bell.fill" },
        @{ @"name": @"Star", @"symbol": @"star.fill" },
        @{ @"name": @"Heart", @"symbol": @"heart.fill" },
        @{ @"name": @"Music", @"symbol": @"music.note" }
    ];
}

static NSString *RCToastIconNameForString(NSString *symbol) {
    if (!symbol || symbol.length == 0) return @"None";
    for (NSDictionary *choice in RCToastIconChoices()) {
        if ([choice[@"symbol"] isEqualToString:symbol]) return choice[@"name"];
    }
    return symbol;
}

static UIImage *RCToastIconImage(NSString *symbol) {
    if (!symbol || symbol.length == 0) return nil;
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:16 weight:UIImageSymbolWeightMedium];
    return [UIImage systemImageNamed:symbol withConfiguration:cfg];
}

// Splits `toast "title" ["subtitle"] ["icon"]` into its parts.
static void rc_parse_toast_cmd(NSString *cmd, NSString **outTitle, NSString **outSubtitle, NSString **outIcon) {
    NSString *argsStr = @"";
    if ([cmd hasPrefix:@"toast "] && cmd.length > 6) {
        argsStr = [[cmd substringFromIndex:6] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    }
    NSMutableArray *args = [NSMutableArray array];
    NSScanner *scanner = [NSScanner scannerWithString:argsStr];
    [scanner setCharactersToBeSkipped:nil];
    while (![scanner isAtEnd]) {
        [scanner scanCharactersFromSet:[NSCharacterSet whitespaceCharacterSet] intoString:NULL];
        if ([scanner isAtEnd]) break;
        NSString *arg = nil;
        if ([scanner scanString:@"\"" intoString:NULL]) {
            [scanner scanUpToString:@"\"" intoString:&arg];
            [scanner scanString:@"\"" intoString:NULL];
            if (!arg) arg = @"";
        } else {
            [scanner scanUpToCharactersFromSet:[NSCharacterSet whitespaceCharacterSet] intoString:&arg];
        }
        if (arg) {
            arg = [arg stringByReplacingOccurrencesOfString:@"\\\"" withString:@"\""];
            [args addObject:arg];
        }
    }
    if (outTitle) *outTitle = args.count > 0 ? args[0] : @"";
    if (outSubtitle) *outSubtitle = args.count > 1 ? args[1] : @"";
    if (outIcon) *outIcon = args.count > 2 ? args[2] : @"";
}

// Builds `toast "title" ["subtitle"] ["icon"]` with the same quoting as before.
static NSString *rc_build_toast_command(NSString *title, NSString *subtitle, NSString *icon) {
    NSString *escTitle = [(title ?: @"") stringByReplacingOccurrencesOfString:@"\"" withString:@"\\\""];
    NSString *escSub = [(subtitle ?: @"") stringByReplacingOccurrencesOfString:@"\"" withString:@"\\\""];
    NSString *escIcon = [(icon ?: @"") stringByReplacingOccurrencesOfString:@"\"" withString:@"\\\""];
    if (escIcon.length > 0) {
        return [NSString stringWithFormat:@"toast \"%@\" \"%@\" \"%@\"", escTitle, escSub ?: @"", escIcon];
    } else if (escSub.length > 0) {
        return [NSString stringWithFormat:@"toast \"%@\" \"%@\"", escTitle, escSub];
    } else {
        return [NSString stringWithFormat:@"toast \"%@\"", escTitle];
    }
}

@interface UIImage (Private)
+ (UIImage *)_applicationIconImageForBundleIdentifier:(NSString *)bundleIdentifier format:(int)format scale:(CGFloat)scale;
@end

// The row's value editor, under its title: a divider, a little air above the caption, then the
// panel, which the row's own card closes at the bottom. The side and bottom insets are measured
// from the card, as the approved reference draws them.
static CGFloat const RCActionCellInlineTopGap = 12.0;
static CGFloat const RCActionCellInlineBottomGap = 14.0;
static CGFloat const RCActionCellInlineSideInset = 16.0;
static CGFloat const RCActionCellCardCornerRadius = 12.0;
// Every row stands alone as its own card, the prototype sequence look: the card is inset this much
// at the top and bottom of the cell, so a breath shows between rows
static CGFloat const RCActionCellCardGap = 3.0;
// The row's icon, as the prototype draws it: a rounded tile with the symbol inside
static CGFloat const RCActionCellIconTileSize = 40.0;
static CGFloat const RCActionCellIconTileInset = 12.0;
static CGFloat const RCActionCellIconTileGap = 12.0;
// The rows around an open editor step back a little, still readable and still tappable
static CGFloat const RCActionCellDimmedAlpha = 0.4;
// The prototype row's title: the body text style at medium weight
static inline UIFont *RCActionCellTitleFont(void) {
    return [[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody] scaledFontForFont:[UIFont systemFontOfSize:17 weight:UIFontWeightMedium]];
}
@interface RCActionCardBackgroundView : UIView
@property (nonatomic, strong) UIColor *fillColor;
@property (nonatomic, strong) UIColor *borderColor;
@property (nonatomic, assign) CGFloat borderWidth;
@property (nonatomic, assign) BOOL squareTrailingCorners;
// A leading swipe (Copy / Paste / Cut) squares the other end, so the card still meets the buttons
@property (nonatomic, assign) BOOL squareLeadingCorners;
// A nested row's card starts at its guide line: the card keeps its right edge and gives up this
// much on the left only
@property (nonatomic, assign) CGFloat leftInset;
@end

@interface UITableViewCell (RCActionSwipeSync)
- (void)rc_syncSwipeAppearance;
@end

@implementation RCActionCardBackgroundView {
    UIView *_cardView;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.userInteractionEnabled = NO;
        _cardView = [[UIView alloc] init];
        _cardView.userInteractionEnabled = NO;
        _cardView.clipsToBounds = YES;
        _cardView.layer.cornerRadius = RCActionCellCardCornerRadius;
        _cardView.layer.cornerCurve = kCACornerCurveContinuous;
        [self addSubview:_cardView];
    }
    return self;
}

- (void)applyAppearance {
    _cardView.backgroundColor = [(self.fillColor ?: [UIColor clearColor]) resolvedColorWithTraitCollection:self.traitCollection];
    _cardView.layer.borderColor = [(self.borderColor ?: [UIColor clearColor]) resolvedColorWithTraitCollection:self.traitCollection].CGColor;
    _cardView.layer.borderWidth = self.borderWidth;
    BOOL isRTL = ([UIView userInterfaceLayoutDirectionForSemanticContentAttribute:self.semanticContentAttribute] == UIUserInterfaceLayoutDirectionRightToLeft);
    CACornerMask allCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner | kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
    CACornerMask leadingCorners = isRTL
        ? (kCALayerMaxXMinYCorner | kCALayerMaxXMaxYCorner)
        : (kCALayerMinXMinYCorner | kCALayerMinXMaxYCorner);
    CACornerMask trailingCorners = isRTL
        ? (kCALayerMinXMinYCorner | kCALayerMinXMaxYCorner)
        : (kCALayerMaxXMinYCorner | kCALayerMaxXMaxYCorner);
    if (self.squareLeadingCorners) {
        _cardView.layer.maskedCorners = trailingCorners; // square where a leading swipe's buttons meet it
    } else if (self.squareTrailingCorners) {
        _cardView.layer.maskedCorners = leadingCorners;
    } else {
        _cardView.layer.maskedCorners = allCorners;
    }
}

- (void)setFillColor:(UIColor *)fillColor {
    _fillColor = fillColor;
    [self applyAppearance];
}

- (void)setBorderColor:(UIColor *)borderColor {
    _borderColor = borderColor;
    [self applyAppearance];
}

- (void)setBorderWidth:(CGFloat)borderWidth {
    _borderWidth = borderWidth;
    [self applyAppearance];
}

- (void)setFrame:(CGRect)frame {
    [super setFrame:frame];
    if ([self.superview respondsToSelector:@selector(rc_syncSwipeAppearance)]) {
        [(UITableViewCell *)self.superview rc_syncSwipeAppearance];
    }
}

- (void)setCenter:(CGPoint)center {
    [super setCenter:center];
    if ([self.superview respondsToSelector:@selector(rc_syncSwipeAppearance)]) {
        [(UITableViewCell *)self.superview rc_syncSwipeAppearance];
    }
}

- (void)setSquareTrailingCorners:(BOOL)squareTrailingCorners {
    if (_squareTrailingCorners == squareTrailingCorners) return;
    _squareTrailingCorners = squareTrailingCorners;
    [self applyAppearance];
}

- (void)setSquareLeadingCorners:(BOOL)squareLeadingCorners {
    if (_squareLeadingCorners == squareLeadingCorners) return;
    _squareLeadingCorners = squareLeadingCorners;
    [self applyAppearance];
}

- (void)setLeftInset:(CGFloat)leftInset {
    if (_leftInset == leftInset) return;
    _leftInset = leftInset;
    [self setNeedsLayout];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (@available(iOS 13.0, *)) {
        if ([self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection]) {
            [self applyAppearance];
        }
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];

    // The card keeps the cell's right edge and is inset from its top and bottom, the same breath
    // the folded rows' cards keep from their cells. A nested row's leftInset moves its left edge
    // to the guide line, so the card itself is what looks indented.
    CGFloat left = MAX(0.0, MIN(self.leftInset, self.bounds.size.width));
    CGRect card = CGRectMake(left, RCActionCellCardGap,
                              self.bounds.size.width - left,
                              self.bounds.size.height - 2.0 * RCActionCellCardGap);
    if (CGRectGetWidth(card) <= 0 || CGRectGetHeight(card) <= 0) {
        _cardView.hidden = YES;
        return;
    }
    _cardView.hidden = NO;
    _cardView.frame = card;
    [self applyAppearance];
}

@end

// A row's hairline, hidden while the row (or the row just above it) is the open card, so the card
// stands on its own instead of being underlined. The row's own inset comes back when it folds.
static void *RCActionCellSeparatorInsetKey = &RCActionCellSeparatorInsetKey;

static void rc_setCellSeparatorHidden(UITableViewCell *cell, BOOL hidden) {
    if (!cell) return;
    NSValue *original = objc_getAssociatedObject(cell, RCActionCellSeparatorInsetKey);
    if (!original) {
        original = [NSValue valueWithUIEdgeInsets:cell.separatorInset];
        objc_setAssociatedObject(cell, RCActionCellSeparatorInsetKey, original, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    UIEdgeInsets inset = original.UIEdgeInsetsValue;
    if (hidden) inset.left = 10000.0; // longer than any row: the hairline has no length left
    cell.separatorInset = inset;
}

@interface RCActionCell : UITableViewCell
@property (nonatomic, strong) UIView *inlinePanel;
@property (nonatomic, strong) UIView *inlinePanelContainer;
@property (nonatomic, assign) CGFloat inlineRowContentHeight;
// The last touch that landed in the open value editor: its own buttons and menu take their taps,
// and a tap there must not read as a tap on the row (which would fold it, and the menu with it)
@property (nonatomic, assign, readonly) BOOL rcTouchInInlinePanel;
// YES while the cell sits in a trailing swipe wrapper, so its card squares off cleanly where it
// meets the red delete button
@property (nonatomic, assign, readonly) BOOL rcSwipingTrailing;
// YES while the cell sits in a leading swipe wrapper (Copy, Paste, Cut)
@property (nonatomic, assign, readonly) BOOL rcSwipingLeading;
// How far the row's card starts from the cell's left edge (its nesting indent)
@property (nonatomic, assign) CGFloat rcCardLeftInset;
// Shows the value editor under the row (nil takes it away)
- (void)rc_showInlinePanel:(UIView *)panel rowContentHeight:(CGFloat)rowContentHeight;
// Whether a point in the cell's own coordinates lands in the open editor
- (BOOL)rc_pointIsInInlinePanel:(CGPoint)pointInCell;
// The row's value on the right, as a chip ("2 s", "40%"). Nil takes the chip away.
- (void)rc_showValueChipText:(NSString *)text;
// A chip on the open row takes the row's tint, as the card does
- (void)rc_setValueChipAccented:(BOOL)accented;
// Keeps the swipe container clipped to the card's own rounded rect so delete aligns with the card
- (void)rc_syncSwipeAppearance;
@end

@interface RCActionCell ()
@property (nonatomic, strong) RCInlineRowChip *rcValueChip;
@property (nonatomic, strong) UILabel *rcValueChipLabel;
@property (nonatomic, strong) UILabel *rcInlineTitleLabel;
@property (nonatomic, strong) UIView *rcIconTile;
@property (nonatomic, assign) CGFloat rcFoldedTitleCenterY;
@property (nonatomic, strong) NSLayoutConstraint *rcValueChipCenterY;
@property (nonatomic, strong) NSLayoutConstraint *rcValueChipWidth;
@property (nonatomic, assign) CGFloat rcValueChipWidthValue;
@property (nonatomic, strong) NSLayoutConstraint *rcValueChipMaxWidth;
@property (nonatomic, assign, readwrite) BOOL rcSwipingTrailing;
@property (nonatomic, assign, readwrite) BOOL rcSwipingLeading;
@property (nonatomic, assign) CGFloat rcSavedDimmedAlpha;
- (void)rc_buildValueChipIfNeeded;
- (void)rc_buildIconTileIfNeeded;
- (void)rc_showInlineTitleFromLabel:(UILabel *)source;
@end

@implementation RCActionCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:reuseIdentifier];
    return self;
}

- (void)prepareForReuse {
    [super prepareForReuse];
    self.rcSwipingTrailing = NO;
    self.rcSavedDimmedAlpha = 0.0;
    self.rcFoldedTitleCenterY = 0.0;
    [self rc_showValueChipText:nil];
    [self rc_showInlinePanel:nil rowContentHeight:70.0];
}

- (void)didMoveToSuperview {
    [super didMoveToSuperview];
    [self rc_syncSwipeAppearance];
    // UIKit inserts UISwipeActionPullView and shifts the row immediately after reparenting it
    // into the swipe wrapper without calling setFrame: or layoutSubviews on the cell.
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        [weakSelf rc_syncSwipeAppearance];
    });
}

- (void)setFrame:(CGRect)frame {
    [super setFrame:frame];
    [self rc_syncSwipeAppearance];
}

- (void)setCenter:(CGPoint)center {
    [super setCenter:center];
    [self rc_syncSwipeAppearance];
}

- (UIView *)rc_swipeContainerView {
    UIView *superview = self.superview;
    if (!superview) return nil;
    if ([superview isKindOfClass:[UITableView class]] || [NSStringFromClass(superview.class) isEqualToString:@"UITableViewWrapperView"]) {
        return nil;
    }
    if ([NSStringFromClass(superview.class) containsString:@"Swipe"]) return superview;
    for (UIView *sibling in superview.subviews) {
        if (sibling != self && [NSStringFromClass(sibling.class) containsString:@"Swipe"]) return superview;
    }
    return nil;
}

- (void)rc_syncSwipeAppearance {
    UIView *container = [self rc_swipeContainerView];
    if (!container) {
        if (self.rcSwipingTrailing || self.rcSwipingLeading) {
            self.rcSwipingTrailing = NO;
            self.rcSwipingLeading = NO;
            if ([self.backgroundView isKindOfClass:[RCActionCardBackgroundView class]]) {
                ((RCActionCardBackgroundView *)self.backgroundView).squareTrailingCorners = NO;
                ((RCActionCardBackgroundView *)self.backgroundView).squareLeadingCorners = NO;
            }
            if ([self.selectedBackgroundView isKindOfClass:[RCActionCardBackgroundView class]]) {
                ((RCActionCardBackgroundView *)self.selectedBackgroundView).squareTrailingCorners = NO;
                ((RCActionCardBackgroundView *)self.selectedBackgroundView).squareLeadingCorners = NO;
            }
        }
        if (self.rcSavedDimmedAlpha > 0.0) {
            self.alpha = self.rcSavedDimmedAlpha;
            self.rcSavedDimmedAlpha = 0.0;
        }
        return;
    }

    // InsetGrouped's swipe container defaults to full cell height and rounds only the section's
    // outer corners. Clip it to this row's own standalone card rect instead so delete matches.
    if (container.layer.cornerRadius != 0.0) {
        container.layer.cornerRadius = 0.0;
    }
    for (UIView *sibling in container.subviews) {
        if (sibling != self && [NSStringFromClass(sibling.class) containsString:@"Swipe"] && sibling.layer.cornerRadius != 0.0) {
            sibling.layer.cornerRadius = 0.0;
        }
    }
    // The wrapper carries both directions: the cell sits shifted right for a leading swipe (Copy,
    // Paste, Cut) and left for a trailing one (Delete). The card squares the edge that meets them.
    BOOL leading = self.rcSwipingLeading;
    if (!leading && !self.rcSwipingTrailing) {
        leading = CGRectGetMinX([self convertRect:self.bounds toView:container]) > 0.5;
    }
    CGRect maskFrame = CGRectMake(0.0, RCActionCellCardGap,
                                  container.bounds.size.width,
                                  MAX(0.0, container.bounds.size.height - 2.0 * RCActionCellCardGap));
    if (!CGRectIsEmpty(maskFrame)) {
        UIView *mask = container.maskView;
        if (!mask || mask.tag != 998822) {
            mask = [[UIView alloc] initWithFrame:maskFrame];
            mask.tag = 998822;
            mask.backgroundColor = [UIColor blackColor];
            mask.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            mask.layer.cornerRadius = RCActionCellCardCornerRadius;
            mask.layer.cornerCurve = kCACornerCurveContinuous;
            mask.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner | kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
            container.maskView = mask;
        } else if (!CGRectEqualToRect(mask.frame, maskFrame)) {
            mask.frame = maskFrame;
        }
        mask.layer.maskedCorners = leading
            ? (kCALayerMaxXMinYCorner | kCALayerMaxXMaxYCorner)
            : (kCALayerMinXMinYCorner | kCALayerMinXMaxYCorner);
    }

    self.rcSwipingLeading = leading;
    self.rcSwipingTrailing = !leading;
    if (self.alpha < 0.99 && self.rcSavedDimmedAlpha == 0.0) {
        self.rcSavedDimmedAlpha = self.alpha;
        self.alpha = 1.0;
    }
    if ([self.backgroundView isKindOfClass:[RCActionCardBackgroundView class]]) {
        ((RCActionCardBackgroundView *)self.backgroundView).squareLeadingCorners = leading;
        ((RCActionCardBackgroundView *)self.backgroundView).squareTrailingCorners = !leading;
    }
    if ([self.selectedBackgroundView isKindOfClass:[RCActionCardBackgroundView class]]) {
        ((RCActionCardBackgroundView *)self.selectedBackgroundView).squareLeadingCorners = leading;
        ((RCActionCardBackgroundView *)self.selectedBackgroundView).squareTrailingCorners = !leading;
    }
}

// The editor's own controls keep their touches; this only records where the touch went, so the
// row can tell "the user is using the editor" from "the user tapped the row". Only a real
// touch updates the record: anything else calling hitTest must not clear it before didSelect reads it.
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    if (!event || event.type == UIEventTypeTouches) {
        _rcTouchInInlinePanel = (self.inlinePanelContainer != nil && hit != nil && [hit isDescendantOfView:self.inlinePanelContainer]);
    }
    return hit;
}

// Direct check that needs no cached flag: the container is a subview of the cell itself, so a
// point in cell coordinates either lands in it or it doesn't.
- (BOOL)rc_pointIsInInlinePanel:(CGPoint)pointInCell {
    UIView *container = self.inlinePanelContainer;
    if (!container || !container.window) return NO;
    return CGRectContainsPoint(container.frame, pointInCell);
}

- (void)rc_showInlinePanel:(UIView *)panel rowContentHeight:(CGFloat)rowContentHeight {
    [self.inlinePanelContainer removeFromSuperview];
    self.inlinePanelContainer = nil;
    self.inlinePanel = panel;
    self.inlineRowContentHeight = rowContentHeight;
    if (!panel) {
        // folded again: the system label shows the title once more
        self.textLabel.hidden = NO;
        self.rcInlineTitleLabel.hidden = YES;
        self.accessibilityLabel = nil;
        return;
    }

    UIView *container = [[UIView alloc] init];
    container.translatesAutoresizingMaskIntoConstraints = NO;
    container.clipsToBounds = YES; // while the row grows, the panel is revealed rather than drawn over the next row
    // The container lives on the cell itself, not the content view: the accessory (chevron and
    // handle) narrows the content view, and any control outside its bounds would never be hit.
    // Touches there would fall through to the row and fold it instead of stepping.
    self.clipsToBounds = NO;
    // The divider the editor sits under, inside the row's own card
    UIView *divider = [[UIView alloc] init];
    divider.backgroundColor = [[RCConfigManager sharedManager] tweakColorForKey:@"separators" defaultVal:0.30];
    divider.translatesAutoresizingMaskIntoConstraints = NO;
    [container addSubview:divider];
    [container addSubview:panel];
    [self addSubview:container];
    // The container spans the cell, which is the card's own width: the divider and the panel keep
    // the card's inset on both sides, and the card closes just below the panel
    CGFloat side = RCActionCellInlineSideInset;
    [NSLayoutConstraint activateConstraints:@[
        [container.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:self.rcCardLeftInset],
        [container.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [container.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:rowContentHeight],
        [container.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
        [divider.leadingAnchor constraintEqualToAnchor:container.leadingAnchor constant:side],
        [divider.trailingAnchor constraintEqualToAnchor:container.trailingAnchor constant:-side],
        [divider.topAnchor constraintEqualToAnchor:container.topAnchor],
        [divider.heightAnchor constraintEqualToConstant:1.0 / [UIScreen mainScreen].scale],
        [panel.leadingAnchor constraintEqualToAnchor:container.leadingAnchor constant:side],
        [panel.trailingAnchor constraintEqualToAnchor:container.trailingAnchor constant:-side],
        [panel.topAnchor constraintEqualToAnchor:divider.bottomAnchor constant:RCActionCellInlineTopGap],
        [panel.bottomAnchor constraintLessThanOrEqualToAnchor:container.bottomAnchor constant:-(RCActionCellCardGap + RCActionCellInlineBottomGap)],
    ]];
    self.inlinePanelContainer = container;
    [self rc_showInlineTitleFromLabel:self.textLabel];
    // The open row's icon takes the row's tint
    if (self.imageView) self.imageView.tintColor = self.tintColor ?: [UIColor systemBlueColor];
}

// The open row's title: the table lays its own label out for a row as tall as its editor, and that
// layout never comes back up to the row's own height (the icon, pinned by hand, does draw there).
// So the open row draws its title with a label of its own, pinned like the icon, while the system
// label waits hidden for the fold. The system label keeps its text, and the cell carries it as its
// accessibility label, so the row still reads the same.
- (void)rc_showInlineTitleFromLabel:(UILabel *)source {
    UILabel *label = self.rcInlineTitleLabel;
    if (!label) {
        label = [[UILabel alloc] init];
        label.userInteractionEnabled = NO; // a tap on the title is a tap on the row, which folds it
        label.isAccessibilityElement = NO; // the row reads its title; the label doesn't repeat it
        [self.contentView addSubview:label];
        self.rcInlineTitleLabel = label;
    }
    if (!source.text.length && source.attributedText.length) {
        label.attributedText = source.attributedText;
    } else {
        label.text = source.text;
        label.textColor = source.textColor;
    }
    label.font = source.font;
    label.textAlignment = source.textAlignment;
    label.numberOfLines = source.numberOfLines;
    label.lineBreakMode = source.lineBreakMode;
    label.adjustsFontSizeToFitWidth = source.adjustsFontSizeToFitWidth;
    label.minimumScaleFactor = source.minimumScaleFactor;
    label.hidden = NO;
    label.alpha = 1.0; // the open row's own title never dims with the rows around it
    self.accessibilityLabel = source.text;
    // Where the row shows its title folded: the system label's own centre, read while it still
    // shows, so the open title sits exactly there and opening never visibly moves the text.
    // A frame outside the row's own height is a reused cell's stale tall layout: keep whatever
    // the cell already measured, or fall back to the row's centre.
    if (!source.hidden && !CGRectIsEmpty(source.frame) && CGRectGetMidY(source.frame) <= 70.0) {
        self.rcFoldedTitleCenterY = CGRectGetMidY(source.frame);
    }
    source.hidden = YES;
}

#pragma mark - The value chip

// The rounded square the row's symbol sits in, the prototype row's own icon tile
- (void)rc_buildIconTileIfNeeded {
    if (self.rcIconTile) return;
    UIView *tile = [[UIView alloc] init];
    tile.backgroundColor = [UIColor tertiarySystemFillColor];
    tile.layer.cornerRadius = 10.0;
    tile.layer.cornerCurve = kCACornerCurveContinuous;
    tile.userInteractionEnabled = NO; // a tap on the icon is a tap on the row
    tile.isAccessibilityElement = NO; // the row reads its own title; the tile isn't a control
    [self.contentView insertSubview:tile atIndex:0];
    self.rcIconTile = tile;
}

- (void)rc_buildValueChipIfNeeded {
    if (self.rcValueChip) return;

    RCInlineRowChip *chip = [[RCInlineRowChip alloc] initWithFrame:CGRectZero];
    chip.userInteractionEnabled = NO; // a tap on the chip is a tap on the row, which opens the editor
    chip.hidden = YES;
    chip.titleLabel.isAccessibilityElement = NO; // the row reads its value, so the chip doesn't stop on it too
    chip.titleLabel.adjustsFontSizeToFitWidth = YES; // a value just too long for its chip
    chip.titleLabel.minimumScaleFactor = 0.75;
    chip.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;

    [self.contentView addSubview:chip];

    self.rcValueChip = chip;
    self.rcValueChipLabel = chip.titleLabel;
    self.rcValueChipCenterY = [chip.centerYAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:35.0];
    NSLayoutConstraint *width = [chip.widthAnchor constraintEqualToConstant:0];
    width.priority = 999; // a long value truncates in the chip rather than squeezing the title
    self.rcValueChipWidth = width;
    self.rcValueChipMaxWidth = [chip.widthAnchor constraintLessThanOrEqualToConstant:160.0]; // set with the row's layout
    CGFloat chipHeight = MAX(30.0, ceil(chip.titleLabel.font.lineHeight) + 12.0);

    [NSLayoutConstraint activateConstraints:@[
        self.rcValueChipCenterY,
        width,
        [chip.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-10],
        self.rcValueChipMaxWidth,
        [chip.heightAnchor constraintEqualToConstant:chipHeight],
    ]];
}

- (void)rc_showValueChipText:(NSString *)text {
    self.accessibilityValue = text.length ? text : nil;
    if (!text.length) {
        self.rcValueChip.hidden = YES;
        return;
    }
    [self rc_buildValueChipIfNeeded];
    self.rcValueChip.hidden = NO;
    [self.rcValueChip setValueText:text];
    CGFloat width = ceil([text sizeWithAttributes:@{ NSFontAttributeName: self.rcValueChipLabel.font }].width) + 35.0; // label insets, caret and its gaps
    self.rcValueChipWidth.constant = width;
    self.rcValueChipWidthValue = width;
    [self setNeedsLayout];
}

- (void)rc_setValueChipAccented:(BOOL)accented {
    self.rcValueChip.accented = accented;
}

// Grows to show the whole title and subtitle, never below the usual row height
- (CGSize)systemLayoutSizeFittingSize:(CGSize)targetSize withHorizontalFittingPriority:(UILayoutPriority)horizontalFittingPriority verticalFittingPriority:(UILayoutPriority)verticalFittingPriority {
    if (![[NSUserDefaults standardUserDefaults] boolForKey:@"RCWrapLongNamesEnabled"]) return CGSizeMake(targetSize.width, 70.0);
    return CGSizeMake(targetSize.width, RCWrappedCellHeight(self, targetSize.width, 70.0));
}

- (void)layoutSubviews {
    [super layoutSubviews];
    
    CGFloat indentWidth = self.indentationWidth > 0 ? self.indentationWidth : 14.0f;
    CGFloat indentOffset = self.indentationLevel * indentWidth;
    
    // The row's own height: the centre everything on the row pins to, a row grown for its editor
    // still shows its own height above it
    CGFloat rowHeight = self.inlinePanel ? self.inlineRowContentHeight : self.contentView.bounds.size.height;
    
    // The icon in its tile, as the prototype row draws it: the tile stands at the row's own left
    // inset (indent included) and centres on the row's own height, whatever the cell has grown to
    if (self.imageView && self.imageView.image) {
        [self rc_buildIconTileIfNeeded];
        CGFloat tileX = RCActionCellIconTileInset + indentOffset;
        self.rcIconTile.hidden = NO;
        self.rcIconTile.frame = CGRectMake(tileX, rowHeight / 2.0 - RCActionCellIconTileSize / 2.0,
                                           RCActionCellIconTileSize, RCActionCellIconTileSize);
        CGFloat side = MIN(24.0, MAX(20.0, self.imageView.image.size.width));
        self.imageView.contentMode = UIViewContentModeScaleAspectFit;
        CGRect imgFrame = self.imageView.frame;
        imgFrame.size.width = side;
        imgFrame.size.height = side;
        imgFrame.origin.x = tileX + (RCActionCellIconTileSize - side) / 2.0;
        imgFrame.origin.y = rowHeight / 2.0 - side / 2.0;
        self.imageView.frame = imgFrame;
    } else if (self.rcIconTile) {
        self.rcIconTile.hidden = YES;
    }
    // Where the row's text begins: after the tile, or at the row's own left inset with no icon
    CGFloat textLeft = RCActionCellIconTileInset + indentOffset;
    if (self.rcIconTile && !self.rcIconTile.hidden) {
        textLeft = CGRectGetMaxX(self.rcIconTile.frame) + RCActionCellIconTileGap;
    }
    
    // The chip stays centred on the row itself, not on the row plus its editor
    CGFloat chipWidth = 0;
    if (self.rcValueChip && !self.rcValueChip.hidden) {
        if (fabs(self.rcValueChipCenterY.constant - rowHeight / 2.0) > 0.5) {
            self.rcValueChipCenterY.constant = rowHeight / 2.0;
        }
        // Up to 46% of the row, or all that a short title leaves free
        CGFloat rowWidth = self.contentView.bounds.size.width;
        CGFloat titleWidth = self.textLabel.text.length ? ceil([self.textLabel.text sizeWithAttributes:@{ NSFontAttributeName: RCActionCellTitleFont() }].width) + 2.0 : rowWidth;
        CGFloat maxChipWidth = MAX(rowWidth * 0.46, rowWidth - 6.0 - 10.0 - titleWidth - textLeft);
        if (fabs(self.rcValueChipMaxWidth.constant - maxChipWidth) > 0.5) self.rcValueChipMaxWidth.constant = maxChipWidth;
        chipWidth = MIN(self.rcValueChipWidthValue, maxChipWidth);
    }
    CGFloat textRight = self.contentView.bounds.size.width - 6.0f;
    if (chipWidth > 0) textRight = MIN(textRight, self.contentView.bounds.size.width - 6 - chipWidth - 10);
    
    if (self.textLabel && !CGRectIsEmpty(self.textLabel.frame)) {
        CGRect textFrame = self.textLabel.frame;
        textFrame.origin.x = textLeft;
        CGFloat maxW = textRight - textFrame.origin.x;
        textFrame.size.width = MAX(0, maxW);
        self.textLabel.frame = textFrame;
        // Where this row shows its title folded: the open state's own title comes back to this
        // exact spot, so opening and closing never visibly move the text. A centre past the row's
        // own height (a wrapped row, a grown cell) is not the spot a plain row opens at.
        if (!self.textLabel.hidden && CGRectGetMidY(textFrame) > 0 && CGRectGetMidY(textFrame) <= 70.0) {
            self.rcFoldedTitleCenterY = CGRectGetMidY(textFrame);
        }
    }
    
    if (self.detailTextLabel && !CGRectIsEmpty(self.detailTextLabel.frame)) {
        CGRect detailFrame = self.detailTextLabel.frame;
        detailFrame.origin.x = textLeft;
        CGFloat maxW = textRight - detailFrame.origin.x;
        detailFrame.size.width = MAX(0, maxW);
        self.detailTextLabel.frame = detailFrame;
    }
    
    // An open panel doesn't move the row's title: it stays centred in the usual row height
    // above it. Pinned absolutely (not shifted by a delta), so repeated layouts can't walk it
    // off the card.
    if (self.inlinePanel) {
        CGFloat midY = self.inlineRowContentHeight / 2.0;
        if (self.imageView && !self.imageView.hidden && !CGRectIsEmpty(self.imageView.frame)) {
            CGRect frame = self.imageView.frame;
            frame.origin.y = midY - CGRectGetHeight(frame) / 2.0;
            self.imageView.frame = frame;
        }
        BOOL hasDetail = self.detailTextLabel && !self.detailTextLabel.hidden && !CGRectIsEmpty(self.detailTextLabel.frame);
        BOOL hasText = self.textLabel && !self.textLabel.hidden && !CGRectIsEmpty(self.textLabel.frame);
        if (hasText && hasDetail) {
            CGRect textFrame = self.textLabel.frame;
            CGRect detailFrame = self.detailTextLabel.frame;
            CGFloat totalH = CGRectGetHeight(textFrame) + 1.0 + CGRectGetHeight(detailFrame);
            textFrame.origin.y = midY - totalH / 2.0;
            detailFrame.origin.y = CGRectGetMaxY(textFrame) + 1.0;
            self.textLabel.frame = textFrame;
            self.detailTextLabel.frame = detailFrame;
        } else {
            for (UIView *view in @[self.textLabel, self.detailTextLabel]) {
                if (!view || view.hidden || CGRectIsEmpty(view.frame)) continue;
                CGRect frame = view.frame;
                frame.origin.y = midY - CGRectGetHeight(frame) / 2.0;
                view.frame = frame;
            }
        }
        UIView *accessory = self.accessoryView;
        if (accessory && !accessory.hidden && !CGRectIsEmpty(accessory.frame)) {
            CGRect frame = accessory.frame;
            frame.origin.y = midY - CGRectGetHeight(frame) / 2.0;
            accessory.frame = frame;
        }
        // The open row's own title, pinned like the icon rather than left to the table's layout of
        // a grown row: it keeps the x the system label has (indent included), and its width never
        // drops to nothing that could hide it
        UILabel *inlineTitle = self.rcInlineTitleLabel;
        if (inlineTitle && !inlineTitle.hidden) {
            CGFloat x = RCActionCellIconTileInset + indentOffset;
            if (self.rcIconTile && !self.rcIconTile.hidden) {
                x = CGRectGetMaxX(self.rcIconTile.frame) + RCActionCellIconTileGap;
            }
            if (self.textLabel && !CGRectIsEmpty(self.textLabel.frame)) {
                x = self.textLabel.frame.origin.x;
            }
            CGFloat maxW = MAX(8.0, textRight - x);
            CGSize fit = [inlineTitle sizeThatFits:CGSizeMake(maxW, CGFLOAT_MAX)];
            CGFloat h = MAX(inlineTitle.font.lineHeight, ceil(fit.height));
            // Exactly where the row showed its title folded, so the text doesn't shift as the
            // card opens or closes; the row's centre until that spot has been measured
            CGFloat centerY = self.rcFoldedTitleCenterY > 0 ? self.rcFoldedTitleCenterY : midY;
            inlineTitle.frame = CGRectMake(x, centerY - h / 2.0, maxW, h);
            if (hasDetail) {
                CGRect detailFrame = self.detailTextLabel.frame;
                detailFrame.origin.x = x;
                detailFrame.size.width = maxW;
                detailFrame.origin.y = CGRectGetMaxY(inlineTitle.frame) + 1.0;
                self.detailTextLabel.frame = detailFrame;
            }
        }
    }
    [self rc_syncSwipeAppearance];
}

@end

@interface RCActionsTableView : UITableView
@end

@implementation RCActionsTableView

- (void)layoutSubviews {
    [super layoutSubviews];
    for (UIView *subview in self.subviews) {
        if (![NSStringFromClass(subview.class) containsString:@"Swipe"]) continue;
        for (UIView *child in subview.subviews) {
            if ([child isKindOfClass:[RCActionCell class]]) {
                [(RCActionCell *)child rc_syncSwipeAppearance];
            }
        }
    }
    for (UITableViewCell *cell in self.visibleCells) {
        if ([cell isKindOfClass:[RCActionCell class]] && cell.superview != self) {
            [(RCActionCell *)cell rc_syncSwipeAppearance];
        }
    }
}

@end

@interface RCActionsViewController () <UIGestureRecognizerDelegate, UITextViewDelegate>
@property (nonatomic, copy, readwrite) NSString *triggerKey;
@property (nonatomic, strong) NSMutableArray *actions;
// The title shown above the actions (a long one or a renamable trigger's inline editor)
@property (nonatomic, assign) BOOL titleInHeader;
@property (nonatomic, strong) UITextView *titleTextView;
@property (nonatomic, assign) CGFloat titleHeaderExtraHeight;
@property (nonatomic, strong) UITapGestureRecognizer *titleDismissTap;
@property (nonatomic, strong) UIBarButtonItem *moreButton;
// A gesture's finger count, or the part of the bar it's for, in the navigation bar
@property (nonatomic, strong) UIBarButtonItem *variantButton;
// Shown left of Play on an empty sequence when an action has been copied, so the copy can land
// without a row to long-press
@property (nonatomic, strong) UIBarButtonItem *pasteButton;
// Undo/redo for the sequence: snapshots of the states before the latest change
@property (nonatomic, strong) NSMutableArray<NSArray *> *actionsUndoStack;
@property (nonatomic, strong) NSMutableArray<NSArray *> *actionsRedoStack;
@property (nonatomic, copy) NSArray *actionsBaseline;
@property (nonatomic, strong) UIBarButtonItem *playButton;
@property (nonatomic, strong) UIBarButtonItem *undoButton;
@property (nonatomic, strong) UIBarButtonItem *redoButton;
// The action picker while it's open for an action that leads to another screen; closed once
// that action is added
@property (nonatomic, weak) UINavigationController *addingNav;
@property (nonatomic, assign) BOOL openedPicker; // see picksSingleAction
// Opened to show one action (a Notification Tap trigger's notification): scrolled to and briefly
// highlighted once the screen is up
@property (nonatomic, strong) NSNumber *revealActionIndex;
// While this trigger runs: the row of the action it's on (highlighted, like a debugger's current
// line), or NSNotFound
@property (nonatomic, assign) NSInteger runningIndex; // the longest run's (scrolled to)
@property (nonatomic, strong) NSIndexSet *runningIndexes; // every run's (all highlighted)
@property (nonatomic, copy) NSString *runningRunID; // with one run, Stop ends it
@property (nonatomic, strong) NSTimer *runTimer;
@property (nonatomic, assign) int runsToken;
@property (nonatomic, assign) int stepToken;
@property (nonatomic, assign) BOOL pollInFlight, pollAgain;
// The debugger view: follows this one run (highlight, time, Stop), read-only. Without it the page is
// the trigger's ordinary editor, with a strip at the top while the trigger runs.
@property (nonatomic, copy) NSString *debugRunID;
@property (nonatomic, assign) BOOL debugRunSeen; // the followed run has shown up (it ending closes the view)
@property (nonatomic, copy) NSArray<NSDictionary *> *stripRuns; // this trigger's runs, for the strip
@property (nonatomic, weak) UILabel *stripLabel;
// The strip waits out fast runs, and stays up long enough to read once it appears
@property (nonatomic, copy) NSArray<NSDictionary *> *pendingStripRuns;
@property (nonatomic, strong) NSTimer *stripShowTimer;
@property (nonatomic, strong) NSTimer *stripHideTimer;
@property (nonatomic, assign) NSTimeInterval stripShownAt;
// A row whose value editor is open in place (a delay, a volume, a brightness): the action it was
// opened for, its panel (kept here so scrolling away and back doesn't lose what was typed), and
// the height of the row above the panel
@property (nonatomic, assign) NSInteger inlineEditorIndex;
// Add Action Here: where the next action added goes (NSNotFound: the end), and how many rows there
// were when the picker opened (what's added past them is moved there when it's saved)
@property (nonatomic, assign) NSInteger pendingInsertIndex;
@property (nonatomic, assign) NSUInteger pendingInsertBase;
@property (nonatomic, copy) NSString *inlineEditorCommand;
@property (nonatomic, assign) CGFloat inlineEditorRowHeight;
// Each row's height as last shown, by row: with Wrap Long Names the rows size themselves, and the
// table places the ones it hasn't measured at an estimate. When a row opens or folds, every row is
// placed again from those estimates, so off by even a little, the whole list jumped away and slid
// back. Measured heights keep it in place.
@property (nonatomic, strong) NSMutableDictionary<NSNumber *, NSNumber *> *rowHeightCache;
// A choice or a text row's editor, open in place the same way: its value (kept here so scrolling
// away and back doesn't lose what was typed) and whether a fold is already storing it
@property (nonatomic, strong) RCInlineRowItem *inlineRowItem;
@property (nonatomic, strong) RCInlineRowEditor *inlineRowEditor;
@property (nonatomic, assign) BOOL inlineRowCommitting;
// The row whose value editor is open (NSNotFound when none is), and whether the row is still the
// one it was opened for after the actions changed under it
- (NSInteger)inlineEditorOpenRow;
- (BOOL)inlineEditorIsOpenAtRow:(NSInteger)row;
// A delay or level row's name without its value, and the value as the chip shows it
- (NSDictionary *)inlineValuePartsForCommand:(NSString *)command;
// The other rows step back while one editor is open
- (void)updateInlineEditorDimming;
// Whether the hairline under a row comes off while the card above or below it is open
- (BOOL)inlineEditorHairlineIsHiddenAtRow:(NSInteger)row;
// Whether a point lands in a row's open value editor (its buttons take the touch, not the row)
- (BOOL)pointIsInOpenValueEditor:(CGPoint)point;
// Reordering: the rows being dragged (one action, or a whole block), the picture of them that
// follows the finger, the line where they'd land, and the gap (insert before this row) it marks
@property (nonatomic, assign) NSRange reorderRange;
@property (nonatomic, strong) UIView *reorderSnapshot;
@property (nonatomic, strong) UIView *reorderLine;
@property (nonatomic, assign) NSInteger reorderGap;
@property (nonatomic, assign) CGFloat reorderGrabOffset; // finger to the picture's centre (it floats above the finger)
@property (nonatomic, assign) CGPoint pressStart;
@property (nonatomic, assign) BOOL pressMoved;
@property (nonatomic, strong) CADisplayLink *reorderScrollLink;
@property (nonatomic, assign) CGFloat reorderFingerY; // in the table's visible frame, for scrolling
@property (nonatomic, strong) UISelectionFeedbackGenerator *reorderTick;
// A Remote RC action being edited: the row and client it belongs to. The row is held
// as its plain inner command while the editor is open, so every editor behaves exactly
// like it does for a local action, and the wrapper is put back when the edit saves.
@property (nonatomic, assign) NSInteger pendingRemoteEditIndex;
@property (nonatomic, copy) NSString *pendingRemoteEditClientId;
// Title and message of a Notification action
- (void)showNotificationEditorWithCommand:(NSString *)command onSave:(void (^)(NSString *cmd))onSave;// Apps and text filters of a Clear Notifications action
- (void)showClearNotificationsEditorWithCommand:(NSString *)command onSave:(void (^)(NSString *cmd))onSave;
- (void)showHapticEditorWithCommand:(NSString *)command onSave:(void (^)(NSString *cmd))onSave;
// Duration, mode, and optional label of a Timer action
- (void)showTimerEditorWithCommand:(NSString *)command onSave:(void (^)(NSString *cmd))onSave;
// The one toast editor. New toasts and edits both come through here,
// so they always look and save the same way.
- (void)showToastEditorWithTitle:(NSString *)title
                        message:(NSString *)message
                           icon:(NSString *)icon
                          isNew:(BOOL)isNew
                         onSave:(void (^)(NSString *cmd))onSave;
@end


@implementation RCToastEditorViewController {
    NSArray<NSString *> *_runNames;          // This Run Only variables set by the trigger
    NSArray<NSString *> *_triggerSavedNames; // saved variables set by the trigger
    NSArray<NSString *> *_savedNames;        // those and the ones saved on the phone
    BOOL _isNew;
    NSString *_initialTitle;
    NSString *_initialMessage;
    UITextField *_titleField;
    UITextField *_messageField;
    UITableViewCell *_previewCell;
    RCToastPillView *_previewPill;
    NSLayoutConstraint *_previewPillWidth;
    NSLayoutConstraint *_previewPillHeight;
    UITableViewCell *_titleCell;
    UITableViewCell *_messageCell;
    NSString *_selectedIcon;
    UIBarButtonItem *_saveButton;
}

- (instancetype)initWithToastTitle:(NSString *)title message:(NSString *)message icon:(NSString *)icon isNew:(BOOL)isNew {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) {
        _isNew = isNew;
        _initialTitle = [title copy] ?: @"";
        _initialMessage = [message copy] ?: @"";
        _selectedIcon = [icon copy] ?: @"";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = self.defaultTitle ? @"Edit Banner" : (_isNew ? @"New Notification Banner" : @"Edit Notification Banner");

    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemCancel
        target:self
        action:@selector(cancelToast)];
    _saveButton = [[UIBarButtonItem alloc] initWithTitle:(_isNew ? @"Add" : @"Save")
                                                   style:UIBarButtonItemStyleDone
                                                  target:self
                                                  action:@selector(saveToast)];
    self.navigationItem.rightBarButtonItem = _saveButton;

    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 56;

    _titleCell = nil; _messageCell = nil;
    UITextField *titleField = nil, *messageField = nil;
    _titleCell = [self toastFieldCellWithLabel:@"Title"
                                  placeholder:self.defaultTitle ?: @"Required"
                                         text:_initialTitle
                                  returnKey:UIReturnKeyNext
                                     fieldOut:&titleField];
    _titleField = titleField;
    _messageCell = [self toastFieldCellWithLabel:@"Message"
                                    placeholder:self.defaultTitle ? @"None" : @"Optional"
                                           text:_initialMessage
                                    returnKey:UIReturnKeyDone
                                       fieldOut:&messageField];
    _messageField = messageField;
    [self buildPreviewCell];
    [self refreshToastPreview];
    [self collectVariableNames];
    [self rebuildVariableMenus];
    [self loadSavedVariableNames];
}

#pragma mark Variables

// The variables the trigger's Set Variable actions name, This Run Only apart from saved ones
- (void)collectVariableNames {
    NSMutableOrderedSet *run = [NSMutableOrderedSet orderedSet], *saved = [NSMutableOrderedSet orderedSet];
    for (id item in self.variableActions ?: @[]) {
        if (![item isKindOfClass:[NSDictionary class]] || ![[item[@"type"] description] isEqualToString:@"set_variable"]) continue;
        NSString *name = [item[@"name"] description];
        if (!RCSetVariableNameValid(name)) continue;
        if ([[item[@"scope"] description] isEqualToString:@"run"]) [run addObject:name];
        else [saved addObject:name];
    }
    // A waiting Notification action's answer
    NSString *response = [RCNotifyCommand responseVariableIn:self.variableActions];
    if (response) [run addObject:response];
    _runNames = [run.array sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
    _triggerSavedNames = saved.array;
    _savedNames = [self mergedSavedNames:@[]];
}

- (NSArray<NSString *> *)mergedSavedNames:(NSArray<NSString *> *)phoneNames {
    NSMutableOrderedSet *all = [NSMutableOrderedSet orderedSetWithArray:phoneNames];
    [all addObjectsFromArray:_triggerSavedNames ?: @[]];
    [all minusSet:[NSSet setWithArray:_runNames ?: @[]]];
    return [all.array sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
}

// The ones saved on the phone, from other triggers too
- (void)loadSavedVariableNames {
    __weak typeof(self) weakSelf = self;
    [[RCServerClient sharedClient] executeCommand:@"var list" completion:^(NSString *output, NSError *error) {
        NSData *data = [output dataUsingEncoding:NSUTF8StringEncoding];
        id parsed = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        if (![parsed isKindOfClass:[NSDictionary class]] || ![parsed count]) return;
        NSArray *phoneNames = [parsed allKeys];
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf || !strongSelf.isViewLoaded) return;
            strongSelf->_savedNames = [strongSelf mergedSavedNames:phoneNames];
            [strongSelf rebuildVariableMenus];
        });
    }];
}

- (void)rebuildVariableMenus {
    for (UITextField *field in @[_titleField ?: [UITextField new], _messageField ?: [UITextField new]]) {
        if (![field.rightView isKindOfClass:[UIButton class]]) continue;
        __weak UITextField *weakField = field;
        __weak typeof(self) weakSelf = self;
        void (^insert)(NSString *) = ^(NSString *name) {
            UITextField *f = weakField;
            if (!f) return;
            UITextRange *range = f.selectedTextRange ?: [f textRangeFromPosition:f.endOfDocument toPosition:f.endOfDocument];
            [f replaceRange:range withText:[NSString stringWithFormat:@"{%@}", name]];
            [weakSelf toastFieldChanged:f];
        };
        UIMenu *menu = RCVariableInsertMenu(_runNames, _savedNames, insert);
        if (self.defaultTitle) {
            // Status, then the saved variables; a Repeat's round isn't known here
            NSArray *saved = _savedNames.count ? RCVariableInsertMenuWithRound(nil, _savedNames, NO, insert).children : @[];
            UIAction *status = [UIAction actionWithTitle:@"Status" image:[UIImage systemImageNamed:@"info.circle"] identifier:nil
                                                 handler:^(__kindof UIAction *action) { insert(@"status"); }];
            menu = [UIMenu menuWithTitle:@"" children:@[status, [UIMenu menuWithTitle:@"" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:saved]]];
        }
        ((UIButton *)field.rightView).menu = menu;
    }
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (_isNew) [_titleField becomeFirstResponder];
}

- (UITableViewCell *)toastFieldCellWithLabel:(NSString *)labelText
                                 placeholder:(NSString *)placeholder
                                        text:(NSString *)text
                                   returnKey:(UIReturnKeyType)ret
                                    fieldOut:(UITextField **)out {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    UILabel *label = [[UILabel alloc] init];
    label.text = labelText;
    label.font = [UIFont systemFontOfSize:17];
    label.translatesAutoresizingMaskIntoConstraints = NO;
    [cell.contentView addSubview:label];
    UITextField *field = [[UITextField alloc] init];
    field.text = text;
    field.placeholder = placeholder;
    field.clearButtonMode = UITextFieldViewModeWhileEditing;
    field.autocapitalizationType = UITextAutocapitalizationTypeSentences;
    field.returnKeyType = ret;
    field.delegate = self;
    field.translatesAutoresizingMaskIntoConstraints = NO;
    [field addTarget:self action:@selector(toastFieldChanged:) forControlEvents:UIControlEventEditingChanged];
    // + inserts a variable's {name} at the cursor (its menu is set in rebuildVariableMenus)
    UIButton *insert = [UIButton buttonWithType:UIButtonTypeSystem];
    [insert setImage:[UIImage systemImageNamed:@"plus.circle"] forState:UIControlStateNormal];
    insert.frame = CGRectMake(0, 0, 32, 32);
    insert.showsMenuAsPrimaryAction = YES;
    insert.accessibilityLabel = @"Insert Variable";
    field.rightView = insert;
    field.rightViewMode = UITextFieldViewModeAlways;
    [cell.contentView addSubview:field];
    [NSLayoutConstraint activateConstraints:@[
        [label.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:20],
        [label.centerYAnchor constraintEqualToAnchor:cell.contentView.centerYAnchor],
        [label.widthAnchor constraintEqualToConstant:78],
        [field.leadingAnchor constraintEqualToAnchor:label.trailingAnchor constant:8],
        [field.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor constant:-20],
        [field.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:11],
        [field.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-11],
    ]];
    if (out) *out = field;
    return cell;
}

- (void)buildPreviewCell {
    _previewCell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    _previewCell.selectionStyle = UITableViewCellSelectionStyleNone;
    _previewCell.userInteractionEnabled = NO;
    _previewCell.backgroundColor = [UIColor clearColor];
    _previewCell.contentView.backgroundColor = [UIColor clearColor];
    _previewCell.backgroundView = nil;

    // The exact pill the device draws, shared with the tweak. No extra
    // styling here (no shadow, no own metrics) so the preview cannot drift.
    _previewPill = [[RCToastPillView alloc] initWithTitle:@"" message:@"" iconName:@""];
    _previewPill.showsPlaceholderTitle = YES;
    _previewPill.translatesAutoresizingMaskIntoConstraints = NO;
    [_previewCell.contentView addSubview:_previewPill];

    _previewPillWidth = [_previewPill.widthAnchor constraintEqualToConstant:140];
    _previewPillWidth.priority = 999;
    _previewPillHeight = [_previewPill.heightAnchor constraintEqualToConstant:40];
    [NSLayoutConstraint activateConstraints:@[
        [_previewPill.topAnchor constraintEqualToAnchor:_previewCell.contentView.topAnchor constant:12],
        [_previewPill.bottomAnchor constraintEqualToAnchor:_previewCell.contentView.bottomAnchor constant:-12],
        [_previewPill.centerXAnchor constraintEqualToAnchor:_previewCell.contentView.centerXAnchor],
        _previewPillWidth, _previewPillHeight,
    ]];
    // Keep the pill inside the row when the text is long.
    NSLayoutConstraint *maxW = [_previewPill.widthAnchor constraintLessThanOrEqualToAnchor:_previewCell.contentView.widthAnchor constant:-16];
    maxW.priority = UILayoutPriorityRequired;
    maxW.active = YES;
}

- (void)refreshToastPreview {
    NSString *t = _titleField.text ?: @"";
    NSString *m = _messageField.text ?: @"";
    NSString *symbol = _selectedIcon ?: @"";
    if (self.defaultTitle) {
        // As it will show: the banner's own title and icon where nothing was entered
        NSString *status = self.previewStatus ?: @"";
        NSCharacterSet *spaces = [NSCharacterSet whitespaceCharacterSet];
        t = [[t stringByReplacingOccurrencesOfString:@"{status}" withString:status] stringByTrimmingCharactersInSet:spaces];
        m = [[m stringByReplacingOccurrencesOfString:@"{status}" withString:status] stringByTrimmingCharactersInSet:spaces];
        if (!t.length) t = self.defaultTitle;
        if (!symbol.length) symbol = self.defaultIcon ?: @"";
    }

    // Same sizing rule as the fired toast; an empty title measures the
    // "Title" placeholder the pill displays in that state.
    CGFloat maxW = [RCToastPillView maxPillWidthForScreenWidth:[UIScreen mainScreen].bounds.size.width];
    CGFloat cellW = _previewCell.contentView.bounds.size.width;
    if (cellW > 0) maxW = MIN(maxW, cellW - 16);
    CGSize pillSize = [RCToastPillView sizeForTitle:(t.length > 0 ? t : @"Title")
                                           message:m
                                          iconName:symbol
                                      wrapsMessage:NO
                                          maxWidth:maxW];
    // The pill's height drives the preview row's height (pill + 12pt top and
    // bottom padding). The table caches row heights, so when the message
    // appears or disappears (40pt <-> 50pt) the row must be re-measured or
    // the pill is squeezed into the stale height and the message's bottom
    // padding is clipped, unlike the fired toast. Width-only changes need
    // no table work: the row height is unchanged.
    BOOL previewHeightChanged = (_previewPillHeight.constant != pillSize.height);
    _previewPillWidth.constant = pillSize.width;
    _previewPillHeight.constant = pillSize.height;

    _previewPill.pillTitle = t;
    _previewPill.pillMessage = m;
    _previewPill.pillIconName = symbol;

    if (previewHeightChanged && self.tableView.window) {
        [self.tableView beginUpdates];
        [self.tableView endUpdates];
    }

    _saveButton.enabled = (t.length > 0);
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (@available(iOS 13.0, *)) {
        if ([self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection]) {
            [self refreshToastPreview];
        }
    }
}

- (void)toastFieldChanged:(UITextField *)field {
    [self refreshToastPreview];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    if (textField == _titleField) {
        [_messageField becomeFirstResponder];
    } else {
        [textField resignFirstResponder];
    }
    return YES;
}

// Opened as a card (its own navigation controller): it closes; pushed: it goes back
- (void)closeEditor {
    if (self.navigationController.viewControllers.firstObject == self && self.navigationController.presentingViewController) {
        [self.navigationController dismissViewControllerAnimated:YES completion:nil];
    } else {
        [self.navigationController popViewControllerAnimated:YES];
    }
}

- (void)cancelToast {
    [self closeEditor];
}

- (void)saveToast {
    NSString *title = _titleField.text ?: @"";
    if (title.length == 0 && !self.defaultTitle) return;
    NSString *message = _messageField.text ?: @"";
    NSString *icon = _selectedIcon ?: @"";
    if (self.onSave) self.onSave(title, message, icon);
    [self closeEditor];
}

- (void)openIconPicker {
    [_titleField resignFirstResponder];
    [_messageField resignFirstResponder];
    RCSymbolPickerViewController *picker = [[RCSymbolPickerViewController alloc] initWithSelectedSymbol:_selectedIcon allowsNone:YES];
    NSMutableArray *favorites = [NSMutableArray array];
    for (NSDictionary *choice in RCToastIconChoices()) [favorites addObject:choice[@"symbol"]];
    picker.favoriteSymbols = favorites;
    __weak typeof(self) weakSelf = self;
    picker.onPick = ^(NSString *picked) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf->_selectedIcon = picked ?: @"";
        [strongSelf.tableView reloadRowsAtIndexPaths:@[[NSIndexPath indexPathForRow:0 inSection:2]] withRowAnimation:UITableViewRowAnimationNone];
        [strongSelf refreshToastPreview];
    };
    [self.navigationController pushViewController:picker animated:YES];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return self.onReset ? 4 : 3;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return 1;
    if (section == 1) return 2;
    return 1;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == 1) return @"Message";
    if (section == 2) return @"Icon";
    return nil;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 1 && self.defaultTitle) return @"{status} shows the result of the action, such as On or Off.";
    if (section == 2 && self.defaultTitle) return nil;
    if (section == 1) return @"Shows as a notification banner on this device.";
    if (section == 2) return @"Optional. Adds a small picture to the notification banner.";
    return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) return _previewCell;
    if (indexPath.section == 1) return indexPath.row == 0 ? _titleCell : _messageCell;
    if (indexPath.section == 3) {
        UITableViewCell *reset = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        reset.textLabel.text = @"Reset to Default";
        reset.textLabel.textColor = [UIColor systemRedColor];
        return reset;
    }
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"RCToastIconPickerCell"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"RCToastIconPickerCell"];
    cell.textLabel.text = @"Icon";
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    if (_selectedIcon.length == 0) {
        cell.detailTextLabel.text = self.defaultTitle ? @"Default" : @"None";
        cell.imageView.image = nil;
    } else {
        cell.detailTextLabel.text = RCToastIconNameForString(_selectedIcon);
        UIImage *img = RCToastIconImage(_selectedIcon);
        cell.imageView.image = img ?: [UIImage systemImageNamed:@"questionmark.circle"];
        cell.imageView.tintColor = img ? [UIColor secondaryLabelColor] : [UIColor tertiaryLabelColor];
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 3) {
        if (self.onReset) self.onReset();
        [self closeEditor];
        return;
    }
    if (indexPath.section != 2) return;
    [self openIconPicker];
}

@end

// The drag handle: line.3.horizontal is iOS 15 and later; iOS 14 has the older name
static UIImage *RCGrabberImage(void) {
    return [UIImage systemImageNamed:@"line.3.horizontal"] ?: [UIImage systemImageNamed:@"line.horizontal.3"];
}

// Kept in this translation unit so both app build paths include the picker.
@interface RCNativeQuickShortcutPicker : UITableViewController
@property (nonatomic, copy) NSString *bundleIdentifier;
@property (nonatomic, copy) NSString *appName;
@property (nonatomic, copy) void (^onPick)(NSDictionary *item);
@property (nonatomic, copy) NSArray<NSDictionary *> *items;
@property (nonatomic, copy) NSString *statusText;
@end

@implementation RCNativeQuickShortcutPicker
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = self.appName;
    self.items = @[];
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 60;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemRefresh target:self action:@selector(loadShortcuts)];
    [self loadShortcuts];
}
- (void)loadShortcuts {
    self.statusText = @"Loading registered app shortcuts...";
    self.items = @[];
    self.navigationItem.rightBarButtonItem.enabled = NO;
    [self.tableView reloadData];
    __weak typeof(self) weakSelf = self;
    [[RCServerClient sharedClient] executeCommand:[@"quickactions list " stringByAppendingString:self.bundleIdentifier] completion:^(NSString *output, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (!self) return;
            self.navigationItem.rightBarButtonItem.enabled = YES;
            NSData *data = [output dataUsingEncoding:NSUTF8StringEncoding];
            id response = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
            NSString *status = [response isKindOfClass:NSDictionary.class] && [response[@"status"] isKindOfClass:NSString.class] ? response[@"status"] : nil;
            NSArray *raw = status && [response[@"items"] isKindOfClass:NSArray.class] ? response[@"items"] : @[];
            NSMutableArray *valid = [NSMutableArray array];
            for (id item in raw) {
                if (valid.count >= 256) break;
                if (![item isKindOfClass:NSDictionary.class] || ![item[@"type"] isKindOfClass:NSString.class] || ![item[@"type"] length] ||
                    ![item[@"identity"] isKindOfClass:NSString.class] || [item[@"identity"] length] != 67 ||
                    ![item[@"title"] isKindOfClass:NSString.class] || ![item[@"subtitle"] isKindOfClass:NSString.class]) continue;
                [valid addObject:item];
            }
            self.items = valid;
            NSString *detail = status && [response[@"error"] isKindOfClass:NSString.class] ? response[@"error"] : nil;
            if (error || !status) self.statusText = @"Unable to load native app shortcuts. Check the SpringBoard connection and retry.";
            else if (![status isEqualToString:@"ok"]) self.statusText = detail.length ? detail : @"Native app shortcuts are unavailable on this device.";
            else self.statusText = valid.count ? @"Choose a registered app shortcut. Its current native payload is resolved again when the action runs." : @"This app currently has no registered Quick Shortcuts. Apps may register dynamic shortcuts after being opened. Open the app, then refresh here.";
            [self.tableView reloadData];
        });
    }];
}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return self.items.count; }
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section { return self.statusText; }
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"NativeQuickShortcut"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"NativeQuickShortcut"];
    NSDictionary *item = self.items[indexPath.row];
    cell.textLabel.text = [item[@"title"] length] ? item[@"title"] : item[@"type"];
    cell.textLabel.numberOfLines = 0;
    cell.detailTextLabel.text = item[@"subtitle"];
    cell.detailTextLabel.numberOfLines = 0;
    cell.imageView.image = [UIImage systemImageNamed:@"bolt.fill"];
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (self.onPick) self.onPick(self.items[indexPath.row]);
}
@end

@implementation RCActionsViewController

// The clipboard holds one action, or a whole block as its rows in order. Everything that pastes
// goes through the array, so a copied If / Repeat block arrives complete. It lives in the app's
// own store, not the pasteboard, so menus and buttons built while loading never read clipboard
// content (reading it would make iOS show its "pasted from" banner). The pasteboard is read only
// inside an actual paste.
static NSArray *RCActionClipboardItems(void) {
    return [RCActionsViewController rc_storedActionClipboard];
}

// An empty list clears the store. Anything else is kept there and also written to the system
// pasteboard, so a copy still pastes outside the app.
static void RCActionClipboardSetItems(NSArray *items) {
    [RCActionsViewController rc_storeActionClipboard:items];
}

static NSString *RCActionClipboardCountText(NSUInteger count) {
    return count == 1 ? @"1 Action" : [NSString stringWithFormat:@"%lu Actions", (unsigned long)count];
}

// A detached copy of the action sequence, for undo/redo snapshots. JSON keeps every string,
// number and dictionary isolated from the live array; a shallow copy is the fallback.
static NSArray *RCActionSnapshot(NSArray *actions) {
    if (!actions) return @[];
    NSData *data = [NSJSONSerialization dataWithJSONObject:actions options:0 error:nil];
    if (data) {
        id copy = [NSJSONSerialization JSONObjectWithData:data options:NSJSONReadingMutableContainers error:nil];
        if ([copy isKindOfClass:[NSArray class]]) return copy;
    }
    return [[NSArray alloc] initWithArray:actions copyItems:YES];
}

- (NSString *)displayNameForCommand:(id)cmd {
    return [[RCConfigManager sharedManager] nameForCommand:cmd truncate:YES];
}

- (NSAttributedString *)attributedDisplayNameForCommand:(NSString *)cmd {
    if (![cmd isKindOfClass:[NSString class]]) return nil;
    NSString *lower = [cmd lowercaseString];
    NSString *baseText = nil;
    NSString *paramText = nil;
    
    UIColor *accentColor = [UIColor systemBlueColor];
    BOOL brightnessUp = NO;
    NSString *brightnessStep = nil;
    BOOL isBrightnessStep = [RCConfigManager brightnessStepForCommand:cmd up:&brightnessUp step:&brightnessStep];
    
    NSString *addOnSummary = [RCAddOnCatalog summaryForCommand:cmd];
    if (addOnSummary) {
        baseText = [NSString stringWithFormat:@"%@ ", [RCAddOnCatalog nameForCommand:cmd]];
        paramText = addOnSummary;
    } else if ([lower hasPrefix:@"set-vol "]) {
        baseText = @"Set Volume ";
        paramText = [NSString stringWithFormat:@"%@%%", [cmd substringFromIndex:8]];
    } else if ([lower hasPrefix:@"ringer volume "]) {
        baseText = @"Set Ringer Volume ";
        paramText = [NSString stringWithFormat:@"%@%%", [cmd substringFromIndex:14]];
    } else if ([lower hasPrefix:@"night shift warmth "]) {
        baseText = @"Set Night Shift Warmth ";
        paramText = [NSString stringWithFormat:@"%@%%", [cmd substringFromIndex:19]];
    } else if ([lower isEqualToString:@"brightness"] || [lower isEqualToString:@"brightness status"]) {
        baseText = @"Brightness";
    } else if (isBrightnessStep) {
        baseText = brightnessUp ? @"Brightness Up" : @"Brightness Down";
        if (brightnessStep.length) {
            baseText = [baseText stringByAppendingString:@" "];
            paramText = [NSString stringWithFormat:@"%@%%", brightnessStep];
        }
    } else if ([lower hasPrefix:@"brightness "]) {
        baseText = @"Set Brightness ";
        paramText = [NSString stringWithFormat:@"%@%%", [cmd substringFromIndex:11]];
    } else if ([lower hasPrefix:@"flashlight "] || [lower hasPrefix:@"flash "]) {
        NSString *val = [cmd substringFromIndex:[lower hasPrefix:@"flashlight "] ? 11 : 6];
        // Only if it's a number (flashlight intensity)
        NSScanner *scanner = [NSScanner scannerWithString:val];
        BOOL isNumeric = [scanner scanFloat:NULL] && [scanner isAtEnd];
        if (isNumeric) {
            baseText = @"Flashlight ";
            paramText = [NSString stringWithFormat:@"%@%%", val];
        }
    } else if ([lower isEqualToString:@"dance party"] || [lower isEqualToString:@"dance party toggle"]) {
        baseText = @"Dance Party";
    } else if ([lower isEqualToString:@"dance party on"] || [lower isEqualToString:@"dance party off"]) {
        baseText = @"Dance Party ";
        paramText = [lower hasSuffix:@"on"] ? @"On" : @"Off";
    } else if ([lower hasPrefix:@"stop trigger "]) {
        baseText = @"Stop: ";
        paramText = [[RCConfigManager sharedManager] displayNameForTrigger:[cmd substringFromIndex:13]];
    } else if ([lower hasPrefix:@"delay "]) {
        baseText = @"Wait ";
        paramText = [RCConfigManager durationTextForCommandValue:[cmd substringFromIndex:6]];
    } else if ([lower hasPrefix:@"shortcut:"]) {
        baseText = @"Shortcut: ";
        paramText = [RCConfigManager shortcutNameForAction:cmd silent:NULL input:NULL];
    } else if ([lower hasPrefix:@"uiopen "]) {
        baseText = @"Open ";
        NSString *bundleId = [cmd substringFromIndex:7];
        NSString *appName = bundleId;
        Class proxyClass = NSClassFromString(@"LSApplicationProxy");
        if (proxyClass) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
            id proxy = [proxyClass performSelector:@selector(applicationProxyForIdentifier:) withObject:bundleId];
            if (proxy) {
                NSString *name = [proxy performSelector:@selector(localizedName)];
                if (name.length > 0) {
                    appName = name;
                }
            }
#pragma clang diagnostic pop
        }
        paramText = appName;
    } else if ([lower isEqualToString:@"kill current"] || [lower isEqualToString:@"kill front"] ||
               [lower isEqualToString:@"kill foreground"] || [lower isEqualToString:@"kill current app"] ||
               [lower isEqualToString:@"kill front app"]) {
        // Runtime-resolved target, not a bundle ID: plain label, no accent
        return [[NSAttributedString alloc] initWithString:@"Kill Current App" attributes:@{
            NSFontAttributeName: [UIFont systemFontOfSize:17 weight:UIFontWeightMedium],
            NSForegroundColorAttributeName: [UIColor labelColor]
        }];
    } else if ([lower hasPrefix:@"kill "]) {
        baseText = @"Kill ";
        NSString *bundleId = [cmd substringFromIndex:5];
        NSString *appName = bundleId;
        Class proxyClass = NSClassFromString(@"LSApplicationProxy");
        if (proxyClass) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
            id proxy = [proxyClass performSelector:@selector(applicationProxyForIdentifier:) withObject:bundleId];
            if (proxy) {
                NSString *name = [proxy performSelector:@selector(localizedName)];
                if (name.length > 0) {
                    appName = name;
                }
            }
#pragma clang diagnostic pop
        }
        paramText = appName;
    } else if ([lower hasPrefix:@"airplay connect "]) {
        baseText = @"AirPlay Connect ";
        paramText = [cmd substringFromIndex:16];
    } else if ([lower hasPrefix:@"bt connect "] || [lower hasPrefix:@"bluetooth connect "]) {
        baseText = @"Connect ";
        paramText = [cmd substringFromIndex:[lower hasPrefix:@"bt connect "] ? 11 : 18];
    } else if ([lower hasPrefix:@"bt disconnect "] || [lower hasPrefix:@"bluetooth disconnect "]) {
        baseText = @"Disconnect ";
        paramText = [cmd substringFromIndex:[lower hasPrefix:@"bt disconnect "] ? 14 : 21];
    } else if ([RCSettingsPages pageNameInCommand:cmd]) {
        NSString *page = [RCSettingsPages pageNameInCommand:cmd];
        baseText = @"Open Settings: ";
        paramText = [RCSettingsPages pageNamed:page][@"name"] ?: page;
    } else if ([lower hasPrefix:@"focus on "]) {
        baseText = @"Turn On ";
        paramText = RCFocusTitle([cmd substringFromIndex:9]);
    } else if ([lower hasPrefix:@"focus toggle "]) {
        baseText = @"Toggle ";
        paramText = RCFocusTitle([cmd substringFromIndex:13]);
    } else if ([lower hasPrefix:@"toast "]) {
        baseText = @"Notification Banner ";
        NSString *argString = [cmd substringFromIndex:6];
        NSString *firstArg = nil;
        if ([argString hasPrefix:@"\""]) {
            NSRange nextQuote = [argString rangeOfString:@"\"" options:0 range:NSMakeRange(1, argString.length - 1)];
            if (nextQuote.location != NSNotFound) {
                firstArg = [argString substringWithRange:NSMakeRange(1, nextQuote.location - 1)];
            } else {
                firstArg = [argString substringFromIndex:1];
            }
        } else {
            NSRange firstSpace = [argString rangeOfString:@" "];
            if (firstSpace.location != NSNotFound) {
                firstArg = [argString substringToIndex:firstSpace.location];
            } else {
                firstArg = argString;
            }
        }
        paramText = firstArg;
    } else if ([RCHapticPattern isHapticCommand:cmd]) {
        baseText = @"Haptic Feedback ";
        paramText = [RCHapticPattern displayName:[RCHapticPattern patternForCommand:cmd]];
    } else if ([RCClearNotificationsCommand isClearCommand:cmd]) {
        RCClearNotificationsCommand *clearCmd = [RCClearNotificationsCommand commandWithString:cmd];
        baseText = @"Clear Notifications ";
        paramText = [clearCmd actionAccentTextWithResolver:^NSString *(NSString *bundleId) {
            return [[RCConfigManager sharedManager] nameForBundleId:bundleId];
        }];
    } else if ([RCToneCommand isToneCommand:cmd]) {
        RCToneCommand *toneCmd = [RCToneCommand commandWithString:cmd];
        if (toneCmd) {
            NSString *accent = [toneCmd actionAccentText];
            baseText = accent.length > 0 ? [NSString stringWithFormat:@"%@ ", toneCmd.actionTitle] : toneCmd.actionTitle;
            paramText = accent;
        }
    } else if ([RCAppNotificationsCommand isAppNotificationsCommand:cmd]) {
        RCAppNotificationsCommand *anCmd = [RCAppNotificationsCommand commandWithString:cmd];
        if (anCmd) {
            baseText = [NSString stringWithFormat:@"%@ ", anCmd.actionTitle];
            paramText = [anCmd actionAccentTextWithResolver:^NSString *(NSString *bundleId) {
                return [[RCConfigManager sharedManager] nameForBundleId:bundleId];
            }];
        }
    } else if ([RCTimerCommand isTimerCommand:cmd]) {
        RCTimerCommand *timerCmd = [RCTimerCommand commandWithString:cmd];
        NSString *accent = [timerCmd actionAccentText];
        if (accent.length > 0) {
            baseText = [NSString stringWithFormat:@"%@ ", timerCmd.actionTitle];
            paramText = accent;
        }
    } else if ([lower hasPrefix:@"safari clear-history "] || [lower hasPrefix:@"safari clear history "]) {
        NSString *range = [[lower substringFromIndex:21] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        baseText = @"Safari: Clear History ";
        if ([range isEqualToString:@"last-hour"] || [range isEqualToString:@"last hour"] || [range isEqualToString:@"hour"] || [range isEqualToString:@"1h"]) {
            paramText = @"(Last Hour)";
        } else if ([range isEqualToString:@"today"]) {
            paramText = @"(Today)";
        } else if ([range isEqualToString:@"today-and-yesterday"] || [range isEqualToString:@"today and yesterday"] || [range isEqualToString:@"yesterday"]) {
            paramText = @"(Today and Yesterday)";
        } else {
            paramText = @"(All Time)";
        }
    } else if ([lower hasPrefix:@"notify "]) {
        baseText = @"Notification ";
        paramText = [RCNotifyCommand commandWithString:cmd].title;
    } else if ([lower hasPrefix:@"watch face "]) {
        NSString *val = [[cmd substringFromIndex:11] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        NSString *lowVal = [val lowercaseString];
        if (![lowVal isEqualToString:@"next"] && ![lowVal isEqualToString:@"prev"] && ![lowVal isEqualToString:@"previous"]) {
            NSRange hash = [val rangeOfString:@" # "];
            if (hash.location != NSNotFound) val = [val substringFromIndex:NSMaxRange(hash)];
            if (val.length) {
                baseText = @"Watch Face ";
                paramText = val;
            }
        }
    } else if ([lower isEqualToString:@"unlock"] || [lower hasPrefix:@"unlock "]) {
        // Without a passcode (or with "saved" and none saved) it wakes the screen to the passcode screen
        baseText = @"Unlock Device ";
        paramText = [RCConfigManager commandUnlocksWithPasscode:cmd] ? @"(Saved Passcode)" : @"(Ask for Passcode)";
    } else if ([lower isEqualToString:@"lock-toggle"] || [lower isEqualToString:@"lock toggle"] ||
               [lower hasPrefix:@"lock-toggle "] || [lower hasPrefix:@"lock toggle "]) {
        baseText = @"Lock Toggle ";
        paramText = [RCConfigManager commandUnlocksWithPasscode:cmd] ? @"(Saved Passcode)" : @"(Ask for Passcode)";
    }
    
    if (baseText && paramText) {
        NSString *fullText = [NSString stringWithFormat:@"%@%@", baseText, paramText];
        NSMutableAttributedString *attrStr = [[NSMutableAttributedString alloc] initWithString:fullText];
        NSRange baseRange = NSMakeRange(0, baseText.length);
        NSRange paramRange = NSMakeRange(baseText.length, paramText.length);
        
        [attrStr addAttribute:NSFontAttributeName value:[UIFont systemFontOfSize:17 weight:UIFontWeightMedium] range:NSMakeRange(0, fullText.length)];
        [attrStr addAttribute:NSForegroundColorAttributeName value:[UIColor labelColor] range:baseRange];
        [attrStr addAttribute:NSForegroundColorAttributeName value:accentColor range:paramRange];
        return attrStr;
    }
    
    return nil;
}

- (NSString *)iconForCommand:(id)cmd {
    return [[RCConfigManager sharedManager] iconForCommand:cmd];
}

// What happens when the trigger fires again while its actions are still running (in a wait):
// "parallel" runs them again alongside, "restart" stops the run that's going and starts over,
// "single" ignores the new firing
- (NSString *)runMode {
    NSString *mode = [[RCConfigManager sharedManager] triggerDataForKey:_triggerKey][@"mode"];
    return [mode isKindOfClass:[NSString class]] ? mode : @"parallel";
}

- (void)setRunMode:(NSString *)mode {
    RCConfigManager *config = [RCConfigManager sharedManager];
    NSMutableDictionary *data = [[config triggerDataForKey:_triggerKey] mutableCopy] ?: [NSMutableDictionary dictionary];
    if ([mode isEqualToString:@"parallel"]) [data removeObjectForKey:@"mode"]; else data[@"mode"] = mode;
    [config updateTrigger:_triggerKey withData:data];
    self.moreButton.menu = [self moreMenu];
    [self.tableView reloadData];
}

- (void)setKeepsDefaultAction:(BOOL)keep {
    RCConfigManager *config = [RCConfigManager sharedManager];
    NSMutableDictionary *data = [[config triggerDataForKey:_triggerKey] mutableCopy] ?: [NSMutableDictionary dictionary];
    // Find My Sound keeps its sound unless switched off, so off is the one written down
    if ([_triggerKey isEqualToString:@"trigger_device_findmy_sound"]) {
        if (keep) [data removeObjectForKey:@"keepDefault"]; else data[@"keepDefault"] = @NO;
    } else if (keep) data[@"keepDefault"] = @YES; else [data removeObjectForKey:@"keepDefault"];
    [config updateTrigger:_triggerKey withData:data];
    self.moreButton.menu = [self moreMenu];
}

- (void)showHapticPatterns {
    RCHapticPatternViewController *picker = [[RCHapticPatternViewController alloc] initWithPattern:[[RCConfigManager sharedManager] hapticPatternForTrigger:self.triggerKey] allowsNone:YES];
    __weak typeof(self) weakSelf = self;
    picker.onPick = ^(NSString *pattern) {
        [[RCConfigManager sharedManager] setHapticPattern:pattern forTrigger:weakSelf.triggerKey];
        weakSelf.moreButton.menu = [weakSelf moreMenu];
    };
    [self.navigationController pushViewController:picker animated:YES];
}

// What a Bottom Swipe Up does on the lock screen: nothing stored (iOS's swipe, which unlocks),
// "runAndUnlock", or "run" in place of it
- (void)setOnLockScreen:(NSString *)mode {
    RCConfigManager *config = [RCConfigManager sharedManager];
    NSMutableDictionary *data = [[config triggerDataForKey:_triggerKey] mutableCopy] ?: [NSMutableDictionary dictionary];
    if (mode) data[@"onLockScreen"] = mode; else [data removeObjectForKey:@"onLockScreen"];
    [config updateTrigger:_triggerKey withData:data];
    self.moreButton.menu = [self moreMenu];
}

// Run Only takes a swipe people unlock with, so it asks first
- (void)warnBeforeRunOnlyOnLockScreen {
    NSString *text = [RCConfigManager hasHomeButton]
        ? @"On the Lock Screen, this swipe will run the trigger and won't open Control Center."
        : @"On the Lock Screen, this swipe will run the trigger and won't unlock. Swipe up from another part of the bottom edge to unlock. With all three set to Run Only, the center still unlocks.";
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Run Only on Lock Screen" message:text preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Turn On" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) { [self setOnLockScreen:@"run"]; }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (BOOL)isToastsEnabledForTrigger {
    return [[RCConfigManager sharedManager] isToastsEnabledForTrigger:_triggerKey];
}

- (void)setToastsEnabledForTrigger:(BOOL)enabled {
    [[RCConfigManager sharedManager] setToastsEnabled:enabled forTrigger:_triggerKey];
    self.moreButton.menu = [self moreMenu];
    [self.tableView reloadData];
}

- (void)presentWhenTriggeredAgainPicker {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"When Triggered Again"
        message:@"Choose what happens if this trigger fires while its actions are still running."
        preferredStyle:UIAlertControllerStyleActionSheet];
    NSString *current = [self runMode];
    NSArray *choices = @[
        @[@"parallel", @"Run Alongside"],
        @[@"restart", @"Restart"],
        @[@"single", @"Ignore"]
    ];
    __weak typeof(self) weakSelf = self;
    for (NSArray *choice in choices) {
        BOOL isCurrent = [choice[0] isEqualToString:current];
        NSString *title = isCurrent ? [NSString stringWithFormat:@"%@ \u2713", choice[1]] : choice[1];
        [sheet addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            [weakSelf setRunMode:choice[0]];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.barButtonItem = self.moreButton ?: self.navigationItem.rightBarButtonItems.firstObject;
    [self presentViewController:sheet animated:YES completion:nil];
}

// A trigger with a loop restarts when it fires again (instead of running a second copy alongside),
// unless When Triggered Again was already chosen
- (void)defaultToRestartForLoop {
    if ([[RCConfigManager sharedManager] triggerDataForKey:_triggerKey][@"mode"]) return;
    [self setRunMode:@"restart"];
}

#pragma mark - Authenticate

// Authenticate's editor: the text under the prompt, its time limit, and whether the passcode can
// stand in for Face ID or Touch ID. index: the step's row, or NSNotFound to add one.
- (void)presentAuthenticateEditorForIndex:(NSInteger)index {
    BOOL editing = index != NSNotFound && index >= 0 && index < (NSInteger)self.actions.count && [RCConfigManager isAuthenticateStep:self.actions[index]];
    NSDictionary *current = editing ? self.actions[index] : [RCConfigManager authenticateStep];
    NSString *biometry = [RCConfigManager biometryName];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Authenticate"
        message:[NSString stringWithFormat:@"Asks for %@ before the next actions run. A cancel, a failed check or no answer in time ends the run.", biometry]
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"Text Shown (Optional)";
        field.text = [current[@"reason"] description];
        field.autocapitalizationType = UITextAutocapitalizationTypeSentences;
    }];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"Time Limit in Seconds (30)";
        field.keyboardType = UIKeyboardTypeNumberPad;
        if (current[@"timeout"]) field.text = [current[@"timeout"] description];
    }];
    __weak typeof(self) weakSelf = self;
    __weak UIAlertController *weakAlert = alert;
    void (^save)(BOOL) = ^(BOOL passcode) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        NSMutableDictionary *step = [current mutableCopy];
        step[@"type"] = @"authenticate";
        NSString *reason = [weakAlert.textFields[0].text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (reason.length) step[@"reason"] = reason; else [step removeObjectForKey:@"reason"];
        NSString *limit = [weakAlert.textFields[1].text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (limit.length) step[@"timeout"] = @(MIN(MAX(limit.integerValue, 0), 3600)); else [step removeObjectForKey:@"timeout"];
        if (passcode) [step removeObjectForKey:@"passcode"]; else step[@"passcode"] = @NO;
        if (editing) self.actions[index] = step; else [self.actions addObject:step];
        [self saveActions];
        [self.tableView reloadData];
    };
    BOOL passcodeNow = current[@"passcode"] ? [current[@"passcode"] boolValue] : YES;
    UIAlertAction *withPasscode = [UIAlertAction actionWithTitle:[NSString stringWithFormat:@"%@ or Passcode", biometry] style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) { save(YES); }];
    UIAlertAction *alone = [UIAlertAction actionWithTitle:[NSString stringWithFormat:@"%@ Only", biometry] style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) { save(NO); }];
    [alert addAction:withPasscode];
    [alert addAction:alone];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    alert.preferredAction = passcodeNow ? withPasscode : alone;
    [self presentViewController:alert animated:YES completion:nil];
}

// Require Face ID / Touch ID: an Authenticate step first in the list. Switching it on adds one
// with the usual settings; off takes away the one at the top.
- (BOOL)requiresAuthentication {
    return self.actions.count && [RCConfigManager isAuthenticateStep:self.actions.firstObject];
}

- (void)setRequiresAuthentication:(BOOL)require {
    if (require == [self requiresAuthentication]) return;
    if (require) [self.actions insertObject:[RCConfigManager authenticateStep] atIndex:0];
    else [self.actions removeObjectAtIndex:0];
    [self saveActions];
    [self.tableView reloadData];
}

- (UIMenu *)moreMenu {
    __weak typeof(self) weakSelf = self;
    NSString *current = [self runMode];
    NSString *currentTitle = @"Run Alongside";
    if ([current isEqualToString:@"restart"]) {
        currentTitle = @"Restart";
    } else if ([current isEqualToString:@"single"]) {
        currentTitle = @"Ignore";
    }

    NSString *displayTitle = [NSString stringWithFormat:@"When Triggered: %@", currentTitle];
    UIAction *whenFiredAction = [UIAction actionWithTitle:displayTitle image:[UIImage systemImageNamed:@"repeat"] identifier:nil handler:^(__kindof UIAction *a) {
        [weakSelf presentWhenTriggeredAgainPicker];
    }];
    if (@available(iOS 15.0, *)) {
        whenFiredAction.title = @"When Triggered Again";
        whenFiredAction.subtitle = currentTitle;
    }

    NSMutableArray *menuActions = [NSMutableArray arrayWithObject:whenFiredAction];
    // As the swipe in the Triggers list. A rule has its own switch, and one without actions does nothing yet
    RCConfigManager *config = [RCConfigManager sharedManager];
    if (!RCTriggerIsRuleKey(self.triggerKey) && [config actionsForTrigger:self.triggerKey].count > 0) {
        BOOL off = [config isTriggerTurnedOff:self.triggerKey];
        [menuActions insertObject:[UIAction actionWithTitle:off ? @"Turn On" : @"Turn Off" image:[UIImage systemImageNamed:@"power"] identifier:nil handler:^(__unused UIAction *a) {
            if (!weakSelf) return;
            [[RCConfigManager sharedManager] setTriggerEnabled:off forTrigger:weakSelf.triggerKey];
            [weakSelf refreshMoreMenu];
        }] atIndex:0];
    }
    // Triggers that take over what iOS normally does can keep it as well: the ping sound, and with a
    // Home button the Accessibility Shortcut, App Switcher, Siri and screenshot, otherwise Siri, the
    // Accessibility Shortcut, a screenshot, Wallet and Reachability
    NSArray *keepsDefault = [RCConfigManager hasHomeButton]
        ? @[@"trigger_device_findmy_sound", @"trigger_watch_ping", @"trigger_watch_ping_hold", @"trigger_home_triple_click", @"trigger_home_double_click", @"trigger_home_hold", @"trigger_home_power"]
        : @[@"trigger_device_findmy_sound", @"trigger_watch_ping", @"trigger_watch_ping_hold", @"power_long_press", @"power_triple_click", @"power_volume_up", @"power_double_tap", @"trigger_bottom_swipe_down_left", @"trigger_bottom_swipe_down_center", @"trigger_bottom_swipe_down_right"];
    keepsDefault = [keepsDefault arrayByAddingObjectsFromArray:@[@"trigger_bottom_swipe_up_left", @"trigger_bottom_swipe_up_center", @"trigger_bottom_swipe_up_right"]]; // Home, unlocking, or Control Center with a Home button
    if ([keepsDefault containsObject:_triggerKey]) {
        id stored = [[RCConfigManager sharedManager] triggerDataForKey:_triggerKey][@"keepDefault"];
        BOOL keep = stored ? [stored boolValue] : [_triggerKey isEqualToString:@"trigger_device_findmy_sound"];
        UIAction *sound = [UIAction actionWithTitle:@"Keep Default Action" image:[UIImage systemImageNamed:@"arrow.uturn.backward.circle"] identifier:nil handler:^(__kindof UIAction *a) {
            [weakSelf setKeepsDefaultAction:!keep];
        }];
        sound.state = keep ? UIMenuElementStateOn : UIMenuElementStateOff;
        [menuActions addObject:sound];
    }
    if ([@[@"trigger_bottom_swipe_up_left", @"trigger_bottom_swipe_up_center", @"trigger_bottom_swipe_up_right"] containsObject:_triggerKey ?: @""]) {
        NSString *mode = [[RCConfigManager sharedManager] triggerDataForKey:_triggerKey][@"onLockScreen"];
        BOOL home = [RCConfigManager hasHomeButton];
        UIAction *(^choice)(NSString *, NSString *) = ^UIAction *(NSString *title, NSString *value) {
            UIAction *action = [UIAction actionWithTitle:title image:nil identifier:nil handler:^(__kindof UIAction *a) {
                if ([value isEqualToString:@"run"] && ![mode isEqual:@"run"]) [weakSelf warnBeforeRunOnlyOnLockScreen];
                else [weakSelf setOnLockScreen:value];
            }];
            action.state = (value ? [value isEqual:mode] : ![@[@"run", @"runAndUnlock"] containsObject:mode ?: @""]) ? UIMenuElementStateOn : UIMenuElementStateOff;
            return action;
        };
        NSArray<UIAction *> *choices = @[choice(home ? @"Open Control Center" : @"Unlock", nil),
                                         choice(home ? @"Run and Open Control Center" : @"Run and Unlock", @"runAndUnlock"), choice(@"Run Only", @"run")];
        UIMenu *lockScreen = [UIMenu menuWithTitle:@"On Lock Screen" image:[UIImage systemImageNamed:@"lock"] identifier:nil options:0 children:choices];
        if (@available(iOS 15.0, *)) for (UIAction *action in choices) if (action.state == UIMenuElementStateOn) lockScreen.subtitle = action.title;
        [menuActions addObject:lockScreen];
    }
    // A rule has no haptic of its own: the trigger it watches already gives the feedback
    BOOL isRule = RCTriggerIsRuleKey(self.triggerKey);
    if (!isRule) {
        NSString *pattern = [[RCConfigManager sharedManager] hapticPatternForTrigger:self.triggerKey];
        UIImage *hapticImg = [UIImage systemImageNamed:@"iphone.radiowaves.left.and.right"] ?: [UIImage systemImageNamed:@"waveform"];
        NSString *patternName = [RCHapticPattern displayName:pattern];
        UIAction *hapticAction = [UIAction actionWithTitle:[@"Haptic Feedback: " stringByAppendingString:patternName] image:hapticImg identifier:nil handler:^(__kindof UIAction *a) {
            [weakSelf showHapticPatterns];
        }];
        if (@available(iOS 15.0, *)) {
            hapticAction.title = @"Haptic Feedback";
            hapticAction.subtitle = patternName;
        }
        [menuActions addObject:hapticAction];
    }

    BOOL toastsOn = [self isToastsEnabledForTrigger];
    UIImage *toastImg = [UIImage systemImageNamed:@"text.bubble"] ?: [UIImage systemImageNamed:@"capsule"];
    UIAction *toastAction = [UIAction actionWithTitle:@"Notification Banners" image:toastImg identifier:nil handler:^(__kindof UIAction *a) {
        [weakSelf setToastsEnabledForTrigger:!toastsOn];
    }];
    toastAction.state = toastsOn ? UIMenuElementStateOn : UIMenuElementStateOff;
    [menuActions addObject:toastAction];

    BOOL requireOn = [self requiresAuthentication];
    UIAction *requireAction = [UIAction actionWithTitle:[@"Require " stringByAppendingString:[RCConfigManager biometryName]]
        image:[UIImage systemImageNamed:[RCConfigManager hasHomeButton] ? @"touchid" : @"faceid"] identifier:nil handler:^(__kindof UIAction *a) {
        [weakSelf setRequiresAuthentication:!requireOn];
    }];
    requireAction.state = requireOn ? UIMenuElementStateOn : UIMenuElementStateOff;
    [menuActions addObject:requireAction];

    // Settings that are about this kind of trigger, right here
    NSArray *shortcuts = [self settingsShortcutsForTrigger];
    if (shortcuts.count) [menuActions addObject:[UIMenu menuWithTitle:@"" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:shortcuts]];

    [menuActions addObject:[UIAction actionWithTitle:@"Run History" image:[UIImage systemImageNamed:@"clock.arrow.circlepath"] identifier:nil handler:^(__unused UIAction *a) {
        [weakSelf.navigationController pushViewController:[[RCRunHistoryViewController alloc] initWithTriggerKey:weakSelf.triggerKey] animated:YES];
    }]];
    [menuActions addObject:[UIAction actionWithTitle:@"Import Actions" image:[UIImage systemImageNamed:@"square.and.arrow.down"] identifier:nil handler:^(__kindof UIAction *a) {
        [weakSelf importActions];
    }]];
    [menuActions addObject:[UIAction actionWithTitle:@"Export Actions" image:[UIImage systemImageNamed:@"square.and.arrow.up"] identifier:nil handler:^(__kindof UIAction *a) {
        [weakSelf exportActions];
    }]];
    [self rc_addActionsSectionToMenuItems:menuActions]; // Select Actions, Paste, Import, Export
    UIAction *clearAction = [UIAction actionWithTitle:@"Clear All Actions" image:[UIImage systemImageNamed:@"trash"] identifier:nil handler:^(__kindof UIAction *a) {
        [weakSelf clearAllActions];
    }];
    clearAction.attributes = UIMenuElementAttributesDestructive;
    [menuActions addObject:clearAction];
    // The trigger itself, once it's saved (asks first, like Clear All Actions)
    if ([[[RCConfigManager sharedManager] triggerDataForKey:self.triggerKey] isKindOfClass:[NSDictionary class]]) {
        UIAction *deleteTrigger = [UIAction actionWithTitle:(isRule ? @"Delete Rule" : @"Delete Trigger") image:[UIImage systemImageNamed:@"trash.fill"] identifier:nil handler:^(__kindof UIAction *a) {
            [weakSelf confirmDeleteTrigger];
        }];
        deleteTrigger.attributes = UIMenuElementAttributesDestructive;
        [menuActions addObject:deleteTrigger];
    }
    // A letter on its icon, as NFC tags and other created triggers have one (first in the menu, after Rename).
    // Rules aren't triggers on any screen, so they have no letter tag.
    if (!isRule) {
        NSString *tag = [[RCConfigManager sharedManager] letterTagForTrigger:self.triggerKey];
        UIAction *tagAction = [UIAction actionWithTitle:@"Letter Tag" image:[UIImage systemImageNamed:@"tag"] identifier:nil handler:^(__kindof UIAction *a) {
            [weakSelf editLetterTag];
        }];
        if (@available(iOS 15.0, *)) tagAction.subtitle = tag;
        [menuActions insertObject:tagAction atIndex:0];
    }
    // A name of the user's own, or back to the default (first in the menu)
    if ([RCConfigManager canRenameTrigger:self.triggerKey]) {
        [menuActions insertObject:[UIAction actionWithTitle:@"Rename" image:[UIImage systemImageNamed:@"pencil"] identifier:nil handler:^(__kindof UIAction *a) {
            [weakSelf renameTrigger];
        }] atIndex:0];
    }
    return [UIMenu menuWithTitle:@"" children:menuActions];
}

// The More menu's settings for this trigger: its Excluded Apps, and for a swipe, button or NFC
// trigger the settings of that kind (Adjust on Screen, Button Timing, NFC Scanning), so they don't
// need a trip to Settings
- (void)refreshMoreMenu {
    self.moreButton.menu = [self moreMenu];
}

- (NSArray<UIMenuElement *> *)settingsShortcutsForTrigger {
    __weak typeof(self) weakSelf = self;
    NSString *key = self.triggerKey;
    RCConfigManager *cm = [RCConfigManager sharedManager];
    NSMutableArray *items = [NSMutableArray array];

    // Excluded Apps: once the trigger is saved (a new one has nothing to keep them on yet)
    if (RCTriggerSupportsAppExclusions(key) && [[cm triggerDataForKey:key] isKindOfClass:[NSDictionary class]]) {
        NSUInteger count = [cm excludedAppsForTrigger:key].count;
        UIAction *excluded = [UIAction actionWithTitle:@"Excluded Apps" image:[UIImage systemImageNamed:@"nosign"] identifier:nil handler:^(__unused UIAction *a) {
            [weakSelf chooseExcludedApps];
        }];
        if (count) {
            NSString *detail = [NSString stringWithFormat:@"%lu %@", (unsigned long)count, count == 1 ? @"app" : @"apps"];
            if (@available(iOS 15.0, *)) excluded.subtitle = detail;
            else excluded.title = [NSString stringWithFormat:@"Excluded Apps: %@", detail];
        }
        [items addObject:excluded];
    }

    // A gesture's finger count or position on a bar. Changing it carries the whole trigger, so it
    // lives here and the New Trigger menu never needs a row per version.
    if (RCTriggerVariantKeys(key) && [[cm triggerDataForKey:key] isKindOfClass:[NSDictionary class]]) {
        BOOL fingers = RCMultiFingerParseKey(key, NULL, NULL);
        [items addObject:[UIMenu menuWithTitle:fingers ? @"Fingers" : @"Position"
                                         image:[UIImage systemImageNamed:fingers ? @"hand.point.up.left.fill" : @"rectangle.split.3x1"]
                                    identifier:nil
                                       options:0
                                      children:[self variantChoices]]];
    }

    BOOL swipe = [key hasPrefix:@"trigger_statusbar_"] || [key hasPrefix:@"trigger_edge_"] || [key hasPrefix:@"trigger_bottombar_"] || [key hasPrefix:@"trigger_bottom_swipe_up_"];
    if (swipe) {
        [items addObject:[UIAction actionWithTitle:@"Adjust Zones" image:[UIImage systemImageNamed:@"hand.point.up.left.fill"] identifier:nil handler:^(__unused UIAction *a) {
            notify_post("com.pizzaman.rc.swipe_zones.show"); // SpringBoard draws it over every app
        }]];
    }
    BOOL button = [key hasPrefix:@"volume_"] || [key hasPrefix:@"power_"] || [key hasPrefix:@"trigger_home_"];
    if (button) {
        [items addObject:[UIAction actionWithTitle:@"Button Timing" image:[UIImage systemImageNamed:@"timer"] identifier:nil handler:^(__unused UIAction *a) {
            [weakSelf.navigationController pushViewController:[RCSettingsPageViewController viewControllerForPage:RCSettingsPageButtons highlightRowID:nil] animated:YES];
        }]];
    }
    if ([key hasPrefix:@"nfc_"]) {
        BOOL on = cm.nfcEnabled;
        UIAction *nfc = [UIAction actionWithTitle:@"NFC Scanning" image:[UIImage systemImageNamed:@"wave.3.right"] identifier:nil handler:^(__unused UIAction *a) {
            [RCConfigManager sharedManager].nfcEnabled = !on;
            [weakSelf refreshMoreMenu];
        }];
        nfc.state = on ? UIMenuElementStateOn : UIMenuElementStateOff;
        [items addObject:nfc];
    }
    return items;
}

// Every version of this trigger's gesture, the current one checked
- (NSArray<UIMenuElement *> *)variantChoices {
    __weak typeof(self) weakSelf = self;
    NSMutableArray<UIMenuElement *> *choices = [NSMutableArray array];
    for (NSString *key in RCTriggerVariantKeys(self.triggerKey)) {
        UIAction *choice = [UIAction actionWithTitle:RCTriggerVariantTitle(key)
                                               image:nil
                                          identifier:nil
                                             handler:^(__unused UIAction *a) {
            [weakSelf changeToVariant:key];
        }];
        choice.state = [key isEqualToString:self.triggerKey] ? UIMenuElementStateOn : UIMenuElementStateOff;
        [choices addObject:choice];
    }
    return choices;
}

- (void)refreshVariantButton {
    if (!self.variantButton || !RCTriggerVariantKeys(self.triggerKey)) return;
    BOOL fingers = RCMultiFingerParseKey(self.triggerKey, NULL, NULL);
    RCBarKind kind;
    NSString *question = RCBarParseKey(self.triggerKey, &kind, NULL) ? [NSString stringWithFormat:@"Where on the %@?", RCBarName(kind)] : @"How Many Fingers?";
    self.variantButton.menu = [UIMenu menuWithTitle:question children:[self variantChoices]];
    self.variantButton.accessibilityLabel = fingers ? @"Fingers" : @"Position";
    self.variantButton.accessibilityValue = RCTriggerVariantTitle(self.triggerKey);
}

// Move the trigger to another finger count or position. The whole entry moves (actions, name,
// letter tag, excluded apps, run history), and whatever uses the trigger follows it.
- (void)changeToVariant:(NSString *)target {
    RCConfigManager *cm = [RCConfigManager sharedManager];
    NSString *oldKey = self.triggerKey;
    NSString *newKey = [cm moveTrigger:oldKey toKey:target];
    if (!newKey) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Already Added"
                                                                       message:[NSString stringWithFormat:@"%@ already exists. Open it instead?", [cm defaultNameForTrigger:target]]
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
        [alert addAction:[UIAlertAction actionWithTitle:@"Open" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            if (!self.navigationController) return;
            [self.navigationController pushViewController:[[RCActionsViewController alloc] initWithTriggerKey:target] animated:YES];
        }]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    if ([newKey isEqualToString:oldKey]) return;
    self.triggerKey = newKey;
    [self refreshTitle];
    [self refreshVariantButton];
    [self refreshMoreMenu];
    [self.tableView reloadData];
}

- (void)chooseExcludedApps {
    RCConfigManager *cm = [RCConfigManager sharedManager];
    NSString *key = self.triggerKey;
    RCAppPickerViewController *picker = [[RCAppPickerViewController alloc] init];
    picker.title = @"Excluded Apps";
    picker.allowsMultipleApps = YES;
    picker.allowsEmptySelection = YES;
    picker.selectedBundleIds = [cm excludedAppsForTrigger:key];
    __weak typeof(self) weakSelf = self;
    picker.onAppsSelected = ^(NSArray<NSString *> *names, NSArray<NSString *> *bundleIDs) {
        [[RCConfigManager sharedManager] setExcludedApps:bundleIDs forTrigger:key];
        [weakSelf refreshMoreMenu];
    };
    [self.navigationController pushViewController:picker animated:YES];
}

// Picks a trigger for a "stop trigger" action (current: the one it names now, or nil); done gets
// its key
- (void)pickTriggerToStop:(NSString *)current done:(void (^)(NSString *key))done {
    RCTriggerPickerViewController *picker = [[RCTriggerPickerViewController alloc] initWithTitle:@"Stop Trigger" excludingTrigger:_triggerKey];
    picker.currentKey = current;
    picker.footerText = @"Stops that trigger's actions while they're still running, such as during a delay.";
    __weak RCTriggerPickerViewController *weakPicker = picker;
    picker.onSelected = ^(NSString *key) {
        // Closed by the screen that opened it: while searching, the picker itself is presenting the
        // search field, so asking the picker would close only that and leave the list open
        UIViewController *opener = weakPicker.navigationController.presentingViewController;
        [opener dismissViewControllerAnimated:YES completion:^{ done(key); }];
    };
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:picker];
    [self presentViewController:nav animated:YES completion:nil];
}

- (instancetype)initWithTriggerKey:(NSString *)triggerKey followingRun:(NSString *)runID {
    self = [self initWithTriggerKey:triggerKey];
    if (self) _debugRunID = [runID copy];
    return self;
}

- (instancetype)initWithTriggerKey:(NSString *)triggerKey {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) {
        _triggerKey = [triggerKey copy];
        _runningIndex = NSNotFound;
        _inlineEditorIndex = NSNotFound;
        _pendingInsertIndex = NSNotFound;
    }
    return self;
}

// Editors on screen following runs; the tweak sends step signals only while there's one
static NSInteger g_runWatchers = 0;

static void RCSetRunWatching(BOOL watching) {
    g_runWatchers = MAX(0, g_runWatchers + (watching ? 1 : -1));
    static int token = NOTIFY_TOKEN_INVALID;
    if (token == NOTIFY_TOKEN_INVALID) notify_register_check("com.pizzaman.rc.run_watch", &token);
    if (token != NOTIFY_TOKEN_INVALID) notify_set_state(token, g_runWatchers > 0 ? 1 : 0);
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    // Back from an editor: if it closed without saving, put the Remote RC wrapper back
    if (!self.presentedViewController &&
        (!self.navigationController || self.navigationController.topViewController == self)) {
        [self finishPendingRemoteEdit];
    }
    [self startRunWatch];
    // Labels for actions using the saved passcode depend on whether one is saved
    BOOL wasSaved = [RCConfigManager unlockPasscodeSaved];
    __weak typeof(self) weakSelf = self;
    [RCConfigManager checkUnlockPasscodeSaved:^(BOOL saved) {
        if (saved != wasSaved) [weakSelf.tableView reloadData];
    }];
    [self refreshTitle];
    [self updatePasteButton];
    [self updateUndoButtons];
}

// The name can change while this screen is open: a trigger's editor (Edit Schedule) saves it and
// comes back here, and a schedule's name follows its time. The title is read again from the config.
- (void)refreshTitle {
    NSString *name = [[RCConfigManager sharedManager] displayNameForTrigger:self.triggerKey];
    if (!name.length || [name isEqualToString:self.title]) return;
    self.title = name;
    // The NFC tag's tappable title, or the wrapped title above the actions
    if ([self.navigationItem.titleView isKindOfClass:[UILabel class]]) {
        ((UILabel *)self.navigationItem.titleView).text = name;
        [self.navigationItem.titleView sizeToFit];
    }
    [self updateWrappedTitle];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (self.picksSingleAction && !self.openedPicker) {
        self.openedPicker = YES;
        [self addAction];
    }
    NSNumber *reveal = self.revealActionIndex;
    self.revealActionIndex = nil;
    NSInteger row = reveal.integerValue;
    if (!reveal || row < 0 || row >= (NSInteger)self.actions.count || row >= [self.tableView numberOfRowsInSection:0]) return;
    NSIndexPath *path = [NSIndexPath indexPathForRow:row inSection:0];
    [self.tableView scrollToRowAtIndexPath:path atScrollPosition:UITableViewScrollPositionMiddle animated:YES];
    [self.tableView selectRowAtIndexPath:path animated:YES scrollPosition:UITableViewScrollPositionNone];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self.tableView deselectRowAtIndexPath:path animated:YES];
    });
}

// A Notification Tap or button trigger's notification: the Notification action (and button) it's
// linked to, or nil
- (NSDictionary *)linkedNotificationEntry {
    if (![self.triggerKey hasPrefix:@"notiftap_"] && ![self.triggerKey hasPrefix:@"notifbtn_"]) return nil;
    return [[RCConfigManager sharedManager] notificationEntryForTriggerKey:self.triggerKey];
}

// The row at the top of a Notification Tap trigger: its notification and where it is
- (UIView *)linkedNotificationViewAt:(CGFloat)y width:(CGFloat)width {
    NSDictionary *entry = [self linkedNotificationEntry];
    UIControl *row = [[UIControl alloc] initWithFrame:CGRectMake(20.0, y, width, 56.0)];
    row.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    row.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    row.layer.cornerRadius = 10.0;
    row.accessibilityTraits = UIAccessibilityTraitButton;
    [row addTarget:self action:@selector(openLinkedNotification) forControlEvents:UIControlEventTouchUpInside];

    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:entry ? @"bell.badge.fill" : @"bell.slash"]];
    icon.tintColor = [UIColor secondaryLabelColor];
    icon.contentMode = UIViewContentModeScaleAspectFit;
    icon.frame = CGRectMake(14.0, 18.0, 22.0, 20.0);
    [row addSubview:icon];
    UIImageView *chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]];
    chevron.tintColor = [UIColor tertiaryLabelColor];
    chevron.contentMode = UIViewContentModeScaleAspectFit;
    chevron.frame = CGRectMake(width - 26.0, 20.0, 12.0, 16.0);
    chevron.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    [row addSubview:chevron];

    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(48.0, 9.0, width - 84.0, 21.0)];
    title.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    title.font = [UIFont systemFontOfSize:17];
    title.textColor = [UIColor labelColor];
    UILabel *detail = [[UILabel alloc] initWithFrame:CGRectMake(48.0, 30.0, width - 84.0, 18.0)];
    detail.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    detail.font = [UIFont systemFontOfSize:13];
    detail.textColor = [UIColor secondaryLabelColor];
    BOOL isButton = [self.triggerKey hasPrefix:@"notifbtn_"];
    if (entry) {
        NSString *name = [entry[@"title"] length] ? entry[@"title"] : @"Notification";
        title.text = isButton ? [NSString stringWithFormat:@"%@ › %@", name, entry[@"buttonTitle"]] : name;
        detail.text = [@"In " stringByAppendingString:[[RCConfigManager sharedManager] displayNameForTrigger:entry[@"trigger"]]];
    } else {
        title.text = isButton ? @"No Button" : @"No Notification";
        detail.text = isButton ? @"Its notification button was deleted. Choose another." : @"Its Notification action was deleted. Choose another.";
    }
    [row addSubview:title];
    [row addSubview:detail];
    row.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", title.text, detail.text];
    row.isAccessibilityElement = YES;
    return row;
}

// Opens the trigger with the linked Notification action and shows it; without one, the picker
- (void)openLinkedNotification {
    NSDictionary *entry = [self linkedNotificationEntry];
    if (!entry) {
        [self editTriggerSettings];
        return;
    }
    RCActionsViewController *vc = [[RCActionsViewController alloc] initWithTriggerKey:entry[@"trigger"]];
    vc.revealActionIndex = entry[@"index"];
    [self.navigationController pushViewController:vc animated:YES];
}

// Split View: the pane's chrome (inline title, no back chevron); back on the list's stack the
// screen keeps its own
- (void)setEmbeddedInSplit:(BOOL)embeddedInSplit {
    if (embeddedInSplit == _embeddedInSplit) return;
    _embeddedInSplit = embeddedInSplit;
    if (!self.isViewLoaded) return;
    if (embeddedInSplit) {
        self.navigationItem.hidesBackButton = YES;
        self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    } else {
        self.navigationItem.hidesBackButton = NO;
        if (!self.titleInHeader) self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeAlways;
    }
    [self updateWrappedTitle];
}

// Split View: the pane is closing or replacing this screen, so an open value editor keeps
// what it shows before the screen is torn down
- (void)prepareToLeaveSplit {
    [self commitInlineRowEditor];
    [self.view endEditing:YES];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    // Going back to a large title, the bar takes its full height as soon as the swipe starts, and
    // in its own color it covered the top of this screen's wrapped name until the swipe ended. It's
    // see-through for the length of the swipe (the list behind it is the same color), then itself again.
    UINavigationBar *bar = self.navigationController.navigationBar;
    id<UIViewControllerTransitionCoordinator> coordinator = self.transitionCoordinator;
    if (self.titleInHeader && self.isMovingFromParentViewController && bar && coordinator) {
        UIColor *barColor = bar.backgroundColor;
        bar.backgroundColor = [UIColor clearColor];
        [coordinator animateAlongsideTransition:nil completion:^(id<UIViewControllerTransitionCoordinatorContext> context) {
            bar.backgroundColor = barColor;
        }];
    }
    // Leaving the screen with a value or title editor open keeps what it shows (a pane torn
    // down or replaced never sets isMovingFromParentViewController, so the pane commits too)
    if (self.isMovingFromParentViewController || self.isBeingDismissed || self.embeddedInSplit) {
        [self commitInlineRowEditor];
        if (self.titleTextView.isFirstResponder) [self.titleTextView resignFirstResponder];
    }
    [self stopRunWatch];
}

// In the background nothing is shown, so nothing is followed
- (void)appDidEnterBackground {
    [self stopRunWatch];
}

- (void)appWillEnterForeground {
    if (self.view.window) [self startRunWatch];
}

// Follow a run of this trigger: one when it starts or ends (runs_changed), each step (run_step),
// and once a second for the time
- (void)startRunWatch {
    if (self.runsToken) return;
    RCSetRunWatching(YES);
    __weak typeof(self) weakSelf = self;
    int token;
    if (notify_register_dispatch("com.pizzaman.rc.runs_changed", &token, dispatch_get_main_queue(), ^(int t) { [weakSelf pollRun]; }) == NOTIFY_STATUS_OK) {
        self.runsToken = token;
    }
    if (notify_register_dispatch("com.pizzaman.rc.run_step", &token, dispatch_get_main_queue(), ^(int t) { [weakSelf pollRun]; }) == NOTIFY_STATUS_OK) {
        self.stepToken = token;
    }
    [self pollRun];
}

- (void)stopRunWatch {
    // Nothing that was waiting to appear may pop in after the screen is gone
    [self.stripShowTimer invalidate];
    self.stripShowTimer = nil;
    [self.stripHideTimer invalidate];
    self.stripHideTimer = nil;
    self.pendingStripRuns = nil;
    if (!self.runsToken && !self.stepToken) return;
    RCSetRunWatching(NO);
    if (self.runsToken) notify_cancel(self.runsToken);
    if (self.stepToken) notify_cancel(self.stepToken);
    self.runsToken = 0;
    self.stepToken = 0;
    [self.runTimer invalidate];
    self.runTimer = nil;
}

// One request at a time: steps that come while one is out are covered by one more after it
- (void)pollRun {
    if (self.pollInFlight) { self.pollAgain = YES; return; }
    self.pollInFlight = YES;
    __weak typeof(self) weakSelf = self;
    [[RCServerClient sharedClient] executeCommand:@"running" completion:^(NSString *output, NSError *error) {
        NSData *data = [output dataUsingEncoding:NSUTF8StringEncoding];
        NSArray *runs = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            if (!strongSelf.isViewLoaded) { strongSelf.pollInFlight = NO; return; }
            NSMutableArray *mine = [NSMutableArray array]; // this trigger's runs, longest first
            if ([runs isKindOfClass:[NSArray class]]) {
                for (NSDictionary *run in runs) {
                    if ([run isKindOfClass:[NSDictionary class]] && [run[@"key"] isEqual:strongSelf.triggerKey]) [mine addObject:run];
                }
            }
            [strongSelf showRuns:mine];
            strongSelf.pollInFlight = NO;
            if (strongSelf.pollAgain) {
                strongSelf.pollAgain = NO;
                [strongSelf pollRun];
            }
        });
    }];
}

- (void)showRuns:(NSArray<NSDictionary *> *)runs {
    if (self.debugRunID) {
        NSDictionary *run = nil;
        for (NSDictionary *each in runs) if ([each[@"id"] isEqual:self.debugRunID]) run = each;
        [self showDebugRun:run];
    } else {
        [self showStripForRuns:runs];
    }
}

// A run shorter than the delay never shows the strip, so a fast sequence does not flash it.
// Once it appears it stays for the minimum, so it can actually be read.
static const NSTimeInterval RCRunStripShowDelay = 0.5;
static const NSTimeInterval RCRunStripMinimum = 1.0;

// The ordinary editor: a strip at the top of the list while the trigger runs
- (void)showStripForRuns:(NSArray<NSDictionary *> *)runs {
    // Keep the once-a-second time refresh going from the moment a run starts, whether or
    // not the strip has appeared yet.
    if (runs.count && !self.runTimer && self.runsToken) {
        __weak typeof(self) weakSelf = self;
        self.runTimer = [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *timer) { [weakSelf pollRun]; }];
    } else if (!runs.count) {
        [self.runTimer invalidate];
        self.runTimer = nil;
    }

    if (runs.count) {
        // A run is going, so a pending hide is wrong, and a visible strip can update now.
        [self.stripHideTimer invalidate];
        self.stripHideTimer = nil;

        if (self.stripRuns.count) {
            [self displayStripRuns:runs];
            return;
        }

        // Not up yet: wait, so a run that ends quickly never flashes it.
        self.pendingStripRuns = runs;
        if (!self.stripShowTimer) {
            __weak typeof(self) weakSelf = self;
            self.stripShowTimer = [NSTimer scheduledTimerWithTimeInterval:RCRunStripShowDelay repeats:NO block:^(NSTimer *timer) {
                [weakSelf showPendingStrip];
            }];
        }
        return;
    }

    // No runs left: a strip that never appeared stays hidden.
    [self.stripShowTimer invalidate];
    self.stripShowTimer = nil;
    self.pendingStripRuns = nil;
    if (!self.stripRuns.count) return;

    // A strip that did appear stays for the minimum, so it does not blink out as soon as it showed.
    NSTimeInterval shownFor = [NSProcessInfo processInfo].systemUptime - self.stripShownAt;
    NSTimeInterval left = RCRunStripMinimum - shownFor;
    if (left <= 0) {
        [self hideStrip];
    } else if (!self.stripHideTimer) {
        __weak typeof(self) weakSelf = self;
        self.stripHideTimer = [NSTimer scheduledTimerWithTimeInterval:left repeats:NO block:^(NSTimer *timer) {
            [weakSelf hideStrip];
        }];
    }
}

- (void)showPendingStrip {
    self.stripShowTimer = nil;
    NSArray<NSDictionary *> *runs = self.pendingStripRuns;
    self.pendingStripRuns = nil;
    if (!runs.count) return;
    if (!self.isViewLoaded || !self.view.window) return;
    self.stripShownAt = [NSProcessInfo processInfo].systemUptime;
    [self displayStripRuns:runs];
}

- (void)hideStrip {
    self.stripHideTimer = nil;
    self.stripShownAt = 0;
    if (!self.stripRuns.count) return;
    self.stripRuns = @[];
    [self.tableView reloadData];
}

- (void)displayStripRuns:(NSArray<NSDictionary *> *)runs {
    BOOL had = self.stripRuns.count > 0;
    self.stripRuns = runs;
    if (!had) {
        [self.tableView reloadData]; // the strip arrives (the header's height changes)
    } else if (self.stripLabel) {
        self.stripLabel.text = [self stripText];
        // A longer step name wraps to another line, which the header has to grow for
        CGFloat height = [self runStripHeightForWidth:self.tableView.bounds.size.width];
        if (fabs(height - CGRectGetHeight(self.stripLabel.superview.bounds)) > 0.5) [self.tableView reloadData];
    }
}

- (NSString *)stripText {
    NSDictionary *run = self.stripRuns.firstObject;
    if (!run) return @"";
    NSInteger seconds = [run[@"seconds"] integerValue];
    NSString *time = seconds < 60 ? [NSString stringWithFormat:@"%ld s", (long)seconds] : [NSString stringWithFormat:@"%ld:%02ld", (long)(seconds / 60), (long)(seconds % 60)];
    if (self.stripRuns.count > 1) return [NSString stringWithFormat:@"%lu running · longest %@", (unsigned long)self.stripRuns.count, time];
    NSString *step = run[@"step"] ? [[RCConfigManager sharedManager] nameForCommand:run[@"step"] truncate:YES] : @"Starting";
    return [NSString stringWithFormat:@"%@ · %@ · %@", [run[@"test"] boolValue] ? @"Testing" : @"Running", time, step];
}

- (UIFont *)runStripFont {
    return [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightMedium];
}

// The strip's height for its text: one line is the usual 40, longer step names wrap and make it taller
- (CGFloat)runStripHeightForWidth:(CGFloat)width {
    CGFloat labelWidth = width - self.tableView.layoutMargins.left - self.tableView.layoutMargins.right - 42 - 44;
    CGRect bounds = [[self stripText] boundingRectWithSize:CGSizeMake(MAX(0, labelWidth), CGFLOAT_MAX)
                                                    options:NSStringDrawingUsesLineFragmentOrigin
                                                 attributes:@{ NSFontAttributeName: [self runStripFont] } context:nil];
    return MAX(40, ceil(bounds.size.height) + 24);
}

// The strip: green, with the runs' state; tap for this trigger's Running list, Stop ends them all
- (UIView *)runStripWithWidth:(CGFloat)width left:(CGFloat)left right:(CGFloat)right height:(CGFloat)height {
    UIView *strip = [[UIView alloc] initWithFrame:CGRectMake(left, 10, width - left - right, height)];
    strip.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    strip.backgroundColor = [[UIColor systemGreenColor] colorWithAlphaComponent:0.18];
    strip.layer.cornerRadius = 10;
    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"play.circle.fill"]];
    icon.tintColor = [UIColor systemGreenColor];
    icon.contentMode = UIViewContentModeCenter;
    icon.frame = CGRectMake(10, 0, 24, height);
    [strip addSubview:icon];
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(42, 10, strip.bounds.size.width - 42 - 44, height - 20)];
    label.font = [self runStripFont];
    label.textColor = [UIColor labelColor];
    label.numberOfLines = 0;
    label.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    label.text = [self stripText];
    [strip addSubview:label];
    self.stripLabel = label;
    UIButton *stop = [UIButton buttonWithType:UIButtonTypeSystem];
    [stop setImage:[UIImage systemImageNamed:@"stop.circle.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:20]] forState:UIControlStateNormal];
    stop.tintColor = [UIColor systemRedColor];
    stop.frame = CGRectMake(strip.bounds.size.width - 44, 0, 44, height);
    stop.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    stop.accessibilityLabel = @"Stop";
    [stop addTarget:self action:@selector(stopAllRuns) forControlEvents:UIControlEventTouchUpInside];
    [strip addSubview:stop];
    [strip addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(openRuns)]];
    return strip;
}

- (void)stopAllRuns {
    __weak typeof(self) weakSelf = self;
    [[RCServerClient sharedClient] executeCommand:[@"stop trigger " stringByAppendingString:self.triggerKey] completion:^(NSString *output, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf pollRun]; });
    }];
}

// The debugger view: the followed run's step highlighted, its time and loop round above the title,
// and Stop. When the run ends, the view closes.
- (void)showDebugRun:(NSDictionary *)run {
    if (!run) {
        [self.runTimer invalidate];
        self.runTimer = nil;
        self.navigationItem.prompt = self.debugRunSeen ? @"Finished" : @"Not running";
        if (self.runningIndexes.count) {
            NSIndexSet *old = self.runningIndexes;
            self.runningIndexes = [NSIndexSet indexSet];
            [old enumerateIndexesUsingBlock:^(NSUInteger i, BOOL *stop) { [self repaintRunRow:i]; }];
        }
        self.navigationItem.rightBarButtonItems = @[];
        if (self.debugRunSeen && self.navigationController.topViewController == self) {
            __weak typeof(self) weakSelf = self;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                if (weakSelf.navigationController.topViewController == weakSelf) [weakSelf.navigationController popViewControllerAnimated:YES];
            });
        }
        return;
    }
    self.debugRunSeen = YES;
    NSInteger index = run[@"index"] ? [run[@"index"] integerValue] : NSNotFound;
    if (index != NSNotFound && (index < 0 || index >= (NSInteger)self.actions.count)) index = NSNotFound;
    NSIndexSet *indexes = index != NSNotFound ? [NSIndexSet indexSetWithIndex:index] : [NSIndexSet indexSet];
    if (![indexes isEqualToIndexSet:self.runningIndexes ?: [NSIndexSet indexSet]]) {
        NSMutableIndexSet *changed = [indexes mutableCopy];
        [changed addIndexes:self.runningIndexes ?: [NSIndexSet indexSet]];
        self.runningIndexes = indexes;
        // Repainted in place: reloading the rows cross-fades the old and new cells, and quick steps
        // stacked those fades into a darker green
        NSInteger rowCount = [self.tableView numberOfRowsInSection:0];
        [changed enumerateIndexesUsingBlock:^(NSUInteger i, BOOL *stop) {
            if ((NSInteger)i < rowCount) [self repaintRunRow:i];
        }];
    }
    if (index != self.runningIndex) {
        self.runningIndex = index;
        if (index != NSNotFound) [self.tableView scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:index inSection:0] atScrollPosition:UITableViewScrollPositionNone animated:YES];
    }
    NSInteger seconds = [run[@"seconds"] integerValue];
    NSString *prompt = [NSString stringWithFormat:@"%@ for %ld s", [run[@"test"] boolValue] ? @"Testing" : @"Running", (long)seconds];
    NSDictionary *loop = [run[@"loop"] isKindOfClass:[NSDictionary class]] ? run[@"loop"] : nil;
    if (loop) {
        NSInteger count = loop[@"count"] ? [loop[@"count"] integerValue] : [loop[@"repeat"] isKindOfClass:[NSDictionary class]] ? [loop[@"repeat"][@"count"] integerValue] : 0;
        prompt = count > 0 ? [prompt stringByAppendingFormat:@" · Round %ld of %ld", (long)[loop[@"round"] integerValue], (long)count]
                           : [prompt stringByAppendingFormat:@" · Round %ld", (long)[loop[@"round"] integerValue]];
    }
    self.navigationItem.prompt = prompt;
    if (!self.runTimer && self.runsToken) {
        __weak typeof(self) weakSelf = self;
        self.runTimer = [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *timer) { [weakSelf pollRun]; }];
    }
}

// The followed run: Stop ends it
- (void)stopRun {
    if (!self.debugRunID.length) return;
    __weak typeof(self) weakSelf = self;
    [[RCServerClient sharedClient] executeCommand:[@"stop run " stringByAppendingString:self.debugRunID] completion:^(NSString *output, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf pollRun]; });
    }];
}

// This trigger's Running list (from the strip): each run with Stop, and its debugger view
- (void)openRuns {
    [self.navigationController pushViewController:[[RCRunningViewController alloc] initWithTriggerKey:self.triggerKey] animated:YES];
}

// Shows or clears the run highlight on a visible row (rows scrolled in later get it from
// willDisplayCell)
- (void)repaintRunRow:(NSInteger)row {
    NSIndexPath *indexPath = [NSIndexPath indexPathForRow:row inSection:0];
    UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:indexPath];
    if (!cell) return;
    if (![self.runningIndexes containsIndex:row]) {
        // The icon's own tint, as cellForRow sets it
        id item = row < (NSInteger)self.actions.count ? self.actions[row] : nil;
        BOOL isStep = [item isKindOfClass:[NSDictionary class]] && !((NSDictionary *)item)[@"command"];
        if (isStep) {
            cell.imageView.tintColor = ([self isBlockEndItem:item] || [self isElseActionItem:item]) ? [UIColor tertiaryLabelColor] : [UIColor systemGrayColor];
        } else {
            NSString *action = [item isKindOfClass:[NSDictionary class]] ? ((NSDictionary *)item)[@"command"] : item;
            cell.imageView.tintColor = [[self iconForCommand:action] hasPrefix:@"USER_APP:"] ? nil : [UIColor systemGrayColor];
        }
    }
    [self applySectionCardStyleToCell:cell atIndexPath:indexPath];
}

// The debugger view is read-only (no adding, moving, editing or deleting)
- (BOOL)runShown {
    return self.debugRunID != nil;
}

- (void)loadView {
    RCActionsTableView *tableView = [[RCActionsTableView alloc] initWithFrame:CGRectZero style:UITableViewStyleInsetGrouped];
    tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    tableView.dataSource = self;
    tableView.delegate = self;
    self.tableView = tableView;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(appDidEnterBackground) name:UIApplicationDidEnterBackgroundNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(appWillEnterForeground) name:UIApplicationWillEnterForegroundNotification object:nil];
    
    // Elegant grey tint
    self.navigationController.navigationBar.tintColor = [UIColor labelColor];
    
    self.title = [[RCConfigManager sharedManager] displayNameForTrigger:_triggerKey];
    
    // Plus Button to add action directly
    UIBarButtonItem *plusButton = [[UIBarButtonItem alloc] 
        initWithImage:[UIImage systemImageNamed:@"plus"] 
        style:UIBarButtonItemStylePlain 
        target:self 
        action:@selector(addAction)];
    
    // More options menu (when fired again, Import, Export, Clear)
    UIBarButtonItem *moreButton = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"ellipsis.circle"] menu:[self moreMenu]];
    self.moreButton = moreButton;
    
    NSMutableArray *rightItems = [NSMutableArray arrayWithArray:@[moreButton, plusButton]];
    
    BOOL isConfigurable = [_triggerKey hasPrefix:@"sched_"] ||
                          [_triggerKey hasPrefix:@"chain_"] ||
                          [_triggerKey hasPrefix:@"notif_"] ||
                          [_triggerKey hasPrefix:@"notify_"] ||
                          [_triggerKey hasPrefix:@"trigger_device_focus_"] ||
                          [_triggerKey hasPrefix:RCControlCenterButtonKeyPrefix] ||
                          [_triggerKey hasPrefix:RCWidgetButtonKeyPrefix] ||
                          [_triggerKey hasPrefix:@"wifi_"] ||
                          [_triggerKey hasPrefix:@"loc_"] ||
                          [_triggerKey hasPrefix:@"bt_"] ||
                          [_triggerKey hasPrefix:@"output_"] ||
                          [_triggerKey hasPrefix:@"trigger_device_battery_"] ||
                          [_triggerKey hasPrefix:@"trigger_watch_battery_"] ||
                          [_triggerKey hasPrefix:@"app_launch_"] ||
                          [_triggerKey hasPrefix:@"app_exit_"] ||
                          [_triggerKey hasPrefix:@"app_hold_"] ||
                          [_triggerKey hasPrefix:@"notiftap_"] ||
                          [_triggerKey hasPrefix:@"notifbtn_"] ||
                          [_triggerKey isEqualToString:@"trigger_sequence_edited"];
    
    if (isConfigurable) {
        UIBarButtonItem *settingsButton = [[UIBarButtonItem alloc] 
            initWithImage:[UIImage systemImageNamed:@"slider.horizontal.3"] 
            style:UIBarButtonItemStylePlain 
            target:self 
            action:@selector(editTriggerSettings)];
        [rightItems addObject:settingsButton];
    }
    
    self.playButton = [[UIBarButtonItem alloc]
        initWithImage:[UIImage systemImageNamed:@"play"] 
        style:UIBarButtonItemStylePlain 
        target:self 
        action:@selector(runSequence)];
    [rightItems addObject:self.playButton];
    
    // A gesture's finger count or status bar position, in the navigation bar so it is found without a
    // menu. Leftmost of the icons.
    if (RCTriggerVariantKeys(_triggerKey)) {
        UIImage *icon = RCMultiFingerParseKey(_triggerKey, NULL, NULL)
            ? ([UIImage systemImageNamed:@"hand.raised.fingers.spread"] ?: [UIImage systemImageNamed:@"hand.raised"])
            : [UIImage systemImageNamed:@"rectangle.split.3x1"];
        self.variantButton = [[UIBarButtonItem alloc] initWithImage:icon menu:nil];
        [self refreshVariantButton];
        [rightItems addObject:self.variantButton];
    }

    self.navigationItem.rightBarButtonItems = rightItems;
    if (self.debugRunID) {
        // The debugger view: just Stop for the run it follows
        UIBarButtonItem *stop = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"stop.circle.fill"] style:UIBarButtonItemStylePlain target:self action:@selector(stopRun)];
        stop.tintColor = [UIColor systemRedColor];
        stop.accessibilityLabel = @"Stop";
        self.navigationItem.rightBarButtonItems = @[stop];
    }


    
    // Enable Large Titles (the pane's title is inline, not large, in a short landscape window)
    self.navigationController.navigationBar.prefersLargeTitles = YES;
    if (self.embeddedInSplit) {
        self.navigationItem.hidesBackButton = YES;
        self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    } else {
        self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeAlways;
    }
    
    // Listen for color tweak changes
    [[NSNotificationCenter defaultCenter] addObserver:self 
                                             selector:@selector(handleTweaksChanged:) 
                                                  name:@"RCConfigTweaksChangedNotification" 
                                               object:nil];
    // Listen for config changes
    [[NSNotificationCenter defaultCenter] addObserver:self 
                                             selector:@selector(handleConfigChanged:) 
                                                  name:RCConfigChangedNotification 
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(wrapLongNamesSettingChanged:) name:@"RCWrapLongNamesSettingChanged" object:nil];
    [self applyTweaks];
    
    // Load actions
    _actions = [[[RCConfigManager sharedManager] actionsForTrigger:_triggerKey] mutableCopy];
    self.actionsUndoStack = [NSMutableArray array];
    self.actionsRedoStack = [NSMutableArray array];
    self.actionsBaseline = RCActionSnapshot(_actions);
    [self updateWrappedTitle];
    
    // Non-editing mode to allow swipe actions
    self.tableView.editing = NO;
    self.tableView.allowsSelectionDuringEditing = YES;
    // Reordering is the page's own drag (see "Reordering"): iOS's drag and drop drew the dragged row
    // empty on iOS 14 and guessed whether a drop next to a block's edge went in or out
    self.tableView.dragInteractionEnabled = NO;
    [self installReorderGestures];
    
    // Deletion is handled via swipe actions (trailingSwipeActionsConfigurationForRowAtIndexPath)
    
    // rightBarButtonItems set above

    [self.tableView registerClass:[RCActionCell class] forCellReuseIdentifier:@"ActionCell"];
    // Every row stands alone as its own card, so the table's own hairlines have nothing to divide
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    // Long names wrap and the row grows with them, never below the usual 70
    self.tableView.rowHeight = [[NSUserDefaults standardUserDefaults] boolForKey:@"RCWrapLongNamesEnabled"] ? UITableViewAutomaticDimension : 70.0;
    self.tableView.estimatedRowHeight = 70;
    [self updatePasteButton];
    [self updateUndoButtons];
}

- (void)wrapLongNamesSettingChanged:(NSNotification *)note {
    self.tableView.rowHeight = [[NSUserDefaults standardUserDefaults] boolForKey:@"RCWrapLongNamesEnabled"] ? UITableViewAutomaticDimension : 70.0;
    [self.tableView reloadData];
}

// A long trigger name ("Launch Alaska, Amazon, Notes") is cut off in a large title, which can't wrap:
// when it doesn't fit, or when the trigger can be renamed by tapping its title, the name is shown
// above the list instead and the bar title is left empty. Once the screen shows the name that way
// it keeps doing so until it is closed: the navigation bar can't be switched back to a large title
// in place (it stayed at its small size), so a name that becomes short just shows in the same header
// at the large-title size.
- (void)updateWrappedTitle {
    if (self.titleTextView.isFirstResponder) return;
    NSString *name = self.title ?: @"";
    // Known before the screen is laid out for the first time, so the right title is there from the start
    CGFloat width = self.tableView.bounds.size.width;
    if (width <= 0) width = self.navigationController.view.bounds.size.width;
    if (width <= 0) width = [UIScreen mainScreen].bounds.size.width;
    CGFloat available = width - 40.0;
    UIFont *largeFont = [UIFont systemFontOfSize:34 weight:UIFontWeightBold];
    // In the pane the title is inline: measure the name at the bar's size, so it wraps above
    // the list only when the narrow pane really cannot fit it
    UIFont *measureFont = self.embeddedInSplit ? [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold] : largeFont;
    BOOL fits = ceil([name sizeWithAttributes:@{ NSFontAttributeName: measureFont }].width) <= available;
    BOOL canRename = [RCConfigManager canRenameTrigger:self.triggerKey];
    BOOL wrapTitle = !fits || self.titleInHeader || canRename;
    BOOL linkRow = [self.triggerKey hasPrefix:@"notiftap_"] || [self.triggerKey hasPrefix:@"notifbtn_"];
    if (!wrapTitle && !linkRow) {
        self.titleTextView = nil;
        self.tableView.tableHeaderView = nil; // an ordinary large title
        return;
    }
    if (wrapTitle && !self.titleInHeader) {
        self.titleInHeader = YES;
        self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
        self.navigationItem.titleView = [[UIView alloc] init];
    }
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, available + 40.0, 10)];
    CGFloat y = 4.0;
    self.titleTextView = nil;
    if (wrapTitle) {
        UIFont *titleFont = fits ? largeFont : [UIFont systemFontOfSize:28 weight:UIFontWeightBold];
        if (canRename) {
            UITextView *textView = [[UITextView alloc] init];
            textView.backgroundColor = [UIColor clearColor];
            textView.scrollEnabled = NO;
            textView.textContainerInset = UIEdgeInsetsZero;
            textView.textContainer.lineFragmentPadding = 0;
            textView.font = titleFont;
            textView.textColor = [UIColor labelColor];
            textView.tintColor = [UIColor systemBlueColor];
            textView.autocapitalizationType = UITextAutocapitalizationTypeWords;
            textView.returnKeyType = UIReturnKeyDone;
            textView.delegate = self;
            textView.text = name;
            textView.accessibilityLabel = @"Trigger name";
            textView.accessibilityHint = @"Tap to edit name";
            CGSize size = [textView sizeThatFits:CGSizeMake(available, CGFLOAT_MAX)];
            textView.frame = CGRectMake(20.0, y, available, ceil(size.height));
            textView.autoresizingMask = UIViewAutoresizingFlexibleWidth;
            [header addSubview:textView];
            self.titleTextView = textView;
            y += ceil(size.height) + 14.0;
        } else {
            UILabel *label = [[UILabel alloc] init];
            label.numberOfLines = 0;
            label.lineBreakMode = NSLineBreakByWordWrapping;
            label.font = titleFont;
            label.textColor = [UIColor labelColor];
            label.text = name;
            CGSize size = [label sizeThatFits:CGSizeMake(available, CGFLOAT_MAX)];
            label.frame = CGRectMake(20.0, y, available, ceil(size.height));
            label.autoresizingMask = UIViewAutoresizingFlexibleWidth;
            [header addSubview:label];
            y += ceil(size.height) + 14.0;
        }
    }
    CGFloat extraHeight = 6.0;
    if (linkRow) {
        [header addSubview:[self linkedNotificationViewAt:y width:available]];
        y += 56.0 + 14.0;
        extraHeight += 56.0 + 14.0;
    }
    self.titleHeaderExtraHeight = 4.0 + 14.0 + extraHeight;
    header.frame = CGRectMake(0, 0, available + 40.0, y + 6.0);
    self.tableView.tableHeaderView = header;
}

- (void)dismissTitleKeyboard {
    if (self.titleTextView.isFirstResponder) {
        [self.titleTextView resignFirstResponder];
    }
}

#pragma mark - UITextViewDelegate (Inline Title Editing)

- (void)textViewDidBeginEditing:(UITextView *)textView {
    if (textView != self.titleTextView) return;
    if (!self.titleDismissTap) {
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismissTitleKeyboard)];
        tap.cancelsTouchesInView = NO;
        self.titleDismissTap = tap;
    }
    if (!self.titleDismissTap.view) {
        [self.tableView addGestureRecognizer:self.titleDismissTap];
    }
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
}

- (BOOL)textView:(UITextView *)textView shouldChangeTextInRange:(NSRange)range replacementText:(NSString *)text {
    if (textView != self.titleTextView) return YES;
    if ([text rangeOfString:@"\n"].location != NSNotFound) {
        if ([text isEqualToString:@"\n"]) {
            [textView resignFirstResponder];
            return NO;
        }
        NSString *singleLine = [[text stringByReplacingOccurrencesOfString:@"\r\n" withString:@" "]
                                stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
        NSString *current = textView.text ?: @"";
        textView.text = [current stringByReplacingCharactersInRange:range withString:singleLine];
        [self textViewDidChange:textView];
        return NO;
    }
    return YES;
}

- (void)textViewDidChange:(UITextView *)textView {
    if (textView != self.titleTextView) return;
    UIView *header = self.tableView.tableHeaderView;
    if (!header) return;
    CGFloat available = CGRectGetWidth(header.bounds) - 40.0;
    if (available <= 0) return;
    CGSize size = [textView sizeThatFits:CGSizeMake(available, CGFLOAT_MAX)];
    CGFloat newTextHeight = ceil(size.height);
    CGFloat deltaY = newTextHeight - CGRectGetHeight(textView.frame);
    if (fabs(deltaY) < 0.5) return;
    CGRect tvFrame = textView.frame;
    tvFrame.size.height = newTextHeight;
    textView.frame = tvFrame;
    for (UIView *sub in header.subviews) {
        if (sub == textView) continue;
        CGRect f = sub.frame;
        f.origin.y += deltaY;
        sub.frame = f;
    }
    CGRect headerFrame = header.frame;
    headerFrame.size.height = newTextHeight + self.titleHeaderExtraHeight;
    header.frame = headerFrame;
    [UIView performWithoutAnimation:^{
        [self.tableView beginUpdates];
        [self.tableView endUpdates];
    }];
}

- (void)textViewDidEndEditing:(UITextView *)textView {
    if (textView != self.titleTextView) return;
    if (self.titleDismissTap.view) {
        [self.titleDismissTap.view removeGestureRecognizer:self.titleDismissTap];
    }
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeNone;
    NSString *trimmed = [[(textView.text ?: @"") stringByReplacingOccurrencesOfString:@"\n" withString:@" "]
                         stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    RCConfigManager *config = [RCConfigManager sharedManager];
    NSString *defaultName = [config defaultNameForTrigger:self.triggerKey];
    NSString *existingCustom = [config customNameForTrigger:self.triggerKey];
    if (trimmed.length == 0 || [trimmed isEqualToString:defaultName]) {
        if (existingCustom.length > 0) [config setCustomName:nil forTrigger:self.triggerKey];
    } else if (![trimmed isEqualToString:existingCustom]) {
        [config setCustomName:trimmed forTrigger:self.triggerKey];
    }
    [self refreshTitle];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    static const void *kWidthKey = &kWidthKey;
    NSNumber *last = objc_getAssociatedObject(self, kWidthKey);
    if (!last || fabs(last.doubleValue - self.tableView.bounds.size.width) > 0.5) {
        objc_setAssociatedObject(self, kWidthKey, @(self.tableView.bounds.size.width), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [self updateWrappedTitle];
    }
}

- (void)handleTweaksChanged:(NSNotification *)note {
    [self applyTweaks];
}

- (void)handleConfigChanged:(NSNotification *)note {
    dispatch_async(dispatch_get_main_queue(), ^{
        NSArray *fresh = [[RCConfigManager sharedManager] actionsForTrigger:_triggerKey];
        // Our own save echoes back here; the sequence on screen is already that one, and its
        // undo history must survive.
        if (![fresh isEqualToArray:_actions ?: @[]]) {
            _actions = [fresh mutableCopy];
            [self resetUndoHistory]; // an edit from elsewhere starts a fresh history
            [self.tableView reloadData];
        }
        [self refreshTitle];
    });
}

- (void)applyTweaks {
    RCConfigManager *cm = [RCConfigManager sharedManager];
    self.view.backgroundColor = self.splitSurfaceColor ?: [cm tweakColorForKey:@"mainBackground" defaultVal:0.09];
    self.navigationController.navigationBar.backgroundColor = self.splitSurfaceColor ?: [cm tweakColorForKey:@"navBar" defaultVal:0.09];
    self.tableView.separatorColor = [cm tweakColorForKey:@"separators" defaultVal:0.30];
    [self.tableView reloadData];
}

- (void)setSplitSurfaceColor:(UIColor *)splitSurfaceColor {
    if (splitSurfaceColor == _splitSurfaceColor || [splitSurfaceColor isEqual:_splitSurfaceColor]) return;
    _splitSurfaceColor = splitSurfaceColor;
    if (self.isViewLoaded) [self applyTweaks];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (@available(iOS 13.0, *)) {
        if ([self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection]) {
            [self applyTweaks];
        }
    }
}

// iOS 14 draws a dragged row as if in Light mode, so its dynamic text colours turned black and
// vanished on the dark card. There the row's colours are fixed to what they are now.
- (void)fixColorsForDragOnCell:(UITableViewCell *)cell {
    if (@available(iOS 15.0, *)) return;
    UITraitCollection *traits = self.traitCollection;
    for (UILabel *label in @[cell.textLabel ?: [UILabel new], cell.detailTextLabel ?: [UILabel new]]) {
        if (label.attributedText.length) {
            NSMutableAttributedString *text = [label.attributedText mutableCopy];
            [text enumerateAttribute:NSForegroundColorAttributeName inRange:NSMakeRange(0, text.length) options:0 usingBlock:^(UIColor *color, NSRange range, BOOL *stop) {
                if (color) [text addAttribute:NSForegroundColorAttributeName value:[color resolvedColorWithTraitCollection:traits] range:range];
            }];
            label.attributedText = text;
        }
        if (label.textColor) label.textColor = [label.textColor resolvedColorWithTraitCollection:traits];
    }
    if (cell.imageView.tintColor) cell.imageView.tintColor = [cell.imageView.tintColor resolvedColorWithTraitCollection:traits];
    if (cell.accessoryView.tintColor) cell.accessoryView.tintColor = [cell.accessoryView.tintColor resolvedColorWithTraitCollection:traits];
}

- (void)runSequence {
    // What's in an open value editor is part of the sequence that runs
    [self commitInlineRowEditor];
    if (!RCTriggerIsRuleKey(self.triggerKey) && [[RCConfigManager sharedManager] isTriggerTurnedOff:self.triggerKey]) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Trigger Is Off" message:nil preferredStyle:UIAlertControllerStyleAlert];
        __weak typeof(self) weakSelf = self;
        [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
        [alert addAction:[UIAlertAction actionWithTitle:@"Turn On" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            if (!weakSelf) return;
            [[RCConfigManager sharedManager] setTriggerEnabled:YES forTrigger:weakSelf.triggerKey];
            [weakSelf refreshMoreMenu];
        }]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    UIImpactFeedbackGenerator *haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
    [haptic impactOccurred];
    
    NSString *notificationName = [NSString stringWithFormat:@"%s%@", kSimulateNotificationPrefix, _triggerKey];
    
    // Slight delay to ensure haptic plays before the app is potentially obscured
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        notify_post([notificationName UTF8String]);
    });
}

- (void)editTriggerSettings {
    UIViewController *vc = nil;
    if ([_triggerKey hasPrefix:@"trigger_device_battery_"] || [_triggerKey hasPrefix:@"trigger_watch_battery_"]) {
        [self.navigationController pushViewController:[[RCBatteryTriggerViewController alloc] initWithTriggerKey:_triggerKey] animated:YES];
        return;
    }
    if ([_triggerKey isEqualToString:@"trigger_sequence_edited"]) {
        [self.navigationController pushViewController:[[RCSequenceEditedTriggerViewController alloc] initWithTriggerKey:_triggerKey] animated:YES];
        return;
    }
    
    if ([_triggerKey hasPrefix:@"chain_"]) {
        vc = [[RCChainTriggerViewController alloc] initWithTriggerKey:_triggerKey];
    } else if ([_triggerKey hasPrefix:@"sched_"]) {
        vc = [[RCScheduledTriggerViewController alloc] initWithTriggerKey:_triggerKey];
    } else if ([_triggerKey hasPrefix:@"notif_"] || [_triggerKey hasPrefix:@"notify_"]) {
        vc = [[RCNotificationTriggerViewController alloc] initWithTriggerKey:_triggerKey];
    } else if ([_triggerKey hasPrefix:@"wifi_"]) {
        vc = [[RCWiFiTriggerViewController alloc] initWithTriggerKey:_triggerKey];
    } else if ([_triggerKey hasPrefix:@"loc_arrive_"] || [_triggerKey hasPrefix:@"loc_leave_"]) {
        vc = [[RCLocationTriggerViewController alloc] initWithTriggerKey:_triggerKey];
    } else if ([_triggerKey hasPrefix:@"bt_"]) {
        vc = [[RCBluetoothTriggerViewController alloc] initWithTriggerKey:_triggerKey];
    } else if ([_triggerKey hasPrefix:@"output_"]) {
        vc = [[RCAudioOutputTriggerViewController alloc] initWithTriggerKey:_triggerKey];
    } else if ([_triggerKey hasPrefix:@"app_launch_"] || [_triggerKey hasPrefix:@"app_exit_"] || [_triggerKey hasPrefix:@"app_hold_"]) {
        NSString *prefix = @"app_launch_";
        if ([_triggerKey hasPrefix:@"app_exit_"]) prefix = @"app_exit_";
        else if ([_triggerKey hasPrefix:@"app_hold_"]) prefix = @"app_hold_";
        RCAppPickerViewController *appVC = [[RCAppPickerViewController alloc] init];
        appVC.allowsMultipleApps = YES;
        NSArray *apps = [[RCConfigManager sharedManager] triggerDataForKey:_triggerKey][@"apps"];
        appVC.selectedBundleIds = ([apps isKindOfClass:[NSArray class]] && apps.count) ? apps : @[ [_triggerKey substringFromIndex:prefix.length] ];
        appVC.onAppsSelected = ^(NSArray<NSString *> *names, NSArray<NSString *> *bundleIds) {
            // The key follows the first app; the actions go with the trigger
            RCConfigManager *config = [RCConfigManager sharedManager];
            NSString *newKey = [config saveAppTriggerWithPrefix:prefix names:names bundleIds:bundleIds replacing:self.triggerKey];
            // This screen moves to the new key with the trigger. Left on the old one, its next
            // reload of the actions would read it and bring it back as an empty, disabled trigger.
            self.triggerKey = newKey;
            self.title = [config displayNameForTrigger:newKey];
            self.actions = [[config actionsForTrigger:newKey] mutableCopy];
            [self resetUndoHistory];
            [self.tableView reloadData];
            [self updateWrappedTitle];
            // The picker closes itself once this returns (popping here too went back a screen too far)
        };
        vc = appVC;
    } else if ([_triggerKey hasPrefix:@"notiftap_"] || [_triggerKey hasPrefix:@"notifbtn_"]) {
        // Pick the notification (or button) it belongs to (when the old one was deleted or replaced)
        RCNotificationTapTriggerViewController *picker = [[RCNotificationTapTriggerViewController alloc] initWithTapTriggerKey:_triggerKey];
        __weak typeof(self) weakSelf = self;
        picker.onLinked = ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            strongSelf.title = [[RCConfigManager sharedManager] displayNameForTrigger:strongSelf.triggerKey];
            [strongSelf updateWrappedTitle];
        };
        vc = picker;
    } else if ([_triggerKey hasPrefix:@"nfc_"]) {
        [self renameTrigger];
        return;
    }
    
    if (!vc && [_triggerKey hasPrefix:@"trigger_device_focus_"]) vc = [[RCFocusTriggerViewController alloc] initWithTriggerKey:_triggerKey];
    if (!vc && [_triggerKey hasPrefix:RCControlCenterButtonKeyPrefix]) vc = [[RCControlCenterTriggerViewController alloc] initWithTriggerKey:_triggerKey];
    if (!vc && [_triggerKey hasPrefix:RCWidgetButtonKeyPrefix]) vc = [[RCWidgetButtonTriggerViewController alloc] initWithTriggerKey:_triggerKey];
    if (!vc && [_triggerKey hasPrefix:@"app_menu_"]) vc = [[RCAppMenuItemViewController alloc] initWithTriggerKey:_triggerKey];
    if (vc) {
        [self.navigationController pushViewController:vc animated:YES];
    }
}

// Any trigger can have a name of its own; left empty, it goes back to its default
// One letter or digit on the trigger's icon; empty goes back to none (or, on a created trigger, the
// letter its name gives)
- (void)editLetterTag {
    RCConfigManager *config = [RCConfigManager sharedManager];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Letter Tag"
                                                                   message:@"One letter or digit, shown on the trigger's icon. Leave empty for none."
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *textField) {
        textField.placeholder = @"A";
        textField.text = [config letterTagForTrigger:self.triggerKey];
        textField.autocapitalizationType = UITextAutocapitalizationTypeAllCharacters;
        textField.autocorrectionType = UITextAutocorrectionTypeNo;
        textField.clearButtonMode = UITextFieldViewModeWhileEditing;
        textField.returnKeyType = UIReturnKeyDone;
        textField.textAlignment = NSTextAlignmentCenter;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    UIAlertAction *save = [UIAlertAction actionWithTitle:@"Save" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        [config setLetterTag:alert.textFields.firstObject.text forTrigger:strongSelf.triggerKey];
        strongSelf.moreButton.menu = [strongSelf moreMenu];
    }];
    [alert addAction:save];
    alert.preferredAction = save;
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)renameTrigger {
    if (self.titleTextView && [RCConfigManager canRenameTrigger:self.triggerKey]) {
        [self.titleTextView becomeFirstResponder];
        return;
    }
    RCConfigManager *config = [RCConfigManager sharedManager];
    NSString *defaultName = [config defaultNameForTrigger:self.triggerKey];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Rename Trigger"
                                                                   message:[NSString stringWithFormat:@"Leave empty for its default name, “%@”.", defaultName]
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *textField) {
        textField.placeholder = defaultName;
        textField.text = [config customNameForTrigger:self.triggerKey];
        textField.autocapitalizationType = UITextAutocapitalizationTypeWords;
        textField.clearButtonMode = UITextFieldViewModeWhileEditing;
        textField.returnKeyType = UIReturnKeyDone;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) weakSelf = self;
    UIAlertAction *save = [UIAlertAction actionWithTitle:@"Save" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        [config setCustomName:alert.textFields.firstObject.text forTrigger:strongSelf.triggerKey];
        [strongSelf refreshTitle];
    }];
    [alert addAction:save];
    alert.preferredAction = save;
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)showHUDToast:(NSString *)title subtitle:(NSString *)subtitle icon:(NSString *)iconName {
    NSString *safeTitle = [title stringByReplacingOccurrencesOfString:@"\"" withString:@"'"];
    NSString *safeSubtitle = [subtitle stringByReplacingOccurrencesOfString:@"\"" withString:@"'"];
    NSString *safeIcon = [iconName stringByReplacingOccurrencesOfString:@"\"" withString:@"'"];

    NSString *cmd = [NSString stringWithFormat:@"toast \"%@\" \"%@\" \"%@\"", 
                     safeTitle ?: @"", 
                     safeSubtitle ?: @"", 
                     safeIcon ?: @""];
                     
    [[RCServerClient sharedClient] executeCommand:cmd completion:^(NSString * _Nullable output, NSError * _Nullable error) {
        if (error) {
            UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                           message:subtitle
                                                                    preferredStyle:UIAlertControllerStyleAlert];
            [self presentViewController:alert animated:YES completion:nil];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [alert dismissViewControllerAnimated:YES completion:nil];
            });
        }
    }];
}

- (void)exportActions {
    if (_actions.count == 0) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"No Actions"
                                                                       message:@"There are no actions in this sequence to export."
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    
    NSError *error = nil;
    NSData *jsonData = [NSJSONSerialization dataWithJSONObject:_actions options:NSJSONWritingPrettyPrinted error:&error];
    if (error || !jsonData) {
        NSLog(@"Failed to serialize actions for export: %@", error);
        return;
    }
    
    NSString *jsonString = [[NSString alloc] initWithData:jsonData encoding:NSUTF8StringEncoding];
    [UIPasteboard generalPasteboard].string = jsonString;
    
    [self showHUDToast:@"Copied to Clipboard" subtitle:nil icon:@"doc.on.doc"];
}

- (void)importActions {
    __weak typeof(self) weakSelf = self;
    
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Import Actions"
                                                                   message:nil
                                                            preferredStyle:UIAlertControllerStyleAlert];
    
    [alert addTextFieldWithConfigurationHandler:^(UITextField *textField) {
        textField.clearButtonMode = UITextFieldViewModeWhileEditing;
        textField.autocapitalizationType = UITextAutocapitalizationTypeNone;
        textField.autocorrectionType = UITextAutocorrectionTypeNo;
        textField.font = [UIFont monospacedSystemFontOfSize:13 weight:UIFontWeightRegular];
        // Pre-fill with current sequence so user can see and clear it
        if (self.actions.count > 0) {
            NSError *serErr = nil;
            NSData *jsonData = [NSJSONSerialization dataWithJSONObject:self.actions options:NSJSONWritingPrettyPrinted error:&serErr];
            if (!serErr && jsonData) {
                textField.text = [[NSString alloc] initWithData:jsonData encoding:NSUTF8StringEncoding];
            }
        }
    }];
    
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    
    [alert addAction:[UIAlertAction actionWithTitle:@"Import" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        NSString *text = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (!strongSelf || text.length == 0) return;
        
        NSArray *newCommands = nil;
        if ([text hasPrefix:@"["] && [text hasSuffix:@"]"]) {
            NSError *jsonErr = nil;
            id parsed = [NSJSONSerialization JSONObjectWithData:[text dataUsingEncoding:NSUTF8StringEncoding] options:0 error:&jsonErr];
            if (!jsonErr && [parsed isKindOfClass:[NSArray class]]) newCommands = parsed;
        }
        if (!newCommands) {
            NSMutableArray *lines = [NSMutableArray array];
            for (NSString *rawLine in [text componentsSeparatedByString:@"\n"]) {
                NSString *line = [rawLine stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
                if (line.length > 0) [lines addObject:line];
            }
            if (lines.count > 0) newCommands = lines;
        }
        NSMutableArray *validCmds = [NSMutableArray array];
        for (id cmd in newCommands) {
            if ([cmd isKindOfClass:[NSString class]]) {
                NSString *clean = [cmd stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
                if (clean.length > 0) [validCmds addObject:clean];
            } else if ([cmd isKindOfClass:[NSDictionary class]]) {
                [validCmds addObject:cmd];
            }
        }
        if (validCmds.count > 0) {
            [strongSelf.actions removeAllObjects];
            [strongSelf.actions addObjectsFromArray:validCmds];
            [strongSelf saveActions];
            [strongSelf.tableView reloadData];
            [strongSelf showHUDToast:@"Import Successful"
                           subtitle:[NSString stringWithFormat:@"Loaded %lu action(s).", (unsigned long)validCmds.count]
                               icon:@"square.and.arrow.down"];
        } else {
            [strongSelf showHUDToast:@"Import Failed" subtitle:@"No valid actions found." icon:@"exclamationmark.triangle"];
        }
    }]];
    
    [self presentViewController:alert animated:YES completion:nil];
}

// Deletes this trigger and its actions, then goes back to Triggers. A rule's page deletes the rule.
- (void)confirmDeleteTrigger {
    BOOL isRule = RCTriggerIsRuleKey(self.triggerKey);
    NSString *name = [[RCConfigManager sharedManager] displayNameForTrigger:self.triggerKey];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"Delete “%@”?", name]
                                                                   message:isRule ? @"Its actions and conditions are deleted too." : @"Its actions are deleted too."
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:(isRule ? @"Delete Rule" : @"Delete Trigger") style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *a) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        // An open value editor saves first, so it can't put the trigger back as the screen closes
        [strongSelf commitInlineRowEditor];
        [[RCConfigManager sharedManager] removeTrigger:strongSelf.triggerKey];
        // The pane closes alongside the delete; in a pushed screen the pop goes back to the list
        if (strongSelf.onTriggerDeleted) strongSelf.onTriggerDeleted(strongSelf.triggerKey);
        [strongSelf.navigationController popViewControllerAnimated:YES];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    alert.popoverPresentationController.barButtonItem = self.moreButton ?: self.navigationItem.rightBarButtonItems.firstObject;
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)clearAllActions {
    if (self.actions.count == 0) return;
    
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Clear All Actions"
                                                                   message:@"Are you sure you want to clear all actions from this trigger?"
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    
    [alert addAction:[UIAlertAction actionWithTitle:@"Clear All Actions" style:UIAlertActionStyleDestructive handler:^(UIAlertAction * _Nonnull action) {
        [self.actions removeAllObjects];
        [self recordActionsForUndo];
        [[RCConfigManager sharedManager] setActions:self.actions forTrigger:self.triggerKey];
        [self.tableView reloadData];
        [self updatePasteButton];
    }]];
    
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    
    alert.popoverPresentationController.barButtonItem = self.navigationItem.rightBarButtonItems.firstObject;
    [self presentViewController:alert animated:YES completion:nil];
}

- (NSString *)inlineDefaultCommandForPlaceholder:(NSString *)action {
    if (![action isKindOfClass:[NSString class]]) return nil;
    static NSDictionary<NSString *, NSString *> *defaults;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        defaults = @{
            @"__SET_VOLUME__": @"set-vol 50",
            @"__SET_RINGER_VOLUME__": @"ringer volume 50",
            @"__SET_BRIGHTNESS__": @"brightness 50",
            @"__SET_NIGHT_SHIFT_WARMTH__": @"night shift warmth 50",
            @"__DELAY__": @"delay 1",
            @"__CAMERA_PICKER__": @"camera photo",
            @"__CAMERA_VIDEO_PICKER__": @"camera video 2x",
        };
    });
    return defaults[action];
}

// The picker, with what it adds going to index rather than the end (under a menu's option, say)
- (void)addActionAtIndex:(NSInteger)index {
    [self addAction];
    if (index >= 0 && index <= (NSInteger)self.actions.count) {
        self.pendingInsertIndex = index;
        self.pendingInsertBase = self.actions.count;
    }
}

// Where the next action added to the option at row goes: after its last action
- (NSInteger)endOfMenuOptionAtRow:(NSInteger)row {
    NSInteger depth = 0;
    for (NSInteger i = row + 1; i < (NSInteger)self.actions.count; i++) {
        id item = self.actions[i];
        if (depth == 0 && ([self isMenuOptionActionItem:item] || [self isEndMenuActionItem:item])) return i;
        if ([self isBlockStartItem:item]) depth++;
        else if ([self isBlockEndItem:item]) depth--;
    }
    return self.actions.count;
}

- (void)addAction {
    if (self.inlineEditorIndex != NSNotFound) [self commitInlineRowEditor];
    self.pendingInsertIndex = NSNotFound; // the end, unless Add Action Here set it

    RCActionPickerViewController *picker = [[RCActionPickerViewController alloc] init];
    __weak typeof(self) weakSelf = self;
    picker.singleAction = self.picksSingleAction;
    BOOL (^staysOpen)(NSString *) = ^BOOL(NSString *action) {
        if (weakSelf.picksSingleAction && [weakSelf valueItemForPickedAction:action]) return YES;
        // Placeholders this screen answers with a screen of its own (Exit Repeat and inline-edited
        // actions add straight into the sequence instead)
        return [action hasPrefix:@"__"] && [action hasSuffix:@"__"]
            && ![action isEqualToString:@"__EXIT_REPEAT__"]
            && ![weakSelf inlineDefaultCommandForPlaceholder:action];
    };
    picker.staysOpenFor = staysOpen;
    picker.onActionSelected = ^(NSString *action) {
        if (!staysOpen(action)) weakSelf.addingNav = nil; // the picker closes itself
        if (weakSelf.picksSingleAction && [weakSelf valueItemForPickedAction:action]) {
            [weakSelf askForValueOfPickedAction:action];
            return;
        }
        NSString *inlineDefault = [weakSelf inlineDefaultCommandForPlaceholder:action];
        if (inlineDefault) {
            [weakSelf appendInlineActionWithCommand:inlineDefault];
            return;
        }
        if ([action isEqualToString:@"__SHORTCUT_PICKER__"]) {
            // Present Shortcut Picker
            RCShortcutPickerViewController *vc = [[RCShortcutPickerViewController alloc] init];
            vc.showsSilentOption = YES;
            __weak RCShortcutPickerViewController *weakPicker = vc;
            vc.onShortcutSelected = ^(NSString *shortcutName) {
                [self.actions addObject:[RCConfigManager shortcutActionWithName:shortcutName silent:weakPicker.runSilently input:nil]];
                [self saveActions];
                [self.tableView reloadData];
                // Dismiss picker
                 [self dismissViewControllerAnimated:YES completion:nil];
            };
            UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
            
            dispatch_async(dispatch_get_main_queue(), ^{
                [self presentViewController:nav animated:YES completion:nil];
            });
            
        } else if ([action isEqualToString:@"__HTTP_REQUEST__"]) {
            RCHTTPRequestEditorViewController *editor = [[RCHTTPRequestEditorViewController alloc] initWithActionString:@""];
            __weak typeof(self) weakSelf = self;
            __weak RCHTTPRequestEditorViewController *weakEditor = editor;
            editor.onSave = ^(NSString *actionString) {
                __strong typeof(weakSelf) strongSelf = weakSelf;
                if (!strongSelf) return;
                [strongSelf storeCommand:actionString atIndex:NSNotFound];
                [weakEditor.navigationController dismissViewControllerAnimated:YES completion:nil];
            };
            UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:editor];
            dispatch_async(dispatch_get_main_queue(), ^{
                [self presentViewController:nav animated:YES completion:nil];
            });

        } else if ([action isEqualToString:@"__CUSTOM__"]) {
            // Show custom text input for command
            RCTerminalCommandEditorViewController *inputVC = [[RCTerminalCommandEditorViewController alloc]
                initWithCommand:@"" isRoot:NO];
            inputVC.variableActions = self.actions;

            inputVC.onSave = ^(NSString *text, BOOL isRoot) {
                if (text.length > 0) {
                    NSString *prefix = isRoot ? @"root" : @"exec";
                    [self.actions addObject:[NSString stringWithFormat:@"%@ %@", prefix, text]];
                    [self saveActions];
                    [self.tableView reloadData];
                }
            };

            UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:inputVC];
            
            dispatch_async(dispatch_get_main_queue(), ^{
                [self presentViewController:nav animated:YES completion:nil];
            });

        } else if ([action isEqualToString:@"__CUSTOM_ROOT__"]) {
            // Re-use terminal command but fixed as root
            UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Root Command" 
                message:@"Enter terminal command (runs as root)" 
                preferredStyle:UIAlertControllerStyleAlert];
                
            [alert addTextFieldWithConfigurationHandler:^(UITextField *textField) {
                textField.placeholder = @"ldrestart";
                textField.autocapitalizationType = UITextAutocapitalizationTypeNone;
                textField.autocorrectionType = UITextAutocorrectionTypeNo;
            }];
            
            [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
            [alert addAction:[UIAlertAction actionWithTitle:@"Add" style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull alertAction) {
                NSString *input = alert.textFields.firstObject.text;
                if (input.length > 0) {
                    [self.actions addObject:[NSString stringWithFormat:@"root %@", input]];
                    [self saveActions];
                    [self.tableView reloadData];
                }
            }]];
            
            dispatch_async(dispatch_get_main_queue(), ^{
                [self presentViewController:alert animated:YES completion:nil];
            });

        } else if ([action isEqualToString:@"__BT_CONNECT__"] || [action isEqualToString:@"__BT_DISCONNECT__"] || [action isEqualToString:@"__AIRPLAY_CONNECT__"]) {
            
            NSString *title = @"Device Name";
            NSString *prefix = @"";
            
            if ([action isEqualToString:@"__BT_CONNECT__"]) {
                title = @"Connect to Bluetooth";
                prefix = @"bt connect ";
            } else if ([action isEqualToString:@"__BT_DISCONNECT__"]) {
                title = @"Disconnect Bluetooth";
                prefix = @"bluetooth disconnect ";
            } else if ([action isEqualToString:@"__AIRPLAY_CONNECT__"]) {
                title = @"Connect AirPlay";
                prefix = @"airplay connect ";
            }

            UIAlertController *alert = [UIAlertController alertControllerWithTitle:title 
                message:@"Enter exact device name" 
                preferredStyle:UIAlertControllerStyleAlert];
                
            [alert addTextFieldWithConfigurationHandler:^(UITextField *textField) {
                textField.placeholder = @"My Device";
            }];
            
            [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
            [alert addAction:[UIAlertAction actionWithTitle:@"Add" style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull alertAction) {
                NSString *input = alert.textFields.firstObject.text;
                if (input.length > 0) {
                    [self.actions addObject:[NSString stringWithFormat:@"%@%@", prefix, input]];
                    [self saveActions];
                    [self.tableView reloadData];
                }
            }]];
            
            dispatch_async(dispatch_get_main_queue(), ^{
                [self presentViewController:alert animated:YES completion:nil];
            });

        } else if ([action isEqualToString:@"__STOP_TRIGGER__"]) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [self pickTriggerToStop:nil done:^(NSString *key) {
                    [self.actions addObject:[@"stop trigger " stringByAppendingString:key]];
                    [self saveActions];
                    [self.tableView reloadData];
                }];
            });
        } else if ([action isEqualToString:@"__APP_QUICK_SHORTCUT__"]) {
            RCAppPickerViewController *appPicker = [[RCAppPickerViewController alloc] init];
            appPicker.title = @"App Quick Action";
            appPicker.suppressAutoPop = YES;
            __weak RCAppPickerViewController *weakAppPicker = appPicker;
            __weak typeof(self) weakSelf = self;
            appPicker.onAppSelected = ^(NSString *name, NSString *bundle) {
                RCNativeQuickShortcutPicker *shortcuts = [[RCNativeQuickShortcutPicker alloc] initWithStyle:UITableViewStyleInsetGrouped];
                shortcuts.bundleIdentifier = bundle;
                shortcuts.appName = name;
                shortcuts.onPick = ^(NSDictionary *item) {
                    __strong typeof(weakSelf) self = weakSelf;
                    if (!self) return;
                    NSDictionary *request = @{@"bundle": bundle, @"appName": name ?: bundle, @"type": item[@"type"], @"identity": item[@"identity"], @"title": item[@"title"]};
                    NSData *data = [NSJSONSerialization dataWithJSONObject:request options:0 error:nil];
                    if (!data || data.length > 24576) return;
                    [self.actions addObject:[@"quickactions run " stringByAppendingString:[data base64EncodedStringWithOptions:0]]];
                    [self saveActions];
                    [self.tableView reloadData];
                    [self dismissViewControllerAnimated:YES completion:nil];
                };
                [weakAppPicker.navigationController pushViewController:shortcuts animated:YES];
            };
            UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:appPicker];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [self presentViewController:nav animated:YES completion:nil];
            });
        } else if ([action isEqualToString:@"__OPEN_APP__"]) {
            RCAppPickerViewController *appPicker = [[RCAppPickerViewController alloc] init];
            appPicker.onAppSelected = ^(NSString *name, NSString *bundleId) {
                // Save as "uiopen <bundleId>"
                [self.actions addObject:[NSString stringWithFormat:@"uiopen %@", bundleId]];
                [self saveActions];
                [self.tableView reloadData];
            };
            
            UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:appPicker];
            dispatch_async(dispatch_get_main_queue(), ^{
                [self presentViewController:nav animated:YES completion:nil];
            });
        } else if ([action isEqualToString:@"__KILL_APP__"]) {
            RCAppPickerViewController *appPicker = [[RCAppPickerViewController alloc] init];
            appPicker.onAppSelected = ^(NSString *name, NSString *bundleId) {
                // Save as "kill <bundleId>"
                [self.actions addObject:[NSString stringWithFormat:@"kill %@", bundleId]];
                [self saveActions];
                [self.tableView reloadData];
            };
            
            UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:appPicker];
            dispatch_async(dispatch_get_main_queue(), ^{
                [self presentViewController:nav animated:YES completion:nil];
            });
        } else if ([action isEqualToString:@"__IF_CONDITION__"]) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [self presentIfConditionPickerForIndex:NSNotFound];
            });
        } else if ([action isEqualToString:@"__REPEAT__"]) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [self presentRepeatCountForIndex:NSNotFound];
            });
        } else if ([action isEqualToString:@"__CHOOSE_MENU__"]) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [self presentMenuSettingsForIndex:NSNotFound];
            });
        } else if ([action isEqualToString:@"__EXIT_REPEAT__"]) {
            [self.actions addObject:@{ @"type": @"exit_repeat" }];
            [self saveActions];
            [self.tableView reloadData];
        } else if ([action isEqualToString:@"__AUTHENTICATE__"]) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [self presentAuthenticateEditorForIndex:NSNotFound];
            });
        } else if ([action isEqualToString:@"__WAIT_UNTIL__"]) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [self presentIfConditionPickerForIndex:NSNotFound insertIndex:NSNotFound type:@"wait_until"];
            });
        } else if ([action isEqualToString:@"__SET_VARIABLE__"]) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [self presentSetVariable:nil existingIndex:NSNotFound];
            });
        } else if ([action isEqualToString:@"__REPEAT_WHILE__"]) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [self presentIfConditionPickerForIndex:NSNotFound insertIndex:NSNotFound type:@"repeat_while"];
            });
        } else if ([action isEqualToString:@"__LUA_SCRIPT__"]) {
            RCTextInputViewController *inputVC = [[RCTextInputViewController alloc] init];
            inputVC.promptTitle = @"Lua Script";
            inputVC.promptMessage = @"Enter Lua code to execute";
            inputVC.initialText = @"";
            inputVC.onComplete = ^(NSString *text) {
                if (text.length > 0) {
                    [self.actions addObject:[NSString stringWithFormat:@"Lua %@", text]];
                    [self saveActions];
                    [self.tableView reloadData];
                }
            };
            
            UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:inputVC];
            
            dispatch_async(dispatch_get_main_queue(), ^{
                [self presentViewController:nav animated:YES completion:nil];
            });
        } else if ([action isEqualToString:@"__TOAST__"]) {
            // New toast: same editor as edits, opened on the action picker (which stays open)
            __weak typeof(self) weakSelf = self;
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) strongSelf = weakSelf;
                if (!strongSelf) return;
                [strongSelf showToastEditorWithTitle:@"" message:@"" icon:@"" isNew:YES onSave:^(NSString *cmd) {
                    [weakSelf storeCommand:cmd atIndex:NSNotFound];
                }];
            });
        } else if ([action isEqualToString:@"__NOTIFICATION__"]) {
            __weak typeof(self) weakSelf = self;
            dispatch_async(dispatch_get_main_queue(), ^{
                [weakSelf showNotificationEditorWithCommand:nil onSave:^(NSString *cmd) {
                    [weakSelf storeCommand:cmd atIndex:NSNotFound];
                }];
            });
        } else if ([action isEqualToString:@"haptic"]) {
            __weak typeof(self) weakSelf = self;
            dispatch_async(dispatch_get_main_queue(), ^{
                [weakSelf showHapticEditorWithCommand:nil onSave:^(NSString *cmd) {
                    [weakSelf storeCommand:cmd atIndex:NSNotFound];
                }];
            });
        } else if ([action isEqualToString:@"__CLEAR_NOTIFICATIONS__"]) {
            __weak typeof(self) weakSelf = self;
            dispatch_async(dispatch_get_main_queue(), ^{
                [weakSelf showClearNotificationsEditorWithCommand:nil onSave:^(NSString *cmd) {
                    [weakSelf storeCommand:cmd atIndex:NSNotFound];
                }];
            });
        } else if ([action isEqualToString:@"__PLAY_TONE__"]) {
            __weak typeof(self) weakSelf = self;
            dispatch_async(dispatch_get_main_queue(), ^{
                [weakSelf showToneEditorWithCommand:nil onSave:^(NSString *cmd) {
                    [weakSelf storeCommand:cmd atIndex:NSNotFound];
                }];
            });
        } else if ([action isEqualToString:@"__APP_NOTIFICATIONS__"]) {
            __weak typeof(self) weakSelf = self;
            dispatch_async(dispatch_get_main_queue(), ^{
                [weakSelf showAppNotificationsEditorWithCommand:nil onSave:^(NSString *cmd) {
                    [weakSelf storeCommand:cmd atIndex:NSNotFound];
                }];
            });
        } else if ([action isEqualToString:@"__TIMER__"]) {
            __weak typeof(self) weakSelf = self;
            dispatch_async(dispatch_get_main_queue(), ^{
                [weakSelf showTimerEditorWithCommand:nil onSave:^(NSString *cmd) {
                    [weakSelf storeCommand:cmd atIndex:NSNotFound];
                }];
            });
        } else {
            [self.actions addObject:action];
            [self saveActions];
            [self.tableView reloadData];
        }
    };
    
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:picker];
    self.addingNav = nav;
    [self presentViewController:nav animated:YES completion:nil];
}

// A screen opened while another is up (the action picker, during an add) opens on top of it,
// so closing it goes back there
- (void)presentViewController:(UIViewController *)controller animated:(BOOL)animated completion:(void (^)(void))completion {
    UIViewController *top = self.presentedViewController;
    if (!top || top.isBeingDismissed) {
        [super presentViewController:controller animated:animated completion:completion];
        return;
    }
    while (top.presentedViewController && !top.presentedViewController.isBeingDismissed) top = top.presentedViewController;
    [top presentViewController:controller animated:animated completion:completion];
}

// Where a screen is pushed: inside the action picker during an add, otherwise here
- (UINavigationController *)flowNavigationController {
    UINavigationController *adding = self.addingNav;
    return adding && adding.presentingViewController && !adding.isBeingDismissed ? adding : self.navigationController;
}

// The action is added: the picker (and anything still on it) closes
- (void)finishAdding {
    UINavigationController *nav = self.addingNav;
    if (!nav) return;
    self.addingNav = nil;
    // After the screen that saved has started closing itself
    dispatch_async(dispatch_get_main_queue(), ^{ [self closeAddingNav:nav]; });
}

- (void)closeAddingNav:(UINavigationController *)nav {
    if (self.presentedViewController != nav || nav.isBeingDismissed) return;
    UIViewController *top = nav;
    while (top.presentedViewController) top = top.presentedViewController;
    id<UIViewControllerTransitionCoordinator> coordinator = top.transitionCoordinator ?: nav.transitionCoordinator;
    if (coordinator) {
        // Something on it is still moving: close once that's done
        [coordinator animateAlongsideTransition:nil completion:^(__unused id<UIViewControllerTransitionCoordinatorContext> context) {
            [self closeAddingNav:nav];
        }];
        return;
    }
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)saveActions {
    // Add Action Here: what was just added at the end goes where it was asked for
    if (self.pendingInsertIndex != NSNotFound && self.actions.count > self.pendingInsertBase && self.pendingInsertIndex <= (NSInteger)self.pendingInsertBase) {
        NSRange added = NSMakeRange(self.pendingInsertBase, self.actions.count - self.pendingInsertBase);
        NSArray *items = [self.actions subarrayWithRange:added];
        [self.actions removeObjectsInRange:added];
        [self.actions insertObjects:items atIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(self.pendingInsertIndex, items.count)]];
        self.pendingInsertIndex = NSNotFound;
    }
    // A Remote RC action edited as its inner command gets its client wrapper back
    [self finishPendingRemoteEdit];
    [self finishAdding]; // closes the picker once this save is done
    [self recordActionsForUndo];
    [[RCConfigManager sharedManager] setActions:_actions forTrigger:_triggerKey];
    [self updatePasteButton];
    // Require Face ID / Touch ID shows whether the list starts with Authenticate
    if (self.moreButton) [self refreshMoreMenu];
}

- (NSString *)actionTypeForItem:(id)item {
    if (![item isKindOfClass:[NSDictionary class]]) {
        return nil;
    }
    return [[((NSDictionary *)item)[@"type"] description] lowercaseString];
}

#pragma mark - Choose from Menu

// Choose from Menu's page (RCMenuEditorViewController): index is the menu's row, or NSNotFound
// for a new one, added at the end of the list
- (void)presentMenuSettingsForIndex:(NSInteger)index {
    BOOL isNew = index == NSNotFound || index < 0 || index >= (NSInteger)self.actions.count;
    NSRange range = NSMakeRange(self.actions.count, 0);
    if (!isNew) {
        NSInteger end = [self matchingEndIndexForIfAtIndex:index];
        if (end == NSNotFound) return;
        range = NSMakeRange(index, end - index + 1);
    }
    RCMenuEditorViewController *editor = [[RCMenuEditorViewController alloc] initWithBlock:isNew ? nil : [self.actions subarrayWithRange:range]];
    __weak typeof(self) weakSelf = self;
    editor.onSave = ^(NSArray *block) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || NSMaxRange(range) > self.actions.count) return;
        [self.actions replaceObjectsInRange:range withObjectsFromArray:block];
        [self saveActions];
        [self.tableView reloadData];
    };
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:editor];
    [self presentViewController:nav animated:YES completion:nil];
}

// The menu a row of one belongs to (the menu row itself, an option or End Menu), or NSNotFound
- (NSInteger)menuIndexForRow:(NSInteger)row {
    id item = self.actions[row];
    if ([self isMenuActionItem:item]) return row;
    if ([self isEndMenuActionItem:item]) return [self matchingIfIndexForEndAtIndex:row];
    if ([self isMenuOptionActionItem:item]) return [self blockStartForBranchRow:row];
    return NSNotFound;
}

// The rows of a menu's own options (not a nested menu's), in order
- (NSArray<NSNumber *> *)optionRowsForMenuAtIndex:(NSInteger)index {
    NSMutableArray *rows = [NSMutableArray array];
    NSInteger depth = 0;
    for (NSInteger i = index + 1; i < (NSInteger)self.actions.count; i++) {
        id item = self.actions[i];
        if ([self isBlockStartItem:item]) depth++;
        else if ([self isBlockEndItem:item]) { if (depth == 0) break; depth--; }
        else if (depth == 0 && [self isMenuOptionActionItem:item]) [rows addObject:@(i)];
    }
    return rows;
}

- (BOOL)isIfActionItem:(id)item {
    return [[self actionTypeForItem:item] isEqualToString:@"if"];
}

- (BOOL)isElseActionItem:(id)item {
    return [[self actionTypeForItem:item] isEqualToString:@"else"];
}

- (BOOL)isElseIfActionItem:(id)item {
    return [[self actionTypeForItem:item] isEqualToString:@"else_if"];
}

- (BOOL)isEndIfActionItem:(id)item {
    NSString *type = [self actionTypeForItem:item];
    return [type isEqualToString:@"end_if"] || [type isEqualToString:@"end"];
}

// Repeat blocks: Repeat (a count) or Repeat While (a condition) ... End Repeat
- (BOOL)isRepeatActionItem:(id)item {
    NSString *type = [self actionTypeForItem:item];
    return [type isEqualToString:@"repeat"] || [type isEqualToString:@"repeat_while"];
}

- (BOOL)isRepeatWhileActionItem:(id)item {
    return [[self actionTypeForItem:item] isEqualToString:@"repeat_while"];
}

- (BOOL)isEndRepeatActionItem:(id)item {
    return [[self actionTypeForItem:item] isEqualToString:@"end_repeat"];
}

// Choose from Menu blocks: Choose from Menu ... an Option row per choice, each followed by its
// actions ... End Menu. An Option row is a branch of its block, as Else is of an If.
- (BOOL)isMenuActionItem:(id)item {
    return [[self actionTypeForItem:item] isEqualToString:@"menu"];
}

- (BOOL)isMenuOptionActionItem:(id)item {
    return [[self actionTypeForItem:item] isEqualToString:@"menu_option"];
}

- (BOOL)isEndMenuActionItem:(id)item {
    return [[self actionTypeForItem:item] isEqualToString:@"end_menu"];
}

// Else, Else If or a menu's Option: a row that starts another branch of the block it's in
- (BOOL)isBranchActionItem:(id)item {
    return [self isElseActionItem:item] || [self isElseIfActionItem:item] || [self isMenuOptionActionItem:item];
}

// A block's first and last rows, If, Repeat or Choose from Menu: for nesting, moving and deleting
// whole blocks
- (BOOL)isBlockStartItem:(id)item {
    return [self isIfActionItem:item] || [self isRepeatActionItem:item] || [self isMenuActionItem:item];
}

- (BOOL)isBlockEndItem:(id)item {
    return [self isEndIfActionItem:item] || [self isEndRepeatActionItem:item] || [self isEndMenuActionItem:item];
}

// The start of the block a branch row (Else, Else If, Option) belongs to, or NSNotFound
- (NSInteger)blockStartForBranchRow:(NSInteger)row {
    NSInteger depth = 0;
    for (NSInteger i = row - 1; i >= 0; i--) {
        id check = self.actions[i];
        if ([self isBlockEndItem:check]) depth++;
        else if ([self isBlockStartItem:check]) {
            if (depth == 0) return i;
            depth--;
        }
    }
    return NSNotFound;
}

- (NSInteger)matchingElseIndexForIfAtIndex:(NSInteger)startIndex {
    if (startIndex < 0 || startIndex >= (NSInteger)self.actions.count) {
        return NSNotFound;
    }
    if (![self isIfActionItem:self.actions[startIndex]]) {
        return NSNotFound;
    }
    
    NSInteger depth = 0;
    for (NSInteger idx = startIndex; idx < (NSInteger)self.actions.count; idx++) {
        id item = self.actions[idx];
        if ([self isIfActionItem:item]) {
            depth++;
        } else if ([self isEndIfActionItem:item]) {
            depth--;
            if (depth == 0) return NSNotFound;
        } else if ([self isElseActionItem:item]) {
            if (depth == 1) return idx;
        }
    }
    return NSNotFound;
}

- (NSInteger)matchingEndIndexForIfAtIndex:(NSInteger)startIndex {
    if (startIndex < 0 || startIndex >= (NSInteger)self.actions.count) {
        return NSNotFound;
    }
    if (![self isBlockStartItem:self.actions[startIndex]]) {
        return NSNotFound;
    }
    
    NSInteger depth = 0;
    for (NSInteger idx = startIndex; idx < (NSInteger)self.actions.count; idx++) {
        id item = self.actions[idx];
        if ([self isBlockStartItem:item]) {
            depth++;
        } else if ([self isBlockEndItem:item]) {
            depth--;
            if (depth == 0) {
                return idx;
            }
        }
    }
    return NSNotFound;
}

- (NSInteger)matchingIfIndexForEndAtIndex:(NSInteger)endIndex {
    if (endIndex < 0 || endIndex >= (NSInteger)self.actions.count) {
        return NSNotFound;
    }
    if (![self isBlockEndItem:self.actions[endIndex]]) {
        return NSNotFound;
    }
    
    NSInteger depth = 0;
    for (NSInteger idx = endIndex; idx >= 0; idx--) {
        id item = self.actions[idx];
        if ([self isBlockEndItem:item]) {
            depth++;
        } else if ([self isBlockStartItem:item]) {
            depth--;
            if (depth == 0) {
                return idx;
            }
        }
    }
    return NSNotFound;
}

- (NSRange)ifBlockRangeForIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.actions.count) {
        return NSMakeRange(NSNotFound, 0);
    }
    
    id item = self.actions[index];
    if ([self isBlockStartItem:item]) {
        NSInteger endIndex = [self matchingEndIndexForIfAtIndex:index];
        if (endIndex != NSNotFound) {
            return NSMakeRange(index, endIndex - index + 1);
        }
    } else if ([self isBlockEndItem:item]) {
        NSInteger startIndex = [self matchingIfIndexForEndAtIndex:index];
        if (startIndex != NSNotFound) {
            return NSMakeRange(startIndex, index - startIndex + 1);
        }
    }
    
    return NSMakeRange(index, 1);
}

// A row's nesting. A menu's Option rows sit one level inside it, and each option's actions one
// further, so the options read as a list under the menu (an If's Else rows stay level with it).
- (NSInteger)indentationLevelForRow:(NSInteger)row {
    NSMutableArray<NSString *> *open = [NSMutableArray array]; // "block" or "option", innermost last
    for (NSInteger idx = 0; idx < row; idx++) {
        id item = self.actions[idx];
        if ([self isMenuOptionActionItem:item]) {
            if ([open.lastObject isEqualToString:@"option"]) [open removeLastObject];
            [open addObject:@"option"];
        } else if ([self isBlockStartItem:item]) {
            [open addObject:@"block"];
        } else if ([self isBlockEndItem:item]) {
            if ([self isEndMenuActionItem:item] && [open.lastObject isEqualToString:@"option"]) [open removeLastObject];
            if (open.count) [open removeLastObject];
        }
    }
    NSInteger depth = open.count;
    id current = self.actions[row];
    if ([self isMenuOptionActionItem:current]) {
        return [open.lastObject isEqualToString:@"option"] ? depth - 1 : depth;
    }
    if ([self isEndMenuActionItem:current]) {
        NSInteger d = [open.lastObject isEqualToString:@"option"] ? depth - 1 : depth;
        return MAX(d - 1, 0);
    }
    if ([self isBlockEndItem:current] || [self isBranchActionItem:current]) {
        return MAX(depth - 1, 0);
    }
    return depth;
}

// An option's icon: its own, or its number in a circle (1 for the menu's first option)
- (NSString *)iconForMenuOptionAtRow:(NSInteger)row {
    NSString *icon = [self.actions[row][@"icon"] description];
    if (icon.length && [UIImage systemImageNamed:icon]) return icon;
    NSInteger menu = [self blockStartForBranchRow:row];
    NSUInteger position = menu == NSNotFound ? NSNotFound : [[self optionRowsForMenuAtIndex:menu] indexOfObject:@(row)];
    NSString *numbered = position != NSNotFound && position < 50 ? [NSString stringWithFormat:@"%lu.circle.fill", (unsigned long)position + 1] : nil;
    return numbered && [UIImage systemImageNamed:numbered] ? numbered : @"circle.fill";
}

// The vibration conditions as this iOS version's Settings shows them: iOS 17's one Haptics
// setting in place of the two switches, or the switches by their name for this version
static NSArray<NSDictionary *> *RCAdaptVibrationConditions(NSArray<NSDictionary *> *definitions) {
    NSMutableArray *adapted = [NSMutableArray array];
    for (NSDictionary *def in definitions) {
        BOOL silent = [def[@"key"] isEqualToString:@"silent_vibration"], ring = [def[@"key"] isEqualToString:@"ring_vibration"];
        if (!silent && !ring) { [adapted addObject:def]; continue; }
        if ([RCConfigManager usesHapticsMenu]) {
            if (silent) [adapted addObject:@{
                @"key": @"haptics",
                @"title": @"Haptics",
                @"icon": @"iphone.radiowaves.left.and.right",
                @"section": def[@"section"] ?: @"Sound",
                @"values": @[
                    @{ @"value": @"ALWAYS", @"title": @"Always Play" },
                    @{ @"value": @"SILENT_ONLY", @"title": @"Play in Silent Mode" },
                    @{ @"value": @"RING_ONLY", @"title": @"Don't Play in Silent Mode" },
                    @{ @"value": @"NEVER", @"title": @"Never Play" }
                ]
            }];
            continue;
        }
        NSMutableDictionary *renamed = [def mutableCopy];
        renamed[@"title"] = [RCConfigManager vibrationNameForSilentMode:silent];
        [adapted addObject:renamed];
    }
    return adapted;
}

+ (NSArray<NSDictionary *> *)ifConditionDefinitions {
    RCActionsViewController *editor = [[RCActionsViewController alloc] initWithTriggerKey:@""];
    return [editor ifConditionDefinitions];
}

- (NSArray<NSDictionary *> *)ifConditionDefinitions {
    NSArray<NSDictionary *> *definitions = [@[
        @{
            @"key": @"time_between",
            @"title": @"Time of Day (Between)",
            @"icon": @"clock",
            @"section": @"Time"
        },
        @{
            @"key": @"day_of_week",
            @"title": @"Day of the Week",
            @"icon": @"calendar",
            @"section": @"Time",
            @"values": @[
                @{ @"value": @"WEEKDAYS", @"title": @"Weekdays" },
                @{ @"value": @"WEEKENDS", @"title": @"Weekends" },
                @{ @"value": @"MON", @"title": @"Monday" },
                @{ @"value": @"TUE", @"title": @"Tuesday" },
                @{ @"value": @"WED", @"title": @"Wednesday" },
                @{ @"value": @"THU", @"title": @"Thursday" },
                @{ @"value": @"FRI", @"title": @"Friday" },
                @{ @"value": @"SAT", @"title": @"Saturday" },
                @{ @"value": @"SUN", @"title": @"Sunday" }
            ]
        },
        @{
            @"key": @"lock",
            @"title": @"Lock Status",
            @"icon": @"lock.fill",
            @"section": @"Device",
            @"values": @[
                @{ @"value": @"LOCKED", @"title": @"Locked" },
                @{ @"value": @"UNLOCKED", @"title": @"Unlocked" }
            ]
        },
        @{
            @"key": @"on_lock_screen",
            @"title": @"On Lock Screen",
            @"icon": @"lock.square",
            @"section": @"Device",
            @"values": @[
                @{ @"value": @"YES", @"title": @"Yes" },
                @{ @"value": @"NO", @"title": @"No" }
            ]
        },
        @{
            @"key": @"on_home_screen",
            @"title": @"On Home Screen",
            @"icon": @"square.grid.2x2.fill",
            @"section": @"Device",
            @"values": @[
                @{ @"value": @"YES", @"title": @"Yes" },
                @{ @"value": @"NO", @"title": @"No" }
            ]
        },
        @{
            @"key": @"autolock",
            @"title": @"Auto-Lock",
            @"values": @[
                @{ @"value": @"30S", @"title": @"30 Seconds" },
                @{ @"value": @"1M", @"title": @"1 Minute" },
                @{ @"value": @"2M", @"title": @"2 Minutes" },
                @{ @"value": @"3M", @"title": @"3 Minutes" },
                @{ @"value": @"4M", @"title": @"4 Minutes" },
                @{ @"value": @"5M", @"title": @"5 Minutes" },
                @{ @"value": @"NEVER", @"title": @"Never" }
            ]
        },
        @{
            @"key": @"player",
            @"title": @"Player Status",
            @"icon": @"play.circle",
            @"section": @"Sound",
            @"values": @[
                @{ @"value": @"PLAYING", @"title": @"Playing" },
                @{ @"value": @"PAUSED", @"title": @"Paused" },
                @{ @"value": @"STOPPED", @"title": @"Stopped" }
            ]
        },
        @{
            @"key": @"wifi",
            @"title": @"Wi-Fi",
            @"icon": @"wifi",
            @"section": @"Connectivity",
            @"values": @[
                @{ @"value": @"ON", @"title": @"On" },
                @{ @"value": @"OFF_UNTIL_TOMORROW", @"title": @"Off Until Tomorrow" },
                @{ @"value": @"OFF", @"title": @"Off" }
            ]
        },
        @{
            @"key": @"wifi_network",
            @"title": @"Wi-Fi Network",
            @"icon": @"network",
            @"section": @"Connectivity",
            @"input": @"text",
            @"placeholder": @"Network name"
        },
        @{
            @"key": @"bluetooth",
            @"title": @"Bluetooth",
            @"icon": @"dot.radiowaves.left.and.right",
            @"section": @"Connectivity",
            @"values": @[
                @{ @"value": @"ON", @"title": @"On" },
                @{ @"value": @"OFF_UNTIL_TOMORROW", @"title": @"Off Until Tomorrow" },
                @{ @"value": @"OFF", @"title": @"Off" }
            ]
        },
        @{
            @"key": @"bt_device",
            @"title": @"Bluetooth Device Connected",
            @"icon": @"headphones",
            @"section": @"Connectivity",
            @"input": @"text",
            @"placeholder": @"Device name"
        },
        @{
            @"key": @"carplay",
            @"title": @"CarPlay",
            @"icon": @"car.fill",
            @"section": @"Connectivity",
            @"values": @[
                @{ @"value": @"CONNECTED", @"title": @"Connected" },
                @{ @"value": @"NOT_CONNECTED", @"title": @"Not Connected" }
            ]
        },
        @{
            @"key": @"watch",
            @"title": @"Apple Watch",
            @"icon": @"applewatch",
            @"section": @"Connectivity",
            @"values": @[
                @{ @"value": @"CONNECTED", @"title": @"Connected" },
                @{ @"value": @"NOT_CONNECTED", @"title": @"Not Connected" }
            ]
        },
        @{
            @"key": @"cellular",
            @"title": @"Cellular Data",
            @"icon": @"antenna.radiowaves.left.and.right",
            @"section": @"Connectivity",
            @"values": @[
                @{ @"value": @"ON", @"title": @"On" },
                @{ @"value": @"OFF", @"title": @"Off" }
            ]
        },
        @{
            @"key": @"location",
            @"title": @"Location Services",
            @"icon": @"location.fill",
            @"section": @"Connectivity",
            @"values": @[
                @{ @"value": @"ON", @"title": @"On" },
                @{ @"value": @"OFF", @"title": @"Off" }
            ]
        },
        @{
            @"key": @"airplane",
            @"title": @"Airplane Mode",
            @"icon": @"airplane",
            @"section": @"Connectivity",
            @"values": @[
                @{ @"value": @"ON", @"title": @"On" },
                @{ @"value": @"OFF", @"title": @"Off" }
            ]
        },
        @{
            @"key": @"dnd",
            @"title": @"Do Not Disturb",
            @"icon": @"moon.fill",
            @"section": @"Sound",
            @"values": @[
                @{ @"value": @"ON", @"title": @"On" },
                @{ @"value": @"OFF", @"title": @"Off" }
            ]
        },
        @{
            // Values: Off, Any Focus, the Focus modes (the condition picker lists them)
            @"key": @"focus",
            @"title": @"Focus",
            @"icon": @"moon.circle",
            @"section": @"Sound"
        },
        @{
            @"key": @"lpm",
            @"title": @"Low Power Mode",
            @"icon": @"battery.25",
            @"section": @"Power",
            @"values": @[
                @{ @"value": @"ON", @"title": @"On" },
                @{ @"value": @"OFF", @"title": @"Off" }
            ]
        },
        @{
            @"key": @"ringer",
            @"title": @"Ringer Switch",
            @"icon": @"bell.fill",
            @"section": @"Sound",
            @"values": @[
                @{ @"value": @"SILENT", @"title": @"Silent" },
                @{ @"value": @"RING", @"title": @"Ring" }
            ]
        },
        @{
            @"key": @"silent_vibration",
            @"title": @"Silent Vibration",
            @"icon": @"bell.slash",
            @"section": @"Sound",
            @"values": @[
                @{ @"value": @"ON", @"title": @"On" },
                @{ @"value": @"OFF", @"title": @"Off" }
            ]
        },
        @{
            @"key": @"ring_vibration",
            @"title": @"Ring Vibration",
            @"icon": @"bell",
            @"section": @"Sound",
            @"values": @[
                @{ @"value": @"ON", @"title": @"On" },
                @{ @"value": @"OFF", @"title": @"Off" }
            ]
        },
        @{
            @"key": @"orientation",
            @"title": @"Orientation",
            @"icon": @"rotate.right",
            @"section": @"Device",
            @"values": @[
                @{ @"value": @"PORTRAIT", @"title": @"Portrait" },
                @{ @"value": @"LANDSCAPE", @"title": @"Landscape" }
            ]
        },
        @{
            @"key": @"rotation_lock",
            @"title": @"Rotation Lock",
            @"icon": @"lock.rotation",
            @"section": @"Device",
            @"values": @[
                @{ @"value": @"LOCKED", @"title": @"Locked" },
                @{ @"value": @"UNLOCKED", @"title": @"Unlocked" }
            ]
        },
        @{
            @"key": @"control_center",
            @"title": @"Control Center",
            @"icon": @"switch.2",
            @"section": @"Device",
            @"values": @[
                @{ @"value": @"OPEN", @"title": @"Open" },
                @{ @"value": @"CLOSED", @"title": @"Closed" }
            ]
        },
        @{
            @"key": @"island",
            @"title": @"Dynamic Island",
            @"icon": @"capsule.fill",
            @"section": @"Device",
            @"values": @[
                @{ @"value": @"ACTIVE", @"title": @"Live Activity Running" },
                @{ @"value": @"NONE", @"title": @"No Live Activity" },
                @{ @"value": @"EXPANDED", @"title": @"Expanded" },
                @{ @"value": @"NOT_EXPANDED", @"title": @"Not Expanded" }
            ]
        },
        @{
            @"key": @"notification_center",
            @"title": @"Notification Center",
            @"icon": @"bell.badge",
            @"section": @"Device",
            @"values": @[
                @{ @"value": @"OPEN", @"title": @"Open" },
                @{ @"value": @"CLOSED", @"title": @"Closed" }
            ]
        },
        @{
            @"key": @"appearance",
            @"title": @"Appearance",
            @"icon": @"circle.lefthalf.fill",
            @"section": @"Device",
            @"values": @[
                @{ @"value": @"DARK", @"title": @"Dark" },
                @{ @"value": @"LIGHT", @"title": @"Light" }
            ]
        },
        @{
            @"key": @"night_shift",
            @"title": @"Night Shift",
            @"icon": @"moon.stars.fill",
            @"section": @"Device",
            @"values": @[
                @{ @"value": @"ON", @"title": @"On" },
                @{ @"value": @"OFF", @"title": @"Off" }
            ]
        },
        @{
            @"key": @"flashlight",
            @"title": @"Flashlight",
            @"icon": @"flashlight.on.fill",
            @"section": @"Device",
            @"values": @[
                @{ @"value": @"ON", @"title": @"On" },
                @{ @"value": @"OFF", @"title": @"Off" }
            ]
        },
        @{
            @"key": @"camera",
            @"title": @"Camera",
            @"icon": @"camera.fill",
            @"section": @"Device",
            @"values": @[
                @{ @"value": @"ON", @"title": @"In Use" },
                @{ @"value": @"FRONT", @"title": @"Front in Use" },
                @{ @"value": @"REAR", @"title": @"Rear in Use" },
                @{ @"value": @"OFF", @"title": @"Not in Use" }
            ]
        },
        @{
            @"key": @"screenrecord",
            @"title": @"Screen Recording",
            @"icon": @"record.circle",
            @"section": @"Device",
            @"values": @[
                @{ @"value": @"ACTIVE", @"title": @"Recording" },
                @{ @"value": @"INACTIVE", @"title": @"Not Recording" }
            ]
        },
        @{
            @"key": @"charging",
            @"title": @"Charging",
            @"icon": @"bolt.fill",
            @"section": @"Power",
            @"values": @[
                @{ @"value": @"CHARGING", @"title": @"Charging" },
                @{ @"value": @"NOT_CHARGING", @"title": @"Not Charging" }
            ]
        },
        @{
            @"key": @"battery",
            @"title": @"Battery Level",
            @"icon": @"battery.100",
            @"section": @"Power",
            @"input": @"threshold"
        },
        @{
            @"key": @"watch_charging",
            @"title": @"Apple Watch Charging",
            @"icon": @"applewatch",
            @"section": @"Power",
            @"values": @[
                @{ @"value": @"CHARGING", @"title": @"Charging" },
                @{ @"value": @"NOT_CHARGING", @"title": @"Not Charging" }
            ]
        },
        @{
            @"key": @"watch_battery",
            @"title": @"Apple Watch Battery Level",
            @"icon": @"applewatch",
            @"section": @"Power",
            @"input": @"threshold"
        },
        @{
            @"key": @"volume",
            @"title": @"Volume Level",
            @"icon": @"speaker.wave.2.fill",
            @"section": @"Sound",
            @"input": @"threshold"
        },
        @{
            @"key": @"front_app",
            @"title": @"Front Application",
            @"icon": @"square.grid.2x2",
            @"section": @"Device"
        },
        @{
            @"key": @"screen_text",
            @"title": @"Text on Screen",
            @"icon": ([UIImage systemImageNamed:@"text.viewfinder"] ? @"text.viewfinder" : @"doc.text.magnifyingglass"), // iOS 15+
            @"section": @"Device",
            @"input": @"text",
            @"inputPrompt": @"Enter Text…",
            @"placeholder": @"e.g. Wi-Fi",
            @"inputMessage": @"True when this text shows anywhere on the screen (case doesn't matter)."
        },
        @{
            @"key": @"proximity",
            @"title": @"Proximity Sensor",
            @"icon": @"ear",
            @"section": @"Device",
            @"values": @[
                @{ @"value": @"NEAR", @"title": @"Near" },
                @{ @"value": @"FAR", @"title": @"Far" }
            ]
        },
        @{
            @"key": @"screen",
            @"title": @"Screen",
            @"icon": @"iphone",
            @"section": @"Device",
            @"values": @[
                @{ @"value": @"ON", @"title": @"On" },
                @{ @"value": @"OFF", @"title": @"Off" }
            ]
        },
        @{
            // A variable from Set Variable: name, comparison and value (the editor's prompts)
            @"key": @"variable",
            @"title": @"Variable",
            @"icon": @"x.squareroot",
            @"section": @"Variables",
            @"input": @"variable"
        }
    ] arrayByAddingObjectsFromArray:[self addOnConditionDefinitions]];
    // The Watch conditions only make sense where the Apple Watch app is installed
    if (![RCConfigManager watchFeaturesAvailable]) {
        NSMutableArray<NSDictionary *> *kept = [NSMutableArray array];
        for (NSDictionary *definition in definitions) {
            NSString *condKey = definition[@"key"];
            if ([condKey isEqualToString:@"watch"] || [condKey hasPrefix:@"watch_"]) continue;
            [kept addObject:definition];
        }
        definitions = kept;
    }
    // The Dynamic Island condition only where there's an island
    if (![RCConfigManager hasDynamicIsland]) {
        definitions = [definitions filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"key != %@", @"island"]];
    }
    return RCAdaptVibrationConditions(definitions);
}

// Add-on conditions (ADDONS.md), one section per add-on
- (NSArray<NSDictionary *> *)addOnConditionDefinitions {
    NSMutableArray *definitions = [NSMutableArray array];
    for (NSDictionary *condition in [RCAddOnCatalog conditions]) {
        NSArray *parts = [condition[@"name"] componentsSeparatedByString:@": "];
        NSMutableDictionary *definition = [@{
            @"key": condition[@"key"],
            @"title": parts.count > 1 ? parts[1] : condition[@"name"],
            @"icon": condition[@"icon"] ?: [RCAddOnCatalog defaultSymbol],
            @"image": condition[@"image"] ?: [NSNull null],
            @"section": parts.count > 1 ? parts[0] : @"Add-ons",
        } mutableCopy];
        if ([condition[@"type"] isEqualToString:@"number"]) {
            definition[@"input"] = @"threshold";
        } else {
            NSMutableArray *values = [NSMutableArray array];
            for (NSString *label in condition[@"choices"]) [values addObject:@{ @"value": label.uppercaseString, @"title": label }];
            definition[@"values"] = values;
        }
        [definitions addObject:definition];
    }
    return definitions;
}

- (void)configurePopoverSourceForAlert:(UIAlertController *)alert {
    if (alert.popoverPresentationController) {
        alert.popoverPresentationController.sourceView = self.view;
        alert.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1);
    }
}

- (NSDictionary *)buildIfActionWithCondition:(NSDictionary *)condition expectedValue:(NSDictionary *)expectedValue {
    return @{
        @"type": @"if",
        @"conditionKey": condition[@"key"] ?: @"",
        @"conditionTitle": condition[@"title"] ?: @"Condition",
        @"expectedValue": expectedValue[@"value"] ?: @"",
        @"expectedTitle": expectedValue[@"title"] ?: @"Value"
    };
}

// Puts an If / Else If row in place: replaces the one being edited, or inserts it
// at insertIndex or the end. Only a new top-level If owns an End If marker; an
// Else If belongs to the existing block and must not create another terminator.
- (void)applyIfAction:(NSDictionary *)ifAction existingIndex:(NSInteger)existingIndex insertIndex:(NSInteger)insertIndex {
    // An edited condition stays disabled if it was
    if (existingIndex != NSNotFound && existingIndex >= 0 && existingIndex < (NSInteger)self.actions.count) {
        id old = self.actions[existingIndex];
        if ([old isKindOfClass:[NSDictionary class]] && old[@"disabled"]) {
            NSMutableDictionary *kept = [ifAction mutableCopy];
            kept[@"disabled"] = old[@"disabled"];
            ifAction = kept;
        }
    }
    // Wait Until: one row, no End. A new one goes in with the defaults and opens in place,
    // like a delay added from the picker; an edited one keeps its time limit and choice.
    if ([[ifAction[@"type"] description].lowercaseString isEqualToString:@"wait_until"]) {
        BOOL editing = existingIndex != NSNotFound && existingIndex >= 0 && existingIndex < (NSInteger)self.actions.count;
        if (editing) {
            NSMutableDictionary *item = [ifAction mutableCopy];
            id old = self.actions[existingIndex];
            item[@"timeout"] = ([old isKindOfClass:[NSDictionary class]] && old[@"timeout"]) ? old[@"timeout"] : @60;
            if ([old isKindOfClass:[NSDictionary class]] && old[@"timeoutAction"]) item[@"timeoutAction"] = old[@"timeoutAction"];
            self.actions[existingIndex] = item;
            [self saveActions];
            [self.tableView reloadData];
        } else {
            NSMutableDictionary *item = [ifAction mutableCopy];
            item[@"timeout"] = ifAction[@"timeout"] ?: @60;
            item[@"timeoutAction"] = ifAction[@"timeoutAction"] ?: @"continue";
            NSInteger at = (insertIndex != NSNotFound && insertIndex >= 0 && insertIndex <= (NSInteger)self.actions.count) ? insertIndex : (NSInteger)self.actions.count;
            [self.actions insertObject:item atIndex:at];
            [self saveActions];
            [self.tableView reloadData];
            // Open it once the picker that chose the condition has finished going back
            __weak typeof(self) weakSelf = self;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) strongSelf = weakSelf;
                if (!strongSelf || at < 0 || at >= (NSInteger)strongSelf.actions.count) return;
                if (![[strongSelf actionTypeForItem:strongSelf.actions[at]] isEqualToString:@"wait_until"]) return;
                [strongSelf.tableView layoutIfNeeded];
                if (![strongSelf toggleInlineEditorForWaitUntil:strongSelf.actions[at] index:at]) {
                    // No inline item for it: take it back out and ask on the time limit sheet
                    [strongSelf.actions removeObjectAtIndex:at];
                    [strongSelf saveActions];
                    [strongSelf.tableView reloadData];
                    [strongSelf presentWaitLimitForAction:ifAction existingIndex:NSNotFound insertIndex:insertIndex];
                }
            });
        }
        return;
    }
    BOOL isElseIf = [[ifAction[@"type"] description].lowercaseString isEqualToString:@"else_if"];
    // A Repeat While block ends with End Repeat (same condition fields as If)
    NSDictionary *endMarker = [self isRepeatActionItem:ifAction] ? @{ @"type": @"end_repeat" } : @{ @"type": @"end_if" };
    if (existingIndex != NSNotFound && existingIndex >= 0 && existingIndex < (NSInteger)self.actions.count) {
        self.actions[existingIndex] = ifAction;
    } else if (insertIndex != NSNotFound && insertIndex >= 0 && insertIndex <= (NSInteger)self.actions.count) {
        [self.actions insertObject:ifAction atIndex:insertIndex];
        if (!isElseIf) {
            [self.actions insertObject:endMarker atIndex:insertIndex + 1];
        }
    } else {
        [self.actions addObject:ifAction];
        if (!isElseIf) {
            [self.actions addObject:endMarker];
        }
    }
    [self saveActions];
    BOOL newLoop = [self isRepeatActionItem:ifAction] && !(existingIndex != NSNotFound && existingIndex >= 0 && existingIndex < (NSInteger)self.actions.count);
    if (newLoop) [self defaultToRestartForLoop];
    [self.tableView reloadData];
}

// The value of the block being edited, if it's for this condition (to prefill inputs)
- (NSString *)existingExpectedValueForCondition:(NSString *)key index:(NSInteger)existingIndex {
    if (existingIndex == NSNotFound || existingIndex < 0 || existingIndex >= (NSInteger)self.actions.count) return nil;
    NSDictionary *act = self.actions[existingIndex];
    if (![act isKindOfClass:[NSDictionary class]] || ![act[@"conditionKey"] isEqualToString:key]) return nil;
    return act[@"expectedValue"];
}

- (void)presentIfValuePickerForCondition:(NSDictionary *)condition existingIndex:(NSInteger)existingIndex insertIndex:(NSInteger)insertIndex type:(NSString *)type {
    NSString *actionType = type ?: @"if";

    // Text: a name to match (Wi-Fi network, Bluetooth device), case-insensitive
    if ([condition[@"input"] isEqualToString:@"text"]) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:condition[@"title"]
                                                                       message:condition[@"inputMessage"] ?: @"Matches the exact name (case doesn't matter)."
                                                                preferredStyle:UIAlertControllerStyleAlert];
        NSString *existing = [self existingExpectedValueForCondition:condition[@"key"] index:existingIndex];
        [alert addTextFieldWithConfigurationHandler:^(UITextField *textField) {
            textField.placeholder = condition[@"placeholder"];
            textField.autocorrectionType = UITextAutocorrectionTypeNo;
            textField.text = existing;
        }];
        __weak typeof(self) weakSelf = self;
        [alert addAction:[UIAlertAction actionWithTitle:@"Save" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            NSString *name = [alert.textFields[0].text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (name.length == 0) return;
            [weakSelf applyIfAction:@{ @"type": actionType, @"conditionKey": condition[@"key"], @"conditionTitle": condition[@"title"],
                                       @"expectedValue": name, @"expectedTitle": name }
                      existingIndex:existingIndex insertIndex:insertIndex];
        }]];
        [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
        [self configurePopoverSourceForAlert:alert];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }

    // Variable: how to compare, then the name (and the value to compare with)
    if ([condition[@"input"] isEqualToString:@"variable"]) {
        [self presentVariableConditionForType:actionType existingIndex:existingIndex insertIndex:insertIndex];
        return;
    }

    // Threshold: above / below a percentage (battery, volume)
    if ([condition[@"input"] isEqualToString:@"threshold"]) {
        // The one being edited, when it's the same condition: its direction and number
        NSString *current = nil;
        NSInteger choice = 0;
        if (existingIndex != NSNotFound && existingIndex >= 0 && existingIndex < (NSInteger)self.actions.count) {
            id item = self.actions[existingIndex];
            if ([item isKindOfClass:[NSDictionary class]] && [[item[@"conditionKey"] description] isEqualToString:condition[@"key"]]) {
                NSString *raw = [[item[@"expectedValue"] description] uppercaseString];
                if ([raw hasPrefix:@"BELOW "]) choice = 1;
                NSRange space = [raw rangeOfString:@" "];
                if (space.location != NSNotFound) current = [[item[@"expectedValue"] description] substringFromIndex:space.location + 1];
            }
        }
        RCNumberSettingViewController *editor = [[RCNumberSettingViewController alloc] initWithTitle:condition[@"title"] label:@"Percent" value:current otherActions:self.actions];
        editor.choices = @[@"Above", @"Below"];
        editor.selectedChoice = choice;
        editor.placeholder = @"50";
        editor.maximum = 100;
        editor.note = @"True when the level is above or below this percentage.";
        editor.allowsRound = [self roundAvailableAtIndex:existingIndex != NSNotFound ? existingIndex : insertIndex];
        __weak typeof(self) weakSelf = self;
        editor.onSave = ^(id typed, NSInteger picked) {
            // A variable stays as typed ("ABOVE {limit}"); the tweak fills it in when it checks
            NSString *word = picked == 1 ? @"Below" : @"Above";
            NSString *value = [typed description];
            [weakSelf applyIfAction:@{ @"type": actionType, @"conditionKey": condition[@"key"], @"conditionTitle": condition[@"title"],
                                       @"expectedValue": [NSString stringWithFormat:@"%@ %@", word.uppercaseString, value],
                                       @"expectedTitle": [NSString stringWithFormat:@"%@ %@%%", word.lowercaseString, value] }
                      existingIndex:existingIndex insertIndex:insertIndex];
        };
        [self presentNumberSetting:editor after:0.35];
        return;
    }
    
    if ([condition[@"key"] isEqualToString:@"time_between"]) {
        NSString *current = nil;
        if (existingIndex != NSNotFound && existingIndex >= 0 && existingIndex < (NSInteger)self.actions.count) {
            id item = self.actions[existingIndex];
            if ([item isKindOfClass:[NSDictionary class]] && [[item[@"conditionKey"] description] isEqualToString:@"time_between"]) current = [item[@"expectedValue"] description];
        }
        RCTimeRangeViewController *editor = [[RCTimeRangeViewController alloc] initWithRange:current];
        __weak typeof(self) weakSelf = self;
        editor.onSave = ^(NSString *value, NSString *title) {
            [weakSelf applyIfAction:@{ @"type": actionType, @"conditionKey": @"time_between", @"conditionTitle": @"Time of Day",
                                       @"expectedValue": value, @"expectedTitle": title }
                      existingIndex:existingIndex insertIndex:insertIndex];
        };
        [self presentNumberSetting:editor after:0.35];
        return;
    }
    
    if ([condition[@"key"] isEqualToString:@"front_app"]) {
        // Any of several apps: expectedValues holds them all, expectedValue the first (older builds)
        RCAppPickerViewController *appPicker = [[RCAppPickerViewController alloc] init];
        appPicker.allowsMultipleApps = YES;
        appPicker.allowsAnyApp = YES;
        if (existingIndex != NSNotFound && existingIndex >= 0 && existingIndex < (NSInteger)self.actions.count) {
            id old = self.actions[existingIndex];
            if ([old isKindOfClass:[NSDictionary class]] && [old[@"conditionKey"] isEqual:@"front_app"]) {
                NSArray *oldIds = [old[@"expectedValues"] isKindOfClass:[NSArray class]] ? old[@"expectedValues"]
                    : ([old[@"expectedValue"] isKindOfClass:[NSString class]] ? @[old[@"expectedValue"]] : nil);
                appPicker.selectedBundleIds = oldIds;
            }
        }
        __weak typeof(self) weakSelf = self;
        appPicker.onAppsSelected = ^(NSArray<NSString *> *names, NSArray<NSString *> *bundleIds) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf || bundleIds.count == 0) return;
            
            NSMutableDictionary *ifAction = [@{
                @"type": actionType,
                @"conditionKey": @"front_app",
                @"conditionTitle": @"Front Application",
                @"expectedValue": bundleIds.firstObject,
                @"expectedTitle": [names componentsJoinedByString:@", "]
            } mutableCopy];
            if (bundleIds.count > 1) ifAction[@"expectedValues"] = bundleIds;
            
            [strongSelf applyIfAction:ifAction existingIndex:existingIndex insertIndex:insertIndex];
            [strongSelf.navigationController popToViewController:strongSelf animated:YES];
        };
        appPicker.suppressAutoPop = YES; // back to this editor, past the condition picker
        [[self flowNavigationController] pushViewController:appPicker animated:YES];
        return;
    }

    NSArray *values = condition[@"values"] ?: @[];
    NSString *title = [NSString stringWithFormat:@"%@ is...", condition[@"title"] ?: @"Condition"];
    UIAlertController *picker = [UIAlertController alertControllerWithTitle:title
                                                                     message:nil
                                                              preferredStyle:UIAlertControllerStyleActionSheet];
    
    __weak typeof(self) weakSelf = self;
    for (NSDictionary *value in values) {
        [picker addAction:[UIAlertAction actionWithTitle:value[@"title"]
                                                  style:UIAlertActionStyleDefault
                                                handler:^(__unused UIAlertAction * _Nonnull action) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            
            NSDictionary *ifAction = @{
                @"type": actionType,
                @"conditionKey": condition[@"key"] ?: @"",
                @"conditionTitle": condition[@"title"] ?: @"Condition",
                @"expectedValue": value[@"value"] ?: @"",
                @"expectedTitle": value[@"title"] ?: @"Value"
            };
            [strongSelf applyIfAction:ifAction existingIndex:existingIndex insertIndex:insertIndex];
        }]];
    }
    
    [picker addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self configurePopoverSourceForAlert:picker];
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)presentIfConditionPickerForIndex:(NSInteger)existingIndex insertIndex:(NSInteger)insertIndex type:(NSString *)type {
    NSString *title = [type isEqualToString:@"else_if"] ? @"Else If Condition" : [type isEqualToString:@"repeat_while"] ? @"Repeat While" : [type isEqualToString:@"wait_until"] ? @"Wait Until" : @"If Condition";
    NSDictionary *existing = nil;
    if (existingIndex != NSNotFound && existingIndex >= 0 && existingIndex < (NSInteger)self.actions.count && [self.actions[existingIndex] isKindOfClass:[NSDictionary class]]) {
        existing = self.actions[existingIndex];
    }
    NSArray *conditions = [self ifConditionDefinitions];
    if (![RCConfigManager supportsFocus]) {
        conditions = [conditions filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"key != 'focus'"]];
    }
    __weak typeof(self) weakSelf = self;
    NSString *actionType = type ?: @"if";
    // The list, or (Settings > Layout > Conditions: Compact) the grid
    UIViewController *picker = [RCConditionPickerViewController pickerWithConditions:conditions title:title existing:existing
        onValueSelected:^(NSDictionary *condition, NSDictionary *value) {
            [weakSelf applyIfAction:@{ @"type": actionType, @"conditionKey": condition[@"key"] ?: @"", @"conditionTitle": condition[@"title"] ?: @"Condition",
                                       @"expectedValue": value[@"value"] ?: @"", @"expectedTitle": value[@"title"] ?: @"Value" }
                      existingIndex:existingIndex insertIndex:insertIndex];
        }
        // Time range, names, levels, apps: the editor's own prompts
        onInputRequested:^(NSDictionary *condition) {
            [weakSelf presentIfValuePickerForCondition:condition existingIndex:existingIndex insertIndex:insertIndex type:type];
        }];
    [[self flowNavigationController] pushViewController:picker animated:YES];
}

// Wait Until's time limit, in seconds: for a new Wait Until (then added) or the one at existingIndex
- (void)presentWaitLimitForAction:(NSDictionary *)waitAction existingIndex:(NSInteger)existingIndex insertIndex:(NSInteger)insertIndex {
    RCNumberSettingViewController *editor = [[RCNumberSettingViewController alloc] initWithTitle:@"Time Limit" label:@"Seconds"
                                                                                             value:[waitAction[@"timeout"] description] ?: @"60" otherActions:self.actions];
    editor.placeholder = @"60";
    editor.minimum = 1;
    editor.maximum = 86400;
    editor.choices = @[@"Continue", @"Stop"];
    editor.selectedChoice = [[[waitAction[@"timeoutAction"] description] lowercaseString] isEqualToString:@"stop"] ? 1 : 0;
    editor.stepperStyle = YES; // the delay editor's big readout and step buttons
    editor.note = @"The longest to wait, up to a day. If the time runs out, Continue runs the next actions anyway; Stop ends this run.";
    editor.allowsRound = [self roundAvailableAtIndex:existingIndex != NSNotFound ? existingIndex : insertIndex];
    editor.saveTitle = existingIndex == NSNotFound ? @"Add" : @"Save";
    __weak typeof(self) weakSelf = self;
    editor.onSave = ^(id seconds, NSInteger choice) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        NSMutableDictionary *item = [waitAction mutableCopy];
        item[@"timeout"] = seconds;
        item[@"timeoutAction"] = choice == 1 ? @"stop" : @"continue";
        if (existingIndex != NSNotFound && existingIndex >= 0 && existingIndex < (NSInteger)strongSelf.actions.count) {
            strongSelf.actions[existingIndex] = item;
        } else if (insertIndex != NSNotFound && insertIndex >= 0 && insertIndex <= (NSInteger)strongSelf.actions.count) {
            [strongSelf.actions insertObject:item atIndex:insertIndex];
        } else {
            [strongSelf.actions addObject:item];
        }
        [strongSelf saveActions];
        [strongSelf.tableView reloadData];
    };
    // After the condition picker has closed (it may still be going back)
    [self presentNumberSetting:editor after:0.35];
}

// A number setting's screen, as a half-height sheet where it can be
- (void)presentNumberSetting:(UIViewController *)editor after:(NSTimeInterval)delay {
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:editor];
    if (@available(iOS 15.0, *)) {
        UISheetPresentationController *sheet = nav.sheetPresentationController;
        sheet.detents = @[[UISheetPresentationControllerDetent mediumDetent], [UISheetPresentationControllerDetent largeDetent]];
        sheet.prefersGrabberVisible = YES;
    }
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf presentViewController:nav animated:YES completion:nil];
    });
}

// Whether an action at index (NSNotFound: the end) sits inside a Repeat or Repeat While, where {round} has a value
- (BOOL)roundAvailableAtIndex:(NSInteger)index {
    NSInteger end = index == NSNotFound ? (NSInteger)self.actions.count : MAX(0, MIN(index, (NSInteger)self.actions.count));
    NSInteger depth = 0;
    for (NSInteger i = 0; i < end; i++) {
        id item = self.actions[i];
        if ([self isRepeatActionItem:item]) depth++;
        else if ([[self actionTypeForItem:item] isEqualToString:@"end_repeat"]) depth = MAX(0, depth - 1);
    }
    return depth > 0;
}

// The client and inner command of a Remote RC action, or nil for a local one.
// Handles the stored "rc-run <clientId> <command>" form.
- (NSDictionary *)remotePartsForAction:(id)item {
    NSString *command = [item isKindOfClass:[NSDictionary class]] ? ((NSDictionary *)item)[@"command"] : item;
    if (![command isKindOfClass:[NSString class]] || ![command hasPrefix:@"rc-run "]) return nil;
    NSString *payload = [command substringFromIndex:7];
    NSRange firstSpace = [payload rangeOfString:@" "];
    if (firstSpace.location == NSNotFound) return nil;
    NSString *clientId = [payload substringToIndex:firstSpace.location];
    NSString *inner = [payload substringFromIndex:firstSpace.location + 1];
    if (clientId.length == 0 || inner.length == 0) return nil;
    return @{ @"clientId": clientId, @"command": inner };
}

- (NSString *)remoteClientNameForId:(NSString *)clientId {
    NSDictionary *client = [[RCConfigManager sharedManager] rcClientForId:clientId];
    return client[@"name"] ?: client[@"host"] ?: @"Missing Client";
}

// While a Remote RC action is edited, the row holds its inner command so the normal
// editors see exactly what they would for a local action. The wrapper goes back on save.
- (void)beginRemoteEditAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.actions.count) return;
    NSDictionary *parts = [self remotePartsForAction:self.actions[index]];
    if (!parts) return;
    self.pendingRemoteEditIndex = index;
    self.pendingRemoteEditClientId = parts[@"clientId"];
    id item = self.actions[index];
    if ([item isKindOfClass:[NSDictionary class]]) {
        NSMutableDictionary *d = [item mutableCopy];
        d[@"command"] = parts[@"command"];
        self.actions[index] = d;
    } else {
        self.actions[index] = parts[@"command"];
    }
}

- (void)clearPendingRemoteEdit {
    self.pendingRemoteEditIndex = -1;
    self.pendingRemoteEditClientId = nil;
}

- (void)finishPendingRemoteEdit {
    if (self.pendingRemoteEditClientId.length == 0) return;
    NSInteger index = self.pendingRemoteEditIndex;
    if (index >= 0 && index < (NSInteger)self.actions.count) {
        id item = self.actions[index];
        NSString *command = [item isKindOfClass:[NSDictionary class]] ? ((NSDictionary *)item)[@"command"] : item;
        if ([command isKindOfClass:[NSString class]] && ![command hasPrefix:@"rc-run "]) {
            NSString *wrapped = [NSString stringWithFormat:@"rc-run %@ %@", self.pendingRemoteEditClientId, command];
            if ([item isKindOfClass:[NSDictionary class]]) {
                NSMutableDictionary *d = [item mutableCopy];
                d[@"command"] = wrapped;
                self.actions[index] = d;
            } else {
                self.actions[index] = wrapped;
            }
        }
    }
    [self clearPendingRemoteEdit];
}

// Puts a command at index (keeping any settings around it), or adds it at the end
- (void)storeCommand:(NSString *)command atIndex:(NSInteger)index {
    if (index != NSNotFound && index >= 0 && index < (NSInteger)self.actions.count) {
        id original = self.actions[index];
        if ([original isKindOfClass:[NSDictionary class]] && [original[@"command"] isKindOfClass:[NSString class]]) {
            NSMutableDictionary *d = [original mutableCopy];
            d[@"command"] = command;
            self.actions[index] = d;
        } else {
            self.actions[index] = command;
        }
    } else {
        [self.actions addObject:command];
    }
    [self saveActions];
    [self.tableView reloadData];
}

// Volume, Ringer Volume, Brightness and Night Shift warmth: their command's prefix, for the picker's item or a stored command
- (NSString *)levelPrefixForCommand:(NSString *)command {
    if (![command isKindOfClass:[NSString class]]) return nil;
    NSDictionary *placeholders = @{ @"__SET_VOLUME__": @"set-vol ", @"__SET_RINGER_VOLUME__": @"ringer volume ", @"__SET_BRIGHTNESS__": @"brightness ", @"__SET_NIGHT_SHIFT_WARMTH__": @"night shift warmth " };
    if (placeholders[command]) return placeholders[command];
    // A stored command: the prefix, then a number or a variable
    static NSRegularExpression *value;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ value = [NSRegularExpression regularExpressionWithPattern:@"^(\\d+(\\.\\d+)?|\\{[A-Za-z_][A-Za-z0-9_]*\\})$" options:0 error:nil]; });
    for (NSString *prefix in placeholders.allValues) {
        if (![command hasPrefix:prefix]) continue;
        NSString *rest = [[command substringFromIndex:prefix.length] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if ([value firstMatchInString:rest options:0 range:NSMakeRange(0, rest.length)]) return prefix;
    }
    return nil;
}

#pragma mark - A value row that opens in place

// A tap on a delay, level, choice or text row. NO: the row holds no single value, so its own
// editor opens as before.
- (BOOL)toggleInlineEditorForCommand:(NSString *)command index:(NSInteger)index {
    RCInlineRowItem *item = [self inlineRowItemForCommand:command];
    if (!item) return NO;
    // The tap itself lands with a tick, as the prototype sequence's rows do
    UISelectionFeedbackGenerator *tick = [[UISelectionFeedbackGenerator alloc] init];
    [tick selectionChanged];
    if (self.inlineEditorIndex == index && self.inlineRowEditor) {
        [self commitInlineRowEditor];
        return YES;
    }
    [self expandInlineRowEditorForItem:item command:command index:index];
    return YES;
}

// A Wait Until row's time limit and Continue / Stop choice, opened in place like a delay or a
// toggle. The value is a dictionary action, so the item builds the whole action back and the
// open editor is tracked by the action's own description, as a command row tracks its command.
- (RCInlineRowItem *)inlineWaitUntilItemForAction:(NSDictionary *)dict index:(NSInteger)index {
    if (![dict isKindOfClass:[NSDictionary class]] || ![[self actionTypeForItem:dict] isEqualToString:@"wait_until"]) return nil;
    RCInlineRowItem *item = [[RCInlineRowItem alloc] init];
    item.kind = RCInlineRowKindNumber;
    item.name = @"Wait Until";
    item.caption = @"Time Limit";
    item.unit = @"s";
    item.unitNeedsSpace = YES;
    item.minimumValue = 1;
    item.maximumValue = 86400;
    item.step = 1;
    item.decimals = 0;
    item.allowsDecimals = NO;
    item.allowsRound = [self roundAvailableAtIndex:index];
    id timeout = dict[@"timeout"];
    if ([timeout isKindOfClass:[NSString class]] && [(NSString *)timeout hasPrefix:@"{"]) {
        NSString *name = [(NSString *)timeout stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"{}"]];
        if (!name.length) return nil;
        item.variableName = name;
    } else {
        double value = [timeout doubleValue];
        item.numberValue = value >= 1 ? value : 60; // a missing or unreadable limit waits the tweak's 60 s default
    }
    item.options = @[@"Continue", @"Stop"];
    item.optionValues = @[@"continue", @"stop"];
    item.choiceIndex = [[[dict[@"timeoutAction"] description] lowercaseString] isEqualToString:@"stop"] ? 1 : 0;
    item.choiceCaption = @"If Time Runs Out";
    NSDictionary *original = [dict copy];
    item.actionBuilder = ^id(RCInlineRowItem *row) {
        NSMutableDictionary *built = [original mutableCopy];
        if (row.variableName.length) {
            if ([row.variableName isEqualToString:@"round"] && !row.allowsRound) return nil;
            if (!RCSetVariableNameValid(row.variableName)) return nil;
            built[@"timeout"] = [NSString stringWithFormat:@"{%@}", row.variableName];
        } else {
            if (row.numberValue < row.minimumValue || row.numberValue > row.maximumValue || floor(row.numberValue) != row.numberValue) return nil;
            built[@"timeout"] = @(llround(row.numberValue));
        }
        built[@"timeoutAction"] = row.choiceIndex == 1 ? @"stop" : @"continue";
        return built;
    };
    return item;
}

// The pill on a Wait Until row: its time limit, with Stop called out because the title's tail
// ("then stop") is the part the pill pushes off the row
- (NSString *)inlineWaitUntilChipText:(RCInlineRowItem *)item {
    NSString *text = [item displayValue];
    if (item.choiceIndex == 1) text = [text stringByAppendingString:@" · Stop"];
    return text;
}

- (BOOL)toggleInlineEditorForWaitUntil:(NSDictionary *)dict index:(NSInteger)index {
    RCInlineRowItem *item = [self inlineWaitUntilItemForAction:dict index:index];
    if (!item) return NO;
    UISelectionFeedbackGenerator *tick = [[UISelectionFeedbackGenerator alloc] init];
    [tick selectionChanged];
    if (self.inlineEditorIndex == index && self.inlineRowEditor) {
        [self commitInlineRowEditor];
        return YES;
    }
    [self expandInlineRowEditorForItem:item command:[dict description] index:index];
    return YES;
}

- (RCInlineRowEditor *)prepareInlineRowEditorForItem:(RCInlineRowItem *)item command:(NSString *)command index:(NSInteger)index {
    if (item.kind == RCInlineRowKindNumber) item.allowsRound = [self roundAvailableAtIndex:index];
    RCInlineRowEditor *panel = [[RCInlineRowEditor alloc] initWithItem:item style:RCInlineRowEditorStyleCompact otherActions:self.actions];
    __weak typeof(self) weakSelf = self;
    panel.onChange = ^{ [weakSelf inlineRowEditorChanged]; };
    panel.onCommit = ^{ [weakSelf commitInlineRowEditor]; };
    self.inlineEditorIndex = index;
    self.inlineEditorCommand = command;
    self.inlineRowItem = item;
    self.inlineRowEditor = panel;
    self.inlineEditorRowHeight = 70.0;
    return panel;
}

// Newly added inline-editable items enter the sequence already expanded instead of popping up a
// modal sheet first
- (BOOL)isPicking {
    return !self.openedPicker || self.presentedViewController != nil;
}

// What a picked action would have you set in its row: a level, or a switch's state
- (RCInlineRowItem *)valueItemForPickedAction:(NSString *)action {
    if (![action isKindOfClass:[NSString class]]) return nil;
    NSString *command = [self inlineDefaultCommandForPlaceholder:action] ?: action;
    RCInlineRowItem *item = [self inlineNumberItemForCommand:command] ?: [self inlineChoiceItemForCommand:command];
    return item.kind == RCInlineRowKindChoice && item.options.count < 2 ? nil : item;
}

- (void)askForValueOfPickedAction:(NSString *)action {
    RCInlineRowItem *item = [self valueItemForPickedAction:action];
    __weak typeof(self) weakSelf = self;
    void (^add)(NSString *) = ^(NSString *command) {
        if (!command.length) return;
        [weakSelf.actions addObject:command];
        [weakSelf saveActions]; // closes the list
    };
    BOOL choice = item.kind == RCInlineRowKindChoice, pad = self.traitCollection.userInterfaceIdiom == UIUserInterfaceIdiomPad;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:item.name message:choice ? nil : item.caption
                                                            preferredStyle:choice && !pad ? UIAlertControllerStyleActionSheet : UIAlertControllerStyleAlert];
    if (choice) {
        for (NSUInteger i = 0; i < item.options.count; i++) {
            [alert addAction:[UIAlertAction actionWithTitle:item.options[i] style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
                item.choiceIndex = (NSInteger)i;
                add(item.commandBuilder(item));
            }]];
        }
    } else {
        [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
            field.keyboardType = UIKeyboardTypeNumberPad;
            field.text = [NSString stringWithFormat:@"%g", item.numberValue];
            field.clearButtonMode = UITextFieldViewModeAlways;
        }];
        __weak UIAlertController *weakAlert = alert;
        [alert addAction:[UIAlertAction actionWithTitle:@"Add" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            NSString *text = weakAlert.textFields.firstObject.text;
            double number = text.length ? text.doubleValue : item.numberValue;
            add([NSString stringWithFormat:@"%@%g", item.prefix, MAX(item.minimumValue, MIN(item.maximumValue, number))]);
        }]];
    }
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)appendInlineActionWithCommand:(NSString *)command {
    if (!command.length) return;
    NSInteger index = (NSInteger)self.actions.count;
    // Add Action Here: at its place, so the inline editor opens on the right row
    if (self.pendingInsertIndex != NSNotFound && self.pendingInsertIndex <= index) {
        index = self.pendingInsertIndex;
        self.pendingInsertIndex = NSNotFound;
    }
    [self.actions insertObject:command atIndex:index];
    [self saveActions];

    RCInlineRowItem *item = [self inlineRowItemForCommand:command];
    if (!item) {
        [self.tableView reloadData];
        return;
    }
    RCInlineRowEditor *panel = [self prepareInlineRowEditorForItem:item command:command index:index];
    [self.tableView reloadData];
    [self.tableView layoutIfNeeded];

    NSIndexPath *path = [NSIndexPath indexPathForRow:index inSection:0];
    if ([[NSUserDefaults standardUserDefaults] boolForKey:@"RCWrapLongNamesEnabled"]) {
        UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:path];
        if (cell) {
            CGFloat wrapped = RCWrappedCellHeight(cell, self.tableView.bounds.size.width, 70.0);
            if (fabs(wrapped - self.inlineEditorRowHeight) > 0.5) {
                self.inlineEditorRowHeight = wrapped;
                if ([cell isKindOfClass:[RCActionCell class]]) {
                    [(RCActionCell *)cell rc_showInlinePanel:panel rowContentHeight:wrapped];
                }
                [self.tableView beginUpdates];
                [self.tableView endUpdates];
            }
        }
    }
    [self updateInlineEditorDimming];
    if (index < [self.tableView numberOfRowsInSection:0]) {
        [self.tableView scrollToRowAtIndexPath:path atScrollPosition:UITableViewScrollPositionNone animated:NO];
    }
}

// The row's editor, opened in place under it: the row's card, tinted and outlined, while the
// rest of the sequence steps back. A choice saves each tap straight away; a number or a text row
// saves when it folds.
- (void)expandInlineRowEditorForItem:(RCInlineRowItem *)item command:(NSString *)command index:(NSInteger)index {
    RCInlineRowEditor *panel = [self prepareInlineRowEditorForItem:item command:command index:index];
    if ([[NSUserDefaults standardUserDefaults] boolForKey:@"RCWrapLongNamesEnabled"]) {
        UITableViewCell *oldCell = [self.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:index inSection:0]];
        if (oldCell) self.inlineEditorRowHeight = RCWrappedCellHeight(oldCell, self.tableView.bounds.size.width, 70.0);
    }

    NSIndexPath *path = [NSIndexPath indexPathForRow:index inSection:0];
    RCActionCell *cell = (RCActionCell *)[self.tableView cellForRowAtIndexPath:path];
    if (!cell) {
        [self.tableView reloadData];
        return;
    }
    // The card opening lands with its own light tap, as the prototype's does
    UIImpactFeedbackGenerator *impact = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [impact prepare];
    [impact impactOccurred];
    // The row grows in place into its open card, the way the prototype sequence expands: the panel
    // fades in as the card grows, and the rows around step back in the same movement
    [cell rc_setValueChipAccented:NO];
    [cell rc_showInlinePanel:panel rowContentHeight:self.inlineEditorRowHeight];
    [self applySectionCardStyleToCell:cell atIndexPath:path];
    cell.inlinePanelContainer.alpha = 0.0;
    [UIView performWithoutAnimation:^{ [cell layoutIfNeeded]; }];
    void (^fade)(void) = ^{
        cell.inlinePanelContainer.alpha = 1.0;
        [self updateInlineEditorDimming];
    };
    if (UIAccessibilityIsReduceMotionEnabled()) {
        [UIView performWithoutAnimation:^{ [self.tableView performBatchUpdates:nil completion:nil]; }];
        fade();
    } else {
        // The table moves the rows below with its own animation (only the row's height changes, so
        // they slide, rather than being placed again inside an animation of ours); the panel fades in
        // alongside
        [self.tableView performBatchUpdates:nil completion:nil];
        [UIView animateWithDuration:0.28 delay:0 options:UIViewAnimationOptionCurveEaseInOut animations:fade completion:nil];
    }
    [self.tableView scrollToRowAtIndexPath:path atScrollPosition:UITableViewScrollPositionNone animated:YES];
}

// A choice lands as it is tapped; stepping, typing or picking a variable only repaints the
// chip, and is kept when the row folds.
- (void)inlineRowEditorChanged {
    RCInlineRowItem *item = self.inlineRowItem;
    if (!item || !self.inlineRowEditor) return;
    if (self.inlineEditorIndex == NSNotFound) return;
    if (item.kind == RCInlineRowKindChoice) {
        NSString *command = [item command];
        if (!command.length) return;
        self.inlineEditorCommand = command; // the open row is still the row it was opened for
        [self storeCommand:command atIndex:self.inlineEditorIndex]; // reloads, and cellForRow reattaches the editor
    } else {
        NSIndexPath *path = [NSIndexPath indexPathForRow:self.inlineEditorIndex inSection:0];
        RCActionCell *cell = (RCActionCell *)[self.tableView cellForRowAtIndexPath:path];
        [cell rc_showValueChipText:item.actionBuilder ? [self inlineWaitUntilChipText:item] : [item displayValue]];
    }
}

// Folds the open choice or text editor, keeping what it shows. An empty message leaves the action as it was.
- (void)commitInlineRowEditor {
    if (!self.inlineRowEditor) return;
    if (self.inlineRowCommitting) return; // the keyboard going away reports its commit through here
    self.inlineRowCommitting = YES;
    NSInteger index = self.inlineEditorIndex;
    [self.inlineRowEditor endEditing];
    [self.view endEditing:YES];
    id editedAction = [self.inlineRowItem actionObject]; // a command string, or a dictionary action (Wait Until)
    void (^storeEdited)(void) = ^{
        if (index < 0 || index >= (NSInteger)self.actions.count) {
            [self.tableView reloadData];
        } else if ([editedAction isKindOfClass:[NSDictionary class]]) {
            self.actions[index] = editedAction;
            [self saveActions];
            [self.tableView reloadData];
        } else if ([editedAction isKindOfClass:[NSString class]] && [(NSString *)editedAction length]) {
            [self storeCommand:editedAction atIndex:index];
        } else {
            [self.tableView reloadData];
        }
    };
    RCActionCell *openCell = (index >= 0 && index < (NSInteger)self.actions.count)
        ? (RCActionCell *)[self.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:index inSection:0]]
        : nil;
    self.inlineEditorIndex = NSNotFound;
    self.inlineEditorCommand = nil;
    self.inlineRowItem = nil;
    self.inlineRowEditor = nil;
    if (!openCell || UIAccessibilityIsReduceMotionEnabled()) {
        // No card in view to fold, or no movement wanted: keep what it shows and settle at once
        storeEdited();
        self.inlineRowCommitting = NO;
        [self updateInlineEditorDimming];
        return;
    }
    // The card folds back the way it grew: the panel fades as the row shrinks and the rows around
    // come forward, and only then does the row take what the editor kept
    NSIndexPath *path = [NSIndexPath indexPathForRow:index inSection:0];
    UIView *container = openCell.inlinePanelContainer;
    // As it opened: the table slides the rows below back up, and the panel fades alongside
    [self.tableView performBatchUpdates:nil completion:nil];
    [UIView animateWithDuration:0.26 delay:0 options:UIViewAnimationOptionCurveEaseInOut animations:^{
        container.alpha = 0.0;
        [self updateInlineEditorDimming];
    } completion:^(BOOL finished) {
        [openCell rc_showInlinePanel:nil rowContentHeight:70.0];
        [openCell rc_setValueChipAccented:NO];
        [self applySectionCardStyleToCell:openCell atIndexPath:path];
        storeEdited();
        self.inlineRowCommitting = NO;
        [self updateInlineEditorDimming];
    }];
}

// A delay or a level: its name alone, and its number or "{variable}" as the chip shows it.
// nil for any other row.
- (RCInlineRowItem *)inlineNumberItemForCommand:(NSString *)command {
    if (![command isKindOfClass:[NSString class]]) return nil;
    NSString *prefix = [command hasPrefix:@"delay "] ? @"delay " : [self levelPrefixForCommand:command];
    if (!prefix.length || ![command hasPrefix:prefix]) return nil;
    NSString *text = [[command substringFromIndex:prefix.length] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    if (!text.length) return nil;
    BOOL delay = [prefix isEqualToString:@"delay "];

    RCInlineRowItem *item = [[RCInlineRowItem alloc] init];
    item.kind = RCInlineRowKindNumber;
    item.name = delay ? @"Wait" : [prefix isEqualToString:@"set-vol "] ? @"Set Volume"
             : [prefix isEqualToString:@"ringer volume "] ? @"Set Ringer Volume"
             : [prefix isEqualToString:@"night shift warmth "] ? @"Set Night Shift Warmth" : @"Set Brightness";
    item.caption = delay ? @"Duration" : @"Percent";
    item.unit = delay ? @"s" : @"%";
    item.unitNeedsSpace = delay;
    item.prefix = prefix;
    item.minimumValue = 0;
    item.maximumValue = delay ? 86400 : 100;
    item.step = 1;
    item.decimals = delay ? 2 : 0;
    item.allowsDecimals = delay;
    item.allowsRound = YES;
    item.durationStyle = delay;

    if ([text hasPrefix:@"{"]) {
        NSString *name = [text stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"{}"]];
        if (!name.length) return nil;
        item.variableName = name;
    } else if (delay) {
        double seconds = 0, unit = 0;
        if (![RCConfigManager secondsFromDurationText:text seconds:&seconds unitSeconds:&unit]) return nil;
        double scale = unit > 0 ? unit : [RCConfigManager naturalDurationUnitForSeconds:seconds];
        item.numberValue = seconds;
        item.unitSeconds = scale;
        item.unitExplicit = unit > 0;
        item.unit = [RCConfigManager durationUnitNameForSeconds:scale];
        item.step = scale;
    } else {
        NSScanner *scanner = [NSScanner scannerWithString:[text stringByReplacingOccurrencesOfString:@"," withString:@"."]];
        double number = 0;
        if (![scanner scanDouble:&number] || !scanner.isAtEnd) return nil;
        if (!delay && floor(number) != number) return nil;
        item.numberValue = number;
    }
    return item;
}

// A choice or a text row's value, the way the prototype gallery draws its cards: the name alone
// in the title, the value in the chip. nil for any other row, which keeps its own editor.
- (RCInlineRowItem *)inlineRowItemForCommand:(NSString *)command {
    if (![command isKindOfClass:[NSString class]]) return nil;
    RCInlineRowItem *number = [self inlineNumberItemForCommand:command];
    if (number) return number;
    RCInlineRowItem *choice = [self inlineChoiceItemForCommand:command];
    if (choice) return choice;
    return [self inlineTextItemForCommand:command];
}

// A switch's states, ticked where the command stands. nil when the command's value isn't one of
// them, so the row's own picker still has it.
- (RCInlineRowItem *)inlineChoiceItemForCommand:(NSString *)command {
    NSDictionary *toggle = [[RCConfigManager sharedManager] toggleInfoForCommand:command];
    if (!toggle) return nil;
    NSString *matchedPrefix = toggle[@"matchedPrefix"] ?: @"";
    NSArray *prefixes = toggle[@"prefixes"];
    NSString *canonicalPrefix = matchedPrefix.length ? matchedPrefix : (prefixes.firstObject ?: @"");
    if (!canonicalPrefix.length) return nil;
    NSString *rest = nil;
    if (matchedPrefix.length) {
        if (![command hasPrefix:matchedPrefix]) return nil;
        rest = [[command substringFromIndex:matchedPrefix.length] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    } else {
        // Exact matches like a bare "dance party" carry their current value separately; show the
        // switch anyway, so an action added before its value was spelled out still gets the pill.
        rest = toggle[@"currentSuffix"];
    }
    if (!rest.length) return nil;
    NSArray *suffixes = toggle[@"suffixes"];
    NSInteger index = NSNotFound;
    for (NSUInteger i = 0; i < suffixes.count; i++) {
        if ([suffixes[i] caseInsensitiveCompare:rest] == NSOrderedSame) { index = (NSInteger)i; break; }
    }
    if (index == NSNotFound) return nil;

    RCInlineRowItem *item = [[RCInlineRowItem alloc] init];
    item.kind = RCInlineRowKindChoice;
    item.name = toggle[@"name"] ?: command;
    item.caption = item.name;
    item.options = toggle[@"displaySuffixes"] ?: suffixes;
    item.optionValues = suffixes;
    item.choiceIndex = index;
    item.commandBuilder = ^NSString *(RCInlineRowItem *row) {
        if (row.choiceIndex < 0 || row.choiceIndex >= (NSInteger)suffixes.count) return nil;
        NSString *suffix = suffixes[row.choiceIndex];
        return [canonicalPrefix stringByAppendingString:suffix];
    };
    return item;
}

// A toast: its message in the chip, its subtitle and icon kept as they are.
- (RCInlineRowItem *)inlineTextItemForCommand:(NSString *)command {
    if (![command hasPrefix:@"toast "] && ![command isEqualToString:@"toast"]) return nil;
    NSString *title = nil, *subtitle = nil, *icon = nil;
    rc_parse_toast_cmd(command, &title, &subtitle, &icon);
    RCInlineRowItem *item = [[RCInlineRowItem alloc] init];
    item.kind = RCInlineRowKindText;
    item.name = @"Notification Banner";
    item.caption = @"Message";
    item.textValue = title ?: @"";
    item.placeholder = @"Type a message";
    item.commandBuilder = ^NSString *(RCInlineRowItem *row) {
        NSString *text = [row.textValue stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (!text.length) return nil;
        return rc_build_toast_command(text, subtitle, icon);
    };
    return item;
}

// A delay, level, choice or text row's name without its value, and the value as the chip shows
// it. nil for any other row.
- (NSDictionary *)inlineValuePartsForCommand:(NSString *)command {
    RCInlineRowItem *rowItem = [self inlineRowItemForCommand:command];
    if (!rowItem) return nil;
    return @{ @"title": rowItem.name, @"chip": [rowItem displayValue] };
}

// The row whose editor is open, or NSNotFound when there is none (or its action changed under it)
- (NSInteger)inlineEditorOpenRow {
    NSInteger row = self.inlineEditorIndex;
    return [self inlineEditorIsOpenAtRow:row] ? row : NSNotFound;
}

- (BOOL)inlineEditorIsOpenAtRow:(NSInteger)row {
    if (row == NSNotFound || row != self.inlineEditorIndex) return NO;
    if (!self.inlineRowEditor) return NO;
    if (row < 0 || row >= (NSInteger)self.actions.count) return NO;
    id item = self.actions[row];
    NSString *command = [item isKindOfClass:[NSDictionary class]] ? ((NSDictionary *)item)[@"command"] : item;
    if ([command isKindOfClass:[NSString class]]) return [self.inlineEditorCommand isEqualToString:command];
    // A dictionary action opened in place (Wait Until) is tracked by its description instead
    return [item isKindOfClass:[NSDictionary class]] && [[self actionTypeForItem:item] isEqualToString:@"wait_until"]
        && self.inlineEditorCommand.length && [self.inlineEditorCommand isEqualToString:[item description]];
}

// The rows around an open editor step back a little, and the hairlines that used to touch the open
// row come off it, so its card stands on its own. Everything stays where it is and still takes taps.
- (void)updateInlineEditorDimming {
    NSInteger openRow = [self inlineEditorOpenRow];
    for (UITableViewCell *cell in self.tableView.visibleCells) {
        NSIndexPath *path = [self.tableView indexPathForCell:cell];
        if (!path) continue;
        BOOL dragged = self.reorderSnapshot && NSLocationInRange(path.row, self.reorderRange);
        BOOL dimmed = (openRow != NSNotFound && path.row != openRow);
        BOOL swiping = [cell isKindOfClass:[RCActionCell class]] && (((RCActionCell *)cell).rcSwipingTrailing || ((RCActionCell *)cell).rcSwipingLeading);
        if (swiping) {
            ((RCActionCell *)cell).rcSavedDimmedAlpha = dimmed ? RCActionCellDimmedAlpha : 0.0;
        }
        cell.alpha = dragged ? 0.3 : (dimmed && !swiping ? RCActionCellDimmedAlpha : 1.0);
        rc_setCellSeparatorHidden(cell, [self inlineEditorHairlineIsHiddenAtRow:path.row]);
    }
}

// The hairlines that hug the open card (its own, and the one above it) come off while it is open
- (BOOL)inlineEditorHairlineIsHiddenAtRow:(NSInteger)row {
    NSInteger openRow = [self inlineEditorOpenRow];
    return openRow != NSNotFound && (row == openRow || row == openRow - 1);
}

// A level action on the number panel: 0 to 100, or a variable. Edits the action at index, or adds one at the end.
- (void)presentLevelActionForCommand:(NSString *)command index:(NSInteger)index after:(NSTimeInterval)delay {
    NSString *prefix = [self levelPrefixForCommand:command];
    if (!prefix) return;
    BOOL editing = index != NSNotFound && index >= 0 && index < (NSInteger)self.actions.count;
    NSString *current = [command hasPrefix:prefix] ? [[command substringFromIndex:prefix.length] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] : nil;
    NSString *title = [prefix isEqualToString:@"set-vol "] ? @"Volume" : [prefix isEqualToString:@"ringer volume "] ? @"Ringer Volume"
                    : [prefix isEqualToString:@"night shift warmth "] ? @"Night Shift Warmth" : @"Brightness";
    NSString *note = [prefix isEqualToString:@"set-vol "] ? @"The media volume to set, from 0 to 100."
                   : [prefix isEqualToString:@"ringer volume "] ? @"The ringer and alerts volume to set, from 0 to 100."
                   : [prefix isEqualToString:@"night shift warmth "] ? @"The Night Shift warmth to set, from 0 to 100."
                   : @"The screen brightness to set, from 0 to 100.";
    RCNumberSettingViewController *editor = [[RCNumberSettingViewController alloc] initWithTitle:title label:@"Percent" value:current otherActions:self.actions];
    editor.placeholder = @"50";
    editor.maximum = 100;
    editor.note = note;
    editor.allowsRound = [self roundAvailableAtIndex:editing ? index : NSNotFound];
    editor.saveTitle = editing ? @"Save" : @"Add";
    __weak typeof(self) weakSelf = self;
    editor.onSave = ^(id value, __unused NSInteger choice) {
        NSString *text = [value isKindOfClass:[NSNumber class]] ? [NSString stringWithFormat:@"%ld", (long)[value integerValue]] : [value description];
        [weakSelf storeCommand:[prefix stringByAppendingString:text] atIndex:editing ? index : NSNotFound];
    };
    [self presentNumberSetting:editor after:delay];
}

// Delay: seconds, minutes or hours, or a variable. Edits the delay at index, or adds one at the end.
- (void)presentDelayForIndex:(NSInteger)index current:(NSString *)current after:(NSTimeInterval)delay {
    BOOL editing = index != NSNotFound && index >= 0 && index < (NSInteger)self.actions.count;
    RCNumberSettingViewController *editor = [[RCNumberSettingViewController alloc] initWithTitle:@"Delay" label:@"Duration" value:current otherActions:self.actions];
    editor.placeholder = @"1";
    editor.allowsDecimals = YES;
    editor.maximum = 86400;
    editor.note = @"How long to wait before the next action, up to a day. Choose s, min or h.";
    editor.allowsRound = [self roundAvailableAtIndex:editing ? index : NSNotFound];
    editor.saveTitle = editing ? @"Save" : @"Add";
    editor.stepperStyle = YES;
    editor.durationStyle = YES;
    __weak typeof(self) weakSelf = self;
    editor.onSave = ^(id seconds, __unused NSInteger choice) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        NSString *text = [seconds isKindOfClass:[NSNumber class]] ? [NSString stringWithFormat:@"%g", [seconds doubleValue]] : seconds;
        [strongSelf storeCommand:[@"delay " stringByAppendingString:text] atIndex:editing ? index : NSNotFound];
    };
    [self presentNumberSetting:editor after:delay];
}

// The Variable condition for an If, Else If, Repeat While or Wait Until: its own screen
- (void)presentVariableConditionForType:(NSString *)actionType existingIndex:(NSInteger)existingIndex insertIndex:(NSInteger)insertIndex {
    NSDictionary *existing = nil;
    if (existingIndex != NSNotFound && existingIndex >= 0 && existingIndex < (NSInteger)self.actions.count) {
        id item = self.actions[existingIndex];
        if ([item isKindOfClass:[NSDictionary class]] && [[item[@"conditionKey"] description] isEqualToString:@"variable"]) existing = item;
    }
    RCVariableConditionViewController *editor = [[RCVariableConditionViewController alloc] initWithCondition:existing otherActions:self.actions];
    __weak typeof(self) weakSelf = self;
    editor.onSave = ^(NSString *name, NSString *comparison, NSString *value) {
        NSString *title = [RCVariableConditionViewController titleForComparison:comparison].lowercaseString;
        NSString *phrase = value.length ? [NSString stringWithFormat:@"%@ %@", title, value] : title;
        [weakSelf applyIfAction:@{ @"type": actionType, @"conditionKey": @"variable", @"conditionTitle": name,
                                   @"variable": name, @"comparison": comparison, @"expectedValue": value, @"expectedTitle": phrase }
                  existingIndex:existingIndex insertIndex:insertIndex];
    };
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:editor];
    // After the condition picker has closed (it may still be going back)
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf presentViewController:nav animated:YES completion:nil];
    });
}

// Set Variable: its own screen. Edits the one at existingIndex, or adds one at the end.
- (void)presentSetVariable:(NSDictionary *)draft existingIndex:(NSInteger)existingIndex {
    BOOL editing = existingIndex != NSNotFound && existingIndex >= 0 && existingIndex < (NSInteger)self.actions.count;
    NSMutableArray *others = [self.actions mutableCopy];
    if (editing) [others removeObjectAtIndex:existingIndex];
    RCSetVariableViewController *editor = [[RCSetVariableViewController alloc] initWithAction:editing ? draft : nil otherActions:others];
    __weak typeof(self) weakSelf = self;
    editor.onSave = ^(NSDictionary *item) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        if (editing && existingIndex < (NSInteger)strongSelf.actions.count) {
            strongSelf.actions[existingIndex] = item;
        } else {
            [strongSelf.actions addObject:item];
        }
        [strongSelf saveActions];
        [strongSelf.tableView reloadData];
    };
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:editor];
    [self presentViewController:nav animated:YES completion:nil];
}

// Repeat: how many times. Edits the Repeat at existingIndex, or adds a Repeat block at the end.
- (void)presentRepeatCountForIndex:(NSInteger)existingIndex {
    BOOL editing = existingIndex != NSNotFound && existingIndex >= 0 && existingIndex < (NSInteger)self.actions.count;
    RCNumberSettingViewController *editor = [[RCNumberSettingViewController alloc] initWithTitle:@"Repeat" label:@"Times"
                                                                                             value:editing ? [self.actions[existingIndex][@"count"] description] : nil otherActions:self.actions];
    editor.placeholder = @"3";
    editor.minimum = 1;
    editor.maximum = 1000;
    editor.note = @"Runs the actions inside this many times, up to 1,000. In their text, {round} becomes the current round.";
    editor.allowsRound = [self roundAvailableAtIndex:editing ? existingIndex : NSNotFound];
    editor.saveTitle = editing ? @"Save" : @"Add";
    __weak typeof(self) weakSelf = self;
    editor.onSave = ^(id count, __unused NSInteger choice) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        // An edited Repeat keeps its other keys, such as disabled
        id old = editing && existingIndex < (NSInteger)strongSelf.actions.count ? strongSelf.actions[existingIndex] : nil;
        NSMutableDictionary *repeat = [old isKindOfClass:[NSDictionary class]] ? [old mutableCopy] : [@{ @"type": @"repeat" } mutableCopy];
        repeat[@"count"] = count;
        if (editing) {
            strongSelf.actions[existingIndex] = repeat;
        } else {
            [strongSelf.actions addObject:repeat];
            [strongSelf.actions addObject:@{ @"type": @"end_repeat" }];
        }
        [strongSelf saveActions];
        if (!editing) [strongSelf defaultToRestartForLoop];
        [strongSelf.tableView reloadData];
    };
    [self presentNumberSetting:editor after:0];
}

- (void)presentIfConditionPickerForIndex:(NSInteger)index {
    NSString *type = @"if";
    if (index != NSNotFound && index >= 0 && index < (NSInteger)self.actions.count) {
        id actionItem = self.actions[index];
        if ([self isElseIfActionItem:actionItem]) {
            type = @"else_if";
        } else if ([self isRepeatWhileActionItem:actionItem]) {
            type = @"repeat_while";
        } else if ([[self actionTypeForItem:actionItem] isEqualToString:@"wait_until"]) {
            type = @"wait_until";
        }
    }
    [self presentIfConditionPickerForIndex:index insertIndex:NSNotFound type:type];
}

- (void)presentIfValuePickerForCondition:(NSDictionary *)condition existingIndex:(NSInteger)index {
    [self presentIfValuePickerForCondition:condition existingIndex:index insertIndex:NSNotFound type:@"if"];
}

- (NSInteger)elseIfInsertionIndexForBlockIndex:(NSInteger)index {
    id item = self.actions[index];
    NSInteger ifIndex = NSNotFound;
    if ([self isIfActionItem:item]) {
        ifIndex = index;
    } else if ([self isElseIfActionItem:item] || [self isElseActionItem:item]) {
        NSInteger depth = 0;
        for (NSInteger idx = index; idx >= 0; idx--) {
            id checkItem = self.actions[idx];
            if ([self isEndIfActionItem:checkItem]) {
                depth++;
            } else if ([self isIfActionItem:checkItem]) {
                depth--;
                if (depth < 0) {
                    ifIndex = idx;
                    break;
                }
            }
        }
    } else if ([self isEndIfActionItem:item]) {
        ifIndex = [self matchingIfIndexForEndAtIndex:index];
    }
    
    if (ifIndex == NSNotFound) return NSNotFound;
    
    NSInteger depth = 0;
    for (NSInteger idx = ifIndex; idx < (NSInteger)self.actions.count; idx++) {
        id checkItem = self.actions[idx];
        if ([self isIfActionItem:checkItem]) {
            depth++;
        } else if ([self isEndIfActionItem:checkItem]) {
            depth--;
            if (depth == 0) {
                return idx;
            }
        } else if ([self isElseActionItem:checkItem]) {
            if (depth == 1) {
                return idx;
            }
        }
    }
    return NSNotFound;
}

- (NSInteger)moveActionFromIndex:(NSInteger)sourceIndex toFinalIndex:(NSInteger)finalIndex {
    if (sourceIndex < 0 || sourceIndex >= (NSInteger)self.actions.count) {
        return NSNotFound;
    }
    
    NSRange rangeToMove = NSMakeRange(sourceIndex, 1);
    
    NSInteger maxFinalIndex = (NSInteger)self.actions.count - (NSInteger)rangeToMove.length;
    finalIndex = MAX(0, MIN(finalIndex, maxFinalIndex));
    if (finalIndex == (NSInteger)rangeToMove.location) {
        return rangeToMove.location;
    }
    
    NSArray *itemsToMove = [self.actions subarrayWithRange:rangeToMove];
    [self.actions removeObjectsInRange:rangeToMove];

    finalIndex = MAX(0, MIN(finalIndex, (NSInteger)self.actions.count));
    NSIndexSet *indexes = [NSIndexSet indexSetWithIndexesInRange:NSMakeRange(finalIndex, itemsToMove.count)];
    [self.actions insertObjects:itemsToMove atIndexes:indexes];
    
    [self saveActions];
    [self.tableView reloadData];
    return finalIndex;
}

// The long-press menu (a row's options, or the page's when pressed below the rows)
- (void)showOptionsAtPoint:(CGPoint)touchPoint {
    if ([self runShown]) return; // read-only while it runs
    [self finishPendingRemoteEdit];
    NSIndexPath *indexPath = [self.tableView indexPathForRowAtPoint:touchPoint];
    
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:indexPath ? @"Action Options" : @"Actions"
                                                                   message:nil 
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    
    if (indexPath) {
        id item = self.actions[indexPath.row];
        BOOL isDisabled = [[RCConfigManager sharedManager] isActionDisabled:item];

        // Run Action option (mirrors web UI "Run Action Now": single action only, runs regardless of disabled state;
        // hidden for non-executable structural rows like If/Else/EndIf that carry no command string)
        NSString *runCmdStr = [item isKindOfClass:[NSDictionary class]] ? ((NSDictionary *)item)[@"command"] : item;
        if ([runCmdStr isKindOfClass:[NSString class]] && runCmdStr.length > 0) {
            [alert addAction:[UIAlertAction actionWithTitle:@"Run Action" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
                [[RCServerClient sharedClient] executeCommand:runCmdStr completion:^(NSString * _Nullable output, NSError * _Nullable error) {}];
            }]];
        }

        // Disable / Enable option
        NSString *toggleTitle = isDisabled ? @"Enable Action" : @"Disable Action";
        [alert addAction:[UIAlertAction actionWithTitle:toggleTitle style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            self.actions[indexPath.row] = [[RCConfigManager sharedManager] toggleActionDisabled:item];
            [self saveActions];
            [self.tableView reloadData];
        }]];
        
        // Copy option: a whole If / Repeat block when the row is one. The phone's own clipboard
        // notice is the confirmation, so the app doesn't add a second toast.
        [alert addAction:[UIAlertAction actionWithTitle:@"Copy" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            [self copyActionRangeForRow:indexPath.row];
        }]];
        
        // Duplicate option: a copy right below the row (a whole block for block rows)
        [alert addAction:[UIAlertAction actionWithTitle:@"Duplicate" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            [self duplicateActionAtIndex:indexPath.row];
        }]];

        // A Remote RC action edits like its inner action; these change the command or device
        if ([self remotePartsForAction:item]) {
            [alert addAction:[UIAlertAction actionWithTitle:@"Change Action..." style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
                [self promptChangeRemoteActionAtIndex:indexPath.row];
            }]];
            [alert addAction:[UIAlertAction actionWithTitle:@"Remote Client..." style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
                [self promptEditRemoteRunActionAtIndex:indexPath.row];
            }]];
        }

        // Paste Above/Below options. The check reads only the app's own store and safe pasteboard
        // type checks, never clipboard content.
        if ([RCActionsViewController rc_hasPasteableActions]) {
            [alert addAction:[UIAlertAction actionWithTitle:@"Paste Above" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
                [self insertClipboardActionsAtIndex:indexPath.row];
            }]];
            [alert addAction:[UIAlertAction actionWithTitle:@"Paste Below" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
                [self insertClipboardActionsAtIndex:indexPath.row + 1];
            }]];
        }
        
        // Keyboard Maestro options
        NSString *longPressCmdStr = [item isKindOfClass:[NSDictionary class]] ? ((NSDictionary *)item)[@"command"] : item;
        if ([longPressCmdStr isKindOfClass:[NSString class]] && ([longPressCmdStr hasPrefix:@"km "] || [longPressCmdStr isEqualToString:@"km"])) {
            NSString *macroName = @"";
            NSString *paramVal = @"";
            rc_parse_km_cmd(longPressCmdStr, &macroName, &paramVal);
            
            [alert addAction:[UIAlertAction actionWithTitle:@"Edit Parameter / Value…" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
                [self promptEditKMParameterAtIndex:indexPath.row];
            }]];
            
            if (paramVal.length > 0) {
                [alert addAction:[UIAlertAction actionWithTitle:@"Remove Parameter" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
                    NSString *newCmd = [NSString stringWithFormat:@"km trigger \"%@\"", macroName];
                    if ([self.actions[indexPath.row] isKindOfClass:[NSDictionary class]]) {
                        NSMutableDictionary *d = [self.actions[indexPath.row] mutableCopy];
                        d[@"command"] = newCmd;
                        self.actions[indexPath.row] = d;
                    } else {
                        self.actions[indexPath.row] = newCmd;
                    }
                    [self saveActions];
                    [self.tableView reloadData];
                }]];
            }
        }

        // If-specific options
        if ([self isIfActionItem:item] || [self isElseIfActionItem:item] || [self isElseActionItem:item] || [self isEndIfActionItem:item]) {
            NSInteger insertionIndex = [self elseIfInsertionIndexForBlockIndex:indexPath.row];
            if (insertionIndex != NSNotFound) {
                [alert addAction:[UIAlertAction actionWithTitle:@"Add Else If" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
                    [self presentIfConditionPickerForIndex:NSNotFound insertIndex:insertionIndex type:@"else_if"];
                }]];
            }
            
            // Add Nested If option for if/else/end_if items themselves
            [alert addAction:[UIAlertAction actionWithTitle:@"Add Nested If" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
                NSInteger insertIndex = indexPath.row + 1;
                if ([self isIfActionItem:item]) {
                    insertIndex = indexPath.row + 1;
                } else if ([self isElseIfActionItem:item] || [self isElseActionItem:item]) {
                    insertIndex = indexPath.row + 1;
                } else if ([self isEndIfActionItem:item]) {
                    insertIndex = indexPath.row;
                }
                [self presentIfConditionPickerForIndex:NSNotFound insertIndex:insertIndex type:@"if"];
            }]];
            
            NSInteger ifIndex = NSNotFound;
            if ([self isIfActionItem:item]) {
                ifIndex = indexPath.row;
            } else {
                NSInteger depth = 0;
                for (NSInteger idx = indexPath.row; idx >= 0; idx--) {
                    id checkItem = self.actions[idx];
                    if ([self isEndIfActionItem:checkItem]) {
                        depth++;
                    } else if ([self isIfActionItem:checkItem]) {
                        depth--;
                        if (depth < 0) {
                            ifIndex = idx;
                            break;
                        }
                    }
                }
            }
            
            if (ifIndex != NSNotFound) {
                NSInteger elseIndex = [self matchingElseIndexForIfAtIndex:ifIndex];
                BOOL hasElse = (elseIndex != NSNotFound);
                
                if (hasElse) {
                    if ([self isElseActionItem:item] || [self isIfActionItem:item]) {
                        [alert addAction:[UIAlertAction actionWithTitle:@"Remove Else" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *action) {
                            [self.actions removeObjectAtIndex:elseIndex];
                            [self saveActions];
                            [self.tableView reloadData];
                        }]];
                    }
                } else {
                    [alert addAction:[UIAlertAction actionWithTitle:@"Add Else" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
                        NSInteger endIndex = [self matchingEndIndexForIfAtIndex:ifIndex];
                        if (endIndex != NSNotFound) {
                            [self.actions insertObject:@{ @"type": @"else" } atIndex:endIndex];
                            [self saveActions];
                            [self.tableView reloadData];
                        }
                    }]];
                }
            }
            
            if ([self isIfActionItem:item] || [self isElseIfActionItem:item]) {
                [alert addAction:[UIAlertAction actionWithTitle:@"Edit Condition" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
                    [self presentIfConditionPickerForIndex:indexPath.row];
                }]];
            }
            
            if ([self isElseIfActionItem:item]) {
                [alert addAction:[UIAlertAction actionWithTitle:@"Delete Else If" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *action) {
                    [self.actions removeObjectAtIndex:indexPath.row];
                    [self saveActions];
                    [self.tableView reloadData];
                }]];
            }
        }
        
        // Choose from Menu: its page, for any of its rows
        if ([self isMenuActionItem:item] || [self isMenuOptionActionItem:item] || [self isEndMenuActionItem:item]) {
            if ([self isMenuOptionActionItem:item]) {
                [alert addAction:[UIAlertAction actionWithTitle:@"Add Action to This Option" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
                    [self addActionAtIndex:[self endOfMenuOptionAtRow:indexPath.row]];
                }]];
            }
            NSInteger menuIndex = [self menuIndexForRow:indexPath.row];
            if (menuIndex != NSNotFound) {
                [alert addAction:[UIAlertAction actionWithTitle:@"Edit Menu" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
                    [self presentMenuSettingsForIndex:menuIndex];
                }]];
            }
            [alert addAction:[UIAlertAction actionWithTitle:@"Add Nested If" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
                NSInteger insertIndex = [self isEndMenuActionItem:item] ? indexPath.row : indexPath.row + 1;
                [self presentIfConditionPickerForIndex:NSNotFound insertIndex:insertIndex type:@"if"];
            }]];
        }

        // Authenticate: its text, time limit and whether the passcode can stand in
        if ([RCConfigManager isAuthenticateStep:item]) {
            [alert addAction:[UIAlertAction actionWithTitle:@"Edit Authenticate" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
                [self presentAuthenticateEditorForIndex:indexPath.row];
            }]];
        }

        // Wait Until: its condition and time limit
        if ([[self actionTypeForItem:item] isEqualToString:@"wait_until"]) {
            [alert addAction:[UIAlertAction actionWithTitle:@"Edit Condition" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
                [self presentIfConditionPickerForIndex:indexPath.row];
            }]];
            [alert addAction:[UIAlertAction actionWithTitle:@"Edit Time Limit" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
                if (![self toggleInlineEditorForWaitUntil:self.actions[indexPath.row] index:indexPath.row]) {
                    [self presentWaitLimitForAction:self.actions[indexPath.row] existingIndex:indexPath.row insertIndex:NSNotFound];
                }
            }]];
        }

        // Repeat blocks: change the count or condition, and add an If inside
        if ([self isRepeatActionItem:item] || [self isEndRepeatActionItem:item]) {
            if ([self isRepeatActionItem:item]) {
                BOOL isWhile = [self isRepeatWhileActionItem:item];
                [alert addAction:[UIAlertAction actionWithTitle:isWhile ? @"Edit Condition" : @"Edit Count" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
                    if (isWhile) [self presentIfConditionPickerForIndex:indexPath.row];
                    else [self presentRepeatCountForIndex:indexPath.row];
                }]];
            }
            [alert addAction:[UIAlertAction actionWithTitle:@"Add Nested If" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
                NSInteger insertIndex = [self isRepeatActionItem:item] ? indexPath.row + 1 : indexPath.row;
                [self presentIfConditionPickerForIndex:NSNotFound insertIndex:insertIndex type:@"if"];
            }]];
        }

        // Add Nested If option for regular items inside if blocks
        NSInteger currentIndent = [self indentationLevelForRow:indexPath.row];
        if (currentIndent > 0 && ![self isBlockStartItem:item] && ![self isBranchActionItem:item] && ![self isBlockEndItem:item]) {
            [alert addAction:[UIAlertAction actionWithTitle:@"Add Nested If" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
                [self presentIfConditionPickerForIndex:NSNotFound insertIndex:indexPath.row type:@"if"];
            }]];
        }
    } else {
        // Long press on empty space. Offered on the same content-free check; the paste itself
        // reads the store, then the pasteboard if the store is empty.
        if ([RCActionsViewController rc_hasPasteableActions]) {
            [alert addAction:[UIAlertAction actionWithTitle:@"Paste" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
                [self insertClipboardActionsAtIndex:self.actions.count];
            }]];
        } else {
            return; // Nothing to do on empty space if clipboard is empty
        }
    }
    
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self configurePopoverSourceForAlert:alert];
    [self presentViewController:alert animated:YES completion:nil];
}

// A copy of the row right below it. If/Repeat blocks and their branches bring the whole block,
// so a duplicate never splits a block in two.
- (void)duplicateActionAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.actions.count) return;
    id item = self.actions[index];

    NSInteger start = index;
    if ([self isBranchActionItem:item]) {
        NSInteger blockStart = [self blockStartForBranchRow:index];
        if (blockStart != NSNotFound) start = blockStart;
    }

    NSRange range = [self ifBlockRangeForIndex:start];
    if (range.location == NSNotFound || range.length == 0 || NSMaxRange(range) > self.actions.count) return;

    NSArray *copies = [[NSArray alloc] initWithArray:[self.actions subarrayWithRange:range] copyItems:YES];
    NSUInteger insertIndex = NSMaxRange(range);
    [self.actions insertObjects:copies
                       atIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(insertIndex, copies.count)]];
    [self saveActions];
    [self.tableView reloadData];

    NSIndexPath *last = [NSIndexPath indexPathForRow:insertIndex + copies.count - 1 inSection:0];
    if ([self.tableView numberOfSections] > 0 && last.row < [self.tableView numberOfRowsInSection:0]) {
        [self.tableView scrollToRowAtIndexPath:last atScrollPosition:UITableViewScrollPositionMiddle animated:YES];
    }
}

// The whole If / Repeat block a row belongs to, or just the row. An Else or Else If row brings
// its block, since those rows only mean something inside one.
- (NSRange)wholeBlockRangeForRow:(NSInteger)row {
    if (row < 0 || row >= (NSInteger)self.actions.count) return NSMakeRange(NSNotFound, 0);
    id item = self.actions[row];
    NSInteger start = row;
    if ([self isBranchActionItem:item]) {
        NSInteger blockStart = [self blockStartForBranchRow:row];
        if (blockStart != NSNotFound) start = blockStart;
    }
    NSRange range = [self ifBlockRangeForIndex:start];
    if (range.location == NSNotFound || range.length == 0 || NSMaxRange(range) > self.actions.count) {
        return NSMakeRange(row, 1);
    }
    return range;
}

- (void)copyActionRangeForRow:(NSInteger)row {
    NSRange range = [self wholeBlockRangeForRow:row];
    if (range.location == NSNotFound || range.length == 0 || NSMaxRange(range) > self.actions.count) return;
    RCActionClipboardSetItems([self.actions subarrayWithRange:range]);
}

// Puts the clipboard at an index, each action with IDs of its own. Returns how many were pasted.
- (NSInteger)insertClipboardActionsAtIndex:(NSInteger)index {
    // The person tapped Paste, so reading the pasteboard here is fine: the store first, then a
    // copy made elsewhere (another app, a script, the Web UI)
    NSArray *items = RCActionClipboardItems();
    if (items.count == 0) items = [RCActionsViewController rc_actionsOnPasteboard];
    if (items.count == 0) return 0;
    NSInteger at = MAX(0, MIN(index, (NSInteger)self.actions.count));
    for (id item in items) {
        [self.actions insertObject:[RCNotifyCommand copyOfActionWithNewIDs:item] atIndex:at++];
    }
    [self saveActions];
    [self.tableView reloadData];
    [self updatePasteButton];
    return items.count;
}

// The bar's paste button: left of Play, on an empty sequence, while there are copied actions
- (UIBarButtonItem *)pasteButton {
    if (!_pasteButton) {
        // A touch smaller than the bar's own glyphs, so it reads as a secondary action beside Play
        UIImageSymbolConfiguration *symbol = [UIImageSymbolConfiguration configurationWithPointSize:14 weight:UIImageSymbolWeightRegular];
        _pasteButton = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"doc.on.clipboard" withConfiguration:symbol]
                                                       style:UIBarButtonItemStylePlain
                                                      target:self
                                                      action:@selector(pasteClipboardToSequence)];
        _pasteButton.accessibilityLabel = @"Paste Copied Action";
    }
    return _pasteButton;
}

- (void)updatePasteButton {
    if (!self.isViewLoaded || self.debugRunID || self.rc_isSelectingActions) return;
    // A content-free check (app store plus pasteboard type), so showing the button never reads
    // the clipboard and never triggers the system's "pasted from" banner
    BOOL show = self.actions.count == 0 && [RCActionsViewController rc_hasPasteableActions];
    NSMutableArray *items = [self.navigationItem.rightBarButtonItems mutableCopy] ?: [NSMutableArray array];
    UIBarButtonItem *paste = self.pasteButton;
    if (show) {
        if (![items containsObject:paste]) [items addObject:paste]; // left of Play
    } else {
        [items removeObject:paste];
    }
    // Fingers or Position stays leftmost
    if (self.variantButton && [items containsObject:self.variantButton]) {
        [items removeObject:self.variantButton];
        [items addObject:self.variantButton];
    }
    self.navigationItem.rightBarButtonItems = items;
}

- (void)pasteClipboardToSequence {
    NSInteger count = [self insertClipboardActionsAtIndex:self.actions.count];
    if (count == 0) return;
    [self showHUDToast:[NSString stringWithFormat:@"Pasted %@", RCActionClipboardCountText(count)]
              subtitle:nil
                  icon:@"doc.on.clipboard"];
}

// Called by saveActions: the first save keeps the loaded sequence as the undo baseline, and each
// later save pushes the state before that change. Equal saves add nothing.
- (void)recordActionsForUndo {
    if (!self.actionsUndoStack) self.actionsUndoStack = [NSMutableArray array];
    if (!self.actionsRedoStack) self.actionsRedoStack = [NSMutableArray array];
    NSArray *current = _actions ?: @[];
    if (!self.actionsBaseline) {
        self.actionsBaseline = RCActionSnapshot(current);
        [self updateUndoButtons];
        return;
    }
    if ([current isEqualToArray:self.actionsBaseline]) {
        [self updateUndoButtons];
        return;
    }
    [self.actionsUndoStack addObject:self.actionsBaseline];
    if (self.actionsUndoStack.count > 50) [self.actionsUndoStack removeObjectAtIndex:0];
    [self.actionsRedoStack removeAllObjects];
    self.actionsBaseline = RCActionSnapshot(current);
    [self updateUndoButtons];
}

// An edit from outside this screen (another device, the tweak): keep it as the new starting point
- (void)resetUndoHistory {
    [self.actionsUndoStack removeAllObjects];
    [self.actionsRedoStack removeAllObjects];
    self.actionsBaseline = RCActionSnapshot(_actions ?: @[]);
    [self updateUndoButtons];
}

- (UIBarButtonItem *)undoButton {
    if (!_undoButton) {
        _undoButton = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"arrow.uturn.backward"]
                                                       style:UIBarButtonItemStylePlain
                                                      target:self
                                                      action:@selector(undoActionChange)];
        _undoButton.accessibilityLabel = @"Undo";
    }
    return _undoButton;
}

- (UIBarButtonItem *)redoButton {
    if (!_redoButton) {
        _redoButton = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"arrow.uturn.forward"]
                                                       style:UIBarButtonItemStylePlain
                                                      target:self
                                                      action:@selector(redoActionChange)];
        _redoButton.accessibilityLabel = @"Redo";
    }
    return _redoButton;
}

// Undo and Redo sit immediately left of Play; Paste stays left of both
- (void)updateUndoButtons {
    if (!self.isViewLoaded || self.debugRunID || self.rc_isSelectingActions) return;
    NSMutableArray *items = [self.navigationItem.rightBarButtonItems mutableCopy] ?: [NSMutableArray array];
    [items removeObject:self.undoButton];
    [items removeObject:self.redoButton];
    NSUInteger playIndex = self.playButton ? [items indexOfObject:self.playButton] : NSNotFound;
    if (playIndex == NSNotFound) {
        self.navigationItem.rightBarButtonItems = items;
        return;
    }
    BOOL canUndo = self.actionsUndoStack.count > 0 && ![self runShown];
    BOOL canRedo = self.actionsRedoStack.count > 0 && ![self runShown];
    NSUInteger insert = playIndex + 1;
    if (canUndo) [items insertObject:self.undoButton atIndex:insert++];
    if (canRedo) [items insertObject:self.redoButton atIndex:insert++];
    self.navigationItem.rightBarButtonItems = items;
}

- (void)undoActionChange {
    if ([self runShown] || self.debugRunID || self.rc_isSelectingActions) return;
    if (self.actionsUndoStack.count == 0) return;
    NSArray *previous = self.actionsUndoStack.lastObject;
    [self.actionsUndoStack removeLastObject];
    [self.actionsRedoStack addObject:RCActionSnapshot(_actions ?: @[])];
    [self restoreActionsSnapshot:previous];
}

- (void)redoActionChange {
    if ([self runShown] || self.debugRunID || self.rc_isSelectingActions) return;
    if (self.actionsRedoStack.count == 0) return;
    NSArray *next = self.actionsRedoStack.lastObject;
    [self.actionsRedoStack removeLastObject];
    [self.actionsUndoStack addObject:RCActionSnapshot(_actions ?: @[])];
    [self restoreActionsSnapshot:next];
}

- (void)restoreActionsSnapshot:(NSArray *)snapshot {
    [self resetInlineEditorForActionsReplace];
    self.actions = [RCActionSnapshot(snapshot) mutableCopy];
    self.actionsBaseline = RCActionSnapshot(self.actions);
    // Write directly: this is the restored state, not a new change to record
    [[RCConfigManager sharedManager] setActions:self.actions forTrigger:self.triggerKey];
    [self.tableView reloadData];
    [self updatePasteButton];
    [self updateUndoButtons];
}

// A row's open editor belongs to the sequence it was opened in; a restored sequence has none
- (void)resetInlineEditorForActionsReplace {
    [self.view endEditing:YES];
    self.inlineEditorIndex = NSNotFound;
    self.inlineEditorCommand = nil;
    self.inlineEditorRowHeight = 0;
    self.inlineRowItem = nil;
    self.inlineRowEditor = nil;
    self.inlineRowCommitting = NO;
}

#pragma mark - Table View Data Source

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 1;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    if (self.rc_isSelectingActions) { [self rc_selectionChanged]; return; } // a tap only selects
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if ([self runShown]) return;
    // A tap that landed in the open editor is the editor's (its + menu, say), even when the table
    // also reads it as a tap on the row: the row stays open, with what it was doing
    if (indexPath.row == self.inlineEditorIndex) {
        UITableViewCell *openCell = [tableView cellForRowAtIndexPath:indexPath];
        if ([openCell isKindOfClass:[RCActionCell class]] && ((RCActionCell *)openCell).rcTouchInInlinePanel) return;
    }
    // Tapping another row folds the open value editor, keeping what it shows
    if (self.inlineEditorIndex != NSNotFound && self.inlineEditorIndex != indexPath.row) {
        [self commitInlineRowEditor];
    }
    id actionData = self.actions[indexPath.row];
    
    if ([actionData isKindOfClass:[NSDictionary class]]) {
        NSDictionary *dict = (NSDictionary *)actionData;
        if (dict[@"command"] && [dict[@"command"] isKindOfClass:[NSString class]]) {
            actionData = dict[@"command"];
        } else {
            if ([[self actionTypeForItem:actionData] isEqualToString:@"wait_until"] && [self toggleInlineEditorForWaitUntil:actionData index:indexPath.row]) {
                // Its time limit and Continue / Stop open in place, like a delay or a toggle;
                // the condition still edits from the row's long-press menu
            } else if ([self isIfActionItem:actionData] || [self isElseIfActionItem:actionData] || [self isRepeatWhileActionItem:actionData] || [[self actionTypeForItem:actionData] isEqualToString:@"wait_until"]) {
                [self presentIfConditionPickerForIndex:indexPath.row];
            } else if ([self isRepeatActionItem:actionData]) {
                [self presentRepeatCountForIndex:indexPath.row];
            } else if ([[self actionTypeForItem:actionData] isEqualToString:@"set_variable"]) {
                [self presentSetVariable:actionData existingIndex:indexPath.row];
            } else if ([RCConfigManager isAuthenticateStep:actionData]) {
                [self presentAuthenticateEditorForIndex:indexPath.row];
            } else if ([self isMenuOptionActionItem:actionData]) {
                // An option: what runs when it's picked goes under it
                NSInteger row = indexPath.row;
                NSString *name = [actionData[@"name"] description] ?: @"Option";
                UIAlertController *sheet = [UIAlertController alertControllerWithTitle:name message:nil preferredStyle:UIAlertControllerStyleActionSheet];
                [sheet addAction:[UIAlertAction actionWithTitle:@"Add Action to This Option" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
                    [self addActionAtIndex:[self endOfMenuOptionAtRow:row]];
                }]];
                [sheet addAction:[UIAlertAction actionWithTitle:@"Edit Menu" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
                    NSInteger menu = [self menuIndexForRow:row];
                    if (menu != NSNotFound) [self presentMenuSettingsForIndex:menu];
                }]];
                [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
                UIView *source = [tableView cellForRowAtIndexPath:indexPath];
                sheet.popoverPresentationController.sourceView = source;
                sheet.popoverPresentationController.sourceRect = source.bounds;
                [self presentViewController:sheet animated:YES completion:nil];
            } else if ([self isMenuActionItem:actionData] || [self isEndMenuActionItem:actionData]) {
                NSInteger menu = [self menuIndexForRow:indexPath.row];
                if (menu != NSNotFound) [self presentMenuSettingsForIndex:menu];
            }
            return;
        }
    }
    
    NSString *currentAction = (NSString *)actionData;
    // Remote RC actions are edited as their inner command, with the client put back on save
    [self finishPendingRemoteEdit];
    NSDictionary *remoteParts = [self remotePartsForAction:self.actions[indexPath.row]];
    if (remoteParts) {
        [self beginRemoteEditAtIndex:indexPath.row];
        currentAction = remoteParts[@"command"];
    }
    NSDictionary *toggleInfo = [[RCConfigManager sharedManager] toggleInfoForCommand:currentAction];
    
    if ([RCAddOnCatalog commandAsksForDetails:currentAction]) {
        // An add-on action: its options and input again, the current ones ticked
        [RCAddOnCatalog presentDetailsFrom:self command:currentAction current:currentAction completion:^(NSString *chosen) {
            self.actions[indexPath.row] = chosen;
            [self saveActions];
            [self.tableView reloadData];
        }];
    } else if (toggleInfo) {
        if (!remoteParts && [self toggleInlineEditorForCommand:currentAction index:indexPath.row]) return;
        UIAlertController *picker = [UIAlertController alertControllerWithTitle:toggleInfo[@"name"]
                                                                         message:@"Select desired state"
                                                                  preferredStyle:UIAlertControllerStyleActionSheet];
        
        NSArray *suffixes = toggleInfo[@"suffixes"];
        NSArray *displaySuffixes = toggleInfo[@"displaySuffixes"];
        NSString *matchedPrefix = toggleInfo[@"matchedPrefix"];
        NSArray *prefixes = toggleInfo[@"prefixes"];
        NSString *canonicalPrefix = (matchedPrefix.length > 0) ? matchedPrefix : (prefixes.firstObject ?: @"");
        
        __weak typeof(self) weakSelf = self;
        for (NSUInteger idx = 0; idx < suffixes.count; idx++) {
            NSString *suffix = suffixes[idx];
            NSString *displaySuffix = displaySuffixes[idx];
            
            [picker addAction:[UIAlertAction actionWithTitle:displaySuffix
                                                      style:UIAlertActionStyleDefault
                                                    handler:^(__unused UIAlertAction * _Nonnull action) {
                __strong typeof(weakSelf) strongSelf = weakSelf;
                if (!strongSelf) return;
                
                NSString *newCommand = [NSString stringWithFormat:@"%@%@", canonicalPrefix, suffix];
                
                if ([strongSelf.actions[indexPath.row] isKindOfClass:[NSDictionary class]]) {
                    NSMutableDictionary *d = [strongSelf.actions[indexPath.row] mutableCopy];
                    d[@"command"] = newCommand;
                    strongSelf.actions[indexPath.row] = d;
                } else {
                    strongSelf.actions[indexPath.row] = newCommand;
                }
                [strongSelf saveActions];
                [strongSelf.tableView reloadData];
            }]];
        }
        
        [picker addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
        
        picker.popoverPresentationController.sourceView = self.view;
        UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:indexPath];
        if (cell) {
            picker.popoverPresentationController.sourceRect = cell.bounds;
            picker.popoverPresentationController.sourceView = cell;
        } else {
            picker.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width/2, self.view.bounds.size.height/2, 1, 1);
        }
        
        [self presentViewController:picker animated:YES completion:nil];
        return;
    }
    
    if ([currentAction hasPrefix:@"exec "] || [currentAction hasPrefix:@"root "]) {
        // Edit Terminal Command
        BOOL isRoot = [currentAction hasPrefix:@"root "];
        NSString *currentCommand = [currentAction substringFromIndex:5];
        
        RCTerminalCommandEditorViewController *inputVC = [[RCTerminalCommandEditorViewController alloc]
            initWithCommand:currentCommand isRoot:isRoot];
        inputVC.variableActions = self.actions;

        inputVC.onSave = ^(NSString *text, BOOL root) {
            if (text.length > 0) {
                NSString *prefix = root ? @"root" : @"exec";
                [self storeCommand:[NSString stringWithFormat:@"%@ %@", prefix, text] atIndex:indexPath.row];
            }
        };
        
        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:inputVC];
        [self presentViewController:nav animated:YES completion:nil];
    } else if ([self levelPrefixForCommand:currentAction]) {
        if (!remoteParts && [self toggleInlineEditorForCommand:currentAction index:indexPath.row]) return;
        [self presentLevelActionForCommand:currentAction index:indexPath.row after:0];
    } else if ([currentAction hasPrefix:@"Lua "] || [currentAction hasPrefix:@"lua_eval "] || [currentAction hasPrefix:@"lua "] || [currentAction hasPrefix:@"lua:"]) {
        // Edit Lua Script. It keeps its own form: "lua PATH" runs a file and "Lua CODE" or
        // "lua_eval CODE" code; "lua:CODE", how the Web UI saved Lua until 4.7, becomes "Lua CODE".
        NSString *prefix = [currentAction hasPrefix:@"lua_eval "] ? @"lua_eval " : [currentAction hasPrefix:@"lua "] ? @"lua " : @"Lua ";
        int prefixLength = [currentAction hasPrefix:@"lua_eval "] ? 9 : 4;
        NSString *currentCode = [[currentAction substringFromIndex:prefixLength] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        
        RCTextInputViewController *inputVC = [[RCTextInputViewController alloc] init];
        inputVC.promptTitle = @"Edit Lua Script";
        inputVC.promptMessage = @"Update your Lua code";
        inputVC.initialText = currentCode;
        inputVC.onComplete = ^(NSString *text) {
            if (text.length > 0) {
                self.actions[indexPath.row] = [prefix stringByAppendingString:text];
                [self saveActions];
                [self.tableView reloadData];
            }
        };
        
        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:inputVC];
        [self presentViewController:nav animated:YES completion:nil];

    } else if ([currentAction hasPrefix:@"stop trigger "]) {
        [self pickTriggerToStop:[currentAction substringFromIndex:13] done:^(NSString *key) {
            self.actions[indexPath.row] = [@"stop trigger " stringByAppendingString:key];
            [self saveActions];
            [self.tableView reloadData];
        }];
    } else if ([currentAction hasPrefix:@"delay "]) {
        if (!remoteParts && [self toggleInlineEditorForCommand:currentAction index:indexPath.row]) return;
        [self presentDelayForIndex:indexPath.row current:[currentAction substringFromIndex:6] after:0];
    } else if ([currentAction hasPrefix:@"shortcut:"]) {
        // Change the shortcut, or whether it runs silently (keeping its input)
        BOOL silent = NO;
        NSString *input = nil;
        NSString *shortcutName = [RCConfigManager shortcutNameForAction:currentAction silent:&silent input:&input];
        UIAlertController *sheet = [UIAlertController alertControllerWithTitle:shortcutName message:nil preferredStyle:UIAlertControllerStyleActionSheet];
        [sheet addAction:[UIAlertAction actionWithTitle:@"Change Shortcut" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            RCShortcutPickerViewController *shortcutPicker = [[RCShortcutPickerViewController alloc] init];
            shortcutPicker.showsSilentOption = YES;
            shortcutPicker.runSilently = silent;
            __weak RCShortcutPickerViewController *weakPicker = shortcutPicker;
            shortcutPicker.onShortcutSelected = ^(NSString *name) {
                self.actions[indexPath.row] = [RCConfigManager shortcutActionWithName:name silent:weakPicker.runSilently input:input];
                [self saveActions];
                [self.tableView reloadData];
            };
            UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:shortcutPicker];
            [self presentViewController:nav animated:YES completion:nil];
        }]];
        UIAlertAction *silentAction = [UIAlertAction actionWithTitle:@"Run Silently" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            self.actions[indexPath.row] = [RCConfigManager shortcutActionWithName:shortcutName silent:!silent input:input];
            [self saveActions];
            [self.tableView reloadData];
        }];
        @try { [silentAction setValue:@(silent) forKey:@"checked"]; } @catch (NSException *e) {} // the tick
        [sheet addAction:silentAction];
        [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
        UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:indexPath];
        sheet.popoverPresentationController.sourceView = cell ?: self.view;
        sheet.popoverPresentationController.sourceRect = cell ? cell.bounds : self.view.bounds;
        [self presentViewController:sheet animated:YES completion:nil];
    } else if ([currentAction hasPrefix:@"uiopen "]) {
        // Edit App
        RCAppPickerViewController *appPicker = [[RCAppPickerViewController alloc] init];
        appPicker.onAppSelected = ^(NSString *name, NSString *bundleId) {
            self.actions[indexPath.row] = [NSString stringWithFormat:@"uiopen %@", bundleId];
            [self saveActions];
            [self.tableView reloadData];
        };
        
        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:appPicker];
        [self presentViewController:nav animated:YES completion:nil];
    } else if ([[currentAction lowercaseString] isEqualToString:@"kill current"] ||
               [[currentAction lowercaseString] isEqualToString:@"kill front"] ||
               [[currentAction lowercaseString] isEqualToString:@"kill foreground"] ||
               [[currentAction lowercaseString] isEqualToString:@"kill current app"] ||
               [[currentAction lowercaseString] isEqualToString:@"kill front app"]) {
        // Kill Current App targets the focused app at run time: nothing to edit
        return;
    } else if ([currentAction hasPrefix:@"kill "]) {
        // Edit Kill App
        RCAppPickerViewController *appPicker = [[RCAppPickerViewController alloc] init];
        appPicker.onAppSelected = ^(NSString *name, NSString *bundleId) {
            self.actions[indexPath.row] = [NSString stringWithFormat:@"kill %@", bundleId];
            [self saveActions];
            [self.tableView reloadData];
        };
        
        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:appPicker];
        [self presentViewController:nav animated:YES completion:nil];
    } else if ([currentAction hasPrefix:@"airplay connect "] || [currentAction hasPrefix:@"airplay-connect "]) {
        [self editAirPlayConnectAtIndex:indexPath.row];
    } else if ([[currentAction lowercaseString] hasPrefix:@"watch face "]) {
        [self editWatchFaceAtIndex:indexPath.row];
    } else if ([currentAction hasPrefix:@"bt connect "] || [currentAction hasPrefix:@"bluetooth connect "] || [currentAction hasPrefix:@"bt-connect "]) {
        [self editBluetoothConnectAtIndex:indexPath.row isDisconnect:NO];
    } else if ([currentAction hasPrefix:@"bt disconnect "] || [currentAction hasPrefix:@"bluetooth disconnect "] || [currentAction hasPrefix:@"bt-disconnect "]) {
        [self editBluetoothConnectAtIndex:indexPath.row isDisconnect:YES];
    } else if ([currentAction hasPrefix:@"focus on "] || [currentAction hasPrefix:@"focus toggle "] || [currentAction isEqualToString:@"focus off"]) {
        [self editFocusAtIndex:indexPath.row];
    } else if (!remoteParts && [RCWidgetShowViewController canEditCommand:currentAction]) {
        RCWidgetShowViewController *editor = [[RCWidgetShowViewController alloc] initWithCommand:currentAction];
        __weak typeof(self) weakSelf = self;
        NSInteger row = indexPath.row;
        editor.onSave = ^(NSString *command) {
            [weakSelf storeCommand:command atIndex:row];
            [weakSelf dismissViewControllerAnimated:YES completion:nil];
        };
        [self presentViewController:[[UINavigationController alloc] initWithRootViewController:editor] animated:YES completion:nil];
    } else if (!remoteParts && [RCWidgetLookViewController canEditCommand:currentAction]) {
        RCWidgetLookViewController *editor = [[RCWidgetLookViewController alloc] initWithCommand:currentAction];
        __weak typeof(self) weakSelf = self;
        NSInteger row = indexPath.row;
        editor.onSave = ^(NSString *command) {
            [weakSelf storeCommand:command atIndex:row];
            [weakSelf dismissViewControllerAnimated:YES completion:nil];
        };
        [self presentViewController:[[UINavigationController alloc] initWithRootViewController:editor] animated:YES completion:nil];
    } else if ([RCSettingsPages pageNameInCommand:currentAction]) {
        [self editSettingsPageAtIndex:indexPath.row];
    } else if ([[currentAction lowercaseString] hasPrefix:@"safari clear-history "] || [[currentAction lowercaseString] hasPrefix:@"safari clear history "]) {
        NSArray<NSArray<NSString *> *> *choices = @[
            @[ @"Last Hour", @"last-hour" ],
            @[ @"Today", @"today" ],
            @[ @"Today and Yesterday", @"today-and-yesterday" ],
            @[ @"All Time", @"all-time" ]
        ];
        UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Clear Safari History"
                                                                       message:@"Choose how far back to clear browsing history and website data."
                                                                preferredStyle:UIAlertControllerStyleActionSheet];
        __weak typeof(self) weakSelf = self;
        NSInteger row = indexPath.row;
        for (NSArray<NSString *> *choice in choices) {
            [sheet addAction:[UIAlertAction actionWithTitle:choice[0] style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *action) {
                __strong typeof(weakSelf) strongSelf = weakSelf;
                if (!strongSelf) return;
                NSString *newCmd = [NSString stringWithFormat:@"safari clear-history %@", choice[1]];
                if ([strongSelf.actions[row] isKindOfClass:[NSDictionary class]]) {
                    NSMutableDictionary *d = [strongSelf.actions[row] mutableCopy];
                    d[@"command"] = newCmd;
                    strongSelf.actions[row] = d;
                } else {
                    strongSelf.actions[row] = newCmd;
                }
                [strongSelf saveActions];
                [strongSelf.tableView reloadData];
            }]];
        }
        [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
        UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:indexPath];
        sheet.popoverPresentationController.sourceView = cell ?: self.view;
        sheet.popoverPresentationController.sourceRect = cell ? cell.bounds : CGRectMake(self.view.bounds.size.width / 2, self.view.bounds.size.height / 2, 1, 1);
        [self presentViewController:sheet animated:YES completion:nil];
    } else if ([currentAction hasPrefix:@"km "] || [currentAction isEqualToString:@"km"]) {
        NSString *macroName = @"";
        NSString *paramVal = @"";
        rc_parse_km_cmd(currentAction, &macroName, &paramVal);
        
        UIAlertController *sheet = [UIAlertController alertControllerWithTitle:macroName.length ? macroName : @"Keyboard Maestro"
                                                                       message:paramVal.length ? [NSString stringWithFormat:@"Parameter: %@", paramVal] : @"No parameter configured"
                                                                preferredStyle:UIAlertControllerStyleActionSheet];
        
        [sheet addAction:[UIAlertAction actionWithTitle:@"Edit Parameter / Value…" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            [self promptEditKMParameterAtIndex:indexPath.row];
        }]];
        
        if (paramVal.length > 0) {
            [sheet addAction:[UIAlertAction actionWithTitle:@"Remove Parameter" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
                NSString *newCmd = [NSString stringWithFormat:@"km trigger \"%@\"", macroName];
                if ([self.actions[indexPath.row] isKindOfClass:[NSDictionary class]]) {
                    NSMutableDictionary *d = [self.actions[indexPath.row] mutableCopy];
                    d[@"command"] = newCmd;
                    self.actions[indexPath.row] = d;
                } else {
                    self.actions[indexPath.row] = newCmd;
                }
                [self saveActions];
                [self.tableView reloadData];
            }]];
        }
        
        [sheet addAction:[UIAlertAction actionWithTitle:@"Change Macro…" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            RCKMMacroPickerViewController *picker = [[RCKMMacroPickerViewController alloc] init];
            picker.onMacroSelected = ^(NSString *cmd) {
                if ([self.actions[indexPath.row] isKindOfClass:[NSDictionary class]]) {
                    NSMutableDictionary *d = [self.actions[indexPath.row] mutableCopy];
                    d[@"command"] = cmd;
                    self.actions[indexPath.row] = d;
                } else {
                    self.actions[indexPath.row] = cmd;
                }
                [self saveActions];
                [self.tableView reloadData];
                [self dismissViewControllerAnimated:YES completion:nil];
            };
            UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:picker];
            picker.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Cancel" style:UIBarButtonItemStylePlain target:self action:@selector(dismissModalPicker)];
            [self presentViewController:nav animated:YES completion:nil];
        }]];
        
        [sheet addAction:[UIAlertAction actionWithTitle:@"Test Macro" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            [[RCServerClient sharedClient] executeCommand:currentAction completion:^(NSString * _Nullable output, NSError * _Nullable error) {}];
        }]];
        
        [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
        
        sheet.popoverPresentationController.sourceView = self.view;
        UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:indexPath];
        if (cell) {
            sheet.popoverPresentationController.sourceRect = cell.bounds;
            sheet.popoverPresentationController.sourceView = cell;
        }
        [self presentViewController:sheet animated:YES completion:nil];
        return;
    } else if ([currentAction hasPrefix:@"ha "] || [currentAction isEqualToString:@"ha"]) {
        [self presentHAActionOptionsAtIndex:indexPath.row];
        return;
    } else if ([RCScreenActions parseCommand:currentAction verb:NULL text:NULL seconds:NULL]) {
        // A screen action: its text (and how long, to wait) again
        NSString *verb = nil;
        [RCScreenActions parseCommand:currentAction verb:&verb text:NULL seconds:NULL];
        __weak typeof(self) weakSelf = self;
        NSInteger row = indexPath.row;
        [RCScreenActions promptForVerb:verb existing:currentAction from:self done:^(NSString *command) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf || row >= (NSInteger)strongSelf.actions.count) return;
            strongSelf.actions[row] = command;
            [strongSelf saveActions];
            [strongSelf.tableView reloadData];
        }];
        return;
    } else if ([RCGesturesViewController gestureForCommand:currentAction]) {
        // Play Gesture: its own page, with this action's gesture and speed
        RCPlayGestureViewController *page = [[RCPlayGestureViewController alloc] init];
        page.command = currentAction;
        __weak typeof(self) weakSelf = self;
        __weak RCPlayGestureViewController *weakPage = page;
        page.onSave = ^(NSString *command) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            strongSelf.actions[indexPath.row] = command;
            [strongSelf saveActions];
            [strongSelf.tableView reloadData];
            [weakPage.navigationController popViewControllerAnimated:YES];
        };
        [self.navigationController pushViewController:page animated:YES];
        return;
    } else if ([currentAction isEqualToString:@"unlock"] || [currentAction hasPrefix:@"unlock "]) {
        [self promptEditUnlockActionAtIndex:indexPath.row];
        return;
    } else if ([currentAction isEqualToString:@"lock-toggle"] || [currentAction isEqualToString:@"lock toggle"] || [currentAction hasPrefix:@"lock-toggle "] || [currentAction hasPrefix:@"lock toggle "]) {
        [self promptEditLockToggleActionAtIndex:indexPath.row];
        return;
    } else if ([RCHapticPattern isHapticCommand:currentAction]) {
        __weak typeof(self) weakSelf = self;
        NSInteger index = indexPath.row;
        [self showHapticEditorWithCommand:currentAction onSave:^(NSString *cmd) {
            [weakSelf storeCommand:cmd atIndex:index];
        }];
    } else if ([RCClearNotificationsCommand isClearCommand:currentAction]) {
        __weak typeof(self) weakSelf = self;
        NSInteger index = indexPath.row;
        [self showClearNotificationsEditorWithCommand:currentAction onSave:^(NSString *cmd) {
            [weakSelf storeCommand:cmd atIndex:index];
        }];
    } else if ([RCToneCommand isToneCommand:currentAction]) {
        __weak typeof(self) weakSelf = self;
        NSInteger index = indexPath.row;
        [self showToneEditorWithCommand:currentAction onSave:^(NSString *cmd) {
            [weakSelf storeCommand:cmd atIndex:index];
        }];
    } else if ([RCAppNotificationsCommand isAppNotificationsCommand:currentAction]) {
        __weak typeof(self) weakSelf = self;
        NSInteger index = indexPath.row;
        [self showAppNotificationsEditorWithCommand:currentAction onSave:^(NSString *cmd) {
            [weakSelf storeCommand:cmd atIndex:index];
        }];
    } else if ([RCTimerCommand isTimerCommand:currentAction]) {
        __weak typeof(self) weakSelf = self;
        NSInteger index = indexPath.row;
        [self showTimerEditorWithCommand:currentAction onSave:^(NSString *cmd) {
            [weakSelf storeCommand:cmd atIndex:index];
        }];
    } else if ([RCNotifyCommand isNotifyCommand:currentAction]) {
        __weak typeof(self) weakSelf = self;
        NSInteger index = indexPath.row;
        [self showNotificationEditorWithCommand:currentAction onSave:^(NSString *cmd) {
            [weakSelf storeCommand:cmd atIndex:index];
        }];
    } else if ([currentAction hasPrefix:@"toast "] || [currentAction isEqualToString:@"toast"]) {
        // Edit Toast in place; anything without a message keeps the full editor
        if (!remoteParts && [self toggleInlineEditorForCommand:currentAction index:indexPath.row]) return;
        NSString *toastTitle = nil, *toastSub = nil, *toastIcon = nil;
        rc_parse_toast_cmd(currentAction, &toastTitle, &toastSub, &toastIcon);
        __weak typeof(self) weakSelf = self;
        NSInteger index = indexPath.row;
        [self showToastEditorWithTitle:toastTitle message:toastSub icon:toastIcon isNew:NO onSave:^(NSString *cmd) {
            [weakSelf storeCommand:cmd atIndex:index]; // keeps any settings around the command
        }];
    } else if ([currentAction isEqualToString:@"http-request"] || [currentAction hasPrefix:@"http-request "]) {
        [self promptEditHTTPRequestActionAtIndex:indexPath.row];
        return;
    } else if ([RCDevAnnotateAction isDevAnnotateCommand:currentAction]) {
        [self promptEditDevAnnotateActionAtIndex:indexPath.row];
        return;
    } else if ([currentAction hasPrefix:@"ssh-run "]) {
        [self promptEditSSHRunActionAtIndex:indexPath.row];
        return;
    } else if ([currentAction hasPrefix:@"rc-run "]) {
        [self promptEditRemoteRunActionAtIndex:indexPath.row];
        return;
    } else if (remoteParts) {
        // A remote action whose inner command has no editor of its own: edit the
        // client and the command together, like the Remote Client... menu does.
        [self finishPendingRemoteEdit];
        [self promptEditRemoteRunActionAtIndex:indexPath.row];
        return;
    } else {
        // Any other command: the command editor, with the variable menu
        RCTextInputViewController *inputVC = [[RCTextInputViewController alloc] init];
        inputVC.promptTitle = @"Edit Action";
        inputVC.initialText = currentAction;
        inputVC.variableActions = self.actions;
        inputVC.onComplete = ^(NSString *text) {
            if (text.length > 0) [self storeCommand:text atIndex:indexPath.row];
        };
        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:inputVC];
        [self presentViewController:nav animated:YES completion:nil];
    }
}

- (void)promptEditHTTPRequestActionAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.actions.count) return;

    id actionData = self.actions[index];
    NSString *action = [actionData isKindOfClass:[NSDictionary class]] ? ((NSDictionary *)actionData)[@"command"] : actionData;
    if (![action isKindOfClass:[NSString class]]) return;

    RCHTTPRequestEditorViewController *editor = [[RCHTTPRequestEditorViewController alloc] initWithActionString:action];
    __weak typeof(self) weakSelf = self;
    editor.onSave = ^(NSString *newAction) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        id existing = strongSelf.actions[index];
        if ([existing isKindOfClass:[NSDictionary class]]) {
            NSMutableDictionary *dict = [(NSDictionary *)existing mutableCopy];
            dict[@"command"] = newAction;
            strongSelf.actions[index] = dict;
        } else {
            strongSelf.actions[index] = newAction;
        }
        [strongSelf saveActions];
        [strongSelf.tableView reloadData];
        [strongSelf.navigationController popViewControllerAnimated:YES];
    };
    [self.navigationController pushViewController:editor animated:YES];
}

- (void)promptEditDevAnnotateActionAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.actions.count) return;

    id actionData = self.actions[index];
    NSString *action = [actionData isKindOfClass:[NSDictionary class]] ? ((NSDictionary *)actionData)[@"command"] : actionData;
    if (![RCDevAnnotateAction isDevAnnotateCommand:action]) return;

    RCDevAnnotateEditorViewController *editor = [[RCDevAnnotateEditorViewController alloc] initWithActionString:action];
    __weak typeof(self) weakSelf = self;
    editor.onSave = ^(NSString *newAction) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        id existing = strongSelf.actions[index];
        if ([existing isKindOfClass:[NSDictionary class]]) {
            NSMutableDictionary *dict = [(NSDictionary *)existing mutableCopy];
            dict[@"command"] = newAction;
            strongSelf.actions[index] = dict;
        } else {
            strongSelf.actions[index] = newAction;
        }
        [strongSelf saveActions];
        [strongSelf.tableView reloadData];
        [strongSelf.navigationController popViewControllerAnimated:YES];
    };
    [self.navigationController pushViewController:editor animated:YES];
}

- (void)promptEditSSHRunActionAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.actions.count) return;

    NSArray<NSDictionary *> *hosts = [RCConfigManager sharedManager].sshHosts;
    if (hosts.count == 0) {
        RCPresentSetupNeeded(self, RCSetupKindSSHHost, @"No Servers", @"This command runs on a server. Add one to pick it.", ^(NSDictionary *host) {
            [self promptEditSSHRunActionAtIndex:index];
        });
        return;
    }

    NSString *action = nil;
    id actionData = self.actions[index];
    if ([actionData isKindOfClass:[NSDictionary class]]) {
        action = ((NSDictionary *)actionData)[@"command"];
    } else if ([actionData isKindOfClass:[NSString class]]) {
        action = (NSString *)actionData;
    }
    if (![action isKindOfClass:[NSString class]] || ![action hasPrefix:@"ssh-run "]) return;

    NSString *payload = [action substringFromIndex:8];
    NSRange firstSpace = [payload rangeOfString:@" "];
    NSString *hostId = firstSpace.location == NSNotFound ? payload : [payload substringToIndex:firstSpace.location];
    NSString *command = firstSpace.location == NSNotFound ? @"" : [payload substringFromIndex:firstSpace.location + 1];

    RCSSHActionEditorViewController *editor = [[RCSSHActionEditorViewController alloc] initWithHostId:hostId command:command];
    __weak typeof(self) weakSelf = self;
    editor.onSave = ^(NSString *newHostId, NSString *newCommand) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        NSString *newAction = [NSString stringWithFormat:@"ssh-run %@ %@", newHostId, newCommand];
        id existing = strongSelf.actions[index];
        if ([existing isKindOfClass:[NSDictionary class]]) {
            NSMutableDictionary *dict = [(NSDictionary *)existing mutableCopy];
            dict[@"command"] = newAction;
            strongSelf.actions[index] = dict;
        } else {
            strongSelf.actions[index] = newAction;
        }
        [strongSelf saveActions];
        [strongSelf.tableView reloadData];
        [strongSelf.navigationController popViewControllerAnimated:YES];
    };
    [self.navigationController pushViewController:editor animated:YES];
}

- (void)promptEditRemoteRunActionAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.actions.count) return;

    NSArray<NSDictionary *> *clients = [RCConfigManager sharedManager].rcClients;
    if (clients.count == 0) {
        RCPresentSetupNeeded(self, RCSetupKindRemoteRC, @"No Devices", @"This command runs on another device with RemoteCompanion. Add one to pick it.", ^(NSDictionary *client) {
            [self promptEditRemoteRunActionAtIndex:index];
        });
        return;
    }

    NSString *action = nil;
    id actionData = self.actions[index];
    if ([actionData isKindOfClass:[NSDictionary class]]) {
        action = ((NSDictionary *)actionData)[@"command"];
    } else if ([actionData isKindOfClass:[NSString class]]) {
        action = (NSString *)actionData;
    }
    if (![action isKindOfClass:[NSString class]] || ![action hasPrefix:@"rc-run "]) return;

    NSString *payload = [action substringFromIndex:7];
    NSRange firstSpace = [payload rangeOfString:@" "];
    NSString *clientId = firstSpace.location == NSNotFound ? payload : [payload substringToIndex:firstSpace.location];
    NSString *command = firstSpace.location == NSNotFound ? @"" : [payload substringFromIndex:firstSpace.location + 1];

    RCRemoteActionEditorViewController *editor = [[RCRemoteActionEditorViewController alloc] initWithClientId:clientId command:command];
    __weak typeof(self) weakSelf = self;
    editor.onSave = ^(NSString *newClientId, NSString *newCommand) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        NSString *newAction = [NSString stringWithFormat:@"rc-run %@ %@", newClientId, newCommand];
        id existing = strongSelf.actions[index];
        if ([existing isKindOfClass:[NSDictionary class]]) {
            NSMutableDictionary *dict = [(NSDictionary *)existing mutableCopy];
            dict[@"command"] = newAction;
            strongSelf.actions[index] = dict;
        } else {
            strongSelf.actions[index] = newAction;
        }
        [strongSelf saveActions];
        [strongSelf.tableView reloadData];
        [strongSelf.navigationController popViewControllerAnimated:YES];
    };
    [self.navigationController pushViewController:editor animated:YES];
}

// Lets a Remote RC action change its inner action while keeping the same device.
- (void)promptChangeRemoteActionAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.actions.count) return;
    NSDictionary *parts = [self remotePartsForAction:self.actions[index]];
    if (!parts) return;

    NSDictionary *client = [[RCConfigManager sharedManager] rcClientForId:parts[@"clientId"]];
    if (!client) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Remote RC Client Not Found"
            message:@"The device this action targets is no longer configured. Use Remote Client... to pick another one."
            preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }

    RCActionPickerViewController *picker = [[RCActionPickerViewController alloc] init];
    [picker startInRemoteModeWithClient:client];
    __weak typeof(self) weakSelf = self;
    picker.onActionSelected = ^(NSString *action) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        [strongSelf storeCommand:action atIndex:index];
        [strongSelf saveActions];
        [strongSelf.tableView reloadData];
    };
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:picker];
    [self presentViewController:nav animated:YES completion:nil];
}

// The Notification action's editor (a card); onSave gets the new command
- (void)showNotificationEditorWithCommand:(NSString *)command onSave:(void (^)(NSString *cmd))onSave {
    RCNotificationEditorViewController *editor = [[RCNotificationEditorViewController alloc] initWithCommand:command];
    editor.variableActions = self.actions;
    editor.onSave = onSave;
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:editor];
    [self presentViewController:nav animated:YES completion:nil];
}

// Pattern of a Haptic Feedback action (a card)
- (void)showHapticEditorWithCommand:(NSString *)command onSave:(void (^)(NSString *cmd))onSave {
    RCHapticPatternViewController *editor = [[RCHapticPatternViewController alloc] initWithPattern:[RCHapticPattern patternForCommand:command] allowsNone:NO];
    editor.savesWithButton = YES;
    editor.onPick = ^(NSString *pattern) {
        if (onSave) onSave([RCHapticPattern commandForPattern:pattern]);
    };
    [self presentViewController:[[UINavigationController alloc] initWithRootViewController:editor] animated:YES completion:nil];
}

// Apps and text filters of a Clear Notifications action (a card)
- (void)showClearNotificationsEditorWithCommand:(NSString *)command onSave:(void (^)(NSString *cmd))onSave {
    RCClearNotificationsEditorViewController *editor = [[RCClearNotificationsEditorViewController alloc] initWithCommand:command];
    editor.variableActions = self.actions;
    editor.onSave = onSave;
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:editor];
    [self presentViewController:nav animated:YES completion:nil];
}

// Tone / ringtone picker and options for a Play Tone action (a card)
- (void)showToneEditorWithCommand:(NSString *)command onSave:(void (^)(NSString *cmd))onSave {
    RCToneEditorViewController *editor = [[RCToneEditorViewController alloc] initWithCommand:command];
    editor.variableActions = self.actions;
    editor.onSave = onSave;
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:editor];
    [self presentViewController:nav animated:YES completion:nil];
}

// Apps, mode, and optional duration for an App Notifications action (a card)
- (void)showAppNotificationsEditorWithCommand:(NSString *)command onSave:(void (^)(NSString *cmd))onSave {
    RCAppNotificationsEditorViewController *editor = [[RCAppNotificationsEditorViewController alloc] initWithCommand:command];
    editor.variableActions = self.actions;
    editor.onSave = onSave;
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:editor];
    [self presentViewController:nav animated:YES completion:nil];
}

// Mode, duration, and optional label of a Timer action (a card)
- (void)showTimerEditorWithCommand:(NSString *)command onSave:(void (^)(NSString *cmd))onSave {
    RCTimerEditorViewController *editor = [[RCTimerEditorViewController alloc] initWithCommand:command];
    editor.variableActions = self.actions;
    editor.onSave = onSave;
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:editor];
    [self presentViewController:nav animated:YES completion:nil];
}

// The one toast editor. New toasts and edits both come through here,
// so they always look and save the same way.
- (void)showToastEditorWithTitle:(NSString *)title
                        message:(NSString *)message
                           icon:(NSString *)icon
                          isNew:(BOOL)isNew
                         onSave:(void (^)(NSString *cmd))onSave {
    RCToastEditorViewController *editor = [[RCToastEditorViewController alloc] initWithToastTitle:title
                                                                                         message:message
                                                                                            icon:icon
                                                                                           isNew:isNew];
    editor.variableActions = self.actions;
    editor.onSave = ^(NSString *t, NSString *m, NSString *i) {
        if (onSave) onSave(rc_build_toast_command(t, m, i));
    };
    // A card like the other editors: swiping it down cancels. During an add it opens over the
    // action picker, and saving closes both.
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:editor];
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)promptEditUnlockActionAtIndex:(NSInteger)index {
    [self promptEditPasscodeActionAtIndex:index title:@"Edit Unlock Action" base:@"unlock" noPasscodeTitle:@"Ask for Passcode"];
}

- (void)promptEditLockToggleActionAtIndex:(NSInteger)index {
    [self promptEditPasscodeActionAtIndex:index title:@"Edit Lock Toggle Action" base:@"lock-toggle" noPasscodeTitle:@"Ask for Passcode"];
}

- (void)promptEditPasscodeActionAtIndex:(NSInteger)index title:(NSString *)title base:(NSString *)base noPasscodeTitle:(NSString *)noPasscodeTitle {
    if (index < 0 || index >= self.actions.count) return;
    // Whether a passcode is saved decides the field's hint, so ask the tweak first
    [RCConfigManager checkUnlockPasscodeSaved:^(BOOL saved) {
        [self presentEditPasscodeAlertAtIndex:index title:title base:base noPasscodeTitle:noPasscodeTitle passcodeSaved:saved];
    }];
}

- (void)presentEditPasscodeAlertAtIndex:(NSInteger)index title:(NSString *)title base:(NSString *)base noPasscodeTitle:(NSString *)noPasscodeTitle passcodeSaved:(BOOL)saved {
    if (index < 0 || index >= self.actions.count) return;
    id item = self.actions[index];
    NSString *cmdStr = [item isKindOfClass:[NSDictionary class]] ? ((NSDictionary *)item)[@"command"] : item;
    // An older action may still hold its passcode in plain text; saving moves it to the Keychain
    NSString *plainPin = [RCConfigManager plainPasscodeInCommand:cmdStr base:NULL];
    NSString *savedCommand = [base stringByAppendingString:@" saved"];
    BOOL hasPasscode = plainPin.length > 0 || saved;
    
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                   message:@"Unlocks automatically with the device passcode, kept in the Keychain on this iPhone only."
                                                            preferredStyle:UIAlertControllerStyleAlert];
    
    [alert addTextFieldWithConfigurationHandler:^(UITextField * _Nonnull textField) {
        textField.placeholder = hasPasscode ? @"Saved (leave blank to keep)" : @"Passcode";
        textField.keyboardType = UIKeyboardTypeNumbersAndPunctuation;
        textField.secureTextEntry = YES;
    }];
    
    __weak typeof(self) weakSelf = self;
    void (^apply)(NSString *) = ^(NSString *finalCmd) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || index >= strongSelf.actions.count) return;
        if ([strongSelf.actions[index] isKindOfClass:[NSDictionary class]]) {
            NSMutableDictionary *d = [strongSelf.actions[index] mutableCopy];
            d[@"command"] = finalCmd;
            strongSelf.actions[index] = d;
        } else {
            strongSelf.actions[index] = finalCmd;
        }
        [strongSelf saveActions];
        [strongSelf.tableView reloadData];
    };
    void (^fail)(NSString *) = ^(NSString *message) {
        UIAlertController *error = [UIAlertController alertControllerWithTitle:@"Passcode Not Changed" message:message preferredStyle:UIAlertControllerStyleAlert];
        [error addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
        [weakSelf presentViewController:error animated:YES completion:nil];
    };
    
    UIAlertAction *saveAction = [UIAlertAction actionWithTitle:@"Use Saved Passcode" style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
        NSString *pin = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (!pin.length) pin = plainPin;
        if (!pin.length) {
            if (saved) apply(savedCommand);
            else fail(@"Enter the device passcode.");
            return;
        }
        [RCConfigManager saveUnlockPasscode:pin completion:^(NSString *error) {
            if (error) fail(error);
            else apply(savedCommand);
        }];
    }];
    
    UIAlertAction *noPasscode = [UIAlertAction actionWithTitle:noPasscodeTitle style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
        apply(base);
    }];
    
    // Deletes it from the Keychain for every action; this one then goes without
    UIAlertAction *removePasscode = [UIAlertAction actionWithTitle:@"Forget Saved Passcode" style:UIAlertActionStyleDestructive handler:^(UIAlertAction * _Nonnull action) {
        [RCConfigManager forgetUnlockPasscode:^(NSString *error) {
            if (error) fail(error);
            else apply(base);
        }];
    }];
    
    UIAlertAction *cancel = [UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil];
    
    [alert addAction:noPasscode];
    [alert addAction:saveAction];
    if (saved) [alert addAction:removePasscode];
    [alert addAction:cancel];
    alert.preferredAction = saveAction;
    
    [self presentViewController:alert animated:YES completion:nil];
}

// An existing Home Assistant action: the same choices as the entity picker, with the
// current one ticked, plus changing the entity or editing the raw command.
- (void)presentHAActionOptionsAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.actions.count) return;
    id item = self.actions[index];
    NSString *command = [item isKindOfClass:[NSDictionary class]] ? ((NSDictionary *)item)[@"command"] : item;
    if (![command isKindOfClass:[NSString class]]) return;

    NSString *eid = nil;
    NSString *service = nil;
    BOOL parsed = [RCHAEntityPickerViewController parseCommand:command entityId:&eid service:&service];
    NSString *domain = parsed ? [eid componentsSeparatedByString:@"."].firstObject : nil;

    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:(parsed ? [RCHAEntityPickerViewController friendlyNameForEntity:eid] : [[RCConfigManager sharedManager] nameForCommand:command truncate:NO])
                                                                   message:(parsed ? eid : nil)
                                                            preferredStyle:UIAlertControllerStyleActionSheet];

    NSArray<NSDictionary *> *choices = nil;
    BOOL standardService = NO;
    if (parsed) {
        if ([domain isEqualToString:@"scene"]) {
            choices = @[ @{ @"title": @"Activate Scene", @"action": @"scene.turn_on" } ];
            standardService = [service isEqualToString:@"scene.turn_on"];
        } else if ([domain isEqualToString:@"script"]) {
            NSString *action = [NSString stringWithFormat:@"script.%@", [eid componentsSeparatedByString:@"."].lastObject];
            choices = @[ @{ @"title": @"Run Script", @"action": action } ];
            standardService = [service isEqualToString:action];
        } else if ([domain isEqualToString:@"automation"]) {
            choices = @[ @{ @"title": @"Trigger Automation", @"action": @"automation.trigger" } ];
            standardService = [service isEqualToString:@"automation.trigger"];
        } else {
            choices = @[
                @{ @"title": @"Toggle", @"action": @"toggle" },
                @{ @"title": @"Turn On", @"action": @"turn_on" },
                @{ @"title": @"Turn Off", @"action": @"turn_off" }
            ];
            standardService = [service isEqualToString:[NSString stringWithFormat:@"%@.toggle", domain]] ||
                              [service isEqualToString:[NSString stringWithFormat:@"%@.turn_on", domain]] ||
                              [service isEqualToString:[NSString stringWithFormat:@"%@.turn_off", domain]];
        }
    }

    for (NSDictionary *choice in choices) {
        NSString *action = choice[@"action"];
        BOOL shortAction = [action isEqualToString:@"toggle"] || [action isEqualToString:@"turn_on"] || [action isEqualToString:@"turn_off"];
        NSString *choiceService = shortAction ? [NSString stringWithFormat:@"%@.%@", domain, action] : action;
        NSString *newCommand = shortAction ? [NSString stringWithFormat:@"ha %@ %@", action, eid]
                                           : [NSString stringWithFormat:@"ha call %@ %@", action, eid];
        UIAlertAction *choiceAction = [UIAlertAction actionWithTitle:choice[@"title"] style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            [self storeCommand:newCommand atIndex:index];
        }];
        if ([choiceService isEqualToString:service]) {
            @try { [choiceAction setValue:@(YES) forKey:@"checked"]; } @catch (NSException *e) {}
        }
        [sheet addAction:choiceAction];
    }

    __weak typeof(self) weakSelf = self;
    if (!parsed || !standardService) {
        [sheet addAction:[UIAlertAction actionWithTitle:@"Edit Command…" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            RCTextInputViewController *inputVC = [[RCTextInputViewController alloc] init];
            inputVC.promptTitle = @"Edit Action";
            inputVC.initialText = command;
            inputVC.variableActions = strongSelf.actions;
            inputVC.onComplete = ^(NSString *text) {
                if (text.length > 0) [strongSelf storeCommand:text atIndex:index];
            };
            UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:inputVC];
            [strongSelf presentViewController:nav animated:YES completion:nil];
        }]];
    }

    [sheet addAction:[UIAlertAction actionWithTitle:@"Change Entity…" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        // Let the sheet finish dismissing before the picker takes over
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            RCHAEntityPickerViewController *picker = [[RCHAEntityPickerViewController alloc] init];
            picker.editingCommand = command;
            picker.onEntitySelected = ^(NSString *newCommand) {
                [strongSelf storeCommand:newCommand atIndex:index];
            };
            [strongSelf.navigationController pushViewController:picker animated:YES];
        });
    }]];

    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:index inSection:0]];
    if (cell && sheet.popoverPresentationController) {
        sheet.popoverPresentationController.sourceView = cell;
        sheet.popoverPresentationController.sourceRect = cell.bounds;
    } else {
        [self configurePopoverSourceForAlert:sheet];
    }
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)promptEditKMParameterAtIndex:(NSInteger)index {
    if (index < 0 || index >= self.actions.count) return;
    id item = self.actions[index];
    NSString *cmdStr = [item isKindOfClass:[NSDictionary class]] ? ((NSDictionary *)item)[@"command"] : item;
    NSString *macroName = @"";
    NSString *paramVal = @"";
    rc_parse_km_cmd(cmdStr, &macroName, &paramVal);
    
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"Parameter: %@", macroName]
                                                                   message:@"Enter value passed to KM %TriggerValue% (leave empty for none):"
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.text = paramVal;
        tf.placeholder = @"Parameter / Value (optional)";
        tf.autocorrectionType = UITextAutocorrectionTypeNo;
        tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
    }];
    
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Save" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        NSString *val = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        NSString *newCmd;
        if (val.length > 0) {
            newCmd = [NSString stringWithFormat:@"km trigger \"%@\" \"%@\"", macroName, val];
        } else {
            newCmd = [NSString stringWithFormat:@"km trigger \"%@\"", macroName];
        }
        if ([self.actions[index] isKindOfClass:[NSDictionary class]]) {
            NSMutableDictionary *d = [self.actions[index] mutableCopy];
            d[@"command"] = newCmd;
            self.actions[index] = d;
        } else {
            self.actions[index] = newCmd;
        }
        [self saveActions];
        [self.tableView reloadData];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)dismissModalPicker {
    [self dismissViewControllerAnimated:YES completion:nil];
}

// Opens the Focus modes over the editor with the action's Focus ticked; choosing one asks Turn
// On or Toggle and how long again, choosing Off makes it "focus off"
- (void)editFocusAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.actions.count || ![self.actions[index] isKindOfClass:[NSString class]]) return;
    NSString *action = self.actions[index];
    BOOL toggle = [action hasPrefix:@"focus toggle "];
    NSString *current = [action hasPrefix:@"focus on "] ? [action substringFromIndex:9] : toggle ? [action substringFromIndex:13] : @"";
    RCFocusSplitDuration(current, &current);

    RCFocusPickerViewController *picker = [[RCFocusPickerViewController alloc] initWithTitle:@"Set Focus"
                                                                                  fixedRows:@[ @{ @"name": @"Off", @"value": @"", @"icon": @"moon.zzz" } ]];
    picker.currentValue = current;
    picker.buildsCommand = YES;
    __weak typeof(self) weakSelf = self;
    picker.onSelected = ^(NSDictionary *row) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || index >= (NSInteger)strongSelf.actions.count) return;
        strongSelf.actions[index] = row[@"command"];
        [strongSelf saveActions];
        [strongSelf.tableView reloadData];
        [strongSelf dismissViewControllerAnimated:YES completion:nil];
    };
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:picker];
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)editSettingsPageAtIndex:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.actions.count || ![self.actions[index] isKindOfClass:[NSString class]]) return;
    RCSettingsPagePickerViewController *picker = [[RCSettingsPagePickerViewController alloc] init];
    picker.currentPage = [RCSettingsPages pageNameInCommand:self.actions[index]];
    __weak typeof(self) weakSelf = self;
    picker.onSelected = ^(NSString *command) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || index >= (NSInteger)strongSelf.actions.count) return;
        strongSelf.actions[index] = command;
        [strongSelf saveActions];
        [strongSelf.tableView reloadData];
        [strongSelf dismissViewControllerAnimated:YES completion:nil];
    };
    [self presentViewController:[[UINavigationController alloc] initWithRootViewController:picker] animated:YES completion:nil];
}

- (void)editAirPlayConnectAtIndex:(NSInteger)index {
    [self presentDevicePickerWithKind:RCDevicePickerKindAirPlay title:@"AirPlay Device" commandPrefix:@"airplay connect" index:index];
}

- (void)editWatchFaceAtIndex:(NSInteger)index {
    [self presentDevicePickerWithKind:RCDevicePickerKindWatchFace title:@"Switch Watch Face" commandPrefix:@"watch face" index:index];
}

- (void)editBluetoothConnectAtIndex:(NSInteger)index isDisconnect:(BOOL)isDisconnect {
    [self presentDevicePickerWithKind:RCDevicePickerKindBluetooth
                                title:isDisconnect ? @"Disconnect Bluetooth" : @"Connect Bluetooth"
                        commandPrefix:isDisconnect ? @"bt disconnect" : @"bt connect"
                                index:index];
}

// Opens the device list over the editor with the action's current device ticked;
// choosing one rewrites the action as "<prefix> <device>"
- (void)presentDevicePickerWithKind:(RCDevicePickerKind)kind title:(NSString *)title commandPrefix:(NSString *)prefix index:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.actions.count || ![self.actions[index] isKindOfClass:[NSString class]]) return;
    NSString *action = self.actions[index];
    // The device: everything after the command word(s), minus an AirPlay/WatchFace "UID # " part
    NSString *current = @"";
    for (NSString *word in @[ @"airplay connect ", @"airplay-connect ", @"watch face ", @"bluetooth disconnect ", @"bluetooth connect ", @"bt disconnect ", @"bt connect ", @"bt-disconnect ", @"bt-connect " ]) {
        if ([action.lowercaseString hasPrefix:word]) { current = [action substringFromIndex:word.length]; break; }
    }
    NSRange hash = [current rangeOfString:@" # "];
    if (hash.location != NSNotFound) current = [current substringFromIndex:NSMaxRange(hash)];
    current = [current stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"\" \t"]];

    RCDevicePickerViewController *picker = [[RCDevicePickerViewController alloc] initWithKind:kind title:title];
    picker.currentDevice = current;
    __weak typeof(self) weakSelf = self;
    __weak RCDevicePickerViewController *weakPicker = picker;
    picker.onDeviceSelected = ^(NSDictionary *device) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || index >= (NSInteger)strongSelf.actions.count) return;
        strongSelf.actions[index] = [NSString stringWithFormat:@"%@ %@", prefix, device[@"target"]];
        [strongSelf saveActions];
        [strongSelf.tableView reloadData];
        [weakPicker dismissViewControllerAnimated:YES completion:nil];
    };
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:picker];
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)applySectionCardStyleToCell:(UITableViewCell *)cell atIndexPath:(NSIndexPath *)indexPath {
    RCConfigManager *config = [RCConfigManager sharedManager];
    UIColor *fillColor = [config tweakColorForKey:@"blockBackground" defaultVal:0.12];
    UIColor *selectedFillColor = [config tweakColorForKey:@"selectionHighlight" defaultVal:0.15];
    UIColor *borderColor = [config tweakColorForKey:@"borders" defaultVal:0.14];
    BOOL running = [self.runningIndexes containsIndex:indexPath.row];
    BOOL open = [self inlineEditorIsOpenAtRow:indexPath.row];
    if (running) {
        fillColor = [[UIColor systemGreenColor] colorWithAlphaComponent:0.22];
        selectedFillColor = [[UIColor systemGreenColor] colorWithAlphaComponent:0.28];
        borderColor = [UIColor systemGreenColor];
        cell.imageView.tintColor = [UIColor systemGreenColor];
    }
    CGFloat borderWidth = (running && open) ? 1.5 : 1.0;

    RCActionCardBackgroundView *card = [cell.backgroundView isKindOfClass:[RCActionCardBackgroundView class]]
        ? (RCActionCardBackgroundView *)cell.backgroundView
        : [[RCActionCardBackgroundView alloc] initWithFrame:cell.bounds];
    card.fillColor = fillColor;
    card.borderColor = borderColor;
    card.borderWidth = borderWidth;

    RCActionCardBackgroundView *selectedCard = [cell.selectedBackgroundView isKindOfClass:[RCActionCardBackgroundView class]]
        ? (RCActionCardBackgroundView *)cell.selectedBackgroundView
        : [[RCActionCardBackgroundView alloc] initWithFrame:cell.bounds];
    selectedCard.fillColor = selectedFillColor;
    selectedCard.borderColor = borderColor;
    selectedCard.borderWidth = borderWidth;

    BOOL squareTrailing = [cell isKindOfClass:[RCActionCell class]] && ((RCActionCell *)cell).rcSwipingTrailing;
    card.squareTrailingCorners = squareTrailing;
    selectedCard.squareTrailingCorners = squareTrailing;

    // Nested rows' cards start at their guide line: the rail sits on the parent level's content
    // edge and the card's left edge moves out to meet it. The content inside keeps its inset, so
    // only the left side of the row is indented.
    NSInteger level = [self indentationLevelForRow:indexPath.row];
    CGFloat indentWidth = cell.indentationWidth > 0 ? cell.indentationWidth : 14.0f;
    CGFloat cardLeft = level > 0 ? RCActionCellIconTileInset + (level - 1) * indentWidth : 0.0;
    card.leftInset = cardLeft;
    selectedCard.leftInset = cardLeft;
    if ([cell isKindOfClass:[RCActionCell class]]) ((RCActionCell *)cell).rcCardLeftInset = cardLeft;

    cell.backgroundColor = [UIColor clearColor];
    cell.contentView.backgroundColor = [UIColor clearColor];
    if (cell.backgroundView != card) cell.backgroundView = card;
    if (cell.selectedBackgroundView != selectedCard) cell.selectedBackgroundView = selectedCard;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return _actions.count;
}

// A banner above the sequence when the trigger restarts or ignores a new trigger while running,
// so it's seen however long the sequence is
- (NSString *)runModeBannerText {
    NSString *mode = [self runMode];
    if ([mode isEqualToString:@"restart"]) return @"If triggered again while running, this sequence will start over.";
    if ([mode isEqualToString:@"single"]) return @"If triggered again while running, the new trigger will be ignored.";
    // Run Alongside, the default: shown only where a run lasts long enough for it to matter
    if ([self sequenceTakesTime]) return @"If triggered again while running, another run will start alongside.";
    return nil;
}

// Whether a run can last a while: a delay, a loop or a Wait Until
- (BOOL)sequenceTakesTime {
    for (id item in _actions) {
        if ([item isKindOfClass:[NSString class]] && [[(NSString *)item lowercaseString] hasPrefix:@"delay "]) return YES;
        if ([item isKindOfClass:[NSDictionary class]]) {
            NSString *type = [item[@"type"] isKindOfClass:[NSString class]] ? item[@"type"] : @"";
            if ([@[@"repeat", @"repeat_while", @"wait_until"] containsObject:type]) return YES;
        }
    }
    return NO;
}

- (CGFloat)runModeBannerHeightForWidth:(CGFloat)width {
    NSString *text = [self runModeBannerText];
    if (!text) return 0;
    CGFloat textWidth = width - self.tableView.layoutMargins.left - self.tableView.layoutMargins.right - 78; // margins, icon, chevron, padding
    CGRect bounds = [text boundingRectWithSize:CGSizeMake(textWidth, CGFLOAT_MAX) options:NSStringDrawingUsesLineFragmentOrigin
                                    attributes:@{ NSFontAttributeName: [UIFont systemFontOfSize:13] } context:nil];
    return MAX(40, ceil(bounds.size.height) + 20);
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    if (_actions.count == 0) return nil;
    
    CGFloat width = tableView.bounds.size.width;
    CGFloat bannerHeight = [self runModeBannerHeightForWidth:width];
    CGFloat stripBoxHeight = [self showsRunStrip] ? [self runStripHeightForWidth:width] : 0;
    CGFloat stripHeight = stripBoxHeight > 0 ? stripBoxHeight + 12 : 0; // the gap below it
    CGFloat top = (bannerHeight > 0 ? bannerHeight + 12 : 0) + stripHeight;
    UIView *headerView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, 40 + top)];
    if (stripBoxHeight > 0) {
        // The table puts this header on the action cards' frame, so the cards' edges are 0 and width here
        [headerView addSubview:[self runStripWithWidth:width left:0 right:0 height:stripBoxHeight]];
    }
    if (bannerHeight > 0) {
        // Lined up with the action cards (this header's own bounds), and kept so as the header is resized
        // Tapping it changes When Triggered Again, as the ••• menu does
        UIButton *banner = [UIButton buttonWithType:UIButtonTypeCustom];
        banner.frame = CGRectMake(0, 10 + stripHeight, width, bannerHeight);
        banner.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        banner.backgroundColor = [UIColor tertiarySystemFillColor];
        banner.layer.cornerRadius = 10;
        UITapGestureRecognizer *bannerTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(presentWhenTriggeredAgainPicker)];
        [banner addGestureRecognizer:bannerTap];
        banner.enabled = ![self runShown]; // the debugger view is read-only
        banner.accessibilityLabel = [self runModeBannerText];
        banner.accessibilityHint = @"Changes what happens when triggered again";
        // The default mode branches into another run; restart loops and ignore blocks the new one.
        NSString *mode = [self runMode];
        NSString *symbol = @"arrow.triangle.branch";
        if ([mode isEqualToString:@"restart"]) symbol = @"arrow.counterclockwise";
        else if ([mode isEqualToString:@"single"]) symbol = @"nosign";
        UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol]];
        icon.tintColor = [UIColor secondaryLabelColor];
        icon.contentMode = UIViewContentModeCenter;
        icon.frame = CGRectMake(12, 0, 22, bannerHeight);
        icon.userInteractionEnabled = NO;
        [banner addSubview:icon];
        UILabel *text = [[UILabel alloc] initWithFrame:CGRectMake(44, 0, banner.bounds.size.width - 78, bannerHeight)];
        text.text = [self runModeBannerText];
        text.font = [UIFont systemFontOfSize:13];
        text.textColor = [UIColor secondaryLabelColor];
        text.numberOfLines = 0;
        text.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        [banner addSubview:text];
        [headerView addSubview:banner];
    }
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(20, 15 + top, width - 40, 20)];
    // The prototype sequence's own eyebrow: caption type at semibold, with its slight tracking
    UIFont *eyebrowFont = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleCaption2] scaledFontForFont:[UIFont systemFontOfSize:11 weight:UIFontWeightSemibold]];
    label.attributedText = [[NSAttributedString alloc] initWithString:@"ACTION SEQUENCE" attributes:@{
        NSFontAttributeName: eyebrowFont,
        NSForegroundColorAttributeName: [UIColor secondaryLabelColor],
        NSKernAttributeName: @1.2,
    }];
    [headerView addSubview:label];
    return headerView;
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    if (_actions.count == 0) return 0;
    CGFloat width = tableView.bounds.size.width;
    CGFloat bannerHeight = [self runModeBannerHeightForWidth:width];
    CGFloat stripHeight = [self showsRunStrip] ? [self runStripHeightForWidth:width] + 12 : 0;
    return 40.0f + (bannerHeight > 0 ? bannerHeight + 12 : 0) + stripHeight;
}

// The open row grows by its panel: the divider, the gap above it, the air below it, and the card's
// own bottom inset. Every other row keeps the table's own height (70, or as tall as its wrapped
// name needs).
- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    // The panel stays with the action it was opened for, even when the actions change under it
    if (![self inlineEditorIsOpenAtRow:indexPath.row]) return self.tableView.rowHeight;
    // The card is narrower than the table on an inset grouped list, so measure at the cell's width
    // (not the content view's: the accessory narrows that one, and the panel keeps the card's insets)
    UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
    CGFloat cellWidth = cell ? cell.bounds.size.width : tableView.bounds.size.width - 40.0;
    // The open card keeps the row's nesting indent on its left, so the editor is measured inside it
    NSInteger level = [self indentationLevelForRow:indexPath.row];
    CGFloat indentWidth = cell.indentationWidth > 0 ? cell.indentationWidth : 14.0f;
    CGFloat cardLeft = level > 0 ? RCActionCellIconTileInset + (level - 1) * indentWidth : 0.0;
    CGFloat panelWidth = cellWidth - cardLeft - 2.0 * RCActionCellInlineSideInset;
    UIView *panel = self.inlineRowEditor;
    CGFloat panelHeight = [(id)panel preferredHeightForWidth:panelWidth];
    return ceil(self.inlineEditorRowHeight + 1.0 / [UIScreen mainScreen].scale + RCActionCellInlineTopGap + panelHeight + RCActionCellCardGap + RCActionCellInlineBottomGap);
}

// The ordinary editor while its trigger runs (the debugger view has the run above its title instead)
- (BOOL)showsRunStrip {
    return !self.debugRunID && self.stripRuns.count > 0;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (_actions.count == 0) {
        return @"Tap + to add actions. They will run in sequence when the trigger fires.";
    }
    return nil;
}

// The drag handle, and on a row that opens its value in place, a chevron that points down once open
// The drag handle on its own: the value chip's caret says the row opens in place
- (UIView *)grabberAccessory {
    UIImageView *handle = [[UIImageView alloc] initWithImage:RCGrabberImage()];
    handle.tintColor = [UIColor systemGray3Color];
    return handle;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    RCActionCell *cell = [tableView dequeueReusableCellWithIdentifier:@"ActionCell" forIndexPath:indexPath];
    
    // Action card styling applied via applySectionCardStyleToCell: below
    id actionItem = _actions[indexPath.row];
    NSDictionary *remoteParts = [self remotePartsForAction:actionItem];
    NSString *displayItem = remoteParts[@"command"] ?: actionItem;
    NSString *cleanName = [self displayNameForCommand:displayItem];
    NSString *subtitle = nil;
    NSInteger indentationLevel = [self indentationLevelForRow:indexPath.row];

    cell.indentationWidth = 14.0f;
    cell.indentationLevel = indentationLevel;

    BOOL wrapLongNames = [[NSUserDefaults standardUserDefaults] boolForKey:@"RCWrapLongNamesEnabled"];
    cell.textLabel.numberOfLines = wrapLongNames ? 0 : 1;
    cell.detailTextLabel.numberOfLines = wrapLongNames ? 0 : 1;

    cell.textLabel.adjustsFontSizeToFitWidth = YES;
    cell.textLabel.minimumScaleFactor = 0.80f;
    cell.detailTextLabel.adjustsFontSizeToFitWidth = YES;
    cell.detailTextLabel.minimumScaleFactor = 0.80f;

    if ([actionItem isKindOfClass:[NSDictionary class]] && !((NSDictionary *)actionItem)[@"command"]) {
        cell.textLabel.text = cleanName;
        cell.textLabel.font = RCActionCellTitleFont();
        // If / Else If rows can be long ("If Bluetooth Device Connected is …"): wrap to a second line
        cell.textLabel.numberOfLines = wrapLongNames ? 0 : 1;
        cell.textLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        BOOL isControl = [self isBlockEndItem:actionItem] || [self isElseActionItem:actionItem];
        cell.textLabel.textColor = isControl ? [UIColor secondaryLabelColor] : [UIColor labelColor];
        cell.detailTextLabel.text = nil;
        
        NSString *stepIcon = [self isMenuOptionActionItem:actionItem] ? [self iconForMenuOptionAtRow:indexPath.row] : [self iconForCommand:actionItem];
        if ([stepIcon isEqualToString:@"x.squareroot"]) {
            cell.imageView.image = RCVariableMenuIconActionSized(22);
        } else {
            cell.imageView.image = [UIImage systemImageNamed:stepIcon withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightSemibold]];
        }
        cell.imageView.tintColor = isControl ? [UIColor tertiaryLabelColor] : [UIColor secondaryLabelColor];
        
        UIImageView *handleView = [[UIImageView alloc] initWithImage:RCGrabberImage()];
        handleView.tintColor = [UIColor systemGray3Color];
        cell.accessoryView = handleView;
        [self applySectionCardStyleToCell:cell atIndexPath:indexPath];
        
        BOOL isDisabled = [[RCConfigManager sharedManager] isActionDisabled:actionItem];
        cell.contentView.alpha = isDisabled ? 0.38f : 1.0f;
        cell.accessoryView.alpha = isDisabled ? 0.38f : 1.0f;
        [cell rc_showValueChipText:nil];
        [cell rc_showInlinePanel:nil rowContentHeight:70.0];
        return cell;
    }

    NSString *action = [actionItem isKindOfClass:[NSDictionary class]] ? ((NSDictionary *)actionItem)[@"command"] : (NSString *)actionItem;
    if (remoteParts[@"command"]) action = remoteParts[@"command"];
    cell.textLabel.numberOfLines = wrapLongNames ? 0 : 1;
    NSDictionary *toggleInfo = [[RCConfigManager sharedManager] toggleInfoForCommand:action];

    // A delay or a level keeps its value on the right, in the row's chip, and its name alone in the
    // title. Any other row, and one holding a variable, keeps the value in the title as before.
    NSDictionary *inlineParts = remoteParts ? nil : [self inlineValuePartsForCommand:action];
    [cell rc_showValueChipText:inlineParts[@"chip"]];
    // A Wait Until keeps its condition in the title and its time limit on the pill, like a delay
    RCInlineRowItem *waitItem = nil;
    if (!inlineParts && !remoteParts && [actionItem isKindOfClass:[NSDictionary class]]) {
        waitItem = [self inlineWaitUntilItemForAction:actionItem index:indexPath.row];
        if (waitItem) [cell rc_showValueChipText:[self inlineWaitUntilChipText:waitItem]];
    }

    // Logic to separate "Type" from "Value"
    if (inlineParts) {
        cell.textLabel.attributedText = nil;
        cell.textLabel.font = RCActionCellTitleFont();
        cell.textLabel.text = inlineParts[@"title"];
        cell.textLabel.textColor = [UIColor labelColor];
        subtitle = nil;
    } else if (toggleInfo) {
        NSString *baseName = toggleInfo[@"name"];
        NSString *suffix = toggleInfo[@"currentDisplaySuffix"];
        NSString *fullText = [NSString stringWithFormat:@"%@ %@", baseName, suffix];
        NSMutableAttributedString *attrStr = [[NSMutableAttributedString alloc] initWithString:fullText];
        
        NSRange baseRange = NSMakeRange(0, baseName.length + 1); // includes the space
        NSRange suffixRange = [fullText rangeOfString:suffix options:NSBackwardsSearch];
        
        UIColor *accentColor = [UIColor systemBlueColor];
        
        [attrStr addAttribute:NSFontAttributeName value:RCActionCellTitleFont() range:NSMakeRange(0, fullText.length)];
        [attrStr addAttribute:NSForegroundColorAttributeName value:[UIColor labelColor] range:baseRange];
        if (suffixRange.location != NSNotFound) {
            [attrStr addAttribute:NSForegroundColorAttributeName value:accentColor range:suffixRange];
        }
        cell.textLabel.attributedText = attrStr;
        subtitle = nil;
    } else {
        cell.textLabel.attributedText = nil; // Clear any attributed text
        // The plain style first: a reused cell keeps the font of the row it last showed (a Terminal
        // Command's monospace, say), and once text is set attributedText is never nil to check
        cell.textLabel.font = RCActionCellTitleFont();
        cell.textLabel.textColor = [UIColor labelColor];
        
        NSAttributedString *paramAttrStr = [self attributedDisplayNameForCommand:action];
        if (paramAttrStr) {
            cell.textLabel.attributedText = paramAttrStr;
            subtitle = nil;
            if ([action hasPrefix:@"shortcut:"]) {
                BOOL silent = NO;
                [RCConfigManager shortcutNameForAction:action silent:&silent input:NULL];
                if (silent) subtitle = @"Silent";
            } else if ([RCHapticPattern isHapticCommand:action]) {
                subtitle = [RCHapticPattern detailText:[RCHapticPattern patternForCommand:action]];
            } else if ([RCClearNotificationsCommand isClearCommand:action]) {
                subtitle = [[RCClearNotificationsCommand commandWithString:action] actionDetailText];
            } else if ([RCToneCommand isToneCommand:action]) {
                subtitle = [[RCToneCommand commandWithString:action] actionDetailText];
            } else if ([RCAppNotificationsCommand isAppNotificationsCommand:action]) {
                subtitle = [[RCAppNotificationsCommand commandWithString:action] actionDetailText];
            } else if ([RCTimerCommand isTimerCommand:action]) {
                subtitle = [[RCTimerCommand commandWithString:action] actionDetailText];
            } else if ([RCNotifyCommand isNotifyCommand:action]) {
                RCNotifyCommand *notifyCmd = [RCNotifyCommand commandWithString:action];
                if (notifyCmd.watchMode == RCNotifyWatchOnly) subtitle = @"Watch Only";
                else if (notifyCmd.watchMode == RCNotifyWatchAlso) subtitle = @"Also Alert Watch";
            }
        } else {
            if ([action hasPrefix:@"exec "]) {
                cell.textLabel.text = [action substringFromIndex:5];
                subtitle = @"Terminal Command";
            } else if ([action hasPrefix:@"http-request"]) {
                NSDictionary *components = [RCHTTPAction componentsFromActionString:action];
                NSString *method = components[@"method"] ?: @"GET";
                NSString *url = components[@"url"] ?: @"";
                cell.textLabel.text = url.length ? url : action;
                subtitle = [NSString stringWithFormat:@"REST API Call · %@", method];
            } else if ([RCDevAnnotateAction isDevAnnotateCommand:action]) {
                NSDictionary *comp = [RCDevAnnotateAction componentsFromActionString:action];
                NSDictionary *host = comp[@"hostId"] ? [[RCConfigManager sharedManager] sshHostForId:comp[@"hostId"]] : nil;
                NSString *hostName = host[@"name"] ?: host[@"host"];
                cell.textLabel.text = [RCDevAnnotateAction displayTitleForActionString:action];
                subtitle = [RCDevAnnotateAction displaySubtitleForActionString:action hostName:hostName];
            } else if ([action hasPrefix:@"ssh-run "]) {
                NSString *payload = [action substringFromIndex:8];
                NSRange firstSpace = [payload rangeOfString:@" "];
                if (firstSpace.location != NSNotFound) {
                    NSString *hostId = [payload substringToIndex:firstSpace.location];
                    NSString *remoteCmd = [payload substringFromIndex:firstSpace.location + 1];
                    NSDictionary *host = [[RCConfigManager sharedManager] sshHostForId:hostId];
                    cell.textLabel.text = remoteCmd;
                    subtitle = [NSString stringWithFormat:@"SSH: %@", host[@"name"] ?: host[@"host"] ?: @"Remote Host"];
                } else {
                    cell.textLabel.text = payload;
                    subtitle = @"SSH Command";
                }
            } else if ([action hasPrefix:@"rc-run "]) {
                NSString *payload = [action substringFromIndex:7];
                NSRange firstSpace = [payload rangeOfString:@" "];
                if (firstSpace.location != NSNotFound) {
                    NSString *clientId = [payload substringToIndex:firstSpace.location];
                    NSString *remoteCmd = [payload substringFromIndex:firstSpace.location + 1];
                    NSDictionary *client = [[RCConfigManager sharedManager] rcClientForId:clientId];
                    NSString *remoteName = [[RCConfigManager sharedManager] nameForCommand:remoteCmd truncate:NO];
                    cell.textLabel.text = remoteName.length > 0 ? remoteName : remoteCmd;
                    subtitle = [NSString stringWithFormat:@"Remote: %@", client[@"name"] ?: client[@"host"] ?: @"Missing Client"];
                } else {
                    cell.textLabel.text = payload;
                    subtitle = @"Remote Command";
                }
            } else if ([action hasPrefix:@"root "]) {
                cell.textLabel.text = [action substringFromIndex:5];
                subtitle = @"Root Command";
            } else if ([action hasPrefix:@"Lua "] || [action hasPrefix:@"lua "] || [action hasPrefix:@"lua:"] || [action hasPrefix:@"lua_eval "]) {
                cell.textLabel.text = [action substringFromIndex:[action hasPrefix:@"lua_eval "] ? 9 : 4];
                subtitle = @"Lua Script";
            } else if ([action hasPrefix:@"delay "]) {
                cell.textLabel.text = [NSString stringWithFormat:@"Wait %@", [RCConfigManager durationTextForCommandValue:[action substringFromIndex:6]]];
                subtitle = @"Waits before the next action";
            } else if ([action hasPrefix:@"shortcut:"]) {
                cell.textLabel.text = cleanName;
                subtitle = @"Siri Shortcut";
            } else if ([action hasPrefix:@"quickactions run "]) {
                cell.textLabel.text = cleanName;
                subtitle = @"App Quick Action";
            } else if ([action hasPrefix:@"uiopen "]) {
                cell.textLabel.text = cleanName;
                subtitle = @"Application";
            } else if ([action hasPrefix:@"kill "]) {
                cell.textLabel.text = cleanName;
                subtitle = @"Kill Application";
            } else if ([action hasPrefix:@"airplay connect "]) {
                cell.textLabel.text = cleanName;
                subtitle = @"AirPlay Device";
            } else if ([action hasPrefix:@"bt connect "] || [action hasPrefix:@"bluetooth connect "]) {
                cell.textLabel.text = cleanName;
                subtitle = @"Bluetooth Device";
            } else if ([action hasPrefix:@"bt disconnect "] || [action hasPrefix:@"bluetooth disconnect "]) {
                cell.textLabel.text = cleanName;
                subtitle = nil;
            } else if ([action hasPrefix:@"airplay disconnect"]) {
                cell.textLabel.text = cleanName;
                subtitle = nil;
            } else if ([action isEqualToString:@"respring"] || [action isEqualToString:@"safemode"] || [action isEqualToString:@"safe-mode"] || [action isEqualToString:@"ldrestart"] || [action isEqualToString:@"userspace-reboot"] || [action isEqualToString:@"uicache"] || [action isEqualToString:@"player status"]) {
                cell.textLabel.text = cleanName;
                subtitle = nil;
            } else {
                cell.textLabel.text = cleanName;
                subtitle = nil;
            }
        }
    }

    BOOL suppressedToast = !remoteParts && ![self isToastsEnabledForTrigger] && ([action isEqualToString:@"toast"] || [action hasPrefix:@"toast "]);
    if (remoteParts) {
        subtitle = [NSString stringWithFormat:@"Remote: %@", [self remoteClientNameForId:remoteParts[@"clientId"]]];
    } else if (suppressedToast) {
        subtitle = @"Notification Banners off";
    }

    if (subtitle) {
        cell.detailTextLabel.text = subtitle;
        cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];

        // Use monospace for code-like things
        if ([action hasPrefix:@"exec "] || [action hasPrefix:@"root "] || [action hasPrefix:@"Lua "] || [action hasPrefix:@"lua "] || [action hasPrefix:@"lua:"] || [action hasPrefix:@"lua_eval "] || [action hasPrefix:@"ssh-run "] || [action hasPrefix:@"rc-run "] || [action hasPrefix:@"http-request"]) {
            cell.textLabel.font = [UIFont monospacedSystemFontOfSize:15 weight:UIFontWeightRegular];
            cell.textLabel.numberOfLines = wrapLongNames ? 0 : 1;
            cell.textLabel.lineBreakMode = NSLineBreakByTruncatingTail;
            
            cell.detailTextLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightRegular];
            cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
        } else if (suppressedToast) {
            cell.detailTextLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightRegular];
            cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
            cell.textLabel.numberOfLines = wrapLongNames ? 0 : 1;
        } else {
             cell.detailTextLabel.font = [UIFont systemFontOfSize:15];
             cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
             cell.textLabel.numberOfLines = wrapLongNames ? 0 : 1;
        }
    } else {
        cell.detailTextLabel.text = nil;
        // No subtitle: long names (shortcuts, apps, entities, toast text) wrap to a
        // second line rather than being cut off
        cell.textLabel.numberOfLines = wrapLongNames ? 0 : 1;
        cell.textLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    }

    NSString *iconName = [self iconForCommand:action];
    if ([iconName hasPrefix:@"USER_APP:"]) {
        NSString *bundleId = [iconName substringFromIndex:9];
        cell.imageView.image = [UIImage _applicationIconImageForBundleIdentifier:bundleId format:0 scale:[UIScreen mainScreen].scale];
        cell.imageView.tintColor = nil;
    } else if ([iconName isEqualToString:@"x.squareroot"]) {
        cell.imageView.image = RCVariableMenuIconActionSized(22);
        cell.imageView.tintColor = [UIColor secondaryLabelColor];
    } else {
        UIImage *custom = [action isKindOfClass:[NSString class]] ? [RCAddOnCatalog imageForCommand:action] : nil;   // an add-on's image icon
        UIImageSymbolConfiguration *symbolConfig = [UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightSemibold];
        cell.imageView.image = custom ?: [UIImage systemImageNamed:iconName withConfiguration:symbolConfig];
        cell.imageView.tintColor = custom ? nil : [UIColor secondaryLabelColor];
    }

    // Custom reorder handle (since editing = NO), with a chevron on a row that opens its value in place
    BOOL expandsInline = !remoteParts && ([self inlineRowItemForCommand:action] != nil || waitItem != nil);
    BOOL inlineExpanded = expandsInline && [self inlineEditorIsOpenAtRow:indexPath.row];
    cell.accessoryView = [self grabberAccessory];
    if (inlineParts) [cell rc_setValueChipAccented:NO];
    [self applySectionCardStyleToCell:cell atIndexPath:indexPath];
    
    BOOL isDisabled = [[RCConfigManager sharedManager] isActionDisabled:actionItem];
    cell.contentView.alpha = isDisabled ? 0.38f : 1.0f;
    cell.accessoryView.alpha = isDisabled ? 0.38f : 1.0f;
    UIView *openPanel = self.inlineRowEditor;
    if (inlineExpanded && openPanel && [self inlineEditorIsOpenAtRow:indexPath.row]) {
        [cell rc_showInlinePanel:openPanel rowContentHeight:self.inlineEditorRowHeight];
    } else {
        [cell rc_showInlinePanel:nil rowContentHeight:70.0];
    }
    return cell;
}

// A row's height as it was last shown, or the usual estimate for one not shown yet
- (CGFloat)tableView:(UITableView *)tableView estimatedHeightForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSNumber *height = indexPath.section == 0 ? self.rowHeightCache[@(indexPath.row)] : nil;
    return height ? height.doubleValue : tableView.estimatedRowHeight;
}

- (void)tableView:(UITableView *)tableView willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0 && cell.bounds.size.height > 0) {
        if (!self.rowHeightCache) self.rowHeightCache = [NSMutableDictionary dictionary];
        self.rowHeightCache[@(indexPath.row)] = @(cell.bounds.size.height);
    }
    [self applySectionCardStyleToCell:cell atIndexPath:indexPath];
    if ([self runShown]) cell.accessoryView.hidden = YES; // no drag handles while it runs
    else cell.accessoryView.hidden = NO;
    // Rows being dragged stay dimmed as they scroll back into view (and a reused cell doesn't),
    // and the rows around an open value editor step back a little
    BOOL dragged = self.reorderSnapshot && NSLocationInRange(indexPath.row, self.reorderRange);
    NSInteger openRow = [self inlineEditorOpenRow];
    BOOL dimmed = (openRow != NSNotFound && openRow != indexPath.row);
    BOOL swiping = [cell isKindOfClass:[RCActionCell class]] && (((RCActionCell *)cell).rcSwipingTrailing || ((RCActionCell *)cell).rcSwipingLeading);
    if (swiping) {
        ((RCActionCell *)cell).rcSavedDimmedAlpha = dimmed ? RCActionCellDimmedAlpha : 0.0;
    }
    cell.alpha = dragged ? 0.3 : (dimmed && !swiping ? RCActionCellDimmedAlpha : 1.0);
    rc_setCellSeparatorHidden(cell, [self inlineEditorHairlineIsHiddenAtRow:indexPath.row]);
    [self fixColorsForDragOnCell:cell];
}

#pragma mark - Reordering

// Two ways to pick up a row: the grabber at once (a short press), or a long press anywhere that
// then moves. A long press that doesn't move opens the row's options instead, on release.
- (void)installReorderGestures {
    UILongPressGestureRecognizer *grab = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handleGrab:)];
    grab.minimumPressDuration = 0.12;
    grab.allowableMovement = 10; // a quick swipe or scroll from the grabber stays a swipe or scroll
    grab.delegate = self;
    grab.name = @"rc.grab";
    [self.tableView addGestureRecognizer:grab];

    UILongPressGestureRecognizer *press = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handleRowPress:)];
    press.minimumPressDuration = 0.5;
    press.allowableMovement = 10;
    press.delegate = self;
    press.name = @"rc.press";
    [self.tableView addGestureRecognizer:press];
}

// The grabber: the trailing end of a row
- (BOOL)isOnGrabber:(CGPoint)point {
    NSIndexPath *indexPath = [self.tableView indexPathForRowAtPoint:point];
    if (!indexPath) return NO;
    CGRect row = [self.tableView rectForRowAtIndexPath:indexPath];
    return point.x >= CGRectGetMaxX(row) - 56;
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gesture {
    CGPoint point = [gesture locationInView:self.tableView];
    BOOL inOpenEditor = [self pointIsInOpenValueEditor:point];
    if ([gesture.name isEqualToString:@"rc.grab"]) {
        // The open editor's own buttons reach into the row's trailing edge: pressing one is not a grab
        return !inOpenEditor && ![self runShown] && !self.tableView.isEditing && [self isOnGrabber:point];
    }
    if ([gesture.name isEqualToString:@"rc.press"]) {
        // And holding one is not a press on the row (which would ask for its options)
        return !inOpenEditor && !self.reorderSnapshot && ![self isOnGrabber:point];
    }
    return YES;
}

// Whether a point lands in the row's open value editor, measured directly instead of trusting
// the cell's cached touch flag (which a later hitTest can clear before the tap is read)
- (BOOL)pointIsInOpenValueEditor:(CGPoint)point {
    NSIndexPath *indexPath = [self.tableView indexPathForRowAtPoint:point];
    UITableViewCell *cell = indexPath ? [self.tableView cellForRowAtIndexPath:indexPath] : nil;
    if (![cell isKindOfClass:[RCActionCell class]]) return NO;
    CGPoint inCell = [self.tableView convertPoint:point toView:cell];
    return [(RCActionCell *)cell rc_pointIsInInlinePanel:inCell];
}

- (void)handleGrab:(UILongPressGestureRecognizer *)gesture {
    CGPoint point = [gesture locationInView:self.tableView];
    switch (gesture.state) {
        case UIGestureRecognizerStateBegan: [self beginReorderAtPoint:point]; break;
        case UIGestureRecognizerStateChanged: [self moveReorderToPoint:point]; break;
        case UIGestureRecognizerStateEnded: [self endReorder:YES]; break;
        default: [self endReorder:NO]; break;
    }
}

- (void)handleRowPress:(UILongPressGestureRecognizer *)gesture {
    CGPoint point = [gesture locationInView:self.tableView];
    switch (gesture.state) {
        case UIGestureRecognizerStateBegan: {
            self.pressStart = point;
            self.pressMoved = NO;
            UIImpactFeedbackGenerator *haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
            [haptic impactOccurred];
            break;
        }
        case UIGestureRecognizerStateChanged:
            if (!self.pressMoved && hypot(point.x - self.pressStart.x, point.y - self.pressStart.y) > 10) {
                self.pressMoved = YES;
                if (![self runShown] && [self.tableView indexPathForRowAtPoint:self.pressStart]) [self beginReorderAtPoint:self.pressStart];
            }
            if (self.reorderSnapshot) [self moveReorderToPoint:point];
            break;
        case UIGestureRecognizerStateEnded:
            if (self.reorderSnapshot) [self endReorder:YES];
            else if (!self.pressMoved) [self showOptionsAtPoint:point];
            break;
        default:
            [self endReorder:NO];
            break;
    }
}

- (UIView *)reorderSnapshotViewForRange:(NSRange)range areaOut:(CGRect *)areaOut {
    CGRect visible = CGRectMake(0, self.tableView.contentOffset.y, self.tableView.bounds.size.width, self.tableView.bounds.size.height);
    CGRect area = CGRectNull;
    NSMutableArray<UITableViewCell *> *cells = [NSMutableArray array];
    NSMutableArray<NSValue *> *frames = [NSMutableArray array];

    for (NSUInteger row = range.location; row < NSMaxRange(range); row++) {
        UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:row inSection:0]];
        if (!cell) continue;
        CGRect cardRect = CGRectInset(cell.bounds, 0.0, RCActionCellCardGap);
        if (CGRectGetWidth(cardRect) <= 0 || CGRectGetHeight(cardRect) <= 0) continue;
        CGRect cardInTable = [cell convertRect:cardRect toView:self.tableView];
        if (!CGRectIntersectsRect(cardInTable, visible)) continue;
        area = CGRectIsNull(area) ? cardInTable : CGRectUnion(area, cardInTable);
        [cells addObject:cell];
        [frames addObject:[NSValue valueWithCGRect:cardInTable]];
    }
    if (CGRectIsNull(area) || !cells.count) return nil;

    // Snapshot each standalone card rather than the table background so margins and corners stay clear
    UIView *container = [[UIView alloc] initWithFrame:area];
    container.backgroundColor = [UIColor clearColor];
    for (NSUInteger i = 0; i < cells.count; i++) {
        UITableViewCell *cell = cells[i];
        CGRect cardInTable = frames[i].CGRectValue;
        CGRect cardRect = CGRectInset(cell.bounds, 0.0, RCActionCellCardGap);
        UIView *cardSnap = [cell resizableSnapshotViewFromRect:cardRect afterScreenUpdates:NO withCapInsets:UIEdgeInsetsZero];
        if (!cardSnap) continue;

        UIView *holder = [[UIView alloc] initWithFrame:CGRectOffset(cardInTable, -area.origin.x, -area.origin.y)];
        holder.backgroundColor = [UIColor clearColor];
        holder.layer.shadowColor = [UIColor blackColor].CGColor;
        holder.layer.shadowOpacity = 0.35;
        holder.layer.shadowRadius = 10;
        holder.layer.shadowOffset = CGSizeMake(0, 4);
        holder.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:holder.bounds cornerRadius:RCActionCellCardCornerRadius].CGPath;

        cardSnap.frame = holder.bounds;
        cardSnap.layer.cornerRadius = RCActionCellCardCornerRadius;
        cardSnap.layer.cornerCurve = kCACornerCurveContinuous;
        cardSnap.clipsToBounds = YES;
        [holder addSubview:cardSnap];
        [container addSubview:holder];
    }
    if (!container.subviews.count) return nil;
    if (areaOut) *areaOut = area;
    return container;
}

- (void)beginReorderAtPoint:(CGPoint)point {
    if (self.reorderSnapshot) return;
    // Picking a row up folds an open value editor first, keeping what it shows
    if (self.inlineEditorIndex != NSNotFound) [self commitInlineRowEditor];
    NSIndexPath *indexPath = [self.tableView indexPathForRowAtPoint:point];
    if (!indexPath || indexPath.row >= (NSInteger)self.actions.count) return;
    // Any row, a block's If or End If included, is picked up on its own: dragging a block's
    // top or bottom row past other rows nests or unnests them (the gap check keeps blocks whole)
    NSRange range = NSMakeRange(indexPath.row, 1);
    self.reorderRange = range;
    self.reorderGap = range.location;

    CGRect area = CGRectZero;
    UIView *snapshot = [self reorderSnapshotViewForRange:range areaOut:&area];
    if (!snapshot) return;
    [self.tableView addSubview:snapshot];
    self.reorderSnapshot = snapshot;
    // Held above the finger and a little to the right, so the line where it lands (at the finger)
    // stays in sight
    self.reorderGrabOffset = -(area.size.height / 2 + 18);

    UIView *line = [[UIView alloc] init];
    line.backgroundColor = [UIColor systemBlueColor];
    line.layer.cornerRadius = 2;
    line.hidden = YES;
    [self.tableView addSubview:line];
    self.reorderLine = line;

    [self setReorderRowsDimmed:YES];
    CGPoint lifted = CGPointMake(CGRectGetMidX(area) + 16, point.y + self.reorderGrabOffset);
    [UIView animateWithDuration:0.18 animations:^{
        snapshot.transform = CGAffineTransformMakeScale(0.96, 0.96);
        snapshot.center = lifted;
        snapshot.alpha = 0.92;
    }];
    UIImpactFeedbackGenerator *haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
    [haptic impactOccurred];
    self.reorderTick = [[UISelectionFeedbackGenerator alloc] init];
    [self.reorderTick prepare];

    self.reorderScrollLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(reorderAutoScroll)];
    [self.reorderScrollLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    self.tableView.scrollEnabled = NO; // the finger moves the rows, not the list (it scrolls at the edges)
    [self moveReorderToPoint:point];
}

- (void)setReorderRowsDimmed:(BOOL)dimmed {
    for (NSUInteger row = self.reorderRange.location; row < NSMaxRange(self.reorderRange); row++) {
        UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:row inSection:0]];
        cell.alpha = dimmed ? 0.3 : 1.0;
    }
}

- (void)moveReorderToPoint:(CGPoint)point {
    if (!self.reorderSnapshot) return;
    CGPoint center = self.reorderSnapshot.center;
    center.y = point.y + self.reorderGrabOffset;
    self.reorderSnapshot.center = center;
    self.reorderFingerY = point.y - self.tableView.contentOffset.y;

    // The gap the finger is nearest: above a row's middle is before it, below is after it
    NSInteger gap = self.reorderGap;
    NSIndexPath *indexPath = [self.tableView indexPathForRowAtPoint:CGPointMake(CGRectGetMidX(self.tableView.bounds), point.y)];
    if (indexPath) {
        CGRect rect = [self.tableView rectForRowAtIndexPath:indexPath];
        gap = point.y < CGRectGetMidY(rect) ? indexPath.row : indexPath.row + 1;
    } else if (self.actions.count) {
        CGRect lastRect = [self.tableView rectForRowAtIndexPath:[NSIndexPath indexPathForRow:self.actions.count - 1 inSection:0]];
        gap = point.y > CGRectGetMaxY(lastRect) ? (NSInteger)self.actions.count : 0;
    }
    // Inside the rows being moved: where they are now
    if (gap > (NSInteger)self.reorderRange.location && gap < (NSInteger)NSMaxRange(self.reorderRange)) gap = self.reorderRange.location;
    // Only where the blocks stay whole (an Else stays in its If, an End with its start)
    if (gap != self.reorderGap && ![self reorderGapIsValid:gap]) gap = self.reorderGap;
    if (gap != self.reorderGap) {
        self.reorderGap = gap;
        [self.reorderTick selectionChanged];
        [self.reorderTick prepare];
    }
    [self placeReorderLine];
}

// The actions as they'd be with the dragged rows moved to the gap
- (NSArray *)actionsAfterMovingToGap:(NSInteger)gap {
    NSMutableArray *moved = [self.actions mutableCopy];
    NSArray *items = [moved subarrayWithRange:self.reorderRange];
    [moved removeObjectsInRange:self.reorderRange];
    NSInteger insertAt = gap > (NSInteger)self.reorderRange.location ? gap - (NSInteger)self.reorderRange.length : gap;
    insertAt = MAX(0, MIN(insertAt, (NSInteger)moved.count));
    [moved insertObjects:items atIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(insertAt, items.count)]];
    return moved;
}

// Whether the If and Repeat blocks are all whole: each End closes its own kind, Else and Else If
// only directly inside an If, nothing left open
- (BOOL)actionsAreWellFormed:(NSArray *)actions {
    NSMutableArray *open = [NSMutableArray array];
    for (id item in actions) {
        if ([self isIfActionItem:item]) [open addObject:@"if"];
        else if ([self isRepeatActionItem:item]) [open addObject:@"repeat"];
        else if ([self isMenuActionItem:item]) [open addObject:@"menu"];
        else if ([self isMenuOptionActionItem:item]) {
            if (![open.lastObject isEqualToString:@"menu"]) return NO;
        } else if ([self isEndMenuActionItem:item]) {
            if (![open.lastObject isEqualToString:@"menu"]) return NO;
            [open removeLastObject];
        } else if ([self isElseActionItem:item] || [self isElseIfActionItem:item]) {
            if (![open.lastObject isEqualToString:@"if"]) return NO;
        } else if ([self isEndIfActionItem:item]) {
            if (![open.lastObject isEqualToString:@"if"]) return NO;
            [open removeLastObject];
        } else if ([self isEndRepeatActionItem:item]) {
            if (![open.lastObject isEqualToString:@"repeat"]) return NO;
            [open removeLastObject];
        }
    }
    return open.count == 0;
}

- (BOOL)reorderGapIsValid:(NSInteger)gap {
    if (gap == (NSInteger)self.reorderRange.location || gap == (NSInteger)NSMaxRange(self.reorderRange)) return YES; // where it is
    // A list already out of shape doesn't hold every move back
    if (![self actionsAreWellFormed:self.actions]) return YES;
    return [self actionsAreWellFormed:[self actionsAfterMovingToGap:gap]];
}

// The line between the rows at the gap, indented as deep as the moved rows would sit
- (void)placeReorderLine {
    NSInteger gap = self.reorderGap;
    BOOL inPlace = gap == (NSInteger)self.reorderRange.location || gap == (NSInteger)NSMaxRange(self.reorderRange);
    self.reorderLine.hidden = inPlace;
    if (inPlace || !self.actions.count) return;
    CGFloat y;
    if (gap < (NSInteger)self.actions.count) y = CGRectGetMinY([self.tableView rectForRowAtIndexPath:[NSIndexPath indexPathForRow:gap inSection:0]]);
    else y = CGRectGetMaxY([self.tableView rectForRowAtIndexPath:[NSIndexPath indexPathForRow:self.actions.count - 1 inSection:0]]);
    NSInteger depth = 0;
    for (NSInteger i = 0; i < gap; i++) {
        if (i >= (NSInteger)self.reorderRange.location && i < (NSInteger)NSMaxRange(self.reorderRange)) continue;
        id item = self.actions[i];
        if ([self isBlockStartItem:item]) depth++;
        else if ([self isBlockEndItem:item]) depth = MAX(0, depth - 1);
    }
    CGRect row = [self.tableView rectForRowAtIndexPath:[NSIndexPath indexPathForRow:MIN(gap, (NSInteger)self.actions.count - 1) inSection:0]];
    CGFloat x = CGRectGetMinX(row) + 14 + depth * 14;
    self.reorderLine.frame = CGRectMake(x, y - 2, CGRectGetMaxX(row) - 12 - x, 4);
    [self.tableView bringSubviewToFront:self.reorderLine];
    [self.tableView bringSubviewToFront:self.reorderSnapshot];
}

// Near the top or bottom of the list, it scrolls (faster the closer the finger)
- (void)reorderAutoScroll {
    if (!self.reorderSnapshot) return;
    UITableView *table = self.tableView;
    CGFloat top = table.adjustedContentInset.top, height = table.bounds.size.height;
    CGFloat edge = 70, step = 0;
    if (self.reorderFingerY < top + edge) step = -(top + edge - self.reorderFingerY) / 6;
    else if (self.reorderFingerY > height - edge) step = (self.reorderFingerY - (height - edge)) / 6;
    if (step == 0) return;
    CGFloat minY = -top;
    CGFloat maxY = MAX(minY, table.contentSize.height + table.adjustedContentInset.bottom - height);
    CGFloat newY = MAX(minY, MIN(maxY, table.contentOffset.y + step));
    if (newY == table.contentOffset.y) return;
    table.contentOffset = CGPointMake(table.contentOffset.x, newY);
    [self moveReorderToPoint:CGPointMake(0, newY + self.reorderFingerY)];
}

- (void)endReorder:(BOOL)commit {
    if (!self.reorderSnapshot) return;
    [self.reorderScrollLink invalidate];
    self.reorderScrollLink = nil;
    self.tableView.scrollEnabled = YES;
    UIView *snapshot = self.reorderSnapshot;
    UIView *line = self.reorderLine;
    self.reorderSnapshot = nil;
    self.reorderLine = nil;
    NSInteger gap = self.reorderGap;
    NSRange range = self.reorderRange;
    BOOL moves = commit && gap != (NSInteger)range.location && gap != (NSInteger)NSMaxRange(range) && [self reorderGapIsValid:gap];
    [self setReorderRowsDimmed:NO];
    [line removeFromSuperview];
    if (moves) {
        NSInteger finalIndex = gap > (NSInteger)range.location ? gap - (NSInteger)range.length : gap;
        [self moveActionFromIndex:range.location toFinalIndex:finalIndex];
        [snapshot removeFromSuperview];
        return;
    }
    // Back where it came from
    NSIndexPath *homePath = [NSIndexPath indexPathForRow:range.location inSection:0];
    CGRect home = [self.tableView rectForRowAtIndexPath:homePath];
    UITableViewCell *homeCell = [self.tableView cellForRowAtIndexPath:homePath];
    CGFloat homeX = homeCell ? homeCell.frame.origin.x : (self.tableView.bounds.size.width - snapshot.frame.size.width) * 0.5;
    [UIView animateWithDuration:0.2 animations:^{
        snapshot.transform = CGAffineTransformIdentity;
        snapshot.frame = CGRectMake(homeX, home.origin.y + RCActionCellCardGap, snapshot.frame.size.width, snapshot.frame.size.height);
        snapshot.alpha = 0;
    } completion:^(__unused BOOL finished) { [snapshot removeFromSuperview]; }];
}

- (void)adjustInlineEditorForRemovedIndexes:(NSIndexSet *)removedIndexes {
    if (self.inlineEditorIndex == NSNotFound || !removedIndexes.count) return;
    if ([removedIndexes containsIndex:self.inlineEditorIndex]) {
        self.inlineEditorIndex = NSNotFound;
        self.inlineEditorCommand = nil;
        self.inlineRowItem = nil;
        self.inlineRowEditor = nil;
        self.inlineRowCommitting = NO;
    } else {
        self.inlineEditorIndex -= [removedIndexes countOfIndexesInRange:NSMakeRange(0, self.inlineEditorIndex)];
    }
}

// Swipe Actions
- (void)tableView:(UITableView *)tableView willBeginEditingRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
    if ([cell isKindOfClass:[RCActionCell class]]) {
        [(RCActionCell *)cell rc_syncSwipeAppearance];
    }
}

- (void)tableView:(UITableView *)tableView didEndEditingRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
    if ([cell isKindOfClass:[RCActionCell class]]) {
        [(RCActionCell *)cell rc_syncSwipeAppearance];
    }
    [self updateInlineEditorDimming];
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView leadingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath {
    if ([self runShown]) return [UISwipeActionsConfiguration configurationWithActions:@[]];

    NSRange block = [self wholeBlockRangeForRow:indexPath.row];
    BOOL isBlock = block.length > 1;
    __weak typeof(self) weakSelf = self;

    UIContextualAction *copy = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal
                                                                       title:isBlock ? @"Copy Block" : @"Copy"
                                                                     handler:^(UIContextualAction * _Nonnull action, __kindof UIView * _Nonnull sourceView, void (^ _Nonnull completionHandler)(BOOL)) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) { completionHandler(NO); return; }
        [strongSelf copyActionRangeForRow:indexPath.row]; // the phone's clipboard notice confirms it
        completionHandler(YES);
    }];
    copy.image = [UIImage systemImageNamed:@"doc.on.doc"];
    copy.backgroundColor = [UIColor systemBlueColor];

    NSMutableArray<UIContextualAction *> *actions = [NSMutableArray arrayWithObject:copy];

    // Whether Paste is offered comes from the app's own store and a pasteboard type check, never
    // from clipboard content the swipe config would otherwise read while building
    BOOL canPaste = [RCActionsViewController rc_hasPasteableActions];
    if (canPaste) {
        UIContextualAction *paste = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal
                                                                           title:@"Paste"
                                                                         handler:^(UIContextualAction * _Nonnull action, __kindof UIView * _Nonnull sourceView, void (^ _Nonnull completionHandler)(BOOL)) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) { completionHandler(NO); return; }
            // The count comes from what was actually pasted, so a copy that only lived on the
            // pasteboard reports its real number
            NSInteger count = [strongSelf insertClipboardActionsAtIndex:NSMaxRange(block)];
            if (count > 0) {
                [strongSelf showHUDToast:[NSString stringWithFormat:@"Pasted %@", RCActionClipboardCountText(count)]
                              subtitle:nil
                                  icon:@"doc.on.clipboard"];
            }
            completionHandler(YES);
        }];
        paste.image = [UIImage systemImageNamed:@"doc.on.clipboard"];
        paste.backgroundColor = [UIColor systemGreenColor];
        [actions addObject:paste];
    }

    UIContextualAction *cut = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive
                                                                     title:isBlock ? @"Cut Block" : @"Cut"
                                                                   handler:^(UIContextualAction * _Nonnull action, __kindof UIView * _Nonnull sourceView, void (^ _Nonnull completionHandler)(BOOL)) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) { completionHandler(NO); return; }
        NSRange range = [strongSelf wholeBlockRangeForRow:indexPath.row];
        if (range.location == NSNotFound || range.length == 0 || NSMaxRange(range) > strongSelf.actions.count) {
            completionHandler(NO);
            return;
        }
        [strongSelf copyActionRangeForRow:indexPath.row];
        NSIndexSet *removed = [NSIndexSet indexSetWithIndexesInRange:range];
        [strongSelf.actions removeObjectsInRange:range];
        [strongSelf adjustInlineEditorForRemovedIndexes:removed];
        [strongSelf saveActions];
        [tableView reloadData];
        [strongSelf showHUDToast:(isBlock ? @"Cut Block" : [NSString stringWithFormat:@"Cut %@", RCActionClipboardCountText(range.length)])
                      subtitle:nil
                          icon:@"scissors"];
        completionHandler(YES);
    }];
    cut.image = [UIImage systemImageNamed:@"scissors"];
    [actions addObject:cut];

    UISwipeActionsConfiguration *configuration = [UISwipeActionsConfiguration configurationWithActions:actions];
    configuration.performsFirstActionWithFullSwipe = NO; // a full swipe must not copy or cut by accident
    return configuration;
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath {
    if ([self runShown]) return [UISwipeActionsConfiguration configurationWithActions:@[]];
    NSRange rangeToDelete = [self ifBlockRangeForIndex:indexPath.row];
    BOOL isBlockDelete = rangeToDelete.length > 1;
    
    UIContextualAction *deleteAction = [UIContextualAction
        contextualActionWithStyle:UIContextualActionStyleDestructive
        title:isBlockDelete ? @"Delete Block" : @"Delete"
        handler:^(UIContextualAction * _Nonnull action, __kindof UIView * _Nonnull sourceView, void (^ _Nonnull completionHandler)(BOOL)) {
            // A block with actions in it: delete them too, or keep them where they are
            NSInteger inside = isBlockDelete ? [self actionCountInsideBlockRange:rangeToDelete] : 0;
            if (inside > 0 && NSMaxRange(rangeToDelete) <= self.actions.count) {
                [self confirmDeleteBlockRange:rangeToDelete actionCount:inside from:sourceView completion:completionHandler];
                return;
            }
            NSIndexSet *removed = nil;
            if (rangeToDelete.location != NSNotFound && rangeToDelete.length > 0 && NSMaxRange(rangeToDelete) <= self.actions.count) {
                removed = [NSIndexSet indexSetWithIndexesInRange:rangeToDelete];
                [self.actions removeObjectsInRange:rangeToDelete];
            } else if (indexPath.row < self.actions.count) {
                removed = [NSIndexSet indexSetWithIndex:indexPath.row];
                [self.actions removeObjectAtIndex:indexPath.row];
            }
            [self adjustInlineEditorForRemovedIndexes:removed];
            [self saveActions];
            [tableView reloadData];
            [self updateInlineEditorDimming];
            completionHandler(YES);
        }];

    deleteAction.image = [UIImage systemImageNamed:@"trash.fill"];
    return [UISwipeActionsConfiguration configurationWithActions:@[deleteAction]];
}

// The actions inside a block (nested blocks' rows counted as theirs), not its Else and Else If rows
- (NSInteger)actionCountInsideBlockRange:(NSRange)range {
    NSInteger count = 0;
    for (NSUInteger i = range.location + 1; i + 1 < NSMaxRange(range); i++) {
        id item = self.actions[i];
        if ([self isBranchActionItem:item] || [self isBlockEndItem:item]) continue;
        count++;
    }
    return count;
}

- (void)confirmDeleteBlockRange:(NSRange)range actionCount:(NSInteger)count from:(UIView *)sourceView completion:(void (^)(BOOL))completion {
    NSString *message = count == 1 ? @"This block contains 1 action." : [NSString stringWithFormat:@"This block contains %ld actions.", (long)count];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Delete Block" message:message preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    [sheet addAction:[UIAlertAction actionWithTitle:@"Keep Actions" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        [weakSelf unwrapBlockRange:range];
        completion(YES);
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Delete All" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *a) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (strongSelf && NSMaxRange(range) <= strongSelf.actions.count) {
            [strongSelf.actions removeObjectsInRange:range];
            [strongSelf adjustInlineEditorForRemovedIndexes:[NSIndexSet indexSetWithIndexesInRange:range]];
            [strongSelf saveActions];
            [strongSelf.tableView reloadData];
            [strongSelf updateInlineEditorDimming];
        }
        completion(YES);
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:^(__unused UIAlertAction *a) {
        completion(NO);
    }]];
    if (sheet.popoverPresentationController) {
        sheet.popoverPresentationController.sourceView = sourceView ?: self.view;
        sheet.popoverPresentationController.sourceRect = sourceView ? sourceView.bounds : CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1);
    }
    [self presentViewController:sheet animated:YES completion:nil];
}

// Keep Actions: the block's own rows go (its start, its end, and its Else and Else If rows), and
// everything inside stays in order, nested blocks included
- (void)unwrapBlockRange:(NSRange)range {
    if (NSMaxRange(range) > self.actions.count || range.length < 2) return;
    NSMutableIndexSet *remove = [NSMutableIndexSet indexSetWithIndex:range.location];
    [remove addIndex:NSMaxRange(range) - 1];
    NSInteger depth = 0;
    for (NSUInteger i = range.location + 1; i + 1 < NSMaxRange(range); i++) {
        id item = self.actions[i];
        if ([self isBlockStartItem:item]) depth++;
        else if ([self isBlockEndItem:item]) depth--;
        else if (depth == 0 && [self isBranchActionItem:item]) [remove addIndex:i];
    }
    [self.actions removeObjectsAtIndexes:remove];
    [self adjustInlineEditorForRemovedIndexes:remove];
    [self saveActions];
    [self.tableView reloadData];
    [self updateInlineEditorDimming];
}

// Reordering (legacy but kept for logic reference, though drag/drop is primary now)
- (BOOL)tableView:(UITableView *)tableView canMoveRowAtIndexPath:(NSIndexPath *)indexPath {
    return YES;
}

- (void)tableView:(UITableView *)tableView moveRowAtIndexPath:(NSIndexPath *)sourceIndexPath toIndexPath:(NSIndexPath *)destinationIndexPath {
    [self moveActionFromIndex:sourceIndexPath.row toFinalIndex:destinationIndexPath.row];
}

// Deletion (legacy - leading/trailing swipe actions are preferred now)
- (UITableViewCellEditingStyle)tableView:(UITableView *)tableView editingStyleForRowAtIndexPath:(NSIndexPath *)indexPath {
    return UITableViewCellEditingStyleNone; // Prevent standard delete indicator
}

- (BOOL)tableView:(UITableView *)tableView shouldIndentWhileEditingRowAtIndexPath:(NSIndexPath *)indexPath {
    return self.rc_isSelectingActions; // room for the selection circles
}


@end
