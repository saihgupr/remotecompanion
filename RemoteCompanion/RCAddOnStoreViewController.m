#import "RCAddOnStoreViewController.h"
#import "RCAddOnCatalog.h"
#import "RCConfigManager.h"

static NSString *const kRCStoreURL = @"https://raw.githubusercontent.com/saihgupr/RemoteCompanion/main/RemoteCompanion/addon-store.json";

@interface RCAddOnStoreViewController ()
@property (nonatomic, copy) NSArray<NSDictionary *> *addOns;     // as listed in the file
@property (nonatomic, copy) NSArray<NSDictionary *> *available;  // not installed, by name
@property (nonatomic, copy) NSArray<NSDictionary *> *installed;
@property (nonatomic, strong) NSMutableDictionary<NSString *, UIImage *> *icons; // by package
@property (nonatomic, strong) NSURLSession *session;
@end

@implementation RCAddOnStoreViewController

- (instancetype)init {
    return [super initWithStyle:UITableViewStyleInsetGrouped];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Get Add-ons";
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 64;
    RCConfigManager *cm = [RCConfigManager sharedManager];
    UIColor *bg = [cm tweakColorForKey:@"settingsBackground" defaultVal:[cm tweakValueForKey:@"mainBackground" defaultVal:0.09]];
    self.view.backgroundColor = bg;
    self.tableView.separatorColor = [cm tweakColorForKey:@"separators" defaultVal:0.30];

    self.icons = [NSMutableDictionary dictionary];
    self.session = [NSURLSession sessionWithConfiguration:[NSURLSessionConfiguration defaultSessionConfiguration]];
    self.addOns = [RCAddOnStoreViewController storedAddOns];
    [self readInstalled];
    [self refresh];
    // Back from Sileo: what was just installed moves to Installed
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(readInstalled) name:UIApplicationWillEnterForegroundNotification object:nil];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_session invalidateAndCancel];
}

#pragma mark - The list

// Checked entry by entry, since the file can come from the network: a package id and web
// addresses only, as they end up in links. nil when it isn't a list this version reads.
+ (NSArray<NSDictionary *> *)addOnsFromData:(NSData *)data {
    id file = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    if (![file isKindOfClass:[NSDictionary class]] || ![file[@"version"] isEqual:@1] || ![file[@"addons"] isKindOfClass:[NSArray class]]) return nil;
    NSCharacterSet *notId = [[NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyz0123456789.+-"] invertedSet];
    NSMutableArray *addOns = [NSMutableArray array];
    for (NSDictionary *one in file[@"addons"]) {
        if (![one isKindOfClass:[NSDictionary class]]) continue;
        BOOL good = YES;
        for (NSString *key in @[@"package", @"name", @"description", @"source"]) {
            if (![one[key] isKindOfClass:[NSString class]] || ![one[key] length]) good = NO;
        }
        if (!good || [one[@"package"] rangeOfCharacterFromSet:notId].location != NSNotFound) continue;
        for (NSString *key in @[@"source", @"icon", @"website"]) {
            if (one[key] && (![one[key] isKindOfClass:[NSString class]] || ![[NSURL URLWithString:one[key]].scheme isEqualToString:@"https"])) good = NO;
        }
        if (one[@"symbol"] && ![one[@"symbol"] isKindOfClass:[NSString class]]) good = NO;
        if (good) [addOns addObject:one];
    }
    return addOns.count ? addOns : nil;
}

// The last downloaded list. iOS may clear it to free space, and the app's own list is used again
+ (NSString *)savedListPath {
    NSString *caches = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject;
    return [caches stringByAppendingPathComponent:@"com.saihgupr.remotecompanion/addon-store.json"];
}

// What to show before the refresh: the saved list, or the app's own when an update made that newer
+ (NSArray<NSDictionary *> *)storedAddOns {
    NSString *saved = [self savedListPath], *bundled = [[NSBundle mainBundle] pathForResource:@"addon-store" ofType:@"json"];
    NSDate *(^date)(NSString *) = ^NSDate *(NSString *path) {
        return (path ? [[NSFileManager defaultManager] attributesOfItemAtPath:path error:nil].fileModificationDate : nil) ?: [NSDate distantPast];
    };
    NSArray *addOns = nil;
    if ([date(saved) compare:date(bundled)] == NSOrderedDescending) addOns = [self addOnsFromData:[NSData dataWithContentsOfFile:saved]];
    return addOns ?: [self addOnsFromData:bundled ? [NSData dataWithContentsOfFile:bundled] : nil] ?: @[];
}

- (void)refresh {
    __weak typeof(self) weakSelf = self;
    NSURLRequest *request = [NSURLRequest requestWithURL:[NSURL URLWithString:kRCStoreURL] cachePolicy:NSURLRequestReloadRevalidatingCacheData timeoutInterval:10];
    [[self.session dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        BOOL ok = [response isKindOfClass:[NSHTTPURLResponse class]] && ((NSHTTPURLResponse *)response).statusCode == 200;
        NSArray *addOns = ok ? [RCAddOnStoreViewController addOnsFromData:data] : nil;
        if (!addOns) return; // the stored list stays
        NSString *saved = [RCAddOnStoreViewController savedListPath];
        [[NSFileManager defaultManager] createDirectoryAtPath:saved.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
        [data writeToFile:saved atomically:YES];
        dispatch_async(dispatch_get_main_queue(), ^{
            if ([addOns isEqualToArray:weakSelf.addOns]) return;
            weakSelf.addOns = addOns;
            [weakSelf readInstalled];
        });
    }] resume];
}

// A file under the jailbreak's root, wherever that is; nil when it isn't there
static NSString *RCStoreFirstPath(NSArray<NSString *> *paths) {
    NSString *app = [[NSBundle mainBundle].bundlePath stringByDeletingLastPathComponent]; // <root>/Applications
    for (NSString *root in @[[app stringByDeletingLastPathComponent], @"/var/jb", @"/"]) {
        for (NSString *path in paths) {
            NSString *full = [root stringByAppendingPathComponent:path];
            if ([[NSFileManager defaultManager] fileExistsAtPath:full]) return full;
        }
    }
    return nil;
}

+ (NSSet<NSString *> *)installedPackages {
    NSString *path = RCStoreFirstPath(@[@"var/lib/dpkg/status", @"Library/dpkg/status"]);
    NSString *status = path ? [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil] : nil;
    NSMutableSet *packages = [NSMutableSet set];
    for (NSString *entry in [status componentsSeparatedByString:@"\n\n"]) {
        NSString *package = nil;
        BOOL installed = NO;
        for (NSString *line in [entry componentsSeparatedByString:@"\n"]) {
            if ([line hasPrefix:@"Package: "]) package = [line substringFromIndex:9];
            else if ([line hasPrefix:@"Status: "]) installed = [line hasSuffix:@" installed"];
        }
        if (package && installed) [packages addObject:package];
    }
    return packages;
}

- (void)readInstalled {
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSSet *packages = [RCAddOnStoreViewController installedPackages];
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            NSArray *sorted = [strongSelf.addOns sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
                return [a[@"name"] localizedCaseInsensitiveCompare:b[@"name"]];
            }];
            NSPredicate *has = [NSPredicate predicateWithBlock:^BOOL(NSDictionary *one, NSDictionary *bindings) { return [packages containsObject:one[@"package"]]; }];
            strongSelf.installed = [sorted filteredArrayUsingPredicate:has];
            strongSelf.available = [sorted filteredArrayUsingPredicate:[NSCompoundPredicate notPredicateWithSubpredicate:has]];
            [strongSelf.tableView reloadData];
            [strongSelf loadIcons];
        });
    });
}

