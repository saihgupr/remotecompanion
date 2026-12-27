#import <Foundation/Foundation.h>

// How long a Focus stays on, as written after its name in "focus on|toggle <name>": "for 1h",
// "for 90 minutes", "for {minutes}m", "until evening", "until morning" or "until leave". Shared by
// the app, the tweak and the assistant.

// Seconds in "1h30m", "90 minutes", "1.5 hours"; 0 when it isn't a length of time
static inline NSTimeInterval RCFocusSeconds(NSString *text) {
    static NSRegularExpression *part;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        part = [NSRegularExpression regularExpressionWithPattern:@"\\G\\s*(\\d+(?:\\.\\d+)?|an?)\\s*(hours?|hrs?|h|minutes?|mins?|m)(?![a-z])\\s*(?:and\\s+)?|\\G(\\d+(?:\\.\\d+)?)(h|m)" options:NSRegularExpressionCaseInsensitive error:nil];
    });
    NSUInteger end = 0;
    NSTimeInterval total = 0;
    for (NSTextCheckingResult *match in [part matchesInString:text options:0 range:NSMakeRange(0, text.length)]) {
        NSUInteger group = [match rangeAtIndex:1].location != NSNotFound ? 1 : 3;
        NSString *count = [[text substringWithRange:[match rangeAtIndex:group]] lowercaseString];
        double value = [count hasPrefix:@"a"] ? 1 : count.doubleValue;
        BOOL hours = [[[text substringWithRange:[match rangeAtIndex:group + 1]] lowercaseString] hasPrefix:@"h"];
        total += value * (hours ? 3600 : 60);
        end = NSMaxRange(match.range);
    }
    return end == text.length ? total : 0;
}

// Splits "Work for 1h" into the Focus's name and its duration ("for 1h"); nil when it has none
static inline NSString *RCFocusSplitDuration(NSString *text, NSString **name) {
    static NSRegularExpression *until, *length;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        until = [NSRegularExpression regularExpressionWithPattern:@"^(.+?)\\s+until\\s+(?:(?:this\\s+|the\\s+)?(evening)|(?:tomorrow\\s+|the\\s+)?(morning)|(?:i\\s+)?(leave)(?:\\s+(?:here|this\\s+location|this\\s+place))?)$" options:NSRegularExpressionCaseInsensitive error:nil];
        length = [NSRegularExpression regularExpressionWithPattern:@"^(.+)\\s+for\\s+(.+)$" options:NSRegularExpressionCaseInsensitive error:nil];
    });
    NSString *trimmed = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSRange all = NSMakeRange(0, trimmed.length);
    if (name) *name = trimmed;
    NSTextCheckingResult *match = [until firstMatchInString:trimmed options:0 range:all];
    if (match) {
        if (name) *name = [trimmed substringWithRange:[match rangeAtIndex:1]];
        return [match rangeAtIndex:2].location != NSNotFound ? @"until evening" : [match rangeAtIndex:3].location != NSNotFound ? @"until morning" : @"until leave";
    }
    match = [length firstMatchInString:trimmed options:0 range:all];
    if (!match) return nil;
    NSString *time = [trimmed substringWithRange:[match rangeAtIndex:2]];
    if (RCFocusSeconds(time) <= 0 && [time rangeOfString:@"{"].location == NSNotFound) return nil;
    if (name) *name = [trimmed substringWithRange:[match rangeAtIndex:1]];
    return [@"for " stringByAppendingString:time];
}

// The duration as an action's name shows it: "for 1 Hour", "Until Evening"
static inline NSString *RCFocusDurationTitle(NSString *duration) {
    if ([duration isEqualToString:@"until evening"]) return @"Until This Evening";
    if ([duration isEqualToString:@"until morning"]) return @"Until Morning";
    if ([duration isEqualToString:@"until leave"]) return @"Until I Leave";
    NSString *time = [duration hasPrefix:@"for "] ? [duration substringFromIndex:4] : duration;
    NSInteger minutes = (NSInteger)round(RCFocusSeconds(time) / 60);
    if (minutes <= 0) return [@"for " stringByAppendingString:time ?: @""];
    NSInteger hours = minutes / 60;
    minutes %= 60;
    NSMutableArray *parts = [NSMutableArray array];
    if (hours) [parts addObject:[NSString stringWithFormat:@"%ld Hour%@", (long)hours, hours == 1 ? @"" : @"s"]];
    if (minutes) [parts addObject:[NSString stringWithFormat:@"%ld Minute%@", (long)minutes, minutes == 1 ? @"" : @"s"]];
    return [@"for " stringByAppendingString:[parts componentsJoinedByString:@" "]];
}

// "Work for 1h" as "Work for 1 Hour"
static inline NSString *RCFocusTitle(NSString *text) {
    NSString *name = nil, *duration = RCFocusSplitDuration(text, &name);
    return duration ? [NSString stringWithFormat:@"%@ %@", name, RCFocusDurationTitle(duration)] : name;
}
