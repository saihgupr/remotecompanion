#import "RCRuleEditorViewController.h"
#import "RCConfigManager.h"
#import "RCTriggerCatalog.h"
#import "RCTriggerPickerViewController.h"
#import "RCActionsViewController.h"
#import "RCConditionComposer.h"
#import "RCTextInputViewController.h"

typedef NS_ENUM(NSInteger, RCRuleSection) {
    RCRuleSectionDetails = 0,
    RCRuleSectionWhen,
    RCRuleSectionConditions,
    RCRuleSectionThen,
    RCRuleSectionDelete,
    RCRuleSectionCount,
};

static NSString *RCRuleModeTitle(NSString *mode) {
    return [mode isEqualToString:RCRuleModeInstead] ? @"Run Instead" : @"Run As Well";
}

@implementation RCRuleEditorViewController {
    NSString *_ruleKey;
}

- (instancetype)initWithRuleKey:(NSString *)ruleKey {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) {
        _ruleKey = [ruleKey copy];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 52;
    self.tableView.backgroundColor = [UIColor systemGroupedBackgroundColor];
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeAlways;
    [self refreshTitle];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(configChanged:) name:RCConfigChangedNotification object:nil];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (![[RCConfigManager sharedManager] ruleDataForKey:_ruleKey]) {
        [self.navigationController popViewControllerAnimated:NO];
        return;
    }
    [self refreshTitle];
    [self.tableView reloadData];
}

- (void)configChanged:(NSNotification *)note {
    [self refreshTitle];
    [self.tableView reloadData];
}

- (void)refreshTitle {
    NSString *name = [[RCConfigManager sharedManager] displayNameForTrigger:_ruleKey];
    self.title = name.length ? name : @"Rule";
}

#pragma mark - Rule data

- (NSMutableDictionary *)rule {
    NSDictionary *rule = [[RCConfigManager sharedManager] ruleDataForKey:_ruleKey];
    return rule ? [rule mutableCopy] : [NSMutableDictionary dictionary];
}

- (void)saveRule:(NSDictionary *)rule {
    [[RCConfigManager sharedManager] updateTrigger:_ruleKey withData:rule];
    [self.tableView reloadData];
    [self refreshTitle];
}

- (NSArray *)conditions {
    id conditions = [self rule][RCRuleConditionsKey];
    return [conditions isKindOfClass:[NSArray class]] ? conditions : @[];
}

- (NSString *)mode {
    NSString *mode = [[self rule][RCRuleModeKey] description];
    return [mode isEqualToString:RCRuleModeAdd] ? RCRuleModeAdd : RCRuleModeInstead;
}

