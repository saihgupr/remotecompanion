#import "RCTriggerCatalog.h"
#import "RCTriggerPickerViewController.h"
#import "RCTriggersViewController.h"
#import "RCConfigManager.h"

@interface RCTriggerPickerViewController () <UISearchResultsUpdating>
@property (nonatomic, copy) NSString *excludedKey;
@property (nonatomic, strong) NSArray<NSString *> *sectionTitles;
@property (nonatomic, strong) NSArray<NSArray<NSString *> *> *sections;
@property (nonatomic, strong) UISearchController *searchController;
@property (nonatomic, assign) BOOL picked; // one pick: taps while it closes are ignored
@end

@implementation RCTriggerPickerViewController

- (instancetype)initWithTitle:(NSString *)title excludingTrigger:(NSString *)excludedKey {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) {
        _excludedKey = [excludedKey copy];
        _sections = @[];
        _sectionTitles = @[];
        self.title = title;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 60;
    RCConfigManager *cm = [RCConfigManager sharedManager];
    CGFloat mainBG = [cm tweakValueForKey:@"mainBackground" defaultVal:0.09];
    UIColor *bg = [cm tweakColorForKey:@"actionPickerBackground" defaultVal:mainBG];
    self.view.backgroundColor = bg;
    self.tableView.backgroundColor = bg;
    self.tableView.separatorColor = [cm tweakColorForKey:@"separators" defaultVal:0.30];

    if (self.navigationController.viewControllers.firstObject == self) {
        self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(cancel)];
    }

    self.searchController = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.searchController.searchResultsUpdater = self;
    self.searchController.obscuresBackgroundDuringPresentation = NO;
    self.searchController.searchBar.placeholder = @"Search";
    self.navigationItem.searchController = self.searchController;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    self.definesPresentationContext = YES;

    [self rebuild];
}

- (void)cancel {
    [self dismissViewControllerAnimated:YES completion:nil];
}

#pragma mark - Triggers

// The Triggers screen's section for a trigger
- (NSString *)sectionForTrigger:(NSString *)key {
    if (RCRuleIsEventKey(key)) return @"Events";
    return RCTriggerSectionForKey(key);
}

- (NSArray<NSString *> *)sectionOrder {
    NSArray *order = [RCTriggerSectionTitles() arrayByAddingObject:@"Other"];
    if (self.listsEventSources) return [@[@"Events"] arrayByAddingObjectsFromArray:order];
    return order;
}

- (NSString *)displayNameForKey:(NSString *)key {
    return RCRuleEventTitleForKey(key) ?: [[RCConfigManager sharedManager] displayNameForTrigger:key];
}

- (NSArray *)actionsForTrigger:(NSString *)key {
    id actions = [[RCConfigManager sharedManager] triggerDataForKey:key][@"actions"];
    return [actions isKindOfClass:[NSArray class]] ? actions : @[];
}

- (void)rebuild {
    RCConfigManager *config = [RCConfigManager sharedManager];
    NSString *search = [self.searchController.searchBar.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    NSMutableDictionary<NSString *, NSMutableArray *> *bySection = [NSMutableDictionary dictionary];
    NSMutableArray<NSString *> *keys = [NSMutableArray array];
    if (self.listsEventSources) [keys addObjectsFromArray:RCRuleEventKeys()];
    if (self.listsEveryTrigger) [keys addObjectsFromArray:RCTriggerBuiltInKeys()];
    for (NSString *key in [config allConfiguredTriggerKeys]) {
        if (![keys containsObject:key]) [keys addObject:key];
    }
    for (NSString *key in keys) {
        if ([key isEqualToString:self.excludedKey]) continue;
        BOOL excluded = NO;
        for (NSString *prefix in self.excludedPrefixes) excluded = excluded || [key hasPrefix:prefix];
        if (excluded) continue;
        // Only triggers with actions can be stopped, plus the one the action names now.
        // A rule can watch a trigger before it has actions, so its list keeps those.
        if (!self.listsEveryTrigger && [self actionsForTrigger:key].count == 0 && ![key isEqualToString:self.currentKey]) continue;
        NSString *name = [self displayNameForKey:key];
        if (search.length && [name rangeOfString:search options:NSCaseInsensitiveSearch].location == NSNotFound) continue;
        NSString *section = [self sectionForTrigger:key];
        if (!bySection[section]) bySection[section] = [NSMutableArray array];
        [bySection[section] addObject:key];
    }
    NSMutableArray *titles = [NSMutableArray array], *sections = [NSMutableArray array];
    for (NSString *title in [self sectionOrder]) {
        NSMutableArray *keys = bySection[title];
        if (!keys.count) continue;
        [keys sortUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
            return [[self displayNameForKey:a] localizedCaseInsensitiveCompare:[self displayNameForKey:b]];
        }];
        [titles addObject:title];
        [sections addObject:keys];
    }
    self.sectionTitles = titles;
    self.sections = sections;
    [self.tableView reloadData];
}

