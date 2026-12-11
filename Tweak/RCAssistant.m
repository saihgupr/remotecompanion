#import "RCAssistant.h"

#pragma mark - Data Models

@implementation RCAssistantStep

- (instancetype)init {
    self = [super init];
    if (self) {
        _intent = @"";
        _command = @"";
        _summary = @"";
        _confidence = 1.0;
    }
    return self;
}

- (NSDictionary<NSString *, id> *)toDictionary {
    NSMutableDictionary<NSString *, id> *dict = [NSMutableDictionary dictionary];
    dict[@"intent"] = self.intent ?: @"";
    dict[@"command"] = self.command ?: @"";
    dict[@"summary"] = self.summary ?: @"";
    dict[@"confidence"] = @(self.confidence);
    if (self.requiresUnlockOptIn) dict[@"requiresUnlockOptIn"] = @YES;
    if (self.requiresToken) dict[@"requiresToken"] = @YES;
    if (self.isQuery) dict[@"isQuery"] = @YES;
    if (self.matchedTarget.length > 0) dict[@"matchedTarget"] = self.matchedTarget;
    return [dict copy];
}

@end

@implementation RCAssistantPlan

- (instancetype)init {
    self = [super init];
    if (self) {
        _code = @"no_match";
        _normalizedText = @"";
        _spokenReply = @"";
        _steps = @[];
        _alternatives = @[];
    }
    return self;
}

- (NSDictionary<NSString *, id> *)toDictionary {
    NSMutableArray *stepDicts = [NSMutableArray arrayWithCapacity:self.steps.count];
    for (RCAssistantStep *step in self.steps) {
        [stepDicts addObject:[step toDictionary]];
    }
    NSMutableDictionary<NSString *, id> *dict = [NSMutableDictionary dictionary];
    dict[@"ok"] = @(self.ok);
    dict[@"matched"] = @(self.matched);
    dict[@"code"] = self.code ?: @"no_match";
    dict[@"normalizedText"] = self.normalizedText ?: @"";
    dict[@"spokenReply"] = self.spokenReply ?: @"";
    dict[@"steps"] = stepDicts;
    if (self.error.length > 0) dict[@"error"] = self.error;
    if (self.alternatives.count > 0) dict[@"alternatives"] = self.alternatives;
    return [dict copy];
}

@end

@implementation RCAssistantContext

- (instancetype)init {
    self = [super init];
    if (self) {
        _deviceKind = @"iPhone";
    }
    return self;
}

@end

@implementation RCAssistantPolicy

+ (instancetype)defaultPolicy {
    RCAssistantPolicy *p = [[RCAssistantPolicy alloc] init];
    p.allowUnlock = NO;
    p.maxSteps = 3;
    p.minAppScore = 0.78;
    p.minDeviceScore = 0.78;
    p.minTriggerScore = 0.84;
    p.source = @"cli";
    return p;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _allowUnlock = NO;
        _maxSteps = 3;
        _minAppScore = 0.78;
        _minDeviceScore = 0.78;
        _minTriggerScore = 0.84;
        _source = @"cli";
    }
    return self;
}

@end

#pragma mark - Internal Cached Context Wrapper

@interface RCAssistantMemoContext : NSObject
@property (nonatomic, strong) RCAssistantContext *inner;
@property (nonatomic, strong, nullable) NSArray<NSDictionary<NSString *, id> *> *cachedApps;
@property (nonatomic, strong, nullable) NSArray<NSDictionary<NSString *, id> *> *cachedTriggers;
@property (nonatomic, strong, nullable) NSArray<NSString *> *cachedBluetooth;
@property (nonatomic, strong, nullable) NSArray<NSString *> *cachedAirPlay;
@property (nonatomic, strong, nullable) NSArray<NSString *> *cachedFocus;
@property (nonatomic, assign) BOOL loadedApps;
@property (nonatomic, assign) BOOL loadedTriggers;
@property (nonatomic, assign) BOOL loadedBluetooth;
@property (nonatomic, assign) BOOL loadedAirPlay;
@property (nonatomic, assign) BOOL loadedFocus;
@end

@implementation RCAssistantMemoContext

- (NSArray<NSDictionary<NSString *, id> *> *)apps {
    if (!self.loadedApps) {
        self.loadedApps = YES;
        self.cachedApps = self.inner.appsProvider ? (self.inner.appsProvider() ?: @[]) : @[];
    }
    return self.cachedApps;
}

- (NSArray<NSDictionary<NSString *, id> *> *)triggers {
    if (!self.loadedTriggers) {
        self.loadedTriggers = YES;
        self.cachedTriggers = self.inner.triggersProvider ? (self.inner.triggersProvider() ?: @[]) : @[];
    }
    return self.cachedTriggers;
}

- (NSArray<NSString *> *)bluetoothDevices {
    if (!self.loadedBluetooth) {
        self.loadedBluetooth = YES;
        self.cachedBluetooth = self.inner.bluetoothProvider ? (self.inner.bluetoothProvider() ?: @[]) : @[];
    }
    return self.cachedBluetooth;
}

- (NSArray<NSString *> *)airplayDevices {
    if (!self.loadedAirPlay) {
        self.loadedAirPlay = YES;
        self.cachedAirPlay = self.inner.airplayProvider ? (self.inner.airplayProvider() ?: @[]) : @[];
    }
    return self.cachedAirPlay;
}

- (NSArray<NSString *> *)focusModes {
    if (!self.loadedFocus) {
        self.loadedFocus = YES;
        self.cachedFocus = self.inner.focusProvider ? (self.inner.focusProvider() ?: @[]) : @[];
    }
    return self.cachedFocus;
}

@end

#pragma mark - Safety Allowlist & Blocklist

static NSString *RCTrimmed(NSString *s) {
    if (![s isKindOfClass:[NSString class]]) return @"";
    return [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

static BOOL RCHasPrefixToken(NSString *lowerCmd, NSString *prefix) {
    if ([lowerCmd isEqualToString:prefix]) return YES;
    return [lowerCmd hasPrefix:[prefix stringByAppendingString:@" "]];
}

static BOOL RCIsHardBlockedCommand(NSString *trimmed, NSString * _Nullable * _Nullable outReason) {
    NSString *lower = [trimmed lowercaseString];

    // Hardcoded unlock/lock-toggle PINs are never permitted; only "unlock saved" or bare "unlock" is allowed.
    if ([lower hasPrefix:@"unlock "]) {
        NSString *arg = RCTrimmed([lower substringFromIndex:7]);
        if (![arg isEqualToString:@"saved"]) {
            if (outReason) *outReason = @"Unlocking with an explicit passcode is blocked; use saved passcode mode instead";
            return YES;
        }
    }
    if ([lower hasPrefix:@"lock-toggle "] || [lower hasPrefix:@"lock toggle "]) {
        if (outReason) *outReason = @"Lock-toggle with a passcode is blocked";
        return YES;
    }

    NSArray<NSString *> *blockedPrefixes = @[
        @"exec", @"root", @"sudo", @"terminal", @"ssh-run",
        @"lua", @"lua_eval", @"lua:",
        @"http-request", @"read file",
        @"respring", @"safemode", @"safe-mode", @"safe_mode",
        @"ldrestart", @"userspace-reboot", @"uicache",
        @"backup config", @"restore backup", @"export config",
        @"unlock-passcode", @"webui", @"blacklist", @"addons",
        @"var", @"testkit", @"dev-annotate", @"rc-run",
        @"tap", @"hold", @"swipe", @"gesture", @"screen",
        @"ask", @"assistant", @"quickactions"
    ];

    for (NSString *prefix in blockedPrefixes) {
        if ([prefix hasSuffix:@":"]) {
            if ([lower hasPrefix:prefix]) {
                if (outReason) *outReason = [NSString stringWithFormat:@"Command '%@' is not allowed via assistant", prefix];
                return YES;
            }
        } else if (RCHasPrefixToken(lower, prefix)) {
            if (outReason) *outReason = [NSString stringWithFormat:@"Command '%@' is not allowed via assistant", prefix];
            return YES;
        }
    }
    return NO;
}

BOOL RCAssistantValidateCommand(NSString *command,
                                  BOOL * _Nullable outRequiresUnlockOptIn,
                                  BOOL * _Nullable outRequiresToken,
                                  NSString * _Nullable * _Nullable outRejectReason) {
    if (outRequiresUnlockOptIn) *outRequiresUnlockOptIn = NO;
    if (outRequiresToken) *outRequiresToken = NO;
    if (outRejectReason) *outRejectReason = nil;

    NSString *trimmed = RCTrimmed(command);
    if (trimmed.length == 0) {
        if (outRejectReason) *outRejectReason = @"Empty command";
        return NO;
    }
    if ([trimmed rangeOfCharacterFromSet:[NSCharacterSet newlineCharacterSet]].location != NSNotFound) {
        if (outRejectReason) *outRejectReason = @"Multiline commands are not allowed";
        return NO;
    }

    if (RCIsHardBlockedCommand(trimmed, outRejectReason)) {
        return NO;
    }

    NSString *lower = [trimmed lowercaseString];

    if ([lower isEqualToString:@"unlock saved"]) {
        if (outRequiresUnlockOptIn) *outRequiresUnlockOptIn = YES;
        if (outRequiresToken) *outRequiresToken = YES;
        return YES;
    }

    // Only http/https URLs are permitted via url commands in the assistant.
    if ([lower hasPrefix:@"url "]) {
        NSString *target = RCTrimmed([lower substringFromIndex:4]);
        if ([target hasPrefix:@"http://"] || [target hasPrefix:@"https://"]) {
            return YES;
        }
        if (outRejectReason) *outRejectReason = @"Only http:// and https:// URLs are allowed";
        return NO;
    }

    NSArray<NSString *> *exactSafe = @[
        @"lock", @"unlock", @"is-locked", @"lock status",
        @"play", @"pause", @"toggle", @"next", @"prev", @"previous",
        @"vol up", @"vol down", @"home", @"switcher", @"app switcher",
        @"previous app", @"last app", @"open control center", @"control-center",
        @"open notification center", @"notification-center", @"screenshot",
        @"battery", @"battery status", @"clear-notifications",
        @"kill current", @"siri", @"haptic", @"is-playing", @"player status"
    ];
    if ([exactSafe containsObject:lower]) return YES;

    NSArray<NSString *> *safePrefixes = @[
        @"flashlight", @"dance party",
        @"player info", @"player like", @"player love", @"player queue ", @"player seek ",
        @"volume", @"vol ", @"mute", @"ringer",
        @"brightness", @"timer",
        @"wifi", @"bluetooth", @"bt ", @"cellular", @"cell ", @"location", @"airplane",
        @"dnd", @"low power", @"lpm", @"rotate", @"orientation", @"appearance",
        @"assistive touch", @"assistive-touch", @"assistivetouch",
        @"anc", @"audiomix", @"focus", @"airplay",
        @"spotlight", @"reachability", @"screenrecord", @"camera",
        @"watch", @"open ", @"kill ", @"trigger ", @"shortcut:"
    ];

    for (NSString *prefix in safePrefixes) {
        if ([prefix hasSuffix:@":"]) {
            if ([lower hasPrefix:prefix] && trimmed.length > prefix.length) return YES;
        } else if ([prefix hasSuffix:@" "]) {
            if ([lower hasPrefix:prefix] && trimmed.length > prefix.length) return YES;
        } else {
            if (RCHasPrefixToken(lower, prefix)) return YES;
        }
    }

    if (outRejectReason) {
        *outRejectReason = [NSString stringWithFormat:@"Command '%@' is not in the assistant allowlist", trimmed];
    }
    return NO;
}

BOOL RCAssistantValidateAliasTarget(NSString *target,
                                      NSArray<NSString *> * _Nullable * _Nullable outCommands,
                                      NSString * _Nullable * _Nullable outRejectReason) {
    if (outCommands) *outCommands = nil;
    if (outRejectReason) *outRejectReason = nil;

    NSString *trimmed = RCTrimmed(target);
    if (trimmed.length == 0) {
        if (outRejectReason) *outRejectReason = @"Alias target cannot be empty";
        return NO;
    }

    NSArray<NSString *> *rawParts = [trimmed componentsSeparatedByString:@";"];
    NSMutableArray<NSString *> *commands = [NSMutableArray array];
    for (NSString *part in rawParts) {
        NSString *cmd = RCTrimmed(part);
        if (cmd.length == 0) continue;
        NSString *reason = nil;
        if (!RCAssistantValidateCommand(cmd, NULL, NULL, &reason)) {
            if (outRejectReason) *outRejectReason = reason ?: @"Unsafe alias command";
            return NO;
        }
        [commands addObject:cmd];
    }

    if (commands.count == 0) {
        if (outRejectReason) *outRejectReason = @"Alias target cannot be empty";
        return NO;
    }
    if (commands.count > 3) {
        if (outRejectReason) *outRejectReason = @"Alias chains are limited to 3 commands";
        return NO;
    }

    if (outCommands) *outCommands = [commands copy];
    return YES;
}

#pragma mark - String & Fuzzy Helpers

static NSString *RCCollapseSpaces(NSString *s) {
    if (!s.length) return @"";
    NSArray<NSString *> *parts = [s componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSMutableArray<NSString *> *nonEmpty = [NSMutableArray arrayWithCapacity:parts.count];
    for (NSString *p in parts) {
        if (p.length > 0) [nonEmpty addObject:p];
    }
    return [nonEmpty componentsJoinedByString:@" "];
}

static NSString *RCCompactAlnum(NSString *s) {
    NSMutableString *out = [NSMutableString stringWithCapacity:s.length];
    NSCharacterSet *alnum = [NSCharacterSet alphanumericCharacterSet];
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if ([alnum characterIsMember:c]) {
            [out appendFormat:@"%C", c];
        }
    }
    return [out lowercaseString];
}

static NSString *RCSplitCamelCase(NSString *s) {
    if (s.length == 0) return @"";
    NSMutableString *out = [NSMutableString stringWithCapacity:s.length + 8];
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if (i > 0) {
            unichar prev = [s characterAtIndex:i - 1];
            BOOL prevLower = [[NSCharacterSet lowercaseLetterCharacterSet] characterIsMember:prev];
            BOOL curUpper = [[NSCharacterSet uppercaseLetterCharacterSet] characterIsMember:c];
            BOOL prevUpper = [[NSCharacterSet uppercaseLetterCharacterSet] characterIsMember:prev];
            BOOL nextLower = (i + 1 < s.length) && [[NSCharacterSet lowercaseLetterCharacterSet] characterIsMember:[s characterAtIndex:i + 1]];
            if ((prevLower && curUpper) || (prevUpper && curUpper && nextLower)) {
                [out appendString:@" "];
            }
        }
        [out appendFormat:@"%C", c];
    }
    return out;
}

static NSString *RCStripPunctuationKeeping(NSString *s, NSString *keepChars) {
    NSMutableCharacterSet *allowed = [NSMutableCharacterSet alphanumericCharacterSet];
    [allowed formUnionWithCharacterSet:[NSCharacterSet whitespaceCharacterSet]];
    if (keepChars.length > 0) {
        [allowed addCharactersInString:keepChars];
    }
    NSMutableString *out = [NSMutableString stringWithCapacity:s.length];
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if ([allowed characterIsMember:c]) {
            [out appendFormat:@"%C", c];
        } else {
            [out appendString:@" "];
        }
    }
    return RCCollapseSpaces(out);
}

