#import "RCWidgetLookViewController.h"
#import "RCConfigManager.h"
#import "RCSymbolPickerViewController.h"
#import "RCWidgetEditorViewController.h"
#import "RCWidgetStore.h"
#import "RCColorPicker.h"

static UIColor *RCWidgetLookBackground(void) {
    RCConfigManager *cm = [RCConfigManager sharedManager];
    return [cm tweakColorForKey:@"actionPickerBackground" defaultVal:[cm tweakValueForKey:@"mainBackground" defaultVal:0.09]];
}

static UITableViewCell *RCWidgetLookCell(NSString *text, NSString *detail) {
    RCConfigManager *cm = [RCConfigManager sharedManager];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    cell.backgroundColor = [cm tweakColorForKey:@"blockBackground" defaultVal:0.12];
    UIView *selected = [[UIView alloc] init];
    selected.backgroundColor = [cm tweakColorForKey:@"selectionHighlight" defaultVal:0.15];
    cell.selectedBackgroundView = selected;
    cell.textLabel.text = text;
    cell.textLabel.textColor = [UIColor labelColor];
    cell.detailTextLabel.text = detail;
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    return cell;
}

static NSArray<NSDictionary *> *RCWidgetLookSlots(void) {
    NSMutableArray *slots = [NSMutableArray array];
    for (NSDictionary *slot in [RCWidgetStore addedSlotsInWidgets:[RCConfigManager sharedManager].widgetsConfig]) {
        if ([slot[@"buttons"] count]) [slots addObject:slot];
    }
    return slots;
}

// As the command finds it: by its id or its name
static NSDictionary *RCWidgetLookButton(NSString *name) {
    for (NSDictionary *slot in RCWidgetLookSlots()) {
        for (NSDictionary *button in slot[@"buttons"]) {
            if ([button[@"id"] isEqualToString:name] || [button[@"label"] caseInsensitiveCompare:name] == NSOrderedSame) return button;
        }
    }
    return nil;
}

// "button", and "icon" and "tint" when it sets them; nil for other commands
static NSDictionary *RCWidgetLookParts(NSString *command) {
    NSRegularExpression *form = [NSRegularExpression regularExpressionWithPattern:@"^widget (icon|color|reset) +(?:\"([^\"]+)\"|(\\S+))(?: +(\\S+))?(?: +(\\S+))? *$" options:NSRegularExpressionCaseInsensitive error:nil];
    NSTextCheckingResult *match = command ? [form firstMatchInString:command options:0 range:NSMakeRange(0, command.length)] : nil;
    if (!match) return nil;
    NSString *(^part)(NSUInteger) = ^NSString *(NSUInteger i) {
        NSRange range = [match rangeAtIndex:i];
        return range.location == NSNotFound ? nil : [command substringWithRange:range];
    };
    NSString *verb = part(1).lowercaseString, *first = part(4), *second = part(5);
    NSMutableDictionary *parts = [@{ @"button": part(2) ?: part(3) } mutableCopy];
    if ([verb isEqualToString:@"reset"]) return first ? nil : parts;
    if (!first) return nil;
    if ([verb isEqualToString:@"color"]) {
        if (second) return nil;
        parts[@"tint"] = first.lowercaseString;
        return parts;
    }
    parts[@"icon"] = first;
    if (second) parts[@"tint"] = second.lowercaseString;
    return parts;
}

#pragma mark - Choosing the button

@interface RCWidgetLookButtonPicker : UITableViewController
@property (nonatomic, copy) NSArray<NSDictionary *> *slots;
@property (nonatomic, copy) NSString *chosenId;
@property (nonatomic, copy) void (^onPick)(NSDictionary *button);
@end

@implementation RCWidgetLookButtonPicker

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Widget Button";
    self.slots = RCWidgetLookSlots();
    self.view.backgroundColor = RCWidgetLookBackground();
    self.tableView.separatorColor = [[RCConfigManager sharedManager] tweakColorForKey:@"separators" defaultVal:0.30];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return (NSInteger)self.slots.count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)[self.slots[(NSUInteger)section][@"buttons"] count];
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    NSDictionary *slot = self.slots[(NSUInteger)section];
    NSString *title = [slot[@"title"] description];
    return title.length ? title : [RCWidgetStore defaultTitleForSlot:[slot[@"slot"] integerValue]];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *button = self.slots[(NSUInteger)indexPath.section][@"buttons"][(NSUInteger)indexPath.row];
    UITableViewCell *cell = RCWidgetLookCell(button[@"label"], nil);
    cell.imageView.image = [UIImage systemImageNamed:button[@"icon"]] ?: [UIImage systemImageNamed:@"bolt.fill"];
    cell.imageView.tintColor = [RCWidgetStore uiColorForTintName:button[@"tint"]];
    if ([button[@"id"] isEqualToString:self.chosenId]) cell.accessoryType = UITableViewCellAccessoryCheckmark;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    self.onPick(self.slots[(NSUInteger)indexPath.section][@"buttons"][(NSUInteger)indexPath.row]);
    [self.navigationController popViewControllerAnimated:YES];
}

