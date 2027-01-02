#import "RCSymbolPickerViewController.h"
#import "RCConfigManager.h"
#import "RCCategoryBar.h"
#import "RCActionTile.h"
#import "RCActionPickerViewController.h"
#import "RCTriggerIcons.h"
#import "RCSearchClose.h"

// One of the files iOS keeps about its own symbols, or nil
static id RCSystemSymbolFile(NSString *name) {
    NSData *data = [NSData dataWithContentsOfFile:[NSString stringWithFormat:@"/System/Library/CoreServices/CoreGlyphs.bundle/%@.plist", name]];
    return data ? [NSPropertyListSerialization propertyListWithData:data options:0 format:nil error:nil] : nil;
}

// All the symbols this iOS version has, in Apple's order. Without the drawings for other scripts (".ar"),
// which iOS chooses by itself.
static NSArray<NSString *> *RCSystemSymbols(void) {
    static NSArray *list;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSSet *scripts = [NSSet setWithObjects:@"ar", @"he", @"hi", @"ja", @"ko", @"th", @"zh", @"rtl", @"bn", @"gu", @"kn", @"ml", @"mni", @"mr", @"my", @"km", @"or", @"pa", @"sat", @"si", @"ta", @"te", @"el", @"ru", nil];
        NSMutableArray *names = [NSMutableArray array];
        id order = RCSystemSymbolFile(@"symbol_order");
        for (NSString *name in [order isKindOfClass:[NSArray class]] ? order : @[]) {
            if ([name isKindOfClass:[NSString class]] && ![scripts containsObject:name.pathExtension]) [names addObject:name];
        }
        list = names;
    });
    return list;
}

// Lower-case words a symbol is found by: its name's, and iOS's own search words ("coffee" for cup.and.saucer)
static NSArray<NSString *> *RCSymbolWords(NSString *name) {
    static NSDictionary *extra;
    static NSMutableDictionary *known;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        id words = RCSystemSymbolFile(@"symbol_search");
        extra = [words isKindOfClass:[NSDictionary class]] ? words : @{};
        known = [NSMutableDictionary dictionary];
    });
    NSArray *found = known[name];
    if (found) return found;
    NSMutableString *text = [(RCDrawnIconTitle(name) ?: name) mutableCopy];
    for (id word in [extra[name] isKindOfClass:[NSArray class]] ? extra[name] : @[]) [text appendFormat:@" %@", word];
    found = [text.lowercaseString componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@" ."]];
    known[name] = found;
    return found;
}

// How well a symbol fits the search: 0 when each term starts one of its words, 1 when each is in one, or -1
static NSInteger RCSymbolFit(NSString *name, NSArray<NSString *> *terms) {
    NSInteger fit = 0;
    NSArray *words = RCSymbolWords(name);
    for (NSString *term in terms) {
        BOOL starts = NO, inside = NO;
        for (NSString *word in words) {
            NSRange range = [word rangeOfString:term];
            if (range.location == 0) { starts = YES; break; }
            if (range.location != NSNotFound) inside = YES;
        }
        if (!starts && !inside) return -1;
        if (!starts) fit = 1;
    }
    return fit;
}

// The icons of RC's own actions
static NSArray<NSString *> *RCActionSymbols(void) {
    static NSArray *list;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableOrderedSet *names = [NSMutableOrderedSet orderedSet];
        for (NSArray *section in [[[RCActionPickerViewController alloc] init] catalogSections]) {
            for (NSDictionary *action in section) {
                NSString *icon = action[@"icon"];
                if ([icon isKindOfClass:[NSString class]] && icon.length && [UIImage systemImageNamed:icon]) [names addObject:icon];
            }
        }
        list = names.array;
    });
    return list;
}