static NSArray<NSString *> *RCTokenize(NSString *s) {
    NSString *cleaned = RCStripPunctuationKeeping([s lowercaseString], @"");
    if (!cleaned.length) return @[];
    return [cleaned componentsSeparatedByString:@" "];
}

// Damerau-Levenshtein edit distance (optimal string alignment) on short strings.
static NSUInteger RCDamerauLevenshtein(NSString *a, NSString *b) {
    NSUInteger lenA = a.length;
    NSUInteger lenB = b.length;
    if (lenA == 0) return lenB;
    if (lenB == 0) return lenA;
    if (lenA > 64 || lenB > 64) {
        // Bound stack buffer for unusually long inputs.
        return labs((long)lenA - (long)lenB) + 10;
    }

    NSUInteger d[65][65];
    for (NSUInteger i = 0; i <= lenA; i++) d[i][0] = i;
    for (NSUInteger j = 0; j <= lenB; j++) d[0][j] = j;

    for (NSUInteger i = 1; i <= lenA; i++) {
        unichar ca = [a characterAtIndex:i - 1];
        for (NSUInteger j = 1; j <= lenB; j++) {
            unichar cb = [b characterAtIndex:j - 1];
            NSUInteger cost = (ca == cb) ? 0 : 1;
            NSUInteger del = d[i - 1][j] + 1;
            NSUInteger ins = d[i][j - 1] + 1;
            NSUInteger sub = d[i - 1][j - 1] + cost;
            NSUInteger best = MIN(del, MIN(ins, sub));
            if (i > 1 && j > 1 &&
                ca == [b characterAtIndex:j - 2] &&
                [a characterAtIndex:i - 2] == cb) {
                best = MIN(best, d[i - 2][j - 2] + cost);
            }
            d[i][j] = best;
        }
    }
    return d[lenA][lenB];
}

// Compares two single tokens, strictly enforcing exact matching on <= 3 char acronyms.
static double RCTokenSimilarity(NSString *a, NSString *b) {
    if ([a isEqualToString:b]) return 1.0;
    NSUInteger minLen = MIN(a.length, b.length);
    NSUInteger maxLen = MAX(a.length, b.length);
    if (minLen <= 3 || maxLen <= 3) {
        return 0.0;
    }
    NSUInteger dist = RCDamerauLevenshtein(a, b);
    NSUInteger maxAllowed = (maxLen >= 7) ? 2 : 1;
    if (dist > maxAllowed) return 0.0;
    return MAX(0.0, 1.0 - ((double)dist / (double)maxLen));
}

// Scores a query phrase against a candidate target phrase (0.0 .. 1.0).
static double RCPhraseSimilarity(NSString *query, NSString *candidate) {
    NSString *qNorm = RCStripPunctuationKeeping([query lowercaseString], @"");
    NSString *cNorm = RCStripPunctuationKeeping([candidate lowercaseString], @"");
    if (!qNorm.length || !cNorm.length) return 0.0;

    if ([qNorm isEqualToString:cNorm]) return 1.0;

    NSString *qCompact = RCCompactAlnum(qNorm);
    NSString *cCompact = RCCompactAlnum(cNorm);
    if (qCompact.length >= 3 && [qCompact isEqualToString:cCompact]) return 0.98;

    // Prefix match (only when query isn't a tiny <=2 char fragment).
    if (qNorm.length >= 3) {
        if ([cNorm hasPrefix:qNorm]) {
            double ratio = (double)qNorm.length / (double)cNorm.length;
            return 0.88 + 0.08 * ratio;
        }
        if ([cCompact hasPrefix:qCompact] && qCompact.length >= 4) {
            double ratio = (double)qCompact.length / (double)cCompact.length;
            return 0.86 + 0.08 * ratio;
        }
    }

    NSArray<NSString *> *qTokens = RCTokenize(qNorm);
    NSArray<NSString *> *cTokens = RCTokenize(cNorm);
    if (!qTokens.count || !cTokens.count) return 0.0;

    // If token counts differ by more than 1, require all query tokens to match candidate tokens cleanly.
    if (qTokens.count == 1 && cTokens.count == 1) {
        return RCTokenSimilarity(qTokens[0], cTokens[0]);
    }

    double sumBest = 0.0;
    for (NSString *qt in qTokens) {
        double best = 0.0;
        for (NSString *ct in cTokens) {
            double sim = RCTokenSimilarity(qt, ct);
            if (sim > best) best = sim;
        }
        if (best == 0.0) {
            // One unmatched query token drags phrase match way down unless compact fuzzy matches.
            if (qCompact.length >= 5 && cCompact.length >= 5) {
                NSUInteger dist = RCDamerauLevenshtein(qCompact, cCompact);
                NSUInteger maxLen = MAX(qCompact.length, cCompact.length);
                if (dist <= 2) {
                    return MAX(0.78, 1.0 - ((double)dist / (double)maxLen));
                }
            }
            return 0.0;
        }
        sumBest += best;
    }

    double queryCoverage = sumBest / (double)qTokens.count;
    double lengthPenalty = (double)qTokens.count / (double)MAX(qTokens.count, cTokens.count);
    double tokenScore = queryCoverage * (0.72 + 0.28 * lengthPenalty);

    // Also check compact string edit distance for merged/split words like "podcastthis" vs "podcas this".
    if (qCompact.length >= 5 && cCompact.length >= 5) {
        NSUInteger dist = RCDamerauLevenshtein(qCompact, cCompact);
        NSUInteger maxLen = MAX(qCompact.length, cCompact.length);
        NSUInteger maxAllowed = (maxLen >= 8) ? 2 : 1;
        if (dist <= maxAllowed) {
            double compactScore = 1.0 - ((double)dist / (double)maxLen);
            if (compactScore > tokenScore) tokenScore = compactScore;
        }
    }

    return tokenScore;
}

#pragma mark - Normalization & ASR Preprocessing

static NSDictionary<NSString *, NSNumber *> *RCWordOnesMap(void) {
    static NSDictionary *map = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        map = @{
            @"zero": @0, @"one": @1, @"two": @2, @"three": @3, @"four": @4,
            @"five": @5, @"six": @6, @"seven": @7, @"eight": @8, @"nine": @9,
            @"ten": @10, @"eleven": @11, @"twelve": @12, @"thirteen": @13,
            @"fourteen": @14, @"fifteen": @15, @"sixteen": @16, @"seventeen": @17,
            @"eighteen": @18, @"nineteen": @19
        };
    });
    return map;
}

static NSDictionary<NSString *, NSNumber *> *RCWordTensMap(void) {
    static NSDictionary *map = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        map = @{
            @"twenty": @20, @"thirty": @30, @"forty": @40, @"fifty": @50,
            @"sixty": @60, @"seventy": @70, @"eighty": @80, @"ninety": @90
        };
    });
    return map;
}

static NSString *RCConvertSpokenNumbers(NSString *input) {
    if (!input.length) return @"";

    // Handle fractional time phrases first.
    NSString *work = input;
    work = [work stringByReplacingOccurrencesOfString:@"half an hour" withString:@"30 minutes"];
    work = [work stringByReplacingOccurrencesOfString:@"half hour" withString:@"30 minutes"];
    work = [work stringByReplacingOccurrencesOfString:@"a quarter hour" withString:@"15 minutes"];
    work = [work stringByReplacingOccurrencesOfString:@"quarter hour" withString:@"15 minutes"];
    work = [work stringByReplacingOccurrencesOfString:@"a couple of " withString:@"2 "];
    work = [work stringByReplacingOccurrencesOfString:@"a couple " withString:@"2 "];
    work = [work stringByReplacingOccurrencesOfString:@"couple " withString:@"2 "];
    work = [work stringByReplacingOccurrencesOfString:@"one hundred" withString:@"100"];
    work = [work stringByReplacingOccurrencesOfString:@"a hundred" withString:@"100"];

    NSDictionary *ones = RCWordOnesMap();
    NSDictionary *tens = RCWordTensMap();
    NSSet *timeUnits = [NSSet setWithObjects:@"second", @"seconds", @"sec", @"secs",
                        @"minute", @"minutes", @"min", @"mins",
                        @"hour", @"hours", @"hr", @"hrs", nil];

    NSArray<NSString *> *tokens = [work componentsSeparatedByString:@" "];
    NSMutableArray<NSString *> *out = [NSMutableArray arrayWithCapacity:tokens.count];

    for (NSUInteger i = 0; i < tokens.count; i++) {
        NSString *tok = tokens[i];
        if (!tok.length) continue;

        // "a minute" / "an hour" / "a second"
        if (([tok isEqualToString:@"a"] || [tok isEqualToString:@"an"]) &&
            i + 1 < tokens.count && [timeUnits containsObject:tokens[i + 1]]) {
            [out addObject:@"1"];
            continue;
        }

        // Convert "twenty five" -> "25"
        NSNumber *tenVal = tens[tok];
        if (tenVal) {
            if (i + 1 < tokens.count && ones[tokens[i + 1]]) {
                NSInteger oneVal = [ones[tokens[i + 1]] integerValue];
                if (oneVal >= 1 && oneVal <= 9) {
                    [out addObject:[NSString stringWithFormat:@"%ld", (long)([tenVal integerValue] + oneVal)]];
                    i++;
                    continue;
                }
            }
            [out addObject:[tenVal stringValue]];
            continue;
        }

        // Convert single number word, except "one" in non-numeric phrases like "that one" unless followed by %/unit/etc.
        NSNumber *oneVal = ones[tok];
        if (oneVal) {
            if ([tok isEqualToString:@"one"]) {
                NSString *prev = out.lastObject;
                NSString *next = (i + 1 < tokens.count) ? tokens[i + 1] : @"";
                BOOL numericContext = [timeUnits containsObject:next] ||
                                      [next isEqualToString:@"percent"] ||
                                      [prev isEqualToString:@"to"] ||
                                      [prev isEqualToString:@"at"] ||
                                      [prev isEqualToString:@"for"] ||
                                      [prev isEqualToString:@"by"] ||
                                      [prev isEqualToString:@"volume"] ||
                                      [prev isEqualToString:@"brightness"];
                if (numericContext) {
                    [out addObject:@"1"];
                    continue;
                }
            } else {
                [out addObject:[oneVal stringValue]];
                continue;
            }
        }

        [out addObject:tok];
    }

    return [out componentsJoinedByString:@" "];
}

static NSString *RCStripLeadingPrefixes(NSString *s) {
    NSArray<NSString *> *prefixes = @[
        @"hey google", @"ok google", @"okay google",
        @"hey remote companion", @"remote companion", @"remotecompanion",
        @"hey rc", @"rc",
        @"hey phone", @"hey iphone", @"hey ipad", @"hey siri",
        @"all right", @"alright", @"okay", @"ok",
        @"hello", @"hey", @"hi", @"yo",
        @"um", @"uh", @"well", @"so", @"actually", @"wait", @"now",
        @"please", @"could you", @"can you", @"would you", @"will you",
        @"go ahead and", @"go ahead", @"i want to", @"i would like to",
        @"i want you to", @"just"
    ];

    NSString *cur = s;
    BOOL changed = YES;
    while (changed) {
        changed = NO;
        for (NSString *p in prefixes) {
            NSString *withSpace = [p stringByAppendingString:@" "];
            if ([cur hasPrefix:withSpace]) {
                NSString *candidate = RCTrimmed([cur substringFromIndex:withSpace.length]);
                // Preserve "now playing" so media info queries are not truncated to "playing".
                if ([p isEqualToString:@"now"] && [candidate hasPrefix:@"playing"]) {
                    continue;
                }
                cur = candidate;
                changed = YES;
                break;
            }
        }
    }
    return cur;
}

static NSString *RCStripTrailingFiller(NSString *s) {
    NSArray<NSString *> *suffixes = @[
        @"thank you very much", @"thank you", @"thanks",
        @"for me please", @"for me", @"please",
        @"right now", @"now", @"already",
        @"really quick", @"real quick", @"for a second", @"for a sec",
        @"if you could", @"if you can",
        @"okay", @"ok", @"buddy", @"bro", @"man",
        @"on my iphone", @"on the iphone", @"on my phone", @"on the phone",
        @"on my ipad", @"on the ipad", @"on this phone", @"on this device",
        @"my iphone", @"the iphone"
    ];
    // Do NOT strip "on my iphone" when the whole utterance is an unlock/lock/airplay command referencing the phone.
    NSSet<NSString *> *protectedContexts = [NSSet setWithObjects:@"open", @"unlock", @"lock", @"wake", @"airplay", @"play", nil];
    NSString *firstWord = [[s componentsSeparatedByString:@" "] firstObject] ?: @"";

    NSString *cur = s;
    BOOL changed = YES;
    while (changed) {
        changed = NO;
        for (NSString *suf in suffixes) {
            if ([suf containsString:@"phone"] || [suf containsString:@"ipad"] || [suf containsString:@"device"]) {
                if ([protectedContexts containsObject:firstWord] || [cur containsString:@"airplay"] || [cur containsString:@"speaker"]) {
                    continue;
                }
            }
            NSString *withSpace = [@" " stringByAppendingString:suf];
            if ([cur hasSuffix:withSpace] && cur.length > withSpace.length) {
                cur = RCTrimmed([cur substringToIndex:cur.length - withSpace.length]);
                changed = YES;
                break;
            }
        }
    }
    return cur;
}

