#import "RCBannersViewController.h"
#import "RCActionPickerViewController.h"
#import "RCConfigManager.h"
#import "RCActionTile.h"
#import "RCAddOnCatalog.h"
#import "RCCategoryBar.h"
#import "RCTriggerIcons.h"
#import "RCToastEditorViewController.h"

// Lists the action picker's catalog; tapping an action adds/removes it from the
// config's "bannerActions". Each entry tells the tweak how to recognise the action:
//   id      - the catalog command (what this screen keys on)
//   title   - banner title (the action's name)
//   icon    - SF Symbol for the banner
//   toggle  - YES for toggles, which show their new state instead of just the name
//   match   - command patterns: ending in " ", ":" or "-" = prefix, otherwise exact
//   exclude - other catalog actions' longer patterns within this one's prefixes
//             (Open Camera "camera " must not catch Camera Shutter "camera shutter")
//
// Actions that show a banner of their own (Camera, Home Assistant, ...) are listed too,
// ticked unless switched off: their banners stay their own, and switching one off adds
// it to the config's "bannerOptOut", which the tweak checks before showing it.
@interface RCBannersViewController () <UICollectionViewDelegateFlowLayout, UISearchResultsUpdating>
@property (nonatomic, strong) NSArray<NSString *> *sectionTitles;
@property (nonatomic, strong) NSArray<NSArray<NSDictionary *> *> *sections;      // the catalog, by category
// What the table shows: the checked actions first ("Enabled"), then the rest by category. Ticking
// or unticking an action moves it between "Enabled" and its category.
@property (nonatomic, strong) NSArray<NSString *> *displayTitles;
@property (nonatomic, strong) NSArray<NSArray<NSDictionary *> *> *displaySections;
@property (nonatomic, strong) NSMutableSet<NSString *> *selectedIds;
@property (nonatomic, strong) NSMutableSet<NSString *> *optedOutIds;
// All, Enabled, then a chip per category; the chip picked (nil: All)
@property (nonatomic, strong) RCCategoryBar *categoryBar;
@property (nonatomic, copy) NSString *selectedCategory;
@property (nonatomic, strong) UISearchController *searchController;
@end

static NSString *const RCBannersEnabledTitle = @"Enabled";
static NSString *const RCBannersWakeNote = @"Wake Screen turns the display on when a banner arrives while the screen is off. Wait Until Screen Turns On saves banners that arrive while the screen is off and shows them when it wakes.";
static const CGFloat RCBannersWakeCardHeight = 52;
static const CGFloat RCBannersGridSide = 16; // the grid's side space (RCActionTile)

// The first section's header on All: the Wake Screen switch in its own card, its note, then the
// section's title, as the switches sit above the list in Select Shortcut
@interface RCBannersTopHeader : RCActionGridHeader
@property (nonatomic, strong) UISwitch *wakeSwitch;
@property (nonatomic, strong) UISwitch *waitSwitch;
@property (nonatomic, strong) UIView *card;
@property (nonatomic, strong) UIView *waitCard;
@property (nonatomic, strong) UILabel *note;
@end

