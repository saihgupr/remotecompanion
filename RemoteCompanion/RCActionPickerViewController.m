#import "RCActionPickerViewController.h"
#import "RCStrings.h"
#import "RCSetupShortcuts.h"
#import "RCWhatsNew.h"
#import "RCScreenActions.h"
#import "RCAddOnCatalog.h"
#import "RCAddOnActionsViewController.h"
#import "RCServerClient.h"
#import "RCDevicePickerViewController.h"
#import "RCFocusPickerViewController.h"
#import "RCGesturesViewController.h"
#import "RCPlayGestureViewController.h"
#import "RCConfigManager.h"
#import "RCHAEntityPickerViewController.h"
#import "RCKMMacroPickerViewController.h"
#import "RCCategoryBar.h"
#import "RCSSHActionEditorViewController.h"
#import "RCSSHSettingsViewController.h"
#import "RCDevAnnotateAction.h"
#import "RCDevAnnotateEditorViewController.h"
#import "RCActionTile.h"
#import "RCVariableIcon.h"

@interface RCActionPickerViewController () <UISearchResultsUpdating, UICollectionViewDelegateFlowLayout>
@property (nonatomic, strong) NSArray<NSString *> *sectionTitles;
@property (nonatomic, strong) NSArray<NSArray<NSDictionary *> *> *sections;
@property (nonatomic, strong) NSArray<NSDictionary *> *filteredActions;
@property (nonatomic, strong) NSDictionary *selectedActionOverride; // an add-on action picked in its own list
@property (nonatomic, strong) UISearchController *searchController;
@property (nonatomic, strong) UIAlertController *activeAlert;
@property (nonatomic, assign) BOOL isWaitingForTapRecord;
// Category bar: -1 = All, otherwise an index into sections / sectionTitles
@property (nonatomic, assign) NSInteger selectedCategory;
@property (nonatomic, strong) RCCategoryBar *categoryBar;
// Grouped browsing catalog: the Integrations section folds families with several actions into one
// entry that opens a list of just those. The flat sections stay for search and Banners.
@property (nonatomic, copy) NSArray<NSArray<NSDictionary *> *> *browseSections;
// A picker opened for one integration family shows only that family, under its name
@property (nonatomic, copy) NSString *groupTitle;
@property (nonatomic, copy) NSArray<NSDictionary *> *groupActions;
// Remote RC mode: the list picks a command to run on another device, and every
// pick comes back as "rc-run <clientId> <command>".
@property (nonatomic, copy) NSString *remoteClientId;
@property (nonatomic, copy) NSString *remoteClientName;
// Set before the view loads when the picker opens straight into remote mode
@property (nonatomic, strong) NSDictionary *pendingRemoteClient;
// The list is put at the true top once the nav bar has taken its large-title height
@property (nonatomic, assign) BOOL didSetInitialTop;
@end

@implementation RCActionPickerViewController

// One pick per opening: a second tap while the list is closing (easy on a slower iPhone) would
// otherwise add the action twice, or ask for its details twice. A pick that keeps the list open
// (its screen opens on top, and Cancel there comes back here) doesn't use it up.
- (void)setOnActionSelected:(void (^)(NSString *))onActionSelected {
    if (!onActionSelected) { _onActionSelected = nil; return; }
    __block BOOL picked = NO;
    __weak typeof(self) weakSelf = self;
    void (^once)(NSString *) = ^(NSString *action) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || picked) return;
        if (strongSelf.remoteClientId.length > 0) {
            // A parameter screen has finished resolving the command: send it to the client
            if (![action isKindOfClass:[NSString class]] || [action hasPrefix:@"__"]) return;
            picked = YES;
            onActionSelected([NSString stringWithFormat:@"rc-run %@ %@", strongSelf.remoteClientId, action]);
            return;
        }
        BOOL (^staysOpen)(NSString *) = strongSelf.staysOpenFor;
        if (!staysOpen || !staysOpen(action)) picked = YES;
        onActionSelected(action);
    };
    _onActionSelected = [once copy];
}

- (instancetype)init {
    self = [super initWithCollectionViewLayout:RCActionGridLayout()];
    if (self) _selectedCategory = -1;
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(appDidBecomeActive)
                                                 name:UIApplicationDidBecomeActiveNotification
                                               object:nil];
    
    // Elegant grey tint
    self.navigationController.navigationBar.tintColor = [UIColor labelColor];
    
    // Enable Large Titles
    self.navigationController.navigationBar.prefersLargeTitles = YES;
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeAlways;
    
    if (self.groupActions.count > 0) {
        // An integration's own list, opened from its entry in Integrations
        self.title = self.groupTitle ?: RCLocalized(@"Actions");
        self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    } else {
        self.title = RCLocalized(@"Select Action");
    }
    
    // The cells and titles first: attaching the category bar lays the grid out, and on iOS 14 that
    // asks for cells straight away
    [self.collectionView registerClass:[RCActionTileCell class] forCellWithReuseIdentifier:@"ActionTile"];
    [self.collectionView registerClass:[RCActionRowCell class] forCellWithReuseIdentifier:@"ActionRow"];
    [self.collectionView registerClass:[RCActionGridHeader class] forSupplementaryViewOfKind:UICollectionElementKindSectionHeader withReuseIdentifier:@"Header"];

    // Category bar floating below the search bar
    [self rebuildSections];
    if (self.groupActions.count == 0) {
        self.categoryBar = [self makeCategoryBar];
        [self.categoryBar attachToScrollView:self.collectionView];
    }
    self.collectionView.alwaysBounceVertical = YES;
    self.collectionView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    
    // Use proper Cancel button style; a group's list goes Back instead
    if (self.groupActions.count == 0) {
        self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc]
            initWithBarButtonSystemItem:UIBarButtonSystemItemCancel
            target:self
            action:@selector(cancel)];
    }
    
    // Setup Search
    self.searchController = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.searchController.searchResultsUpdater = self;
    self.searchController.obscuresBackgroundDuringPresentation = NO;
    self.searchController.searchBar.placeholder = RCLocalized(@"Search Actions");
    self.navigationItem.searchController = self.searchController;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    self.definesPresentationContext = YES;
    
    [self rebuildSections];
    
    // List or Compact (Settings), followed while open
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(layoutChanged:) name:RCLayoutChangedNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(newActionsDismissed) name:RCWhatsNewDismissedNotification object:nil];
    
    [self applyTweaks];

    if (self.pendingRemoteClient) {
        NSDictionary *client = self.pendingRemoteClient;
        self.pendingRemoteClient = nil;
        [self enterRemoteModeWithClient:client];
    }
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self rebuildSections];
    [self.collectionView reloadData];
    // Attaching the category bar in viewDidLoad sets an offset before the nav bar and search
    // field have their heights, which leaves the first open slightly scrolled. Put it back at
    // the true top once the nav bar has taken its large-title height.
    if (!self.didSetInitialTop) {
        self.didSetInitialTop = YES;
        [self.navigationController.view layoutIfNeeded];
        CGFloat navH = self.navigationController.navigationBar.frame.size.height;
        CGFloat catH = self.groupActions.count == 0 ? [self.categoryBar height] : 0;
        if (navH > 0) {
            self.collectionView.contentOffset = CGPointMake(0, -(navH + catH));
        }
    }
}

// Integrations with several actions (Snapper, SneakyCam) show as one entry that opens a list of
// just those, so the section stays short. Search and Banners keep using the flat catalog.
static NSArray<NSArray<NSDictionary *> *> *RCPickerGroupedSections(NSArray<NSArray<NSDictionary *> *> *sections,
                                                                   NSArray<NSString *> *titles) {
    NSMutableArray *grouped = [NSMutableArray arrayWithCapacity:sections.count];
    for (NSUInteger i = 0; i < sections.count; i++) {
        if (i >= titles.count || ![titles[i] isEqualToString:@"Integrations"]) {
            [grouped addObject:sections[i]];
            continue;
        }
        NSMutableArray *items = [NSMutableArray array];
        NSMutableDictionary<NSString *, NSNumber *> *groupIndexes = [NSMutableDictionary dictionary];
        for (NSDictionary *item in sections[i]) {
            NSString *group = item[@"group"];
            if (![group isKindOfClass:[NSString class]] || group.length == 0) {
                [items addObject:item];
                continue;
            }
            NSNumber *index = groupIndexes[group];
            if (!index) {
                groupIndexes[group] = @(items.count);
                [items addObject:[@{ @"name": group,
                                     @"icon": item[@"groupIcon"] ?: item[@"icon"] ?: @"square.grid.2x2",
                                     @"children": [NSMutableArray array] } mutableCopy]];
                index = groupIndexes[group];
            }
            // The family's name is the list's title, so "SneakyCam: Take Photo" reads "Take Photo"
            NSMutableDictionary *child = [item mutableCopy];
            NSString *prefix = [group stringByAppendingString:@": "];
            if ([child[@"name"] isKindOfClass:[NSString class]] && [child[@"name"] hasPrefix:prefix]) {
                child[@"name"] = [child[@"name"] substringFromIndex:prefix.length];
            }
            [items[index.integerValue][@"children"] addObject:child];
        }
        [grouped addObject:items];
    }
    return grouped;
}