- (NSString *)conditionDetail:(NSDictionary *)condition {
    if (![condition isKindOfClass:[NSDictionary class]]) return nil;
    NSString *value = [condition[@"expectedTitle"] description];
    if (!value.length) value = [condition[@"expectedValue"] description];
    // A variable's cell is titled with its name, so only the comparison goes underneath
    return value;
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return RCRuleSectionCount;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    switch (section) {
        case RCRuleSectionDetails: return 2;
        case RCRuleSectionWhen: return 1;
        case RCRuleSectionConditions: return [self conditions].count + 1;
        case RCRuleSectionThen: return 2;
        case RCRuleSectionDelete: return 1;
        default: return 0;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    switch (section) {
        case RCRuleSectionWhen: return @"When";
        case RCRuleSectionConditions: return @"If";
        case RCRuleSectionThen: return @"Then";
        default: return nil;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    switch (section) {
        case RCRuleSectionWhen:
            return @"The rule watches this trigger even when it has no actions of its own.";
        case RCRuleSectionConditions:
            return @"Every condition must be true. With no conditions, the rule always runs.";
        case RCRuleSectionThen:
            return @"Instead skips the trigger's own actions when this rule matches. As well runs this rule's actions too. Each rule runs as its own sequence.";
        default:
            return nil;
    }
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    RCConfigManager *cm = [RCConfigManager sharedManager];
    NSMutableDictionary *rule = [self rule];

    if (indexPath.section == RCRuleSectionDetails && indexPath.row == 0) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
        cell.textLabel.text = @"Name";
        NSString *name = [rule[@"name"] description];
        NSString *when = [rule[RCRuleWhenKey] description];
        NSString *fallback = when.length ? [NSString stringWithFormat:@"When %@", [cm displayNameForTrigger:when]] : @"Rule";
        cell.detailTextLabel.text = name.length ? name : fallback;
        cell.detailTextLabel.textColor = name.length ? [UIColor labelColor] : [UIColor secondaryLabelColor];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return cell;
    }
    if (indexPath.section == RCRuleSectionDetails && indexPath.row == 1) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        cell.textLabel.text = @"Enabled";
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        UISwitch *toggle = [[UISwitch alloc] init];
        toggle.on = [rule[@"enabled"] boolValue];
        [toggle addTarget:self action:@selector(enabledChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = toggle;
        return cell;
    }
    if (indexPath.section == RCRuleSectionWhen) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
        cell.textLabel.text = @"Trigger";
        NSString *when = [rule[RCRuleWhenKey] description];
        cell.detailTextLabel.text = when.length ? [cm displayNameForTrigger:when] : @"Choose a Trigger";
        cell.detailTextLabel.textColor = when.length ? [UIColor labelColor] : [UIColor secondaryLabelColor];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return cell;
    }
    if (indexPath.section == RCRuleSectionConditions) {
        NSArray *conditions = [self conditions];
        if (indexPath.row >= (NSInteger)conditions.count) {
            UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
            cell.textLabel.text = @"Add Condition";
            cell.textLabel.textColor = [UIColor systemBlueColor];
            return cell;
        }
        NSDictionary *condition = conditions[indexPath.row];
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
        cell.textLabel.text = [condition[@"conditionTitle"] description] ?: @"Condition";
        cell.detailTextLabel.text = [self conditionDetail:condition];
        cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return cell;
    }
    if (indexPath.section == RCRuleSectionThen && indexPath.row == 0) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
        cell.textLabel.text = @"When It Matches";
        cell.detailTextLabel.text = RCRuleModeTitle([self mode]);
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return cell;
    }
    if (indexPath.section == RCRuleSectionThen && indexPath.row == 1) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
        cell.textLabel.text = @"Actions";
        NSUInteger count = [rule[@"actions"] isKindOfClass:[NSArray class]] ? [rule[@"actions"] count] : 0;
        cell.detailTextLabel.text = count ? [NSString stringWithFormat:@"%lu action%@", (unsigned long)count, count == 1 ? @"" : @"s"] : @"None";
        cell.detailTextLabel.textColor = count ? [UIColor labelColor] : [UIColor secondaryLabelColor];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return cell;
    }

    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.textLabel.text = @"Delete Rule";
    cell.textLabel.textColor = [UIColor systemRedColor];
    cell.textLabel.textAlignment = NSTextAlignmentCenter;
    return cell;
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath {
    return indexPath.section == RCRuleSectionConditions && indexPath.row < (NSInteger)[self conditions].count;
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)editingStyle forRowAtIndexPath:(NSIndexPath *)indexPath {
    if (editingStyle != UITableViewCellEditingStyleDelete) return;
    NSMutableArray *conditions = [[self conditions] mutableCopy];
    if (indexPath.row >= (NSInteger)conditions.count) return;
    [conditions removeObjectAtIndex:indexPath.row];
    NSMutableDictionary *rule = [self rule];
    rule[RCRuleConditionsKey] = conditions;
    [self saveRule:rule];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == RCRuleSectionDetails && indexPath.row == 0) {
        [self editName];
    } else if (indexPath.section == RCRuleSectionWhen) {
        [self chooseTrigger];
    } else if (indexPath.section == RCRuleSectionConditions) {
        NSInteger index = indexPath.row < (NSInteger)[self conditions].count ? indexPath.row : NSNotFound;
        [self editConditionAtIndex:index];
    } else if (indexPath.section == RCRuleSectionThen && indexPath.row == 0) {
        [self chooseMode:indexPath];
    } else if (indexPath.section == RCRuleSectionThen && indexPath.row == 1) {
        [self.navigationController pushViewController:[[RCActionsViewController alloc] initWithTriggerKey:_ruleKey] animated:YES];
    } else if (indexPath.section == RCRuleSectionDelete) {
        [self confirmDelete];
    }
}

