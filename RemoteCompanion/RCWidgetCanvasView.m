#import "RCWidgetCanvasView.h"
#import "RCWidgetStore.h"
#import "RCWidgetTile.h"
#import "RCConfigManager.h"


#pragma mark - Tile

@interface RCWidgetCanvasTile : RCWidgetTile
@property (nonatomic, assign) BOOL chosen;
@property (nonatomic, copy) BOOL (^onStep)(RCWidgetCanvasTile *tile, NSInteger step);
@end

@implementation RCWidgetCanvasTile

- (instancetype)initWithButton:(NSDictionary *)btn ofSlot:(NSDictionary *)slot size:(NSInteger)size tileSize:(CGSize)tileSize {
    self = [super initWithButton:btn ofSlot:slot size:size tileSize:tileSize];
    if (!self) return nil;
    self.backgroundColor = [[RCConfigManager sharedManager] tweakColorForKey:@"blockBackground" defaultVal:0.12];
    self.accessibilityHint = @"Edits this button";
    self.accessibilityCustomActions = @[
        [[UIAccessibilityCustomAction alloc] initWithName:@"Move Earlier" target:self selector:@selector(moveEarlier:)],
        [[UIAccessibilityCustomAction alloc] initWithName:@"Move Later" target:self selector:@selector(moveLater:)],
    ];
    return self;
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
    return [RCWidgetTile frameForIndex:index columns:self.columns rows:self.rows header:self.headerShown size:self.size inCard:card];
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
    CGSize tileSize = [self frameForIndex:0].size;
    __weak typeof(self) weakSelf = self;
    for (NSInteger i = 0; i < count; i++) {
        RCWidgetCanvasTile *tile = [[RCWidgetCanvasTile alloc] initWithButton:buttons[(NSUInteger)i] ofSlot:slot size:size tileSize:tileSize];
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
        place.radius = tileSize.width >= 90.0 ? RCWidgetWideTileRadius : RCWidgetTileRadius; // as the tiles
        [place addTarget:self action:@selector(placeTapped:) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:place];
    }
}

- (void)addHeader:(NSString *)title {
    CGFloat pad = 12.0;
    UIControl *header = [[UIControl alloc] initWithFrame:CGRectMake(pad, pad, [RCWidgetCanvasView cardSizeForSize:self.size].width - pad * 2, RCWidgetHeaderHeight)];
    [RCWidgetTile addTitle:title toHeader:header];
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