- (void)rebuildSections {
    // A group's list: only its actions, under its name
    if (self.groupActions.count > 0) {
        _sectionTitles = @[self.groupTitle ?: RCLocalized(@"Actions")];
        _sections = @[self.groupActions];
        _browseSections = _sections;
        return;
    }
    
    RCConfigManager *cm = [RCConfigManager sharedManager];
    
    _sectionTitles = @[RCLocalized(@"Media"), RCLocalized(@"Sound"), RCLocalized(@"Capture"), RCLocalized(@"Apps & Navigation"), RCLocalized(@"Device Controls"), RCLocalized(@"Apple Watch"), RCLocalized(@"Connectivity"), RCLocalized(@"System"), RCLocalized(@"Integrations"), RCLocalized(@"Scripting & Logic")];
    
    _sections = @[
        // Media
        ({
            NSMutableArray *media = [NSMutableArray arrayWithArray:@[
                @{ @"name": RCLocalized(@"Play"), @"command": @"play", @"icon": @"play.fill" },
                @{ @"name": RCLocalized(@"Pause"), @"command": @"pause", @"icon": @"pause.fill" },
                @{ @"name": RCLocalized(@"Play/Pause"), @"command": @"playpause", @"icon": @"playpause.fill" },
                @{ @"name": RCLocalized(@"Next Track"), @"command": @"next", @"icon": @"forward.fill" },
                @{ @"name": RCLocalized(@"Previous Track"), @"command": @"prev", @"icon": @"backward.fill" }
            ]];
            NSArray *audioStreamPaths = @[
                @"/Applications/AudioReceiver.app",
                @"/Applications/AudioStream.app",
                @"/var/jb/Applications/AudioReceiver.app",
                @"/var/jb/Applications/AudioStream.app"
            ];
            BOOL audioStreamInstalled = NO;
            NSFileManager *fm = [NSFileManager defaultManager];
            for (NSString *p in audioStreamPaths) {
                if ([fm fileExistsAtPath:p]) { audioStreamInstalled = YES; break; }
            }
            if (!audioStreamInstalled) {
                Class proxyClass = NSClassFromString(@"LSApplicationProxy");
                if (proxyClass) {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
                    id proxy = [proxyClass performSelector:@selector(applicationProxyForIdentifier:) withObject:@"com.saihgupr.audiostream"];
                    if (proxy) {
                        NSString *name = [proxy performSelector:@selector(localizedName)];
                        if (name.length > 0) audioStreamInstalled = YES;
                    }
#pragma clang diagnostic pop
                }
            }
            if (audioStreamInstalled) {
                [media addObject:@{ @"name": RCLocalized(@"Queue Current Album"), @"command": @"queue album", @"icon": @"music.note.list" }];
                [media addObject:@{ @"name": RCLocalized(@"Queue Artist"), @"command": @"queue artist", @"icon": @"music.mic" }];
                [media addObject:@{ @"name": RCLocalized(@"Shuffle All Songs"), @"command": @"shuffle all songs", @"icon": @"shuffle" }];
                [media addObject:@{ @"name": RCLocalized(@"Delete Currently Playing Song"), @"command": @"delete current song", @"icon": @"trash" }];
            }
            // Not tied to AudioStream: these queue on Music and Spotify too, through their add-ons
            [media addObject:@{ @"name": RCLocalized(@"Queue Album (Playing App)"), @"command": @"player queue album", @"icon": @"music.note.list" }];
            [media addObject:@{ @"name": RCLocalized(@"Queue Artist (Playing App)"), @"command": @"player queue artist", @"icon": @"music.mic" }];
            [media addObject:@{ @"name": RCLocalized(@"Like Song (Playing App)"), @"command": @"player like", @"icon": @"heart.fill" }];
            [media addObject:@{ @"name": RCLocalized(@"Transfer Playback (Playing App)"), @"command": @"player transfer", @"icon": @"arrow.left.arrow.right", @"keywords": @"handoff send move another device ipad youtube spotify music" }];
            [media addObject:@{ @"name": RCLocalized(@"Pull Playback (Playing App)"), @"command": @"player pull", @"icon": @"arrow.down.circle.fill", @"keywords": @"handoff bring back another device ipad youtube spotify music" }];
            media;
        }),
        // Sound
        @[
            @{ @"name": RCLocalized(@"Volume Up"), @"command": @"volume up", @"icon": @"speaker.wave.3.fill" },
            @{ @"name": RCLocalized(@"Volume Down"), @"command": @"volume down", @"icon": @"speaker.wave.1.fill" },
            @{ @"name": RCLocalized(@"Set Volume"), @"command": @"__SET_VOLUME__", @"icon": @"slider.horizontal.3" },
            @{ @"name": RCLocalized(@"Set Ringer Volume"), @"command": @"__SET_RINGER_VOLUME__", @"icon": @"bell.fill" },
            @{ @"name": RCLocalized(@"Mute"), @"command": @"mute toggle", @"icon": @"speaker.slash.fill" },
            @{ @"name": RCLocalized(@"Noise Control"), @"command": @"anc on", @"icon": @"ear" },
            @{ @"name": RCLocalized(@"Silent Mode"), @"command": @"ringer toggle", @"icon": @"bell.slash.fill" },
            @{ @"name": RCLocalized(@"Silent Vibration"), @"command": @"vibration silent-toggle", @"icon": @"bell.slash" },
            @{ @"name": RCLocalized(@"Ring Vibration"), @"command": @"vibration ring-toggle", @"icon": @"bell" }
        ],
        // Capture
        @[
            @{ @"name": RCLocalized(@"Screenshot"), @"command": @"screenshot", @"icon": @"camera.viewfinder" },
            @{ @"name": RCLocalized(@"Screen Recording"), @"command": @"screenrecord toggle", @"icon": @"record.circle.fill" },
            @{ @"name": RCLocalized(@"Open Camera"), @"command": @"__CAMERA_PICKER__", @"icon": @"camera.fill" },
            @{ @"name": RCLocalized(@"Open Video Camera"), @"command": @"__CAMERA_VIDEO_PICKER__", @"icon": @"video.fill" },
            @{ @"name": RCLocalized(@"Camera Shutter / Snap"), @"command": @"camera shutter", @"icon": @"camera.circle.fill" },
            @{ @"name": RCLocalized(@"Camera Record Toggle"), @"command": @"camera record", @"icon": @"video.circle.fill" }
        ],
        // Apps & Navigation
        @[
            @{ @"name": RCLocalized(@"Open App..."), @"command": @"__OPEN_APP__", @"icon": @"square.grid.2x2.fill" },
            @{ @"name": RCLocalized(@"App Quick Action"), @"command": @"__APP_QUICK_SHORTCUT__", @"icon": @"bolt.fill" },
            @{ @"name": RCLocalized(@"Kill App..."), @"command": @"__KILL_APP__", @"icon": @"xmark.square.fill" },
            @{ @"name": RCLocalized(@"Kill Current App"), @"command": @"kill current", @"icon": @"xmark.square.fill" },
            @{ @"name": RCLocalized(@"Home Button"), @"command": @"home", @"icon": @"house.fill" },
            @{ @"name": RCLocalized(@"App Switcher"), @"command": @"switcher", @"icon": @"square.stack.3d.up.fill" },
            @{ @"name": RCLocalized(@"Previous App"), @"command": @"previous app", @"icon": @"arrow.uturn.backward" },
            @{ @"name": RCLocalized(@"Control Center"), @"command": @"open control center", @"icon": @"switch.2" },
            @{ @"name": RCLocalized(@"Spotlight"), @"command": @"spotlight", @"icon": @"magnifyingglass" },
            @{ @"name": RCLocalized(@"Reachability"), @"command": @"reachability", @"icon": @"arrow.down.to.line" },
            @{ @"name": RCLocalized(@"Notification Center"), @"command": @"open notification center", @"icon": @"bell.badge" },
            @{ @"name": RCLocalized(@"Activate Siri"), @"command": @"siri", @"icon": @"mic.circle.fill" },
            @{ @"name": RCLocalized(@"Play Gesture..."), @"command": @"__PLAY_GESTURE__", @"icon": @"hand.draw.fill" },
            @{ @"name": RCLocalized(@"Record Gesture"), @"command": @"__RECORD_GESTURE__", @"icon": @"record.circle" },
            @{ @"name": RCLocalized(@"Tap Text on Screen..."), @"command": @"__SCREEN_TAP__", @"icon": [RCScreenActions iconForVerb:@"tap"] },
            @{ @"name": RCLocalized(@"Wait for Text..."), @"command": @"__SCREEN_WAIT__", @"icon": [RCScreenActions iconForVerb:@"wait"] },
            @{ @"name": RCLocalized(@"Copy Text on Screen"), @"command": @"screen copy rect", @"icon": [RCScreenActions iconForVerb:@"copy_rect"], @"keywords": @"ocr vision clipboard select text copy rect" },
            @{ @"name": RCLocalized(@"Copy All Text on Screen"), @"command": @"screen copy", @"icon": [RCScreenActions iconForVerb:@"copy"], @"keywords": @"ocr vision clipboard all text copy" },
            @{ @"name": RCLocalized(@"Safari: Close All Tabs"), @"command": @"safari close-tabs", @"icon": @"safari.fill", @"keywords": @"safari close all tabs browser" },
            @{ @"name": RCLocalized(@"Safari: Clear History..."), @"command": @"__SAFARI_CLEAR_HISTORY__", @"icon": @"clock.arrow.circlepath", @"keywords": @"safari clear history browsing data last hour today yesterday all time" },
            @{ @"name": RCLocalized(@"Accessibility Shortcut"), @"command": @"accessibility shortcut", @"icon": ([UIImage systemImageNamed:@"accessibility"] ? @"accessibility" : @"figure.stand") }
        ],
        // Device Controls
        @[
            @{ @"name": RCLocalized(@"Appearance"), @"command": @"appearance toggle", @"icon": @"circle.lefthalf.fill" },
            @{ @"name": RCLocalized(@"Brightness Up"), @"command": @"brightness up", @"icon": @"sun.max.fill", @"keywords": @"brightness screen display brighter increase up sun" },
            @{ @"name": RCLocalized(@"Brightness Down"), @"command": @"brightness down", @"icon": ([UIImage systemImageNamed:@"sun.min.fill"] ? @"sun.min.fill" : @"sun.max.fill"), @"keywords": @"brightness screen display dim darker decrease down sun" },
            @{ @"name": RCLocalized(@"Set Brightness"), @"command": @"__SET_BRIGHTNESS__", @"icon": @"sun.max.fill" },
            @{ @"name": RCLocalized(@"Flashlight"), @"command": @"flashlight toggle", @"icon": @"flashlight.on.fill" },
            @{ @"name": RCLocalized(@"Dance Party"), @"command": @"dance party toggle", @"icon": @"flashlight.on.fill", @"keywords": @"flashlight torch party music light dance" },
            @{ @"name": RCLocalized(@"Rotation Lock"), @"command": @"rotate toggle", @"icon": @"lock.rotation" },
            @{ @"name": RCLocalized(@"Set Orientation..."), @"command": @"__SET_ORIENTATION__", @"icon": @"rotate.right", @"keywords": @"rotate rotation landscape portrait orientation screen sideways" },
            @{ @"name": RCLocalized(@"Rotate Screen Clockwise"), @"command": @"orientation rotate clockwise", @"icon": @"rotate.right", @"keywords": @"rotate turn orientation screen quarter 90 degrees cw right landscape portrait" },
            @{ @"name": RCLocalized(@"Rotate Screen Counterclockwise"), @"command": @"orientation rotate counterclockwise", @"icon": ([UIImage systemImageNamed:@"rotate.left"] ? @"rotate.left" : @"rotate.right"), @"keywords": @"rotate turn orientation screen quarter 90 degrees ccw anticlockwise left landscape portrait" },
            @{ @"name": RCLocalized(@"Lock Device"), @"command": @"lock", @"icon": @"lock.fill" },
            @{ @"name": RCLocalized(@"Unlock Device..."), @"command": @"__UNLOCK_DEVICE__", @"icon": @"lock.open.fill" },
            @{ @"name": RCLocalized(@"Lock Toggle..."), @"command": @"__LOCK_TOGGLE__", @"icon": @"lock.circle" },
            @{ @"name": RCLocalized(@"Forget Saved Passcode"), @"command": @"unlock-passcode forget", @"icon": @"lock.slash", @"keywords": @"forget delete clear keychain saved unlock" },
            @{ @"name": RCLocalized(@"Do Not Disturb"), @"command": @"dnd toggle", @"icon": @"moon.circle.fill" },
            @{ @"name": RCLocalized(@"Set Focus..."), @"command": @"__FOCUS__", @"icon": @"moon.circle" },
            @{ @"name": RCLocalized(@"Low Power Mode"), @"command": @"low power toggle", @"icon": @"battery.25" },
            @{ @"name": RCLocalized(@"Auto-Lock (Display Sleep)"), @"command": @"autolock toggle", @"icon": @"timer", @"keywords": @"display sleep timeout time off screen autolock" },
            @{ @"name": RCLocalized(@"Timer..."), @"command": @"__TIMER__", @"icon": @"timer", @"keywords": @"timer countdown clock alarm watch nap reminder start stop pause resume" },
            @{ @"name": RCLocalized(@"NFC Scanner"), @"command": @"nfc scanner toggle", @"icon": @"wave.3.right" },
            @{ @"name": RCLocalized(@"Button Triggers"), @"command": @"button triggers pause 15", @"icon": @"pause.circle" }
        ],
        // Apple Watch
        @[
            @{ @"name": RCLocalized(@"Theater Mode"), @"command": @"watch theater toggle", @"icon": ([UIImage systemImageNamed:@"theatermasks.fill"] ? @"theatermasks.fill" : @"applewatch"), @"keywords": @"watch theater theatre cinema mode silent display toggle" },
            @{ @"name": RCLocalized(@"Silent Mode"), @"command": @"watch silent toggle", @"icon": @"bell.slash.fill", @"keywords": @"watch silent mute sound vibrate toggle" },
            @{ @"name": RCLocalized(@"Wake on Wrist Raise"), @"command": @"watch wake toggle", @"icon": @"hand.raised.fill", @"keywords": @"watch wake wrist raise screen display toggle" },
            @{ @"name": RCLocalized(@"Water Lock"), @"command": @"watch water toggle", @"icon": ([UIImage systemImageNamed:@"drop.fill"] ? @"drop.fill" : @"applewatch"), @"keywords": @"watch water lock swim eject toggle" },
            @{ @"name": RCLocalized(@"Always On Display"), @"command": @"watch alwayson toggle", @"icon": @"sun.max.fill", @"keywords": @"watch always on display screen toggle" },
            @{ @"name": RCLocalized(@"Switch Watch Face..."), @"command": @"__WATCH_FACE__", @"icon": ([UIImage systemImageNamed:@"applewatch.watchface"] ? @"applewatch.watchface" : @"applewatch"), @"keywords": @"watch face switch change cycle next prev" }
        ],
        // Connectivity
        @[
            @{ @"name": RCLocalized(@"Wi-Fi"), @"command": @"wifi toggle", @"icon": @"wifi" },
            @{ @"name": RCLocalized(@"Cellular Data"), @"command": @"cellular toggle", @"icon": @"antenna.radiowaves.left.and.right" },
            @{ @"name": RCLocalized(@"Bluetooth"), @"command": @"bluetooth toggle", @"icon": @"bolt.horizontal.fill" },
            @{ @"name": RCLocalized(@"Location Services"), @"command": @"location toggle", @"icon": @"location.fill" },
            @{ @"name": RCLocalized(@"Airplane Mode"), @"command": @"airplane toggle", @"icon": @"airplane" },
            @{ @"name": RCLocalized(@"Connect Bluetooth..."), @"command": @"__BT_CONNECT__", @"icon": @"link" },
            @{ @"name": RCLocalized(@"Disconnect Bluetooth..."), @"command": @"__BT_DISCONNECT__", @"icon": @"xmark.circle" },
            @{ @"name": RCLocalized(@"Connect AirPlay..."), @"command": @"__AIRPLAY_CONNECT__", @"icon": @"airplayaudio" },
            @{ @"name": ([UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPad ? RCLocalized(@"Audio to iPad") : @"Audio to iPhone"), @"command": @"airplay iphone", @"icon": @"iphone", @"keywords": @"audio output speaker airplay disconnect local phone play ipad" },
            @{ @"name": RCLocalized(@"Disconnect AirPlay"), @"command": @"airplay disconnect", @"icon": ([UIImage systemImageNamed:@"airplayaudio.badge.exclamationmark"] ? @"airplayaudio.badge.exclamationmark" : @"airplayaudio") }
        ],
        // System
        @[
            @{ @"name": RCLocalized(@"Respring Device"), @"command": @"respring", @"icon": @"memories" },
            @{ @"name": RCLocalized(@"Safe Mode"), @"command": @"safemode", @"icon": @"shield.slash.fill" },
            @{ @"name": RCLocalized(@"Soft Reboot (ldrestart)"), @"command": @"ldrestart", @"icon": @"arrow.clockwise" },
            @{ @"name": RCLocalized(@"Userspace Reboot"), @"command": @"userspace-reboot", @"icon": @"arrow.clockwise.circle" },
            @{ @"name": RCLocalized(@"Refresh Icon Cache (uicache)"), @"command": @"uicache", @"icon": @"square.grid.2x2" }
        ],
        // Integrations
        ({
            NSMutableArray *integrations = [NSMutableArray array];
            if (cm.haEnabled) {
                [integrations addObject:@{ @"name": RCLocalized(@"Home Assistant: Control Entity..."), @"command": @"__HA_PICKER__", @"icon": @"house.fill" }];
            }
            if (cm.kmEnabled) {
                [integrations addObject:@{ @"name": RCLocalized(@"Keyboard Maestro: Trigger Macro..."), @"command": @"__KM_TRIGGER__", @"icon": @"command" }];
            }
            if (cm.mqttEnabled) {
                [integrations addObject:@{ @"name": RCLocalized(@"MQTT: Publish Topic..."), @"command": @"__MQTT_PUBLISH__", @"icon": @"dot.radiowaves.left.and.right" }];
            }
            [integrations addObject:@{ @"name": RCLocalized(@"REST API Call..."), @"command": @"__HTTP_REQUEST__", @"icon": @"network", @"keywords": @"http rest api request url webhook curl" }];
            [integrations addObject:@{ @"name": RCLocalized(@"SSH: Run Remote Command..."), @"command": @"__SSH_COMMAND__", @"icon": @"terminal.fill" }];
            [integrations addObject:@{ @"name": RCLocalized(@"Remote RC: Run Command..."), @"command": @"__REMOTE_RC_COMMAND__", @"icon": @"iphone.radiowaves.left.and.right" }];
            [integrations addObject:@{ @"name": RCLocalized(@"Shortcuts: Run Shortcut..."), @"command": @"__SHORTCUT_PICKER__", @"icon": @"wand.and.stars" }];
            NSArray *sneakyPaths = @[
                @"/Library/MobileSubstrate/DynamicLibraries/SneakyCam.dylib",
                @"/Library/MobileSubstrate/DynamicLibraries/sneakycam.dylib",
                @"/Library/MobileSubstrate/DynamicLibraries/SneakyCam.plist",
                @"/Library/MobileSubstrate/DynamicLibraries/sneakycam.plist",
                @"/usr/lib/TweakInject/SneakyCam.dylib",
                @"/usr/lib/TweakInject/sneakycam.dylib",
                @"/var/jb/Library/MobileSubstrate/DynamicLibraries/SneakyCam.dylib",
                @"/var/jb/Library/MobileSubstrate/DynamicLibraries/sneakycam.dylib",
                @"/var/jb/Library/MobileSubstrate/DynamicLibraries/SneakyCam.plist",
                @"/var/jb/Library/MobileSubstrate/DynamicLibraries/sneakycam.plist",
                @"/var/jb/usr/lib/TweakInject/SneakyCam.dylib",
                @"/var/jb/usr/lib/TweakInject/sneakycam.dylib",
                @"/Library/PreferenceBundles/SneakyCamPrefs.bundle",
                @"/var/jb/Library/PreferenceBundles/SneakyCamPrefs.bundle"
            ];
            BOOL sneakyInstalled = NO;
            NSFileManager *fm = [NSFileManager defaultManager];
            for (NSString *p in sneakyPaths) {
                if ([fm fileExistsAtPath:p]) { sneakyInstalled = YES; break; }
            }
            if (sneakyInstalled) {
                [integrations addObject:@{ @"name": RCLocalized(@"SneakyCam: Take Photo"), @"command": @"sneakycam photo", @"icon": @"camera.aperture", @"group": @"SneakyCam", @"groupIcon": @"camera.aperture" }];
                [integrations addObject:@{ @"name": RCLocalized(@"SneakyCam: Toggle Video"), @"command": @"sneakycam video", @"icon": @"eye.slash.fill", @"group": @"SneakyCam", @"groupIcon": @"camera.aperture" }];
            }
            NSArray *snapperPaths = @[
                @"/Library/MobileSubstrate/DynamicLibraries/Snapper3.dylib",
                @"/Library/MobileSubstrate/DynamicLibraries/snapper3.dylib",
                @"/Library/MobileSubstrate/DynamicLibraries/Snapper2.dylib",
                @"/Library/MobileSubstrate/DynamicLibraries/snapper2.dylib",
                @"/Library/MobileSubstrate/DynamicLibraries/Snapper3.plist",
                @"/Library/MobileSubstrate/DynamicLibraries/snapper3.plist",
                @"/Library/MobileSubstrate/DynamicLibraries/Snapper2.plist",
                @"/Library/MobileSubstrate/DynamicLibraries/snapper2.plist",
                @"/usr/lib/TweakInject/Snapper3.dylib",
                @"/usr/lib/TweakInject/snapper3.dylib",
                @"/usr/lib/TweakInject/Snapper2.dylib",
                @"/usr/lib/TweakInject/snapper2.dylib",
                @"/var/jb/Library/MobileSubstrate/DynamicLibraries/Snapper3.dylib",
                @"/var/jb/Library/MobileSubstrate/DynamicLibraries/snapper3.dylib",
                @"/var/jb/Library/MobileSubstrate/DynamicLibraries/Snapper2.dylib",
                @"/var/jb/Library/MobileSubstrate/DynamicLibraries/snapper2.dylib",
                @"/var/jb/Library/MobileSubstrate/DynamicLibraries/Snapper3.plist",
                @"/var/jb/Library/MobileSubstrate/DynamicLibraries/snapper3.plist",
                @"/var/jb/Library/MobileSubstrate/DynamicLibraries/Snapper2.plist",
                @"/var/jb/Library/MobileSubstrate/DynamicLibraries/snapper2.plist",
                @"/var/jb/usr/lib/TweakInject/Snapper3.dylib",
                @"/var/jb/usr/lib/TweakInject/snapper3.dylib",
                @"/var/jb/usr/lib/TweakInject/Snapper2.dylib",
                @"/var/jb/usr/lib/TweakInject/snapper2.dylib",
                @"/Library/PreferenceBundles/Snapper3Preferences.bundle",
                @"/var/jb/Library/PreferenceBundles/Snapper3Preferences.bundle",
                @"/Library/ControlCenter/Bundles/Snapper3CCSupportNormal.bundle",
                @"/var/jb/Library/ControlCenter/Bundles/Snapper3CCSupportNormal.bundle"
            ];
            BOOL snapperInstalled = NO;
            for (NSString *p in snapperPaths) {
                if ([fm fileExistsAtPath:p]) { snapperInstalled = YES; break; }
            }
            if (snapperInstalled) {
                [integrations addObject:@{ @"name": RCLocalized(@"Snapper: Open Area"), @"command": @"snapper open", @"icon": @"crop", @"group": @"Snapper", @"groupIcon": @"crop" }];
                [integrations addObject:@{ @"name": RCLocalized(@"Snapper: Freeze Screen"), @"command": @"snapper freeze", @"icon": ([UIImage systemImageNamed:@"snowflake"] ? @"snowflake" : @"thermometer.snowflake"), @"group": @"Snapper", @"groupIcon": @"crop" }];
                [integrations addObject:@{ @"name": RCLocalized(@"Snapper: Instant Snap"), @"command": @"snapper instant", @"icon": @"bolt.fill", @"group": @"Snapper", @"groupIcon": @"crop" }];
                [integrations addObject:@{ @"name": RCLocalized(@"Snapper: Close All"), @"command": @"snapper close", @"icon": @"xmark.rectangle.fill", @"group": @"Snapper", @"groupIcon": @"crop" }];
            }
            NSArray *audioHandoffPaths = @[
                @"/Library/MobileSubstrate/DynamicLibraries/AudioHandoff.dylib",
                @"/Library/MobileSubstrate/DynamicLibraries/AudioHandoff.plist",
                @"/usr/lib/TweakInject/AudioHandoff.dylib",
                @"/var/jb/Library/MobileSubstrate/DynamicLibraries/AudioHandoff.dylib",
                @"/var/jb/Library/MobileSubstrate/DynamicLibraries/AudioHandoff.plist",
                @"/var/jb/usr/lib/TweakInject/AudioHandoff.dylib"
            ];
            BOOL audioHandoffInstalled = NO;
            for (NSString *p in audioHandoffPaths) {
                if ([fm fileExistsAtPath:p]) { audioHandoffInstalled = YES; break; }
            }
            if (audioHandoffInstalled) {
                [integrations addObject:@{ @"name": RCLocalized(@"AudioHandoff: Automatic Switching"), @"command": @"audiohandoff enabled toggle", @"icon": @"headphones" }];
            }
            [integrations addObject:@{ @"name": RCLocalized(@"AudioMix: Toggle"), @"command": @"audiomix toggle", @"icon": @"music.note" }];
            if ([fm fileExistsAtPath:@"/var/jb/usr/local/bin/ial"] || [fm fileExistsAtPath:@"/usr/local/bin/ial"]) {
                [integrations addObject:@{ @"name": RCLocalized(@"IAmLazy: Back Up Tweaks"), @"command": @"ialazy backup", @"icon": @"archivebox.fill", @"keywords": @"iamlazy backup tweaks packages" }];
            }
            integrations;
        }),
        // Scripting & Logic
        @[
            @{ @"name": RCLocalized(@"Custom Lua Script"), @"command": @"__LUA_SCRIPT__", @"icon": @"scroll.fill" },
            @{ @"name": RCLocalized(@"If Condition..."), @"command": @"__IF_CONDITION__", @"icon": @"arrow.triangle.branch" },
            @{ @"name": RCLocalized(@"Repeat..."), @"command": @"__REPEAT__", @"icon": @"repeat" },
            @{ @"name": RCLocalized(@"Repeat While..."), @"command": @"__REPEAT_WHILE__", @"icon": @"repeat" },
            @{ @"name": RCLocalized(@"Choose from Menu..."), @"command": @"__CHOOSE_MENU__", @"icon": @"list.bullet.rectangle", @"keywords": @"menu pick choose options list prompt ask" },
            @{ @"name": RCLocalized(@"Exit Repeat"), @"command": @"__EXIT_REPEAT__", @"icon": @"arrow.right.to.line" },
            @{ @"name": RCLocalized(@"Wait Until..."), @"command": @"__WAIT_UNTIL__", @"icon": @"hourglass" },
            @{ @"name": RCLocalized(@"Set Variable..."), @"command": @"__SET_VARIABLE__", @"icon": @"x.squareroot" },
            @{ @"name": RCLocalized(@"Delay"), @"command": @"__DELAY__", @"icon": @"hourglass" },
            @{ @"name": RCLocalized(@"Stop Trigger..."), @"command": @"__STOP_TRIGGER__", @"icon": @"stop.circle" },
            @{ @"name": RCLocalized(@"Terminal Command"), @"command": @"__CUSTOM__", @"icon": @"terminal.fill" },
            @{ @"name": RCLocalized(@"Notification Banner..."), @"command": @"__TOAST__", @"icon": @"text.bubble.fill", @"keywords": @"toast hud banner" },
            @{ @"name": RCLocalized(@"Notification..."), @"command": @"__NOTIFICATION__", @"icon": @"bell.badge.fill", @"keywords": @"notify alert banner apple watch only" },
            @{ @"name": RCLocalized(@"Clear Notifications..."), @"command": @"__CLEAR_NOTIFICATIONS__", @"icon": @"bell.slash.fill" },
            @{ @"name": RCLocalized(@"Haptic Feedback"), @"command": @"haptic", @"icon": @"hand.tap.fill" }
        ]
    ];

    // Watch actions only make sense where the Apple Watch app is installed, so leave the
    // Apple Watch section out (both arrays, so they stay aligned)
    if (![RCConfigManager watchFeaturesAvailable]) {
        NSUInteger watchIndex = [_sectionTitles indexOfObject:@"Apple Watch"];
        if (watchIndex != NSNotFound && watchIndex < _sections.count) {
            NSMutableArray *titles = [_sectionTitles mutableCopy];
            NSMutableArray *sections = [_sections mutableCopy];
            [titles removeObjectAtIndex:watchIndex];
            [sections removeObjectAtIndex:watchIndex];
            _sectionTitles = titles;
            _sections = sections;
        }
    }

    // The vibration settings as this iOS version's Settings shows them: iOS 17's one Haptics
    // menu in place of the two switches, or the switches by their name for this version
    NSMutableArray *sections = [NSMutableArray array];
    for (NSArray *section in _sections) {
        NSMutableArray *items = [NSMutableArray array];
        for (NSDictionary *item in section) {
            NSString *command = item[@"command"];
            // Focus modes came with iOS 15
            if ([command isEqualToString:@"__FOCUS__"] && ![RCConfigManager supportsFocus]) continue;
            BOOL silent = [command isEqualToString:@"vibration silent-toggle"], ring = [command isEqualToString:@"vibration ring-toggle"];
            if (!silent && !ring) { [items addObject:item]; continue; }
            if ([RCConfigManager usesHapticsMenu]) {
                if (silent) [items addObject:@{ @"name": RCLocalized(@"Haptics"), @"command": @"haptics always", @"icon": @"iphone.radiowaves.left.and.right" }];
                continue;
            }
            NSMutableDictionary *renamed = [item mutableCopy];
            renamed[@"name"] = [RCConfigManager vibrationNameForSilentMode:silent];
            [items addObject:renamed];
        }
        [sections addObject:items];
    }
    // Add-ons (add-ons, ADDONS.md): one category, a row for each add-on that opens its actions
    NSMutableArray *titles = [_sectionTitles mutableCopy];
    NSArray *addOns = [RCAddOnCatalog addOnRows];
    if (addOns.count) {
        NSUInteger at = [titles indexOfObject:@"Integrations"];
        at = at == NSNotFound ? titles.count : at + 1;
        [titles insertObject:@"Add-ons" atIndex:at];
        [sections insertObject:addOns atIndex:at];
    }
    if (cm.developerMode) {
        [titles addObject:@"Developer"];
        [sections addObject:@[
            @{ @"name": RCLocalized(@"Annotate & Send to Editor..."),
               @"command": @"__DEV_ANNOTATE__",
               @"icon": @"viewfinder",
               @"keywords": @"developer dev annotate screenshot red rectangle box dictate voice mic ai editor opencode antigravity freebuff" }
        ]];
    }
    _sectionTitles = titles;
    _sections = sections;

    // Remote RC mode: only commands the other device can actually run, plus a
    // shortcut and a free-form command at the end of Scripting & Logic
    if (self.remoteClientId.length > 0) {
        static NSSet *remotePlaceholders;
        static dispatch_once_t once;
        dispatch_once(&once, ^{
            remotePlaceholders = [NSSet setWithArray:@[
                @"__UNLOCK_DEVICE__", @"__LOCK_TOGGLE__", @"__TAP__", @"__HOLD__", @"__SWIPE__",
                @"__PLAY_GESTURE__", @"__RECORD_GESTURE__", @"__AIRPLAY_CONNECT__",
                @"__BT_CONNECT__", @"__BT_DISCONNECT__", @"__WATCH_FACE__", @"__FOCUS__", @"__HA_PICKER__",
                @"__KM_TRIGGER__", @"__MQTT_PUBLISH__", @"__CAMERA_PICKER__", @"__CAMERA_VIDEO_PICKER__", @"__SET_ORIENTATION__", @"__SAFARI_CLEAR_HISTORY__",
                @"__CHOOSE_MENU__"
            ]];
        });
        NSMutableArray *remoteSections = [NSMutableArray array];
        NSMutableArray *remoteTitles = [NSMutableArray array];
        for (NSUInteger i = 0; i < sections.count; i++) {
            NSMutableArray *items = [NSMutableArray array];
            for (NSDictionary *item in sections[i]) {
                NSString *command = item[@"command"];
                if ([command isEqualToString:@"__SSH_COMMAND__"] || [command isEqualToString:@"__REMOTE_RC_COMMAND__"]) continue;
                if ([command hasPrefix:@"__"] && ![remotePlaceholders containsObject:command]) continue;
                [items addObject:item];
            }
            if ([_sectionTitles[i] isEqualToString:@"Scripting & Logic"]) {
                [items insertObject:@{ @"name": RCLocalized(@"Run Shortcut..."), @"command": @"__REMOTE_SHORTCUT__", @"icon": @"wand.and.stars" } atIndex:0];
                [items insertObject:@{ @"name": RCLocalized(@"Type Remote Command..."), @"command": @"__REMOTE_COMMAND_TEXT__", @"icon": @"keyboard" } atIndex:1];
            }
            if (items.count > 0) {
                [remoteSections addObject:items];
                [remoteTitles addObject:_sectionTitles[i]];
            }
        }
        _sections = remoteSections;
        _sectionTitles = remoteTitles;
    }

    _browseSections = RCPickerGroupedSections(_sections, _sectionTitles);
}

- (NSArray<NSArray<NSDictionary *> *> *)catalogSections {
    [self rebuildSections];
    return _sections;
}

- (NSArray<NSString *> *)catalogSectionTitles {
    [self rebuildSections];
    return _sectionTitles;
}

- (void)cancel {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)applyTweaks {
    RCConfigManager *cm = [RCConfigManager sharedManager];
    CGFloat mainBG = [cm tweakValueForKey:@"mainBackground" defaultVal:0.09];
    UIColor *pickerBG = [cm tweakColorForKey:@"actionPickerBackground" defaultVal:mainBG];
    self.view.backgroundColor = pickerBG;
    self.collectionView.backgroundColor = pickerBG;
    self.navigationController.navigationBar.backgroundColor = [cm tweakColorForKey:@"navBar" defaultVal:0.09];
    [self.collectionView reloadData];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (@available(iOS 13.0, *)) {
        if ([self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection]) {
            [self applyTweaks];
        }
    }
}

#pragma mark - Category bar

// All + one chip per catalog section. Tapping one shows only that section;
// search then filters within it.
- (RCCategoryBar *)makeCategoryBar {
    RCCategoryBar *bar = [[RCCategoryBar alloc] initWithWidth:self.view.bounds.size.width screen:RCLayoutActionPicker];
    [bar setChipTitles:self.sectionTitles];
    bar.selectedIndex = self.selectedCategory;
    __weak typeof(self) weakSelf = self;
    bar.onSelect = ^(NSInteger index) {
        weakSelf.selectedCategory = index;
        [weakSelf updateSearchResultsForSearchController:weakSelf.searchController];
    };
    return bar;
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    [self.categoryBar scrollViewDidScroll:scrollView];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self.categoryBar layoutInScrollView:self.collectionView];
}

