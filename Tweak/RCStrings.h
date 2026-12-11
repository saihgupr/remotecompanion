#import <Foundation/Foundation.h>

// Tweak-side display localization. The tweak runs in SpringBoard, not in the
// app bundle, so it reads the same zh-Hans Localizable.strings the package
// ships under Application Support (falling back to the app bundle copy).
// English text is its own key; missing entries show the English original.
// Only wrap text a person reads, never commands, keys, or stored values.
static inline NSDictionary *RCTweakStrings(void) {
    static NSDictionary *dict;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        dict = @{};
        NSString *lang = [[NSLocale preferredLanguages] firstObject] ?: @"";
        if (![lang hasPrefix:@"zh"]) return;
        NSArray *paths = @[
            @"/var/jb/Library/Application Support/RemoteCompanion/zh-Hans.lproj/Localizable.strings",
            @"/Library/Application Support/RemoteCompanion/zh-Hans.lproj/Localizable.strings",
            @"/var/jb/Applications/RemoteCompanion.app/zh-Hans.lproj/Localizable.strings",
            @"/Applications/RemoteCompanion.app/zh-Hans.lproj/Localizable.strings",
        ];
        for (NSString *path in paths) {
            NSDictionary *loaded = [NSDictionary dictionaryWithContentsOfFile:path];
            if (loaded.count) { dict = loaded; break; }
        }
    });
    return dict;
}

static inline NSString *RCTranslate(NSString *key) {
    if (!key.length) return key;
    NSString *value = RCTweakStrings()[key];
    return value.length ? value : key;
}

#define RCLocalizedT(string) RCTranslate(string)
