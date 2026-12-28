#import "RCHapticPattern.h"
#import <AudioToolbox/AudioToolbox.h>
#import <dlfcn.h>

static const NSUInteger RCHapticMaxSteps = 64;
static const NSInteger RCHapticMaxPause = 5000;
static const NSInteger RCHapticMinHold = 50;
static const NSInteger RCHapticMaxHold = 3000;
static const NSTimeInterval RCHapticMaxLength = 15.0;
// A touch at least this long is a hold when a rhythm is recorded
static const NSTimeInterval RCHapticHoldTouch = 0.2;

static NSUInteger s_playing = 0;

@implementation RCHapticPattern

+ (NSArray<NSString *> *)names {
    return @[@"light", @"medium", @"heavy", @"double", @"triple", @"success", @"warning", @"error", @"long"];
}

+ (NSDictionary<NSString *, NSString *> *)namedSteps {
    static NSDictionary *steps;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        steps = @{
            @"light": @"light",
            @"medium": @"tap",
            @"heavy": @"heavy",
            @"double": @"tap 130 tap",
            @"triple": @"tap 130 tap 130 tap",
            @"success": @"light 140 heavy",
            @"warning": @"heavy 220 light",
            @"error": @"tap 90 tap 90 tap 160 heavy",
            @"long": @"hold:600",
        };
    });
    return steps;
}

// The steps tidied ("tap 120 tap"), nil when a word isn't one or there's nothing to play
+ (NSString *)tidySteps:(NSString *)text {
    NSMutableArray<NSString *> *out = [NSMutableArray array];
    NSUInteger played = 0;
    NSCharacterSet *notDigits = [[NSCharacterSet characterSetWithCharactersInString:@"0123456789"] invertedSet];
    for (NSString *word in [text componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@" ,\t\n"]]) {
        if (!word.length) continue;
        BOOL hold = [word hasPrefix:@"hold:"];
        NSString *digits = hold ? [word substringFromIndex:5] : word;
        BOOL number = digits.length > 0 && digits.length <= 6 && [digits rangeOfCharacterFromSet:notDigits].location == NSNotFound;
        if (hold) {
            if (!number) return nil;
            [out addObject:[NSString stringWithFormat:@"hold:%ld", (long)MIN(MAX(digits.integerValue, RCHapticMinHold), RCHapticMaxHold)]];
            played++;
        } else if (number) {
            if (!played) continue; // nothing to pause after yet
            [out addObject:[NSString stringWithFormat:@"%ld", (long)MIN(digits.integerValue, RCHapticMaxPause)]];
        } else if ([@[@"light", @"tap", @"heavy"] containsObject:word]) {
            [out addObject:word];
            played++;
        } else {
            return nil;
        }
        if (played >= RCHapticMaxSteps) break;
    }
    // A pause at the end waits for nothing
    while (out.count && [out.lastObject rangeOfCharacterFromSet:notDigits].location == NSNotFound) [out removeLastObject];
    return played ? [out componentsJoinedByString:@" "] : nil;
}

