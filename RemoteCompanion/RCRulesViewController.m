#import "RCRulesViewController.h"
#import "RCStrings.h"
#import "RCConfigManager.h"
#import "RCTriggerCatalog.h"
#import "RCTriggerPickerViewController.h"
#import "RCRuleEditorViewController.h"

static NSString *RCRuleConditionSummary(NSDictionary *condition) {
    if (![condition isKindOfClass:[NSDictionary class]]) return @"Condition";
    NSString *key = [condition[@"conditionKey"] description] ?: @"";
    NSString *title = [condition[@"conditionTitle"] description] ?: @"Condition";
    NSString *value = [condition[@"expectedTitle"] description];
    if (!value.length) value = [condition[@"expectedValue"] description];
    if ([key isEqualToString:@"variable"]) {
        NSString *name = [condition[@"variable"] description] ?: @"Variable";
        return [NSString stringWithFormat:@"%@ %@", name, value ?: @""];
    }
    if (value.length) return [NSString stringWithFormat:@"%@: %@", title, value];
    return title;
}

@implementation RCRulesViewController

- (instancetype)init {
    return [super initWithStyle:UITableViewStyleInsetGrouped];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = RCLocalized(@"Rules");
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeAlways;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 64;
    self.tableView.backgroundColor = [UIColor systemGroupedBackgroundColor];

    UIBarButtonItem *add = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"plus"]
                                                            style:UIBarButtonItemStylePlain
                                                           target:self
                                                           action:@selector(addRule)];
    add.accessibilityLabel = RCLocalized(@"Add Rule");
    self.navigationItem.rightBarButtonItem = add;

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(reloadRules) name:RCConfigChangedNotification object:nil];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.tableView reloadData];
}

- (void)reloadRules {
    [self.tableView reloadData];
}

#pragma mark - Rows

- (NSArray<NSString *> *)ruleKeys {
    return [[RCConfigManager sharedManager] ruleKeys];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 1;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return MAX(1, (NSInteger)[self ruleKeys].count);
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return @"A rule runs when its trigger happens, a CLI command contains its text, or a log line contains its text, and every condition is true. Instead skips the trigger's own actions for that firing; As well runs the rule's actions too.";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSArray<NSString *> *keys = [self ruleKeys];
    if (keys.count == 0) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.textLabel.text = RCLocalized(@"No rules yet");
        cell.textLabel.textColor = [UIColor labelColor];
        cell.detailTextLabel.text = RCLocalized(@"Tap + to pick a trigger, a CLI command or a log line. A rule adds conditions and actions to it.");
        cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
        cell.detailTextLabel.numberOfLines = 0;
        return cell;
    }

    RCConfigManager *cm = [RCConfigManager sharedManager];
    NSString *key = keys[indexPath.row];
    NSDictionary *rule = [cm ruleDataForKey:key] ?: @{};
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.textLabel.text = [cm displayNameForTrigger:key];
    cell.textLabel.textColor = [UIColor labelColor];

    NSString *whenText = [cm whenDescriptionForRule:rule];
    if (!whenText.length) whenText = @"No trigger";
    NSArray *conditions = [rule[RCRuleConditionsKey] isKindOfClass:[NSArray class]] ? rule[RCRuleConditionsKey] : @[];
    NSString *ifText = conditions.count ? RCRuleConditionSummary(conditions.firstObject) : @"Always";
    if (conditions.count > 1) ifText = [ifText stringByAppendingFormat:@" +%lu", (unsigned long)conditions.count - 1];
    NSUInteger actionCount = [rule[@"actions"] isKindOfClass:[NSArray class]] ? [rule[@"actions"] count] : 0;
    cell.detailTextLabel.text = [NSString stringWithFormat:RCLocalized(@"When %@ · If %@ · %lu action%@"), whenText, ifText, (unsigned long)actionCount, actionCount == 1 ? @"" : @"s"];
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    cell.detailTextLabel.numberOfLines = 0;

    UISwitch *toggle = [[UISwitch alloc] init];
    toggle.on = [rule[@"enabled"] boolValue];
    toggle.tag = indexPath.row;
    [toggle addTarget:self action:@selector(ruleSwitchChanged:) forControlEvents:UIControlEventValueChanged];
    cell.accessoryView = toggle;
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    return cell;
}

- (void)ruleSwitchChanged:(UISwitch *)sender {
    NSArray<NSString *> *keys = [self ruleKeys];
    if (sender.tag < 0 || sender.tag >= (NSInteger)keys.count) return;
    NSString *key = keys[sender.tag];
    NSMutableDictionary *rule = [[[RCConfigManager sharedManager] ruleDataForKey:key] mutableCopy];
    if (!rule) return;
    rule[@"enabled"] = @(sender.isOn);
    [[RCConfigManager sharedManager] updateTrigger:key withData:rule];
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return [self ruleKeys].count > 0;
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle != UITableViewCellEditingStyleDelete) return;
    NSArray<NSString *> *keys = [self ruleKeys];
    if (indexPath.row >= (NSInteger)keys.count) return;
    NSString *key = keys[indexPath.row];
    NSString *name = [[RCConfigManager sharedManager] displayNameForTrigger:key];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:RCLocalized(@"Delete “%@”?"), name]
                                                                   message:RCLocalized(@"Its actions and conditions are deleted too. The trigger itself stays.")
                                                            preferredStyle:UIAlertControllerStyleAlert];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:RCLocalized(@"Delete Rule") style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *action) {
        [[RCConfigManager sharedManager] deleteRuleForKey:key];
        [weakSelf.tableView reloadData];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:RCLocalized(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSArray<NSString *> *keys = [self ruleKeys];
    if (indexPath.row >= (NSInteger)keys.count) return;
    [self.navigationController pushViewController:[[RCRuleEditorViewController alloc] initWithRuleKey:keys[indexPath.row]] animated:YES];
}

#pragma mark - Add

- (void)addRule {
    RCTriggerPickerViewController *picker = [[RCTriggerPickerViewController alloc] initWithTitle:RCLocalized(@"When") excludingTrigger:nil];
    picker.listsEveryTrigger = YES;
    picker.listsEventSources = YES;
    picker.footerText = @"A rule can watch a trigger that has no actions of its own, a CLI command or a log line. Created triggers (Wi-Fi, apps, tags) appear once they exist.";
    __weak typeof(self) weakSelf = self;
    picker.onSelected = ^(NSString *triggerKey) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        [strongSelf dismissViewControllerAnimated:YES completion:^{
            NSString *ruleKey = [[RCConfigManager sharedManager] createRuleForTrigger:triggerKey];
            [strongSelf.navigationController pushViewController:[[RCRuleEditorViewController alloc] initWithRuleKey:ruleKey] animated:YES];
        }];
    };
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:picker];
    [self presentViewController:nav animated:YES completion:nil];
}

@end