@end

#pragma mark - The action

typedef NS_ENUM(NSInteger, RCWidgetLookRow) { RowButton, RowOriginal, RowIconSwitch, RowIcon, RowColorSwitch, RowColor };

@interface RCWidgetLookViewController ()
@property (nonatomic, strong) NSDictionary *button;
@property (nonatomic, copy) NSString *missingName; // the action's button, when it's gone
@property (nonatomic, assign) BOOL original, setsIcon, setsColor;
@property (nonatomic, copy) NSString *icon, *tint;
@end

@implementation RCWidgetLookViewController

+ (BOOL)canEditCommand:(NSString *)command {
    return [command rangeOfString:@"{"].location == NSNotFound && RCWidgetLookParts(command) != nil;
}

+ (NSString *)titleForCommand:(NSString *)command {
    NSDictionary *parts = RCWidgetLookParts(command);
    if (!parts) return nil;
    NSString *what = parts[@"icon"] && parts[@"tint"] ? @"Widget Icon and Color" : parts[@"icon"] ? @"Widget Icon" : parts[@"tint"] ? @"Widget Color" : @"Reset Widget Button";
    return [NSString stringWithFormat:@"%@: %@", what, RCWidgetLookButton(parts[@"button"])[@"label"] ?: parts[@"button"]];
}

- (instancetype)initWithCommand:(NSString *)command {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (!self) return nil;
    self.title = @"Widget Icon and Color";
    NSDictionary *parts = RCWidgetLookParts(command);
    _setsIcon = !parts || parts[@"icon"];
    _setsColor = !parts || parts[@"tint"];
    _original = !_setsIcon && !_setsColor;
    if (_original) _setsIcon = _setsColor = YES; // what's shown when Original Look is turned off
    _icon = parts[@"icon"];
    _tint = parts[@"tint"];
    if (parts) {
        NSDictionary *button = RCWidgetLookButton(parts[@"button"]);
        if (button) [self useButton:button];
        else _missingName = parts[@"button"];
    } else {
        NSArray *slots = RCWidgetLookSlots();
        if (slots.count == 1 && [slots[0][@"buttons"] count] == 1) [self useButton:slots[0][@"buttons"][0]];
    }
    return self;
}

// A look that isn't chosen yet starts as the button's own
- (void)useButton:(NSDictionary *)button {
    self.button = button;
    self.missingName = nil;
    if (!self.icon) self.icon = [UIImage systemImageNamed:button[@"icon"]] ? button[@"icon"] : @"star.fill";
    if (!self.tint) self.tint = button[@"tint"];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.view.backgroundColor = RCWidgetLookBackground();
    self.tableView.separatorColor = [[RCConfigManager sharedManager] tweakColorForKey:@"separators" defaultVal:0.30];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemSave target:self action:@selector(save)];
    if (self.navigationController.viewControllers.firstObject == self) {
        self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(cancel)];
    }
    [self refresh];
}

- (void)refresh {
    self.navigationItem.rightBarButtonItem.enabled = self.button && (self.original || self.setsIcon || self.setsColor);
    [self.tableView reloadData];
}

- (void)cancel {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)save {
    NSString *name = self.button[@"id"]; // stays the same when the button is renamed
    if ([name containsString:@" "]) name = [NSString stringWithFormat:@"\"%@\"", name];
    NSString *command;
    if (self.original) command = [@"widget reset " stringByAppendingString:name];
    else if (!self.setsIcon) command = [NSString stringWithFormat:@"widget color %@ %@", name, self.tint];
    else command = [NSString stringWithFormat:@"widget icon %@ %@%@", name, self.icon, self.setsColor ? [@" " stringByAppendingString:self.tint] : @""];
    if (self.onSave) self.onSave(command);
}

