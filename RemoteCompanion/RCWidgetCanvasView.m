#import "RCWidgetCanvasView.h"
#import "RCWidgetStore.h"
#import "RCWidgetTile.h"
#import "RCConfigManager.h"


#pragma mark - Tile

@interface RCWidgetCanvasTile : RCWidgetTile
@property (nonatomic, assign) BOOL chosen;
@property (nonatomic, assign) NSInteger index; // of its button
@property (nonatomic, copy) BOOL (^onStep)(RCWidgetCanvasTile *tile, NSInteger step);
@property (nonatomic, copy) BOOL (^onShift)(RCWidgetCanvasTile *tile, NSInteger across, NSInteger down); // with manual positions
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

- (void)setOnShift:(BOOL (^)(RCWidgetCanvasTile *, NSInteger, NSInteger))onShift {
    _onShift = [onShift copy];
    self.accessibilityCustomActions = @[
        [[UIAccessibilityCustomAction alloc] initWithName:@"Move Left" target:self selector:@selector(moveLeft:)],
        [[UIAccessibilityCustomAction alloc] initWithName:@"Move Right" target:self selector:@selector(moveRight:)],
        [[UIAccessibilityCustomAction alloc] initWithName:@"Move Up" target:self selector:@selector(moveUp:)],
        [[UIAccessibilityCustomAction alloc] initWithName:@"Move Down" target:self selector:@selector(moveDown:)],
    ];
}

- (BOOL)moveLeft:(__unused UIAccessibilityCustomAction *)action { return self.onShift(self, -1, 0); }
- (BOOL)moveRight:(__unused UIAccessibilityCustomAction *)action { return self.onShift(self, 1, 0); }
- (BOOL)moveUp:(__unused UIAccessibilityCustomAction *)action { return self.onShift(self, 0, -1); }
- (BOOL)moveDown:(__unused UIAccessibilityCustomAction *)action { return self.onShift(self, 0, 1); }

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
@property (nonatomic, copy) RCWidgetCellArray *cell;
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
@property (nonatomic, copy) NSArray<NSArray<NSNumber *> *> *spans;      // of all buttons
@property (nonatomic, strong) NSMutableArray<NSNumber *> *order;       // all buttons, as they'd be with the dragged one dropped here
@property (nonatomic, assign) CGPoint dragOffset;
@property (nonatomic, assign) BOOL manual;
@property (nonatomic, copy) NSArray<RCWidgetCellArray *> *cells;        // of all buttons
@property (nonatomic, copy, nullable) NSArray<RCWidgetCellArray *> *cellsAfterDrop; // nil when there's no room
@property (nonatomic, strong, nullable) UIView *landing; // where the dragged one goes, with manual positions
@end

@implementation RCWidgetCanvasView

