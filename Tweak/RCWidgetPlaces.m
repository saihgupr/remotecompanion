#import "RCWidgetPlaces.h"
#import "RCDocumentsPaths.h"
#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <sys/sysctl.h>
#include <sys/xattr.h>

void SRLogMin(NSString *format, ...);

static NSString *const kLayoutFolder = @"/var/mobile/Library/SpringBoard";
static NSString *const kLayoutPath = @"/var/mobile/Library/SpringBoard/IconState.plist";
#define kSavedPath RCDocsWritePath(@"rc_widget_places.plist") // @{ session, dropped, layout }
static NSString *const kExtension = @"com.saihgupr.remotecompanion.widget";
static const NSInteger kPageCells = 24;
static const NSUInteger kStackWidgets = 10; // the most iOS allows

#pragma mark - Layout

// An icon's widgets: a stack's, or the one it is itself. Empty for apps and folders.
static NSArray<NSDictionary *> *rc_places_elements(id icon) {
    if (![icon isKindOfClass:[NSDictionary class]]) return @[];
    NSArray *elements = icon[@"elements"];
    if ([elements isKindOfClass:[NSArray class]]) return elements;
    return icon[@"elementType"] ? @[icon] : @[];
}

static NSArray<NSString *> *rc_places_ids(id icon, BOOL onlyOurs) {
    NSMutableArray *ids = [NSMutableArray array];
    for (NSDictionary *element in rc_places_elements(icon)) {
        if (![element isKindOfClass:[NSDictionary class]]) continue;
        if (onlyOurs && ![element[@"bundleIdentifier"] isEqual:kExtension]) continue;
        [ids addObject:element[@"uniqueIdentifier"] ?: @""];
    }
    return ids;
}

static NSInteger rc_places_cells(NSArray *page) {
    // On iPhone, extra large is RC's widget of one row (RCRowWidget)
    BOOL phone = UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPhone;
    NSDictionary *sizes = @{ @"small": @4, @"medium": @8, @"large": @16, @"newsLargeTall": @24, @"extraLarge": phone ? @4 : @32 };
    NSInteger cells = 0;
    for (id icon in page) {
        NSString *size = [icon isKindOfClass:[NSDictionary class]] ? icon[@"gridSize"] : nil;
        cells += [size isKindOfClass:[NSString class]] ? [sizes[size] ?: @1 integerValue] : 1;
    }
    return cells;
}

static NSArray *rc_places_list(NSDictionary *layout, NSString *key) {
    return [layout[key] isKindOfClass:[NSArray class]] ? layout[key] : @[];
}

static BOOL rc_places_has_ours(NSDictionary *layout) {
    for (NSArray *page in [rc_places_list(layout, @"iconLists") arrayByAddingObject:rc_places_list(layout, @"today")]) {
        for (id icon in page) if (rc_places_ids(icon, YES).count) return YES;
    }
    return NO;
}

