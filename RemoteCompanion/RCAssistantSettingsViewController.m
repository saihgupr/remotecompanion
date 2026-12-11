#import "RCAssistantSettingsViewController.h"
#import "RCConfigManager.h"
#import "RCServerClient.h"
#import "RCSettingsPageViewController.h"

typedef NS_ENUM(NSInteger, RCAssistantSettingsSection) {
    RCAssistantSettingsSectionMusicPlayer = 0,
    RCAssistantSettingsSectionSecurity,
    RCAssistantSettingsSectionAliases,
    RCAssistantSettingsSectionCount,
};

static NSString *const RCAssistantRowMusicPlayer = @"musicPlayer";
static NSString *const RCAssistantRowAllowUnlock = @"allowUnlock";
static NSString *const RCAssistantRowAliases = @"aliases";

@interface RCAssistantSettingsViewController ()
@property (nonatomic, strong) UITableView *tableView;
@end

@implementation RCAssistantSettingsViewController

+ (NSArray<NSArray<id> *> *)musicPlayerChoices {
    return @[
        @[@"auto",    @"Auto",    @"sparkles",            [UIColor systemPurpleColor]],
        @[@"spotify", @"Spotify", @"music.note",          [UIColor systemGreenColor]],
        @[@"music",   @"Music",   @"music.quarternote.3", [UIColor systemPinkColor]],
    ];
}

+ (NSString *)titleForMusicPlayer:(NSString *)player {
    NSString *low = [player isKindOfClass:[NSString class]] ? [player lowercaseString] : @"";
    for (NSArray *choice in [self musicPlayerChoices]) {
        if ([choice[0] isEqualToString:low]) return choice[1];
    }
    return @"Auto";
}

+ (NSArray<NSDictionary<NSString *, NSString *> *> *)searchEntries {
    return @[
        @{ @"title": @"Default Music Player", @"rowID": RCAssistantRowMusicPlayer },
        @{ @"title": @"Allow Unlock",         @"rowID": RCAssistantRowAllowUnlock },
        @{ @"title": @"Aliases",              @"rowID": RCAssistantRowAliases },
    ];
}

- (void)viewDidLoad {
    [super viewDidLoad];

    self.title = @"Smart Assistant";
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.navigationController.navigationBar.tintColor = [UIColor labelColor];
    self.view.backgroundColor = [UIColor systemGroupedBackgroundColor];

    self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStyleInsetGrouped];
    self.tableView.delegate = self;
    self.tableView.dataSource = self;
    self.tableView.translatesAutoresizingMaskIntoConstraints = NO;
    self.tableView.rowHeight = 50;
    self.tableView.estimatedRowHeight = 56;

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

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(handleTweaksChanged:)
                                                 name:@"RCConfigTweaksChangedNotification"
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(handleConfigChanged:)
                                                 name:RCConfigChangedNotification
                                               object:nil];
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

    NSIndexPath *indexPath = nil;
    if ([rowID isEqualToString:RCAssistantRowMusicPlayer]) {
        indexPath = [NSIndexPath indexPathForRow:0 inSection:RCAssistantSettingsSectionMusicPlayer];
    } else if ([rowID isEqualToString:RCAssistantRowAllowUnlock]) {
        indexPath = [NSIndexPath indexPathForRow:0 inSection:RCAssistantSettingsSectionSecurity];
    } else if ([rowID isEqualToString:RCAssistantRowAliases]) {
        indexPath = [NSIndexPath indexPathForRow:0 inSection:RCAssistantSettingsSectionAliases];
    }
    if (!indexPath) return;

    [self.tableView scrollToRowAtIndexPath:indexPath atScrollPosition:UITableViewScrollPositionMiddle animated:NO];
    UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:indexPath];
    if (!cell) return;
    UIColor *background = cell.backgroundColor;
    cell.backgroundColor = [[RCConfigManager sharedManager] tweakColorForKey:@"selectionHighlight" defaultVal:0.15];
    [UIView animateWithDuration:0.6 delay:0.8 options:0 animations:^{
        cell.backgroundColor = background;
    } completion:nil];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)handleTweaksChanged:(NSNotification *)note {
    [self applyTweaks];
}

- (void)handleConfigChanged:(NSNotification *)note {
    [self.tableView reloadData];
}

