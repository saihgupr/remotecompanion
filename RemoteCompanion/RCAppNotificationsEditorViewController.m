#import "RCAppNotificationsEditorViewController.h"
#import "RCAppNotificationsCommand.h"
#import "RCAppPickerViewController.h"
#import "RCConfigManager.h"

@interface UIImage (RCANPrivateAppIcon)
+ (UIImage *)_applicationIconImageForBundleIdentifier:(NSString *)bundleIdentifier format:(int)format scale:(CGFloat)scale;
@end

static NSArray<NSNumber *> *RCANDurationPresets(void) {
    return @[@0, @900, @1800, @3600, @7200, @14400, @28800, @86400];
}

@interface RCAppNotificationsEditorViewController ()
@property (nonatomic, copy) NSString *mode;
@property (nonatomic, strong) NSMutableArray<NSString *> *selectedApps;
@property (nonatomic, assign) NSInteger durationSeconds;
@property (nonatomic, strong) UIBarButtonItem *saveItem;
@end

@implementation RCAppNotificationsEditorViewController

- (instancetype)initWithCommand:(NSString *)command {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) {
        RCAppNotificationsCommand *parsed = [RCAppNotificationsCommand commandWithString:command];
        _mode = parsed ? [parsed.mode copy] : @"mute";
        _selectedApps = parsed ? [parsed.apps mutableCopy] : [NSMutableArray array];
        _durationSeconds = parsed ? parsed.durationSeconds : 0;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"App Notifications";
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;

    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemCancel
        target:self action:@selector(cancelTapped)];
    self.saveItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemSave
        target:self action:@selector(saveTapped)];
    self.navigationItem.rightBarButtonItem = self.saveItem;
    [self updateSaveEnabled];

    if (@available(iOS 15.0, *)) {
        self.tableView.sectionHeaderTopPadding = 10;
    }
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    RCConfigManager *cm = [RCConfigManager sharedManager];
    CGFloat mainBG = [cm tweakValueForKey:@"mainBackground" defaultVal:0.09];
    UIColor *settingsBG = [cm tweakColorForKey:@"settingsBackground" defaultVal:mainBG];
    self.view.backgroundColor = settingsBG;
    self.tableView.backgroundColor = settingsBG;
    self.navigationController.navigationBar.backgroundColor = [cm tweakColorForKey:@"navBar" defaultVal:0.09];
    self.tableView.separatorColor = [cm tweakColorForKey:@"separators" defaultVal:0.30];
}

- (void)updateSaveEnabled {
    self.saveItem.enabled = [self.mode isEqualToString:@"unmute"] || self.selectedApps.count > 0;
}

- (void)closeEditor {
    if (self.presentingViewController) {
        [self dismissViewControllerAnimated:YES completion:nil];
    } else {
        [self.navigationController popViewControllerAnimated:YES];
    }
}

- (void)cancelTapped {
    [self closeEditor];
}

- (void)saveTapped {
    RCAppNotificationsCommand *cmd = [[RCAppNotificationsCommand alloc] initWithMode:self.mode
                                                                                apps:self.selectedApps
                                                                     durationSeconds:self.durationSeconds];
    if (self.onSave) self.onSave([cmd string]);
    [self closeEditor];
}

- (NSString *)displayNameForBundleId:(NSString *)bundleId {
    NSString *name = [[RCConfigManager sharedManager] nameForBundleId:bundleId];
    return name.length > 0 ? name : bundleId;
}

- (void)chooseApps {
    RCAppPickerViewController *picker = [[RCAppPickerViewController alloc] init];
    picker.title = @"Choose Apps";
    picker.allowsMultipleApps = YES;
    picker.allowsEmptySelection = YES;
    picker.selectedBundleIds = [self.selectedApps copy];
    __weak typeof(self) weakSelf = self;
    picker.onAppsSelected = ^(NSArray<NSString *> *names, NSArray<NSString *> *bundleIds) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf.selectedApps = [bundleIds mutableCopy] ?: [NSMutableArray array];
        [strongSelf updateSaveEnabled];
        [strongSelf.tableView reloadData];
    };
    [self.navigationController pushViewController:picker animated:YES];
}