@implementation RCBannersTopHeader

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        RCConfigManager *cm = [RCConfigManager sharedManager];
        _card = [[UIView alloc] init];
        _card.translatesAutoresizingMaskIntoConstraints = NO;
        _card.backgroundColor = [cm tweakColorForKey:@"blockBackground" defaultVal:0.12];
        _card.layer.cornerRadius = 10;
        _card.layer.borderWidth = 1.0;
        _card.layer.borderColor = [cm tweakColorForKey:@"borders" defaultVal:0.14].CGColor;
        [self addSubview:_card];

        UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"sun.max.fill"]];
        icon.tintColor = [UIColor systemYellowColor];
        icon.contentMode = UIViewContentModeScaleAspectFit;
        icon.translatesAutoresizingMaskIntoConstraints = NO;
        [_card addSubview:icon];

        UILabel *label = [[UILabel alloc] init];
        label.text = @"Wake Screen";
        label.font = [UIFont systemFontOfSize:17];
        label.textColor = [UIColor labelColor];
        label.translatesAutoresizingMaskIntoConstraints = NO;
        [_card addSubview:label];

        _wakeSwitch = [[UISwitch alloc] init];
        _wakeSwitch.translatesAutoresizingMaskIntoConstraints = NO;
        [_wakeSwitch addTarget:self action:@selector(wakeChanged:) forControlEvents:UIControlEventValueChanged];
        [_card addSubview:_wakeSwitch];

        _waitCard = [[UIView alloc] init];
        _waitCard.translatesAutoresizingMaskIntoConstraints = NO;
        _waitCard.backgroundColor = [cm tweakColorForKey:@"blockBackground" defaultVal:0.12];
        _waitCard.layer.cornerRadius = 10;
        _waitCard.layer.borderWidth = 1.0;
        _waitCard.layer.borderColor = [cm tweakColorForKey:@"borders" defaultVal:0.14].CGColor;
        [self addSubview:_waitCard];

        UIImageView *waitIcon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"clock.fill"]];
        waitIcon.tintColor = [UIColor systemBlueColor];
        waitIcon.contentMode = UIViewContentModeScaleAspectFit;
        waitIcon.translatesAutoresizingMaskIntoConstraints = NO;
        [_waitCard addSubview:waitIcon];

        UILabel *waitLabel = [[UILabel alloc] init];
        waitLabel.text = @"Wait Until Screen Turns On";
        waitLabel.font = [UIFont systemFontOfSize:17];
        waitLabel.textColor = [UIColor labelColor];
        waitLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [_waitCard addSubview:waitLabel];

        _waitSwitch = [[UISwitch alloc] init];
        _waitSwitch.translatesAutoresizingMaskIntoConstraints = NO;
        [_waitSwitch addTarget:self action:@selector(waitChanged:) forControlEvents:UIControlEventValueChanged];
        [_waitCard addSubview:_waitSwitch];

        _note = [[UILabel alloc] init];
        _note.text = RCBannersWakeNote;
        _note.font = [UIFont systemFontOfSize:13];
        _note.textColor = [UIColor secondaryLabelColor];
        _note.numberOfLines = 0;
        _note.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_note];

        UILayoutGuide *safe = self.safeAreaLayoutGuide;
        [NSLayoutConstraint activateConstraints:@[
            [_card.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:RCBannersGridSide],
            [_card.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-RCBannersGridSide],
            [_card.topAnchor constraintEqualToAnchor:self.topAnchor constant:8],
            [_card.heightAnchor constraintEqualToConstant:RCBannersWakeCardHeight],
            [icon.leadingAnchor constraintEqualToAnchor:_card.leadingAnchor constant:16],
            [icon.centerYAnchor constraintEqualToAnchor:_card.centerYAnchor],
            [icon.widthAnchor constraintEqualToConstant:24],
            [label.leadingAnchor constraintEqualToAnchor:icon.trailingAnchor constant:12],
            [label.centerYAnchor constraintEqualToAnchor:_card.centerYAnchor],
            [_wakeSwitch.trailingAnchor constraintEqualToAnchor:_card.trailingAnchor constant:-16],
            [_wakeSwitch.centerYAnchor constraintEqualToAnchor:_card.centerYAnchor],
            [label.trailingAnchor constraintLessThanOrEqualToAnchor:_wakeSwitch.leadingAnchor constant:-8],
            [_note.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:RCBannersGridSide + 4],
            [_note.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-(RCBannersGridSide + 4)],
            [_waitCard.leadingAnchor constraintEqualToAnchor:_card.leadingAnchor],
            [_waitCard.trailingAnchor constraintEqualToAnchor:_card.trailingAnchor],
            [_waitCard.topAnchor constraintEqualToAnchor:_card.bottomAnchor constant:8],
            [_waitCard.heightAnchor constraintEqualToConstant:RCBannersWakeCardHeight],
            [waitIcon.leadingAnchor constraintEqualToAnchor:_waitCard.leadingAnchor constant:16],
            [waitIcon.centerYAnchor constraintEqualToAnchor:_waitCard.centerYAnchor],
            [waitIcon.widthAnchor constraintEqualToConstant:24],
            [waitLabel.leadingAnchor constraintEqualToAnchor:waitIcon.trailingAnchor constant:12],
            [waitLabel.centerYAnchor constraintEqualToAnchor:_waitCard.centerYAnchor],
            [_waitSwitch.trailingAnchor constraintEqualToAnchor:_waitCard.trailingAnchor constant:-16],
            [_waitSwitch.centerYAnchor constraintEqualToAnchor:_waitCard.centerYAnchor],
            [waitLabel.trailingAnchor constraintLessThanOrEqualToAnchor:_waitSwitch.leadingAnchor constant:-8],
            [_note.topAnchor constraintEqualToAnchor:_waitCard.bottomAnchor constant:7],
        ]];
    }
    return self;
}

- (void)setTitle:(NSString *)title icon:(UIImage *)icon {
    [super setTitle:title icon:icon];
    self.wakeSwitch.on = [RCConfigManager sharedManager].toastsWakeScreen;
    self.waitSwitch.on = [RCConfigManager sharedManager].bannersWaitForScreenOn;
}

- (void)wakeChanged:(UISwitch *)sender {
    [RCConfigManager sharedManager].toastsWakeScreen = sender.on;
}

- (void)waitChanged:(UISwitch *)sender {
    [RCConfigManager sharedManager].bannersWaitForScreenOn = sender.on;
}

// The two cards, note and gap above the title
+ (CGFloat)extraHeightForWidth:(CGFloat)width {
    return 8 + RCBannersWakeCardHeight + 8 + RCBannersWakeCardHeight + RCActionGridNoteHeight(RCBannersWakeNote, width) + 4;
}

@end

// Catalog commands of the actions that show a banner of their own (the ids the tweak checks)
static NSSet<NSString *> *RCOwnBannerIds(void) {
    static NSSet *ids;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        ids = [NSSet setWithArray:@[@"__CAMERA_PICKER__", @"__CAMERA_VIDEO_PICKER__", @"camera record",
                                    @"__HA_PICKER__", @"__KM_TRIGGER__", @"__MQTT_PUBLISH__",
                                    @"sneakycam photo", @"sneakycam video",
                                    @"queue album", @"queue artist", @"shuffle all songs", @"delete current song",
                                    @"player queue album", @"player queue artist",
                                    @"player like", @"player love",
                                    @"player transfer", @"player pull"]];
    });
    return ids;
}

