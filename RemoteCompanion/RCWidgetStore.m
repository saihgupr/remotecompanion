#import "RCWidgetStore.h"
#import "RCHapticPattern.h"
#import "RCTriggerCatalog.h"
#import <sys/sysctl.h>
#import <signal.h>
#import <spawn.h>
#import <sys/wait.h>
#import <dlfcn.h>
#import <notify.h>
#import <objc/message.h>
#import <sys/stat.h>

NSString *const RCWidgetAppGroupID = @"group.com.saihgupr.remotecompanion";
NSString *const RCWidgetExtensionBundleID = @"com.saihgupr.remotecompanion.widget";
NSString *const RCWidgetSnapshotFileName = @"rc_widgets.json";
NSString *const RCWidgetReloadDarwinNotification = @"com.saihgupr.remotecompanion.widgets.reload";
NSString *const RCWidgetRemovedDarwinNotification = @"com.saihgupr.remotecompanion.widgets.removed";
NSString *const RCWidgetButtonKeyPrefix = @"trigger_widget_button_";

NSString *const RCWidgetKindAssistant = @"com.saihgupr.remotecompanion.widget.assistant";
NSString *const RCWidgetKindButtonsPrefix = @"com.saihgupr.remotecompanion.widget.buttons.";

const NSInteger RCWidgetSlotCount = 20; // as many as RemoteCompanionWidget declares
const NSInteger RCWidgetMaxButtons = 36;
const NSInteger RCWidgetSizeCount = 4;
const NSInteger RCWidgetSizeRow = 3;

NSString *const RCWidgetTargetTypeWidgetButton = @"widget_button";
NSString *const RCWidgetTargetTypeTrigger = @"trigger";
NSString *const RCWidgetTargetTypeRoutine = @"routine";
NSString *const RCWidgetTargetTypeAssistant = @"assistant";
NSString *const RCWidgetTargetTypeValue = @"value";
NSString *const RCWidgetIconStyleCorner = @"corner";
const NSInteger RCWidgetLeastIconScale = 50;
const NSInteger RCWidgetMostIconScale = 400;
NSString *const RCWidgetIconStyleNone = @"none";
NSString *const RCWidgetValuesDarwinNotification = @"com.saihgupr.remotecompanion.widgets.values";

NSString *const RCWidgetTileStyleNeutral = @"neutral";
NSString *const RCWidgetTileStyleBadge = @"badge";
NSString *const RCWidgetTileStylePlain = @"plain";

static NSString *const kRCAppGroupsRoot = @"/var/mobile/Containers/Shared/AppGroup";

@implementation RCWidgetStore

+ (nullable NSURL *)sharedContainerURL {
    static NSURL *cachedURL = nil;
    static NSObject *cacheLock = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        cacheLock = [NSObject new];
    });

    @synchronized (cacheLock) {
        if (cachedURL && [[NSFileManager defaultManager] fileExistsAtPath:cachedURL.path]) {
            return cachedURL;
        }
        NSFileManager *fm = [NSFileManager defaultManager];
        NSURL *url = [fm containerURLForSecurityApplicationGroupIdentifier:RCWidgetAppGroupID];
        if (url && [fm fileExistsAtPath:url.path]) {
            cachedURL = url;
            return cachedURL;
        }

        // SpringBoard does not carry our App Group entitlement; locate the container by metadata.
        NSArray<NSString *> *entries = [fm contentsOfDirectoryAtPath:kRCAppGroupsRoot error:nil];
        for (NSString *entry in entries) {
            if (entry.length < 10) continue;
            NSString *dir = [kRCAppGroupsRoot stringByAppendingPathComponent:entry];
            NSString *metaPath = [dir stringByAppendingPathComponent:@".com.apple.mobile_container_manager.metadata.plist"];
            NSDictionary *meta = [NSDictionary dictionaryWithContentsOfFile:metaPath];
            NSString *identifier = [meta[@"MCMMetadataIdentifier"] isKindOfClass:[NSString class]] ? meta[@"MCMMetadataIdentifier"] : nil;
            if ([identifier isEqualToString:RCWidgetAppGroupID]) {
                cachedURL = [NSURL fileURLWithPath:dir isDirectory:YES];
                return cachedURL;
            }
        }
        return nil;
    }
}

+ (NSInteger)mostRowsForSize:(NSInteger)size { return size == RCWidgetSizeRow ? 1 : (size == 2 ? 6 : 3); }
+ (NSInteger)mostColumnsForSize:(NSInteger)size { return size == 0 ? 3 : 6; }

// A number for each size. Anything unusable falls back to the default.
+ (NSArray<NSNumber *> *)sizesFrom:(id)raw defaults:(NSArray<NSNumber *> *)defaults columns:(BOOL)columns {
    NSArray *given = [raw isKindOfClass:[NSArray class]] ? raw : nil;
    NSMutableArray<NSNumber *> *sizes = [NSMutableArray array];
    for (NSInteger size = 0; size < RCWidgetSizeCount; size++) {
        id value = (NSInteger)given.count > size ? given[(NSUInteger)size] : nil;
        NSInteger number = [value respondsToSelector:@selector(integerValue)] ? [value integerValue] : 0;
        NSInteger most = columns ? [self mostColumnsForSize:size] : [self mostRowsForSize:size];
        [sizes addObject:number > 0 ? @(MIN(number, most)) : defaults[(NSUInteger)size]];
    }
    return sizes;
}

+ (NSInteger)columnsInSlot:(NSDictionary *)slot size:(NSInteger)size {
    return [[self sizesFrom:slot[@"columns"] defaults:@[@2, @2, @2, @4] columns:YES][(NSUInteger)size] integerValue];
}

+ (NSInteger)rowsInSlot:(NSDictionary *)slot size:(NSInteger)size count:(NSInteger)count {
    NSInteger rows = [[self sizesFrom:slot[@"rows"] defaults:@[@0, @2, @4, @1] columns:NO][(NSUInteger)size] integerValue];
    if (rows > 0) return rows;
    if ([self hasOwnCellsInSlot:slot size:size]) return 2;
    NSInteger columns = [self columnsInSlot:slot size:size];
    return MIN(2, MAX(1, (count + columns - 1) / columns));
}

+ (NSArray<NSNumber *> *)manualFrom:(id)raw {
    NSMutableArray<NSNumber *> *manual = [NSMutableArray array];
    for (NSUInteger size = 0; size < (NSUInteger)RCWidgetSizeCount; size++) {
        id value = [raw isKindOfClass:[NSArray class]] && [raw count] > size ? raw[size] : nil;
        // A BOOL, for true or false in the snapshot: the widget doesn't take 1 or 0
        BOOL on = [value respondsToSelector:@selector(boolValue)] && [value boolValue];
        [manual addObject:@(on)];
    }
    return manual;
}

+ (BOOL)showsNameOfButton:(NSDictionary *)btn inSlot:(NSDictionary *)slot {
    return btn[@"hideName"] ? ![btn[@"hideName"] boolValue] : [slot[@"showNames"] boolValue];
}

+ (NSString *)tileStyleOfButton:(NSDictionary *)btn inSlot:(NSDictionary *)slot {
    return [self sanitizedTileStyle:btn[@"tileStyle"] ?: slot[@"tileStyle"]];
}

