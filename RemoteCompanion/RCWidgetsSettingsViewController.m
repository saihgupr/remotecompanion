#import "RCWidgetsSettingsViewController.h"
#import "RCWidgetEditorViewController.h"
#import "RCWidgetStore.h"
#import "RCWidgetShare.h"
#import "RCWidgetTile.h"
#import "RCConfigManager.h"
#import "RCServerClient.h"
#import "RCBackup.h"
#import "RCSettingsPageViewController.h"
#import <notify.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

typedef NS_ENUM(NSInteger, RCWidgetsSettingsSection) {
    RCWidgetsSettingsSectionAssistant = 0,
    RCWidgetsSettingsSectionSlots,
    RCWidgetsSettingsSectionTools,
    RCWidgetsSettingsSectionCount,
};

static NSString *const RCWidgetsRowRoutineChips = @"routineChips";
static NSString *const RCWidgetsRowSilenceDelay = @"silenceDelay";
static NSString *const RCWidgetsRowSlots = @"slots";
static NSString *const RCWidgetsRowUpdateInterval = @"updateInterval";
static NSString *const RCWidgetsRowRefreshLimit = @"refreshLimit";

#pragma mark - Widget row

static const NSInteger RCWidgetStripPlaces = 4;
static const CGFloat RCWidgetStripPadding = 10.0;
static const CGFloat RCWidgetStripTileHeight = 66.0;

// A button widget: its name, and its buttons in one line that scrolls, whatever sizes it's placed in
@interface RCWidgetStripCell : UITableViewCell
@property (nonatomic, assign) NSInteger slot;
@property (nonatomic, copy, nullable) void (^onTap)(void); // on the buttons, where the table gets no taps
@end

@implementation RCWidgetStripCell {
    UILabel *_nameLabel;
    UILabel *_countLabel;
    UIScrollView *_strip;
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
    UIImageView *chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightSemibold]]];
    chevron.tintColor = [UIColor tertiaryLabelColor];
    for (UIView *view in @[_countLabel, chevron]) {
        [view setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [view setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    }
    for (UILabel *label in @[_nameLabel, _countLabel]) label.adjustsFontForContentSizeCategory = YES;
    UIStackView *top = [[UIStackView alloc] initWithArrangedSubviews:@[_nameLabel, _countLabel, chevron]];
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
        [_strip.topAnchor constraintEqualToAnchor:top.bottomAnchor constant:10],
        [_strip.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:16],
        [_strip.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-16],
        [_strip.heightAnchor constraintEqualToConstant:RCWidgetStripTileHeight + RCWidgetStripPadding * 2],
        bottom,
    ]];
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    return self;
}

- (void)stripTapped {
    if (self.onTap) self.onTap();
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self.contentView layoutIfNeeded]; // the strip's width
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
    _countLabel.text = count == 1 ? @"1 item" : [NSString stringWithFormat:@"%lu items", (unsigned long)count];
    self.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", _nameLabel.text, _countLabel.text];
    _shown = [RCWidgetStore slot:slotDict withValues:values];
    [self drawButtons];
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

#pragma mark - Screen

@interface RCWidgetsSettingsViewController () <UIDocumentPickerDelegate>
@property (nonatomic, strong) UITableView *tableView;
@end

@implementation RCWidgetsSettingsViewController {
    int _valuesToken;
}

+ (NSArray<NSDictionary<NSString *, NSString *> *> *)searchEntries {
    return @[
        @{ @"title": @"Routine Chips", @"rowID": RCWidgetsRowRoutineChips },
        @{ @"title": @"Voice Auto-Send Silence", @"rowID": RCWidgetsRowSilenceDelay },
        @{ @"title": @"Custom Widgets", @"rowID": RCWidgetsRowSlots },
        @{ @"title": @"Update Interval", @"rowID": RCWidgetsRowUpdateInterval },
        @{ @"title": @"Refresh Limit", @"rowID": RCWidgetsRowRefreshLimit },
    ];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Widgets";
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;

    self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStyleInsetGrouped];
    self.tableView.delegate = self;
    self.tableView.dataSource = self;
    self.tableView.translatesAutoresizingMaskIntoConstraints = NO;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 56.0;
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

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(applyTweaks) name:@"RCConfigTweaksChangedNotification" object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(configChanged) name:RCConfigChangedNotification object:nil];
    [self applyTweaks];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self watchValues];
    [[RCConfigManager sharedManager] loadConfig];
    [self.tableView reloadData];
}

