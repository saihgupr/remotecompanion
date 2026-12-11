#import "RCCommandPickerViewController.h"
#import "RCStrings.h"
#import "RCConfigManager.h"
#import "RCServerClient.h"

// Sections: title, rows of { title, command, icon, number? }
static NSArray<NSArray *> *RCValueCommandSections(void) {
    static NSArray *list;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        list = @[
            @[@"Levels", ({
                NSMutableArray *rows = [@[
                    @{ @"title": RCLocalized(@"Battery Level"), @"command": @"battery", @"icon": @"battery.75", @"fallbackIcon": @"battery.100", @"number": @YES },
                    @{ @"title": RCLocalized(@"Volume"), @"command": @"volume", @"icon": @"speaker.wave.2.fill", @"number": @YES },
                ] mutableCopy];
                if ([RCConfigManager watchFeaturesAvailable]) {
                    [rows addObject:@{ @"title": RCLocalized(@"Apple Watch Battery"), @"command": @"watch battery", @"icon": @"applewatch", @"number": @YES }];
                }
                rows;
            })],
            @[@"Connectivity", ({
                NSMutableArray *rows = [@[
                    @{ @"title": RCLocalized(@"Wi-Fi"), @"command": @"wifi status", @"icon": @"wifi" },
                    @{ @"title": RCLocalized(@"Bluetooth"), @"command": @"bt status", @"icon": @"antenna.radiowaves.left.and.right" },
                    @{ @"title": RCLocalized(@"Cellular Data"), @"command": @"cell status", @"icon": @"antenna.radiowaves.left.and.right" },
                    @{ @"title": RCLocalized(@"Airplane Mode"), @"command": @"airplane status", @"icon": @"airplane" },
                    @{ @"title": RCLocalized(@"Location Services"), @"command": @"location status", @"icon": @"location.fill" },
                    @{ @"title": RCLocalized(@"CarPlay"), @"command": @"carplay status", @"icon": @"car.fill" },
                ] mutableCopy];
                // Watch status only makes sense where the Apple Watch app is installed
                if ([RCConfigManager watchFeaturesAvailable]) {
                    [rows addObject:@{ @"title": RCLocalized(@"Apple Watch"), @"command": @"watch status", @"icon": @"applewatch" }];
                    [rows addObject:@{ @"title": RCLocalized(@"Apple Watch Charging"), @"command": @"watch charging", @"icon": @"applewatch" }];
                }
                rows;
            })],
            @[@"Sound", @[
                @{ @"title": RCLocalized(@"Ringer"), @"command": @"ringer status", @"icon": @"bell.fill" },
                @{ @"title": RCLocalized(@"Silent Vibrate"), @"command": @"vibration silent-status", @"icon": @"iphone.radiowaves.left.and.right" },
                @{ @"title": RCLocalized(@"Haptics"), @"command": @"haptics status", @"icon": @"hand.tap.fill", @"fallbackIcon": @"hand.point.up.fill" },
                @{ @"title": RCLocalized(@"Media Playing"), @"command": @"is-playing", @"icon": @"play.fill" },
            ]],
            @[@"Device", @[
                @{ @"title": RCLocalized(@"Lock State"), @"command": @"lock status", @"icon": @"lock.fill" },
                @{ @"title": RCLocalized(@"Low Power Mode"), @"command": @"low power status", @"icon": @"battery.25" },
                @{ @"title": RCLocalized(@"Flashlight"), @"command": @"flashlight status", @"icon": @"flashlight.on.fill" },
                @{ @"title": RCLocalized(@"Do Not Disturb"), @"command": @"dnd status", @"icon": @"moon.fill" },
                @{ @"title": RCLocalized(@"Focus"), @"command": @"focus status", @"icon": @"moon.circle.fill" },
                @{ @"title": RCLocalized(@"Screen Recording"), @"command": @"screenrecord status", @"icon": @"record.circle" },
                @{ @"title": RCLocalized(@"Timer"), @"command": @"timer status", @"icon": @"timer" },
                @{ @"title": RCLocalized(@"Proximity"), @"command": @"proximity status", @"icon": @"sensor.tag.radiowaves.forward.fill", @"fallbackIcon": @"hand.raised.fill" },
            ]],
            @[@"Display", @[
                @{ @"title": RCLocalized(@"Orientation"), @"command": @"orientation status", @"icon": @"rectangle.portrait.rotate", @"fallbackIcon": @"rotate.right.fill" },
                @{ @"title": RCLocalized(@"Appearance"), @"command": @"appearance status", @"icon": @"circle.lefthalf.filled", @"fallbackIcon": @"circle.lefthalf.fill" },
                @{ @"title": RCLocalized(@"Auto-Lock"), @"command": @"autolock status", @"icon": @"timer" },
            ]],
        ];
    });
    return list;
}