+ (NSArray<NSNumber *> *)iconScalesOfButton:(NSDictionary *)btn {
    id raw = btn[@"iconScale"];
    NSMutableArray<NSNumber *> *scales = [NSMutableArray array];
    for (NSUInteger size = 0; size < (NSUInteger)RCWidgetSizeCount; size++) {
        id value = [raw isKindOfClass:[NSArray class]] ? ([raw count] > size ? raw[size] : nil) : raw;
        NSInteger scale = [value respondsToSelector:@selector(integerValue)] ? [value integerValue] : 0;
        [scales addObject:@(scale > 0 ? MAX(RCWidgetLeastIconScale, MIN(RCWidgetMostIconScale, scale)) : 100)];
    }
    return scales;
}

+ (NSArray<NSNumber *> *)iconFitsOfButton:(NSDictionary *)btn {
    id raw = btn[@"iconFit"];
    if ([raw isKindOfClass:[NSArray class]]) return [self manualFrom:raw];
    BOOL fit = [raw respondsToSelector:@selector(boolValue)] && [raw boolValue];
    NSMutableArray<NSNumber *> *fits = [NSMutableArray array];
    while ((NSInteger)fits.count < RCWidgetSizeCount) [fits addObject:@(fit)];
    return fits;
}

+ (NSDictionary *)button:(NSDictionary *)btn atSize:(NSInteger)size {
    if (!btn[@"iconScale"] && !btn[@"iconFit"]) return btn;
    NSMutableDictionary *sized = [btn mutableCopy];
    sized[@"iconScale"] = [self iconScalesOfButton:btn][(NSUInteger)size];
    sized[@"iconFit"] = [self iconFitsOfButton:btn][(NSUInteger)size];
    return sized;
}

// A place for each size, @[] where the button was never put anywhere. nil when that's all of them.
+ (nullable NSArray<RCWidgetCellArray *> *)placesFrom:(id)raw {
    NSMutableArray<RCWidgetCellArray *> *places = [NSMutableArray array];
    BOOL any = NO;
    for (NSUInteger size = 0; size < (NSUInteger)RCWidgetSizeCount; size++) {
        RCWidgetCell cell = RCWidgetCellFromArray([raw isKindOfClass:[NSArray class]] && [raw count] > size ? raw[size] : nil);
        [places addObject:RCWidgetCellToArray(cell)];
        any = any || cell.columns > 0;
    }
    return any ? places : nil;
}

// Columns and rows for each size, @[] where they were never set. nil when that's all of them.
+ (nullable NSArray<NSArray<NSNumber *> *> *)spansFrom:(id)raw {
    NSMutableArray<NSArray<NSNumber *> *> *spans = [NSMutableArray array];
    BOOL any = NO;
    for (NSUInteger size = 0; size < (NSUInteger)RCWidgetSizeCount; size++) {
        id span = [raw isKindOfClass:[NSArray class]] && [raw count] > size ? raw[size] : nil;
        BOOL given = [span isKindOfClass:[NSArray class]] && [span count] == 2;
        RCWidgetCell cell = RCWidgetCellFromArray(given ? @[@0, @0, span[0], span[1]] : nil);
        [spans addObject:cell.columns ? @[@(cell.columns), @(cell.rows)] : @[]];
        any = any || cell.columns > 0;
    }
    return any ? spans : nil;
}

+ (NSArray<NSNumber *> *)spanOfButton:(NSDictionary *)btn size:(NSInteger)size {
    return [self spansFrom:btn[@"spans"]][(NSUInteger)size] ?: @[];
}

// Whether the buttons are anywhere but one after the other in a single place each
+ (BOOL)hasOwnCellsInSlot:(NSDictionary *)slot size:(NSInteger)size {
    if ([self isManualSlot:slot size:size]) return YES;
    NSArray<NSDictionary *> *buttons = [slot[@"buttons"] isKindOfClass:[NSArray class]] ? slot[@"buttons"] : @[];
    for (NSDictionary *button in buttons) {
        NSArray<NSNumber *> *span = [self spanOfButton:button size:size];
        if (span.count && (span[0].integerValue > 1 || span[1].integerValue > 1)) return YES;
    }
    return NO;
}

+ (BOOL)isManualSlot:(NSDictionary *)slot size:(NSInteger)size {
    return [[self manualFrom:slot[@"manual"]][(NSUInteger)size] boolValue];
}

+ (NSArray<RCWidgetCellArray *> *)cellsInSlot:(NSDictionary *)slot size:(NSInteger)size {
    NSArray<NSDictionary *> *buttons = [slot[@"buttons"] isKindOfClass:[NSArray class]] ? slot[@"buttons"] : @[];
    NSInteger columns = [self columnsInSlot:slot size:size], rows = [self rowsInSlot:slot size:size count:RCWidgetMaxButtons];
    NSMutableArray *places = [NSMutableArray array];
    if (![self isManualSlot:slot size:size]) {
        for (NSDictionary *button in buttons) [places addObject:[self spanOfButton:button size:size]];
        return RCWidgetCellsForSpans(places, columns, rows);
    }
    for (NSDictionary *button in buttons) [places addObject:[self placesFrom:button[@"places"]][(NSUInteger)size] ?: @[]];
    return RCWidgetCellsForPlaces(places, columns, rows);
}

+ (NSInteger)shownInSlot:(NSDictionary *)slot size:(NSInteger)size {
    NSInteger shown = 0;
    for (NSArray *cell in [self cellsInSlot:slot size:size]) shown += cell.count > 0;
    return shown;
}

+ (BOOL)hasRoomInSlot:(NSDictionary *)slot size:(NSInteger)size {
    return RCWidgetFreeCells([self cellsInSlot:slot size:size], [self columnsInSlot:slot size:size], [self rowsInSlot:slot size:size count:RCWidgetMaxButtons]).count > 0;
}

+ (nullable NSString *)snapshotFilePath {
    NSURL *container = [self sharedContainerURL];
    if (!container) return nil;
    return [container.path stringByAppendingPathComponent:RCWidgetSnapshotFileName];
}

+ (NSString *)valuesFilePath {
    return [[[self snapshotFilePath] stringByDeletingLastPathComponent] stringByAppendingPathComponent:@"rc_widget_values.json"];
}

+ (NSString *)looksFilePath {
    return [[[self snapshotFilePath] stringByDeletingLastPathComponent] stringByAppendingPathComponent:@"rc_widget_looks.json"];
}

+ (NSDictionary<NSString *, NSDictionary<NSString *, NSString *> *> *)savedLooks {
    NSData *data = [NSData dataWithContentsOfFile:[self looksFilePath] ?: @""];
    id looks = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    return [looks isKindOfClass:[NSDictionary class]] ? looks : @{};
}

+ (BOOL)saveLooks:(NSDictionary<NSString *, NSDictionary<NSString *, NSString *> *> *)looks {
    NSString *path = [self looksFilePath];
    NSData *data = [NSJSONSerialization dataWithJSONObject:looks options:NSJSONWritingSortedKeys error:nil];
    if (!path || ![data writeToFile:path atomically:YES]) return NO;
    chmod(path.fileSystemRepresentation, 0644);
    return YES;
}

+ (nullable NSDictionary<NSString *, id> *)slotNamed:(NSString *)name inSlots:(NSArray<NSDictionary<NSString *, id> *> *)slots {
    for (NSDictionary *slot in slots) if ([[slot[@"slot"] description] isEqualToString:name]) return slot;
    for (NSDictionary *slot in slots) {
        NSString *title = [slot[@"title"] length] ? slot[@"title"] : [self defaultTitleForSlot:[slot[@"slot"] integerValue]];
        if ([title caseInsensitiveCompare:name] == NSOrderedSame) return slot;
    }
    return nil;
}

