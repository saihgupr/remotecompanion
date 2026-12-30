#import "RCWidgetTile.h"
#import "RCWidgetStore.h"
#import "RCTriggerIcons.h"

const CGFloat RCWidgetTileSpacing = 8.0;
const CGFloat RCWidgetTileRadius = 14.0;
const CGFloat RCWidgetWideTileRadius = 16.0;
const CGFloat RCWidgetHeaderHeight = 16.0;

// A button's Icon Size, as far as there's room: base is the icon at 100%, which never gets smaller for that.
// All the room when it fits the button, unless it's in the corner. As in RCButtonTileContent.
static CGFloat iconZoom(NSDictionary *btn, CGFloat base, CGFloat room) {
    if ([btn[@"iconFit"] boolValue] && !btn[@"iconStyle"]) return MAX(room / base, 1.0);
    CGFloat scale = [btn[@"iconScale"] integerValue] > 0 ? [btn[@"iconScale"] integerValue] / 100.0 : 1.0;
    return MAX(MIN(scale, room / base), MIN(scale, 1.0));
}

@implementation RCWidgetTile

- (instancetype)initWithButton:(NSDictionary *)btn ofSlot:(NSDictionary *)slot size:(NSInteger)size tileSize:(CGSize)tileSize {
    btn = [RCWidgetStore button:btn atSize:size];
    // As RCTileLayout in the widget
    BOOL compact = size != 2 || tileSize.height < 66.0, tight = tileSize.height < 54.0, low = tileSize.height < 48.0;
    BOOL wide = tileSize.width >= 90.0, iconLeft = tileSize.width >= 120.0 && ([slot[@"iconLeft"] boolValue] || low);
    BOOL names = [slot[@"showNames"] boolValue] && ![btn[@"hideName"] boolValue];
    BOOL showNames = names && (iconLeft || (!low && tileSize.width >= 50.0));
    NSString *style = [RCWidgetStore sanitizedTileStyle:slot[@"tileStyle"]];
    BOOL badge = [style isEqualToString:RCWidgetTileStyleBadge], plain = [style isEqualToString:RCWidgetTileStylePlain];
    // Without its normal icon a button is its name, even if names are hidden: it would be empty
    BOOL hasValue = [btn[@"valueText"] isKindOfClass:[NSString class]];
    if (hasValue || btn[@"iconStyle"]) {
        return [self initWithValue:hasValue ? btn[@"valueText"] : btn[@"label"] ?: @"" button:btn badge:badge plain:plain names:hasValue && names iconLeft:tileSize.width >= 120.0 && ([slot[@"iconLeft"] boolValue] || low) size:tileSize];
    }
    return [self initWithButton:btn badge:badge plain:plain compact:compact tight:tight wide:wide iconLeft:iconLeft showNames:showNames size:tileSize];
}