// Categories of symbols: title, names. The chosen ones come first, then the rest of iOS's own category.
static NSArray<NSArray *> *RCSymbolCategories(void) {
    static NSArray *list;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSArray *raw = @[
            @[@"Common", @[@"bell.fill", @"bell.slash.fill", @"bell.badge.fill", @"checkmark.circle.fill", @"xmark.circle.fill", @"exclamationmark.triangle.fill", @"exclamationmark.circle.fill", @"info.circle.fill", @"questionmark.circle.fill", @"star.fill", @"heart.fill", @"flag.fill", @"bolt.fill", @"sparkles", @"hand.thumbsup.fill", @"hand.thumbsdown.fill", @"hand.raised.fill", @"lightbulb.fill", @"flame.fill", @"gift.fill", @"tag.fill", @"bookmark.fill", @"pin.fill", @"eye.fill", @"eye.slash.fill", @"lock.fill", @"lock.open.fill", @"key.fill", @"shield.fill", @"person.fill", @"person.2.fill", @"house.fill", @"gearshape.fill", @"trash.fill", @"pencil", @"paperplane.fill", @"envelope.fill", @"message.fill", @"text.bubble.fill", @"phone.fill", @"magnifyingglass", @"link", @"doc.fill", @"folder.fill"]],
            @[@"Media", @[@"play.fill", @"pause.fill", @"stop.fill", @"playpause.fill", @"forward.fill", @"backward.fill", @"forward.end.fill", @"backward.end.fill", @"shuffle", @"repeat", @"repeat.1", @"music.note", @"music.note.list", @"music.mic", @"headphones", @"speaker.fill", @"speaker.slash.fill", @"speaker.wave.1.fill", @"speaker.wave.2.fill", @"speaker.wave.3.fill", @"mic.fill", @"mic.slash.fill", @"camera.fill", @"video.fill", @"video.slash.fill", @"photo.fill", @"film.fill", @"tv.fill", @"radio", @"airplayaudio", @"airplayvideo", @"hifispeaker.fill", @"waveform", @"record.circle.fill"]],
            @[@"Devices", @[@"iphone", @"ipad", @"applewatch", @"airpods", @"airpodspro", @"laptopcomputer", @"desktopcomputer", @"display", @"keyboard", @"printer.fill", @"gamecontroller.fill", @"flashlight.on.fill", @"flashlight.off.fill", @"battery.100", @"battery.25", @"battery.0", @"battery.100.bolt", @"powerplug.fill", @"bolt.circle.fill", @"cpu", @"memorychip", @"externaldrive.fill", @"simcard.fill", @"faceid", @"touchid", @"lock.rotation", @"rotate.right.fill", @"iphone.radiowaves.left.and.right", @"car.fill"]],
            @[@"Connectivity", @[@"wifi", @"wifi.slash", @"wifi.exclamationmark", @"antenna.radiowaves.left.and.right", @"airplane", @"dot.radiowaves.left.and.right", @"personalhotspot", @"network", @"globe", @"location.fill", @"location.slash.fill", @"cloud.fill", @"icloud.fill", @"icloud.slash.fill", @"arrow.down.circle.fill", @"arrow.up.circle.fill", @"arrow.triangle.2.circlepath"]],
            @[@"Home", @[@"house.fill", @"lightbulb.fill", @"lightbulb.slash.fill", @"lamp.desk.fill", @"fan.fill", @"thermometer", @"door.left.hand.open", @"bed.double.fill", @"sofa.fill", @"washer.fill", @"lock.shield.fill", @"sensor.fill", @"web.camera.fill", @"key.fill"]],
            @[@"Weather & Time", @[@"sun.max.fill", @"moon.fill", @"moon.stars.fill", @"cloud.sun.fill", @"cloud.rain.fill", @"cloud.bolt.fill", @"cloud.snow.fill", @"snowflake", @"wind", @"tornado", @"umbrella.fill", @"thermometer.sun.fill", @"sunrise.fill", @"sunset.fill", @"moon.zzz.fill", @"zzz", @"alarm.fill", @"clock.fill", @"timer", @"hourglass", @"stopwatch.fill", @"calendar"]],
            @[@"Life", @[@"heart.text.square.fill", @"waveform.path.ecg", @"figure.walk", @"bicycle", @"drop.fill", @"pills.fill", @"cross.fill", @"bandage.fill", @"cup.and.saucer.fill", @"fork.knife", @"cart.fill", @"bag.fill", @"creditcard.fill", @"dollarsign.circle.fill", @"briefcase.fill", @"book.fill", @"graduationcap.fill", @"pawprint.fill", @"leaf.fill", @"gamecontroller.fill"]],
            @[@"Symbols", @[@"plus.circle.fill", @"minus.circle.fill", @"multiply.circle.fill", @"number", @"textformat", @"checkmark", @"xmark", @"exclamationmark", @"questionmark", @"arrow.right", @"arrow.left", @"arrow.up", @"arrow.down", @"arrow.clockwise", @"arrow.counterclockwise", @"arrow.uturn.backward", @"chevron.right", @"circle.fill", @"square.fill", @"triangle.fill", @"diamond.fill", @"hexagon.fill", @"seal.fill", @"power", @"togglepower", @"slider.horizontal.3", @"switch.2", @"1.circle.fill", @"2.circle.fill", @"3.circle.fill", @"a.circle.fill"]],
        ];
        // Title, and iOS's categories in it
        NSArray *system = @[
            @[@"Common", @[]], @[@"Actions", @[]],
            @[@"Media", @[@"media", @"cameraandphotos"]], @[@"Devices", @[@"devices"]], @[@"Connectivity", @[@"connectivity"]],
            @[@"Home", @[@"home"]], @[@"Weather & Time", @[@"weather", @"time"]], @[@"Life", @[@"health", @"fitness"]],
            @[@"People", @[@"human", @"accessibility"]], @[@"Communication", @[@"communication"]], @[@"Travel", @[@"maps", @"transportation", @"automotive"]],
            @[@"Nature", @[@"nature"]], @[@"Objects", @[@"objectsandtools"]], @[@"Security", @[@"privacyandsecurity"]], @[@"Games", @[@"gaming"]],
            @[@"Money", @[@"commerce"]], @[@"Editing", @[@"editing", @"textformatting", @"keyboard"]], @[@"Shapes", @[@"shapes"]],
            @[@"Arrows", @[@"arrows"]], @[@"Symbols", @[@"math"]], @[@"Letters & Numbers", @[@"indices"]], @[@"Other", @[]],
        ];
        NSMutableDictionary *chosen = [NSMutableDictionary dictionary];
        for (NSArray *category in raw) chosen[category[0]] = category[1];
        NSMutableDictionary<NSString *, NSMutableArray *> *byKey = [NSMutableDictionary dictionary];
        NSMutableSet *known = [NSMutableSet set];
        for (NSArray *category in system) for (NSString *key in category[1]) [known addObject:key];
        id keys = RCSystemSymbolFile(@"symbol_categories");
        for (NSString *name in RCSystemSymbols()) {
            BOOL placed = NO;
            for (NSString *key in [keys isKindOfClass:[NSDictionary class]] ? keys[name] : nil) {
                if (![known containsObject:key]) continue;
                if (!byKey[key]) byKey[key] = [NSMutableArray array];
                [byKey[key] addObject:name];
                placed = YES;
            }
            if (placed) continue;
            if (!byKey[@"Other"]) byKey[@"Other"] = [NSMutableArray array];
            [byKey[@"Other"] addObject:name];
        }
        NSMutableArray *available = [NSMutableArray array];
        for (NSArray *category in system) {
            NSString *title = category[0];
            NSMutableOrderedSet *names = [NSMutableOrderedSet orderedSet];
            if ([title isEqualToString:@"Actions"]) [names addObjectsFromArray:RCActionSymbols()];
            for (NSString *name in chosen[title]) if ([UIImage systemImageNamed:name]) [names addObject:name];
            for (NSString *key in category[1]) [names addObjectsFromArray:byKey[key] ?: @[]];
            if ([title isEqualToString:@"Other"]) [names addObjectsFromArray:byKey[title] ?: @[]];
            if (names.count) [available addObject:@[title, names.array]];
        }
        list = available;
    });
    return list;
}