+ (NSString *)controlCenterShownFilePath {
    return [[[self snapshotFilePath] stringByDeletingLastPathComponent] stringByAppendingPathComponent:@"rc_widget_shown_cc.json"];
}

+ (NSDictionary<NSString *, NSNumber *> *)savedControlCenterShown {
    NSData *data = [NSData dataWithContentsOfFile:[self controlCenterShownFilePath] ?: @""];
    id shown = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    return [shown isKindOfClass:[NSDictionary class]] ? shown : @{};
}

+ (BOOL)saveControlCenterShown:(NSDictionary<NSString *, NSNumber *> *)shown {
    NSString *path = [self controlCenterShownFilePath];
    NSData *data = [NSJSONSerialization dataWithJSONObject:shown options:NSJSONWritingSortedKeys error:nil];
    return path && [data writeToFile:path atomically:YES];
}

+ (NSArray<NSNumber *> *)controlCenterStackOfSlot:(nullable NSDictionary *)slot inConfig:(nullable NSDictionary *)config {
    NSNumber *own = @([slot[@"slot"] integerValue]);
    NSArray *added = [[self addedSlotsInWidgets:[self normalizedWidgetsConfig:config[@"widgets"]]] valueForKey:@"slot"];
    NSMutableArray *stack = [NSMutableArray array];
    for (NSNumber *number in slot[@"controlCenterStack"]) if ([number isEqual:own] || [added containsObject:number]) [stack addObject:number];
    if (![stack containsObject:own]) [stack insertObject:own atIndex:0];
    return stack;
}

+ (NSDictionary<NSString *, NSString *> *)savedValues {
    NSData *data = [NSData dataWithContentsOfFile:[self valuesFilePath] ?: @""];
    id values = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    return [values isKindOfClass:[NSDictionary class]] ? values : @{};
}

+ (BOOL)saveValues:(NSDictionary<NSString *, NSString *> *)values {
    NSString *path = [self valuesFilePath];
    if (!path || [[self savedValues] isEqualToDictionary:values]) return NO;
    NSData *data = [NSJSONSerialization dataWithJSONObject:values options:NSJSONWritingSortedKeys error:nil];
    if (![data writeToFile:path atomically:YES]) return NO;
    chmod(path.fileSystemRepresentation, 0644);
    return YES;
}

+ (NSDictionary<NSString *, id> *)slot:(NSDictionary<NSString *, id> *)slot withValues:(NSDictionary<NSString *, NSString *> *)values {
    if (!slot) return nil;
    NSMutableDictionary *filled = [slot mutableCopy];
    NSMutableArray *buttons = [NSMutableArray array];
    NSDictionary *looks = [self savedLooks];
    for (NSDictionary *button in slot[@"buttons"]) {
        NSMutableDictionary *shown = [button mutableCopy];
        if ([button[@"value"] length]) shown[@"valueText"] = values[button[@"id"]] ?: @"…";
        NSDictionary *look = looks[button[@"id"]];
        if ([look isKindOfClass:[NSDictionary class]]) {
            if ([look[@"icon"] length] && [look[@"iconFor"] isEqual:button[@"icon"]]) shown[@"icon"] = look[@"icon"];
            if ([look[@"tint"] length] && [look[@"tintFor"] isEqual:button[@"tint"]]) shown[@"tint"] = look[@"tint"];
        }
        [buttons addObject:shown];
    }
    filled[@"buttons"] = buttons;
    return filled;
}

+ (NSString *)widgetKindForSlot:(NSInteger)slot {
    NSInteger clamped = MAX(1, MIN(RCWidgetSlotCount, slot));
    return [NSString stringWithFormat:@"%@%ld", RCWidgetKindButtonsPrefix, (long)clamped];
}

+ (NSArray<NSString *> *)allWidgetKinds {
    NSMutableArray<NSString *> *kinds = [NSMutableArray arrayWithObject:RCWidgetKindAssistant];
    for (NSInteger slot = 1; slot <= RCWidgetSlotCount; slot++) {
        [kinds addObject:[self widgetKindForSlot:slot]];
    }
    return [kinds copy];
}

+ (NSArray<NSString *> *)availableTintNames {
    return @[@"blue", @"indigo", @"purple", @"pink", @"red", @"orange", @"yellow", @"green", @"mint", @"teal", @"cyan", @"gray"];
}

+ (nullable NSString *)tintFrom:(id)raw {
    if (![raw isKindOfClass:[NSString class]]) return nil;
    NSString *lower = [(NSString *)raw lowercaseString];
    if ([[self availableTintNames] containsObject:lower]) return lower;
    BOOL hex = [lower rangeOfString:@"^#[0-9a-f]{6}$" options:NSRegularExpressionSearch].location != NSNotFound;
    return hex ? lower : nil;
}

// nil for a color with a name
+ (nullable UIColor *)customColorForTint:(nullable NSString *)tint {
    NSString *key = [self tintFrom:tint];
    if (![key hasPrefix:@"#"]) return nil;
    unsigned int rgb = 0;
    [[NSScanner scannerWithString:[key substringFromIndex:1]] scanHexInt:&rgb];
    return [UIColor colorWithRed:((rgb >> 16) & 255) / 255.0 green:((rgb >> 8) & 255) / 255.0 blue:(rgb & 255) / 255.0 alpha:1.0];
}

+ (NSString *)displayNameForTintName:(nullable NSString *)tintName {
    NSString *key = [self sanitizedTintName:tintName];
    return [key hasPrefix:@"#"] ? key.uppercaseString : key.capitalizedString;
}

+ (UIColor *)uiColorForTintName:(nullable NSString *)tintName {
    UIColor *custom = [self customColorForTint:tintName];
    if (custom) return custom;
    NSString *key = tintName.lowercaseString ?: @"blue";
    if ([key isEqualToString:@"indigo"]) return [UIColor systemIndigoColor];
    if ([key isEqualToString:@"purple"]) return [UIColor systemPurpleColor];
    if ([key isEqualToString:@"pink"]) return [UIColor systemPinkColor];
    if ([key isEqualToString:@"red"]) return [UIColor systemRedColor];
    if ([key isEqualToString:@"orange"]) return [UIColor systemOrangeColor];
    if ([key isEqualToString:@"yellow"]) return [UIColor systemYellowColor];
    if ([key isEqualToString:@"green"]) return [UIColor systemGreenColor];
    if ([key isEqualToString:@"mint"]) {
        if (@available(iOS 15.0, *)) return [UIColor systemMintColor];
        return [UIColor colorWithRed:0.0 green:0.78 blue:0.75 alpha:1.0];
    }
    if ([key isEqualToString:@"teal"]) return [UIColor systemTealColor];
    if ([key isEqualToString:@"cyan"]) {
        if (@available(iOS 15.0, *)) return [UIColor systemCyanColor];
        return [UIColor colorWithRed:0.20 green:0.68 blue:0.90 alpha:1.0];
    }
    if ([key isEqualToString:@"gray"]) return [UIColor systemGrayColor];
    return [UIColor systemBlueColor];
}

+ (NSArray<NSString *> *)availableTileStyles {
    return @[RCWidgetTileStyleNeutral, RCWidgetTileStyleBadge, RCWidgetTileStylePlain];
}

+ (NSString *)sanitizedTileStyle:(nullable id)raw {
    if ([raw isKindOfClass:[NSString class]]) {
        NSString *lower = [(NSString *)raw lowercaseString];
        if ([lower isEqualToString:RCWidgetTileStyleBadge]) return RCWidgetTileStyleBadge;
        if ([lower isEqualToString:RCWidgetTileStylePlain]) return RCWidgetTileStylePlain;
    }
    return RCWidgetTileStyleNeutral;
}