- (instancetype)initWithButton:(NSDictionary *)btn badge:(BOOL)badge plain:(BOOL)plain compact:(BOOL)compact tight:(BOOL)tight wide:(BOOL)wide iconLeft:(BOOL)iconLeft showNames:(BOOL)showNames size:(CGSize)size {
    CGFloat side = MIN(size.width, size.height);
    self = [super initWithFrame:CGRectZero];
    if (!self) return nil;
    _buttonId = [btn[@"id"] copy];
    self.layer.cornerRadius = wide ? RCWidgetWideTileRadius : RCWidgetTileRadius;
    self.layer.cornerCurve = kCACornerCurveContinuous;

    CGFloat labelSize = tight ? 10.0 : (compact ? 10.5 : 11.5);
    CGFloat full = !showNames ? (tight ? 36.0 : (compact ? 44.0 : 48.0)) : (tight ? 32.0 : (compact ? 36.0 : 40.0));
    CGFloat scale = !showNames || (wide && iconLeft) ? MAX(0.25, MIN(1.0, (side - 8.0) / full)) : 1.0; // for a low or narrow button
    // The room there is for the icon, beside or above the name
    CGFloat nameHeight = labelSize * 1.2 * (!tight && [btn[@"label"] containsString:@" "] ? 2 : 1);
    if (!showNames) scale *= iconZoom(btn, full * scale, side - 8.0);
    else if (wide && iconLeft) scale *= iconZoom(btn, full * scale, MIN(side - 8.0, size.width * 0.55));
    else if (wide) scale = iconZoom(btn, tight ? 20.0 : (compact ? 24.0 : 30.0), MIN(size.width - 24.0, size.height - (tight ? 28.0 : (compact ? 33.0 : 35.0))));
    else if (badge) scale = iconZoom(btn, tight ? 22.0 : (compact ? 27.0 : 30.0), MIN(size.width - 14.0, size.height - nameHeight - (tight ? 13.0 : (compact ? 12.0 : 21.0))));
    else scale = iconZoom(btn, tight ? 20.0 : (compact ? 24.0 : 28.0), MIN((size.width - 8.0) / 1.25, size.height - nameHeight - (tight ? 9.0 : (compact ? 10.0 : 15.0))));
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
        CGFloat discSize = (tight ? 22.0 : (compact ? 27.0 : 30.0)) * scale;
        icon.tintColor = [RCWidgetStore badgeGlyphColorForTintName:btn[@"tint"]];
        icon.preferredSymbolConfiguration = [UIImageSymbolConfiguration configurationWithPointSize:(tight ? 11.5 : (compact ? 13.5 : 15.0)) * scale weight:UIImageSymbolWeightSemibold];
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
        icon.preferredSymbolConfiguration = [UIImageSymbolConfiguration configurationWithPointSize:(tight ? 17.0 : (compact ? 20.0 : 22.0)) * scale weight:UIImageSymbolWeightMedium];
        [icon.heightAnchor constraintEqualToConstant:(tight ? 20.0 : (compact ? 24.0 : 28.0)) * scale].active = YES;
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
// at the left or not there, where there's room. A long value takes the lines that are left. A button without its
// normal icon looks the same, with its name as the value.
- (instancetype)initWithValue:(NSString *)value button:(NSDictionary *)btn badge:(BOOL)badge plain:(BOOL)plain names:(BOOL)names iconLeft:(BOOL)iconLeft size:(CGSize)size {
    self = [super initWithFrame:CGRectZero];
    if (!self) return nil;
    _buttonId = [btn[@"id"] copy];
    BOOL corner = [btn[@"iconStyle"] isEqual:RCWidgetIconStyleCorner], hidden = btn[@"iconStyle"] != nil, wide = size.width >= 90.0, isName = !btn[@"valueText"];
    iconLeft = iconLeft || (wide && hidden);
    BOOL top = wide && !iconLeft;
    self.layer.cornerRadius = wide ? RCWidgetWideTileRadius : RCWidgetTileRadius;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = btn[@"label"];
    self.accessibilityValue = isName ? nil : value;
    self.accessibilityTraits = UIAccessibilityTraitButton;

    CGFloat iconSide = top ? MIN(24.0, size.height * 0.42) : iconLeft ? MIN(36.0, size.height - 12.0) : MIN(22.0, size.height * 0.4);
    BOOL showsIcon = !hidden && (wide || size.height >= 40.0);
    CGFloat padH = wide ? 10.0 : 4.0, padV = size.height < 54.0 ? 5.0 : 7.0;
    iconSide *= iconZoom(btn, iconSide, top ? MIN(size.width - 20.0, size.height - padV * 2.0 - 2.0 - MIN(20.0, size.height * 0.32) * 1.2)
                                      : iconLeft ? MIN(size.height - 12.0, size.width * 0.5)
                                                 : MIN(size.width - 8.0, size.height - 25.0 - (names && size.height >= 62.0 ? 14.0 : 0.0)));
    CGFloat cornerSide = wide ? 11.0 : 10.0;
    cornerSide *= iconZoom(btn, cornerSide, MIN(size.width, size.height) * 0.4);
    CGFloat cornerRoom = cornerSide + (wide ? 3.0 : 6.0); // the part of a line, or half of what's above and below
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
    UILabel *name = nil;
    if (names && (top || (iconLeft ? size.height >= 40.0 : size.height >= 62.0))) name = text(btn[@"label"], wide ? 11.5 : 10.0, UIFontWeightMedium, [UIColor secondaryLabelColor]);
    UILabel *number = text(value, top ? MIN(20.0, size.height * 0.32) : iconLeft ? (isName ? 14.0 : 16.0) : isName ? 12.0 : 14.0, UIFontWeightSemibold, [UIColor labelColor]);
    number.font = [UIFont monospacedDigitSystemFontOfSize:number.font.pointSize weight:UIFontWeightSemibold];
    // The first line stays clear of an icon in the corner
    CGFloat room = size.width - padH * 2.0 - (iconLeft && showsIcon ? iconSide + 8.0 : 0.0) - (corner && wide && !name ? cornerRoom : 0.0);
    if ([value containsString:@" "] && [value sizeWithAttributes:@{ NSFontAttributeName: number.font }].width > room) {
        CGFloat left = top ? size.height - padV * 2.0 - iconSide
                           : iconLeft ? size.height - 8.0 - (name ? 15.0 : 0.0)
                                      : size.height - (corner ? cornerRoom * 2.0 : 6.0) - (showsIcon ? iconSide + 2.0 : 0.0) - (name ? 14.0 : 0.0);
        // Smaller until all of it fits, as long as it can be read
        for (CGFloat points = MIN(floor(number.font.pointSize), wide ? 14.0 : 12.0); points >= 10.0; points -= 1.0) {
            UIFont *smaller = [UIFont monospacedDigitSystemFontOfSize:points weight:UIFontWeightSemibold];
            NSInteger lines = MIN(4, (NSInteger)(left / smaller.lineHeight));
            if (lines < 2) continue;
            number.font = smaller;
            number.numberOfLines = lines;
            number.preferredMaxLayoutWidth = room;
            CGFloat height = [value boundingRectWithSize:CGSizeMake(room, CGFLOAT_MAX) options:NSStringDrawingUsesLineFragmentOrigin attributes:@{ NSFontAttributeName: smaller } context:nil].size.height;
            if (height <= lines * smaller.lineHeight + 1.0) break;
        }
    }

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
        UIStackView *texts = stack(name ? @[name, number] : @[number], UILayoutConstraintAxisVertical, 1.0);
        all = well ? stack(@[well, texts], UILayoutConstraintAxisHorizontal, 8.0) : texts;
    } else {
        NSMutableArray *views = [NSMutableArray arrayWithObject:number];
        if (well) [views insertObject:well atIndex:0];
        if (name) [views addObject:name];
        all = stack(views, UILayoutConstraintAxisVertical, 2.0);
    }
    all.userInteractionEnabled = NO;
    all.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:all];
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
    if (corner) {
        CGFloat side = cornerSide, inset = wide ? 6.0 : 5.0;
        UIImageView *icon = [[UIImageView alloc] initWithImage:RCDrawnIconNamed(btn[@"icon"], side / 1.45) ?: [UIImage systemImageNamed:btn[@"icon"]] ?: [UIImage systemImageNamed:@"bolt.fill"]];
        icon.contentMode = UIViewContentModeScaleAspectFit;
        icon.translatesAutoresizingMaskIntoConstraints = NO;
        icon.tintColor = [RCWidgetStore glyphColorForTintName:btn[@"tint"]];
        [self addSubview:icon];
        [constraints addObjectsFromArray:@[
            [icon.widthAnchor constraintEqualToConstant:side],
            [icon.heightAnchor constraintEqualToConstant:side],
            [icon.topAnchor constraintEqualToAnchor:self.topAnchor constant:inset],
            [icon.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-inset - 1.0],
        ]];
        if (name && wide) [constraints addObject:[name.widthAnchor constraintLessThanOrEqualToConstant:size.width - padH * 2.0 - cornerRoom]];
        if (!name && wide) trailing.constant = -padH - cornerRoom;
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

+ (CGRect)frameForCell:(RCWidgetCell)cell columns:(NSInteger)columns rows:(NSInteger)rows header:(BOOL)header size:(NSInteger)size inCard:(CGSize)card {
    CGFloat pad = size == RCWidgetSizeRow ? 6.0 : (size == 0 ? 10.0 : 12.0);
    CGRect area = CGRectInset(CGRectMake(0, 0, card.width, card.height), pad, pad);
    if (header) {
        area.origin.y += RCWidgetHeaderHeight + RCWidgetTileSpacing;
        area.size.height -= RCWidgetHeaderHeight + RCWidgetTileSpacing;
    }
    // From one place to the next
    CGFloat across = (area.size.width + RCWidgetTileSpacing) / columns, down = (area.size.height + RCWidgetTileSpacing) / rows;
    return CGRectMake(area.origin.x + cell.column * across, area.origin.y + cell.row * down,
                      cell.columns * across - RCWidgetTileSpacing, cell.rows * down - RCWidgetTileSpacing);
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