// Actions whose banner is their own: the built-in ones, and add-on actions with a banner
static BOOL RCHasOwnBanner(NSString *command) {
    if ([RCOwnBannerIds() containsObject:command]) return YES;
    for (NSDictionary *item in [RCAddOnCatalog bannerItems]) if ([item[@"id"] isEqualToString:command]) return YES;
    return NO;
}

// The picker's catalog, minus entries that don't run an action of their own
static NSArray<NSArray<NSDictionary *> *> *RCBannerCatalog(NSArray<NSString *> **titlesOut) {
    NSSet *skip = [NSSet setWithArray:@[@"__IF_CONDITION__", @"__CHOOSE_MENU__", @"__REPEAT__", @"__REPEAT_WHILE__", @"__EXIT_REPEAT__", @"__AUTHENTICATE__", @"__WAIT_UNTIL__", @"__SET_VARIABLE__", @"__DELAY__", @"__STOP_TRIGGER__", @"__TOAST__", @"__NOTIFICATION__", @"screen copy rect", @"scan camera", @"scan photo", @"__DEV_ANNOTATE__"]];
    RCActionPickerViewController *picker = [[RCActionPickerViewController alloc] init];
    NSArray *catalog = [picker catalogSections];
    NSArray *titles = [picker catalogSectionTitles];
    NSMutableArray *sections = [NSMutableArray array];
    NSMutableArray *sectionTitles = [NSMutableArray array];
    for (NSUInteger i = 0; i < catalog.count; i++) {
        NSMutableArray *items = [NSMutableArray array];
        for (NSDictionary *item in catalog[i]) {
            // An add-on's row is replaced by its actions, below
            if (![skip containsObject:item[@"command"]] && ![item[@"command"] hasPrefix:@"__ADDON__"]) [items addObject:item];
        }
        if (items.count) {
            [sections addObject:items];
            [sectionTitles addObject:i < titles.count ? titles[i] : @""];
        }
    }
    for (NSDictionary *addOn in [RCAddOnCatalog pickerSections]) {
        [sections addObject:addOn[@"actions"]];
        [sectionTitles addObject:addOn[@"title"]];
    }
    if (titlesOut) *titlesOut = sectionTitles;
    return sections;
}

@implementation RCBannersViewController

- (instancetype)init {
    return [super initWithCollectionViewLayout:RCActionGridLayout()];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Notification Banners";
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;

    RCConfigManager *cm = [RCConfigManager sharedManager];
    UIColor *bg = [cm tweakColorForKey:@"settingsBackground" defaultVal:[cm tweakValueForKey:@"mainBackground" defaultVal:0.09]];
    self.view.backgroundColor = bg;
    self.collectionView.backgroundColor = bg;
    self.collectionView.alwaysBounceVertical = YES;
    self.collectionView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    [self.collectionView registerClass:[RCActionTileCell class] forCellWithReuseIdentifier:@"Tile"];
    [self.collectionView registerClass:[RCActionRowCell class] forCellWithReuseIdentifier:@"Row"];
    // List or Compact (Settings), followed while open
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(layoutChanged:) name:RCLayoutChangedNotification object:nil];
    [self.collectionView registerClass:[RCActionGridHeader class] forSupplementaryViewOfKind:UICollectionElementKindSectionHeader withReuseIdentifier:@"Header"];
    [self.collectionView registerClass:[RCActionGridHeader class] forSupplementaryViewOfKind:UICollectionElementKindSectionFooter withReuseIdentifier:@"Footer"];
    [self.collectionView registerClass:[RCBannersTopHeader class] forSupplementaryViewOfKind:UICollectionElementKindSectionHeader withReuseIdentifier:@"TopHeader"];

    self.searchController = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.searchController.searchResultsUpdater = self;
    self.searchController.obscuresBackgroundDuringPresentation = NO;
    self.searchController.searchBar.placeholder = @"Search Actions";
    self.navigationItem.searchController = self.searchController;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    self.definesPresentationContext = YES;

    NSArray *titles = nil;
    self.sections = RCBannerCatalog(&titles);
    self.sectionTitles = titles;

    self.selectedIds = [NSMutableSet set];
    for (NSDictionary *entry in cm.bannerActions) {
        if ([entry[@"id"] isKindOfClass:[NSString class]]) [self.selectedIds addObject:entry[@"id"]];
    }
    // ANC Off and Transparency Mode were their own entries before Noise Control took all three modes
    if ([self.selectedIds containsObject:@"anc off"] || [self.selectedIds containsObject:@"anc transparency"]) [self.selectedIds addObject:@"anc on"];
    self.optedOutIds = [NSMutableSet setWithArray:cm.bannerOptOut];
    [self buildDisplaySections];

    // Category bar over the grid, as in Select Action. A chip shows only its actions.
    self.categoryBar = [[RCCategoryBar alloc] initWithWidth:self.view.bounds.size.width screen:RCLayoutBanners];
    NSArray *chips = [@[RCBannersEnabledTitle] arrayByAddingObjectsFromArray:self.sectionTitles];
    NSMutableArray *chipIcons = [NSMutableArray array];
    for (NSString *title in chips) [chipIcons addObject:[self chipIconForCategory:title]];
    [self.categoryBar setChipTitles:chips icons:chipIcons];
    self.categoryBar.selectedIndex = -1;
    __weak typeof(self) weakSelf = self;
    self.categoryBar.onSelect = ^(NSInteger index) {
        [weakSelf showCategory:(index >= 0 && index < (NSInteger)chips.count) ? chips[index] : nil];
    };
    [self.categoryBar attachToScrollView:self.collectionView];
}

