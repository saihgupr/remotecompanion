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

// One widget
@interface RCControlCenterWidgetPage : UIView
@property (nonatomic, readonly) NSInteger slot;
- (instancetype)initWithSlot:(NSInteger)slot;
- (void)reload;
@end

@implementation RCControlCenterWidgetPage {
    NSDictionary *_settings;
    CGSize _drawnSize;
}

- (instancetype)initWithSlot:(NSInteger)slot {
    self = [super initWithFrame:CGRectZero];
    if (!self) return nil;
    _slot = slot;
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

#pragma mark - The widgets in one place

NSNotificationName const RCControlCenterWidgetShownNotification = @"RCControlCenterWidgetShown";
static const CGFloat RCControlCenterDotSize = 5.0;
static const NSInteger RCControlCenterRounds = 100; // how often the widgets can be gone through in one swipe, either way

// A swipe that starts on a button turns the page
@interface RCControlCenterWidgetPages : UIScrollView
@end

@implementation RCControlCenterWidgetPages
- (BOOL)touchesShouldCancelInContentView:(__unused UIView *)view { return YES; }
@end

@interface RCControlCenterWidgetView () <UIScrollViewDelegate>
@end

@implementation RCControlCenterWidgetView {
    NSInteger _slot;
    NSArray<NSNumber *> *_stack;
    NSInteger _shown; // the number of the widget
    NSInteger _page; // where it is in the scroll view, which goes round: the widgets follow each other again and again
    RCControlCenterWidgetPages *_scroller;
    NSArray<RCControlCenterWidgetPage *> *_pages;
    UIView *_dotBar; // just below the widget, only while the page turns
    NSArray<UIView *> *_dots;
    CGSize _laidOut;
}

- (instancetype)initWithSlot:(NSInteger)slot {
    self = [super initWithFrame:CGRectZero];
    if (!self) return nil;
    _slot = slot;
    // Control Center is dark in light mode too
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    _scroller = [[RCControlCenterWidgetPages alloc] init];
    _scroller.decelerationRate = UIScrollViewDecelerationRateFast;
    _scroller.showsHorizontalScrollIndicator = _scroller.showsVerticalScrollIndicator = NO;
    _scroller.scrollsToTop = NO;
    _scroller.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    _scroller.delegate = self;
    [self addSubview:_scroller];
    _dotBar = [[UIView alloc] init];
    _dotBar.userInteractionEnabled = NO;
    _dotBar.alpha = 0.0;
    [self addSubview:_dotBar];
    [self reload];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(shownChanged:) name:RCControlCenterWidgetShownNotification object:nil];
    return self;
}

- (void)reload {
    NSInteger shown = _slot;
    NSArray<NSNumber *> *stack = RCControlCenterWidgetStack(_slot, &shown);
    if ([stack isEqualToArray:_stack]) {
        for (RCControlCenterWidgetPage *page in _pages) [page reload];
    } else {
        _stack = [stack copy];
        [_pages makeObjectsPerformSelector:@selector(removeFromSuperview)];
        [_dots makeObjectsPerformSelector:@selector(removeFromSuperview)];
        NSMutableArray *pages = [NSMutableArray array], *dots = [NSMutableArray array];
        for (NSNumber *number in stack) {
            RCControlCenterWidgetPage *page = [[RCControlCenterWidgetPage alloc] initWithSlot:number.integerValue];
            [_scroller addSubview:page];
            [pages addObject:page];
            if (stack.count < 2) continue;
            UIView *dot = [[UIView alloc] init];
            dot.backgroundColor = [UIColor whiteColor];
            dot.layer.cornerRadius = RCControlCenterDotSize / 2;
            [_dotBar addSubview:dot];
            [dots addObject:dot];
        }
        _pages = pages;
        _dots = dots;
        _scroller.scrollEnabled = stack.count > 1;
        _laidOut = CGSizeZero;
        [self setNeedsLayout];
    }
    if (!_scroller.isTracking && !_scroller.isDecelerating) [self show:shown animated:NO];
}

- (void)shownChanged:(NSNotification *)notification {
    if ([notification.object integerValue] == _slot) [self show:[notification.userInfo[@"widget"] integerValue] animated:self.window && !UIAccessibilityIsReduceMotionEnabled()];
}

- (NSInteger)firstPage {
    return _pages.count > 1 ? (NSInteger)_pages.count * RCControlCenterRounds : 0;
}

- (void)show:(NSInteger)number animated:(BOOL)animated {
    NSUInteger index = [_stack indexOfObject:@(number)];
    if (index == NSNotFound) return;
    NSInteger count = (NSInteger)_stack.count, before = _page % count;
    _shown = number;
    [self updateDots];
    if (animated) { // the short way round, and on to the next one with two
        NSInteger steps = ((NSInteger)index - before + count) % count;
        _page += steps * 2 > count ? steps - count : steps;
        [self showDots];
        [self hideDotsSoon];
    } else {
        _page = [self firstPage] + (NSInteger)index;
    }
    [_scroller setContentOffset:CGPointMake(_page * _scroller.bounds.size.width, 0) animated:animated];
    [self placePages];
}