// Adds the widgets of ours that a stack lost to what it holds now. Returns whether the icon is still there.
static BOOL rc_places_fix_icon(NSArray<NSMutableArray *> *pages, NSDictionary *icon, BOOL *changed) {
    for (NSMutableArray *page in pages) {
        for (NSUInteger i = 0; i < page.count; i++) {
            NSDictionary *other = page[i];
            if (![other isKindOfClass:[NSDictionary class]] || ![other[@"displayIdentifier"] isEqual:icon[@"displayIdentifier"]]) continue;
            NSArray *before = rc_places_elements(icon), *idsBefore = rc_places_ids(icon, NO), *ours = rc_places_ids(icon, YES);
            NSMutableArray *elements = [rc_places_elements(other) mutableCopy], *ids = [rc_places_ids(other, NO) mutableCopy];
            if (!elements.count || ids.count != elements.count || idsBefore.count != before.count) return YES;
            // A stack left with one widget became that widget: it's a stack again
            BOOL single = ![other[@"elements"] isKindOfClass:[NSArray class]];
            NSUInteger known = single ? [idsBefore indexOfObject:ids[0]] : NSNotFound;
            if (known != NSNotFound) elements[0] = before[known];
            BOOL added = NO;
            for (NSUInteger e = 0; e < before.count && elements.count < kStackWidgets; e++) {
                if (![ours containsObject:idsBefore[e]] || [ids containsObject:idsBefore[e]]) continue;
                NSUInteger at = MIN(e, elements.count);
                [elements insertObject:before[e] atIndex:at];
                [ids insertObject:idsBefore[e] atIndex:at];
                added = YES;
            }
            if (!added) return YES;
            NSMutableDictionary *fixed = [(single ? icon : other) mutableCopy];
            fixed[@"elements"] = elements;
            NSString *selected = fixed[@"userSelectedElementIdentifier"];
            if (selected && ![ids containsObject:selected]) [fixed removeObjectForKey:@"userSelectedElementIdentifier"];
            page[i] = fixed;
            *changed = YES;
            return YES;
        }
    }
    return NO;
}

// The layout with only the widgets of one row left of ours, everything else at its place
static NSDictionary *rc_places_rows(NSDictionary *layout) {
    NSArray *(^rows)(NSArray *) = ^NSArray *(NSArray *page) {
        NSMutableArray *kept = [NSMutableArray array];
        for (id icon in page) [kept addObject:rc_places_ids(icon, YES).count && ![icon[@"gridSize"] isEqual:@"extraLarge"] ? @"" : icon];
        return kept;
    };
    NSMutableArray *pages = [NSMutableArray array];
    for (NSArray *page in rc_places_list(layout, @"iconLists")) [pages addObject:rows(page)];
    NSMutableDictionary *only = [layout mutableCopy];
    only[@"iconLists"] = pages;
    only[@"today"] = rows(rc_places_list(layout, @"today"));
    return only;
}

NSDictionary *RCWidgetPlacesMerged(NSDictionary *now, NSDictionary *before) {
    if (![now isKindOfClass:[NSDictionary class]] || ![before isKindOfClass:[NSDictionary class]]) return nil;
    if (![now[@"iconLists"] isKindOfClass:[NSArray class]]) return nil;
    NSMutableArray<NSMutableArray *> *pages = [NSMutableArray array];
    for (NSArray *page in now[@"iconLists"]) {
        if (![page isKindOfClass:[NSArray class]]) return nil;
        [pages addObject:[page mutableCopy]];
    }
    NSMutableArray *pageIds = [rc_places_list(now, @"listUniqueIdentifiers") mutableCopy];
    BOOL named = pageIds.count == pages.count;
    NSMutableArray *today = [rc_places_list(now, @"today") mutableCopy];
    NSArray *all = [pages arrayByAddingObject:today];
    BOOL changed = NO;

    NSArray *pagesBefore = rc_places_list(before, @"iconLists"), *idsBefore = rc_places_list(before, @"listUniqueIdentifiers");
    for (NSUInteger p = 0; p < pagesBefore.count; p++) {
        NSArray *pageBefore = pagesBefore[p];
        for (NSUInteger i = 0; i < pageBefore.count; i++) {
            NSDictionary *icon = pageBefore[i];
            if (!rc_places_ids(icon, YES).count || rc_places_fix_icon(all, icon, &changed)) continue;
            if (rc_places_ids(icon, YES).count != rc_places_ids(icon, NO).count) continue; // the rest of the stack was removed
            NSString *pageId = p < idsBefore.count && idsBefore.count == pagesBefore.count ? idsBefore[p] : nil;
            NSUInteger at = named && pageId ? [pageIds indexOfObject:pageId] : (p < pages.count ? p : NSNotFound);
            if (at == NSNotFound) {
                // Its page went with it, or nothing says which one it was
                if (!named || !pageId) continue;
                at = MIN(p, pages.count);
                NSMutableArray *page = [NSMutableArray arrayWithObject:icon];
                [pages insertObject:page atIndex:at];
                [pageIds insertObject:pageId atIndex:at];
                all = [pages arrayByAddingObject:today];
                changed = YES;
                continue;
            }
            NSMutableArray *page = pages[at];
            // Filled with something else meanwhile: nothing is moved for it
            if (rc_places_cells(page) + rc_places_cells(@[icon]) > MAX(kPageCells, rc_places_cells(pageBefore))) continue;
            [page insertObject:icon atIndex:MIN(i, page.count)];
            changed = YES;
        }
    }
    NSArray *todayBefore = rc_places_list(before, @"today");
    for (NSUInteger i = 0; i < todayBefore.count; i++) {
        NSDictionary *icon = todayBefore[i];
        if (!rc_places_ids(icon, YES).count || rc_places_fix_icon(all, icon, &changed)) continue;
        if (rc_places_ids(icon, YES).count != rc_places_ids(icon, NO).count) continue;
        [today insertObject:icon atIndex:MIN(i, today.count)];
        changed = YES;
    }
    if (!changed) return nil;
    NSMutableDictionary *merged = [now mutableCopy];
    merged[@"iconLists"] = pages;
    if (named) merged[@"listUniqueIdentifiers"] = pageIds;
    merged[@"today"] = today;
    return merged;
}