- (void)applyTweaks {
    RCConfigManager *cm = [RCConfigManager sharedManager];
    CGFloat mainBG = [cm tweakValueForKey:@"mainBackground" defaultVal:0.09];
    UIColor *settingsBG = [cm tweakColorForKey:@"settingsBackground" defaultVal:mainBG];
    self.view.backgroundColor = settingsBG;
    self.tableView.backgroundColor = settingsBG;
    self.navigationController.navigationBar.backgroundColor = [cm tweakColorForKey:@"navBar" defaultVal:0.09];
    self.tableView.separatorColor = [cm tweakColorForKey:@"separators" defaultVal:0.30];
    [self.tableView reloadData];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (@available(iOS 13.0, *)) {
        if ([self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection]) {
            [self applyTweaks];
        }
    }
}

#pragma mark - Helpers

- (NSArray<NSString *> *)sortedAliasPhrases {
    NSDictionary<NSString *, NSString *> *aliases = [RCConfigManager sharedManager].assistantAliases;
    return [aliases.allKeys sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
}

- (NSString *)jsonCommand:(NSString *)subcommand payload:(NSDictionary *)payload {
    NSData *data = [NSJSONSerialization dataWithJSONObject:payload options:0 error:nil];
    if (!data) return nil;
    NSString *json = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    if (!json.length) return nil;
    return [NSString stringWithFormat:@"%@ %@", subcommand, json];
}

- (void)showErrorAlertWithTitle:(NSString *)title message:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                   message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (NSString *)savedPhraseFromAliasSetOutput:(NSString *)output fallback:(NSString *)fallback {
    NSString *prefix = @"Saved alias: \"";
    NSRange start = [output rangeOfString:prefix];
    if (start.location != NSNotFound) {
        NSUInteger from = NSMaxRange(start);
        NSRange end = [output rangeOfString:@"\" -> " options:0 range:NSMakeRange(from, output.length - from)];
        if (end.location != NSNotFound) {
            return [output substringWithRange:NSMakeRange(from, end.location - from)];
        }
    }
    return [[fallback stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString];
}

- (void)promptAliasEditingPhrase:(nullable NSString *)existingPhrase existingCommand:(nullable NSString *)existingCommand {
    BOOL isEdit = (existingPhrase.length > 0);
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:(isEdit ? @"Edit Alias" : @"Add Alias")
                                                                   message:@"Enter a phrase to recognize and the RemoteCompanion command it should run."
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"Phrase (e.g. goodnight)";
        field.text = existingPhrase ?: @"";
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"Command (e.g. dnd on; brightness 15; lock)";
        field.text = existingCommand ?: @"";
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
        field.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];

    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Save" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        NSString *phrase = [alert.textFields[0].text ?: @"" stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        NSString *command = [alert.textFields[1].text ?: @"" stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (!phrase.length || !command.length) {
            [weakSelf showErrorAlertWithTitle:@"Missing Fields" message:@"Enter both a phrase and a command."];
            return;
        }
        [weakSelf saveAliasPhrase:phrase command:command replacingPhrase:existingPhrase];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)saveAliasPhrase:(NSString *)phrase command:(NSString *)command replacingPhrase:(nullable NSString *)oldPhrase {
    NSString *cmd = [self jsonCommand:@"assistant alias-set" payload:@{@"phrase": phrase, @"command": command}];
    if (!cmd) return;

    __weak typeof(self) weakSelf = self;
    [[RCServerClient sharedClient] executeCommand:cmd completion:^(NSString * _Nullable output, NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            NSString *trimmed = [output stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
            if (error || [trimmed hasPrefix:@"Error:"] || !trimmed.length) {
                NSString *msg = trimmed.length ? trimmed : (error.localizedDescription ?: @"Could not save alias.");
                if ([msg hasPrefix:@"Error: "]) msg = [msg substringFromIndex:7];
                [weakSelf showErrorAlertWithTitle:@"Invalid Alias" message:msg];
                return;
            }

            NSString *savedPhrase = [weakSelf savedPhraseFromAliasSetOutput:trimmed fallback:phrase];
            if (oldPhrase.length > 0 && ![oldPhrase isEqualToString:savedPhrase]) {
                NSString *rmCmd = [weakSelf jsonCommand:@"assistant alias-remove" payload:@{@"phrase": oldPhrase}];
                if (rmCmd) {
                    [[RCServerClient sharedClient] executeCommand:rmCmd completion:^(__unused NSString *out2, __unused NSError *err2) {
                        dispatch_async(dispatch_get_main_queue(), ^{
                            [[RCConfigManager sharedManager] loadConfig];
                            [weakSelf.tableView reloadData];
                        });
                    }];
                    return;
                }
            }

            [[RCConfigManager sharedManager] loadConfig];
            [weakSelf.tableView reloadData];
        });
    }];
}