// A category's chip icon: an action category's, else an add-on's own symbol
- (id)chipIconForCategory:(NSString *)title {
    UIImage *icon = RCActionCategoryIcon(title);
    if (icon) return icon;
    for (NSDictionary *addOn in [RCAddOnCatalog pickerSections]) {
        if (![addOn[@"title"] isEqualToString:title]) continue;
        icon = [addOn[@"icon"] isKindOfClass:[NSString class]] ? [UIImage systemImageNamed:addOn[@"icon"]] : nil;
        return [icon imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate] ?: RCActionCategoryIcon(@"Add-ons") ?: [NSNull null];
    }
    return [NSNull null];
}

- (void)showCategory:(NSString *)title {
    self.selectedCategory = title;
    [self buildDisplaySections];
    [self.collectionView reloadData];
    [self.collectionView setContentOffset:CGPointMake(0, -self.collectionView.adjustedContentInset.top) animated:NO];
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    [self.categoryBar scrollViewDidScroll:scrollView];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self.categoryBar layoutInScrollView:self.collectionView];
}

#pragma mark - Search

- (BOOL)isSearching {
    return self.searchController.isActive && self.searchController.searchBar.text.length > 0;
}

// What a search looks through: the picked chip's actions, or the whole catalog on All
- (NSArray<NSDictionary *> *)actionsForSearch {
    NSUInteger category = self.selectedCategory ? [self.sectionTitles indexOfObject:self.selectedCategory] : NSNotFound;
    if (category != NSNotFound) return self.sections[category];
    BOOL enabledOnly = [self.selectedCategory isEqualToString:RCBannersEnabledTitle];
    NSMutableArray<NSDictionary *> *actions = [NSMutableArray array];
    for (NSArray<NSDictionary *> *section in self.sections) {
        for (NSDictionary *item in section) {
            if (enabledOnly && ![self isChecked:item[@"command"]]) continue;
            [actions addObject:item];
        }
    }
    return actions;
}

- (void)updateSearchResultsForSearchController:(UISearchController *)searchController {
    [self buildDisplaySections];
    [self.collectionView reloadData];
}