#pragma mark - SpringBoard

static void rc_places_resize_lists(UIView *view) {
    if ([view isKindOfClass:objc_getClass("SBIconListView")]) [view invalidateIntrinsicContentSize];
    else for (UIView *inner in view.subviews) rc_places_resize_lists(inner);
}

// Different after every restart, the same after a respring
static NSString *rc_places_session(void) {
    char text[64] = { 0 };
    size_t size = sizeof(text) - 1;
    return sysctlbyname("kern.bootsessionuuid", text, &size, NULL, 0) == 0 ? @(text) : @"";
}

static BOOL rc_places_write(NSDictionary *plist, NSString *path) {
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:plist format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil];
    return [data writeToFile:path atomically:YES];
}

// Whether iOS knows RC's widgets
static BOOL rc_places_app_exists(void) {
    Class proxyClass = objc_getClass("LSApplicationProxy");
    SEL make = sel_registerName("applicationProxyForIdentifier:"), urlSel = sel_registerName("bundleURL");
    if (![proxyClass respondsToSelector:make]) return YES;
    id proxy = ((id (*)(id, SEL, id))objc_msgSend)(proxyClass, make, @"com.saihgupr.remotecompanion");
    NSURL *url = [proxy respondsToSelector:urlSel] ? ((id (*)(id, SEL))objc_msgSend)(proxy, urlSel) : nil;
    return url.path.length && [[NSFileManager defaultManager] fileExistsAtPath:url.path];
}

// iOS shows widgets it just got back empty until it reads them again, which can take minutes. Asks for that
// now, and once more for a device that is still busy starting.
static void rc_places_refresh(NSDictionary *layout) {
    NSMutableSet<NSString *> *kinds = [NSMutableSet set];
    for (NSArray *page in [rc_places_list(layout, @"iconLists") arrayByAddingObject:rc_places_list(layout, @"today")]) {
        for (id icon in page) {
            for (NSDictionary *element in rc_places_elements(icon)) {
                if (![element isKindOfClass:[NSDictionary class]] || ![element[@"bundleIdentifier"] isEqual:kExtension]) continue;
                if ([element[@"widgetIdentifier"] isKindOfClass:[NSString class]]) [kinds addObject:element[@"widgetIdentifier"]];
            }
        }
    }
    for (NSNumber *delay in @[@3, @30]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, delay.longLongValue * NSEC_PER_SEC), dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
            @try {
                // iOS 17, then iOS 14 to 16
                Class serviceClass = objc_getClass("CHSToolServiceConnection") ?: objc_getClass("CHSChronoServicesToolConnection");
                SEL sharedSel = sel_registerName("sharedInstance"), reloadSel = sel_registerName("reloadTimelinesOfKind:containedIn:reason:completion:");
                id service = [serviceClass respondsToSelector:sharedSel] ? ((id (*)(id, SEL))objc_msgSend)(serviceClass, sharedSel) : nil;
                if (![service respondsToSelector:reloadSel]) return;
                for (NSString *kind in kinds) {
                    ((void (*)(id, SEL, id, id, id, id))objc_msgSend)(service, reloadSel, kind, @"com.saihgupr.remotecompanion", @"rc-widget-update", ^(__unused NSError *error) {});
                }
                SRLogMin(@"[RCWidget] Refreshed %lu returned widget(s)", (unsigned long)kinds.count);
            } @catch (NSException *exception) {
                SRLogMin(@"[RCWidget] Could not refresh the returned widgets: %@", exception.reason);
            }
        });
    }
}

