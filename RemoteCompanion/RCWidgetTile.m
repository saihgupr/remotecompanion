#import "RCWidgetTile.h"
#import "RCWidgetStore.h"
#import "RCTriggerIcons.h"

const CGFloat RCWidgetTileSpacing = 8.0;
const CGFloat RCWidgetTileRadius = 14.0;
const CGFloat RCWidgetWideTileRadius = 16.0;
const CGFloat RCWidgetHeaderHeight = 16.0;

@implementation RCWidgetTile

- (instancetype)initWithButton:(NSDictionary *)btn ofSlot:(NSDictionary *)slot size:(NSInteger)size tileSize:(CGSize)tileSize {
    // As RCTileLayout in the widget
    BOOL compact = size != 2 || tileSize.height < 66.0, tight = tileSize.height < 54.0, low = tileSize.height < 48.0;
    BOOL wide = tileSize.width >= 90.0, iconLeft = tileSize.width >= 120.0 && ([slot[@"iconLeft"] boolValue] || low);
    BOOL showNames = [slot[@"showNames"] boolValue] && (iconLeft || (!low && tileSize.width >= 50.0));
    NSString *style = [RCWidgetStore sanitizedTileStyle:slot[@"tileStyle"]];
    BOOL badge = [style isEqualToString:RCWidgetTileStyleBadge], plain = [style isEqualToString:RCWidgetTileStylePlain];
    if ([btn[@"valueText"] isKindOfClass:[NSString class]]) {
        return [self initWithValue:btn[@"valueText"] button:btn badge:badge plain:plain names:[slot[@"showNames"] boolValue] iconLeft:tileSize.width >= 120.0 && ([slot[@"iconLeft"] boolValue] || low) size:tileSize];
    }
    return [self initWithButton:btn badge:badge plain:plain compact:compact tight:tight wide:wide iconLeft:iconLeft showNames:showNames side:MIN(tileSize.width, tileSize.height)];
}