- (void)updateSearchResultsForSearchController:(UISearchController *)searchController {
    [self rebuild];
}

#pragma mark - Rows

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return MAX(self.sections.count, 1);
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.sections.count ? self.sections[section].count : 1;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return self.sections.count ? self.sectionTitles[section] : nil;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    // The physical orientation triggers follow how the phone is held, not the screen
    if (section < (NSInteger)self.sections.count && [self.sectionTitles[section] isEqualToString:@"Physical Orientation"]) {
        [lines addObject:@"Follows how the phone is held, even with rotation lock on."];
    }
    if (self.footerText.length && section == MAX((NSInteger)self.sections.count, 1) - 1) [lines addObject:self.footerText];
    return lines.count ? [lines componentsJoinedByString:@"\n\n"] : nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    RCConfigManager *cm = [RCConfigManager sharedManager];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.backgroundColor = [cm tweakColorForKey:@"blockBackground" defaultVal:0.12];
    UIView *selBg = [[UIView alloc] init];
    selBg.backgroundColor = [cm tweakColorForKey:@"selectionHighlight" defaultVal:0.15];
    cell.selectedBackgroundView = selBg;

    if (!self.sections.count) {
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.textLabel.textColor = [UIColor secondaryLabelColor];
        cell.textLabel.numberOfLines = 0;
        cell.textLabel.text = self.searchController.searchBar.text.length ? @"No matching triggers" : (self.listsEveryTrigger ? @"No triggers available" : (self.excludedKey ? @"No other triggers have actions" : @"No triggers have actions"));
        return cell;
    }

    NSString *key = self.sections[indexPath.section][indexPath.row];
    cell.textLabel.text = [self displayNameForKey:key];
    cell.textLabel.textColor = [UIColor labelColor];
    // The icon it has on the Triggers screen
    cell.imageView.image = [RCTriggersViewController listIconForTrigger:key size:22];
    cell.imageView.tintColor = [UIColor systemGrayColor];

    if (RCRuleIsEventKey(key)) {
        cell.detailTextLabel.text = RCRuleEventDetailForKey(key);
        cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    } else {
        // Its actions, as on the Triggers screen
        NSArray *actions = [self actionsForTrigger:key];
        NSMutableArray *names = [NSMutableArray array];
        for (id action in actions) {
            NSString *name = [cm nameForCommand:action truncate:YES];
            if (name.length) [names addObject:name];
        }
        cell.detailTextLabel.text = names.count ? [names componentsJoinedByString:@" > "] : @"No actions";
        cell.detailTextLabel.textColor = names.count ? [UIColor secondaryLabelColor] : [UIColor tertiaryLabelColor];
    }
    cell.detailTextLabel.font = [UIFont systemFontOfSize:13];

    cell.accessoryType = [key isEqualToString:self.currentKey] ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return cell;
}

- (BOOL)tableView:(UITableView *)tableView shouldHighlightRowAtIndexPath:(NSIndexPath *)indexPath {
    return self.sections.count > 0;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (!self.sections.count || self.picked) return;
    self.picked = YES;
    if (self.onSelected) self.onSelected(self.sections[indexPath.section][indexPath.row]);
}

@end
