#import "RCWidgetEditorViewController.h"
#import "RCHapticPatternViewController.h"
#import "RCWidgetButtonTriggerViewController.h"
#import "RCWidgetStore.h"
#import "RCConfigManager.h"
#import "RCSymbolPickerViewController.h"
#import "RCActionsViewController.h"
#import "RCSettingsPageViewController.h"

typedef NS_ENUM(NSInteger, RCWidgetEditorSection) {
    RCWidgetEditorSectionDetails = 0,
    RCWidgetEditorSectionButtons,
    RCWidgetEditorSectionCount,
};

@interface RCWidgetEditorViewController ()
@property (nonatomic, assign) NSInteger slotNumber;
@property (nonatomic, strong) NSMutableDictionary<NSString *, id> *widgetsConfig;
@property (nonatomic, strong) NSMutableDictionary<NSString *, id> *slotDict;
@property (nonatomic, strong) NSMutableArray<NSMutableDictionary<NSString *, id> *> *buttons;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UISegmentedControl *sizeControl;
@property (nonatomic, strong) UIView *previewHost;
@property (nonatomic, strong) UIView *previewCard;
@end

@implementation RCWidgetEditorViewController

- (instancetype)initWithSlot:(NSInteger)slot {
    self = [super init];
    if (self) {
        _slotNumber = MAX(1, MIN(RCWidgetSlotCount, slot));
    }
    return self;
}

- (void)loadSlotState {
    self.widgetsConfig = [RCWidgetStore normalizedWidgetsConfig:[RCConfigManager sharedManager].widgetsConfig];
    NSMutableArray *slots = self.widgetsConfig[@"slots"];
    for (NSMutableDictionary *s in slots) {
        if ([s[@"slot"] integerValue] == self.slotNumber) {
            self.slotDict = s;
            break;
        }
    }
    if (!self.slotDict) {
        self.slotDict = [RCWidgetStore defaultSlotDictionary:self.slotNumber];
        [slots addObject:self.slotDict];
    }
    NSArray *raw = [self.slotDict[@"buttons"] isKindOfClass:[NSArray class]] ? self.slotDict[@"buttons"] : @[];
    self.buttons = [NSMutableArray array];
    for (NSDictionary *b in raw) {
        [self.buttons addObject:[b mutableCopy]];
    }
    self.slotDict[@"buttons"] = self.buttons;
}

- (void)persistSlotState {
    self.slotDict[@"buttons"] = self.buttons;
    [RCConfigManager sharedManager].widgetsConfig = self.widgetsConfig;
    [self rebuildPreviewCard];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [self loadSlotState];
    self.title = (self.slotNumber == 1) ? @"RC Buttons" : [NSString stringWithFormat:@"RC Buttons %ld", (long)self.slotNumber];
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.navigationItem.rightBarButtonItem = self.editButtonItem;

    self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStyleInsetGrouped];
    self.tableView.delegate = self;
    self.tableView.dataSource = self;
    self.tableView.translatesAutoresizingMaskIntoConstraints = NO;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 52.0;
    if (@available(iOS 15.0, *)) {
        self.tableView.sectionHeaderTopPadding = 0;
    }

    [self.view addSubview:self.tableView];
    [NSLayoutConstraint activateConstraints:@[
        [self.tableView.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [self.tableView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.tableView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.tableView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
    ]];

    [self buildPreviewHeader];
    [self applyTweaks];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(applyTweaks) name:@"RCConfigTweaksChangedNotification" object:nil];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self loadSlotState];
    [self rebuildPreviewCard];
    [self.tableView reloadData];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)setEditing:(BOOL)editing animated:(BOOL)animated {
    [super setEditing:editing animated:animated];
    [self.tableView setEditing:editing animated:animated];
}

- (void)applyTweaks {
    RCConfigManager *cm = [RCConfigManager sharedManager];
    CGFloat mainBG = [cm tweakValueForKey:@"mainBackground" defaultVal:0.09];
    UIColor *bg = [cm tweakColorForKey:@"settingsBackground" defaultVal:mainBG];
    self.view.backgroundColor = bg;
    self.tableView.backgroundColor = bg;
    self.tableView.separatorColor = [cm tweakColorForKey:@"separators" defaultVal:0.30];
    [self rebuildPreviewCard];
    [self.tableView reloadData];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if ([self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection]) [self applyTweaks];
}

#pragma mark - Live Preview Header

- (void)buildPreviewHeader {
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width ?: 390, 224)];
    header.backgroundColor = [UIColor clearColor];

    self.sizeControl = [[UISegmentedControl alloc] initWithItems:@[@"Small", @"Medium", @"Large"]];
    self.sizeControl.selectedSegmentIndex = 1;
    self.sizeControl.translatesAutoresizingMaskIntoConstraints = NO;
    [self.sizeControl addTarget:self action:@selector(sizeChanged:) forControlEvents:UIControlEventValueChanged];
    [header addSubview:self.sizeControl];

    self.previewHost = [[UIView alloc] init];
    self.previewHost.translatesAutoresizingMaskIntoConstraints = NO;
    [header addSubview:self.previewHost];

    [NSLayoutConstraint activateConstraints:@[
        [self.sizeControl.topAnchor constraintEqualToAnchor:header.topAnchor constant:12],
        [self.sizeControl.centerXAnchor constraintEqualToAnchor:header.centerXAnchor],
        [self.sizeControl.widthAnchor constraintEqualToConstant:230],
        [self.previewHost.topAnchor constraintEqualToAnchor:self.sizeControl.bottomAnchor constant:12],
        [self.previewHost.centerXAnchor constraintEqualToAnchor:header.centerXAnchor],
        [self.previewHost.leadingAnchor constraintGreaterThanOrEqualToAnchor:header.leadingAnchor constant:16],
        [self.previewHost.trailingAnchor constraintLessThanOrEqualToAnchor:header.trailingAnchor constant:-16],
        [self.previewHost.bottomAnchor constraintEqualToAnchor:header.bottomAnchor constant:-12],
    ]];

    self.tableView.tableHeaderView = header;
    [self rebuildPreviewCard];
}

