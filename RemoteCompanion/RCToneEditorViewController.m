#import "RCToneEditorViewController.h"
#import "RCToneCommand.h"
#import "RCConfigManager.h"
#import "RCSearchClose.h"
#import <AVFoundation/AVFoundation.h>

// Shared lightweight preview player helper so we always deactivate AVAudioSession cleanly.
static void RCToneDeactivateSession(void) {
    AVAudioSession *session = [AVAudioSession sharedInstance];
    [session setActive:NO withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation error:nil];
}

@interface RCTonePickerViewController : UITableViewController <UISearchResultsUpdating, AVAudioPlayerDelegate>
@property (nonatomic, copy) NSString *selectedPath;
@property (nonatomic, copy) void (^onPick)(NSString *name, NSString *path);
@property (nonatomic, strong) NSArray<NSString *> *sectionTitles;
@property (nonatomic, strong) NSArray<NSArray<NSDictionary *> *> *sections;
@property (nonatomic, strong) NSArray<NSDictionary *> *allTones;
@property (nonatomic, strong) NSArray<NSDictionary *> *filteredTones;
@property (nonatomic, strong) UISearchController *searchController;
@property (nonatomic, strong) AVAudioPlayer *previewPlayer;
@property (nonatomic, copy) NSString *previewPath;
@end

@implementation RCTonePickerViewController

- (instancetype)initWithSelectedPath:(NSString *)selectedPath {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) {
        _selectedPath = [selectedPath copy];
        self.title = @"Choose Tone";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;

    RCConfigManager *cm = [RCConfigManager sharedManager];
    CGFloat mainBG = [cm tweakValueForKey:@"mainBackground" defaultVal:0.09];
    UIColor *bg = [cm tweakColorForKey:@"settingsBackground" defaultVal:mainBG];
    self.view.backgroundColor = bg;
    self.tableView.backgroundColor = bg;
    self.tableView.separatorColor = [cm tweakColorForKey:@"separators" defaultVal:0.30];

    self.searchController = [[UISearchController alloc] initWithSearchResultsController:nil];
    self.searchController.searchResultsUpdater = self;
    self.searchController.obscuresBackgroundDuringPresentation = NO;
    self.searchController.searchBar.placeholder = @"Search Tones";
    self.navigationItem.searchController = self.searchController;
    self.navigationItem.hidesSearchBarWhenScrolling = NO;
    self.definesPresentationContext = YES;

    [self loadTones];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self stopPreview];
}

- (void)loadTones {
    NSArray<NSDictionary *> *tones = [RCToneCommand availableTones];
    self.allTones = tones;
    NSArray<NSString *> *order = @[@"Custom", @"Ringtones", @"Alert Tones"];
    NSMutableDictionary<NSString *, NSMutableArray *> *grouped = [NSMutableDictionary dictionary];
    for (NSDictionary *entry in tones) {
        NSString *cat = entry[@"category"] ?: @"Other";
        if (!grouped[cat]) grouped[cat] = [NSMutableArray array];
        [grouped[cat] addObject:entry];
    }
    NSMutableArray *titles = [NSMutableArray array];
    NSMutableArray *secs = [NSMutableArray array];
    for (NSString *cat in order) {
        if ([grouped[cat] count] > 0) {
            [titles addObject:cat];
            [secs addObject:grouped[cat]];
        }
    }
    self.sectionTitles = titles;
    self.sections = secs;
    [self.tableView reloadData];
}

- (BOOL)isSearching {
    return self.searchController.isActive && self.searchController.searchBar.text.length > 0;
}

