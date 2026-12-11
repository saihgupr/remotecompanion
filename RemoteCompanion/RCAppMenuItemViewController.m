#import "RCAppMenuItemViewController.h"
#import "RCStrings.h"
#import "RCAppPickerViewController.h"
#import "RCSymbolPickerViewController.h"
#import "RCConfigManager.h"
#import "RCActionsViewController.h"
#import <objc/message.h>

static NSString *const kRCDefaultMenuIcon = @"bolt.fill";

@interface RCAppMenuItemViewController ()
@property (nonatomic, copy) NSString *triggerKey; // nil when adding
@property (nonatomic, copy) NSString *itemName;
@property (nonatomic, copy) NSString *iconName;
@property (nonatomic, copy) NSArray<NSString *> *bundleIds;
@end

@implementation RCAppMenuItemViewController

- (instancetype)initWithTriggerKey:(NSString *)triggerKey {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) {
        _triggerKey = [triggerKey copy];
        _iconName = kRCDefaultMenuIcon;
        _itemName = @"";
        _bundleIds = @[];
        if (triggerKey) {
            NSDictionary *data = [[RCConfigManager sharedManager] triggerDataForKey:triggerKey];
            if ([data[@"icon"] isKindOfClass:[NSString class]] && [data[@"icon"] length]) _iconName = data[@"icon"];
            if ([data[@"name"] isKindOfClass:[NSString class]]) _itemName = data[@"name"];
            if ([data[@"apps"] isKindOfClass:[NSArray class]]) _bundleIds = data[@"apps"];
        }
    }
    return self;
}

- (instancetype)init {
    return [self initWithTriggerKey:nil];
}

#pragma mark - View

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = RCLocalized(@"App Menu Item");
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:self.triggerKey ? RCLocalized(@"Save") : RCLocalized(@"Add")
                                                                              style:UIBarButtonItemStyleDone
                                                                             target:self
                                                                             action:@selector(save)];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(applyTweaks) name:@"RCConfigTweaksChangedNotification" object:nil];
    [self applyTweaks];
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
    return 1;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return 3;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return @"Menu Item";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return @"Long-pressing one of these apps on the Home Screen shows this item in its menu, and tapping it runs the actions below.";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    if (indexPath.row == 0) {
        cell.textLabel.text = RCLocalized(@"Name");
        cell.detailTextLabel.text = self.itemName.length ? self.itemName : RCLocalized(@"Menu Item");
        return cell;
    }
    if (indexPath.row == 1) {
        cell.textLabel.text = RCLocalized(@"Icon");
        cell.imageView.image = [UIImage systemImageNamed:self.iconName] ?: [UIImage systemImageNamed:kRCDefaultMenuIcon];
        cell.imageView.tintColor = [UIColor systemBlueColor];
        cell.detailTextLabel.text = self.iconName;
        return cell;
    }
    cell.textLabel.text = RCLocalized(@"Apps");
    cell.detailTextLabel.text = self.bundleIds.count ? RCAppNamesForBundleIds(self.bundleIds) : RCLocalized(@"None");
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.row == 0) {
        [self editName];
    } else if (indexPath.row == 1) {
        [self chooseIcon];
    } else {
        [self chooseApps];
    }
}

- (void)editName {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:RCLocalized(@"Name") message:nil preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.text = self.itemName;
        field.placeholder = RCLocalized(@"Menu Item");
        field.autocapitalizationType = UITextAutocapitalizationTypeWords;
        field.clearButtonMode = UITextFieldViewModeWhileEditing;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:RCLocalized(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:RCLocalized(@"OK") style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        self.itemName = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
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
        strongSelf.iconName = name.length ? name : kRCDefaultMenuIcon;
        [strongSelf.tableView reloadData];
    };
    [self.navigationController pushViewController:picker animated:YES];
}

- (void)chooseApps {
    RCAppPickerViewController *picker = [[RCAppPickerViewController alloc] init];
    picker.allowsMultipleApps = YES;
    picker.selectedBundleIds = self.bundleIds;
    __weak typeof(self) weakSelf = self;
    picker.onAppsSelected = ^(NSArray<NSString *> *names, NSArray<NSString *> *bundleIds) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf.bundleIds = bundleIds;
        [strongSelf.tableView reloadData];
    };
    [self.navigationController pushViewController:picker animated:YES];
}

#pragma mark - Save

- (void)save {
    if (!self.bundleIds.count) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:RCLocalized(@"No Apps") message:RCLocalized(@"Pick at least one app to show this item in.") preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:RCLocalized(@"OK") style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    RCConfigManager *config = [RCConfigManager sharedManager];
    NSString *key = [config saveAppMenuTriggerWithName:self.itemName icon:self.iconName bundleIds:self.bundleIds replacing:self.triggerKey];

    if (!self.triggerKey) {
        // Replace this screen with the action list, as the other new triggers do
        RCActionsViewController *actionsVC = [[RCActionsViewController alloc] initWithTriggerKey:key];
        NSMutableArray *vcs = [self.navigationController.viewControllers mutableCopy];
        [vcs removeLastObject];
        [vcs addObject:actionsVC];
        [self.navigationController setViewControllers:vcs animated:YES];
        return;
    }

    NSArray *vcs = self.navigationController.viewControllers;
    NSUInteger index = [vcs indexOfObject:self];
    if (index != NSNotFound && index > 0 && [vcs[index - 1] isKindOfClass:[RCActionsViewController class]]) {
        RCActionsViewController *actionsVC = vcs[index - 1];
        actionsVC.title = [config displayNameForTrigger:key];
        SEL wrapSel = NSSelectorFromString(@"updateWrappedTitle");
        if ([actionsVC respondsToSelector:wrapSel]) {
            ((void (*)(id, SEL))objc_msgSend)(actionsVC, wrapSel);
        }
    }
    [self.navigationController popViewControllerAnimated:YES];
}

@end