NSString *RCAssistantNormalizeUtterance(NSString *raw) {
    if (![raw isKindOfClass:[NSString class]]) return @"";
    NSString *s = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!s.length) return @"";

    s = [s lowercaseString];
    s = [s stringByReplacingOccurrencesOfString:@"’" withString:@"'"];
    s = [s stringByReplacingOccurrencesOfString:@"‘" withString:@"'"];
    s = [s stringByReplacingOccurrencesOfString:@"“" withString:@"\""];
    s = [s stringByReplacingOccurrencesOfString:@"”" withString:@"\""];

    // Expand common ASR contractions before punctuation cleanup.
    s = [s stringByReplacingOccurrencesOfString:@"what's" withString:@"what is"];
    s = [s stringByReplacingOccurrencesOfString:@"whats" withString:@"what is"];
    s = [s stringByReplacingOccurrencesOfString:@"don't" withString:@"do not"];
    s = [s stringByReplacingOccurrencesOfString:@"can't" withString:@"cannot"];
    s = [s stringByReplacingOccurrencesOfString:@"won't" withString:@"will not"];
    s = [s stringByReplacingOccurrencesOfString:@"i'm" withString:@"i am"];
    s = [s stringByReplacingOccurrencesOfString:@"it's" withString:@"it is"];
    s = [s stringByReplacingOccurrencesOfString:@"wi-fi" withString:@"wifi"];
    s = [s stringByReplacingOccurrencesOfString:@"wi fi" withString:@"wifi"];

    // Replace sentence-level punctuation with spaces while keeping % : . - / ;
    s = RCStripPunctuationKeeping(s, @"%:.-/;");
    // Remove stray periods at the end of sentences without breaking numbers/domains.
    while ([s hasSuffix:@"."] || [s hasSuffix:@";"]) {
        s = RCTrimmed([s substringToIndex:s.length - 1]);
    }

    s = RCConvertSpokenNumbers(s);
    s = [s stringByReplacingOccurrencesOfString:@" percent" withString:@"%"];
    for (int i = 0; i < 3; i++) {
        NSString *before = s;
        s = RCStripLeadingPrefixes(s);
        s = RCStripTrailingFiller(s);
        if ([s isEqualToString:before]) break;
    }
    return RCCollapseSpaces(s);
}

#pragma mark - Universal Verb & Value Extraction

typedef NS_ENUM(NSInteger, RCAssistantVerb) {
    RCAssistantVerbNone = 0,
    RCAssistantVerbOn,
    RCAssistantVerbOff,
    RCAssistantVerbToggle,
    RCAssistantVerbStatus,
    RCAssistantVerbUp,
    RCAssistantVerbDown,
    RCAssistantVerbSet,
    RCAssistantVerbOpen,
    RCAssistantVerbClose,
    RCAssistantVerbConnect,
    RCAssistantVerbDisconnect,
};

static NSString *RCStripLeadingArticle(NSString *s) {
    NSString *t = RCTrimmed(s);
    if ([t hasPrefix:@"the "]) return RCTrimmed([t substringFromIndex:4]);
    if ([t hasPrefix:@"my "]) return RCTrimmed([t substringFromIndex:3]);
    return t;
}

static BOOL RCExtractTrailingInt(NSString *s, NSInteger *outNum, NSString * _Nullable * _Nullable outRest) {
    NSArray<NSString *> *parts = [s componentsSeparatedByString:@" "];
    if (parts.count < 2) return NO;
    NSString *last = parts.lastObject;
    if ([last hasSuffix:@"%"]) last = [last substringToIndex:last.length - 1];
    if (!last.length) return NO;
    NSScanner *scanner = [NSScanner scannerWithString:last];
    NSInteger val = 0;
    if ([scanner scanInteger:&val] && scanner.isAtEnd) {
        if (outNum) *outNum = val;
        if (outRest) {
            *outRest = [[parts subarrayWithRange:NSMakeRange(0, parts.count - 1)] componentsJoinedByString:@" "];
        }
        return YES;
    }
    return NO;
}

// Universal verb/target extractor so "turn off lpm", "turn lpm off", "disable low power mode",
// "lpm off", and "is lpm on" all normalize to one verb + target.
static void RCExtractVerbAndTarget(NSString *clause, RCAssistantVerb *outVerb, NSString * _Nullable * _Nullable outTarget, NSString * _Nullable * _Nullable outValue) {
    RCAssistantVerb verb = RCAssistantVerbNone;
    NSString *target = clause;
    NSString *value = nil;

    // 1. Question / status patterns: "is <X> on", "is <X> enabled", "check <X>", "what is <X>", "how much <X>"
    NSArray<NSString *> *statusPrefixes = @[
        @"check ", @"status of ", @"status ", @"what is the ", @"what is ",
        @"how much is ", @"how much ", @"how is ", @"tell me the ", @"tell me "
    ];
    for (NSString *p in statusPrefixes) {
        if ([clause hasPrefix:p]) {
            verb = RCAssistantVerbStatus;
            target = RCTrimmed([clause substringFromIndex:p.length]);
            break;
        }
    }
    if (verb == RCAssistantVerbNone && ([clause hasPrefix:@"is "] || [clause hasPrefix:@"are "])) {
        NSString *rest = RCTrimmed([clause substringFromIndex:([clause hasPrefix:@"is "] ? 3 : 4)]);
        NSArray<NSString *> *questionEndings = @[@" turned on", @" switched on", @" on", @" enabled", @" active",
                                                 @" turned off", @" switched off", @" off", @" disabled",
                                                 @" locked", @" unlocked", @" connected", @" running"];
        for (NSString *end in questionEndings) {
            if ([rest hasSuffix:end] && rest.length > end.length) {
                rest = RCTrimmed([rest substringToIndex:rest.length - end.length]);
                verb = RCAssistantVerbStatus;
                target = rest;
                break;
            }
        }
        if (verb == RCAssistantVerbNone && [rest hasSuffix:@" status"]) {
            verb = RCAssistantVerbStatus;
            target = RCTrimmed([rest substringToIndex:rest.length - 7]);
        }
    }
    if (verb == RCAssistantVerbNone && [clause hasSuffix:@" status"] && clause.length > 7) {
        verb = RCAssistantVerbStatus;
        target = RCTrimmed([clause substringToIndex:clause.length - 7]);
    }

    // 2. "set <target> to <val>", "change <target> to <val>", "make <target> <val>", "put <target> at <val>"
    if (verb == RCAssistantVerbNone) {
        NSArray<NSString *> *setPrefixes = @[@"set ", @"change ", @"make ", @"put ", @"adjust "];
        for (NSString *p in setPrefixes) {
            if ([clause hasPrefix:p]) {
                NSString *rest = RCTrimmed([clause substringFromIndex:p.length]);
                NSRange sep = [rest rangeOfString:@" to " options:NSBackwardsSearch];
                if (sep.location == NSNotFound) sep = [rest rangeOfString:@" at " options:NSBackwardsSearch];
                if (sep.location != NSNotFound) {
                    target = RCTrimmed([rest substringToIndex:sep.location]);
                    value = RCTrimmed([rest substringFromIndex:sep.location + sep.length]);
                    verb = RCAssistantVerbSet;
                } else {
                    NSArray<NSString *> *words = [rest componentsSeparatedByString:@" "];
                    if (words.count >= 2) {
                        NSString *last = words.lastObject;
                        NSString *prefix = [[words subarrayWithRange:NSMakeRange(0, words.count - 1)] componentsJoinedByString:@" "];
                        target = prefix;
                        value = last;
                        verb = RCAssistantVerbSet;
                    }
                }
                break;
            }
        }
    }

    // 3. Split verb forms: "turn <target> on/off/up/down", "switch <target> on/off", "put <target> on", "shut <target> off"
    if (verb == RCAssistantVerbNone) {
        NSArray<NSString *> *splitStarters = @[@"turn ", @"switch ", @"flip ", @"put ", @"shut ", @"kick ", @"bump ", @"crank "];
        for (NSString *starter in splitStarters) {
            if ([clause hasPrefix:starter]) {
                NSString *rest = RCTrimmed([clause substringFromIndex:starter.length]);
                if ([rest hasSuffix:@" on"] && rest.length > 3) {
                    verb = RCAssistantVerbOn;
                    target = RCTrimmed([rest substringToIndex:rest.length - 3]);
                } else if ([rest hasSuffix:@" off"] && rest.length > 4) {
                    verb = RCAssistantVerbOff;
                    target = RCTrimmed([rest substringToIndex:rest.length - 4]);
                } else if ([rest hasSuffix:@" up"] && rest.length > 3) {
                    verb = RCAssistantVerbUp;
                    target = RCTrimmed([rest substringToIndex:rest.length - 3]);
                } else if ([rest hasSuffix:@" down"] && rest.length > 5) {
                    verb = RCAssistantVerbDown;
                    target = RCTrimmed([rest substringToIndex:rest.length - 5]);
                }
                if (verb != RCAssistantVerbNone) break;
            }
        }
    }

    // 4. Prefix verbs: on / off / toggle / up / down / open / close / connect / disconnect
    if (verb == RCAssistantVerbNone) {
        NSDictionary<NSNumber *, NSArray<NSString *> *> *verbPrefixes = @{
            @(RCAssistantVerbOn): @[@"turn on ", @"switch on ", @"flip on ", @"power on ", @"enable ", @"activate ", @"engage ", @"kick on "],
            @(RCAssistantVerbOff): @[@"turn off ", @"switch off ", @"flip off ", @"power off ", @"shut off ", @"shut down ", @"cut off ", @"disable ", @"deactivate ", @"stop ", @"cancel ", @"end "],
            @(RCAssistantVerbToggle): @[@"toggle ", @"flip ", @"switch "],
            @(RCAssistantVerbUp): @[@"turn up ", @"raise ", @"increase ", @"boost ", @"crank up ", @"crank ", @"bump up ", @"brighten "],
            @(RCAssistantVerbDown): @[@"turn down ", @"lower ", @"decrease ", @"dim ", @"reduce ", @"drop ", @"darken "],
            @(RCAssistantVerbConnect): @[@"connect to ", @"connect ", @"pair with ", @"pair ", @"hook up ", @"switch audio to ", @"airplay to ", @"airplay ", @"stream to "],
            @(RCAssistantVerbDisconnect): @[@"disconnect from ", @"disconnect ", @"unpair ", @"detach "],
            @(RCAssistantVerbOpen): @[@"open up ", @"open ", @"launch ", @"bring up ", @"pull up ", @"show ", @"go to ", @"switch to ", @"start "],
            @(RCAssistantVerbClose): @[@"force close ", @"close out of ", @"close out ", @"close ", @"quit ", @"kill ", @"exit ", @"dismiss "]
        };

        NSArray<NSNumber *> *order = @[
            @(RCAssistantVerbOn), @(RCAssistantVerbOff), @(RCAssistantVerbToggle),
            @(RCAssistantVerbUp), @(RCAssistantVerbDown),
            @(RCAssistantVerbConnect), @(RCAssistantVerbDisconnect),
            @(RCAssistantVerbOpen), @(RCAssistantVerbClose)
        ];

        for (NSNumber *vNum in order) {
            for (NSString *p in verbPrefixes[vNum]) {
                if ([clause hasPrefix:p]) {
                    verb = [vNum integerValue];
                    target = RCTrimmed([clause substringFromIndex:p.length]);
                    break;
                }
            }
            if (verb != RCAssistantVerbNone) break;
        }
    }

    // 5. Trailing suffix verbs when no prefix matched: "lpm off", "wifi on", "volume up", "flashlight max"
    if (verb == RCAssistantVerbNone) {
        if ([clause hasSuffix:@" on"] && clause.length > 3) {
            verb = RCAssistantVerbOn;
            target = RCTrimmed([clause substringToIndex:clause.length - 3]);
        } else if ([clause hasSuffix:@" off"] && clause.length > 4) {
            verb = RCAssistantVerbOff;
            target = RCTrimmed([clause substringToIndex:clause.length - 4]);
        } else if ([clause hasSuffix:@" toggle"] && clause.length > 7) {
            verb = RCAssistantVerbToggle;
            target = RCTrimmed([clause substringToIndex:clause.length - 7]);
        } else if ([clause hasSuffix:@" up"] && clause.length > 3) {
            verb = RCAssistantVerbUp;
            target = RCTrimmed([clause substringToIndex:clause.length - 3]);
        } else if ([clause hasSuffix:@" down"] && clause.length > 5) {
            verb = RCAssistantVerbDown;
            target = RCTrimmed([clause substringToIndex:clause.length - 5]);
        }
    }

    // Strip leading articles from target ("the lpm" -> "lpm").
    target = RCStripLeadingArticle(target);
    if (value) value = RCStripLeadingArticle(value);

    // Handle "set volume to 50%" / "flashlight 50%" when verb was On/Set/None.
    if (verb == RCAssistantVerbNone) {
        NSInteger num = 0;
        NSString *rest = nil;
        if (RCExtractTrailingInt(target, &num, &rest)) {
            target = RCStripLeadingArticle(rest);
            value = [NSString stringWithFormat:@"%ld", (long)num];
            verb = RCAssistantVerbSet;
        } else if ([target hasSuffix:@" max"] || [target hasSuffix:@" high"] ||
                   [target hasSuffix:@" medium"] || [target hasSuffix:@" low"] ||
                   [target hasSuffix:@" half"] || [target hasSuffix:@" min"]) {
            NSRange lastSpace = [target rangeOfString:@" " options:NSBackwardsSearch];
            if (lastSpace.location != NSNotFound) {
                value = [target substringFromIndex:lastSpace.location + 1];
                target = RCStripLeadingArticle([target substringToIndex:lastSpace.location]);
                verb = RCAssistantVerbSet;
            }
        }
    }

    if (outVerb) *outVerb = verb;
    if (outTarget) *outTarget = target ?: @"";
    if (outValue) *outValue = value;
}

#pragma mark - Step Builders & Feature Registry

static RCAssistantStep *RCStep(NSString *intent, NSString *command, NSString *summary, double confidence) {
    RCAssistantStep *step = [[RCAssistantStep alloc] init];
    step.intent = intent;
    step.command = command;
    step.summary = summary;
    step.confidence = confidence;
    BOOL reqUnlock = NO;
    BOOL reqToken = NO;
    RCAssistantValidateCommand(command, &reqUnlock, &reqToken, NULL);
    step.requiresUnlockOptIn = reqUnlock;
    step.requiresToken = reqToken;
    return step;
}

static RCAssistantStep *RCQueryStep(NSString *intent, NSString *command, NSString *summary, double confidence) {
    RCAssistantStep *step = RCStep(intent, command, summary, confidence);
    step.isQuery = YES;
    return step;
}

// Matches a target phrase against a list of synonym phrases with typo tolerance on >= 4 char words.
static double RCBestSynonymScore(NSString *target, NSArray<NSString *> *synonyms) {
    double best = 0.0;
    for (NSString *syn in synonyms) {
        double score = RCPhraseSimilarity(target, syn);
        if (score > best) best = score;
        if (best >= 0.999) break;
    }
    return best;
}

