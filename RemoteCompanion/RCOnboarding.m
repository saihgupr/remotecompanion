#import "RCOnboarding.h"
#import "RCConfigManager.h"
#import "RCTriggerIcons.h"

static NSString *const kRCOnboardingCompletedKey = @"RCOnboardingCompleted";

@interface RCOnboarding ()
+ (void)markCompleted;
@end

typedef NS_ENUM(NSInteger, RCOnboardingKind) {
    RCOnboardingKindWelcome = 0,
    RCOnboardingKindTriggers,
    RCOnboardingKindActions,
    RCOnboardingKindPower,
    RCOnboardingKindAnywhere,
};

static NSArray<NSDictionary *> *RCOnboardingSlides(void) {
    return @[
        @{ @"kind": @(RCOnboardingKindWelcome), @"eyebrow": @"WELCOME",
           @"title": @"RemoteCompanion",
           @"body": @"Make your iPhone's buttons, gestures and more do what you want." },
        @{ @"kind": @(RCOnboardingKindTriggers), @"eyebrow": @"HOW IT WORKS",
           @"title": @"Triggers",
           @"body": @"Buttons, gestures, apps, places and times can each start something." },
        @{ @"kind": @(RCOnboardingKindActions), @"eyebrow": @"HOW IT WORKS",
           @"title": @"Actions",
           @"body": @"Each trigger runs a list of actions, from media and settings to scripts." },
        @{ @"kind": @(RCOnboardingKindPower), @"eyebrow": @"GO FURTHER",
           @"title": @"Go Further",
           @"body": @"Rules, Add-ons, Shortcuts and Home Assistant plug in as actions and triggers." },
        @{ @"kind": @(RCOnboardingKindAnywhere), @"eyebrow": @"ANYWHERE",
           @"title": @"Control From Anywhere",
           @"body": @"Set everything up from a computer on the same Wi-Fi, or from a terminal with rc." },
    ];
}

#pragma mark - Shared look

static UIFont *RCOnboardingRoundedFont(CGFloat size, UIFontWeight weight) {
    UIFont *font = [UIFont systemFontOfSize:size weight:weight];
    UIFontDescriptor *descriptor = [font.fontDescriptor fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded];
    return descriptor ? [UIFont fontWithDescriptor:descriptor size:size] : font;
}

static UIImage *RCOnboardingSymbol(NSArray<NSString *> *names) {
    for (NSString *name in names) {
        UIImage *image = [UIImage systemImageNamed:name];
        if (image) return image;
    }
    return [UIImage systemImageNamed:@"star.fill"];
}

// The app's own theme colors, which already answer light and dark (and the user's color tweaks)
static UIColor *RCOnboardingBackground(void) {
    return [[RCConfigManager sharedManager] tweakColorForKey:@"settingsBackground" defaultVal:0.09];
}

static UIColor *RCOnboardingCardColor(void) {
    return [[RCConfigManager sharedManager] tweakColorForKey:@"blockBackground" defaultVal:0.12];
}

static UIColor *RCOnboardingDividerColor(void) {
    return [[RCConfigManager sharedManager] tweakColorForKey:@"borders" defaultVal:0.14];
}

static void RCOnboardingTap(void) {
    UIImpactFeedbackGenerator *haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [haptic impactOccurred];
}

static void RCOnboardingShadow(UIView *view, CGFloat opacity) {
    view.layer.shadowColor = [UIColor blackColor].CGColor;
    view.layer.shadowOpacity = opacity;
    view.layer.shadowOffset = CGSizeMake(0, 6);
    view.layer.shadowRadius = 14;
}

#pragma mark - Glow

// A soft radial halo behind a hero, so it has depth instead of sitting flat on the background
@interface RCOnboardingGlowView : UIView
@end

@implementation RCOnboardingGlowView

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.userInteractionEnabled = NO;
        self.backgroundColor = [UIColor clearColor];
        CAGradientLayer *glow = [CAGradientLayer layer];
        glow.type = kCAGradientLayerRadial;
        glow.startPoint = CGPointMake(0.5, 0.5);
        glow.endPoint = CGPointMake(1.0, 1.0);
        UIColor *blue = [UIColor systemBlueColor];
        glow.colors = @[(id)[blue colorWithAlphaComponent:0.26].CGColor, (id)[blue colorWithAlphaComponent:0.0].CGColor];
        [self.layer addSublayer:glow];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.layer.sublayers.firstObject.frame = self.bounds;
}

@end

#pragma mark - Tile

// A rounded tile the user can tap, holding one icon. Chosen, it lifts and takes a blue outline.
// The outline is a view behind the body rather than a layer border, so it follows an appearance
// change along with everything else.
@interface RCOnboardingTile : UIControl
- (instancetype)initWithImage:(UIImage *)image color:(UIColor *)color;
- (void)setChosen:(BOOL)chosen animated:(BOOL)animated;
@end