// A symbol, or one of RC's drawings
static UIImage *RCPickerIcon(NSString *name, CGFloat pointSize) {
    return RCDrawnIconNamed(name, pointSize) ?: [UIImage systemImageNamed:name];
}

#pragma mark - Tile

@interface RCSymbolTileCell ()
@property (nonatomic, strong) NSArray<NSLayoutConstraint *> *namedConstraints;
@property (nonatomic, strong) NSArray<NSLayoutConstraint *> *iconOnlyConstraints;
@end

UIImage *RCSymbolCategoryIcon(NSString *title) {
    NSDictionary *icons = @{ @"Favorites": @"star.fill", @"Common": @"sparkles", @"Media": @"music.note", @"Devices": @"iphone",
                             @"Connectivity": @"wifi", @"Home": @"house.fill", @"Weather & Time": @"cloud.sun.fill",
                             @"Life": @"heart.fill", @"Symbols": @"plus.circle.fill", @"Triggers": @"bolt.fill",
                             @"Actions": @"square.grid.2x2.fill", @"People": @"person.fill", @"Communication": @"message.fill", @"Travel": @"car.fill",
                             @"Nature": @"leaf.fill", @"Objects": @"folder.fill", @"Security": @"lock.fill", @"Games": @"gamecontroller.fill",
                             @"Money": @"creditcard.fill", @"Editing": @"pencil", @"Shapes": @"square.on.circle", @"Arrows": @"arrow.right",
                             @"Letters & Numbers": @"textformat", @"Other": @"ellipsis.circle.fill" };
    NSString *name = icons[title ?: @""];
    UIImage *image = name ? [UIImage systemImageNamed:name] : nil;
    return [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
}

CGSize RCSymbolTileSize(CGFloat gridWidth) {
    NSInteger perRow = RCLayoutPerRow(RCLayoutIcons);
    CGFloat width = gridWidth - 32;
    // The narrowest a tile gets at this many per row on a phone; a wider screen fits more
    CGFloat minimum = perRow <= 4 ? 76 : perRow == 5 ? 60 : 50;
    NSInteger columns = MAX(perRow, (NSInteger)floor((width + 8) / (minimum + 8)));
    CGFloat side = floor((width - 8 * (columns - 1)) / columns);
    return CGSizeMake(side, side);
}

@implementation RCSymbolTileCell

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        RCConfigManager *cm = [RCConfigManager sharedManager];
        self.contentView.backgroundColor = [cm tweakColorForKey:@"blockBackground" defaultVal:0.12];
        self.contentView.layer.cornerRadius = 12;
        self.contentView.layer.cornerCurve = kCACornerCurveContinuous;
        self.contentView.layer.borderColor = [UIColor systemBlueColor].CGColor;

        self.iconView = [[UIImageView alloc] init];
        self.iconView.contentMode = UIViewContentModeScaleAspectFit;
        self.iconView.preferredSymbolConfiguration = [UIImageSymbolConfiguration configurationWithPointSize:24 weight:UIImageSymbolWeightRegular];
        self.iconView.translatesAutoresizingMaskIntoConstraints = NO;
        [self.contentView addSubview:self.iconView];

        self.nameLabel = [[UILabel alloc] init];
        self.nameLabel.font = [UIFont systemFontOfSize:9.5];
        self.nameLabel.textColor = [UIColor secondaryLabelColor];
        self.nameLabel.textAlignment = NSTextAlignmentCenter;
        self.nameLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
        self.nameLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [self.contentView addSubview:self.nameLabel];

        self.namedConstraints = @[
            [self.iconView.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor constant:-7],
            [self.iconView.widthAnchor constraintEqualToConstant:30],
            [self.iconView.heightAnchor constraintEqualToConstant:30],
        ];
        self.iconOnlyConstraints = @[
            [self.iconView.centerYAnchor constraintEqualToAnchor:self.contentView.centerYAnchor],
            [self.iconView.widthAnchor constraintEqualToAnchor:self.contentView.widthAnchor multiplier:0.55],
            [self.iconView.heightAnchor constraintEqualToAnchor:self.iconView.widthAnchor],
        ];
        [NSLayoutConstraint activateConstraints:self.namedConstraints];
        [NSLayoutConstraint activateConstraints:@[
            [self.iconView.centerXAnchor constraintEqualToAnchor:self.contentView.centerXAnchor],
            [self.nameLabel.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:4],
            [self.nameLabel.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-4],
            [self.nameLabel.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-6],
        ]];
    }
    return self;
}

