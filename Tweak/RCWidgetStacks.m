#import "RCWidgetStacks.h"
#import "RCWidgetStore.h"
#import <objc/message.h>
#import <objc/runtime.h>

void SRLogMin(NSString *format, ...);

static id rc_stack_get(id object, NSString *name) {
    SEL sel = NSSelectorFromString(name);
    return [object respondsToSelector:sel] ? ((id (*)(id, SEL))objc_msgSend)(object, sel) : nil;
}

static NSArray *rc_stack_array(id list) {
    if ([list isKindOfClass:[NSArray class]]) return [list copy];
    return [list isKindOfClass:[NSSet class]] || [list isKindOfClass:[NSOrderedSet class]] ? [[list valueForKey:@"allObjects"] copy] : @[];
}

static NSString *rc_stack_size(id icon) {
    id size = nil;
    @try { size = [icon valueForKey:@"gridSizeClass"]; } @catch (__unused NSException *exception) {}
    if ([size isKindOfClass:[NSNumber class]]) { // iOS 14 and 15
        NSInteger number = [size integerValue];
        return number == 1 ? @"small" : number == 2 ? @"medium" : number == 3 ? @"large" : number > 3 ? @"thin" : @"";
    }
    NSString *name = [size isKindOfClass:[NSString class]] ? [size lowercaseString] : @"";
    if ([name containsString:@"extralarge"]) return @"thin"; // see RCRowWidget
    for (NSString *known in @[@"small", @"medium", @"large"]) if ([name containsString:known]) return known;
    return @"";
}

static id rc_stack_model(void) {
    return rc_stack_get(rc_stack_get(rc_stack_get(objc_getClass("SBIconController"), @"sharedInstance"), @"iconManager"), @"iconModel");
}

// Calls `found` with the icon of each stack, until it returns NO
static void rc_stack_each(BOOL (^found)(id icon, NSArray *widgets, NSString *place, NSInteger page)) {
    id root = rc_stack_get(rc_stack_model(), @"rootFolder");
    if (!root) return;
    @try {
        id today = rc_stack_get(root, @"todayList");
        NSInteger page = 0;
        for (id list in [rc_stack_array(rc_stack_get(root, @"lists")) arrayByAddingObjectsFromArray:today ? @[today] : @[]]) {
            page++;
            for (id icon in rc_stack_array(rc_stack_get(list, @"icons"))) {
                if (![icon isKindOfClass:objc_getClass("SBWidgetIcon")]) continue;
                NSArray *widgets = rc_stack_array(rc_stack_get(icon, @"iconDataSources"));
                if (widgets.count > 1 && !found(icon, widgets, list == today ? @"today" : @"home", list == today ? 1 : page)) return;
            }
        }
    } @catch (NSException *exception) {
        SRLogMin(@"[RCWidget] Could not read the widget stacks: %@", exception.reason);
    }
}

static NSString *rc_stack_id(id icon) {
    NSString *identifier = rc_stack_get(icon, @"leafIdentifier") ?: rc_stack_get(icon, @"uniqueIdentifier");
    return [identifier isKindOfClass:[NSString class]] ? identifier : nil;
}

static NSString *rc_stack_title(id widget) {
    NSString *app = rc_stack_get(widget, @"containerBundleIdentifier");
    id proxy = [app isKindOfClass:[NSString class]] ? ((id (*)(id, SEL, id))objc_msgSend)(objc_getClass("LSApplicationProxy"), sel_registerName("applicationProxyForIdentifier:"), app) : nil;
    NSString *title = rc_stack_get(proxy, @"localizedName");
    if (![title isKindOfClass:[NSString class]] || !title.length) title = rc_stack_get(widget, @"displayName");
    return [title isKindOfClass:[NSString class]] && title.length ? title : @"Widget";
}

NSArray<NSDictionary<NSString *, id> *> *RCWidgetStacks(void) {
    NSMutableArray *stacks = [NSMutableArray array];
    rc_stack_each(^BOOL(id icon, NSArray *widgets, NSString *place, NSInteger page) {
        NSString *identifier = rc_stack_id(icon);
        if (!identifier.length) return YES;
        id active = rc_stack_get(icon, @"activeDataSource") ?: rc_stack_get(icon, @"activeWidget");
        NSMutableDictionary *stack = [@{ @"place": place, @"page": @(page), @"size": rc_stack_size(icon), @"id": identifier } mutableCopy];
        NSMutableArray *entries = [NSMutableArray array];
        for (id widget in widgets) {
            NSString *own = rc_stack_get(widget, @"uniqueIdentifier");
            if (![own isKindOfClass:[NSString class]]) continue;
            NSMutableDictionary *entry = [@{ @"id": own } mutableCopy];
            NSString *kind = rc_stack_get(widget, @"kind");
            if ([rc_stack_get(widget, @"extensionBundleIdentifier") isEqual:RCWidgetExtensionBundleID] && [kind hasPrefix:RCWidgetKindButtonsPrefix]) {
                entry[@"widget"] = @([kind substringFromIndex:RCWidgetKindButtonsPrefix.length].integerValue);
            } else {
                entry[@"title"] = rc_stack_title(widget);
            }
            if (widget == active) stack[@"shown"] = own;
            [entries addObject:entry];
        }
        stack[@"widgets"] = entries;
        [stacks addObject:stack];
        return YES;
    });
    return stacks;
}

BOOL RCWidgetStackShow(NSString *stack, NSString *identifier) {
    __block BOOL done = NO;
    rc_stack_each(^BOOL(id icon, NSArray *widgets, __unused NSString *place, __unused NSInteger page) {
        if (![rc_stack_id(icon) isEqualToString:stack]) return YES;
        SEL activate = sel_registerName("setActiveWidget:"), choose = sel_registerName("setLastUserSelectedDataSource:"), dirty = sel_registerName("markIconStateDirty");
        for (id widget in widgets) {
            if (![rc_stack_get(widget, @"uniqueIdentifier") isEqual:identifier] || ![icon respondsToSelector:activate]) continue;
            ((void (*)(id, SEL, id))objc_msgSend)(icon, activate, widget);
            // As if it was swiped to: iOS saves that one, and shows it again after a respring
            id model = rc_stack_model();
            if ([icon respondsToSelector:choose]) ((void (*)(id, SEL, id))objc_msgSend)(icon, choose, widget);
            if ([model respondsToSelector:dirty]) ((void (*)(id, SEL))objc_msgSend)(model, dirty);
            done = YES;
            break;
        }
        return NO;
    });
    return done;
}