+ (NSString *)displayNameForTileStyle:(nullable NSString *)style {
    NSString *key = [self sanitizedTileStyle:style];
    if ([key isEqualToString:RCWidgetTileStylePlain]) return @"Plain";
    return [key isEqualToString:RCWidgetTileStyleBadge] ? @"Badge Well" : @"Neutral Slate";
}

+ (UIColor *)glyphColorForTintName:(nullable NSString *)tintName {
    NSString *key = tintName.lowercaseString ?: @"blue";
    if ([key isEqualToString:@"yellow"]) {
        if (@available(iOS 13.0, *)) {
            return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
                return (traits.userInterfaceStyle == UIUserInterfaceStyleLight)
                    ? [UIColor colorWithRed:0.78 green:0.59 blue:0.0 alpha:1.0]
                    : [UIColor systemYellowColor];
            }];
        }
        return [UIColor colorWithRed:0.78 green:0.59 blue:0.0 alpha:1.0];
    }
    return [self uiColorForTintName:key];
}

+ (UIColor *)badgeGlyphColorForTintName:(nullable NSString *)tintName {
    CGFloat red, green, blue;
    if ([[self customColorForTint:tintName] getRed:&red green:&green blue:&blue alpha:NULL]) {
        return red * 0.299 + green * 0.587 + blue * 0.114 > 0.65 ? [UIColor colorWithRed:0.11 green:0.11 blue:0.12 alpha:1.0] : [UIColor whiteColor];
    }
    NSString *key = tintName.lowercaseString ?: @"blue";
    if ([key isEqualToString:@"yellow"]) {
        return [UIColor colorWithRed:0.11 green:0.11 blue:0.12 alpha:1.0];
    }
    if ([key isEqualToString:@"mint"] || [key isEqualToString:@"cyan"]) {
        if (@available(iOS 13.0, *)) {
            return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
                return (traits.userInterfaceStyle == UIUserInterfaceStyleLight)
                    ? [UIColor whiteColor]
                    : [UIColor colorWithRed:0.11 green:0.11 blue:0.12 alpha:1.0];
            }];
        }
    }
    return [UIColor whiteColor];
}

+ (NSString *)sanitizedTintName:(id)raw {
    return [self tintFrom:raw] ?: @"blue";
}

+ (NSString *)trimmedString:(id)raw maxLength:(NSUInteger)maxLen {
    if (![raw isKindOfClass:[NSString class]]) return @"";
    NSString *trimmed = [(NSString *)raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length > maxLen) trimmed = [trimmed substringToIndex:maxLen];
    return trimmed;
}

+ (NSString *)newButtonId {
    NSString *uuid = [[NSUUID UUID].UUIDString stringByReplacingOccurrencesOfString:@"-" withString:@""].lowercaseString;
    return [NSString stringWithFormat:@"btn-%@", [uuid substringToIndex:8]];
}

+ (NSMutableDictionary<NSString *, id> *)defaultAssistantSettings {
    return [@{
        @"showRoutineChips": @YES,
        @"autoSendSilenceSeconds": @(1.2),
    } mutableCopy];
}

+ (NSString *)defaultTitleForSlot:(NSInteger)slot {
    return slot == 1 ? @"RC Buttons" : [NSString stringWithFormat:@"RC Buttons %ld", (long)slot];
}

// The default titles before RC Buttons (as in RCWidgetSlot in the widget)
+ (BOOL)isFormerDefaultTitle:(NSString *)title forSlot:(NSInteger)slot {
    return [title isEqualToString:slot == 1 ? @"Quick Actions" : [NSString stringWithFormat:@"Buttons %ld", (long)slot]];
}

+ (NSMutableDictionary<NSString *, id> *)defaultSlotDictionary:(NSInteger)slot {
    NSInteger clamped = MAX(1, MIN(RCWidgetSlotCount, slot));
    return [@{
        @"slot": @(clamped),
        @"id": [NSString stringWithFormat:@"slot-%ld", (long)clamped],
        @"title": [self defaultTitleForSlot:clamped],
        @"showHeader": @YES,
        @"tileStyle": RCWidgetTileStyleNeutral,
        @"tapEffect": @YES,
        @"iconLeft": @NO,
        @"showNames": @YES,
        @"columns": @[@2, @2, @2, @4], // small, medium, large and thin
        @"rows": @[@0, @2, @4, @1],    // 0: as many as needed
        @"manual": @[@NO, @NO, @NO, @NO],
        @"controlCenter": @0, // its size as a Control Center module: 0 for none, then small, medium, large and thin
        @"controlCenterStack": @[], // the widgets in its place there, in order; empty for only itself
        @"added": @NO,
        @"buttons": [NSMutableArray array],
    } mutableCopy];
}

+ (double)normalizedAutoSendSeconds:(id)raw {
    if (![raw respondsToSelector:@selector(doubleValue)]) return 1.2;
    double val = [raw doubleValue];
    if (val <= 0.0) return 0.0; // Off (manual send / tap mic)
    return MIN(4.0, MAX(0.5, val));
}

+ (NSArray<NSNumber *> *)stackFrom:(id)raw slot:(NSInteger)slot {
    NSMutableOrderedSet<NSNumber *> *stack = [NSMutableOrderedSet orderedSet];
    for (id number in [raw isKindOfClass:[NSArray class]] ? raw : @[]) {
        NSInteger value = [number respondsToSelector:@selector(integerValue)] ? [number integerValue] : 0;
        if (value >= 1 && value <= RCWidgetSlotCount) [stack addObject:@(value)];
    }
    if (stack.count && ![stack containsObject:@(slot)]) [stack insertObject:@(slot) atIndex:0];
    return stack.count > 1 ? stack.array : @[];
}