// More or fewer columns after a rotation
- (void)viewWillTransitionToSize:(CGSize)size withTransitionCoordinator:(id<UIViewControllerTransitionCoordinator>)coordinator {
    [super viewWillTransitionToSize:size withTransitionCoordinator:coordinator];
    [self.collectionView.collectionViewLayout invalidateLayout];
}

- (BOOL)compact {
    return RCLayoutIsCompact(RCLayoutActionPicker);
}

- (void)layoutChanged:(NSNotification *)note {
    [self.collectionView.collectionViewLayout invalidateLayout];
    [self.collectionView reloadData];
}

// A tile isn't left looking picked after its popup is cancelled
- (void)deselectTiles {
    for (NSIndexPath *path in self.collectionView.indexPathsForSelectedItems) [self.collectionView deselectItemAtIndexPath:path animated:YES];
}

#pragma mark - Display model

- (BOOL)isSearching {
    return self.searchController.isActive && self.searchController.searchBar.text.length > 0;
}

- (BOOL)hasCategory {
    return self.selectedCategory >= 0 && self.selectedCategory < (NSInteger)_sections.count;
}

// Section Headings: Hide (Compact, browsing everything) - every action in one grid, without headings
- (BOOL)showsOneSection {
    return [self compact] && RCLayoutSectionsHidden(RCLayoutActionPicker) && ![self isSearching] && ![self hasCategory] && self.groupActions.count == 0 && ![self newActions].count;
}