static RCAssistantStep * _Nullable RCTryToggleFeatureRegistry(RCAssistantVerb verb, NSString *target) {
    if (!target.length) return nil;
    if (verb == RCAssistantVerbUp || verb == RCAssistantVerbDown || verb == RCAssistantVerbSet ||
        verb == RCAssistantVerbConnect || verb == RCAssistantVerbDisconnect) {
        return nil;
    }

    // "open settings" / "open wifi" shouldn't toggle Wi-Fi if user meant open Settings; only toggle on On/Off/Toggle/Status/None.
    if (verb == RCAssistantVerbOpen || verb == RCAssistantVerbClose) {
        return nil;
    }

    static NSArray<NSDictionary *> *specs = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        specs = @[
            @{
                @"id": @"low_power",
                @"name": @"Low Power Mode",
                @"cmd": @"low power mode",
                @"on": @"on", @"off": @"off", @"toggle": @"toggle", @"status": @"status",
                @"synonyms": @[@"low power mode", @"low power", @"lpm", @"battery saver", @"battery saving",
                               @"battery saving mode", @"power saver", @"power saving", @"power saving mode",
                               @"eco mode", @"low battery mode"]
            },
            @{
                @"id": @"dnd",
                @"name": @"Do Not Disturb",
                @"cmd": @"dnd",
                @"on": @"on", @"off": @"off", @"toggle": @"toggle", @"status": @"status",
                @"synonyms": @[@"do not disturb", @"dnd", @"quiet mode", @"silence notifications", @"disturb"]
            },
            @{
                @"id": @"wifi",
                @"name": @"Wi-Fi",
                @"cmd": @"wifi",
                @"on": @"on", @"off": @"off", @"toggle": @"toggle", @"status": @"status",
                @"synonyms": @[@"wifi", @"wireless", @"wlan"]
            },
            @{
                @"id": @"bluetooth",
                @"name": @"Bluetooth",
                @"cmd": @"bluetooth",
                @"on": @"on", @"off": @"off", @"toggle": @"toggle", @"status": @"status",
                @"synonyms": @[@"bluetooth", @"bt", @"blue tooth"]
            },
            @{
                @"id": @"cellular",
                @"name": @"Cellular Data",
                @"cmd": @"cellular",
                @"on": @"on", @"off": @"off", @"toggle": @"toggle", @"status": @"status",
                @"synonyms": @[@"cellular", @"cellular data", @"mobile data", @"cell data", @"cell", @"lte", @"5g"]
            },
            @{
                @"id": @"airplane",
                @"name": @"Airplane Mode",
                @"cmd": @"airplane",
                @"on": @"on", @"off": @"off", @"toggle": @"toggle", @"status": @"status",
                @"synonyms": @[@"airplane mode", @"airplane", @"flight mode", @"plane mode"]
            },
            @{
                @"id": @"location",
                @"name": @"Location Services",
                @"cmd": @"location",
                @"on": @"on", @"off": @"off", @"toggle": @"toggle", @"status": @"status",
                @"synonyms": @[@"location", @"location services", @"gps"]
            },
            @{
                @"id": @"rotate",
                @"name": @"Rotation Lock",
                @"cmd": @"rotate",
                @"on": @"lock", @"off": @"unlock", @"toggle": @"toggle", @"status": @"status",
                @"synonyms": @[@"rotation lock", @"orientation lock", @"portrait lock", @"screen lock orientation"]
            },
            @{
                @"id": @"auto_rotate_inverted",
                @"name": @"Rotation Lock",
                @"cmd": @"rotate",
                @"on": @"unlock", @"off": @"lock", @"toggle": @"toggle", @"status": @"status",
                @"synonyms": @[@"auto rotate", @"auto rotation", @"screen rotation", @"autorotate"]
            },
            @{
                @"id": @"dark_mode",
                @"name": @"Dark Mode",
                @"cmd": @"appearance",
                @"on": @"dark", @"off": @"light", @"toggle": @"toggle",
                @"synonyms": @[@"dark mode", @"night mode", @"dark theme", @"dark appearance"]
            },
            @{
                @"id": @"light_mode",
                @"name": @"Light Mode",
                @"cmd": @"appearance",
                @"on": @"light", @"off": @"dark", @"toggle": @"toggle",
                @"synonyms": @[@"light mode", @"day mode", @"light theme", @"light appearance"]
            },
            @{
                @"id": @"assistive_touch",
                @"name": @"AssistiveTouch",
                @"cmd": @"assistive touch",
                @"on": @"on", @"off": @"off", @"toggle": @"toggle", @"status": @"status",
                @"synonyms": @[@"assistive touch", @"assistivetouch", @"floating button"]
            },
            @{
                @"id": @"audiomix",
                @"name": @"AudioMix",
                @"cmd": @"audiomix",
                @"on": @"on", @"off": @"off", @"toggle": @"toggle",
                @"synonyms": @[@"audiomix", @"audio mix"]
            },
            @{
                @"id": @"anc",
                @"name": @"Noise Cancellation",
                @"cmd": @"anc",
                @"on": @"on", @"off": @"off",
                @"synonyms": @[@"anc", @"noise cancellation", @"noise canceling", @"active noise cancellation"]
            },
            @{
                @"id": @"transparency",
                @"name": @"Transparency Mode",
                @"cmd": @"anc",
                @"on": @"transparency", @"off": @"off",
                @"synonyms": @[@"transparency", @"transparency mode", @"ambient mode"]
            }
        ];
    });

    NSDictionary *bestSpec = nil;
    double bestScore = 0.0;
    for (NSDictionary *spec in specs) {
        double score = RCBestSynonymScore(target, spec[@"synonyms"]);
        if (score > bestScore) {
            bestScore = score;
            bestSpec = spec;
        }
    }

    if (!bestSpec || bestScore < 0.80) return nil;

    RCAssistantVerb effectiveVerb = (verb == RCAssistantVerbNone) ? RCAssistantVerbToggle : verb;
    NSString *arg = nil;
    NSString *actionWord = nil;
    BOOL isQuery = NO;

    switch (effectiveVerb) {
        case RCAssistantVerbOn:
            arg = bestSpec[@"on"];
            actionWord = @"Turn on";
            break;
        case RCAssistantVerbOff:
            arg = bestSpec[@"off"];
            actionWord = @"Turn off";
            break;
        case RCAssistantVerbToggle:
            arg = bestSpec[@"toggle"] ?: bestSpec[@"on"];
            actionWord = bestSpec[@"toggle"] ? @"Toggle" : @"Turn on";
            break;
        case RCAssistantVerbStatus:
            arg = bestSpec[@"status"];
            if (!arg) return nil;
            actionWord = @"Check";
            isQuery = YES;
            break;
        default:
            return nil;
    }

    if (!arg) return nil;
    NSString *command = [NSString stringWithFormat:@"%@ %@", bestSpec[@"cmd"], arg];
    NSString *intent = [NSString stringWithFormat:@"%@_%@", bestSpec[@"id"], arg];
    NSString *summary = [NSString stringWithFormat:@"%@ %@", actionWord, bestSpec[@"name"]];
    return isQuery ? RCQueryStep(intent, command, summary, bestScore)
                   : RCStep(intent, command, summary, bestScore);
}

#pragma mark - Domain Resolvers

static NSInteger RCParsePercentValue(NSString *raw) {
    NSString *s = RCTrimmed([raw lowercaseString]);
    if ([s isEqualToString:@"max"] || [s isEqualToString:@"full"] || [s isEqualToString:@"100%"]) return 100;
    if ([s isEqualToString:@"half"] || [s isEqualToString:@"middle"] || [s isEqualToString:@"mid"]) return 50;
    if ([s isEqualToString:@"quarter"]) return 25;
    if ([s isEqualToString:@"min"] || [s isEqualToString:@"minimum"] || [s isEqualToString:@"zero"]) return 0;
    if ([s hasSuffix:@"%"]) s = [s substringToIndex:s.length - 1];
    NSScanner *scanner = [NSScanner scannerWithString:s];
    NSInteger val = -1;
    if ([scanner scanInteger:&val] && scanner.isAtEnd) {
        return MAX(0, MIN(100, val));
    }
    return -1;
}

static RCAssistantStep * _Nullable RCTryFlashlight(NSString *clause, RCAssistantVerb verb, NSString *target, NSString * _Nullable value) {
    // Dance party: "dance party on/off/toggle/status"
    if ([target containsString:@"dance party"] || [clause containsString:@"dance party"]) {
        NSString *sub = @"";
        if (verb == RCAssistantVerbOn) sub = @" on";
        else if (verb == RCAssistantVerbOff) sub = @" off";
        else if (verb == RCAssistantVerbStatus) sub = @" status";
        return (verb == RCAssistantVerbStatus)
            ? RCQueryStep(@"dance_party_status", @"dance party status", @"Check dance party", 0.96)
            : RCStep(@"dance_party", [@"dance party" stringByAppendingString:sub], @"Toggle flashlight dance party", 0.96);
    }

    NSString *flashTarget = target;
    for (NSString *suffix in @[@" brightness", @" level", @" light"]) {
        if ([flashTarget hasSuffix:suffix] && flashTarget.length > suffix.length) {
            NSString *prefix = RCTrimmed([flashTarget substringToIndex:flashTarget.length - suffix.length]);
            if ([@[@"flashlight", @"flash", @"torch", @"flashlite"] containsObject:prefix]) {
                flashTarget = prefix;
                break;
            }
        }
    }

    NSArray<NSString *> *syns = @[@"flashlight", @"flash light", @"flashlite", @"torch", @"flash", @"phone light", @"camera light", @"led"];
    double score = RCBestSynonymScore(flashTarget, syns);

    // Handle "brighter flashlight" / "dim flashlight" / "flashlight max" / "set flashlight to 50%"
    if (score < 0.80) {
        return nil;
    }

    if (verb == RCAssistantVerbStatus) {
        return RCQueryStep(@"flashlight_status", @"flashlight status", @"Check flashlight status", score);
    }
    if (verb == RCAssistantVerbOn) {
        return RCStep(@"flashlight_on", @"flashlight on", @"Turn on flashlight", score);
    }
    if (verb == RCAssistantVerbOff) {
        return RCStep(@"flashlight_off", @"flashlight off", @"Turn off flashlight", score);
    }
    if (verb == RCAssistantVerbToggle || verb == RCAssistantVerbNone) {
        return RCStep(@"flashlight_toggle", @"flashlight toggle", @"Toggle flashlight", score);
    }
    if (verb == RCAssistantVerbUp) {
        return RCStep(@"flashlight_up", @"flashlight up", @"Increase flashlight brightness", score);
    }
    if (verb == RCAssistantVerbDown) {
        return RCStep(@"flashlight_down", @"flashlight down", @"Decrease flashlight brightness", score);
    }
    if (verb == RCAssistantVerbSet && value.length > 0) {
        NSString *lowVal = [value lowercaseString];
        if ([@[@"dimmer", @"darker", @"lower", @"less", @"down", @"softer"] containsObject:lowVal]) {
            return RCStep(@"flashlight_down", @"flashlight down", @"Decrease flashlight brightness", score);
        }
        if ([@[@"brighter", @"higher", @"stronger", @"more", @"up"] containsObject:lowVal]) {
            return RCStep(@"flashlight_up", @"flashlight up", @"Increase flashlight brightness", score);
        }
        if ([@[@"low", @"medium", @"high", @"max"] containsObject:lowVal]) {
            return RCStep(@"flashlight_level",
                          [NSString stringWithFormat:@"flashlight %@", lowVal],
                          [NSString stringWithFormat:@"Set flashlight to %@", lowVal],
                          score);
        }
        NSInteger pct = RCParsePercentValue(lowVal);
        if (pct >= 0) {
            return RCStep(@"flashlight_level",
                          [NSString stringWithFormat:@"flashlight %ld", (long)pct],
                          [NSString stringWithFormat:@"Set flashlight to %ld%%", (long)pct],
                          score);
        }
    }
    return nil;
}

static RCAssistantStep * _Nullable RCTryMedia(NSString *clause) {
    // Exact / strong natural phrases for playback & media control.
    if ([clause isEqualToString:@"play"] || [clause isEqualToString:@"resume"] ||
        [clause isEqualToString:@"resume music"] || [clause isEqualToString:@"play music"] ||
        [clause isEqualToString:@"unpause"] || [clause isEqualToString:@"start music"] ||
        [clause isEqualToString:@"continue playing"]) {
        return RCStep(@"media_play", @"play", @"Resume playback", 0.98);
    }
    if ([clause isEqualToString:@"pause"] || [clause isEqualToString:@"pause music"] ||
        [clause isEqualToString:@"stop music"] || [clause isEqualToString:@"stop playing"] ||
        [clause isEqualToString:@"pause playback"]) {
        return RCStep(@"media_pause", @"pause", @"Pause playback", 0.98);
    }
    if ([clause isEqualToString:@"play pause"] || [clause isEqualToString:@"play/pause"] ||
        [clause isEqualToString:@"toggle music"] || [clause isEqualToString:@"toggle playback"]) {
        return RCStep(@"media_toggle", @"toggle", @"Toggle play/pause", 0.98);
    }
    if ([clause isEqualToString:@"next"] || [clause isEqualToString:@"skip"] ||
        [clause isEqualToString:@"skip song"] || [clause isEqualToString:@"skip track"] ||
        [clause isEqualToString:@"next song"] || [clause isEqualToString:@"next track"]) {
        return RCStep(@"media_next", @"next", @"Skip to next track", 0.98);
    }
    if ([clause isEqualToString:@"prev"] || [clause isEqualToString:@"previous"] ||
        [clause isEqualToString:@"previous song"] || [clause isEqualToString:@"previous track"] ||
        [clause isEqualToString:@"last song"] || [clause isEqualToString:@"go back a song"]) {
        return RCStep(@"media_prev", @"prev", @"Previous track", 0.98);
    }
    if ([clause isEqualToString:@"what is playing"] || [clause isEqualToString:@"now playing"] ||
        [clause isEqualToString:@"current song"] || [clause isEqualToString:@"what song is this"] ||
        [clause isEqualToString:@"whats playing"]) {
        return RCQueryStep(@"media_info", @"player info", @"Check what is playing", 0.98);
    }
    if ([clause isEqualToString:@"like song"] || [clause isEqualToString:@"like this song"] ||
        [clause isEqualToString:@"love song"] || [clause isEqualToString:@"love this song"]) {
        return RCStep(@"media_like", @"player like", @"Like the current song", 0.96);
    }
    if ([clause isEqualToString:@"queue album"] || [clause isEqualToString:@"queue this album"]) {
        return RCStep(@"media_queue_album", @"player queue album", @"Queue the current album", 0.96);
    }
    if ([clause isEqualToString:@"queue artist"] || [clause isEqualToString:@"queue this artist"]) {
        return RCStep(@"media_queue_artist", @"player queue artist", @"Queue the current artist", 0.96);
    }
    if ([clause hasPrefix:@"seek to "] || [clause hasPrefix:@"seek "]) {
        NSString *pos = RCTrimmed([clause hasPrefix:@"seek to "] ? [clause substringFromIndex:8] : [clause substringFromIndex:5]);
        if (pos.length > 0 && pos.length <= 16) {
            return RCStep(@"media_seek",
                          [NSString stringWithFormat:@"player seek %@", pos],
                          [NSString stringWithFormat:@"Seek to %@", pos],
                          0.92);
        }
    }
    return nil;
}

