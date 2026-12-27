#import "RCControlCenterTriggerViewController.h"
#import "RCSymbolPickerViewController.h"
#import "RCConfigManager.h"
#import "RCActionsViewController.h"
#import "RCTriggersViewController.h"
#import <objc/message.h>

NSString *const RCControlCenterButtonKeyPrefix = @"trigger_cc_button_";
NSString *const RCControlCenterButtonHoldKeyPrefix = @"trigger_cc_button_hold_";
static NSString *const kRCDefaultButtonIcon = @"bolt.fill";

@interface RCControlCenterTriggerViewController ()
@property (nonatomic, copy) NSString *triggerKey; // parent button key, nil when adding
@property (nonatomic, assign) NSInteger nextNumber;
@property (nonatomic, copy) NSString *buttonName;
@property (nonatomic, copy) NSString *iconName;
@property (nonatomic, assign) BOOL addLongPressOnCreate;
@end

@implementation RCControlCenterTriggerViewController

+ (BOOL)isHoldTriggerKey:(NSString *)triggerKey {
    return [triggerKey hasPrefix:RCControlCenterButtonHoldKeyPrefix];
}

+ (NSString *)buttonKeyForTriggerKey:(NSString *)triggerKey {
    if ([self isHoldTriggerKey:triggerKey]) {
        NSString *suffix = [triggerKey substringFromIndex:RCControlCenterButtonHoldKeyPrefix.length];
        return [RCControlCenterButtonKeyPrefix stringByAppendingString:suffix];
    }
    return [triggerKey hasPrefix:RCControlCenterButtonKeyPrefix] ? triggerKey : nil;
}

+ (NSString *)holdKeyForButtonKey:(NSString *)buttonKey {
    NSString *base = [self buttonKeyForTriggerKey:buttonKey];
    if (!base.length || base.length <= RCControlCenterButtonKeyPrefix.length) return nil;
    NSString *suffix = [base substringFromIndex:RCControlCenterButtonKeyPrefix.length];
    return [RCControlCenterButtonHoldKeyPrefix stringByAppendingString:suffix];
}

- (instancetype)initWithTriggerKey:(NSString *)triggerKey {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) {
        NSString *buttonKey = triggerKey ? ([RCControlCenterTriggerViewController buttonKeyForTriggerKey:triggerKey] ?: triggerKey) : nil;
        _triggerKey = [buttonKey copy];
        _iconName = kRCDefaultButtonIcon;
        _buttonName = @"";
        if (buttonKey) {
            RCConfigManager *config = [RCConfigManager sharedManager];
            NSDictionary *data = [config triggerDataForKey:buttonKey];
            if ([data[@"icon"] length]) _iconName = data[@"icon"];
            _buttonName = [config customNameForTrigger:buttonKey] ?: @"";
        } else {
            _nextNumber = [self nextButtonNumber];
        }
    }
    return self;
}

- (instancetype)init {
    return [self initWithTriggerKey:nil];
}

#pragma mark - Button Keys

- (NSString *)keyForNumber:(NSInteger)number {
    return [NSString stringWithFormat:@"%@%ld", RCControlCenterButtonKeyPrefix, (long)number];
}

- (NSInteger)nextButtonNumber {
    NSInteger maxNum = 0;
    RCConfigManager *config = [RCConfigManager sharedManager];
    for (NSString *key in [config allConfiguredTriggerKeys]) {
        if (![key hasPrefix:RCControlCenterButtonKeyPrefix] || [RCControlCenterTriggerViewController isHoldTriggerKey:key]) continue;
        NSInteger n = [[key substringFromIndex:RCControlCenterButtonKeyPrefix.length] integerValue];
        if (n > maxNum) maxNum = n;
    }
    NSInteger candidate = maxNum + 1;
    while ([config triggerDataForKey:[self keyForNumber:candidate]]) {
        candidate++;
    }
    return candidate;
}

- (NSString *)defaultPlaceholderName {
    if (self.triggerKey) {
        return [[RCConfigManager sharedManager] defaultNameForTrigger:self.triggerKey];
    }
    return [NSString stringWithFormat:@"Control Center Button %ld", (long)self.nextNumber];
}

- (NSString *)holdTriggerKey {
    return self.triggerKey ? [RCControlCenterTriggerViewController holdKeyForButtonKey:self.triggerKey] : nil;
}

- (NSDictionary *)holdTriggerData {
    NSString *holdKey = [self holdTriggerKey];
    return holdKey ? [[RCConfigManager sharedManager] triggerDataForKey:holdKey] : nil;
}

