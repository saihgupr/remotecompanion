#import "RCWidgetShowViewController.h"
#import "RCConfigManager.h"
#import "RCWidgetStore.h"
#import "RCWidgetStripCell.h"
#import "RCServerClient.h"

typedef NS_ENUM(NSInteger, RCShowMode) { ModeWidget, ModeNext, ModePrevious };

static NSArray<NSDictionary *> *RCShowSlots(void) {
    return [RCWidgetStore addedSlotsInWidgets:[RCWidgetStore normalizedWidgetsConfig:[RCConfigManager sharedManager].widgetsConfig]];
}

static NSString *RCShowTitle(NSDictionary *slot) {
    return [slot[@"title"] length] ? slot[@"title"] : [RCWidgetStore defaultTitleForSlot:[slot[@"slot"] integerValue]];
}

// "mode", "widget" when it's a certain one, and "on" when it's in one place; nil for other commands
static NSDictionary *RCShowParts(NSString *command) {
    NSRegularExpression *form = [NSRegularExpression regularExpressionWithPattern:@"^widget (?:(next|previous)|show +(?:\"([^\"]+)\"|([^\\s-]\\S*)))(?: +--on +(\\S+))? *$" options:NSRegularExpressionCaseInsensitive error:nil];
    NSTextCheckingResult *match = command ? [form firstMatchInString:command options:0 range:NSMakeRange(0, command.length)] : nil;
    if (!match) return nil;
    NSString *(^part)(NSUInteger) = ^NSString *(NSUInteger i) {
        NSRange range = [match rangeAtIndex:i];
        return range.location == NSNotFound ? nil : [command substringWithRange:range];
    };
    NSString *step = part(1).lowercaseString;
    NSMutableDictionary *parts = [@{ @"mode": @(!step ? ModeWidget : [step isEqualToString:@"next"] ? ModeNext : ModePrevious) } mutableCopy];
    parts[@"widget"] = part(2) ?: part(3);
    parts[@"on"] = part(4);
    return parts;
}

static NSString *RCShowPlaceTitle(NSString *place) {
    NSString *name = [place componentsSeparatedByString:@":"].firstObject.lowercaseString ?: @"";
    return @{ @"home": @"Home Screen", @"today": @"Today View", @"control": @"Control Center" }[name];
}

@implementation RCWidgetShowViewController {
    NSArray<NSDictionary *> *_stacks; // from "widget stacks json", nil until they're there
    NSArray<NSDictionary *> *_slots;
    NSString *_on; // the stack, as "--on" has it
    NSString *_widget; // as the command has it, or nil until one is chosen
    RCShowMode _mode;
    BOOL _failed;
}

+ (BOOL)canEditCommand:(NSString *)command {
    return [command rangeOfString:@"{"].location == NSNotFound && RCShowParts(command) != nil;
}

+ (NSString *)titleForCommand:(NSString *)command {
    NSDictionary *parts = RCShowParts(command);
    if (!parts) return nil;
    NSString *place = RCShowPlaceTitle(parts[@"on"]), *where = place ? [NSString stringWithFormat:@" (%@)", place] : @"";
    if (!parts[@"widget"]) return [([parts[@"mode"] integerValue] == ModeNext ? @"Show Next Widget" : @"Show Previous Widget") stringByAppendingString:where];
    NSDictionary *slot = [RCWidgetStore slotNamed:parts[@"widget"] inSlots:RCShowSlots()];
    if (!slot && [[NSUUID alloc] initWithUUIDString:parts[@"widget"]]) return [@"Show Widget" stringByAppendingString:where];
    return [NSString stringWithFormat:@"Show Widget: %@%@", slot ? RCShowTitle(slot) : parts[@"widget"], where];
}

- (instancetype)initWithCommand:(NSString *)command {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (!self) return nil;
    self.title = @"Show Widget";
    _slots = RCShowSlots();
    NSDictionary *parts = RCShowParts(command);
    _mode = [parts[@"mode"] integerValue];
    _widget = parts[@"widget"];
    _on = parts[@"on"];
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    RCConfigManager *cm = [RCConfigManager sharedManager];
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.view.backgroundColor = [cm tweakColorForKey:@"actionPickerBackground" defaultVal:[cm tweakValueForKey:@"mainBackground" defaultVal:0.09]];
    self.tableView.separatorColor = [cm tweakColorForKey:@"separators" defaultVal:0.30];
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 140.0;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemSave target:self action:@selector(save)];
    if (self.navigationController.viewControllers.firstObject == self) {
        self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(cancel)];
    }
    [self refresh];
    __weak typeof(self) weakSelf = self;
    [[RCServerClient sharedClient] executeCommand:@"widget stacks json" completion:^(NSString *output, __unused NSError *error) {
        NSData *data = [output dataUsingEncoding:NSUTF8StringEncoding];
        id stacks = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf showStacks:[stacks isKindOfClass:[NSArray class]] ? stacks : nil]; });
    }];
}