- (void)sizeChanged:(__unused UISegmentedControl *)sender {
    [self rebuildPreviewCard];
}

- (void)rebuildPreviewCard {
    if (!self.previewHost) return;
    [self.previewCard removeFromSuperview];

    NSInteger sizeIdx = self.sizeControl.selectedSegmentIndex; // 0=Small, 1=Medium, 2=Large
    CGFloat width = (sizeIdx == 0) ? 155.0 : 326.0;
    CGFloat height = (sizeIdx == 2) ? 345.0 : 155.0;
    NSInteger cols = 2;
    NSInteger maxBtns = (sizeIdx == 0) ? RCWidgetMaxButtonsSmall : ((sizeIdx == 1) ? RCWidgetMaxButtonsMedium : RCWidgetMaxButtonsLarge);

    CGFloat headerHeight = (sizeIdx == 2) ? 413.0 : 224.0;
    UIView *hdr = self.tableView.tableHeaderView;
    if (hdr && fabs(hdr.frame.size.height - headerHeight) > 0.5) {
        hdr.frame = CGRectMake(0, 0, self.view.bounds.size.width ?: 390, headerHeight);
        self.tableView.tableHeaderView = hdr;
    }

    RCConfigManager *cm = [RCConfigManager sharedManager];
    CGFloat mainBG = [cm tweakValueForKey:@"mainBackground" defaultVal:0.09];
    UIColor *canvasBG = [cm tweakColorForKey:@"mainBackground" defaultVal:mainBG];
    UIColor *tileBG = [cm tweakColorForKey:@"blockBackground" defaultVal:0.12];
    UIColor *tileBorder = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
        return (traits.userInterfaceStyle == UIUserInterfaceStyleLight)
            ? [UIColor colorWithWhite:0.0 alpha:0.065]
            : [UIColor colorWithWhite:1.0 alpha:0.085];
    }];
    UIColor *wellBG = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
        return (traits.userInterfaceStyle == UIUserInterfaceStyleLight)
            ? [UIColor colorWithWhite:0.0 alpha:0.06]
            : [UIColor colorWithWhite:1.0 alpha:0.09];
    }];

    UIView *card = [[UIView alloc] init];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.backgroundColor = canvasBG;
    card.layer.cornerRadius = 22.0;
    if (@available(iOS 13.0, *)) card.layer.cornerCurve = kCACornerCurveContinuous;
    card.layer.borderColor = [UIColor separatorColor].CGColor;
    card.layer.borderWidth = 0.5;
    card.clipsToBounds = YES;
    self.previewCard = card;
    [self.previewHost addSubview:card];

    [NSLayoutConstraint activateConstraints:@[
        [card.widthAnchor constraintEqualToConstant:width],
        [card.heightAnchor constraintEqualToConstant:height],
        [card.centerXAnchor constraintEqualToAnchor:self.previewHost.centerXAnchor],
        [card.centerYAnchor constraintEqualToAnchor:self.previewHost.centerYAnchor],
    ]];

    NSInteger shownCount = MIN((NSInteger)self.buttons.count, maxBtns);
    if (shownCount == 0) {
        UILabel *empty = [[UILabel alloc] init];
        empty.translatesAutoresizingMaskIntoConstraints = NO;
        empty.text = @"Tap Add Button below";
        empty.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
        empty.textColor = [UIColor secondaryLabelColor];
        empty.textAlignment = NSTextAlignmentCenter;
        [card addSubview:empty];
        [NSLayoutConstraint activateConstraints:@[
            [empty.centerXAnchor constraintEqualToAnchor:card.centerXAnchor],
            [empty.centerYAnchor constraintEqualToAnchor:card.centerYAnchor],
        ]];
        return;
    }

    UIStackView *outer = [[UIStackView alloc] init];
    outer.axis = UILayoutConstraintAxisVertical;
    outer.spacing = 8.0;
    outer.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:outer];

    CGFloat pad = (sizeIdx == 0) ? 10.0 : 12.0;
    [NSLayoutConstraint activateConstraints:@[
        [outer.topAnchor constraintEqualToAnchor:card.topAnchor constant:pad],
        [outer.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-pad],
        [outer.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:pad],
        [outer.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-pad],
    ]];

    NSString *title = [self.slotDict[@"title"] description];
    BOOL showHeader = (sizeIdx != 0) && [self.slotDict[@"showHeader"] boolValue] && title.length > 0;
    if (showHeader) {
        UIStackView *h = [[UIStackView alloc] init];
        h.axis = UILayoutConstraintAxisHorizontal;
        h.spacing = 5.0;
        h.alignment = UIStackViewAlignmentCenter;
        UIImageView *bolt = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"bolt.fill"]];
        bolt.tintColor = [UIColor secondaryLabelColor];
        bolt.contentMode = UIViewContentModeScaleAspectFit;
        [bolt.widthAnchor constraintEqualToConstant:11].active = YES;
        [bolt.heightAnchor constraintEqualToConstant:11].active = YES;
        UILabel *tl = [[UILabel alloc] init];
        tl.text = title;
        tl.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightSemibold];
        tl.textColor = [UIColor secondaryLabelColor];
        [h addArrangedSubview:bolt];
        [h addArrangedSubview:tl];
        [h.heightAnchor constraintEqualToConstant:16].active = YES;
        [outer addArrangedSubview:h];
    }

    UIStackView *grid = [[UIStackView alloc] init];
    grid.axis = UILayoutConstraintAxisVertical;
    grid.spacing = 8.0;
    grid.distribution = UIStackViewDistributionFillEqually;
    [outer addArrangedSubview:grid];

    NSInteger rows = (sizeIdx == 0) ? ((shownCount + cols - 1) / cols) : ((sizeIdx == 1) ? 2 : 4);
    BOOL compact = (sizeIdx == 0) || (sizeIdx == 1);
    BOOL tight = (sizeIdx == 1 && showHeader);
    BOOL wide = (sizeIdx == 1 || sizeIdx == 2);
    BOOL isBadge = [[RCWidgetStore sanitizedTileStyle:self.slotDict[@"tileStyle"]] isEqualToString:RCWidgetTileStyleBadge];
    UIColor *resolvedTileBorder = [tileBorder resolvedColorWithTraitCollection:self.traitCollection];
    UIColor *resolvedWellBG = [wellBG resolvedColorWithTraitCollection:self.traitCollection];

    for (NSInteger r = 0; r < rows; r++) {
        UIStackView *rowStack = [[UIStackView alloc] init];
        rowStack.axis = UILayoutConstraintAxisHorizontal;
        rowStack.spacing = 8.0;
        rowStack.distribution = UIStackViewDistributionFillEqually;
        for (NSInteger c = 0; c < cols; c++) {
            NSInteger idx = r * cols + c;
            if (idx < shownCount) {
                NSDictionary *btn = self.buttons[(NSUInteger)idx];
                UIView *tile = [[UIView alloc] init];
                tile.backgroundColor = tileBG;
                tile.layer.cornerRadius = 14.0;
                if (@available(iOS 13.0, *)) tile.layer.cornerCurve = kCACornerCurveContinuous;
                tile.layer.borderColor = resolvedTileBorder.CGColor;
                tile.layer.borderWidth = 0.75;

                UIImage *sym = [UIImage systemImageNamed:btn[@"icon"]] ?: [UIImage systemImageNamed:@"bolt.fill"];
                if (wide) {
                    CGFloat wellSize = tight ? 20.0 : (compact ? 24.0 : 30.0);
                    CGFloat iconPt = tight ? 11.0 : (compact ? 12.5 : 15.0);
                    CGFloat labelPt = tight ? 12.5 : (compact ? 13.5 : 14.0);
                    CGFloat padV = tight ? 5.0 : (compact ? 7.0 : 8.0);
                    CGFloat padH = tight ? 8.0 : (compact ? 10.0 : 12.0);

                    UIView *well = [[UIView alloc] init];
                    well.translatesAutoresizingMaskIntoConstraints = NO;
                    if (isBadge) {
                        well.backgroundColor = [RCWidgetStore uiColorForTintName:btn[@"tint"]];
                        well.layer.cornerRadius = wellSize * 0.5;
                    } else {
                        well.backgroundColor = resolvedWellBG;
                        well.layer.cornerRadius = wellSize * 0.3;
                        if (@available(iOS 13.0, *)) well.layer.cornerCurve = kCACornerCurveContinuous;
                    }
                    well.layer.masksToBounds = YES;

                    UIImageView *iv = [[UIImageView alloc] initWithImage:sym];
                    iv.translatesAutoresizingMaskIntoConstraints = NO;
                    iv.tintColor = isBadge ? [RCWidgetStore badgeGlyphColorForTintName:btn[@"tint"]] : [RCWidgetStore glyphColorForTintName:btn[@"tint"]];
                    iv.preferredSymbolConfiguration = [UIImageSymbolConfiguration configurationWithPointSize:iconPt weight:UIImageSymbolWeightSemibold];
                    iv.contentMode = UIViewContentModeScaleAspectFit;
                    [well addSubview:iv];

                    UILabel *lbl = [[UILabel alloc] init];
                    lbl.translatesAutoresizingMaskIntoConstraints = NO;
                    lbl.text = btn[@"label"];
                    lbl.font = [UIFont systemFontOfSize:labelPt weight:UIFontWeightSemibold];
                    lbl.textColor = [UIColor labelColor];
                    lbl.lineBreakMode = NSLineBreakByTruncatingTail;
                    lbl.adjustsFontSizeToFitWidth = YES;
                    lbl.minimumScaleFactor = 0.8;

                    [tile addSubview:well];
                    [tile addSubview:lbl];
                    [NSLayoutConstraint activateConstraints:@[
                        [well.topAnchor constraintEqualToAnchor:tile.topAnchor constant:padV],
                        [well.leadingAnchor constraintEqualToAnchor:tile.leadingAnchor constant:padH],
                        [well.widthAnchor constraintEqualToConstant:wellSize],
                        [well.heightAnchor constraintEqualToConstant:wellSize],
                        [iv.centerXAnchor constraintEqualToAnchor:well.centerXAnchor],
                        [iv.centerYAnchor constraintEqualToAnchor:well.centerYAnchor],
                        [lbl.leadingAnchor constraintEqualToAnchor:tile.leadingAnchor constant:padH],
                        [lbl.trailingAnchor constraintLessThanOrEqualToAnchor:tile.trailingAnchor constant:-padH],
                        [lbl.bottomAnchor constraintEqualToAnchor:tile.bottomAnchor constant:-padV],
                    ]];
                } else if (isBadge) {
                    CGFloat discSize = tight ? 22.0 : (compact ? 27.0 : 30.0);
                    CGFloat iconPt = tight ? 11.5 : (compact ? 13.5 : 15.0);
                    CGFloat labelPt = tight ? 10.0 : (compact ? 10.5 : 11.5);
                    CGFloat padV = tight ? 5.0 : (compact ? 4.5 : 8.0);
                    CGFloat padH = tight ? 6.5 : (compact ? 7.0 : 8.0);

                    UIView *disc = [[UIView alloc] init];
                    disc.translatesAutoresizingMaskIntoConstraints = NO;
                    disc.backgroundColor = [RCWidgetStore uiColorForTintName:btn[@"tint"]];
                    disc.layer.cornerRadius = discSize * 0.5;
                    disc.layer.masksToBounds = YES;

                    UIImageView *iv = [[UIImageView alloc] initWithImage:sym];
                    iv.translatesAutoresizingMaskIntoConstraints = NO;
                    iv.tintColor = [RCWidgetStore badgeGlyphColorForTintName:btn[@"tint"]];
                    iv.preferredSymbolConfiguration = [UIImageSymbolConfiguration configurationWithPointSize:iconPt weight:UIImageSymbolWeightSemibold];
                    iv.contentMode = UIViewContentModeScaleAspectFit;
                    [disc addSubview:iv];

                    UILabel *lbl = [[UILabel alloc] init];
                    lbl.translatesAutoresizingMaskIntoConstraints = NO;
                    lbl.text = btn[@"label"];
                    lbl.font = [UIFont systemFontOfSize:labelPt weight:UIFontWeightSemibold];
                    lbl.textColor = [UIColor labelColor];
                    lbl.lineBreakMode = NSLineBreakByTruncatingTail;
                    lbl.adjustsFontSizeToFitWidth = YES;
                    lbl.minimumScaleFactor = 0.5;
                    lbl.numberOfLines = (!tight && [lbl.text containsString:@" "]) ? 2 : 1; // as in the widget

                    lbl.textAlignment = NSTextAlignmentCenter;

                    UIStackView *inner = [[UIStackView alloc] initWithArrangedSubviews:@[disc, lbl]];
                    inner.axis = UILayoutConstraintAxisVertical;
                    inner.alignment = UIStackViewAlignmentCenter;
                    inner.spacing = compact ? 3.0 : 5.0; // tight is always compact
                    inner.translatesAutoresizingMaskIntoConstraints = NO;
                    [tile addSubview:inner];
                    [NSLayoutConstraint activateConstraints:@[
                        [disc.widthAnchor constraintEqualToConstant:discSize],
                        [disc.heightAnchor constraintEqualToConstant:discSize],
                        [iv.centerXAnchor constraintEqualToAnchor:disc.centerXAnchor],
                        [iv.centerYAnchor constraintEqualToAnchor:disc.centerYAnchor],
                        [inner.centerXAnchor constraintEqualToAnchor:tile.centerXAnchor],
                        [inner.centerYAnchor constraintEqualToAnchor:tile.centerYAnchor],
                        [inner.leadingAnchor constraintGreaterThanOrEqualToAnchor:tile.leadingAnchor constant:padH],
                        [inner.trailingAnchor constraintLessThanOrEqualToAnchor:tile.trailingAnchor constant:-padH],
                        [inner.topAnchor constraintGreaterThanOrEqualToAnchor:tile.topAnchor constant:padV],
                    ]];
                } else {
                    CGFloat iconPt = tight ? 17.0 : (compact ? 20.0 : 22.0);
                    CGFloat labelPt = tight ? 10.0 : (compact ? 10.5 : 11.5);
                    CGFloat iconFrame = tight ? 20.0 : (compact ? 24.0 : 28.0);

                    UIStackView *inner = [[UIStackView alloc] init];
                    inner.axis = UILayoutConstraintAxisVertical;
                    inner.alignment = UIStackViewAlignmentCenter;
                    inner.spacing = tight ? 3.0 : (compact ? 4.0 : 5.0);
                    inner.translatesAutoresizingMaskIntoConstraints = NO;

                    UIImageView *iv = [[UIImageView alloc] initWithImage:sym];
                    iv.tintColor = [RCWidgetStore glyphColorForTintName:btn[@"tint"]];
                    iv.preferredSymbolConfiguration = [UIImageSymbolConfiguration configurationWithPointSize:iconPt weight:UIImageSymbolWeightMedium];
                    iv.contentMode = UIViewContentModeScaleAspectFit;
                    [iv.heightAnchor constraintEqualToConstant:iconFrame].active = YES;

                    UILabel *lbl = [[UILabel alloc] init];
                    lbl.text = btn[@"label"];
                    lbl.font = [UIFont systemFontOfSize:labelPt weight:UIFontWeightMedium];
                    lbl.textColor = [UIColor labelColor];
                    lbl.lineBreakMode = NSLineBreakByTruncatingTail;
                    lbl.adjustsFontSizeToFitWidth = YES;
                    lbl.minimumScaleFactor = 0.5;
                    lbl.numberOfLines = (!tight && [lbl.text containsString:@" "]) ? 2 : 1; // as in the widget
                    lbl.textAlignment = NSTextAlignmentCenter;

                    [inner addArrangedSubview:iv];
                    [inner addArrangedSubview:lbl];
                    [tile addSubview:inner];
                    [NSLayoutConstraint activateConstraints:@[
                        [inner.centerXAnchor constraintEqualToAnchor:tile.centerXAnchor],
                        [inner.centerYAnchor constraintEqualToAnchor:tile.centerYAnchor],
                        [inner.leadingAnchor constraintGreaterThanOrEqualToAnchor:tile.leadingAnchor constant:4],
                        [inner.trailingAnchor constraintLessThanOrEqualToAnchor:tile.trailingAnchor constant:-4],
                    ]];
                }
                [rowStack addArrangedSubview:tile];
            } else {
                [rowStack addArrangedSubview:[UIView new]];
            }
        }
        [grid addArrangedSubview:rowStack];
    }
}

