#import "RCControlCenterWidget.h"
#import "RCWidgetStore.h"
#import "RCWidgetTile.h"

@interface RCControlCenterWidgetTile : RCWidgetTile
@property (nonatomic, assign) BOOL tapEffect;
@end

@implementation RCControlCenterWidgetTile

- (instancetype)initWithButton:(NSDictionary *)btn ofSlot:(NSDictionary *)slot size:(NSInteger)size tileSize:(CGSize)tileSize {
    self = [super initWithButton:btn ofSlot:slot size:size tileSize:tileSize];
    if (!self) return nil;
    _tapEffect = [slot[@"tapEffect"] boolValue];
    self.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.1];
    return self;
}

- (void)setHighlighted:(BOOL)highlighted {
    BOOL changed = highlighted != self.highlighted;
    [super setHighlighted:highlighted];
    if (!changed || !self.tapEffect) return;
    [UIView animateWithDuration:highlighted ? 0.09 : 0.22 delay:0
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:^{
        self.backgroundColor = [UIColor colorWithWhite:1.0 alpha:highlighted ? 0.28 : 0.1];
        if (!UIAccessibilityIsReduceMotionEnabled()) self.transform = highlighted ? CGAffineTransformMakeScale(0.93, 0.93) : CGAffineTransformIdentity;
    } completion:nil];
}

@end

@implementation RCControlCenterWidgetView {
    NSInteger _slot;
    NSDictionary *_settings;
    CGSize _drawnSize;
}

- (instancetype)initWithSlot:(NSInteger)slot {
    self = [super initWithFrame:CGRectZero];
    if (!self) return nil;
    _slot = slot;
    // Control Center is dark in light mode too
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    [self reload];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(valuesChanged) name:RCWidgetValuesDarwinNotification object:nil];
    return self;
}

- (void)valuesChanged {
    [self showSettings:RCControlCenterWidgetSettings(_slot, NO)];
}

- (void)reload {
    [self showSettings:RCControlCenterWidgetSettings(_slot, YES)];
}

- (void)showSettings:(NSDictionary *)settings {
    if (_settings == settings || [_settings isEqualToDictionary:settings]) return;
    _settings = [settings copy];
    _drawnSize = CGSizeZero;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize card = self.bounds.size;
    if (card.width < 60.0 || card.height < 40.0 || CGSizeEqualToSize(card, _drawnSize)) return;
    _drawnSize = card;
    [self draw];
}

- (void)draw {
    [self.subviews makeObjectsPerformSelector:@selector(removeFromSuperview)];
    CGSize card = self.bounds.size;
    // While its size changes, Control Center keeps the old shape for a moment: go by the shape itself
    NSInteger size = card.width < card.height * 1.5 ? (card.width < 220.0 ? 0 : 2) : (card.width < card.height * 3.0 ? 1 : RCWidgetSizeRow);
    NSArray<NSDictionary *> *buttons = _settings[@"buttons"];
    if (buttons.count == 0) {
        UILabel *label = [[UILabel alloc] initWithFrame:CGRectInset(self.bounds, 12, 12)];
        label.text = @"No Buttons";
        label.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
        label.textColor = [UIColor secondaryLabelColor];
        label.textAlignment = NSTextAlignmentCenter;
        [self addSubview:label];
        return;
    }
    NSString *title = [_settings[@"title"] description];
    BOOL header = size != 0 && size != RCWidgetSizeRow && [_settings[@"showHeader"] boolValue] && title.length > 0;
    if (header) {
        UIView *head = [[UIView alloc] initWithFrame:CGRectMake(12, 12, card.width - 24, RCWidgetHeaderHeight)];
        [RCWidgetTile addTitle:title toHeader:head];
        [self addSubview:head];
    }
    NSInteger columns = [RCWidgetStore columnsInSlot:_settings size:size], rows = [RCWidgetStore rowsInSlot:_settings size:size count:(NSInteger)buttons.count];
    NSArray<RCWidgetCellArray *> *cells = [RCWidgetStore cellsInSlot:_settings size:size];
    for (NSUInteger i = 0; i < buttons.count; i++) {
        RCWidgetCell cell = RCWidgetCellFromArray(cells[i]);
        if (!cell.columns) continue;
        CGRect frame = [RCWidgetTile frameForCell:cell columns:columns rows:rows header:header size:size inCard:card];
        RCControlCenterWidgetTile *tile = [[RCControlCenterWidgetTile alloc] initWithButton:buttons[i] ofSlot:_settings size:size tileSize:frame.size];
        tile.frame = frame;
        [tile addTarget:self action:@selector(tileTapped:) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:tile];
    }
}

- (void)tileTapped:(RCWidgetTile *)tile {
    RCControlCenterWidgetTapped(_slot, tile.buttonId);
}

@end