// The rows show the values the tweak has, and new ones as they come
- (void)watchValues {
    if (_valuesToken) return;
    __weak typeof(self) weakSelf = self;
    notify_register_dispatch(RCWidgetValuesDarwinNotification.UTF8String, &_valuesToken, dispatch_get_main_queue(), ^(__unused int token) {
        if (weakSelf.view.window) [weakSelf updateValues];
    });
}

- (void)updateValues {
    NSDictionary *values = [RCWidgetStore savedValues];
    NSArray<NSDictionary *> *slots = [self addedSlots];
    for (UITableViewCell *cell in self.tableView.visibleCells) {
        if (![cell isKindOfClass:[RCWidgetStripCell class]]) continue;
        RCWidgetStripCell *row = (RCWidgetStripCell *)cell;
        for (NSDictionary *slot in slots) {
            if ([slot[@"slot"] integerValue] == row.slot) [row showSlot:slot values:values];
        }
    }
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    NSString *rowID = self.highlightRowID;
    if (!rowID) return;
    self.highlightRowID = nil;
    NSIndexPath *ip = nil;
    if ([rowID isEqualToString:RCWidgetsRowRoutineChips]) ip = [NSIndexPath indexPathForRow:0 inSection:RCWidgetsSettingsSectionAssistant];
    else if ([rowID isEqualToString:RCWidgetsRowSilenceDelay]) ip = [NSIndexPath indexPathForRow:1 inSection:RCWidgetsSettingsSectionAssistant];
    else if ([rowID isEqualToString:RCWidgetsRowSlots]) ip = [NSIndexPath indexPathForRow:0 inSection:RCWidgetsSettingsSectionSlots];
    else if ([rowID isEqualToString:RCWidgetsRowUpdateInterval]) ip = [NSIndexPath indexPathForRow:0 inSection:RCWidgetsSettingsSectionTools];
    else if ([rowID isEqualToString:RCWidgetsRowRefreshLimit]) ip = [NSIndexPath indexPathForRow:1 inSection:RCWidgetsSettingsSectionTools];
    if (!ip) return;
    [self.tableView scrollToRowAtIndexPath:ip atScrollPosition:UITableViewScrollPositionMiddle animated:NO];
}

- (void)dealloc {
    if (_valuesToken) notify_cancel(_valuesToken);
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)configChanged {
    [self.tableView reloadData];
}

- (void)applyTweaks {
    RCConfigManager *cm = [RCConfigManager sharedManager];
    CGFloat mainBG = [cm tweakValueForKey:@"mainBackground" defaultVal:0.09];
    UIColor *bg = [cm tweakColorForKey:@"settingsBackground" defaultVal:mainBG];
    self.view.backgroundColor = bg;
    self.tableView.backgroundColor = bg;
    self.tableView.separatorColor = [cm tweakColorForKey:@"separators" defaultVal:0.30];
    [self.tableView reloadData];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if ([self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection]) [self applyTweaks];
}

- (NSMutableDictionary<NSString *, id> *)editableWidgetsConfig {
    return [RCWidgetStore normalizedWidgetsConfig:[RCConfigManager sharedManager].widgetsConfig];
}

- (NSString *)labelForSilenceSeconds:(double)seconds {
    if (seconds <= 0.0) return @"Off";
    return [NSString stringWithFormat:@"%.1f s", seconds];
}

- (NSString *)labelForUpdateInterval:(NSInteger)seconds {
    return seconds == 60 ? @"1 Minute" : [NSString stringWithFormat:@"%ld Seconds", (long)seconds];
}

- (NSString *)labelForRefreshLimit:(NSInteger)limit {
    return [NSString stringWithFormat:@"%ld per Minute", (long)limit];
}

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

- (NSArray<NSDictionary<NSString *, id> *> *)addedSlots {
    return [RCWidgetStore addedSlotsInWidgets:[self editableWidgetsConfig]];
}