- (void)showStacks:(NSArray<NSDictionary *> *)stacks {
    _stacks = stacks ?: @[];
    _failed = !stacks;
    if (!_on && _stacks.count == 1) _on = [self nameOfStack:_stacks[0]];
    [self refresh];
}

- (NSString *)nameOfStack:(NSDictionary *)stack {
    return [NSString stringWithFormat:@"%@:%@", stack[@"place"], stack[@"id"]];
}

// The chosen one, also when it was moved, or made again and is the only one there now
- (NSDictionary *)stack {
    if (!_on) return nil;
    NSArray<NSString *> *parts = [_on componentsSeparatedByString:@":"];
    NSMutableArray<NSDictionary *> *there = [NSMutableArray array];
    for (NSDictionary *stack in _stacks) {
        if (parts.count > 1 && [stack[@"id"] isEqual:parts[1]]) return stack;
        if ([stack[@"place"] isEqual:parts[0].lowercaseString]) [there addObject:stack];
    }
    return there.count == 1 ? there[0] : nil;
}

- (NSArray<NSDictionary *> *)widgets {
    return [self stack][@"widgets"];
}

- (NSDictionary *)slotOfWidget:(NSDictionary *)widget {
    return widget[@"widget"] ? [RCWidgetStore slotNamed:[widget[@"widget"] description] inSlots:_slots] : nil;
}

// RC's own by number, which stays when it's renamed. Others by title, or by ID when two have the same.
- (NSString *)nameOfWidget:(NSDictionary *)widget {
    if (widget[@"widget"]) return [widget[@"widget"] description];
    NSString *title = widget[@"title"];
    NSUInteger same = 0;
    for (NSDictionary *other in [self widgets]) if ([other[@"title"] caseInsensitiveCompare:title] == NSOrderedSame) same++;
    return same == 1 && [title rangeOfString:@"\""].location == NSNotFound ? title : widget[@"id"];
}

- (BOOL)isChosen:(NSDictionary *)widget {
    if (!_widget) return NO;
    if ([widget[@"id"] isEqual:_widget] || [[self nameOfWidget:widget] caseInsensitiveCompare:_widget] == NSOrderedSame) return YES;
    return [widget[@"title"] caseInsensitiveCompare:_widget] == NSOrderedSame;
}

- (BOOL)hasChoice {
    for (NSDictionary *widget in [self widgets]) if ([self isChosen:widget]) return YES;
    return NO;
}

- (void)refresh {
    self.navigationItem.rightBarButtonItem.enabled = [self stack] && (_mode != ModeWidget || [self hasChoice]);
    [self.tableView reloadData];
}

- (void)cancel {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)save {
    NSString *what = _mode == ModeNext ? @"next" : @"previous";
    if (_mode == ModeWidget) {
        BOOL quoted = [_widget rangeOfCharacterFromSet:[NSCharacterSet whitespaceCharacterSet]].location != NSNotFound || [_widget hasPrefix:@"-"];
        what = [NSString stringWithFormat:quoted ? @"show \"%@\"" : @"show %@", _widget];
    }
    if (self.onSave) self.onSave([NSString stringWithFormat:@"widget %@ --on %@", what, [self nameOfStack:[self stack]]]);
}

#pragma mark - Table

// The kinds of sections: "mode", "stacks" and "widgets"
- (NSArray<NSString *> *)sections {
    if (!_stacks.count) return @[@"none"];
    return _mode == ModeWidget && [self stack] ? @[@"mode", @"stacks", @"widgets"] : @[@"mode", @"stacks"];
}

- (NSInteger)numberOfSectionsInTableView:(__unused UITableView *)tableView {
    return (NSInteger)[self sections].count;
}

- (NSInteger)tableView:(__unused UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    NSString *kind = [self sections][(NSUInteger)section];
    if ([kind isEqualToString:@"none"]) return 0;
    if ([kind isEqualToString:@"stacks"]) return (NSInteger)_stacks.count;
    return [kind isEqualToString:@"mode"] ? 1 : (NSInteger)[self widgets].count;
}

