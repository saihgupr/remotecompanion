#import "RCWidgetStripCell.h"
#import "RCWidgetStore.h"
#import "RCWidgetTile.h"
#import "RCWidgetCanvasView.h"
#import "RCConfigManager.h"

static const NSInteger RCWidgetStripPlaces = 4;
static const CGFloat RCWidgetStripPadding = 10.0;
static const CGFloat RCWidgetStripTileHeight = 66.0;

@implementation RCWidgetStripCell {
    UILabel *_nameLabel;
    UILabel *_countLabel;
    UIImageView *_mark;
    UIScrollView *_strip;
    NSArray<NSLayoutConstraint *> *_stripConstraints;
    UIView *_card; // instead of the strip, with a size
    RCWidgetCanvasView *_canvas;
    NSDictionary<NSString *, id> *_shown;
    CGFloat _shownWidth;
}

- (instancetype)init {
    self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    if (!self) return nil;
    self.selectionStyle = UITableViewCellSelectionStyleNone; // a selected cell takes the color out of what's in it
    _nameLabel = [[UILabel alloc] init];
    _nameLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    _nameLabel.textColor = [UIColor labelColor];
    _countLabel = [[UILabel alloc] init];
    _countLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    _countLabel.textColor = [UIColor secondaryLabelColor];
    _mark = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightSemibold]]];
    _mark.tintColor = [UIColor tertiaryLabelColor];
    for (UIView *view in @[_countLabel, _mark]) {
        [view setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [view setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    }
    for (UILabel *label in @[_nameLabel, _countLabel]) label.adjustsFontForContentSizeCategory = YES;
    UIStackView *top = [[UIStackView alloc] initWithArrangedSubviews:@[_nameLabel, _countLabel, _mark]];
    top.alignment = UIStackViewAlignmentCenter;
    top.spacing = 8.0;
    top.translatesAutoresizingMaskIntoConstraints = NO;
    [self.contentView addSubview:top];

    _strip = [[UIScrollView alloc] init];
    _strip.showsHorizontalScrollIndicator = NO;
    _strip.scrollsToTop = NO;
    _strip.layer.cornerRadius = 22.0;
    _strip.layer.cornerCurve = kCACornerCurveContinuous;
    _strip.layer.borderWidth = 0.5;
    _strip.translatesAutoresizingMaskIntoConstraints = NO;
    [_strip addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(stripTapped)]];
    [self.contentView addSubview:_strip];

    UIView *content = self.contentView;
    NSLayoutConstraint *bottom = [_strip.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-14];
    bottom.priority = UILayoutPriorityRequired - 1; // the row's height is rounded
    [NSLayoutConstraint activateConstraints:@[
        [top.topAnchor constraintEqualToAnchor:content.topAnchor constant:12],
        [top.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:16],
        [top.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-16],
    ]];
    _stripConstraints = @[
        [_strip.topAnchor constraintEqualToAnchor:top.bottomAnchor constant:10],
        [_strip.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:16],
        [_strip.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-16],
        [_strip.heightAnchor constraintEqualToConstant:RCWidgetStripTileHeight + RCWidgetStripPadding * 2],
        bottom,
    ];
    [NSLayoutConstraint activateConstraints:_stripConstraints];
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    return self;
}

- (void)setChoice:(BOOL)choice chosen:(BOOL)chosen {
    _mark.image = [UIImage systemImageNamed:choice ? @"checkmark" : @"chevron.right" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:choice ? 15 : 13 weight:UIImageSymbolWeightSemibold]];
    _mark.tintColor = choice ? [UIColor systemBlueColor] : [UIColor tertiaryLabelColor];
    _mark.hidden = choice && !chosen;
    self.accessibilityTraits = UIAccessibilityTraitButton | (chosen ? UIAccessibilityTraitSelected : 0);
}

- (void)stripTapped {
    if (self.onTap) self.onTap();
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self.contentView layoutIfNeeded]; // the strip's width
    if (_card) {
        CGFloat scale = _card.bounds.size.width / _canvas.bounds.size.width;
        _canvas.transform = CGAffineTransformMakeScale(scale, scale);
        _canvas.center = CGPointMake(CGRectGetMidX(_card.bounds), CGRectGetMidY(_card.bounds));
        return;
    }
    if (_strip.bounds.size.width != _shownWidth) [self drawButtons];
}

- (void)setHighlighted:(BOOL)highlighted animated:(BOOL)animated {
    [super setHighlighted:highlighted animated:animated];
    self.contentView.alpha = highlighted ? 0.5 : 1.0;
}

