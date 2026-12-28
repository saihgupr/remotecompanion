#import "RCCommandPickerViewController.h"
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
                    @{ @"title": @"Battery Level", @"command": @"battery", @"icon": @"battery.75", @"fallbackIcon": @"battery.100", @"number": @YES },
                    @{ @"title": @"Volume", @"command": @"volume", @"icon": @"speaker.wave.2.fill", @"number": @YES },
                ] mutableCopy];
                if ([RCConfigManager watchFeaturesAvailable]) {
                    [rows addObject:@{ @"title": @"Apple Watch Battery", @"command": @"watch battery", @"icon": @"applewatch", @"number": @YES }];
                }
                rows;
            })],
            @[@"Connectivity", ({
                NSMutableArray *rows = [@[
                    @{ @"title": @"Wi-Fi", @"command": @"wifi status", @"icon": @"wifi" },
                    @{ @"title": @"Bluetooth", @"command": @"bt status", @"icon": @"antenna.radiowaves.left.and.right" },
                    @{ @"title": @"Cellular Data", @"command": @"cell status", @"icon": @"antenna.radiowaves.left.and.right" },
                    @{ @"title": @"Airplane Mode", @"command": @"airplane status", @"icon": @"airplane" },
                    @{ @"title": @"Location Services", @"command": @"location status", @"icon": @"location.fill" },
                    @{ @"title": @"CarPlay", @"command": @"carplay status", @"icon": @"car.fill" },
                ] mutableCopy];
                // Watch status only makes sense where the Apple Watch app is installed
                if ([RCConfigManager watchFeaturesAvailable]) {
                    [rows addObject:@{ @"title": @"Apple Watch", @"command": @"watch status", @"icon": @"applewatch" }];
                    [rows addObject:@{ @"title": @"Apple Watch Charging", @"command": @"watch charging", @"icon": @"applewatch" }];
                }
                rows;
            })],
            @[@"Sound", @[
                @{ @"title": @"Ringer", @"command": @"ringer status", @"icon": @"bell.fill" },
                @{ @"title": @"Silent Vibrate", @"command": @"vibration silent-status", @"icon": @"iphone.radiowaves.left.and.right" },
                @{ @"title": @"Haptics", @"command": @"haptics status", @"icon": @"hand.tap.fill", @"fallbackIcon": @"hand.point.up.fill" },
                @{ @"title": @"Media Playing", @"command": @"is-playing", @"icon": @"play.fill" },
            ]],
            @[@"Device", @[
                @{ @"title": @"Lock State", @"command": @"lock status", @"icon": @"lock.fill" },
                @{ @"title": @"Low Power Mode", @"command": @"low power status", @"icon": @"battery.25" },
                @{ @"title": @"Flashlight", @"command": @"flashlight status", @"icon": @"flashlight.on.fill" },
                @{ @"title": @"Do Not Disturb", @"command": @"dnd status", @"icon": @"moon.fill" },
                @{ @"title": @"Focus", @"command": @"focus status", @"icon": @"moon.circle.fill" },
                @{ @"title": @"Screen Recording", @"command": @"screenrecord status", @"icon": @"record.circle" },
                @{ @"title": @"Timer", @"command": @"timer status", @"icon": @"timer" },
                @{ @"title": @"Proximity", @"command": @"proximity status", @"icon": @"sensor.tag.radiowaves.forward.fill", @"fallbackIcon": @"hand.raised.fill" },
            ]],
            @[@"Display", @[
                @{ @"title": @"Orientation", @"command": @"orientation status", @"icon": @"rectangle.portrait.rotate", @"fallbackIcon": @"rotate.right.fill" },
                @{ @"title": @"Appearance", @"command": @"appearance status", @"icon": @"circle.lefthalf.filled", @"fallbackIcon": @"circle.lefthalf.fill" },
                @{ @"title": @"Night Shift", @"command": @"night shift status", @"icon": @"moon.stars.fill" },
                @{ @"title": @"Auto-Lock", @"command": @"autolock status", @"icon": @"timer" },
            ]],
        ];
    });
    return list;
}

// What only a widget shows, being text rather than a level or a state
static NSArray<NSArray *> *RCWidgetValueSections(void) {
    return @[@[@"Now", @[
        @{ @"title": @"Now Playing", @"command": @"now-playing", @"icon": @"music.note" },
        @{ @"title": @"Wi-Fi Network", @"command": @"webui wifi", @"icon": @"wifi" },
        @{ @"title": @"Brightness", @"command": @"brightness", @"icon": @"sun.max.fill" },
    ]]];
}

static NSDictionary *RCVariableRow(NSString *name) {
    return @{ @"title": name, @"command": [@"var get " stringByAppendingString:name], @"icon": @"curlybraces" };
}

@interface RCCommandPickerViewController ()
@property (nonatomic, copy) NSString *selected;
@property (nonatomic, copy) NSArray<NSArray *> *sections;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSString *> *answers; // command -> first line
@end

@implementation RCCommandPickerViewController

- (instancetype)initWithSelectedCommand:(NSString *)selected {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) {
        _selected = [[selected stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]] copy] ?: @"";
        _answers = [NSMutableDictionary dictionary];
        self.title = @"Command";
    }
    return self;
}

+ (NSDictionary *)rowForCommand:(NSString *)command {
    if ([command isKindOfClass:[NSString class]] && command.length) {
        for (NSArray *section in [RCWidgetValueSections() arrayByAddingObjectsFromArray:RCValueCommandSections()]) {
            for (NSDictionary *row in section[1]) if ([row[@"command"] caseInsensitiveCompare:command] == NSOrderedSame) return row;
        }
        if ([command hasPrefix:@"var get "]) return RCVariableRow([command substringFromIndex:8]);
    }
    return @{ @"title": command ?: @"", @"command": command ?: @"", @"icon": @"terminal" };
}

