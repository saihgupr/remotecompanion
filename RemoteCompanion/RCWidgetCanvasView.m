#import "RCWidgetCanvasView.h"
#import "RCWidgetStore.h"
#import "RCTriggerIcons.h"
#import "RCConfigManager.h"

static const CGFloat kTileSpacing = 8.0;
static const CGFloat kTileRadius = 14.0;
static const CGFloat kWideTileRadius = 16.0; // on medium and large widgets
static const CGFloat kHeaderHeight = 16.0;

#pragma mark - Tile

@interface RCWidgetCanvasTile : UIControl
@property (nonatomic, copy) NSString *buttonId;
@property (nonatomic, assign) BOOL chosen;
@property (nonatomic, copy) BOOL (^onStep)(RCWidgetCanvasTile *tile, NSInteger step);
@end

@implementation RCWidgetCanvasTile

- (instancetype)initWithButton:(NSDictionary *)btn badge:(BOOL)badge plain:(BOOL)plain compact:(BOOL)compact tight:(BOOL)tight wide:(BOOL)wide iconLeft:(BOOL)iconLeft showNames:(BOOL)showNames side:(CGFloat)side {
    self = [super initWithFrame:CGRectZero];
    if (!self) return nil;
    _buttonId = [btn[@"id"] copy];
    self.backgroundColor = [[RCConfigManager sharedManager] tweakColorForKey:@"blockBackground" defaultVal:0.12];
    self.layer.cornerRadius = wide ? kWideTileRadius : kTileRadius;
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
    self.accessibilityHint = @"Edits this button";
    self.accessibilityCustomActions = @[
        [[UIAccessibilityCustomAction alloc] initWithName:@"Move Earlier" target:self selector:@selector(moveEarlier:)],
        [[UIAccessibilityCustomAction alloc] initWithName:@"Move Later" target:self selector:@selector(moveLater:)],
    ];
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

- (BOOL)moveEarlier:(__unused UIAccessibilityCustomAction *)action { return self.onStep ? self.onStep(self, -1) : NO; }
- (BOOL)moveLater:(__unused UIAccessibilityCustomAction *)action { return self.onStep ? self.onStep(self, 1) : NO; }

- (UIAccessibilityTraits)accessibilityTraits {
    return UIAccessibilityTraitButton | (self.chosen ? UIAccessibilityTraitSelected : 0);
}

- (void)setChosen:(BOOL)chosen {
    _chosen = chosen;
    [self updateBorder];
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    RCConfigManager *cm = [RCConfigManager sharedManager];
    self.backgroundColor = highlighted ? [cm tweakColorForKey:@"selectionHighlight" defaultVal:0.22] : [cm tweakColorForKey:@"blockBackground" defaultVal:0.12];
}

- (void)updateBorder {
    UIColor *plain = (self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleLight)
        ? [UIColor colorWithWhite:0.0 alpha:0.065] : [UIColor colorWithWhite:1.0 alpha:0.085];
    self.layer.borderColor = (self.chosen ? [[UIColor systemBlueColor] resolvedColorWithTraitCollection:self.traitCollection] : plain).CGColor;
    self.layer.borderWidth = self.chosen ? 2.0 : 0.75;
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self updateBorder];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    [self updateBorder];
}

@end

#pragma mark - Empty place

@interface RCWidgetCanvasPlace : UIControl
@property (nonatomic, strong) CAShapeLayer *outline;
@property (nonatomic, assign) CGFloat radius;
@end

@implementation RCWidgetCanvasPlace

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _outline = [CAShapeLayer layer];
    _outline.fillColor = nil;
    _outline.lineWidth = 1.0;
    _outline.lineDashPattern = @[@4, @4];
    [self.layer addSublayer:_outline];
    UIImageView *plus = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"plus" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightMedium]]];
    plus.tintColor = [UIColor secondaryLabelColor];
    plus.contentMode = UIViewContentModeCenter;
    plus.frame = self.bounds;
    plus.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self addSubview:plus];
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = @"Add Button";
    self.accessibilityTraits = UIAccessibilityTraitButton;
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.outline.path = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(self.bounds, 0.5, 0.5) cornerRadius:self.radius].CGPath;
    self.outline.strokeColor = [[UIColor tertiaryLabelColor] resolvedColorWithTraitCollection:self.traitCollection].CGColor;
}

- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    [self setNeedsLayout];
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.5 : 1.0;
}

@end

#pragma mark - Canvas

@interface RCWidgetCanvasView () <UIGestureRecognizerDelegate>
@property (nonatomic, assign) NSInteger size;
@property (nonatomic, assign) BOOL headerShown;
@property (nonatomic, assign) NSInteger columns;
@property (nonatomic, assign) NSInteger rows;
@property (nonatomic, strong) NSMutableArray<RCWidgetCanvasTile *> *tiles; // in the order shown
@property (nonatomic, strong, nullable) RCWidgetCanvasTile *dragged;
@property (nonatomic, assign) NSInteger dragStart;
@property (nonatomic, assign) CGPoint dragOffset;
@end

@implementation RCWidgetCanvasView

+ (CGSize)cardSizeForSize:(NSInteger)size {
    return CGSizeMake(size == 0 ? 155.0 : 326.0, size == 2 ? 345.0 : 155.0);
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _tiles = [NSMutableArray array];
    self.layer.cornerRadius = 22.0;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.layer.borderWidth = 0.5;
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(backgroundTapped:)];
    tap.delegate = self;
    [self addGestureRecognizer:tap];
    return self;
}

// Only the card itself: the tiles, the header and the empty places handle their own taps
- (BOOL)gestureRecognizer:(__unused UIGestureRecognizer *)recognizer shouldReceiveTouch:(UITouch *)touch {
    return ![touch.view isKindOfClass:[UIControl class]];
}

- (void)backgroundTapped:(__unused UITapGestureRecognizer *)tap {
    if (self.onSelect) self.onSelect(nil);
}

- (CGSize)intrinsicContentSize {
    return [RCWidgetCanvasView cardSizeForSize:self.size];
}

// Where the button at an index goes
- (CGRect)frameForIndex:(NSInteger)index {
    CGSize card = [RCWidgetCanvasView cardSizeForSize:self.size];
    CGFloat pad = self.size == 0 ? 10.0 : 12.0;
    CGRect area = CGRectInset(CGRectMake(0, 0, card.width, card.height), pad, pad);
    if (self.headerShown) {
        area.origin.y += kHeaderHeight + kTileSpacing;
        area.size.height -= kHeaderHeight + kTileSpacing;
    }
    NSInteger columns = self.columns, rows = self.rows;
    CGFloat width = (area.size.width - kTileSpacing * (columns - 1)) / columns;
    CGFloat height = (area.size.height - kTileSpacing * (rows - 1)) / rows;
    return CGRectMake(area.origin.x + (index % columns) * (width + kTileSpacing),
                      area.origin.y + (index / columns) * (height + kTileSpacing), width, height);
}