- (void)showSlot:(NSDictionary<NSString *, id> *)slotDict values:(NSDictionary<NSString *, NSString *> *)values {
    self.slot = [slotDict[@"slot"] integerValue];
    NSString *title = [slotDict[@"title"] description];
    NSUInteger count = [slotDict[@"buttons"] count];
    _nameLabel.text = title.length ? title : [RCWidgetStore defaultTitleForSlot:self.slot];
    _countLabel.text = self.detail ?: count == 1 ? @"1 item" : [NSString stringWithFormat:@"%lu items", (unsigned long)count];
    self.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", _nameLabel.text, _countLabel.text];
    _shown = [RCWidgetStore slot:slotDict withValues:values];
    if (self.size) [self drawCard];
    else [self drawButtons];
}

// As large as on the Home Screen, or as fits
- (void)drawCard {
    NSInteger size = self.size.integerValue;
    if (!_card) {
        CGSize full = [RCWidgetCanvasView cardSizeForSize:size];
        [NSLayoutConstraint deactivateConstraints:_stripConstraints];
        _strip.hidden = YES;
        _card = [[UIView alloc] init];
        _card.userInteractionEnabled = NO;
        _card.translatesAutoresizingMaskIntoConstraints = NO;
        [self.contentView addSubview:_card];
        _canvas = [[RCWidgetCanvasView alloc] initWithFrame:CGRectMake(0, 0, full.width, full.height)];
        _canvas.preview = YES;
        [_card addSubview:_canvas];
        NSLayoutConstraint *width = [_card.widthAnchor constraintEqualToConstant:full.width];
        width.priority = UILayoutPriorityDefaultHigh;
        NSLayoutConstraint *bottom = [_card.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-14];
        bottom.priority = UILayoutPriorityRequired - 1;
        [NSLayoutConstraint activateConstraints:@[
            [_card.topAnchor constraintEqualToAnchor:_nameLabel.superview.bottomAnchor constant:10],
            [_card.centerXAnchor constraintEqualToAnchor:self.contentView.centerXAnchor],
            [_card.widthAnchor constraintLessThanOrEqualToAnchor:self.contentView.widthAnchor constant:-32],
            [_card.heightAnchor constraintEqualToAnchor:_card.widthAnchor multiplier:full.height / full.width],
            width, bottom,
        ]];
    }
    [_canvas showSlot:_shown size:size selectedId:nil];
}

// Four fill the strip. With more, the next one shows in part, to say that there are more.
- (void)drawButtons {
    CGFloat width = _shownWidth = _strip.bounds.size.width;
    if (width <= 0) return;
    [_strip.subviews makeObjectsPerformSelector:@selector(removeFromSuperview)];
    RCConfigManager *cm = [RCConfigManager sharedManager];
    BOOL light = self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleLight;
    _strip.backgroundColor = [cm tweakColorForKey:@"mainBackground" defaultVal:0.09];
    _strip.layer.borderColor = [[UIColor separatorColor] resolvedColorWithTraitCollection:self.traitCollection].CGColor;

    NSArray<NSDictionary *> *buttons = _shown[@"buttons"];
    NSInteger count = (NSInteger)buttons.count, places = MAX(count, RCWidgetStripPlaces);
    CGFloat side = count > RCWidgetStripPlaces
        ? (width - RCWidgetStripPadding - RCWidgetTileSpacing * RCWidgetStripPlaces) / (RCWidgetStripPlaces + 0.4)
        : (width - RCWidgetStripPadding * 2 - RCWidgetTileSpacing * (RCWidgetStripPlaces - 1)) / RCWidgetStripPlaces;
    CGSize size = CGSizeMake(MIN(side, 84.0), RCWidgetStripTileHeight); // a wider one is laid out for a line of text
    for (NSInteger i = 0; i < places; i++) {
        UIView *tile;
        if (i < count) {
            tile = [[RCWidgetTile alloc] initWithButton:buttons[(NSUInteger)i] ofSlot:_shown size:1 tileSize:size];
            tile.backgroundColor = [cm tweakColorForKey:@"blockBackground" defaultVal:0.12];
            tile.layer.borderColor = (light ? [UIColor colorWithWhite:0.0 alpha:0.065] : [UIColor colorWithWhite:1.0 alpha:0.085]).CGColor;
            tile.layer.borderWidth = 0.75;
        } else {
            tile = [[UIView alloc] init];
            tile.backgroundColor = [UIColor quaternarySystemFillColor];
            tile.layer.cornerRadius = RCWidgetTileRadius;
            tile.layer.cornerCurve = kCACornerCurveContinuous;
        }
        tile.userInteractionEnabled = NO;
        tile.frame = CGRectMake(RCWidgetStripPadding + i * (size.width + RCWidgetTileSpacing), RCWidgetStripPadding, size.width, size.height);
        [_strip addSubview:tile];
    }
    _strip.contentSize = CGSizeMake(RCWidgetStripPadding * 2 + places * (size.width + RCWidgetTileSpacing) - RCWidgetTileSpacing, _strip.bounds.size.height);
    _strip.scrollEnabled = _strip.contentSize.width > width + 1.0; // otherwise a swipe on it is the row's
}

@end
