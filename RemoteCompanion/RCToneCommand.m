#import "RCToneCommand.h"
#import "RCDocumentsPaths.h"

static NSString *RCToneTrim(NSString *text) {
    if (![text isKindOfClass:[NSString class]]) return @"";
    return [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

static NSInteger RCToneClampVolume(NSInteger v) {
    if (v < 0) return 0;
    if (v > 100) return 100;
    return v;
}

static NSArray<NSString *> *RCToneTokenize(NSString *input) {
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

static BOOL RCToneExtractPayload(NSString *command, NSString **payloadOut) {
    if (payloadOut) *payloadOut = nil;
    if (![command isKindOfClass:[NSString class]]) return NO;

    NSString *trimmed = RCToneTrim(command);
    NSString *lower = [trimmed lowercaseString];
    if ([lower isEqualToString:@"tone"]) {
        if (payloadOut) *payloadOut = @"";
        return YES;
    }
    if ([lower hasPrefix:@"tone "]) {
        if (payloadOut) *payloadOut = RCToneTrim([trimmed substringFromIndex:5]);
        return YES;
    }
    return NO;
}

static NSSet<NSString *> *RCToneSupportedExtensions(void) {
    static NSSet<NSString *> *exts = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        exts = [NSSet setWithObjects:@"m4r", @"caf", @"mp3", @"wav", @"m4a", @"aiff", @"aif", nil];
    });
    return exts;
}

@implementation RCToneCommand

+ (BOOL)isToneCommand:(NSString *)command {
    return RCToneExtractPayload(command, NULL);
}

+ (instancetype)stopCommand {
    RCToneCommand *cmd = [[self alloc] init];
    cmd.isStop = YES;
    cmd.volume = 100;
    return cmd;
}

+ (instancetype)commandWithString:(NSString *)command {
    NSString *payload = nil;
    if (!RCToneExtractPayload(command, &payload)) return nil;
    if (payload.length == 0) {
        return [[self alloc] initWithPath:nil name:nil volume:100 repeat:NO ignoreSilent:NO];
    }

    NSString *lowerPayload = [payload lowercaseString];
    if ([lowerPayload isEqualToString:@"stop"]) {
        return [self stopCommand];
    }
    if ([lowerPayload isEqualToString:@"list"]) {
        return nil;
    }

    NSString *rest = payload;
    if ([lowerPayload isEqualToString:@"play"]) {
        return [[self alloc] initWithPath:nil name:nil volume:100 repeat:NO ignoreSilent:NO];
    } else if ([lowerPayload hasPrefix:@"play "]) {
        rest = RCToneTrim([payload substringFromIndex:5]);
    }

    if ([rest hasPrefix:@"{"]) {
        NSData *data = [rest dataUsingEncoding:NSUTF8StringEncoding];
        id parsed = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        if ([parsed isKindOfClass:[NSDictionary class]]) {
            NSDictionary *dict = (NSDictionary *)parsed;
            NSString *path = [dict[@"path"] isKindOfClass:[NSString class]] ? RCToneTrim(dict[@"path"]) : nil;
            NSString *name = [dict[@"name"] isKindOfClass:[NSString class]] ? RCToneTrim(dict[@"name"]) : nil;
            NSInteger volume = [dict[@"volume"] isKindOfClass:[NSNumber class]] ? [dict[@"volume"] integerValue] : 100;
            BOOL repeat = [dict[@"repeat"] boolValue];
            BOOL ignoreSilent = [dict[@"ignoreSilent"] boolValue];
            return [[self alloc] initWithPath:path.length ? path : nil
                                         name:name.length ? name : nil
                                       volume:volume
                                       repeat:repeat
                                 ignoreSilent:ignoreSilent];
        }
    }

    NSArray<NSString *> *tokens = RCToneTokenize(rest);
    if (tokens.count == 0) {
        return [[self alloc] initWithPath:nil name:nil volume:100 repeat:NO ignoreSilent:NO];
    }

    NSMutableArray<NSString *> *positional = [NSMutableArray array];
    NSInteger volume = 100;
    BOOL repeat = NO;
    BOOL ignoreSilent = NO;

    for (NSUInteger i = 0; i < tokens.count; i++) {
        NSString *tok = tokens[i];
        NSString *low = [tok lowercaseString];
        if (([low isEqualToString:@"--volume"] || [low isEqualToString:@"-v"]) && i + 1 < tokens.count) {
            volume = [tokens[++i] integerValue];
        } else if ([low hasPrefix:@"--volume="]) {
            volume = [[tok substringFromIndex:9] integerValue];
        } else if ([low isEqualToString:@"--repeat"] || [low isEqualToString:@"--loop"] || [low isEqualToString:@"-r"]) {
            repeat = YES;
        } else if ([low isEqualToString:@"--ignore-silent"] || [low isEqualToString:@"--alarm"] || [low isEqualToString:@"-s"]) {
            ignoreSilent = YES;
        } else {
            [positional addObject:tok];
        }
    }

    NSString *target = RCToneTrim([positional componentsJoinedByString:@" "]);
    NSString *path = nil;
    NSString *name = nil;
    if (target.length > 0) {
        if ([target hasPrefix:@"/"] || [target containsString:@"/"]) {
            path = target;
            name = [self displayNameForTonePath:target];
        } else {
            name = target;
            path = [self resolveTonePath:target];
        }
    }

    return [[self alloc] initWithPath:path name:name volume:volume repeat:repeat ignoreSilent:ignoreSilent];
}

- (instancetype)initWithPath:(NSString *)path
                        name:(NSString *)name
                      volume:(NSInteger)volume
                      repeat:(BOOL)repeat
                ignoreSilent:(BOOL)ignoreSilent {
    self = [super init];
    if (self) {
        NSString *cleanPath = RCToneTrim(path ?: @"");
        NSString *cleanName = RCToneTrim(name ?: @"");
        _path = cleanPath.length > 0 ? cleanPath : nil;
        if (cleanName.length > 0) {
            _name = cleanName;
        } else if (_path.length > 0) {
            _name = [RCToneCommand displayNameForTonePath:_path];
        } else {
            _name = nil;
        }
        _volume = RCToneClampVolume(volume);
        _repeat = repeat;
        _ignoreSilent = ignoreSilent;
        _isStop = NO;
    }
    return self;
}

- (NSString *)string {
    if (self.isStop) return @"tone stop";
    NSMutableDictionary *dict = [NSMutableDictionary dictionary];
    if (self.path.length > 0) dict[@"path"] = self.path;
    if (self.name.length > 0) dict[@"name"] = self.name;
    dict[@"volume"] = @(RCToneClampVolume(self.volume));
    dict[@"repeat"] = @(self.repeat);
    dict[@"ignoreSilent"] = @(self.ignoreSilent);

    NSData *json = [NSJSONSerialization dataWithJSONObject:dict
                                                   options:NSJSONWritingSortedKeys | NSJSONWritingWithoutEscapingSlashes
                                                     error:nil];
    NSString *jsonStr = json ? [[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding] : @"{}";
    return [@"tone play " stringByAppendingString:jsonStr ?: @"{}"];
}

- (NSString *)displayName {
    if (self.name.length > 0) return self.name;
    if (self.path.length > 0) return [RCToneCommand displayNameForTonePath:self.path];
    return @"";
}

#pragma mark - Tone Catalog

+ (NSString *)customTonesDirectory {
    return RCDocsWritePath(@"rc_tones");
}

+ (NSString *)displayNameForTonePath:(NSString *)path {
    NSString *file = [path lastPathComponent];
    NSString *base = [file stringByDeletingPathExtension];
    if (base.length == 0) base = file;
    base = [base stringByReplacingOccurrencesOfString:@"_" withString:@" "];
    base = [base stringByReplacingOccurrencesOfString:@"-" withString:@" "];
    return RCToneTrim(base);
}

+ (NSArray<NSDictionary<NSString *, NSString *> *> *)availableTones {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSSet<NSString *> *exts = RCToneSupportedExtensions();
    NSArray<NSDictionary *> *sources = @[
        @{ @"category": @"Custom", @"dirs": @[
            [self customTonesDirectory],
            @"/var/mobile/Media/iTunes_Control/Ringtones",
            @"/var/jb/Library/Ringtones"
        ]},
        @{ @"category": @"Ringtones", @"dirs": @[
            @"/Library/Ringtones"
        ]},
        @{ @"category": @"Alert Tones", @"dirs": @[
            @"/System/Library/Audio/UISounds/New",
            @"/System/Library/Audio/UISounds/Modern",
            @"/System/Library/Audio/UISounds"
        ]},
    ];

    NSMutableArray<NSDictionary<NSString *, NSString *> *> *all = [NSMutableArray array];
    NSMutableSet<NSString *> *seenPaths = [NSMutableSet set];

    for (NSDictionary *source in sources) {
        NSString *category = source[@"category"];
        NSMutableArray<NSDictionary<NSString *, NSString *> *> *bucket = [NSMutableArray array];

        for (NSString *dir in source[@"dirs"]) {
            BOOL isDir = NO;
            if (![fm fileExistsAtPath:dir isDirectory:&isDir] || !isDir) continue;
            NSArray<NSString *> *items = [fm contentsOfDirectoryAtPath:dir error:nil];
            for (NSString *item in items) {
                if ([item hasPrefix:@"."]) continue;
                NSString *ext = [[item pathExtension] lowercaseString];
                if (![exts containsObject:ext]) continue;
                NSString *fullPath = [dir stringByAppendingPathComponent:item];
                BOOL entryIsDir = NO;
                if (![fm fileExistsAtPath:fullPath isDirectory:&entryIsDir] || entryIsDir) continue;
                NSString *key = [fullPath lowercaseString];
                if ([seenPaths containsObject:key]) continue;
                [seenPaths addObject:key];
                NSString *display = [self displayNameForTonePath:fullPath];
                if (display.length == 0) continue;
                [bucket addObject:@{
                    @"name": display,
                    @"path": fullPath,
                    @"category": category
                }];
            }
        }

        [bucket sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
            return [a[@"name"] localizedCaseInsensitiveCompare:b[@"name"]];
        }];
        [all addObjectsFromArray:bucket];
    }

    return [all copy];
}

+ (NSString *)resolveTonePath:(NSString *)nameOrPath {
    NSString *query = RCToneTrim(nameOrPath ?: @"");
    if (query.length == 0) return nil;

    NSFileManager *fm = [NSFileManager defaultManager];
    BOOL isDir = NO;
    NSString *legacyTonesDir = RCDocsLegacyPath(@"rc_tones");
    NSString *legacyTonesPrefix = [legacyTonesDir stringByAppendingString:@"/"];
    if ([query hasPrefix:legacyTonesPrefix]) {
        NSString *relativePath = [query substringFromIndex:legacyTonesPrefix.length];
        NSString *newTonesDir = [RCDocsPath(@"rc_tones") stringByStandardizingPath];
        NSString *newPath = [[newTonesDir stringByAppendingPathComponent:relativePath] stringByStandardizingPath];
        if ([newPath hasPrefix:[newTonesDir stringByAppendingString:@"/"]] &&
            [fm fileExistsAtPath:newPath isDirectory:&isDir] && !isDir) return newPath;
    }
    if ([query hasPrefix:@"/"] && [fm fileExistsAtPath:query isDirectory:&isDir] && !isDir) {
        return query;
    }

    NSString *expanded = [query stringByExpandingTildeInPath];
    if ([fm fileExistsAtPath:expanded isDirectory:&isDir] && !isDir) {
        return expanded;
    }

    NSString *qLower = [query lowercaseString];
    NSString *qBaseLower = [[query stringByDeletingPathExtension] lowercaseString];
    NSArray<NSDictionary<NSString *, NSString *> *> *tones = [self availableTones];

    // Exact match on display name or filename first
    for (NSDictionary *entry in tones) {
        NSString *path = entry[@"path"];
        NSString *name = [entry[@"name"] lowercaseString];
        NSString *file = [[path lastPathComponent] lowercaseString];
        NSString *fileNoExt = [[file stringByDeletingPathExtension] lowercaseString];
        if ([name isEqualToString:qLower] || [file isEqualToString:qLower] || [fileNoExt isEqualToString:qBaseLower]) {
            return path;
        }
    }

    // Fallback: partial case-insensitive match
    for (NSDictionary *entry in tones) {
        NSString *name = [entry[@"name"] lowercaseString];
        if ([name containsString:qLower]) {
            return entry[@"path"];
        }
    }

    return nil;
}

#pragma mark - Display

- (NSString *)actionTitle {
    return self.isStop ? @"Stop Tone" : @"Play Tone";
}

- (NSString *)actionAccentText {
    if (self.isStop) return nil;
    NSString *dn = [self displayName];
    return dn.length > 0 ? dn : @"Choose Tone";
}

- (NSString *)actionDetailText {
    if (self.isStop) return nil;
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    if (self.volume != 100) {
        [parts addObject:[NSString stringWithFormat:@"Volume %ld%%", (long)RCToneClampVolume(self.volume)]];
    }
    if (self.repeat) {
        [parts addObject:@"Loop"];
    }
    if (self.ignoreSilent) {
        [parts addObject:@"Ignores Silent"];
    }
    return parts.count > 0 ? [parts componentsJoinedByString:@" · "] : nil;
}

- (NSString *)singleLineSummary {
    if (self.isStop) return @"Stop Tone";
    NSString *dn = [self displayName];
    if (dn.length == 0) return @"Play Tone";
    return [NSString stringWithFormat:@"Play Tone (%@)", dn];
}

- (NSString *)bannerSubtitle {
    if (self.isStop) return @"Stopped";
    NSString *dn = [self displayName];
    return dn.length > 0 ? dn : nil;
}

@end
