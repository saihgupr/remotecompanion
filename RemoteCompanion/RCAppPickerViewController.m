#import "RCAppPickerViewController.h"
#import "RCConfigManager.h"

// Private API Declarations
@interface LSApplicationProxy : NSObject
@property (nonatomic, readonly) NSString *applicationIdentifier;
@property (nonatomic, readonly) NSString *localizedName;
@property (nonatomic, readonly) NSString *shortVersionString;
@property (nonatomic, readonly) NSURL *bundleURL;
@property (nonatomic, readonly) NSURL *containerURL;
- (UIImage *)iconDataForVariant:(int)variant;
@end

@interface LSApplicationWorkspace : NSObject
+ (instancetype)defaultWorkspace;
- (NSArray<LSApplicationProxy *> *)allInstalledApplications;
@end

@interface UIImage (Private)
+ (UIImage *)_applicationIconImageForBundleIdentifier:(NSString *)bundleIdentifier format:(int)format scale:(CGFloat)scale;
@end

@interface RCAppPickerViewController () <UISearchResultsUpdating>
@property (nonatomic, strong) NSArray<LSApplicationProxy *> *allApps;
@property (nonatomic, strong) NSArray<LSApplicationProxy *> *filteredApps;
@property (nonatomic, strong) UISearchController *searchController;
@property (nonatomic, strong) NSMutableArray<NSString *> *chosen; // multi-select: bundle ids, in the order ticked
@property (nonatomic, strong) UIBarButtonItem *doneItem;
@end

@implementation RCAppPickerViewController

// Rounded inset list, like the other pickers
- (instancetype)init {
    return [super initWithStyle:UITableViewStyleInsetGrouped];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    
    if (!self.title.length) self.title = self.allowsMultipleApps ? @"Select Apps" : @"Select App";
    self.chosen = [NSMutableArray arrayWithArray:self.selectedBundleIds ?: @[]];
    if (self.allowsMultipleApps) {
        self.doneItem = [[UIBarButtonItem alloc] initWithTitle:@"Done" style:UIBarButtonItemStyleDone target:self action:@selector(donePressed)];
        self.doneItem.enabled = self.allowsEmptySelection || self.chosen.count > 0;
        self.navigationItem.rightBarButtonItem = self.doneItem;
    }
    
    // Enable Large Titles
    self.navigationController.navigationBar.prefersLargeTitles = YES;
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeAlways;
    self.navigationController.navigationBar.tintColor = [UIColor labelColor];
    
    RCConfigManager *cm = [RCConfigManager sharedManager];
    UIColor *bg = [cm tweakColorForKey:@"mainBackground" defaultVal:0.09];
    self.view.backgroundColor = bg;
    self.tableView.backgroundColor = bg;
    self.tableView.separatorColor = [cm tweakColorForKey:@"separators" defaultVal:0.30];
    
    [self.tableView registerClass:[UITableViewCell class] forCellReuseIdentifier:@"AppCell"];
    self.tableView.rowHeight = 60; // Consistent sizing
    
    // Setup Search
    self.searchController = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.searchController.searchResultsUpdater = self;
    self.searchController.obscuresBackgroundDuringPresentation = NO;
    // Keep the navigation bar visible while searching so Done stays in reach after ticking an app.
    self.searchController.hidesNavigationBarDuringPresentation = NO;
    self.searchController.searchBar.placeholder = @"Search Apps";
    self.navigationItem.searchController = self.searchController;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    self.definesPresentationContext = YES;
    
    [self loadApps];
}

// SpringBoard-hidden view services (SBAppTags hidden) that declare no icons
// of their own are not real apps — AAUIViewService, AppSettings,
// AccountAuthenticationDialog and the like, which show up with a template
// icon and a raw id. Hidden items that do declare icons (Apple TV Remote,
// Apple Media Services) are real launchable apps, so those stay.
- (BOOL)isHiddenServiceWithoutIcons:(LSApplicationProxy *)app {
    NSArray *tags = nil;
    @try { tags = [app valueForKey:@"appTags"]; } @catch (NSException *e) {}
    BOOL hidden = NO;
    for (id tag in tags) {
        if ([tag isKindOfClass:[NSString class]] && [(NSString *)tag caseInsensitiveCompare:@"hidden"] == NSOrderedSame) {
            hidden = YES;
            break;
        }
    }
    if (!hidden) return NO;
    NSURL *infoURL = [app.bundleURL URLByAppendingPathComponent:@"Info.plist"];
    NSDictionary *info = [NSDictionary dictionaryWithContentsOfURL:infoURL];
    if (![info isKindOfClass:[NSDictionary class]]) return NO; // unreadable: keep it
    if ([(NSString *)info[@"CFBundleIconName"] length] > 0) return NO;
    if ([(NSArray *)info[@"CFBundleIconFiles"] count] > 0) return NO;
    NSDictionary *icons = info[@"CFBundleIcons"];
    if ([icons isKindOfClass:[NSDictionary class]]) {
        NSMutableArray *entries = [NSMutableArray arrayWithObject:icons];
        NSDictionary *alternate = icons[@"CFBundleAlternateIcons"];
        if ([alternate isKindOfClass:[NSDictionary class]]) [entries addObjectsFromArray:[alternate allValues]];
        for (id entry in entries) {
            if (![entry isKindOfClass:[NSDictionary class]]) continue;
            if ([(NSArray *)entry[@"CFBundleIconFiles"] count] > 0) return NO;
            if ([(NSString *)entry[@"CFBundleIconName"] length] > 0) return NO;
        }
    }
    return YES;
}