- (NSString *)tableView:(__unused UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return @{ @"stacks": @"Stack", @"widgets": @"Widget to Show" }[[self sections][(NSUInteger)section]];
}

- (NSString *)tableView:(__unused UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    NSString *kind = [self sections][(NSUInteger)section];
    if ([kind isEqualToString:@"none"]) {
        if (!_stacks) return nil;
        return _failed ? @"Could not read the widget stacks."
            : @"There are no widget stacks yet. On the Home Screen or in Today View, drag a widget onto another of the same size. For Control Center, turn on Control Center Stack in a widget's settings.";
    }
    if (![kind isEqualToString:@"stacks"]) return nil;
    if (_on && ![self stack]) return @"The chosen stack was removed. Choose another.";
    if (_mode == ModeWidget) return nil;
    return _mode == ModeNext ? @"After the last widget comes the first." : @"Before the first widget comes the last.";
}

- (UITableViewCell *)cellWithText:(NSString *)text detail:(NSString *)detail chosen:(BOOL)chosen {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.backgroundColor = [[RCConfigManager sharedManager] tweakColorForKey:@"blockBackground" defaultVal:0.12];
    cell.textLabel.text = text;
    cell.textLabel.numberOfLines = 0;
    cell.detailTextLabel.text = detail;
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    cell.accessoryType = chosen ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return cell;
}

- (UITableViewCell *)modeCell {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.backgroundColor = [UIColor clearColor];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    UISegmentedControl *mode = [[UISegmentedControl alloc] initWithItems:@[@"One Widget", @"Next", @"Previous"]];
    mode.selectedSegmentIndex = _mode;
    [mode addTarget:self action:@selector(modeChanged:) forControlEvents:UIControlEventValueChanged];
    mode.translatesAutoresizingMaskIntoConstraints = NO;
    [cell.contentView addSubview:mode];
    [NSLayoutConstraint activateConstraints:@[
        [mode.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor],
        [mode.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor],
        [mode.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:4],
        [mode.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-4],
    ]];
    return cell;
}

- (UITableViewCell *)tableView:(__unused UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSString *kind = [self sections][(NSUInteger)indexPath.section];
    if ([kind isEqualToString:@"mode"]) return [self modeCell];
    if ([kind isEqualToString:@"stacks"]) {
        NSDictionary *stack = _stacks[(NSUInteger)indexPath.row];
        NSMutableArray *where = [NSMutableArray arrayWithObject:RCShowPlaceTitle(stack[@"place"]) ?: @""];
        if ([stack[@"place"] isEqual:@"home"]) [where addObject:[NSString stringWithFormat:@"Page %@", stack[@"page"]]];
        if ([stack[@"size"] length]) [where addObject:[stack[@"size"] capitalizedString]];
        return [self cellWithText:[[stack[@"widgets"] valueForKey:@"title"] componentsJoinedByString:@", "] detail:[where componentsJoinedByString:@", "] chosen:stack == [self stack]];
    }
    NSDictionary *widget = [self widgets][(NSUInteger)indexPath.row], *slot = [self slotOfWidget:widget];
    BOOL chosen = [self isChosen:widget];
    if (!slot) return [self cellWithText:widget[@"title"] detail:nil chosen:chosen];
    RCWidgetStripCell *cell = [[RCWidgetStripCell alloc] init];
    cell.backgroundColor = [[RCConfigManager sharedManager] tweakColorForKey:@"blockBackground" defaultVal:0.12];
    NSUInteger size = [@[@"small", @"medium", @"large", @"thin"] indexOfObject:[self stack][@"size"] ?: @""];
    cell.detail = @"";
    cell.size = size == NSNotFound ? nil : @(size);
    [cell showSlot:slot values:[RCWidgetStore savedValues]];
    [cell setChoice:YES chosen:chosen];
    __weak typeof(self) weakSelf = self;
    cell.onTap = ^{ [weakSelf chooseWidget:widget]; };
    return cell;
}

- (void)modeChanged:(UISegmentedControl *)sender {
    _mode = sender.selectedSegmentIndex;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [self refresh]; }); // after its animation
}

- (void)chooseWidget:(NSDictionary *)widget {
    _widget = [self nameOfWidget:widget];
    [self refresh];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSString *kind = [self sections][(NSUInteger)indexPath.section];
    if ([kind isEqualToString:@"widgets"]) [self chooseWidget:[self widgets][(NSUInteger)indexPath.row]];
    if (![kind isEqualToString:@"stacks"]) return;
    _on = [self nameOfStack:_stacks[(NSUInteger)indexPath.row]];
    [self refresh];
}

@end
