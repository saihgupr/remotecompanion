#import "RCWidgetShare.h"
#import "RCWidgetStore.h"
#import "RCConfigManager.h"
#import "RCWidgetButtonTriggerViewController.h"

static NSString *const kRCWidgetFormat = @"remotecompanion-widget";
static const NSInteger kRCWidgetVersion = 1;
static const NSUInteger kRCMostActions = 500; // in one button

@implementation RCWidgetShare

#pragma mark - Sharing

+ (void)showMessage:(NSString *)title detail:(NSString *)detail from:(UIViewController *)presenter {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:detail preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [presenter presentViewController:alert animated:YES completion:nil];
}

+ (void)shareSlot:(NSInteger)slot from:(UIViewController *)presenter source:(UIView *)source {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Share Widget?" message:@"The file has the widget and the actions of its buttons. Passcodes are left out, but other private text in an action is not." preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Share" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        NSURL *file = [self fileForSlot:slot];
        if (!file) {
            [self showMessage:@"Couldn't Share" detail:@"The file could not be made." from:presenter];
            return;
        }
        UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[file] applicationActivities:nil];
        UIView *anchor = source.window ? source : presenter.view;
        share.popoverPresentationController.sourceView = anchor;
        share.popoverPresentationController.sourceRect = anchor.bounds;
        [presenter presentViewController:share animated:YES completion:nil];
    }]];
    [presenter presentViewController:alert animated:YES completion:nil];
}

+ (nullable NSURL *)fileForSlot:(NSInteger)number {
    RCConfigManager *manager = [RCConfigManager sharedManager];
    NSMutableDictionary *slot = [[RCWidgetStore slotDictionaryForSlot:number inConfig:@{ @"widgets": manager.widgetsConfig ?: @{} }] mutableCopy];
    if (!slot || ![slot[@"added"] boolValue]) return nil;
    // Where it is on this device
    [slot removeObjectsForKeys:@[@"slot", @"id", @"added", @"controlCenter"]];

    slot[@"buttons"] = [self withoutPasscodes:slot[@"buttons"]];
    NSMutableDictionary *triggers = [NSMutableDictionary dictionary];
    for (NSDictionary *button in slot[@"buttons"]) {
        NSString *key = button[@"targetRef"];
        if (![self runsTrigger:button] || triggers[key]) continue;
        NSMutableDictionary *trigger = [[self cleanTrigger:[manager triggerDataForKey:key]] mutableCopy];
        // An existing trigger's name can come from its key, which isn't in the file
        if (![trigger[@"name"] length]) trigger[@"name"] = [manager displayNameForTrigger:key] ?: @"";
        triggers[key] = trigger;
    }
    NSDictionary *content = @{ @"format": kRCWidgetFormat, @"version": @(kRCWidgetVersion), @"widget": slot, @"triggers": triggers };
    if (![NSJSONSerialization isValidJSONObject:content]) return nil;
    NSData *data = [NSJSONSerialization dataWithJSONObject:content options:NSJSONWritingPrettyPrinted | NSJSONWritingSortedKeys error:NULL];

    NSCharacterSet *unsafe = [NSCharacterSet characterSetWithCharactersInString:@"/\\:?%*|\"<>\n"];
    NSString *name = [[[slot[@"title"] componentsSeparatedByCharactersInSet:unsafe] componentsJoinedByString:@" "] stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@" ."]];
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:[(name.length ? name : @"Widget") stringByAppendingString:@" - RC Widget.json"]];
    return [data writeToFile:path options:NSDataWritingAtomic error:NULL] ? [NSURL fileURLWithPath:path] : nil;
}

#pragma mark - Reading

+ (BOOL)runsTrigger:(NSDictionary *)button {
    return [@[RCWidgetTargetTypeWidgetButton, RCWidgetTargetTypeTrigger] containsObject:button[@"targetType"]];
}