// The checked actions in one section at the top, and each category without them (empty ones left out).
// With a category chip picked: that category, checked actions included. With Enabled: the checked ones.
// A search keeps to the chip picked above and shows its matches under one Search Results heading.
- (void)buildDisplaySections {
    if ([self isSearching]) {
        NSString *query = [self.searchController.searchBar.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        NSMutableArray<NSDictionary *> *matches = [NSMutableArray array];
        for (NSDictionary *item in [self actionsForSearch]) {
            for (NSString *key in @[@"name", @"shortName", @"command", @"keywords"]) {
                id value = item[key];
                if (![value isKindOfClass:[NSString class]]) continue;
                if ([(NSString *)value rangeOfString:query options:NSCaseInsensitiveSearch].location == NSNotFound) continue;
                [matches addObject:item];
                break;
            }
        }
        self.displayTitles = @[@"Search Results"];
        self.displaySections = @[matches];
        return;
    }
    NSUInteger category = self.selectedCategory ? [self.sectionTitles indexOfObject:self.selectedCategory] : NSNotFound;
    if (category != NSNotFound) {
        self.displayTitles = @[self.sectionTitles[category]];
        self.displaySections = @[self.sections[category]];
        return;
    }
    NSMutableArray *enabled = [NSMutableArray array], *titles = [NSMutableArray array], *sections = [NSMutableArray array];
    for (NSUInteger i = 0; i < self.sections.count; i++) {
        NSMutableArray *rest = [NSMutableArray array];
        for (NSDictionary *item in self.sections[i]) {
            if ([self isChecked:item[@"command"]]) [enabled addObject:item];
            else [rest addObject:item];
        }
        if (rest.count) {
            [titles addObject:i < self.sectionTitles.count ? self.sectionTitles[i] : @""];
            [sections addObject:rest];
        }
    }
    if ([self.selectedCategory isEqualToString:RCBannersEnabledTitle]) {
        // Kept when empty, so the screen still says what it is
        self.displayTitles = @[RCBannersEnabledTitle];
        self.displaySections = @[enabled];
        return;
    }
    if (enabled.count) {
        [titles insertObject:RCBannersEnabledTitle atIndex:0];
        [sections insertObject:enabled atIndex:0];
    }
    // Section Headings: Hide (Compact) - every action in one grid, the checked ones first, without headings
    if ([self compact] && RCLayoutSectionsHidden(RCLayoutBanners)) {
        NSMutableArray *all = [NSMutableArray array];
        for (NSArray *section in sections) [all addObjectsFromArray:section];
        self.displayTitles = @[@""];
        self.displaySections = @[all];
        return;
    }
    self.displayTitles = titles;
    self.displaySections = sections;
}

+ (NSUInteger)checkedCount {
    RCConfigManager *cm = [RCConfigManager sharedManager];
    NSSet *selected = [NSSet setWithArray:[cm.bannerActions valueForKey:@"id"]];
    NSSet *optedOut = [NSSet setWithArray:cm.bannerOptOut];
    NSUInteger count = 0;
    for (NSArray *section in RCBannerCatalog(NULL)) {
        for (NSDictionary *item in section) {
            NSString *command = item[@"command"];
            BOOL own = RCHasOwnBanner(command);
            if (own ? ![optedOut containsObject:command] : [selected containsObject:command]) count++;
        }
    }
    return count;
}

- (BOOL)isChecked:(NSString *)command {
    if (RCHasOwnBanner(command)) return ![self.optedOutIds containsObject:command];
    return [self.selectedIds containsObject:command];
}

#pragma mark - Matching

// Placeholder commands open a picker; these are the commands they produce.
- (NSArray<NSString *> *)patternsForCommand:(NSString *)command isToggle:(BOOL *)isToggle {
    static NSDictionary *placeholders;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        placeholders = @{
            @"__SET_VOLUME__": @[@"set-vol "],
            @"__SET_RINGER_VOLUME__": @[@"ringer volume "],
            @"__SET_BRIGHTNESS__": @[@"brightness "],
            @"__SET_NIGHT_SHIFT_WARMTH__": @[@"night shift warmth "],
            @"__SET_ORIENTATION__": @[@"orientation set "],
            @"__SAFARI_CLEAR_HISTORY__": @[@"safari clear-history ", @"safari clear history "],
            @"__CAMERA_PICKER__": @[@"camera ", @"open camera ", @"camera", @"open camera"],
            @"__CAMERA_VIDEO_PICKER__": @[@"camera video ", @"open camera video ", @"camera video", @"open camera video", @"camera 2x"],
            @"__BT_CONNECT__": @[@"bt connect ", @"bluetooth connect "],
            @"__BT_DISCONNECT__": @[@"bt disconnect ", @"bluetooth disconnect "],
            @"__AIRPLAY_CONNECT__": @[@"airplay connect "],
            @"__WATCH_FACE__": @[@"watch face "],
            @"__FOCUS__": @[@"focus on ", @"focus toggle ", @"focus off"],
            @"__OPEN_APP__": @[@"uiopen "],
            @"__WIDGET_LOOK__": @[@"widget icon ", @"widget color ", @"widget reset "],
            @"__WIDGET_SHOW__": @[@"widget show ", @"widget next", @"widget previous"],
            @"__SETTINGS_PAGE__": @[@"open settings "],
            @"__KILL_APP__": @[@"kill "],
            @"__SCREEN_TAP__": @[@"screen tap "],
            @"__SCREEN_WAIT__": @[@"screen wait "],
            @"__HA_PICKER__": @[@"ha "],
            @"__KM_TRIGGER__": @[@"km "],
            @"__MQTT_PUBLISH__": @[@"mqtt "],
            @"__SHORTCUT_PICKER__": @[@"shortcut:"],
            @"__LUA_SCRIPT__": @[@"lua ", @"lua_eval ", @"lua:"],
            @"__SSH_COMMAND__": @[@"ssh-run "],
            @"__REMOTE_RC_COMMAND__": @[@"rc-run "],
            @"__HTTP_REQUEST__": @[@"http-request "],
            @"__CLEAR_NOTIFICATIONS__": @[@"notify clear ", @"notify clear", @"clear notification ", @"clear notification", @"clear notifications ", @"clear notifications", @"clear-notification ", @"clear-notification", @"clear-notifications ", @"clear-notifications"],
            @"__PLAY_TONE__": @[@"tone ", @"tone"],
            @"__APP_NOTIFICATIONS__": @[@"app-notifications ", @"app-notifications"],
            @"__TIMER__": @[@"timer ", @"timer"],
            @"haptic": @[@"haptic", @"haptic "],
            @"__CUSTOM__": @[@"exec ", @"root ", @"sudo "]
        };
    });
    if (isToggle) *isToggle = NO;
    if (placeholders[command]) return placeholders[command];

    NSDictionary *info = [[RCConfigManager sharedManager] toggleInfoForCommand:command];
    if ([info[@"prefixes"] isKindOfClass:[NSArray class]] && [info[@"prefixes"] count]) {
        if (isToggle) *isToggle = YES;
        NSMutableArray *out = [NSMutableArray array];
        for (NSString *p in info[@"prefixes"]) [out addObject:[p lowercaseString]];
        return out;
    }
    // Brightness Up/Down take an optional step, so their banner covers the step too
    NSString *lower = [command lowercaseString];
    if ([lower isEqualToString:@"brightness up"] || [lower isEqualToString:@"brightness down"]) {
        return @[lower, [lower stringByAppendingString:@" "]];
    }
    return @[lower];
}