- (void)setIconOnly:(BOOL)iconOnly {
    if (iconOnly == _iconOnly) return;
    _iconOnly = iconOnly;
    [NSLayoutConstraint deactivateConstraints:iconOnly ? self.namedConstraints : self.iconOnlyConstraints];
    [NSLayoutConstraint activateConstraints:iconOnly ? self.iconOnlyConstraints : self.namedConstraints];
    self.nameLabel.hidden = iconOnly;
    // Drawn for the larger size, so it stays sharp
    self.iconView.preferredSymbolConfiguration = [UIImageSymbolConfiguration configurationWithPointSize:iconOnly ? 36 : 24 weight:UIImageSymbolWeightRegular];
}

- (void)setChosen:(BOOL)chosen {
    _chosen = chosen;
    RCConfigManager *cm = [RCConfigManager sharedManager];
    self.contentView.backgroundColor = chosen ? [[UIColor systemBlueColor] colorWithAlphaComponent:0.22] : [cm tweakColorForKey:@"blockBackground" defaultVal:0.12];
    self.contentView.layer.borderWidth = chosen ? 1.5 : 0;
    self.iconView.tintColor = chosen ? [UIColor systemBlueColor] : [UIColor labelColor];
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    [UIView animateWithDuration:0.12 animations:^{
        self.contentView.transform = highlighted ? CGAffineTransformMakeScale(0.94, 0.94) : CGAffineTransformIdentity;
    }];
}