- (void)updateSearchResultsForSearchController:(UISearchController *)searchController {
    NSString *query = [searchController.searchBar.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (query.length == 0) {
        self.filteredTones = @[];
    } else {
        NSMutableArray *matches = [NSMutableArray array];
        for (NSDictionary *entry in self.allTones) {
            if ([entry[@"name"] rangeOfString:query options:NSCaseInsensitiveSearch].location != NSNotFound ||
                [entry[@"category"] rangeOfString:query options:NSCaseInsensitiveSearch].location != NSNotFound) {
                [matches addObject:entry];
            }
        }
        self.filteredTones = matches;
    }
    [self.tableView reloadData];
}

- (void)stopPreview {
    if (self.previewPlayer) {
        [self.previewPlayer stop];
        self.previewPlayer.delegate = nil;
        self.previewPlayer = nil;
        RCToneDeactivateSession();
    }
    self.previewPath = nil;
}

- (void)togglePreviewForPath:(NSString *)path {
    if ([self.previewPath isEqualToString:path]) {
        [self stopPreview];
        [self.tableView reloadData];
        return;
    }
    [self stopPreview];
    NSURL *url = [NSURL fileURLWithPath:path];
    NSError *err = nil;
    AVAudioSession *session = [AVAudioSession sharedInstance];
    [session setCategory:AVAudioSessionCategoryPlayback withOptions:AVAudioSessionCategoryOptionMixWithOthers error:nil];
    [session setActive:YES error:nil];
    AVAudioPlayer *player = [[AVAudioPlayer alloc] initWithContentsOfURL:url error:&err];
    if (!player || err) {
        RCToneDeactivateSession();
        return;
    }
    player.delegate = self;
    player.volume = 0.8f;
    [player prepareToPlay];
    [player play];
    self.previewPlayer = player;
    self.previewPath = path;
    [self.tableView reloadData];
}

- (void)audioPlayerDidFinishPlaying:(AVAudioPlayer *)player successfully:(BOOL)flag {
    if (player == self.previewPlayer) {
        [self stopPreview];
        [self.tableView reloadData];
    }
}

- (void)audioPlayerDecodeErrorDidOccur:(AVAudioPlayer *)player error:(NSError *)error {
    if (player == self.previewPlayer) {
        [self stopPreview];
        [self.tableView reloadData];
    }
}

- (void)previewButtonTapped:(UIButton *)sender {
    NSString *path = sender.accessibilityIdentifier;
    if (path.length > 0) [self togglePreviewForPath:path];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return [self isSearching] ? 1 : self.sections.count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return [self isSearching] ? self.filteredTones.count : self.sections[section].count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if ([self isSearching]) return @"Search Results";
    return self.sectionTitles[section];
}

- (NSDictionary *)entryAtIndexPath:(NSIndexPath *)indexPath {
    return [self isSearching] ? self.filteredTones[indexPath.row] : self.sections[indexPath.section][indexPath.row];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    RCConfigManager *cm = [RCConfigManager sharedManager];
    NSDictionary *entry = [self entryAtIndexPath:indexPath];
    NSString *path = entry[@"path"];

    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.backgroundColor = [cm tweakColorForKey:@"blockBackground" defaultVal:0.12];
    cell.textLabel.text = entry[@"name"];
    cell.textLabel.textColor = [UIColor labelColor];
    if ([self isSearching]) {
        cell.detailTextLabel.text = entry[@"category"];
        cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    }

    BOOL isPlaying = [self.previewPath isEqualToString:path];
    BOOL isSelected = self.selectedPath.length > 0 && [self.selectedPath isEqualToString:path];
    if (isSelected) {
        cell.imageView.image = [UIImage systemImageNamed:@"checkmark"];
        cell.imageView.tintColor = [UIColor systemBlueColor];
    } else {
        cell.imageView.image = [UIImage systemImageNamed:@"music.note"];
        cell.imageView.tintColor = [UIColor secondaryLabelColor];
    }

    UIButton *playBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    playBtn.frame = CGRectMake(0, 0, 36, 36);
    [playBtn setImage:[UIImage systemImageNamed:isPlaying ? @"stop.circle.fill" : @"play.circle.fill"] forState:UIControlStateNormal];
    playBtn.tintColor = isPlaying ? [UIColor systemRedColor] : [UIColor systemBlueColor];
    playBtn.accessibilityIdentifier = path;
    playBtn.accessibilityLabel = isPlaying ? @"Stop preview" : @"Preview tone";
    [playBtn addTarget:self action:@selector(previewButtonTapped:) forControlEvents:UIControlEventTouchUpInside];
    cell.accessoryView = playBtn;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [self stopPreview];
    NSDictionary *entry = [self entryAtIndexPath:indexPath];
    if (self.onPick) self.onPick(entry[@"name"], entry[@"path"]);
    RCCloseSearchThen(self.searchController, self, ^{ [self.navigationController popViewControllerAnimated:YES]; });
}

@end

@interface RCToneEditorViewController () <UIDocumentPickerDelegate, AVAudioPlayerDelegate>
@property (nonatomic, assign) BOOL isStopMode;
@property (nonatomic, copy) NSString *tonePath;
@property (nonatomic, copy) NSString *toneName;
@property (nonatomic, assign) NSInteger volume;
@property (nonatomic, assign) BOOL repeat;
@property (nonatomic, assign) BOOL ignoreSilent;
@property (nonatomic, strong) UIBarButtonItem *saveItem;
@property (nonatomic, strong) UILabel *volumeLabel;
@property (nonatomic, strong) AVAudioPlayer *previewPlayer;
@end

@implementation RCToneEditorViewController

- (instancetype)initWithCommand:(NSString *)command {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) {
        RCToneCommand *parsed = [RCToneCommand commandWithString:command];
        if (parsed) {
            _isStopMode = parsed.isStop;
            _tonePath = parsed.path;
            _toneName = parsed.name;
            _volume = parsed.volume;
            _repeat = parsed.repeat;
            _ignoreSilent = parsed.ignoreSilent;
        } else {
            _isStopMode = NO;
            _volume = 100;
            _repeat = NO;
            _ignoreSilent = NO;
        }
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Play Tone";
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;

    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemCancel
        target:self action:@selector(cancelTapped)];
    self.saveItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemSave
        target:self action:@selector(saveTapped)];
    self.navigationItem.rightBarButtonItem = self.saveItem;
    [self updateSaveEnabled];

    if (@available(iOS 15.0, *)) {
        self.tableView.sectionHeaderTopPadding = 10;
    }
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    RCConfigManager *cm = [RCConfigManager sharedManager];
    CGFloat mainBG = [cm tweakValueForKey:@"mainBackground" defaultVal:0.09];
    UIColor *settingsBG = [cm tweakColorForKey:@"settingsBackground" defaultVal:mainBG];
    self.view.backgroundColor = settingsBG;
    self.tableView.backgroundColor = settingsBG;
    self.navigationController.navigationBar.backgroundColor = [cm tweakColorForKey:@"navBar" defaultVal:0.09];
    self.tableView.separatorColor = [cm tweakColorForKey:@"separators" defaultVal:0.30];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self stopPreview];
}