// What the table shows: search results, the selected category, or everything (this version's new
// actions first, under New)
- (NSArray<NSArray<NSDictionary *> *> *)displaySections {
    if ([self isSearching]) return @[self.filteredActions ?: @[]];
    if ([self hasCategory]) return @[_browseSections[self.selectedCategory]];
    NSArray *fresh = [self newActions];
    return fresh.count ? [@[fresh] arrayByAddingObjectsFromArray:_browseSections] : _browseSections;
}

- (NSString *)displayTitleForSection:(NSInteger)section {
    if ([self showsOneSection]) return @"";
    if ([self isSearching]) return [self hasCategory] ? [NSString stringWithFormat:RCLocalized(@"%@ Results"), _sectionTitles[self.selectedCategory]] : @"Search Results";
    if ([self hasCategory]) return _sectionTitles[self.selectedCategory];
    if ([self newActions].count) return section == 0 ? RCLocalized(@"New") : _sectionTitles[section - 1];
    return _sectionTitles[section];
}

#pragma mark - New (What's New)

// This version's new actions not yet used or dismissed, in menu order; not in a group's own list,
// a remote device's or a search
- (NSArray<NSDictionary *> *)newActions {
    if (self.groupActions.count > 0 || self.remoteClientId.length > 0 || [self isSearching]) return @[];
    NSMutableArray *fresh = [NSMutableArray array];
    for (NSArray *section in _sections) {
        for (NSDictionary *action in section) {
            NSArray *all = [action[@"children"] isKindOfClass:[NSArray class]] ? [@[action] arrayByAddingObjectsFromArray:action[@"children"]] : @[action];
            for (NSDictionary *one in all) {
                NSString *command = one[@"command"];
                if ([command isKindOfClass:[NSString class]] && [RCWhatsNew isNewAction:command] && ![fresh containsObject:one]) [fresh addObject:one];
            }
        }
    }
    return fresh;
}