- (instancetype)initWithButton:(NSDictionary *)btn badge:(BOOL)badge plain:(BOOL)plain compact:(BOOL)compact tight:(BOOL)tight wide:(BOOL)wide iconLeft:(BOOL)iconLeft showNames:(BOOL)showNames side:(CGFloat)side {
    self = [super initWithFrame:CGRectZero];
    if (!self) return nil;
    _buttonId = [btn[@"id"] copy];
    self.layer.cornerRadius = wide ? RCWidgetWideTileRadius : RCWidgetTileRadius;
    self.layer.cornerCurve = kCACornerCurveContinuous;

    CGFloat labelSize = tight ? 10.0 : (compact ? 10.5 : 11.5);
    CGFloat full = !showNames ? (tight ? 36.0 : (compact ? 44.0 : 48.0)) : (tight ? 32.0 : (compact ? 36.0 : 40.0));
    CGFloat scale = !showNames || (wide && iconLeft) ? MIN(1.0, (side - 8.0) / full) : 1.0; // for a low or narrow button
    // One of RC's drawings fills the icon's height, or two thirds of the badge, as in the widget
    CGFloat drawnSide = !showNames ? (tight ? 24.0 : (compact ? 29.0 : 32.0)) : wide && iconLeft ? (tight ? 21.0 : (compact ? 24.0 : 27.0)) : wide ? (tight ? 13.0 : (compact ? 16.0 : 20.0)) : badge ? (tight ? 15.0 : (compact ? 18.0 : 20.0)) : (tight ? 20.0 : (compact ? 24.0 : 28.0));
    if (!wide && !showNames && !badge) plain = YES; // small widgets have no background behind neutral icons
    if ((wide || !showNames) && plain) drawnSide *= 1.35;
    UIImageView *icon = [[UIImageView alloc] initWithImage:RCDrawnIconNamed(btn[@"icon"], drawnSide * scale / 1.45) ?: [UIImage systemImageNamed:btn[@"icon"]] ?: [UIImage systemImageNamed:@"bolt.fill"]];
    icon.contentMode = UIViewContentModeScaleAspectFit;
    icon.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *label = [[UILabel alloc] init];
    label.text = btn[@"label"];
    label.font = [UIFont systemFontOfSize:labelSize weight:badge ? UIFontWeightSemibold : UIFontWeightMedium];
    label.textColor = [UIColor labelColor];
    label.textAlignment = NSTextAlignmentCenter;
    label.adjustsFontSizeToFitWidth = YES;
    label.minimumScaleFactor = 0.5;
    label.numberOfLines = (!tight && [label.text containsString:@" "]) ? 2 : 1; // as in the widget

    self.isAccessibilityElement = YES;
    self.accessibilityLabel = btn[@"label"];
    self.accessibilityTraits = UIAccessibilityTraitButton;
    if (!showNames) {
        UIView *well = [self addWellWithIcon:icon button:btn badge:badge plain:plain size:full * scale iconSize:(tight ? 20.0 : (compact ? 24.0 : 27.0)) * scale];
        [NSLayoutConstraint activateConstraints:@[
            [well.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
            [well.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
            [icon.centerXAnchor constraintEqualToAnchor:well.centerXAnchor],
        ]];
        return self;
    }
    if (wide) {
        [self layOutWideIcon:icon label:label button:btn badge:badge plain:plain compact:compact tight:tight iconLeft:iconLeft scale:scale];
        if (side < 40.0) label.numberOfLines = 1;
        return self;
    }

    UIView *top = icon;
    CGFloat spacing, padH, padV;
    if (badge) {
        CGFloat discSize = tight ? 22.0 : (compact ? 27.0 : 30.0);
        icon.tintColor = [RCWidgetStore badgeGlyphColorForTintName:btn[@"tint"]];
        icon.preferredSymbolConfiguration = [UIImageSymbolConfiguration configurationWithPointSize:tight ? 11.5 : (compact ? 13.5 : 15.0) weight:UIImageSymbolWeightSemibold];
        UIView *disc = [[UIView alloc] init];
        disc.backgroundColor = [RCWidgetStore uiColorForTintName:btn[@"tint"]];
        disc.layer.cornerRadius = discSize * 0.5;
        [disc addSubview:icon];
        [NSLayoutConstraint activateConstraints:@[
            [disc.widthAnchor constraintEqualToConstant:discSize],
            [disc.heightAnchor constraintEqualToConstant:discSize],
            [icon.centerXAnchor constraintEqualToAnchor:disc.centerXAnchor],
            [icon.centerYAnchor constraintEqualToAnchor:disc.centerYAnchor],
        ]];
        top = disc;
        spacing = compact ? 3.0 : 5.0; // tight is always compact
        padH = tight ? 6.5 : (compact ? 7.0 : 8.0);
        padV = tight ? 5.0 : (compact ? 4.5 : 8.0);
    } else {
        icon.tintColor = [RCWidgetStore glyphColorForTintName:btn[@"tint"]];
        icon.preferredSymbolConfiguration = [UIImageSymbolConfiguration configurationWithPointSize:tight ? 17.0 : (compact ? 20.0 : 22.0) weight:UIImageSymbolWeightMedium];
        [icon.heightAnchor constraintEqualToConstant:tight ? 20.0 : (compact ? 24.0 : 28.0)].active = YES;
        spacing = tight ? 3.0 : (compact ? 4.0 : 5.0);
        padH = 4.0;
        padV = compact ? 3.0 : 5.0;
    }

    UIStackView *inner = [[UIStackView alloc] initWithArrangedSubviews:@[top, label]];
    inner.axis = UILayoutConstraintAxisVertical;
    inner.alignment = UIStackViewAlignmentCenter;
    inner.spacing = spacing;
    inner.userInteractionEnabled = NO;
    inner.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:inner];
    // The tile is sized by its frame, which is still empty here
    NSLayoutConstraint *leading = [inner.leadingAnchor constraintGreaterThanOrEqualToAnchor:self.leadingAnchor constant:padH];
    NSLayoutConstraint *topEdge = [inner.topAnchor constraintGreaterThanOrEqualToAnchor:self.topAnchor constant:padV];
    leading.priority = topEdge.priority = UILayoutPriorityRequired - 1;
    [NSLayoutConstraint activateConstraints:@[
        [inner.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
        [inner.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        leading, topEdge,
    ]];
    return self;
}

// A value: as RCButtonTileContent's valueBody. Its name is small beside or under it, or over it when the icon is
// at the left, where there's room.
- (instancetype)initWithValue:(NSString *)value button:(NSDictionary *)btn badge:(BOOL)badge plain:(BOOL)plain names:(BOOL)names iconLeft:(BOOL)iconLeft size:(CGSize)size {
    self = [super initWithFrame:CGRectZero];
    if (!self) return nil;
    _buttonId = [btn[@"id"] copy];
    BOOL wide = size.width >= 90.0, top = wide && !iconLeft;
    self.layer.cornerRadius = wide ? RCWidgetWideTileRadius : RCWidgetTileRadius;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = btn[@"label"];
    self.accessibilityValue = value;
    self.accessibilityTraits = UIAccessibilityTraitButton;

    CGFloat iconSide = top ? MIN(24.0, size.height * 0.42) : iconLeft ? MIN(36.0, size.height - 12.0) : MIN(22.0, size.height * 0.4);
    BOOL showsIcon = wide || size.height >= 40.0;
    UILabel *(^text)(NSString *, CGFloat, UIFontWeight, UIColor *) = ^UILabel *(NSString *string, CGFloat points, UIFontWeight weight, UIColor *color) {
        UILabel *label = [[UILabel alloc] init];
        label.text = string;
        label.font = [UIFont systemFontOfSize:points weight:weight];
        label.textColor = color;
        label.adjustsFontSizeToFitWidth = YES;
        label.minimumScaleFactor = 0.6;
        label.textAlignment = wide ? NSTextAlignmentNatural : NSTextAlignmentCenter;
        return label;
    };
    UILabel *number = text(value, top ? MIN(20.0, size.height * 0.32) : iconLeft ? 16.0 : 14.0, UIFontWeightSemibold, [UIColor labelColor]);
    number.font = [UIFont monospacedDigitSystemFontOfSize:number.font.pointSize weight:UIFontWeightSemibold];
    UILabel *name = nil;
    if (names && (top || (iconLeft ? size.height >= 40.0 : size.height >= 62.0))) name = text(btn[@"label"], wide ? 11.5 : 10.0, UIFontWeightMedium, [UIColor secondaryLabelColor]);

    UIView *well = nil;
    if (showsIcon) {
        UIImageView *icon = [[UIImageView alloc] initWithImage:RCDrawnIconNamed(btn[@"icon"], iconSide * (plain ? 0.9 : 0.68) / 1.45) ?: [UIImage systemImageNamed:btn[@"icon"]] ?: [UIImage systemImageNamed:@"bolt.fill"]];
        icon.contentMode = UIViewContentModeScaleAspectFit;
        icon.translatesAutoresizingMaskIntoConstraints = NO;
        well = [self addWellWithIcon:icon button:btn badge:badge plain:plain || !wide size:iconSide iconSize:iconSide * 0.52];
        [icon.centerXAnchor constraintEqualToAnchor:well.centerXAnchor].active = YES;
        [well removeFromSuperview]; // into the stack, which keeps its size
    }
    UIStackView *(^stack)(NSArray *, UILayoutConstraintAxis, CGFloat) = ^UIStackView *(NSArray *views, UILayoutConstraintAxis axis, CGFloat spacing) {
        UIStackView *made = [[UIStackView alloc] initWithArrangedSubviews:views];
        made.axis = axis;
        made.spacing = spacing;
        made.alignment = axis == UILayoutConstraintAxisHorizontal || !wide ? UIStackViewAlignmentCenter : UIStackViewAlignmentLeading;
        return made;
    };
    UIStackView *all;
    if (top) {
        all = stack(@[stack(name ? @[well, name] : @[well], UILayoutConstraintAxisHorizontal, 6.0), number], UILayoutConstraintAxisVertical, 0.0);
        all.distribution = UIStackViewDistributionEqualSpacing;
    } else if (iconLeft) {
        all = stack(@[well, stack(name ? @[name, number] : @[number], UILayoutConstraintAxisVertical, 1.0)], UILayoutConstraintAxisHorizontal, 8.0);
    } else {
        NSMutableArray *views = [NSMutableArray arrayWithObject:number];
        if (well) [views insertObject:well atIndex:0];
        if (name) [views addObject:name];
        all = stack(views, UILayoutConstraintAxisVertical, 2.0);
    }
    all.userInteractionEnabled = NO;
    all.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:all];
    CGFloat padH = wide ? 10.0 : 4.0, padV = size.height < 54.0 ? 5.0 : 7.0;
    // The tile is sized by its frame, which is still empty here
    NSLayoutConstraint *trailing = [all.trailingAnchor constraintLessThanOrEqualToAnchor:self.trailingAnchor constant:-padH];
    trailing.priority = UILayoutPriorityRequired - 1;
    NSMutableArray *constraints = [NSMutableArray arrayWithObject:trailing];
    if (wide) [constraints addObject:[all.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:padH]];
    else [constraints addObject:[all.centerXAnchor constraintEqualToAnchor:self.centerXAnchor]];
    if (top) {
        NSLayoutConstraint *bottom = [all.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-padV];
        bottom.priority = UILayoutPriorityRequired - 1;
        [constraints addObjectsFromArray:@[[all.topAnchor constraintEqualToAnchor:self.topAnchor constant:padV], bottom]];
    } else {
        [constraints addObject:[all.centerYAnchor constraintEqualToAnchor:self.centerYAnchor]];
    }
    [NSLayoutConstraint activateConstraints:constraints];
    return self;
}

// The icon in its background, as in the widget's well. Its place across is left to the caller.
- (UIView *)addWellWithIcon:(UIImageView *)icon button:(NSDictionary *)btn badge:(BOOL)badge plain:(BOOL)plain size:(CGFloat)size iconSize:(CGFloat)iconSize {
    icon.tintColor = badge ? [RCWidgetStore badgeGlyphColorForTintName:btn[@"tint"]] : [RCWidgetStore glyphColorForTintName:btn[@"tint"]];
    icon.preferredSymbolConfiguration = [UIImageSymbolConfiguration configurationWithPointSize:plain ? iconSize * 1.35 : iconSize weight:UIImageSymbolWeightSemibold];
    UIView *well = [[UIView alloc] init];
    well.userInteractionEnabled = NO;
    well.translatesAutoresizingMaskIntoConstraints = NO;
    well.layer.cornerRadius = size * (badge ? 0.5 : 0.3);
    well.layer.cornerCurve = kCACornerCurveContinuous;
    well.backgroundColor = plain ? nil : badge ? [RCWidgetStore uiColorForTintName:btn[@"tint"]] : [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
        return traits.userInterfaceStyle == UIUserInterfaceStyleLight ? [UIColor colorWithWhite:0.0 alpha:0.06] : [UIColor colorWithWhite:1.0 alpha:0.09];
    }];
    [well addSubview:icon];
    [self addSubview:well];
    [NSLayoutConstraint activateConstraints:@[
        [well.widthAnchor constraintEqualToConstant:size],
        [well.heightAnchor constraintEqualToConstant:size],
        [icon.centerYAnchor constraintEqualToAnchor:well.centerYAnchor],
    ]];
    return well;
}

// The icon at the top left and the name at the bottom, or beside it, as in the widget's wideBody and wideLeftBody
- (void)layOutWideIcon:(UIImageView *)icon label:(UILabel *)label button:(NSDictionary *)btn badge:(BOOL)badge plain:(BOOL)plain compact:(BOOL)compact tight:(BOOL)tight iconLeft:(BOOL)iconLeft scale:(CGFloat)scale {
    CGFloat wellSize = iconLeft ? (tight ? 32.0 : (compact ? 36.0 : 40.0)) : (tight ? 20.0 : (compact ? 24.0 : 30.0));
    CGFloat padV = tight ? 5.0 : (compact ? 7.0 : 8.0), padH = tight ? 8.0 : (compact || iconLeft ? 10.0 : 12.0);
    CGFloat iconSize = iconLeft ? (tight ? 17.0 : (compact ? 19.0 : 21.0)) : (tight ? 11.0 : (compact ? 12.5 : 15.0));
    UIView *well = [self addWellWithIcon:icon button:btn badge:badge plain:plain size:wellSize * scale iconSize:iconSize * scale];
    label.font = [UIFont systemFontOfSize:tight ? 12.5 : (compact ? 13.5 : 14.0) weight:UIFontWeightSemibold];
    label.textAlignment = NSTextAlignmentNatural;
    label.minimumScaleFactor = iconLeft ? 0.7 : 0.8;
    label.numberOfLines = iconLeft && [label.text containsString:@" "] ? 2 : 1;
    label.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:label];
    // The tile is sized by its frame, which is still empty here
    NSLayoutConstraint *trailing = [label.trailingAnchor constraintLessThanOrEqualToAnchor:self.trailingAnchor constant:-padH];
    trailing.priority = UILayoutPriorityRequired - 1;
    [NSLayoutConstraint activateConstraints:@[
        iconLeft ? [well.centerYAnchor constraintEqualToAnchor:self.centerYAnchor] : [well.topAnchor constraintEqualToAnchor:self.topAnchor constant:padV],
        [well.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:padH],
        plain && !iconLeft ? [icon.leadingAnchor constraintEqualToAnchor:well.leadingAnchor] : [icon.centerXAnchor constraintEqualToAnchor:well.centerXAnchor],
        iconLeft ? [label.leadingAnchor constraintEqualToAnchor:well.trailingAnchor constant:8.0] : [label.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:padH],
        iconLeft ? [label.centerYAnchor constraintEqualToAnchor:self.centerYAnchor] : [label.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-padV],
        trailing,
    ]];
}