- (void)showSlot:(NSDictionary<NSString *, id> *)slot size:(NSInteger)size selectedId:(NSString *)selectedId {
    self.dragged = nil;
    [self.subviews makeObjectsPerformSelector:@selector(removeFromSuperview)];
    [self.tiles removeAllObjects];
    self.size = size;
    [self invalidateIntrinsicContentSize];
    self.backgroundColor = [[RCConfigManager sharedManager] tweakColorForKey:@"mainBackground" defaultVal:0.09];
    self.layer.borderColor = [[UIColor separatorColor] resolvedColorWithTraitCollection:self.traitCollection].CGColor;

    NSArray<NSDictionary *> *buttons = slot[@"buttons"];
    NSInteger count = MIN((NSInteger)buttons.count, [RCWidgetStore placesInSlot:slot size:size]);
    NSString *title = [slot[@"title"] description];
    self.headerShown = count > 0 && size != 0 && [slot[@"showHeader"] boolValue] && title.length > 0;
    if (self.headerShown) [self addHeader:title];

    self.columns = [RCWidgetStore columnsInSlot:slot size:size];
    self.rows = [RCWidgetStore rowsInSlot:slot size:size count:count];
    // As RCTileLayout in the widget
    CGSize tileSize = [self frameForIndex:0].size;
    BOOL compact = size != 2 || tileSize.height < 66.0, tight = tileSize.height < 54.0, low = tileSize.height < 48.0;
    BOOL wide = tileSize.width >= 90.0, iconLeft = tileSize.width >= 120.0 && ([slot[@"iconLeft"] boolValue] || low);
    BOOL showNames = [slot[@"showNames"] boolValue] && (iconLeft || (!low && tileSize.width >= 50.0));
    NSString *style = [RCWidgetStore sanitizedTileStyle:slot[@"tileStyle"]];
    BOOL badge = [style isEqualToString:RCWidgetTileStyleBadge], plain = [style isEqualToString:RCWidgetTileStylePlain];
    __weak typeof(self) weakSelf = self;
    for (NSInteger i = 0; i < count; i++) {
        RCWidgetCanvasTile *tile = [[RCWidgetCanvasTile alloc] initWithButton:buttons[(NSUInteger)i] badge:badge plain:plain compact:compact tight:tight wide:wide iconLeft:iconLeft showNames:showNames side:MIN(tileSize.width, tileSize.height)];
        tile.frame = [self frameForIndex:i];
        tile.chosen = selectedId && [tile.buttonId isEqualToString:selectedId];
        [tile addTarget:self action:@selector(tileTapped:) forControlEvents:UIControlEventTouchUpInside];
        tile.onStep = ^BOOL(RCWidgetCanvasTile *stepped, NSInteger step) { return [weakSelf stepTile:stepped by:step]; };
        UILongPressGestureRecognizer *hold = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(tileHeld:)];
        hold.minimumPressDuration = 0.25;
        [tile addGestureRecognizer:hold];
        [self addSubview:tile];
        [self.tiles addObject:tile];
    }

    // The places the layout leaves empty
    NSInteger places = self.columns * self.rows;
    for (NSInteger i = count; i < places; i++) {
        RCWidgetCanvasPlace *place = [[RCWidgetCanvasPlace alloc] initWithFrame:[self frameForIndex:i]];
        place.radius = wide ? kWideTileRadius : kTileRadius;
        [place addTarget:self action:@selector(placeTapped:) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:place];
    }
}

- (void)addHeader:(NSString *)title {
    CGFloat pad = 12.0;
    UIControl *header = [[UIControl alloc] initWithFrame:CGRectMake(pad, pad, [RCWidgetCanvasView cardSizeForSize:self.size].width - pad * 2, kHeaderHeight)];
    UIImageView *bolt = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"bolt.fill"]];
    bolt.tintColor = [UIColor secondaryLabelColor];
    bolt.contentMode = UIViewContentModeScaleAspectFit;
    bolt.frame = CGRectMake(2, 2.5, 11, 11);
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(19, 0, header.bounds.size.width - 21, kHeaderHeight)];
    label.text = title;
    label.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightSemibold];
    label.textColor = [UIColor secondaryLabelColor];
    [header addSubview:bolt];
    [header addSubview:label];
    [header addTarget:self action:@selector(headerTapped) forControlEvents:UIControlEventTouchUpInside];
    header.isAccessibilityElement = YES;
    header.accessibilityLabel = title;
    header.accessibilityHint = @"Edits the title";
    header.accessibilityTraits = UIAccessibilityTraitButton;
    [self addSubview:header];
}

- (void)headerTapped {
    if (self.onEditTitle) self.onEditTitle();
}

- (void)placeTapped:(UIControl *)place {
    if (self.onAdd) self.onAdd(place);
}

- (void)tileTapped:(RCWidgetCanvasTile *)tile {
    if (!self.dragged && self.onSelect) self.onSelect(tile.chosen ? nil : tile.buttonId);
}

