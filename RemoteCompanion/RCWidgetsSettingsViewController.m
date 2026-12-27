#import "RCWidgetsSettingsViewController.h"
#import "RCWidgetEditorViewController.h"
#import "RCWidgetStore.h"
#import "RCConfigManager.h"
#import "RCServerClient.h"
#import "RCSettingsPageViewController.h"

typedef NS_ENUM(NSInteger, RCWidgetsSettingsSection) {
    RCWidgetsSettingsSectionAssistant = 0,
    RCWidgetsSettingsSectionSlots,
    RCWidgetsSettingsSectionTools,
    RCWidgetsSettingsSectionCount,
};

static NSString *const RCWidgetsRowRoutineChips = @"routineChips";
static NSString *const RCWidgetsRowSilenceDelay = @"silenceDelay";
static NSString *const RCWidgetsRowSlots = @"slots";

@interface RCWidgetsSettingsViewController ()
@property (nonatomic, strong) UITableView *tableView;
@end

@implementation RCWidgetsSettingsViewController

+ (NSArray<NSDictionary<NSString *, NSString *> *> *)searchEntries {
    return @[
        @{ @"title": @"Routine Chips", @"rowID": RCWidgetsRowRoutineChips },
        @{ @"title": @"Voice Auto-Send Silence", @"rowID": RCWidgetsRowSilenceDelay },
        @{ @"title": @"Button Widgets", @"rowID": RCWidgetsRowSlots },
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
    [[RCConfigManager sharedManager] loadConfig];
    [self.tableView reloadData];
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
    if (!ip) return;
    [self.tableView scrollToRowAtIndexPath:ip atScrollPosition:UITableViewScrollPositionMiddle animated:NO];
}

- (void)dealloc {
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

#pragma mark - Table Data Source

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return RCWidgetsSettingsSectionCount;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == RCWidgetsSettingsSectionAssistant) return 4;
    if (section == RCWidgetsSettingsSectionSlots) {
        NSInteger added = (NSInteger)[self addedSlots].count;
        return added + (added < RCWidgetSlotCount ? 1 : 0); // Add Widget
    }
    return 1;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == RCWidgetsSettingsSectionAssistant) return @"RC Assistant Widget";
    if (section == RCWidgetsSettingsSectionSlots) return @"Button Widgets";
    return @"Sync";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == RCWidgetsSettingsSectionAssistant) {
        return @"Talk opens live speech recognition right over the Home Screen, apps, or Lock Screen. Type opens a focused command bar above the keyboard.";
    }
    if (section == RCWidgetsSettingsSectionSlots) {
        return [NSString stringWithFormat:@"Long-press the Home Screen, tap +, and search RC to place a widget. Up to %ld button widgets can be added here.", (long)RCWidgetSlotCount];
    }
    return @"Changes sync automatically to WidgetKit through a secret-free snapshot. Use Reload Widgets Now if iOS hasn't refreshed a widget yet.";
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
            cell.textLabel.text = @"Add Widget";
            cell.textLabel.textColor = [UIColor systemBlueColor];
            cell.imageView.image = RCSettingsIcon(@"plus", [UIColor systemBlueColor]);
            return cell;
        }
        NSDictionary *slotDict = slots[(NSUInteger)indexPath.row];
        NSInteger slotNum = [slotDict[@"slot"] integerValue];
        NSString *title = [slotDict[@"title"] description];
        NSArray *buttons = slotDict[@"buttons"];
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
        [self applyCardStyleToCell:cell];
        NSString *slotLabel = [RCWidgetStore defaultTitleForSlot:slotNum];
        cell.textLabel.text = title.length ? title : slotLabel;
        cell.textLabel.textColor = [UIColor labelColor];
        NSString *countText = buttons.count == 1 ? @"1 button" : [NSString stringWithFormat:@"%lu buttons", (unsigned long)buttons.count];
        NSString *styleText = [RCWidgetStore displayNameForTileStyle:slotDict[@"tileStyle"]];
        NSString *detail = [NSString stringWithFormat:@"%@ · %@", countText, styleText];
        if (![cell.textLabel.text isEqualToString:slotLabel]) detail = [NSString stringWithFormat:@"%@ · %@", slotLabel, detail];
        cell.detailTextLabel.text = detail;
        cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
        cell.imageView.image = RCSettingsIcon(@"square.grid.2x2.fill", buttons.count > 0 ? [UIColor systemBlueColor] : [UIColor systemGrayColor]);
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
    UISwipeActionsConfiguration *configuration = [UISwipeActionsConfiguration configurationWithActions:@[remove]];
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
        NSInteger slot = adding ? [self addWidget] : [slots[(NSUInteger)indexPath.row][@"slot"] integerValue];
        if (slot == 0) return;
        RCWidgetEditorViewController *editor = [[RCWidgetEditorViewController alloc] initWithSlot:slot];
        [self.navigationController pushViewController:editor animated:YES];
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