// The one or two that can be seen. The others wait out of sight.
- (void)placePages {
    CGSize size = _scroller.bounds.size;
    NSInteger count = (NSInteger)_pages.count;
    if (size.width <= 0 || !count) return;
    NSInteger left = (NSInteger)floor(_scroller.contentOffset.x / size.width);
    BOOL between = _scroller.contentOffset.x > left * size.width;
    [_pages enumerateObjectsUsingBlock:^(RCControlCenterWidgetPage *page, NSUInteger i, __unused BOOL *stop) {
        NSInteger place = ((NSInteger)i - left % count + count) % count; // how far right of the left one
        page.hidden = place > (between ? 1 : 0);
        page.frame = CGRectMake(size.width * (left + place), 0, size.width, size.height);
    }];
}

- (void)scrollViewDidScroll:(__unused UIScrollView *)scrollView {
    [self placePages];
}

// Back to the middle, where there's room both ways
- (void)scrollViewDidEndScrollingAnimation:(__unused UIScrollView *)scrollView {
    [self show:_shown animated:NO];
}

- (void)showDots {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(hideDots) object:nil];
    if (_dots.count) [UIView animateWithDuration:0.15 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{ self->_dotBar.alpha = 1.0; } completion:nil];
}

- (void)hideDotsSoon {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(hideDots) object:nil];
    [self performSelector:@selector(hideDots) withObject:nil afterDelay:0.8 inModes:@[NSRunLoopCommonModes]];
}

- (void)hideDots {
    [UIView animateWithDuration:0.3 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{ self->_dotBar.alpha = 0.0; } completion:nil];
}

- (void)updateDots {
    [_dots enumerateObjectsUsingBlock:^(UIView *dot, NSUInteger i, __unused BOOL *stop) { dot.alpha = self->_stack[i].integerValue == self->_shown ? 0.9 : 0.3; }];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    if (CGSizeEqualToSize(size, _laidOut)) return;
    _laidOut = size;
    _scroller.frame = self.bounds;
    _scroller.contentSize = CGSizeMake(size.width * ([self firstPage] * 2 + (_pages.count == 1)), size.height);
    // In the space between this widget and the next, which is about 15 points high
    CGFloat step = RCControlCenterDotSize * 2, width = step * _dots.count - RCControlCenterDotSize;
    _dotBar.frame = CGRectMake(round((size.width - width) / 2), size.height + 5.0, width, RCControlCenterDotSize);
    [_dots enumerateObjectsUsingBlock:^(UIView *dot, NSUInteger i, __unused BOOL *stop) { dot.frame = CGRectMake(step * i, 0, RCControlCenterDotSize, RCControlCenterDotSize); }];
    [self show:_shown animated:NO];
}

// The page that's mostly in sight, also when the last swipe hasn't come to rest yet
- (void)scrollViewWillBeginDragging:(__unused UIScrollView *)scrollView {
    [self showDots];
    if (_scroller.bounds.size.width > 0) _page = lround(_scroller.contentOffset.x / _scroller.bounds.size.width);
}

// One page for each swipe, also a short one. It counts as soon as it's let go.
- (void)scrollViewWillEndDragging:(__unused UIScrollView *)scrollView withVelocity:(CGPoint)velocity targetContentOffset:(inout CGPoint *)target {
    CGFloat width = _scroller.bounds.size.width, moved = _scroller.contentOffset.x - _page * width;
    if (width <= 0 || !_stack.count) return;
    NSInteger step = fabs(moved) > width * 0.2 ? (moved > 0 ? 1 : -1) : 0;
    // A flick may end before anything moved. One the other way at the end goes back.
    if (fabs(velocity.x) > 0.2) step = velocity.x > 0 ? (moved > -1.0 ? 1 : 0) : (moved < 1.0 ? -1 : 0);
    _page = MAX(0, _page + step);
    target->x = _page * width;
    NSInteger number = _stack[(NSUInteger)_page % _stack.count].integerValue;
    if (number == _shown) return;
    _shown = number;
    [self updateDots];
    RCControlCenterWidgetShown(_slot, number);
}

- (void)scrollViewDidEndDecelerating:(__unused UIScrollView *)scrollView {
    [self show:_shown animated:NO];
}

- (void)scrollViewDidEndDragging:(__unused UIScrollView *)scrollView willDecelerate:(BOOL)decelerate {
    [self hideDotsSoon];
    if (!decelerate) [self show:_shown animated:NO];
}

@end
