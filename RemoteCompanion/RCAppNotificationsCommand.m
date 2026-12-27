#import "RCAppNotificationsCommand.h"

static NSString *RCANTrim(NSString *text) {
    if (![text isKindOfClass:[NSString class]]) return @"";
    return [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

static NSArray<NSString *> *RCANUniqueApps(NSArray *items) {
    if (![items isKindOfClass:[NSArray class]]) return @[];
    NSMutableArray<NSString *> *out = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (id raw in items) {
        if (![raw isKindOfClass:[NSString class]]) continue;
        NSString *item = RCANTrim((NSString *)raw);
        if (item.length == 0) continue;
        NSString *low = [item lowercaseString];
        if ([low isEqualToString:@"all"] || [low isEqualToString:@"any"] || [low isEqualToString:@"*"]) {
            return @[];
        }
        if ([seen containsObject:low]) continue;
        [seen addObject:low];
        [out addObject:item];
    }
    return [out copy];
}

static NSString *RCANNormalizeMode(NSString *mode) {
    NSString *low = [RCANTrim(mode ?: @"") lowercaseString];
    if ([low isEqualToString:@"unmute"] || [low isEqualToString:@"enable"] || [low isEqualToString:@"on"]) {
        return @"unmute";
    }
    if ([low isEqualToString:@"toggle"]) {
        return @"toggle";
    }
    return @"mute";
}

static NSArray<NSString *> *RCANTokenize(NSString *input) {
    NSMutableArray<NSString *> *tokens = [NSMutableArray array];
    NSMutableString *current = [NSMutableString string];
    BOOL inDouble = NO;
    BOOL inSingle = NO;
    BOOL hasToken = NO;

    for (NSUInteger i = 0; i < input.length; i++) {
        unichar c = [input characterAtIndex:i];
        if ((inDouble || c != '\'') && !inSingle && c == '\\' && i + 1 < input.length) {
            [current appendFormat:@"%C", [input characterAtIndex:++i]];
            hasToken = YES;
            continue;
        }
        if (c == '"' && !inSingle) {
            inDouble = !inDouble;
            hasToken = YES;
            continue;
        }
        if (c == '\'' && !inDouble) {
            inSingle = !inSingle;
            hasToken = YES;
            continue;
        }
        if (!inDouble && !inSingle && [[NSCharacterSet whitespaceAndNewlineCharacterSet] characterIsMember:c]) {
            if (hasToken) {
                [tokens addObject:[current copy]];
                [current setString:@""];
                hasToken = NO;
            }
            continue;
        }
        [current appendFormat:@"%C", c];
        hasToken = YES;
    }
    if (hasToken) [tokens addObject:[current copy]];
    return [tokens copy];
}

static BOOL RCANExtractPayload(NSString *command, NSString **payloadOut) {
    if (payloadOut) *payloadOut = nil;
    if (![command isKindOfClass:[NSString class]]) return NO;
    NSString *trimmed = RCANTrim(command);
    NSString *lower = [trimmed lowercaseString];
    if ([lower isEqualToString:@"app-notifications"]) {
        if (payloadOut) *payloadOut = @"";
        return YES;
    }
    if ([lower hasPrefix:@"app-notifications "]) {
        if (payloadOut) *payloadOut = RCANTrim([trimmed substringFromIndex:18]);
        return YES;
    }
    return NO;
}

@implementation RCAppNotificationsCommand

+ (BOOL)isAppNotificationsCommand:(NSString *)command {
    return RCANExtractPayload(command, NULL);
}

+ (instancetype)commandWithString:(NSString *)command {
    NSString *payload = nil;
    if (!RCANExtractPayload(command, &payload)) return nil;
    if (payload.length == 0) {
        return [[self alloc] initWithMode:@"mute" apps:@[] durationSeconds:0];
    }

    if ([payload hasPrefix:@"{"]) {
        NSData *data = [payload dataUsingEncoding:NSUTF8StringEncoding];
        id parsed = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        if ([parsed isKindOfClass:[NSDictionary class]]) {
            NSDictionary *dict = (NSDictionary *)parsed;
            NSString *mode = [dict[@"mode"] isKindOfClass:[NSString class]] ? dict[@"mode"] : @"mute";
            NSMutableArray *rawApps = [NSMutableArray array];
            if ([dict[@"apps"] isKindOfClass:[NSArray class]]) {
                [rawApps addObjectsFromArray:dict[@"apps"]];
            } else if ([dict[@"app"] isKindOfClass:[NSString class]]) {
                [rawApps addObject:dict[@"app"]];
            }
            NSInteger duration = [dict[@"duration"] isKindOfClass:[NSNumber class]] ? [dict[@"duration"] integerValue] : 0;
            return [[self alloc] initWithMode:mode apps:rawApps durationSeconds:MAX(0, duration)];
        }
    }

    NSArray<NSString *> *tokens = RCANTokenize(payload);
    if (tokens.count == 0) {
        return [[self alloc] initWithMode:@"mute" apps:@[] durationSeconds:0];
    }
    NSString *first = [tokens[0] lowercaseString];
    if ([first isEqualToString:@"list"] || [first isEqualToString:@"status"]) {
        return nil;
    }
    if (![@[@"mute", @"unmute", @"toggle", @"disable", @"enable", @"off", @"on"] containsObject:first]) {
        return nil;
    }

    NSString *mode = RCANNormalizeMode(first);
    NSMutableArray<NSString *> *apps = [NSMutableArray array];
    NSInteger duration = 0;

    for (NSUInteger i = 1; i < tokens.count; i++) {
        NSString *tok = tokens[i];
        NSString *low = [tok lowercaseString];
        if (([low isEqualToString:@"--duration"] || [low isEqualToString:@"--for"] || [low isEqualToString:@"-d"]) && i + 1 < tokens.count) {
            duration = [self parseDurationSeconds:tokens[++i]];
        } else if ([low hasPrefix:@"--duration="]) {
            duration = [self parseDurationSeconds:[tok substringFromIndex:11]];
        } else if (i == tokens.count - 1 && i >= 2 && [self parseDurationSeconds:tok] > 0 && ![tok containsString:@"."]) {
            duration = [self parseDurationSeconds:tok];
        } else if ([low isEqualToString:@"all"] || [low isEqualToString:@"any"] || [low isEqualToString:@"*"]) {
            [apps removeAllObjects];
        } else {
            [apps addObject:tok];
        }
    }

    return [[self alloc] initWithMode:mode apps:apps durationSeconds:duration];
}

- (instancetype)initWithMode:(NSString *)mode
                        apps:(NSArray<NSString *> *)apps
             durationSeconds:(NSInteger)durationSeconds {
    self = [super init];
    if (self) {
        _mode = RCANNormalizeMode(mode);
        _apps = RCANUniqueApps(apps ?: @[]);
        _durationSeconds = [_mode isEqualToString:@"unmute"] ? 0 : MAX(0, durationSeconds);
    }
    return self;
}

- (NSString *)string {
    NSMutableDictionary *dict = [NSMutableDictionary dictionary];
    dict[@"mode"] = self.mode ?: @"mute";
    if (self.apps.count > 0) dict[@"apps"] = self.apps;
    if (self.durationSeconds > 0 && ![self.mode isEqualToString:@"unmute"]) {
        dict[@"duration"] = @(self.durationSeconds);
    }
    NSData *json = [NSJSONSerialization dataWithJSONObject:dict
                                                   options:NSJSONWritingSortedKeys | NSJSONWritingWithoutEscapingSlashes
                                                     error:nil];
    NSString *jsonStr = json ? [[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding] : @"{}";
    return [@"app-notifications " stringByAppendingString:jsonStr ?: @"{}"];
}

#pragma mark - Duration

+ (NSInteger)parseDurationSeconds:(NSString *)text {
    NSString *raw = [RCANTrim(text ?: @"") lowercaseString];
    if (raw.length == 0 || [raw isEqualToString:@"0"] || [raw isEqualToString:@"forever"] || [raw isEqualToString:@"off"]) {
        return 0;
    }

    // Compound or suffixed form: e.g. 1h30m, 45m, 2h, 1d, 90s
    NSRegularExpression *rx = [NSRegularExpression regularExpressionWithPattern:@"(\\d+(?:\\.\\d+)?)\\s*(d|day|days|h|hr|hrs|hour|hours|m|min|mins|minute|minutes|s|sec|secs|second|seconds)"
                                                                        options:NSRegularExpressionCaseInsensitive
                                                                          error:nil];
    NSArray<NSTextCheckingResult *> *matches = [rx matchesInString:raw options:0 range:NSMakeRange(0, raw.length)];
    if (matches.count > 0) {
        double total = 0;
        for (NSTextCheckingResult *m in matches) {
            double val = [[raw substringWithRange:[m rangeAtIndex:1]] doubleValue];
            NSString *unit = [raw substringWithRange:[m rangeAtIndex:2]];
            if ([unit hasPrefix:@"d"]) total += val * 86400.0;
            else if ([unit hasPrefix:@"h"]) total += val * 3600.0;
            else if ([unit hasPrefix:@"m"]) total += val * 60.0;
            else total += val;
        }
        return MAX(0, (NSInteger)llround(total));
    }

    // Plain number with no unit: treat as minutes
    NSCharacterSet *digits = [NSCharacterSet characterSetWithCharactersInString:@"0123456789."];
    if ([[raw stringByTrimmingCharactersInSet:digits] length] == 0) {
        double mins = [raw doubleValue];
        return mins > 0 ? (NSInteger)llround(mins * 60.0) : 0;
    }
    return 0;
}

+ (NSString *)formatDurationSeconds:(NSInteger)seconds {
    if (seconds <= 0) return @"Until re-enabled";
    if (seconds < 60) return [NSString stringWithFormat:@"%ld sec", (long)seconds];
    if (seconds % 86400 == 0) {
        NSInteger days = seconds / 86400;
        return days == 1 ? @"1 day" : [NSString stringWithFormat:@"%ld days", (long)days];
    }
    NSInteger totalMins = (seconds + 59) / 60;
    if (totalMins < 60) return [NSString stringWithFormat:@"%ld min", (long)totalMins];
    NSInteger hours = totalMins / 60;
    NSInteger mins = totalMins % 60;
    if (mins == 0) return [NSString stringWithFormat:@"%ld hr", (long)hours];
    return [NSString stringWithFormat:@"%ld hr %ld min", (long)hours, (long)mins];
}

#pragma mark - Display

- (NSString *)actionTitle {
    if ([self.mode isEqualToString:@"unmute"]) return @"Unmute Notifications";
    if ([self.mode isEqualToString:@"toggle"]) return @"Toggle Notifications";
    return @"Mute Notifications";
}

- (NSString *)resolvedName:(NSString *)bundleId resolver:(NSString * _Nullable (^)(NSString *))resolver {
    NSString *name = resolver ? resolver(bundleId) : nil;
    return name.length > 0 ? name : bundleId;
}

- (NSString *)appsSummaryWithResolver:(NSString * _Nullable (^)(NSString *))resolver {
    if (self.apps.count == 0) return [self.mode isEqualToString:@"unmute"] ? @"All Apps" : @"Choose Apps";
    if (self.apps.count == 1) return [self resolvedName:self.apps[0] resolver:resolver];
    if (self.apps.count == 2) {
        return [NSString stringWithFormat:@"%@, %@",
                [self resolvedName:self.apps[0] resolver:resolver],
                [self resolvedName:self.apps[1] resolver:resolver]];
    }
    return [NSString stringWithFormat:@"%lu Apps", (unsigned long)self.apps.count];
}

- (NSString *)actionAccentTextWithResolver:(NSString * _Nullable (^)(NSString *))resolver {
    return [self appsSummaryWithResolver:resolver];
}

- (NSString *)actionDetailText {
    if (![self.mode isEqualToString:@"unmute"] && self.durationSeconds > 0) {
        return [NSString stringWithFormat:@"For %@", [RCAppNotificationsCommand formatDurationSeconds:self.durationSeconds]];
    }
    return nil;
}

- (NSString *)singleLineSummaryWithResolver:(NSString * _Nullable (^)(NSString *))resolver {
    NSString *apps = [self appsSummaryWithResolver:resolver];
    if (![self.mode isEqualToString:@"unmute"] && self.durationSeconds > 0) {
        return [NSString stringWithFormat:@"%@ (%@ · %@)",
                [self actionTitle], apps, [RCAppNotificationsCommand formatDurationSeconds:self.durationSeconds]];
    }
    return [NSString stringWithFormat:@"%@ (%@)", [self actionTitle], apps];
}

- (NSString *)bannerSubtitleWithResolver:(NSString * _Nullable (^)(NSString *))resolver {
    NSString *apps = [self appsSummaryWithResolver:resolver];
    if (![self.mode isEqualToString:@"unmute"] && self.durationSeconds > 0) {
        return [NSString stringWithFormat:@"%@ · %@", apps, [RCAppNotificationsCommand formatDurationSeconds:self.durationSeconds]];
    }
    return apps;
}

@end