+ (NSMutableDictionary<NSString *, id> *)normalizedWidgetsConfig:(nullable id)rawWidgets {
    NSDictionary *dict = [rawWidgets isKindOfClass:[NSDictionary class]] ? rawWidgets : nil;
    NSMutableDictionary<NSString *, id> *assistant = [self defaultAssistantSettings];
    NSDictionary *rawAssistant = [dict[@"assistant"] isKindOfClass:[NSDictionary class]] ? dict[@"assistant"] : nil;
    if (rawAssistant) {
        if ([rawAssistant[@"showRoutineChips"] respondsToSelector:@selector(boolValue)]) {
            assistant[@"showRoutineChips"] = @([rawAssistant[@"showRoutineChips"] boolValue]);
        }
        if (rawAssistant[@"autoSendSilenceSeconds"]) {
            assistant[@"autoSendSilenceSeconds"] = @([self normalizedAutoSendSeconds:rawAssistant[@"autoSendSilenceSeconds"]]);
        }
    }

    NSMutableDictionary<NSNumber *, NSDictionary *> *existingBySlot = [NSMutableDictionary dictionary];
    NSArray *rawSlots = [dict[@"slots"] isKindOfClass:[NSArray class]] ? dict[@"slots"] : nil;
    for (id item in rawSlots) {
        if (![item isKindOfClass:[NSDictionary class]]) continue;
        NSInteger slot = [item[@"slot"] respondsToSelector:@selector(integerValue)] ? [item[@"slot"] integerValue] : 0;
        if (slot < 1 || slot > RCWidgetSlotCount) continue;
        existingBySlot[@(slot)] = item;
    }

    NSMutableArray<NSMutableDictionary<NSString *, id> *> *slots = [NSMutableArray arrayWithCapacity:RCWidgetSlotCount];
    for (NSInteger slot = 1; slot <= RCWidgetSlotCount; slot++) {
        NSMutableDictionary<NSString *, id> *entry = [self defaultSlotDictionary:slot];
        NSDictionary *src = existingBySlot[@(slot)];
        if (src) {
            NSString *title = [self trimmedString:src[@"title"] maxLength:40];
            if (![self isFormerDefaultTitle:title forSlot:slot]) entry[@"title"] = title ?: @"";
            if ([src[@"showHeader"] respondsToSelector:@selector(boolValue)]) {
                entry[@"showHeader"] = @([src[@"showHeader"] boolValue]);
            }
            entry[@"tileStyle"] = [self sanitizedTileStyle:src[@"tileStyle"]];
            if ([src[@"tapEffect"] respondsToSelector:@selector(boolValue)]) {
                entry[@"tapEffect"] = @([src[@"tapEffect"] boolValue]);
            }
            if ([src[@"iconLeft"] respondsToSelector:@selector(boolValue)]) {
                entry[@"iconLeft"] = @([src[@"iconLeft"] boolValue]);
            }
            if ([src[@"showNames"] respondsToSelector:@selector(boolValue)]) {
                entry[@"showNames"] = @([src[@"showNames"] boolValue]);
            }
            if ([src[@"controlCenter"] respondsToSelector:@selector(integerValue)]) {
                entry[@"controlCenter"] = @(MAX(0, MIN(RCWidgetSizeCount, [src[@"controlCenter"] integerValue])));
            }
            entry[@"controlCenterStack"] = [self stackFrom:src[@"controlCenterStack"] slot:slot];
            entry[@"columns"] = [self sizesFrom:src[@"columns"] defaults:entry[@"columns"] columns:YES];
            entry[@"rows"] = [self sizesFrom:src[@"rows"] defaults:entry[@"rows"] columns:NO];
            entry[@"manual"] = [self manualFrom:src[@"manual"]];
            NSMutableArray<NSMutableDictionary<NSString *, id> *> *buttons = [NSMutableArray array];
            NSArray *rawButtons = [src[@"buttons"] isKindOfClass:[NSArray class]] ? src[@"buttons"] : nil;
            for (id rawBtn in rawButtons) {
                if (![rawBtn isKindOfClass:[NSDictionary class]]) continue;
                if ((NSInteger)buttons.count >= RCWidgetMaxButtons) break;
                NSString *targetType = [self trimmedString:rawBtn[@"targetType"] maxLength:32].lowercaseString;
                if (![@[RCWidgetTargetTypeWidgetButton, RCWidgetTargetTypeTrigger, RCWidgetTargetTypeRoutine, RCWidgetTargetTypeAssistant, RCWidgetTargetTypeValue] containsObject:targetType]) {
                    continue;
                }
                NSString *targetRef = [self trimmedString:rawBtn[@"targetRef"] maxLength:256];
                if (!targetRef.length) continue;
                if ([targetType isEqualToString:RCWidgetTargetTypeTrigger] && ([targetRef hasPrefix:@"rule_"] || [targetRef hasPrefix:@"watch_"])) {
                    continue;
                }
                if ([targetType isEqualToString:RCWidgetTargetTypeAssistant]) {
                    NSString *ref = targetRef.lowercaseString;
                    targetRef = ([ref isEqualToString:@"type"] || [ref isEqualToString:@"chat"]) ? ref : @"talk";
                }
                NSString *value = [self trimmedString:rawBtn[@"value"] maxLength:512];
                if ([targetType isEqualToString:RCWidgetTargetTypeValue] && !value.length) continue;
                NSString *btnId = [self trimmedString:rawBtn[@"id"] maxLength:40];
                if (!btnId.length) btnId = [self newButtonId];
                NSString *label = [self trimmedString:rawBtn[@"label"] maxLength:32];
                NSString *icon = [self trimmedString:rawBtn[@"icon"] maxLength:80];
                if (!icon.length) icon = [self defaultIconForTargetType:targetType targetRef:targetRef];
                NSString *tint = [self sanitizedTintName:rawBtn[@"tint"]];
                NSMutableDictionary *button = [@{
                    @"id": btnId,
                    @"label": label.length ? label : @"Action",
                    @"icon": icon,
                    @"tint": tint,
                    @"targetType": targetType,
                    @"targetRef": targetRef,
                } mutableCopy];
                NSString *haptic = [RCHapticPattern normalized:rawBtn[@"haptic"]];
                if (haptic) button[@"haptic"] = haptic;
                if (value.length) button[@"value"] = value;
                NSString *iconStyle = [self trimmedString:rawBtn[@"iconStyle"] maxLength:16];
                if ([@[RCWidgetIconStyleCorner, RCWidgetIconStyleNone] containsObject:iconStyle]) button[@"iconStyle"] = iconStyle;
                if ([rawBtn[@"hideName"] respondsToSelector:@selector(boolValue)]) button[@"hideName"] = [rawBtn[@"hideName"] boolValue] ? @YES : @NO;
                if ([rawBtn[@"tileStyle"] isKindOfClass:[NSString class]]) button[@"tileStyle"] = [self sanitizedTileStyle:rawBtn[@"tileStyle"]];
                NSArray<NSNumber *> *iconScales = [self iconScalesOfButton:rawBtn], *iconFits = [self iconFitsOfButton:rawBtn];
                if ([NSSet setWithArray:iconScales].count > 1 || iconScales.firstObject.integerValue != 100) button[@"iconScale"] = iconScales;
                if ([iconFits containsObject:@YES]) button[@"iconFit"] = iconFits;
                button[@"places"] = [self placesFrom:rawBtn[@"places"]];
                button[@"spans"] = [self spansFrom:rawBtn[@"spans"]];
                [buttons addObject:button];
            }
            entry[@"buttons"] = buttons;
            // From before widgets were added one by one: the ones that were set up
            BOOL setUp = buttons.count > 0 || ![entry[@"title"] isEqualToString:[self defaultSlotDictionary:slot][@"title"]];
            entry[@"added"] = [src[@"added"] respondsToSelector:@selector(boolValue)] ? @([src[@"added"] boolValue]) : @(setUp);
        }
        [slots addObject:entry];
    }

    NSInteger interval = [dict[@"updateInterval"] respondsToSelector:@selector(integerValue)] ? [dict[@"updateInterval"] integerValue] : 0;
    NSInteger limit = [dict[@"refreshLimit"] respondsToSelector:@selector(integerValue)] ? [dict[@"refreshLimit"] integerValue] : 0;
    return [@{
        @"assistant": assistant,
        @"slots": slots,
        @"updateInterval": @(interval > 0 ? MAX(2, MIN(60, interval)) : 5), // seconds between automatic updates
        @"refreshLimit": @(limit > 0 ? MAX(5, MIN(60, limit)) : 20), // times a minute, for Refresh Widgets
    } mutableCopy];
}

+ (NSString *)defaultIconForTargetType:(NSString *)targetType targetRef:(NSString *)targetRef {
    if ([targetType isEqualToString:RCWidgetTargetTypeAssistant]) {
        if ([targetRef isEqualToString:@"type"]) return @"keyboard";
        if ([targetRef isEqualToString:@"chat"]) return @"bubble.left.and.bubble.right.fill";
        return @"mic.fill";
    }
    if ([targetType isEqualToString:RCWidgetTargetTypeRoutine]) {
        return @"sparkles";
    }
    return @"bolt.fill";
}