#pragma mark - Table Data Source

- (void)applyCardStyleToCell:(UITableViewCell *)cell {
    RCConfigManager *cm = [RCConfigManager sharedManager];
    cell.backgroundColor = [cm tweakColorForKey:@"blockBackground" defaultVal:0.12];
    UIView *selBg = [[UIView alloc] init];
    selBg.backgroundColor = [cm tweakColorForKey:@"selectionHighlight" defaultVal:0.15];
    cell.selectedBackgroundView = selBg;
    cell.layer.borderColor = [cm tweakColorForKey:@"borders" defaultVal:0.14].CGColor;
    cell.layer.borderWidth = 1.0;
    cell.contentView.backgroundColor = [UIColor clearColor];
    cell.layer.masksToBounds = YES;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return RCWidgetEditorSectionCount;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == RCWidgetEditorSectionDetails) return 4;
    return (NSInteger)self.buttons.count + 1;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return (section == RCWidgetEditorSectionDetails) ? @"Layout" : @"Buttons";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == RCWidgetEditorSectionDetails) {
        return @"The header shows on medium and large widgets. Neutral Slate matches the app's tiles. Badge Well sets each icon in a solid tinted circle.";
    }
    if (section == RCWidgetEditorSectionButtons) {
        return @"Small and Medium show up to 4 buttons each, and Large shows up to 8. Tap Edit to reorder or remove buttons.";
    }
    return nil;
}