- (BOOL)stepTile:(RCWidgetCanvasTile *)tile by:(NSInteger)step {
    NSInteger from = (NSInteger)[self.tiles indexOfObjectIdenticalTo:tile];
    NSInteger to = from + step;
    if (from == NSNotFound || to < 0 || to >= (NSInteger)self.tiles.count || !self.onMove) return NO;
    self.onMove(from, to);
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, [NSString stringWithFormat:@"Position %ld of %lu", (long)to + 1, (unsigned long)self.tiles.count]);
    return YES;
}

#pragma mark - Dragging

- (void)animate:(void (^)(void))changes completion:(void (^)(BOOL))completion {
    [UIView animateWithDuration:UIAccessibilityIsReduceMotionEnabled() ? 0.0 : 0.25 delay:0
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseOut
                     animations:changes completion:completion];
}

- (void)tileHeld:(UILongPressGestureRecognizer *)hold {
    RCWidgetCanvasTile *tile = (RCWidgetCanvasTile *)hold.view;
    CGPoint point = [hold locationInView:self];
    switch (hold.state) {
        case UIGestureRecognizerStateBegan: {
            if (self.dragged || self.tiles.count < 2) return;
            self.dragged = tile;
            self.dragStart = (NSInteger)[self.tiles indexOfObjectIdenticalTo:tile];
            self.dragOffset = CGPointMake(tile.center.x - point.x, tile.center.y - point.y);
            [self bringSubviewToFront:tile];
            [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
            tile.layer.shadowOpacity = 0.35;
            tile.layer.shadowRadius = 8.0;
            tile.layer.shadowOffset = CGSizeMake(0, 4);
            [self animate:^{ tile.transform = CGAffineTransformMakeScale(1.08, 1.08); } completion:nil];
            break;
        }
        case UIGestureRecognizerStateChanged:
            if (self.dragged != tile) return;
            tile.center = CGPointMake(point.x + self.dragOffset.x, point.y + self.dragOffset.y);
            [self makeRoomForDraggedTile];
            break;
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled:
        case UIGestureRecognizerStateFailed:
            if (self.dragged == tile) [self dropDraggedTile:hold.state == UIGestureRecognizerStateEnded];
            break;
        default:
            break;
    }
}

- (void)makeRoomForDraggedTile {
    NSInteger count = (NSInteger)self.tiles.count;
    NSInteger from = (NSInteger)[self.tiles indexOfObjectIdenticalTo:self.dragged];
    NSInteger to = from;
    for (NSInteger i = 0; i < count; i++) {
        if (CGRectContainsPoint([self frameForIndex:i], self.dragged.center)) to = i;
    }
    if (to != from) [self moveDraggedTileTo:to];
}

- (void)moveDraggedTileTo:(NSInteger)to {
    RCWidgetCanvasTile *tile = self.dragged;
    [self.tiles removeObjectIdenticalTo:tile];
    [self.tiles insertObject:tile atIndex:(NSUInteger)to];
    [[[UISelectionFeedbackGenerator alloc] init] selectionChanged];
    [self animate:^{
        [self.tiles enumerateObjectsUsingBlock:^(RCWidgetCanvasTile *other, NSUInteger i, __unused BOOL *stop) {
            if (other != tile) other.frame = [self frameForIndex:(NSInteger)i];
        }];
    } completion:nil];
}

- (void)dropDraggedTile:(BOOL)keep {
    RCWidgetCanvasTile *tile = self.dragged;
    if (!keep) [self moveDraggedTileTo:self.dragStart];
    NSInteger to = (NSInteger)[self.tiles indexOfObjectIdenticalTo:tile];
    self.dragged = nil;
    // Saved right away, which draws the tiles again; the new one then settles from where this one was let go
    if (to != self.dragStart && self.onMove) self.onMove(self.dragStart, to);
    RCWidgetCanvasTile *settling = to < (NSInteger)self.tiles.count ? self.tiles[(NSUInteger)to] : nil;
    if (settling != tile) {
        settling.center = tile.center;
        settling.transform = tile.transform;
        [self bringSubviewToFront:settling];
    }
    tile.layer.shadowOpacity = 0.0;
    CGRect frame = [self frameForIndex:to];
    [self animate:^{
        settling.transform = CGAffineTransformIdentity;
        settling.frame = frame;
    } completion:nil];
}

@end