// Unlock actions with a typed passcode get the one saved on the device that runs them. Without this, one in
// a file would also replace that saved passcode, as the app moves it to the Keychain.
+ (id)withoutPasscodes:(id)value {
    if ([value isKindOfClass:[NSString class]]) {
        NSString *base = nil;
        return [RCConfigManager plainPasscodeInCommand:value base:&base] ? [base stringByAppendingString:@" saved"] : value;
    }
    if ([value isKindOfClass:[NSArray class]]) {
        NSMutableArray *list = [NSMutableArray array];
        for (id item in value) [list addObject:[self withoutPasscodes:item]];
        return list;
    }
    if ([value isKindOfClass:[NSDictionary class]]) {
        NSMutableDictionary *copy = [NSMutableDictionary dictionary];
        for (id key in value) copy[key] = [self withoutPasscodes:value[key]];
        return copy;
    }
    return value;
}

// Actions such as Widget Icon and Color name a button by its id, and an added button has a new one
+ (id)value:(id)value withButtonIds:(NSDictionary<NSString *, NSString *> *)ids {
    if ([value isKindOfClass:[NSString class]]) {
        NSString *text = value;
        for (NSString *old in ids) {
            // Whole, and only one RC made: another could be part of any text
            if (![old hasPrefix:@"btn-"] || ![text containsString:old]) continue;
            NSString *whole = [NSString stringWithFormat:@"(?<![\\w-])%@(?![\\w-])", [NSRegularExpression escapedPatternForString:old]];
            text = [text stringByReplacingOccurrencesOfString:whole withString:ids[old] options:NSRegularExpressionSearch range:NSMakeRange(0, text.length)];
        }
        return text;
    }
    if ([value isKindOfClass:[NSArray class]]) {
        NSMutableArray *list = [NSMutableArray array];
        for (id item in value) [list addObject:[self value:item withButtonIds:ids]];
        return list;
    }
    if ([value isKindOfClass:[NSDictionary class]]) {
        NSMutableDictionary *copy = [NSMutableDictionary dictionary];
        for (id key in value) copy[key] = [self value:value[key] withButtonIds:ids];
        return copy;
    }
    return value;
}

// Its actions and how it looks and feels, without what belongs to one device
+ (NSDictionary *)cleanTrigger:(id)raw {
    NSDictionary *trigger = [raw isKindOfClass:[NSDictionary class]] ? raw : @{};
    NSMutableDictionary *clean = [NSMutableDictionary dictionary];
    for (NSString *key in @[@"name", @"customName", @"icon", @"tint", @"hapticPattern"]) {
        NSString *text = trigger[key];
        if ([text isKindOfClass:[NSString class]] && text.length && text.length <= 120) clean[key] = text;
    }
    for (NSString *key in @[@"widgetAction", @"haptics"]) {
        if ([trigger[key] isKindOfClass:[NSNumber class]]) clean[key] = [trigger[key] boolValue] ? @YES : @NO;
    }
    NSMutableArray *actions = [NSMutableArray array];
    for (id action in [trigger[@"actions"] isKindOfClass:[NSArray class]] ? trigger[@"actions"] : @[]) {
        if ([action isKindOfClass:[NSString class]] ? [action length] > 0 : [action isKindOfClass:[NSDictionary class]]) [actions addObject:[self withoutPasscodes:action]];
        if (actions.count == kRCMostActions) break;
    }
    clean[@"actions"] = actions;
    return clean;
}

+ (nullable NSDictionary *)contentOfData:(NSData *)data {
    NSDictionary *content = data.length ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
    return [content isKindOfClass:[NSDictionary class]] && [content[@"format"] isEqual:kRCWidgetFormat] ? content : nil;
}

+ (BOOL)isWidgetData:(NSData *)data { return [self contentOfData:data] != nil; }

