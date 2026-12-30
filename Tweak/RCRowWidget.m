#import "RCRowWidget.h"
#import <UIKit/UIKit.h>
#import <dlfcn.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <sys/sysctl.h>

#ifdef RC_ROW_SIMULATOR
static void rc_row_hook(Class c, SEL s, IMP n, IMP *o) {
    Method m = class_getInstanceMethod(c, s);
    *o = method_getImplementation(m);
    if (!class_addMethod(c, s, n, method_getTypeEncoding(m))) method_setImplementation(m, n);
}
#else
#import <substrate.h>
#define rc_row_hook(c, s, n, o) MSHookMessageEx(c, s, n, o)
#endif

typedef struct { unsigned short columns, rows; } RCGridSize;
// iOS 17 and older: small, medium, large, News, extra large
typedef struct { RCGridSize sizes[5]; } RCGridSizes;
typedef struct { CGSize size; double scale, radius; } RCImageInfo;

static NSString *const kButtonsKind = @"com.saihgupr.remotecompanion.widget.buttons.";

// The size classes: numbers up to iOS 17, objects from 18
static BOOL sObjects;
static id sDefault, sMedium, sRow;
static const NSUInteger kMedium = 2, kRow = 4;

#pragma mark - Layouts

static void rc_row_configure(id config) {
    NSUInteger one = 1;
    RCImageInfo icon, row;
    if (sObjects) {
        id allowed = ((id (*)(id, SEL))objc_msgSend)(config, @selector(supportedIconGridSizeClasses));
        BOOL (*has)(id, SEL, id) = (void *)objc_msgSend;
        if (!has(allowed, @selector(containsGridSizeClass:), sMedium) || has(allowed, @selector(containsGridSizeClass:), sRow)) return;
        for (NSString *name in @[@"iconGridSizeClassSizes", @"rotatedIconGridSizeClassSizes"]) {
            if (![config respondsToSelector:NSSelectorFromString(name)]) continue;
            id sizes = [((id (*)(id, SEL))objc_msgSend)(config, NSSelectorFromString(name)) mutableCopy];
            if (!sizes) continue;
            RCGridSize size = ((RCGridSize (*)(id, SEL, id))objc_msgSend)(sizes, @selector(gridSizeForGridSizeClass:), sMedium);
            size.rows = one;
            ((void (*)(id, SEL, RCGridSize, id))objc_msgSend)(sizes, @selector(setGridSize:forGridSizeClass:), size, sRow);
            [config setValue:sizes forKey:name];
        }
        [config setValue:((id (*)(id, SEL, id))objc_msgSend)(allowed, @selector(gridSizeClassSetByAddingGridSizeClass:), sRow) forKey:@"supportedIconGridSizeClasses"];
        RCImageInfo (*info)(id, SEL, id) = (void *)[config methodForSelector:@selector(iconImageInfoForGridSizeClass:)];
        row = info(config, @selector(iconImageInfoForGridSizeClass:), sMedium);
        icon = ((RCImageInfo (*)(id, SEL))[config methodForSelector:@selector(iconImageInfo)])(config, @selector(iconImageInfo));
        row.size.height = icon.size.height;
        row.radius = icon.radius;
        ((void (*)(id, SEL, RCImageInfo, id))objc_msgSend)(config, @selector(setIconImageInfo:forGridSizeClass:), row, sRow);
        // iOS 18 and later also have one for each orientation
        SEL get = @selector(iconImageInfoForGridSizeClass:orientation:), set = @selector(setIconImageInfo:forGridSizeClass:orientation:);
        if ([config respondsToSelector:get] && [config respondsToSelector:set]) {
            RCImageInfo (*turned)(id, SEL, id, NSInteger) = (void *)[config methodForSelector:get];
            for (NSInteger orientation = UIInterfaceOrientationPortrait; orientation <= UIInterfaceOrientationLandscapeLeft; orientation++) {
                row = turned(config, get, sMedium, orientation);
                icon = turned(config, get, sDefault, orientation);
                row.size.height = icon.size.height;
                row.radius = icon.radius;
                ((void (*)(id, SEL, RCImageInfo, id, NSInteger))objc_msgSend)(config, set, row, sRow, orientation);
            }
        }
        return;
    }
    NSUInteger allowed = ((NSUInteger (*)(id, SEL))objc_msgSend)(config, @selector(supportedIconGridSizeClasses));
    if (!(allowed & (one << kMedium)) || (allowed & (one << kRow))) return;
    RCGridSizes sizes = ((RCGridSizes (*)(id, SEL))[config methodForSelector:@selector(iconGridSizeClassSizes)])(config, @selector(iconGridSizeClassSizes));
    sizes.sizes[4] = (RCGridSize){sizes.sizes[1].columns, one};
    ((void (*)(id, SEL, RCGridSizes))objc_msgSend)(config, @selector(setIconGridSizeClassSizes:), sizes);
    ((void (*)(id, SEL, NSUInteger))objc_msgSend)(config, @selector(setSupportedIconGridSizeClasses:), allowed | (one << kRow));
    RCImageInfo (*info)(id, SEL, NSUInteger) = (void *)[config methodForSelector:@selector(iconImageInfoForGridSizeClass:)];
    row = info(config, @selector(iconImageInfoForGridSizeClass:), kMedium);
    icon = info(config, @selector(iconImageInfoForGridSizeClass:), 0);
    row.size.height = icon.size.height;
    row.radius = icon.radius;
    ((void (*)(id, SEL, RCImageInfo, NSUInteger))objc_msgSend)(config, @selector(setIconImageInfo:forGridSizeClass:), row, kRow);
}

