#import "RCWidgetButtonTriggerViewController.h"
#import "RCWidgetStore.h"
#import "RCSymbolPickerViewController.h"
#import "RCConfigManager.h"
#import "RCActionsViewController.h"
#import <objc/message.h>

static NSString *const kRCDefaultWidgetButtonIcon = @"bolt.fill";
static NSString *const kRCDefaultWidgetButtonTint = @"blue";

@interface RCWidgetButtonTriggerViewController ()
@property (nonatomic, copy, nullable) NSString *triggerKey;
@property (nonatomic, assign) NSInteger nextNumber;
@property (nonatomic, copy) NSString *buttonName;
@property (nonatomic, copy) NSString *iconName;
@property (nonatomic, copy) NSString *tintName;
@end

@implementation RCWidgetButtonTriggerViewController

- (instancetype)initWithTriggerKey:(nullable NSString *)triggerKey {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) {
        _triggerKey = [triggerKey copy];
        _iconName = kRCDefaultWidgetButtonIcon;
        _tintName = kRCDefaultWidgetButtonTint;
        _buttonName = @"";
        if (triggerKey) {
            RCConfigManager *config = [RCConfigManager sharedManager];
            NSDictionary *data = [config triggerDataForKey:triggerKey];
            if ([data[@"icon"] isKindOfClass:[NSString class]] && [data[@"icon"] length]) _iconName = data[@"icon"];
            if ([data[@"tint"] isKindOfClass:[NSString class]] && [data[@"tint"] length]) _tintName = data[@"tint"];
            _buttonName = [config customNameForTrigger:triggerKey] ?: @"";
        } else {
            _nextNumber = [self nextButtonNumber];
        }
    }
    return self;
}

- (instancetype)init {
    return [self initWithTriggerKey:nil];
}

+ (NSString *)nextTriggerKey {
    RCWidgetButtonTriggerViewController *vc = [[self alloc] initWithTriggerKey:nil];
    return [vc keyForNumber:[vc nextButtonNumber]];
}

- (NSString *)keyForNumber:(NSInteger)number {
    return [NSString stringWithFormat:@"%@%ld", RCWidgetButtonKeyPrefix, (long)number];
}

- (NSInteger)nextButtonNumber {
    NSInteger maxNum = 0;
    RCConfigManager *config = [RCConfigManager sharedManager];
    for (NSString *key in [config allConfiguredTriggerKeys]) {
        if (![key hasPrefix:RCWidgetButtonKeyPrefix]) continue;
        NSInteger n = [[key substringFromIndex:RCWidgetButtonKeyPrefix.length] integerValue];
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
    return [NSString stringWithFormat:@"Widget Button %ld", (long)self.nextNumber];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Widget Button";
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:self.triggerKey ? @"Save" : @"Add"
                                                                              style:UIBarButtonItemStyleDone
                                                                             target:self
                                                                             action:@selector(save)];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(applyTweaks) name:@"RCConfigTweaksChangedNotification" object:nil];
    [self applyTweaks];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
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

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 1;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return 3;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return @"Button";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return @"Widget Buttons hold their own action sequence and can be placed in any RC Buttons widget under Settings > Widgets.";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    if (indexPath.row == 0) {
        cell.textLabel.text = @"Name";
        cell.detailTextLabel.text = self.buttonName.length ? self.buttonName : [self defaultPlaceholderName];
        return cell;
    }
    if (indexPath.row == 1) {
        cell.textLabel.text = @"Icon";
        cell.imageView.image = [UIImage systemImageNamed:self.iconName] ?: [UIImage systemImageNamed:kRCDefaultWidgetButtonIcon];
        cell.imageView.tintColor = [RCWidgetStore uiColorForTintName:self.tintName];
        cell.detailTextLabel.text = self.iconName;
        return cell;
    }
    cell.textLabel.text = @"Color";
    cell.imageView.image = [UIImage systemImageNamed:@"circle.fill"];
    cell.imageView.tintColor = [RCWidgetStore uiColorForTintName:self.tintName];
    cell.detailTextLabel.text = [RCWidgetStore displayNameForTintName:self.tintName];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.row == 0) [self editName];
    else if (indexPath.row == 1) [self chooseIcon];
    else [self chooseTint];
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
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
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
        strongSelf.iconName = name.length ? name : kRCDefaultWidgetButtonIcon;
        [strongSelf.tableView reloadData];
    };
    [self.navigationController pushViewController:picker animated:YES];
}

- (void)chooseTint {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Color" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSString *tint in [RCWidgetStore availableTintNames]) {
        NSString *title = [RCWidgetStore displayNameForTintName:tint];
        UIAlertAction *action = [UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
            self.tintName = tint;
            [self.tableView reloadData];
        }];
        UIImage *dot = [[UIImage systemImageNamed:@"circle.fill"] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        if (dot) [action setValue:[dot imageWithTintColor:[RCWidgetStore uiColorForTintName:tint] renderingMode:UIImageRenderingModeAlwaysOriginal] forKey:@"image"];
        [sheet addAction:action];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    UIPopoverPresentationController *pop = sheet.popoverPresentationController;
    if (pop) {
        UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:2 inSection:0]];
        pop.sourceView = cell ?: self.view;
        pop.sourceRect = cell ? cell.bounds : CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1);
    }
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)save {
    RCConfigManager *config = [RCConfigManager sharedManager];
    NSString *key = self.triggerKey ?: [self keyForNumber:[self nextButtonNumber]];
    NSString *trimmed = [self.buttonName stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *defaultName = [NSString stringWithFormat:@"Widget Button %@", [key substringFromIndex:RCWidgetButtonKeyPrefix.length]];
    NSString *name = trimmed.length ? trimmed : defaultName;

    if (self.triggerKey) {
        NSMutableDictionary *data = [[config triggerDataForKey:key] mutableCopy] ?: [NSMutableDictionary dictionary];
        data[@"name"] = name;
        if (trimmed.length) data[@"customName"] = trimmed;
        else [data removeObjectForKey:@"customName"];
        data[@"icon"] = self.iconName;
        data[@"tint"] = self.tintName;
        if (!data[@"actions"]) data[@"actions"] = @[];
        if (!data[@"enabled"]) data[@"enabled"] = @YES;
        [config updateTrigger:key withData:data];
        NSArray *vcs = self.navigationController.viewControllers;
        NSUInteger index = [vcs indexOfObject:self];
        if (index != NSNotFound && index > 0 && [vcs[index - 1] isKindOfClass:[RCActionsViewController class]]) {
            RCActionsViewController *actionsVC = vcs[index - 1];
            actionsVC.title = name;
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
        @"tint": self.tintName,
        @"enabled": @YES,
        @"actions": @[],
    } mutableCopy];
    if (trimmed.length) data[@"customName"] = trimmed;
    [config updateTrigger:key withData:data];

    if (self.onCreated) {
        self.onCreated(key, name, self.iconName, self.tintName);
        return;
    }

    RCActionsViewController *vc = [[RCActionsViewController alloc] initWithTriggerKey:key];
    NSMutableArray *vcs = [self.navigationController.viewControllers mutableCopy];
    [vcs removeLastObject];
    [vcs addObject:vc];
    [self.navigationController setViewControllers:vcs animated:YES];
}

@end