- (void)updateSaveEnabled {
    self.saveItem.enabled = self.isStopMode || self.tonePath.length > 0;
}

- (void)closeEditor {
    [self stopPreview];
    if (self.presentingViewController) {
        [self dismissViewControllerAnimated:YES completion:nil];
    } else {
        [self.navigationController popViewControllerAnimated:YES];
    }
}

- (void)cancelTapped {
    [self closeEditor];
}

- (void)saveTapped {
    RCToneCommand *cmd = self.isStopMode
        ? [RCToneCommand stopCommand]
        : [[RCToneCommand alloc] initWithPath:self.tonePath
                                         name:self.toneName
                                       volume:self.volume
                                       repeat:self.repeat
                                 ignoreSilent:self.ignoreSilent];
    if (self.onSave) self.onSave([cmd string]);
    [self closeEditor];
}

#pragma mark - Preview

- (void)stopPreview {
    if (self.previewPlayer) {
        [self.previewPlayer stop];
        self.previewPlayer.delegate = nil;
        self.previewPlayer = nil;
        RCToneDeactivateSession();
    }
}

- (void)togglePreview {
    if (self.previewPlayer) {
        [self stopPreview];
        [self.tableView reloadData];
        return;
    }
    if (self.tonePath.length == 0) return;
    NSURL *url = [NSURL fileURLWithPath:self.tonePath];
    AVAudioSession *session = [AVAudioSession sharedInstance];
    if (self.ignoreSilent) {
        [session setCategory:AVAudioSessionCategoryPlayback withOptions:AVAudioSessionCategoryOptionMixWithOthers | AVAudioSessionCategoryOptionDuckOthers error:nil];
    } else {
        [session setCategory:AVAudioSessionCategoryAmbient withOptions:AVAudioSessionCategoryOptionMixWithOthers error:nil];
    }
    [session setActive:YES error:nil];
    NSError *err = nil;
    AVAudioPlayer *player = [[AVAudioPlayer alloc] initWithContentsOfURL:url error:&err];
    if (!player || err) {
        RCToneDeactivateSession();
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Cannot Play Tone"
                                                                       message:err.localizedDescription ?: @"The audio file could not be played."
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    player.delegate = self;
    player.volume = MAX(0.0f, MIN(1.0f, self.volume / 100.0f));
    player.numberOfLoops = self.repeat ? -1 : 0;
    [player prepareToPlay];
    [player play];
    self.previewPlayer = player;
    [self.tableView reloadData];
}

- (void)audioPlayerDidFinishPlaying:(AVAudioPlayer *)player successfully:(BOOL)flag {
    if (player == self.previewPlayer) {
        [self stopPreview];
        [self.tableView reloadData];
    }
}

- (void)audioPlayerDecodeErrorDidOccur:(AVAudioPlayer *)player error:(NSError *)error {
    if (player == self.previewPlayer) {
        [self stopPreview];
        [self.tableView reloadData];
    }
}

#pragma mark - Controls

- (void)volumeChanged:(UISlider *)sender {
    self.volume = (NSInteger)llroundf(sender.value);
    self.volumeLabel.text = [NSString stringWithFormat:@"%ld%%", (long)self.volume];
    if (self.previewPlayer) {
        self.previewPlayer.volume = MAX(0.0f, MIN(1.0f, self.volume / 100.0f));
    }
}

- (void)repeatChanged:(UISwitch *)sender {
    self.repeat = sender.on;
}

- (void)ignoreSilentChanged:(UISwitch *)sender {
    self.ignoreSilent = sender.on;
}

#pragma mark - Document Picker

- (void)importFromFiles {
    [self stopPreview];
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initWithDocumentTypes:@[@"public.audio"] inMode:UIDocumentPickerModeImport];
#pragma clang diagnostic pop
    picker.delegate = self;
    picker.allowsMultipleSelection = NO;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *sourceURL = urls.firstObject;
    if (!sourceURL) return;

    BOOL accessing = [sourceURL startAccessingSecurityScopedResource];
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *dir = [RCToneCommand customTonesDirectory];
    [fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:@{ NSFilePosixPermissions: @0755 } error:nil];

    NSString *fileName = sourceURL.lastPathComponent;
    if (fileName.length == 0) fileName = @"custom_tone.m4a";
    NSString *destPath = [dir stringByAppendingPathComponent:fileName];
    if ([fm fileExistsAtPath:destPath]) {
        [fm removeItemAtPath:destPath error:nil];
    }

    NSError *copyErr = nil;
    BOOL ok = [fm copyItemAtURL:sourceURL toURL:[NSURL fileURLWithPath:destPath] error:&copyErr];
    if (accessing) [sourceURL stopAccessingSecurityScopedResource];

    if (!ok) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Import Failed"
                                                                       message:copyErr.localizedDescription ?: @"Could not copy the selected audio file."
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }

    [fm setAttributes:@{ NSFilePosixPermissions: @0644 } ofItemAtPath:destPath error:nil];
    self.tonePath = destPath;
    self.toneName = [RCToneCommand displayNameForTonePath:destPath];
    [self updateSaveEnabled];
    [self.tableView reloadData];
}

