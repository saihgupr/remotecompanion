#import "RCSettingsPagePickerViewController.h"
#import "RCConfigManager.h"
#import "RCSettingsPages.h"

@implementation RCSettingsPagePickerViewController

- (instancetype)init {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) self.title = @"Settings Page";
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    RCConfigManager *cm = [RCConfigManager sharedManager];
    UIColor *background = [cm tweakColorForKey:@"actionPickerBackground" defaultVal:[cm tweakValueForKey:@"mainBackground" defaultVal:0.09]];
    self.view.backgroundColor = background;
    self.tableView.backgroundColor = background;
    self.tableView.separatorColor = [cm tweakColorForKey:@"separators" defaultVal:0.30];
    if (self.navigationController.viewControllers.firstObject == self) {
        self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(cancel)];
    }
}

- (void)cancel {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (NSDictionary *)pageAtIndexPath:(NSIndexPath *)indexPath {
    return [RCSettingsPages sections][(NSUInteger)indexPath.section][1][(NSUInteger)indexPath.row];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return (NSInteger)[RCSettingsPages sections].count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)[[RCSettingsPages sections][(NSUInteger)section][1] count];
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return [RCSettingsPages sections][(NSUInteger)section][0];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    RCConfigManager *cm = [RCConfigManager sharedManager];
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"Page"] ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"Page"];
    cell.backgroundColor = [cm tweakColorForKey:@"blockBackground" defaultVal:0.12];
    UIView *selected = [[UIView alloc] init];
    selected.backgroundColor = [cm tweakColorForKey:@"selectionHighlight" defaultVal:0.15];
    cell.selectedBackgroundView = selected;
    NSDictionary *page = [self pageAtIndexPath:indexPath];
    cell.textLabel.text = page[@"name"];
    cell.textLabel.textColor = [UIColor labelColor];
    cell.imageView.image = [UIImage systemImageNamed:page[@"icon"]] ?: [UIImage systemImageNamed:@"gear"];
    cell.imageView.tintColor = [UIColor secondaryLabelColor];
    BOOL ticked = self.currentPage && page == [RCSettingsPages pageNamed:self.currentPage];
    cell.accessoryType = ticked ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (self.onSelected) self.onSelected([@"open settings " stringByAppendingString:[self pageAtIndexPath:indexPath][@"page"]]);
}

@end