- (NSInteger)addWidget {
    NSMutableDictionary *widgets = [self editableWidgetsConfig];
    NSInteger slot = [RCWidgetStore addSlotToWidgets:widgets];
    if (slot) [RCConfigManager sharedManager].widgetsConfig = widgets;
    return slot;
}

- (void)editSlot:(NSInteger)slot {
    if (self.navigationController.topViewController != self) return; // tapped twice
    [self.navigationController pushViewController:[[RCWidgetEditorViewController alloc] initWithSlot:slot] animated:YES];
}

#pragma mark - Table Data Source

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return RCWidgetsSettingsSectionCount;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == RCWidgetsSettingsSectionAssistant) return 4;
    if (section == RCWidgetsSettingsSectionSlots) {
        NSInteger added = (NSInteger)[self addedSlots].count;
        return added + (added < RCWidgetSlotCount ? 2 : 0); // Add Widget and Import Widget
    }
    return 3;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == RCWidgetsSettingsSectionAssistant) return @"RC Assistant Widget";
    if (section == RCWidgetsSettingsSectionSlots) return @"Custom Widgets";
    return @"Sync";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == RCWidgetsSettingsSectionAssistant) {
        return @"Talk opens live speech recognition right over the Home Screen, apps, or Lock Screen. Type opens a focused command bar above the keyboard.";
    }
    if (section == RCWidgetsSettingsSectionSlots) {
        return [NSString stringWithFormat:@"Long-press the Home Screen, tap +, and search RC to place a widget. Up to %ld widgets can be added here.", (long)RCWidgetSlotCount];
    }
    return @"Update Interval is the shortest time between two automatic updates. Refresh Limit is how many times a minute Refresh Widgets can skip it. Updating more often can use more battery.\n\nChanges sync automatically to WidgetKit through a secret-free snapshot. Use Reload Widgets Now if iOS hasn't refreshed a widget yet.";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *widgets = [self editableWidgetsConfig];

    if (indexPath.section == RCWidgetsSettingsSectionAssistant) {
        NSDictionary *assistant = widgets[@"assistant"];
        if (indexPath.row == 0) {
            UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
            [self applyCardStyleToCell:cell];
            cell.textLabel.text = @"Show Routine Chips";
            cell.textLabel.textColor = [UIColor labelColor];
            cell.imageView.image = RCSettingsIcon(@"sparkles", [UIColor systemIndigoColor]);
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            UISwitch *toggle = [[UISwitch alloc] init];
            toggle.on = [assistant[@"showRoutineChips"] boolValue];
            [toggle addTarget:self action:@selector(routineChipsChanged:) forControlEvents:UIControlEventValueChanged];
            cell.accessoryView = toggle;
            return cell;
        }
        if (indexPath.row == 1) {
            UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
            [self applyCardStyleToCell:cell];
            cell.textLabel.text = @"Voice Auto-Send Silence";
            cell.textLabel.textColor = [UIColor labelColor];
            cell.detailTextLabel.text = [self labelForSilenceSeconds:[assistant[@"autoSendSilenceSeconds"] doubleValue]];
            cell.imageView.image = RCSettingsIcon(@"waveform", [UIColor systemBlueColor]);
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
            return cell;
        }
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        [self applyCardStyleToCell:cell];
        BOOL isTalk = (indexPath.row == 2);
        cell.textLabel.text = isTalk ? @"Test Overlay (Talk)" : @"Test Overlay (Type)";
        cell.textLabel.textColor = [UIColor systemBlueColor];
        cell.imageView.image = RCSettingsIcon(isTalk ? @"mic.fill" : @"keyboard", [UIColor systemBlueColor]);
        return cell;
    }

    if (indexPath.section == RCWidgetsSettingsSectionSlots) {
        NSArray *slots = [self addedSlots];
        if (indexPath.row >= (NSInteger)slots.count) {
            UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
            [self applyCardStyleToCell:cell];
            BOOL adding = indexPath.row == (NSInteger)slots.count;
            cell.textLabel.text = adding ? @"Add Widget" : @"Import Widget";
            cell.textLabel.textColor = [UIColor systemBlueColor];
            cell.imageView.image = RCSettingsIcon(adding ? @"plus" : @"square.and.arrow.down", [UIColor systemBlueColor]);
            return cell;
        }
        NSDictionary *slot = slots[(NSUInteger)indexPath.row];
        RCWidgetStripCell *cell = [[RCWidgetStripCell alloc] init];
        [self applyCardStyleToCell:cell];
        __weak typeof(self) weakSelf = self;
        NSInteger number = [slot[@"slot"] integerValue];
        cell.onTap = ^{ [weakSelf editSlot:number]; };
        [cell showSlot:slot values:[RCWidgetStore savedValues]];
        return cell;
    }

    if (indexPath.row < 2) {
        BOOL interval = indexPath.row == 0;
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
        [self applyCardStyleToCell:cell];
        cell.textLabel.text = interval ? @"Update Interval" : @"Refresh Limit";
        cell.textLabel.textColor = [UIColor labelColor];
        cell.detailTextLabel.text = interval ? [self labelForUpdateInterval:[widgets[@"updateInterval"] integerValue]] : [self labelForRefreshLimit:[widgets[@"refreshLimit"] integerValue]];
        cell.imageView.image = RCSettingsIcon(interval ? @"timer" : @"speedometer", interval ? [UIColor systemGreenColor] : [UIColor systemOrangeColor]);
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return cell;
    }
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    [self applyCardStyleToCell:cell];
    cell.textLabel.text = @"Reload Widgets Now";
    cell.textLabel.textColor = [UIColor systemBlueColor];
    cell.imageView.image = RCSettingsIcon(@"arrow.clockwise", [UIColor systemBlueColor]);
    return cell;
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSArray<NSDictionary *> *slots = [self addedSlots];
    if (indexPath.section != RCWidgetsSettingsSectionSlots || indexPath.row >= (NSInteger)slots.count) return nil;
    NSInteger slot = [slots[(NSUInteger)indexPath.row][@"slot"] integerValue];
    UIContextualAction *remove = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive title:@"Remove"
                                                                       handler:^(__unused UIContextualAction *action, __unused UIView *view, void (^done)(BOOL)) {
        [RCWidgetEditorViewController confirmRemovingSlot:slot from:self completion:^(BOOL removed) {
            done(NO); // the rows are loaded again, as Add Widget can come back
            if (removed) [self.tableView reloadData];
        }];
    }];
    UIContextualAction *share = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal title:@"Share"
                                                                      handler:^(__unused UIContextualAction *action, __unused UIView *view, void (^done)(BOOL)) {
        [RCWidgetShare shareSlot:slot from:self source:[tableView cellForRowAtIndexPath:indexPath]];
        done(YES);
    }];
    share.backgroundColor = [UIColor systemBlueColor];
    UISwipeActionsConfiguration *configuration = [UISwipeActionsConfiguration configurationWithActions:@[remove, share]];
    configuration.performsFirstActionWithFullSwipe = NO;
    return configuration;
}