- (void)removeAliasPhrase:(NSString *)phrase {
    NSString *cmd = [self jsonCommand:@"assistant alias-remove" payload:@{@"phrase": phrase}];
    if (!cmd) return;

    __weak typeof(self) weakSelf = self;
    [[RCServerClient sharedClient] executeCommand:cmd completion:^(NSString * _Nullable output, NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            NSString *trimmed = [output stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
            if (error || [trimmed hasPrefix:@"Error:"]) {
                NSString *msg = trimmed.length ? trimmed : (error.localizedDescription ?: @"Could not remove alias.");
                if ([msg hasPrefix:@"Error: "]) msg = [msg substringFromIndex:7];
                [weakSelf showErrorAlertWithTitle:@"Error" message:msg];
                return;
            }
            [[RCConfigManager sharedManager] loadConfig];
            [weakSelf.tableView reloadData];
        });
    }];
}

#pragma mark - Table View Data Source

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return RCAssistantSettingsSectionCount;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == RCAssistantSettingsSectionMusicPlayer) return [[self class] musicPlayerChoices].count;
    if (section == RCAssistantSettingsSectionSecurity) return 1;
    return [self sortedAliasPhrases].count + 1;
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    NSString *title = nil;
    NSString *symbol = nil;
    if (section == RCAssistantSettingsSectionMusicPlayer) {
        title = @"DEFAULT MUSIC PLAYER";
        symbol = @"music.note.list";
    } else if (section == RCAssistantSettingsSectionSecurity) {
        title = @"SECURITY";
        symbol = @"lock.shield.fill";
    } else {
        title = @"ALIASES";
        symbol = [UIImage systemImageNamed:@"text.quote"] ? @"text.quote" : @"list.bullet";
    }

    CGFloat height = [self tableView:tableView heightForHeaderInSection:section];
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, tableView.bounds.size.width, height)];
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(42, height - 24, tableView.bounds.size.width - 62, 20)];
    label.text = title;
    label.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    label.textColor = [UIColor secondaryLabelColor];
    [header addSubview:label];

    UIImage *image = [UIImage systemImageNamed:symbol withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightSemibold]];
    if (image) {
        UIImageView *icon = [[UIImageView alloc] initWithImage:image];
        icon.tintColor = [UIColor secondaryLabelColor];
        icon.contentMode = UIViewContentModeCenter;
        icon.frame = CGRectMake(20, label.frame.origin.y, 16, 20);
        [header addSubview:icon];
    }
    return header;
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    return section == 0 ? 32.0 : 38.0;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == RCAssistantSettingsSectionMusicPlayer) {
        return @"Used when you say \"play <name>\" without naming an app. Auto picks the installed music add-on if only one is present.";
    }
    if (section == RCAssistantSettingsSectionSecurity) {
        return @"Allows Smart Assistant commands to unlock the device using your saved passcode.";
    }
    return @"Map custom phrases to allowed RemoteCompanion commands (for example, \"goodnight\" -> \"dnd on; brightness 15; lock\"). Swipe left to remove an alias.";
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == RCAssistantSettingsSectionAliases) {
        NSArray<NSString *> *phrases = [self sortedAliasPhrases];
        if (indexPath.row < (NSInteger)phrases.count) return UITableViewAutomaticDimension;
    }
    return RCSettingsRowHeight(tableView, [self tableView:tableView cellForRowAtIndexPath:indexPath]);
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

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    RCConfigManager *cm = [RCConfigManager sharedManager];

    if (indexPath.section == RCAssistantSettingsSectionMusicPlayer) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        [self applyCardStyleToCell:cell];

        NSArray *choice = [[self class] musicPlayerChoices][indexPath.row];
        cell.textLabel.text = choice[1];
        cell.textLabel.textColor = [UIColor labelColor];
        cell.textLabel.numberOfLines = 0;
        cell.imageView.image = RCSettingsIcon(choice[2], choice[3]);
        cell.accessoryType = [cm.assistantDefaultMusicPlayer isEqualToString:choice[0]] ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
        return cell;
    }

    if (indexPath.section == RCAssistantSettingsSectionSecurity) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        [self applyCardStyleToCell:cell];

        cell.textLabel.text = @"Allow Unlock";
        cell.textLabel.textColor = [UIColor labelColor];
        cell.textLabel.numberOfLines = 0;
        cell.imageView.image = RCSettingsIcon(@"lock.open.fill", [UIColor systemOrangeColor]);
        cell.selectionStyle = UITableViewCellSelectionStyleNone;

        UISwitch *toggle = [[UISwitch alloc] init];
        toggle.on = cm.assistantAllowUnlock;
        [toggle addTarget:self action:@selector(allowUnlockChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = toggle;
        return cell;
    }

    NSArray<NSString *> *phrases = [self sortedAliasPhrases];
    if (indexPath.row < (NSInteger)phrases.count) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
        [self applyCardStyleToCell:cell];

        NSString *phrase = phrases[indexPath.row];
        NSString *command = cm.assistantAliases[phrase] ?: @"";
        cell.textLabel.text = phrase;
        cell.textLabel.textColor = [UIColor labelColor];
        cell.textLabel.numberOfLines = 0;
        cell.detailTextLabel.text = command;
        cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
        cell.detailTextLabel.font = [UIFont monospacedSystemFontOfSize:13 weight:UIFontWeightRegular];
        cell.detailTextLabel.numberOfLines = 2;
        NSString *quoteSym = [UIImage systemImageNamed:@"text.quote"] ? @"text.quote" : @"list.bullet";
        cell.imageView.image = RCSettingsIcon(quoteSym, [UIColor systemBlueColor]);
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return cell;
    }

    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    [self applyCardStyleToCell:cell];
    cell.textLabel.text = @"Add Alias";
    cell.textLabel.textColor = [UIColor systemBlueColor];
    cell.textLabel.numberOfLines = 0;
    cell.imageView.image = RCSettingsIcon(@"plus", [UIColor systemBlueColor]);
    return cell;
}