+ (NSArray<NSMutableDictionary<NSString *, id> *> *)addedSlotsInWidgets:(NSDictionary<NSString *, id> *)widgets {
    return [widgets[@"slots"] filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSDictionary *slot, __unused NSDictionary *bindings) {
        return [slot[@"added"] boolValue];
    }]];
}

+ (NSInteger)addSlotToWidgets:(NSMutableDictionary<NSString *, id> *)widgets {
    for (NSMutableDictionary *slot in widgets[@"slots"]) {
        if ([slot[@"added"] boolValue]) continue;
        slot[@"added"] = @YES;
        return [slot[@"slot"] integerValue];
    }
    return 0;
}

+ (void)removeSlot:(NSInteger)slot fromWidgets:(NSMutableDictionary<NSString *, id> *)widgets {
    for (NSMutableDictionary *entry in widgets[@"slots"]) {
        if ([entry[@"slot"] integerValue] == slot) [entry setDictionary:[self defaultSlotDictionary:slot]];
        else entry[@"controlCenterStack"] = [self stackFrom:[entry[@"controlCenterStack"] filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"SELF != %@", @(slot)]] slot:[entry[@"slot"] integerValue]];
    }
}

+ (nullable NSDictionary<NSString *, id> *)slotDictionaryForSlot:(NSInteger)slot inConfig:(nullable NSDictionary *)config {
    if (slot < 1 || slot > RCWidgetSlotCount) return nil;
    NSDictionary *normalized = [self normalizedWidgetsConfig:config[@"widgets"]];
    for (NSDictionary *entry in normalized[@"slots"]) {
        if ([entry[@"slot"] integerValue] == slot) return entry;
    }
    return nil;
}

+ (nullable NSDictionary<NSString *, id> *)buttonDictionaryForSlot:(NSInteger)slot
                                                           buttonId:(NSString *)buttonId
                                                           inConfig:(nullable NSDictionary *)config {
    if (!buttonId.length) return nil;
    NSDictionary *slotDict = [self slotDictionaryForSlot:slot inConfig:config];
    if (!slotDict) return nil;
    for (NSDictionary *btn in slotDict[@"buttons"]) {
        if ([btn[@"id"] isEqualToString:buttonId]) return btn;
    }
    return nil;
}

+ (NSString *)resolvedTriggerLabel:(NSString *)triggerKey triggers:(NSDictionary *)triggers {
    NSDictionary *data = [triggers[triggerKey] isKindOfClass:[NSDictionary class]] ? triggers[triggerKey] : nil;
    NSString *custom = [self trimmedString:data[@"customName"] maxLength:32];
    if (custom.length) return custom;
    NSString *name = [self trimmedString:data[@"name"] maxLength:32];
    if (name.length) return name;
    NSString *builtIn = RCTriggerBuiltInTitle(triggerKey);
    if (builtIn.length) return builtIn;
    if ([triggerKey hasPrefix:RCWidgetButtonKeyPrefix]) {
        return [NSString stringWithFormat:@"Widget Trigger %@", [triggerKey substringFromIndex:RCWidgetButtonKeyPrefix.length]];
    }
    if ([triggerKey hasPrefix:@"trigger_cc_button_hold_"]) {
        return [NSString stringWithFormat:@"CC Button %@ (Hold)", [triggerKey substringFromIndex:23]];
    }
    if ([triggerKey hasPrefix:@"trigger_cc_button_"]) {
        return [NSString stringWithFormat:@"CC Button %@", [triggerKey substringFromIndex:18]];
    }
    return @"Action";
}

+ (NSString *)guessRoutineIconForPhrase:(NSString *)phrase {
    NSString *p = phrase.lowercaseString ?: @"";
    if ([p containsString:@"night"] || [p containsString:@"sleep"] || [p containsString:@"bed"]) return @"moon.fill";
    if ([p containsString:@"morning"] || [p containsString:@"wake"]) return @"sunrise.fill";
    if ([p containsString:@"light"] || [p containsString:@"torch"] || [p containsString:@"flash"]) return @"flashlight.on.fill";
    if ([p containsString:@"music"] || [p containsString:@"play"] || [p containsString:@"song"]) return @"music.note";
    if ([p containsString:@"mute"] || [p containsString:@"quiet"] || [p containsString:@"dnd"]) return @"bell.slash.fill";
    if ([p containsString:@"home"] || [p containsString:@"arrive"]) return @"house.fill";
    if ([p containsString:@"work"] || [p containsString:@"focus"]) return @"laptopcomputer";
    if ([p containsString:@"car"] || [p containsString:@"drive"]) return @"car.fill";
    return @"sparkles";
}

