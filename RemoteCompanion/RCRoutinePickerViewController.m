#import "RCRoutinePickerViewController.h"
#import "RCConfigManager.h"

@interface RCRoutinePickerViewController () <UISearchResultsUpdating>
@property (nonatomic, strong) NSArray<NSString *> *phrases;
@property (nonatomic, strong) UISearchController *searchController;
@property (nonatomic, assign) BOOL picked; // one pick: taps while it closes are ignored
@end

@implementation RCRoutinePickerViewController

- (instancetype)initWithTitle:(NSString *)title {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) {
        _phrases = @[];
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

- (void)rebuild {
    NSString *search = [self.searchController.searchBar.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    NSMutableArray<NSString *> *phrases = [NSMutableArray array];
    for (NSString *phrase in [RCConfigManager sharedManager].assistantRoutines) {
        if (search.length && [phrase rangeOfString:search options:NSCaseInsensitiveSearch].location == NSNotFound) continue;
        [phrases addObject:phrase];
    }
    self.phrases = [phrases sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
    [self.tableView reloadData];
}

- (void)updateSearchResultsForSearchController:(UISearchController *)searchController {
    [self rebuild];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return MAX(self.phrases.count, 1);
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    RCConfigManager *cm = [RCConfigManager sharedManager];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.backgroundColor = [cm tweakColorForKey:@"blockBackground" defaultVal:0.12];
    UIView *selBg = [[UIView alloc] init];
    selBg.backgroundColor = [cm tweakColorForKey:@"selectionHighlight" defaultVal:0.15];
    cell.selectedBackgroundView = selBg;

    if (!self.phrases.count) {
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.textLabel.textColor = [UIColor secondaryLabelColor];
        cell.textLabel.numberOfLines = 0;
        cell.textLabel.text = self.searchController.searchBar.text.length ? @"No matching routines" : @"No routines";
        return cell;
    }

    NSString *phrase = self.phrases[indexPath.row];
    cell.textLabel.text = [phrase capitalizedString];
    cell.textLabel.textColor = [UIColor labelColor];
    // As in Settings > RemoteCompanion Assistant
    cell.imageView.image = [UIImage systemImageNamed:@"text.quote"] ?: [UIImage systemImageNamed:@"list.bullet"];
    cell.imageView.tintColor = [UIColor systemGrayColor];
    cell.detailTextLabel.text = [cm.assistantRoutines[phrase] description];
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    cell.detailTextLabel.font = [UIFont systemFontOfSize:13];
    return cell;
}

- (BOOL)tableView:(UITableView *)tableView shouldHighlightRowAtIndexPath:(NSIndexPath *)indexPath {
    return self.phrases.count > 0;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (!self.phrases.count || self.picked) return;
    self.picked = YES;
    if (self.onSelected) self.onSelected(self.phrases[indexPath.row]);
}

@end