#pragma mark - Table View Delegate

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    RCConfigManager *cm = [RCConfigManager sharedManager];

    if (indexPath.section == RCAssistantSettingsSectionMusicPlayer) {
        NSString *choice = [[self class] musicPlayerChoices][indexPath.row][0];
        cm.assistantDefaultMusicPlayer = choice;
        [tableView reloadSections:[NSIndexSet indexSetWithIndex:RCAssistantSettingsSectionMusicPlayer] withRowAnimation:UITableViewRowAnimationNone];
        return;
    }

    if (indexPath.section == RCAssistantSettingsSectionAliases) {
        NSArray<NSString *> *phrases = [self sortedAliasPhrases];
        if (indexPath.row < (NSInteger)phrases.count) {
            NSString *phrase = phrases[indexPath.row];
            [self promptAliasEditingPhrase:phrase existingCommand:cm.assistantAliases[phrase]];
        } else {
            [self promptAliasEditingPhrase:nil existingCommand:nil];
        }
    }
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section != RCAssistantSettingsSectionAliases) {
        return [UISwipeActionsConfiguration configurationWithActions:@[]];
    }
    NSArray<NSString *> *phrases = [self sortedAliasPhrases];
    if (indexPath.row >= (NSInteger)phrases.count) {
        return [UISwipeActionsConfiguration configurationWithActions:@[]];
    }
    NSString *phrase = phrases[indexPath.row];
    __weak typeof(self) weakSelf = self;
    UIContextualAction *remove = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive title:@"Remove" handler:^(__unused UIContextualAction *action, __unused UIView *view, void (^done)(BOOL)) {
        [weakSelf removeAliasPhrase:phrase];
        done(YES);
    }];
    return [UISwipeActionsConfiguration configurationWithActions:@[remove]];
}

#pragma mark - Actions

- (void)allowUnlockChanged:(UISwitch *)sender {
    [RCConfigManager sharedManager].assistantAllowUnlock = sender.on;
}

@end