+ (NSDictionary<NSString *, id> *)snapshotDictionaryFromConfig:(nullable NSDictionary *)config {
    NSDictionary *normalized = [self normalizedWidgetsConfig:config[@"widgets"]];
    NSDictionary *triggers = [config[@"triggers"] isKindOfClass:[NSDictionary class]] ? config[@"triggers"] : @{};
    NSDictionary *routines = [config[@"assistantRoutines"] isKindOfClass:[NSDictionary class]] ? config[@"assistantRoutines"] : @{};

    // Quick routines expose ONLY safe display labels/phrases, never raw command strings.
    NSMutableArray<NSDictionary<NSString *, id> *> *quickRoutines = [NSMutableArray array];
    NSArray<NSString *> *sortedPhrases = [routines.allKeys sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
    for (NSString *phrase in sortedPhrases) {
        if (![phrase isKindOfClass:[NSString class]]) continue;
        NSString *trimmed = [self trimmedString:phrase maxLength:48];
        if (!trimmed.length) continue;
        NSString *label = [trimmed capitalizedString];
        if (label.length > 18) label = [label substringToIndex:18];
        [quickRoutines addObject:@{
            @"id": trimmed.lowercaseString,
            @"label": label,
            @"phrase": trimmed,
            @"icon": [self guessRoutineIconForPhrase:trimmed],
        }];
        if (quickRoutines.count >= 6) break;
    }

    NSDictionary *assistantCfg = normalized[@"assistant"];
    NSDictionary *assistantSnapshot = @{
        @"showRoutineChips": @([assistantCfg[@"showRoutineChips"] boolValue]),
        @"autoSendSilenceSeconds": assistantCfg[@"autoSendSilenceSeconds"] ?: @(1.2),
        @"quickRoutines": quickRoutines,
    };

    // Strictly secret-free button payload: no target commands, tokens, URLs, or credentials.
    NSMutableArray<NSDictionary<NSString *, id> *> *slotsSnapshot = [NSMutableArray arrayWithCapacity:RCWidgetSlotCount];
    for (NSDictionary *slotDict in normalized[@"slots"]) {
        NSInteger slot = [slotDict[@"slot"] integerValue];
        NSMutableArray<NSDictionary<NSString *, id> *> *buttonsSnapshot = [NSMutableArray array];
        // The widget gets the cells worked out, for the sizes with manual positions or larger buttons
        NSMutableArray<NSArray<RCWidgetCellArray *> *> *cells = [NSMutableArray array];
        NSMutableArray<NSNumber *> *ownCells = [NSMutableArray array];
        for (NSInteger size = 0; size < RCWidgetSizeCount; size++) {
            BOOL own = [self hasOwnCellsInSlot:slotDict size:size];
            [ownCells addObject:@(own)];
            [cells addObject:own ? [self cellsInSlot:slotDict size:size] : @[]];
        }
        for (NSDictionary *btn in slotDict[@"buttons"]) {
            NSUInteger index = buttonsSnapshot.count;
            NSString *targetType = btn[@"targetType"];
            NSString *targetRef = btn[@"targetRef"];
            NSString *label = btn[@"label"];
            NSString *icon = btn[@"icon"];
            NSString *tint = btn[@"tint"];

            if ([targetType isEqualToString:RCWidgetTargetTypeWidgetButton]) {
                NSDictionary *trig = [triggers[targetRef] isKindOfClass:[NSDictionary class]] ? triggers[targetRef] : nil;
                if (!label.length && trig) label = [self resolvedTriggerLabel:targetRef triggers:triggers];
                if (!icon.length && [trig[@"icon"] isKindOfClass:[NSString class]]) icon = trig[@"icon"];
                if (!tint.length && [trig[@"tint"] isKindOfClass:[NSString class]]) tint = [self sanitizedTintName:trig[@"tint"]];
            } else if ([targetType isEqualToString:RCWidgetTargetTypeTrigger]) {
                if (!label.length) label = [self resolvedTriggerLabel:targetRef triggers:triggers];
            } else if ([targetType isEqualToString:RCWidgetTargetTypeRoutine]) {
                if (!label.length) label = [targetRef capitalizedString];
            }

            NSMutableDictionary *shown = [@{
                @"id": btn[@"id"] ?: @"",
                @"label": label.length ? label : @"Action",
                @"icon": icon.length ? icon : @"bolt.fill",
                @"tint": [self sanitizedTintName:tint],
                @"targetType": targetType ?: @"",
            } mutableCopy];
            if ([btn[@"value"] length]) shown[@"hasValue"] = @YES; // not the command itself
            if (btn[@"iconStyle"]) shown[@"iconStyle"] = btn[@"iconStyle"];
            if (btn[@"iconFit"]) shown[@"iconFits"] = btn[@"iconFit"];
            if (btn[@"iconScale"]) shown[@"iconScales"] = btn[@"iconScale"];
            if (btn[@"hideName"]) shown[@"hideName"] = btn[@"hideName"];
            if (btn[@"tileStyle"]) shown[@"tileStyle"] = btn[@"tileStyle"];
            if ([ownCells containsObject:@YES]) {
                NSMutableArray<RCWidgetCellArray *> *places = [NSMutableArray array];
                for (NSArray<RCWidgetCellArray *> *all in cells) [places addObject:all.count ? all[index] : @[]];
                shown[@"cells"] = places;
            }
            [buttonsSnapshot addObject:shown];
        }
        [slotsSnapshot addObject:@{
            @"slot": @(slot),
            @"id": slotDict[@"id"] ?: [NSString stringWithFormat:@"slot-%ld", (long)slot],
            @"title": slotDict[@"title"] ?: @"",
            @"showHeader": @([slotDict[@"showHeader"] boolValue]),
            @"tileStyle": [self sanitizedTileStyle:slotDict[@"tileStyle"]],
            @"tapEffect": @([slotDict[@"tapEffect"] boolValue]),
            @"iconLeft": @([slotDict[@"iconLeft"] boolValue]),
            @"showNames": @([slotDict[@"showNames"] boolValue]),
            @"columns": slotDict[@"columns"],
            @"rows": slotDict[@"rows"],
            @"manual": ownCells,
            @"added": slotDict[@"added"],
            @"buttons": buttonsSnapshot,
        }];
    }

    return @{
        @"version": @1,
        @"assistant": assistantSnapshot,
        @"slots": slotsSnapshot,
    };
}

// What the Add Widget screen shows of the button widgets: which ones, and their names
+ (NSArray *)addWidgetListingInSnapshot:(NSDictionary *)snapshot {
    // A file from an older version may lack values, and NSUserDefaults takes no NSNull in their place
    NSMutableArray *titles = [NSMutableArray array], *added = [NSMutableArray array];
    NSArray *slots = [snapshot[@"slots"] isKindOfClass:[NSArray class]] ? snapshot[@"slots"] : @[];
    for (NSDictionary *slot in slots) {
        if (![slot isKindOfClass:[NSDictionary class]]) continue;
        [titles addObject:[slot[@"title"] isKindOfClass:[NSString class]] ? slot[@"title"] : @""];
        [added addObject:@([slot[@"added"] respondsToSelector:@selector(boolValue)] && [slot[@"added"] boolValue])];
    }
    return @[titles, added];
}

+ (BOOL)writeSnapshotFromConfig:(nullable NSDictionary *)config force:(BOOL)force {
    NSString *path = [self snapshotFilePath];
    if (!path.length) return NO;

    NSDictionary *payload = [self snapshotDictionaryFromConfig:config];
    NSError *err = nil;
    NSJSONWritingOptions opts = 0;
    if (@available(iOS 11.0, *)) {
        opts = NSJSONWritingSortedKeys;
    }
    NSData *newData = [NSJSONSerialization dataWithJSONObject:payload options:opts error:&err];
    if (!newData || err) return NO;

    NSData *existing = [NSData dataWithContentsOfFile:path];
    if (!force && existing && [existing isEqualToData:newData]) return NO;
    id previous = existing ? [NSJSONSerialization JSONObjectWithData:existing options:0 error:nil] : nil;
    NSArray *previousListing = [previous isKindOfClass:[NSDictionary class]] ? [self addWidgetListingInSnapshot:previous] : nil;

    NSString *dir = [path stringByDeletingLastPathComponent];
    [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];

    BOOL wrote = [newData writeToFile:path atomically:YES];
    if (wrote) {
        chmod(path.fileSystemRepresentation, 0644);
        if ([previousListing isEqual:[self addWidgetListingInSnapshot:payload]]) {
            [self requestTimelineReload];
        } else {
            // Asked too soon, iOS turns to the process that just ended and keeps the old names
            [self endWidgetProcess];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
                [self requestListingReload];
                [self requestTimelineReload];
            });
        }
    }
    return wrote;
}

// The widget reads its names and sizes once, when its process starts. iOS starts it again when it next needs it.
+ (void)endWidgetProcess {
    int mib[3] = { CTL_KERN, KERN_PROC, KERN_PROC_ALL };
    size_t length = 0;
    if (sysctl(mib, 3, NULL, &length, NULL, 0) != 0) return;
    length += 32 * sizeof(struct kinfo_proc); // some may start in between
    NSMutableData *data = [NSMutableData dataWithLength:length];
    if (sysctl(mib, 3, data.mutableBytes, &length, NULL, 0) != 0) return;
    struct kinfo_proc *processes = data.mutableBytes;
    for (size_t i = 0; i < length / sizeof(struct kinfo_proc); i++) {
        // Names are cut to MAXCOMLEN characters, which still tells it from the app's
        if (strncmp(processes[i].kp_proc.p_comm, "RemoteCompanionWidget", MAXCOMLEN) == 0) kill(processes[i].kp_proc.p_pid, SIGKILL);
    }
}