- (void)loadApps {
    UIActivityIndicatorView *spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    [spinner startAnimating];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithCustomView:spinner];
    
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        Class workspaceClass = NSClassFromString(@"LSApplicationWorkspace");
        NSArray *apps = [[workspaceClass defaultWorkspace] allInstalledApplications];
        
        // Only real apps: the workspace also lists services, extensions and
        // other non-app bundles (e.g. AAUIViewService) that show up with a
        // template icon and a raw id. Those live outside the app folders,
        // aren't .app bundles, or have no display name.
        NSMutableArray *visible = [NSMutableArray array];
        for (LSApplicationProxy *app in apps) {
            NSString *path = app.bundleURL.path;
            if (!path.length) continue;
            if (![[path pathExtension] isEqualToString:@"app"]) continue;
            if ([path hasPrefix:@"/System/"]) continue;
            if (!app.localizedName.length) continue;
            if ([self isHiddenServiceWithoutIcons:app]) continue;
            [visible addObject:app];
        }
        
        // Let's sort by name.
        NSSortDescriptor *sort = [NSSortDescriptor sortDescriptorWithKey:@"localizedName" ascending:YES selector:@selector(localizedCaseInsensitiveCompare:)];
        self.allApps = [visible sortedArrayUsingDescriptors:@[sort]];
        self.filteredApps = self.allApps;
        
        dispatch_async(dispatch_get_main_queue(), ^{
            [self.tableView reloadData];
            self.navigationItem.rightBarButtonItem = self.doneItem; // nil unless several apps can be ticked
        });
    });
}

#pragma mark - Table View

- (NSUInteger)chosenIndexForBundleID:(NSString *)bundleID {
    // Exclusions are normalized case-insensitively, whereas Launch Services may
    // return mixed-case IDs (for example com.apple.MobileSMS).
    return [self.chosen indexOfObjectPassingTest:^BOOL(NSString *chosenID, NSUInteger index, BOOL *stop) {
        return [chosenID caseInsensitiveCompare:bundleID] == NSOrderedSame;
    }];
}

// Picking several apps: the ticked ones in a "Selected" section at the top, by name, and the rest
// below; ticking one moves it up there, unticking moves it back
- (NSArray<LSApplicationProxy *> *)selectedRows {
    if (!self.allowsMultipleApps) return @[];
    NSMutableArray *rows = [NSMutableArray array];
    for (LSApplicationProxy *app in self.filteredApps) {
        if ([self chosenIndexForBundleID:app.applicationIdentifier] != NSNotFound) [rows addObject:app];
    }
    return rows;
}

- (NSArray<LSApplicationProxy *> *)otherRows {
    if (!self.allowsMultipleApps) return self.filteredApps ?: @[];
    NSMutableArray *rows = [NSMutableArray array];
    for (LSApplicationProxy *app in self.filteredApps) {
        if ([self chosenIndexForBundleID:app.applicationIdentifier] == NSNotFound) [rows addObject:app];
    }
    return rows;
}

- (BOOL)hasSelectedSection {
    return [self selectedRows].count > 0;
}

- (LSApplicationProxy *)appAtIndexPath:(NSIndexPath *)indexPath {
    BOOL selectedSection = [self hasSelectedSection] && indexPath.section == 0;
    NSArray *rows = selectedSection ? [self selectedRows] : [self otherRows];
    return indexPath.row < (NSInteger)rows.count ? rows[indexPath.row] : nil;
}