static id (*orig_layout)(id, SEL, id);
static id rc_row_layout(id self, SEL _cmd, id config) {
    @try { rc_row_configure(config); }
    @catch (NSException *e) { NSLog(@"[RemoteCompanion] One-row widgets are off: %@", e); }
    return orig_layout(self, _cmd, config);
}

#pragma mark - Icons

static BOOL rc_row_is_ours(id widget) {
    if (![widget respondsToSelector:@selector(kind)]) return NO;
    NSString *kind = ((id (*)(id, SEL))objc_msgSend)(widget, @selector(kind));
    return [kind isKindOfClass:[NSString class]] && [kind hasPrefix:kButtonsKind];
}

static BOOL rc_row_can_use(id icon) {
    if (!sRow || ![icon isKindOfClass:objc_getClass("SBWidgetIcon")]) return NO;
    NSArray *widgets = ((id (*)(id, SEL))objc_msgSend)(icon, @selector(iconDataSources));
    for (id widget in widgets) if (!rc_row_is_ours(widget)) return NO;
    return widgets.count > 0;
}

// While a saved layout is read, iOS asks before the icon has its widget
static BOOL rc_row_may_be_ours(id icon) {
    return ![((id (*)(id, SEL))objc_msgSend)(icon, @selector(iconDataSources)) count] || rc_row_can_use(icon);
}

static NSUInteger (*orig_supported)(id, SEL);
static NSUInteger rc_row_supported(id self, SEL _cmd) {
    NSUInteger allowed = orig_supported(self, _cmd), row = (NSUInteger)1 << kRow;
    return rc_row_may_be_ours(self) ? allowed | row : allowed & ~row;
}

static id (*orig_supported_set)(id, SEL);
static id rc_row_supported_set(id self, SEL _cmd) {
    SEL change = rc_row_may_be_ours(self) ? @selector(gridSizeClassSetByAddingGridSizeClass:) : @selector(gridSizeClassSetByRemovingGridSizeClass:);
    return ((id (*)(id, SEL, id))objc_msgSend)(orig_supported_set(self, _cmd), change, sRow);
}

// iOS 18 and later ask the widget as well
static id (*orig_widget_sizes)(id, SEL, id);
static id rc_row_widget_sizes(id self, SEL _cmd, id icon) {
    id allowed = orig_widget_sizes(self, _cmd, icon);
    return allowed && rc_row_is_ours(self) ? ((id (*)(id, SEL, id))objc_msgSend)(allowed, @selector(gridSizeClassSetByAddingGridSizeClass:), sRow) : allowed;
}

// It then drops widgets that are gone from the phone, or not made for the size. Ours is made for medium.
static BOOL (*orig_valid)(id, SEL, id, id);
static BOOL rc_row_valid(id self, SEL _cmd, id widget, id size) {
    return orig_valid(self, _cmd, widget, [size isEqual:sRow] && rc_row_is_ours(widget) ? sMedium : size);
}