@implementation RCOnboardingTile {
    UIView *_body;
    BOOL _chosen;
}

- (instancetype)initWithImage:(UIImage *)image color:(UIColor *)color {
    if ((self = [super initWithFrame:CGRectZero])) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.backgroundColor = [UIColor clearColor];
        self.layer.cornerRadius = 20;
        self.layer.cornerCurve = kCACornerCurveContinuous;

        _body = [[UIView alloc] init];
        _body.translatesAutoresizingMaskIntoConstraints = NO;
        _body.userInteractionEnabled = NO;
        _body.backgroundColor = RCOnboardingCardColor();
        _body.layer.cornerRadius = 18;
        _body.layer.cornerCurve = kCACornerCurveContinuous;
        RCOnboardingShadow(_body, 0.10);
        [self addSubview:_body];

        UIImageView *icon = [[UIImageView alloc] initWithImage:image];
        icon.tintColor = color;
        icon.contentMode = UIViewContentModeCenter;
        icon.translatesAutoresizingMaskIntoConstraints = NO;
        icon.userInteractionEnabled = NO;
        [_body addSubview:icon];

        [NSLayoutConstraint activateConstraints:@[
            [_body.topAnchor constraintEqualToAnchor:self.topAnchor constant:2],
            [_body.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:2],
            [_body.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-2],
            [_body.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-2],
            [icon.centerXAnchor constraintEqualToAnchor:_body.centerXAnchor],
            [icon.centerYAnchor constraintEqualToAnchor:_body.centerYAnchor],
        ]];

        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;
    }
    return self;
}

- (void)setChosen:(BOOL)chosen animated:(BOOL)animated {
    _chosen = chosen;
    void (^apply)(void) = ^{
        self.backgroundColor = chosen ? [UIColor systemBlueColor] : [UIColor clearColor];
        self.transform = chosen ? CGAffineTransformMakeScale(1.04, 1.04) : CGAffineTransformIdentity;
    };
    if (!animated || UIAccessibilityIsReduceMotionEnabled()) { apply(); return; }
    [UIView animateWithDuration:0.24 delay:0 usingSpringWithDamping:0.8 initialSpringVelocity:0
                        options:UIViewAnimationOptionAllowUserInteraction animations:apply completion:nil];
}

@end

#pragma mark - Slide

@interface RCOnboardingSlideView : UIView
- (instancetype)initWithSlide:(NSDictionary *)slide;
- (void)playIntro;
@end

@implementation RCOnboardingSlideView {
    NSArray<UIView *> *_introViews;
    void (^_playDemo)(void);
    BOOL _introPlayed;

    // Triggers and Go Further: the tiles and the caption that names the chosen one
    NSArray<RCOnboardingTile *> *_tiles;
    NSArray<NSString *> *_tileCaptions;
    UILabel *_caption;

    // Actions: the rows currently in the sequence
    UIStackView *_actionRows;
    NSMutableArray<NSDictionary *> *_shownActions;
    NSArray<NSDictionary *> *_actionPool;

    // Anywhere: the typed command and the lines it reveals
    UILabel *_commandLine;
    NSArray<UILabel *> *_outputLines;
}

- (instancetype)initWithSlide:(NSDictionary *)slide {
    if ((self = [super initWithFrame:CGRectZero])) {
        self.backgroundColor = [UIColor clearColor];
        self.translatesAutoresizingMaskIntoConstraints = NO;

        UIView *hero = [self heroForKind:[slide[@"kind"] integerValue]];

        UILabel *eyebrow = [[UILabel alloc] init];
        eyebrow.attributedText = [[NSAttributedString alloc] initWithString:slide[@"eyebrow"] attributes:@{
            NSFontAttributeName: [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold],
            NSForegroundColorAttributeName: [UIColor systemBlueColor],
            NSKernAttributeName: @1.4,
        }];
        eyebrow.textAlignment = NSTextAlignmentCenter;

        UILabel *title = [[UILabel alloc] init];
        title.text = slide[@"title"];
        title.font = RCOnboardingRoundedFont(34, UIFontWeightBold);
        title.textColor = [UIColor labelColor];
        title.textAlignment = NSTextAlignmentCenter;
        title.numberOfLines = 0;
        title.adjustsFontForContentSizeCategory = YES;
        title.accessibilityTraits = UIAccessibilityTraitHeader;

        UILabel *body = [[UILabel alloc] init];
        body.text = slide[@"body"];
        body.font = [UIFont systemFontOfSize:16];
        body.textColor = [UIColor secondaryLabelColor];
        body.textAlignment = NSTextAlignmentCenter;
        body.numberOfLines = 0;
        body.adjustsFontForContentSizeCategory = YES;

        UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[hero, eyebrow, title, body]];
        stack.axis = UILayoutConstraintAxisVertical;
        stack.alignment = UIStackViewAlignmentFill;
        stack.spacing = 12;
        stack.translatesAutoresizingMaskIntoConstraints = NO;
        [stack setCustomSpacing:38 afterView:hero];
        [stack setCustomSpacing:14 afterView:eyebrow];
        [stack setCustomSpacing:10 afterView:title];
        [self addSubview:stack];

        UILayoutGuide *safe = self.safeAreaLayoutGuide;
        // Fills the width on a phone, and stops at 520 in the middle of a wider screen
        NSLayoutConstraint *fill = [stack.widthAnchor constraintEqualToAnchor:safe.widthAnchor constant:-56];
        fill.priority = UILayoutPriorityDefaultHigh;
        [NSLayoutConstraint activateConstraints:@[
            [stack.centerXAnchor constraintEqualToAnchor:safe.centerXAnchor],
            [stack.centerYAnchor constraintEqualToAnchor:safe.centerYAnchor constant:-10],
            [stack.widthAnchor constraintLessThanOrEqualToConstant:520],
            fill,
        ]];

        _introViews = @[hero, eyebrow, title, body];
        if (!UIAccessibilityIsReduceMotionEnabled()) {
            for (UIView *view in _introViews) {
                view.alpha = 0;
                view.transform = CGAffineTransformMakeTranslation(0, 12);
            }
        }
    }
    return self;
}