// Gives the running SpringBoard the layout with the widgets back in it. Writing its file before it starts
// isn't enough: a layout tweak such as Atria keeps its own copy and loads that instead.
static void rc_places_restore(NSDictionary *saved) {
    static int attempts = 0;
    if (attempts++ >= 3) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            Class controllerClass = objc_getClass("SBIconController");
            SEL sharedSel = sel_registerName("sharedInstance"), managerSel = sel_registerName("iconManager"), modelSel = sel_registerName("iconModel");
            SEL importSel = sel_registerName("importIconState:"), saveSel = sel_registerName("saveIconStateIfNeeded");
            id controller = [controllerClass respondsToSelector:sharedSel] ? ((id (*)(id, SEL))objc_msgSend)(controllerClass, sharedSel) : nil;
            id manager = [controller respondsToSelector:managerSel] ? ((id (*)(id, SEL))objc_msgSend)(controller, managerSel) : nil;
            id model = [manager respondsToSelector:modelSel] ? ((id (*)(id, SEL))objc_msgSend)(manager, modelSel) : nil;
            if (![model respondsToSelector:importSel]) {
                SRLogMin(@"[RCWidget] Can't put widgets back on this iOS version");
                return;
            }
            if ([model respondsToSelector:saveSel]) ((BOOL (*)(id, SEL))objc_msgSend)(model, saveSel);
            NSDictionary *layout = [NSDictionary dictionaryWithContentsOfFile:kLayoutPath];
            NSDictionary *merged = RCWidgetPlacesMerged(layout, saved[@"layout"]);
            if (merged) {
                ((void (*)(id, SEL, id))objc_msgSend)(model, importSel, merged);
                SRLogMin(@"[RCWidget] Put back the widgets iOS removed while RC wasn't there");
                // Today View on iOS 15 keeps its height, and what's below covers the widgets
                SEL todaySel = sel_registerName("todayViewControllers");
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{
                    id today = [manager respondsToSelector:todaySel] ? ((id (*)(id, SEL))objc_msgSend)(manager, todaySel) : nil;
                    if (![today conformsToProtocol:@protocol(NSFastEnumeration)]) return;
                    for (UIViewController *controller in today) rc_places_resize_lists(controller.viewIfLoaded);
                });
                rc_places_refresh(merged);
            } else if (layout && !rc_places_has_ours(layout)) {
                // There's no place left for them: they don't appear out of nowhere some day
                [[NSFileManager defaultManager] removeItemAtPath:kSavedPath error:nil];
            }
        } @catch (NSException *exception) {
            SRLogMin(@"[RCWidget] Could not put the widgets back: %@", exception.reason);
        }
    });
}

// Notes on the layout's file that it was saved with RC running: what's missing from it was removed by hand.
// The note names the file, as a new one may take it over.
static const char *const kSeenName = "com.saihgupr.remotecompanion.seen";

