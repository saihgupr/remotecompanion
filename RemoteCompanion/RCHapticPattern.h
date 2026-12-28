#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Haptic patterns, shared by the app (picking and previewing) and the tweak (playing).
//
// A pattern is a name ("double"), or steps after the word pattern: "pattern tap 120 tap 300 hold:400".
// light, tap and heavy are single taps, hold:N buzzes for N ms, and a number is the pause in ms before
// the next step. "none" plays nothing. As an action it follows the haptic command: "haptic double".
@interface RCHapticPattern : NSObject

// Names in menu order, without none
+ (NSArray<NSString *> *)names;
// The pattern as it's stored (known name, or tidied steps), nil when it isn't one
+ (nullable NSString *)normalized:(nullable id)pattern;
// "Double", "Custom", "None"
+ (NSString *)displayName:(nullable NSString *)pattern;
// "3 taps, 0.4 s" for a custom one
+ (nullable NSString *)detailText:(nullable NSString *)pattern;

// Steps as dictionaries: kind ("light", "tap", "heavy", "hold"), start and length in seconds
+ (NSArray<NSDictionary *> *)stepsForPattern:(nullable NSString *)pattern;
// Touches (start and length in seconds) to a custom pattern: short ones are taps, longer ones hold
+ (nullable NSString *)patternFromTouches:(NSArray<NSDictionary *> *)touches;

// The haptic command: YES for "haptic" and "haptic ...", and the pattern it plays (nil if invalid)
+ (BOOL)isHapticCommand:(nullable NSString *)command;
+ (nullable NSString *)patternForCommand:(nullable NSString *)command;
+ (NSString *)commandForPattern:(NSString *)pattern;

// Main thread. A new pattern replaces the one still playing.
+ (void)play:(nullable NSString *)pattern;
+ (void)stop;

@end

NS_ASSUME_NONNULL_END