- (void)loadIcons {
    __weak typeof(self) weakSelf = self;
    for (NSDictionary *one in self.addOns) {
        NSString *package = one[@"package"];
        if (!one[@"icon"] || self.icons[package]) continue;
        [[self.session dataTaskWithURL:[NSURL URLWithString:one[@"icon"]] completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
            UIImage *image = data ? [UIImage imageWithData:data] : nil;
            if (!image) return;
            CGRect box = CGRectMake(0, 0, 36, 36);
            UIImage *icon = [[[UIGraphicsImageRenderer alloc] initWithSize:box.size] imageWithActions:^(UIGraphicsImageRendererContext *context) {
                [[UIBezierPath bezierPathWithRoundedRect:box cornerRadius:8] addClip];
                [image drawInRect:box];
            }];
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) strongSelf = weakSelf;
                if (!strongSelf || strongSelf.icons[package]) return;
                strongSelf.icons[package] = icon;
                for (NSIndexPath *path in strongSelf.tableView.indexPathsForVisibleRows) {
                    if ([[strongSelf addOnAt:path][@"package"] isEqualToString:package]) [strongSelf.tableView reloadRowsAtIndexPaths:@[path] withRowAnimation:UITableViewRowAnimationNone];
                }
            });
        }] resume];
    }
}

#pragma mark - Table view

- (NSArray<NSArray<NSDictionary *> *> *)groups {
    NSMutableArray *groups = [NSMutableArray array];
    if (self.available.count) [groups addObject:self.available];
    if (self.installed.count) [groups addObject:self.installed];
    return groups;
}