- (BOOL)isNewSection:(NSInteger)section {
    return section == 0 && ![self hasCategory] && [self newActions].count > 0;
}

- (void)dismissAllNew {
    NSMutableArray *commands = [NSMutableArray array];
    for (NSDictionary *action in [self newActions]) [commands addObject:action[@"command"]];
    [RCWhatsNew dismissActions:commands];
}

- (void)newActionsDismissed {
    [self.collectionView reloadData];
}

// New: touch and hold to dismiss
- (UIContextMenuConfiguration *)collectionView:(UICollectionView *)collectionView contextMenuConfigurationForItemAtIndexPath:(NSIndexPath *)indexPath point:(CGPoint)point {
    if (![self isNewSection:indexPath.section]) return nil;
    NSString *command = [self actionAtIndexPath:indexPath][@"command"];
    __weak typeof(self) weakSelf = self;
    return [UIContextMenuConfiguration configurationWithIdentifier:nil previewProvider:nil actionProvider:^UIMenu *(NSArray<UIMenuElement *> *suggested) {
        return [UIMenu menuWithTitle:@"" children:@[
            [UIAction actionWithTitle:RCLocalized(@"Dismiss") image:[UIImage systemImageNamed:@"xmark"] identifier:nil handler:^(__kindof UIAction *action) { [RCWhatsNew dismissAction:command]; }],
            [UIAction actionWithTitle:RCLocalized(@"Dismiss All") image:[UIImage systemImageNamed:@"xmark.circle"] identifier:nil handler:^(__kindof UIAction *action) { [weakSelf dismissAllNew]; }],
        ]];
    }];
}

- (NSDictionary *)actionAtIndexPath:(NSIndexPath *)indexPath {
    return [self displaySections][indexPath.section][indexPath.row];
}

#pragma mark - Grid

// Actions that open another screen or ask for more: their tiles get a chevron
static BOOL RCPickerActionOpensMore(NSDictionary *action) {
    if (action[@"children"]) return YES;
    NSString *command = action[@"command"];
    if (![command isKindOfClass:[NSString class]]) return NO;
    // Inline-editable items add straight into the sequence expanded rather than opening a modal
    static NSSet *inlineDirect;
    static dispatch_once_t inlineOnce;
    dispatch_once(&inlineOnce, ^{
        inlineDirect = [NSSet setWithArray:@[@"__SET_VOLUME__", @"__SET_RINGER_VOLUME__", @"__SET_BRIGHTNESS__",
                                             @"__DELAY__", @"__EXIT_REPEAT__"]];
    });
    if ([inlineDirect containsObject:command]) return NO;
    // Any other placeholder opens something too; a plain command is added as it is
    return ([command hasPrefix:@"__"] && [command hasSuffix:@"__"]);
}

- (BOOL)actionOpensMore:(NSDictionary *)action {
    NSString *command = action[@"command"];
    if ([command isKindOfClass:[NSString class]] &&
        ([command isEqualToString:@"__CAMERA_PICKER__"] || [command isEqualToString:@"__CAMERA_VIDEO_PICKER__"])) {
        return self.remoteClientId.length > 0;
    }
    return RCPickerActionOpensMore(action) || [RCAddOnCatalog commandAsksForDetails:command];
}

- (NSInteger)numberOfSectionsInCollectionView:(UICollectionView *)collectionView {
    return [self displaySections].count;
}

- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section {
    return [self displaySections][section].count;
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    if (![self compact]) {
        // List: a row, in a rounded card per section
        RCActionRowCell *row = [collectionView dequeueReusableCellWithReuseIdentifier:@"ActionRow" forIndexPath:indexPath];
        row.largeIcon = YES; // as the Compact tiles show them
        NSDictionary *action = [self actionAtIndexPath:indexPath];
        NSString *icon = action[@"icon"];
        if (@available(iOS 15.0, *)) {} else if ([icon isEqualToString:@"ear.badge.checkmark"]) icon = @"ear";
        UIImage *custom = [action[@"image"] isKindOfClass:[UIImage class]] ? action[@"image"] : nil;
        if ([action[@"command"] isEqualToString:@"__SET_VARIABLE__"]) custom = RCVariableMenuIconActionSized(22);
        [row setName:action[@"name"] icon:icon image:custom];
        row.opensMore = [self actionOpensMore:action];
        NSInteger count = [collectionView numberOfItemsInSection:indexPath.section];
        [row setFirst:indexPath.item == 0 last:indexPath.item == count - 1];
        row.showsNew = [self isNewSection:indexPath.section];
        return row;
    }
    RCActionTileCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"ActionTile" forIndexPath:indexPath];
    cell.iconOnly = RCLayoutNamesHidden(RCLayoutActionPicker);
    NSDictionary *action = [self actionAtIndexPath:indexPath];
    NSString *icon = action[@"icon"];
    if (@available(iOS 15.0, *)) {} else if ([icon isEqualToString:@"ear.badge.checkmark"]) icon = @"ear";
    UIImage *custom = [action[@"image"] isKindOfClass:[UIImage class]] ? action[@"image"] : nil;   // an add-on's own picture
    if ([action[@"command"] isEqualToString:@"__SET_VARIABLE__"]) custom = RCVariableMenuIconActionSized(cell.iconOnly ? 44 : 22);
    [cell setName:action[@"name"] icon:icon image:custom];
    cell.opensMore = [self actionOpensMore:action];
    cell.showsNew = [self isNewSection:indexPath.section];
    return cell;
}

- (UICollectionReusableView *)collectionView:(UICollectionView *)collectionView viewForSupplementaryElementOfKind:(NSString *)kind atIndexPath:(NSIndexPath *)indexPath {
    RCActionGridHeader *header = [collectionView dequeueReusableSupplementaryViewOfKind:kind withReuseIdentifier:@"Header" forIndexPath:indexPath];
    BOOL isNew = [self isNewSection:indexPath.section];
    if (isNew) [header setTitle:[self displayTitleForSection:indexPath.section] icon:[UIImage systemImageNamed:@"sparkles"]];
    else [header setTitle:[self displayTitleForSection:indexPath.section]];
    __weak typeof(self) weakSelf = self;
    [header setButtonTitle:isNew ? RCLocalized(@"Dismiss All") : nil handler:^{ [weakSelf dismissAllNew]; }];
    return header;
}

- (CGSize)collectionView:(UICollectionView *)collectionView layout:(UICollectionViewLayout *)layout sizeForItemAtIndexPath:(NSIndexPath *)indexPath {
    return [self compact] ? RCActionTileSizeForScreen(RCGridWidth(collectionView), RCLayoutActionPicker) : RCActionRowSize(RCGridWidth(collectionView), 56);
}

- (CGFloat)collectionView:(UICollectionView *)collectionView layout:(UICollectionViewLayout *)layout minimumLineSpacingForSectionAtIndex:(NSInteger)section {
    return [self compact] ? ((UICollectionViewFlowLayout *)layout).minimumLineSpacing : 0; // a list's rows touch
}

- (CGSize)collectionView:(UICollectionView *)collectionView layout:(UICollectionViewLayout *)layout referenceSizeForHeaderInSection:(NSInteger)section {
    // A group's list already has its name in the title
    if (self.groupActions.count > 0) return CGSizeZero;
    if ([self showsOneSection]) return CGSizeMake(collectionView.bounds.size.width, 8); // one grid, no heading
    // The first title sits just below the category bar
    return CGSizeMake(collectionView.bounds.size.width, section == 0 ? 30 : 38);
}

- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    [self selectActionAtIndexPath:indexPath];
}

- (void)selectActionAtIndexPath:(NSIndexPath *)indexPath {
    [self.collectionView deselectItemAtIndexPath:indexPath animated:YES];
    
    NSDictionary *action = self.selectedActionOverride ?: [self actionAtIndexPath:indexPath];
    NSString *command = action[@"command"];
    if (self.isBeingDismissed || self.navigationController.isBeingDismissed) return; // already picked, closing
    // A new action once used is no longer new
    if ([command isKindOfClass:[NSString class]] && [RCWhatsNew isNewAction:command]) [RCWhatsNew dismissAction:command];
    
    // An add-on opens a list of its actions; the one picked comes back through here
    if ([command hasPrefix:@"__ADDON__"]) {
        __weak typeof(self) weakSelf = self;
        RCAddOnActionsViewController *vc = [[RCAddOnActionsViewController alloc] initWithAddOn:[command substringFromIndex:9] title:action[@"name"]];
        __weak RCAddOnActionsViewController *weakList = vc;
        vc.onSelect = ^(NSDictionary *chosen) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            NSString *chosenCommand = chosen[@"command"];
            if ([RCAddOnCatalog commandAsksForDetails:chosenCommand] && weakList) {
                // The options open on top of this list, so Back returns to it
                [RCAddOnCatalog presentDetailsFrom:weakList command:chosenCommand current:nil completion:^(NSString *full) {
                    [strongSelf finishWithFocusCommand:full];
                }];
                return;
            }
            strongSelf.selectedActionOverride = chosen;
            [strongSelf selectActionAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
            strongSelf.selectedActionOverride = nil;
        };
        [self.navigationController pushViewController:vc animated:YES];
        return;
    }

    // An integration with several actions: open its own list instead of picking anything
    if ([action[@"children"] isKindOfClass:[NSArray class]]) {
        [self openGroup:action];
        return;
    }
    if ([command isEqualToString:@"__UNLOCK_DEVICE__"]) {
        [self handleUnlockDevice];
        return;
    }

    if ([command isEqualToString:@"__LOCK_TOGGLE__"]) {
        [self handleLockToggle];
        return;
    }

    if ([command isEqualToString:@"__SET_ORIENTATION__"]) {
        [self handleSetOrientation];
        return;
    }

    if ([command isEqualToString:@"__SAFARI_CLEAR_HISTORY__"]) {
        [self handleSafariClearHistory];
        return;
    }

    // Screen actions: the text to find (and, to wait, how long)
    NSDictionary *screenVerbs = @{ @"__SCREEN_TAP__": @"tap", @"__SCREEN_WAIT__": @"wait" };
    if (screenVerbs[command]) {
        __weak typeof(self) weakSelf = self;
        [RCScreenActions promptForVerb:screenVerbs[command] existing:nil from:self done:^(NSString *screenCommand) {
            [weakSelf finishWithFocusCommand:screenCommand];
        }];
        return;
    }

    // Touch gesture handlers
    if ([command isEqualToString:@"__TAP__"]) {
        [self handleTouchCoordInputWithTitle:RCLocalized(@"Tap") placeholder:RCLocalized(@"x y  (e.g. 195 422)") build:^NSString *(NSString *v) {
            return [NSString stringWithFormat:@"tap %@", v];
        }];
        return;
    }
    
    if ([command isEqualToString:@"__HOLD__"]) {
        [self handleTouchCoordInputWithTitle:RCLocalized(@"Hold") placeholder:RCLocalized(@"x y ms  (e.g. 195 422 800)") build:^NSString *(NSString *v) {
            return [NSString stringWithFormat:@"hold %@", v];
        }];
        return;
    }
    
    if ([command isEqualToString:@"__SWIPE__"]) {
        [self handleTouchCoordInputWithTitle:RCLocalized(@"Custom Swipe") placeholder:RCLocalized(@"x1 y1 x2 y2  (e.g. 195 700 195 200)") build:^NSString *(NSString *v) {
            return [NSString stringWithFormat:@"swipe %@", v];
        }];
        return;
    }
    
    if ([command isEqualToString:@"__PLAY_GESTURE__"]) {
        [self handlePlayGesture];
        return;
    }
    if ([command isEqualToString:@"__RECORD_GESTURE__"]) {
        [self finishWithFocusCommand:[RCGesturesViewController recordCommand]];
        return;
    }

    // Existing special handlers
    if ([command isEqualToString:@"__AIRPLAY_CONNECT__"]) {
        [self handleAirPlayConnect];
        return;
    }

    if ([command isEqualToString:@"__WATCH_FACE__"]) {
        [self handleWatchFace];
        return;
    }
    
    if ([command isEqualToString:@"__BT_CONNECT__"]) {
        [self handleBluetoothConnect];
        return;
    }

    if ([command isEqualToString:@"__FOCUS__"]) {
        [self handleFocus];
        return;
    }
    
    if ([command isEqualToString:@"__BT_DISCONNECT__"]) {
        [self handleBluetoothDisconnect];
        return;
    }

    if ([command isEqualToString:@"__HA_PICKER__"]) {
        [self handleHAPicker];
        return;
    }

    if ([command isEqualToString:@"__KM_TRIGGER__"]) {
        [self handleKMTrigger];
        return;
    }

    if ([command isEqualToString:@"__MQTT_PUBLISH__"]) {
        [self handleMQTTPublish];
        return;
    }

    if ([command isEqualToString:@"__SSH_COMMAND__"]) {
        [self handleSSHCommand];
        return;
    }

    if ([command isEqualToString:@"__DEV_ANNOTATE__"]) {
        [self handleDevAnnotate];
        return;
    }

    if ([command isEqualToString:@"__REMOTE_RC_COMMAND__"]) {
        [self handleRemoteRCCommand];
        return;
    }

    if ([command isEqualToString:@"__REMOTE_SHORTCUT__"]) {
        [self handleRemoteShortcut];
        return;
    }

    if ([command isEqualToString:@"__REMOTE_COMMAND_TEXT__"]) {
        [self handleRemoteCustomCommand];
        return;
    }

    if ([command isEqualToString:@"__CAMERA_PICKER__"] && self.remoteClientId.length > 0) {
        [self handleCameraPicker:NO];
        return;
    }

    if ([command isEqualToString:@"__CAMERA_VIDEO_PICKER__"] && self.remoteClientId.length > 0) {
        [self handleCameraPicker:YES];
        return;
    }

    // An add-on action with options or input asks for them first
    if ([RCAddOnCatalog commandAsksForDetails:command]) {
        __weak typeof(self) weakSelf = self;
        [RCAddOnCatalog presentDetailsFrom:self command:command current:nil completion:^(NSString *chosen) {
            [weakSelf finishWithFocusCommand:chosen];
        }];
        return;
    }

    if (self.onActionSelected) {
        self.onActionSelected(command);
    }
    if (self.staysOpenFor && self.staysOpenFor(command)) return; // its screen opens on top of this one
    
    if (self.searchController.isActive) {
        // Dismiss search first, then self (or just self which now dismisses search? No, we need self gone.)
        // Robust pattern: Dismiss search (no animation), then dismiss self.
        [self.searchController dismissViewControllerAnimated:NO completion:^{
            [self dismissViewControllerAnimated:YES completion:nil];
        }];
    } else {
        [self dismissViewControllerAnimated:YES completion:nil];
    }
}