- (NSString *)subtitleForButton:(NSDictionary *)btn {
    NSString *type = btn[@"targetType"];
    NSString *ref = btn[@"targetRef"];
    if ([type isEqualToString:RCWidgetTargetTypeAssistant]) {
        return [ref isEqualToString:@"type"] ? @"RC Assistant · Type" : @"RC Assistant · Talk";
    }
    if ([type isEqualToString:RCWidgetTargetTypeRoutine]) {
        return [NSString stringWithFormat:@"Routine · %@", ref];
    }
    if ([type isEqualToString:RCWidgetTargetTypeWidgetButton]) {
        return [NSString stringWithFormat:@"Widget Button · %@", [[RCConfigManager sharedManager] displayNameForTrigger:ref]];
    }
    return [NSString stringWithFormat:@"Trigger · %@", [[RCConfigManager sharedManager] displayNameForTrigger:ref]];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == RCWidgetEditorSectionDetails) {
        if (indexPath.row == 0) {
            UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
            [self applyCardStyleToCell:cell];
            cell.textLabel.text = @"Title";
            cell.textLabel.textColor = [UIColor labelColor];
            NSString *title = [self.slotDict[@"title"] description];
            cell.detailTextLabel.text = title.length ? title : @"None";
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
            return cell;
        }
        if (indexPath.row == 1) {
            UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
            [self applyCardStyleToCell:cell];
            cell.textLabel.text = @"Show Header";
            cell.textLabel.textColor = [UIColor labelColor];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            UISwitch *toggle = [[UISwitch alloc] init];
            toggle.on = [self.slotDict[@"showHeader"] boolValue];
            [toggle addTarget:self action:@selector(showHeaderChanged:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = toggle;
            return cell;
        }
        if (indexPath.row == 3) {
            UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
            [self applyCardStyleToCell:cell];
            cell.textLabel.text = @"Tap Effect";
            cell.textLabel.textColor = [UIColor labelColor];
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            UISwitch *toggle = [[UISwitch alloc] init];
            toggle.on = [self.slotDict[@"tapEffect"] boolValue];
            [toggle addTarget:self action:@selector(tapEffectChanged:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = toggle;
            return cell;
        }
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        [self applyCardStyleToCell:cell];
        cell.textLabel.text = @"Tile Style";
        cell.textLabel.textColor = [UIColor labelColor];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        UISegmentedControl *styleControl = [[UISegmentedControl alloc] initWithItems:@[@"Neutral", @"Badge"]];
        styleControl.selectedSegmentIndex = [[RCWidgetStore sanitizedTileStyle:self.slotDict[@"tileStyle"]] isEqualToString:RCWidgetTileStyleBadge] ? 1 : 0;
        [styleControl setWidth:76.0 forSegmentAtIndex:0];
        [styleControl setWidth:76.0 forSegmentAtIndex:1];
        [styleControl sizeToFit];
        [styleControl addTarget:self action:@selector(tileStyleChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = styleControl;
        return cell;
    }

    if (indexPath.row < (NSInteger)self.buttons.count) {
        NSDictionary *btn = self.buttons[(NSUInteger)indexPath.row];
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
        [self applyCardStyleToCell:cell];
        cell.textLabel.text = btn[@"label"];
        cell.textLabel.textColor = [UIColor labelColor];
        cell.detailTextLabel.text = [self subtitleForButton:btn];
        cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
        cell.imageView.image = [UIImage systemImageNamed:btn[@"icon"]] ?: [UIImage systemImageNamed:@"bolt.fill"];
        cell.imageView.tintColor = [RCWidgetStore uiColorForTintName:btn[@"tint"]];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return cell;
    }

    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    [self applyCardStyleToCell:cell];
    cell.textLabel.text = @"Add Button";
    cell.textLabel.textColor = (self.buttons.count < (NSUInteger)RCWidgetMaxButtonsLarge) ? [UIColor systemBlueColor] : [UIColor secondaryLabelColor];
    cell.imageView.image = RCSettingsIcon(@"plus.circle.fill", (self.buttons.count < (NSUInteger)RCWidgetMaxButtonsLarge) ? [UIColor systemBlueColor] : [UIColor systemGrayColor]);
    return cell;
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return (indexPath.section == RCWidgetEditorSectionButtons && indexPath.row < (NSInteger)self.buttons.count);
}

- (BOOL)tableView:(UITableView *)tableView canMoveRowAtIndexPath:(NSIndexPath *)indexPath {
    return (indexPath.section == RCWidgetEditorSectionButtons && indexPath.row < (NSInteger)self.buttons.count);
}

- (NSIndexPath *)tableView:(UITableView *)tableView targetIndexPathForMoveFromRowAtIndexPath:(NSIndexPath *)sourceIndexPath toProposedIndexPath:(NSIndexPath *)proposedDestinationIndexPath {
    if (proposedDestinationIndexPath.section != RCWidgetEditorSectionButtons || proposedDestinationIndexPath.row >= (NSInteger)self.buttons.count) {
        return [NSIndexPath indexPathForRow:MAX(0, (NSInteger)self.buttons.count - 1) inSection:RCWidgetEditorSectionButtons];
    }
    return proposedDestinationIndexPath;
}

- (void)tableView:(UITableView *)tableView moveRowAtIndexPath:(NSIndexPath *)sourceIndexPath toIndexPath:(NSIndexPath *)destinationIndexPath {
    if (sourceIndexPath.row == destinationIndexPath.row) return;
    NSMutableDictionary *moved = self.buttons[(NSUInteger)sourceIndexPath.row];
    [self.buttons removeObjectAtIndex:(NSUInteger)sourceIndexPath.row];
    [self.buttons insertObject:moved atIndex:(NSUInteger)destinationIndexPath.row];
    [self persistSlotState];
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle == UITableViewCellEditingStyleDelete && indexPath.section == RCWidgetEditorSectionButtons && indexPath.row < (NSInteger)self.buttons.count) {
        [self.buttons removeObjectAtIndex:(NSUInteger)indexPath.row];
        [self persistSlotState];
        [tableView deleteRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationAutomatic];
    }
}

#pragma mark - Table Delegate

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == RCWidgetEditorSectionDetails) {
        if (indexPath.row == 0) [self editTitle];
        return;
    }
    if (indexPath.row < (NSInteger)self.buttons.count) {
        [self showEditMenuForButtonAtIndex:(NSUInteger)indexPath.row fromIndexPath:indexPath];
    } else if ((NSInteger)self.buttons.count < RCWidgetMaxButtonsLarge) {
        [self showAddButtonMenuFromIndexPath:indexPath];
    }
}

#pragma mark - Editing Flows

- (void)showHeaderChanged:(UISwitch *)sender {
    self.slotDict[@"showHeader"] = @(sender.on);
    [self persistSlotState];
}

- (void)tapEffectChanged:(UISwitch *)sender {
    self.slotDict[@"tapEffect"] = @(sender.on);
    [self persistSlotState];
}

// The pattern a tap on the button plays: its own, or else its trigger's, or a light tap
- (NSString *)hapticPatternForButton:(NSDictionary *)btn {
    if (btn[@"haptic"]) return btn[@"haptic"];
    NSString *type = btn[@"targetType"];
    if ([type isEqualToString:RCWidgetTargetTypeAssistant]) return @"none";
    if ([type isEqualToString:RCWidgetTargetTypeRoutine]) return @"light";
    NSString *pattern = [[RCConfigManager sharedManager] hapticPatternForTrigger:btn[@"targetRef"]];
    return [pattern isEqualToString:@"none"] ? @"light" : pattern;
}

- (void)tileStyleChanged:(UISegmentedControl *)sender {
    self.slotDict[@"tileStyle"] = (sender.selectedSegmentIndex == 1) ? RCWidgetTileStyleBadge : RCWidgetTileStyleNeutral;
    [[[UISelectionFeedbackGenerator alloc] init] selectionChanged];
    [self persistSlotState];
}

- (void)editTitle {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Widget Title" message:nil preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *f) {
        f.text = [self.slotDict[@"title"] description];
        f.placeholder = (self.slotNumber == 1) ? @"Quick Actions" : [NSString stringWithFormat:@"Buttons %ld", (long)self.slotNumber];
        f.clearButtonMode = UITextFieldViewModeWhileEditing;
        f.autocapitalizationType = UITextAutocapitalizationTypeWords;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Save" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        self.slotDict[@"title"] = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
        [self persistSlotState];
        [self.tableView reloadData];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)showAddButtonMenuFromIndexPath:(NSIndexPath *)indexPath {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Add Button" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    [sheet addAction:[UIAlertAction actionWithTitle:@"New Widget Button" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        RCWidgetButtonTriggerViewController *vc = [[RCWidgetButtonTriggerViewController alloc] initWithTriggerKey:nil];
        vc.onCreated = ^(NSString *triggerKey, NSString *name, NSString *icon, NSString *tint) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            [strongSelf loadSlotState];
            [strongSelf appendButtonWithLabel:name icon:icon tint:tint targetType:RCWidgetTargetTypeWidgetButton targetRef:triggerKey];
            RCActionsViewController *actionsVC = [[RCActionsViewController alloc] initWithTriggerKey:triggerKey];
            NSMutableArray *vcs = [strongSelf.navigationController.viewControllers mutableCopy];
            [vcs removeLastObject];
            [vcs addObject:actionsVC];
            [strongSelf.navigationController setViewControllers:vcs animated:YES];
        };
        [weakSelf.navigationController pushViewController:vc animated:YES];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Existing Trigger" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        [weakSelf pickExistingTriggerFromIndexPath:indexPath];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Saved Assistant Routine" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        [weakSelf pickRoutineFromIndexPath:indexPath];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"RC Assistant (Talk)" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        [weakSelf appendButtonWithLabel:@"Talk" icon:@"mic.fill" tint:@"blue" targetType:RCWidgetTargetTypeAssistant targetRef:@"talk"];
        [weakSelf.tableView reloadData];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"RC Assistant (Type)" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        [weakSelf appendButtonWithLabel:@"Type" icon:@"keyboard" tint:@"indigo" targetType:RCWidgetTargetTypeAssistant targetRef:@"type"];
        [weakSelf.tableView reloadData];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self configurePopover:sheet forIndexPath:indexPath];
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)appendButtonWithLabel:(NSString *)label icon:(NSString *)icon tint:(NSString *)tint targetType:(NSString *)targetType targetRef:(NSString *)targetRef {
    NSMutableDictionary *btn = [@{
        @"id": [RCWidgetStore newButtonId],
        @"label": label.length ? label : @"Action",
        @"icon": icon.length ? icon : @"bolt.fill",
        @"tint": tint.length ? tint : @"blue",
        @"targetType": targetType,
        @"targetRef": targetRef,
    } mutableCopy];
    [self.buttons addObject:btn];
    [self persistSlotState];
}