+ (nullable NSDictionary<NSString *, id> *)widgetInData:(NSData *)data error:(NSError **)error {
    NSDictionary *content = [self contentOfData:data];
    NSString *problem = nil;
    if (!content || ![content[@"widget"] isKindOfClass:[NSDictionary class]]) problem = @"The file isn't a widget.";
    else if (![content[@"version"] isKindOfClass:[NSNumber class]] || [content[@"version"] integerValue] > kRCWidgetVersion) problem = @"The file is from a newer version of RemoteCompanion.";
    if (problem) {
        if (error) *error = [NSError errorWithDomain:@"RCWidgetShare" code:1 userInfo:@{ NSLocalizedDescriptionKey: problem }];
        return nil;
    }

    // The store keeps only what it knows, as for a widget in the settings
    NSMutableDictionary *raw = [self withoutPasscodes:content[@"widget"]];
    raw[@"slot"] = @1;
    raw[@"added"] = @YES;
    [raw removeObjectForKey:@"controlCenter"];
    NSMutableDictionary *slot = [RCWidgetStore normalizedWidgetsConfig:@{ @"slots": @[raw] }][@"slots"][0];
    NSDictionary *all = [content[@"triggers"] isKindOfClass:[NSDictionary class]] ? content[@"triggers"] : @{};
    NSMutableDictionary *triggers = [NSMutableDictionary dictionary];
    NSMutableDictionary<NSString *, NSString *> *ids = [NSMutableDictionary dictionary];
    for (NSMutableDictionary *button in slot[@"buttons"]) {
        NSString *new = [RCWidgetStore newButtonId];
        ids[button[@"id"]] = new;
        button[@"id"] = new;
        if ([self runsTrigger:button]) triggers[button[@"targetRef"]] = [self cleanTrigger:all[button[@"targetRef"]]];
    }
    return @{ @"slot": slot, @"triggers": [self value:triggers withButtonIds:ids] };
}

+ (NSDictionary<NSString *, id> *)slotOfWidget:(NSDictionary<NSString *, id> *)widget { return widget[@"slot"]; }

+ (NSArray *)actionsOfButton:(NSDictionary<NSString *, id> *)button inWidget:(NSDictionary<NSString *, id> *)widget {
    return [self runsTrigger:button] ? widget[@"triggers"][button[@"targetRef"]][@"actions"] ?: @[] : @[];
}

#pragma mark - Adding

+ (NSInteger)addWidget:(NSDictionary<NSString *, id> *)widget {
    RCConfigManager *manager = [RCConfigManager sharedManager];
    NSMutableDictionary *widgets = [RCWidgetStore normalizedWidgetsConfig:manager.widgetsConfig];
    NSInteger number = [RCWidgetStore addSlotToWidgets:widgets];
    if (!number) return 0;

    // A trigger can have the same name here and do something else, so each gets a new one
    NSMutableDictionary<NSString *, NSString *> *keys = [NSMutableDictionary dictionary];
    NSMutableArray *buttons = [NSMutableArray array];
    for (NSDictionary *button in widget[@"slot"][@"buttons"]) {
        NSMutableDictionary *mine = [button mutableCopy];
        if ([self runsTrigger:button]) {
            NSString *old = button[@"targetRef"];
            if (!keys[old]) {
                NSMutableDictionary *trigger = [widget[@"triggers"][old] mutableCopy] ?: [@{ @"actions": @[] } mutableCopy];
                trigger[@"enabled"] = @YES;
                NSString *key = [RCWidgetButtonTriggerViewController nextTriggerKey];
                [manager updateTrigger:key withData:trigger];
                keys[old] = key;
            }
            mine[@"targetType"] = RCWidgetTargetTypeWidgetButton;
            mine[@"targetRef"] = keys[old];
        }
        [buttons addObject:mine];
    }
    for (NSMutableDictionary *slot in widgets[@"slots"]) {
        if ([slot[@"slot"] integerValue] != number) continue;
        NSString *identifier = slot[@"id"];
        [slot addEntriesFromDictionary:widget[@"slot"]];
        [slot addEntriesFromDictionary:@{ @"slot": @(number), @"id": identifier, @"added": @YES, @"buttons": buttons }];
    }
    manager.widgetsConfig = widgets;
    return number;
}