// The Add Widget screen offers a widget in the sizes it's made for. Others, such as Calendar, are made for
// extra large too, but not for one row.
static void rc_row_hook_gallery(Class descriptor) {
    SEL offered = @selector(sbh_supportedSizeClasses);
    if (![descriptor instancesRespondToSelector:offered]) return;
    __block IMP orig = NULL;
    // iOS 18 has its new size classes elsewhere, but still numbers here
    BOOL objects = method_getTypeEncoding(class_getInstanceMethod(descriptor, offered))[0] == '@';
    IMP mine = objects ? imp_implementationWithBlock(^id (id self) {
        id sizes = ((id (*)(id, SEL))orig)(self, offered);
        return !sizes || rc_row_is_ours(self) ? sizes : ((id (*)(id, SEL, id))objc_msgSend)(sizes, @selector(gridSizeClassSetByRemovingGridSizeClass:), sRow);
    }) : imp_implementationWithBlock(^NSUInteger (id self) {
        NSUInteger sizes = ((NSUInteger (*)(id, SEL))orig)(self, offered);
        return rc_row_is_ours(self) ? sizes : sizes & ~((NSUInteger)1 << kRow);
    });
    IMP old = NULL;
    rc_row_hook(descriptor, offered, mine, &old);
    orig = old;
}

#pragma mark - Setup

void RCRowWidgetInstall(void) {
    if (sRow) return;
    // On iPad, extra large is a size of its own. Too early here to ask UIDevice.
    char model[32] = { 0 };
    size_t length = sizeof(model) - 1;
    if (sysctlbyname("hw.machine", model, &length, NULL, 0) != 0 || strncmp(model, "iPad", 4) == 0) return;
    Class layout = objc_getClass("SBIconListGridLayout"), config = objc_getClass("SBIconListGridLayoutConfiguration"), icon = objc_getClass("SBWidgetIcon");
    SEL init = @selector(initWithLayoutConfiguration:), supported = @selector(supportedGridSizeClasses);
    if (![layout instancesRespondToSelector:init] || ![icon instancesRespondToSelector:supported] ||
        ![config instancesRespondToSelector:@selector(setSupportedIconGridSizeClasses:)] || ![config instancesRespondToSelector:@selector(setIconImageInfo:forGridSizeClass:)]) return;
    const char *type = method_getTypeEncoding(class_getInstanceMethod(icon, supported));
    sObjects = type[0] == '@';
    if (sObjects) {
        NSString *__unsafe_unretained *medium = (NSString *__unsafe_unretained *)dlsym(RTLD_DEFAULT, "SBHIconGridSizeClassMedium");
        NSString *__unsafe_unretained *normal = (NSString *__unsafe_unretained *)dlsym(RTLD_DEFAULT, "SBHIconGridSizeClassDefault");
        NSString *__unsafe_unretained *large = (NSString *__unsafe_unretained *)dlsym(RTLD_DEFAULT, "SBHIconGridSizeClassExtraLarge");
        if (!normal || !medium || !large) return;
        sDefault = *normal;
        sMedium = *medium;
        sRow = *large;
    } else {
        // The sizes are a struct this has to match exactly
        if (type[0] != 'Q' || !strstr(method_getTypeEncoding(class_getInstanceMethod(config, @selector(iconGridSizeClassSizes))) ?: "",
            "{SBHIconGridSizeClassSizes={SBHIconGridSize=SS}{SBHIconGridSize=SS}{SBHIconGridSize=SS}{SBHIconGridSize=SS}{SBHIconGridSize=SS}}")) return;
        sMedium = @(kMedium);
        sRow = @(kRow);
    }
    rc_row_hook(layout, init, (IMP)rc_row_layout, (IMP *)&orig_layout);
    if (sObjects) rc_row_hook(icon, supported, (IMP)rc_row_supported_set, (IMP *)&orig_supported_set);
    else rc_row_hook(icon, supported, (IMP)rc_row_supported, (IMP *)&orig_supported);
    Class widget = objc_getClass("SBHWidget");
    SEL sizes = @selector(supportedGridSizeClassesForIcon:);
    if (sObjects && [widget instancesRespondToSelector:sizes]) rc_row_hook(widget, sizes, (IMP)rc_row_widget_sizes, (IMP *)&orig_widget_sizes);
    Class manager = objc_getClass("SBHIconManager");
    SEL valid = @selector(isWidgetValid:iconSizeClass:);
    if (sObjects && [manager instancesRespondToSelector:valid]) rc_row_hook(manager, valid, (IMP)rc_row_valid, (IMP *)&orig_valid);
    // One widget (Avocado on iOS 15), and a stack
    for (NSString *name in @[@"CHSWidgetDescriptor", @"CHSAvocadoDescriptor", @"SBHWidgetStackDescriptor"]) rc_row_hook_gallery(NSClassFromString(name));
}