+ (CGSize)cardSizeForSize:(NSInteger)size {
    return CGSizeMake(size == 0 ? 155.0 : 326.0, size == RCWidgetSizeRow ? 60.0 : (size == 2 ? 345.0 : 155.0));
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

- (void)setPreview:(BOOL)preview {
    _preview = preview;
    self.userInteractionEnabled = !preview;
}

- (CGSize)intrinsicContentSize {
    return [RCWidgetCanvasView cardSizeForSize:self.size];
}

- (CGRect)frameForCell:(RCWidgetCell)cell {
    CGSize card = [RCWidgetCanvasView cardSizeForSize:self.size];
    return [RCWidgetTile frameForCell:cell columns:self.columns rows:self.rows header:self.headerShown size:self.size inCard:card];
}

// Where the buttons go one after the other, in this order
- (NSArray<RCWidgetCellArray *> *)cellsForOrder:(NSArray<NSNumber *> *)order {
    NSMutableArray *spans = [NSMutableArray array];
    for (NSNumber *index in order) [spans addObject:self.spans[index.unsignedIntegerValue]];
    return RCWidgetCellsForSpans(spans, self.columns, self.rows);
}

- (NSMutableArray<NSNumber *> *)orderByMovingFrom:(NSInteger)from to:(NSInteger)to {
    NSMutableArray<NSNumber *> *order = [self.order mutableCopy];
    NSNumber *moved = order[(NSUInteger)from];
    [order removeObjectAtIndex:(NSUInteger)from];
    [order insertObject:moved atIndex:(NSUInteger)to];
    return order;
}

- (CGFloat)radiusForWidth:(CGFloat)width {
    return width >= 90.0 ? RCWidgetWideTileRadius : RCWidgetTileRadius; // as the tiles
}

- (void)showSlot:(NSDictionary<NSString *, id> *)slot size:(NSInteger)size selectedId:(NSString *)selectedId {
    self.dragged = nil;
    self.landing = nil;
    [self.subviews makeObjectsPerformSelector:@selector(removeFromSuperview)];
    [self.tiles removeAllObjects];
    self.size = size;
    [self invalidateIntrinsicContentSize];
    self.backgroundColor = [[RCConfigManager sharedManager] tweakColorForKey:@"mainBackground" defaultVal:0.09];
    self.layer.borderColor = [[UIColor separatorColor] resolvedColorWithTraitCollection:self.traitCollection].CGColor;

    NSArray<NSDictionary *> *buttons = slot[@"buttons"];
    NSString *title = [slot[@"title"] description];
    self.headerShown = buttons.count > 0 && size != 0 && size != RCWidgetSizeRow && [slot[@"showHeader"] boolValue] && title.length > 0;
    if (self.headerShown) [self addHeader:title];

    self.columns = [RCWidgetStore columnsInSlot:slot size:size];
    self.rows = [RCWidgetStore rowsInSlot:slot size:size count:(NSInteger)buttons.count];
    self.manual = [RCWidgetStore isManualSlot:slot size:size];
    self.cells = [RCWidgetStore cellsInSlot:slot size:size];
    NSMutableArray *spans = [NSMutableArray array];
    self.order = [NSMutableArray array];
    for (NSUInteger i = 0; i < buttons.count; i++) {
        [spans addObject:[RCWidgetStore spanOfButton:buttons[i] size:size]];
        [self.order addObject:@(i)];
    }
    self.spans = spans;
    __weak typeof(self) weakSelf = self;
    for (NSUInteger i = 0; i < buttons.count; i++) {
        RCWidgetCell cell = RCWidgetCellFromArray(self.cells[i]);
        if (!cell.columns) continue;
        CGRect frame = [self frameForCell:cell];
        RCWidgetCanvasTile *tile = [[RCWidgetCanvasTile alloc] initWithButton:buttons[i] ofSlot:slot size:size tileSize:frame.size];
        tile.index = (NSInteger)i;
        tile.frame = frame;
        tile.chosen = selectedId && [tile.buttonId isEqualToString:selectedId];
        [tile addTarget:self action:@selector(tileTapped:) forControlEvents:UIControlEventTouchUpInside];
        tile.onStep = ^BOOL(RCWidgetCanvasTile *stepped, NSInteger step) { return [weakSelf stepTile:stepped by:step]; };
        if (self.manual) tile.onShift = ^BOOL(RCWidgetCanvasTile *shifted, NSInteger across, NSInteger down) { return [weakSelf shiftTile:shifted across:across down:down]; };
        UILongPressGestureRecognizer *hold = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(tileHeld:)];
        hold.minimumPressDuration = 0.25;
        [tile addGestureRecognizer:hold];
        [self addSubview:tile];
        [self.tiles addObject:tile];
    }

    if (self.preview) return;
    // The places the layout leaves empty
    for (RCWidgetCellArray *cell in RCWidgetFreeCells(self.cells, self.columns, self.rows)) {
        RCWidgetCanvasPlace *place = [[RCWidgetCanvasPlace alloc] initWithFrame:[self frameForCell:RCWidgetCellFromArray(cell)]];
        place.cell = cell;
        place.radius = [self radiusForWidth:place.bounds.size.width];
        if (self.manual) place.accessibilityValue = [self nameOfCell:RCWidgetCellFromArray(cell)];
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

- (void)placeTapped:(RCWidgetCanvasPlace *)place {
    if (self.onAdd) self.onAdd(place, place.cell);
}

- (void)tileTapped:(RCWidgetCanvasTile *)tile {
    if (!self.dragged && self.onSelect) self.onSelect(tile.chosen ? nil : tile.buttonId);
}

- (BOOL)stepTile:(RCWidgetCanvasTile *)tile by:(NSInteger)step {
    NSInteger from = tile.index, to = from + step;
    if (to < 0 || to >= (NSInteger)self.order.count || !self.onMove) return NO;
    if (![[self cellsForOrder:[self orderByMovingFrom:from to:to]][(NSUInteger)to] count]) return NO; // it wouldn't be shown
    self.onMove(from, to);
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, [NSString stringWithFormat:@"Position %ld of %lu", (long)to + 1, (unsigned long)self.order.count]);
    return YES;
}

- (NSString *)nameOfCell:(RCWidgetCell)cell {
    return [NSString stringWithFormat:@"Column %ld, Row %ld", (long)cell.column + 1, (long)cell.row + 1];
}

- (BOOL)shiftTile:(RCWidgetCanvasTile *)tile across:(NSInteger)across down:(NSInteger)down {
    RCWidgetCell cell = RCWidgetCellFromArray(self.cells[(NSUInteger)tile.index]);
    if (cell.column + across < 0 || cell.row + down < 0) return NO;
    NSArray *after = RCWidgetCellsByMoving(self.cells, tile.index, cell.column + across, cell.row + down, self.columns, self.rows);
    if (!after || [after isEqual:self.cells] || !self.onPlace) return NO;
    NSString *place = [self nameOfCell:RCWidgetCellFromArray(after[(NSUInteger)tile.index])];
    self.onPlace(after);
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, place);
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
            if (self.dragged || (self.tiles.count < 2 && !self.manual)) return;
            self.dragged = tile;
            self.cellsAfterDrop = self.cells;
            self.dragOffset = CGPointMake(tile.center.x - point.x, tile.center.y - point.y);
            if (self.manual) [self addLandingForTile:tile];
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
            if (self.manual) [self placeDraggedTile];
            else [self makeRoomForDraggedTile];
            break;
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled:
        case UIGestureRecognizerStateFailed:
            if (self.dragged != tile) break;
            if (self.manual) [self dropPlacedTile:hold.state == UIGestureRecognizerStateEnded];
            else [self dropDraggedTile:hold.state == UIGestureRecognizerStateEnded];
            break;
        default:
            break;
    }
}