// iOS keeps the list on the Add Widget screen, so it has to be asked to read it again
+ (void)requestListingReload {
    dlopen("/System/Library/PrivateFrameworks/ChronoServices.framework/ChronoServices", RTLD_LAZY);
    NSString *app = [RCWidgetExtensionBundleID stringByDeletingPathExtension];
    void (^done)(id) = ^(__unused id result) {};
    @try {
        // iOS 17 and later
        Class connectionClass = NSClassFromString(@"CHSChronoServicesConnection");
        SEL reload = NSSelectorFromString(@"reloadDescriptorsForContainerBundleIdentifier:completion:");
        SEL shared = NSSelectorFromString(@"sharedInstance");
        if ([connectionClass instancesRespondToSelector:reload] && [connectionClass respondsToSelector:shared]) {
            id connection = ((id (*)(id, SEL))objc_msgSend)(connectionClass, shared);
            ((void (*)(id, SEL, id, id))objc_msgSend)(connection, reload, app, done);
            return;
        }
        // iOS 16
        static id provider;
        static dispatch_once_t once;
        dispatch_once(&once, ^{ provider = [[NSClassFromString(@"CHSWidgetDescriptorProvider") alloc] init]; });
        reload = NSSelectorFromString(@"reloadDescriptorsForContainerIdentifier:completion:");
        if ([provider respondsToSelector:reload]) {
            ((void (*)(id, SEL, id, id))objc_msgSend)(provider, reload, app, done);
        }
        // iOS 14 and 15 have no such call: registerAppIfListingChanged
    } @catch (__unused NSException *e) {
    }
}

+ (void)registerAppIfListingChanged {
    if (@available(iOS 16.0, *)) return;
    static NSString *const key = @"RCRegisteredWidgetListing";
    static BOOL registering = NO;
    @synchronized (self) {
        if (registering) return;
        registering = YES;
    }
    void (^finish)(void) = ^{
        @synchronized (self) { registering = NO; }
    };
    NSData *data = [NSData dataWithContentsOfFile:[self snapshotFilePath] ?: @""];
    NSDictionary *snapshot = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    if (![snapshot isKindOfClass:[NSDictionary class]]) { finish(); return; }
    NSArray *listing = [self addWidgetListingInSnapshot:snapshot];
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if ([[defaults arrayForKey:key] isEqual:listing]) { finish(); return; }

    // Beside the app in the jailbreak's folder, which differs by jailbreak
    NSString *app = [NSBundle mainBundle].bundlePath;
    if ([[NSFileManager defaultManager] fileExistsAtPath:@"/var/jb/Applications/RemoteCompanion.app"]) app = @"/var/jb/Applications/RemoteCompanion.app";
    NSString *tool = [app.stringByDeletingLastPathComponent.stringByDeletingLastPathComponent stringByAppendingPathComponent:@"usr/bin/uicache"];
    if (![[NSFileManager defaultManager] isExecutableFileAtPath:tool]) { finish(); return; }

    UIApplication *application = [UIApplication sharedApplication];
    __block UIBackgroundTaskIdentifier task = [application beginBackgroundTaskWithExpirationHandler:^{
        [application endBackgroundTask:task];
        task = UIBackgroundTaskInvalid;
    }];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        [self endWidgetProcess];
        const char *arguments[] = { tool.fileSystemRepresentation, "-p", app.fileSystemRepresentation, NULL };
        extern char **environ;
        pid_t pid = 0;
        int status = -1;
        [defaults setObject:listing forKey:key]; // before, as registering can end the app
        [defaults synchronize];
        if (posix_spawn(&pid, arguments[0], NULL, NULL, (char *const *)arguments, environ) == 0) waitpid(pid, &status, 0);
        if (status != 0) [defaults removeObjectForKey:key];
        dispatch_async(dispatch_get_main_queue(), ^{
            finish();
            if (task != UIBackgroundTaskInvalid) [application endBackgroundTask:task];
            task = UIBackgroundTaskInvalid;
        });
    });
}

+ (void)removePlacedWidgetsForSlot:(NSInteger)slot {
    static int token = NOTIFY_TOKEN_INVALID;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ notify_register_check(RCWidgetRemovedDarwinNotification.UTF8String, &token); });
    if (token == NOTIFY_TOKEN_INVALID) return;
    notify_set_state(token, (uint64_t)slot);
    notify_post(RCWidgetRemovedDarwinNotification.UTF8String);
}

// The assistant and the button widgets that are added, or the empty first one (see
// RCWidgetsSnapshot.isShown in the widget)
+ (NSArray<NSString *> *)shownWidgetKinds {
    NSData *data = [NSData dataWithContentsOfFile:[self snapshotFilePath] ?: @""];
    NSDictionary *snapshot = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    if (![snapshot isKindOfClass:[NSDictionary class]]) return [self allWidgetKinds];
    NSMutableArray *kinds = [NSMutableArray arrayWithObject:RCWidgetKindAssistant];
    for (NSDictionary *slot in snapshot[@"slots"]) {
        if ([slot[@"added"] boolValue]) [kinds addObject:[self widgetKindForSlot:[slot[@"slot"] integerValue]]];
    }
    if (kinds.count == 1) [kinds addObject:[self widgetKindForSlot:1]];
    return kinds;
}

+ (void)requestTimelineReload {
    [self requestTimelineReloadOfKinds:nil];
}

// iOS holds a reload back for up to an hour while RC isn't the app in front, except one asked for this
// way, which SpringBoard is entitled to. NO where it can't be.
+ (BOOL)reloadNowWithKind:(NSString *)kind {
    static id service;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        if (![[NSBundle mainBundle].bundleIdentifier isEqualToString:@"com.apple.springboard"]) return;
        for (NSString *name in @[@"CHSChronoServicesToolConnection", @"CHSToolServiceConnection"]) {
            Class connection = NSClassFromString(name);
            if (![connection respondsToSelector:NSSelectorFromString(@"sharedInstance")]) continue;
            service = ((id (*)(id, SEL))objc_msgSend)(connection, NSSelectorFromString(@"sharedInstance"));
            break;
        }
    });
    SEL reload = NSSelectorFromString(@"reloadTimelinesOfKind:containedIn:reason:completion:");
    if (![service respondsToSelector:reload]) return NO;
    ((void (*)(id, SEL, id, id, id, id))objc_msgSend)(service, reload, kind, @"com.saihgupr.remotecompanion", @"rc-widget-update", ^(__unused NSError *error) {});
    return YES;
}

+ (void)requestTimelineReloadOfKinds:(NSArray<NSString *> *)kinds {
    // SpringBoard does it then (rc_widget_reload_for_app)
    if (![[NSBundle mainBundle].bundleIdentifier isEqualToString:@"com.apple.springboard"]) notify_post(RCWidgetReloadDarwinNotification.UTF8String);

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        static dispatch_once_t loadOnce;
        static Class controllerClass = Nil;
        dispatch_once(&loadOnce, ^{
            dlopen("/System/Library/PrivateFrameworks/ChronoServices.framework/ChronoServices", RTLD_LAZY);
            controllerClass = NSClassFromString(@"CHSTimelineController");
        });
        if (!controllerClass) return;

        SEL initSel = NSSelectorFromString(@"initForAvocadoIdentifier:inBundleIdentifier:");
        SEL reloadWithReasonSel = NSSelectorFromString(@"reloadTimelineWithReason:");
        SEL reloadSel = NSSelectorFromString(@"reloadTimeline");
        if (![controllerClass instancesRespondToSelector:initSel]) return;

        for (NSString *kind in kinds ?: [self shownWidgetKinds]) {
            @try {
                if ([self reloadNowWithKind:kind]) continue;
                id obj = [controllerClass alloc];
                id controller = ((id (*)(id, SEL, id, id))objc_msgSend)(obj, initSel, kind, RCWidgetExtensionBundleID);
                if (!controller) continue;
                if ([controller respondsToSelector:reloadWithReasonSel]) {
                    ((id (*)(id, SEL, id))objc_msgSend)(controller, reloadWithReasonSel, @"rc-widget-update");
                } else if ([controller respondsToSelector:reloadSel]) {
                    ((id (*)(id, SEL))objc_msgSend)(controller, reloadSel);
                }
            } @catch (__unused NSException *e) {
            }
        }
    });
}

@end
