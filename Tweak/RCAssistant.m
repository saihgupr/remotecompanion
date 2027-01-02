#import "RCAssistant.h"
#import "RCFocusDuration.h"

static RCAssistantAddOnActionChecker sAddOnAssistantActionChecker;
void RCAssistantSetAddOnAssistantActionChecker(RCAssistantAddOnActionChecker checker) {
    sAddOnAssistantActionChecker = [checker copy];
}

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
    if (self.runsOffMainThread) dict[@"runsOffMainThread"] = @YES;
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
@property (nonatomic, strong, nullable) NSArray<NSDictionary<NSString *, id> *> *cachedRemoteClients;
@property (nonatomic, strong, nullable) NSMutableDictionary<NSString *, NSNumber *> *cachedAddOnActions;
@property (nonatomic, strong, nullable) NSArray<NSDictionary<NSString *, id> *> *cachedAddOnPhrases;
@property (nonatomic, assign) BOOL loadedAddOnPhrases;
@property (nonatomic, assign) BOOL loadedApps;
@property (nonatomic, assign) BOOL loadedTriggers;
@property (nonatomic, assign) BOOL loadedBluetooth;
@property (nonatomic, assign) BOOL loadedAirPlay;
@property (nonatomic, assign) BOOL loadedFocus;
@property (nonatomic, assign) BOOL loadedRemoteClients;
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

- (NSArray<NSDictionary<NSString *, id> *> *)remoteClients {
    if (!self.loadedRemoteClients) {
        self.loadedRemoteClients = YES;
        self.cachedRemoteClients = self.inner.remoteClientsProvider ? (self.inner.remoteClientsProvider() ?: @[]) : @[];
    }
    return self.cachedRemoteClients;
}

- (BOOL)hasAddOn:(NSString *)addOnId action:(NSString * _Nullable)command {
    if (!addOnId.length) return NO;
    if (!self.cachedAddOnActions) {
        self.cachedAddOnActions = [NSMutableDictionary dictionary];
    }
    NSString *key = [NSString stringWithFormat:@"%@:%@", addOnId, command ?: @""];
    NSNumber *cached = self.cachedAddOnActions[key];
    if (cached) return [cached boolValue];
    BOOL has = self.inner.hasAddOnActionProvider ? self.inner.hasAddOnActionProvider(addOnId, command) : NO;
    self.cachedAddOnActions[key] = @(has);
    return has;
}