- (void)addLandingForTile:(RCWidgetCanvasTile *)tile {
    UIView *landing = [[UIView alloc] initWithFrame:tile.frame];
    landing.backgroundColor = [[UIColor systemBlueColor] colorWithAlphaComponent:0.18];
    landing.layer.cornerRadius = [self radiusForWidth:tile.bounds.size.width];
    landing.layer.cornerCurve = kCACornerCurveContinuous;
    landing.userInteractionEnabled = NO;
    [self addSubview:landing];
    self.landing = landing;
}

// Shows the buttons as they'd be with the dragged one dropped here
- (void)placeDraggedTile {
    RCWidgetCanvasTile *tile = self.dragged;
    CGRect first = [self frameForCell:(RCWidgetCell){0, 0, 1, 1}];
    CGFloat across = first.size.width + RCWidgetTileSpacing, down = first.size.height + RCWidgetTileSpacing;
    NSInteger column = lround((tile.center.x - tile.bounds.size.width / 2 - first.origin.x) / across);
    NSInteger row = lround((tile.center.y - tile.bounds.size.height / 2 - first.origin.y) / down);
    NSArray *after = RCWidgetCellsByMoving(self.cells, tile.index, column, row, self.columns, self.rows);
    if (after == self.cellsAfterDrop || [after isEqual:self.cellsAfterDrop]) return;
    self.cellsAfterDrop = after;
    if (after) [[[UISelectionFeedbackGenerator alloc] init] selectionChanged];
    [self animate:^{
        for (RCWidgetCanvasTile *other in self.tiles) {
            CGRect frame = [self frameForCell:RCWidgetCellFromArray((after ?: self.cells)[(NSUInteger)other.index])];
            if (other == tile) self.landing.frame = frame;
            else other.frame = frame;
        }
    } completion:nil];
}