#pragma mark - Editing

- (void)enabledChanged:(UISwitch *)sender {
    NSMutableDictionary *rule = [self rule];
    rule[@"enabled"] = @(sender.isOn);
    [self saveRule:rule];
}

- (void)editName {
    NSMutableDictionary *rule = [self rule];
    RCTextInputViewController *input = [[RCTextInputViewController alloc] init];
    input.promptTitle = @"Rule Name";
    input.initialText = [rule[@"name"] description] ?: @"";
    __weak typeof(self) weakSelf = self;
    input.onComplete = ^(NSString *text) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        NSMutableDictionary *rule = [strongSelf rule];
        if (text.length) rule[@"name"] = text;
        else [rule removeObjectForKey:@"name"];
        [strongSelf saveRule:rule];
    };
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:input];
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)chooseTrigger {
    RCTriggerPickerViewController *picker = [[RCTriggerPickerViewController alloc] initWithTitle:@"When" excludingTrigger:nil];
    picker.listsEveryTrigger = YES;
    picker.currentKey = [[self rule][RCRuleWhenKey] description];
    picker.footerText = @"A rule can watch a trigger that has no actions of its own. Created triggers (Wi-Fi, apps, tags) appear once they exist.";
    __weak typeof(self) weakSelf = self;
    picker.onSelected = ^(NSString *triggerKey) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        [strongSelf dismissViewControllerAnimated:YES completion:^{
            NSMutableDictionary *rule = [strongSelf rule];
            rule[RCRuleWhenKey] = triggerKey;
            [strongSelf saveRule:rule];
        }];
    };
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:picker];
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)editConditionAtIndex:(NSInteger)index {
    NSArray *conditions = [self conditions];
    NSDictionary *existing = (index != NSNotFound && index < (NSInteger)conditions.count) ? conditions[index] : nil;
    __weak typeof(self) weakSelf = self;
    [RCConditionComposer presentFrom:self
                                 in:self.navigationController
                        definitions:[RCActionsViewController ifConditionDefinitions]
                              title:(existing ? @"Edit Condition" : @"Add Condition")
                           existing:existing
                       otherActions:[self rule][@"actions"] ?: @[]
                        allowsRound:NO
                           onPicked:^(NSDictionary *condition) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        NSMutableDictionary *rule = [strongSelf rule];
        NSMutableArray *list = [[strongSelf conditions] mutableCopy];
        if (index != NSNotFound && index < (NSInteger)list.count) list[index] = condition;
        else [list addObject:condition];
        rule[RCRuleConditionsKey] = list;
        [strongSelf saveRule:rule];
    }];
}

- (void)chooseMode:(NSIndexPath *)indexPath {
    NSString *current = [self mode];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"When It Matches"
                                                                    message:@"Choose what happens to the trigger's own actions when this rule's conditions are true."
                                                             preferredStyle:UIAlertControllerStyleActionSheet];
    NSArray *choices = @[@[RCRuleModeInstead, @"Run Instead"], @[RCRuleModeAdd, @"Run As Well"]];
    __weak typeof(self) weakSelf = self;
    for (NSArray *choice in choices) {
        BOOL isCurrent = [choice[0] isEqualToString:current];
        NSString *title = isCurrent ? [NSString stringWithFormat:@"%@ \u2713", choice[1]] : choice[1];
        [sheet addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            NSMutableDictionary *rule = [weakSelf rule];
            rule[RCRuleModeKey] = choice[0];
            [weakSelf saveRule:rule];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = self.view;
    sheet.popoverPresentationController.sourceRect = [self.tableView rectForRowAtIndexPath:indexPath];
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)confirmDelete {
    NSString *name = [[RCConfigManager sharedManager] displayNameForTrigger:_ruleKey];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"Delete “%@”?", name]
                                                                   message:@"Its actions and conditions are deleted too. The trigger itself stays."
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"Delete Rule" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *action) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        [[RCConfigManager sharedManager] deleteRuleForKey:strongSelf->_ruleKey];
        [strongSelf.navigationController popViewControllerAnimated:YES];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    alert.popoverPresentationController.sourceView = self.view;
    alert.popoverPresentationController.sourceRect = [self.tableView rectForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:RCRuleSectionDelete]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end