- (void)openGroup:(NSDictionary *)group {
    RCActionPickerViewController *picker = [[RCActionPickerViewController alloc] init];
    picker.groupTitle = group[@"name"];
    picker.groupActions = group[@"children"];
    picker.onActionSelected = self.onActionSelected;
    picker.staysOpenFor = self.staysOpenFor;
    [self.navigationController pushViewController:picker animated:YES];
}

- (void)handleCameraPicker:(BOOL)isVideo {
    NSDictionary *toggleInfo = [[RCConfigManager sharedManager] toggleInfoForCommand:isVideo ? @"camera video 2x" : @"camera photo"];
    if (!toggleInfo) return;
    
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:toggleInfo[@"name"]
                                                                   message:RCLocalized(@"Select desired mode/lens")
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    
    NSArray *suffixes = toggleInfo[@"suffixes"];
    NSArray *displaySuffixes = toggleInfo[@"displaySuffixes"];
    NSString *canonicalPrefix = toggleInfo[@"prefixes"][0];
    
    __weak typeof(self) weakSelf = self;
    for (NSUInteger idx = 0; idx < suffixes.count; idx++) {
        NSString *suffix = suffixes[idx];
        NSString *displaySuffix = displaySuffixes[idx];
        
        [sheet addAction:[UIAlertAction actionWithTitle:displaySuffix
                                                  style:UIAlertActionStyleDefault
                                                handler:^(__unused UIAlertAction * _Nonnull action) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            
            NSString *chosenCmd = [NSString stringWithFormat:@"%@%@", canonicalPrefix, suffix];
            if (strongSelf.onActionSelected) {
                strongSelf.onActionSelected(chosenCmd);
            }
            if (strongSelf.searchController.isActive) {
                [strongSelf.searchController dismissViewControllerAnimated:NO completion:^{
                    [strongSelf dismissViewControllerAnimated:YES completion:nil];
                }];
            } else {
                [strongSelf dismissViewControllerAnimated:YES completion:nil];
            }
        }]];
    }
    
    [sheet addAction:[UIAlertAction actionWithTitle:RCLocalized(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    
    sheet.popoverPresentationController.sourceView = self.view;
    sheet.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width/2, self.view.bounds.size.height/2, 1, 1);
    
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)handleTouchCoordInputWithTitle:(NSString *)title
                           placeholder:(NSString *)placeholder
                                 build:(NSString *(^)(NSString *))build {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                    message:placeholder
                                                             preferredStyle:UIAlertControllerStyleAlert];
    self.activeAlert = alert;
    self.isWaitingForTapRecord = NO;
    
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.keyboardType = UIKeyboardTypeNumbersAndPunctuation;
        tf.placeholder = placeholder;
    }];
    
    UIAlertAction *ok = [UIAlertAction actionWithTitle:RCLocalized(@"Add") style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        self.activeAlert = nil;
        self.isWaitingForTapRecord = NO;
        NSString *val = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (!val.length) return;
        NSString *cmd = build(val);
        if (self.onActionSelected) self.onActionSelected(cmd);
        if (self.searchController.isActive) {
            [self.searchController dismissViewControllerAnimated:NO completion:^{
                [self dismissViewControllerAnimated:YES completion:nil];
            }];
        } else {
            [self dismissViewControllerAnimated:YES completion:nil];
        }
    }];
    
    UIAlertAction *cancel = [UIAlertAction actionWithTitle:RCLocalized(@"Cancel") style:UIAlertActionStyleCancel handler:^(UIAlertAction *a) {
        self.activeAlert = nil;
        self.isWaitingForTapRecord = NO;
        [self deselectTiles];
    }];
    
    UIAlertAction *record = [UIAlertAction actionWithTitle:RCLocalized(@"Record Tap") style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        self.isWaitingForTapRecord = YES;
        [[RCServerClient sharedClient] executeCommand:@"taprecord" completion:^(NSString * _Nullable output, NSError * _Nullable error) {}];
        
        #pragma clang diagnostic push
        #pragma clang diagnostic ignored "-Wundeclared-selector"
        if ([[UIApplication sharedApplication] respondsToSelector:@selector(suspend)]) {
            [[UIApplication sharedApplication] performSelector:@selector(suspend)];
        }
        #pragma clang diagnostic pop
    }];
    
    [alert addAction:cancel];
    if ([title isEqualToString:@"Tap"] || [title isEqualToString:@"Hold"]) {
        [alert addAction:record];
    }
    [alert addAction:ok];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)appDidBecomeActive {
    if (self.isWaitingForTapRecord && self.activeAlert) {
        [[RCServerClient sharedClient] executeCommand:@"taprecordstatus" completion:^(NSString * _Nullable output, NSError * _Nullable error) {
            if (output) {
                NSData *data = [output dataUsingEncoding:NSUTF8StringEncoding];
                NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
                if (json && [json[@"status"] isEqualToString:@"recorded"]) {
                    double x = [json[@"x"] doubleValue];
                    double y = [json[@"y"] doubleValue];
                    
                    NSString *val;
                    NSString *cmd;
                    if ([self.activeAlert.title isEqualToString:@"Hold"]) {
                        val = [NSString stringWithFormat:@"%.0f %.0f 800", x, y];
                        cmd = [NSString stringWithFormat:@"hold %@", val];
                    } else {
                        val = [NSString stringWithFormat:@"%.0f %.0f", x, y];
                        cmd = [NSString stringWithFormat:@"tap %@", val];
                    }
                    
                    if (self.onActionSelected) {
                        self.onActionSelected(cmd);
                    }
                    
                    UIAlertController *alertToDismiss = self.activeAlert;
                    self.activeAlert = nil;
                    self.isWaitingForTapRecord = NO;
                    
                    [alertToDismiss dismissViewControllerAnimated:YES completion:^{
                        if (self.searchController.isActive) {
                            [self.searchController dismissViewControllerAnimated:NO completion:^{
                                [self dismissViewControllerAnimated:YES completion:nil];
                            }];
                        } else {
                            [self dismissViewControllerAnimated:YES completion:nil];
                        }
                    }];
                }
            }
        }];
    }
}

- (void)handleValueInputForCommand:(NSString *)commandPlaceholder {
    NSDictionary *inputs = @{
        @"__SET_VOLUME__": @[@"Set Volume", @"set-vol"],
        @"__SET_RINGER_VOLUME__": @[@"Set Ringer Volume", @"ringer volume"],
        @"__SET_BRIGHTNESS__": @[@"Set Brightness", @"brightness"],
        @"__SET_FLASHLIGHT__": @[@"Set Flashlight", @"flashlight"],
    };
    NSString *title = inputs[commandPlaceholder][0] ?: @"Set Flashlight";
    NSString *prefix = inputs[commandPlaceholder][1] ?: @"flashlight";

    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title                                                                   message:RCLocalized(@"Enter a value (0-100)") 
                                                            preferredStyle:UIAlertControllerStyleAlert];
    
    [alert addTextFieldWithConfigurationHandler:^(UITextField * _Nonnull textField) {
        textField.keyboardType = UIKeyboardTypeNumberPad;
        textField.textAlignment = NSTextAlignmentCenter;
    }];
    
    UIAlertAction *okAction = [UIAlertAction actionWithTitle:RCLocalized(@"Set") style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
        UITextField *textField = alert.textFields.firstObject;
        NSString *value = textField.text;
        // Basic validation
        int val = [value intValue];
        if (val < 0) val = 0;
        if (val > 100) val = 100;
        
        NSString *finalCommand = [NSString stringWithFormat:@"%@ %d", prefix, val];
        
        if (self.onActionSelected) {
            self.onActionSelected(finalCommand);
        }
        if (self.searchController.isActive) {
            [self.searchController dismissViewControllerAnimated:NO completion:^{
                [self dismissViewControllerAnimated:YES completion:nil];
            }];
        } else {
            [self dismissViewControllerAnimated:YES completion:nil];
        }
    }];
    
    UIAlertAction *cancelAction = [UIAlertAction actionWithTitle:RCLocalized(@"Cancel") style:UIAlertActionStyleCancel handler:^(UIAlertAction * _Nonnull action) {
        [self deselectTiles];
    }];
    
    [alert addAction:cancelAction];
    [alert addAction:okAction];
    
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)handleUnlockDevice {
    [self presentPasscodeActionAlertWithTitle:@"Unlock Device" base:@"unlock" noPasscodeTitle:@"Ask for Passcode"];
}

- (void)handleLockToggle {
    [self presentPasscodeActionAlertWithTitle:@"Lock Toggle" base:@"lock-toggle" noPasscodeTitle:@"Ask for Passcode"];
}