static RCAssistantStep * _Nullable RCTryVolumeBrightnessAudio(NSString *clause, RCAssistantVerb verb, NSString *target, NSString * _Nullable value) {
    // One-word volume shortcuts
    if ([clause isEqualToString:@"louder"] || [clause isEqualToString:@"turn it up"]) {
        return RCStep(@"volume_up", @"vol up", @"Increase volume", 0.95);
    }
    if ([clause isEqualToString:@"quieter"] || [clause isEqualToString:@"softer"] || [clause isEqualToString:@"turn it down"]) {
        return RCStep(@"volume_down", @"vol down", @"Decrease volume", 0.95);
    }
    if ([clause isEqualToString:@"brighter"] || [clause isEqualToString:@"brighten screen"] || [clause isEqualToString:@"screen brighter"]) {
        return RCStep(@"brightness_up", @"brightness up", @"Increase screen brightness", 0.95);
    }
    if ([clause isEqualToString:@"dimmer"] || [clause isEqualToString:@"dim screen"] || [clause isEqualToString:@"dim the screen"] || [clause isEqualToString:@"darker"]) {
        return RCStep(@"brightness_down", @"brightness down", @"Decrease screen brightness", 0.95);
    }

    // Mute / Ringer
    if ([clause isEqualToString:@"mute"] || [clause isEqualToString:@"mute phone"] ||
        [clause isEqualToString:@"mute media"] || [clause isEqualToString:@"sound off"]) {
        return RCStep(@"mute_on", @"mute on", @"Mute media audio", 0.96);
    }
    if ([clause isEqualToString:@"unmute"] || [clause isEqualToString:@"unmute phone"] ||
        [clause isEqualToString:@"unmute media"] || [clause isEqualToString:@"sound on"]) {
        return RCStep(@"mute_off", @"mute off", @"Unmute media audio", 0.96);
    }
    if ([clause isEqualToString:@"silent mode"] || [clause isEqualToString:@"ringer silent"] ||
        [clause isEqualToString:@"turn on silent mode"] || [clause isEqualToString:@"enable silent mode"]) {
        return RCStep(@"ringer_silent", @"ringer silent", @"Set ringer to silent", 0.96);
    }
    if ([clause isEqualToString:@"ring mode"] || [clause isEqualToString:@"ringer ring"] ||
        [clause isEqualToString:@"turn off silent mode"] || [clause isEqualToString:@"disable silent mode"]) {
        return RCStep(@"ringer_ring", @"ringer ring", @"Set ringer to ring", 0.96);
    }
    if ([target containsString:@"ringer"] || [clause hasPrefix:@"ringer "]) {
        if (verb == RCAssistantVerbStatus) return RCQueryStep(@"ringer_status", @"ringer status", @"Check ringer status", 0.95);
        if (verb == RCAssistantVerbSet && value.length > 0) {
            NSInteger pct = RCParsePercentValue(value);
            if (pct >= 0) {
                return RCStep(@"ringer_volume",
                              [NSString stringWithFormat:@"ringer volume %ld", (long)pct],
                              [NSString stringWithFormat:@"Set ringer volume to %ld%%", (long)pct],
                              0.95);
            }
        }
    }

    // Volume
    double volScore = RCBestSynonymScore(target, @[@"volume", @"vol", @"sound", @"media volume", @"volume level", @"sound level", @"audio level"]);
    if (volScore >= 0.80) {
        if (verb == RCAssistantVerbUp) return RCStep(@"volume_up", @"vol up", @"Increase volume", volScore);
        if (verb == RCAssistantVerbDown) return RCStep(@"volume_down", @"vol down", @"Decrease volume", volScore);
        if (verb == RCAssistantVerbSet && value.length > 0) {
            NSString *lowVal = [value lowercaseString];
            if ([@[@"louder", @"higher", @"up", @"more"] containsObject:lowVal]) {
                return RCStep(@"volume_up", @"vol up", @"Increase volume", volScore);
            }
            if ([@[@"quieter", @"softer", @"lower", @"down", @"less"] containsObject:lowVal]) {
                return RCStep(@"volume_down", @"vol down", @"Decrease volume", volScore);
            }
            NSInteger pct = RCParsePercentValue(value);
            if (pct >= 0) {
                return RCStep(@"volume_set",
                              [NSString stringWithFormat:@"volume %ld", (long)pct],
                              [NSString stringWithFormat:@"Set volume to %ld%%", (long)pct],
                              volScore);
            }
        }
    }

    // Brightness
    double briScore = RCBestSynonymScore(target, @[@"brightness", @"screen brightness", @"display brightness", @"backlight",
                                                   @"brightness level", @"screen brightness level", @"screen light"]);
    if (briScore < 0.80 && verb == RCAssistantVerbSet && value.length > 0 &&
        ([target isEqualToString:@"screen"] || [target isEqualToString:@"display"])) {
        NSString *lowVal = [value lowercaseString];
        if ([@[@"brighter", @"higher", @"up", @"more", @"dimmer", @"darker", @"lower", @"down", @"less"] containsObject:lowVal]) {
            briScore = 0.92;
        }
    }
    if (briScore >= 0.80) {
        if (verb == RCAssistantVerbStatus) return RCQueryStep(@"brightness_status", @"brightness status", @"Check screen brightness", briScore);
        if (verb == RCAssistantVerbUp) return RCStep(@"brightness_up", @"brightness up", @"Increase screen brightness", briScore);
        if (verb == RCAssistantVerbDown) return RCStep(@"brightness_down", @"brightness down", @"Decrease screen brightness", briScore);
        if (verb == RCAssistantVerbSet && value.length > 0) {
            NSString *lowVal = [value lowercaseString];
            if ([@[@"brighter", @"higher", @"up", @"more"] containsObject:lowVal]) {
                return RCStep(@"brightness_up", @"brightness up", @"Increase screen brightness", briScore);
            }
            if ([@[@"dimmer", @"darker", @"lower", @"down", @"less"] containsObject:lowVal]) {
                return RCStep(@"brightness_down", @"brightness down", @"Decrease screen brightness", briScore);
            }
            NSInteger pct = RCParsePercentValue(value);
            if (pct >= 0) {
                return RCStep(@"brightness_set",
                              [NSString stringWithFormat:@"brightness %ld", (long)pct],
                              [NSString stringWithFormat:@"Set screen brightness to %ld%%", (long)pct],
                              briScore);
            }
        }
    }

    return nil;
}

static NSString * _Nullable RCExtractDurationString(NSString *text, NSString * _Nullable * _Nullable outLabel) {
    // Check control verbs first? Handled by caller.
    // Match patterns like "1 hour 30 minutes", "1 hour and 30 minutes", "10m", "20 minutes", "45s", "1h30m", "20:00"
    NSRegularExpression *compoundRe = [NSRegularExpression regularExpressionWithPattern:
        @"(\\d+)\\s*(?:h|hr|hrs|hour|hours)\\s*(?:and\\s+)?(\\d+)\\s*(?:m|min|mins|minute|minutes)(?:\\s+(?:called|named|for)\\s+(.+))?$"
        options:NSRegularExpressionCaseInsensitive error:nil];
    NSTextCheckingResult *m = [compoundRe firstMatchInString:text options:0 range:NSMakeRange(0, text.length)];
    if (m) {
        NSString *h = [text substringWithRange:[m rangeAtIndex:1]];
        NSString *mins = [text substringWithRange:[m rangeAtIndex:2]];
        if (outLabel && [m rangeAtIndex:3].location != NSNotFound) {
            *outLabel = RCTrimmed([text substringWithRange:[m rangeAtIndex:3]]);
        }
        return [NSString stringWithFormat:@"%@h%@m", h, mins];
    }

    NSRegularExpression *singleRe = [NSRegularExpression regularExpressionWithPattern:
        @"(\\d+)\\s*(h|hr|hrs|hour|hours|m|min|mins|minute|minutes|s|sec|secs|second|seconds)\\b(?:\\s+(?:called|named|for)\\s+(.+))?$"
        options:NSRegularExpressionCaseInsensitive error:nil];
    m = [singleRe firstMatchInString:text options:0 range:NSMakeRange(0, text.length)];
    if (m) {
        NSString *num = [text substringWithRange:[m rangeAtIndex:1]];
        NSString *unit = [[text substringWithRange:[m rangeAtIndex:2]] lowercaseString];
        NSString *shortUnit = @"m";
        if ([unit hasPrefix:@"h"]) shortUnit = @"h";
        else if ([unit hasPrefix:@"s"]) shortUnit = @"s";
        if (outLabel && [m rangeAtIndex:3].location != NSNotFound) {
            *outLabel = RCTrimmed([text substringWithRange:[m rangeAtIndex:3]]);
        }
        return [NSString stringWithFormat:@"%@%@", num, shortUnit];
    }

    NSRegularExpression *compactRe = [NSRegularExpression regularExpressionWithPattern:
        @"\\b(\\d+h\\d+m|\\d+:\\d{2}|\\d+[hms])\\b(?:\\s+(?:called|named|for)\\s+(.+))?$"
        options:NSRegularExpressionCaseInsensitive error:nil];
    m = [compactRe firstMatchInString:text options:0 range:NSMakeRange(0, text.length)];
    if (m) {
        NSString *dur = [text substringWithRange:[m rangeAtIndex:1]];
        if (outLabel && [m rangeAtIndex:2].location != NSNotFound) {
            *outLabel = RCTrimmed([text substringWithRange:[m rangeAtIndex:2]]);
        }
        return dur;
    }

    return nil;
}

static RCAssistantStep * _Nullable RCTryTimer(NSString *clause) {
    BOOL mentionsTimer = [clause containsString:@"timer"] || [clause containsString:@"countdown"] || [clause containsString:@"count down"];
    if (!mentionsTimer) return nil;

    if ([clause containsString:@"pause"]) {
        return RCStep(@"timer_pause", @"timer pause", @"Pause the timer", 0.97);
    }
    if ([clause containsString:@"resume"] || [clause containsString:@"unpause"]) {
        return RCStep(@"timer_resume", @"timer resume", @"Resume the timer", 0.97);
    }
    if ([clause containsString:@"stop"] || [clause containsString:@"cancel"] || [clause containsString:@"clear"]) {
        return RCStep(@"timer_stop", @"timer stop", @"Stop the timer", 0.97);
    }
    if ([clause containsString:@"status"] || [clause containsString:@"how much"] || [clause containsString:@"left"] ||
        [clause isEqualToString:@"timer"] || [clause isEqualToString:@"check timer"]) {
        return RCQueryStep(@"timer_status", @"timer status", @"Check timer status", 0.95);
    }

    NSString *label = nil;
    NSString *duration = RCExtractDurationString(clause, &label);
    if (!duration.length) return nil;

    if (label.length > 0) {
        NSString *safeLabel = [label stringByReplacingOccurrencesOfString:@"\"" withString:@""];
        if (safeLabel.length > 0) {
            return RCStep(@"timer_start",
                          [NSString stringWithFormat:@"timer %@ --label \"%@\"", duration, safeLabel],
                          [NSString stringWithFormat:@"Start a %@ timer (%@)", duration, safeLabel],
                          0.97);
        }
    }
    return RCStep(@"timer_start",
                  [NSString stringWithFormat:@"timer %@", duration],
                  [NSString stringWithFormat:@"Start a %@ timer", duration],
                  0.97);
}

static RCAssistantStep * _Nullable RCTryQuickSystemActions(NSString *clause) {
    // Battery / Watch
    if ([clause isEqualToString:@"battery"] || [clause isEqualToString:@"battery status"] ||
        [clause isEqualToString:@"battery level"] || [clause isEqualToString:@"check battery"] ||
        [clause isEqualToString:@"how much battery"] || [clause isEqualToString:@"how much juice"] ||
        [clause isEqualToString:@"what is my battery"]) {
        return RCQueryStep(@"battery_status", @"battery status", @"Check battery status", 0.98);
    }
    if ([clause isEqualToString:@"watch battery"] || [clause isEqualToString:@"apple watch battery"] ||
        [clause isEqualToString:@"check watch battery"] || [clause isEqualToString:@"how much watch battery"]) {
        return RCQueryStep(@"watch_battery", @"watch battery", @"Check Apple Watch battery", 0.98);
    }
    if ([clause hasPrefix:@"watch "]) {
        NSArray<NSString *> *watchModes = @[@"theater", @"silent", @"wake", @"water", @"alwayson"];
        for (NSString *mode in watchModes) {
            if ([clause containsString:mode]) {
                NSString *action = @"toggle";
                if ([clause containsString:@" on"] || [clause containsString:@"enable"]) action = @"on";
                else if ([clause containsString:@" off"] || [clause containsString:@"disable"]) action = @"off";
                return RCStep([NSString stringWithFormat:@"watch_%@", mode],
                              [NSString stringWithFormat:@"watch %@ %@", mode, action],
                              [NSString stringWithFormat:@"%@ Watch %@ mode", [action isEqualToString:@"on"] ? @"Turn on" : [action isEqualToString:@"off"] ? @"Turn off" : @"Toggle", mode],
                              0.95);
            }
        }
    }

    // Navigation & quick actions
    NSString *noThe = [clause stringByReplacingOccurrencesOfString:@" the " withString:@" "];
    if ([noThe hasPrefix:@"the "]) {
        noThe = RCTrimmed([noThe substringFromIndex:4]);
    }
    noThe = RCCollapseSpaces(noThe);

    NSDictionary<NSString *, NSArray<NSString *> *> *phraseToCmd = @{
        @"home": @[
            @"home", @"homescreen", @"go home", @"home screen", @"press home",
            @"go to home", @"go to home screen", @"go to homescreen",
            @"open home screen", @"open homescreen", @"back to home", @"back to home screen",
            @"press home button", @"hit home", @"hit home button", @"tap home", @"tap home button",
            @"home button", @"exit app", @"leave app"
        ],
        @"switcher": @[
            @"switcher", @"app switcher", @"open app switcher", @"recent apps",
            @"show recent apps", @"open switcher", @"show switcher", @"show app switcher",
            @"open recent apps", @"multitasking", @"open multitasking"
        ],
        @"previous app": @[
            @"previous app", @"last app", @"switch back", @"go back to previous app",
            @"switch to previous app", @"switch to last app", @"back to last app"
        ],
        @"open control center": @[
            @"control center", @"open control center", @"show control center", @"pull down control center",
            @"cc", @"open cc", @"show cc", @"pull down cc", @"control centre", @"open control centre"
        ],
        @"open notification center": @[
            @"notification center", @"open notification center", @"show notification center",
            @"open notifications", @"show notifications", @"nc", @"open nc", @"show nc",
            @"notifications", @"pull down notification center", @"pull down notifications"
        ],
        @"clear-notifications": @[
            @"clear notifications", @"clear all notifications", @"dismiss notifications",
            @"wipe notifications", @"dismiss all notifications", @"clear nc"
        ],
        @"spotlight open": @[@"spotlight", @"open spotlight", @"show spotlight", @"spotlight search", @"open search"],
        @"spotlight toggle": @[@"toggle spotlight"],
        @"screenshot": @[@"screenshot", @"screen shot", @"take a screenshot", @"take screenshot", @"capture screen"],
        @"screenrecord start": @[@"start screen recording", @"record screen", @"start recording screen"],
        @"screenrecord stop": @[@"stop screen recording", @"stop recording screen"],
        @"screenrecord toggle": @[@"toggle screen recording", @"screen recording", @"screen record"],
        @"screenrecord status": @[@"screen recording status", @"is screen recording"],
        @"camera snap": @[@"take a photo", @"take a picture", @"take photo", @"take picture", @"snap a photo", @"snap a pic", @"camera shutter"],
        @"camera front": @[@"selfie camera", @"front camera", @"open selfie camera", @"take a selfie"],
        @"camera video": @[@"video camera", @"open video camera"],
        @"camera record-toggle": @[@"record video", @"start recording video", @"stop recording video", @"toggle video recording"],
        @"kill current": @[
            @"close current app", @"kill current app", @"force close current app",
            @"force close this app", @"close this app", @"quit this app",
            @"kill this app", @"close app", @"kill app", @"force close app"
        ],
        @"siri": @[@"activate siri", @"open siri", @"start siri", @"siri"]
    };

    for (NSString *cmd in phraseToCmd) {
        for (NSString *p in phraseToCmd[cmd]) {
            if ([clause isEqualToString:p] || [noThe isEqualToString:p]) {
                BOOL isQuery = [cmd hasSuffix:@"status"];
                NSString *intent = [cmd stringByReplacingOccurrencesOfString:@" " withString:@"_"];
                intent = [intent stringByReplacingOccurrencesOfString:@"-" withString:@"_"];
                return isQuery
                    ? RCQueryStep(intent, cmd, [NSString stringWithFormat:@"Check %@", p], 0.98)
                    : RCStep(intent, cmd, [p capitalizedString], 0.98);
            }
        }
    }

    return nil;
}