static BOOL RCBannerIsPrefixPattern(NSString *p) {
    if (p.length == 0) return NO;
    unichar last = [p characterAtIndex:p.length - 1];
    return last == ' ' || last == ':' || last == '-';
}

- (NSDictionary *)entryForItem:(NSDictionary *)item {
    NSString *command = item[@"command"];
    BOOL isToggle = NO;
    NSArray *patterns = [self patternsForCommand:command isToggle:&isToggle];

    // Longer patterns of other catalog actions that fall within this one's prefixes
    NSMutableOrderedSet *exclude = [NSMutableOrderedSet orderedSet];
    for (NSArray *section in self.sections) {
        for (NSDictionary *other in section) {
            if ([other[@"command"] isEqualToString:command]) continue;
            for (NSString *otherPattern in [self patternsForCommand:other[@"command"] isToggle:NULL]) {
                for (NSString *mine in patterns) {
                    if (RCBannerIsPrefixPattern(mine) && otherPattern.length > mine.length && [otherPattern hasPrefix:mine] && ![patterns containsObject:otherPattern]) {
                        [exclude addObject:otherPattern];
                    }
                }
            }
        }
    }

    NSString *title = item[@"name"];
    for (NSString *ellipsis in @[@"...", @"…"]) {
        if ([title hasSuffix:ellipsis]) title = [title substringToIndex:title.length - ellipsis.length];
    }
    return @{
        @"id": command,
        @"title": title,
        @"icon": item[@"icon"] ?: @"",
        @"toggle": @(isToggle),
        @"match": patterns,
        @"exclude": exclude.array
    };
}

- (void)saveSelection {
    NSMutableArray *entries = [NSMutableArray array];
    for (NSArray *section in self.sections) {
        for (NSDictionary *item in section) {
            if (RCHasOwnBanner(item[@"command"])) continue; // own banners: bannerOptOut instead
            if ([self.selectedIds containsObject:item[@"command"]]) [entries addObject:[self entryForItem:item]];
        }
    }
    [RCConfigManager sharedManager].bannerActions = entries;
    [RCConfigManager sharedManager].bannerOptOut = self.optedOutIds.allObjects;
}

#pragma mark - Edit Banner

// The banner's own title: the action's name, or for one that shows a banner of its own, that
// banner's (an add-on's may hold variables, so the action's name stands in)
- (NSString *)defaultTitleForItem:(NSDictionary *)item {
    static NSDictionary *own;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        own = @{ @"__CAMERA_PICKER__": @"Camera", @"__CAMERA_VIDEO_PICKER__": @"Camera", @"camera record": @"Camera",
                 @"__HA_PICKER__": @"Home Assistant", @"__KM_TRIGGER__": @"Keyboard Maestro", @"__MQTT_PUBLISH__": @"MQTT Published",
                 @"sneakycam photo": @"SneakyCam", @"sneakycam video": @"SneakyCam",
                 @"queue album": @"Album Queued", @"queue artist": @"Artist Queued", @"player queue album": @"Album Queued", @"player queue artist": @"Artist Queued",
                 @"delete current song": @"Song Deleted", @"player like": @"Liked", @"player transfer": @"Transferred", @"player pull": @"Pulled" };
    });
    return own[item[@"command"]] ?: [self entryForItem:item][@"title"];
}

- (void)editBannerForItem:(NSDictionary *)item {
    NSString *command = item[@"command"];
    NSDictionary *mine = [RCConfigManager sharedManager].bannerTexts[command];
    if (![mine isKindOfClass:[NSDictionary class]]) mine = nil;
    RCToastEditorViewController *editor = [[RCToastEditorViewController alloc] initWithToastTitle:mine[@"title"] message:mine[@"message"] ?: @"{status}" icon:mine[@"icon"] isNew:NO];
    editor.defaultTitle = [self defaultTitleForItem:item];
    editor.defaultIcon = [item[@"icon"] isKindOfClass:[NSString class]] ? item[@"icon"] : nil;
    BOOL toggle = NO;
    [self patternsForCommand:command isToggle:&toggle];
    editor.previewStatus = toggle ? @"On" : @"Status";
    void (^store)(NSDictionary *) = ^(NSDictionary *texts) {
        NSMutableDictionary *all = [[RCConfigManager sharedManager].bannerTexts mutableCopy];
        all[command] = texts.count ? texts : nil;
        [RCConfigManager sharedManager].bannerTexts = all;
    };
    editor.onSave = ^(NSString *title, NSString *message, NSString *icon) {
        NSMutableDictionary *texts = [NSMutableDictionary dictionary];
        if ([title stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]].length) texts[@"title"] = title;
        if (![message isEqualToString:@"{status}"]) texts[@"message"] = message;
        if (icon.length) texts[@"icon"] = icon;
        store(texts);
    };
    if (mine.count) editor.onReset = ^{ store(nil); };
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:editor];
    [self presentViewController:nav animated:YES completion:nil];
}