- (NSArray<NSArray<NSNumber *> *> *)rows {
    if (!self.button) return @[@[@(RowButton)]];
    if (self.original) return @[@[@(RowButton)], @[@(RowOriginal)]];
    return @[@[@(RowButton)], @[@(RowOriginal)],
             self.setsIcon ? @[@(RowIconSwitch), @(RowIcon)] : @[@(RowIconSwitch)],
             self.setsColor ? @[@(RowColorSwitch), @(RowColor)] : @[@(RowColorSwitch)]];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return (NSInteger)[self rows].count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)[self rows][(NSUInteger)section].count;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0 && !RCWidgetLookSlots().count) return @"Add a button to a widget in Settings > Widgets first.";
    return section == 1 ? @"Returns to the icon and color in the widget's settings." : nil;
}

- (UITableViewCell *)switchCell:(NSString *)text row:(RCWidgetLookRow)row on:(BOOL)on {
    UITableViewCell *cell = RCWidgetLookCell(text, nil);
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    UISwitch *control = [[UISwitch alloc] init];
    control.on = on;
    control.tag = row;
    control.accessibilityLabel = text;
    [control addTarget:self action:@selector(switched:) forControlEvents:UIControlEventValueChanged];
    cell.accessoryView = control;
    return cell;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    switch ((RCWidgetLookRow)[self rows][(NSUInteger)indexPath.section][(NSUInteger)indexPath.row].integerValue) {
        case RowButton: {
            UITableViewCell *cell = RCWidgetLookCell(@"Button", self.button[@"label"] ?: (self.missingName ? @"Not Found" : @"Choose"));
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
            return cell;
        }
        case RowOriginal: return [self switchCell:@"Original Look" row:RowOriginal on:self.original];
        case RowIconSwitch: return [self switchCell:@"Change Icon" row:RowIconSwitch on:self.setsIcon];
        case RowColorSwitch: return [self switchCell:@"Change Color" row:RowColorSwitch on:self.setsColor];
        case RowIcon: {
            UITableViewCell *cell = RCWidgetLookCell(@"Icon", nil);
            UIImageView *symbol = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:self.icon] ?: [UIImage systemImageNamed:@"questionmark"]];
            symbol.tintColor = [RCWidgetStore uiColorForTintName:self.setsColor ? self.tint : self.button[@"tint"]];
            symbol.contentMode = UIViewContentModeScaleAspectFit;
            symbol.frame = CGRectMake(0, 0, 26, 24);
            cell.accessoryView = symbol;
            return cell;
        }
        case RowColor: {
            UITableViewCell *cell = RCWidgetLookCell(nil, nil);
            cell.selectionStyle = UITableViewCellSelectionStyleNone;
            [RCWidgetEditorViewController addColorGridToCell:cell tint:self.tint target:self action:@selector(colorTapped:)];
            return cell;
        }
    }
    return RCWidgetLookCell(nil, nil);
}

- (void)switched:(UISwitch *)sender {
    if (sender.tag == RowOriginal) self.original = sender.on;
    else if (sender.tag == RowIconSwitch) self.setsIcon = sender.on;
    else self.setsColor = sender.on;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [self refresh]; }); // after its animation
}

- (void)colorTapped:(UIButton *)sender {
    if (sender.tag == (NSInteger)[RCWidgetStore availableTintNames].count) {
        __weak typeof(self) weakSelf = self;
        [RCColorPicker showFrom:self source:sender color:[RCWidgetStore uiColorForTintName:self.tint] changed:^(NSString *tint) {
            weakSelf.tint = tint;
        } settled:^{ [weakSelf refresh]; }];
        return;
    }
    self.tint = [RCWidgetStore availableTintNames][(NSUInteger)sender.tag];
    [[[UISelectionFeedbackGenerator alloc] init] selectionChanged];
    [self refresh];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSInteger row = [self rows][(NSUInteger)indexPath.section][(NSUInteger)indexPath.row].integerValue;
    __weak typeof(self) weakSelf = self;
    if (row == RowButton) {
        RCWidgetLookButtonPicker *picker = [[RCWidgetLookButtonPicker alloc] initWithStyle:UITableViewStyleInsetGrouped];
        picker.chosenId = self.button[@"id"];
        picker.onPick = ^(NSDictionary *button) {
            [weakSelf useButton:button];
            [weakSelf refresh];
        };
        [self.navigationController pushViewController:picker animated:YES];
    } else if (row == RowIcon) {
        RCSymbolPickerViewController *picker = [[RCSymbolPickerViewController alloc] initWithSelectedSymbol:self.icon allowsNone:NO];
        picker.onPick = ^(NSString *name) {
            if (name.length) weakSelf.icon = name;
            [weakSelf refresh];
        };
        [self.navigationController pushViewController:picker animated:YES];
    }
}

@end