- (NSIndexPath *)indexPathForApp:(LSApplicationProxy *)app {
    NSUInteger row = [[self selectedRows] indexOfObjectIdenticalTo:app];
    if (row != NSNotFound) return [NSIndexPath indexPathForRow:row inSection:0];
    row = [[self otherRows] indexOfObjectIdenticalTo:app];
    if (row == NSNotFound) return nil;
    return [NSIndexPath indexPathForRow:row inSection:[self hasSelectedSection] ? 1 : 0];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return [self hasSelectedSection] ? 2 : 1;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (![self hasSelectedSection]) return nil;
    return section == 0 ? @"Selected" : @"Apps";
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if ([self hasSelectedSection] && section == 0) return [self selectedRows].count;
    return [self otherRows].count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"AppCell" forIndexPath:indexPath];
    RCConfigManager *cm = [RCConfigManager sharedManager];
    cell.backgroundColor = [cm tweakColorForKey:@"blockBackground" defaultVal:0.12];
    UIView *selBg = [[UIView alloc] init];
    selBg.backgroundColor = [cm tweakColorForKey:@"selectionHighlight" defaultVal:0.15];
    cell.selectedBackgroundView = selBg;
    
    LSApplicationProxy *app = [self appAtIndexPath:indexPath];
    cell.textLabel.text = app.localizedName ?: app.applicationIdentifier;
    cell.detailTextLabel.text = app.applicationIdentifier;
    
    // Attempt to load icon
    // Format 0: Small, 1: Small 2x? 2: Table/List size?
    // Let's try standard UIImage private method
    UIImage *icon = [UIImage _applicationIconImageForBundleIdentifier:app.applicationIdentifier format:0 scale:[UIScreen mainScreen].scale];
    cell.imageView.image = icon;
    cell.accessoryType = (self.allowsMultipleApps && [self chosenIndexForBundleID:app.applicationIdentifier] != NSNotFound) ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    
    LSApplicationProxy *app = [self appAtIndexPath:indexPath];
    if (!app) return;
    NSString *bundleId = app.applicationIdentifier;
    NSString *name = app.localizedName ?: bundleId;

    if (self.allowsMultipleApps) {
        BOOL hadSelected = [self hasSelectedSection];
        NSUInteger selectedIndex = [self chosenIndexForBundleID:bundleId];
        if (selectedIndex != NSNotFound) [self.chosen removeObjectAtIndex:selectedIndex];
        else [self.chosen addObject:bundleId];
        self.doneItem.enabled = self.allowsEmptySelection || self.chosen.count > 0;
        BOOL hasSelected = [self hasSelectedSection];
        NSIndexPath *to = [self indexPathForApp:app];
        if (!to) { [tableView reloadData]; return; }
        if (hadSelected != hasSelected) {
            // The Selected section comes or goes, and the other section's title with it
            [UIView transitionWithView:tableView duration:0.2 options:UIViewAnimationOptionTransitionCrossDissolve
                            animations:^{ [tableView reloadData]; } completion:nil];
            return;
        }
        [tableView performBatchUpdates:^{
            [tableView deleteRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationFade];
            [tableView insertRowsAtIndexPaths:@[to] withRowAnimation:UITableViewRowAnimationFade];
        } completion:nil];
        return;
    }
    
    if (self.onAppSelected) {
        self.onAppSelected(name, bundleId);
    }
    
    if (self.suppressAutoPop) {
        return; // Caller handles navigation
    }
    
    if (self.searchController.isActive) {
        [self.searchController dismissViewControllerAnimated:NO completion:^{
            if (self.navigationController && self.navigationController.viewControllers.count > 1) {
                [self.navigationController popViewControllerAnimated:YES];
            } else if (self.presentingViewController) {
                [self dismissViewControllerAnimated:YES completion:nil];
            }
        }];
    } else {
        if (self.navigationController && self.navigationController.viewControllers.count > 1) {
            [self.navigationController popViewControllerAnimated:YES];
        } else if (self.presentingViewController) {
            [self dismissViewControllerAnimated:YES completion:nil];
        }
    }
}


// Multi-select: hands the ticked apps over
- (void)donePressed {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (NSString *bundleId in self.chosen) {
        NSString *name = bundleId; // an app that is no longer installed keeps its id
        for (LSApplicationProxy *app in self.allApps) {
            if ([app.applicationIdentifier caseInsensitiveCompare:bundleId] == NSOrderedSame) { name = app.localizedName ?: bundleId; break; }
        }
        [names addObject:name];
    }
    NSArray<NSString *> *selectedIds = [self.chosen copy];
    void (^finish)(void) = ^{
        if (self.onAppsSelected) self.onAppsSelected(names, selectedIds);
        if (self.suppressAutoPop) return; // Caller handles navigation
        if (self.navigationController && self.navigationController.viewControllers.count > 1) {
            [self.navigationController popViewControllerAnimated:YES];
        } else if (self.presentingViewController) {
            [self dismissViewControllerAnimated:YES completion:nil];
        }
    };
    if (self.searchController.isActive) {
        [self.searchController dismissViewControllerAnimated:NO completion:finish];
    } else {
        finish();
    }
}

#pragma mark - Search

- (void)updateSearchResultsForSearchController:(UISearchController *)searchController {
    NSString *text = searchController.searchBar.text;
    if (text.length == 0) {
        self.filteredApps = self.allApps;
    } else {
        NSPredicate *pred = [NSPredicate predicateWithFormat:@"localizedName CONTAINS[cd] %@ OR applicationIdentifier CONTAINS[cd] %@", text, text];
        self.filteredApps = [self.allApps filteredArrayUsingPredicate:pred];
    }
    [self.tableView reloadData];
}

@end

NSString *RCAppNamesForBundleIds(NSArray<NSString *> *bundleIds) {
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    Class proxyClass = NSClassFromString(@"LSApplicationProxy");
    for (NSString *bundleId in bundleIds) {
        NSString *name = bundleId;
        if (proxyClass) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
            id proxy = [proxyClass performSelector:@selector(applicationProxyForIdentifier:) withObject:bundleId];
            NSString *localized = [proxy performSelector:@selector(localizedName)];
#pragma clang diagnostic pop
            if (localized.length) name = localized;
        }
        [names addObject:name];
    }
    return [names componentsJoinedByString:@", "];
}