- (void)promptCustomDuration {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Custom Duration"
                                                                   message:@"Enter a duration like 45m, 1h30m, or 3d. A plain number is treated as minutes."
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"e.g. 45m or 2h";
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Set" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSString *text = alert.textFields.firstObject.text;
        NSInteger secs = [RCAppNotificationsCommand parseDurationSeconds:text];
        self.durationSeconds = MAX(0, secs);
        [self.tableView reloadData];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

#pragma mark - Table View

- (BOOL)showsDuration {
    return ![self.mode isEqualToString:@"unmute"];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return [self showsDuration] ? 3 : 2;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return 3;
    if (section == 1) return 1 + self.selectedApps.count;
    return [RCANDurationPresets() count] + 1;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == 0) return @"Action";
    if (section == 1) return @"Apps";
    return @"Duration";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 1 && [self.mode isEqualToString:@"unmute"] && self.selectedApps.count == 0) {
        return @"Leave empty to unmute all currently muted apps.";
    }
    if (section == ([self showsDuration] ? 2 : 1)) {
        return @"Hides notifications from these apps inside SpringBoard without changing iOS Settings > Notifications or turning on a Focus mode.";
    }
    return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    RCConfigManager *cm = [RCConfigManager sharedManager];
    UIColor *rowBg = [cm tweakColorForKey:@"blockBackground" defaultVal:0.12];

    if (indexPath.section == 0) {
        NSArray *modes = @[@"mute", @"unmute", @"toggle"];
        NSArray *titles = @[@"Mute Notifications", @"Unmute Notifications", @"Toggle Notifications"];
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        cell.backgroundColor = rowBg;
        cell.textLabel.text = titles[indexPath.row];
        cell.textLabel.textColor = [UIColor labelColor];
        cell.accessoryType = [self.mode isEqualToString:modes[indexPath.row]] ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
        return cell;
    }

    if (indexPath.section == 1) {
        if (indexPath.row == 0) {
            UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
            cell.backgroundColor = rowBg;
            cell.textLabel.text = @"Choose Apps…";
            cell.textLabel.textColor = [UIColor systemBlueColor];
            cell.imageView.image = [UIImage systemImageNamed:@"plus.circle.fill"];
            cell.imageView.tintColor = [UIColor systemBlueColor];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
            return cell;
        }
        NSString *bundleId = self.selectedApps[indexPath.row - 1];
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
        cell.backgroundColor = rowBg;
        cell.textLabel.text = [self displayNameForBundleId:bundleId];
        cell.textLabel.textColor = [UIColor labelColor];
        cell.detailTextLabel.text = bundleId;
        cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
        cell.imageView.image = [UIImage _applicationIconImageForBundleIdentifier:bundleId format:0 scale:[UIScreen mainScreen].scale];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        return cell;
    }

    NSArray<NSNumber *> *presets = RCANDurationPresets();
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    cell.backgroundColor = rowBg;
    if (indexPath.row < (NSInteger)presets.count) {
        NSInteger secs = presets[indexPath.row].integerValue;
        cell.textLabel.text = [RCAppNotificationsCommand formatDurationSeconds:secs];
        cell.textLabel.textColor = [UIColor labelColor];
        cell.accessoryType = (self.durationSeconds == secs) ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    } else {
        BOOL isCustom = ![presets containsObject:@(self.durationSeconds)];
        cell.textLabel.text = @"Custom…";
        cell.textLabel.textColor = [UIColor systemBlueColor];
        cell.detailTextLabel.text = isCustom ? [RCAppNotificationsCommand formatDurationSeconds:self.durationSeconds] : nil;
        cell.accessoryType = isCustom ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    }
    return cell;
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return indexPath.section == 1 && indexPath.row > 0;
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle == UITableViewCellEditingStyleDelete && indexPath.section == 1 && indexPath.row > 0) {
        [self.selectedApps removeObjectAtIndex:indexPath.row - 1];
        [self updateSaveEnabled];
        [self.tableView reloadData];
    }
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0) {
        NSArray *modes = @[@"mute", @"unmute", @"toggle"];
        self.mode = modes[indexPath.row];
        [self updateSaveEnabled];
        [self.tableView reloadData];
        return;
    }
    if (indexPath.section == 1 && indexPath.row == 0) {
        [self chooseApps];
        return;
    }
    if (indexPath.section == 2) {
        NSArray<NSNumber *> *presets = RCANDurationPresets();
        if (indexPath.row < (NSInteger)presets.count) {
            self.durationSeconds = presets[indexPath.row].integerValue;
            [self.tableView reloadData];
        } else {
            [self promptCustomDuration];
        }
    }
}

@end