// Touch and hold a checked action, in List or Compact
- (UIContextMenuConfiguration *)collectionView:(UICollectionView *)collectionView contextMenuConfigurationForItemAtIndexPath:(NSIndexPath *)indexPath point:(CGPoint)point {
    NSDictionary *item = self.displaySections[indexPath.section][indexPath.item];
    if (![self isChecked:item[@"command"]]) return nil;
    __weak typeof(self) weakSelf = self;
    return [UIContextMenuConfiguration configurationWithIdentifier:nil previewProvider:nil actionProvider:^UIMenu *(NSArray<UIMenuElement *> *suggested) {
        return [UIMenu menuWithTitle:@"" children:@[
            [UIAction actionWithTitle:@"Edit Banner" image:[UIImage systemImageNamed:@"pencil"] identifier:nil handler:^(__kindof UIAction *action) { [weakSelf editBannerForItem:item]; }],
        ]];
    }];
}

#pragma mark - Grid

static NSString *const RCBannersNote = @"Checked actions show a banner whenever a trigger runs them. Toggles show their new state; other actions show their name. Tap the pencil to change the banner.";

- (NSInteger)numberOfSectionsInCollectionView:(UICollectionView *)collectionView {
    return self.displaySections.count;
}

- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section {
    return self.displaySections[section].count;
}

// Wake Screen sits above the list on All (not over one chip's actions)
- (BOOL)showsWakeCardInSection:(NSInteger)section {
    return section == 0 && !self.selectedCategory && ![self isSearching];
}

- (BOOL)compact {
    return RCLayoutIsCompact(RCLayoutBanners);
}

- (void)layoutChanged:(NSNotification *)note {
    if ([note.object isEqual:RCLayoutBanners]) [self buildDisplaySections]; // Section Headings, or List / Compact
    [self.collectionView.collectionViewLayout invalidateLayout];
    [self.collectionView reloadData];
}

// An add-on's banner under its own add-on's heading shows the action's name alone, without the
// add-on's name in front; the Enabled section mixes add-ons, so it keeps the full name
- (NSString *)nameForItem:(NSDictionary *)item inSection:(NSInteger)section {
    // (one grid without headings mixes them too)
    BOOL mixed = section < (NSInteger)self.displayTitles.count &&
                 ([self.displayTitles[section] isEqualToString:@"Enabled"] ||
                  [self.displayTitles[section] isEqualToString:@"Search Results"] ||
                  ![self.displayTitles[section] length]);
    NSString *shortName = item[@"shortName"];
    return !mixed && [shortName isKindOfClass:[NSString class]] && shortName.length ? shortName : item[@"name"];
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *item = self.displaySections[indexPath.section][indexPath.item];
    NSString *name = [self nameForItem:item inSection:indexPath.section];
    if (![self compact]) {
        // List: a row with a checkmark, in a rounded card per section
        RCActionRowCell *row = [collectionView dequeueReusableCellWithReuseIdentifier:@"Row" forIndexPath:indexPath];
        UIImage *rowImage = [item[@"image"] isKindOfClass:[UIImage class]] ? item[@"image"] : nil;
        [row setName:name icon:item[@"icon"] image:rowImage];
        row.checked = [self isChecked:item[@"command"]];
        __weak typeof(self) weakSelf = self;
        row.onEdit = row.checked ? ^{ [weakSelf editBannerForItem:item]; } : nil;
        [row setFirst:indexPath.item == 0 last:indexPath.item == (NSInteger)self.displaySections[indexPath.section].count - 1];
        return row;
    }
    RCActionTileCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"Tile" forIndexPath:indexPath];
    cell.iconOnly = RCLayoutNamesHidden(RCLayoutBanners);
    [cell setName:name icon:item[@"icon"]];
    cell.checked = [self isChecked:item[@"command"]];
    cell.plainChecked = YES;
    __weak typeof(self) weakSelf = self;
    cell.onEdit = cell.checked ? ^{ [weakSelf editBannerForItem:item]; } : nil;
    return cell;
}

// A title over each section; the explanation under the first
- (UICollectionReusableView *)collectionView:(UICollectionView *)collectionView viewForSupplementaryElementOfKind:(NSString *)kind atIndexPath:(NSIndexPath *)indexPath {
    BOOL footer = [kind isEqualToString:UICollectionElementKindSectionFooter];
    NSString *identifier = footer ? @"Footer" : ([self showsWakeCardInSection:indexPath.section] ? @"TopHeader" : @"Header");
    RCActionGridHeader *view = [collectionView dequeueReusableSupplementaryViewOfKind:kind withReuseIdentifier:identifier forIndexPath:indexPath];
    if (footer) {
        [view setNote:indexPath.section == 0 ? RCBannersNote : nil];
    } else {
        NSString *title = self.displayTitles[indexPath.section];
        id icon = [self chipIconForCategory:title];
        [view setTitle:title icon:[icon isKindOfClass:[UIImage class]] ? icon : nil];
    }
    return view;
}

- (CGSize)collectionView:(UICollectionView *)collectionView layout:(UICollectionViewLayout *)layout sizeForItemAtIndexPath:(NSIndexPath *)indexPath {
    return [self compact] ? RCActionTileSizeForScreen(RCGridWidth(collectionView), RCLayoutBanners) : RCActionRowSize(RCGridWidth(collectionView), 48);
}