#pragma mark - Table Delegate

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == RCWidgetsSettingsSectionAssistant) {
        if (indexPath.row == 1) {
            [self pickSilenceDelayFromIndexPath:indexPath];
        } else if (indexPath.row == 2 || indexPath.row == 3) {
            NSString *cmd = (indexPath.row == 2) ? @"assistant talk" : @"assistant type";
            [[RCServerClient sharedClient] executeCommand:cmd completion:^(__unused NSString *out, __unused NSError *err) {}];
        }
        return;
    }

    if (indexPath.section == RCWidgetsSettingsSectionSlots) {
        NSArray<NSDictionary *> *slots = [self addedSlots];
        BOOL adding = indexPath.row >= (NSInteger)slots.count;
        if (indexPath.row > (NSInteger)slots.count) {
            [self importWidget];
            return;
        }
        NSInteger slot = adding ? [self addWidget] : [slots[(NSUInteger)indexPath.row][@"slot"] integerValue];
        if (slot == 0) return;
        [self editSlot:slot];
        return;
    }

    if (indexPath.row < 2) {
        [self pickUpdateSettingFromIndexPath:indexPath];
        return;
    }

    [RCConfigManager sharedManager].widgetsConfig = [self editableWidgetsConfig];
    [RCWidgetStore requestTimelineReload];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Widgets Reloaded"
                                                                   message:@"Sent a fresh snapshot to WidgetKit."
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