#pragma mark Heroes

- (UIView *)heroForKind:(NSInteger)kind {
    switch (kind) {
        case RCOnboardingKindTriggers: return [self triggersHero];
        case RCOnboardingKindActions:  return [self actionsHero];
        case RCOnboardingKindPower:    return [self powerHero];
        case RCOnboardingKindAnywhere: return [self anywhereHero];
        default:                       return [self welcomeHero];
    }
}

// Centers its content and keeps it at most 340 wide, so a hero never outgrows a phone
- (UIView *)containerWithContent:(UIView *)content {
    UIView *container = [[UIView alloc] init];
    container.translatesAutoresizingMaskIntoConstraints = NO;
    content.translatesAutoresizingMaskIntoConstraints = NO;
    [container addSubview:content];
    NSLayoutConstraint *fill = [content.widthAnchor constraintEqualToAnchor:container.widthAnchor];
    fill.priority = UILayoutPriorityDefaultHigh;
    [NSLayoutConstraint activateConstraints:@[
        [content.topAnchor constraintEqualToAnchor:container.topAnchor],
        [content.bottomAnchor constraintEqualToAnchor:container.bottomAnchor],
        [content.centerXAnchor constraintEqualToAnchor:container.centerXAnchor],
        [content.widthAnchor constraintLessThanOrEqualToConstant:340],
        fill,
    ]];
    return container;
}

- (UIView *)cardView {
    UIView *card = [[UIView alloc] init];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.backgroundColor = RCOnboardingCardColor();
    card.layer.cornerRadius = 20;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    RCOnboardingShadow(card, 0.10);
    return card;
}

- (UILabel *)captionLabel {
    UILabel *caption = [[UILabel alloc] init];
    caption.font = [UIFont systemFontOfSize:15];
    caption.textColor = [UIColor secondaryLabelColor];
    caption.textAlignment = NSTextAlignmentCenter;
    caption.numberOfLines = 0;
    return caption;
}

- (UIView *)welcomeHero {
    RCOnboardingGlowView *glow = [[RCOnboardingGlowView alloc] initWithFrame:CGRectZero];
    glow.translatesAutoresizingMaskIntoConstraints = NO;

    // The shadow sits on the outer view, because a view that clips its subviews clips its
    // shadow as well
    UIView *tile = [[UIView alloc] init];
    tile.translatesAutoresizingMaskIntoConstraints = NO;
    tile.layer.cornerRadius = 26;
    tile.layer.cornerCurve = kCACornerCurveContinuous;
    RCOnboardingShadow(tile, 0.18);
    tile.layer.shadowOffset = CGSizeMake(0, 10);
    tile.layer.shadowRadius = 20;

    UIImageView *image = [[UIImageView alloc] initWithImage:[UIImage imageNamed:@"AppIconMain"]];
    if (!image.image) {
        image.image = RCOnboardingSymbol(@[@"hand.tap.fill"]);
        image.tintColor = [UIColor systemBlueColor];
        image.contentMode = UIViewContentModeCenter;
        image.preferredSymbolConfiguration = [UIImageSymbolConfiguration configurationWithPointSize:44 weight:UIImageSymbolWeightRegular];
    } else {
        image.contentMode = UIViewContentModeScaleAspectFill;
    }
    image.translatesAutoresizingMaskIntoConstraints = NO;
    image.layer.cornerRadius = 26;
    image.layer.cornerCurve = kCACornerCurveContinuous;
    image.clipsToBounds = YES;
    [tile addSubview:image];

    UIView *container = [[UIView alloc] init];
    container.translatesAutoresizingMaskIntoConstraints = NO;
    [container addSubview:glow];
    [container addSubview:tile];
    [NSLayoutConstraint activateConstraints:@[
        [tile.centerXAnchor constraintEqualToAnchor:container.centerXAnchor],
        [tile.centerYAnchor constraintEqualToAnchor:container.centerYAnchor],
        [tile.widthAnchor constraintEqualToConstant:112],
        [tile.heightAnchor constraintEqualToConstant:112],
        [image.topAnchor constraintEqualToAnchor:tile.topAnchor],
        [image.leadingAnchor constraintEqualToAnchor:tile.leadingAnchor],
        [image.trailingAnchor constraintEqualToAnchor:tile.trailingAnchor],
        [image.bottomAnchor constraintEqualToAnchor:tile.bottomAnchor],
        [glow.centerXAnchor constraintEqualToAnchor:container.centerXAnchor],
        [glow.centerYAnchor constraintEqualToAnchor:container.centerYAnchor],
        [glow.widthAnchor constraintEqualToConstant:300],
        [glow.heightAnchor constraintEqualToConstant:300],
        [container.heightAnchor constraintEqualToConstant:220],
    ]];
    return container;
}