- (void)buildSections:(NSArray<NSString *> *)variables {
    if (!self.forWidget) {
        self.sections = RCValueCommandSections();
        return;
    }
    NSMutableArray *own = [NSMutableArray array];
    if (self.allowsNone) [own addObject:@{ @"title": @"None", @"command": @"", @"icon": @"minus.circle" }];
    [own addObject:@{ @"title": @"Custom Command", @"custom": @YES, @"icon": @"terminal" }];
    NSMutableArray *sections = [NSMutableArray arrayWithObject:@[@"", own]];
    if (variables.count) {
        NSMutableArray *rows = [NSMutableArray array];
        for (NSString *name in variables) [rows addObject:RCVariableRow(name)];
        [sections addObject:@[@"Variables", rows]];
    }
    [sections addObjectsFromArray:RCWidgetValueSections()];
    [sections addObjectsFromArray:RCValueCommandSections()];
    self.sections = sections;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    if (self.forWidget) self.title = @"Value";
    [self buildSections:nil];
    RCConfigManager *cm = [RCConfigManager sharedManager];
    UIColor *bg = [cm tweakColorForKey:@"mainBackground" defaultVal:0.09];
    self.view.backgroundColor = bg;
    self.tableView.backgroundColor = bg;
    self.tableView.separatorColor = [cm tweakColorForKey:@"separators" defaultVal:0.30];
    if (!self.forWidget) {
        [self loadAnswers];
        return;
    }
    __weak typeof(self) weakSelf = self;
    [[RCServerClient sharedClient] executeCommand:@"var list" completion:^(NSString *output, __unused NSError *error) {
        NSData *data = [output dataUsingEncoding:NSUTF8StringEncoding];
        NSDictionary *all = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            if ([all isKindOfClass:[NSDictionary class]] && all.count) {
                [weakSelf buildSections:[all.allKeys sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)]];
                [weakSelf.tableView reloadData];
            }
            [weakSelf loadAnswers];
        });
    }];
}

// Runs each command once, one after another, and shows its answer in its row
- (void)loadAnswers {
    NSMutableArray<NSString *> *queue = [NSMutableArray array];
    for (NSArray *section in self.sections) for (NSDictionary *row in section[1]) if ([row[@"command"] length]) [queue addObject:row[@"command"]];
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
    NSArray *sections = self.sections;
    for (NSUInteger s = 0; s < sections.count; s++) {
        NSArray *rows = sections[s][1];
        for (NSUInteger r = 0; r < rows.count; r++) if (rows[r][@"command"] && [rows[r][@"command"] caseInsensitiveCompare:command] == NSOrderedSame) return [NSIndexPath indexPathForRow:r inSection:s];
    }
    return nil;
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return self.sections.count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return [self.sections[section][1] count];
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return self.sections[section][0];
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (self.forWidget) return section == 0 ? @"The first line of the answer is shown. The command runs again every minute while the screen is on, or right away with the Refresh Widgets action." : nil;
    if (section == 0) return @"Levels are stored as a number, such as 85.";
    if (section == (NSInteger)self.sections.count - 1) return @"Each row shows the answer this phone gives now; the variable stores the answer at run time.";
    return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *row = self.sections[indexPath.section][1][indexPath.row];
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"Command"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"Command"];
    cell.backgroundColor = [[RCConfigManager sharedManager] tweakColorForKey:@"blockBackground" defaultVal:0.12];
    cell.textLabel.text = row[@"title"];
    if (![row[@"command"] length]) {
        cell.detailTextLabel.attributedText = nil;
        BOOL ticked = row[@"custom"] ? self.usesCustom : self.selected.length == 0;
        cell.detailTextLabel.text = row[@"custom"] && ticked ? self.selected : nil;
        cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
        cell.imageView.image = [UIImage systemImageNamed:row[@"icon"]];
        cell.imageView.tintColor = [UIColor systemBlueColor];
        cell.accessoryType = ticked ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
        return cell;
    }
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
    cell.accessoryType = [row[@"command"] caseInsensitiveCompare:self.selected] == NSOrderedSame ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *row = self.sections[indexPath.section][1][indexPath.row];
    if (row[@"custom"]) {
        [tableView deselectRowAtIndexPath:indexPath animated:YES];
        [self askForCommand];
        return;
    }
    [self finishWithCommand:row[@"command"] number:[row[@"number"] boolValue]];
}

// None of the rows above has it
- (BOOL)usesCustom {
    return self.selected.length && ![self indexPathForCommand:self.selected];
}

- (void)askForCommand {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Custom Command" message:nil preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.text = self.usesCustom ? self.selected : nil;
        field.placeholder = @"exec date +%H:%M";
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
        field.smartQuotesType = UITextSmartQuotesTypeNo;
        field.smartDashesType = UITextSmartDashesTypeNo;
    }];
    __weak UIAlertController *weakAlert = alert;
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Done" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        NSString *command = [weakAlert.textFields.firstObject.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (command.length) [self finishWithCommand:command number:NO];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)finishWithCommand:(NSString *)command number:(BOOL)number {
    self.selected = command;
    [self.tableView reloadData];
    [[[UISelectionFeedbackGenerator alloc] init] selectionChanged];
    if (self.onPick) self.onPick(command, number);
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf.navigationController popViewControllerAnimated:YES];
    });
}

@end