- (void)presentPasscodeActionAlertWithTitle:(NSString *)title base:(NSString *)base noPasscodeTitle:(NSString *)noPasscodeTitle {
    // Whether a passcode is saved decides the field's hint, so ask the tweak first
    [RCConfigManager checkUnlockPasscodeSaved:^(BOOL saved) {
        [self presentPasscodeActionAlertWithTitle:title base:base noPasscodeTitle:noPasscodeTitle passcodeSaved:saved];
    }];
}

- (void)presentPasscodeActionAlertWithTitle:(NSString *)title base:(NSString *)base noPasscodeTitle:(NSString *)noPasscodeTitle passcodeSaved:(BOOL)saved {
    NSString *savedCommand = [base stringByAppendingString:@" saved"];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                   message:RCLocalized(@"Unlocks automatically with the device passcode, kept in the Keychain on this iPhone only.")
                                                            preferredStyle:UIAlertControllerStyleAlert];
    
    [alert addTextFieldWithConfigurationHandler:^(UITextField * _Nonnull textField) {
        textField.placeholder = saved ? RCLocalized(@"Saved (leave blank to keep)") : RCLocalized(@"Passcode");
        textField.keyboardType = UIKeyboardTypeNumbersAndPunctuation;
        textField.secureTextEntry = YES;
    }];
    
    __weak typeof(self) weakSelf = self;
    void (^choose)(NSString *) = ^(NSString *command) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        if (strongSelf.onActionSelected) strongSelf.onActionSelected(command);
        if (strongSelf.searchController.isActive) {
            [strongSelf.searchController dismissViewControllerAnimated:NO completion:^{
                [strongSelf dismissViewControllerAnimated:YES completion:nil];
            }];
        } else {
            [strongSelf dismissViewControllerAnimated:YES completion:nil];
        }
    };
    void (^fail)(NSString *) = ^(NSString *message) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        [strongSelf deselectTiles];
        UIAlertController *error = [UIAlertController alertControllerWithTitle:RCLocalized(@"Passcode Not Changed") message:message preferredStyle:UIAlertControllerStyleAlert];
        [error addAction:[UIAlertAction actionWithTitle:RCLocalized(@"OK") style:UIAlertActionStyleCancel handler:nil]];
        [strongSelf presentViewController:error animated:YES completion:nil];
    };
    
    UIAlertAction *saveWithPasscode = [UIAlertAction actionWithTitle:RCLocalized(@"Use Saved Passcode") style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
        NSString *pin = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (!pin.length) {
            if (saved) choose(savedCommand);
            else fail(@"Enter the device passcode.");
            return;
        }
        [RCConfigManager saveUnlockPasscode:pin completion:^(NSString *error) {
            if (error) fail(error);
            else choose(savedCommand);
        }];
    }];
    
    UIAlertAction *noPasscode = [UIAlertAction actionWithTitle:noPasscodeTitle style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
        choose(base);
    }];
    
    // Deletes it from the Keychain for every action; this one then goes without
    UIAlertAction *removePasscode = [UIAlertAction actionWithTitle:RCLocalized(@"Forget Saved Passcode") style:UIAlertActionStyleDestructive handler:^(UIAlertAction * _Nonnull action) {
        [RCConfigManager forgetUnlockPasscode:^(NSString *error) {
            if (error) fail(error);
            else choose(base);
        }];
    }];
    
    UIAlertAction *cancel = [UIAlertAction actionWithTitle:RCLocalized(@"Cancel") style:UIAlertActionStyleCancel handler:^(UIAlertAction * _Nonnull action) {
        [weakSelf deselectTiles];
    }];
    
    [alert addAction:noPasscode];
    [alert addAction:saveWithPasscode];
    if (saved) [alert addAction:removePasscode];
    [alert addAction:cancel];
    alert.preferredAction = saveWithPasscode;
    
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)handleAirPlayConnect {
    [self pushDevicePickerWithKind:RCDevicePickerKindAirPlay title:RCLocalized(@"Connect AirPlay") commandPrefix:@"airplay connect"];
}

- (void)handleWatchFace {
    [self pushDevicePickerWithKind:RCDevicePickerKindWatchFace title:RCLocalized(@"Switch Watch Face") commandPrefix:@"watch face"];
}

- (void)handleBluetoothConnect {
    [self pushDevicePickerWithKind:RCDevicePickerKindBluetooth title:RCLocalized(@"Connect Bluetooth") commandPrefix:@"bt connect"];
}

- (void)handleBluetoothDisconnect {
    [self pushDevicePickerWithKind:RCDevicePickerKindBluetooth title:RCLocalized(@"Disconnect Bluetooth") commandPrefix:@"bt disconnect"];
}

// Lists the devices; choosing one adds "<prefix> <device>" and closes the picker
- (void)pushDevicePickerWithKind:(RCDevicePickerKind)kind title:(NSString *)title commandPrefix:(NSString *)prefix {
    RCDevicePickerViewController *picker = [[RCDevicePickerViewController alloc] initWithKind:kind title:title];
    __weak typeof(self) weakSelf = self;
    picker.onDeviceSelected = ^(NSDictionary *device) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        if (strongSelf.onActionSelected) {
            strongSelf.onActionSelected([NSString stringWithFormat:@"%@ %@", prefix, device[@"target"]]);
        }
        if (strongSelf.searchController.isActive) {
            [strongSelf.searchController dismissViewControllerAnimated:NO completion:^{
                [strongSelf dismissViewControllerAnimated:YES completion:nil];
            }];
        } else {
            [strongSelf dismissViewControllerAnimated:YES completion:nil];
        }
    };
    [self.navigationController pushViewController:picker animated:YES];
}

// Off adds "focus off"; a Focus is turned on or toggled (the picker asks which)
- (void)handleFocus {
    RCFocusPickerViewController *picker = [[RCFocusPickerViewController alloc] initWithTitle:RCLocalized(@"Set Focus") fixedRows:@[ @{ @"name": RCLocalized(@"Off"), @"value": @"", @"icon": RCLocalized(@"moon.zzz") } ]];
    picker.buildsCommand = YES;
    __weak typeof(self) weakSelf = self;
    picker.onSelected = ^(NSDictionary *row) {
        [weakSelf finishWithFocusCommand:row[@"command"]];
    };
    [self.navigationController pushViewController:picker animated:YES];
}

- (void)finishWithFocusCommand:(NSString *)command {
    if (self.onActionSelected) self.onActionSelected(command);
    if (self.searchController.isActive) {
        [self.searchController dismissViewControllerAnimated:NO completion:^{
            [self dismissViewControllerAnimated:YES completion:nil];
        }];
    } else {
        [self dismissViewControllerAnimated:YES completion:nil];
    }
}

// The screen turns to the mode picked and holds while Rotation Lock is on; otherwise the phone takes over
- (void)handleSetOrientation {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:RCLocalized(@"Set Orientation")
                                                                   message:RCLocalized(@"Turns the whole screen once and holds it while Rotation Lock is on; otherwise the phone takes over.")
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    NSArray<NSArray<NSString *> *> *choices = @[
        @[ @"Portrait", @"portrait" ],
        @[ @"Landscape Left", @"landscape left" ],
        @[ @"Landscape Right", @"landscape right" ],
        @[ @"Portrait Upside Down", @"portrait upside down" ],
        @[ @"Auto Rotate", @"auto" ]
    ];
    __weak typeof(self) weakSelf = self;
    for (NSArray<NSString *> *choice in choices) {
        [sheet addAction:[UIAlertAction actionWithTitle:choice[0] style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction * _Nonnull action) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            [strongSelf finishWithFocusCommand:[NSString stringWithFormat:@"orientation set %@", choice[1]]];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:RCLocalized(@"Cancel") style:UIAlertActionStyleCancel handler:^(__unused UIAlertAction * _Nonnull action) {
        [weakSelf deselectTiles];
    }]];
    sheet.popoverPresentationController.sourceView = self.view;
    sheet.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width / 2, self.view.bounds.size.height / 2, 1, 1);
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)handleSafariClearHistory {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:RCLocalized(@"Clear Safari History")
                                                                   message:RCLocalized(@"Choose how far back to clear browsing history and website data.")
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    NSArray<NSArray<NSString *> *> *choices = @[
        @[ @"Last Hour", @"last-hour" ],
        @[ @"Today", @"today" ],
        @[ @"Today and Yesterday", @"today-and-yesterday" ],
        @[ @"All Time", @"all-time" ]
    ];
    __weak typeof(self) weakSelf = self;
    for (NSArray<NSString *> *choice in choices) {
        [sheet addAction:[UIAlertAction actionWithTitle:choice[0] style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction * _Nonnull action) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            [strongSelf finishWithFocusCommand:[NSString stringWithFormat:@"safari clear-history %@", choice[1]]];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:RCLocalized(@"Cancel") style:UIAlertActionStyleCancel handler:^(__unused UIAlertAction * _Nonnull action) {
        [weakSelf deselectTiles];
    }]];
    sheet.popoverPresentationController.sourceView = self.view;
    sheet.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width / 2, self.view.bounds.size.height / 2, 1, 1);
    [self presentViewController:sheet animated:YES completion:nil];
}

// A new Play Gesture action: its own page, which gesture and how fast
- (void)handlePlayGesture {
    RCPlayGestureViewController *page = [[RCPlayGestureViewController alloc] init];
    __weak typeof(self) weakSelf = self;
    page.onSave = ^(NSString *command) {
        [weakSelf finishWithFocusCommand:command];
    };
    [self.navigationController pushViewController:page animated:YES];
}

#pragma mark - Search

- (void)updateSearchResultsForSearchController:(UISearchController *)searchController {
    NSString *text = searchController.searchBar.text;
    if (text.length == 0) {
        self.filteredActions = @[];
    } else {
        NSMutableArray *allActions = [NSMutableArray array];
        if ([self hasCategory]) {
            [allActions addObjectsFromArray:self.sections[self.selectedCategory]];
        } else {
            for (NSArray *section in self.sections) {
                [allActions addObjectsFromArray:section];
            }
        }
        
        // Add-on actions are found directly, in place of their rows
        if (![self hasCategory] || [_sectionTitles[self.selectedCategory] isEqualToString:@"Add-ons"]) {
            [allActions addObjectsFromArray:[RCAddOnCatalog pickerActions]];
        }
        NSPredicate *pred = [NSPredicate predicateWithFormat:@"name CONTAINS[cd] %@ OR command CONTAINS[cd] %@ OR (keywords != nil AND keywords CONTAINS[cd] %@)", text, text, text];
        self.filteredActions = [allActions filteredArrayUsingPredicate:pred];
    }
    [self.collectionView reloadData];
}

- (void)handleHAPicker {
    RCHAEntityPickerViewController *picker = [[RCHAEntityPickerViewController alloc] init];
    picker.onEntitySelected = ^(NSString *cmd) {
        if (self.onActionSelected) {
            self.onActionSelected(cmd);
        }
        if (self.searchController.isActive) {
            [self.searchController dismissViewControllerAnimated:NO completion:^{
                [self dismissViewControllerAnimated:YES completion:nil];
            }];
        } else {
            [self dismissViewControllerAnimated:YES completion:nil];
        }
    };
    [self.navigationController pushViewController:picker animated:YES];
}

- (void)handleKMTrigger {
    RCKMMacroPickerViewController *picker = [[RCKMMacroPickerViewController alloc] init];
    picker.onMacroSelected = ^(NSString *cmd) {
        if (self.onActionSelected) {
            self.onActionSelected(cmd);
        }
        if (self.searchController.isActive) {
            [self.searchController dismissViewControllerAnimated:NO completion:^{
                [self dismissViewControllerAnimated:YES completion:nil];
            }];
        } else {
            [self dismissViewControllerAnimated:YES completion:nil];
        }
    };
    [self.navigationController pushViewController:picker animated:YES];
}