#pragma mark - Ranked Fuzzy Target Helper

static void RCFinishRankedMatch(NSArray<NSDictionary<NSString *, id> *> *scoredItems,
                                double minScore,
                                NSDictionary<NSString *, id> * _Nullable * _Nullable outBest,
                                NSArray<NSDictionary<NSString *, id> *> * _Nullable * _Nullable outAlternatives,
                                BOOL *outAmbiguous) {
    if (outBest) *outBest = nil;
    if (outAlternatives) *outAlternatives = @[];
    if (outAmbiguous) *outAmbiguous = NO;

    NSArray<NSDictionary<NSString *, id> *> *sorted = [scoredItems sortedArrayUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        double sa = [a[@"score"] doubleValue];
        double sb = [b[@"score"] doubleValue];
        if (sa > sb) return NSOrderedAscending;
        if (sa < sb) return NSOrderedDescending;
        return NSOrderedSame;
    }];

    if (!sorted.count) return;
    NSDictionary *top1 = sorted[0];
    double s1 = [top1[@"score"] doubleValue];
    if (s1 < minScore) return;

    if (sorted.count >= 2) {
        NSDictionary *top2 = sorted[1];
        double s2 = [top2[@"score"] doubleValue];
        // Exact match (e.g. "Music" = 1.0) wins over partial/prefix match ("MusicRemote" = 0.93).
        BOOL top1Exact = (s1 >= 0.99);
        BOOL top2Exact = (s2 >= 0.99);
        if (s2 >= minScore && (s1 - s2) < 0.06 && !(top1Exact && !top2Exact)) {
            if (outAmbiguous) *outAmbiguous = YES;
            if (outAlternatives) {
                NSUInteger limit = MIN((NSUInteger)3, sorted.count);
                NSMutableArray *alts = [NSMutableArray arrayWithCapacity:limit];
                for (NSUInteger i = 0; i < limit; i++) {
                    if ([sorted[i][@"score"] doubleValue] >= minScore - 0.08) {
                        [alts addObject:sorted[i]];
                    }
                }
                *outAlternatives = alts;
            }
            return;
        }
    }

    if (outBest) *outBest = top1;
}

#pragma mark - Apps, Web Clips, Triggers, Focus, BT, AirPlay

static NSDictionary<NSString *, NSString *> *RCCommonAppShortAliases(void) {
    static NSDictionary *map = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        map = @{
            @"yt": @"youtube",
            @"ig": @"instagram",
            @"insta": @"instagram",
            @"fb": @"facebook",
            @"tt": @"tiktok",
            @"wa": @"whatsapp",
            @"tg": @"telegram",
            @"texts": @"messages",
            @"imessage": @"messages",
            @"rc": @"remotecompanion",
            @"podcast": @"podcasts"
        };
    });
    return map;
}

static NSDictionary<NSString *, NSString *> *RCKnownSchemeFallbackApps(void) {
    static NSDictionary *map = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        map = @{
            @"spotify": @"spotify",
            @"music": @"music",
            @"youtube": @"youtube",
            @"safari": @"safari",
            @"settings": @"settings",
            @"camera": @"camera",
            @"photos": @"photos",
            @"maps": @"maps",
            @"messages": @"messages",
            @"phone": @"phone",
            @"mail": @"mail",
            @"notes": @"notes",
            @"reminders": @"reminders",
            @"calendar": @"calendar",
            @"clock": @"clock",
            @"weather": @"weather",
            @"shortcuts": @"shortcuts"
        };
    });
    return map;
}

static double RCScoreAppEntry(NSString *query, NSDictionary<NSString *, id> *app) {
    NSString *name = app[@"name"];
    NSString *bundleId = app[@"bundleId"];
    if (![name isKindOfClass:[NSString class]] || !name.length) return 0.0;

    NSMutableArray<NSString *> *forms = [NSMutableArray arrayWithObject:name];
    NSString *camelSplit = RCSplitCamelCase(name);
    if (camelSplit.length > 0 && ![camelSplit isEqualToString:name]) {
        [forms addObject:camelSplit];
    }

    double best = 0.0;
    for (NSString *form in forms) {
        double s = RCPhraseSimilarity(query, form);
        if (s > best) best = s;
    }

    // Check short app aliases ("yt" -> "youtube")
    NSString *expanded = RCCommonAppShortAliases()[RCStripPunctuationKeeping([query lowercaseString], @"")];
    if (expanded.length > 0) {
        for (NSString *form in forms) {
            double s = RCPhraseSimilarity(expanded, form);
            if (s > best) best = s * 0.99;
        }
    }

    // Bundle ID tail fallback (capped at 0.90 so real display names win).
    if ([bundleId isKindOfClass:[NSString class]] && bundleId.length > 0) {
        NSString *tail = [[bundleId componentsSeparatedByString:@"."] lastObject];
        if (tail.length >= 3) {
            double tailScore = RCPhraseSimilarity(query, tail) * 0.90;
            if (tailScore > best) best = tailScore;
        }
    }

    return best;
}

static RCAssistantPlan * _Nullable RCTryAppCommand(RCAssistantVerb verb,
                                                   NSString *target,
                                                   RCAssistantMemoContext *memo,
                                                   RCAssistantPolicy *policy,
                                                   NSString *norm) {
    if (verb != RCAssistantVerbOpen && verb != RCAssistantVerbClose) return nil;
    NSString *cleanTarget = RCStripLeadingArticle(target);
    if (!cleanTarget.length) return nil;

    NSArray<NSDictionary<NSString *, id> *> *apps = [memo apps];
    NSMutableArray<NSDictionary<NSString *, id> *> *scored = [NSMutableArray arrayWithCapacity:apps.count];
    NSMutableSet<NSString *> *seenIds = [NSMutableSet set];

    for (NSDictionary<NSString *, id> *app in apps) {
        NSString *name = app[@"name"];
        NSString *bundleId = app[@"bundleId"] ?: @"";
        NSString *url = app[@"url"] ?: @"";
        BOOL isWebClip = [app[@"isWebClip"] boolValue];
        NSString *uniqueKey = isWebClip ? [NSString stringWithFormat:@"clip:%@", url] : [NSString stringWithFormat:@"app:%@", bundleId];
        if ([seenIds containsObject:uniqueKey]) continue;
        [seenIds addObject:uniqueKey];

        double score = RCScoreAppEntry(cleanTarget, app);
        if (score >= policy.minAppScore - 0.08) {
            NSString *cmd = nil;
            NSString *intent = nil;
            if (isWebClip) {
                if (verb == RCAssistantVerbClose) continue;
                cmd = [NSString stringWithFormat:@"url %@", url];
                intent = @"open_webclip";
            } else {
                if (!bundleId.length) continue;
                cmd = [NSString stringWithFormat:@"%@ %@", (verb == RCAssistantVerbClose ? @"kill" : @"open"), bundleId];
                intent = (verb == RCAssistantVerbClose) ? @"close_app" : @"open_app";
            }
            [scored addObject:@{
                @"name": name,
                @"command": cmd,
                @"intent": intent,
                @"score": @(score)
            }];
        }
    }

    NSDictionary *best = nil;
    NSArray *alts = nil;
    BOOL ambiguous = NO;
    RCFinishRankedMatch(scored, policy.minAppScore, &best, &alts, &ambiguous);

    if (ambiguous) {
        RCAssistantPlan *plan = [[RCAssistantPlan alloc] init];
        plan.ok = NO;
        plan.matched = NO;
        plan.code = @"ambiguous";
        plan.normalizedText = norm;
        plan.alternatives = alts;
        NSMutableArray *names = [NSMutableArray array];
        for (NSDictionary *a in alts) [names addObject:a[@"name"]];
        NSString *joined = [names componentsJoinedByString:@", "];
        plan.error = [NSString stringWithFormat:@"Multiple apps match \"%@\": %@", cleanTarget, joined];
        plan.spokenReply = [NSString stringWithFormat:@"Multiple apps match %@: %@", cleanTarget, joined];
        return plan;
    }

    if (best) {
        NSString *actionWord = (verb == RCAssistantVerbClose) ? @"Close" : @"Open";
        RCAssistantStep *step = RCStep(best[@"intent"],
                                       best[@"command"],
                                       [NSString stringWithFormat:@"%@ %@", actionWord, best[@"name"]],
                                       [best[@"score"] doubleValue]);
        step.matchedTarget = best[@"name"];
        RCAssistantPlan *plan = [[RCAssistantPlan alloc] init];
        plan.ok = YES;
        plan.matched = YES;
        plan.code = @"ok";
        plan.normalizedText = norm;
        plan.steps = @[step];
        plan.spokenReply = [NSString stringWithFormat:@"%@ %@", (verb == RCAssistantVerbClose ? @"Closed" : @"Opened"), best[@"name"]];
        return plan;
    }

    // Built-in URL scheme fallback only when appsProvider was empty and target matches a known stock scheme.
    if (verb == RCAssistantVerbOpen && apps.count == 0) {
        NSString *schemeKey = RCCommonAppShortAliases()[cleanTarget] ?: cleanTarget;
        NSString *known = RCKnownSchemeFallbackApps()[schemeKey];
        if (known) {
            RCAssistantStep *step = RCStep(@"open_app",
                                           [NSString stringWithFormat:@"open %@", known],
                                           [NSString stringWithFormat:@"Open %@", [known capitalizedString]],
                                           0.90);
            step.matchedTarget = [known capitalizedString];
            RCAssistantPlan *plan = [[RCAssistantPlan alloc] init];
            plan.ok = YES;
            plan.matched = YES;
            plan.code = @"ok";
            plan.normalizedText = norm;
            plan.steps = @[step];
            plan.spokenReply = [NSString stringWithFormat:@"Opened %@", [known capitalizedString]];
            return plan;
        }
    }

    return nil;
}

static RCAssistantPlan * _Nullable RCTryTriggerMatch(NSString *query,
                                                     double minScore,
                                                     RCAssistantMemoContext *memo,
                                                     NSString *norm) {
    NSString *cleanQuery = RCStripLeadingArticle(query);
    if (!cleanQuery.length) return nil;

    NSArray<NSDictionary<NSString *, id> *> *triggers = [memo triggers];
    NSMutableArray<NSDictionary<NSString *, id> *> *scored = [NSMutableArray arrayWithCapacity:triggers.count];

    for (NSDictionary<NSString *, id> *trig in triggers) {
        NSString *tid = trig[@"id"];
        NSString *name = trig[@"name"];
        if (![tid isKindOfClass:[NSString class]] || !tid.length) continue;
        NSString *display = ([name isKindOfClass:[NSString class]] && name.length > 0) ? name : tid;

        double sName = RCPhraseSimilarity(cleanQuery, display);
        double sId = RCPhraseSimilarity(cleanQuery, tid) * 0.95;
        double score = MAX(sName, sId);
        if (score >= minScore - 0.08) {
            [scored addObject:@{
                @"id": tid,
                @"name": display,
                @"command": [NSString stringWithFormat:@"trigger %@", tid],
                @"hasPrivileged": trig[@"hasPrivileged"] ?: @NO,
                @"hasHardBlocked": trig[@"hasHardBlocked"] ?: @NO,
                @"score": @(score)
            }];
        }
    }

    NSDictionary *best = nil;
    NSArray *alts = nil;
    BOOL ambiguous = NO;
    RCFinishRankedMatch(scored, minScore, &best, &alts, &ambiguous);

    if (ambiguous) {
        RCAssistantPlan *plan = [[RCAssistantPlan alloc] init];
        plan.ok = NO;
        plan.matched = NO;
        plan.code = @"ambiguous";
        plan.normalizedText = norm;
        plan.alternatives = alts;
        NSMutableArray *names = [NSMutableArray array];
        for (NSDictionary *a in alts) [names addObject:a[@"name"]];
        plan.error = [NSString stringWithFormat:@"Multiple triggers match \"%@\": %@", cleanQuery, [names componentsJoinedByString:@", "]];
        plan.spokenReply = plan.error;
        return plan;
    }

    if (!best) return nil;

    if ([best[@"hasHardBlocked"] boolValue]) {
        RCAssistantPlan *plan = [[RCAssistantPlan alloc] init];
        plan.ok = NO;
        plan.matched = YES;
        plan.code = @"blocked";
        plan.normalizedText = norm;
        plan.error = [NSString stringWithFormat:@"Trigger '%@' contains a command blocked from the assistant", best[@"name"]];
        plan.spokenReply = @"That trigger contains a command blocked from the assistant";
        return plan;
    }

    RCAssistantStep *step = RCStep(@"trigger_run",
                                   best[@"command"],
                                   [NSString stringWithFormat:@"Run trigger %@", best[@"name"]],
                                   [best[@"score"] doubleValue]);
    step.matchedTarget = best[@"name"];
    if ([best[@"hasPrivileged"] boolValue]) {
        step.requiresToken = YES;
    }

    RCAssistantPlan *plan = [[RCAssistantPlan alloc] init];
    plan.ok = YES;
    plan.matched = YES;
    plan.code = @"ok";
    plan.normalizedText = norm;
    plan.steps = @[step];
    plan.spokenReply = [NSString stringWithFormat:@"Ran %@", best[@"name"]];
    return plan;
}