- (UIView *)triggersHero {
    NSArray<NSString *> *keys = @[@"volume_both_press", @"trigger_statusbar_double_tap", @"volume_up_then_down", @"power_double_tap"];
    NSArray<UIColor *> *colors = @[[UIColor systemBlueColor], [UIColor systemOrangeColor], [UIColor systemGreenColor], [UIColor systemIndigoColor]];
    _tileCaptions = @[@"Press both volume buttons together",
                      @"Double-tap the status bar",
                      @"Volume Up, then Volume Down",
                      @"Double-press Power"];

    NSMutableArray<RCOnboardingTile *> *tiles = [NSMutableArray array];
    UIStackView *row = [[UIStackView alloc] init];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.distribution = UIStackViewDistributionFillEqually;
    row.spacing = 12;
    for (NSUInteger i = 0; i < keys.count; i++) {
        UIImage *icon = RCTriggerIconImage(keys[i], 34) ?: RCOnboardingSymbol(@[@"hand.tap.fill"]);
        RCOnboardingTile *tile = [[RCOnboardingTile alloc] initWithImage:icon color:colors[i]];
        tile.accessibilityLabel = _tileCaptions[i];
        tile.tag = (NSInteger)i;
        [tile addTarget:self action:@selector(triggerTileTapped:) forControlEvents:UIControlEventTouchUpInside];
        [tile.heightAnchor constraintEqualToAnchor:tile.widthAnchor].active = YES;
        [row addArrangedSubview:tile];
        [tiles addObject:tile];
    }
    _tiles = tiles;
    _caption = [self captionLabel];

    UIStackView *column = [[UIStackView alloc] initWithArrangedSubviews:@[row, _caption]];
    column.axis = UILayoutConstraintAxisVertical;
    column.alignment = UIStackViewAlignmentFill;
    column.spacing = 18;

    [self chooseTileAtIndex:1 animated:NO];
    return [self containerWithContent:column];
}

- (void)triggerTileTapped:(RCOnboardingTile *)tile {
    RCOnboardingTap();
    [self chooseTileAtIndex:tile.tag animated:YES];
}

- (void)chooseTileAtIndex:(NSInteger)index animated:(BOOL)animated {
    if (index < 0 || index >= (NSInteger)_tiles.count) return;
    for (NSUInteger i = 0; i < _tiles.count; i++) {
        BOOL chosen = (i == (NSUInteger)index);
        [_tiles[i] setChosen:chosen animated:animated];
        _tiles[i].accessibilityTraits = chosen ? (UIAccessibilityTraitButton | UIAccessibilityTraitSelected) : UIAccessibilityTraitButton;
    }
    _caption.text = _tileCaptions[index];
}

- (UIView *)actionsHero {
    _actionPool = @[
        @{ @"name": @"Play / Pause", @"symbol": @"playpause.fill", @"color": [UIColor systemOrangeColor] },
        @{ @"name": @"Brightness Up", @"symbol": @"sun.max.fill", @"color": [UIColor systemYellowColor] },
        @{ @"name": @"Open App", @"symbol": @"arrow.up.forward.app.fill", @"color": [UIColor systemBlueColor] },
        @{ @"name": @"Run Shortcut", @"symbol": @"square.stack.fill", @"color": [UIColor systemIndigoColor] },
    ];
    _shownActions = [@[_actionPool[0], _actionPool[1]] mutableCopy];

    _actionRows = [[UIStackView alloc] init];
    _actionRows.axis = UILayoutConstraintAxisVertical;
    _actionRows.alignment = UIStackViewAlignmentFill;
    _actionRows.spacing = 0;
    _actionRows.translatesAutoresizingMaskIntoConstraints = NO;

    UIView *card = [self cardView];
    [card addSubview:_actionRows];
    [NSLayoutConstraint activateConstraints:@[
        [_actionRows.topAnchor constraintEqualToAnchor:card.topAnchor],
        [_actionRows.leadingAnchor constraintEqualToAnchor:card.leadingAnchor],
        [_actionRows.trailingAnchor constraintEqualToAnchor:card.trailingAnchor],
        [_actionRows.bottomAnchor constraintEqualToAnchor:card.bottomAnchor],
    ]];

    [self rebuildActionRows];
    return [self containerWithContent:card];
}