@end

#pragma mark - Picker

@interface RCSymbolPickerViewController () <UICollectionViewDataSource, UICollectionViewDelegateFlowLayout, UISearchResultsUpdating>
@property (nonatomic, copy) NSString *selected;
@property (nonatomic, assign) BOOL allowsNone;
@property (nonatomic, strong) UICollectionView *collectionView;
@property (nonatomic, strong) RCCategoryBar *categoryBar;
@property (nonatomic, strong) UISearchController *searchController;
@property (nonatomic, assign) NSInteger category; // -1 = All
@property (nonatomic, strong) NSArray<NSArray *> *allCategories;
@property (nonatomic, strong) NSArray<NSString *> *shown; // "" = None
@end

@implementation RCSymbolPickerViewController

- (instancetype)initWithSelectedSymbol:(NSString *)selected allowsNone:(BOOL)allowsNone {
    self = [super initWithNibName:nil bundle:nil];
    if (self) {
        _selected = [selected copy] ?: @"";
        _allowsNone = allowsNone;
        _category = -1;
        self.title = @"Icon";
    }
    return self;
}

// The favorites (the ones this system has), then the categories
- (NSArray<NSArray *> *)categories {
    if (self.allCategories) return self.allCategories;
    NSMutableArray *favorites = [NSMutableArray array];
    for (NSString *name in self.favoriteSymbols ?: @[]) {
        if ([name isKindOfClass:[NSString class]] && [UIImage systemImageNamed:name] && ![favorites containsObject:name]) [favorites addObject:name];
    }
    NSMutableArray *categories = [RCSymbolCategories() mutableCopy];
    if (favorites.count) [categories insertObject:@[@"Favorites", favorites] atIndex:0];
    // Before the long ones
    if (self.listsTriggerIcons) [categories insertObject:@[@"Triggers", RCDrawnIconNames()] atIndex:MIN(categories.count, favorites.count ? 3 : 2)];
    self.allCategories = categories;
    return categories;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    RCConfigManager *cm = [RCConfigManager sharedManager];
    UIColor *bg = [cm tweakColorForKey:@"mainBackground" defaultVal:0.09];
    self.view.backgroundColor = bg;
    // A small title: pushed from a screen with large titles it would inherit one, a tall gap above
    // the search field and the category bar
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(donePressed)];

    self.searchController = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.searchController.searchResultsUpdater = self;
    self.searchController.obscuresBackgroundDuringPresentation = NO;
    self.searchController.hidesNavigationBarDuringPresentation = NO; // Done stays in reach
    self.searchController.searchBar.placeholder = @"Search or Type a Symbol Name";
    self.searchController.searchBar.autocapitalizationType = UITextAutocapitalizationTypeNone;
    self.navigationItem.searchController = self.searchController;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    self.definesPresentationContext = YES;

    NSMutableArray *titles = [NSMutableArray array], *chipIcons = [NSMutableArray array];
    for (NSArray *c in [self categories]) {
        [titles addObject:c[0]];
        [chipIcons addObject:RCSymbolCategoryIcon(c[0]) ?: (id)[NSNull null]];
    }
    self.categoryBar = [[RCCategoryBar alloc] initWithWidth:self.view.bounds.size.width screen:RCLayoutIcons];
    [self.categoryBar setChipTitles:titles icons:chipIcons];
    self.categoryBar.selectedIndex = -1;
    self.categoryBar.backgroundColor = bg;
    __weak typeof(self) weakSelf = self;
    self.categoryBar.onSelect = ^(NSInteger index) {
        weakSelf.category = index;
        [weakSelf reload];
        [weakSelf.collectionView setContentOffset:CGPointMake(0, -weakSelf.collectionView.adjustedContentInset.top) animated:NO];
    };
    [self.view addSubview:self.categoryBar];

    UICollectionViewFlowLayout *layout = [[UICollectionViewFlowLayout alloc] init];
    layout.minimumInteritemSpacing = 8;
    layout.minimumLineSpacing = 8;
    layout.sectionInset = UIEdgeInsetsMake(8, 16, 24, 16);
    self.collectionView = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:layout];
    self.collectionView.backgroundColor = bg;
    self.collectionView.alwaysBounceVertical = YES;
    self.collectionView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    self.collectionView.dataSource = self;
    self.collectionView.delegate = self;
    [self.collectionView registerClass:[RCSymbolTileCell class] forCellWithReuseIdentifier:@"Tile"];
    [self.view insertSubview:self.collectionView belowSubview:self.categoryBar];

    [self reload];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat top = self.view.safeAreaInsets.top, height = [self.categoryBar height]; // as many lines as Layout > Icons sets
    self.categoryBar.frame = CGRectMake(0, top, self.view.bounds.size.width, height);
    CGRect frame = CGRectMake(0, top + height, self.view.bounds.size.width, self.view.bounds.size.height - top - height);
    if (!CGRectEqualToRect(self.collectionView.frame, frame)) {
        self.collectionView.frame = frame;
        self.collectionView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
        self.collectionView.contentInset = UIEdgeInsetsMake(0, 0, self.view.safeAreaInsets.bottom, 0);
        ((UICollectionViewFlowLayout *)self.collectionView.collectionViewLayout).itemSize = RCSymbolTileSize(frame.size.width); // thousands: not asked one by one
    }
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    // Brings the current icon into view
    NSUInteger index = [self.shown indexOfObject:self.selected];
    if (self.selected.length && index != NSNotFound) {
        [self.collectionView scrollToItemAtIndexPath:[NSIndexPath indexPathForItem:index inSection:0] atScrollPosition:UICollectionViewScrollPositionCenteredVertically animated:NO];
    }
}