static RCAssistantPlan * _Nullable RCTryNamedDeviceList(NSString *query,
                                                        NSArray<NSString *> *candidates,
                                                        double minScore,
                                                        NSString *intent,
                                                        NSString *cmdPrefix,
                                                        NSString *verbLabel,
                                                        NSString *norm) {
    NSString *cleanQuery = RCStripLeadingArticle(query);
    if (!cleanQuery.length) return nil;

    NSMutableArray<NSDictionary<NSString *, id> *> *scored = [NSMutableArray arrayWithCapacity:candidates.count];
    for (NSString *name in candidates) {
        if (![name isKindOfClass:[NSString class]] || !name.length) continue;
        double score = RCPhraseSimilarity(cleanQuery, name);
        if (score >= minScore - 0.08) {
            [scored addObject:@{
                @"name": name,
                @"command": [NSString stringWithFormat:@"%@%@", cmdPrefix, name],
                @"score": @(score)
            }];
        }
    }

    NSDictionary *best = nil;
    NSArray *alts = nil;
    BOOL ambiguous = NO;
    RCFinishRankedMatch(scored, minScore, &best, &alts, &ambiguous);

    if (ambiguous) {
        RCAssistantPlan *plan = [[RCAssistantPlan alloc] init];
        plan.ok = NO;
        plan.matched = NO;
        plan.code = @"ambiguous";
        plan.normalizedText = norm;
        plan.alternatives = alts;
        NSMutableArray *names = [NSMutableArray array];
        for (NSDictionary *a in alts) [names addObject:a[@"name"]];
        plan.error = [NSString stringWithFormat:@"Multiple matches for \"%@\": %@", cleanQuery, [names componentsJoinedByString:@", "]];
        plan.spokenReply = plan.error;
        return plan;
    }

    if (!best) return nil;
    RCAssistantStep *step = RCStep(intent,
                                   best[@"command"],
                                   [NSString stringWithFormat:@"%@ %@", verbLabel, best[@"name"]],
                                   [best[@"score"] doubleValue]);
    step.matchedTarget = best[@"name"];
    RCAssistantPlan *plan = [[RCAssistantPlan alloc] init];
    plan.ok = YES;
    plan.matched = YES;
    plan.code = @"ok";
    plan.normalizedText = norm;
    plan.steps = @[step];
    plan.spokenReply = [NSString stringWithFormat:@"%@ %@", verbLabel, best[@"name"]];
    return plan;
}

#pragma mark - Single-Clause Parser

static RCAssistantPlan *RCPlanError(NSString *code, BOOL matched, NSString *norm, NSString *error, NSString *spoken) {
    RCAssistantPlan *plan = [[RCAssistantPlan alloc] init];
    plan.ok = NO;
    plan.matched = matched;
    plan.code = code;
    plan.normalizedText = norm;
    plan.error = error;
    plan.spokenReply = spoken;
    return plan;
}

static RCAssistantPlan *RCPlanFromStep(RCAssistantStep *step, NSString *norm, NSString *spoken) {
    RCAssistantPlan *plan = [[RCAssistantPlan alloc] init];
    plan.ok = YES;
    plan.matched = YES;
    plan.code = @"ok";
    plan.normalizedText = norm;
    plan.steps = @[step];
    plan.spokenReply = spoken ?: step.summary;
    return plan;
}

static RCAssistantPlan * _Nullable RCTryCustomAliases(NSString *clause,
                                                      RCAssistantContext *context,
                                                      RCAssistantPolicy *policy,
                                                      NSString *norm) {
    if (!context.aliases.count) return nil;
    NSString *matchedTarget = nil;
    NSString *matchedPhrase = nil;

    for (NSString *rawKey in context.aliases) {
        NSString *keyNorm = RCAssistantNormalizeUtterance(rawKey);
        if (keyNorm.length > 0 && [keyNorm isEqualToString:clause]) {
            matchedTarget = context.aliases[rawKey];
            matchedPhrase = keyNorm;
            break;
        }
    }
    if (!matchedTarget) return nil;

    NSArray<NSString *> *cmds = nil;
    NSString *rejectReason = nil;
    if (!RCAssistantValidateAliasTarget(matchedTarget, &cmds, &rejectReason)) {
        return RCPlanError(@"blocked", YES, norm, rejectReason ?: @"Alias target is blocked", @"That alias is blocked by assistant safety rules");
    }

    NSMutableArray<RCAssistantStep *> *steps = [NSMutableArray arrayWithCapacity:cmds.count];
    for (NSString *cmd in cmds) {
        BOOL reqUnlock = NO;
        BOOL reqToken = NO;
        RCAssistantValidateCommand(cmd, &reqUnlock, &reqToken, NULL);
        if (reqUnlock) {
            if (!policy.allowUnlock) {
                return RCPlanError(@"unlock_disabled", YES, norm,
                                   @"Unlocking via assistant is disabled. Run 'rc assistant allow-unlock on' on the phone to enable it.",
                                   @"Unlocking via assistant is disabled");
            }
            if (!context.hasSavedPasscode) {
                return RCPlanError(@"passcode_not_set", YES, norm,
                                   @"No unlock passcode is saved on the phone. Run 'rc unlock-passcode set CODE' on the phone first.",
                                   @"No saved unlock passcode is set");
            }
        }
        RCAssistantStep *step = RCStep(@"alias", cmd, [NSString stringWithFormat:@"Run alias \"%@\"", matchedPhrase], 1.0);
        step.requiresUnlockOptIn = reqUnlock;
        step.requiresToken = reqToken;
        [steps addObject:step];
    }

    RCAssistantPlan *plan = [[RCAssistantPlan alloc] init];
    plan.ok = YES;
    plan.matched = YES;
    plan.code = @"ok";
    plan.normalizedText = norm;
    plan.steps = steps;
    plan.spokenReply = [NSString stringWithFormat:@"Ran %@", matchedPhrase];
    return plan;
}

static RCAssistantPlan *RCParseSingleClause(NSString *clause,
                                            RCAssistantMemoContext *memo,
                                            RCAssistantPolicy *policy) {
    RCAssistantContext *ctx = memo.inner;
    NSString *deviceName = ctx.deviceKind.length ? ctx.deviceKind : @"iPhone";

    // 1. Custom aliases
    RCAssistantPlan *aliasPlan = RCTryCustomAliases(clause, ctx, policy, clause);
    if (aliasPlan) return aliasPlan;

    // 2. Unlock / Wake / Lock (MUST run before hard-block "unlock <PIN>" and generic "open <app>"!)
    NSSet<NSString *> *unlockPhrases = [NSSet setWithObjects:
        @"open iphone", @"open phone", @"open my iphone", @"open my phone",
        @"open the iphone", @"open the phone", @"open ipad", @"open my ipad",
        @"open the ipad", @"open device", @"open my device",
        @"unlock", @"unlock iphone", @"unlock phone", @"unlock my iphone",
        @"unlock my phone", @"unlock the iphone", @"unlock the phone",
        @"unlock ipad", @"unlock my ipad", @"unlock device", @"unlock screen",
        @"get into my phone", @"get into my iphone", @"let me in", nil];
    if ([unlockPhrases containsObject:clause]) {
        if (!policy.allowUnlock) {
            return RCPlanError(@"unlock_disabled", YES, clause,
                               @"Unlocking via assistant is disabled. Run 'rc assistant allow-unlock on' on the phone to enable it.",
                               @"Unlocking via assistant is disabled");
        }
        if (!ctx.hasSavedPasscode) {
            return RCPlanError(@"passcode_not_set", YES, clause,
                               @"No unlock passcode is saved on the phone. Run 'rc unlock-passcode set CODE' on the phone first.",
                               @"No saved unlock passcode is set");
        }
        RCAssistantStep *step = RCStep(@"unlock_saved", @"unlock saved", [NSString stringWithFormat:@"Unlock %@", deviceName], 1.0);
        return RCPlanFromStep(step, clause, [NSString stringWithFormat:@"Unlocked %@", deviceName]);
    }

    NSSet<NSString *> *wakePhrases = [NSSet setWithObjects:
        @"wake", @"wake up", @"wake phone", @"wake iphone", @"wake ipad",
        @"wake my phone", @"wake my iphone", @"wake screen", @"wake up screen",
        @"turn on screen", @"turn screen on", @"screen on", nil];
    if ([wakePhrases containsObject:clause]) {
        RCAssistantStep *step = RCStep(@"wake_screen", @"unlock", [NSString stringWithFormat:@"Wake %@", deviceName], 0.98);
        return RCPlanFromStep(step, clause, [NSString stringWithFormat:@"Woke %@", deviceName]);
    }

    NSSet<NSString *> *lockPhrases = [NSSet setWithObjects:
        @"lock", @"lock phone", @"lock iphone", @"lock ipad",
        @"lock my phone", @"lock my iphone", @"lock the phone", @"lock the iphone",
        @"lock screen", @"lock device", @"sleep screen", @"turn off screen",
        @"turn screen off", @"screen off", nil];
    if ([lockPhrases containsObject:clause]) {
        RCAssistantStep *step = RCStep(@"lock_device", @"lock", [NSString stringWithFormat:@"Lock %@", deviceName], 0.99);
        return RCPlanFromStep(step, clause, [NSString stringWithFormat:@"Locked %@", deviceName]);
    }

    if ([clause isEqualToString:@"is phone locked"] || [clause isEqualToString:@"is iphone locked"] ||
        [clause isEqualToString:@"is my phone locked"] || [clause isEqualToString:@"lock status"] ||
        [clause isEqualToString:@"is locked"]) {
        RCAssistantStep *step = RCQueryStep(@"lock_status", @"is-locked", @"Check lock status", 0.98);
        return RCPlanFromStep(step, clause, @"Checking lock status");
    }

    // 3. Explicit hard-blocked commands (never fall through to app/trigger fuzzy matching)
    NSString *blockReason = nil;
    if (RCIsHardBlockedCommand(clause, &blockReason) ||
        [clause isEqualToString:@"safe mode"] ||
        [clause isEqualToString:@"userspace reboot"]) {
        return RCPlanError(@"blocked", YES, clause,
                           blockReason ?: @"That command is blocked from the assistant",
                           @"That command is not allowed via the assistant");
    }

    // 4. Quick system, navigation, camera, battery, watch
    RCAssistantStep *quickStep = RCTryQuickSystemActions(clause);
    if (quickStep) return RCPlanFromStep(quickStep, clause, quickStep.summary);

    // 5. Media transport & playback
    RCAssistantStep *mediaStep = RCTryMedia(clause);
    if (mediaStep) return RCPlanFromStep(mediaStep, clause, mediaStep.summary);

    // 6. Timers
    RCAssistantStep *timerStep = RCTryTimer(clause);
    if (timerStep) return RCPlanFromStep(timerStep, clause, timerStep.summary);

    // 7. AirPlay built-in speaker / disconnect shortcuts (never trigger AirPlay scan for these!)
    if ([clause isEqualToString:@"airplay iphone"] || [clause isEqualToString:@"airplay to iphone"] ||
        [clause isEqualToString:@"play on iphone"] || [clause isEqualToString:@"play on iphone speaker"] ||
        [clause isEqualToString:@"iphone speaker"] || [clause isEqualToString:@"use iphone speaker"]) {
        RCAssistantStep *step = RCStep(@"airplay_iphone", @"airplay iphone", [NSString stringWithFormat:@"Play on %@ speaker", deviceName], 0.98);
        return RCPlanFromStep(step, clause, [NSString stringWithFormat:@"Switched audio to %@ speaker", deviceName]);
    }
    if ([clause isEqualToString:@"stop airplay"] || [clause isEqualToString:@"disconnect airplay"] ||
        [clause isEqualToString:@"airplay disconnect"] || [clause isEqualToString:@"airplay off"]) {
        RCAssistantStep *step = RCStep(@"airplay_disconnect", @"airplay disconnect", @"Disconnect AirPlay", 0.98);
        return RCPlanFromStep(step, clause, @"Disconnected AirPlay");
    }

    // 8. Extract universal verb/target/value
    RCAssistantVerb verb = RCAssistantVerbNone;
    NSString *target = nil;
    NSString *value = nil;
    RCExtractVerbAndTarget(clause, &verb, &target, &value);

    // 9. Flashlight
    RCAssistantStep *flashStep = RCTryFlashlight(clause, verb, target, value);
    if (flashStep) return RCPlanFromStep(flashStep, clause, flashStep.summary);

    // 10. Volume, brightness, mute, ringer
    RCAssistantStep *avStep = RCTryVolumeBrightnessAudio(clause, verb, target, value);
    if (avStep) return RCPlanFromStep(avStep, clause, avStep.summary);

    // 11. Focus modes (check before generic toggles when "focus" is mentioned)
    if ([clause containsString:@"focus"]) {
        if ([clause isEqualToString:@"focus status"] || [clause isEqualToString:@"what focus is on"] ||
            [clause isEqualToString:@"is focus on"] || [clause isEqualToString:@"check focus"]) {
            return RCPlanFromStep(RCQueryStep(@"focus_status", @"focus status", @"Check Focus status", 0.98), clause, @"Checking Focus status");
        }
        if (verb == RCAssistantVerbOff && ([target isEqualToString:@"focus"] || [target isEqualToString:@"focus mode"])) {
            return RCPlanFromStep(RCStep(@"focus_off", @"focus off", @"Turn off Focus", 0.98), clause, @"Turned off Focus");
        }
        if ([clause isEqualToString:@"focus off"]) {
            return RCPlanFromStep(RCStep(@"focus_off", @"focus off", @"Turn off Focus", 0.98), clause, @"Turned off Focus");
        }
        NSString *focusQuery = target;
        focusQuery = [focusQuery stringByReplacingOccurrencesOfString:@" focus mode" withString:@""];
        focusQuery = [focusQuery stringByReplacingOccurrencesOfString:@" focus" withString:@""];
        focusQuery = RCStripLeadingArticle(focusQuery);
        if (focusQuery.length > 0 && ![focusQuery isEqualToString:@"focus"]) {
            NSString *cmdPrefix = (verb == RCAssistantVerbToggle) ? @"focus toggle " : @"focus on ";
            NSString *verbLabel = (verb == RCAssistantVerbToggle) ? @"Toggle Focus" : @"Turn on Focus";
            RCAssistantPlan *focusPlan = RCTryNamedDeviceList(focusQuery, [memo focusModes], policy.minDeviceScore,
                                                              @"focus_set", cmdPrefix, verbLabel, clause);
            if (focusPlan) return focusPlan;
        }
    }

    // 12. Declarative toggle feature registry (LPM, DND, Wi-Fi, BT, Cellular, Airplane, Location, Rotate, Dark/Light, AssistiveTouch, ANC, AudioMix)
    RCAssistantStep *toggleStep = RCTryToggleFeatureRegistry(verb, target);
    if (toggleStep) return RCPlanFromStep(toggleStep, clause, toggleStep.summary);

    // 13. Explicit Shortcuts & Triggers
    if ([clause hasPrefix:@"run shortcut "] || [clause hasPrefix:@"shortcut "]) {
        NSString *scName = RCTrimmed([clause hasPrefix:@"run shortcut "] ? [clause substringFromIndex:13] : [clause substringFromIndex:9]);
        if (scName.length > 0) {
            NSString *safeName = [scName stringByReplacingOccurrencesOfString:@"\"" withString:@""];
            RCAssistantStep *step = RCStep(@"shortcut_run",
                                           [NSString stringWithFormat:@"shortcut:%@ -i", safeName],
                                           [NSString stringWithFormat:@"Run shortcut %@", safeName],
                                           0.96);
            return RCPlanFromStep(step, clause, [NSString stringWithFormat:@"Ran shortcut %@", safeName]);
        }
    }
    if ([clause hasPrefix:@"run trigger "] || [clause hasPrefix:@"fire trigger "] || [clause hasPrefix:@"trigger "]) {
        NSString *trigQuery = clause;
        if ([clause hasPrefix:@"run trigger "]) trigQuery = [clause substringFromIndex:12];
        else if ([clause hasPrefix:@"fire trigger "]) trigQuery = [clause substringFromIndex:13];
        else trigQuery = [clause substringFromIndex:8];
        RCAssistantPlan *trigPlan = RCTryTriggerMatch(trigQuery, 0.72, memo, clause);
        if (trigPlan) return trigPlan;
    }

    // 14. AirPlay explicit target (ONLY invokes airplayProvider when user mentions airplay/stream/speaker/cast)
    if ([clause hasPrefix:@"airplay "] || [clause hasPrefix:@"airplay to "] ||
        [clause hasPrefix:@"stream to "] || [clause hasPrefix:@"cast to "] ||
        [clause hasPrefix:@"play on "]) {
        NSString *airQuery = target;
        if ([clause hasPrefix:@"play on "]) airQuery = [clause substringFromIndex:8];
        if ([clause hasPrefix:@"cast to "]) airQuery = [clause substringFromIndex:8];
        if ([airQuery hasSuffix:@" speaker"]) {
            // Keep "bedroom speaker" intact because AirPlay device names often end with Speaker.
        }
        RCAssistantPlan *airPlan = RCTryNamedDeviceList(airQuery, [memo airplayDevices], policy.minDeviceScore,
                                                        @"airplay_connect", @"airplay connect ", @"Connect AirPlay to", clause);
        if (airPlan) return airPlan;
    }

    // 15. Bluetooth device connect / disconnect (only on connect/disconnect verbs, NOT "turn off bluetooth" which Step 12 handled)
    if (verb == RCAssistantVerbConnect || verb == RCAssistantVerbDisconnect) {
        NSString *btQuery = target;
        if ([btQuery hasPrefix:@"bluetooth to "]) btQuery = RCTrimmed([btQuery substringFromIndex:13]);
        else if ([btQuery hasPrefix:@"bluetooth "]) btQuery = RCTrimmed([btQuery substringFromIndex:10]);
        else if ([btQuery hasPrefix:@"bt "]) btQuery = RCTrimmed([btQuery substringFromIndex:3]);
        NSString *cmdPrefix = (verb == RCAssistantVerbDisconnect) ? @"bluetooth disconnect " : @"bluetooth connect ";
        NSString *verbLabel = (verb == RCAssistantVerbDisconnect) ? @"Disconnected" : @"Connected";
        RCAssistantPlan *btPlan = RCTryNamedDeviceList(btQuery, [memo bluetoothDevices], policy.minDeviceScore,
                                                       (verb == RCAssistantVerbDisconnect ? @"bt_disconnect" : @"bt_connect"),
                                                       cmdPrefix, verbLabel, clause);
        if (btPlan) return btPlan;
    }

    // 16. Apps & Web Clips (fuzzy)
    RCAssistantPlan *appPlan = RCTryAppCommand(verb, target, memo, policy, clause);
    if (appPlan) return appPlan;

    // 17. High-confidence Trigger fallback (only if user didn't start with an app/device verb)
    if (verb == RCAssistantVerbNone || verb == RCAssistantVerbOn || verb == RCAssistantVerbOpen) {
        NSString *fallbackQuery = (verb == RCAssistantVerbNone) ? clause : target;
        RCAssistantPlan *trigPlan = RCTryTriggerMatch(fallbackQuery, policy.minTriggerScore, memo, clause);
        if (trigPlan) return trigPlan;
    }

    return RCPlanError(@"no_match", NO, clause,
                       [NSString stringWithFormat:@"Could not understand \"%@\"", clause],
                       [NSString stringWithFormat:@"Sorry, I didn't understand %@", clause]);
}