#pragma mark - View

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Control Center Button";
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:self.triggerKey ? @"Save" : @"Add"
                                                                              style:UIBarButtonItemStyleDone
                                                                             target:self
                                                                             action:@selector(save)];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(applyTweaks) name:@"RCConfigTweaksChangedNotification" object:nil];
    [self applyTweaks];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];
}

- (void)applyTweaks {
    RCConfigManager *cm = [RCConfigManager sharedManager];
    UIColor *bg = [cm tweakColorForKey:@"mainBackground" defaultVal:0.09];
    self.view.backgroundColor = bg;
    self.tableView.backgroundColor = bg;
    self.tableView.separatorColor = [cm tweakColorForKey:@"separators" defaultVal:0.30];
    [self.tableView reloadData];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if ([self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection]) [self applyTweaks];
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 2;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return 2;
    if (!self.triggerKey) return 1;
    return [self holdTriggerData] ? 2 : 1;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? @"Button" : @"Long Press";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 1) {
        return @"Hold the same button in Control Center for half a second to run a second sequence of actions. It stays one button in Settings > Control Center.";
    }
    if (![RCConfigManager controlCenterSupportInstalled]) {
        return @"CCSupport isn't installed, and it's what puts the button in Control Center. Install it from Havoc or your package manager, then add the button in Settings > Control Center.";
    }
    return @"Tapping the button in Control Center runs this trigger's actions. Once saved, add it under this name in Settings > Control Center.";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    if (indexPath.section == 0) {
        if (indexPath.row == 0) {
            cell.textLabel.text = @"Name";
            cell.detailTextLabel.text = self.buttonName.length ? self.buttonName : [self defaultPlaceholderName];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
            return cell;
        }
        cell.textLabel.text = @"Icon";
        cell.imageView.image = [UIImage systemImageNamed:self.iconName] ?: [UIImage systemImageNamed:kRCDefaultButtonIcon];
        cell.imageView.tintColor = [UIColor systemBlueColor];
        cell.detailTextLabel.text = self.iconName;
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return cell;
    }

    if (!self.triggerKey) {
        cell.textLabel.text = @"Add Long Press Actions";
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        UISwitch *toggle = [[UISwitch alloc] init];
        toggle.on = self.addLongPressOnCreate;
        [toggle addTarget:self action:@selector(longPressCreateToggled:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = toggle;
        return cell;
    }

    NSDictionary *holdData = [self holdTriggerData];
    if (!holdData) {
        cell.textLabel.text = @"Add Long Press Actions";
        cell.textLabel.textColor = [UIColor systemBlueColor];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return cell;
    }
    if (indexPath.row == 0) {
        NSArray *actions = [holdData[@"actions"] isKindOfClass:[NSArray class]] ? holdData[@"actions"] : @[];
        cell.textLabel.text = @"Long Press Actions";
        cell.detailTextLabel.text = actions.count == 0 ? @"None" : [NSString stringWithFormat:@"%lu %@", (unsigned long)actions.count, actions.count == 1 ? @"action" : @"actions"];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return cell;
    }
    cell.textLabel.text = @"Remove Long Press";
    cell.textLabel.textColor = [UIColor systemRedColor];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0) {
        if (indexPath.row == 0) [self editName];
        else [self chooseIcon];
        return;
    }
    if (!self.triggerKey) return;
    if (indexPath.row == 0) {
        [self openOrCreateHoldActions];
    } else {
        [self confirmRemoveHoldActions];
    }
}

- (void)longPressCreateToggled:(UISwitch *)sender {
    self.addLongPressOnCreate = sender.on;
}

- (void)openOrCreateHoldActions {
    NSString *holdKey = [self holdTriggerKey];
    if (!holdKey.length) return;
    RCConfigManager *config = [RCConfigManager sharedManager];
    if (![config triggerDataForKey:holdKey]) {
        [config updateTrigger:holdKey withData:@{ @"enabled": @YES, @"actions": @[] }];
        [self.tableView reloadData];
    }
    NSArray *vcs = self.navigationController.viewControllers;
    NSUInteger index = [vcs indexOfObject:self];
    if (index != NSNotFound && index > 0 && [vcs[index - 1] isKindOfClass:[RCActionsViewController class]]) {
        RCActionsViewController *prev = vcs[index - 1];
        if ([prev.triggerKey isEqualToString:holdKey]) {
            [self.navigationController popViewControllerAnimated:YES];
            return;
        }
    }
    RCActionsViewController *actionsVC = [[RCActionsViewController alloc] initWithTriggerKey:holdKey];
    [self.navigationController pushViewController:actionsVC animated:YES];
}

