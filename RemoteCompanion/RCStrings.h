#import <Foundation/Foundation.h>

// Display-time localization. The English text is its own lookup key:
// Localizable.strings (per language, e.g. zh-Hans.lproj) maps it to the
// translation, and a missing entry shows the English key unchanged.
// Only wrap text a person reads. Never wrap stored values, plist keys,
// comparison targets, or CLI output, those must stay exactly as written.
#define RCLocalized(string) NSLocalizedString(string, nil)