- (CGFloat)collectionView:(UICollectionView *)collectionView layout:(UICollectionViewLayout *)layout minimumLineSpacingForSectionAtIndex:(NSInteger)section {
    return [self compact] ? ((UICollectionViewFlowLayout *)layout).minimumLineSpacing : 0; // a list's rows touch
}

- (CGSize)collectionView:(UICollectionView *)collectionView layout:(UICollectionViewLayout *)layout referenceSizeForHeaderInSection:(NSInteger)section {
    CGFloat width = collectionView.bounds.size.width;
    CGFloat height = section == 0 ? 34 : 38;
    if (![self.displayTitles[section] length]) height = 8; // one grid, no heading
    if ([self showsWakeCardInSection:section]) height += [RCBannersTopHeader extraHeightForWidth:width];
    return CGSizeMake(width, height);
}

- (CGSize)collectionView:(UICollectionView *)collectionView layout:(UICollectionViewLayout *)layout referenceSizeForFooterInSection:(NSInteger)section {
    CGFloat width = collectionView.bounds.size.width;
    return CGSizeMake(width, (section == 0 && ![self isSearching]) ? RCActionGridNoteHeight(RCBannersNote, width) : 0);
}

- (UIEdgeInsets)collectionView:(UICollectionView *)collectionView layout:(UICollectionViewFlowLayout *)layout insetForSectionAtIndex:(NSInteger)section {
    UIEdgeInsets inset = layout.sectionInset;
    if (section == 0) inset.bottom = 4; // the note follows closely
    return inset;
}

// More or fewer columns after a rotation
- (void)viewWillTransitionToSize:(CGSize)size withTransitionCoordinator:(id<UIViewControllerTransitionCoordinator>)coordinator {
    [super viewWillTransitionToSize:size withTransitionCoordinator:coordinator];
    [self.collectionView.collectionViewLayout invalidateLayout];
}

- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    [collectionView deselectItemAtIndexPath:indexPath animated:NO];
    NSString *command = self.displaySections[indexPath.section][indexPath.item][@"command"];
    NSMutableSet *set = RCHasOwnBanner(command) ? self.optedOutIds : self.selectedIds;
    NSArray *oldTitles = self.displayTitles;
    NSArray *oldSections = self.displaySections;
    if ([set containsObject:command]) [set removeObject:command];
    else [set addObject:command];
    [[[UISelectionFeedbackGenerator alloc] init] selectionChanged];
    [self saveSelection];
    [self buildDisplaySections];
    [self animateFromTitles:oldTitles sections:oldSections];
}

// Moves the grid from the sections it shows to the current ones: the action that was ticked or
// unticked leaves one section and arrives in the other, and a section that has become empty (or
// has just got its first action, like "Enabled") goes or comes with it
- (void)animateFromTitles:(NSArray<NSString *> *)oldTitles sections:(NSArray<NSArray<NSDictionary *> *> *)oldSections {
    NSArray<NSString *> *newTitles = self.displayTitles;
    NSArray<NSArray<NSDictionary *> *> *newSections = self.displaySections;
    NSMutableIndexSet *deleteSections = [NSMutableIndexSet indexSet], *insertSections = [NSMutableIndexSet indexSet];
    NSMutableArray<NSIndexPath *> *deleteRows = [NSMutableArray array], *insertRows = [NSMutableArray array];

    for (NSUInteger i = 0; i < oldTitles.count; i++) {
        NSUInteger inNew = [newTitles indexOfObject:oldTitles[i]];
        if (inNew == NSNotFound) { [deleteSections addIndex:i]; continue; }
        NSSet *kept = [NSSet setWithArray:[newSections[inNew] valueForKey:@"command"]];
        for (NSUInteger row = 0; row < oldSections[i].count; row++) {
            if (![kept containsObject:oldSections[i][row][@"command"]]) [deleteRows addObject:[NSIndexPath indexPathForItem:(NSInteger)row inSection:(NSInteger)i]];
        }
    }
    for (NSUInteger i = 0; i < newTitles.count; i++) {
        NSUInteger inOld = [oldTitles indexOfObject:newTitles[i]];
        if (inOld == NSNotFound) { [insertSections addIndex:i]; continue; }
        NSSet *had = [NSSet setWithArray:[oldSections[inOld] valueForKey:@"command"]];
        for (NSUInteger row = 0; row < newSections[i].count; row++) {
            if (![had containsObject:newSections[i][row][@"command"]]) [insertRows addObject:[NSIndexPath indexPathForItem:(NSInteger)row inSection:(NSInteger)i]];
        }
    }
    [self.collectionView performBatchUpdates:^{
        [self.collectionView deleteSections:deleteSections];
        [self.collectionView insertSections:insertSections];
        [self.collectionView deleteItemsAtIndexPaths:deleteRows];
        [self.collectionView insertItemsAtIndexPaths:insertRows];
    } completion:^(BOOL finished) {
        // The first section carries the explanation, so its footer changes when the sections do
        [self.collectionView reloadData];
    }];
}

@end