- (NSArray<NSDictionary<NSString *, id> *> *)addOnPhrases {
    if (!self.loadedAddOnPhrases) {
        self.loadedAddOnPhrases = YES;
        self.cachedAddOnPhrases = self.inner.addOnPhrasesProvider ? (self.inner.addOnPhrasesProvider() ?: @[]) : @[];
    }
    return self.cachedAddOnPhrases;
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

static BOOL RCIsAllowedAssistantMusicPlayerCmd(NSString *lower) {
    return [lower isEqualToString:@"assistant music-player"] ||
           [lower isEqualToString:@"assistant music-player spotify"] ||
           [lower isEqualToString:@"assistant music-player music"] ||
           [lower isEqualToString:@"assistant music-player auto"];
}

static BOOL RCIsHardBlockedCommand(NSString *trimmed, NSString * _Nullable * _Nullable outReason) {
    NSString *lower = [trimmed lowercaseString];

    if (RCIsAllowedAssistantMusicPlayerCmd(lower)) {
        return NO;
    }

    // OCR tap-by-text is the one "screen ..." command the assistant may run.
    if ([lower hasPrefix:@"screen tap "]) {
        return NO;
    }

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
        @"ldrestart", @"userspace-reboot", @"reboot", @"shutdown", @"uicache",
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

    // Remote RC: "rc-run <clientId> <command>" (and its waiting sibling "rc-run-sync",
    // which Assistant plans use so multi-step commands land in order) is allowed only
    // when the inner command passes the same allowlist on its own. No nesting.
    BOOL remoteSync = [[trimmed lowercaseString] hasPrefix:@"rc-run-sync "];
    if (remoteSync || [[trimmed lowercaseString] hasPrefix:@"rc-run "]) {
        NSString *payload = RCTrimmed([trimmed substringFromIndex:(remoteSync ? 11 : 7)]);
        NSRange firstSpace = [payload rangeOfString:@" "];
        if (firstSpace.location == NSNotFound) {
            if (outRejectReason) *outRejectReason = @"Usage: rc-run <clientId> <command>";
            return NO;
        }
        NSString *inner = RCTrimmed([payload substringFromIndex:firstSpace.location + 1]);
        if (firstSpace.location == 0 || inner.length == 0) {
            if (outRejectReason) *outRejectReason = @"Usage: rc-run <clientId> <command>";
            return NO;
        }
        NSString *innerLower = [inner lowercaseString];
        if ([innerLower hasPrefix:@"rc-run "] || [innerLower hasPrefix:@"rc-run-sync "]) {
            if (outRejectReason) *outRejectReason = @"Remote RC commands cannot be nested";
            return NO;
        }
        BOOL innerUnlock = NO;
        BOOL innerToken = NO;
        NSString *innerReason = nil;
        if (!RCAssistantValidateCommand(inner, &innerUnlock, &innerToken, &innerReason)) {
            if (outRejectReason) *outRejectReason = innerReason ?: @"Inner command is not allowed via assistant";
            return NO;
        }
        // Unlocking another device is allowed here and keeps its flags: the
        // target enforces its own token (sent from the client entry) and saved
        // passcode when the command runs there, exactly as a Remote RC trigger
        // action unlocking it would.
        if (outRequiresUnlockOptIn) *outRequiresUnlockOptIn = innerUnlock;
        if (outRequiresToken) *outRequiresToken = innerToken;
        return YES;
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

    if (RCIsAllowedAssistantMusicPlayerCmd(lower)) {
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

    // Restrict button commands to safe hardware button names or button triggers pause/resume.
    if ([lower hasPrefix:@"button "]) {
        NSString *arg = RCTrimmed([lower substringFromIndex:7]);
        if ([@[@"power", @"lock", @"home", @"volup", @"voldown", @"mute", @"siri", @"back"] containsObject:arg]) {
            return YES;
        }
        if ([arg hasPrefix:@"triggers "]) {
            NSString *sub = RCTrimmed([arg substringFromIndex:9]);
            if ([sub isEqualToString:@"resume"] || [sub isEqualToString:@"pause"] || [sub hasPrefix:@"pause "]) {
                return YES;
            }
        }
        if (outRejectReason) *outRejectReason = @"Unsupported button command for assistant";
        return NO;
    }

    NSArray<NSString *> *exactSafe = @[
        @"lock", @"unlock", @"lock-toggle", @"is-locked", @"lock status",
        @"play", @"pause", @"toggle", @"next", @"prev", @"previous",
        @"vol up", @"vol down", @"home", @"switcher", @"app switcher",
        @"previous app", @"last app",
        @"open control center", @"control-center", @"close control center", @"close-control-center",
        @"open notification center", @"notification-center", @"close notification center", @"close-notification-center",
        @"control center status", @"notification center status", @"orientation status",
        @"island", @"island status", @"accessibility shortcut",
        @"carplay status", @"watch status", @"watch charging", @"watch battery",
        @"tweaks", @"screenshot",
        @"battery", @"battery status", @"clear-notifications",
        @"kill current", @"safari close-tabs",
        @"safari clear-history last-hour", @"safari clear-history today",
        @"safari clear-history today-and-yesterday", @"safari clear-history all-time",
        @"siri", @"haptic", @"is-playing", @"player status",
        @"player transfer", @"player pull", @"player handoff"
    ];
    if ([exactSafe containsObject:lower]) return YES;

    NSArray<NSString *> *safePrefixes = @[
        @"flashlight", @"dance party",
        @"player info", @"player like", @"player love", @"player unlike", @"player dislike", @"player unlove", @"player queue ", @"player seek ",
        @"player transfer ", @"player pull ", @"player handoff ",
        @"volume", @"vol ", @"mute", @"ringer",
        @"brightness", @"timer", @"autolock",
        @"wifi", @"bluetooth", @"bt ", @"cellular", @"cell ", @"location", @"airplane",
        @"dnd", @"low power", @"lpm", @"rotate", @"orientation", @"appearance", @"night shift",
        @"assistive touch", @"assistive-touch", @"assistivetouch",
        @"anc", @"haptics", @"haptic ", @"focus", @"airplay", @"ha", @"toast",
        @"spotlight", @"reachability", @"screenrecord", @"camera",
        @"watch", @"tweaks ", @"nfc scanner", @"stop trigger ",
        @"zefy name ", @"zefy liked songs", @"zefy radio", @"zefy random",
        @"zefy status", @"zefy sleep", @"zefy shuffle", @"zefy repeat", @"zefy like",
        @"zefy album ", @"zefy artist ",
        @"music name ", @"music queue ", @"music append ", @"music love",
        @"mixer volume ", @"mixer playback ",
        @"screen tap ",
        @"open ", @"uiopen ", @"kill ", @"trigger ", @"shortcut:"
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

    // An add-on action that declared assistant phrases may run through the assistant (opt-in per action)
    if (sAddOnAssistantActionChecker && sAddOnAssistantActionChecker(lower)) return YES;

    if (outRejectReason) {
        *outRejectReason = [NSString stringWithFormat:@"Command '%@' is not in the assistant allowlist", trimmed];
    }
    return NO;
}

BOOL RCAssistantValidateRoutineTarget(NSString *target,
                                        NSArray<NSString *> * _Nullable * _Nullable outCommands,
                                        NSString * _Nullable * _Nullable outRejectReason) {
    if (outCommands) *outCommands = nil;
    if (outRejectReason) *outRejectReason = nil;

    NSString *trimmed = RCTrimmed(target);
    if (trimmed.length == 0) {
        if (outRejectReason) *outRejectReason = @"Routine target cannot be empty";
        return NO;
    }

    NSArray<NSString *> *rawParts = [trimmed componentsSeparatedByString:@";"];
    NSMutableArray<NSString *> *commands = [NSMutableArray array];
    for (NSString *part in rawParts) {
        NSString *cmd = RCTrimmed(part);
        if (cmd.length == 0) continue;
        NSString *reason = nil;
        if (!RCAssistantValidateCommand(cmd, NULL, NULL, &reason)) {
            if (outRejectReason) *outRejectReason = reason ?: @"Unsafe routine command";
            return NO;
        }
        [commands addObject:cmd];
    }

    if (commands.count == 0) {
        if (outRejectReason) *outRejectReason = @"Routine target cannot be empty";
        return NO;
    }
    if (commands.count > 3) {
        if (outRejectReason) *outRejectReason = @"Routine chains are limited to 3 commands";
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

static NSString *RCLowercaseOutsideQuotes(NSString *s) {
    NSMutableString *out = [NSMutableString stringWithCapacity:s.length];
    BOOL inQuote = NO;
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if (c == '"') {
            inQuote = !inQuote;
            [out appendFormat:@"%C", c];
        } else if (inQuote) {
            [out appendFormat:@"%C", c];
        } else {
            [out appendString:[[NSString stringWithCharacters:&c length:1] lowercaseString]];
        }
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

static NSString *RCStripTrailingFillerMode(NSString *s, BOOL keepDeviceSuffixes) {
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
            if (keepDeviceSuffixes && ([suf containsString:@"phone"] || [suf containsString:@"ipad"] || [suf containsString:@"device"])) {
                continue;
            }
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

static NSString *RCStripTrailingFiller(NSString *s) {
    return RCStripTrailingFillerMode(s, NO);
}

// With keepDeviceSuffixes, "on the ipad" and friends stay in the text so a clause can
// name another device ("set volume to 50 on the ipad") instead of having the device
// silently treated as this one. The public normalizer keeps the historical behavior.
static NSString *RCAssistantNormalizeUtteranceMode(NSString *raw, BOOL keepDeviceSuffixes) {
    if (![raw isKindOfClass:[NSString class]]) return @"";
    NSString *s = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!s.length) return @"";

    s = [s stringByReplacingOccurrencesOfString:@"’" withString:@"'"];
    s = [s stringByReplacingOccurrencesOfString:@"‘" withString:@"'"];
    s = [s stringByReplacingOccurrencesOfString:@"“" withString:@"\""];
    s = [s stringByReplacingOccurrencesOfString:@"”" withString:@"\""];
    // Lowercase words outside quoted text, so `toast "Hi"` keeps its message case.
    s = RCLowercaseOutsideQuotes(s);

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

    // Replace sentence-level punctuation with spaces while keeping % : . - / ; _ "
    // (underscores and quotes are part of Home Assistant entity IDs and toast text).
    s = RCStripPunctuationKeeping(s, @"%:.-/;_\"");
    // Remove stray periods at the end of sentences without breaking numbers/domains.
    while ([s hasSuffix:@"."] || [s hasSuffix:@";"]) {
        s = RCTrimmed([s substringToIndex:s.length - 1]);
    }

    s = RCConvertSpokenNumbers(s);
    s = [s stringByReplacingOccurrencesOfString:@" percent" withString:@"%"];
    for (int i = 0; i < 3; i++) {
        NSString *before = s;
        s = RCStripLeadingPrefixes(s);
        s = RCStripTrailingFillerMode(s, keepDeviceSuffixes);
        if ([s isEqualToString:before]) break;
    }
    return RCCollapseSpaces(s);
}

NSString *RCAssistantNormalizeUtterance(NSString *raw) {
    return RCAssistantNormalizeUtteranceMode(raw, NO);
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

        // Longest prefix wins, so "switch audio to X" is connect and "switch to X" is open,
        // not toggle; the order above still settles prefixes of the same length.
        NSString *bestPrefix = nil;
        RCAssistantVerb bestVerb = RCAssistantVerbNone;
        for (NSNumber *vNum in order) {
            for (NSString *p in verbPrefixes[vNum]) {
                if (![clause hasPrefix:p]) continue;
                if (!bestPrefix || p.length > bestPrefix.length) {
                    bestPrefix = p;
                    bestVerb = [vNum integerValue];
                }
            }
        }
        if (bestPrefix) {
            verb = bestVerb;
            target = RCTrimmed([clause substringFromIndex:bestPrefix.length]);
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

static RCAssistantStep *RCAddOnStep(NSString *intent, NSString *command, NSString *summary, double confidence) {
    RCAssistantStep *step = RCStep(intent, command, summary, confidence);
    step.runsOffMainThread = YES;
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
                @"id": @"night_shift",
                @"name": @"Night Shift",
                @"cmd": @"night shift",
                @"on": @"on", @"off": @"off", @"toggle": @"toggle", @"status": @"status",
                @"synonyms": @[@"night shift", @"nightshift", @"blue light filter", @"warm screen"]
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
        [clause isEqualToString:@"skip the song"] || [clause isEqualToString:@"skip the track"] ||
        [clause isEqualToString:@"skip this song"] || [clause isEqualToString:@"skip this track"] ||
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
        [clause isEqualToString:@"whats playing"] || [clause isEqualToString:@"player info"] ||
        [clause isEqualToString:@"player status"]) {
        return RCQueryStep(@"media_info", @"player info", @"Check what is playing", 0.98);
    }
    if ([@[
        @"like", @"like song", @"like this song", @"like the song", @"like current song", @"like the current song",
        @"like track", @"like this track", @"like the track", @"like current track", @"like the current track",
        @"love", @"love song", @"love this song", @"love the song", @"love current song", @"love the current song",
        @"love track", @"love this track", @"love the track", @"love current track", @"love the current track",
        @"favorite this song", @"favorite the song", @"heart this song", @"heart the song"
    ] containsObject:clause]) {
        return RCAddOnStep(@"media_like", @"player like", @"Like the current song", 0.96);
    }
    if ([@[
        @"unlike", @"unlike song", @"unlike this song", @"unlike the song", @"unlike current song", @"unlike the current song",
        @"unlike track", @"unlike this track", @"unlike the track", @"unlike current track", @"unlike the current track",
        @"dislike", @"dislike song", @"dislike this song", @"dislike the song", @"dislike current song", @"dislike the current song",
        @"dislike track", @"dislike this track", @"dislike the track", @"dislike current track", @"dislike the current track",
        @"unlove", @"unlove song", @"unlove this song", @"unlove the song", @"unlove current song", @"unlove the current song",
        @"unlove track", @"unlove this track", @"unlove the track", @"unlove current track", @"unlove the current track",
        @"unfavorite", @"unfavorite song", @"unfavorite this song", @"unfavorite the song",
        @"unfavorite track", @"unfavorite this track", @"unfavorite the track",
        @"unheart", @"unheart song", @"unheart this song", @"unheart the song",
        @"unheart track", @"unheart this track", @"unheart the track",
        @"remove like", @"remove heart"
    ] containsObject:clause]) {
        return RCAddOnStep(@"media_unlike", @"player unlike", @"Unlike the current song", 0.96);
    }
    if ([@[@"queue album", @"queue this album", @"queue the album", @"queue current album"] containsObject:clause]) {
        return RCAddOnStep(@"media_queue_album", @"player queue album", @"Queue the current album", 0.96);
    }
    if ([@[@"queue artist", @"queue this artist", @"queue the artist", @"queue current artist"] containsObject:clause]) {
        return RCAddOnStep(@"media_queue_artist", @"player queue artist", @"Queue the current artist", 0.96);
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
    // Navigation & quick actions
    NSString *noThe = [clause stringByReplacingOccurrencesOfString:@" the " withString:@" "];
    if ([noThe hasPrefix:@"the "]) {
        noThe = RCTrimmed([noThe substringFromIndex:4]);
    }
    noThe = RCCollapseSpaces(noThe);

    NSDictionary<NSString *, NSArray<NSString *> *> *phraseToCmd = @{
        @"battery status": @[@"battery", @"battery status", @"battery level"],
        @"watch battery": @[@"watch battery", @"apple watch battery"],
        @"watch charging": @[@"watch charging", @"apple watch charging"],
        @"home": @[
            @"home", @"homescreen", @"go home", @"home screen", @"press home",
            @"go to home", @"go to home screen", @"go to homescreen",
            @"open home screen", @"open homescreen", @"back to home", @"back to home screen",
            @"press home button", @"hit home", @"hit home button", @"tap home", @"tap home button",
            @"home button", @"exit app", @"leave app"
        ],
        @"button back": @[
            @"go back", @"back"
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
        @"close control center": @[
            @"close control center", @"hide control center", @"dismiss control center",
            @"close cc", @"hide cc", @"dismiss cc", @"close control centre"
        ],
        @"open notification center": @[
            @"notification center", @"open notification center", @"show notification center",
            @"open notifications", @"show notifications", @"nc", @"open nc", @"show nc",
            @"notifications", @"pull down notification center", @"pull down notifications"
        ],
        @"close notification center": @[
            @"close notification center", @"hide notification center", @"dismiss notification center",
            @"close nc", @"hide nc", @"dismiss nc", @"close notifications", @"hide notifications"
        ],
        @"clear-notifications": @[
            @"clear notifications", @"clear all notifications", @"dismiss notifications",
            @"wipe notifications", @"dismiss all notifications", @"clear nc"
        ],
        @"spotlight open": @[@"spotlight", @"open spotlight", @"show spotlight", @"spotlight search", @"open search"],
        @"spotlight close": @[@"close spotlight", @"hide spotlight", @"dismiss spotlight"],
        @"spotlight toggle": @[@"toggle spotlight"],
        @"island": @[@"island", @"dynamic island", @"show dynamic island", @"whats in the dynamic island", @"what is in the dynamic island"],
        @"accessibility shortcut": @[@"accessibility shortcut", @"run accessibility shortcut", @"trigger accessibility shortcut"],
        @"screenshot": @[@"screenshot", @"screen shot", @"take a screenshot", @"take screenshot", @"capture screen"],
        @"screenrecord start": @[@"start screen recording", @"record screen", @"start recording screen"],
        @"screenrecord stop": @[@"stop screen recording", @"stop recording screen"],
        @"screenrecord toggle": @[@"toggle screen recording", @"screen recording", @"screen record"],
        @"screenrecord status": @[@"screen recording status", @"is screen recording"],
        @"camera snap": @[@"take a photo", @"take a picture", @"take photo", @"take picture", @"snap a photo", @"snap a pic", @"camera shutter"],
        @"camera front": @[@"selfie camera", @"front camera", @"open selfie camera", @"take a selfie"],
        @"camera record-toggle": @[@"record video", @"start recording video", @"stop recording video", @"toggle video recording"],
        @"kill current": @[
            @"close current app", @"kill current app", @"force close current app",
            @"force close this app", @"close this app", @"quit this app",
            @"kill this app", @"close app", @"kill app", @"force close app"
        ],
        @"siri": @[@"activate siri", @"open siri", @"start siri", @"siri"],
        @"haptic": @[@"haptic", @"play haptic", @"vibrate", @"haptic tap"]
    };

    for (NSString *cmd in phraseToCmd) {
        for (NSString *p in phraseToCmd[cmd]) {
            if ([clause isEqualToString:p] || [noThe isEqualToString:p]) {
                BOOL isQuery = [cmd hasSuffix:@"status"] || [cmd isEqualToString:@"island"];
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

static RCAssistantStep * _Nullable RCTryOrientation(NSString *clause) {
    NSString *clean = [clause stringByReplacingOccurrencesOfString:@" the " withString:@" "];
    clean = [clean stringByReplacingOccurrencesOfString:@" my " withString:@" "];
    clean = RCCollapseSpaces(clean);

    // Rotation quarter-turns
    if ([@[@"rotate counterclockwise", @"rotate counter clockwise", @"rotate anticlockwise",
           @"rotate screen counterclockwise", @"rotate screen counter clockwise",
           @"rotate left", @"rotate screen left", @"turn screen left"] containsObject:clean]) {
        return RCStep(@"orientation_rotate_ccw", @"orientation rotate counterclockwise", @"Rotate screen counterclockwise", 0.96);
    }
    if ([@[@"rotate screen", @"rotate phone", @"rotate iphone", @"rotate ipad", @"rotate display",
           @"turn screen", @"turn sideways", @"rotate sideways",
           @"rotate clockwise", @"rotate screen clockwise", @"rotate right", @"rotate screen right", @"turn screen right"] containsObject:clean]) {
        return RCStep(@"orientation_rotate_cw", @"orientation rotate clockwise", @"Rotate screen clockwise", 0.96);
    }

    // Explicit orientation modes
    NSDictionary<NSString *, NSArray<NSString *> *> *modes = @{
        @"landscape left": @[@"landscape", @"landscape mode", @"landscape left", @"horizontal", @"horizontal mode", @"sideways"],
        @"landscape right": @[@"landscape right"],
        @"portrait": @[@"portrait", @"portrait mode", @"vertical", @"vertical mode", @"upright"],
        @"portrait upside down": @[@"upside down", @"portrait upside down", @"inverted"],
        @"auto": @[@"auto orientation", @"automatic orientation", @"reset orientation", @"orientation auto"]
    };
    for (NSString *mode in modes) {
        for (NSString *alias in modes[mode]) {
            if ([clean isEqualToString:alias] ||
                [clean isEqualToString:[@"orientation " stringByAppendingString:alias]] ||
                [clean isEqualToString:[@"orientation set " stringByAppendingString:alias]] ||
                [clean isEqualToString:[@"set orientation to " stringByAppendingString:alias]] ||
                [clean isEqualToString:[@"set orientation " stringByAppendingString:alias]]) {
                return RCStep(@"orientation_set",
                              [NSString stringWithFormat:@"orientation set %@", mode],
                              [NSString stringWithFormat:@"Set orientation to %@", mode],
                              0.96);
            }
        }
    }
    return nil;
}

static RCAssistantStep * _Nullable RCTryHardwareButton(NSString *clause) {
    NSString *clean = [clause stringByReplacingOccurrencesOfString:@" the " withString:@" "];
    clean = RCCollapseSpaces(clean);

    NSString *target = nil;
    NSArray<NSString *> *verbs = @[@"press ", @"hit ", @"push ", @"click ", @"tap "];
    for (NSString *v in verbs) {
        if ([clean hasPrefix:v]) {
            target = RCTrimmed([clean substringFromIndex:v.length]);
            break;
        }
    }
    if (!target) {
        if ([clean hasSuffix:@" button"] || [clean hasSuffix:@" key"]) {
            target = clean;
        } else {
            return nil;
        }
    }
    if ([target hasSuffix:@" button"]) target = RCTrimmed([target substringToIndex:target.length - 7]);
    else if ([target hasSuffix:@" key"]) target = RCTrimmed([target substringToIndex:target.length - 4]);

    NSDictionary<NSString *, NSString *> *btnMap = @{
        @"power": @"power", @"side": @"power", @"sleep": @"power", @"sleep wake": @"power",
        @"lock": @"lock",
        @"home": @"home",
        @"volume up": @"volup", @"vol up": @"volup", @"volup": @"volup",
        @"volume down": @"voldown", @"vol down": @"voldown", @"voldown": @"voldown",
        @"mute": @"mute", @"ringer": @"mute",
        @"siri": @"siri",
        @"back": @"back"
    };
    NSString *btn = btnMap[target];
    if (!btn) return nil;
    if ([btn isEqualToString:@"siri"]) return RCStep(@"siri", @"siri", @"Activate Siri", 0.96);
    return RCStep([NSString stringWithFormat:@"button_%@", btn],
                  [NSString stringWithFormat:@"button %@", btn],
                  [NSString stringWithFormat:@"Press %@ button", target],
                  0.97);
}

static RCAssistantStep * _Nullable RCTryAutoLock(NSString *clause, RCAssistantVerb verb, NSString *target, NSString * _Nullable value) {
    BOOL mentions = [clause containsString:@"autolock"] || [clause containsString:@"auto lock"] ||
                    [clause containsString:@"auto-lock"] || [clause containsString:@"display sleep"] ||
                    [clause containsString:@"screen timeout"] || [clause containsString:@"sleep timer"];
    if (!mentions) return nil;

    if (verb == RCAssistantVerbStatus || [clause containsString:@"status"] || [clause containsString:@"what is"]) {
        return RCQueryStep(@"autolock_status", @"autolock status", @"Check Auto-Lock", 0.95);
    }
    if (verb == RCAssistantVerbOff || [clause containsString:@"never"] || [value isEqualToString:@"never"] || [value isEqualToString:@"off"]) {
        return RCStep(@"autolock_never", @"autolock never", @"Disable Auto-Lock (Never)", 0.96);
    }
    if (verb == RCAssistantVerbToggle) {
        return RCStep(@"autolock_toggle", @"autolock toggle", @"Toggle Auto-Lock", 0.95);
    }
    NSString *dur = RCExtractDurationString(value.length ? value : clause, NULL);
    if (dur.length > 0) {
        return RCStep(@"autolock_set",
                      [NSString stringWithFormat:@"autolock %@", dur],
                      [NSString stringWithFormat:@"Set Auto-Lock to %@", dur],
                      0.96);
    }
    if ([target isEqualToString:@"autolock"] || [target isEqualToString:@"auto lock"] || [target isEqualToString:@"display sleep"]) {
        return RCQueryStep(@"autolock_status", @"autolock status", @"Check Auto-Lock", 0.90);
    }
    return nil;
}

static RCAssistantStep * _Nullable RCTryDeviceLists(NSString *clause) {
    static NSSet<NSString *> *bluetoothPhrases = nil;
    static NSSet<NSString *> *airplayPhrases = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        bluetoothPhrases = [NSSet setWithObjects:
            @"bluetooth list", @"bt list",
            @"list bluetooth", @"list bluetooth devices", @"list bluetooth device",
            @"list paired bluetooth", @"list paired bluetooth devices",
            @"list my bluetooth devices", @"list my paired bluetooth devices",
            @"show bluetooth", @"show bluetooth devices", @"show paired bluetooth devices",
            @"show my bluetooth devices", @"paired bluetooth devices", @"bluetooth devices",
            @"what bluetooth devices", @"what are my bluetooth devices",
            @"what bluetooth devices are paired", nil];
        airplayPhrases = [NSSet setWithObjects:
            @"airplay list",
            @"list airplay", @"list airplay devices", @"list airplay speakers",
            @"list airplay receivers", @"list speakers", @"list my airplay devices",
            @"list my speakers", @"show airplay", @"show airplay devices",
            @"show airplay speakers", @"show speakers", @"airplay devices",
            @"airplay speakers", @"available airplay devices", @"available speakers",
            @"what airplay devices", @"what speakers", nil];
    });
    if ([bluetoothPhrases containsObject:clause]) {
        return RCQueryStep(@"bluetooth_list", @"bluetooth list", @"List paired Bluetooth devices", 0.99);
    }
    if ([airplayPhrases containsObject:clause]) {
        return RCQueryStep(@"airplay_list", @"airplay list", @"List AirPlay devices", 0.99);
    }
    return nil;
}

static RCAssistantStep * _Nullable RCTryUniversalStatusQuery(NSString *clause) {
    // Never treat imperative action commands as status queries.
    NSArray<NSString *> *actionStarters = @[
        @"turn on ", @"turn off ", @"switch on ", @"switch off ", @"enable ", @"disable ",
        @"toggle ", @"set ", @"make ", @"put ", @"open ", @"close ", @"launch ", @"kill ",
        @"press ", @"hit ", @"push ", @"click ", @"start ", @"stop ", @"pause ", @"play ",
        @"connect ", @"disconnect ", @"transfer ", @"pull ", @"show dynamic", @"show control",
        @"show notification", @"show spotlight", @"show app switcher", @"show recent"
    ];
    for (NSString *a in actionStarters) {
        if ([clause hasPrefix:a]) return nil;
    }

    BOOL looksLikeQuery = NO;
    NSArray<NSString *> *queryStarters = @[
        @"what is ", @"whats ", @"what ", @"check ", @"tell me ", @"how is ", @"how much ", @"is ", @"are ", @"show status "
    ];
    for (NSString *q in queryStarters) {
        if ([clause hasPrefix:q]) {
            looksLikeQuery = YES;
            break;
        }
    }
    if (!looksLikeQuery) {
        for (NSString *suf in @[@" status", @" state", @" level", @" percentage"]) {
            if ([clause hasSuffix:suf]) {
                looksLikeQuery = YES;
                break;
            }
        }
    }
    if (!looksLikeQuery) return nil;

    // Specific multi-word state checks that would lose meaning if words like "playing" or "charging" are stripped.
    if ([clause containsString:@"playing"] || [clause containsString:@"playback"]) {
        return RCQueryStep(@"player_status", @"player status", @"Check playback status", 0.96);
    }
    if ([clause containsString:@"watch"] && [clause containsString:@"charging"]) {
        return RCQueryStep(@"watch_charging", @"watch charging", @"Check Apple Watch charging", 0.97);
    }
    if ([clause containsString:@"watch"] && [clause containsString:@"face"]) {
        return RCQueryStep(@"watch_face_status", @"watch face status", @"Check Apple Watch face", 0.97);
    }

    NSString *concept = clause;
    for (NSString *q in @[@"what is ", @"whats ", @"what ", @"check ", @"tell me ", @"how is ", @"how much ", @"show status ", @"is ", @"are "]) {
        if ([concept hasPrefix:q]) {
            concept = RCTrimmed([concept substringFromIndex:q.length]);
            break;
        }
    }

    NSArray<NSString *> *stripWords = @[
        @"the", @"my", @"current", @"phone", @"iphone", @"ipad", @"device",
        @"status", @"state", @"level", @"percentage", @"set", @"to", @"at", @"in",
        @"right", @"now", @"left", @"currently", @"on", @"off", @"open", @"closed",
        @"enabled", @"disabled", @"running", @"connected", @"active", @"apple"
    ];
    NSSet<NSString *> *stripSet = [NSSet setWithArray:stripWords];
    NSMutableArray<NSString *> *kept = [NSMutableArray array];
    for (NSString *tok in [concept componentsSeparatedByString:@" "]) {
        if (!tok.length) continue;
        // Keep "screen" only if nothing else meaningful remains; keep "locked"/"unlocked" handled below.
        if ([stripSet containsObject:tok]) continue;
        [kept addObject:tok];
    }
    NSString *core = [kept componentsJoinedByString:@" "];
    if (!core.length) return nil;
    // Strip trailing "screen" unless core IS "screen" (e.g. "lock screen" -> "lock", "battery" stays "battery").
    if ([core hasSuffix:@" screen"] && core.length > 7) core = RCTrimmed([core substringToIndex:core.length - 7]);
    if ([core hasPrefix:@"screen "] && core.length > 7) core = RCTrimmed([core substringFromIndex:7]);

    static NSArray<NSDictionary *> *statusTable = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        statusTable = @[
            @{@"id": @"battery_status", @"cmd": @"battery status", @"name": @"battery status",
              @"syns": @[@"battery", @"charge", @"juice", @"battery power"]},
            @{@"id": @"watch_battery", @"cmd": @"watch battery", @"name": @"Apple Watch battery",
              @"syns": @[@"watch battery", @"watch charge"]},
            @{@"id": @"watch_status", @"cmd": @"watch status", @"name": @"Apple Watch connection",
              @"syns": @[@"watch"]},
            @{@"id": @"carplay_status", @"cmd": @"carplay status", @"name": @"CarPlay connection",
              @"syns": @[@"carplay", @"car play"]},
            @{@"id": @"lock_status", @"cmd": @"is-locked", @"name": @"lock status",
              @"syns": @[@"lock", @"locked", @"unlocked", @"lock screen"]},
            @{@"id": @"player_info", @"cmd": @"player info", @"name": @"what is playing",
              @"syns": @[@"song", @"track", @"now playing", @"music", @"current song"]},
            @{@"id": @"orientation_status", @"cmd": @"orientation status", @"name": @"screen orientation",
              @"syns": @[@"orientation", @"landscape", @"portrait"]},
            @{@"id": @"rotate_status", @"cmd": @"rotate status", @"name": @"rotation lock",
              @"syns": @[@"rotation lock", @"orientation lock", @"auto rotate"]},
            @{@"id": @"cc_status", @"cmd": @"control center status", @"name": @"Control Center",
              @"syns": @[@"control center", @"cc"]},
            @{@"id": @"nc_status", @"cmd": @"notification center status", @"name": @"Notification Center",
              @"syns": @[@"notification center", @"nc"]},
            @{@"id": @"island_status", @"cmd": @"island", @"name": @"Dynamic Island",
              @"syns": @[@"island", @"dynamic island", @"live activity", @"live activities"]},
            @{@"id": @"autolock_status", @"cmd": @"autolock status", @"name": @"Auto-Lock",
              @"syns": @[@"autolock", @"auto lock", @"display sleep", @"screen timeout"]},
            @{@"id": @"reachability_status", @"cmd": @"reachability status", @"name": @"Reachability",
              @"syns": @[@"reachability"]},
            @{@"id": @"appearance_status", @"cmd": @"appearance status", @"name": @"appearance",
              @"syns": @[@"appearance", @"dark mode", @"light mode", @"theme"]},
            @{@"id": @"night_shift_status", @"cmd": @"night shift status", @"name": @"Night Shift",
              @"syns": @[@"night shift", @"nightshift"]},
            @{@"id": @"ringer_status", @"cmd": @"ringer status", @"name": @"ringer",
              @"syns": @[@"ringer", @"silent mode", @"ring mode"]},
            @{@"id": @"volume_status", @"cmd": @"volume", @"name": @"volume",
              @"syns": @[@"volume", @"vol", @"sound"]},
            @{@"id": @"mute_status", @"cmd": @"mute status", @"name": @"mute status",
              @"syns": @[@"mute", @"muted"]},
            @{@"id": @"haptics_status", @"cmd": @"haptics status", @"name": @"haptics",
              @"syns": @[@"haptics", @"vibration"]},
            @{@"id": @"brightness_status", @"cmd": @"brightness status", @"name": @"screen brightness",
              @"syns": @[@"brightness", @"backlight"]},
            @{@"id": @"flashlight_status", @"cmd": @"flashlight status", @"name": @"flashlight",
              @"syns": @[@"flashlight", @"torch", @"flash"]},
            @{@"id": @"wifi_status", @"cmd": @"wifi status", @"name": @"Wi-Fi",
              @"syns": @[@"wifi", @"wireless"]},
            @{@"id": @"bt_status", @"cmd": @"bluetooth status", @"name": @"Bluetooth",
              @"syns": @[@"bluetooth", @"bt"]},
            @{@"id": @"cellular_status", @"cmd": @"cellular status", @"name": @"Cellular Data",
              @"syns": @[@"cellular", @"cellular data", @"mobile data", @"cell data"]},
            @{@"id": @"airplane_status", @"cmd": @"airplane status", @"name": @"Airplane Mode",
              @"syns": @[@"airplane", @"airplane mode", @"flight mode"]},
            @{@"id": @"location_status", @"cmd": @"location status", @"name": @"Location Services",
              @"syns": @[@"location", @"gps"]},
            @{@"id": @"dnd_status", @"cmd": @"dnd status", @"name": @"Do Not Disturb",
              @"syns": @[@"dnd", @"do not disturb"]},
            @{@"id": @"lpm_status", @"cmd": @"low power mode status", @"name": @"Low Power Mode",
              @"syns": @[@"lpm", @"low power", @"low power mode", @"battery saver"]},
            @{@"id": @"assistive_status", @"cmd": @"assistive touch status", @"name": @"AssistiveTouch",
              @"syns": @[@"assistive touch", @"assistivetouch"]},
            @{@"id": @"focus_status", @"cmd": @"focus status", @"name": @"Focus",
              @"syns": @[@"focus", @"focus mode"]},
            @{@"id": @"timer_status", @"cmd": @"timer status", @"name": @"timer",
              @"syns": @[@"timer", @"countdown"]},
            @{@"id": @"screenrecord_status", @"cmd": @"screenrecord status", @"name": @"screen recording",
              @"syns": @[@"screen recording", @"screen record", @"recording"]},
            @{@"id": @"tweaks_status", @"cmd": @"tweaks", @"name": @"Tweaks switches",
              @"syns": @[@"tweaks"]}
        ];
    });

    NSDictionary *best = nil;
    double bestScore = 0.0;
    for (NSDictionary *entry in statusTable) {
        double s = RCBestSynonymScore(core, entry[@"syns"]);
        if (s > bestScore) {
            bestScore = s;
            best = entry;
        }
    }
    if (!best || bestScore < 0.80) return nil;
    return RCQueryStep(best[@"id"], best[@"cmd"], [NSString stringWithFormat:@"Check %@", best[@"name"]], bestScore);
}

static RCAssistantPlan * _Nullable RCTryTriggerMatch(NSString *query,
                                                     double minScore,
                                                     RCAssistantMemoContext *memo,
                                                     NSString *norm);

static RCAssistantStep * _Nullable RCTryTweaksWatchCameraControls(NSString *clause,
                                                                   RCAssistantVerb verb,
                                                                   NSString *target,
                                                                   RCAssistantMemoContext *memo) {
    // 1. Media handoff & audio handoff & haptics
    if ([clause isEqualToString:@"transfer music"] || [clause isEqualToString:@"transfer audio"] ||
        [clause isEqualToString:@"transfer playback"] || [clause isEqualToString:@"hand off music"] ||
        [clause isEqualToString:@"handoff music"] || [clause isEqualToString:@"player transfer"]) {
        return RCStep(@"player_transfer", @"player transfer", @"Transfer playback to other device", 0.96);
    }
    if ([clause isEqualToString:@"pull music"] || [clause isEqualToString:@"pull audio"] ||
        [clause isEqualToString:@"pull playback"] || [clause isEqualToString:@"bring music here"] ||
        [clause isEqualToString:@"player pull"]) {
        return RCStep(@"player_pull", @"player pull", @"Pull playback here", 0.96);
    }
    if ([clause isEqualToString:@"check handoff"] || [clause isEqualToString:@"player handoff"]) {
        return RCQueryStep(@"player_handoff", @"player handoff", @"Check player handoff", 0.96);
    }
    if ([clause hasPrefix:@"haptics "] || [target isEqualToString:@"haptics"] || [clause hasPrefix:@"set haptics"]) {
        NSString *mode = nil;
        if ([clause containsString:@"always"]) mode = @"always";
        else if ([clause containsString:@"silent only"] || [clause containsString:@"silent-only"]) mode = @"silent-only";
        else if ([clause containsString:@"ring only"] || [clause containsString:@"ring-only"]) mode = @"ring-only";
        else if ([clause containsString:@"never"] || verb == RCAssistantVerbOff) mode = @"never";
        else if (verb == RCAssistantVerbStatus || [clause containsString:@"status"]) mode = @"status";
        if (mode) {
            return [mode isEqualToString:@"status"]
                ? RCQueryStep(@"haptics_status", @"haptics status", @"Check haptics mode", 0.95)
                : RCStep(@"haptics_set", [@"haptics " stringByAppendingString:mode],
                         [NSString stringWithFormat:@"Set haptics to %@", mode], 0.95);
        }
    }

    // 2. Reachability
    if ([target isEqualToString:@"reachability"] || [clause containsString:@"reachability"]) {
        NSString *arg = @"toggle";
        if (verb == RCAssistantVerbOn || verb == RCAssistantVerbOpen) arg = @"on";
        else if (verb == RCAssistantVerbOff || verb == RCAssistantVerbClose) arg = @"off";
        else if (verb == RCAssistantVerbStatus) arg = @"status";
        return [arg isEqualToString:@"status"]
            ? RCQueryStep(@"reachability_status", @"reachability status", @"Check Reachability", 0.96)
            : RCStep(@"reachability", [@"reachability " stringByAppendingString:arg],
                     [NSString stringWithFormat:@"%@ Reachability", [arg isEqualToString:@"on"] ? @"Enable" : [arg isEqualToString:@"off"] ? @"Disable" : @"Toggle"], 0.96);
    }

    // 3. Watch faces & states
    if ([clause containsString:@"watch face"]) {
        if ([clause containsString:@"next"]) return RCStep(@"watch_face_next", @"watch face next", @"Next Watch face", 0.97);
        if ([clause containsString:@"prev"] || [clause containsString:@"last"]) return RCStep(@"watch_face_prev", @"watch face prev", @"Previous Watch face", 0.97);
        if ([clause containsString:@"list"] || [clause containsString:@"show watch faces"]) return RCQueryStep(@"watch_face_list", @"watch face list", @"List Watch faces", 0.97);
        if ([clause containsString:@"status"] || [clause containsString:@"what"] || [clause containsString:@"current"]) {
            return RCQueryStep(@"watch_face_status", @"watch face status", @"Check Watch face", 0.97);
        }
        NSRange toRange = [clause rangeOfString:@"watch face to "];
        if (toRange.location == NSNotFound) toRange = [clause rangeOfString:@"watch face "];
        if (toRange.location != NSNotFound) {
            NSString *face = RCStripLeadingArticle([clause substringFromIndex:toRange.location + toRange.length]);
            if (face.length > 0) {
                return RCStep(@"watch_face_set",
                              [@"watch face " stringByAppendingString:face],
                              [NSString stringWithFormat:@"Switch Watch face to %@", face],
                              0.94);
            }
        }
    }
    if ([clause hasPrefix:@"watch "]) {
        for (NSString *mode in @[@"theater", @"silent", @"wake", @"water", @"alwayson"]) {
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

    // 4. NFC scanner & button triggers & stop trigger
    if ([clause containsString:@"nfc scanner"] || [clause isEqualToString:@"pause nfc"] || [clause isEqualToString:@"resume nfc"]) {
        NSString *arg = @"toggle";
        if ([clause containsString:@"pause"] || verb == RCAssistantVerbOff) arg = @"pause";
        else if ([clause containsString:@"resume"] || verb == RCAssistantVerbOn) arg = @"resume";
        return RCStep(@"nfc_scanner", [@"nfc scanner " stringByAppendingString:arg],
                      [NSString stringWithFormat:@"%@ NFC scanner", [arg capitalizedString]], 0.95);
    }
    if ([clause containsString:@"button triggers"]) {
        if ([clause containsString:@"resume"] || verb == RCAssistantVerbOn) {
            return RCStep(@"button_triggers_resume", @"button triggers resume", @"Resume button triggers", 0.96);
        }
        if ([clause containsString:@"pause"] || verb == RCAssistantVerbOff) {
            NSScanner *sc = [NSScanner scannerWithString:clause];
            NSCharacterSet *nonDigits = [[NSCharacterSet decimalDigitCharacterSet] invertedSet];
            [sc setCharactersToBeSkipped:nonDigits];
            NSInteger mins = 0;
            if ([sc scanInteger:&mins] && mins > 0) {
                return RCStep(@"button_triggers_pause",
                              [NSString stringWithFormat:@"button triggers pause %ld", (long)mins],
                              [NSString stringWithFormat:@"Pause button triggers for %ldm", (long)mins],
                              0.96);
            }
            return RCStep(@"button_triggers_pause", @"button triggers pause", @"Pause button triggers", 0.96);
        }
    }
    if ([clause hasPrefix:@"stop trigger "]) {
        NSString *q = RCTrimmed([clause substringFromIndex:13]);
        RCAssistantPlan *tp = RCTryTriggerMatch(q, 0.72, memo, clause);
        if (tp && tp.ok && tp.steps.count == 1) {
            NSString *tid = [tp.steps[0].command stringByReplacingOccurrencesOfString:@"trigger " withString:@""];
            return RCStep(@"stop_trigger",
                          [@"stop trigger " stringByAppendingString:tid],
                          [NSString stringWithFormat:@"Stop trigger %@", tp.steps[0].matchedTarget ?: tid],
                          tp.steps[0].confidence);
        }
    }

    // 5. Tweaks switches
    if ([clause isEqualToString:@"tweaks"] || [clause isEqualToString:@"list tweaks"]) {
        return RCQueryStep(@"tweaks_list", @"tweaks", @"List Tweaks switches", 0.96);
    }
    NSDictionary<NSString *, NSArray<NSString *> *> *tweakMap = @{
        @"wake-on-power": @[@"wake on power", @"wake screen on power"],
        @"power-haptics": @[@"power haptics", @"charging haptics"],
        @"unlocked-vibration": @[@"unlocked vibration", @"notification vibration"],
        @"keep-audio": @[@"keep audio", @"keep audio playing", @"background audio"],
        @"hide-assistive-touch": @[@"hide assistive touch", @"hide assistive touch button"],
        @"hide-multitasking": @[@"hide multitasking", @"hide multitasking button", @"multitasking button", @"hide three dots"],
        @"hide-watch-airplane-alerts": @[@"hide watch airplane alerts", @"watch airplane alerts", @"airplane mode watch alerts", @"airplane alerts"],
        @"all": @[@"all tweaks"]
    };
    for (NSString *key in tweakMap) {
        if (RCBestSynonymScore(target, tweakMap[key]) >= 0.84) {
            NSString *arg = (verb == RCAssistantVerbOn) ? @"on" : (verb == RCAssistantVerbOff ? @"off" : @"toggle");
            return RCStep(@"tweaks_set",
                          [NSString stringWithFormat:@"tweaks %@ %@", key, arg],
                          [NSString stringWithFormat:@"Turn %@ %@", arg, key],
                          0.94);
        }
    }

    // 6. Camera modes (portrait, video, slomo, timelapse, 0.5x/2x, flash)
    if ([clause containsString:@"camera"] && ![clause isEqualToString:@"open camera"] && ![clause isEqualToString:@"launch camera"]) {
        NSMutableArray<NSString *> *parts = [NSMutableArray arrayWithObject:@"camera"];
        if ([clause containsString:@"portrait"]) [parts addObject:@"portrait"];
        else if ([clause containsString:@"slomo"] || [clause containsString:@"slo mo"] || [clause containsString:@"slow motion"]) [parts addObject:@"slomo"];
        else if ([clause containsString:@"timelapse"] || [clause containsString:@"time lapse"]) [parts addObject:@"timelapse"];
        else if ([clause containsString:@"video"]) [parts addObject:@"video"];
        else if ([clause containsString:@"photo"]) [parts addObject:@"photo"];

        if ([clause containsString:@"0.5x"] || [clause containsString:@"ultra wide"] || [clause containsString:@"ultrawide"]) [parts addObject:@"0.5x"];
        else if ([clause containsString:@"2x"] || [clause containsString:@"telephoto"]) [parts addObject:@"2x"];
        if ([clause containsString:@"front"] || [clause containsString:@"selfie"]) [parts addObject:@"front"];
        if ([clause containsString:@"flash"]) [parts addObject:@"flash"];

        if (parts.count > 1) {
            NSString *cmd = [parts componentsJoinedByString:@" "];
            return RCStep(@"camera_mode", cmd, [NSString stringWithFormat:@"Open %@", cmd], 0.94);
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
            @"podcast": @"podcasts",
            @"apple music": @"music"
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

static void RCResolveAppTargetWithMinScore(NSString *rawTarget,
                                           RCAssistantMemoContext *memo,
                                           double minScore,
                                           BOOL includeWebClips,
                                           BOOL allowCloseWebClipSkip,
                                           BOOL stripLeadingArticle,
                                           NSDictionary<NSString *, id> * _Nullable * _Nullable outBest,
                                           NSArray<NSDictionary<NSString *, id> *> * _Nullable * _Nullable outAlternatives,
                                           BOOL *outAmbiguous,
                                           NSArray<NSDictionary<NSString *, id> *> * _Nullable * _Nullable outApps) {
    NSString *cleanTarget = stripLeadingArticle ? RCStripLeadingArticle(rawTarget) : RCTrimmed(rawTarget);
    if (outBest) *outBest = nil;
    if (outAlternatives) *outAlternatives = @[];
    if (outAmbiguous) *outAmbiguous = NO;

    NSArray<NSDictionary<NSString *, id> *> *apps = [memo apps];
    if (outApps) *outApps = apps;
    if (!cleanTarget.length) return;

    NSMutableArray<NSDictionary<NSString *, id> *> *scored = [NSMutableArray arrayWithCapacity:apps.count];
    NSMutableSet<NSString *> *seenIds = [NSMutableSet set];

    for (NSDictionary<NSString *, id> *app in apps) {
        NSString *name = app[@"name"];
        NSString *bundleId = app[@"bundleId"] ?: @"";
        NSString *url = app[@"url"] ?: @"";
        BOOL isWebClip = [app[@"isWebClip"] boolValue];
        if (isWebClip && !includeWebClips) continue;
        NSString *uniqueKey = isWebClip ? [NSString stringWithFormat:@"clip:%@", url] : [NSString stringWithFormat:@"app:%@", bundleId];
        if ([seenIds containsObject:uniqueKey]) continue;
        [seenIds addObject:uniqueKey];

        double score = RCScoreAppEntry(cleanTarget, app);
        if (score >= minScore - 0.08) {
            if (isWebClip) {
                if (allowCloseWebClipSkip) continue;
                [scored addObject:@{
                    @"name": name,
                    @"bundleId": @"",
                    @"url": url,
                    @"isWebClip": @YES,
                    @"score": @(score)
                }];
            } else {
                if (!bundleId.length) continue;
                [scored addObject:@{
                    @"name": name,
                    @"bundleId": bundleId,
                    @"isWebClip": @NO,
                    @"score": @(score)
                }];
            }
        }
    }

    RCFinishRankedMatch(scored, minScore, outBest, outAlternatives, outAmbiguous);
}

static void RCResolveAppTarget(NSString *rawTarget,
                               RCAssistantMemoContext *memo,
                               RCAssistantPolicy *policy,
                               BOOL includeWebClips,
                               BOOL allowCloseWebClipSkip,
                               NSDictionary<NSString *, id> * _Nullable * _Nullable outBest,
                               NSArray<NSDictionary<NSString *, id> *> * _Nullable * _Nullable outAlternatives,
                               BOOL *outAmbiguous,
                               NSArray<NSDictionary<NSString *, id> *> * _Nullable * _Nullable outApps) {
    RCResolveAppTargetWithMinScore(rawTarget, memo, policy.minAppScore,
                                   includeWebClips, allowCloseWebClipSkip, YES,
                                   outBest, outAlternatives, outAmbiguous, outApps);
}

static RCAssistantPlan * _Nullable RCBuildAppPlan(RCAssistantVerb verb,
                                                  NSString *cleanTarget,
                                                  NSDictionary<NSString *, id> * _Nullable best,
                                                  NSArray<NSDictionary<NSString *, id> *> * _Nullable alts,
                                                  BOOL ambiguous,
                                                  NSArray<NSDictionary<NSString *, id> *> * _Nullable apps,
                                                  NSString *norm) {
    if (ambiguous) {
        NSMutableArray *altCmds = [NSMutableArray arrayWithCapacity:alts.count];
        NSMutableArray *names = [NSMutableArray array];
        for (NSDictionary *a in alts) {
            [names addObject:a[@"name"]];
            BOOL clip = [a[@"isWebClip"] boolValue];
            NSString *cmd = clip
                ? [NSString stringWithFormat:@"url %@", a[@"url"]]
                : [NSString stringWithFormat:@"%@ %@", (verb == RCAssistantVerbClose ? @"kill" : @"open"), a[@"bundleId"]];
            NSMutableDictionary *m = [a mutableCopy];
            m[@"command"] = cmd;
            [altCmds addObject:[m copy]];
        }
        RCAssistantPlan *plan = [[RCAssistantPlan alloc] init];
        plan.ok = NO;
        plan.matched = NO;
        plan.code = @"ambiguous";
        plan.normalizedText = norm;
        plan.alternatives = altCmds;
        NSString *joined = [names componentsJoinedByString:@", "];
        plan.error = [NSString stringWithFormat:@"Multiple apps match \"%@\": %@", cleanTarget, joined];
        plan.spokenReply = [NSString stringWithFormat:@"Multiple apps match %@: %@", cleanTarget, joined];
        return plan;
    }

    if (best) {
        BOOL isWebClip = [best[@"isWebClip"] boolValue];
        NSString *cmd = isWebClip
            ? [NSString stringWithFormat:@"url %@", best[@"url"]]
            : [NSString stringWithFormat:@"%@ %@", (verb == RCAssistantVerbClose ? @"kill" : @"open"), best[@"bundleId"]];
        NSString *intent = isWebClip
            ? @"open_webclip"
            : ((verb == RCAssistantVerbClose) ? @"close_app" : @"open_app");
        NSString *actionWord = (verb == RCAssistantVerbClose) ? @"Close" : @"Open";
        RCAssistantStep *step = RCStep(intent,
                                       cmd,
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

static RCAssistantPlan * _Nullable RCTryAppCommand(RCAssistantVerb verb,
                                                   NSString *target,
                                                   RCAssistantMemoContext *memo,
                                                   RCAssistantPolicy *policy,
                                                   NSString *norm) {
    if (verb != RCAssistantVerbOpen && verb != RCAssistantVerbClose) return nil;
    NSString *cleanTarget = RCStripLeadingArticle(target);
    if (!cleanTarget.length) return nil;

    // Primary rule: "close safari tabs" (any word order, optional "all") is the
    // phone's safari close-tabs command — not killing Safari. Checked before
    // app matching so the app-name fuzzy score never sees the extra "tabs".
    if (verb == RCAssistantVerbClose) {
        NSArray<NSString *> *words = [cleanTarget componentsSeparatedByString:@" "];
        BOOL hasSafari = [words containsObject:@"safari"];
        BOOL hasTab = [words containsObject:@"tabs"] || [words containsObject:@"tab"];
        if (hasSafari && hasTab) {
            RCAssistantStep *step = RCStep(@"safari_close_tabs", @"safari close-tabs", @"Close all Safari tabs", 0.98);
            RCAssistantPlan *plan = [[RCAssistantPlan alloc] init];
            plan.ok = YES;
            plan.matched = YES;
            plan.code = @"ok";
            plan.normalizedText = norm;
            plan.steps = @[step];
            plan.spokenReply = @"Closed all Safari tabs";
            return plan;
        }
    }

    NSDictionary<NSString *, id> *best = nil;
    NSArray<NSDictionary<NSString *, id> *> *alts = nil;
    BOOL ambiguous = NO;
    NSArray<NSDictionary<NSString *, id> *> *apps = nil;
    RCResolveAppTarget(cleanTarget, memo, policy, YES, (verb == RCAssistantVerbClose),
                       &best, &alts, &ambiguous, &apps);

    RCAssistantPlan *appPlan = RCBuildAppPlan(verb, cleanTarget, best, alts, ambiguous, apps, norm);
    if (appPlan) return appPlan;

    // Secondary pass, deliberately narrow: retry once after dropping filler
    // words that never change which app is meant ("close all youtube",
    // "open spotify app"). Object words like "tabs" are NOT dropped here —
    // closing an app's tabs is not closing the app.
    NSString *retry = cleanTarget;
    if ([retry hasPrefix:@"all "]) retry = [retry substringFromIndex:4];
    if ([retry hasSuffix:@" app"]) retry = [retry substringToIndex:retry.length - 4];
    retry = RCStripLeadingArticle(RCTrimmed(retry));
    if (retry.length && ![retry isEqualToString:cleanTarget]) {
        best = nil; alts = nil; ambiguous = NO; apps = nil;
        RCResolveAppTarget(retry, memo, policy, YES, (verb == RCAssistantVerbClose),
                           &best, &alts, &ambiguous, &apps);
        return RCBuildAppPlan(verb, retry, best, alts, ambiguous, apps, norm);
    }

    return nil;
}

static RCAssistantPlan * _Nullable RCTryBareAppOpen(NSString *clause,
                                                    RCAssistantMemoContext *memo,
                                                    RCAssistantPolicy *policy) {
    NSString *cleanTarget = RCTrimmed(clause);
    if (!cleanTarget.length) return nil;

    // Require near-exact name/alias/compact match so fragments like "you" or "musi" never trigger bare opens.
    double minScore = MAX(policy.minAppScore, 0.97);
    NSDictionary<NSString *, id> *best = nil;
    NSArray<NSDictionary<NSString *, id> *> *alts = nil;
    BOOL ambiguous = NO;
    NSArray<NSDictionary<NSString *, id> *> *apps = nil;
    RCResolveAppTargetWithMinScore(cleanTarget, memo, minScore, YES, NO, NO,
                                   &best, &alts, &ambiguous, &apps);

    return RCBuildAppPlan(RCAssistantVerbOpen, cleanTarget, best, alts, ambiguous, apps, clause);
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

static NSString *RCStripPossessiveS(NSString *s) {
    NSString *t = RCTrimmed(s);
    if ([t hasSuffix:@" s"] && t.length > 2) {
        return RCTrimmed([t substringToIndex:t.length - 2]);
    }
    return t;
}

static BOOL RCIsSystemVolumeTarget(NSString *s) {
    NSString *low = RCTrimmed([s lowercaseString]);
    if (!low.length) return YES;
    static NSSet<NSString *> *sysTargets = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        sysTargets = [NSSet setWithObjects:
            @"the", @"my", @"current", @"this", @"a", @"an",
            @"volume", @"vol", @"media", @"media volume", @"volume level", @"sound level", @"audio level",
            @"sound", @"audio", @"ringer", @"ringtone", @"alarm", @"mic", @"microphone",
            @"phone", @"iphone", @"ipad", @"device", @"system", @"master", @"all", @"everything", @"it",
            @"screen", @"display", @"brightness", @"screen brightness", @"display brightness",
            @"brightness level", @"screen brightness level", @"backlight", @"screen light",
            @"flashlight", @"flash light", @"flashlite", @"torch", @"flash", @"phone light", @"camera light", @"led",
            nil];
    });
    return [sysTargets containsObject:low];
}

static BOOL RCParseMixerVolumeValue(NSString *raw, NSInteger *outPct, NSString * _Nullable * _Nullable outMode) {
    if (outPct) *outPct = -1;
    if (outMode) *outMode = nil;
    NSString *s = RCTrimmed([raw lowercaseString]);
    if (!s.length) return NO;

    if ([@[@"up", @"louder", @"higher", @"more"] containsObject:s]) {
        if (outMode) *outMode = @"up";
        return YES;
    }
    if ([@[@"down", @"quieter", @"softer", @"lower", @"less"] containsObject:s]) {
        if (outMode) *outMode = @"down";
        return YES;
    }
    if ([@[@"mute", @"muted", @"off", @"silent"] containsObject:s]) {
        if (outMode) *outMode = @"mute";
        return YES;
    }
    if ([@[@"unmute", @"on"] containsObject:s]) {
        if (outMode) *outMode = @"unmute";
        return YES;
    }

    NSInteger pct = -1;
    if ([s isEqualToString:@"max"] || [s isEqualToString:@"full"]) pct = 100;
    else if ([s isEqualToString:@"half"] || [s isEqualToString:@"middle"] || [s isEqualToString:@"mid"]) pct = 50;
    else if ([s isEqualToString:@"quarter"]) pct = 25;
    else if ([s isEqualToString:@"min"] || [s isEqualToString:@"minimum"] || [s isEqualToString:@"zero"]) pct = 0;
    else {
        if ([s hasSuffix:@"%"]) s = [s substringToIndex:s.length - 1];
        if (!s.length) return NO;
        NSScanner *scanner = [NSScanner scannerWithString:s];
        NSInteger val = -1;
        if ([scanner scanInteger:&val] && scanner.isAtEnd) {
            pct = MAX(0, MIN(200, val));
        }
    }
    if (pct >= 0) {
        if (outPct) *outPct = pct;
        return YES;
    }
    return NO;
}

static RCAssistantPlan * _Nullable RCTryDefaultMusicPlayerSetting(NSString *clause) {
    if ([clause isEqualToString:@"default music player"] ||
        [clause isEqualToString:@"default music player status"] ||
        [clause isEqualToString:@"what is default music player"] ||
        [clause isEqualToString:@"what is the default music player"] ||
        [clause isEqualToString:@"check default music player"] ||
        [clause isEqualToString:@"which music player is default"]) {
        RCAssistantStep *step = RCQueryStep(@"assistant_music_player_status",
                                            @"assistant music-player",
                                            @"Check default music player",
                                            0.96);
        return RCPlanFromStep(step, clause, @"Checking default music player");
    }

    NSArray<NSString *> *patterns = @[
        @"^(?:set|change|make|switch|use)\\s+(?:(?:the|my)\\s+)?default\\s+music\\s+(?:player|app)\\s+(?:to\\s+)?(spotify|apple music|music|auto|none)$",
        @"^(?:use|set)\\s+(spotify|apple music|music)\\s+(?:as|for)\\s+(?:(?:the|my)\\s+)?default\\s+music(?:\\s+(?:player|app))?$",
        @"^default\\s+music\\s+(?:player|app)\\s+(spotify|apple music|music|auto|none)$"
    ];
    NSString *rawChoice = nil;
    for (NSString *pat in patterns) {
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:pat options:NSRegularExpressionCaseInsensitive error:nil];
        NSTextCheckingResult *m = [re firstMatchInString:clause options:0 range:NSMakeRange(0, clause.length)];
        if (m && [m rangeAtIndex:1].location != NSNotFound) {
            rawChoice = [[clause substringWithRange:[m rangeAtIndex:1]] lowercaseString];
            break;
        }
    }
    if (!rawChoice.length) return nil;

    NSString *canonical = nil;
    NSString *label = nil;
    if ([rawChoice isEqualToString:@"spotify"]) {
        canonical = @"spotify";
        label = @"Spotify";
    } else if ([rawChoice isEqualToString:@"music"] || [rawChoice isEqualToString:@"apple music"]) {
        canonical = @"music";
        label = @"Music";
    } else {
        canonical = @"auto";
        label = @"Auto";
    }

    NSString *cmd = [NSString stringWithFormat:@"assistant music-player %@", canonical];
    NSString *summary = [NSString stringWithFormat:@"Set default music player to %@", label];
    RCAssistantStep *step = RCQueryStep(@"assistant_music_player_set", cmd, summary, 0.97);
    return RCPlanFromStep(step, clause, summary);
}

static RCAssistantPlan *RCPlanWithAppOpenAndAddOn(NSString *clause,
                                                  NSString *bundleId,
                                                  NSString *appName,
                                                  RCAssistantStep *addOnStep,
                                                  NSString *spoken) {
    RCAssistantStep *openStep = RCStep(@"open_app",
                                       [NSString stringWithFormat:@"open %@", bundleId],
                                       [NSString stringWithFormat:@"Open %@", appName],
                                       0.98);
    openStep.matchedTarget = appName;

    RCAssistantPlan *plan = [[RCAssistantPlan alloc] init];
    plan.ok = YES;
    plan.matched = YES;
    plan.code = @"ok";
    plan.normalizedText = clause;
    plan.steps = @[openStep, addOnStep];
    plan.spokenReply = spoken ?: addOnStep.summary;
    return plan;
}

static RCAssistantPlan *RCBuildMediaPlayByNamePlan(NSString *clause,
                                                   NSString *service,
                                                   NSString *rawBody,
                                                   RCAssistantMemoContext *memo) {
    NSString *body = RCTrimmed(rawBody);
    if ([body hasPrefix:@"some "] && body.length > 5) {
        body = RCTrimmed([body substringFromIndex:5]);
    }
    if (!body.length) return nil;

    if ([service isEqualToString:@"spotify"]) {
        if ([body isEqualToString:@"liked songs"] || [body isEqualToString:@"my liked songs"] ||
            [body isEqualToString:@"the liked songs"]) {
            if (![memo hasAddOn:@"zefy" action:@"liked songs"]) {
                return RCPlanError(@"addon_missing", YES, clause,
                                   @"Install the Zefy Reborn add-on to play Liked Songs on Spotify",
                                   @"Zefy Reborn add-on is not installed");
            }
            RCAssistantStep *step = RCAddOnStep(@"zefy_liked_songs", @"zefy liked songs", @"Play Liked Songs on Spotify", 0.98);
            return RCPlanWithAppOpenAndAddOn(clause, @"com.spotify.client", @"Spotify", step, @"Playing Liked Songs on Spotify");
        }
        NSString *randomBody = [body hasPrefix:@"a "] ? RCTrimmed([body substringFromIndex:2]) : body;
        NSString *randomSource = nil;
        if ([randomBody isEqualToString:@"random"] || [randomBody isEqualToString:@"something random"] ||
            [randomBody isEqualToString:@"random recent"] || [randomBody isEqualToString:@"recently played"]) {
            randomSource = @"recent";
        } else if ([randomBody isEqualToString:@"random playlist"] || [randomBody isEqualToString:@"random library"]) {
            randomSource = @"library";
        } else if ([randomBody isEqualToString:@"random album"]) {
            randomSource = @"album";
        }
        if (randomSource) {
            if (![memo hasAddOn:@"zefy" action:@"random"]) {
                return RCPlanError(@"addon_missing", YES, clause,
                                   @"Install the Zefy Reborn add-on to play random music on Spotify",
                                   @"Zefy Reborn add-on is not installed");
            }
            NSString *cmd = [NSString stringWithFormat:@"zefy random %@", randomSource];
            RCAssistantStep *step = RCAddOnStep(@"zefy_random", cmd, @"Play random pick on Spotify", 0.96);
            return RCPlanWithAppOpenAndAddOn(clause, @"com.spotify.client", @"Spotify", step, @"Playing a random pick on Spotify");
        }
    }

    // Strip leading "the "/"my " only when followed by a kind keyword ("play the album kind of blue on music").
    for (NSString *art in @[@"the ", @"my "]) {
        if ([body hasPrefix:art]) {
            NSString *afterArt = RCTrimmed([body substringFromIndex:art.length]);
            for (NSString *kw in @[@"playlist ", @"album ", @"artist ", @"song ", @"track ", @"genre "]) {
                if ([afterArt hasPrefix:kw]) {
                    body = afterArt;
                    break;
                }
            }
            break;
        }
    }

    // Strip trailing generic nouns ("play some jazz music" -> "jazz").
    for (NSString *suf in @[@" music", @" tracks", @" songs"]) {
        if ([body hasSuffix:suf] && body.length > suf.length) {
            NSString *trimmed = RCTrimmed([body substringToIndex:body.length - suf.length]);
            if (trimmed.length > 0 && ![@[@"some", @"the", @"my", @"a", @"an"] containsObject:trimmed]) {
                body = trimmed;
                break;
            }
        }
    }

    NSString *kind = @"any";
    NSString *query = body;
    if ([service isEqualToString:@"spotify"]) {
        if ([body hasPrefix:@"playlist "] && body.length > 9) {
            kind = @"playlist";
            query = RCTrimmed([body substringFromIndex:9]);
        } else if ([body hasPrefix:@"album "] && body.length > 6) {
            kind = @"album";
            query = RCTrimmed([body substringFromIndex:6]);
        } else if ([body hasPrefix:@"artist "] && body.length > 7) {
            kind = @"artist";
            query = RCTrimmed([body substringFromIndex:7]);
        } else if ([body hasPrefix:@"song "] && body.length > 5) {
            query = RCTrimmed([body substringFromIndex:5]);
        } else if ([body hasPrefix:@"track "] && body.length > 6) {
            query = RCTrimmed([body substringFromIndex:6]);
        } else if ([body hasPrefix:@"genre "] && body.length > 6) {
            query = RCTrimmed([body substringFromIndex:6]);
        }
    } else {
        if ([body hasPrefix:@"genre "] && body.length > 6) {
            kind = @"genre";
            query = RCTrimmed([body substringFromIndex:6]);
        } else if ([body hasPrefix:@"playlist "] && body.length > 9) {
            kind = @"playlist";
            query = RCTrimmed([body substringFromIndex:9]);
        } else if ([body hasPrefix:@"artist "] && body.length > 7) {
            kind = @"artist";
            query = RCTrimmed([body substringFromIndex:7]);
        } else if ([body hasPrefix:@"album "] && body.length > 6) {
            kind = @"album";
            query = RCTrimmed([body substringFromIndex:6]);
        } else if ([body hasPrefix:@"song "] && body.length > 5) {
            kind = @"song";
            query = RCTrimmed([body substringFromIndex:5]);
        } else if ([body hasPrefix:@"track "] && body.length > 6) {
            kind = @"song";
            query = RCTrimmed([body substringFromIndex:6]);
        }
    }

    if (!query.length) return nil;

    if ([service isEqualToString:@"spotify"]) {
        if (![memo hasAddOn:@"zefy" action:@"name"]) {
            return RCPlanError(@"addon_missing", YES, clause,
                               @"Install the Zefy Reborn add-on to play by name on Spotify",
                               @"Zefy Reborn add-on is not installed");
        }
        NSString *cmd = [NSString stringWithFormat:@"zefy name %@ -- %@", kind, query];
        RCAssistantStep *step = RCAddOnStep(@"zefy_play_name",
                                            cmd,
                                            [NSString stringWithFormat:@"Play %@ on Spotify", query],
                                            0.96);
        step.matchedTarget = query;
        return RCPlanWithAppOpenAndAddOn(clause,
                                         @"com.spotify.client",
                                         @"Spotify",
                                         step,
                                         [NSString stringWithFormat:@"Playing %@ on Spotify", query]);
    } else {
        if (![memo hasAddOn:@"music" action:@"name"]) {
            return RCPlanError(@"addon_missing", YES, clause,
                               @"Install or update the MusicRemote add-on to play by name on Music",
                               @"MusicRemote add-on is not installed");
        }
        NSString *cmd = [NSString stringWithFormat:@"music name %@ -- %@", kind, query];
        RCAssistantStep *step = RCAddOnStep(@"music_play_name",
                                            cmd,
                                            [NSString stringWithFormat:@"Play %@ on Music", query],
                                            0.96);
        step.matchedTarget = query;
        return RCPlanWithAppOpenAndAddOn(clause,
                                         @"com.apple.Music",
                                         @"Music",
                                         step,
                                         [NSString stringWithFormat:@"Playing %@ on Music", query]);
    }
}

static BOOL RCClauseMatchesRegex(NSString *clause, NSString *pattern, NSArray<NSString *> * _Nullable *outGroups) {
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:pattern options:NSRegularExpressionCaseInsensitive error:nil];
    NSTextCheckingResult *m = [re firstMatchInString:clause options:0 range:NSMakeRange(0, clause.length)];
    if (!m) return NO;
    if (outGroups) {
        NSMutableArray<NSString *> *groups = [NSMutableArray array];
        for (NSUInteger i = 1; i < m.numberOfRanges; i++) {
            NSRange r = [m rangeAtIndex:i];
            [groups addObject:(r.location != NSNotFound) ? [clause substringWithRange:r] : @""];
        }
        *outGroups = groups;
    }
    return YES;
}

static RCAssistantPlan *RCZefyMissingPlan(NSString *clause, NSString *desc) {
    return RCPlanError(@"addon_missing", YES, clause,
                       [NSString stringWithFormat:@"Install or update the Zefy Reborn add-on to %@", desc],
                       @"Zefy Reborn add-on does not support that action");
}

static RCAssistantPlan *RCMusicMissingPlan(NSString *clause, NSString *desc) {
    return RCPlanError(@"addon_missing", YES, clause,
                       [NSString stringWithFormat:@"Install or update the MusicRemote add-on to %@", desc],
                       @"MusicRemote add-on does not support that action");
}

static RCAssistantPlan * _Nullable RCTrySpotifyMusicExtras(NSString *clause, RCAssistantMemoContext *memo) {
    // 1. Spotify radio
    static NSSet<NSString *> *radioPhrases = nil;
    static dispatch_once_t radioOnce;
    dispatch_once(&radioOnce, ^{
        radioPhrases = [NSSet setWithObjects:
            @"spotify radio", @"start spotify radio", @"play spotify radio", @"turn on spotify radio",
            @"stop spotify radio", @"cancel spotify radio", @"start radio on spotify", @"play radio on spotify",
            @"radio on spotify", @"start a spotify radio", @"start song radio on spotify",
            @"start track radio on spotify", nil];
    });
    if ([radioPhrases containsObject:clause]) {
        if (![memo hasAddOn:@"zefy" action:@"radio"]) {
            return RCZefyMissingPlan(clause, @"use Spotify Radio");
        }
        BOOL isStop = [clause hasPrefix:@"stop "] || [clause hasPrefix:@"cancel "];
        NSString *summary = isStop ? @"Toggle Spotify Radio" : @"Start Spotify Radio";
        NSString *spoken = isStop ? @"Toggling Spotify Radio" : @"Starting Spotify Radio";
        return RCPlanFromStep(RCAddOnStep(@"zefy_radio", @"zefy radio", summary, 0.97), clause, spoken);
    }

    // 2. Spotify sleep timer (must run before generic timer & autolock)
    if ([clause containsString:@"spotify"] &&
        ([clause containsString:@"sleep timer"] || [clause hasPrefix:@"spotify sleep"] ||
         [clause containsString:@"sleep on spotify"] || [clause containsString:@"sleep in spotify"])) {
        if (![memo hasAddOn:@"zefy" action:@"sleep"]) {
            return RCZefyMissingPlan(clause, @"control the Spotify sleep timer");
        }
        if ([clause containsString:@"off"] || [clause containsString:@"cancel"] ||
            [clause containsString:@"stop"] || [clause containsString:@"clear"] ||
            [clause containsString:@"disable"]) {
            return RCPlanFromStep(RCAddOnStep(@"zefy_sleep_off", @"zefy sleep off", @"Turn off Spotify sleep timer", 0.97),
                                  clause, @"Turned off Spotify sleep timer");
        }
        if ([clause isEqualToString:@"spotify sleep"] || [clause isEqualToString:@"spotify sleep timer"] ||
            [clause containsString:@"status"] || [clause containsString:@"how much"] ||
            [clause containsString:@"left"] || [clause containsString:@"remaining"] ||
            [clause containsString:@"check"]) {
            return RCPlanFromStep(RCAddOnStep(@"zefy_sleep_status", @"zefy sleep status", @"Check Spotify sleep timer", 0.97),
                                  clause, @"Checking Spotify sleep timer");
        }

        NSInteger minutes = -1;
        NSArray<NSString *> *grp = nil;
        if (RCClauseMatchesRegex(clause, @"\\b(?:1\\s*(?:hours?|hrs?|h)\\s*(?:and\\s*)?30\\s*(?:minutes?|mins?|m)?|1\\.5\\s*(?:hours?|hrs?)|an\\s+hour\\s+and\\s+(?:a\\s+)?half|90\\s*(?:minutes?|mins?|m))\\b", nil)) {
            minutes = 90;
        } else if (RCClauseMatchesRegex(clause, @"\\b(?:(?:1|an)\\s*(?:hours?|hrs?|h)|60\\s*(?:minutes?|mins?|m))\\b", nil)) {
            minutes = 60;
        } else if (RCClauseMatchesRegex(clause, @"\\b(\\d+)\\s*(?:minutes?|mins?|min|m)\\b", &grp)) {
            minutes = [grp[0] integerValue];
        } else if (RCClauseMatchesRegex(clause, @"(?:to|for|sleep|timer)\\s+(\\d+)\\b", &grp)) {
            minutes = [grp[0] integerValue];
        }

        if (minutes == 15 || minutes == 30 || minutes == 45 || minutes == 60 || minutes == 90) {
            NSString *cmd = [NSString stringWithFormat:@"zefy sleep %ld", (long)minutes];
            NSString *summary = [NSString stringWithFormat:@"Set Spotify sleep timer to %ld minutes", (long)minutes];
            return RCPlanFromStep(RCAddOnStep(@"zefy_sleep_set", cmd, summary, 0.97), clause, summary);
        }
        return RCPlanError(@"invalid_argument", YES, clause,
                           @"Spotify sleep timer supports 15, 30, 45, 60, or 90 minutes, off, or status",
                           @"Spotify sleep timer supports 15, 30, 45, 60, or 90 minutes");
    }

    // 3. Spotify status / now playing
    static NSSet<NSString *> *statusPhrases = nil;
    static dispatch_once_t statusOnce;
    dispatch_once(&statusOnce, ^{
        statusPhrases = [NSSet setWithObjects:
            @"what is playing on spotify", @"whats playing on spotify",
            @"what song is playing on spotify", @"what track is playing on spotify",
            @"what is on spotify", @"spotify status", @"spotify now playing",
            @"now playing on spotify", @"check spotify", @"check spotify status", nil];
    });
    if ([statusPhrases containsObject:clause]) {
        if (![memo hasAddOn:@"zefy" action:@"status"]) {
            return RCZefyMissingPlan(clause, @"check Spotify status");
        }
        return RCPlanFromStep(RCAddOnStep(@"zefy_status", @"zefy status", @"Check Spotify status", 0.97),
                              clause, @"Checking Spotify status");
    }

    // 4. Spotify shuffle
    if ([clause containsString:@"spotify"] && [clause containsString:@"shuffle"]) {
        if (![memo hasAddOn:@"zefy" action:@"shuffle"]) {
            return RCZefyMissingPlan(clause, @"control Spotify shuffle");
        }
        if ([clause isEqualToString:@"spotify shuffle"] || [clause isEqualToString:@"toggle spotify shuffle"] ||
            [clause isEqualToString:@"shuffle spotify"] || [clause isEqualToString:@"shuffle on spotify"] ||
            [clause isEqualToString:@"spotify shuffle toggle"]) {
            return RCPlanFromStep(RCAddOnStep(@"zefy_shuffle_toggle", @"zefy shuffle toggle", @"Toggle Spotify shuffle", 0.97),
                                  clause, @"Toggled Spotify shuffle");
        }
        if ([clause isEqualToString:@"spotify shuffle on"] || [clause isEqualToString:@"turn on spotify shuffle"] ||
            [clause isEqualToString:@"turn spotify shuffle on"] || [clause isEqualToString:@"enable spotify shuffle"] ||
            [clause isEqualToString:@"shuffle spotify on"]) {
            return RCPlanFromStep(RCAddOnStep(@"zefy_shuffle_on", @"zefy shuffle on", @"Turn on Spotify shuffle", 0.97),
                                  clause, @"Turned on Spotify shuffle");
        }
        if ([clause isEqualToString:@"spotify shuffle off"] || [clause isEqualToString:@"turn off spotify shuffle"] ||
            [clause isEqualToString:@"turn spotify shuffle off"] || [clause isEqualToString:@"disable spotify shuffle"] ||
            [clause isEqualToString:@"shuffle spotify off"]) {
            return RCPlanFromStep(RCAddOnStep(@"zefy_shuffle_off", @"zefy shuffle off", @"Turn off Spotify shuffle", 0.97),
                                  clause, @"Turned off Spotify shuffle");
        }
    } else if ([clause isEqualToString:@"shuffle spotify"] || [clause isEqualToString:@"shuffle on spotify"]) {
        if (![memo hasAddOn:@"zefy" action:@"shuffle"]) {
            return RCZefyMissingPlan(clause, @"control Spotify shuffle");
        }
        return RCPlanFromStep(RCAddOnStep(@"zefy_shuffle_toggle", @"zefy shuffle toggle", @"Toggle Spotify shuffle", 0.97),
                              clause, @"Toggled Spotify shuffle");
    }

    // 5. Spotify repeat
    if ([clause containsString:@"spotify"] && [clause containsString:@"repeat"]) {
        if (![memo hasAddOn:@"zefy" action:@"repeat"]) {
            return RCZefyMissingPlan(clause, @"control Spotify repeat");
        }
        NSString *mode = nil;
        NSString *summary = nil;
        if ([clause containsString:@"off"] || [clause containsString:@"disable"]) {
            mode = @"off";
            summary = @"Turn off Spotify repeat";
        } else if ([clause containsString:@"track"] || [clause containsString:@"song"] || [clause containsString:@"one"]) {
            mode = @"track";
            summary = @"Set Spotify repeat to track";
        } else if ([clause containsString:@"playlist"] || [clause containsString:@"album"] ||
                   [clause containsString:@"all"] || [clause containsString:@"context"] ||
                   [clause containsString:@" on"] || [clause containsString:@"enable"]) {
            mode = @"playlist";
            summary = @"Set Spotify repeat to playlist";
        }
        if (mode) {
            NSString *cmd = [NSString stringWithFormat:@"zefy repeat %@", mode];
            NSString *intent = [NSString stringWithFormat:@"zefy_repeat_%@", mode];
            return RCPlanFromStep(RCAddOnStep(intent, cmd, summary, 0.97), clause, summary);
        }
    }

    // 6. Spotify like / unlike
    if (RCClauseMatchesRegex(clause, @"^(?:like|love|heart|favorite)\\s+(?:(?:this|the|current)\\s+)?(?:song|track)\\s+(?:on|in)\\s+spotify$", nil) ||
        RCClauseMatchesRegex(clause, @"^spotify\\s+(?:like|love)(?:\\s+(?:this|the)\\s+(?:song|track))?$", nil)) {
        if (![memo hasAddOn:@"zefy" action:@"like"]) {
            return RCZefyMissingPlan(clause, @"like songs on Spotify");
        }
        return RCPlanFromStep(RCAddOnStep(@"zefy_like", @"zefy like like", @"Like current song on Spotify", 0.97),
                              clause, @"Liked current song on Spotify");
    }
    if (RCClauseMatchesRegex(clause, @"^(?:unlike|dislike|unlove|unheart|unfavorite|remove)\\s+(?:(?:this|the|current|the\\s+current)\\s+)?(?:song|track)\\s+(?:on|in)\\s+spotify$", nil) ||
        RCClauseMatchesRegex(clause, @"^spotify\\s+(?:unlike|dislike|unlove)(?:\\s+(?:this|the|current|the\\s+current)\\s+(?:song|track))?$", nil)) {
        if (![memo hasAddOn:@"zefy" action:@"like"]) {
            return RCZefyMissingPlan(clause, @"unlike songs on Spotify");
        }
        return RCPlanFromStep(RCAddOnStep(@"zefy_unlike", @"zefy like unlike", @"Unlike current song on Spotify", 0.97),
                              clause, @"Unliked current song on Spotify");
    }

    // 7. Spotify album / artist open & queue
    NSArray<NSArray<NSString *> *> *spotifyOpenQueuePatterns = @[
        @[@"open",   @"^open\\s+(?:(?:this|the|current)\\s+)?(album|artist)\\s+(?:(?:on|in)\\s+)?spotify$"],
        @[@"open",   @"^spotify\\s+open\\s+(album|artist)$"],
        @[@"queue",  @"^(?:queue|play\\s+next)\\s+(?:(?:this|the|current)\\s+)?(album|artist)\\s+(?:(?:on|in)\\s+)?spotify$"],
        @[@"queue",  @"^play\\s+(?:(?:this|the|current)\\s+)?(album|artist)\\s+next\\s+(?:(?:on|in)\\s+)?spotify$"],
        @[@"queue",  @"^spotify\\s+queue\\s+(album|artist)$"],
    ];
    for (NSArray<NSString *> *entry in spotifyOpenQueuePatterns) {
        NSArray<NSString *> *grp = nil;
        if (RCClauseMatchesRegex(clause, entry[1], &grp)) {
            NSString *verb = entry[0];
            NSString *kind = [grp[0] lowercaseString];
            NSString *subCmd = [NSString stringWithFormat:@"%@ %@", kind, verb];
            if (![memo hasAddOn:@"zefy" action:subCmd]) {
                return RCZefyMissingPlan(clause, [NSString stringWithFormat:@"%@ the current %@", verb, kind]);
            }
            NSString *cmd = [NSString stringWithFormat:@"zefy %@", subCmd];
            NSString *intent = [NSString stringWithFormat:@"zefy_%@_%@", kind, verb];
            NSString *summary = [NSString stringWithFormat:@"%@ current %@ on Spotify", [verb capitalizedString], kind];
            return RCPlanFromStep(RCAddOnStep(intent, cmd, summary, 0.97), clause, summary);
        }
    }

    // 8. Spotify random shorthand without "play"
    NSString *randomSource = nil;
    if ([clause isEqualToString:@"spotify random"] || [clause isEqualToString:@"spotify random recent"] ||
        [clause isEqualToString:@"random on spotify"]) {
        randomSource = @"recent";
    } else if ([clause isEqualToString:@"spotify random album"] || [clause isEqualToString:@"random album on spotify"]) {
        randomSource = @"album";
    } else if ([clause isEqualToString:@"spotify random playlist"] || [clause isEqualToString:@"spotify random library"] ||
               [clause isEqualToString:@"random playlist on spotify"]) {
        randomSource = @"library";
    }
    if (randomSource) {
        if (![memo hasAddOn:@"zefy" action:@"random"]) {
            return RCZefyMissingPlan(clause, @"play random music on Spotify");
        }
        NSString *cmd = [NSString stringWithFormat:@"zefy random %@", randomSource];
        RCAssistantStep *step = RCAddOnStep(@"zefy_random", cmd, @"Play random pick on Spotify", 0.96);
        return RCPlanWithAppOpenAndAddOn(clause, @"com.spotify.client", @"Spotify", step, @"Playing a random pick on Spotify");
    }

    // 9. Apple Music extras (queue, append, love)
    NSArray<NSArray<NSString *> *> *musicExtraPatterns = @[
        @[@"queue",  @"^queue\\s+(?:(?:this|the|current)\\s+)?(album|artist)\\s+(?:(?:on|in)\\s+)?(?:apple\\s+)?music$"],
        @[@"queue",  @"^(?:apple\\s+)?music\\s+queue\\s+(album|artist)$"],
        @[@"queue",  @"^play\\s+(?:(?:this|the|current)\\s+)?(album|artist)\\s+next\\s+(?:(?:on|in)\\s+)?(?:apple\\s+)?music$"],
        @[@"append", @"^(?:append|add)\\s+(?:(?:this|the|current)\\s+)?(album|artist)(?:\\s+to\\s+(?:the\\s+)?queue)?\\s+(?:(?:on|in)\\s+)?(?:apple\\s+)?music$"],
        @[@"append", @"^(?:apple\\s+)?music\\s+append\\s+(album|artist)$"],
    ];
    for (NSArray<NSString *> *entry in musicExtraPatterns) {
        NSArray<NSString *> *grp = nil;
        if (RCClauseMatchesRegex(clause, entry[1], &grp)) {
            NSString *action = entry[0];
            NSString *kind = [grp[0] lowercaseString];
            NSString *subCmd = [NSString stringWithFormat:@"%@ %@", action, kind];
            if (![memo hasAddOn:@"music" action:subCmd]) {
                return RCMusicMissingPlan(clause, [NSString stringWithFormat:@"%@ the current %@", action, kind]);
            }
            NSString *cmd = [NSString stringWithFormat:@"music %@", subCmd];
            NSString *intent = [NSString stringWithFormat:@"music_%@_%@", action, kind];
            NSString *summary = [NSString stringWithFormat:@"%@ current %@ on Music", [action capitalizedString], kind];
            return RCPlanFromStep(RCAddOnStep(intent, cmd, summary, 0.97), clause, summary);
        }
    }
    if (RCClauseMatchesRegex(clause, @"^(?:love|like|heart|favorite)\\s+(?:(?:this|the|current)\\s+)?(?:song|track)\\s+(?:on|in)\\s+(?:apple\\s+)?music$", nil) ||
        RCClauseMatchesRegex(clause, @"^(?:apple\\s+)?music\\s+love(?:\\s+(?:this|the)\\s+(?:song|track))?$", nil)) {
        if (![memo hasAddOn:@"music" action:@"love"]) {
            return RCMusicMissingPlan(clause, @"love songs on Music");
        }
        return RCPlanFromStep(RCAddOnStep(@"music_love", @"music love", @"Love current song on Music", 0.97),
                              clause, @"Loved current song on Music");
    }
    if (RCClauseMatchesRegex(clause, @"^(?:unlike|dislike|unlove|unheart|unfavorite)\\s+(?:(?:this|the|current|the\\s+current)\\s+)?(?:song|track)\\s+(?:on|in)\\s+(?:apple\\s+)?music$", nil) ||
        RCClauseMatchesRegex(clause, @"^(?:apple\\s+)?music\\s+(?:unlike|dislike|unlove)(?:\\s+(?:this|the|current|the\\s+current)\\s+(?:song|track))?$", nil)) {
        if (![memo hasAddOn:@"music" action:@"love"]) {
            return RCMusicMissingPlan(clause, @"unlike songs on Music");
        }
        return RCPlanFromStep(RCAddOnStep(@"music_unlove", @"music love", @"Unlike current song on Music", 0.97),
                              clause, @"Unliked current song on Music");
    }

    return nil;
}

static RCAssistantPlan * _Nullable RCTryMediaPlayByName(NSString *clause, RCAssistantMemoContext *memo) {
    NSString *service = nil; // @"spotify" or @"music"
    NSString *body = nil;

    NSArray<NSDictionary *> *suffixForms = @[
        @{@"suffix": @" on spotify", @"service": @"spotify"},
        @{@"suffix": @" in spotify", @"service": @"spotify"},
        @{@"suffix": @" on apple music", @"service": @"music"},
        @{@"suffix": @" in apple music", @"service": @"music"},
        @{@"suffix": @" on music", @"service": @"music"},
        @{@"suffix": @" in music", @"service": @"music"},
    ];
    if ([clause hasPrefix:@"play "]) {
        NSString *rest = RCTrimmed([clause substringFromIndex:5]);
        for (NSDictionary *form in suffixForms) {
            NSString *suf = form[@"suffix"];
            if ([rest hasSuffix:suf] && rest.length > suf.length) {
                body = RCTrimmed([rest substringToIndex:rest.length - suf.length]);
                service = form[@"service"];
                break;
            }
        }
    }

    if (!service) {
        NSArray<NSDictionary *> *prefixForms = @[
            @{@"prefix": @"spotify play ", @"service": @"spotify"},
            @{@"prefix": @"apple music play ", @"service": @"music"},
            @{@"prefix": @"music play ", @"service": @"music"},
        ];
        for (NSDictionary *form in prefixForms) {
            NSString *pre = form[@"prefix"];
            if ([clause hasPrefix:pre] && clause.length > pre.length) {
                body = RCTrimmed([clause substringFromIndex:pre.length]);
                service = form[@"service"];
                break;
            }
        }
    }

    if (!service) {
        static NSSet<NSString *> *nonPlayFirstWords = nil;
        static dispatch_once_t onceToken;
        dispatch_once(&onceToken, ^{
            nonPlayFirstWords = [NSSet setWithObjects:
                @"open", @"close", @"kill", @"launch", @"quit",
                @"pause", @"resume", @"unpause", @"toggle", @"next", @"skip", @"previous", @"prev", @"go",
                @"mute", @"unmute", @"lower", @"raise", @"increase", @"decrease", @"boost", @"dim",
                @"turn", @"switch", @"flip", @"set", @"change", @"make", @"put", @"adjust",
                @"what", @"whats", @"is", @"are", @"check", @"status", @"tell", @"how",
                @"like", @"love", @"unlike", @"unlove", @"favorite", @"heart",
                @"queue", @"seek", @"stop", @"cancel", @"hide", @"unhide", @"show",
                @"start", @"shuffle", @"repeat", @"append", @"add",
                @"volume", @"vol", @"sound", @"audio", @"sleep", @"timer",
                @"transfer", @"pull", @"handoff", @"connect", @"disconnect", @"airplay",
                nil];
        });
        for (NSDictionary *form in suffixForms) {
            NSString *suf = form[@"suffix"];
            if ([clause hasSuffix:suf] && clause.length > suf.length) {
                NSString *candBody = RCTrimmed([clause substringToIndex:clause.length - suf.length]);
                NSString *firstWord = [[candBody componentsSeparatedByString:@" "] firstObject] ?: @"";
                if (candBody.length > 0 && ![nonPlayFirstWords containsObject:firstWord]) {
                    body = candBody;
                    service = form[@"service"];
                }
                break;
            }
        }
    }

    if (!service || !body.length) return nil;
    return RCBuildMediaPlayByNamePlan(clause, service, body, memo);
}

static RCAssistantPlan * _Nullable RCTryDefaultMediaPlayByName(NSString *clause, RCAssistantMemoContext *memo) {
    if (![clause hasPrefix:@"play "] || clause.length <= 5) return nil;
    if ([clause hasPrefix:@"play on "] || [clause hasPrefix:@"play to "]) return nil;

    NSString *body = RCTrimmed([clause substringFromIndex:5]);
    if (!body.length) return nil;

    NSString *pref = RCTrimmed([memo.inner.defaultMusicPlayer lowercaseString]);
    NSString *service = nil;
    if ([pref isEqualToString:@"spotify"]) {
        service = @"spotify";
    } else if ([pref isEqualToString:@"music"] || [pref isEqualToString:@"apple music"] || [pref isEqualToString:@"apple-music"]) {
        service = @"music";
    } else {
        BOOL hasZefy = [memo hasAddOn:@"zefy" action:@"name"];
        BOOL hasMusic = [memo hasAddOn:@"music" action:@"name"];
        if (hasZefy && !hasMusic) {
            service = @"spotify";
        } else if (hasMusic && !hasZefy) {
            service = @"music";
        } else if (hasZefy && hasMusic) {
            return RCPlanError(@"default_player_unset", YES, clause,
                               @"No default music player is set. Say \"play <name> on spotify\" or \"play <name> on music\", or run 'rc assistant music-player spotify|music'.",
                               @"No default music player is set. Choose Spotify or Music first.");
        } else {
            return RCPlanError(@"addon_missing", YES, clause,
                               @"Install the Zefy Reborn or MusicRemote add-on to play music by name",
                               @"No music add-on is installed");
        }
    }

    return RCBuildMediaPlayByNamePlan(clause, service, body, memo);
}

static BOOL RCContainsNonAudioTargetWord(NSString *s) {
    for (NSString *bad in @[@"brightness", @"screen", @"display", @"flashlight", @"torch"]) {
        if ([s containsString:bad]) return YES;
    }
    return NO;
}

static RCAssistantPlan * _Nullable RCBuildMixerAppVolumePlan(NSString *clause,
                                                             NSString *appQuery,
                                                             NSString *intent,
                                                             NSString *(^commandForTarget)(NSString *targetId),
                                                             NSString *(^summaryForName)(NSString *displayName),
                                                             NSString *(^spokenForName)(NSString *displayName),
                                                             RCAssistantMemoContext *memo,
                                                             RCAssistantPolicy *policy) {
    if (!appQuery.length) return nil;

    NSString *targetId = nil;
    NSString *displayName = nil;
    double score = 0.0;

    if ([appQuery isEqualToString:@"web"] || [appQuery isEqualToString:@"web audio"]) {
        targetId = @"web";
        displayName = @"Web Audio";
        score = 0.96;
    } else {
        NSDictionary<NSString *, id> *best = nil;
        NSArray<NSDictionary<NSString *, id> *> *alts = nil;
        BOOL ambiguous = NO;
        NSArray<NSDictionary<NSString *, id> *> *apps = nil;
        RCResolveAppTarget(appQuery, memo, policy, NO, YES, &best, &alts, &ambiguous, &apps);

        if (ambiguous) {
            NSMutableArray *altCmds = [NSMutableArray arrayWithCapacity:alts.count];
            NSMutableArray *names = [NSMutableArray array];
            for (NSDictionary *a in alts) {
                [names addObject:a[@"name"]];
                NSString *bid = a[@"bundleId"] ?: @"";
                NSMutableDictionary *m = [a mutableCopy];
                m[@"command"] = commandForTarget(bid);
                [altCmds addObject:[m copy]];
            }
            RCAssistantPlan *plan = [[RCAssistantPlan alloc] init];
            plan.ok = NO;
            plan.matched = NO;
            plan.code = @"ambiguous";
            plan.normalizedText = clause;
            plan.alternatives = altCmds;
            NSString *joined = [names componentsJoinedByString:@", "];
            plan.error = [NSString stringWithFormat:@"Multiple apps match \"%@\": %@", appQuery, joined];
            plan.spokenReply = [NSString stringWithFormat:@"Multiple apps match %@: %@", appQuery, joined];
            return plan;
        }

        if (best) {
            targetId = best[@"bundleId"];
            displayName = best[@"name"];
            score = [best[@"score"] doubleValue];
        } else if (apps.count == 0) {
            NSString *schemeKey = RCCommonAppShortAliases()[appQuery] ?: appQuery;
            NSString *known = RCKnownSchemeFallbackApps()[schemeKey];
            if (known) {
                targetId = known;
                displayName = [known capitalizedString];
                score = 0.90;
            }
        }
    }

    if (!targetId.length) return nil;

    if (![memo hasAddOn:@"mixer" action:@"volume"]) {
        return RCPlanError(@"addon_missing", YES, clause,
                           @"Install the Mixer add-on to control per-app volume",
                           @"Mixer add-on is not installed");
    }

    RCAssistantStep *step = RCAddOnStep(intent, commandForTarget(targetId), summaryForName(displayName), score);
    step.matchedTarget = displayName;
    return RCPlanFromStep(step, clause, spokenForName(displayName));
}

// "volume spotify" -> "spotify" (bare word order without of/for/in/on)
static NSString *RCStripLeadingVolumeWord(NSString *s) {
    NSString *cur = RCStripLeadingArticle(s);
    for (NSString *w in @[@"volume", @"vol", @"sound", @"audio"]) {
        NSString *prefix = [w stringByAppendingString:@" "];
        if ([cur hasPrefix:prefix] && cur.length > prefix.length) {
            return RCTrimmed([cur substringFromIndex:prefix.length]);
        }
    }
    return cur;
}

static RCAssistantPlan * _Nullable RCTryMixerAppVolumeQuery(NSString *clause,
                                                             RCAssistantMemoContext *memo,
                                                             RCAssistantPolicy *policy) {
    NSArray<NSString *> *patterns = @[
        @"^(?:what\\s+is|check|tell\\s+me|how\\s+loud\\s+is)\\s+(?:(?:the|my)\\s+)?(?:volume|vol|sound|audio)\\s+(?:(?:of|for|in|on)\\s+)?(.+)$",
        @"^(?:what\\s+is|check|tell\\s+me)\\s+(.+?)\\s+(?:volume|vol|sound|audio)(?:\\s+level)?$",
        @"^(.+?)\\s+(?:volume|vol|sound|audio)\\s+status$",
    ];
    NSString *appQuery = nil;
    for (NSString *pat in patterns) {
        NSArray<NSString *> *grp = nil;
        if (RCClauseMatchesRegex(clause, pat, &grp)) {
            NSString *q = RCStripPossessiveS(RCStripLeadingArticle(grp[0]));
            if (!RCIsSystemVolumeTarget(q) && !RCContainsNonAudioTargetWord(q)) {
                appQuery = q;
            }
            break;
        }
    }
    if (!appQuery.length) return nil;

    return RCBuildMixerAppVolumePlan(clause,
                                     appQuery,
                                     @"mixer_volume_status",
                                     ^NSString *(NSString *targetId) {
                                         return [NSString stringWithFormat:@"mixer volume -- %@", targetId];
                                     },
                                     ^NSString *(NSString *displayName) {
                                         return [NSString stringWithFormat:@"Check %@ volume", displayName];
                                     },
                                     ^NSString *(NSString *displayName) {
                                         return [NSString stringWithFormat:@"Checking %@ volume", displayName];
                                     },
                                     memo,
                                     policy);
}

static RCAssistantPlan * _Nullable RCTryMixerAppVolume(NSString *clause,
                                                       RCAssistantVerb verb,
                                                       NSString *target,
                                                       NSString * _Nullable value,
                                                       RCAssistantMemoContext *memo,
                                                       RCAssistantPolicy *policy) {
    NSString *appQuery = nil;
    NSString *modeWord = nil; // @"up", @"down", @"mute", @"unmute"
    NSInteger pct = -1;
    NSInteger deltaPct = 0;

    // 1. "mute <app>" / "unmute <app>"
    if ([clause hasPrefix:@"mute "] && clause.length > 5) {
        NSString *q = RCStripPossessiveS(RCStripLeadingArticle([clause substringFromIndex:5]));
        if (!RCIsSystemVolumeTarget(q)) {
            appQuery = q;
            modeWord = @"mute";
        }
    } else if ([clause hasPrefix:@"unmute "] && clause.length > 7) {
        NSString *q = RCStripPossessiveS(RCStripLeadingArticle([clause substringFromIndex:7]));
        if (!RCIsSystemVolumeTarget(q)) {
            appQuery = q;
            modeWord = @"unmute";
        }
    }

    // 2. "set|change|make|put|adjust [the|my] volume (of|for|in|on) <app> (to|at) <val>"
    if (!appQuery) {
        NSRegularExpression *reOfSet = [NSRegularExpression regularExpressionWithPattern:
            @"^(?:set|change|make|put|adjust)\\s+(?:(?:the|my)\\s+)?(?:volume|vol|sound|audio)\\s+(?:(?:of|for|in|on)\\s+)?(.+?)\\s+(?:to|at)\\s+(\\S+)$"
            options:NSRegularExpressionCaseInsensitive error:nil];
        NSTextCheckingResult *m = [reOfSet firstMatchInString:clause options:0 range:NSMakeRange(0, clause.length)];
        if (m) {
            NSString *q = RCStripPossessiveS(RCStripLeadingArticle([clause substringWithRange:[m rangeAtIndex:1]]));
            NSString *valStr = [clause substringWithRange:[m rangeAtIndex:2]];
            if (!RCIsSystemVolumeTarget(q) && RCParseMixerVolumeValue(valStr, &pct, &modeWord)) {
                appQuery = q;
            }
        }
    }

    // 3. "set|change|make|put|adjust <app> volume [to|at] <val>"
    if (!appQuery) {
        NSRegularExpression *reAppSet = [NSRegularExpression regularExpressionWithPattern:
            @"^(?:set|change|make|put|adjust)\\s+(.+?)\\s+(?:volume|vol|sound|audio)\\s+(?:(?:to|at)\\s+)?(\\S+)$"
            options:NSRegularExpressionCaseInsensitive error:nil];
        NSTextCheckingResult *m = [reAppSet firstMatchInString:clause options:0 range:NSMakeRange(0, clause.length)];
        if (m) {
            NSString *q = RCStripPossessiveS(RCStripLeadingArticle([clause substringWithRange:[m rangeAtIndex:1]]));
            NSString *valStr = [clause substringWithRange:[m rangeAtIndex:2]];
            if (!RCIsSystemVolumeTarget(q) && RCParseMixerVolumeValue(valStr, &pct, &modeWord)) {
                appQuery = q;
            }
        }
    }

    // 3.5. Custom relative step amounts: "lower youtube volume by 20%", "raise volume of spotify by 15"
    if (!appQuery) {
        NSArray<NSArray *> *deltaRules = @[
            @[@(-1), @"^(?:lower|decrease|reduce|drop|turn\\s+down)\\s+(?:(?:the|my)\\s+)?(?:volume|vol|sound|audio)\\s+(?:of|for|in|on)\\s+(.+?)\\s+by\\s+(\\d{1,3})\\s*%?$"],
            @[@(-1), @"^(?:lower|decrease|reduce|drop|turn\\s+down)\\s+(.+?)\\s+(?:volume|vol|sound|audio)\\s+by\\s+(\\d{1,3})\\s*%?$"],
            @[@(-1), @"^(?:lower|decrease|reduce|drop|turn\\s+down)\\s+(.+?)\\s+by\\s+(\\d{1,3})\\s*%?$"],
            @[@(-1), @"^turn\\s+(.+?)(?:\\s+(?:volume|vol|sound|audio))?\\s+down\\s+by\\s+(\\d{1,3})\\s*%?$"],
            @[@(1),  @"^(?:raise|increase|boost|crank|bump|turn\\s+up)\\s+(?:(?:the|my)\\s+)?(?:volume|vol|sound|audio)\\s+(?:of|for|in|on)\\s+(.+?)\\s+by\\s+(\\d{1,3})\\s*%?$"],
            @[@(1),  @"^(?:raise|increase|boost|crank|bump|turn\\s+up)\\s+(.+?)\\s+(?:volume|vol|sound|audio)\\s+by\\s+(\\d{1,3})\\s*%?$"],
            @[@(1),  @"^(?:raise|increase|boost|crank|bump|turn\\s+up)\\s+(.+?)\\s+by\\s+(\\d{1,3})\\s*%?$"],
            @[@(1),  @"^turn\\s+(.+?)(?:\\s+(?:volume|vol|sound|audio))?\\s+up\\s+by\\s+(\\d{1,3})\\s*%?$"],
        ];
        for (NSArray *rule in deltaRules) {
            NSInteger sign = [rule[0] integerValue];
            NSArray<NSString *> *grp = nil;
            if (!RCClauseMatchesRegex(clause, rule[1], &grp)) continue;
            NSString *rawQ = grp[0];
            NSArray<NSString *> *ofGrp = nil;
            if (RCClauseMatchesRegex(rawQ, @"^(?:(?:the|my)\\s+)?(?:volume|vol|sound|audio)\\s+(?:of|for|in|on)\\s+(.+)$", &ofGrp)) {
                rawQ = ofGrp[0];
            } else {
                rawQ = RCStripLeadingVolumeWord(rawQ);
            }
            NSString *q = RCStripPossessiveS(RCStripLeadingArticle(rawQ));
            NSInteger n = [grp[1] integerValue];
            if (n >= 1 && n <= 200 && !RCIsSystemVolumeTarget(q) && !RCContainsNonAudioTargetWord(q)) {
                appQuery = q;
                deltaPct = sign * n;
            }
            break;
        }
    }

    // 3.6. "volume <val> <app>": "volume 50 music", "volume 75% youtube"
    // The volume word allows typos/plurals ("volumem 100% music", "volumes 50 music").
    if (!appQuery) {
        NSRegularExpression *reValApp = [NSRegularExpression regularExpressionWithPattern:
            @"^(?:volum\\w*|vol|sound|audio)\\s+(\\S+)\\s+(.+)$"
            options:NSRegularExpressionCaseInsensitive error:nil];
        NSTextCheckingResult *m = [reValApp firstMatchInString:clause options:0 range:NSMakeRange(0, clause.length)];
        if (m) {
            NSString *q = RCStripPossessiveS(RCStripLeadingArticle([clause substringWithRange:[m rangeAtIndex:2]]));
            NSString *valStr = [clause substringWithRange:[m rangeAtIndex:1]];
            if (!RCIsSystemVolumeTarget(q) && RCParseMixerVolumeValue(valStr, &pct, &modeWord)) {
                appQuery = q;
            }
        }
    }

    // 3.7. Value-first: "100% volume music", "set 50 volume youtube"
    if (!appQuery) {
        NSRegularExpression *rePctVolApp = [NSRegularExpression regularExpressionWithPattern:
            @"^(?:(?:set|change|make|put|adjust)\\s+)?(\\S+)\\s+(?:volum\\w*|vol|sound|audio)\\s+(?:(?:of|for|in|on)\\s+)?(.+)$"
            options:NSRegularExpressionCaseInsensitive error:nil];
        NSTextCheckingResult *m = [rePctVolApp firstMatchInString:clause options:0 range:NSMakeRange(0, clause.length)];
        if (m) {
            NSString *q = RCStripPossessiveS(RCStripLeadingArticle([clause substringWithRange:[m rangeAtIndex:2]]));
            NSString *valStr = [clause substringWithRange:[m rangeAtIndex:1]];
            if (!RCIsSystemVolumeTarget(q) && RCParseMixerVolumeValue(valStr, &pct, &modeWord)) {
                appQuery = q;
            }
        }
    }

    // 4. "<up/down verb> [the] volume (of|for|in|on) <app>" or "<up/down verb> <app> [volume]"
    if (!appQuery && (verb == RCAssistantVerbUp || verb == RCAssistantVerbDown)) {
        NSString *dir = (verb == RCAssistantVerbUp) ? @"up" : @"down";
        NSRegularExpression *reVolOf = [NSRegularExpression regularExpressionWithPattern:
            @"^(?:volume|vol|sound|audio)\\s+(?:of|for|in|on)\\s+(.+)$"
            options:NSRegularExpressionCaseInsensitive error:nil];
        NSTextCheckingResult *m = [reVolOf firstMatchInString:target options:0 range:NSMakeRange(0, target.length)];
        if (m) {
            NSString *q = RCStripPossessiveS(RCStripLeadingArticle([target substringWithRange:[m rangeAtIndex:1]]));
            if (!RCIsSystemVolumeTarget(q)) {
                appQuery = q;
                modeWord = dir;
            }
        } else {
            NSString *trimmedTarget = RCStripLeadingVolumeWord(target);
            for (NSString *suf in @[@" volume", @" vol", @" sound", @" audio"]) {
                if ([trimmedTarget hasSuffix:suf] && trimmedTarget.length > suf.length) {
                    trimmedTarget = RCTrimmed([trimmedTarget substringToIndex:trimmedTarget.length - suf.length]);
                    break;
                }
            }
            trimmedTarget = RCStripPossessiveS(trimmedTarget);
            if (!RCIsSystemVolumeTarget(trimmedTarget)) {
                appQuery = trimmedTarget;
                modeWord = dir;
            }
        }
    }

    // 5. "<app> volume <val|up|down|mute|unmute>" (only when clause doesn't start with a verb like "set volume to 50%")
    if (!appQuery) {
        BOOL startsWithVerb = NO;
        for (NSString *vp in @[@"set ", @"change ", @"make ", @"put ", @"adjust ", @"turn ", @"switch ",
                                @"raise ", @"lower ", @"increase ", @"decrease ", @"boost ", @"crank ", @"bump ",
                                @"dim ", @"reduce ", @"drop ", @"check ", @"what ", @"is "]) {
            if ([clause hasPrefix:vp]) {
                startsWithVerb = YES;
                break;
            }
        }
        if (!startsWithVerb) {
            NSRegularExpression *reTail = [NSRegularExpression regularExpressionWithPattern:
                @"^(.+?)\\s+(?:volume|vol|sound|audio)\\s+(?:(?:to|at)\\s+)?(\\S+)$"
                options:NSRegularExpressionCaseInsensitive error:nil];
            NSTextCheckingResult *m = [reTail firstMatchInString:clause options:0 range:NSMakeRange(0, clause.length)];
            if (m) {
                NSString *q = RCStripPossessiveS(RCStripLeadingArticle([clause substringWithRange:[m rangeAtIndex:1]]));
                NSString *valStr = [clause substringWithRange:[m rangeAtIndex:2]];
                if (!RCIsSystemVolumeTarget(q) && RCParseMixerVolumeValue(valStr, &pct, &modeWord)) {
                    appQuery = q;
                }
            }
        }
    }

    (void)value;
    if (!appQuery.length || (!modeWord.length && pct < 0 && deltaPct == 0)) return nil;

    NSString *intent = nil;
    NSString *(^cmdBuilder)(NSString *) = nil;
    NSString *(^summaryBuilder)(NSString *) = nil;
    NSString *(^spokenBuilder)(NSString *) = nil;

    if (deltaPct != 0) {
        NSInteger absDelta = labs(deltaPct);
        BOOL isUp = (deltaPct > 0);
        NSString *signedDelta = [NSString stringWithFormat:@"%@%ld", isUp ? @"+" : @"-", (long)absDelta];
        intent = isUp ? @"mixer_volume_up_by" : @"mixer_volume_down_by";
        cmdBuilder = ^NSString *(NSString *targetId) {
            return [NSString stringWithFormat:@"mixer volume -- %@ %@", targetId, signedDelta];
        };
        summaryBuilder = ^NSString *(NSString *displayName) {
            return [NSString stringWithFormat:@"%@ %@ volume by %ld%%", isUp ? @"Increase" : @"Decrease", displayName, (long)absDelta];
        };
        spokenBuilder = summaryBuilder;
    } else if (modeWord.length) {
        intent = [NSString stringWithFormat:@"mixer_volume_%@", modeWord];
        cmdBuilder = ^NSString *(NSString *targetId) {
            return [NSString stringWithFormat:@"mixer volume %@ -- %@", modeWord, targetId];
        };
        summaryBuilder = ^NSString *(NSString *displayName) {
            if ([modeWord isEqualToString:@"up"]) return [NSString stringWithFormat:@"Increase %@ volume", displayName];
            if ([modeWord isEqualToString:@"down"]) return [NSString stringWithFormat:@"Decrease %@ volume", displayName];
            if ([modeWord isEqualToString:@"mute"]) return [NSString stringWithFormat:@"Mute %@", displayName];
            return [NSString stringWithFormat:@"Unmute %@", displayName];
        };
        spokenBuilder = ^NSString *(NSString *displayName) {
            if ([modeWord isEqualToString:@"up"]) return [NSString stringWithFormat:@"Increased %@ volume", displayName];
            if ([modeWord isEqualToString:@"down"]) return [NSString stringWithFormat:@"Decreased %@ volume", displayName];
            if ([modeWord isEqualToString:@"mute"]) return [NSString stringWithFormat:@"Muted %@", displayName];
            return [NSString stringWithFormat:@"Unmuted %@", displayName];
        };
    } else {
        intent = @"mixer_volume_set";
        cmdBuilder = ^NSString *(NSString *targetId) {
            return [NSString stringWithFormat:@"mixer volume -- %@ %ld", targetId, (long)pct];
        };
        summaryBuilder = ^NSString *(NSString *displayName) {
            return [NSString stringWithFormat:@"Set %@ volume to %ld%%", displayName, (long)pct];
        };
        spokenBuilder = summaryBuilder;
    }

    return RCBuildMixerAppVolumePlan(clause, appQuery, intent, cmdBuilder, summaryBuilder, spokenBuilder, memo, policy);
}

static BOOL RCIsSystemPlaybackTarget(NSString *s) {
    NSString *low = RCTrimmed([s lowercaseString]);
    if (!low.length) return YES;
    static NSSet<NSString *> *sysTargets = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        sysTargets = [NSSet setWithObjects:
            @"music", @"playback", @"audio", @"media", @"video", @"song", @"track",
            @"it", @"all", @"everything", @"pause", @"play", @"haptic",
            @"timer", @"countdown", @"alarm", @"recording", @"screen",
            @"screen recording", @"video recording", @"airplay",
            @"nfc", @"nfc scanner", @"trigger", @"triggers", @"button triggers",
            @"watch face", @"random", @"something random", @"liked songs",
            nil];
    });
    return [sysTargets containsObject:low];
}

static RCAssistantPlan * _Nullable RCTryMixerAppPlayback(NSString *clause,
                                                         RCAssistantMemoContext *memo,
                                                         RCAssistantPolicy *policy) {
    NSString *cmdWord = nil; // @"play", @"pause", @"toggle", @"next", @"previous"
    NSString *appQuery = nil;
    BOOL requireStrictAppScore = NO;
    // The app was named outright ("pause playback on music", "pause the music app"), so a
    // word like "music" is that app, not the system transport it stands for on its own.
    BOOL namedApp = NO;

    NSString *(^firstMatch)(NSString *, NSString *) = ^NSString *(NSString *text, NSString *pattern) {
        NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:pattern options:NSRegularExpressionCaseInsensitive error:nil];
        NSTextCheckingResult *m = [re firstMatchInString:text options:0 range:NSMakeRange(0, text.length)];
        if (m && [m rangeAtIndex:1].location != NSNotFound) {
            return [text substringWithRange:[m rangeAtIndex:1]];
        }
        return nil;
    };

    // 1. Pause
    if ([clause hasPrefix:@"pause "]) {
        NSString *m = firstMatch(clause, @"^pause\\s+(?:the\\s+)?(?:playback|music|audio|video)\\s+(?:in|on|for)\\s+(.+)$");
        if (m) namedApp = YES;
        if (!m) {
            m = firstMatch(clause, @"^pause\\s+(?:in|on|for)\\s+(.+)$");
            if (m) namedApp = YES;
        }
        if (!m) m = firstMatch(clause, @"^pause\\s+(.+?)\\s+(?:playback|video|audio|music)$");
        if (!m) m = [clause substringFromIndex:6];
        if (m.length) {
            cmdWord = @"pause";
            appQuery = m;
        }
    }

    // 2. Resume / Unpause
    if (!cmdWord && ([clause hasPrefix:@"resume "] || [clause hasPrefix:@"unpause "])) {
        NSString *m = firstMatch(clause, @"^(?:resume|unpause)\\s+(?:the\\s+)?(?:playback|music|audio|video)\\s+(?:in|on|for)\\s+(.+)$");
        if (m) namedApp = YES;
        if (!m) {
            m = firstMatch(clause, @"^(?:resume|unpause)\\s+(?:in|on|for)\\s+(.+)$");
            if (m) namedApp = YES;
        }
        if (!m) m = firstMatch(clause, @"^(?:resume|unpause)\\s+(.+?)\\s+(?:playback|video|audio|music)$");
        if (!m) m = [clause hasPrefix:@"resume "] ? [clause substringFromIndex:7] : [clause substringFromIndex:8];
        if (m.length) {
            cmdWord = @"play";
            appQuery = m;
        }
    }

    // 3. Toggle
    if (!cmdWord) {
        NSString *m = firstMatch(clause, @"^(?:toggle|play\\s+pause|play/pause)\\s+(?:the\\s+)?(?:playback|music|audio|video)\\s+(?:in|on|for)\\s+(.+)$");
        if (m) namedApp = YES;
        if (!m) {
            m = firstMatch(clause, @"^(?:toggle|play\\s+pause|play/pause)\\s+(?:in|on|for)\\s+(.+)$");
            if (m) namedApp = YES;
        }
        if (!m) m = firstMatch(clause, @"^(?:play\\s+pause|play/pause)\\s+(.+?)(?:\\s+(?:playback|video|audio|music))?$");
        if (!m) m = firstMatch(clause, @"^toggle\\s+(.+?)\\s+(?:playback|music|audio|video)$");
        if (!m) m = firstMatch(clause, @"^toggle\\s+(.+)$");
        if (m.length) {
            cmdWord = @"toggle";
            appQuery = m;
        }
    }

    // 4. Next / Skip
    if (!cmdWord) {
        NSString *m = firstMatch(clause, @"^(?:next|skip)\\s+(?:the\\s+)?(?:song|track|video|episode)\\s+(?:in|on|for)\\s+(.+)$");
        if (m) namedApp = YES;
        if (!m) {
            m = firstMatch(clause, @"^(?:next|skip)\\s+(?:in|on|for)\\s+(.+)$");
            if (m) namedApp = YES;
        }
        if (!m) m = firstMatch(clause, @"^(.+?)\\s+(?:next|skip)\\s+(?:track|song|video|episode)$");
        // Bare trailing player, no preposition: "next track spotify", "next music"
        if (!m) m = firstMatch(clause, @"^(?:next|skip)\\s+(?:the\\s+)?(?:song|track|video|episode)\\s+(.+)$");
        if (!m) m = firstMatch(clause, @"^(?:next|skip)\\s+(.+)$");
        if (m.length) {
            cmdWord = @"next";
            appQuery = m;
        }
    }

    // 5. Previous
    if (!cmdWord) {
        NSString *m = firstMatch(clause, @"^(?:previous|prev)\\s+(?:the\\s+)?(?:song|track|video|episode)\\s+(?:in|on|for)\\s+(.+)$");
        if (m) namedApp = YES;
        if (!m) {
            m = firstMatch(clause, @"^(?:previous|prev)\\s+(?:in|on|for)\\s+(.+)$");
            if (m) namedApp = YES;
        }
        if (!m) m = firstMatch(clause, @"^go\\s+back\\s+(?:a\\s+(?:song|track)\\s+)?(?:in|on|for)\\s+(.+)$");
        if (!m) m = firstMatch(clause, @"^(.+?)\\s+(?:previous|prev)\\s+(?:track|song|video|episode)$");
        // Bare trailing player, no preposition: "prev track youtube", "previous music"
        if (!m) m = firstMatch(clause, @"^(?:previous|prev)\\s+(?:the\\s+)?(?:song|track|video|episode)\\s+(.+)$");
        if (!m) m = firstMatch(clause, @"^(?:previous|prev)\\s+(.+)$");
        if (m.length) {
            cmdWord = @"previous";
            appQuery = m;
        }
    }

    // 6. Play <app> (strict app match so "play jazz" falls through to default music player)
    if (!cmdWord && [clause hasPrefix:@"play "] && ![clause hasPrefix:@"play to "]) {
        NSString *m = firstMatch(clause, @"^play\\s+(?:the\\s+)?(?:playback|music|audio|video)\\s+(?:in|on|for)\\s+(.+)$");
        if (m) namedApp = YES;
        if (!m) {
            // "play on spotify" names an app; "play on bedroom speaker" is AirPlay, and
            // falls through when no app is called that.
            m = firstMatch(clause, @"^play\\s+(?:in|on|for)\\s+(.+)$");
            if (m) namedApp = YES;
        }
        if (m.length) {
            cmdWord = @"play";
            appQuery = m;
            requireStrictAppScore = YES;
        } else {
            NSString *rest = RCTrimmed([clause substringFromIndex:5]);
            NSString *stripped = firstMatch(rest, @"^(.+?)\\s+(?:playback|video|audio)$");
            if (stripped.length) {
                cmdWord = @"play";
                appQuery = stripped;
            } else if (rest.length) {
                cmdWord = @"play";
                appQuery = rest;
                requireStrictAppScore = YES;
            }
        }
    }

    if (!cmdWord || !appQuery.length) return nil;

    appQuery = RCStripPossessiveS(RCStripLeadingArticle(appQuery));
    // "the music app" names Music the app, not music the thing playing.
    if ([appQuery hasSuffix:@" app"] && appQuery.length > 4) {
        appQuery = RCTrimmed([appQuery substringToIndex:appQuery.length - 4]);
        namedApp = YES;
    }
    // "pause music", "next music": the Music app when Mixer can pause apps, so every
    // "<verb> <app>" names an app. Without it, and for the other system words (audio,
    // video, timer...), the generic word stays the plain transport it stands for.
    BOOL musicAppWord = [appQuery isEqualToString:@"music"] || [appQuery isEqualToString:@"apple music"];
    if (RCIsSystemPlaybackTarget(appQuery) && !namedApp && !(musicAppWord && [memo hasAddOn:@"mixer" action:@"playback"])) {
        // Generic music word ("next music", "next track music"): plain
        // now-playing transport, same as bare "next track". Other system
        // targets (timer, watch face, liked songs...) still fall through
        // to their own stages below.
        BOOL genericMusicWord = [@[@"music", @"playback", @"audio", @"media", @"song", @"track", @"video", @"episode", @"it", @"all", @"everything"] containsObject:appQuery];
        if (!genericMusicWord || !([cmdWord isEqualToString:@"next"] || [cmdWord isEqualToString:@"previous"])) return nil;
        NSString *sysCmd = cmdWord;
        NSString *sysSummary = nil;
        NSString *sysSpoken = nil;
        if ([cmdWord isEqualToString:@"play"]) {
            sysSummary = @"Resume playback"; sysSpoken = @"Resumed playback";
        } else if ([cmdWord isEqualToString:@"pause"]) {
            sysSummary = @"Pause playback"; sysSpoken = @"Paused playback";
        } else if ([cmdWord isEqualToString:@"toggle"]) {
            sysSummary = @"Toggle play/pause"; sysSpoken = @"Toggled play/pause";
        } else if ([cmdWord isEqualToString:@"next"]) {
            sysSummary = @"Skip to next track"; sysSpoken = @"Skipped to next track";
        } else if ([cmdWord isEqualToString:@"previous"]) {
            sysCmd = @"prev";
            sysSummary = @"Previous track"; sysSpoken = @"Went to previous track";
        }
        if (sysSummary) {
            return RCPlanFromStep(RCStep([NSString stringWithFormat:@"media_%@", cmdWord], sysCmd, sysSummary, 0.96), clause, sysSpoken);
        }
        return nil;
    }

    NSString *targetId = nil;
    NSString *displayName = nil;
    double score = 0.0;

    if ([appQuery isEqualToString:@"web"] || [appQuery isEqualToString:@"web audio"]) {
        targetId = @"web";
        displayName = @"Web Audio";
        score = 0.96;
    } else {
        NSDictionary<NSString *, id> *best = nil;
        NSArray<NSDictionary<NSString *, id> *> *alts = nil;
        BOOL ambiguous = NO;
        NSArray<NSDictionary<NSString *, id> *> *apps = nil;
        RCResolveAppTarget(appQuery, memo, policy, NO, YES, &best, &alts, &ambiguous, &apps);

        if (ambiguous) {
            NSMutableArray *altCmds = [NSMutableArray arrayWithCapacity:alts.count];
            NSMutableArray *names = [NSMutableArray array];
            for (NSDictionary *a in alts) {
                [names addObject:a[@"name"]];
                NSString *bid = a[@"bundleId"] ?: @"";
                NSMutableDictionary *m = [a mutableCopy];
                m[@"command"] = [NSString stringWithFormat:@"mixer playback %@ -- %@", cmdWord, bid];
                [altCmds addObject:[m copy]];
            }
            RCAssistantPlan *plan = [[RCAssistantPlan alloc] init];
            plan.ok = NO;
            plan.matched = NO;
            plan.code = @"ambiguous";
            plan.normalizedText = clause;
            plan.alternatives = altCmds;
            NSString *joined = [names componentsJoinedByString:@", "];
            plan.error = [NSString stringWithFormat:@"Multiple apps match \"%@\": %@", appQuery, joined];
            plan.spokenReply = [NSString stringWithFormat:@"Multiple apps match %@: %@", appQuery, joined];
            return plan;
        }

        if (best) {
            double s = [best[@"score"] doubleValue];
            double minNeeded = requireStrictAppScore ? 0.90 : policy.minAppScore;
            if (s < minNeeded) return nil;
            targetId = best[@"bundleId"];
            displayName = best[@"name"];
            score = s;
        } else if (apps.count == 0 && !requireStrictAppScore) {
            NSString *schemeKey = RCCommonAppShortAliases()[appQuery] ?: appQuery;
            NSString *known = RCKnownSchemeFallbackApps()[schemeKey];
            if (known) {
                targetId = known;
                displayName = [known capitalizedString];
                score = 0.90;
            }
        }
    }

    if (!targetId.length) return nil;

    if (![memo hasAddOn:@"mixer" action:@"playback"]) {
        return RCPlanError(@"addon_missing", YES, clause,
                           @"Install the Mixer add-on to control per-app playback",
                           @"Mixer add-on is not installed");
    }

    NSString *cmd = [NSString stringWithFormat:@"mixer playback %@ -- %@", cmdWord, targetId];
    NSString *intent = [NSString stringWithFormat:@"mixer_playback_%@", cmdWord];
    NSString *summary = nil;
    NSString *spoken = nil;
    if ([cmdWord isEqualToString:@"play"]) {
        summary = [NSString stringWithFormat:@"Play %@", displayName];
        spoken = [NSString stringWithFormat:@"Playing %@", displayName];
    } else if ([cmdWord isEqualToString:@"pause"]) {
        summary = [NSString stringWithFormat:@"Pause %@", displayName];
        spoken = [NSString stringWithFormat:@"Paused %@", displayName];
    } else if ([cmdWord isEqualToString:@"toggle"]) {
        summary = [NSString stringWithFormat:@"Toggle %@ playback", displayName];
        spoken = [NSString stringWithFormat:@"Toggled %@ playback", displayName];
    } else if ([cmdWord isEqualToString:@"next"]) {
        summary = [NSString stringWithFormat:@"Next track on %@", displayName];
        spoken = [NSString stringWithFormat:@"Skipped to next track on %@", displayName];
    } else {
        summary = [NSString stringWithFormat:@"Previous track on %@", displayName];
        spoken = [NSString stringWithFormat:@"Went to previous track on %@", displayName];
    }

    RCAssistantStep *step = RCAddOnStep(intent, cmd, summary, score);
    step.matchedTarget = displayName;
    return RCPlanFromStep(step, clause, spoken);
}

// Add-on-declared assistant phrases ("assistantPhrases" in the add-on file): an exact match of
// the cleaned clause runs the add-on action. {device} expands to this device (iphone/ipad), so
// "move headphones to {device}" only matches on the device it names. {input} may appear at the
// start, middle or end of a phrase and captures the matching words ("play {input} on stream" ->
// "... -- relaxing vibes"); entries are tried in add-on order, so an exact local phrase listed
// first beats a later capture phrase.
static RCAssistantPlan * _Nullable RCTryAddOnAssistantPhrases(NSString *clause,
                                                                RCAssistantMemoContext *memo) {
    NSString *device = (memo.inner.deviceKind.length ? memo.inner.deviceKind : @"iPhone").lowercaseString;
    for (NSDictionary *entry in [memo addOnPhrases]) {
        NSString *phrase = entry[@"phrase"];
        NSString *command = entry[@"command"];
        if (![phrase isKindOfClass:[NSString class]] || ![command isKindOfClass:[NSString class]] || !phrase.length || !command.length) continue;
        NSString *expanded = [phrase stringByReplacingOccurrencesOfString:@"{device}" withString:device];
        NSString *intent = [entry[@"intent"] isKindOfClass:[NSString class]] && [entry[@"intent"] length] ? entry[@"intent"] : @"addon_phrase";
        NSString *summary = [entry[@"name"] isKindOfClass:[NSString class]] && [entry[@"name"] length] ? entry[@"name"] : command;
        if ([entry[@"capture"] boolValue]) {
            NSRange inputRange = [expanded rangeOfString:@"{input}"];
            if (inputRange.location == NSNotFound) continue;
            NSString *prefix = RCAssistantNormalizeUtterance([expanded substringToIndex:inputRange.location]);
            NSString *suffix = RCAssistantNormalizeUtterance([expanded substringFromIndex:NSMaxRange(inputRange)]);
            if (!prefix.length && !suffix.length) continue;
            NSString *work = clause;
            if (prefix.length) {
                NSString *lead = [prefix stringByAppendingString:@" "];
                if (![work hasPrefix:lead]) continue;
                work = [work substringFromIndex:lead.length];
            }
            if (suffix.length) {
                NSString *trail = [@" " stringByAppendingString:suffix];
                if (![work hasSuffix:trail]) continue;
                work = [work substringToIndex:work.length - trail.length];
            }
            NSString *captureText = RCTrimmed(work);
            if (!captureText.length) continue;
            NSString *label = [NSString stringWithFormat:@"%@: %@", summary, captureText];
            RCAssistantStep *step = RCAddOnStep(intent, [NSString stringWithFormat:@"%@ -- %@", command, captureText], label, 0.97);
            return RCPlanFromStep(step, clause, label);
        }
        if (![RCAssistantNormalizeUtterance(expanded) isEqualToString:clause]) continue;
        RCAssistantStep *step = RCAddOnStep(intent, command, summary, 0.97);
        return RCPlanFromStep(step, clause, summary);
    }
    return nil;
}

// Exact RC command passthrough for the few built-in commands the natural parser
// does not otherwise cover. Home Assistant accepts a natural "ha turn off ..." and
// is translated to its `ha turn_off ...` command.
static RCAssistantPlan * _Nullable RCTryDirectCommand(NSString *clause) {
    NSString *trimmed = RCTrimmed(clause);
    NSString *lower = [trimmed lowercaseString];

    if ([lower isEqualToString:@"toast"] || [lower hasPrefix:@"toast "]) {
        RCAssistantStep *step = RCStep(@"toast", trimmed, @"Show notification banner", 0.99);
        return RCPlanFromStep(step, trimmed, @"Showed notification banner");
    }

    if ([lower isEqualToString:@"ha"] || [lower hasPrefix:@"ha "]) {
        NSString *command = trimmed;
        NSString *summary = @"Run Home Assistant command";
        NSString *spoken = @"Ran Home Assistant command";
        struct {
            NSString *natural;
            NSString *raw;
            NSString *summary;
            NSString *spoken;
        } forms[] = {
            { @"ha turn off ", @"ha turn_off ", @"Turn off", @"Turned off" },
            { @"ha turn on ",  @"ha turn_on ",  @"Turn on",  @"Turned on" },
            { @"ha toggle ",   @"ha toggle ",   @"Toggle",   @"Toggled" },
        };
        for (size_t i = 0; i < sizeof(forms) / sizeof(forms[0]); i++) {
            if (![lower hasPrefix:forms[i].natural]) continue;
            NSString *rest = RCTrimmed([trimmed substringFromIndex:forms[i].natural.length]);
            if (rest.length > 0) {
                command = [NSString stringWithFormat:@"%@%@", forms[i].raw, rest];
                summary = [NSString stringWithFormat:@"%@ %@", forms[i].summary, rest];
                spoken = [NSString stringWithFormat:@"%@ %@", forms[i].spoken, rest];
            } else {
                command = RCTrimmed(forms[i].raw);
                summary = forms[i].summary;
                spoken = forms[i].spoken;
            }
            break;
        }
        RCAssistantStep *step = RCStep(@"ha_command", command, summary, 0.99);
        return RCPlanFromStep(step, trimmed, spoken);
    }

    return nil;
}

#pragma mark - Single-Clause Parser

static RCAssistantPlan * _Nullable RCTryCustomRoutines(NSString *clause,
                                                        RCAssistantContext *context,
                                                        RCAssistantPolicy *policy,
                                                        NSString *norm) {
    if (!context.routines.count) return nil;
    NSString *matchedTarget = nil;
    NSString *matchedPhrase = nil;

    for (NSString *rawKey in context.routines) {
        NSString *keyNorm = RCAssistantNormalizeUtterance(rawKey);
        if (keyNorm.length > 0 && [keyNorm isEqualToString:clause]) {
            matchedTarget = context.routines[rawKey];
            matchedPhrase = keyNorm;
            break;
        }
    }
    if (!matchedTarget) return nil;

    NSArray<NSString *> *cmds = nil;
    NSString *rejectReason = nil;
    if (!RCAssistantValidateRoutineTarget(matchedTarget, &cmds, &rejectReason)) {
        return RCPlanError(@"blocked", YES, norm, rejectReason ?: @"Routine target is blocked", @"That routine is blocked by assistant safety rules");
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
        RCAssistantStep *step = RCStep(@"routine", cmd, [NSString stringWithFormat:@"Run routine \"%@\"", matchedPhrase], 1.0);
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

#pragma mark - Audio Output

// Where the sound comes out: "set playback to bedroom speaker", "switch audio to iphone",
// "audio to bedroom speaker". The destination is an AirPlay receiver by name, or this
// device's own speaker ("audio to ipad", "set playback to device"), which is what the
// Audio to iPhone / Audio to iPad action runs.
static RCAssistantPlan * _Nullable RCTryAudioOutput(NSString *clause,
                                                    RCAssistantMemoContext *memo,
                                                    RCAssistantPolicy *policy,
                                                    NSString *deviceKind) {
    static NSRegularExpression *re = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        re = [NSRegularExpression regularExpressionWithPattern:
              @"^(?:(?:set|switch|change|move|send|route|put|push)\\s+)?(?:the\\s+)?(?:audio|sound|playback|output)(?:\\s+(?:output|playback))?\\s+(?:to|on)\\s+(.+)$"
              options:NSRegularExpressionCaseInsensitive error:nil];
    });
    NSTextCheckingResult *m = [re firstMatchInString:clause options:0 range:NSMakeRange(0, clause.length)];
    if (!m || m.numberOfRanges < 2 || [m rangeAtIndex:1].location == NSNotFound) return nil;
    NSString *dest = RCStripLeadingArticle(RCTrimmed([clause substringWithRange:[m rangeAtIndex:1]]));
    if (!dest.length) return nil;

    NSString *kind = deviceKind.length ? deviceKind : @"iPhone";
    NSString *lowerKind = [kind lowercaseString];
    NSString *lower = [dest lowercaseString];
    NSSet<NSString *> *ownSpeaker = [NSSet setWithObjects:
        @"device", @"this device", @"device speaker", @"speaker", @"speakers",
        @"built in", @"built-in", @"builtin", @"internal", @"internal speaker",
        lowerKind, [@"this " stringByAppendingString:lowerKind],
        [lowerKind stringByAppendingString:@" speaker"], nil];
    if ([ownSpeaker containsObject:lower]) {
        RCAssistantStep *step = RCStep(@"airplay_iphone", @"airplay iphone",
                                       [NSString stringWithFormat:@"Play on %@ speaker", kind], 0.96);
        return RCPlanFromStep(step, clause, [NSString stringWithFormat:@"Switched audio to %@ speaker", kind]);
    }
    return RCTryNamedDeviceList(dest, [memo airplayDevices], policy.minDeviceScore,
                                @"airplay_connect", @"airplay connect ", @"Connect AirPlay to", clause);
}

#pragma mark - Remote RC Device Targeting

static RCAssistantPlan *RCParseSingleClause(NSString *clause,
                                            RCAssistantMemoContext *memo,
                                            RCAssistantPolicy *policy);

// A clause can run on another device when it names one set up as a Remote RC Client:
// "lower the volume of ipad", "set ipad volume to 50", "pause music on desk".
// The device phrase is stripped, the rest parses as a local command, and each step
// is wrapped as "rc-run <clientId> <command>". No client match means no change:
// the clause falls through to the ordinary local parse below.

static NSSet<NSString *> *RCRemoteGenericWords(void) {
    static NSSet<NSString *> *words = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        words = [NSSet setWithObjects:@"ipad", @"iphone", @"phone", @"device", @"tablet", nil];
    });
    return words;
}

static NSString *RCRemoteStripArticle(NSString *s) {
    NSString *t = RCStripLeadingArticle(s);
    if ([t hasPrefix:@"this "]) t = RCTrimmed([t substringFromIndex:5]);
    return RCTrimmed(t);
}

static NSString *RCRemoteNormalizeName(NSString *s) {
    return RCStripPunctuationKeeping([s lowercaseString], @"");
}

// Whether the word means *this* device: "iphone"/"phone" here, "ipad" on an iPad.
// Such phrases keep their local meaning unless a client is literally named that way.
static BOOL RCRemoteIsSelfGeneric(NSString *word, NSString *deviceKind) {
    if ([deviceKind caseInsensitiveCompare:@"iPad"] == NSOrderedSame) {
        return [word isEqualToString:@"ipad"];
    }
    return [word isEqualToString:@"iphone"] || [word isEqualToString:@"phone"];
}

static BOOL RCRemoteTokensContainSequence(NSArray<NSString *> *haystack, NSArray<NSString *> *needle) {
    if (!needle.count || needle.count > haystack.count) return NO;
    for (NSUInteger i = 0; i + needle.count <= haystack.count; i++) {
        BOOL ok = YES;
        for (NSUInteger j = 0; j < needle.count; j++) {
            if (![haystack[i + j] isEqualToString:needle[j]]) { ok = NO; break; }
        }
        if (ok) return YES;
    }
    return NO;
}

static NSString *RCRemoteClientName(NSDictionary<NSString *, id> *client) {
    NSString *name = [client[@"name"] isKindOfClass:[NSString class]] ? client[@"name"] : @"";
    return name.length ? name : @"the other device";
}

// The client a device phrase names, or nil. Sets the ambiguous outs when more than
// one client matches about equally well.
static NSDictionary<NSString *, id> * _Nullable RCRemoteMatchClient(NSString *phrase,
                                                                     NSArray<NSDictionary<NSString *, id> *> *clients,
                                                                     NSString *deviceKind,
                                                                     RCAssistantPolicy *policy,
                                                                     BOOL *outAmbiguous,
                                                                     NSArray<NSString *> * _Nullable * _Nullable outAmbiguousNames) {
    if (outAmbiguous) *outAmbiguous = NO;
    if (outAmbiguousNames) *outAmbiguousNames = nil;
    NSString *p = RCRemoteNormalizeName(RCRemoteStripArticle(phrase ?: @""));
    NSArray<NSString *> *pTokens = RCTokenize(p);
    if (!p.length || !clients.count) return nil;
    BOOL selfGeneric = pTokens.count == 1 && RCRemoteIsSelfGeneric(pTokens[0], deviceKind);

    NSMutableArray<NSDictionary<NSString *, id> *> *scored = [NSMutableArray array];
    for (NSDictionary<NSString *, id> *client in clients) {
        NSString *n = RCRemoteNormalizeName(RCRemoteClientName(client));
        if (!n.length) continue;
        double score;
        if ([p isEqualToString:n]) {
            score = 1.0;
        } else {
            NSArray<NSString *> *nTokens = RCTokenize(n);
            BOOL contained = RCRemoteTokensContainSequence(nTokens, pTokens) || RCRemoteTokensContainSequence(pTokens, nTokens);
            // Single-token containment ("iphone" in "iPhone 16") is the generic-word case
            // below, not a name match: scoring it here would steal local phrases.
            if (contained && (pTokens.count > 1 || nTokens.count == 1)) {
                score = 0.95;
            } else {
                score = RCPhraseSimilarity(p, n);
            }
        }
        if (score >= policy.minDeviceScore - 0.08) {
            [scored addObject:@{@"client": client, @"name": RCRemoteClientName(client), @"score": @(score)}];
        }
    }

    NSDictionary<NSString *, id> *best = nil;
    NSArray<NSDictionary<NSString *, id> *> *alts = nil;
    BOOL amb = NO;
    RCFinishRankedMatch(scored, policy.minDeviceScore, &best, &alts, &amb);
    if (amb) {
        BOOL hasExact = NO;
        for (NSDictionary<NSString *, id> *a in alts) {
            if ([a[@"score"] doubleValue] >= 0.99) hasExact = YES;
        }
        if (!(selfGeneric && !hasExact)) {
            if (outAmbiguous) *outAmbiguous = YES;
            if (outAmbiguousNames) {
                NSMutableArray<NSString *> *names = [NSMutableArray array];
                for (NSDictionary<NSString *, id> *a in alts) [names addObject:a[@"name"]];
                *outAmbiguousNames = [names copy];
            }
            return nil;
        }
    } else if (best) {
        if (!(selfGeneric && [best[@"score"] doubleValue] < 0.99)) {
            return best[@"client"];
        }
    }

    // Generic words: "ipad" for a client with iPad in its name, else the only client set
    // up when the word means the other kind of device. Never for this device's own kind.
    if (selfGeneric) return nil;
    if (pTokens.count == 1 && [RCRemoteGenericWords() containsObject:pTokens[0]]) {
        NSString *w = pTokens[0];
        NSArray<NSString *> *related = [w isEqualToString:@"ipad"] ? @[@"ipad", @"tablet"]
            : [w isEqualToString:@"iphone"] ? @[@"iphone"]
            : [w isEqualToString:@"phone"] ? @[@"phone", @"iphone"]
            : [w isEqualToString:@"tablet"] ? @[@"tablet", @"ipad"]
            : @[@"device"];
        NSMutableArray<NSDictionary<NSString *, id> *> *cands = [NSMutableArray array];
        for (NSDictionary<NSString *, id> *client in clients) {
            NSArray<NSString *> *nTokens = RCTokenize(RCRemoteNormalizeName(RCRemoteClientName(client)));
            for (NSString *r in related) {
                if ([nTokens containsObject:r]) { [cands addObject:client]; break; }
            }
        }
        if (cands.count == 1) return cands[0];
        if (cands.count > 1) {
            if (outAmbiguous) *outAmbiguous = YES;
            if (outAmbiguousNames) {
                NSMutableArray<NSString *> *names = [NSMutableArray array];
                for (NSDictionary<NSString *, id> *c in cands) [names addObject:RCRemoteClientName(c)];
                *outAmbiguousNames = [names copy];
            }
            return nil;
        }
        if (clients.count == 1) return clients[0];
    }
    return nil;
}

// Cheap gate so ordinary commands never touch the client list: a generic device word,
// a trailing "of/on/in/for/to/from <phrase>", or a word right before volume/brightness.
static BOOL RCRemoteClauseMayNameDevice(NSString *clause) {
    NSArray<NSString *> *tokens = RCTokenize(clause);
    for (NSString *tok in tokens) {
        if ([RCRemoteGenericWords() containsObject:tok]) return YES;
    }

    static NSRegularExpression *endPrepRe = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        endPrepRe = [NSRegularExpression regularExpressionWithPattern:@"\\s(?:of|on|in|for|to|from)\\s+(?:(?:the|my|this)\\s+)?.{1,60}$"
                                                              options:NSRegularExpressionCaseInsensitive error:nil];
    });
    if ([endPrepRe firstMatchInString:clause options:0 range:NSMakeRange(0, clause.length)]) {
        // "turn on flashlight": that "on" is the verb, not a device phrase.
        BOOL verbPrepOnly = tokens.count >= 2 &&
            ([tokens[0] isEqualToString:@"turn"] || [tokens[0] isEqualToString:@"switch"]) &&
            ([tokens[1] isEqualToString:@"on"] || [tokens[1] isEqualToString:@"off"]);
        if (!verbPrepOnly) return YES;
        NSUInteger prepCount = 0;
        for (NSString *tok in tokens) {
            if ([@[@"of", @"on", @"in", @"for", @"to", @"from"] containsObject:tok]) prepCount++;
        }
        if (prepCount > 1) return YES;
    }

    NSSet<NSString *> *triggerNouns = [NSSet setWithObjects:@"volume", @"vol", @"brightness", @"screen", @"flashlight", @"sound", nil];
    NSSet<NSString *> *notDeviceWords = [NSSet setWithObjects:@"set", @"lower", @"raise", @"increase", @"decrease", @"turn", @"dim", @"brighten", @"mute", @"unmute", @"the", @"my", @"this", @"of", @"on", @"to", @"for", @"by", @"a", @"an", nil];
    for (NSUInteger i = 1; i < tokens.count; i++) {
        if ([triggerNouns containsObject:tokens[i]] && ![notDeviceWords containsObject:tokens[i - 1]]) return YES;
    }
    return NO;
}

// Candidate (device phrase, inner clause) splits, best first: trailing prepositional
// phrase, device word before a volume/brightness noun, device phrase at the start.
static NSArray<NSDictionary<NSString *, id> *> *RCRemoteDeviceCandidates(NSString *clause) {
    NSMutableArray<NSDictionary<NSString *, id> *> *out = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    void (^addCandidate)(NSString *phrase, NSString *inner) = ^(NSString *phrase, NSString *inner) {
        phrase = RCRemoteStripArticle(phrase ?: @"");
        inner = RCTrimmed(inner ?: @"");
        if (!phrase.length || !inner.length) return;
        if (RCTokenize(phrase).count > 4) return;
        NSString *key = [NSString stringWithFormat:@"%@|%@", phrase, inner];
        if ([seen containsObject:key]) return;
        [seen addObject:key];
        [out addObject:@{@"phrase": phrase, @"inner": inner}];
    };

    static NSRegularExpression *endPrepRe = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        endPrepRe = [NSRegularExpression regularExpressionWithPattern:@"^(.*)\\s+(?:of|on|in|for|to|from)\\s+(.+)$"
                                                              options:NSRegularExpressionCaseInsensitive error:nil];
    });
    NSTextCheckingResult *m = [endPrepRe firstMatchInString:clause options:0 range:NSMakeRange(0, clause.length)];
    if (m && m.numberOfRanges > 2 && [m rangeAtIndex:1].location != NSNotFound && [m rangeAtIndex:2].location != NSNotFound) {
        addCandidate([clause substringWithRange:[m rangeAtIndex:2]], [clause substringWithRange:[m rangeAtIndex:1]]);
    }

    NSArray<NSString *> *tokens = [clause componentsSeparatedByString:@" "];
    NSSet<NSString *> *triggerNouns = [NSSet setWithObjects:@"volume", @"vol", @"brightness", @"screen", @"flashlight", @"sound", @"music", @"playback", nil];
    NSSet<NSString *> *beforeNounStops = [NSSet setWithObjects:@"set", @"lower", @"raise", @"increase", @"decrease", @"turn", @"dim", @"brighten", @"mute", @"unmute", @"play", @"pause", @"lock", @"wake", @"open", @"close", @"kill", nil];
    for (NSUInteger i = 1; i < tokens.count; i++) {
        if (![triggerNouns containsObject:tokens[i]]) continue;
        // Two-word phrase first ("set bedroom ipad volume to 50"), then the single word.
        for (NSInteger len = 2; len >= 1; len--) {
            if ((NSInteger)i - len < 0) continue;
            NSRange phraseRange = NSMakeRange(i - len, len);
            if (len == 2 && [beforeNounStops containsObject:tokens[phraseRange.location]]) continue;
            if (len == 1 && [beforeNounStops containsObject:tokens[i - 1]]) continue;
            NSMutableArray<NSString *> *rest = [NSMutableArray arrayWithArray:tokens];
            [rest removeObjectsInRange:phraseRange];
            // Drop an article left behind ("set the ipad volume" -> "set volume").
            if (phraseRange.location > 0) {
                NSString *prev = rest[phraseRange.location - 1];
                if ([prev isEqualToString:@"the"] || [prev isEqualToString:@"my"] || [prev isEqualToString:@"this"]) {
                    [rest removeObjectAtIndex:phraseRange.location - 1];
                }
            }
            addCandidate(len == 1 ? tokens[i - 1] : [[tokens subarrayWithRange:phraseRange] componentsJoinedByString:@" "],
                         [rest componentsJoinedByString:@" "]);
        }
    }

    // Device phrase at the very end with no preposition: "wake ipad", "lock desk ipad".
    for (NSInteger len = 3; len >= 1; len--) {
        if ((NSInteger)tokens.count - len < 1) continue;
        NSString *phrase = [[tokens subarrayWithRange:NSMakeRange(tokens.count - len, len)] componentsJoinedByString:@" "];
        NSString *inner = [[tokens subarrayWithRange:NSMakeRange(0, tokens.count - len)] componentsJoinedByString:@" "];
        addCandidate(phrase, inner);
    }

    NSUInteger start = 0;
    if (tokens.count > 1 && [tokens[0] isEqualToString:@"on"]) start = 1;
    if (start < tokens.count && ([tokens[start] isEqualToString:@"the"] || [tokens[start] isEqualToString:@"my"] || [tokens[start] isEqualToString:@"this"])) start++;
    for (NSInteger len = 3; len >= 1; len--) {
        if (start + len >= tokens.count) continue;
        NSString *phrase = [[tokens subarrayWithRange:NSMakeRange(start, len)] componentsJoinedByString:@" "];
        NSString *inner = [[tokens subarrayWithRange:NSMakeRange(start + len, tokens.count - start - len)] componentsJoinedByString:@" "];
        addCandidate(phrase, inner);
    }

    return [out copy];
}

static RCAssistantPlan *RCRemoteWrapPlan(RCAssistantPlan *innerPlan, NSDictionary<NSString *, id> *client, NSString *normText) {
    NSString *cid = [client[@"id"] isKindOfClass:[NSString class]] ? client[@"id"] : @"";
    NSString *name = RCRemoteClientName(client);
    NSMutableArray<RCAssistantStep *> *steps = [NSMutableArray array];
    NSMutableArray<NSString *> *summaries = [NSMutableArray array];
    for (RCAssistantStep *inner in innerPlan.steps) {
        RCAssistantStep *s = RCStep(inner.intent,
                                     [NSString stringWithFormat:@"rc-run-sync %@ %@", cid, inner.command],
                                     inner.summary, inner.confidence);
        s.requiresToken = inner.requiresToken;
        s.requiresUnlockOptIn = inner.requiresUnlockOptIn;
        // rc-run answers "Executing remote RC command on ...", not the other device's
        // value, so a remote query reads as an action here; the outcome is in its log line.
        s.isQuery = NO;
        s.runsOffMainThread = YES;
        s.matchedTarget = name;
        s.summary = [NSString stringWithFormat:@"%@ on %@", inner.summary, name];
        [steps addObject:s];
        [summaries addObject:s.summary];
    }
    RCAssistantPlan *plan = [[RCAssistantPlan alloc] init];
    plan.ok = YES;
    plan.matched = YES;
    plan.code = @"ok";
    plan.normalizedText = normText;
    plan.steps = [steps copy];
    plan.spokenReply = [summaries componentsJoinedByString:@", "];
    return plan;
}

// Playback handoff intents are cross-device already: name the client with --to/--from
// instead of wrapping them in rc-run (which would hand off from the wrong device).
static RCAssistantPlan * _Nullable RCRemoteHandoffPlan(RCAssistantStep *innerStep, NSDictionary<NSString *, id> *client, NSString *normText) {
    NSString *cid = [client[@"id"] isKindOfClass:[NSString class]] ? client[@"id"] : @"";
    NSString *name = RCRemoteClientName(client);
    if ([innerStep.intent isEqualToString:@"player_transfer"]) {
        RCAssistantStep *s = RCStep(innerStep.intent, [NSString stringWithFormat:@"player transfer --to %@", cid],
                                    [NSString stringWithFormat:@"Transfer playback to %@", name], innerStep.confidence);
        s.matchedTarget = name;
        return RCPlanFromStep(s, normText, s.summary);
    }
    if ([innerStep.intent isEqualToString:@"player_pull"]) {
        RCAssistantStep *s = RCStep(innerStep.intent, [NSString stringWithFormat:@"player pull --from %@", cid],
                                    [NSString stringWithFormat:@"Pull playback from %@", name], innerStep.confidence);
        s.matchedTarget = name;
        return RCPlanFromStep(s, normText, s.summary);
    }
    if ([innerStep.intent isEqualToString:@"player_handoff"]) {
        RCAssistantStep *s = RCStep(innerStep.intent, [NSString stringWithFormat:@"player handoff --to %@", cid],
                                    [NSString stringWithFormat:@"Check playback handoff with %@", name], innerStep.confidence);
        s.isQuery = innerStep.isQuery;
        s.matchedTarget = name;
        return RCPlanFromStep(s, normText, s.summary);
    }
    return nil;
}

static RCAssistantPlan * _Nullable RCTryRemoteDevicePlan(NSString *clause,
                                                         RCAssistantMemoContext *memo,
                                                         RCAssistantPolicy *policy,
                                                         NSString * _Nullable * _Nullable outUnmatchedPhrase,
                                                         NSArray<NSString *> * _Nullable * _Nullable outClientNames,
                                                         NSString * _Nullable * _Nullable outMatchedDevice,
                                                         NSString * _Nullable * _Nullable outMatchedInner,
                                                         RCAssistantPlan * _Nullable * _Nullable outInnerFailure) {
    if (outUnmatchedPhrase) *outUnmatchedPhrase = nil;
    if (outClientNames) *outClientNames = @[];
    if (outMatchedDevice) *outMatchedDevice = nil;
    if (outMatchedInner) *outMatchedInner = nil;
    if (outInnerFailure) *outInnerFailure = nil;
    if (!RCRemoteClauseMayNameDevice(clause)) return nil;

    NSArray<NSDictionary<NSString *, id> *> *clients = [memo remoteClients];
    if (outClientNames) {
        NSMutableArray<NSString *> *names = [NSMutableArray array];
        for (NSDictionary<NSString *, id> *c in clients) [names addObject:RCRemoteClientName(c)];
        *outClientNames = [names copy];
    }

    NSArray<NSDictionary<NSString *, id> *> *candidates = RCRemoteDeviceCandidates(clause);
    if (outUnmatchedPhrase && candidates.count) *outUnmatchedPhrase = candidates[0][@"phrase"];

    for (NSDictionary<NSString *, id> *cand in candidates) {
        NSString *phrase = cand[@"phrase"];
        NSString *innerClause = RCStripTrailingFiller(RCStripLeadingPrefixes(cand[@"inner"]));
        if (!innerClause.length) continue;

        BOOL amb = NO;
        NSArray<NSString *> *ambNames = nil;
        NSDictionary<NSString *, id> *client = RCRemoteMatchClient(phrase, clients, memo.inner.deviceKind, policy, &amb, &ambNames);
        if (amb) {
            RCAssistantPlan *plan = [[RCAssistantPlan alloc] init];
            plan.ok = NO;
            plan.matched = NO;
            plan.code = @"ambiguous";
            plan.normalizedText = clause;
            NSString *msg = [NSString stringWithFormat:@"Multiple devices match \"%@\": %@", phrase, [ambNames componentsJoinedByString:@", "]];
            plan.error = msg;
            plan.spokenReply = msg;
            NSMutableArray<NSDictionary<NSString *, id> *> *alts = [NSMutableArray array];
            for (NSString *n in ambNames) [alts addObject:@{@"name": n}];
            plan.alternatives = [alts copy];
            return plan;
        }
        if (!client) continue;

        RCAssistantPlan *innerPlan = RCParseSingleClause(innerClause, memo, policy);
        if (innerPlan.ok) {
            if (innerPlan.steps.count == 1) {
                RCAssistantPlan *handoff = RCRemoteHandoffPlan(innerPlan.steps[0], client, clause);
                if (handoff) return handoff;
            }
            return RCRemoteWrapPlan(innerPlan, client, clause);
        }
        if ([innerPlan.code isEqualToString:@"unlock_disabled"] || [innerPlan.code isEqualToString:@"passcode_not_set"]) {
            // The refusal above is about *this* device's Allow Unlock setting and
            // saved passcode, neither of which governs the target. Unlocking the
            // target is its own token plus its own saved passcode's business, so
            // say "unlock saved" to it directly instead of refusing here.
            RCAssistantStep *unlockStep = RCStep(@"unlock_saved", @"unlock saved", @"Unlock", 1.0);
            RCAssistantPlan *synthetic = [[RCAssistantPlan alloc] init];
            synthetic.ok = YES;
            synthetic.matched = YES;
            synthetic.code = @"ok";
            synthetic.normalizedText = clause;
            synthetic.steps = @[unlockStep];
            return RCRemoteWrapPlan(synthetic, client, clause);
        }
        if ([innerPlan.code isEqualToString:@"blocked"]) {
            innerPlan.normalizedText = clause;
            return innerPlan;
        }
        // A set-up device was named and the rest did not parse: remember the first such
        // split, so the caller can say that instead of blaming the device's setup.
        if (outMatchedDevice && !*outMatchedDevice) {
            *outMatchedDevice = RCRemoteClientName(client);
            if (outMatchedInner) *outMatchedInner = innerClause;
            if (outInnerFailure) *outInnerFailure = innerPlan;
        }
        // no_match and friends: another candidate split may still fit, else local parsing.
    }
    return nil;
}

// Clause entry point: remote device first, then the ordinary local parse on the
// filler-stripped clause, with a helpful error when a device was named that is not
// set up and the local parse fails too (instead of a bare "Could not understand").
static RCAssistantPlan *RCParseClauseEntry(NSString *clause, RCAssistantMemoContext *memo, RCAssistantPolicy *policy) {
    NSString *clean = RCStripTrailingFillerMode(RCStripLeadingPrefixes(RCTrimmed(clause)), YES);
    // Explicit raw commands (Home Assistant, toast) run on this phone and must not be
    // mistaken for a Remote RC Client whose name appears inside an entity ID.
    RCAssistantPlan *direct = RCTryDirectCommand(clean);
    if (direct) return direct;
    NSString *unmatchedPhrase = nil;
    NSArray<NSString *> *clientNames = @[];
    NSString *matchedDevice = nil;
    NSString *matchedInner = nil;
    RCAssistantPlan *innerFailure = nil;
    RCAssistantPlan *remote = RCTryRemoteDevicePlan(clean, memo, policy, &unmatchedPhrase, &clientNames,
                                                    &matchedDevice, &matchedInner, &innerFailure);
    if (remote) return remote;

    RCAssistantPlan *local = RCParseSingleClause(RCStripTrailingFiller(clean), memo, policy);
    if (!local.ok && [local.code isEqualToString:@"no_match"] && matchedDevice.length) {
        // The device is set up; what it was asked to run is what did not parse.
        if (innerFailure && ![innerFailure.code isEqualToString:@"no_match"] && innerFailure.error.length) {
            innerFailure.normalizedText = clean;
            return innerFailure;
        }
        NSString *inner = matchedInner.length ? matchedInner : clean;
        NSString *msg = [NSString stringWithFormat:@"%@ is set up as a Remote RC Client, but \"%@\" is not a command I know.", matchedDevice, inner];
        return RCPlanError(@"no_remote_match", YES, clean, msg,
                           [NSString stringWithFormat:@"Sorry, I didn't understand \"%@\" on %@", inner, matchedDevice]);
    }
    if (!local.ok && [local.code isEqualToString:@"no_match"] && unmatchedPhrase.length) {
        BOOL otherKind = NO;
        for (NSString *tok in RCTokenize(unmatchedPhrase)) {
            if ([RCRemoteGenericWords() containsObject:tok] && !RCRemoteIsSelfGeneric(tok, memo.inner.deviceKind ?: @"iPhone")) otherKind = YES;
        }
        if (otherKind) {
            NSString *namesPart = clientNames.count ? [NSString stringWithFormat:@" Set up: %@.", [clientNames componentsJoinedByString:@", "]] : @"";
            NSString *msg = [NSString stringWithFormat:@"No Remote RC Client named \"%@\" is set up.%@ Add the other device in Settings > Integrations > Remote RC Clients, with its Web UI on.", unmatchedPhrase, namesPart];
            return RCPlanError(@"no_remote_client", YES, clean, msg, @"That device is not set up as a Remote RC Client");
        }
    }
    return local;
}

static RCAssistantPlan *RCParseSingleClause(NSString *clause,
                                            RCAssistantMemoContext *memo,
                                            RCAssistantPolicy *policy) {
    RCAssistantContext *ctx = memo.inner;
    NSString *deviceName = ctx.deviceKind.length ? ctx.deviceKind : @"iPhone";

    // 1. Custom routines
    RCAssistantPlan *routinePlan = RCTryCustomRoutines(clause, ctx, policy, clause);
    if (routinePlan) return routinePlan;

    // 1b. Exact built-in commands not covered by the natural parser (toast, Home Assistant)
    RCAssistantPlan *directPlan = RCTryDirectCommand(clause);
    if (directPlan) return directPlan;

    // 2. Unlock / Wake / Lock (MUST run before hard-block "unlock <PIN>" and generic "open <app>"!)
    NSSet<NSString *> *unlockPhrases = [NSSet setWithObjects:
        @"open iphone", @"open phone", @"open my iphone", @"open my phone",
        @"open the iphone", @"open the phone", @"open ipad", @"open my ipad",
        @"open the ipad", @"open device", @"open my device",
        @"unlock", @"unlock iphone", @"unlock phone", @"unlock my iphone",
        @"unlock my phone", @"unlock the iphone", @"unlock the phone",
        @"unlock ipad", @"unlock my ipad", @"unlock device", @"unlock screen",
        @"iphone unlock", @"phone unlock", @"ipad unlock", @"device unlock", @"screen unlock",
        @"my iphone unlock", @"my phone unlock", @"the iphone unlock", @"the phone unlock",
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
        @"turn on screen", @"turn screen on", @"screen on",
        @"iphone on", @"phone on", @"ipad on", @"device on", @"iphone wake", @"phone wake", nil];
    if ([wakePhrases containsObject:clause]) {
        RCAssistantStep *step = RCStep(@"wake_screen", @"unlock", [NSString stringWithFormat:@"Wake %@", deviceName], 0.98);
        return RCPlanFromStep(step, clause, [NSString stringWithFormat:@"Woke %@", deviceName]);
    }

    NSSet<NSString *> *lockPhrases = [NSSet setWithObjects:
        @"lock", @"lock phone", @"lock iphone", @"lock ipad",
        @"lock my phone", @"lock my iphone", @"lock the phone", @"lock the iphone",
        @"lock screen", @"lock device", @"sleep screen", @"turn off screen",
        @"turn screen off", @"screen off",
        @"iphone lock", @"phone lock", @"ipad lock", @"device lock",
        @"my iphone lock", @"my phone lock", @"the iphone lock", @"the phone lock",
        @"iphone off", @"phone off", @"ipad off", @"device off", nil];
    if ([lockPhrases containsObject:clause]) {
        RCAssistantStep *step = RCStep(@"lock_device", @"lock", [NSString stringWithFormat:@"Lock %@", deviceName], 0.99);
        return RCPlanFromStep(step, clause, [NSString stringWithFormat:@"Locked %@", deviceName]);
    }

    // Bare lock-toggle only wakes (never enters the passcode) when locked, and locks when unlocked.
    NSSet<NSString *> *toggleLockPhrases = [NSSet setWithObjects:
        @"iphone toggle", @"phone toggle", @"ipad toggle", @"device toggle",
        @"toggle iphone", @"toggle phone", @"toggle ipad", @"toggle device",
        @"toggle lock", @"lock toggle", nil];
    if ([toggleLockPhrases containsObject:clause]) {
        RCAssistantStep *step = RCStep(@"lock_toggle", @"lock-toggle", [NSString stringWithFormat:@"Toggle %@ lock", deviceName], 0.99);
        return RCPlanFromStep(step, clause, [NSString stringWithFormat:@"Toggled %@ lock", deviceName]);
    }

    if ([clause isEqualToString:@"is phone locked"] || [clause isEqualToString:@"is iphone locked"] ||
        [clause isEqualToString:@"is my phone locked"] || [clause isEqualToString:@"lock status"] ||
        [clause isEqualToString:@"is locked"]) {
        RCAssistantStep *step = RCQueryStep(@"lock_status", @"is-locked", @"Check lock status", 0.98);
        return RCPlanFromStep(step, clause, @"Checking lock status");
    }

    // "tap <text>" — and press/click/hit/push <text> button — taps the first
    // on-screen element with that visible text, via OCR screen tap. This one
    // general rule covers "tap Romain Courtois", "press cancel button" and
    // friends; there is no cancel-specific path. Coordinates keep the tap
    // block below, and known hardware button names map to their commands.
    {
        NSString *tapVerb = nil;
        NSString *rest = nil;
        for (NSString *v in @[@"tap ", @"press ", @"click ", @"hit ", @"push "]) {
            if ([clause hasPrefix:v]) {
                tapVerb = v;
                rest = RCStripLeadingArticle(RCTrimmed([clause substringFromIndex:v.length]));
                break;
            }
        }
        if (rest.length && ([tapVerb isEqualToString:@"tap "] || [rest hasSuffix:@" button"])) {
            NSArray<NSString *> *restWords = [rest componentsSeparatedByString:@" "];
            BOOL allNumeric = restWords.count > 0;
            for (NSString *w in restWords) {
                unichar c = w.length ? [w characterAtIndex:0] : 0;
                if (!((c >= '0' && c <= '9') || c == '-')) { allNumeric = NO; break; }
            }
            if (!allNumeric) {
                NSDictionary<NSString *, NSArray<NSString *> *> *tapButtons = @{
                    @"home": @[@"home", @"Go Home"], @"home button": @[@"home", @"Go Home"],
                    @"power": @[@"button power", @"Press power button"], @"side button": @[@"button power", @"Press power button"],
                    @"lock": @[@"button lock", @"Press lock button"],
                    @"siri": @[@"siri", @"Activate Siri"],
                    @"volume up": @[@"button volup", @"Press volume up button"], @"volume up button": @[@"button volup", @"Press volume up button"],
                    @"volume down": @[@"button voldown", @"Press volume down button"], @"volume down button": @[@"button voldown", @"Press volume down button"],
                    @"mute": @[@"button mute", @"Press mute button"]
                };
                NSArray<NSString *> *btn = tapButtons[rest];
                NSString *needle = rest;
                if (!btn && [needle hasSuffix:@" button"]) {
                    needle = RCTrimmed([needle substringToIndex:needle.length - 7]);
                    btn = tapButtons[needle];
                }
                if (btn) {
                    return RCPlanFromStep(RCStep(@"tap_button", btn[0], btn[1], 0.97), clause, btn[1]);
                }
                if (needle.length) {
                    NSString *escaped = [[needle stringByReplacingOccurrencesOfString:@"\\" withString:@"\\\\"]
                                         stringByReplacingOccurrencesOfString:@"\"" withString:@"\\\""];
                    return RCPlanFromStep(RCStep(@"tap_text",
                                                 [NSString stringWithFormat:@"screen tap \"%@\"", escaped],
                                                 [NSString stringWithFormat:@"Tap \"%@\"", [needle capitalizedString]], 0.95),
                                          clause, [NSString stringWithFormat:@"Tapped %@", needle]);
                }
            }
        }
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

    // 3b. Safari history clearing: "clear safari history for today" and friends.
    // Token-based, so word order and filler ("for", "from", "all") don't matter.
    // Only the four ranges the phone accepts; bare "clear safari history" means all time.
    {
        NSArray<NSString *> *sWords = [clause componentsSeparatedByString:@" "];
        BOOL sHasSafari = [sWords containsObject:@"safari"];
        BOOL sHasHistory = [sWords containsObject:@"history"];
        BOOL sHasClear = [sWords containsObject:@"clear"] || [sWords containsObject:@"erase"] ||
                         [sWords containsObject:@"delete"] || [sWords containsObject:@"wipe"] ||
                         [sWords containsObject:@"remove"];
        if (sHasSafari && sHasHistory && sHasClear) {
            NSString *range = @"all-time";
            NSString *rangeLabel = @"all time";
            if (([sWords containsObject:@"last"] && [sWords containsObject:@"hour"]) || [sWords containsObject:@"1h"]) {
                range = @"last-hour"; rangeLabel = @"last hour";
            } else if ([sWords containsObject:@"yesterday"]) {
                range = @"today-and-yesterday"; rangeLabel = @"today and yesterday";
            } else if ([sWords containsObject:@"today"]) {
                range = @"today"; rangeLabel = @"today";
            }
            RCAssistantStep *step = RCStep(@"safari_clear_history",
                                           [NSString stringWithFormat:@"safari clear-history %@", range],
                                           [NSString stringWithFormat:@"Clear Safari history (%@)", rangeLabel], 0.98);
            return RCPlanFromStep(step, clause, [NSString stringWithFormat:@"Cleared Safari history (%@)", rangeLabel]);
        }
    }

    // 4. Quick system, navigation, camera, hardware buttons, orientation, status queries
    RCAssistantStep *quickStep = RCTryQuickSystemActions(clause);
    if (quickStep) return RCPlanFromStep(quickStep, clause, quickStep.summary);

    RCAssistantStep *buttonStep = RCTryHardwareButton(clause);
    if (buttonStep) return RCPlanFromStep(buttonStep, clause, buttonStep.summary);

    RCAssistantStep *listStep = RCTryDeviceLists(clause);
    if (listStep) return RCPlanFromStep(listStep, clause, listStep.summary);

    RCAssistantStep *orientStep = RCTryOrientation(clause);
    if (orientStep) return RCPlanFromStep(orientStep, clause, orientStep.summary);

    // 5. Default music player setting, Spotify/Music extras, media play-by-name (explicit), media transport, then bare "play <name>"
    RCAssistantPlan *musicPlayerPlan = RCTryDefaultMusicPlayerSetting(clause);
    if (musicPlayerPlan) return musicPlayerPlan;

    RCAssistantPlan *spotifyMusicExtras = RCTrySpotifyMusicExtras(clause, memo);
    if (spotifyMusicExtras) return spotifyMusicExtras;

    // Per-app transport before "play <name>" so "play on spotify" plays the app's own
    // stream rather than looking for a song called "play".
    RCAssistantPlan *mixerPlaybackPlan = RCTryMixerAppPlayback(clause, memo, policy);
    if (mixerPlaybackPlan) return mixerPlaybackPlan;

    RCAssistantPlan *mediaNamePlan = RCTryMediaPlayByName(clause, memo);
    if (mediaNamePlan) return mediaNamePlan;

    RCAssistantStep *mediaStep = RCTryMedia(clause);
    if (mediaStep) return RCPlanFromStep(mediaStep, clause, mediaStep.summary);

    // Let add-on assistant phrases claim "play ..." (e.g. "play {input} on stream")
    // before the wildcard default-player fallback swallows the whole utterance.
    if ([clause hasPrefix:@"play "] && clause.length > 5) {
        RCAssistantPlan *addOnPlayPlan = RCTryAddOnAssistantPhrases(clause, memo);
        if (addOnPlayPlan) return addOnPlayPlan;
    }

    RCAssistantPlan *defaultMediaPlan = RCTryDefaultMediaPlayByName(clause, memo);
    if (defaultMediaPlan) return defaultMediaPlan;

    // 6. Single-app volume queries (Mixer) before universal question / state query resolver ("what is the volume", etc.)
    RCAssistantPlan *mixerQueryPlan = RCTryMixerAppVolumeQuery(clause, memo, policy);
    if (mixerQueryPlan) return mixerQueryPlan;

    RCAssistantStep *queryStep = RCTryUniversalStatusQuery(clause);
    if (queryStep) return RCPlanFromStep(queryStep, clause, queryStep.summary);

    // 7. Timers
    RCAssistantStep *timerStep = RCTryTimer(clause);
    if (timerStep) return RCPlanFromStep(timerStep, clause, timerStep.summary);

    // 8. AirPlay built-in speaker / disconnect shortcuts (never trigger AirPlay scan for these!)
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

    // 8b. Audio output destination ("set playback to bedroom speaker", "audio to ipad")
    RCAssistantPlan *audioOutPlan = RCTryAudioOutput(clause, memo, policy, deviceName);
    if (audioOutPlan) return audioOutPlan;

    // 9. Universal mode setter: "make/put/set/switch [the phone/screen] [in/into/to/on] <mode>"
    NSRegularExpression *modeRe = [NSRegularExpression regularExpressionWithPattern:
        @"^(?:make|put|set|switch|flip)\\s+(?:(?:the|my)\\s+)?(?:phone|iphone|ipad|device|screen|display)\\s+(?:(?:in|into|to|on)\\s+)?(.+)$"
        options:NSRegularExpressionCaseInsensitive error:nil];
    NSTextCheckingResult *modeMatch = [modeRe firstMatchInString:clause options:0 range:NSMakeRange(0, clause.length)];
    if (modeMatch && [modeMatch rangeAtIndex:1].location != NSNotFound) {
        NSString *modeArg = RCStripLeadingArticle([clause substringWithRange:[modeMatch rangeAtIndex:1]]);
        // Strip trailing " mode" for orientation words while keeping "silent mode"/"airplane mode"/"dark mode" intact
        RCAssistantStep *modeOrient = RCTryOrientation(modeArg);
        if (modeOrient) return RCPlanFromStep(modeOrient, clause, modeOrient.summary);

        if ([modeArg isEqualToString:@"silent"] || [modeArg isEqualToString:@"silent mode"]) {
            return RCPlanFromStep(RCStep(@"ringer_silent", @"ringer silent", @"Set ringer to silent", 0.96), clause, @"Set ringer to silent");
        }
        if ([modeArg isEqualToString:@"ring"] || [modeArg isEqualToString:@"ring mode"]) {
            return RCPlanFromStep(RCStep(@"ringer_ring", @"ringer ring", @"Set ringer to ring", 0.96), clause, @"Set ringer to ring");
        }
        if ([modeArg containsString:@"focus"]) {
            NSString *fq = RCStripLeadingArticle([modeArg stringByReplacingOccurrencesOfString:@" focus" withString:@""]);
            if (fq.length > 0) {
                RCAssistantPlan *fp = RCTryNamedDeviceList(fq, [memo focusModes], policy.minDeviceScore,
                                                           @"focus_set", @"focus on ", @"Turn on Focus", clause);
                if (fp) return fp;
            }
        }
        RCAssistantStep *modeToggle = RCTryToggleFeatureRegistry(RCAssistantVerbOn, modeArg);
        if (modeToggle) return RCPlanFromStep(modeToggle, clause, modeToggle.summary);
    }

    // 10. Extract universal verb/target/value
    RCAssistantVerb verb = RCAssistantVerbNone;
    NSString *target = nil;
    NSString *value = nil;
    RCExtractVerbAndTarget(clause, &verb, &target, &value);

    // 11. Auto-Lock
    RCAssistantStep *autoLockStep = RCTryAutoLock(clause, verb, target, value);
    if (autoLockStep) return RCPlanFromStep(autoLockStep, clause, autoLockStep.summary);

    // 12. Tweaks, Watch, Camera, Reachability, Haptics, NFC, Trigger stop
    RCAssistantStep *extraStep = RCTryTweaksWatchCameraControls(clause, verb, target, memo);
    if (extraStep) return RCPlanFromStep(extraStep, clause, extraStep.summary);

    // 12.5. Add-on-declared assistant phrases (built-ins above win; exact match only)
    RCAssistantPlan *addOnPhrasePlan = RCTryAddOnAssistantPhrases(clause, memo);
    if (addOnPhrasePlan) return addOnPhrasePlan;

    // 13. Flashlight
    RCAssistantStep *flashStep = RCTryFlashlight(clause, verb, target, value);
    if (flashStep) return RCPlanFromStep(flashStep, clause, flashStep.summary);

    // 13.5. Per-app volume & mute (Mixer add-on) before system volume
    RCAssistantPlan *mixerPlan = RCTryMixerAppVolume(clause, verb, target, value, memo, policy);
    if (mixerPlan) return mixerPlan;

    // 14. Volume, brightness, mute, ringer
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
        // "turn on work focus for 1 hour"
        NSString *focusQuery = target, *focusDuration = target.length ? RCFocusSplitDuration(target, &focusQuery) : nil;
        focusQuery = [focusQuery stringByReplacingOccurrencesOfString:@" focus mode" withString:@""];
        focusQuery = [focusQuery stringByReplacingOccurrencesOfString:@" focus" withString:@""];
        focusQuery = RCStripLeadingArticle(focusQuery);
        if (focusQuery.length > 0 && ![focusQuery isEqualToString:@"focus"]) {
            NSString *cmdPrefix = (verb == RCAssistantVerbToggle) ? @"focus toggle " : @"focus on ";
            NSString *verbLabel = (verb == RCAssistantVerbToggle) ? @"Toggle Focus" : @"Turn on Focus";
            RCAssistantPlan *focusPlan = RCTryNamedDeviceList(focusQuery, [memo focusModes], policy.minDeviceScore,
                                                              @"focus_set", cmdPrefix, verbLabel, clause);
            if (focusDuration && focusPlan.ok) {
                RCAssistantStep *step = focusPlan.steps.firstObject;
                step.command = [NSString stringWithFormat:@"%@ %@", step.command, focusDuration];
                step.summary = [NSString stringWithFormat:@"%@ %@", step.summary, RCFocusDurationTitle(focusDuration)];
                focusPlan.spokenReply = step.summary;
            }
            if (focusPlan) return focusPlan;
        }
    }

    // 12. Declarative toggle feature registry (LPM, DND, Wi-Fi, BT, Cellular, Airplane, Location, Rotate, Dark/Light, AssistiveTouch, ANC)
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

    // 15b. AirPlay bare device name / connect-to-device, after Bluetooth so
    // "connect airpods" stays Bluetooth without an AirPlay scan. Gated on an
    // explicit connect verb or the word "speaker" so unrelated phrases never
    // trigger an AirPlay scan. Bare names ("computer speaker", "iphone
    // computer speakers") connect too — the trigger fallback at stage 17
    // would otherwise hijack them (and may be blocked).
    {
        BOOL wantsAirplayConnect = (verb == RCAssistantVerbConnect &&
                                    ![clause containsString:@"bluetooth"] && ![clause containsString:@"bt "]);
        NSString *airQuery = nil;
        if (wantsAirplayConnect) {
            airQuery = target;
        } else if (verb == RCAssistantVerbNone && [clause containsString:@"speaker"]) {
            airQuery = clause;
            if ([airQuery hasPrefix:@"iphone "]) airQuery = [airQuery substringFromIndex:7];
            airQuery = RCStripLeadingArticle(airQuery);
        }
        if (airQuery.length) {
            RCAssistantPlan *airPlan = RCTryNamedDeviceList(airQuery, [memo airplayDevices], policy.minDeviceScore,
                                                            @"airplay_connect", @"airplay connect ", @"Connect AirPlay to", clause);
            if (!airPlan && [airQuery hasSuffix:@"speakers"]) {
                NSString *singular = [airQuery substringToIndex:airQuery.length - 1];
                airPlan = RCTryNamedDeviceList(singular, [memo airplayDevices], policy.minDeviceScore,
                                               @"airplay_connect", @"airplay connect ", @"Connect AirPlay to", clause);
            }
            if (airPlan) return airPlan;
        }
    }

    // 16. Apps & Web Clips (fuzzy)
    RCAssistantPlan *appPlan = RCTryAppCommand(verb, target, memo, policy, clause);
    if (appPlan) return appPlan;

    // 17. High-confidence Trigger fallback (only if user didn't start with an app/device verb)
    if (verb == RCAssistantVerbNone || verb == RCAssistantVerbOn || verb == RCAssistantVerbOpen) {
        NSString *fallbackQuery = (verb == RCAssistantVerbNone) ? clause : target;
        RCAssistantPlan *trigPlan = RCTryTriggerMatch(fallbackQuery, policy.minTriggerScore, memo, clause);
        if (trigPlan) {
            // A blocked trigger must not hide an installed app the user named (for example "youtube").
            if (verb == RCAssistantVerbNone && [trigPlan.code isEqualToString:@"blocked"]) {
                RCAssistantPlan *bareAppPlan = RCTryBareAppOpen(clause, memo, policy);
                if (bareAppPlan) return bareAppPlan;
            }
            return trigPlan;
        }
    }

    // 18. Exact bare app / web clip open fallback (e.g. "spotify", "yt", "podcast this")
    if (verb == RCAssistantVerbNone) {
        RCAssistantPlan *bareAppPlan = RCTryBareAppOpen(clause, memo, policy);
        if (bareAppPlan) return bareAppPlan;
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
    // Keep device suffixes ("on the ipad") in this copy so a clause can name another
    // device; RCParseClauseEntry strips them again on the local path.
    NSString *norm = RCAssistantNormalizeUtteranceMode(utterance, YES);

    if (!norm.length) {
        return RCPlanError(@"empty", NO, @"", @"Empty command", @"I didn't hear a command");
    }

    RCAssistantMemoContext *memo = [[RCAssistantMemoContext alloc] init];
    memo.inner = ctx;

    // 1. Always check if the whole utterance matches a custom routine first.
    RCAssistantPlan *fullRoutine = RCTryCustomRoutines(norm, ctx, pol, norm);
    if (fullRoutine) return fullRoutine;

    // 2. Explicit delimiters (";", "and then", "then")
    NSArray<NSString *> *explicitClauses = RCSplitExplicitClauses(norm);
    if (explicitClauses.count > 1) {
        NSMutableArray<RCAssistantPlan *> *subPlans = [NSMutableArray array];
        NSUInteger limit = MIN(pol.maxSteps, explicitClauses.count);
        for (NSUInteger i = 0; i < limit; i++) {
            [subPlans addObject:RCParseClauseEntry(explicitClauses[i], memo, pol)];
        }
        return RCFinalizeMultiStepPlan(subPlans, norm, pol);
    }

    // 3. Soft split on " and " only when not inside a compound timer duration and both halves resolve cleanly.
    NSRange andRange = [norm rangeOfString:@" and "];
    if (andRange.location != NSNotFound && !RCIsDurationAndPhrase(norm, andRange)) {
        NSString *left = RCTrimmed([norm substringToIndex:andRange.location]);
        NSString *right = RCTrimmed([norm substringFromIndex:andRange.location + andRange.length]);
        if (left.length > 0 && right.length > 0) {
            RCAssistantPlan *leftPlan = RCParseClauseEntry(left, memo, pol);
            RCAssistantPlan *rightPlan = RCParseClauseEntry(right, memo, pol);
            // If either half hit a hard safety block or both succeeded (or one is unlock_disabled/passcode_not_set), treat as compound.
            BOOL leftActionable = leftPlan.ok || [leftPlan.code isEqualToString:@"unlock_disabled"] ||
                                  [leftPlan.code isEqualToString:@"passcode_not_set"] || [leftPlan.code isEqualToString:@"blocked"] ||
                                  [leftPlan.code isEqualToString:@"remote_unsupported"];
            BOOL rightActionable = rightPlan.ok || [rightPlan.code isEqualToString:@"unlock_disabled"] ||
                                   [rightPlan.code isEqualToString:@"passcode_not_set"] || [rightPlan.code isEqualToString:@"blocked"] ||
                                   [rightPlan.code isEqualToString:@"remote_unsupported"];
            if (leftActionable && rightActionable) {
                return RCFinalizeMultiStepPlan(@[leftPlan, rightPlan], norm, pol);
            }
        }
    }

    // 4. Single clause
    RCAssistantPlan *single = RCParseClauseEntry(norm, memo, pol);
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
            @"mute ", @"unmute ",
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
            NSString *tail = RCTrimmed([norm substringFromIndex:earliestLoc + 1]);
            if (tail.length > 0 && ![tail isEqualToString:norm]) {
                RCAssistantPlan *anchored = RCParseClauseEntry(tail, memo, pol);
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