- (void)updateSearchResultsForSearchController:(UISearchController *)searchController {
    [self reload];
}

// The names to show: the chosen category (or all), narrowed by the search; a typed symbol name
// comes first
- (void)reload {
    NSString *query = [[self.searchController.searchBar.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] lowercaseString] ?: @"";
    NSMutableArray *terms = [[query componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@" ."]] mutableCopy];
    [terms removeObject:@""];
    NSMutableOrderedSet *names = [NSMutableOrderedSet orderedSet], *looser = [NSMutableOrderedSet orderedSet];
    NSArray *categories = [self categories];
    for (NSInteger i = 0; i < (NSInteger)categories.count; i++) {
        if (self.category >= 0 && i != self.category) continue;
        for (NSString *name in categories[i][1]) {
            if (!query.length) { [names addObject:name]; continue; }
            if ([names containsObject:name] || [looser containsObject:name]) continue;
            NSInteger fit = RCSymbolFit(name, terms);
            if (fit == 0) [names addObject:name];
            else if (fit > 0) [looser addObject:name];
        }
    }
    [names unionOrderedSet:looser];
    NSMutableArray *shown = [NSMutableArray array];
    NSString *typed = [query stringByReplacingOccurrencesOfString:@" " withString:@"."];
    if (typed.length && [UIImage systemImageNamed:typed]) {
        [names removeObject:typed];
        [shown addObject:typed];
    }
    if (!query.length && self.category < 0 && self.allowsNone) [shown addObject:@""];
    // The current icon stays findable in All even when it isn't in the list
    if (!query.length && self.category < 0 && self.selected.length && ![names containsObject:self.selected] && RCPickerIcon(self.selected, 22)) [shown addObject:self.selected];
    if (!query.length && self.category < 0 && self.suggestedIcon.length && RCPickerIcon(self.suggestedIcon, 22)) {
        [names removeObject:self.suggestedIcon];
        [shown removeObject:self.suggestedIcon];
        [shown insertObject:self.suggestedIcon atIndex:0];
    }
    [shown addObjectsFromArray:names.array];
    self.shown = shown;
    [self.collectionView reloadData];
}