#pragma mark - Compound Splitting & Top-Level Parse

static BOOL RCIsDurationAndPhrase(NSString *clause, NSRange andRange) {
    NSString *before = RCTrimmed([clause substringToIndex:andRange.location]);
    NSString *after = RCTrimmed([clause substringFromIndex:andRange.location + andRange.length]);
    NSRegularExpression *beforeRe = [NSRegularExpression regularExpressionWithPattern:@"\\d+\\s*(h|hr|hrs|hour|hours|m|min|mins|minute|minutes)$"
                                                                            options:NSRegularExpressionCaseInsensitive error:nil];
    NSRegularExpression *afterRe = [NSRegularExpression regularExpressionWithPattern:@"^\\d+\\s*(m|min|mins|minute|minutes|s|sec|secs|second|seconds)\\b"
                                                                           options:NSRegularExpressionCaseInsensitive error:nil];
    return ([beforeRe firstMatchInString:before options:0 range:NSMakeRange(0, before.length)] != nil &&
            [afterRe firstMatchInString:after options:0 range:NSMakeRange(0, after.length)] != nil);
}

static NSArray<NSString *> *RCSplitExplicitClauses(NSString *norm) {
    NSString *work = norm;
    work = [work stringByReplacingOccurrencesOfString:@", then " withString:@";"];
    work = [work stringByReplacingOccurrencesOfString:@" and then " withString:@";"];
    work = [work stringByReplacingOccurrencesOfString:@" then " withString:@";"];
    NSArray<NSString *> *raw = [work componentsSeparatedByString:@";"];
    NSMutableArray<NSString *> *clauses = [NSMutableArray arrayWithCapacity:raw.count];
    for (NSString *part in raw) {
        NSString *t = RCTrimmed(part);
        if (t.length > 0) [clauses addObject:t];
    }
    return clauses;
}

static RCAssistantPlan *RCFinalizeMultiStepPlan(NSArray<RCAssistantPlan *> *subPlans, NSString *norm, RCAssistantPolicy *policy) {
    NSMutableArray<RCAssistantStep *> *allSteps = [NSMutableArray array];
    NSMutableArray<NSString *> *replies = [NSMutableArray array];

    for (RCAssistantPlan *sub in subPlans) {
        if (!sub.ok) {
            sub.normalizedText = norm;
            return sub;
        }
        for (RCAssistantStep *step in sub.steps) {
            if (allSteps.count >= policy.maxSteps) break;
            [allSteps addObject:step];
        }
        if (sub.spokenReply.length > 0) {
            [replies addObject:sub.spokenReply];
        }
        if (allSteps.count >= policy.maxSteps) break;
    }

    RCAssistantPlan *plan = [[RCAssistantPlan alloc] init];
    plan.ok = YES;
    plan.matched = YES;
    plan.code = @"ok";
    plan.normalizedText = norm;
    plan.steps = allSteps;
    plan.spokenReply = [replies componentsJoinedByString:@", and "];
    return plan;
}

RCAssistantPlan *RCAssistantParse(NSString *utterance,
                                  RCAssistantContext * _Nullable context,
                                  RCAssistantPolicy * _Nullable policy) {
    RCAssistantContext *ctx = context ?: [[RCAssistantContext alloc] init];
    RCAssistantPolicy *pol = policy ?: [RCAssistantPolicy defaultPolicy];
    NSString *norm = RCAssistantNormalizeUtterance(utterance);

    if (!norm.length) {
        return RCPlanError(@"empty", NO, @"", @"Empty command", @"I didn't hear a command");
    }

    RCAssistantMemoContext *memo = [[RCAssistantMemoContext alloc] init];
    memo.inner = ctx;

    // 1. Always check if the whole utterance matches a custom alias first.
    RCAssistantPlan *fullAlias = RCTryCustomAliases(norm, ctx, pol, norm);
    if (fullAlias) return fullAlias;

    // 2. Explicit delimiters (";", "and then", "then")
    NSArray<NSString *> *explicitClauses = RCSplitExplicitClauses(norm);
    if (explicitClauses.count > 1) {
        NSMutableArray<RCAssistantPlan *> *subPlans = [NSMutableArray array];
        NSUInteger limit = MIN(pol.maxSteps, explicitClauses.count);
        for (NSUInteger i = 0; i < limit; i++) {
            NSString *subNorm = RCStripTrailingFiller(RCStripLeadingPrefixes(explicitClauses[i]));
            [subPlans addObject:RCParseSingleClause(subNorm, memo, pol)];
        }
        return RCFinalizeMultiStepPlan(subPlans, norm, pol);
    }

    // 3. Soft split on " and " only when not inside a compound timer duration and both halves resolve cleanly.
    NSRange andRange = [norm rangeOfString:@" and "];
    if (andRange.location != NSNotFound && !RCIsDurationAndPhrase(norm, andRange)) {
        NSString *left = RCStripTrailingFiller(RCStripLeadingPrefixes(RCTrimmed([norm substringToIndex:andRange.location])));
        NSString *right = RCStripTrailingFiller(RCStripLeadingPrefixes(RCTrimmed([norm substringFromIndex:andRange.location + andRange.length])));
        if (left.length > 0 && right.length > 0) {
            RCAssistantPlan *leftPlan = RCParseSingleClause(left, memo, pol);
            RCAssistantPlan *rightPlan = RCParseSingleClause(right, memo, pol);
            // If either half hit a hard safety block or both succeeded (or one is unlock_disabled/passcode_not_set), treat as compound.
            BOOL leftActionable = leftPlan.ok || [leftPlan.code isEqualToString:@"unlock_disabled"] ||
                                  [leftPlan.code isEqualToString:@"passcode_not_set"] || [leftPlan.code isEqualToString:@"blocked"];
            BOOL rightActionable = rightPlan.ok || [rightPlan.code isEqualToString:@"unlock_disabled"] ||
                                   [rightPlan.code isEqualToString:@"passcode_not_set"] || [rightPlan.code isEqualToString:@"blocked"];
            if (leftActionable && rightActionable) {
                return RCFinalizeMultiStepPlan(@[leftPlan, rightPlan], norm, pol);
            }
        }
    }

    // 4. Single clause
    RCAssistantPlan *single = RCParseSingleClause(norm, memo, pol);
    if (single.matched || ![single.code isEqualToString:@"no_match"]) {
        return single;
    }

    // 4b. Verb-anchor fallback scan for conversational chatter before a command
    //     (e.g. "i'm done, turn off the flashlight real quick").
    NSArray<NSString *> *normWords = [norm componentsSeparatedByString:@" "];
    if (normWords.count >= 4) {
        NSArray<NSString *> *verbAnchors = @[
            @"turn on ", @"turn off ", @"switch on ", @"switch off ",
            @"enable ", @"disable ", @"toggle ", @"set ", @"make ",
            @"lower ", @"raise ", @"increase ", @"decrease ", @"dim ", @"brighten ",
            @"open ", @"launch ", @"close ", @"unlock ", @"lock ", @"wake ",
            @"pause ", @"play ", @"resume ", @"start ", @"stop ",
            @"connect ", @"disconnect "
        ];
        NSUInteger earliestLoc = NSNotFound;
        for (NSString *anchor in verbAnchors) {
            NSString *needle = [@" " stringByAppendingString:anchor];
            NSRange r = [norm rangeOfString:needle];
            if (r.location != NSNotFound && (earliestLoc == NSNotFound || r.location < earliestLoc)) {
                earliestLoc = r.location;
            }
        }
        if (earliestLoc != NSNotFound) {
            NSString *tail = RCStripTrailingFiller(RCTrimmed([norm substringFromIndex:earliestLoc + 1]));
            if (tail.length > 0 && ![tail isEqualToString:norm]) {
                RCAssistantPlan *anchored = RCParseSingleClause(tail, memo, pol);
                if (anchored.matched || ![anchored.code isEqualToString:@"no_match"]) {
                    anchored.normalizedText = norm;
                    return anchored;
                }
            }
        }
    }

    // 5. Optional LLM fallback seam (disabled in v1 unless caller supplies fallbackResolver).
    if (pol.fallbackResolver) {
        RCAssistantPlan *fb = pol.fallbackResolver(norm, ctx, pol);
        if (fb && fb.steps.count > 0) {
            NSMutableArray<RCAssistantStep *> *validated = [NSMutableArray array];
            for (RCAssistantStep *step in fb.steps) {
                if (validated.count >= pol.maxSteps) break;
                BOOL reqUnlock = NO;
                BOOL reqToken = NO;
                NSString *reason = nil;
                if (!RCAssistantValidateCommand(step.command, &reqUnlock, &reqToken, &reason)) {
                    return RCPlanError(@"blocked", YES, norm, reason ?: @"Fallback command blocked", @"That command is not allowed");
                }
                if (reqUnlock) {
                    if (!pol.allowUnlock) {
                        return RCPlanError(@"unlock_disabled", YES, norm,
                                           @"Unlocking via assistant is disabled. Run 'rc assistant allow-unlock on' on the phone to enable it.",
                                           @"Unlocking via assistant is disabled");
                    }
                    if (!ctx.hasSavedPasscode) {
                        return RCPlanError(@"passcode_not_set", YES, norm,
                                           @"No unlock passcode is saved on the phone. Run 'rc unlock-passcode set CODE' on the phone first.",
                                           @"No saved unlock passcode is set");
                    }
                }
                step.requiresUnlockOptIn = reqUnlock;
                step.requiresToken = reqToken || step.requiresToken;
                [validated addObject:step];
            }
            fb.steps = validated;
            fb.normalizedText = norm;
            return fb;
        }
    }

    return single;
}