static NSString *rc_places_file(void) {
    struct stat info;
    if (stat(kLayoutPath.fileSystemRepresentation, &info) != 0) return nil;
    return [NSString stringWithFormat:@"%llu %ld.%ld", (unsigned long long)info.st_ino, (long)info.st_mtimespec.tv_sec, info.st_mtimespec.tv_nsec];
}

static void rc_places_mark_seen(void) {
    const char *file = rc_places_file().UTF8String;
    if (file) setxattr(kLayoutPath.fileSystemRepresentation, kSeenName, file, strlen(file), 0, 0);
}

static BOOL sSeen; // as the layout was when SpringBoard started

void RCWidgetPlacesStart(void) {
    char text[96] = { 0 };
    sSeen = getxattr(kLayoutPath.fileSystemRepresentation, kSeenName, text, sizeof(text) - 1, 0, 0) > 0 && [@(text) isEqual:rc_places_file()];
}

static void rc_places_check(BOOL appWasGone, BOOL first) {
    NSDictionary *layout = [NSDictionary dictionaryWithContentsOfFile:kLayoutPath];
    if (![layout[@"iconLists"] isKindOfClass:[NSArray class]]) return;
    NSDictionary *saved = [NSDictionary dictionaryWithContentsOfFile:kSavedPath];
    // Without the tweak, as in safe mode, iOS can remove the ones of one row and keep the others
    BOOL running = rc_places_app_exists() && [saved[@"session"] isEqual:rc_places_session()] && ![saved[@"dropped"] boolValue];
    if (first && saved && !(running && sSeen) && UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPhone && (running || rc_places_has_ours(layout))) {
        NSDictionary *rows = rc_places_rows(saved[@"layout"]);
        if (RCWidgetPlacesMerged(layout, rows)) {
            rc_places_restore(@{ @"layout": rows });
            return;
        }
    }
    if (rc_places_has_ours(layout)) {
        NSDictionary *next = @{ @"session": rc_places_session(), @"dropped": @NO, @"layout": layout };
        if (![next isEqual:saved]) rc_places_write(next, kSavedPath);
        return;
    }
    if (!saved) return;
    // Missing since a restart, or since the app was: iOS removed them. Else they were removed by hand.
    BOOL exists = rc_places_app_exists();
    BOOL dropped = !exists || appWasGone || [saved[@"dropped"] boolValue] || ![saved[@"session"] isEqual:rc_places_session()];
    if (!dropped) {
        [[NSFileManager defaultManager] removeItemAtPath:kSavedPath error:nil];
        return;
    }
    if (![saved[@"dropped"] boolValue]) {
        NSMutableDictionary *kept = [saved mutableCopy];
        kept[@"dropped"] = @YES;
        rc_places_write(kept, kSavedPath);
        SRLogMin(@"[RCWidget] iOS removed the widgets, keeping their places");
    }
    if (exists) rc_places_restore(saved);
}

void RCWidgetPlacesWatch(void) {
    static dispatch_source_t source;
    static BOOL waiting = NO, appWasGone = NO; // on the queue
    if (source) return;
    int folder = open(kLayoutFolder.fileSystemRepresentation, O_EVTONLY);
    if (folder < 0) return;
    dispatch_queue_t queue = dispatch_queue_create("com.saihgupr.remotecompanion.widgetplaces", dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_UTILITY, 0));
    source = dispatch_source_create(DISPATCH_SOURCE_TYPE_VNODE, (uintptr_t)folder, DISPATCH_VNODE_WRITE, queue);
    dispatch_source_set_event_handler(source, ^{
        if (!rc_places_app_exists()) appWasGone = YES; // it may be back in a moment, as when it's reinstalled
        // Right away: a respring can come before the check below
        if (!appWasGone) rc_places_mark_seen();
        if (waiting) return;
        waiting = YES;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), queue, ^{
            waiting = NO;
            rc_places_check(appWasGone, NO);
            appWasGone = NO;
        });
    });
    dispatch_async(queue, ^{ rc_places_check(NO, YES); }); // before the first change is noted
    dispatch_resume(source);
}