- (void)rebuildActionRows {
    for (UIView *view in [_actionRows.arrangedSubviews copy]) {
        [_actionRows removeArrangedSubview:view];
        [view removeFromSuperview];
    }
    for (NSUInteger i = 0; i < _shownActions.count; i++) {
        [_actionRows addArrangedSubview:[self actionRow:_shownActions[i] index:i]];
    }
    [_actionRows addArrangedSubview:[self addActionRow]];
}

- (UIControl *)rowWithIcon:(UIImage *)icon color:(UIColor *)color title:(NSString *)title
                      font:(UIFont *)font titleColor:(UIColor *)titleColor {
    UIControl *row = [[UIControl alloc] init];
    row.translatesAutoresizingMaskIntoConstraints = NO;
    row.isAccessibilityElement = YES;
    row.accessibilityTraits = UIAccessibilityTraitButton;

    UIImageView *iconView = [[UIImageView alloc] initWithImage:icon];
    iconView.tintColor = color;
    iconView.contentMode = UIViewContentModeCenter;
    iconView.translatesAutoresizingMaskIntoConstraints = NO;
    iconView.userInteractionEnabled = NO;
    [row addSubview:iconView];

    UILabel *label = [[UILabel alloc] init];
    label.text = title;
    label.font = font;
    label.textColor = titleColor;
    label.translatesAutoresizingMaskIntoConstraints = NO;
    [row addSubview:label];

    [NSLayoutConstraint activateConstraints:@[
        [row.heightAnchor constraintEqualToConstant:46],
        [iconView.leadingAnchor constraintEqualToAnchor:row.leadingAnchor constant:16],
        [iconView.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
        [iconView.widthAnchor constraintEqualToConstant:24],
        [label.leadingAnchor constraintEqualToAnchor:iconView.trailingAnchor constant:12],
        [label.centerYAnchor constraintEqualToAnchor:row.centerYAnchor],
    ]];
    return row;
}

- (UIView *)actionRow:(NSDictionary *)action index:(NSUInteger)index {
    UIControl *row = [self rowWithIcon:RCOnboardingSymbol(@[action[@"symbol"], @"bolt.fill"])
                                 color:action[@"color"]
                                 title:action[@"name"]
                                  font:[UIFont systemFontOfSize:16]
                            titleColor:[UIColor labelColor]];
    row.tag = (NSInteger)index;
    row.accessibilityLabel = [NSString stringWithFormat:@"%@. Tap to remove.", action[@"name"]];
    [row addTarget:self action:@selector(actionRowTapped:) forControlEvents:UIControlEventTouchUpInside];
    return row;
}

- (UIView *)addActionRow {
    UIControl *row = [self rowWithIcon:RCOnboardingSymbol(@[@"plus.circle.fill", @"plus.circle"])
                                 color:[UIColor systemBlueColor]
                                 title:@"Add Action"
                                  font:[UIFont systemFontOfSize:16 weight:UIFontWeightSemibold]
                            titleColor:[UIColor systemBlueColor]];
    row.accessibilityLabel = @"Add Action";
    [row addTarget:self action:@selector(addActionTapped) forControlEvents:UIControlEventTouchUpInside];
    return row;
}

- (void)addActionTapped {
    for (NSDictionary *action in _actionPool) {
        if ([_shownActions containsObject:action]) continue;
        RCOnboardingTap();
        [_shownActions addObject:action];
        [self rebuildActionRows];
        return;
    }
}

- (void)actionRowTapped:(UIControl *)row {
    if (row.tag < 0 || row.tag >= (NSInteger)_shownActions.count) return;
    RCOnboardingTap();
    [_shownActions removeObjectAtIndex:(NSUInteger)row.tag];
    [self rebuildActionRows];
}

- (UIView *)powerHero {
    NSArray<NSString *> *symbols = @[@"wand.and.stars", @"puzzlepiece.extension.fill", @"square.stack.fill", @"house.fill"];
    NSArray<UIColor *> *colors = @[[UIColor systemPurpleColor], [UIColor systemGreenColor], [UIColor systemBlueColor], [UIColor systemOrangeColor]];
    NSArray<NSString *> *names = @[@"Rules", @"Add-ons", @"Shortcuts", @"Home Assistant"];
    _tileCaptions = @[@"Add conditions and actions to any trigger.",
                      @"Other tweaks and apps add actions and triggers of their own.",
                      @"Run your shortcuts in the background, without opening them.",
                      @"Turn your home's lights and scenes on from a trigger."];

    NSMutableArray<RCOnboardingTile *> *tiles = [NSMutableArray array];
    NSMutableArray<UIStackView *> *rows = [NSMutableArray array];
    for (NSUInteger r = 0; r < 2; r++) {
        UIStackView *row = [[UIStackView alloc] init];
        row.axis = UILayoutConstraintAxisHorizontal;
        row.distribution = UIStackViewDistributionFillEqually;
        row.spacing = 12;
        for (NSUInteger c = 0; c < 2; c++) {
            NSUInteger i = r * 2 + c;
            RCOnboardingTile *tile = [[RCOnboardingTile alloc] initWithImage:RCOnboardingSymbol(@[symbols[i]]) color:colors[i]];
            tile.accessibilityLabel = names[i];
            tile.tag = (NSInteger)i;
            [tile addTarget:self action:@selector(powerTileTapped:) forControlEvents:UIControlEventTouchUpInside];
            [tile.heightAnchor constraintEqualToConstant:84].active = YES;
            [row addArrangedSubview:tile];
            [tiles addObject:tile];
        }
        [rows addObject:row];
    }
    _tiles = tiles;
    _caption = [self captionLabel];

    UIStackView *column = [[UIStackView alloc] initWithArrangedSubviews:@[rows[0], rows[1], _caption]];
    column.axis = UILayoutConstraintAxisVertical;
    column.alignment = UIStackViewAlignmentFill;
    column.spacing = 12;
    [column setCustomSpacing:18 afterView:rows[1]];

    [self chooseTileAtIndex:0 animated:NO];
    return [self containerWithContent:column];
}

- (void)powerTileTapped:(RCOnboardingTile *)tile {
    RCOnboardingTap();
    [self chooseTileAtIndex:tile.tag animated:YES];
}

- (UIView *)anywhereHero {
    UIView *card = [self cardView];

    UIImageView *globe = [[UIImageView alloc] initWithImage:RCOnboardingSymbol(@[@"globe.americas.fill", @"globe"])];
    globe.tintColor = [UIColor systemBlueColor];
    globe.contentMode = UIViewContentModeCenter;
    globe.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *address = [[UILabel alloc] init];
    address.text = @"http://<this iPhone>:8080";
    address.font = [UIFont monospacedSystemFontOfSize:14 weight:UIFontWeightRegular];
    address.textColor = [UIColor labelColor];
    address.adjustsFontSizeToFitWidth = YES;
    address.minimumScaleFactor = 0.8;
    address.translatesAutoresizingMaskIntoConstraints = NO;

    _commandLine = [[UILabel alloc] init];
    _commandLine.text = @"$ rc help";
    _commandLine.font = [UIFont monospacedSystemFontOfSize:14 weight:UIFontWeightSemibold];
    _commandLine.textColor = [UIColor labelColor];
    _commandLine.translatesAutoresizingMaskIntoConstraints = NO;

    NSArray<NSString *> *outputs = @[@"  rc lock", @"  rc volume 40", @"  rc shortcut \"Good Night\""];
    NSMutableArray<UILabel *> *lines = [NSMutableArray array];
    for (NSString *output in outputs) {
        UILabel *line = [[UILabel alloc] init];
        line.text = output;
        line.font = [UIFont monospacedSystemFontOfSize:14 weight:UIFontWeightRegular];
        line.textColor = [UIColor secondaryLabelColor];
        line.adjustsFontSizeToFitWidth = YES;
        line.minimumScaleFactor = 0.8;
        line.translatesAutoresizingMaskIntoConstraints = NO;
        line.alpha = 0;
        [lines addObject:line];
    }
    _outputLines = lines;

    UIStackView *terminal = [[UIStackView alloc] initWithArrangedSubviews:[@[_commandLine] arrayByAddingObjectsFromArray:lines]];
    terminal.axis = UILayoutConstraintAxisVertical;
    terminal.alignment = UIStackViewAlignmentFill;
    terminal.spacing = 6;
    terminal.translatesAutoresizingMaskIntoConstraints = NO;

    UIView *divider = [[UIView alloc] init];
    divider.translatesAutoresizingMaskIntoConstraints = NO;
    divider.backgroundColor = RCOnboardingDividerColor();

    [card addSubview:globe];
    [card addSubview:address];
    [card addSubview:divider];
    [card addSubview:terminal];

    [NSLayoutConstraint activateConstraints:@[
        [globe.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16],
        [globe.topAnchor constraintEqualToAnchor:card.topAnchor constant:16],
        [globe.widthAnchor constraintEqualToConstant:24],
        [globe.heightAnchor constraintEqualToConstant:24],
        [address.leadingAnchor constraintEqualToAnchor:globe.trailingAnchor constant:10],
        [address.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],
        [address.centerYAnchor constraintEqualToAnchor:globe.centerYAnchor],
        [divider.topAnchor constraintEqualToAnchor:globe.bottomAnchor constant:16],
        [divider.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16],
        [divider.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],
        [divider.heightAnchor constraintEqualToConstant:1.0 / UIScreen.mainScreen.scale],
        [terminal.topAnchor constraintEqualToAnchor:divider.bottomAnchor constant:16],
        [terminal.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16],
        [terminal.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],
        [terminal.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-18],
    ]];

    __weak typeof(self) weakSelf = self;
    _playDemo = ^{ [weakSelf playTyping]; };

    return [self containerWithContent:card];
}

- (void)playTyping {
    if (UIAccessibilityIsReduceMotionEnabled()) return;
    __weak typeof(self) weakSelf = self;
    NSString *command = @"$ rc help";
    _commandLine.text = @"";
    for (NSUInteger i = 0; i <= command.length; i++) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.045 * i * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [weakSelf commandLineText:[command substringToIndex:i]];
        });
    }
    [_outputLines enumerateObjectsUsingBlock:^(UILabel *line, NSUInteger i, __unused BOOL *stop) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((0.045 * command.length + 0.2 + 0.12 * i) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [UIView animateWithDuration:0.2 animations:^{ line.alpha = 1; }];
        });
    }];
}