- (void)handleMQTTPublish {
    RCConfigManager *cm = [RCConfigManager sharedManager];
    NSString *defaultTopic = cm.mqttTopicPrefix.length ? [NSString stringWithFormat:@"%@/action", cm.mqttTopicPrefix] : @"remotecompanion/action";
    
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:RCLocalized(@"MQTT: Publish Topic")
                                                                   message:RCLocalized(@"Enter the MQTT topic and payload to publish:")
                                                            preferredStyle:UIAlertControllerStyleAlert];
    
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = RCLocalized(@"Topic (e.g. home/livingroom/light/set)");
        tf.text = defaultTopic;
        tf.autocorrectionType = UITextAutocorrectionTypeNo;
        tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
    }];
    
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = RCLocalized(@"Payload (e.g. ON, TOGGLE, 1, or JSON)");
        tf.autocorrectionType = UITextAutocorrectionTypeNo;
        tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
    }];
    
    [alert addAction:[UIAlertAction actionWithTitle:RCLocalized(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:RCLocalized(@"Add") style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        NSString *topic = [alert.textFields[0].text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        NSString *payload = [alert.textFields[1].text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        
        if (!topic.length) return;
        
        NSString *finalCmd;
        if (payload.length > 0) {
            finalCmd = [NSString stringWithFormat:@"mqtt publish %@ %@", topic, payload];
        } else {
            finalCmd = [NSString stringWithFormat:@"mqtt publish %@", topic];
        }
        
        if (self.onActionSelected) {
            self.onActionSelected(finalCmd);
        }
        if (self.searchController.isActive) {
            [self.searchController dismissViewControllerAnimated:NO completion:^{
                [self dismissViewControllerAnimated:YES completion:nil];
            }];
        } else {
            [self dismissViewControllerAnimated:YES completion:nil];
        }
    }]];
    
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)handleSSHCommand {
    if (![RCSSHSettingsViewController ensureSSHInstalledInViewController:self requireSSHPass:NO]) {
        return;
    }
    RCConfigManager *cm = [RCConfigManager sharedManager];
    NSArray<NSDictionary *> *hosts = cm.sshHosts;
    if (hosts.count == 0) {
        RCPresentSetupNeeded(self, RCSetupKindSSHHost, @"No Servers", @"An SSH action runs its command on a server. Add one to start.", ^(NSDictionary *host) {
            [self handleSSHCommand];
        });
        return;
    }
    
    if (hosts.count == 1) {
        [self promptForSSHCommandWithHost:hosts.firstObject];
        return;
    }
    
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:RCLocalized(@"Select SSH Host")
                                                                   message:RCLocalized(@"Choose a target host for this remote command")
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    for (NSDictionary *host in hosts) {
        NSString *title = host[@"name"] ?: host[@"host"];
        NSString *sub = [NSString stringWithFormat:@"%@@%@:%@", host[@"user"] ?: @"", host[@"host"] ?: @"", host[@"port"] ?: @22];
        NSString *display = [NSString stringWithFormat:@"%@ (%@)", title, sub];
        [sheet addAction:[UIAlertAction actionWithTitle:display style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
            [weakSelf promptForSSHCommandWithHost:host];
        }]];
    }
    [sheet addAction:RCSetupAddAction(self, RCSetupKindSSHHost, ^(NSDictionary *host) { [weakSelf promptForSSHCommandWithHost:host]; })];
    [sheet addAction:[UIAlertAction actionWithTitle:RCLocalized(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)promptForSSHCommandWithHost:(NSDictionary *)host {
    RCSSHActionEditorViewController *editor = [[RCSSHActionEditorViewController alloc]
        initWithHostId:host[@"id"] command:@""];
    __weak typeof(self) weakSelf = self;
    editor.onSave = ^(NSString *hostId, NSString *command) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        NSString *actionString = [NSString stringWithFormat:@"ssh-run %@ %@", hostId, command];
        if (strongSelf.onActionSelected) {
            strongSelf.onActionSelected(actionString);
        }
        // Dismiss the editor, then the picker itself so Save returns to the
        // main actions sequence like every other action editor.
        void (^dismissPickerToActions)(void) = ^{
            UINavigationController *pickerNav = strongSelf.navigationController;
            [pickerNav.presentingViewController dismissViewControllerAnimated:YES completion:nil];
        };
        if (strongSelf.searchController.isActive) {
            [strongSelf.searchController dismissViewControllerAnimated:NO completion:^{
                [strongSelf dismissViewControllerAnimated:YES completion:^{
                    dismissPickerToActions();
                }];
            }];
        } else {
            [strongSelf dismissViewControllerAnimated:YES completion:^{
                dismissPickerToActions();
            }];
        }
    };
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:editor];
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)handleDevAnnotate {
    if (![RCSSHSettingsViewController ensureSSHInstalledInViewController:self requireSSHPass:NO]) {
        return;
    }
    NSArray<NSDictionary *> *hosts = [RCConfigManager sharedManager].sshHosts;
    if (hosts.count == 0) {
        RCPresentSetupNeeded(self, RCSetupKindSSHHost, @"No Servers", @"Annotate & Send sends to a Mac over SSH. Add it as a server to start.", ^(NSDictionary *host) {
            [self handleDevAnnotate];
        });
        return;
    }

    RCDevAnnotateEditorViewController *editor = [[RCDevAnnotateEditorViewController alloc] initWithActionString:nil];
    __weak typeof(self) weakSelf = self;
    editor.onSave = ^(NSString *actionString) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        if (strongSelf.onActionSelected) {
            strongSelf.onActionSelected(actionString);
        }
        void (^dismissPickerToActions)(void) = ^{
            UINavigationController *pickerNav = strongSelf.navigationController;
            [pickerNav.presentingViewController dismissViewControllerAnimated:YES completion:nil];
        };
        if (strongSelf.searchController.isActive) {
            [strongSelf.searchController dismissViewControllerAnimated:NO completion:^{
                [strongSelf dismissViewControllerAnimated:YES completion:^{
                    dismissPickerToActions();
                }];
            }];
        } else {
            [strongSelf dismissViewControllerAnimated:YES completion:^{
                dismissPickerToActions();
            }];
        }
    };
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:editor];
    [self presentViewController:nav animated:YES completion:nil];
}

#pragma mark - Remote RC

- (void)handleRemoteRCCommand {
    NSArray<NSDictionary *> *clients = [RCConfigManager sharedManager].rcClients;
    if (clients.count == 0) {
        RCPresentSetupNeeded(self, RCSetupKindRemoteRC, @"No Devices", @"A Remote RC action runs on another device with RemoteCompanion. Add one to start.", ^(NSDictionary *client) {
            [self handleRemoteRCCommand];
        });
        return;
    }

    BOOL alreadyRemote = self.remoteClientId.length > 0;
    if (clients.count == 1 && !alreadyRemote) {
        [self enterRemoteModeWithClient:clients.firstObject];
        return;
    }

    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:RCLocalized(@"Remote RC Client")
                                                                   message:RCLocalized(@"Choose the device this command runs on")
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    for (NSDictionary *client in clients) {
        NSString *title = client[@"name"] ?: client[@"host"];
        NSString *sub = [NSString stringWithFormat:@"%@:%@", client[@"host"] ?: @"", client[@"port"] ?: @8080];
        NSString *display = [NSString stringWithFormat:@"%@ (%@)", title, sub];
        if ([client[@"id"] isEqualToString:self.remoteClientId]) {
            display = [display stringByAppendingString:@" \u2713"];
        }
        [sheet addAction:[UIAlertAction actionWithTitle:display style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
            [weakSelf enterRemoteModeWithClient:client];
        }]];
    }
    [sheet addAction:RCSetupAddAction(self, RCSetupKindRemoteRC, ^(NSDictionary *client) { [weakSelf enterRemoteModeWithClient:client]; })];
    if (alreadyRemote) {
        [sheet addAction:[UIAlertAction actionWithTitle:RCLocalized(@"Back to Local Actions") style:UIAlertActionStyleCancel handler:^(UIAlertAction *action) {
            [weakSelf leaveRemoteMode];
        }]];
    } else {
        [sheet addAction:[UIAlertAction actionWithTitle:RCLocalized(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    }
    sheet.popoverPresentationController.sourceView = self.view;
    sheet.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width / 2, self.view.bounds.size.height / 2, 1, 1);
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)changeRemoteClientTapped {
    [self handleRemoteRCCommand];
}

- (void)startInRemoteModeWithClient:(NSDictionary *)client {
    if (![client[@"id"] isKindOfClass:[NSString class]]) return;
    if (self.isViewLoaded) {
        [self enterRemoteModeWithClient:client];
    } else {
        self.pendingRemoteClient = client;
    }
}

- (void)enterRemoteModeWithClient:(NSDictionary *)client {
    if (!client[@"id"]) return;

    self.remoteClientId = client[@"id"];
    self.remoteClientName = client[@"name"] ?: client[@"host"] ?: @"Remote";
    self.selectedCategory = -1;
    if (self.searchController.isActive) [self.searchController setActive:NO];
    self.searchController.searchBar.text = @"";

    [self rebuildSections];
    [self.categoryBar setChipTitles:self.sectionTitles];
    self.categoryBar.selectedIndex = -1;
    [self.categoryBar scrollToStart];

    // A search that was open on the local list can leave the bar compact; ask for the
    // large title again before putting the list back at the top.
    self.navigationController.navigationBar.prefersLargeTitles = YES;
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeAlways;
    self.navigationItem.prompt = [NSString stringWithFormat:@"Running on %@", self.remoteClientName];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:RCLocalized(@"Client")
                                                                              style:UIBarButtonItemStylePlain
                                                                             target:self
                                                                             action:@selector(changeRemoteClientTapped)];
    [self.collectionView reloadData];
    [self scrollActionListToTop];
    self.didSetInitialTop = YES;
}

// The top of the list sits at -adjustedContentInset.top: scrolling to 0 would tuck the
// first rows under the search bar and collapse the large title (and its category bar).
- (void)scrollActionListToTop {
    [self setActionListAtTop];
    [self.categoryBar scrollToStart];
    // The prompt change and a closing search bar both settle a moment later, and moving
    // the list before them leaves the large title collapsed. Put it back once they're done.
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        [strongSelf setActionListAtTop];
        [strongSelf.categoryBar scrollToStart];
    });
}

- (void)setActionListAtTop {
    [self.navigationController.view layoutIfNeeded];
    [self.collectionView layoutIfNeeded];
    [self.collectionView setContentOffset:CGPointMake(0, -self.collectionView.adjustedContentInset.top) animated:NO];
}

- (void)leaveRemoteMode {
    self.remoteClientId = nil;
    self.remoteClientName = nil;
    self.selectedCategory = -1;
    self.navigationItem.prompt = nil;
    self.navigationItem.rightBarButtonItem = nil;
    [self rebuildSections];
    [self.categoryBar setChipTitles:self.sectionTitles];
    self.categoryBar.selectedIndex = -1;
    [self.categoryBar scrollToStart];
    [self.collectionView reloadData];
    [self scrollActionListToTop];
}

- (void)handleRemoteShortcut {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:RCLocalized(@"Run Shortcut")
                                                                   message:RCLocalized(@"Enter the shortcut name on the other device.")
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = RCLocalized(@"Shortcut Name");
        tf.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:RCLocalized(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:RCLocalized(@"Add") style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        NSString *name = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (name.length == 0) return;
        [self finishWithFocusCommand:[RCConfigManager shortcutActionWithName:name silent:NO input:nil]];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)handleRemoteCustomCommand {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:RCLocalized(@"Remote Command")
                                                                   message:RCLocalized(@"Enter any RC command to run on the other device.")
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = RCLocalized(@"e.g. play, lock, volume 50");
        tf.autocorrectionType = UITextAutocorrectionTypeNo;
        tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:RCLocalized(@"Cancel") style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:RCLocalized(@"Add") style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        NSString *command = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (command.length == 0) return;
        [self finishWithFocusCommand:command];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end