- (void)dropPlacedTile:(BOOL)keep {
    RCWidgetCanvasTile *tile = self.dragged;
    NSArray<RCWidgetCellArray *> *after = keep && self.cellsAfterDrop ? self.cellsAfterDrop : self.cells;
    self.dragged = nil;
    [self.landing removeFromSuperview];
    self.landing = nil;
    // Saved right away, which draws the tiles again, as in dropDraggedTile
    if (![after isEqual:self.cells] && self.onPlace) self.onPlace(after);
    RCWidgetCanvasTile *settling = tile;
    for (RCWidgetCanvasTile *drawn in self.tiles) if (drawn.index == tile.index) settling = drawn;
    if (settling != tile) {
        settling.center = tile.center;
        settling.transform = tile.transform;
        [self bringSubviewToFront:settling];
    }
    tile.layer.shadowOpacity = 0.0;
    [self animate:^{
        settling.transform = CGAffineTransformIdentity;
        for (RCWidgetCanvasTile *drawn in self.tiles) drawn.frame = [self frameForCell:RCWidgetCellFromArray(self.cells[(NSUInteger)drawn.index])];
    } completion:nil];
}

- (void)makeRoomForDraggedTile {
    // The position in the order that puts it closest to where it's held
    CGPoint held = self.dragged.center;
    NSInteger from = (NSInteger)[self.order indexOfObject:@(self.dragged.index)], to = from;
    CGFloat closest = CGFLOAT_MAX;
    for (NSInteger i = -1; i < (NSInteger)self.order.count; i++) {
        NSInteger position = i < 0 ? from : i; // where it is now comes first, and stays when another is as close
        RCWidgetCell cell = RCWidgetCellFromArray([self cellsForOrder:[self orderByMovingFrom:from to:position]][(NSUInteger)position]);
        if (!cell.columns) continue;
        CGRect frame = [self frameForCell:cell];
        CGFloat distance = hypot(CGRectGetMidX(frame) - held.x, CGRectGetMidY(frame) - held.y);
        if (distance > closest - 0.5) continue;
        closest = distance;
        to = position;
    }
    if (to != from) [self moveDraggedTileFrom:from to:to];
}

- (void)moveDraggedTileFrom:(NSInteger)from to:(NSInteger)to {
    RCWidgetCanvasTile *tile = self.dragged;
    self.order = [self orderByMovingFrom:from to:to];
    NSArray<RCWidgetCellArray *> *cells = [self cellsForOrder:self.order];
    [[[UISelectionFeedbackGenerator alloc] init] selectionChanged];
    [self animate:^{
        for (RCWidgetCanvasTile *other in self.tiles) {
            if (other == tile) continue;
            RCWidgetCell cell = RCWidgetCellFromArray(cells[[self.order indexOfObject:@(other.index)]]);
            other.alpha = cell.columns ? 1.0 : 0.0;
            if (cell.columns) other.frame = [self frameForCell:cell];
        }
    } completion:nil];
}

- (void)dropDraggedTile:(BOOL)keep {
    RCWidgetCanvasTile *tile = self.dragged;
    NSInteger from = tile.index, to = (NSInteger)[self.order indexOfObject:@(from)];
    if (!keep && to != from) {
        [self moveDraggedTileFrom:to to:from];
        to = from;
    }
    self.dragged = nil;
    // Saved right away, which draws the tiles again; the new one then settles from where this one was let go
    if (to != from && self.onMove) self.onMove(from, to);
    RCWidgetCanvasTile *settling = nil;
    for (RCWidgetCanvasTile *drawn in self.tiles) if (drawn.index == to) settling = drawn;
    if (settling != tile) {
        settling.center = tile.center;
        settling.transform = tile.transform;
        [self bringSubviewToFront:settling];
    }
    tile.layer.shadowOpacity = 0.0;
    CGRect frame = [self frameForCell:RCWidgetCellFromArray(self.cells[(NSUInteger)to])];
    [self animate:^{
        settling.transform = CGAffineTransformIdentity;
        settling.frame = frame;
    } completion:nil];
}

@end