+ (CGRect)frameForIndex:(NSInteger)index columns:(NSInteger)columns rows:(NSInteger)rows header:(BOOL)header size:(NSInteger)size inCard:(CGSize)card {
    CGFloat pad = size == 0 ? 10.0 : 12.0;
    CGRect area = CGRectInset(CGRectMake(0, 0, card.width, card.height), pad, pad);
    if (header) {
        area.origin.y += RCWidgetHeaderHeight + RCWidgetTileSpacing;
        area.size.height -= RCWidgetHeaderHeight + RCWidgetTileSpacing;
    }
    CGFloat width = (area.size.width - RCWidgetTileSpacing * (columns - 1)) / columns;
    CGFloat height = (area.size.height - RCWidgetTileSpacing * (rows - 1)) / rows;
    return CGRectMake(area.origin.x + (index % columns) * (width + RCWidgetTileSpacing),
                      area.origin.y + (index / columns) * (height + RCWidgetTileSpacing), width, height);
}

+ (void)addTitle:(NSString *)title toHeader:(UIView *)header {
    UIImageView *bolt = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"bolt.fill"]];
    bolt.tintColor = [UIColor secondaryLabelColor];
    bolt.contentMode = UIViewContentModeScaleAspectFit;
    bolt.frame = CGRectMake(2, 2.5, 11, 11);
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(19, 0, header.bounds.size.width - 21, RCWidgetHeaderHeight)];
    label.text = title;
    label.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightSemibold];
    label.textColor = [UIColor secondaryLabelColor];
    [header addSubview:bolt];
    [header addSubview:label];
}

@end