- (void)pickExistingTriggerFromIndexPath:(NSIndexPath *)indexPath {
    RCConfigManager *cm = [RCConfigManager sharedManager];
    NSMutableArray<NSString *> *keys = [NSMutableArray array];
    for (NSString *k in [cm allConfiguredTriggerKeys]) {
        if ([k hasPrefix:@"rule_"] || [k hasPrefix:@"watch_"]) continue;
        [keys addObject:k];
    }
    [keys sortUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        return [[cm displayNameForTrigger:a] localizedCaseInsensitiveCompare:[cm displayNameForTrigger:b]];
    }];
    if (keys.count == 0) {
        UIAlertController *none = [UIAlertController alertControllerWithTitle:@"No Triggers" message:@"Create a trigger first, or pick New Widget Button." preferredStyle:UIAlertControllerStyleAlert];
        [none addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:none animated:YES completion:nil];
        return;
    }
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Choose Trigger" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSString *key in keys) {
        NSString *name = [cm displayNameForTrigger:key];
        NSDictionary *data = [cm triggerDataForKey:key];
        NSString *icon = ([data[@"icon"] isKindOfClass:[NSString class]] && [data[@"icon"] length]) ? data[@"icon"] : @"bolt.fill";
        NSString *tint = ([data[@"tint"] isKindOfClass:[NSString class]] && [data[@"tint"] length]) ? data[@"tint"] : @"blue";
        NSString *type = [key hasPrefix:RCWidgetButtonKeyPrefix] ? RCWidgetTargetTypeWidgetButton : RCWidgetTargetTypeTrigger;
        [sheet addAction:[UIAlertAction actionWithTitle:name style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            [self appendButtonWithLabel:name icon:icon tint:tint targetType:type targetRef:key];
            [self.tableView reloadData];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self configurePopover:sheet forIndexPath:indexPath];
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)pickRoutineFromIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *routines = [RCConfigManager sharedManager].assistantRoutines;
    NSArray<NSString *> *phrases = [routines.allKeys sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
    if (phrases.count == 0) {
        UIAlertController *none = [UIAlertController alertControllerWithTitle:@"No Routines" message:@"Add routines in Settings > RC Assistant first." preferredStyle:UIAlertControllerStyleAlert];
        [none addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:none animated:YES completion:nil];
        return;
    }
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Choose Routine" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSString *phrase in phrases) {
        [sheet addAction:[UIAlertAction actionWithTitle:[phrase capitalizedString] style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            [self appendButtonWithLabel:[phrase capitalizedString] icon:@"sparkles" tint:@"purple" targetType:RCWidgetTargetTypeRoutine targetRef:phrase];
            [self.tableView reloadData];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self configurePopover:sheet forIndexPath:indexPath];
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)showEditMenuForButtonAtIndex:(NSUInteger)idx fromIndexPath:(NSIndexPath *)indexPath {
    NSMutableDictionary *btn = self.buttons[idx];
    NSString *type = btn[@"targetType"];
    NSString *ref = btn[@"targetRef"];

    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:btn[@"label"] message:[self subtitleForButton:btn] preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;

    [sheet addAction:[UIAlertAction actionWithTitle:@"Rename Label" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Button Label" message:nil preferredStyle:UIAlertControllerStyleAlert];
        [alert addTextFieldWithConfigurationHandler:^(UITextField *f) {
            f.text = btn[@"label"];
            f.autocapitalizationType = UITextAutocapitalizationTypeWords;
            f.clearButtonMode = UITextFieldViewModeWhileEditing;
        }];
        [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
        [alert addAction:[UIAlertAction actionWithTitle:@"Save" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *sa) {
            NSString *val = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (val.length) {
                btn[@"label"] = val;
                [weakSelf persistSlotState];
                [weakSelf.tableView reloadData];
            }
        }]];
        [weakSelf presentViewController:alert animated:YES completion:nil];
    }]];

    [sheet addAction:[UIAlertAction actionWithTitle:@"Change Icon" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        RCSymbolPickerViewController *picker = [[RCSymbolPickerViewController alloc] initWithSelectedSymbol:btn[@"icon"] allowsNone:NO];
        picker.onPick = ^(NSString *name) {
            btn[@"icon"] = name.length ? name : @"bolt.fill";
            [weakSelf persistSlotState];
            [weakSelf.tableView reloadData];
        };
        [weakSelf.navigationController pushViewController:picker animated:YES];
    }]];

    [sheet addAction:[UIAlertAction actionWithTitle:@"Change Color" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        UIAlertController *colors = [UIAlertController alertControllerWithTitle:@"Color" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
        for (NSString *tint in [RCWidgetStore availableTintNames]) {
            UIAlertAction *ca = [UIAlertAction actionWithTitle:[RCWidgetStore displayNameForTintName:tint] style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *x) {
                btn[@"tint"] = tint;
                [weakSelf persistSlotState];
                [weakSelf.tableView reloadData];
            }];
            UIImage *dot = [[UIImage systemImageNamed:@"circle.fill"] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
            if (dot) [ca setValue:[dot imageWithTintColor:[RCWidgetStore uiColorForTintName:tint] renderingMode:UIImageRenderingModeAlwaysOriginal] forKey:@"image"];
            [colors addAction:ca];
        }
        [colors addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
        [weakSelf configurePopover:colors forIndexPath:indexPath];
        [weakSelf presentViewController:colors animated:YES completion:nil];
    }]];

    [sheet addAction:[UIAlertAction actionWithTitle:@"Haptic Feedback" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        RCHapticPatternViewController *picker = [[RCHapticPatternViewController alloc] initWithPattern:[weakSelf hapticPatternForButton:btn] allowsNone:YES];
        picker.onPick = ^(NSString *pattern) {
            // Several can be picked in turn, and saving one can reload the buttons
            for (NSMutableDictionary *current in weakSelf.buttons) {
                if ([current[@"id"] isEqualToString:btn[@"id"]]) current[@"haptic"] = pattern;
            }
            [weakSelf persistSlotState];
        };
        [weakSelf.navigationController pushViewController:picker animated:YES];
    }]];

    if (([type isEqualToString:RCWidgetTargetTypeWidgetButton] || [type isEqualToString:RCWidgetTargetTypeTrigger]) && ref.length) {
        [sheet addAction:[UIAlertAction actionWithTitle:@"Edit Actions" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            RCActionsViewController *vc = [[RCActionsViewController alloc] initWithTriggerKey:ref];
            [weakSelf.navigationController pushViewController:vc animated:YES];
        }]];
    }

    [sheet addAction:[UIAlertAction actionWithTitle:@"Remove Button" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *a) {
        [weakSelf.buttons removeObjectAtIndex:idx];
        [weakSelf persistSlotState];
        [weakSelf.tableView reloadData];
    }]];

    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self configurePopover:sheet forIndexPath:indexPath];
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)configurePopover:(UIAlertController *)sheet forIndexPath:(NSIndexPath *)indexPath {
    UIPopoverPresentationController *pop = sheet.popoverPresentationController;
    if (!pop) return;
    UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:indexPath];
    pop.sourceView = cell ?: self.view;
    pop.sourceRect = cell ? cell.bounds : CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1);
}

@end