- (void)commandLineText:(NSString *)text {
    _commandLine.text = text;
}

#pragma mark Entrance

- (void)playIntro {
    if (_introPlayed) return;
    _introPlayed = YES;
    if (!UIAccessibilityIsReduceMotionEnabled()) {
        [_introViews enumerateObjectsUsingBlock:^(UIView *view, NSUInteger i, __unused BOOL *stop) {
            [UIView animateWithDuration:0.42 delay:0.06 * i usingSpringWithDamping:0.9 initialSpringVelocity:0
                                options:UIViewAnimationOptionAllowUserInteraction animations:^{
                view.alpha = 1;
                view.transform = CGAffineTransformIdentity;
            } completion:nil];
        }];
    }
    if (_playDemo) _playDemo();
}

@end

#pragma mark - Controller

@interface RCOnboardingCell : UICollectionViewCell
@property (nonatomic, strong) RCOnboardingSlideView *slideView;
@end

@implementation RCOnboardingCell
@end

@interface RCOnboardingViewController : UIViewController <UICollectionViewDataSource, UICollectionViewDelegateFlowLayout>
@end

@implementation RCOnboardingViewController {
    UICollectionView *_collectionView;
    UIPageControl *_pageControl;
    UIButton *_primaryButton;
    UIButton *_skipButton;
    NSArray<NSDictionary *> *_slides;
}