@end

#pragma mark - Import screen

@implementation RCWidgetImportViewController {
    NSDictionary<NSString *, id> *_widget;
    NSArray<NSDictionary *> *_buttons;
    void (^_added)(NSInteger);
}

- (instancetype)initWithWidget:(NSDictionary<NSString *, id> *)widget added:(void (^)(NSInteger))added {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) {
        _widget = widget;
        _buttons = [RCWidgetShare slotOfWidget:widget][@"buttons"];
        _added = [added copy];
        NSString *title = [RCWidgetShare slotOfWidget:widget][@"title"];
        self.title = title.length ? title : @"Widget";
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(cancel)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Import" style:UIBarButtonItemStyleDone target:self action:@selector(import)];
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 52.0;
}

- (void)cancel { [self dismissViewControllerAnimated:YES completion:nil]; }

- (void)import {
    self.navigationItem.rightBarButtonItem.enabled = NO; // tapped twice
    NSInteger slot = [RCWidgetShare addWidget:_widget];
    void (^added)(NSInteger) = _added;
    [self.presentingViewController dismissViewControllerAnimated:YES completion:^{ added(slot); }];
}

// What a button does, one row each: its value, then its actions
- (NSArray *)rowsOfButton:(NSDictionary *)button {
    NSMutableArray *rows = [NSMutableArray array];
    if ([button[@"value"] length]) [rows addObject:@{ @"name": @"Shows a Value", @"icon": @"textformat.123", @"detail": button[@"value"] }];
    if ([button[@"targetType"] isEqual:RCWidgetTargetTypeAssistant]) [rows addObject:@{ @"name": @"RC Assistant", @"icon": @"sparkles", @"detail": @"" }];
    if ([button[@"targetType"] isEqual:RCWidgetTargetTypeRoutine]) [rows addObject:@{ @"name": @"RC Assistant", @"icon": @"sparkles", @"detail": button[@"targetRef"] }];
    RCConfigManager *manager = [RCConfigManager sharedManager];
    for (id action in [RCWidgetShare actionsOfButton:button inWidget:_widget]) {
        [rows addObject:@{ @"name": [manager nameForCommand:action truncate:NO] ?: @"Action", @"icon": [manager iconForCommand:action] ?: @"", @"detail": [self textOfAction:action] }];
    }
    if (!rows.count) [rows addObject:@{ @"name": @"No Actions", @"icon": @"", @"detail": @"" }];
    return rows;
}

// All of it: a name can leave out what matters
- (NSString *)textOfAction:(id)action {
    if ([action isKindOfClass:[NSString class]]) return action;
    if (![NSJSONSerialization isValidJSONObject:action]) return @"";
    NSData *data = [NSJSONSerialization dataWithJSONObject:action options:NSJSONWritingSortedKeys | NSJSONWritingWithoutEscapingSlashes error:NULL];
    return data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : @"";
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return MAX(1, (NSInteger)_buttons.count); }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return _buttons.count ? (NSInteger)[self rowsOfButton:_buttons[(NSUInteger)section]].count : 0;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return _buttons.count ? _buttons[(NSUInteger)section][@"label"] : @"No Buttons";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return section == [self numberOfSectionsInTableView:tableView] - 1 ? @"These actions run on this device when a button is tapped, and values are read on their own. Import only what you trust." : nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"action"] ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"action"];
    NSDictionary *row = [self rowsOfButton:_buttons[(NSUInteger)indexPath.section]][(NSUInteger)indexPath.row];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    cell.textLabel.text = row[@"name"];
    cell.textLabel.numberOfLines = 0;
    cell.detailTextLabel.text = row[@"detail"];
    cell.detailTextLabel.numberOfLines = 0;
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    cell.imageView.image = [row[@"icon"] length] ? [UIImage systemImageNamed:row[@"icon"]] ?: [UIImage systemImageNamed:@"bolt.fill"] : nil;
    return cell;
}

@end