- (void)confirmRemoveHoldActions {
    NSString *holdKey = [self holdTriggerKey];
    if (!holdKey.length) return;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Remove Long Press?"
                                                                   message:@"The button stays in Control Center. Its long-press actions will be deleted."
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Remove" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        [[RCConfigManager sharedManager] removeTrigger:holdKey];
        NSArray *vcs = self.navigationController.viewControllers;
        NSUInteger index = [vcs indexOfObject:self];
        if (index != NSNotFound && index > 0 && [vcs[index - 1] isKindOfClass:[RCActionsViewController class]]) {
            RCActionsViewController *prev = vcs[index - 1];
            if ([prev.triggerKey isEqualToString:holdKey]) {
                // Pop past the deleted hold trigger's editor
                if (index >= 2) [self.navigationController popToViewController:vcs[index - 2] animated:YES];
                else [self.navigationController popToRootViewControllerAnimated:YES];
                return;
            }
        }
        [self.tableView reloadData];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)editName {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Name" message:nil preferredStyle:UIAlertControllerStyleAlert];
    NSString *placeholder = [self defaultPlaceholderName];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.text = self.buttonName;
        field.placeholder = placeholder;
        field.autocapitalizationType = UITextAutocapitalizationTypeWords;
        field.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        self.buttonName = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
        [self.tableView reloadData];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)chooseIcon {
    RCSymbolPickerViewController *picker = [[RCSymbolPickerViewController alloc] initWithSelectedSymbol:self.iconName allowsNone:NO];
    __weak typeof(self) weakSelf = self;
    picker.onPick = ^(NSString *name) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf.iconName = name.length ? name : kRCDefaultButtonIcon;
        [strongSelf.tableView reloadData];
    };
    [self.navigationController pushViewController:picker animated:YES];
}

#pragma mark - Save

- (void)save {
    RCConfigManager *config = [RCConfigManager sharedManager];
    NSString *key = self.triggerKey ?: [self keyForNumber:[self nextButtonNumber]];
    NSString *trimmed = [self.buttonName stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *defaultName = [NSString stringWithFormat:@"Control Center Button %@", [key substringFromIndex:RCControlCenterButtonKeyPrefix.length]];
    NSString *name = trimmed.length ? trimmed : defaultName;

    if (self.triggerKey) {
        NSMutableDictionary *data = [[config triggerDataForKey:key] mutableCopy] ?: [NSMutableDictionary dictionary];
        data[@"name"] = name;
        if (trimmed.length) {
            data[@"customName"] = trimmed;
        } else {
            [data removeObjectForKey:@"customName"];
        }
        data[@"icon"] = self.iconName;
        if (!data[@"actions"]) data[@"actions"] = @[];
        if (!data[@"enabled"]) data[@"enabled"] = @YES;
        [config updateTrigger:key withData:data];
        NSArray *vcs = self.navigationController.viewControllers;
        NSUInteger index = [vcs indexOfObject:self];
        if (index != NSNotFound && index > 0 && [vcs[index - 1] isKindOfClass:[RCActionsViewController class]]) {
            RCActionsViewController *actionsVC = vcs[index - 1];
            actionsVC.title = [config displayNameForTrigger:actionsVC.triggerKey];
            SEL wrapSel = NSSelectorFromString(@"updateWrappedTitle");
            if ([actionsVC respondsToSelector:wrapSel]) {
                ((void (*)(id, SEL))objc_msgSend)(actionsVC, wrapSel);
            }
        }
        [self.navigationController popViewControllerAnimated:YES];
        return;
    }

    NSMutableDictionary *data = [@{
        @"name": name,
        @"icon": self.iconName,
        @"enabled": @YES,
        @"actions": @[]
    } mutableCopy];
    if (trimmed.length) data[@"customName"] = trimmed;
    [config updateTrigger:key withData:data];
    if (self.addLongPressOnCreate) {
        NSString *holdKey = [RCControlCenterTriggerViewController holdKeyForButtonKey:key];
        if (holdKey.length && ![config triggerDataForKey:holdKey]) {
            [config updateTrigger:holdKey withData:@{ @"enabled": @YES, @"actions": @[] }];
        }
    }
    [RCTriggersViewController replaceFlowScreen:self withTriggerKey:key];
}

@end
