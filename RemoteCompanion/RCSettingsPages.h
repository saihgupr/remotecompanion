#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Pages of the Settings app that "open settings <page>" can open. The Web UI has the same list (RC_SETTINGS_PAGES).
@interface RCSettingsPages : NSObject
/// @[ title, @[ page ] ], each page @{ "name", "page" (its word in the command), "path", "icon" }
+ (NSArray<NSArray *> *)sections;
/// The page by its word or its name, in any case
+ (nullable NSDictionary<NSString *, NSString *> *)pageNamed:(NSString *)name;
/// What comes after "open settings " in a command, else nil
+ (nullable NSString *)pageNameInCommand:(NSString *)command;
@end

NS_ASSUME_NONNULL_END