@interface RCCommandPickerViewController ()
@property (nonatomic, copy) NSString *selected;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSString *> *answers; // command -> first line
@end

@implementation RCCommandPickerViewController

- (instancetype)initWithSelectedCommand:(NSString *)selected {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) {
        _selected = [[selected stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] lowercaseString] ?: @"";
        _answers = [NSMutableDictionary dictionary];
        self.title = RCLocalized(@"Command");
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    RCConfigManager *cm = [RCConfigManager sharedManager];
    UIColor *bg = [cm tweakColorForKey:@"mainBackground" defaultVal:0.09];
    self.view.backgroundColor = bg;
    self.tableView.backgroundColor = bg;
    self.tableView.separatorColor = [cm tweakColorForKey:@"separators" defaultVal:0.30];
    [self loadAnswers];
}

// Runs each command once, one after another, and shows its answer in its row
- (void)loadAnswers {
    NSMutableArray<NSString *> *queue = [NSMutableArray array];
    for (NSArray *section in RCValueCommandSections()) for (NSDictionary *row in section[1]) [queue addObject:row[@"command"]];
    [self askNext:queue];
}

- (void)askNext:(NSMutableArray<NSString *> *)queue {
    if (!queue.count || !self.isViewLoaded) return;
    NSString *command = queue.firstObject;
    [queue removeObjectAtIndex:0];
    __weak typeof(self) weakSelf = self;
    [[RCServerClient sharedClient] executeCommand:command completion:^(NSString *output, NSError *error) {
        NSString *line = [[output stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] componentsSeparatedByString:@"\n"].firstObject;
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf || !strongSelf.navigationController) return; // gone back
            strongSelf.answers[command] = line.length ? line : @"—";
            NSIndexPath *path = [strongSelf indexPathForCommand:command];
            if (path) [strongSelf.tableView reloadRowsAtIndexPaths:@[path] withRowAnimation:UITableViewRowAnimationNone];
            [strongSelf askNext:queue];
        });
    }];
}

- (NSIndexPath *)indexPathForCommand:(NSString *)command {
    NSArray *sections = RCValueCommandSections();
    for (NSUInteger s = 0; s < sections.count; s++) {
        NSArray *rows = sections[s][1];
        for (NSUInteger r = 0; r < rows.count; r++) if ([rows[r][@"command"] isEqualToString:command]) return [NSIndexPath indexPathForRow:r inSection:s];
    }
    return nil;
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return RCValueCommandSections().count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return [RCValueCommandSections()[section][1] count];
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return RCValueCommandSections()[section][0];
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) return @"Levels are stored as a number, such as 85.";
    if (section == (NSInteger)RCValueCommandSections().count - 1) return @"Each row shows the answer this phone gives now; the variable stores the answer at run time.";
    return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *row = RCValueCommandSections()[indexPath.section][1][indexPath.row];
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"Command"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"Command"];
    cell.backgroundColor = [[RCConfigManager sharedManager] tweakColorForKey:@"blockBackground" defaultVal:0.12];
    cell.textLabel.text = row[@"title"];
    NSString *answer = self.answers[row[@"command"]];
    NSMutableAttributedString *detail = [[NSMutableAttributedString alloc] initWithString:row[@"command"] attributes:@{
        NSFontAttributeName: [UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightRegular],
        NSForegroundColorAttributeName: [UIColor secondaryLabelColor] }];
    [detail appendAttributedString:[[NSAttributedString alloc] initWithString:[NSString stringWithFormat:@"   %@", answer ?: @"…"] attributes:@{
        NSFontAttributeName: [UIFont systemFontOfSize:12 weight:UIFontWeightMedium],
        NSForegroundColorAttributeName: answer ? [UIColor systemBlueColor] : [UIColor tertiaryLabelColor] }]];
    cell.detailTextLabel.attributedText = detail;
    UIImage *icon = [UIImage systemImageNamed:row[@"icon"]] ?: [UIImage systemImageNamed:row[@"fallbackIcon"] ?: @"terminal"];
    cell.imageView.image = icon;
    cell.imageView.tintColor = [UIColor systemBlueColor];
    cell.imageView.preferredSymbolConfiguration = [UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightRegular];
    cell.accessoryType = [row[@"command"] isEqualToString:self.selected] ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *row = RCValueCommandSections()[indexPath.section][1][indexPath.row];
    self.selected = row[@"command"];
    [tableView reloadData];
    [[[UISelectionFeedbackGenerator alloc] init] selectionChanged];
    if (self.onPick) self.onPick(row[@"command"], [row[@"number"] boolValue]);
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf.navigationController popViewControllerAnimated:YES];
    });
}

@end