#pragma mark - Table View

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return self.isStopMode ? 1 : 3;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return 2;
    if (section == 1) return 2;
    return self.tonePath.length > 0 ? 4 : 3;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == 0) return @"Action";
    if (section == 1) return @"Tone";
    return @"Options";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 1) return @"Pick any built-in ringtone or alert tone, or import your own audio file (.m4r, .caf, .mp3, .wav, .m4a).";
    if (section == 2) return @"Ignore Silent Mode plays the tone even when the ringer switch is muted. Use a Stop Tone action to stop a looping tone.";
    return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    RCConfigManager *cm = [RCConfigManager sharedManager];
    UIColor *rowBg = [cm tweakColorForKey:@"blockBackground" defaultVal:0.12];

    if (indexPath.section == 0) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        cell.backgroundColor = rowBg;
        cell.textLabel.text = indexPath.row == 0 ? @"Play Tone" : @"Stop Tone";
        cell.textLabel.textColor = [UIColor labelColor];
        BOOL checked = (indexPath.row == 0) ? !self.isStopMode : self.isStopMode;
        cell.accessoryType = checked ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
        return cell;
    }

    if (indexPath.section == 1) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
        cell.backgroundColor = rowBg;
        if (indexPath.row == 0) {
            cell.textLabel.text = @"Tone";
            cell.detailTextLabel.text = self.toneName.length > 0 ? self.toneName : (self.tonePath.length > 0 ? [RCToneCommand displayNameForTonePath:self.tonePath] : @"Choose…");
            cell.imageView.image = [UIImage systemImageNamed:@"music.note"];
            cell.imageView.tintColor = [UIColor systemBlueColor];
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else {
            cell.textLabel.text = @"Import from Files…";
            cell.textLabel.textColor = [UIColor systemBlueColor];
            cell.imageView.image = [UIImage systemImageNamed:@"folder"];
            cell.imageView.tintColor = [UIColor systemBlueColor];
        }
        return cell;
    }

    if (indexPath.row == 0) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        cell.backgroundColor = rowBg;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;

        UILabel *title = [[UILabel alloc] init];
        title.text = @"Volume";
        title.textColor = [UIColor labelColor];
        title.font = [UIFont systemFontOfSize:17];
        title.translatesAutoresizingMaskIntoConstraints = NO;

        UILabel *val = [[UILabel alloc] init];
        val.text = [NSString stringWithFormat:@"%ld%%", (long)self.volume];
        val.textColor = [UIColor secondaryLabelColor];
        val.font = [UIFont monospacedDigitSystemFontOfSize:15 weight:UIFontWeightRegular];
        val.translatesAutoresizingMaskIntoConstraints = NO;
        self.volumeLabel = val;

        UISlider *slider = [[UISlider alloc] init];
        slider.minimumValue = 0;
        slider.maximumValue = 100;
        slider.value = self.volume;
        [slider addTarget:self action:@selector(volumeChanged:) forControlEvents:UIControlEventValueChanged];
        slider.translatesAutoresizingMaskIntoConstraints = NO;

        [cell.contentView addSubview:title];
        [cell.contentView addSubview:val];
        [cell.contentView addSubview:slider];
        [NSLayoutConstraint activateConstraints:@[
            [title.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:12],
            [title.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:20],
            [val.centerYAnchor constraintEqualToAnchor:title.centerYAnchor],
            [val.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor constant:-20],
            [slider.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:8],
            [slider.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:20],
            [slider.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor constant:-20],
            [slider.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-12],
        ]];
        return cell;
    }

    if (indexPath.row == 1) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        cell.backgroundColor = rowBg;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.textLabel.text = @"Loop Until Stopped";
        UISwitch *sw = [[UISwitch alloc] init];
        sw.on = self.repeat;
        [sw addTarget:self action:@selector(repeatChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = sw;
        return cell;
    }

    if (indexPath.row == 2) {
        UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
        cell.backgroundColor = rowBg;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.textLabel.text = @"Ignore Silent Mode";
        UISwitch *sw = [[UISwitch alloc] init];
        sw.on = self.ignoreSilent;
        [sw addTarget:self action:@selector(ignoreSilentChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = sw;
        return cell;
    }

    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.backgroundColor = rowBg;
    BOOL playing = self.previewPlayer != nil;
    cell.textLabel.text = playing ? @"Stop Preview" : @"Preview Tone";
    cell.textLabel.textColor = playing ? [UIColor systemRedColor] : [UIColor systemBlueColor];
    cell.textLabel.textAlignment = NSTextAlignmentCenter;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0) {
        BOOL newStop = (indexPath.row == 1);
        if (newStop != self.isStopMode) {
            [self stopPreview];
            self.isStopMode = newStop;
            [self updateSaveEnabled];
            [self.tableView reloadData];
        }
        return;
    }
    if (indexPath.section == 1) {
        if (indexPath.row == 0) {
            [self stopPreview];
            RCTonePickerViewController *picker = [[RCTonePickerViewController alloc] initWithSelectedPath:self.tonePath];
            __weak typeof(self) weakSelf = self;
            picker.onPick = ^(NSString *name, NSString *path) {
                __strong typeof(weakSelf) strongSelf = weakSelf;
                if (!strongSelf) return;
                strongSelf.toneName = name;
                strongSelf.tonePath = path;
                [strongSelf updateSaveEnabled];
                [strongSelf.tableView reloadData];
            };
            [self.navigationController pushViewController:picker animated:YES];
        } else {
            [self importFromFiles];
        }
        return;
    }
    if (indexPath.section == 2 && indexPath.row == 3) {
        [self togglePreview];
    }
}

@end