#pragma mark - Import

- (void)importWidget {
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeJSON] asCopy:YES];
    picker.delegate = self;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)documentPicker:(__unused UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *url = urls.firstObject;
    if (!url) return;
    NSData *data = [NSData dataWithContentsOfURL:url];
    // The tweak can read what the app isn't allowed to
    if (!data) data = [[NSData alloc] initWithBase64EncodedString:[RCBackup sendTweakCommand:[@"read file " stringByAppendingString:url.path]] ?: @"" options:NSDataBase64DecodingIgnoreUnknownCharacters];
    NSError *error = nil;
    NSDictionary *widget = [RCWidgetShare widgetInData:data ?: [NSData data] error:&error];
    if (!widget) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Import Failed" message:error.localizedDescription preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    __weak typeof(self) weakSelf = self;
    RCWidgetImportViewController *review = [[RCWidgetImportViewController alloc] initWithWidget:widget added:^(NSInteger slot) {
        [weakSelf.tableView reloadData];
        if (slot) [weakSelf editSlot:slot];
    }];
    [self presentViewController:[[UINavigationController alloc] initWithRootViewController:review] animated:YES completion:nil];
}

#pragma mark - Actions

- (void)routineChipsChanged:(UISwitch *)sender {
    NSMutableDictionary *widgets = [self editableWidgetsConfig];
    NSMutableDictionary *assistant = [widgets[@"assistant"] mutableCopy];
    assistant[@"showRoutineChips"] = @(sender.on);
    widgets[@"assistant"] = assistant;
    [RCConfigManager sharedManager].widgetsConfig = widgets;
}

- (void)pickSilenceDelayFromIndexPath:(NSIndexPath *)indexPath {
    NSArray<NSNumber *> *options = @[@(0.8), @(1.2), @(1.8), @(2.5), @(0.0)];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Voice Auto-Send Silence"
                                                                   message:@"How long to wait after you stop speaking before sending automatically."
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSNumber *val in options) {
        double secs = val.doubleValue;
        [sheet addAction:[UIAlertAction actionWithTitle:[self labelForSilenceSeconds:secs] style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            NSMutableDictionary *widgets = [self editableWidgetsConfig];
            NSMutableDictionary *assistant = [widgets[@"assistant"] mutableCopy];
            assistant[@"autoSendSilenceSeconds"] = @(secs);
            widgets[@"assistant"] = assistant;
            [RCConfigManager sharedManager].widgetsConfig = widgets;
            [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:RCWidgetsSettingsSectionAssistant] withRowAnimation:UITableViewRowAnimationNone];
        }]];
    }
    [self presentSheet:sheet fromIndexPath:indexPath];
}

// The first row is Update Interval, the second Refresh Limit
- (void)pickUpdateSettingFromIndexPath:(NSIndexPath *)indexPath {
    BOOL interval = indexPath.row == 0;
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:interval ? @"Update Interval" : @"Refresh Limit" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSNumber *number in interval ? @[@2, @5, @10, @30, @60] : @[@10, @20, @30, @60]) {
        NSString *label = interval ? [self labelForUpdateInterval:number.integerValue] : [self labelForRefreshLimit:number.integerValue];
        [sheet addAction:[UIAlertAction actionWithTitle:label style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            NSMutableDictionary *widgets = [self editableWidgetsConfig];
            widgets[interval ? @"updateInterval" : @"refreshLimit"] = number;
            [RCConfigManager sharedManager].widgetsConfig = widgets;
            [self.tableView reloadRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationNone];
        }]];
    }
    [self presentSheet:sheet fromIndexPath:indexPath];
}

- (void)presentSheet:(UIAlertController *)sheet fromIndexPath:(NSIndexPath *)indexPath {
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    UIPopoverPresentationController *pop = sheet.popoverPresentationController;
    if (pop) {
        UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:indexPath];
        pop.sourceView = cell ?: self.view;
        pop.sourceRect = cell ? cell.bounds : CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1);
    }
    [self presentViewController:sheet animated:YES completion:nil];
}

@end