- (NSDictionary *)addOnAt:(NSIndexPath *)path {
    NSArray *groups = [self groups];
    if (path.section >= (NSInteger)groups.count || path.row >= (NSInteger)[groups[path.section] count]) return nil;
    return groups[path.section][path.row];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return [self groups].count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return [self groups][section].count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return [self groups][section] == self.installed ? @"Installed" : @"Available";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return section == (NSInteger)[self groups].count - 1 ? @"Opens in the package manager." : nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"AddOn"] ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"AddOn"];
    RCConfigManager *cm = [RCConfigManager sharedManager];
    NSDictionary *one = [self addOnAt:indexPath];
    cell.backgroundColor = [cm tweakColorForKey:@"blockBackground" defaultVal:0.12];
    UIView *selected = [[UIView alloc] init];
    selected.backgroundColor = [cm tweakColorForKey:@"selectionHighlight" defaultVal:0.15];
    cell.selectedBackgroundView = selected;
    cell.textLabel.text = one[@"name"];
    cell.textLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    cell.detailTextLabel.text = one[@"description"];
    cell.detailTextLabel.font = [UIFont systemFontOfSize:13];
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    cell.detailTextLabel.numberOfLines = 0;
    cell.imageView.image = self.icons[one[@"package"]] ?: [self symbolIcon:one[@"symbol"]];
    cell.imageView.tintColor = [UIColor systemOrangeColor];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

// The symbol in the middle of an icon's space, so the names line up while the icons load
- (UIImage *)symbolIcon:(NSString *)name {
    UIImageSymbolConfiguration *size = [UIImageSymbolConfiguration configurationWithPointSize:20 weight:UIImageSymbolWeightRegular];
    UIImage *symbol = (name ? [UIImage systemImageNamed:name withConfiguration:size] : nil) ?: [UIImage systemImageNamed:[RCAddOnCatalog defaultSymbol] withConfiguration:size];
    CGSize box = CGSizeMake(36, 36);
    return [[[[UIGraphicsImageRenderer alloc] initWithSize:box] imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [symbol drawAtPoint:CGPointMake((box.width - symbol.size.width) / 2, (box.height - symbol.size.height) / 2)];
    }] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSDictionary *one = [self addOnAt:indexPath];
    if (!one) return;
    if ([self.installed containsObject:one] || [RCAddOnStoreViewController hasSource:one[@"source"]]) {
        [self openPackage:one];
        return;
    }
    NSURL *source = [NSURL URLWithString:one[@"source"]];
    NSString *shown = [[source.host stringByAppendingString:source.path ?: @""] stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"/"]];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Add Source"
                                                                   message:[NSString stringWithFormat:@"%@ comes from %@. Add this source to install it.", one[@"name"], shown]
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    UIAlertAction *add = [UIAlertAction actionWithTitle:@"Add Source" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [self openFirstOf:@[[@"sileo://source/" stringByAppendingString:one[@"source"]], [self zebraLinkFor:one], one[@"website"] ?: one[@"source"]]];
    }];
    [alert addAction:add];
    alert.preferredAction = add;
    [self presentViewController:alert animated:YES completion:nil];
}

#pragma mark - Package manager

// Whether the source is already added. Yes when the list can't be read: the package page then says
// whether it was found.
+ (BOOL)hasSource:(NSString *)source {
    NSString *folder = RCStoreFirstPath(@[@"etc/apt/sources.list.d"]);
    NSArray *files = folder ? [[NSFileManager defaultManager] contentsOfDirectoryAtPath:folder error:nil] : nil;
    if (!files.count) return YES;
    NSString *(^plain)(NSString *) = ^NSString *(NSString *address) {
        NSURL *url = [NSURL URLWithString:address];
        NSString *path = [url.path stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"/."]];
        return url.host ? [[NSString stringWithFormat:@"%@/%@", url.host, path ?: @""] lowercaseString] : nil;
    };
    NSString *wanted = plain(source);
    for (NSString *file in files) {
        if (![@[@"sources", @"list"] containsObject:file.pathExtension]) continue;
        NSString *text = [NSString stringWithContentsOfFile:[folder stringByAppendingPathComponent:file] encoding:NSUTF8StringEncoding error:nil];
        for (NSString *line in [text componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]]) {
            if ([line hasPrefix:@"#"]) continue;
            for (NSString *word in [line componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]) {
                if ([word hasPrefix:@"http"] && [plain(word) isEqualToString:wanted]) return YES;
            }
        }
    }
    return NO;
}

// Zebra keeps its own list of sources, so its link names the source: it offers to add a missing one
- (NSString *)zebraLinkFor:(NSDictionary *)one {
    return [NSString stringWithFormat:@"zbra://packages/%@?source=%@", one[@"package"], one[@"source"]];
}

- (void)openPackage:(NSDictionary *)one {
    [self openFirstOf:@[[@"sileo://package/" stringByAppendingString:one[@"package"]], [self zebraLinkFor:one], one[@"website"] ?: one[@"source"]]];
}

// The first address something opens: Sileo, Zebra, then the web page
- (void)openFirstOf:(NSArray<NSString *> *)addresses {
    if (!addresses.count) return;
    NSURL *url = [NSURL URLWithString:addresses.firstObject];
    NSArray *rest = [addresses subarrayWithRange:NSMakeRange(1, addresses.count - 1)];
    if (!url) { [self openFirstOf:rest]; return; }
    [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:^(BOOL opened) {
        if (!opened) [self openFirstOf:rest];
    }];
}

@end