+ (NSString *)normalized:(id)pattern {
    if (![pattern isKindOfClass:[NSString class]]) return nil;
    NSString *text = [[(NSString *)pattern stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString];
    if ([text isEqualToString:@"none"] || [self namedSteps][text]) return text;
    if (![text hasPrefix:@"pattern "]) return nil;
    NSString *steps = [self tidySteps:[text substringFromIndex:8]];
    return steps ? [@"pattern " stringByAppendingString:steps] : nil;
}

+ (NSString *)displayName:(NSString *)pattern {
    NSString *known = [self normalized:pattern];
    if (!known) return @"Medium";
    return [known hasPrefix:@"pattern "] ? @"Custom" : known.capitalizedString;
}

+ (NSArray<NSDictionary *> *)stepsForPattern:(NSString *)pattern {
    NSString *known = [self normalized:pattern];
    NSString *text = [known hasPrefix:@"pattern "] ? [known substringFromIndex:8] : (known ? [self namedSteps][known] : nil);
    NSMutableArray *steps = [NSMutableArray array];
    NSTimeInterval at = 0;
    for (NSString *word in [text componentsSeparatedByString:@" "]) {
        if (at > RCHapticMaxLength) break;
        if ([word hasPrefix:@"hold:"]) {
            NSTimeInterval length = [word substringFromIndex:5].integerValue / 1000.0;
            [steps addObject:@{ @"kind": @"hold", @"start": @(at), @"length": @(length) }];
            at += length;
        } else if ([[NSCharacterSet decimalDigitCharacterSet] characterIsMember:[word characterAtIndex:0]]) {
            at += word.integerValue / 1000.0;
        } else {
            [steps addObject:@{ @"kind": word, @"start": @(at), @"length": @0 }];
        }
    }
    return steps;
}

+ (NSString *)detailText:(NSString *)pattern {
    if (![[self normalized:pattern] hasPrefix:@"pattern "]) return nil;
    NSArray<NSDictionary *> *steps = [self stepsForPattern:pattern];
    NSDictionary *last = steps.lastObject;
    double length = [last[@"start"] doubleValue] + [last[@"length"] doubleValue];
    NSString *count = steps.count == 1 ? @"1 tap" : [NSString stringWithFormat:@"%lu taps", (unsigned long)steps.count];
    return length < 0.05 ? count : [NSString stringWithFormat:@"%@, %.1f s", count, length];
}

+ (NSString *)patternFromTouches:(NSArray<NSDictionary *> *)touches {
    NSMutableArray<NSString *> *words = [NSMutableArray array];
    NSTimeInterval previousEnd = 0;
    for (NSDictionary *touch in touches) {
        NSTimeInterval start = [touch[@"start"] doubleValue], length = [touch[@"length"] doubleValue];
        if (words.count) [words addObject:[NSString stringWithFormat:@"%ld", (long)lround(MAX(start - previousEnd, 0) * 1000)]];
        BOOL hold = length >= RCHapticHoldTouch;
        [words addObject:hold ? [NSString stringWithFormat:@"hold:%ld", (long)lround(length * 1000)] : @"tap"];
        previousEnd = hold ? start + length : start;
    }
    return words.count ? [self normalized:[@"pattern " stringByAppendingString:[words componentsJoinedByString:@" "]]] : nil;
}

#pragma mark - Command

+ (BOOL)isHapticCommand:(NSString *)command {
    if (![command isKindOfClass:[NSString class]]) return NO;
    NSString *lower = command.lowercaseString;
    return [lower isEqualToString:@"haptic"] || [lower hasPrefix:@"haptic "];
}

+ (NSString *)patternForCommand:(NSString *)command {
    if (![self isHapticCommand:command]) return nil;
    NSString *rest = [[command substringFromIndex:6] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return rest.length ? [self normalized:rest] : @"medium";
}

+ (NSString *)commandForPattern:(NSString *)pattern {
    NSString *known = [self normalized:pattern] ?: @"medium";
    return [known isEqualToString:@"medium"] ? @"haptic" : [@"haptic " stringByAppendingString:known];
}

#pragma mark - Playing

// A buzz of a given length. The system call takes a vibration pattern; where it's missing, a plain tap plays.
+ (void)buzz:(NSInteger)milliseconds {
    static void (*playWithVibration)(SystemSoundID, id, NSDictionary *);
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        playWithVibration = (void (*)(SystemSoundID, id, NSDictionary *))dlsym(RTLD_DEFAULT, "AudioServicesPlaySystemSoundWithVibration");
    });
    if (!playWithVibration) {
        AudioServicesPlaySystemSound(1520);
        return;
    }
    playWithVibration(kSystemSoundID_Vibrate, nil, @{ @"Intensity": @1.0, @"VibePattern": @[@YES, @(milliseconds)] });
}

+ (void)playKind:(NSString *)kind length:(NSTimeInterval)length {
    if ([kind isEqualToString:@"light"]) AudioServicesPlaySystemSound(1519);
    else if ([kind isEqualToString:@"tap"]) AudioServicesPlaySystemSound(1520);
    else if ([kind isEqualToString:@"heavy"]) [self buzz:45];
    else [self buzz:lround(length * 1000)];
}

+ (void)play:(NSString *)pattern {
    NSUInteger playing = ++s_playing;
    for (NSDictionary *step in [self stepsForPattern:pattern]) {
        NSTimeInterval start = [step[@"start"] doubleValue];
        NSString *kind = step[@"kind"];
        NSTimeInterval length = [step[@"length"] doubleValue];
        if (start <= 0) {
            [self playKind:kind length:length];
            continue;
        }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(start * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (playing == s_playing) [self playKind:kind length:length];
        });
    }
}

+ (void)stop {
    s_playing++;
}

@end