#pragma mark - Grid

- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section {
    return self.shown.count;
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    RCSymbolTileCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"Tile" forIndexPath:indexPath];
    cell.iconOnly = RCLayoutNamesHidden(RCLayoutIcons);
    NSString *name = self.shown[indexPath.item];
    if (name.length) {
        cell.iconView.image = RCPickerIcon(name, cell.iconOnly ? 36 : 22);
        cell.nameLabel.text = RCDrawnIconTitle(name) ?: name;
    } else {
        cell.iconView.image = [UIImage systemImageNamed:@"nosign"];
        cell.nameLabel.text = @"None";
    }
    cell.chosen = [name isEqualToString:self.selected];
    cell.accessibilityLabel = cell.nameLabel.text;
    return cell;
}

- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    NSString *name = self.shown[indexPath.item];
    self.selected = name;
    for (RCSymbolTileCell *cell in collectionView.visibleCells) {
        NSIndexPath *path = [collectionView indexPathForCell:cell];
        if (path) cell.chosen = [self.shown[path.item] isEqualToString:name];
    }
    [[[UISelectionFeedbackGenerator alloc] init] selectionChanged];
    // Marked only: Done keeps it (Back leaves the icon as it was), so others can be tried first
}

- (void)donePressed {
    void (^onPick)(NSString *) = self.onPick;
    if (onPick && self.selected) onPick(self.selected);
    RCCloseSearchThen(self.searchController, self, ^{ [self.navigationController popViewControllerAnimated:YES]; });
}

@end