- (instancetype)initWithNibName:(NSString *)nibNameOrNil bundle:(NSBundle *)nibBundleOrNil {
    if ((self = [super initWithNibName:nibNameOrNil bundle:nibBundleOrNil])) {
        _slides = RCOnboardingSlides();
        self.modalPresentationStyle = UIModalPresentationFullScreen;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = RCOnboardingBackground();

    UICollectionViewFlowLayout *layout = [[UICollectionViewFlowLayout alloc] init];
    layout.scrollDirection = UICollectionViewScrollDirectionHorizontal;
    layout.minimumLineSpacing = 0;
    layout.minimumInteritemSpacing = 0;
    layout.sectionInset = UIEdgeInsetsZero;

    _collectionView = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:layout];
    _collectionView.translatesAutoresizingMaskIntoConstraints = NO;
    _collectionView.backgroundColor = [UIColor clearColor];
    _collectionView.showsHorizontalScrollIndicator = NO;
    _collectionView.pagingEnabled = YES;
    _collectionView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    _collectionView.dataSource = self;
    _collectionView.delegate = self;
    [_collectionView registerClass:[RCOnboardingCell class] forCellWithReuseIdentifier:@"slide"];
    [self.view addSubview:_collectionView];

    _pageControl = [[UIPageControl alloc] init];
    _pageControl.translatesAutoresizingMaskIntoConstraints = NO;
    _pageControl.numberOfPages = _slides.count;
    _pageControl.currentPageIndicatorTintColor = [UIColor systemBlueColor];
    _pageControl.pageIndicatorTintColor = [UIColor tertiaryLabelColor];
    _pageControl.userInteractionEnabled = NO;
    [self.view addSubview:_pageControl];

    _primaryButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _primaryButton.translatesAutoresizingMaskIntoConstraints = NO;
    [_primaryButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    _primaryButton.titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    _primaryButton.backgroundColor = [UIColor systemBlueColor];
    _primaryButton.layer.cornerRadius = 14;
    _primaryButton.layer.cornerCurve = kCACornerCurveContinuous;
    [_primaryButton addTarget:self action:@selector(primaryTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_primaryButton];

    _skipButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _skipButton.translatesAutoresizingMaskIntoConstraints = NO;
    [_skipButton setTitle:@"Skip" forState:UIControlStateNormal];
    [_skipButton setTitleColor:[UIColor secondaryLabelColor] forState:UIControlStateNormal];
    _skipButton.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    [_skipButton addTarget:self action:@selector(finish) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_skipButton];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    NSLayoutConstraint *buttonFill = [_primaryButton.widthAnchor constraintEqualToAnchor:safe.widthAnchor constant:-48];
    buttonFill.priority = UILayoutPriorityDefaultHigh;
    [NSLayoutConstraint activateConstraints:@[
        [_collectionView.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [_collectionView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_collectionView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_collectionView.bottomAnchor constraintEqualToAnchor:_pageControl.topAnchor constant:-8],
        [_pageControl.centerXAnchor constraintEqualToAnchor:safe.centerXAnchor],
        [_pageControl.bottomAnchor constraintEqualToAnchor:_primaryButton.topAnchor constant:-16],
        [_primaryButton.centerXAnchor constraintEqualToAnchor:safe.centerXAnchor],
        [_primaryButton.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-16],
        [_primaryButton.heightAnchor constraintEqualToConstant:52],
        [_primaryButton.widthAnchor constraintLessThanOrEqualToConstant:520],
        buttonFill,
        [_skipButton.topAnchor constraintEqualToAnchor:safe.topAnchor constant:8],
        [_skipButton.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-20],
    ]];

    [self updateChrome];
}

- (void)updateChrome {
    BOOL last = _pageControl.currentPage == _slides.count - 1;
    [_primaryButton setTitle:(last ? @"Get Started" : @"Continue") forState:UIControlStateNormal];
    _skipButton.hidden = last;
}

- (void)primaryTapped {
    NSInteger next = _pageControl.currentPage + 1;
    if (next >= (NSInteger)_slides.count) { [self finish]; return; }
    CGFloat width = CGRectGetWidth(_collectionView.bounds);
    [_collectionView setContentOffset:CGPointMake(width * next, 0) animated:YES];
}

- (void)finish {
    [RCOnboarding markCompleted];
    [self dismissViewControllerAnimated:YES completion:nil];
}

#pragma mark Collection view

- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section {
    return _slides.count;
}

- (CGSize)collectionView:(UICollectionView *)collectionView layout:(UICollectionViewLayout *)layout sizeForItemAtIndexPath:(NSIndexPath *)indexPath {
    return collectionView.bounds.size;
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    RCOnboardingCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"slide" forIndexPath:indexPath];
    [cell.slideView removeFromSuperview];
    RCOnboardingSlideView *slide = [[RCOnboardingSlideView alloc] initWithSlide:_slides[indexPath.item]];
    [cell.contentView addSubview:slide];
    [NSLayoutConstraint activateConstraints:@[
        [slide.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor],
        [slide.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor],
        [slide.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor],
        [slide.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor],
    ]];
    cell.slideView = slide;
    return cell;
}

- (void)collectionView:(UICollectionView *)collectionView willDisplayCell:(UICollectionViewCell *)cell forItemAtIndexPath:(NSIndexPath *)indexPath {
    if ([cell isKindOfClass:[RCOnboardingCell class]]) [[(RCOnboardingCell *)cell slideView] playIntro];
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    CGFloat width = CGRectGetWidth(scrollView.bounds);
    if (width <= 0) return;
    NSInteger page = (NSInteger)lround(scrollView.contentOffset.x / width);
    page = MAX(0, MIN((NSInteger)_slides.count - 1, page));
    if (page == _pageControl.currentPage) return;
    _pageControl.currentPage = page;
    [self updateChrome];
}

@end

#pragma mark - RCOnboarding

@implementation RCOnboarding

+ (BOOL)needsToShow {
    return ![[NSUserDefaults standardUserDefaults] boolForKey:kRCOnboardingCompletedKey];
}

+ (void)markCompleted {
    [[NSUserDefaults standardUserDefaults] setBool:YES forKey:kRCOnboardingCompletedKey];
}

+ (UIViewController *)onboardingViewController {
    return [[RCOnboardingViewController alloc] initWithNibName:nil bundle:nil];
}

+ (void)showFrom:(UIViewController *)host {
    UIViewController *top = host;
    while (top.presentedViewController) top = top.presentedViewController;
    [top presentViewController:[self onboardingViewController] animated:YES completion:nil];
}

@end
