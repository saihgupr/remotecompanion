#import "RCTriggerCatalog.h"
#import "RCWidgetStore.h"
#import "RCWidgetLookViewController.h"
#import "RCWidgetShowViewController.h"
#import "RCConfigManager.h"
#import "RCDocumentsPaths.h"
#import "RCScreenActions.h"
#import "RCHTTPAction.h"
#import "RCDevAnnotateAction.h"
#import "RCNotifyCommand.h"
#import "RCClearNotificationsCommand.h"
#import "RCToneCommand.h"
#import "RCAppNotificationsCommand.h"
#import "RCHapticPattern.h"
#import "RCTimerCommand.h"
#import "RCFocusDuration.h"
#import "RCSettingsPages.h"
#import "RCGesturesViewController.h"
#import <sys/sysctl.h>
#import "RCAddOnCatalog.h"
#import <LocalAuthentication/LocalAuthentication.h>
#import <objc/message.h>
#import <notify.h>
#import "RCServerClient.h"
#include <fcntl.h>
#include <unistd.h>
#include <errno.h>
#include <sys/stat.h>
#include <math.h>

static NSDictionary *RCNativeQuickShortcutRequest(NSString *command) {
    if (![command hasPrefix:@"quickactions run "] || command.length > 32785) return nil;
    NSData *data = [[NSData alloc] initWithBase64EncodedString:[command substringFromIndex:17] options:0];
    id value = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    return [value isKindOfClass:NSDictionary.class] ? value : nil;
}

#define kConfigPath RCDocsReadPath(@"rc_triggers.plist")
#define kConfigChangedNotification "com.pizzaman.rc.configchanged"

NSString *const RCConfigChangedNotification = @"RCConfigChangedNotification";

@interface RCConfigManager ()
@property (nonatomic, strong) NSMutableDictionary *config;
// notificationActionEntries, kept until the config is next loaded or saved
@property (nonatomic, copy) NSArray<NSDictionary *> *notificationEntriesCache;
// The config file as this app last read or wrote it. The tweak writes the same file for the
// CLI, the Web UI and trigger runs; comparing the file's time against this tells those
// changes apart from this app's own save.
@property (nonatomic, assign) struct timespec lastConfigFileStamp;
@property (nonatomic, assign) BOOL hasConfigFileStamp;
@end

static BOOL RCConfigFileStamp(NSString *path, struct timespec *stamp) {
    struct stat st;
    if (stat(path.fileSystemRepresentation, &st) != 0) return NO;
    *stamp = st.st_mtimespec;
    return YES;
}

// JSON null is not a plist value, so a hand-edited file with nulls would fail to
// save. Drop them instead of refusing the whole import.
static void RCRemoveNulls(id object) {
    if ([object isKindOfClass:[NSMutableDictionary class]]) {
        NSMutableDictionary *dict = object;
        for (id key in [dict allKeys]) {
            id value = dict[key];
            if (value == [NSNull null]) [dict removeObjectForKey:key];
            else RCRemoveNulls(value);
        }
    } else if ([object isKindOfClass:[NSMutableArray class]]) {
        NSMutableArray *array = object;
        for (NSInteger i = (NSInteger)array.count - 1; i >= 0; i--) {
            id value = array[(NSUInteger)i];
            if (value == [NSNull null]) [array removeObjectAtIndex:(NSUInteger)i];
            else RCRemoveNulls(value);
        }
    }
}

@implementation RCConfigManager

+ (instancetype)sharedManager {
    static RCConfigManager *instance;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[RCConfigManager alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        [self loadConfig];
        
        [[NSNotificationCenter defaultCenter] addObserver:self 
                                                 selector:@selector(handleAppDidBecomeActive:) 
                                                     name:UIApplicationDidBecomeActiveNotification 
                                                   object:nil];

        // The tweak saves the same config for the CLI, the Web UI and trigger runs. Reload when
        // that copy changes, so an open screen (and the next save from this app) uses the new
        // value instead of writing the old one back.
        static int configChangedToken;
        if (notify_register_dispatch(kConfigChangedNotification, &configChangedToken,
                                     dispatch_get_main_queue(), ^(int token) {
            [[RCConfigManager sharedManager] configChangedOutsideApp];
        }) != NOTIFY_STATUS_OK) {
            NSLog(@"[RCConfigManager] Could not watch for config changes from the tweak");
        }
    }
    return self;
}

- (void)handleAppDidBecomeActive:(NSNotification *)note {
    [self loadConfig];
    [[NSNotificationCenter defaultCenter] postNotificationName:RCConfigChangedNotification object:nil];
}

// A change from the tweak (CLI, Web UI, a trigger) posts the config notification too. Only
// reload when the file is newer than this app's own last read or save, or the app would reload
// after every switch it saves itself.
- (void)configChangedOutsideApp {
    struct timespec stamp;
    if (!RCConfigFileStamp(kConfigPath, &stamp)) return;
    if (self.hasConfigFileStamp &&
        stamp.tv_sec == self.lastConfigFileStamp.tv_sec &&
        stamp.tv_nsec == self.lastConfigFileStamp.tv_nsec) {
        return;
    }
    NSLog(@"[RCConfigManager] Config changed outside the app, reloading");
    [self loadConfig];
    [[NSNotificationCenter defaultCenter] postNotificationName:RCConfigChangedNotification object:nil];
}

#pragma mark - Saved unlock passcode

static BOOL g_unlockPasscodeSaved = YES;

+ (BOOL)unlockPasscodeSaved {
    return g_unlockPasscodeSaved;
}

+ (void)saveUnlockPasscode:(NSString *)passcode completion:(void (^)(NSString *error))completion {
    NSString *command = [@"unlock-passcode set " stringByAppendingString:passcode ?: @""];
    [[RCServerClient sharedClient] executeCommand:command completion:^(NSString *output, NSError *error) {
        NSString *reply = [output stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if ([reply isEqualToString:@"saved"]) {
            g_unlockPasscodeSaved = YES;
            if (completion) completion(nil);
            return;
        }
        NSString *message = error.localizedDescription;
        if (!message && [reply hasPrefix:@"Error: "]) message = [reply substringFromIndex:7];
        if (!message.length) message = @"The tweak didn't answer. Is RemoteCompanion installed and SpringBoard resprung?";
        if (completion) completion(message);
    }];
}

+ (void)checkUnlockPasscodeSaved:(void (^)(BOOL saved))completion {
    [[RCServerClient sharedClient] executeCommand:@"unlock-passcode" completion:^(NSString *output, NSError *error) {
        NSString *reply = [output stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        // No answer (tweak not running) leaves what was known
        if ([reply isEqualToString:@"set"]) g_unlockPasscodeSaved = YES;
        else if ([reply isEqualToString:@"not set"]) g_unlockPasscodeSaved = NO;
        if (completion) completion([reply isEqualToString:@"set"]);
    }];
}

+ (void)forgetUnlockPasscode:(void (^)(NSString *error))completion {
    [[RCServerClient sharedClient] executeCommand:@"unlock-passcode forget" completion:^(NSString *output, NSError *error) {
        NSString *reply = [output stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if ([reply isEqualToString:@"forgotten"]) {
            g_unlockPasscodeSaved = NO;
            if (completion) completion(nil);
            return;
        }
        if (completion) completion(error.localizedDescription ?: @"The tweak didn't answer. Is RemoteCompanion installed and SpringBoard resprung?");
    }];
}

+ (BOOL)commandUnlocksWithPasscode:(NSString *)command {
    if ([self plainPasscodeInCommand:command base:NULL]) return YES;
    NSString *trimmed = [[command stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString];
    BOOL usesSaved = [trimmed isEqualToString:@"unlock saved"] || [trimmed isEqualToString:@"lock-toggle saved"] || [trimmed isEqualToString:@"lock toggle saved"];
    return usesSaved && g_unlockPasscodeSaved;
}

+ (NSString *)plainPasscodeInCommand:(NSString *)command base:(NSString **)base {
    if (![command isKindOfClass:[NSString class]]) return nil;
    NSString *trimmed = [command stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *found = nil;
    NSUInteger length = 0;
    if ([trimmed hasPrefix:@"lock-toggle "] || [trimmed hasPrefix:@"lock toggle "]) {
        found = @"lock-toggle";
        length = 12;
    } else if ([trimmed hasPrefix:@"unlock "]) {
        found = @"unlock";
        length = 7;
    }
    if (!found) return nil;
    NSString *pin = [[trimmed substringFromIndex:length] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!pin.length || [pin isEqualToString:@"saved"]) return nil;
    if (base) *base = found;
    return pin;
}

// Each plain-text passcode in object (or, given replacePin, object with the actions holding
// that passcode changed to "unlock saved" / "lock-toggle saved"; *changed set when any were)
static id RCLockTogglePasscodeWalk(id object, NSMutableSet *pins, NSString *replacePin, BOOL *changed) {
    if ([object isKindOfClass:[NSString class]]) {
        NSString *base = nil;
        NSString *pin = [RCConfigManager plainPasscodeInCommand:object base:&base];
        if (!pin) return object;
        [pins addObject:pin];
        if (!replacePin || ![pin isEqualToString:replacePin]) return object;
        if (changed) *changed = YES;
        return [base stringByAppendingString:@" saved"];
    }
    if ([object isKindOfClass:[NSDictionary class]]) {
        NSMutableDictionary *copy = replacePin ? [NSMutableDictionary dictionary] : nil;
        [(NSDictionary *)object enumerateKeysAndObjectsUsingBlock:^(id key, id value, BOOL *stop) {
            id walked = RCLockTogglePasscodeWalk(value, pins, replacePin, changed);
            if (copy) copy[key] = walked;
        }];
        return copy ?: object;
    }
    if ([object isKindOfClass:[NSArray class]]) {
        NSMutableArray *copy = replacePin ? [NSMutableArray array] : nil;
        for (id value in (NSArray *)object) {
            id walked = RCLockTogglePasscodeWalk(value, pins, replacePin, changed);
            if (copy) [copy addObject:walked];
        }
        return copy ?: object;
    }
    return object;
}

// Older versions kept the passcode in plain text in the action. It's moved to the
// Keychain once, when there's one passcode (with more, each is left as it is).
- (void)movePlainPasscodesToKeychain {
    static BOOL moving;
    if (moving) return;
    static dispatch_once_t checked;
    dispatch_once(&checked, ^{ [RCConfigManager checkUnlockPasscodeSaved:nil]; });
    NSMutableSet *pins = [NSMutableSet set];
    RCLockTogglePasscodeWalk(_config, pins, nil, NULL);
    if (pins.count != 1) {
        if (pins.count > 1) NSLog(@"[RCConfigManager] Unlock actions hold different passcodes; leaving them in place");
        return;
    }
    moving = YES;
    NSString *pin = pins.anyObject;
    [RCConfigManager saveUnlockPasscode:pin completion:^(NSString *error) {
        moving = NO;
        if (error) {
            NSLog(@"[RCConfigManager] Passcode not moved to the Keychain: %@", error);
            return;
        }
        BOOL anyChanged = NO;
        for (NSString *key in [self->_config allKeys]) {
            BOOL changed = NO;
            id walked = RCLockTogglePasscodeWalk(self->_config[key], [NSMutableSet set], pin, &changed);
            if (changed) {
                self->_config[key] = walked;
                anyChanged = YES;
            }
        }
        if (!anyChanged) return;
        [self saveConfig];
        NSLog(@"[RCConfigManager] Passcode moved to the Keychain");
    }];
}

- (void)loadConfig {
    self.notificationEntriesCache = nil;
    NSDictionary *saved = nil;
    
    // 1. Try the active shared path first (persists across reinstalls)
    NSString *sharedConfigPath = RCDocsReadPath(@"rc_triggers.plist");
    saved = [NSDictionary dictionaryWithContentsOfFile:sharedConfigPath];
    if (saved) {
        NSLog(@"[RCConfigManager] Loaded from shared path: %@", sharedConfigPath);
        struct timespec stamp;
        if (RCConfigFileStamp(sharedConfigPath, &stamp)) {
            self.lastConfigFileStamp = stamp;
            self.hasConfigFileStamp = YES;
        }
    } else {
        // 2. Try app Documents (container)
        NSString *appDocsPath = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES) firstObject];
        NSString *appConfigPath = [appDocsPath stringByAppendingPathComponent:@"rc_triggers.plist"];
        saved = [NSDictionary dictionaryWithContentsOfFile:appConfigPath];
        if (saved) {
            NSLog(@"[RCConfigManager] Loaded from app Documents: %@", appConfigPath);
        } else {
            NSLog(@"[RCConfigManager] No config file found at %@ or %@", sharedConfigPath, appConfigPath);
        }
    }
    
    if (saved) {
        _config = [saved mutableCopy];
        
        // Ensure triggers dict exists and is mutable
        if (!_config[@"triggers"]) {
            _config[@"triggers"] = [NSMutableDictionary dictionary];
        } else if (![_config[@"triggers"] isKindOfClass:[NSMutableDictionary class]]) {
            _config[@"triggers"] = [_config[@"triggers"] mutableCopy];
        }

        if (!_config[@"notificationTriggers"]) {
            _config[@"notificationTriggers"] = [NSMutableArray array];
        } else if (![_config[@"notificationTriggers"] isKindOfClass:[NSMutableArray class]]) {
            _config[@"notificationTriggers"] = [_config[@"notificationTriggers"] mutableCopy];
        }

        if (!_config[@"sshHosts"]) {
            _config[@"sshHosts"] = [NSMutableArray array];
        } else if (![_config[@"sshHosts"] isKindOfClass:[NSMutableArray class]]) {
            _config[@"sshHosts"] = [_config[@"sshHosts"] mutableCopy];
        }

        if (!_config[@"rcClients"]) {
            _config[@"rcClients"] = [NSMutableArray array];
        } else if (![_config[@"rcClients"] isKindOfClass:[NSMutableArray class]]) {
            _config[@"rcClients"] = [_config[@"rcClients"] mutableCopy];
        }
        
        // 4.5: a trigger appears in the app only once it has been added. Older versions
        // filled in every built-in trigger as an empty, disabled entry (and could leave
        // favorites behind), so drop those. An entry with actions, switched on, or added
        // from the New Trigger screen (its "added" marker) is kept.
        NSMutableDictionary *triggers = _config[@"triggers"];
        NSMutableArray *favorites = [_config[@"favoriteTriggers"] mutableCopy] ?: [NSMutableArray array];
        BOOL needsSave = NO;
        for (NSString *key in [[self class] builtInTriggerKeys]) {
            NSDictionary *trigger = triggers[key];
            if (![trigger isKindOfClass:[NSDictionary class]]) continue;
            BOOL kept = [trigger[@"actions"] count] > 0 || [trigger[@"enabled"] boolValue] || [trigger[@"added"] boolValue];
            if (!kept) {
                [triggers removeObjectForKey:key];
                needsSave = YES;
            } else if (![trigger[@"added"] boolValue]) {
                // Mark a trigger that was already set up as added on purpose, so it
                // stays on the list even if its actions are later removed
                NSMutableDictionary *marked = [trigger mutableCopy];
                marked[@"added"] = @YES;
                triggers[key] = marked;
                needsSave = YES;
            }
        }
        // A favorite whose trigger is gone (deleted, or one of the empty entries above)
        // would stay in Favorites under its raw key
        NSMutableArray *leftFavorites = [NSMutableArray array];
        for (NSString *key in favorites) {
            if (triggers[key]) [leftFavorites addObject:key];
        }
        if (![leftFavorites isEqualToArray:favorites]) {
            _config[@"favoriteTriggers"] = leftFavorites;
            needsSave = YES;
        }

        // Cleanup deprecated watch triggers
        if (triggers[@"watch_near"]) { [triggers removeObjectForKey:@"watch_near"]; needsSave = YES; }
        if (triggers[@"watch_far"]) { [triggers removeObjectForKey:@"watch_far"]; needsSave = YES; }

        if (needsSave) {
            [self saveConfig];
        }
        [self movePlainPasscodesToKeychain];
        
        // Auto-add tcpEnabled if missing
        if (_config[@"tcpEnabled"] == nil) {
            _config[@"tcpEnabled"] = @YES;
            [self saveConfig];
        }
        
        // Auto-add nfcEnabled if missing
        if (_config[@"nfcEnabled"] == nil) {
            _config[@"nfcEnabled"] = @YES;
            [self saveConfig];
        }

        // Auto-add rootEnabled if missing
        if (_config[@"rootEnabled"] == nil) {
            _config[@"rootEnabled"] = @YES;
            [self saveConfig];
        }

        // Auto-add hapticsEnabled
        if (_config[@"hapticsEnabled"] == nil) {
            _config[@"hapticsEnabled"] = @YES;
            [self saveConfig];
        }

        // Auto-add webUIEnabled (default to NO for new users/upgrades for security)
        if (_config[@"webUIEnabled"] == nil) {
            _config[@"webUIEnabled"] = @NO;
            [self saveConfig];
        }

        // Auto-add freezeListsDuringGestures (default to YES for upgrades)
        if (_config[@"freezeListsDuringGestures"] == nil) {
            _config[@"freezeListsDuringGestures"] = @YES;
            [self saveConfig];
        }

        // Auto-add allowDirectRootHelper (default to NO: only SpringBoard may run root shell commands)
        if (_config[@"allowDirectRootHelper"] == nil) {
            _config[@"allowDirectRootHelper"] = @NO;
            [self saveConfig];
        }

        // Auto-add onlyUnlockOutOfPocket (default to NO: unlocking works wherever the phone is)
        if (_config[@"onlyUnlockOutOfPocket"] == nil) {
            _config[@"onlyUnlockOutOfPocket"] = @NO;
            [self saveConfig];
        }

        // Auto-add powerClicksWithScreenOff (default to NO: waking stays instant)
        if (_config[@"powerClicksWithScreenOff"] == nil) {
            _config[@"powerClicksWithScreenOff"] = @NO;
            [self saveConfig];
        }
        // Auto-add developerMode (default to NO: developer actions hidden until enabled)
        if (_config[@"developerMode"] == nil) {
            _config[@"developerMode"] = @NO;
            [self saveConfig];
        }

        // Auto-add disableWakeOnPower (default to NO: iOS wakes the screen on power changes as usual)
        if (_config[@"disableWakeOnPower"] == nil) {
            _config[@"disableWakeOnPower"] = @NO;
            [self saveConfig];
        }

        // Auto-add disablePowerConnectedHaptics (default to NO: iOS plays power-connected feedback as usual)
        if (_config[@"disablePowerConnectedHaptics"] == nil) {
            _config[@"disablePowerConnectedHaptics"] = @NO;
            [self saveConfig];
        }

        // Auto-add disableUnlockedNotificationVibration (default to NO: iOS vibrates for notifications as usual)
        if (_config[@"disableUnlockedNotificationVibration"] == nil) {
            _config[@"disableUnlockedNotificationVibration"] = @NO;
            [self saveConfig];
        }

        // Auto-add sendNotificationsToWatchWhenUnlocked (default to NO: iOS only alerts Watch while locked)
        if (_config[@"sendNotificationsToWatchWhenUnlocked"] == nil) {
            _config[@"sendNotificationsToWatchWhenUnlocked"] = @NO;
            [self saveConfig];
        }

        // Auto-add keepAudioPlayingWhenLocked (default to NO: video apps pause on lock as usual)
        if (_config[@"keepAudioPlayingWhenLocked"] == nil) {
            _config[@"keepAudioPlayingWhenLocked"] = @NO;
            [self saveConfig];
        }

        // Auto-add hideAssistiveTouchButton (default to NO: the floating button shows as usual)
        if (_config[@"hideAssistiveTouchButton"] == nil) {
            _config[@"hideAssistiveTouchButton"] = @NO;
            [self saveConfig];
        }

        // Auto-add hideMultitaskingButton (default to NO: the ••• button shows as usual)
        if (_config[@"hideMultitaskingButton"] == nil) {
            _config[@"hideMultitaskingButton"] = @NO;
            [self saveConfig];
        }

        // Auto-add hideWatchAirplaneAlerts (default to NO: the Watch Airplane Mode alert shows as usual)
        if (_config[@"hideWatchAirplaneAlerts"] == nil) {
            _config[@"hideWatchAirplaneAlerts"] = @NO;
            [self saveConfig];
        }

    } else {
        // Default config: no triggers until one is added from the New Trigger screen
        NSLog(@"[RCConfigManager] Using default config");
        _config = [@{
            @"masterEnabled": @YES,
            @"tcpEnabled": @YES,
            @"webUIEnabled": @NO,
            @"freezeListsDuringGestures": @YES,
            @"allowDirectRootHelper": @NO,
            @"onlyUnlockOutOfPocket": @NO,
            @"powerClicksWithScreenOff": @NO,
            @"developerMode": @NO,
            @"disableWakeOnPower": @NO,
            @"disablePowerConnectedHaptics": @NO,
            @"disableUnlockedNotificationVibration": @NO,
            @"sendNotificationsToWatchWhenUnlocked": @NO,
            @"keepAudioPlayingWhenLocked": @NO,
            @"hideAssistiveTouchButton": @NO,
            @"removeControlCenterTopGap": @NO,
            @"hideMultitaskingButton": @NO,
            @"hideWatchAirplaneAlerts": @NO,
            @"nfcEnabled": @YES,
            @"rootEnabled": @YES,
            @"sshHosts": [NSMutableArray array],
            @"rcClients": [NSMutableArray array],
            @"triggers": [NSMutableDictionary dictionary]
        } mutableCopy];
    }
}

+ (NSArray<NSString *> *)multiFingerTriggerKeys {
    return RCMultiFingerAllKeys();
}

// Every trigger the app can add that is not made for a tag, network, device, app,
// notification, time or topic. Older versions listed these all the time; now one only
// appears once it has been added.
+ (NSArray<NSString *> *)builtInTriggerKeys {
    return RCTriggerBuiltInKeys();
}

- (BOOL)masterEnabled {
    return [_config[@"masterEnabled"] boolValue];
}

- (void)setMasterEnabled:(BOOL)masterEnabled {
    _config[@"masterEnabled"] = @(masterEnabled);
    [self saveConfig];
}

- (BOOL)tcpEnabled {
    // Default to YES for backward compatibility with existing configs
    if (!_config[@"tcpEnabled"]) {
        return YES;
    }
    return [_config[@"tcpEnabled"] boolValue];
}

- (void)setTcpEnabled:(BOOL)tcpEnabled {
    _config[@"tcpEnabled"] = @(tcpEnabled);
    [self saveConfig];
}

- (BOOL)webUIEnabled {
    if (!_config[@"webUIEnabled"]) {
        return NO;
    }
    return [_config[@"webUIEnabled"] boolValue];
}

- (void)setWebUIEnabled:(BOOL)webUIEnabled {
    _config[@"webUIEnabled"] = @(webUIEnabled);
    [self saveConfig];
}

- (BOOL)audiostreamAutoStart {
    return [_config[@"audiostreamAutoStart"] boolValue];
}

- (void)setAudiostreamAutoStart:(BOOL)audiostreamAutoStart {
    _config[@"audiostreamAutoStart"] = @(audiostreamAutoStart);
    [self saveConfig];
}

- (NSString *)webUIAccess {
    NSString *access = _config[@"webUIAccess"];
    return [access isKindOfClass:[NSString class]] && ([access isEqualToString:@"networks"] || [access isEqualToString:@"local"]) ? access : @"any";
}

- (void)setWebUIAccess:(NSString *)access {
    if ([access isEqualToString:@"networks"] || [access isEqualToString:@"local"]) _config[@"webUIAccess"] = access;
    else [_config removeObjectForKey:@"webUIAccess"];
    [self saveConfig];
}

- (NSArray<NSString *> *)webUINetworks {
    NSArray *networks = _config[@"webUINetworks"];
    return [networks isKindOfClass:[NSArray class]] ? networks : @[];
}

- (void)setWebUINetworks:(NSArray<NSString *> *)networks {
    if (networks.count) _config[@"webUINetworks"] = [networks copy];
    else [_config removeObjectForKey:@"webUINetworks"];
    [self saveConfig];
}

- (NSString *)webUIApiToken {
    NSString *token = _config[@"webUIApiToken"];
    return [token isKindOfClass:[NSString class]] ? token : @"";
}

- (void)setWebUIApiToken:(NSString *)token {
    if (token && [token isKindOfClass:[NSString class]]) {
        NSString *trimmed = [token stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (trimmed.length > 0) {
            _config[@"webUIApiToken"] = trimmed;
        } else {
            [_config removeObjectForKey:@"webUIApiToken"];
        }
    } else {
        [_config removeObjectForKey:@"webUIApiToken"];
    }
    [self saveConfig];
}

- (NSString *)assistantDefaultMusicPlayer {
    NSString *raw = _config[@"assistantDefaultMusicPlayer"];
    if (![raw isKindOfClass:[NSString class]]) return @"auto";
    NSString *low = [[raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString];
    if ([low isEqualToString:@"spotify"] || [low isEqualToString:@"music"]) return low;
    return @"auto";
}

- (void)setAssistantDefaultMusicPlayer:(NSString *)player {
    NSString *low = [player isKindOfClass:[NSString class]]
        ? [[player stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString]
        : @"auto";
    if ([low isEqualToString:@"spotify"] || [low isEqualToString:@"music"]) {
        _config[@"assistantDefaultMusicPlayer"] = low;
    } else {
        [_config removeObjectForKey:@"assistantDefaultMusicPlayer"];
    }
    [self saveConfig];
}

- (BOOL)assistantAllowUnlock {
    return [_config[@"assistantAllowUnlock"] boolValue];
}

- (void)setAssistantAllowUnlock:(BOOL)assistantAllowUnlock {
    _config[@"assistantAllowUnlock"] = @(assistantAllowUnlock);
    [self saveConfig];
}

- (NSDictionary<NSString *, NSString *> *)assistantRoutines {
    NSDictionary *routines = _config[@"assistantRoutines"];
    return [routines isKindOfClass:[NSDictionary class]] ? [routines copy] : @{};
}

- (NSDictionary<NSString *, id> *)widgetsConfig {
    return [RCWidgetStore normalizedWidgetsConfig:_config[@"widgets"]];
}

- (void)setWidgetsConfig:(NSDictionary<NSString *, id> *)widgetsConfig {
    _config[@"widgets"] = [RCWidgetStore normalizedWidgetsConfig:widgetsConfig];
    [self saveConfig];
}

- (NSString *)generateRandomApiToken {
    uint8_t randomBytes[16];
    arc4random_buf(randomBytes, sizeof(randomBytes));
    NSMutableString *token = [NSMutableString stringWithCapacity:sizeof(randomBytes) * 2];
    for (NSUInteger i = 0; i < sizeof(randomBytes); i++) {
        [token appendFormat:@"%02x", randomBytes[i]];
    }
    return [token copy];
}

- (BOOL)freezeListsDuringGestures {
    if (!_config[@"freezeListsDuringGestures"]) {
        return YES;
    }
    return [_config[@"freezeListsDuringGestures"] boolValue];
}

- (void)setFreezeListsDuringGestures:(BOOL)freezeListsDuringGestures {
    _config[@"freezeListsDuringGestures"] = @(freezeListsDuringGestures);
    [self saveConfig];
}

- (NSString *)logLevel {
    NSString *level = _config[@"logLevel"];
    return [@[@"off", @"minimal", @"full"] containsObject:level] ? level : @"minimal";
}

- (void)setLogLevel:(NSString *)logLevel {
    _config[@"logLevel"] = logLevel;
    [self saveConfig];
}

- (BOOL)isSettingLocked:(NSString *)key {
    id list = _config[@"lockedSettings"];
    return key.length && [list isKindOfClass:[NSArray class]] && [list containsObject:key];
}

- (void)setSetting:(NSString *)key locked:(BOOL)locked {
    if (!key.length) return;
    id list = _config[@"lockedSettings"];
    NSMutableArray *keys = [list isKindOfClass:[NSArray class]] ? [list mutableCopy] : [NSMutableArray array];
    [keys removeObject:key];
    if (locked) [keys addObject:key];
    if (keys.count) _config[@"lockedSettings"] = keys;
    else [_config removeObjectForKey:@"lockedSettings"];
    [self saveConfig];
}

- (double)swipeSettingForKey:(NSString *)key defaultValue:(double)defaultValue {
    id value = _config[key];
    if (![value isKindOfClass:[NSNumber class]]) return defaultValue;
    double number = [value doubleValue];
    return (number >= 0 && number <= 400) ? number : defaultValue;
}

- (void)setSwipeSetting:(double)value forKey:(NSString *)key defaultValue:(double)defaultValue {
    if (fabs(value - defaultValue) < 0.5) [_config removeObjectForKey:key];
    else _config[key] = @(value);
    [self saveConfig];
}

- (double)volumeSequenceWindow {
    id value = _config[@"volumeSequenceWindow"];
    double window = [value isKindOfClass:[NSNumber class]] ? [value doubleValue] : 0.38;
    return MIN(MAX(window, 0.15), 0.8);
}

- (void)setVolumeSequenceWindow:(double)volumeSequenceWindow {
    _config[@"volumeSequenceWindow"] = @(volumeSequenceWindow);
    [self saveConfig];
}

- (double)powerClickWindow {
    id value = _config[@"powerClickWindow"];
    double window = [value isKindOfClass:[NSNumber class]] ? [value doubleValue] : 0.4;
    return MIN(MAX(window, 0.10), 0.8);
}

- (void)setPowerClickWindow:(double)powerClickWindow {
    _config[@"powerClickWindow"] = @(powerClickWindow);
    [self saveConfig];
}

- (BOOL)powerClicksWithScreenOff {
    return [_config[@"powerClicksWithScreenOff"] boolValue];
}

- (void)setPowerClicksWithScreenOff:(BOOL)powerClicksWithScreenOff {
    _config[@"powerClicksWithScreenOff"] = @(powerClicksWithScreenOff);
    [self saveConfig];
}

// A saved number, kept inside its range
- (double)timingForKey:(NSString *)key fallback:(double)fallback min:(double)min max:(double)max {
    id value = _config[key];
    double seconds = [value isKindOfClass:[NSNumber class]] ? [value doubleValue] : fallback;
    return MIN(MAX(seconds, min), max);
}

- (double)homeClickWindow { return [self timingForKey:@"homeClickWindow" fallback:0.35 min:0.25 max:0.8]; }
- (void)setHomeClickWindow:(double)seconds { _config[@"homeClickWindow"] = @(seconds); [self saveConfig]; }
- (double)volumeHoldTime { return [self timingForKey:@"volumeHoldTime" fallback:0.35 min:0.2 max:0.8]; }
- (void)setVolumeHoldTime:(double)seconds { _config[@"volumeHoldTime"] = @(seconds); [self saveConfig]; }
- (double)powerHoldTime { return [self timingForKey:@"powerHoldTime" fallback:0.5 min:0.3 max:0.75]; }
- (void)setPowerHoldTime:(double)seconds { _config[@"powerHoldTime"] = @(seconds); [self saveConfig]; }
- (double)touchIdHoldTime { return [self timingForKey:@"touchIdHoldTime" fallback:0.35 min:0.2 max:0.8]; }
- (void)setTouchIdHoldTime:(double)seconds { _config[@"touchIdHoldTime"] = @(seconds); [self saveConfig]; }
- (double)statusBarHoldTime { return [self timingForKey:@"statusBarHoldTime" fallback:0.3 min:0.2 max:0.8]; }
- (void)setStatusBarHoldTime:(double)seconds { _config[@"statusBarHoldTime"] = @(seconds); [self saveConfig]; }
- (double)statusBarDoubleTapWindow { return [self timingForKey:@"statusBarDoubleTapWindow" fallback:0.35 min:0.2 max:0.8]; }
- (void)setStatusBarDoubleTapWindow:(double)seconds { _config[@"statusBarDoubleTapWindow"] = @(seconds); [self saveConfig]; }

- (NSArray<NSDictionary *> *)bannerActions {
    id list = _config[@"bannerActions"];
    return [list isKindOfClass:[NSArray class]] ? list : @[];
}

- (void)setBannerActions:(NSArray<NSDictionary *> *)bannerActions {
    _config[@"bannerActions"] = bannerActions ?: @[];
    [self saveConfig];
}

- (NSArray<NSString *> *)bannerOptOut {
    id list = _config[@"bannerOptOut"];
    return [list isKindOfClass:[NSArray class]] ? list : @[];
}

- (NSDictionary<NSString *, NSDictionary *> *)bannerTexts {
    id texts = _config[@"bannerTexts"];
    return [texts isKindOfClass:[NSDictionary class]] ? texts : @{};
}

- (void)setBannerTexts:(NSDictionary<NSString *, NSDictionary *> *)bannerTexts {
    _config[@"bannerTexts"] = bannerTexts ?: @{};
    [self saveConfig];
}

- (void)setBannerOptOut:(NSArray<NSString *> *)bannerOptOut {
    _config[@"bannerOptOut"] = bannerOptOut ?: @[];
    [self saveConfig];
}

- (void)setNfcEnabled:(BOOL)nfcEnabled {
    _config[@"nfcEnabled"] = @(nfcEnabled);
    if (!nfcEnabled) {
        [self stopBackgroundNFC];
    }
    [self saveConfig];
}

- (BOOL)rootEnabled {
    return [_config[@"rootEnabled"] boolValue];
}

- (void)setRootEnabled:(BOOL)rootEnabled {
    _config[@"rootEnabled"] = @(rootEnabled);
    [self saveConfig];
}

- (BOOL)allowDirectRootHelper {
    return [_config[@"allowDirectRootHelper"] boolValue];
}

- (void)setAllowDirectRootHelper:(BOOL)allowDirectRootHelper {
    _config[@"allowDirectRootHelper"] = @(allowDirectRootHelper);
    [self saveConfig];
}

- (BOOL)developerMode {
    return [_config[@"developerMode"] boolValue];
}

- (void)setDeveloperMode:(BOOL)developerMode {
    _config[@"developerMode"] = @(developerMode);
    [self saveConfig];
}

- (BOOL)onlyUnlockOutOfPocket {
    return [_config[@"onlyUnlockOutOfPocket"] boolValue];
}

- (void)setOnlyUnlockOutOfPocket:(BOOL)onlyUnlockOutOfPocket {
    _config[@"onlyUnlockOutOfPocket"] = @(onlyUnlockOutOfPocket);
    [self saveConfig];
}

- (BOOL)disableWakeOnPower {
    return [_config[@"disableWakeOnPower"] boolValue];
}

- (void)setDisableWakeOnPower:(BOOL)disableWakeOnPower {
    _config[@"disableWakeOnPower"] = @(disableWakeOnPower);
    [self saveConfig];
}

- (BOOL)disablePowerConnectedHaptics {
    return [_config[@"disablePowerConnectedHaptics"] boolValue];
}

- (void)setDisablePowerConnectedHaptics:(BOOL)disablePowerConnectedHaptics {
    _config[@"disablePowerConnectedHaptics"] = @(disablePowerConnectedHaptics);
    [self saveConfig];
}

- (BOOL)disableUnlockedNotificationVibration {
    return [_config[@"disableUnlockedNotificationVibration"] boolValue];
}

- (void)setDisableUnlockedNotificationVibration:(BOOL)disableUnlockedNotificationVibration {
    _config[@"disableUnlockedNotificationVibration"] = @(disableUnlockedNotificationVibration);
    [self saveConfig];
}

- (BOOL)sendNotificationsToWatchWhenUnlocked {
    return [_config[@"sendNotificationsToWatchWhenUnlocked"] boolValue];
}

- (void)setSendNotificationsToWatchWhenUnlocked:(BOOL)sendNotificationsToWatchWhenUnlocked {
    _config[@"sendNotificationsToWatchWhenUnlocked"] = @(sendNotificationsToWatchWhenUnlocked);
    [self saveConfig];
}

- (BOOL)keepAudioPlayingWhenLocked {
    return [_config[@"keepAudioPlayingWhenLocked"] boolValue];
}

- (void)setKeepAudioPlayingWhenLocked:(BOOL)keepAudioPlayingWhenLocked {
    _config[@"keepAudioPlayingWhenLocked"] = @(keepAudioPlayingWhenLocked);
    [self saveConfig];
}

- (BOOL)hideAssistiveTouchButton {
    return [_config[@"hideAssistiveTouchButton"] boolValue];
}

- (void)setHideAssistiveTouchButton:(BOOL)hideAssistiveTouchButton {
    _config[@"hideAssistiveTouchButton"] = @(hideAssistiveTouchButton);
    [self saveConfig];
}

- (BOOL)removeControlCenterTopGap {
    return [_config[@"removeControlCenterTopGap"] boolValue];
}

- (void)setRemoveControlCenterTopGap:(BOOL)removeControlCenterTopGap {
    _config[@"removeControlCenterTopGap"] = @(removeControlCenterTopGap);
    [self saveConfig];
}

- (BOOL)hideMultitaskingButton {
    return [_config[@"hideMultitaskingButton"] boolValue];
}

- (void)setHideMultitaskingButton:(BOOL)hideMultitaskingButton {
    _config[@"hideMultitaskingButton"] = @(hideMultitaskingButton);
    [self saveConfig];
}

- (BOOL)hideWatchAirplaneAlerts {
    return [_config[@"hideWatchAirplaneAlerts"] boolValue];
}

- (void)setHideWatchAirplaneAlerts:(BOOL)hideWatchAirplaneAlerts {
    _config[@"hideWatchAirplaneAlerts"] = @(hideWatchAirplaneAlerts);
    [self saveConfig];
}

- (BOOL)nfcEnabled {
    // Default to YES if missing
    if (!_config[@"nfcEnabled"]) {
        return YES;
    }
    return [_config[@"nfcEnabled"] boolValue];
}

- (NSInteger)runHistoryCount {
    id count = _config[@"runHistoryCount"];
    return count ? [count integerValue] : 10;
}

- (void)setRunHistoryCount:(NSInteger)count {
    _config[@"runHistoryCount"] = @(MAX(0, MIN(100, count)));
    [self saveConfig];
}

- (BOOL)nfcBackgroundReading {
    return [RCConfigManager nfcBackgroundReadingSupported] && [_config[@"nfcBackgroundReading"] boolValue];
}

- (void)setNfcBackgroundReading:(BOOL)on {
    _config[@"nfcBackgroundReading"] = @(on);
    [self saveConfig];
}

// iPhone XS and later (iPhone11,x and up) read NFC tags in the background
+ (BOOL)nfcBackgroundReadingSupported {
    static int supported = -1;
    if (supported < 0) {
        char model[64] = {0};
        size_t size = sizeof(model);
        int major = 0;
        if (sysctlbyname("hw.machine", model, &size, NULL, 0) == 0 && strncmp(model, "iPhone", 6) == 0) major = atoi(model + 6);
        supported = major >= 11;
    }
    return supported;
}

- (double)nfcScreenOffSeconds {
    id value = _config[@"nfcScreenOffSeconds"];
    double seconds = [value isKindOfClass:[NSNumber class]] ? [value doubleValue] : 120.0;
    return MIN(MAX(seconds, 0.0), 3600.0);
}

- (void)setNfcScreenOffSeconds:(double)seconds {
    _config[@"nfcScreenOffSeconds"] = @(seconds);
    [self saveConfig];
}

- (BOOL)toastsWakeScreen {
    return [_config[@"toastsWakeScreen"] boolValue];
}

- (void)setToastsWakeScreen:(BOOL)toastsWakeScreen {
    _config[@"toastsWakeScreen"] = @(toastsWakeScreen);
    [self saveConfig];
}

- (BOOL)bannersWaitForScreenOn {
    if (!_config[@"bannersWaitForScreenOn"]) {
        return YES;
    }
    return [_config[@"bannersWaitForScreenOn"] boolValue];
}

- (void)setBannersWaitForScreenOn:(BOOL)bannersWaitForScreenOn {
    _config[@"bannersWaitForScreenOn"] = @(bannersWaitForScreenOn);
    [self saveConfig];
}

- (BOOL)hapticsEnabled {
    // Default to YES if missing
    if (!_config[@"hapticsEnabled"]) {
        return YES;
    }
    return [_config[@"hapticsEnabled"] boolValue];
}

- (void)setHapticsEnabled:(BOOL)hapticsEnabled {
    _config[@"hapticsEnabled"] = @(hapticsEnabled);
    [self saveConfig];
}

- (BOOL)haEnabled {
    return [_config[@"haEnabled"] boolValue];
}

- (void)setHaEnabled:(BOOL)haEnabled {
    _config[@"haEnabled"] = @(haEnabled);
    [self saveConfig];
}

- (NSString *)haUrl {
    return _config[@"haUrl"] ?: @"";
}

- (void)setHaUrl:(NSString *)haUrl {
    _config[@"haUrl"] = haUrl ?: @"";
    [self saveConfig];
}

- (NSString *)haToken {
    return _config[@"haToken"] ?: @"";
}

- (void)setHaToken:(NSString *)haToken {
    _config[@"haToken"] = haToken ?: @"";
    [self saveConfig];
}

- (BOOL)kmEnabled {
    return [_config[@"kmEnabled"] boolValue];
}

- (void)setKmEnabled:(BOOL)kmEnabled {
    _config[@"kmEnabled"] = @(kmEnabled);
    [self saveConfig];
}

- (NSString *)kmUrl {
    return _config[@"kmUrl"] ?: @"";
}

- (void)setKmUrl:(NSString *)kmUrl {
    _config[@"kmUrl"] = kmUrl ?: @"";
    [self saveConfig];
}

- (NSString *)kmUser {
    return _config[@"kmUser"] ?: @"";
}

- (void)setKmUser:(NSString *)kmUser {
    _config[@"kmUser"] = kmUser ?: @"";
    [self saveConfig];
}

- (NSString *)kmPassword {
    return _config[@"kmPassword"] ?: @"";
}

- (void)setKmPassword:(NSString *)kmPassword {
    _config[@"kmPassword"] = kmPassword ?: @"";
    [self saveConfig];
}

- (BOOL)mqttEnabled {
    return [_config[@"mqttEnabled"] boolValue];
}

- (void)setMqttEnabled:(BOOL)mqttEnabled {
    _config[@"mqttEnabled"] = @(mqttEnabled);
    [self saveConfig];
}

- (NSString *)mqttHost {
    return _config[@"mqttHost"] ?: @"192.168.1.50";
}

- (void)setMqttHost:(NSString *)mqttHost {
    _config[@"mqttHost"] = mqttHost ?: @"192.168.1.50";
    [self saveConfig];
}

- (NSInteger)mqttPort {
    if (_config[@"mqttPort"] == nil) return 1883;
    return [_config[@"mqttPort"] integerValue];
}

- (void)setMqttPort:(NSInteger)mqttPort {
    _config[@"mqttPort"] = @(mqttPort > 0 ? mqttPort : 1883);
    [self saveConfig];
}

- (NSString *)mqttUser {
    return _config[@"mqttUser"] ?: @"";
}

- (void)setMqttUser:(NSString *)mqttUser {
    _config[@"mqttUser"] = mqttUser ?: @"";
    [self saveConfig];
}

- (NSString *)mqttPassword {
    return _config[@"mqttPassword"] ?: @"";
}

- (void)setMqttPassword:(NSString *)mqttPassword {
    _config[@"mqttPassword"] = mqttPassword ?: @"";
    [self saveConfig];
}

- (NSString *)mqttClientId {
    return _config[@"mqttClientId"] ?: @"RemoteCompanion";
}

- (void)setMqttClientId:(NSString *)mqttClientId {
    _config[@"mqttClientId"] = mqttClientId ?: @"RemoteCompanion";
    [self saveConfig];
}

- (NSString *)mqttTopicPrefix {
    return _config[@"mqttTopicPrefix"] ?: @"remotecompanion";
}

- (void)setMqttTopicPrefix:(NSString *)mqttTopicPrefix {
    _config[@"mqttTopicPrefix"] = mqttTopicPrefix ?: @"remotecompanion";
    [self saveConfig];
}

- (NSArray<NSDictionary *> *)sshHosts {
    NSArray *hosts = _config[@"sshHosts"];
    if (![hosts isKindOfClass:[NSArray class]]) {
        return @[];
    }
    return hosts;
}

- (void)setSshHosts:(NSArray<NSDictionary *> *)hosts {
    _config[@"sshHosts"] = [hosts mutableCopy] ?: [NSMutableArray array];
    [self saveConfig];
}

- (void)addOrUpdateSSHHost:(NSDictionary *)host {
    if (!host || !host[@"id"]) return;
    NSMutableArray *hosts = [self.sshHosts mutableCopy];
    NSUInteger foundIdx = NSNotFound;
    for (NSUInteger i = 0; i < hosts.count; i++) {
        if ([hosts[i][@"id"] isEqualToString:host[@"id"]]) {
            foundIdx = i;
            break;
        }
    }
    if (foundIdx != NSNotFound) {
        hosts[foundIdx] = host;
    } else {
        [hosts addObject:host];
    }
    self.sshHosts = hosts;
}

- (void)deleteSSHHostWithId:(NSString *)hostId {
    if (!hostId) return;
    NSMutableArray *hosts = [self.sshHosts mutableCopy];
    for (NSInteger i = (NSInteger)hosts.count - 1; i >= 0; i--) {
        if ([hosts[i][@"id"] isEqualToString:hostId]) {
            [hosts removeObjectAtIndex:i];
        }
    }
    self.sshHosts = hosts;
}

- (NSDictionary *)sshHostForId:(NSString *)hostId {
    if (!hostId) return nil;
    for (NSDictionary *h in self.sshHosts) {
        if ([h[@"id"] isEqualToString:hostId]) {
            return h;
        }
    }
    return nil;
}

- (NSArray<NSDictionary *> *)rcClients {
    NSArray *clients = _config[@"rcClients"];
    if (![clients isKindOfClass:[NSArray class]]) {
        return @[];
    }
    return clients;
}

- (void)setRcClients:(NSArray<NSDictionary *> *)clients {
    _config[@"rcClients"] = [clients mutableCopy] ?: [NSMutableArray array];
    [self saveConfig];
}

- (void)addOrUpdateRCClient:(NSDictionary *)client {
    if (!client || !client[@"id"]) return;
    NSMutableArray *clients = [self.rcClients mutableCopy];
    NSUInteger foundIdx = NSNotFound;
    for (NSUInteger i = 0; i < clients.count; i++) {
        if ([clients[i][@"id"] isEqualToString:client[@"id"]]) {
            foundIdx = i;
            break;
        }
    }
    if (foundIdx != NSNotFound) {
        clients[foundIdx] = client;
    } else {
        [clients addObject:client];
    }
    self.rcClients = clients;
}

- (void)deleteRCClientWithId:(NSString *)clientId {
    if (!clientId) return;
    NSMutableArray *clients = [self.rcClients mutableCopy];
    for (NSInteger i = (NSInteger)clients.count - 1; i >= 0; i--) {
        if ([clients[i][@"id"] isEqualToString:clientId]) {
            [clients removeObjectAtIndex:i];
        }
    }
    self.rcClients = clients;
}

- (NSDictionary *)rcClientForId:(NSString *)clientId {
    if (!clientId) return nil;
    for (NSDictionary *c in self.rcClients) {
        if ([c[@"id"] isEqualToString:clientId]) {
            return c;
        }
    }
    return nil;
}

- (NSDictionary *)triggerDataForKey:(NSString *)triggerKey {
    return _config[@"triggers"][triggerKey];
}

- (void)updateTrigger:(NSString *)triggerKey withData:(NSDictionary *)data {
    NSMutableDictionary *triggers = _config[@"triggers"];
    triggers[triggerKey] = [data mutableCopy];
    [self saveConfig];
}

- (BOOL)isWidgetAction:(NSString *)triggerKey {
    NSDictionary *trigger = _config[@"triggers"][triggerKey ?: @""];
    return [trigger isKindOfClass:[NSDictionary class]] && [trigger[@"widgetAction"] respondsToSelector:@selector(boolValue)] && [trigger[@"widgetAction"] boolValue];
}

- (void)removeUnusedWidgetActions {
    NSMutableSet *used = [NSMutableSet set];
    for (NSDictionary *slot in [RCWidgetStore normalizedWidgetsConfig:_config[@"widgets"]][@"slots"]) {
        for (NSDictionary *button in slot[@"buttons"]) [used addObject:button[@"targetRef"]];
    }
    for (NSString *key in [_config[@"triggers"] allKeys]) {
        if ([self isWidgetAction:key] && ![used containsObject:key]) [self removeTrigger:key];
    }
}

- (void)removeTrigger:(NSString *)triggerKey {
    NSMutableDictionary *triggers = _config[@"triggers"];
    NSMutableArray<NSString *> *keysToRemove = [NSMutableArray arrayWithObject:triggerKey ?: @""];
    if ([triggerKey hasPrefix:@"trigger_cc_button_"] && ![triggerKey hasPrefix:@"trigger_cc_button_hold_"]) {
        NSString *holdKey = [@"trigger_cc_button_hold_" stringByAppendingString:[triggerKey substringFromIndex:18]];
        if (triggers[holdKey]) [keysToRemove addObject:holdKey];
    }
    for (NSString *key in keysToRemove) {
        if (triggers[key]) {
            [triggers removeObjectForKey:key];
        }
    }
    // A deleted favorite would stay in Favorites under its raw key
    NSArray *favorites = _config[@"favoriteTriggers"];
    NSMutableArray *left = nil;
    for (NSString *key in keysToRemove) {
        if ([favorites containsObject:key]) {
            if (!left) left = [favorites mutableCopy];
            [left removeObject:key];
        }
    }
    if (left) {
        _config[@"favoriteTriggers"] = left;
    }
    
    // Also clean up from notificationTriggers metadata if associated entry exists
    NSMutableArray *notifTriggers = [[self notificationTriggers] mutableCopy];
    BOOL changed = NO;
    for (NSInteger i = notifTriggers.count - 1; i >= 0; i--) {
        NSDictionary *notif = notifTriggers[i];
        if ([notif[@"triggerKey"] isEqualToString:triggerKey]) {
            [notifTriggers removeObjectAtIndex:i];
            changed = YES;
        }
    }
    if (changed) {
        [self setNotificationTriggers:notifTriggers];
    }
    
    [self saveConfig];
}

- (void)renameTrigger:(NSString *)triggerKey toName:(NSString *)newName {
    NSMutableDictionary *triggers = _config[@"triggers"];
    if (triggers[triggerKey]) {
        NSMutableDictionary *triggerData = [triggers[triggerKey] mutableCopy];
        triggerData[@"name"] = newName;
        triggers[triggerKey] = triggerData;
        
        NSLog(@"[RCConfigManager] Renamed trigger %@ to '%@'", triggerKey, newName);
        [self saveConfig];
    }
}

- (NSArray<NSString *> *)nfcTriggerKeys {
    NSMutableArray *keys = [NSMutableArray array];
    for (NSString *key in _config[@"triggers"]) {
        if ([key hasPrefix:@"nfc_"]) {
            [keys addObject:key];
        }
    }
    return keys;
}

- (NSArray<NSString *> *)notificationTapTriggerKeys {
    NSMutableArray *keys = [NSMutableArray array];
    for (NSString *key in _config[@"triggers"]) {
        if ([key hasPrefix:@"notiftap_"] || [key hasPrefix:@"notifbtn_"]) [keys addObject:key];
    }
    return keys;
}

static NSString *RCActionCommand(id item) {
    if ([item isKindOfClass:[NSString class]]) return item;
    if ([item isKindOfClass:[NSDictionary class]] && [item[@"command"] isKindOfClass:[NSString class]]) return item[@"command"];
    return nil;
}

+ (NSString *)tapIDInNotifyCommand:(NSString *)command {
    return [RCNotifyCommand isNotifyCommand:command] ? [RCNotifyCommand commandWithString:command].tapID : nil;
}

+ (NSString *)titleInNotifyCommand:(NSString *)command {
    return [RCNotifyCommand isNotifyCommand:command] ? [RCNotifyCommand commandWithString:command].title : nil;
}

+ (NSString *)newNotificationTapID {
    return [RCNotifyCommand newID];
}

- (NSArray<NSDictionary *> *)notificationActionEntries {
    // Every tap/button trigger's name and letter read it, so it's worked out once per config change
    if (self.notificationEntriesCache) return self.notificationEntriesCache;
    NSMutableArray *entries = [NSMutableArray array];
    NSDictionary *triggers = _config[@"triggers"];
    for (NSString *key in [triggers.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        id actions = triggers[key][@"actions"];
        if (![actions isKindOfClass:[NSArray class]]) continue;
        [(NSArray *)actions enumerateObjectsUsingBlock:^(id item, NSUInteger index, BOOL *stop) {
            NSString *command = RCActionCommand(item);
            if (![RCNotifyCommand isNotifyCommand:command]) return;
            RCNotifyCommand *notify = [RCNotifyCommand commandWithString:command];
            NSMutableDictionary *entry = [@{ @"kind": @"tap", @"trigger": key, @"index": @(index), @"title": notify.title ?: @"" } mutableCopy];
            if (notify.tapID) {
                entry[@"tap"] = notify.tapID;
                entry[@"key"] = [@"notiftap_" stringByAppendingString:notify.tapID];
            }
            [entries addObject:entry];
            [notify.buttons enumerateObjectsUsingBlock:^(NSDictionary *button, NSUInteger b, BOOL *stopButtons) {
                [entries addObject:@{ @"kind": @"button", @"trigger": key, @"index": @(index), @"title": notify.title ?: @"",
                                      @"button": @(b), @"buttonID": button[@"id"], @"buttonTitle": button[@"title"] ?: @"",
                                      @"key": [@"notifbtn_" stringByAppendingString:button[@"id"]] }];
            }];
        }];
    }
    self.notificationEntriesCache = entries;
    return entries;
}

- (NSDictionary *)notificationEntryForTriggerKey:(NSString *)triggerKey {
    for (NSDictionary *entry in [self notificationActionEntries]) {
        if ([entry[@"key"] isEqualToString:triggerKey]) return entry;
    }
    return nil;
}

- (void)setNotifyCommand:(NSString *)command inActions:(NSMutableArray *)actions atIndex:(NSUInteger)index {
    id item = actions[index];
    if ([item isKindOfClass:[NSDictionary class]]) {
        NSMutableDictionary *d = [item mutableCopy];
        d[@"command"] = command;
        actions[index] = d;
    } else {
        actions[index] = command;
    }
}

// Changes the Notification action at triggerKey/index with edit, and saves
- (void)editNotificationActionInTrigger:(NSString *)triggerKey atIndex:(NSUInteger)index with:(void (^)(RCNotifyCommand *notify))edit {
    NSMutableDictionary *trigger = [self triggerDict:triggerKey];
    NSMutableArray *actions = [trigger[@"actions"] mutableCopy];
    if (index >= actions.count) return;
    NSString *command = RCActionCommand(actions[index]);
    if (![RCNotifyCommand isNotifyCommand:command]) return;
    RCNotifyCommand *notify = [RCNotifyCommand commandWithString:command];
    edit(notify);
    [self setNotifyCommand:notify.string inActions:actions atIndex:index];
    trigger[@"actions"] = actions;
    self.notificationEntriesCache = nil;
}

- (NSString *)triggerKeyForNotificationEntry:(NSDictionary *)entry {
    if (entry[@"key"]) return entry[@"key"];
    // A notification without a tap ID gets one
    __block NSString *tap = nil;
    [self editNotificationActionInTrigger:entry[@"trigger"] atIndex:[entry[@"index"] unsignedIntegerValue] with:^(RCNotifyCommand *notify) {
        if (!notify.tapID) notify.tapID = [RCNotifyCommand newID];
        tap = notify.tapID;
    }];
    [self saveConfig];
    return tap ? [@"notiftap_" stringByAppendingString:tap] : nil;
}

- (void)linkNotificationEntry:(NSDictionary *)chosen toTriggerKey:(NSString *)triggerKey {
    BOOL isButton = [triggerKey hasPrefix:@"notifbtn_"];
    if (!isButton && ![triggerKey hasPrefix:@"notiftap_"]) return;
    NSString *linkID = [triggerKey substringFromIndex:9];
    for (NSDictionary *entry in [self notificationActionEntries]) {
        if (![entry[@"kind"] isEqualToString:isButton ? @"button" : @"tap"]) continue;
        BOOL isChosen = [entry[@"trigger"] isEqualToString:chosen[@"trigger"]] && [entry[@"index"] isEqual:chosen[@"index"]] && (!isButton || [entry[@"button"] isEqual:chosen[@"button"]]);
        BOOL hasLink = [entry[@"key"] isEqualToString:triggerKey];
        if (!isChosen && !hasLink) continue;
        [self editNotificationActionInTrigger:entry[@"trigger"] atIndex:[entry[@"index"] unsignedIntegerValue] with:^(RCNotifyCommand *notify) {
            if (!isButton) {
                // Others with this tap ID lose it, so one notification runs each tap trigger
                notify.tapID = isChosen ? linkID : nil;
                return;
            }
            NSMutableArray *buttons = [notify.buttons mutableCopy];
            NSUInteger b = [entry[@"button"] unsignedIntegerValue];
            if (b >= buttons.count) return;
            NSMutableDictionary *button = [buttons[b] mutableCopy];
            button[@"id"] = isChosen ? linkID : [RCNotifyCommand newID]; // a button always has its own
            buttons[b] = button;
            notify.buttons = buttons;
        }];
    }
    [self saveConfig];
}

- (NSArray<NSString *> *)allTriggerKeys {
    return [[self class] builtInTriggerKeys];
}

- (NSArray<NSDictionary *> *)notificationTriggers {
    return _config[@"notificationTriggers"] ?: @[];
}

- (void)setNotificationTriggers:(NSArray<NSDictionary *> *)triggers {
    _config[@"notificationTriggers"] = [triggers mutableCopy];
    [self saveConfig];
}

- (NSArray<NSString *> *)allConfiguredTriggerKeys {
    NSMutableArray *keys = [NSMutableArray array];
    for (NSString *key in [_config[@"triggers"] allKeys]) {
        if (!RCTriggerIsRuleKey(key) && ![self isWidgetAction:key]) [keys addObject:key];
    }
    return keys;
}

#pragma mark - Rules

- (NSArray<NSString *> *)ruleKeys {
    NSMutableArray<NSString *> *keys = [NSMutableArray array];
    NSDictionary *triggers = _config[@"triggers"];
    for (NSString *key in triggers) {
        if (RCTriggerIsRuleKey(key) && [triggers[key] isKindOfClass:[NSDictionary class]]) [keys addObject:key];
    }
    [keys sortUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        NSInteger orderA = [_config[@"triggers"][a][@"ruleOrder"] integerValue];
        NSInteger orderB = [_config[@"triggers"][b][@"ruleOrder"] integerValue];
        if (orderA != orderB) return orderA < orderB ? NSOrderedAscending : NSOrderedDescending;
        return [[self displayNameForTrigger:a] localizedCaseInsensitiveCompare:[self displayNameForTrigger:b]];
    }];
    return keys;
}

- (NSDictionary *)ruleDataForKey:(NSString *)ruleKey {
    id rule = RCTriggerIsRuleKey(ruleKey) ? _config[@"triggers"][ruleKey] : nil;
    return [rule isKindOfClass:[NSDictionary class]] ? rule : nil;
}

- (NSString *)createRuleForTrigger:(NSString *)triggerKey {
    NSMutableDictionary *triggers = [NSMutableDictionary dictionaryWithDictionary:[_config[@"triggers"] isKindOfClass:[NSDictionary class]] ? _config[@"triggers"] : @{}];
    _config[@"triggers"] = triggers;
    NSInteger order = 0;
    for (NSString *key in triggers) {
        if (RCTriggerIsRuleKey(key)) order = MAX(order, [triggers[key][@"ruleOrder"] integerValue] + 1);
    }
    NSString *key = [RCRuleKeyPrefix stringByAppendingString:[NSUUID UUID].UUIDString];
    triggers[key] = [@{
        @"enabled": @YES,
        @"actions": @[],
        @"added": @YES,
        RCRuleWhenKey: triggerKey ?: @"",
        RCRuleModeKey: RCRuleModeInstead,
        RCRuleConditionsKey: @[],
        @"ruleOrder": @(order),
    } mutableCopy];
    [self saveConfig];
    return key;
}

- (void)deleteRuleForKey:(NSString *)ruleKey {
    if (!RCTriggerIsRuleKey(ruleKey)) return;
    NSMutableDictionary *triggers = [NSMutableDictionary dictionaryWithDictionary:[_config[@"triggers"] isKindOfClass:[NSDictionary class]] ? _config[@"triggers"] : @{}];
    [triggers removeObjectForKey:ruleKey];
    _config[@"triggers"] = triggers;
    NSArray *favorites = _config[@"favoriteTriggers"];
    if ([favorites containsObject:ruleKey]) {
        _config[@"favoriteTriggers"] = [favorites filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"self != %@", ruleKey]];
    }
    [self saveConfig];
}

- (NSString *)defaultRuleNameForKey:(NSString *)ruleKey {
    NSDictionary *rule = [self ruleDataForKey:ruleKey];
    NSString *when = [self whenDescriptionForRule:rule];
    if (!when.length) return @"Rule";
    return [NSString stringWithFormat:@"When %@", when];
}

// The "When" part of a rule: a trigger's name, or an event's name and match text
- (NSString *)whenDescriptionForRule:(NSDictionary *)rule {
    if (![rule isKindOfClass:[NSDictionary class]]) return @"";
    NSString *when = [rule[RCRuleWhenKey] description];
    if (!when.length) return @"";
    if (RCRuleIsEventKey(when)) {
        NSString *title = RCRuleEventTitleForKey(when);
        NSString *match = [rule[RCRuleEventMatchKey] description];
        if (match.length) return [NSString stringWithFormat:@"%@ contains %@", title, match];
        return title;
    }
    return [self displayNameForTrigger:when];
}

// A trigger's name: the user's own, else its default
- (NSString *)displayNameForTrigger:(NSString *)triggerKey {
    if (RCTriggerIsRuleKey(triggerKey)) {
        NSDictionary *rule = [self ruleDataForKey:triggerKey];
        NSString *name = [rule[@"name"] description];
        if (name.length) return name;
        return [self defaultRuleNameForKey:triggerKey];
    }
    return [self customNameForTrigger:triggerKey] ?: [self defaultNameForTrigger:triggerKey];
}

// The triggers the user makes (a tag, a network, a device, an app, a notification, a time, a
// topic) can have a name of their own; the built-in ones (Power Double Click...) keep theirs, so
// they always say what they are
+ (BOOL)canRenameTrigger:(NSString *)triggerKey {
    return RCTriggerCanRename(triggerKey);
}

- (BOOL)isChainStepOnly:(NSString *)key {
    NSDictionary *triggers = [_config[@"triggers"] isKindOfClass:[NSDictionary class]] ? _config[@"triggers"] : nil;
    NSArray *own = triggers[key][@"actions"];
    if ([own isKindOfClass:[NSArray class]] && own.count > 0) return NO;
    for (NSString *chainKey in triggers) {
        if (![chainKey hasPrefix:@"chain_"]) continue;
        NSDictionary *chain = triggers[chainKey][@"chain"];
        if ([chain isKindOfClass:[NSDictionary class]] && [chain[@"steps"] isKindOfClass:[NSArray class]] && [chain[@"steps"] containsObject:key]) return YES;
    }
    return NO;
}

+ (BOOL)canBeChainStep:(NSString *)key {
    if (![key isKindOfClass:[NSString class]] || [key hasPrefix:@"chain_"]) return NO;
    return RCTriggerCanBeChainStep(key);
}

// A name the user gave a trigger ("Desk", "Car Dock"), or nil. Kept apart from the name a
// created trigger is given (its network, device or time), which changes when the trigger does.
- (NSString *)customNameForTrigger:(NSString *)triggerKey {
    if (![RCConfigManager canRenameTrigger:triggerKey]) return nil;
    id trigger = _config[@"triggers"][triggerKey];
    if (![trigger isKindOfClass:[NSDictionary class]]) return nil;
    NSString *custom = [trigger[@"customName"] description];
    if (custom.length) return custom;
    if ([triggerKey hasPrefix:@"trigger_cc_button_"] || [triggerKey hasPrefix:RCWidgetButtonKeyPrefix]) {
        NSString *name = [trigger[@"name"] description];
        NSString *def = [self defaultNameForTrigger:triggerKey];
        // Saved without a name of its own, when a widget trigger was still called Widget Button
        if ([triggerKey hasPrefix:RCWidgetButtonKeyPrefix] && [name isEqualToString:[@"Widget Button " stringByAppendingString:[triggerKey substringFromIndex:RCWidgetButtonKeyPrefix.length]]]) return nil;
        if (name.length && ![name isEqualToString:def]) return name;
    }
    return nil;
}

- (void)setCustomName:(NSString *)name forTrigger:(NSString *)triggerKey {
    NSString *trimmed = [name stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSMutableDictionary *trigger = [self triggerDict:triggerKey];
    if (trimmed.length) {
        trigger[@"customName"] = trimmed;
        if ([triggerKey hasPrefix:@"trigger_cc_button_"] || [triggerKey hasPrefix:RCWidgetButtonKeyPrefix]) trigger[@"name"] = trimmed;
    } else {
        [trigger removeObjectForKey:@"customName"];
        if ([triggerKey hasPrefix:@"trigger_cc_button_"] || [triggerKey hasPrefix:RCWidgetButtonKeyPrefix]) trigger[@"name"] = [self defaultNameForTrigger:triggerKey];
    }
    [self saveConfig];
}

- (NSString *)letterTagForTrigger:(NSString *)triggerKey {
    NSDictionary *trigger = _config[@"triggers"][triggerKey ?: @""];
    id tag = [trigger isKindOfClass:[NSDictionary class]] ? trigger[@"letterTag"] : nil;
    return [tag isKindOfClass:[NSString class]] && [tag length] ? tag : nil;
}

- (void)setLetterTag:(NSString *)tag forTrigger:(NSString *)triggerKey {
    NSString *letter = nil;
    for (NSUInteger i = 0; i < tag.length; i++) {
        if ([[NSCharacterSet alphanumericCharacterSet] characterIsMember:[tag characterAtIndex:i]]) {
            letter = [[tag substringWithRange:NSMakeRange(i, 1)] uppercaseString];
            break;
        }
    }
    NSMutableDictionary *trigger = [self triggerDict:triggerKey];
    if (letter) trigger[@"letterTag"] = letter; else [trigger removeObjectForKey:@"letterTag"];
    [self saveConfig];
}

// The name a trigger has without one of the user's own
- (NSString *)defaultNameForTrigger:(NSString *)triggerKey {
    NSString *catalogName = RCTriggerBuiltInTitle(triggerKey);
    if (catalogName) return catalogName;


    if ([triggerKey hasPrefix:@"trigger_watch_face_"]) {
        return _config[@"triggers"][triggerKey][@"name"] ?: @"Watch Face Changed";
    }

    if ([triggerKey hasPrefix:@"trigger_device_focus_"]) {
        return _config[@"triggers"][triggerKey][@"name"] ?: triggerKey;
    }

    if ([triggerKey hasPrefix:@"nfc_"]) {
        // Return custom name or default
        NSString *customName = _config[@"triggers"][triggerKey][@"name"];
        return customName ?: [NSString stringWithFormat:@"NFC Tag %@", [triggerKey substringFromIndex:4]];
    }

    // Named after its notification (and button), as they are now
    if ([triggerKey hasPrefix:@"notiftap_"] || [triggerKey hasPrefix:@"notifbtn_"]) {
        NSDictionary *entry = [self notificationEntryForTriggerKey:triggerKey];
        NSString *title = [entry[@"title"] length] ? entry[@"title"] : @"Notification";
        if ([triggerKey hasPrefix:@"notifbtn_"]) return entry ? [NSString stringWithFormat:@"%@ › %@", title, entry[@"buttonTitle"]] : @"Notification Button";
        return entry ? [@"Tap: " stringByAppendingString:title] : @"Notification Tap";
    }

    if ([triggerKey hasPrefix:@"trigger_device_battery_"]) {
        return _config[@"triggers"][triggerKey][@"name"] ?: triggerKey;
    }
    if ([triggerKey hasPrefix:@"trigger_watch_battery_below_"] && triggerKey.length > 28) {
        return _config[@"triggers"][triggerKey][@"name"] ?: [NSString stringWithFormat:@"Watch Battery Drops to %@%%", [triggerKey substringFromIndex:28]];
    }
    if ([triggerKey hasPrefix:@"trigger_watch_battery_above_"] && triggerKey.length > 28) {
        return _config[@"triggers"][triggerKey][@"name"] ?: [NSString stringWithFormat:@"Watch Battery Rises to %@%%", [triggerKey substringFromIndex:28]];
    }

    if ([triggerKey hasPrefix:@"trigger_cc_button_hold_"]) {
        NSString *buttonId = [triggerKey substringFromIndex:23];
        NSString *parentKey = [@"trigger_cc_button_" stringByAppendingString:buttonId];
        NSString *base = _config[@"triggers"][parentKey] ? [self displayNameForTrigger:parentKey] : [NSString stringWithFormat:@"Control Center Button %@", buttonId];
        return [base stringByAppendingString:@" (Long Press)"];
    }
    if ([triggerKey hasPrefix:@"trigger_cc_button_"]) {
        return [NSString stringWithFormat:@"Control Center Button %@", [triggerKey substringFromIndex:18]];
    }
    if ([triggerKey hasPrefix:RCWidgetButtonKeyPrefix]) {
        return [NSString stringWithFormat:@"Widget Trigger %@", [triggerKey substringFromIndex:RCWidgetButtonKeyPrefix.length]];
    }
    // A chained trigger: named after its steps when it was saved
    if ([triggerKey hasPrefix:@"chain_"]) {
        return _config[@"triggers"][triggerKey][@"name"] ?: @"Chained Trigger";
    }

    if ([triggerKey hasPrefix:@"loc_arrive_"] || [triggerKey hasPrefix:@"loc_leave_"]) {
        return _config[@"triggers"][triggerKey][@"name"] ?: ([triggerKey hasPrefix:@"loc_arrive_"] ? @"Arrive at a Place" : @"Leave a Place");
    }
    if ([triggerKey hasPrefix:@"wifi_"] || [triggerKey hasPrefix:@"bt_"] || [triggerKey hasPrefix:@"app_launch_"] || [triggerKey hasPrefix:@"app_exit_"] || [triggerKey hasPrefix:@"app_hold_"] || [triggerKey hasPrefix:@"app_menu_"] || [triggerKey hasPrefix:@"output_"] || [triggerKey hasPrefix:@"notif_"] || [triggerKey hasPrefix:@"notify_"] || [triggerKey hasPrefix:@"sched_"] || [triggerKey hasPrefix:@"mqtt_"] || [triggerKey hasPrefix:@"mqtt_sub_"]) {
        return _config[@"triggers"][triggerKey][@"name"] ?: triggerKey;
    }
    
    // An add-on's trigger: the add-on's wording for it, else the name saved with it
    if ([RCAddOnCatalog isAddOnTriggerKey:triggerKey]) {
        return [RCAddOnCatalog nameForTriggerKey:triggerKey] ?: _config[@"triggers"][triggerKey][@"name"] ?: triggerKey;
    }
    // Last resort for trigger keys with no mapping (e.g. one from a newer or
    // custom tweak build): make the key readable instead of showing it raw.
    if ([triggerKey hasPrefix:@"trigger_"]) {
        NSString *stripped = [triggerKey substringFromIndex:@"trigger_".length];
        NSMutableArray<NSString *> *words = [NSMutableArray array];
        for (NSString *word in [stripped componentsSeparatedByString:@"_"]) {
            if (word.length == 0) continue;
            NSString *first = [[word substringToIndex:1] uppercaseString];
            [words addObject:[first stringByAppendingString:[word substringFromIndex:1]]];
        }
        if (words.count > 0) return [words componentsJoinedByString:@" "];
    }

    return triggerKey;
}

- (NSMutableDictionary *)triggerDict:(NSString *)triggerKey {
    NSMutableDictionary *triggers = _config[@"triggers"];
    if (!triggers) {
        triggers = [NSMutableDictionary dictionary];
        _config[@"triggers"] = triggers;
    }
    id trigger = triggers[triggerKey];
    if (!trigger) {
        trigger = [@{ @"enabled": @NO, @"actions": @[] } mutableCopy];
        triggers[triggerKey] = trigger;
    } else if (![trigger isKindOfClass:[NSMutableDictionary class]]) {
        trigger = [trigger mutableCopy];
        triggers[triggerKey] = trigger;
    }
    return trigger;
}

// A copy of value with every reference to a trigger pointed at its new key: the key itself (a Chained
// Trigger's steps, a rule's When, a widget button, Favorites) and an action that runs it ("trigger
// KEY"), at any depth. What holds no reference comes back as it is.
static id RCMoveTriggerReferences(id value, NSString *oldKey, NSString *newKey) {
    if ([value isKindOfClass:[NSString class]]) {
        if ([value isEqualToString:oldKey]) return newKey;
        for (NSString *prefix in @[@"trigger ", @"trigger:"]) {
            if ([value isEqualToString:[prefix stringByAppendingString:oldKey]]) return [prefix stringByAppendingString:newKey];
        }
        return value;
    }
    if ([value isKindOfClass:[NSArray class]]) {
        NSMutableArray *moved = nil;
        for (NSUInteger i = 0; i < [value count]; i++) {
            id item = value[i], next = RCMoveTriggerReferences(item, oldKey, newKey);
            if (next == item) continue;
            if (!moved) moved = [value mutableCopy];
            moved[i] = next;
        }
        return moved ?: value;
    }
    if ([value isKindOfClass:[NSDictionary class]]) {
        NSMutableDictionary *moved = nil;
        for (id key in [value allKeys]) {
            id item = value[key], next = RCMoveTriggerReferences(item, oldKey, newKey);
            if (next == item) continue;
            if (!moved) moved = [value mutableCopy];
            moved[key] = next;
        }
        return moved ?: value;
    }
    return value;
}

// Moves a trigger to another key in place: the whole entry moves, so its actions, name, letter tag,
// excluded apps and run history go with it, and anything pointing at the old key is pointed at the
// new one. nil when the new key already has a trigger.
- (NSString *)moveTrigger:(NSString *)triggerKey toKey:(NSString *)newKey {
    if (!newKey) return nil;
    if ([newKey isEqualToString:triggerKey]) return triggerKey;
    NSMutableDictionary *triggers = _config[@"triggers"];
    NSDictionary *moving = [triggers isKindOfClass:[NSDictionary class]] ? triggers[triggerKey] : nil;
    if (![moving isKindOfClass:[NSDictionary class]]) return nil;
    if (triggers[newKey]) return nil;

    NSMutableDictionary *moved = [moving mutableCopy];
    // The name follows the gesture while it is still the default one
    NSString *oldDefault = [self defaultNameForTrigger:triggerKey];
    id name = moved[@"name"];
    if (![name isKindOfClass:[NSString class]] || ![(NSString *)name length] || [name isEqualToString:oldDefault]) {
        moved[@"name"] = [self defaultNameForTrigger:newKey];
    }
    triggers[newKey] = moved;
    [triggers removeObjectForKey:triggerKey];

    for (NSString *section in [_config allKeys]) {
        id value = _config[section], next = RCMoveTriggerReferences(value, triggerKey, newKey);
        if (next != value) _config[section] = next;
    }

    [self saveConfig];
    return newKey;
}

- (BOOL)isTriggerEnabled:(NSString *)triggerKey {
    id trigger = _config[@"triggers"][triggerKey];
    return [trigger isKindOfClass:[NSDictionary class]] && [trigger[@"enabled"] boolValue];
}

- (BOOL)isTriggerTurnedOff:(NSString *)triggerKey {
    id trigger = _config[@"triggers"][triggerKey];
    return [trigger isKindOfClass:[NSDictionary class]] && [trigger[@"actions"] count] > 0 && ![trigger[@"enabled"] boolValue];
}

- (void)setTriggerEnabled:(BOOL)enabled forTrigger:(NSString *)triggerKey {
    [self triggerDict:triggerKey][@"enabled"] = @(enabled);
    [self saveConfig];
}

+ (BOOL)defaultHapticsForTrigger:(NSString *)triggerKey {
    if (!triggerKey.length) return NO;
    if ([triggerKey hasPrefix:@"power_"]) return YES;
    if ([triggerKey hasPrefix:@"volume_"]) return YES;
    if ([triggerKey hasPrefix:@"touchid_"]) return YES;
    if ([triggerKey hasPrefix:@"nfc_"]) return YES;
    if ([triggerKey isEqualToString:@"trigger_home_power"]) return YES;
    if ([triggerKey hasPrefix:@"trigger_home_"]) return YES;
    if ([triggerKey hasPrefix:@"trigger_statusbar_"]) return YES;
    if ([triggerKey hasPrefix:@"trigger_bottombar_"]) return YES;
    if ([triggerKey hasPrefix:@"trigger_bottom_swipe_"]) return YES;
    // Every multi-finger gesture, at any count
    if (RCMultiFingerParseKey(triggerKey, NULL, NULL)) return YES;
    if ([triggerKey hasPrefix:@"trigger_edge_"]) return YES;
    return NO;
}

- (BOOL)isHapticsEnabledForTrigger:(NSString *)triggerKey {
    if (!triggerKey.length) return NO;
    NSDictionary *data = [self triggerDataForKey:triggerKey];
    id val = data[@"haptics"];
    if (val != nil && [val respondsToSelector:@selector(boolValue)]) {
        return [val boolValue];
    }
    return [RCConfigManager defaultHapticsForTrigger:triggerKey];
}

- (void)setHapticsEnabled:(BOOL)enabled forTrigger:(NSString *)triggerKey {
    if (!triggerKey.length) return;
    NSMutableDictionary *data = [self triggerDict:triggerKey];
    BOOL def = [RCConfigManager defaultHapticsForTrigger:triggerKey];
    if (enabled == def) {
        [data removeObjectForKey:@"haptics"];
    } else {
        data[@"haptics"] = @(enabled);
    }
    [self saveConfig];
}

- (NSString *)hapticPatternForTrigger:(NSString *)triggerKey {
    if (![self isHapticsEnabledForTrigger:triggerKey]) return @"none";
    return [RCHapticPattern normalized:[self triggerDataForKey:triggerKey][@"hapticPattern"]] ?: @"medium";
}

- (void)setHapticPattern:(NSString *)pattern forTrigger:(NSString *)triggerKey {
    if (!triggerKey.length) return;
    BOOL on = ![pattern isEqualToString:@"none"];
    NSMutableDictionary *data = [self triggerDict:triggerKey];
    if (!on || [pattern isEqualToString:@"medium"]) [data removeObjectForKey:@"hapticPattern"];
    else data[@"hapticPattern"] = pattern;
    [self setHapticsEnabled:on forTrigger:triggerKey];
}

- (BOOL)isToastsEnabledForTrigger:(NSString *)triggerKey {
    if (!triggerKey.length) return YES;
    NSDictionary *data = [self triggerDataForKey:triggerKey];
    id val = data[@"toasts"];
    if (val != nil && [val respondsToSelector:@selector(boolValue)]) {
        return [val boolValue];
    }
    return YES;
}

- (void)setToastsEnabled:(BOOL)enabled forTrigger:(NSString *)triggerKey {
    if (!triggerKey.length) return;
    NSMutableDictionary *data = [self triggerDict:triggerKey];
    if (enabled) {
        [data removeObjectForKey:@"toasts"];
    } else {
        data[@"toasts"] = @NO;
    }
    [self saveConfig];
}

- (BOOL)isTriggerFavorite:(NSString *)triggerKey {
    NSArray *favorites = _config[@"favoriteTriggers"];
    return [favorites containsObject:triggerKey];
}

- (void)setTriggerFavorite:(BOOL)favorite forTrigger:(NSString *)triggerKey {
    NSMutableArray *favorites = [(_config[@"favoriteTriggers"] ?: @[]) mutableCopy];

    if (favorite) {
        if (![favorites containsObject:triggerKey]) {
            [favorites addObject:triggerKey];
        }
    } else {
        [favorites removeObject:triggerKey];
    }

    _config[@"favoriteTriggers"] = favorites;
    [self saveConfig];
}

- (NSArray<NSString *> *)orderedFavorites {
    return _config[@"favoriteTriggers"] ?: @[];
}

- (void)setOrderedFavorites:(NSArray<NSString *> *)favorites {
    _config[@"favoriteTriggers"] = [favorites mutableCopy];
    [self saveConfig];
}

- (NSArray *)actionsForTrigger:(NSString *)triggerKey {
    // Reading must not create the trigger: a screen still holding the key of a trigger that was
    // renamed or removed brought it back as an empty, disabled one just by looking
    id trigger = _config[@"triggers"][triggerKey];
    return [trigger isKindOfClass:[NSDictionary class]] ? (trigger[@"actions"] ?: @[]) : @[];
}

- (void)setActions:(NSArray *)actions forTrigger:(NSString *)triggerKey {
    NSMutableDictionary *trigger = [self triggerDict:triggerKey];
    BOOL turnedOff = [self isTriggerTurnedOff:triggerKey];
    trigger[@"actions"] = [actions mutableCopy];
    
    // Auto-enable trigger if it has actions, auto-disable if empty. A rule's switch is its own:
    // clearing a rule's actions must not turn the rule off. One the user turned off stays off.
    if (!RCTriggerIsRuleKey(triggerKey)) {
        trigger[@"enabled"] = @(actions.count > 0 && !turnedOff);
    }
    
    [self saveConfig];
}

- (void)saveConfig {
    self.notificationEntriesCache = nil;
    // Serialize config to plist data
    NSError *error = nil;
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:_config 
                                                               format:NSPropertyListXMLFormat_v1_0 
                                                              options:0 
                                                                error:&error];
    if (error) {
        NSLog(@"[RCConfigManager] ERROR serializing config: %@", error);
        return;
    }
    
    // 1. Save to app's own Documents folder (container - this always works)
    NSString *appDocsPath = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES) firstObject];
    NSString *appConfigPath = [appDocsPath stringByAppendingPathComponent:@"rc_triggers.plist"];
    [data writeToFile:appConfigPath atomically:YES];
    NSLog(@"[RCConfigManager] Saved to app Documents: %@", appConfigPath);
    
    // 2. Also save to the active shared path using POSIX (bypasses sandbox)
    // 0600: config holds SSH passwords, tokens, and passcodes
    NSString *sharedConfigPath = RCDocsWritePath(@"rc_triggers.plist");
    const char *sharedPath = [sharedConfigPath UTF8String];
    int fd = open(sharedPath, O_WRONLY | O_CREAT, 0600);
    if (fd >= 0) {
        BOOL saved = fchmod(fd, 0600) == 0 && ftruncate(fd, 0) == 0;
        const uint8_t *bytes = data.bytes;
        size_t remaining = data.length;
        while (saved && remaining > 0) {
            ssize_t count = write(fd, bytes, remaining);
            if (count <= 0) { saved = NO; break; }
            bytes += count;
            remaining -= (size_t)count;
        }
        if (close(fd) != 0) saved = NO;
        if (saved) {
            struct timespec stamp;
            if (RCConfigFileStamp(sharedConfigPath, &stamp)) {
                self.lastConfigFileStamp = stamp;
                self.hasConfigFileStamp = YES;
            }
            NSLog(@"[RCConfigManager] Saved to shared path: %@", sharedConfigPath);
        } else {
            NSLog(@"[RCConfigManager] Could not securely save shared path (errno=%d): %@", errno, sharedConfigPath);
        }
    } else {
        NSLog(@"[RCConfigManager] Could not open shared path (errno=%d): %@", errno, sharedConfigPath);
    }
    
    // Keep the secret-free WidgetKit snapshot in sync when triggers, routines, or widgets change
    [RCWidgetStore writeSnapshotFromConfig:_config force:NO];
    
    // Notify tweak of config change
    notify_post(kConfigChangedNotification);
    
    // Notify App UI
    [[NSNotificationCenter defaultCenter] postNotificationName:RCConfigChangedNotification object:nil];
    
    NSLog(@"[RCConfigManager] Notifications posted");
}

- (void)stopBackgroundNFC {
    NSLog(@"[RCConfigManager] Signaling to stop background NFC scanning");
    notify_post("com.pizzaman.rc.stop_nfc");
}

- (void)resumeBackgroundNFC {
    NSLog(@"[RCConfigManager] Signaling that background NFC scanning can resume");
    notify_post("com.pizzaman.rc.resume_nfc");
}

#pragma mark - UI Color Tweaks

- (NSDictionary *)colorTweaks {
    return _config[@"colorTweaks"] ?: @{};
}

- (void)setColorTweaks:(NSDictionary *)tweaks {
    _config[@"colorTweaks"] = [tweaks mutableCopy];
    [self saveConfig];
}

- (CGFloat)tweakValueForKey:(NSString *)key defaultVal:(CGFloat)defaultVal {
    NSDictionary *tweaks = [self colorTweaks];
    if (tweaks[key] != nil) {
        return [tweaks[key] floatValue];
    }
    
    // Fallback to mode-specific defaults if no user-defined tweak exists
    BOOL isDarkMode = YES;
    if (@available(iOS 13.0, *)) {
        if ([UITraitCollection currentTraitCollection].userInterfaceStyle == UIUserInterfaceStyleLight) {
            isDarkMode = NO;
        }
    }
    
    if (!isDarkMode) {
        // Return light mode defaults
        if ([key isEqualToString:@"mainBackground"] ||
            [key isEqualToString:@"settingsBackground"] ||
            [key isEqualToString:@"actionPickerBackground"] ||
            [key isEqualToString:@"navBar"]) {
            return 0.94f;
        } else if ([key isEqualToString:@"blockBackground"]) {
            return 1.0f;
        } else if ([key isEqualToString:@"separators"]) {
            return 0.85f;
        } else if ([key isEqualToString:@"borders"]) {
            return 0.88f;
        } else if ([key isEqualToString:@"selectionHighlight"]) {
            return 0.90f;
        }
    }
    
    return defaultVal;
}

- (UIColor *)tweakColorForKey:(NSString *)key defaultVal:(CGFloat)defaultVal {
    if (@available(iOS 13.0, *)) {
        return [UIColor colorWithDynamicProvider:^UIColor * _Nonnull(UITraitCollection * _Nonnull traitCollection) {
            BOOL isDarkMode = (traitCollection.userInterfaceStyle != UIUserInterfaceStyleLight);
            
            NSDictionary *tweaks = [self colorTweaks];
            if (tweaks[key] != nil) {
                CGFloat val = [tweaks[key] floatValue];
                return [UIColor colorWithWhite:val alpha:1.0];
            }
            
            if (!isDarkMode) {
                // Return light mode defaults
                if ([key isEqualToString:@"mainBackground"] ||
                    [key isEqualToString:@"settingsBackground"] ||
                    [key isEqualToString:@"actionPickerBackground"] ||
                    [key isEqualToString:@"navBar"]) {
                    return [UIColor colorWithWhite:0.94f alpha:1.0];
                } else if ([key isEqualToString:@"blockBackground"]) {
                    return [UIColor colorWithWhite:1.0f alpha:1.0];
                } else if ([key isEqualToString:@"separators"]) {
                    return [UIColor colorWithWhite:0.85f alpha:1.0];
                } else if ([key isEqualToString:@"borders"]) {
                    return [UIColor colorWithWhite:0.88f alpha:1.0];
                } else if ([key isEqualToString:@"selectionHighlight"]) {
                    return [UIColor colorWithWhite:0.90f alpha:1.0];
                }
            }
            
            // Return dark mode default (defaultVal)
            return [UIColor colorWithWhite:defaultVal alpha:1.0];
        }];
    } else {
        CGFloat val = [self tweakValueForKey:key defaultVal:defaultVal];
        return [UIColor colorWithWhite:val alpha:1.0];
    }
}


#pragma mark - Backup/Restore

// Applies everything in the file. Older exports carry the whole configuration as
// well, so they restore integrations and settings too, not just triggers.
- (BOOL)importConfigFromJSON:(NSData *)jsonData error:(NSError **)error {
    id parsed = [NSJSONSerialization JSONObjectWithData:jsonData options:NSJSONReadingMutableContainers error:error];
    if (!parsed || ![parsed isKindOfClass:[NSDictionary class]]) {
        return NO;
    }

    NSMutableDictionary *importedConfig = (NSMutableDictionary *)parsed;
    RCRemoveNulls(importedConfig);

    // Everything the file has: a backup made on one device puts the same settings,
    // integrations and triggers on another. Keys the file does not have stay local.
    for (NSString *key in importedConfig) {
        id value = importedConfig[key];

        if ([key isEqualToString:@"triggers"]) {
            if (![value isKindOfClass:[NSDictionary class]]) continue;
            NSMutableDictionary *currentTriggers = _config[@"triggers"];
            if (![currentTriggers isKindOfClass:[NSMutableDictionary class]]) {
                currentTriggers = [NSMutableDictionary dictionary];
                _config[@"triggers"] = currentTriggers;
            }
            [(NSDictionary *)value enumerateKeysAndObjectsUsingBlock:^(id triggerKey, id trigger, BOOL *stop) {
                currentTriggers[triggerKey] = [trigger mutableCopy];
            }];
            continue;
        }

        // Keyboard Maestro actions store the macro's UUID, so the name map is what makes an
        // imported action read as "Macro Name" instead of a bare UUID. It is display-only
        // and both devices' entries stay useful, so keep the local names and add the rest.
        if ([key isEqualToString:@"kmNamesByUuid"]) {
            if (![value isKindOfClass:[NSDictionary class]]) continue;
            NSMutableDictionary *currentNames = _config[@"kmNamesByUuid"];
            if (![currentNames isKindOfClass:[NSMutableDictionary class]]) {
                currentNames = currentNames ? [currentNames mutableCopy] : [NSMutableDictionary dictionary];
                _config[@"kmNamesByUuid"] = currentNames;
            }
            [(NSDictionary *)value enumerateKeysAndObjectsUsingBlock:^(id nameKey, id name, BOOL *stop) {
                if ([nameKey isKindOfClass:[NSString class]] && [name isKindOfClass:[NSString class]] && [(NSString *)name length] > 0) {
                    currentNames[nameKey] = [name copy];
                }
            }];
            continue;
        }

        BOOL container = [value isKindOfClass:[NSArray class]] || [value isKindOfClass:[NSDictionary class]];
        _config[key] = container ? [value mutableCopy] : value;
    }

    [self saveConfig];
    // Normalise the mutable containers and fill in anything the file was too old to have
    [self loadConfig];

    NSLog(@"[RCConfigManager] Config imported: %lu keys", (unsigned long)importedConfig.count);
    return YES;
}

- (BOOL)isActionDisabled:(id)actionItem {
    if ([actionItem isKindOfClass:[NSDictionary class]]) {
        id dis = ((NSDictionary *)actionItem)[@"disabled"];
        if (dis && ([dis boolValue] || [dis isEqual:@1] || [[dis description] isEqualToString:@"1"])) {
            return YES;
        }
    }
    return NO;
}

#pragma mark - Switched-off integrations

// Only MQTT has triggers of its own; Home Assistant and Keyboard Maestro are actions.
- (NSString *)offIntegrationNameForTrigger:(NSString *)triggerKey {
    if (![triggerKey isKindOfClass:[NSString class]]) return nil;
    if (([triggerKey hasPrefix:@"mqtt_"] || [triggerKey hasPrefix:@"mqtt_sub_"]) && !self.mqttEnabled) return @"MQTT";
    return nil;
}

- (NSString *)offIntegrationNameForAction:(id)actionItem {
    NSString *cmd = [actionItem isKindOfClass:[NSDictionary class]] ? ((NSDictionary *)actionItem)[@"command"] : actionItem;
    if (![cmd isKindOfClass:[NSString class]]) return nil;
    if (([cmd hasPrefix:@"mqtt "] || [cmd isEqualToString:@"mqtt"]) && !self.mqttEnabled) return @"MQTT";
    if (([cmd hasPrefix:@"ha "] || [cmd isEqualToString:@"ha"]) && !self.haEnabled) return @"Home Assistant";
    if (([cmd hasPrefix:@"km "] || [cmd isEqualToString:@"km"]) && !self.kmEnabled) return @"Keyboard Maestro";
    if ([RCDevAnnotateAction isDevAnnotateCommand:cmd] && !self.developerMode) return @"Developer Mode";
    return nil;
}

- (id)toggleActionDisabled:(id)actionItem {
    if ([actionItem isKindOfClass:[NSDictionary class]]) {
        NSMutableDictionary *dict = [((NSDictionary *)actionItem) mutableCopy];
        BOOL currentlyDisabled = [self isActionDisabled:dict];
        if (currentlyDisabled) {
            [dict removeObjectForKey:@"disabled"];
            // If it only wrapped a command and has no other keys except command (or type=command), we can unwrap or keep as dict
            if (dict[@"command"] && dict.count == 1) {
                return dict[@"command"];
            }
            return dict;
        } else {
            dict[@"disabled"] = @YES;
            return dict;
        }
    } else if ([actionItem isKindOfClass:[NSString class]]) {
        return @{
            @"command": (NSString *)actionItem,
            @"disabled": @YES
        };
    }
    return actionItem;
}

// "count is above 5": a Variable condition (If, Repeat While, Wait Until) in words
static NSString *RCVariableConditionText(NSDictionary *dict) {
    NSString *name = [dict[@"variable"] description] ?: @"Variable";
    NSString *value = [dict[@"expectedValue"] description] ?: @"";
    NSString *comparison = [[dict[@"comparison"] description] lowercaseString] ?: @"is";
    NSDictionary *words = @{ @"is": @"is", @"is_not": @"is not", @"contains": @"contains", @"above": @"is above", @"below": @"is below" };
    if ([comparison isEqualToString:@"empty"]) return [NSString stringWithFormat:@"%@ has no value", name];
    if ([comparison isEqualToString:@"not_empty"]) return [NSString stringWithFormat:@"%@ has any value", name];
    return [NSString stringWithFormat:@"%@ %@ %@", name, words[comparison] ?: @"is", value];
}

// A time typed with a unit: "30" or "30s" seconds, "5m" minutes, "2h" hours, and sums like
// "1h30m" or "1h 30 min". NO when the text isn't one.
+ (BOOL)secondsFromDurationText:(NSString *)text seconds:(double *)seconds unitSeconds:(double *)unitSeconds {
    NSString *value = [[(text ?: @"") stringByReplacingOccurrencesOfString:@"," withString:@"."] lowercaseString];
    value = [value stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!value.length) return NO;
    double total = 0;
    double lastUnit = 0;
    BOOL any = NO;
    NSUInteger i = 0;
    while (i < value.length) {
        unichar c = [value characterAtIndex:i];
        if (c == ' ' || c == '\t') { i++; continue; }
        if (!((c >= '0' && c <= '9') || c == '.')) return NO;
        NSUInteger start = i;
        NSInteger dots = 0;
        while (i < value.length) {
            unichar d = [value characterAtIndex:i];
            if (d >= '0' && d <= '9') { i++; continue; }
            if (d == '.') { dots++; i++; continue; }
            break;
        }
        if (dots > 1) return NO;
        double number = [[value substringWithRange:NSMakeRange(start, i - start)] doubleValue];
        while (i < value.length && ([value characterAtIndex:i] == ' ' || [value characterAtIndex:i] == '\t')) i++;
        NSUInteger unitStart = i;
        while (i < value.length) {
            unichar u = [value characterAtIndex:i];
            if (u < 'a' || u > 'z') break;
            i++;
        }
        NSString *unit = [value substringWithRange:NSMakeRange(unitStart, i - unitStart)];
        double scale = 1;
        if (unit.length) {
            unichar first = [unit characterAtIndex:0];
            if (first == 'h') scale = 3600;
            else if (first == 'm') scale = 60;
            else if (first != 's') return NO;
            lastUnit = scale;
        }
        total += number * scale;
        any = YES;
    }
    if (!any) return NO;
    if (seconds) *seconds = total;
    if (unitSeconds) *unitSeconds = lastUnit;
    return YES;
}

+ (NSString *)durationTextForSeconds:(double)seconds {
    if (seconds <= 0) return @"0 s";
    double rest = seconds, hours = 0, minutes = 0;
    if (rest >= 3600) { hours = floor(rest / 3600); rest -= hours * 3600; }
    if (rest >= 60) { minutes = floor(rest / 60); rest -= minutes * 60; }
    NSMutableArray *parts = [NSMutableArray array];
    if (hours > 0) [parts addObject:[NSString stringWithFormat:@"%g h", hours]];
    if (minutes > 0) [parts addObject:[NSString stringWithFormat:@"%g min", minutes]];
    if (rest > 0.000001 || !parts.count) [parts addObject:[NSString stringWithFormat:@"%g s", rest]];
    return [parts componentsJoinedByString:@" "];
}

+ (NSString *)durationTextForCommandValue:(NSString *)value {
    double seconds = 0;
    if (![self secondsFromDurationText:value seconds:&seconds unitSeconds:NULL]) return value ?: @"";
    return [self durationTextForSeconds:seconds];
}

+ (double)naturalDurationUnitForSeconds:(double)seconds {
    if (seconds >= 3600 && fabs(fmod(seconds, 3600)) < 0.000001) return 3600;
    if (seconds >= 60 && fabs(fmod(seconds, 60)) < 0.000001) return 60;
    return 1;
}

+ (NSString *)durationUnitNameForSeconds:(double)unitSeconds {
    if (unitSeconds >= 3600) return @"h";
    if (unitSeconds >= 60) return @"min";
    return @"s";
}

+ (NSString *)durationCommandValueForSeconds:(double)seconds unitSeconds:(double)unitSeconds {
    if (unitSeconds < 60) return [NSString stringWithFormat:@"%.10gs", seconds];
    double value = seconds / unitSeconds;
    NSString *text = [NSString stringWithFormat:@"%.6f", value];
    while ([text hasSuffix:@"0"]) text = [text substringToIndex:text.length - 1];
    if ([text hasSuffix:@"."]) text = [text substringToIndex:text.length - 1];
    return [text stringByAppendingString:unitSeconds >= 3600 ? @"h" : @"m"];
}

+ (BOOL)brightnessStepForCommand:(NSString *)command up:(BOOL *)up step:(NSString **)step {
    if (![command isKindOfClass:[NSString class]]) return NO;
    NSString *lower = [command lowercaseString];
    BOOL isUp = [lower hasPrefix:@"brightness up"];
    if (!isUp && ![lower hasPrefix:@"brightness down"]) return NO;
    NSUInteger prefixLength = isUp ? 14 : 16;
    if (up) *up = isUp;
    if (step) {
        *step = lower.length > prefixLength
            ? [[command substringFromIndex:prefixLength] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]
            : @"";
    }
    return YES;
}

- (NSString *)nameForCommand:(id)cmdId truncate:(BOOL)shouldTruncate {
    if ([cmdId isKindOfClass:[NSDictionary class]]) {
        NSDictionary *dict = (NSDictionary *)cmdId;
        if (dict[@"command"] && [dict[@"command"] isKindOfClass:[NSString class]]) {
            return [self nameForCommand:dict[@"command"] truncate:shouldTruncate];
        }
        NSString *type = [[dict[@"type"] description] lowercaseString];
        BOOL variableCondition = [[dict[@"conditionKey"] description] isEqualToString:@"variable"];
        if (variableCondition && ([type isEqualToString:@"if"] || [type isEqualToString:@"else_if"] || [type isEqualToString:@"repeat_while"])) {
            NSString *prefix = [type isEqualToString:@"else_if"] ? @"Else If" : [type isEqualToString:@"if"] ? @"If" : @"Repeat While";
            return [NSString stringWithFormat:@"%@ %@", prefix, RCVariableConditionText(dict)];
        }
        if ([type isEqualToString:@"if"] || [type isEqualToString:@"else_if"]) {
            NSString *conditionTitle = dict[@"conditionTitle"] ?: dict[@"conditionName"];
            NSString *expectedTitle = dict[@"expectedTitle"] ?: dict[@"expectedLabel"] ?: dict[@"expectedValue"];
            NSString *prefix = [type isEqualToString:@"else_if"] ? @"Else If" : @"If";
            NSString *condKey = dict[@"conditionKey"] ?: dict[@"conditionName"] ?: @"";
            if ([condKey isEqualToString:@"screen_text"]) {
                return [NSString stringWithFormat:@"%@ the Screen Shows \u201C%@\u201D", prefix, expectedTitle ?: @""];
            }
            if ([condKey isEqualToString:@"time_between"] || [conditionTitle.lowercaseString containsString:@"time"]) {
                return [NSString stringWithFormat:@"%@ Time is Between %@", prefix, expectedTitle ?: @"Time Range"];
            }
            if (conditionTitle.length > 0 && expectedTitle.length > 0) {
                return [NSString stringWithFormat:@"%@ %@ is %@", prefix, conditionTitle, expectedTitle];
            }
            NSString *legacy = dict[@"condition"] ?: @"Condition";
            return [NSString stringWithFormat:@"%@ %@", prefix, legacy];
        } else if ([type isEqualToString:@"else"]) {
            return @"Else";
        } else if ([type isEqualToString:@"repeat"]) {
            NSString *count = [dict[@"count"] description] ?: @"0";
            return [count isEqualToString:@"1"] ? @"Repeat 1 Time" : [NSString stringWithFormat:@"Repeat %@ Times", count]; // a number or "{times}"
        } else if ([type isEqualToString:@"repeat_while"]) {
            NSString *conditionTitle = dict[@"conditionTitle"] ?: @"Condition";
            NSString *expectedTitle = dict[@"expectedTitle"] ?: dict[@"expectedValue"] ?: @"";
            if ([dict[@"conditionKey"] isEqualToString:@"time_between"]) return [NSString stringWithFormat:@"Repeat While Time is Between %@", expectedTitle];
            return [NSString stringWithFormat:@"Repeat While %@ is %@", conditionTitle, expectedTitle];
        } else if ([type isEqualToString:@"end_repeat"]) {
            return @"End Repeat";
        } else if ([type isEqualToString:@"menu"]) {
            // Choose from Menu: its title, and how long it waits (0: until a pick)
            NSString *title = [dict[@"title"] description] ?: @"";
            double timeout = dict[@"timeout"] ? [dict[@"timeout"] doubleValue] : 10;
            NSString *wait = timeout > 0 ? [NSString stringWithFormat:@" (%.0f s)", timeout] : @"";
            return title.length ? [NSString stringWithFormat:@"Choose from Menu: %@%@", title, wait] : [@"Choose from Menu" stringByAppendingString:wait];
        } else if ([type isEqualToString:@"menu_option"]) {
            NSString *name = [dict[@"name"] description] ?: @"";
            return name.length ? name : @"Option";
        } else if ([type isEqualToString:@"end_menu"]) {
            return @"End Menu";
        } else if ([type isEqualToString:@"exit_repeat"]) {
            return @"Exit Repeat";
        } else if ([type isEqualToString:@"authenticate"]) {
            // Authenticate: Face ID or Touch ID, with the passcode unless it's left out
            BOOL passcode = dict[@"passcode"] ? [dict[@"passcode"] boolValue] : YES;
            NSString *text = [NSString stringWithFormat:@"Authenticate with %@%@", [RCConfigManager biometryName], passcode ? @" or Passcode" : @""];
            NSString *reason = [dict[@"reason"] description];
            if (reason.length) text = [NSString stringWithFormat:@"%@: %@", text, reason];
            if (shouldTruncate && text.length > 60) text = [[text substringToIndex:59] stringByAppendingString:@"…"];
            return text;
        } else if ([type isEqualToString:@"set_variable"]) {
            NSString *text = [RCConfigManager setVariableText:dict];
            if ([[dict[@"scope"] description] isEqualToString:@"run"]) text = [text stringByAppendingString:@" (this run)"];
            if (shouldTruncate && text.length > 60) text = [[text substringToIndex:59] stringByAppendingString:@"…"];
            return text;
        } else if ([type isEqualToString:@"wait_until"]) {
            NSString *conditionTitle = dict[@"conditionTitle"] ?: @"Condition";
            NSString *expectedTitle = dict[@"expectedTitle"] ?: dict[@"expectedValue"] ?: @"";
            NSInteger limit = [dict[@"timeout"] integerValue] > 0 ? [dict[@"timeout"] integerValue] : 60;
            NSString *limitText = limit % 60 == 0 && limit >= 60 ? [NSString stringWithFormat:@"%ld min", (long)(limit / 60)] : [NSString stringWithFormat:@"%ld s", (long)limit];
            if ([dict[@"timeout"] isKindOfClass:[NSString class]] && [dict[@"timeout"] rangeOfString:@"{"].location != NSNotFound) limitText = [dict[@"timeout"] stringByAppendingString:@" s"];
            NSString *thenStop = [[[dict[@"timeoutAction"] description] lowercaseString] isEqualToString:@"stop"] ? @", then stop" : @"";
            if ([dict[@"conditionKey"] isEqualToString:@"time_between"]) return [NSString stringWithFormat:@"Wait Until Time is Between %@ (up to %@%@)", expectedTitle, limitText, thenStop];
            if (variableCondition) return [NSString stringWithFormat:@"Wait Until %@ (up to %@%@)", RCVariableConditionText(dict), limitText, thenStop];
            return [NSString stringWithFormat:@"Wait Until %@ is %@ (up to %@%@)", conditionTitle, expectedTitle, limitText, thenStop];
        } else if ([type isEqualToString:@"end"] || [type isEqualToString:@"end_if"]) {
            return @"End If";
        }
        return @"Conditional Block";
    }
    
    if (![cmdId isKindOfClass:[NSString class]]) {
        return @"Unknown Action";
    }

    NSString *originalCmd = [(NSString *)cmdId stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([originalCmd hasPrefix:@"quickactions run "]) {
        NSDictionary *request = RCNativeQuickShortcutRequest(originalCmd);
        NSString *title = [request[@"title"] isKindOfClass:NSString.class] ? request[@"title"] : nil;
        NSString *app = [request[@"appName"] isKindOfClass:NSString.class] ? request[@"appName"] : nil;
        if (!app.length && [request[@"bundle"] isKindOfClass:NSString.class]) app = request[@"bundle"];
        return title.length ? [NSString stringWithFormat:@"%@: %@", app.length ? app : @"App Quick Action", title] : @"App Quick Action";
    }
    NSString *cmd = [originalCmd lowercaseString];
    NSString *addOnName = [RCAddOnCatalog nameForCommand:originalCmd];
    if (addOnName) return addOnName;
    NSDictionary *names = @{
        @"play": @"Play",
        @"pause": @"Pause",
        @"playpause": @"Play/Pause",
        @"next": @"Next Track",
        @"prev": @"Previous Track",
        @"volume up": @"Volume Up",
        @"volume down": @"Volume Down",
        @"brightness": @"Brightness",
        @"brightness status": @"Brightness",
        @"brightness up": @"Brightness Up",
        @"brightness down": @"Brightness Down",
        @"flashlight": @"Flashlight Toggle",
        @"flashlight on": @"Flashlight On",
        @"flashlight off": @"Flashlight Off",
        @"flashlight toggle": @"Flashlight Toggle",
        @"dance party": @"Dance Party",
        @"dance party toggle": @"Dance Party Toggle",
        @"dance party on": @"Dance Party On",
        @"dance party off": @"Dance Party Off",
        @"appearance dark": @"Appearance Dark",
        @"appearance light": @"Appearance Light",
        @"appearance toggle": @"Appearance Toggle",
        @"night shift on": @"Night Shift On",
        @"night shift off": @"Night Shift Off",
        @"night shift toggle": @"Night Shift Toggle",
        @"rotate lock": @"Rotate Lock",
        @"rotate unlock": @"Rotate Unlock",
        @"rotate toggle": @"Rotate Toggle",
        @"orientation set portrait": @"Orientation: Portrait",
        @"orientation set portrait up": @"Orientation: Portrait",
        @"orientation set landscape left": @"Orientation: Landscape Left",
        @"orientation set landscape": @"Orientation: Landscape Left",
        @"orientation set landscape right": @"Orientation: Landscape Right",
        @"orientation set portrait upside down": @"Orientation: Upside Down",
        @"orientation set upside down": @"Orientation: Upside Down",
        @"orientation set auto": @"Orientation: Auto",
        @"orientation rotate clockwise": @"Rotate Screen Clockwise",
        @"orientation rotate cw": @"Rotate Screen Clockwise",
        @"orientation rotate counterclockwise": @"Rotate Screen Counterclockwise",
        @"orientation rotate ccw": @"Rotate Screen Counterclockwise",
        @"safari close-tabs": @"Safari: Close All Tabs",
        @"safari close tabs": @"Safari: Close All Tabs",
        @"safari close all tabs": @"Safari: Close All Tabs",
        @"safari close-all-tabs": @"Safari: Close All Tabs",
        @"safari clear-history last-hour": @"Safari: Clear History (Last Hour)",
        @"safari clear-history today": @"Safari: Clear History (Today)",
        @"safari clear-history today-and-yesterday": @"Safari: Clear History (Today and Yesterday)",
        @"safari clear-history all-time": @"Safari: Clear History (All Time)",
        @"wifi on": @"WiFi On",
        @"wifi off": @"WiFi Off",
        @"wifi toggle": @"WiFi Toggle",
        @"wifi off until tomorrow": @"WiFi Off Until Tomorrow",
        @"wifi toggle until tomorrow": @"WiFi Toggle Until Tomorrow",
        @"cellular on": @"Cellular On",
        @"cellular off": @"Cellular Off",
        @"cellular toggle": @"Cellular Toggle",
        @"cell on": @"Cellular On",
        @"cell off": @"Cellular Off",
        @"cell toggle": @"Cellular Toggle",
        @"bluetooth on": @"Bluetooth On",
        @"bluetooth off": @"Bluetooth Off",
        @"bluetooth toggle": @"Bluetooth Toggle",
        @"bluetooth off until tomorrow": @"Bluetooth Off Until Tomorrow",
        @"bluetooth toggle until tomorrow": @"Bluetooth Toggle Until Tomorrow",
        @"bt toggle": @"Bluetooth Toggle",
        @"location on": @"Location Services On",
        @"location off": @"Location Services Off",
        @"location toggle": @"Location Services Toggle",
        @"nfc scanner resume": @"NFC Scanner Resume",
        @"nfc scanner pause": @"NFC Scanner Pause",
        @"nfc scanner toggle": @"NFC Scanner Toggle",
        @"button triggers pause 15": @"Button Triggers Pause 15 Minutes",
        @"button triggers pause 60": @"Button Triggers Pause 1 Hour",
        @"button triggers pause": @"Button Triggers Pause Until Resumed",
        @"button triggers resume": @"Button Triggers Resume",
        @"location status": @"Location Services Status",
        @"gps on": @"Location Services On",
        @"gps off": @"Location Services Off",
        @"gps toggle": @"Location Services Toggle",
        @"haptic": @"Haptic Feedback",
        @"screenshot": @"Screenshot",
        @"screenrecord": @"Screen Recording Toggle",
        @"screenrecord toggle": @"Screen Recording Toggle",
        @"screenrecord start": @"Start Screen Recording",
        @"screenrecord stop": @"Stop Screen Recording",
        @"screenrecord status": @"Screen Recording Status",
        @"snapper": @"Snapper: Open Area",
        @"snapper open": @"Snapper: Open Area",
        @"snapper freeze": @"Snapper: Freeze Screen",
        @"snapper instant": @"Snapper: Instant Snap",
        @"snapper close": @"Snapper: Close All",
        @"lock": @"Lock Device",
        @"unlock": @"Unlock Device (Ask for Passcode)",
        @"lock toggle": @"Lock Toggle (Ask for Passcode)",
        @"lock-toggle": @"Lock Toggle (Ask for Passcode)",
        @"unlock-passcode forget": @"Forget Saved Passcode",
        @"lock status": @"Lock Status",
        @"dnd on": @"Do Not Disturb On",
        @"dnd off": @"Do Not Disturb Off",
        @"dnd toggle": @"Do Not Disturb Toggle",
        @"focus off": @"Focus Off",
        @"widget refresh": @"Refresh Widgets",
        @"respring": @"Respring",
        @"safemode": @"Safe Mode",
        @"safe-mode": @"Safe Mode",
        @"safe_mode": @"Safe Mode",
        @"lpm on": @"Low Power Mode On",
        @"lpm off": @"Low Power Mode Off",
        @"lpm toggle": @"Low Power Mode Toggle",
        @"anc on": @"Noise Cancellation On",
        @"anc off": @"Noise Cancellation Off",
        @"anc transparency": @"Transparency Mode",
        @"airplay disconnect": @"Disconnect AirPlay",
        @"airplay iphone": ([UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPad ? @"Audio to iPad" : @"Audio to iPhone"),
        @"airplay speaker": ([UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPad ? @"Audio to iPad" : @"Audio to iPhone"),
        @"airplane on": @"Airplane On",
        @"airplane off": @"Airplane Off",
        @"airplane toggle": @"Airplane Toggle",
        @"handoff switch on": @"Automatic Switching On",
        @"handoff switch off": @"Automatic Switching Off",
        @"handoff switch toggle": @"Automatic Switching",
        @"handoff switch": @"Automatic Switching",
        @"low power on": @"Low Power Mode On",
        @"low power off": @"Low Power Mode Off",
        @"low power mode on": @"Low Power Mode On",
        @"low power mode off": @"Low Power Mode Off",
        @"low power toggle": @"Low Power Mode Toggle",
        @"low power mode toggle": @"Low Power Mode Toggle",
        @"autolock toggle": @"Auto-Lock Toggle",
        @"autolock 30s": @"Auto-Lock 30 Seconds",
        @"autolock 1m": @"Auto-Lock 1 Minute",
        @"autolock 2m": @"Auto-Lock 2 Minutes",
        @"autolock 3m": @"Auto-Lock 3 Minutes",
        @"autolock 4m": @"Auto-Lock 4 Minutes",
        @"autolock 5m": @"Auto-Lock 5 Minutes",
        @"autolock never": @"Auto-Lock Never (Off)",
        @"autolock off": @"Auto-Lock Never (Off)",
        @"watch theater": @"Watch Theater Mode Toggle",
        @"watch theater on": @"Watch Theater Mode On",
        @"watch theater off": @"Watch Theater Mode Off",
        @"watch theater toggle": @"Watch Theater Mode Toggle",
        @"watch silent": @"Watch Silent Mode Toggle",
        @"watch silent on": @"Watch Silent Mode On",
        @"watch silent off": @"Watch Silent Mode Off",
        @"watch silent toggle": @"Watch Silent Mode Toggle",
        @"watch wake": @"Watch Wake on Wrist Raise Toggle",
        @"watch wake on": @"Watch Wake on Wrist Raise On",
        @"watch wake off": @"Watch Wake on Wrist Raise Off",
        @"watch wake toggle": @"Watch Wake on Wrist Raise Toggle",
        @"watch water": @"Watch Water Lock Toggle",
        @"watch water on": @"Watch Water Lock On",
        @"watch water off": @"Watch Water Lock Off",
        @"watch water toggle": @"Watch Water Lock Toggle",
        @"watch alwayson": @"Watch Always On Toggle",
        @"watch alwayson on": @"Watch Always On On",
        @"watch alwayson off": @"Watch Always On Off",
        @"watch alwayson toggle": @"Watch Always On Toggle",
        @"mute toggle": @"Mute Toggle",
        @"mute on": @"Mute On",
        @"mute off": @"Mute Off",
        @"mute status": @"Mute Status",
        @"mute": @"Mute Toggle",
        @"siri": @"Activate Siri",
        @"accessibility shortcut": @"Accessibility Shortcut",
        @"home": @"Home Button",
        @"open control center": @"Open Control Center",
        @"spotlight": @"Spotlight",
        @"reachability": @"Reachability",
        @"control center": @"Open Control Center",
        @"open notification center": @"Open Notification Center",
        @"notification center": @"Open Notification Center",
        @"ldrestart": @"Soft Reboot (ldrestart)",
        @"userspace-reboot": @"Userspace Reboot",
        @"reboot": @"Reboot",
        @"reboot ask": @"Reboot",
        @"reboot now": @"Reboot Right Away",
        @"shutdown": @"Shut Down",
        @"shutdown ask": @"Shut Down",
        @"shutdown now": @"Shut Down Right Away",
        @"uicache": @"Refresh Icon Cache",
        @"player status": @"Player Status",
        @"switcher": @"App Switcher",
        @"previous app": @"Previous App",
        @"assistant talk": @"Ask RC Assistant (Talk)",
        @"assistant type": @"Ask RC Assistant (Type)",
        @"assistant chat": @"Ask RC Assistant (Chat)",
        @"ialazy backup": @"IAmLazy: Back Up Tweaks",
        @"last app": @"Previous App",
        @"kill current": @"Kill Current App",
        @"kill front": @"Kill Current App",
        @"kill foreground": @"Kill Current App",
        @"kill current app": @"Kill Current App",
        @"kill front app": @"Kill Current App",
        // Touch gestures
        @"swipeU": @"Swipe Up",
        @"swipeUp": @"Swipe Up",
        @"swipeD": @"Swipe Down",
        @"swipeDown": @"Swipe Down",
        @"swipeL": @"Swipe Left",
        @"swipeLeft": @"Swipe Left",
        @"swipeR": @"Swipe Right",
        @"swipeRight": @"Swipe Right",
        // System Vibration
        @"vibration silent-on": @"Silent Vibrate On",
        @"vibration silent-off": @"Silent Vibrate Off",
        @"vibration silent-toggle": @"Silent Vibrate Toggle",
        @"vibration silent-status": @"Silent Vibrate Status",
        @"vibration ring-on": @"Ring Vibrate On",
        @"vibration ring-off": @"Ring Vibrate Off",
        @"vibration ring-toggle": @"Ring Vibrate Toggle",
        @"vibration ring-status": @"Ring Vibrate Status",
        @"queuealbum": @"Queue Album AudioStream",
        @"queue album": @"Queue Album AudioStream",
        @"queueartist": @"Queue Artist AudioStream",
        @"queue artist": @"Queue Artist AudioStream",
        @"player queue album": @"Queue Album",
        @"player queue artist": @"Queue Artist",
        @"player like": @"Like Song",
        @"player love": @"Like Song",
        @"player transfer": @"Transfer Playback",
        @"player pull": @"Pull Playback",
        @"shuffleall": @"Shuffle All Songs",
        @"shuffle all songs": @"Shuffle All Songs",
        @"suffle all songs": @"Shuffle All Songs",
        @"deletesong": @"Delete Currently Playing Song",
        @"delete song": @"Delete Currently Playing Song",
        @"delete current song": @"Delete Currently Playing Song",
        @"sneakycam photo": @"SneakyCam Photo",
        @"sneakycam takephoto": @"SneakyCam Photo",
        @"sneakycam video": @"SneakyCam Video",
        @"sneakycam record": @"SneakyCam Video",
        @"sneakycam startstopvideo": @"SneakyCam Video",
        @"camera video 2x flash": @"Open Video Camera (2x, Flash)",
        @"camera video 2x": @"Open Video Camera (2x)",
        @"camera video flash": @"Open Video Camera (2x, Flash)",
        @"camera video 1x flash": @"Open Video Camera (1x, Flash)",
        @"camera video": @"Open Video Camera (2x)",
        @"open camera video 2x flash": @"Open Video Camera (2x, Flash)",
        @"open camera video 2x": @"Open Video Camera (2x)",
        @"open camera video flash": @"Open Video Camera (2x, Flash)",
        @"open camera video": @"Open Video Camera (2x)",
        @"camera 2x flash": @"Open Video Camera (2x, Flash)",
        @"camera 2x": @"Open Video Camera (2x)",
        @"open camera 2x flash": @"Open Video Camera (2x, Flash)",
        @"open camera 2x": @"Open Video Camera (2x)",
        @"camera photo 0.5x": @"Open Camera (Photo 0.5x)",
        @"camera photo 2x": @"Open Camera (Photo 2x)",
        @"camera photo": @"Open Camera (Photo)",
        @"camera portrait 2x": @"Open Camera (Portrait 2x)",
        @"camera portrait": @"Open Camera (Portrait)",
        @"camera front": @"Open Camera (Front Selfie)",
        @"camera selfie": @"Open Camera (Front Selfie)",
        @"camera slomo": @"Open Camera (Slo-Mo)",
        @"camera timelapse": @"Open Camera (Time-Lapse)",
        @"camera cinematic": @"Open Camera (Cinematic)",
        @"camera pano": @"Open Camera (Pano)",
        @"camera shutter": @"Camera Shutter / Snap",
        @"camera snap": @"Camera Shutter / Snap",
        @"camera record": @"Camera Record Toggle",
        @"camera record toggle": @"Camera Record Toggle"
    };
    
    NSString *result = names[cmd];
    
    if (!result) {
        BOOL brightnessUp = NO;
        NSString *brightnessStep = nil;
        if ([cmd hasPrefix:@"camera"] || [cmd hasPrefix:@"open camera"]) {
            NSString *low = [cmd lowercaseString];
            NSString *modeName = @"Photo";
            if ([low containsString:@"video"] || [low containsString:@"2x"]) modeName = @"Video";
            if ([low containsString:@"photo"]) modeName = @"Photo";
            if ([low containsString:@"portrait"]) modeName = @"Portrait";
            if ([low containsString:@"slomo"] || [low containsString:@"slo-mo"]) modeName = @"Slo-Mo";
            if ([low containsString:@"timelapse"] || [low containsString:@"time-lapse"]) modeName = @"Time-Lapse";
            if ([low containsString:@"pano"] || [low containsString:@"panorama"]) modeName = @"Pano";
            if ([low containsString:@"cinematic"]) modeName = @"Cinematic";
            
            NSMutableArray *details = [NSMutableArray array];
            if ([low containsString:@"front"] || [low containsString:@"selfie"]) [details addObject:@"Front"];
            
            NSRegularExpression *rx = [NSRegularExpression regularExpressionWithPattern:@"(\\d+(\\.\\d+)?)\\s*x" options:NSRegularExpressionCaseInsensitive error:nil];
            NSTextCheckingResult *m = [rx firstMatchInString:low options:0 range:NSMakeRange(0, low.length)];
            if (m) {
                [details addObject:[low substringWithRange:[m rangeAtIndex:0]]];
            } else if ([modeName isEqualToString:@"Video"] && ![low containsString:@"front"]) {
                [details addObject:@"2x"];
            }
            
            if ([low containsString:@"flash"] || [low containsString:@"torch"]) [details addObject:@"Flash"];
            if ([low containsString:@"record"]) [details addObject:@"Record"];
            if ([low containsString:@"snap"]) [details addObject:@"Snap"];
            
            NSString *detStr = (details.count > 0) ? [NSString stringWithFormat:@" (%@)", [details componentsJoinedByString:@", "]] : @"";
            result = [NSString stringWithFormat:@"Open Camera (%@%@)", modeName, detStr];
        } else if ([cmd hasPrefix:@"root "]) {
            result = [NSString stringWithFormat:@"[root] %@", [cmd substringFromIndex:5]];
        } else if ([cmd hasPrefix:@"rc-run "]) {
            NSString *payload = [originalCmd substringFromIndex:7];
            NSRange firstSpace = [payload rangeOfString:@" "];
            if (firstSpace.location != NSNotFound) {
                NSString *clientId = [payload substringToIndex:firstSpace.location];
                NSString *remoteCmd = [payload substringFromIndex:firstSpace.location + 1];
                NSDictionary *client = [self rcClientForId:clientId];
                NSString *clientName = client[@"name"] ?: client[@"host"] ?: @"Missing Client";
                NSString *remoteName = [self nameForCommand:remoteCmd truncate:NO];
                result = [NSString stringWithFormat:@"Remote %@: %@", clientName, remoteName.length > 0 ? remoteName : remoteCmd];
            } else {
                result = [NSString stringWithFormat:@"Remote: %@", payload];
            }
        } else if ([RCClearNotificationsCommand isClearCommand:originalCmd]) {
            RCClearNotificationsCommand *clearCmd = [RCClearNotificationsCommand commandWithString:originalCmd];
            result = [clearCmd singleLineSummaryWithResolver:^NSString *(NSString *bundleId) {
                return [self nameForBundleId:bundleId];
            }];
        } else if ([RCToneCommand isToneCommand:originalCmd]) {
            result = [[RCToneCommand commandWithString:originalCmd] singleLineSummary] ?: @"Play Tone";
        } else if ([RCAppNotificationsCommand isAppNotificationsCommand:originalCmd]) {
            RCAppNotificationsCommand *anCmd = [RCAppNotificationsCommand commandWithString:originalCmd];
            result = [anCmd singleLineSummaryWithResolver:^NSString *(NSString *bundleId) {
                return [self nameForBundleId:bundleId];
            }];
        } else if ([RCHapticPattern isHapticCommand:originalCmd]) {
            result = [@"Haptic Feedback " stringByAppendingString:[RCHapticPattern displayName:[RCHapticPattern patternForCommand:originalCmd]]];
        } else if ([RCTimerCommand isTimerCommand:originalCmd]) {
            result = [[RCTimerCommand commandWithString:originalCmd] singleLineSummary] ?: @"Timer";
        } else if ([RCDevAnnotateAction isDevAnnotateCommand:originalCmd]) {
            result = [RCDevAnnotateAction displayTitleForActionString:originalCmd];
        } else if ([cmd hasPrefix:@"http-request"]) {
            NSDictionary *components = [RCHTTPAction componentsFromActionString:originalCmd];
            if (components) {
                NSString *method = components[@"method"] ?: @"GET";
                NSString *url = components[@"url"] ?: @"";
                result = [NSString stringWithFormat:@"%@ %@", method, url];
            } else {
                result = @"REST API Call";
            }
        } else if ([cmd hasPrefix:@"ssh-run "]) {
            NSString *payload = [originalCmd substringFromIndex:8];
            NSRange firstSpace = [payload rangeOfString:@" "];
            if (firstSpace.location != NSNotFound) {
                NSString *hostId = [payload substringToIndex:firstSpace.location];
                NSString *remoteCmd = [payload substringFromIndex:firstSpace.location + 1];
                NSDictionary *host = [self sshHostForId:hostId];
                NSString *hostName = host[@"name"] ?: host[@"host"] ?: @"SSH";
                result = [NSString stringWithFormat:@"SSH %@: %@", hostName, remoteCmd];
            } else {
                result = [NSString stringWithFormat:@"SSH: %@", payload];
            }
        } else if ([cmd hasPrefix:@"exec-root "]) {
            result = [NSString stringWithFormat:@"[root] %@", [cmd substringFromIndex:10]];
        } else if ([cmd hasPrefix:@"exec "]) {
            result = [cmd substringFromIndex:5];
        } else if ([cmd hasPrefix:@"delay "]) {
            result = [NSString stringWithFormat:@"Delay %@", [RCConfigManager durationTextForCommandValue:[cmd substringFromIndex:6]]];
        } else if ([cmd hasPrefix:@"unlock "]) {
            result = [RCConfigManager commandUnlocksWithPasscode:cmd] ? @"Unlock Device (Saved Passcode)" : @"Unlock Device (Ask for Passcode)";
        } else if ([cmd hasPrefix:@"lock-toggle "] || [cmd hasPrefix:@"lock toggle "]) {
            result = [RCConfigManager commandUnlocksWithPasscode:cmd] ? @"Lock Toggle (Saved Passcode)" : @"Lock Toggle (Ask for Passcode)";
        } else if ([cmd hasPrefix:@"stop trigger "]) {
            result = [NSString stringWithFormat:@"Stop %@", [self displayNameForTrigger:[cmd substringFromIndex:13]]];
        } else if ([cmd hasPrefix:@"bt connect "] || [cmd hasPrefix:@"bluetooth connect "]) {
            NSString *val = [cmd hasPrefix:@"bluetooth connect "] ? [cmd substringFromIndex:18] : [cmd substringFromIndex:11];
            result = [NSString stringWithFormat:@"Connect %@", val];
        } else if ([cmd hasPrefix:@"bt disconnect "] || [cmd hasPrefix:@"bluetooth disconnect "]) {
            NSString *val = [cmd hasPrefix:@"bluetooth disconnect "] ? [cmd substringFromIndex:21] : [cmd substringFromIndex:14];
            result = [NSString stringWithFormat:@"Disconnect %@", val];
        } else if ([RCWidgetShowViewController titleForCommand:originalCmd]) {
            result = [RCWidgetShowViewController titleForCommand:originalCmd];
        } else if ([RCWidgetLookViewController titleForCommand:originalCmd]) {
            result = [RCWidgetLookViewController titleForCommand:originalCmd];
        } else if ([RCSettingsPages pageNameInCommand:originalCmd]) {
            NSString *page = [RCSettingsPages pageNameInCommand:originalCmd];
            result = [@"Open Settings: " stringByAppendingString:[RCSettingsPages pageNamed:page][@"name"] ?: page];
        } else if ([cmd hasPrefix:@"focus on "]) {
            result = [NSString stringWithFormat:@"Turn On %@", RCFocusTitle([cmd substringFromIndex:9])];
        } else if ([cmd hasPrefix:@"focus toggle "]) {
            result = [NSString stringWithFormat:@"Toggle %@", RCFocusTitle([cmd substringFromIndex:13])];
        } else if ([cmd hasPrefix:@"airplay connect "]) {
            NSString *val = [cmd substringFromIndex:16];
            if ([val containsString:@" # "]) {
                val = [val componentsSeparatedByString:@" # "].lastObject;
            }
            result = [NSString stringWithFormat:@"Connect %@", val];
        } else if ([cmd hasPrefix:@"airplay disconnect"]) {
            result = @"Disconnect Airplay";
        } else if ([cmd hasPrefix:@"watch face "]) {
            NSString *val = [[originalCmd substringFromIndex:11] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            NSString *lowVal = [val lowercaseString];
            if ([lowVal isEqualToString:@"next"]) result = @"Next Watch Face";
            else if ([lowVal isEqualToString:@"prev"] || [lowVal isEqualToString:@"previous"]) result = @"Previous Watch Face";
            else {
                NSRange hash = [val rangeOfString:@" # "];
                if (hash.location != NSNotFound) val = [val substringFromIndex:NSMaxRange(hash)];
                result = val.length ? [NSString stringWithFormat:@"Watch Face: %@", val] : @"Switch Watch Face";
            }
        } else if ([cmd hasPrefix:@"set-vol "]) {
            result = [NSString stringWithFormat:@"Set Volume %@", [cmd substringFromIndex:8]];
        } else if ([cmd hasPrefix:@"night shift warmth "]) {
            result = [NSString stringWithFormat:@"Set Night Shift Warmth %@", [cmd substringFromIndex:19]];
        } else if ([cmd hasPrefix:@"ringer volume "]) {
            result = [NSString stringWithFormat:@"Set Ringer Volume %@", [cmd substringFromIndex:14]];
        } else if ([RCConfigManager brightnessStepForCommand:originalCmd up:&brightnessUp step:&brightnessStep]) {
            NSString *direction = brightnessUp ? @"Up" : @"Down";
            result = brightnessStep.length ? [NSString stringWithFormat:@"Brightness %@ %@%%", direction, brightnessStep]
                                           : [NSString stringWithFormat:@"Brightness %@", direction];
        } else if ([cmd hasPrefix:@"brightness "]) {
            result = [NSString stringWithFormat:@"Set Brightness %@", [cmd substringFromIndex:11]];
        } else if ([cmd hasPrefix:@"orientation set "] && cmd.length > 16) {
            result = [NSString stringWithFormat:@"Orientation: %@", [[originalCmd substringFromIndex:16] capitalizedString]];
        } else if ([cmd hasPrefix:@"flashlight "] && ![[cmd lowercaseString] hasSuffix:@"on"] && ![[cmd lowercaseString] hasSuffix:@"off"] && ![[cmd lowercaseString] hasSuffix:@"toggle"]) {
            result = [NSString stringWithFormat:@"Flashlight %@%%", [cmd substringFromIndex:11]];
        } else if ([cmd hasPrefix:@"flash "] && ![[cmd lowercaseString] hasSuffix:@"on"] && ![[cmd lowercaseString] hasSuffix:@"off"] && ![[cmd lowercaseString] hasSuffix:@"toggle"]) {
            result = [NSString stringWithFormat:@"Flashlight %@%%", [cmd substringFromIndex:6]];
        } else if ([cmd hasPrefix:@"shortcut:"]) {
            result = [NSString stringWithFormat:@"Run %@", [RCConfigManager shortcutNameForAction:cmd silent:NULL input:NULL]];
        } else if ([RCNotifyCommand isNotifyCommand:originalCmd]) {
            result = [[RCNotifyCommand commandWithString:originalCmd] titleAndMessageString];
        } else if ([cmd hasPrefix:@"toast "] || [cmd isEqualToString:@"toast"]) {
            NSString *argString = originalCmd.length > 5 ? [[originalCmd substringFromIndex:5] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] : @"";
            NSString *firstArg = nil;
            if ([argString hasPrefix:@"\""]) {
                NSRange nextQuote = [argString rangeOfString:@"\"" options:0 range:NSMakeRange(1, argString.length - 1)];
                if (nextQuote.location != NSNotFound) {
                    firstArg = [argString substringWithRange:NSMakeRange(1, nextQuote.location - 1)];
                } else {
                    firstArg = [argString substringFromIndex:1];
                }
            } else {
                NSRange firstSpace = [argString rangeOfString:@" "];
                if (firstSpace.location != NSNotFound) {
                    firstArg = [argString substringToIndex:firstSpace.location];
                } else {
                    firstArg = argString;
                }
            }
            firstArg = [firstArg stringByReplacingOccurrencesOfString:@"\\\"" withString:@"\""];
            if (firstArg.length > 0) {
                result = [NSString stringWithFormat:@"Notification Banner %@", firstArg];
            } else {
                result = @"Notification Banner";
            }
        } else if ([cmd hasPrefix:@"snapper "] || [cmd isEqualToString:@"snapper"]) {
            NSString *sub = [cmd hasPrefix:@"snapper "] ? [cmd substringFromIndex:8] : @"";
            if ([sub isEqualToString:@"freeze"]) result = @"Snapper: Freeze Screen";
            else if ([sub isEqualToString:@"instant"]) result = @"Snapper: Instant Snap";
            else if ([sub isEqualToString:@"close"]) result = @"Snapper: Close All";
            else result = @"Snapper: Open Area";
        } else if ([cmd hasPrefix:@"ha "] || [cmd isEqualToString:@"ha"]) {
            NSString *raw = [cmd hasPrefix:@"ha "] ? [cmd substringFromIndex:3] : @"";
            NSArray *parts = [raw componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            NSMutableArray *cleanParts = [NSMutableArray array];
            for (NSString *p in parts) {
                if (p.length > 0) [cleanParts addObject:p];
            }
            NSString *subCmd = cleanParts.firstObject ? [(NSString *)cleanParts.firstObject lowercaseString] : @"";
            
            NSString *(^formatEntity)(NSString *) = ^(NSString *eid) {
                if (!eid.length) return @"";
                NSArray *p = [eid componentsSeparatedByString:@"."];
                if (p.count > 1) {
                    NSString *name = [p[1] stringByReplacingOccurrencesOfString:@"_" withString:@" "];
                    NSMutableArray *words = [NSMutableArray array];
                    for (NSString *w in [name componentsSeparatedByString:@" "]) {
                        if (w.length > 0) {
                            [words addObject:[NSString stringWithFormat:@"%@%@", [[w substringToIndex:1] uppercaseString], [w substringFromIndex:1]]];
                        }
                    }
                    return [words componentsJoinedByString:@" "];
                }
                return eid;
            };

            if ([subCmd isEqualToString:@"toggle"] && cleanParts.count > 1) {
                NSString *eid = cleanParts[1];
                result = [NSString stringWithFormat:@"Toggle %@", formatEntity(eid)];
            } else if ([subCmd isEqualToString:@"turn_on"] && cleanParts.count > 1) {
                NSString *eid = cleanParts[1];
                result = [NSString stringWithFormat:@"%@ On", formatEntity(eid)];
            } else if ([subCmd isEqualToString:@"turn_off"] && cleanParts.count > 1) {
                NSString *eid = cleanParts[1];
                result = [NSString stringWithFormat:@"%@ Off", formatEntity(eid)];
            } else if ([subCmd isEqualToString:@"call"] && cleanParts.count > 1) {
                NSString *service = cleanParts[1];
                NSString *eid = cleanParts.count > 2 ? cleanParts[2] : @"";
                NSString *verb = [service componentsSeparatedByString:@"."].lastObject;
                NSString *domain = [service componentsSeparatedByString:@"."].firstObject;
                NSString *name = formatEntity(eid);
                if (name.length && [domain isEqualToString:@"scene"]) {
                    result = [NSString stringWithFormat:@"Activate %@", name];
                } else if (name.length && [domain isEqualToString:@"script"]) {
                    result = [NSString stringWithFormat:@"Run %@", name];
                } else if (name.length && [verb isEqualToString:@"trigger"]) {
                    result = [NSString stringWithFormat:@"Trigger %@", name];
                } else if ([verb isEqualToString:@"toggle"] && name.length) {
                    result = [NSString stringWithFormat:@"Toggle %@", name];
                } else if ([verb isEqualToString:@"turn_on"] && name.length) {
                    result = [NSString stringWithFormat:@"%@ On", name];
                } else if ([verb isEqualToString:@"turn_off"] && name.length) {
                    result = [NSString stringWithFormat:@"%@ Off", name];
                } else if (name.length) {
                    NSString *readable = [verb stringByReplacingOccurrencesOfString:@"_" withString:@" "];
                    result = [NSString stringWithFormat:@"%@ · %@", name, readable];
                } else {
                    NSString *readable = [verb stringByReplacingOccurrencesOfString:@"_" withString:@" "];
                    result = [NSString stringWithFormat:@"HA %@", [readable capitalizedString]];
                }
            } else {
                result = [NSString stringWithFormat:@"HA: %@", raw.length ? raw : @"Control"];
            }
        } else if ([cmd hasPrefix:@"km "] || [cmd isEqualToString:@"km"]) {
            NSString *raw = [originalCmd length] >= 3 ? [[originalCmd substringFromIndex:3] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] : @"";
            if ([[raw lowercaseString] hasPrefix:@"trigger "]) {
                NSString *afterTrigger = [[raw substringFromIndex:8] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
                NSString *macro = nil;
                NSString *val = nil;
                if ([afterTrigger hasPrefix:@"\""]) {
                    NSRange endQuote = [afterTrigger rangeOfString:@"\"" options:0 range:NSMakeRange(1, afterTrigger.length - 1)];
                    if (endQuote.location != NSNotFound) {
                        macro = [afterTrigger substringWithRange:NSMakeRange(1, endQuote.location - 1)];
                        NSString *rem = [[afterTrigger substringFromIndex:endQuote.location + 1] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
                        if (rem.length > 0) {
                            if ([rem hasPrefix:@"\""] && [rem hasSuffix:@"\""] && rem.length >= 2) {
                                val = [rem substringWithRange:NSMakeRange(1, rem.length - 2)];
                            } else {
                                val = rem;
                            }
                        }
                    }
                }
                if (!macro) {
                    NSArray *p = [afterTrigger componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
                    NSMutableArray *cp = [NSMutableArray array];
                    for (NSString *item in p) { if (item.length > 0) [cp addObject:item]; }
                    if (cp.count > 0) {
                        macro = cp[0];
                        if (cp.count > 1) {
                            val = [[cp subarrayWithRange:NSMakeRange(1, cp.count - 1)] componentsJoinedByString:@" "];
                        }
                    }
                }
                if (macro.length > 0) {
                    NSString *displayMacro = [self nameForKMMacroUid:macro] ?: macro;
                    result = val.length > 0 ? [NSString stringWithFormat:@"%@ (%@)", displayMacro, val] : [NSString stringWithFormat:@"%@", displayMacro];
                } else {
                    result = @"KM Trigger";
                }
            } else if ([[raw lowercaseString] hasPrefix:@"url "]) {
                result = [NSString stringWithFormat:@"KM URL: %@", [raw substringFromIndex:4]];
            } else if (raw.length > 0) {
                result = [NSString stringWithFormat:@"%@", raw];
            } else {
                result = @"Keyboard Maestro";
            }
        } else if ([cmd hasPrefix:@"mqtt "] || [cmd isEqualToString:@"mqtt"]) {
            NSString *raw = [cmd hasPrefix:@"mqtt "] ? [cmd substringFromIndex:5] : @"";
            raw = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if ([raw hasPrefix:@"pub "] || [raw hasPrefix:@"publish "]) {
                NSString *args = [raw hasPrefix:@"publish "] ? [raw substringFromIndex:8] : [raw substringFromIndex:4];
                args = [args stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
                NSArray *parts = [args componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
                NSMutableArray *clean = [NSMutableArray array];
                for (NSString *p in parts) { if (p.length > 0) [clean addObject:p]; }
                if (clean.count > 0) {
                    NSString *topic = clean[0];
                    if (clean.count > 1) {
                        NSString *payload = [[clean subarrayWithRange:NSMakeRange(1, clean.count - 1)] componentsJoinedByString:@" "];
                        result = [NSString stringWithFormat:@"MQTT: %@ (%@)", topic, payload];
                    } else {
                        result = [NSString stringWithFormat:@"MQTT: %@", topic];
                    }
                } else {
                    result = @"MQTT Publish";
                }
            } else if (raw.length > 0) {
                result = [NSString stringWithFormat:@"MQTT: %@", raw];
            } else {
                result = @"MQTT";
            }
        } else if ([cmd hasPrefix:@"Lua "] || [cmd hasPrefix:@"lua_eval "] || [cmd hasPrefix:@"lua-eval "] || [cmd hasPrefix:@"lua "] || [cmd hasPrefix:@"lua:"]) {
            result = @"Lua Script";
        } else if ([cmd hasPrefix:@"spotify "]) {
            result = @"Spotify";
        // Touch gestures with coordinates
        } else if ([RCScreenActions nameForCommand:originalCmd]) {
            result = [RCScreenActions nameForCommand:originalCmd]; // the text as typed, not lowercased
        } else if ([cmd isEqualToString:@"scan camera"] || [cmd hasPrefix:@"scan camera "]) {
            result = @"Scan Text from Camera";
        } else if ([cmd isEqualToString:@"scan photo"] || [cmd hasPrefix:@"scan photo "]) {
            result = @"Scan Text from Photo";
        } else if ([cmd isEqualToString:@"scan clipboard"]) {
            result = @"Scan Text from Clipboard";
        } else if ([cmd hasPrefix:@"scan file "]) {
            result = @"Scan Text from File";
        } else if ([cmd hasPrefix:@"gesture record-toggle"]) {
            result = @"Record Gesture";
        } else if ([RCGesturesViewController gestureForCommand:originalCmd]) {
            NSString *name = [RCGesturesViewController gestureForCommand:originalCmd]; // as named, not lowercased
            double speed = [RCGesturesViewController speedForCommand:originalCmd];
            result = [NSString stringWithFormat:@"Gesture: %@", name.length ? name : @"Latest Recording"];
            if (fabs(speed - 1) > 0.01) result = [result stringByAppendingFormat:@" at %@", [RCGesturesViewController titleForSpeed:speed]];
        } else if ([cmd hasPrefix:@"tap "]) {
            NSString *coords = [[cmd substringFromIndex:4] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            result = [NSString stringWithFormat:@"Tap at %@", coords];
        } else if ([cmd hasPrefix:@"hold "]) {
            NSString *coords = [[cmd substringFromIndex:5] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            result = [NSString stringWithFormat:@"Hold at %@", coords];
        } else if ([cmd hasPrefix:@"swipe "]) {
            NSString *coords = [[cmd substringFromIndex:6] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            result = [NSString stringWithFormat:@"Swipe %@", coords];
        } else if ([cmd hasPrefix:@"uiopen "]) {
            NSString *bundleId = [cmd substringFromIndex:7];
            Class LSProxy = NSClassFromString(@"LSApplicationProxy");
            if (LSProxy) {
                id app = [LSProxy performSelector:@selector(applicationProxyForIdentifier:) withObject:bundleId];
                if (app) {
                    NSString *appName = [app performSelector:@selector(localizedName)];
                    if (appName) {
                        result = [NSString stringWithFormat:@"Open %@", appName];
                    } else {
                       result = [NSString stringWithFormat:@"Open %@", bundleId];
                    }
                } else {
                    result = [NSString stringWithFormat:@"Open %@", bundleId];
                }
            } else {
                result = [NSString stringWithFormat:@"Open %@", bundleId];
            }
        } else if ([cmd isEqualToString:@"kill current"] || [cmd isEqualToString:@"kill front"] ||
                   [cmd isEqualToString:@"kill foreground"] || [cmd isEqualToString:@"kill current app"] ||
                   [cmd isEqualToString:@"kill front app"]) {
            result = @"Kill Current App";
        } else if ([cmd hasPrefix:@"kill "]) {
            NSString *bundleId = [cmd substringFromIndex:5];
            Class LSProxy = NSClassFromString(@"LSApplicationProxy");
            if (LSProxy) {
                id app = [LSProxy performSelector:@selector(applicationProxyForIdentifier:) withObject:bundleId];
                if (app) {
                    NSString *appName = [app performSelector:@selector(localizedName)];
                    if (appName) {
                        result = [NSString stringWithFormat:@"Kill %@", appName];
                    } else {
                       result = [NSString stringWithFormat:@"Kill %@", bundleId];
                    }
                } else {
                    result = [NSString stringWithFormat:@"Kill %@", bundleId];
                }
            } else {
                result = [NSString stringWithFormat:@"Kill %@", bundleId];
            }
        } else {
            // A switch command the list has no fixed name for, such as "ringer toggle": name it
            // the way the action editor and the Web UI do, "Silent Mode Toggle"
            NSDictionary *toggle = [self toggleInfoForCommand:originalCmd];
            NSString *toggleName = toggle[@"name"];
            if (toggleName.length) {
                NSString *value = toggle[@"currentDisplaySuffix"];
                result = value.length ? [NSString stringWithFormat:@"%@ %@", toggleName, value] : toggleName;
            } else {
                result = originalCmd;
            }
        }
    }
    
    // Final truncation to keep the detail labels from overflowing
    // Use middle truncation: "Start...End"
    if (shouldTruncate && result.length > 40) {
        result = [[result substringToIndex:37] stringByAppendingString:@"..."];
    }
    
    return result;
}

- (NSString *)nameForBundleId:(NSString *)bundleId {
    if (!bundleId || bundleId.length == 0) return nil;
    
    Class LSProxy = NSClassFromString(@"LSApplicationProxy");
    if (LSProxy) {
        id app = [LSProxy performSelector:@selector(applicationProxyForIdentifier:) withObject:bundleId];
        if (app) {
            return [app performSelector:@selector(localizedName)];
        }
    }
    return nil;
}

- (NSString *)iconForCommand:(id)cmdId {
    if ([cmdId isKindOfClass:[NSDictionary class]]) {
        NSDictionary *dict = (NSDictionary *)cmdId;
        if (dict[@"command"] && [dict[@"command"] isKindOfClass:[NSString class]]) {
            return [self iconForCommand:dict[@"command"]];
        }
        NSString *type = [[dict[@"type"] description] lowercaseString];
        if ([type isEqualToString:@"if"] || [type isEqualToString:@"else_if"] || [type isEqualToString:@"else"]) {
            return @"arrow.triangle.branch";
        } else if ([type isEqualToString:@"repeat"] || [type isEqualToString:@"repeat_while"]) {
            return @"repeat";
        } else if ([type isEqualToString:@"end"] || [type isEqualToString:@"end_if"] || [type isEqualToString:@"end_repeat"] || [type isEqualToString:@"end_menu"]) {
            return @"arrow.turn.up.left";
        } else if ([type isEqualToString:@"menu"]) {
            return @"list.bullet.rectangle";
        } else if ([type isEqualToString:@"menu_option"]) {
            NSString *icon = [dict[@"icon"] description];
            return icon.length && [UIImage systemImageNamed:icon] ? icon : @"smallcircle.fill.circle";
        } else if ([type isEqualToString:@"exit_repeat"]) {
            return @"arrow.right.to.line";
        } else if ([type isEqualToString:@"authenticate"]) {
            return [RCConfigManager hasHomeButton] ? @"touchid" : @"faceid";
        } else if ([type isEqualToString:@"set_variable"]) {
            return @"x.squareroot";
        } else if ([type isEqualToString:@"wait_until"]) {
            return @"hourglass";
        }
        return @"square.grid.2x2";
    }

    NSString *addOnIcon = [RCAddOnCatalog iconForCommand:cmdId];
    if (addOnIcon) return addOnIcon;
    NSString *cmd = [[(NSString *)cmdId stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] lowercaseString];
    if ([RCDevAnnotateAction isDevAnnotateCommand:cmd]) return @"viewfinder";
    if ([cmd hasPrefix:@"rc-run "]) return @"iphone.radiowaves.left.and.right";
    if ([cmd hasPrefix:@"ssh-run "] || [cmd hasPrefix:@"ssh "]) return @"terminal.fill";
    if ([cmd hasPrefix:@"http-request"]) return @"network";
    if ([cmd hasPrefix:@"handoff switch"]) return @"headphones";
    if ([cmd isEqualToString:@"camera record"]) return @"video.circle.fill";
    if ([cmd isEqualToString:@"camera shutter"]) return @"camera.circle.fill";
    if ([cmd hasPrefix:@"camera"] || [cmd hasPrefix:@"open camera"]) {
        if ([cmd containsString:@"flash"] || [cmd containsString:@"torch"]) return @"bolt.fill";
        if ([cmd containsString:@"front"] || [cmd containsString:@"selfie"]) return @"person.fill";
        if ([cmd containsString:@"portrait"]) return @"person.crop.square";
        if ([cmd containsString:@"video"] || [cmd containsString:@"slomo"] || [cmd containsString:@"timelapse"] || [cmd containsString:@"cinematic"] || [cmd containsString:@"2x"]) return @"video.fill";
        return @"camera.fill";
    }
    if ([cmd hasPrefix:@"sneakycam photo"] || [cmd isEqualToString:@"sneakycam takephoto"]) return @"camera.aperture";
    if ([cmd hasPrefix:@"sneakycam video"] || [cmd isEqualToString:@"sneakycam record"] || [cmd isEqualToString:@"sneakycam startstopvideo"]) return @"eye.slash.fill";
    if ([cmd hasPrefix:@"snapper freeze"]) return ([UIImage systemImageNamed:@"snowflake"] ? @"snowflake" : @"thermometer.snowflake"); // snowflake is iOS 15+
    if ([cmd hasPrefix:@"snapper instant"]) return @"bolt.fill";
    if ([cmd hasPrefix:@"snapper close"]) return @"xmark.rectangle.fill";
    if ([cmd hasPrefix:@"snapper"]) return @"crop";
    if ([cmd hasPrefix:@"ha "] || [cmd isEqualToString:@"ha"]) return @"house.fill";
    if ([cmd hasPrefix:@"km "] || [cmd isEqualToString:@"km"]) return @"command";
    if ([cmd hasPrefix:@"mqtt "] || [cmd isEqualToString:@"mqtt"]) return @"dot.radiowaves.left.and.right";
    if ([cmd hasPrefix:@"toast"]) return @"text.bubble.fill";
    if ([RCClearNotificationsCommand isClearCommand:cmd]) return @"bell.slash.fill";
    if ([RCToneCommand isToneCommand:cmd]) {
        RCToneCommand *toneCmd = [RCToneCommand commandWithString:cmd];
        return toneCmd.isStop ? @"speaker.slash.fill" : @"music.note";
    }
    if ([RCAppNotificationsCommand isAppNotificationsCommand:cmd]) {
        RCAppNotificationsCommand *anCmd = [RCAppNotificationsCommand commandWithString:cmd];
        if ([anCmd.mode isEqualToString:@"unmute"]) return @"bell.fill";
        return [UIImage systemImageNamed:@"bell.badge.slash.fill"] ? @"bell.badge.slash.fill" : @"bell.slash.fill";
    }
    if ([RCTimerCommand isTimerCommand:cmd]) return @"timer";
    if ([cmd hasPrefix:@"notify "]) return @"bell.badge.fill";
    if ([cmd hasPrefix:@"root "] || [cmd hasPrefix:@"exec-root "]) return @"terminal.fill";
    if ([cmd hasPrefix:@"exec "]) return @"terminal.fill";
    if ([cmd hasPrefix:@"delay "]) return @"hourglass";
    if ([cmd hasPrefix:@"stop trigger "]) return @"stop.circle";
    if ([cmd hasPrefix:@"bt connect "] || [cmd hasPrefix:@"bluetooth connect "]) return @"link";
    if ([cmd hasPrefix:@"bt disconnect "] || [cmd hasPrefix:@"bluetooth disconnect "]) return @"xmark.circle";
    if ([cmd hasPrefix:@"airplay connect "]) return @"airplayaudio";
    if ([cmd isEqualToString:@"airplay iphone"] || [cmd isEqualToString:@"airplay speaker"]) return @"iphone";
    if ([cmd isEqualToString:@"watch theater"] || [cmd hasPrefix:@"watch theater "]) {
        if ([cmd hasSuffix:@" off"]) return ([UIImage systemImageNamed:@"theatermasks"] ? @"theatermasks" : @"applewatch");
        return ([UIImage systemImageNamed:@"theatermasks.fill"] ? @"theatermasks.fill" : @"applewatch");
    }
    if ([cmd isEqualToString:@"watch silent"] || [cmd hasPrefix:@"watch silent "]) {
        return [cmd hasSuffix:@" off"] ? @"bell" : @"bell.slash.fill";
    }
    if ([cmd isEqualToString:@"watch wake"] || [cmd hasPrefix:@"watch wake "]) {
        return [cmd hasSuffix:@" off"] ? @"hand.raised" : @"hand.raised.fill";
    }
    if ([cmd isEqualToString:@"watch water"] || [cmd hasPrefix:@"watch water "]) {
        NSString *sym = [cmd hasSuffix:@" off"] ? @"drop" : @"drop.fill";
        return ([UIImage systemImageNamed:sym] ? sym : @"applewatch");
    }
    if ([cmd isEqualToString:@"watch alwayson"] || [cmd hasPrefix:@"watch alwayson "]) {
        return [cmd hasSuffix:@" off"] ? @"sun.max" : @"sun.max.fill";
    }
    if ([cmd hasPrefix:@"watch face"]) return ([UIImage systemImageNamed:@"applewatch.watchface"] ? @"applewatch.watchface" : @"applewatch");
    if ([cmd hasPrefix:@"focus "]) return @"moon.circle";
    if ([cmd hasPrefix:@"widget show "] || [cmd hasPrefix:@"widget next"] || [cmd hasPrefix:@"widget previous"]) return @"square.stack.3d.up.fill";
    if ([cmd hasPrefix:@"widget icon "] || [cmd hasPrefix:@"widget color "] || [cmd hasPrefix:@"widget reset "]) return @"paintpalette.fill";
    if ([cmd hasPrefix:@"open settings "]) return @"gear";
    if ([cmd hasPrefix:@"shortcut:"]) return @"wand.and.stars";
    if ([cmd hasPrefix:@"set-vol "]) return @"slider.horizontal.3";
    if ([cmd hasPrefix:@"ringer volume "]) return @"bell.fill";
    if ([cmd hasPrefix:@"night shift warmth"]) return @"thermometer.sun.fill";
    if ([cmd hasPrefix:@"ringer "]) return @"bell.slash.fill";
    if ([RCHapticPattern isHapticCommand:cmd]) return @"hand.tap.fill";
    if ([cmd hasPrefix:@"haptics "]) return @"iphone.radiowaves.left.and.right";
    if ([cmd hasPrefix:@"brightness down"]) return ([UIImage systemImageNamed:@"sun.min.fill"] ? @"sun.min.fill" : @"sun.max.fill");
    if ([cmd isEqualToString:@"brightness"] || [cmd isEqualToString:@"brightness status"] || [cmd hasPrefix:@"brightness "]) return @"sun.max.fill";
    if ([cmd hasPrefix:@"orientation rotate "]) {
        BOOL ccw = [cmd containsString:@"counter"] || [cmd hasSuffix:@"ccw"] || [cmd containsString:@"anti"];
        NSString *name = ccw ? @"rotate.left" : @"rotate.right";
        return [UIImage systemImageNamed:name] ? name : @"rotate.right";
    }
    if ([cmd hasPrefix:@"orientation set "]) {
        if ([cmd containsString:@"landscape"]) return ([UIImage systemImageNamed:@"rectangle.landscape.rotate"] ? @"rectangle.landscape.rotate" : @"rotate.right");
        if ([cmd containsString:@"auto"]) return ([UIImage systemImageNamed:@"gyroscope"] ? @"gyroscope" : @"rotate.right");
        return ([UIImage systemImageNamed:@"rectangle.portrait.rotate"] ? @"rectangle.portrait.rotate" : @"rotate.right");
    }
    if ([cmd hasPrefix:@"safari clear-history"] || [cmd hasPrefix:@"safari clear history"]) return @"clock.arrow.circlepath";
    if ([cmd hasPrefix:@"safari "]) return @"safari.fill";
    if ([cmd isEqualToString:@"dance party off"]) return @"flashlight.off.fill";
    if ([cmd hasPrefix:@"dance party"]) return @"flashlight.on.fill";
    if ([cmd hasPrefix:@"flashlight "] || [cmd hasPrefix:@"flash "]) return @"flashlight.on.fill";
    if ([cmd hasPrefix:@"Lua "] || [cmd hasPrefix:@"lua_eval "] || [cmd hasPrefix:@"lua-eval "] || [cmd hasPrefix:@"lua "] || [cmd hasPrefix:@"lua:"]) return @"scroll.fill";
    if ([cmd hasPrefix:@"spotify "]) return @"music.note";
    if ([cmd isEqualToString:@"home"]) return @"house.fill";
    if ([cmd hasPrefix:@"quickactions run "]) {
        NSDictionary *request = RCNativeQuickShortcutRequest(cmd);
        NSString *bundle = [request[@"bundle"] isKindOfClass:NSString.class] ? request[@"bundle"] : nil;
        return bundle.length ? [@"USER_APP:" stringByAppendingString:bundle] : @"bolt.fill";
    }
    if ([cmd hasPrefix:@"uiopen "]) return [NSString stringWithFormat:@"USER_APP:%@", [cmd substringFromIndex:7]];
    if ([cmd isEqualToString:@"kill current"] || [cmd isEqualToString:@"kill front"] ||
        [cmd isEqualToString:@"kill foreground"] || [cmd isEqualToString:@"kill current app"] ||
        [cmd isEqualToString:@"kill front app"]) return @"xmark.square.fill";
    if ([cmd hasPrefix:@"kill "]) return [NSString stringWithFormat:@"USER_APP:%@", [cmd substringFromIndex:5]];
    // Touch gesture prefix icons
    if ([cmd hasPrefix:@"gesture play"]) return @"hand.draw.fill";
    NSString *screenIcon = [RCScreenActions iconForCommand:cmd];
    if (screenIcon) return screenIcon;
    if ([cmd isEqualToString:@"scan camera"] || [cmd hasPrefix:@"scan camera "]) {
        return [UIImage systemImageNamed:@"text.viewfinder"] ? @"text.viewfinder" : @"camera.viewfinder";
    }
    if ([cmd isEqualToString:@"scan photo"] || [cmd hasPrefix:@"scan photo "]) {
        return [UIImage systemImageNamed:@"photo.on.rectangle"] ? @"photo.on.rectangle" : @"photo";
    }
    if ([cmd isEqualToString:@"scan clipboard"]) return @"doc.on.clipboard";
    if ([cmd hasPrefix:@"scan file "]) return @"doc.text.magnifyingglass";
    if ([cmd hasPrefix:@"gesture record-toggle"]) return @"record.circle";
    if ([cmd hasPrefix:@"tap "]) return @"hand.tap.fill";
    if ([cmd hasPrefix:@"hold "]) return @"hand.point.up.left.fill";
    if ([cmd hasPrefix:@"swipe "]) return @"hand.draw.fill";
    
    NSDictionary *icons = @{
        @"play": @"play.fill",
        @"pause": @"pause.fill",
        @"playpause": @"playpause.fill",
        @"next": @"forward.fill",
        @"prev": @"backward.fill",
        @"volume up": @"speaker.wave.3.fill",
        @"volume down": @"speaker.wave.1.fill",
        @"flashlight": @"flashlight.on.fill",
        @"flashlight on": @"flashlight.on.fill",
        @"flashlight off": @"flashlight.off.fill",
        @"flashlight toggle": @"flashlight.on.fill",
        @"appearance dark": @"moon.fill",
        @"appearance light": @"sun.max.fill",
        @"appearance toggle": @"circle.lefthalf.fill",
        @"night shift on": @"moon.stars.fill",
        @"night shift off": @"moon.stars.fill",
        @"night shift toggle": @"moon.stars.fill",
        @"rotate lock": @"lock.rotation",
        @"rotate unlock": @"lock.rotation.open",
        @"rotate toggle": @"lock.rotation",
        @"wifi on": @"wifi",
        @"wifi off": @"wifi.slash",
        @"wifi toggle": @"wifi",
        @"wifi off until tomorrow": @"wifi.slash",
        @"wifi toggle until tomorrow": @"wifi",
        @"cellular on": @"antenna.radiowaves.left.and.right",
        @"cellular off": @"antenna.radiowaves.left.and.right",
        @"cellular toggle": @"antenna.radiowaves.left.and.right",
        @"cell on": @"antenna.radiowaves.left.and.right",
        @"cell off": @"antenna.radiowaves.left.and.right",
        @"cell toggle": @"antenna.radiowaves.left.and.right",
        @"cellular": @"antenna.radiowaves.left.and.right",
        @"cell": @"antenna.radiowaves.left.and.right",
        @"bluetooth on": @"bolt.horizontal.fill",
        @"bluetooth off": @"bolt.horizontal",
        @"bluetooth toggle": @"bolt.horizontal.fill",
        @"bluetooth off until tomorrow": @"bolt.horizontal",
        @"bluetooth toggle until tomorrow": @"bolt.horizontal.fill",
        @"bt toggle": @"bolt.horizontal.fill",
        @"location on": @"location.fill",
        @"location off": @"location.slash",
        @"location toggle": @"location.fill",
        @"nfc scanner resume": @"wave.3.right",
        @"nfc scanner pause": @"wave.3.right",
        @"nfc scanner toggle": @"wave.3.right",
        @"button triggers pause 15": @"pause.circle",
        @"button triggers pause 60": @"pause.circle",
        @"button triggers pause": @"pause.circle",
        @"button triggers resume": @"play.circle",
        @"location status": @"location.circle",
        @"gps on": @"location.fill",
        @"gps off": @"location.slash",
        @"gps toggle": @"location.fill",
        @"airplane on": @"airplane",
        @"airplane off": @"airplane",
        @"airplane toggle": @"airplane",
        @"haptic": @"hand.tap.fill",
        @"screenshot": @"camera.viewfinder",
        @"screenrecord": @"record.circle.fill",
        @"screenrecord toggle": @"record.circle.fill",
        @"screenrecord start": @"record.circle.fill",
        @"screenrecord stop": @"stop.circle.fill",
        @"screenrecord status": @"record.circle",
        @"snapper": @"crop",
        @"snapper open": @"crop",
        @"snapper freeze": ([UIImage systemImageNamed:@"snowflake"] ? @"snowflake" : @"thermometer.snowflake"),
        @"snapper instant": @"bolt.fill",
        @"snapper close": @"xmark.rectangle.fill",
        @"lock": @"lock.fill",
        @"unlock": @"lock.open.fill",
        @"lock toggle": @"lock.circle",
        @"lock-toggle": @"lock.circle",
        @"unlock-passcode forget": @"lock.slash",
        @"lock status": @"lock.circle",
        @"dnd on": @"moon.fill",
        @"dnd off": @"moon",
        @"dnd toggle": @"moon.circle.fill",
        @"widget refresh": @"arrow.triangle.2.circlepath",
        @"respring": @"memories",
        @"safemode": @"shield.slash.fill",
        @"safe-mode": @"shield.slash.fill",
        @"safe_mode": @"shield.slash.fill",
        @"lpm on": @"battery.25",
        @"lpm off": @"battery.100",
        @"lpm toggle": @"battery.25",
        @"low power on": @"battery.25",
        @"low power off": @"battery.100",
        @"low power toggle": @"battery.25",
        @"low power mode on": @"battery.25",
        @"low power mode off": @"battery.100",
        @"low power mode toggle": @"battery.25",
        @"watch theater": ([UIImage systemImageNamed:@"theatermasks.fill"] ? @"theatermasks.fill" : @"applewatch"),
        @"watch theater on": ([UIImage systemImageNamed:@"theatermasks.fill"] ? @"theatermasks.fill" : @"applewatch"),
        @"watch theater off": ([UIImage systemImageNamed:@"theatermasks"] ? @"theatermasks" : @"applewatch"),
        @"watch theater toggle": ([UIImage systemImageNamed:@"theatermasks.fill"] ? @"theatermasks.fill" : @"applewatch"),
        @"watch silent": @"bell.slash.fill",
        @"watch silent on": @"bell.slash.fill",
        @"watch silent off": @"bell",
        @"watch silent toggle": @"bell.slash.fill",
        @"watch wake": @"hand.raised.fill",
        @"watch wake on": @"hand.raised.fill",
        @"watch wake off": @"hand.raised",
        @"watch wake toggle": @"hand.raised.fill",
        @"watch water": ([UIImage systemImageNamed:@"drop.fill"] ? @"drop.fill" : @"applewatch"),
        @"watch water on": ([UIImage systemImageNamed:@"drop.fill"] ? @"drop.fill" : @"applewatch"),
        @"watch water off": ([UIImage systemImageNamed:@"drop"] ? @"drop" : @"applewatch"),
        @"watch water toggle": ([UIImage systemImageNamed:@"drop.fill"] ? @"drop.fill" : @"applewatch"),
        @"watch alwayson": @"sun.max.fill",
        @"watch alwayson on": @"sun.max.fill",
        @"watch alwayson off": @"sun.max",
        @"watch alwayson toggle": @"sun.max.fill",
        @"anc on": @"ear.badge.checkmark",
        @"anc off": @"ear",
        @"anc transparency": @"waveform.circle.fill",
        @"airplay disconnect": ([UIImage systemImageNamed:@"airplayaudio.badge.exclamationmark"] ? @"airplayaudio.badge.exclamationmark" : @"airplayaudio"), // iOS 15+
        @"mute toggle": @"speaker.slash.fill",
        @"mute on": @"speaker.slash.fill",
        @"mute off": @"speaker.wave.2.fill",
        @"mute status": @"speaker.slash.fill",
        @"mute": @"speaker.slash.fill",
        @"siri": @"mic.circle.fill",
        @"accessibility shortcut": ([UIImage systemImageNamed:@"accessibility"] ? @"accessibility" : @"figure.stand"), // "accessibility" is iOS 15+
        @"open control center": @"switch.2",
        @"spotlight": @"magnifyingglass",
        @"reachability": @"arrow.down.to.line",
        @"control center": @"switch.2",
        @"open notification center": @"bell.badge",
        @"notification center": @"bell.badge",
        @"ldrestart": @"arrow.clockwise",
        @"userspace-reboot": @"arrow.clockwise.circle",
        @"reboot": @"power",
        @"reboot ask": @"power",
        @"reboot now": @"power",
        @"shutdown": @"power",
        @"shutdown ask": @"power",
        @"shutdown now": @"power",
        @"uicache": @"square.grid.2x2",
        @"player status": @"play.circle.fill",
        @"vibration silent-on": @"bell.slash",
        @"vibration silent-off": @"bell.slash",
        @"vibration silent-toggle": @"bell.slash",
        @"vibration silent-status": @"bell.slash.circle",
        @"vibration ring-on": @"bell",
        @"vibration ring-off": @"bell",
        @"vibration ring-toggle": @"bell",
        @"vibration ring-status": @"bell.circle",
        @"switcher": @"square.stack.3d.up.fill",
        @"previous app": @"arrow.uturn.backward",
        @"assistant talk": @"mic.fill",
        @"assistant type": @"keyboard",
        @"assistant chat": @"bubble.left.and.bubble.right.fill",
        @"ialazy backup": @"archivebox.fill",
        @"last app": @"arrow.uturn.backward",
        @"kill current": @"xmark.square.fill",
        @"kill front": @"xmark.square.fill",
        @"kill foreground": @"xmark.square.fill",
        @"kill current app": @"xmark.square.fill",
        @"kill front app": @"xmark.square.fill",
        @"queuealbum": @"music.note.list",
        @"queue album": @"music.note.list",
        @"queueartist": @"music.mic",
        @"queue artist": @"music.mic",
        @"player queue album": @"music.note.list",
        @"player queue artist": @"music.mic",
        @"player like": @"heart.fill",
        @"player love": @"heart.fill",
        @"player transfer": @"arrow.left.arrow.right",
        @"player pull": @"arrow.down.circle.fill",
        @"shuffleall": @"shuffle",
        @"shuffle all songs": @"shuffle",
        @"deletesong": @"trash",
        @"delete song": @"trash",
        @"delete current song": @"trash",
        // Touch gestures
        @"swipeU": @"arrow.up.circle.fill",
        @"swipeUp": @"arrow.up.circle.fill",
        @"swipeD": @"arrow.down.circle.fill",
        @"swipeDown": @"arrow.down.circle.fill",
        @"swipeL": @"arrow.left.circle.fill",
        @"swipeLeft": @"arrow.left.circle.fill",
        @"swipeR": @"arrow.right.circle.fill",
        @"swipeRight": @"arrow.right.circle.fill"
    };
    
    NSString *result = icons[cmd];
    
    if (!result) {
        if ([cmd hasPrefix:@"root "]) return @"command.square";
        if ([cmd hasPrefix:@"delay "]) return @"hourglass";
        if ([cmd hasPrefix:@"stop trigger "]) return @"stop.circle";
        if ([cmd hasPrefix:@"exec "]) return @"chevron.right.square";
        if ([cmd hasPrefix:@"dance party off"]) return @"flashlight.off.fill";
        if ([cmd hasPrefix:@"dance party"]) return @"flashlight.on.fill";
        if ([cmd hasPrefix:@"flashlight "] || [cmd hasPrefix:@"flash "]) return @"flashlight.on.fill";
        if ([cmd hasPrefix:@"low power "]) return @"battery.100.bolt";
        if ([cmd hasPrefix:@"autolock "] || [cmd hasPrefix:@"auto-lock "] || [cmd hasPrefix:@"display sleep "] || [cmd hasPrefix:@"display timeout "] || [cmd hasPrefix:@"display time off "]) return @"timer";
        if ([RCTimerCommand isTimerCommand:cmd]) return @"timer";
        if ([cmd hasPrefix:@"unlock "]) return @"lock.open.fill";
        if ([cmd hasPrefix:@"lock-toggle "] || [cmd hasPrefix:@"lock toggle "]) return @"lock.circle";
    }
    
    return result ?: @"circle.fill";
}

// iPhones with Face ID are the ones without a Home button. biometryType is set by
// canEvaluatePolicy: whatever it returns, so this holds without Face ID set up too.
// The Bottom Bar Gestures that can be added. Bottom Swipe Down takes over Reachability's swipe
// down on the bottom edge, which phones with a Home button don't have.
+ (NSArray<NSString *> *)bottomBarTriggerKeys {
    NSMutableArray *keys = [@[@"trigger_bottombar_swipe_left", @"trigger_bottombar_swipe_right", @"trigger_bottom_swipe_up_left", @"trigger_bottom_swipe_up_center", @"trigger_bottom_swipe_up_right"] mutableCopy];
    if (![self hasHomeButton]) [keys addObjectsFromArray:@[@"trigger_bottom_swipe_down_left", @"trigger_bottom_swipe_down_center", @"trigger_bottom_swipe_down_right"]];
    return keys;
}

// Phones with the Dynamic Island, by model: the 14 Pro on, except the 16e (iPhone17,5), which
// has a notch
+ (BOOL)hasDynamicIsland {
    static BOOL has;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        char model[32] = {0};
        size_t size = sizeof(model) - 1;
        if (sysctlbyname("hw.machine", model, &size, NULL, 0) != 0 || strncmp(model, "iPhone", 6) != 0) return;
        int major = 0, minor = 0;
        if (sscanf(model + 6, "%d,%d", &major, &minor) != 2) return;
        has = (major == 15 && minor >= 2) || major == 16 || (major == 17 && minor != 5) || major >= 18;
    });
    return has;
}

+ (NSString *)biometryName {
    return [self hasHomeButton] ? @"Touch ID" : @"Face ID";
}

+ (NSDictionary *)authenticateStep {
    return @{ @"type": @"authenticate" };
}

+ (BOOL)isAuthenticateStep:(id)item {
    return [item isKindOfClass:[NSDictionary class]] && [[[((NSDictionary *)item)[@"type"] description] lowercaseString] isEqualToString:@"authenticate"];
}

+ (BOOL)hasHomeButton {
    static BOOL hasHomeButton;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        LAContext *context = [[LAContext alloc] init];
        [context canEvaluatePolicy:LAPolicyDeviceOwnerAuthenticationWithBiometrics error:nil];
        hasHomeButton = context.biometryType != LABiometryTypeFaceID;
    });
    return hasHomeButton;
}

// Answers whether the Apple Watch app (Bridge) is installed, so Watch features make sense on
// this device: never on iPad, and otherwise wherever the app can be found
+ (BOOL)watchFeaturesAvailable {
    static BOOL available;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        if ([UIDevice currentDevice].userInterfaceIdiom == UIUserInterfaceIdiomPad) return;
        if ([[NSFileManager defaultManager] fileExistsAtPath:@"/Applications/Bridge.app"]) {
            available = YES;
            return;
        }
        Class workspaceClass = objc_getClass("LSApplicationWorkspace");
        SEL defaultWorkspace = NSSelectorFromString(@"defaultWorkspace");
        id workspace = [workspaceClass respondsToSelector:defaultWorkspace] ? ((id (*)(id, SEL))objc_msgSend)(workspaceClass, defaultWorkspace) : nil;
        SEL isInstalled = NSSelectorFromString(@"applicationIsInstalled:");
        if ([workspace respondsToSelector:isInstalled]) {
            available = ((BOOL (*)(id, SEL, id))objc_msgSend)(workspace, isInstalled, @"com.apple.Bridge");
        }
        if (!available) {
            SEL appsForBundle = NSSelectorFromString(@"applicationsForBundleID:");
            if ([workspace respondsToSelector:appsForBundle]) {
                NSArray *apps = ((id (*)(id, SEL, id))objc_msgSend)(workspace, appsForBundle, @"com.apple.Bridge");
                available = apps.count > 0;
            }
        }
    });
    return available;
}

+ (BOOL)usesHapticsMenu {
    return [[NSProcessInfo processInfo] isOperatingSystemAtLeastVersion:(NSOperatingSystemVersion){17, 0, 0}];
}

+ (BOOL)supportsFocus {
    return [[NSProcessInfo processInfo] isOperatingSystemAtLeastVersion:(NSOperatingSystemVersion){15, 0, 0}];
}

// Control Center Button triggers use the iOS 11 - 17 Control Center; iOS 18 redesigned it. They
// also need CCSupport to load their modules (controlCenterSupportInstalled)
+ (BOOL)supportsControlCenterButtons {
    return ![[NSProcessInfo processInfo] isOperatingSystemAtLeastVersion:(NSOperatingSystemVersion){18, 0, 0}];
}

+ (BOOL)controlCenterSupportInstalled {
    NSFileManager *fm = [NSFileManager defaultManager];
    for (NSString *path in @[@"/var/jb/Library/MobileSubstrate/DynamicLibraries/CCSupport.dylib",
                             @"/Library/MobileSubstrate/DynamicLibraries/CCSupport.dylib",
                             @"/var/jb/usr/lib/TweakInject/CCSupport.dylib",
                             @"/usr/lib/TweakInject/CCSupport.dylib"]) {
        if ([fm fileExistsAtPath:path]) return YES;
    }
    return NO;
}

// The same format the tweak reads (rc_parse_shortcut_args): the name, quoted when it needs to be,
// then -i, then -p and the input
+ (NSString *)shortcutNameForAction:(NSString *)action silent:(BOOL *)silent input:(NSString **)input {
    NSCharacterSet *spaces = [NSCharacterSet whitespaceCharacterSet];
    NSString *args = [action hasPrefix:@"shortcut:"] ? [action substringFromIndex:9] : action;
    args = [args stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([args hasPrefix:@"-r "]) args = [[args substringFromIndex:3] stringByTrimmingCharactersInSet:spaces];
    NSString *name = args, *rest = @"";
    if ([args hasPrefix:@"\""]) {
        NSRange endQuote = args.length > 1 ? [args rangeOfString:@"\"" options:0 range:NSMakeRange(1, args.length - 1)] : NSMakeRange(NSNotFound, 0);
        if (endQuote.location != NSNotFound) {
            name = [args substringWithRange:NSMakeRange(1, endQuote.location - 1)];
            rest = [[args substringFromIndex:endQuote.location + 1] stringByTrimmingCharactersInSet:spaces];
        }
    } else {
        NSRange p = [args rangeOfString:@" -p "];
        if (p.location != NSNotFound) {
            name = [args substringToIndex:p.location];
            rest = [args substringFromIndex:p.location + 1];
        }
        if ([name hasSuffix:@" -i"]) {
            name = [name substringToIndex:name.length - 3];
            rest = [@"-i " stringByAppendingString:rest];
        }
        name = [name stringByTrimmingCharactersInSet:spaces];
    }
    BOOL isSilent = [rest isEqualToString:@"-i"] || [rest hasPrefix:@"-i "];
    if (isSilent) rest = [[rest substringFromIndex:2] stringByTrimmingCharactersInSet:spaces];
    NSString *text = nil;
    if ([rest hasPrefix:@"-p "]) {
        text = [[rest substringFromIndex:3] stringByTrimmingCharactersInSet:spaces];
        if ([text hasPrefix:@"\""] && [text hasSuffix:@"\""] && text.length >= 2) text = [text substringWithRange:NSMakeRange(1, text.length - 2)];
    }
    if (silent) *silent = isSilent;
    if (input) *input = text;
    return name;
}

+ (NSString *)shortcutActionWithName:(NSString *)name silent:(BOOL)silent input:(NSString *)input {
    // Quoted only when the name would read as options or a quoted name
    BOOL quote = [name hasPrefix:@"\""] || [name hasPrefix:@"-r "] || [name hasSuffix:@" -i"] || [name containsString:@" -p "];
    NSMutableString *action = [NSMutableString stringWithFormat:quote ? @"shortcut:\"%@\"" : @"shortcut:%@", name];
    if (silent) [action appendString:@" -i"];
    if (input.length) [action appendFormat:@" -p %@", input];
    return action;
}

+ (NSString *)vibrationNameForSilentMode:(BOOL)silent {
    if ([[NSProcessInfo processInfo] isOperatingSystemAtLeastVersion:(NSOperatingSystemVersion){16, 0, 0}]) {
        return silent ? @"Play Haptics in Silent Mode" : @"Play Haptics in Ring Mode";
    }
    return silent ? @"Vibrate on Silent" : @"Vibrate on Ring";
}

- (NSDictionary *)toggleInfoForCommand:(NSString *)cmd {
    if (![cmd isKindOfClass:[NSString class]]) return nil;
    
    NSString *lower = [cmd lowercaseString];
    
    NSArray *definitions = @[
        @{
            @"key": @"screenrecord",
            @"name": @"Screen Recording",
            @"icon": @"record.circle.fill",
            @"prefixes": @[@"screenrecord ", @"record screen "],
            @"suffixes": @[@"toggle", @"start", @"stop"],
            @"displaySuffixes": @[@"Toggle", @"Start", @"Stop"],
            @"exactMatches": @{ @"screenrecord": @"toggle" }
        },
        @{
            @"key": @"airplane",
            @"name": @"Airplane Mode",
            @"icon": @"airplane",
            @"prefixes": @[@"airplane "],
            @"suffixes": @[@"on", @"off", @"toggle"],
            @"displaySuffixes": @[@"On", @"Off", @"Toggle"]
        },
        @{
            @"key": @"low_power",
            @"name": @"Low Power Mode",
            @"icon": @"battery.25",
            @"prefixes": @[@"low power ", @"lpm ", @"low power mode "],
            @"suffixes": @[@"on", @"off", @"toggle"],
            @"displaySuffixes": @[@"On", @"Off", @"Toggle"]
        },
        @{
            @"key": @"autolock",
            @"name": @"Auto-Lock",
            @"icon": @"timer",
            @"prefixes": @[@"autolock ", @"auto-lock ", @"display sleep ", @"display-sleep ", @"display timeout ", @"display time off "],
            @"suffixes": @[@"toggle", @"30s", @"1m", @"2m", @"3m", @"4m", @"5m", @"never"],
            @"displaySuffixes": @[@"Toggle (Never / Previous)", @"30 Seconds", @"1 Minute", @"2 Minutes", @"3 Minutes", @"4 Minutes", @"5 Minutes", @"Never (Off)"],
            @"exactMatches": @{
                @"autolock": @"toggle",
                @"auto-lock": @"toggle",
                @"display sleep": @"toggle",
                @"display sleep off": @"never",
                @"display time off": @"never",
                @"autolock off": @"never",
                @"auto-lock off": @"never"
            }
        },
        @{
            @"key": @"reboot",
            @"name": @"Reboot",
            @"icon": @"power",
            @"prefixes": @[@"reboot "],
            @"suffixes": @[@"ask", @"now"],
            @"displaySuffixes": @[@"Ask First", @"Right Away"],
            @"exactMatches": @{ @"reboot": @"ask" }
        },
        @{
            @"key": @"shutdown",
            @"name": @"Shut Down",
            @"icon": @"power",
            @"prefixes": @[@"shutdown "],
            @"suffixes": @[@"ask", @"now"],
            @"displaySuffixes": @[@"Ask First", @"Right Away"],
            @"exactMatches": @{ @"shutdown": @"ask" }
        },
        @{
            @"key": @"watch_theater",
            @"name": @"Watch Theater Mode",
            @"icon": ([UIImage systemImageNamed:@"theatermasks.fill"] ? @"theatermasks.fill" : @"applewatch"),
            @"prefixes": @[@"watch theater "],
            @"suffixes": @[@"on", @"off", @"toggle"],
            @"displaySuffixes": @[@"On", @"Off", @"Toggle"],
            @"exactMatches": @{
                @"watch theater": @"toggle"
            }
        },
        @{
            @"key": @"watch_silent",
            @"name": @"Watch Silent Mode",
            @"icon": @"bell.slash.fill",
            @"prefixes": @[@"watch silent "],
            @"suffixes": @[@"on", @"off", @"toggle"],
            @"displaySuffixes": @[@"On", @"Off", @"Toggle"],
            @"exactMatches": @{
                @"watch silent": @"toggle"
            }
        },
        @{
            @"key": @"watch_wake",
            @"name": @"Watch Wake on Wrist Raise",
            @"icon": @"hand.raised.fill",
            @"prefixes": @[@"watch wake "],
            @"suffixes": @[@"on", @"off", @"toggle"],
            @"displaySuffixes": @[@"On", @"Off", @"Toggle"],
            @"exactMatches": @{
                @"watch wake": @"toggle"
            }
        },
        @{
            @"key": @"watch_water",
            @"name": @"Watch Water Lock",
            @"icon": ([UIImage systemImageNamed:@"drop.fill"] ? @"drop.fill" : @"applewatch"),
            @"prefixes": @[@"watch water "],
            @"suffixes": @[@"on", @"off", @"toggle"],
            @"displaySuffixes": @[@"On", @"Off", @"Toggle"],
            @"exactMatches": @{
                @"watch water": @"toggle"
            }
        },
        @{
            @"key": @"watch_alwayson",
            @"name": @"Watch Always On",
            @"icon": @"sun.max.fill",
            @"prefixes": @[@"watch alwayson "],
            @"suffixes": @[@"on", @"off", @"toggle"],
            @"displaySuffixes": @[@"On", @"Off", @"Toggle"],
            @"exactMatches": @{
                @"watch alwayson": @"toggle"
            }
        },
        @{
            @"key": @"dnd",
            @"name": @"Do Not Disturb",
            @"icon": @"moon.circle.fill",
            @"prefixes": @[@"dnd "],
            @"suffixes": @[@"on", @"off", @"toggle"],
            @"displaySuffixes": @[@"On", @"Off", @"Toggle"]
        },
        @{
            @"key": @"wifi",
            @"name": @"Wi-Fi",
            @"icon": @"wifi",
            @"prefixes": @[@"wifi "],
            @"suffixes": @[@"on", @"off", @"off until tomorrow", @"toggle", @"toggle until tomorrow"],
            @"displaySuffixes": @[@"On", @"Off", @"Off Until Tomorrow", @"Toggle", @"Toggle Until Tomorrow"]
        },
        @{
            @"key": @"cellular",
            @"name": @"Cellular Data",
            @"icon": @"antenna.radiowaves.left.and.right",
            @"prefixes": @[@"cellular ", @"cell "],
            @"suffixes": @[@"on", @"off", @"toggle"],
            @"displaySuffixes": @[@"On", @"Off", @"Toggle"]
        },
        @{
            @"key": @"bluetooth",
            @"name": @"Bluetooth",
            @"icon": @"bolt.horizontal.fill",
            @"prefixes": @[@"bluetooth ", @"bt "],
            @"suffixes": @[@"on", @"off", @"off until tomorrow", @"toggle", @"toggle until tomorrow"],
            @"displaySuffixes": @[@"On", @"Off", @"Off Until Tomorrow", @"Toggle", @"Toggle Until Tomorrow"]
        },
        @{
            @"key": @"location",
            @"name": @"Location Services",
            @"icon": @"location.fill",
            @"prefixes": @[@"location ", @"locationservices ", @"location services ", @"gps "],
            @"suffixes": @[@"on", @"off", @"toggle"],
            @"displaySuffixes": @[@"On", @"Off", @"Toggle"]
        },
        @{
            @"key": @"flashlight",
            @"name": @"Flashlight",
            @"icon": @"flashlight.on.fill",
            @"prefixes": @[@"flashlight ", @"flash "],
            @"suffixes": @[@"on", @"off", @"toggle"],
            @"displaySuffixes": @[@"On", @"Off", @"Toggle"]
        },
        @{
            @"key": @"dance_party",
            @"name": @"Dance Party",
            @"icon": @"flashlight.on.fill",
            @"prefixes": @[@"dance party "],
            @"suffixes": @[@"on", @"off", @"toggle"],
            @"displaySuffixes": @[@"On", @"Off", @"Toggle"],
            @"exactMatches": @{ @"dance party": @"toggle" }
        },
        @{
            @"key": @"nfcscanner",
            @"name": @"NFC Scanner",
            @"icon": @"wave.3.right",
            @"prefixes": @[@"nfc scanner "],
            @"suffixes": @[@"resume", @"pause", @"toggle"],
            @"displaySuffixes": @[@"Resume", @"Pause", @"Toggle"]
        },
        @{
            // No toggle: while paused, a button can't run the resume
            @"key": @"buttontriggers",
            @"name": @"Button Triggers",
            @"icon": @"pause.circle",
            @"prefixes": @[@"button triggers "],
            @"suffixes": @[@"pause 15", @"pause 60", @"pause", @"resume"],
            @"displaySuffixes": @[@"Pause 15 Minutes", @"Pause 1 Hour", @"Pause Until Resumed", @"Resume"]
        },
        @{
            @"key": @"appearance",
            @"name": @"Appearance",
            @"icon": @"circle.lefthalf.fill",
            @"prefixes": @[@"appearance "],
            @"suffixes": @[@"dark", @"light", @"toggle"],
            @"displaySuffixes": @[@"Dark", @"Light", @"Toggle"]
        },
        @{
            @"key": @"nightshift",
            @"name": @"Night Shift",
            @"icon": @"moon.stars.fill",
            @"prefixes": @[@"night shift "],
            @"suffixes": @[@"on", @"off", @"toggle"],
            @"displaySuffixes": @[@"On", @"Off", @"Toggle"]
        },
        @{
            @"key": @"handoff_switch",
            @"name": @"Automatic Switching",
            @"icon": @"headphones",
            @"prefixes": @[@"handoff switch "],
            @"suffixes": @[@"on", @"off", @"toggle"],
            @"displaySuffixes": @[@"On", @"Off", @"Toggle"],
            @"exactMatches": @{ @"handoff switch": @"toggle" }
        },
        @{
            @"key": @"rotate",
            @"name": @"Rotation Lock",
            @"icon": @"lock.rotation",
            @"prefixes": @[@"rotate "],
            @"suffixes": @[@"lock", @"unlock", @"toggle"],
            @"displaySuffixes": @[@"Lock", @"Unlock", @"Toggle"]
        },
        @{
            @"key": @"vibration_silent",
            @"name": [RCConfigManager vibrationNameForSilentMode:YES],
            @"icon": @"bell.slash",
            @"prefixes": @[@"vibration silent-"],
            @"suffixes": @[@"on", @"off", @"toggle"],
            @"displaySuffixes": @[@"On", @"Off", @"Toggle"]
        },
        @{
            @"key": @"vibration_ring",
            @"name": [RCConfigManager vibrationNameForSilentMode:NO],
            @"icon": @"bell",
            @"prefixes": @[@"vibration ring-"],
            @"suffixes": @[@"on", @"off", @"toggle"],
            @"displaySuffixes": @[@"On", @"Off", @"Toggle"]
        },
        @{
            @"key": @"haptics",
            @"name": @"Haptics",
            @"icon": @"iphone.radiowaves.left.and.right",
            @"prefixes": @[@"haptics "],
            @"suffixes": @[@"always", @"silent-only", @"ring-only", @"never"],
            @"displaySuffixes": @[@"Always Play", @"Play in Silent Mode", @"Don't Play in Silent Mode", @"Never Play"]
        },
        @{
            @"key": @"ringer",
            @"name": @"Silent Mode",
            @"icon": @"bell.slash.fill",
            @"prefixes": @[@"ringer "],
            @"suffixes": @[@"silent", @"ring", @"toggle"],
            @"displaySuffixes": @[@"On", @"Off", @"Toggle"]
        },
        @{
            @"key": @"anc",
            @"name": @"Noise Control",
            @"icon": @"ear",
            @"prefixes": @[@"anc "],
            @"suffixes": @[@"on", @"transparency", @"off"],
            @"displaySuffixes": @[@"Noise Cancellation", @"Transparency", @"Off"]
        },
        @{
            @"key": @"camera_video",
            @"name": @"Open Video Camera",
            @"icon": @"video.fill",
            @"prefixes": @[@"camera video "],
            @"suffixes": @[@"2x", @"2x flash", @"1x", @"1x flash", @"0.5x", @"front"],
            @"displaySuffixes": @[@"Video (2x)", @"Video (2x, Flash)", @"Video (1x)", @"Video (1x, Flash)", @"Video (0.5x)", @"Video (Front)"],
            @"exactMatches": @{
                @"camera video 2x": @"2x",
                @"camera video": @"2x",
                @"open camera video 2x": @"2x",
                @"open camera video": @"2x",
                @"camera video 2x flash": @"2x flash",
                @"open camera video 2x flash": @"2x flash",
                @"camera video 1x": @"1x",
                @"open camera video 1x": @"1x",
                @"camera video 1x flash": @"1x flash",
                @"open camera video 1x flash": @"1x flash",
                @"camera video flash": @"2x flash",
                @"open camera video flash": @"2x flash",
                @"camera video 0.5x": @"0.5x",
                @"open camera video 0.5x": @"0.5x",
                @"camera video front": @"front",
                @"open camera video front": @"front"
            }
        },
        @{
            @"key": @"camera_photo",
            @"name": @"Open Camera",
            @"icon": @"camera.fill",
            @"prefixes": @[@"camera "],
            @"suffixes": @[@"photo", @"photo 0.5x", @"photo 2x", @"portrait", @"portrait 2x", @"front", @"slomo", @"timelapse", @"cinematic", @"pano"],
            @"displaySuffixes": @[@"Photo (1x)", @"Photo (0.5x)", @"Photo (2x)", @"Portrait (1x)", @"Portrait (2x)", @"Front Selfie", @"Slo-Mo", @"Time-Lapse", @"Cinematic", @"Pano"],
            @"exactMatches": @{
                @"camera photo": @"photo",
                @"camera": @"photo",
                @"open camera": @"photo",
                @"camera photo 0.5x": @"photo 0.5x",
                @"open camera photo 0.5x": @"photo 0.5x",
                @"camera photo 2x": @"photo 2x",
                @"open camera photo 2x": @"photo 2x",
                @"camera portrait": @"portrait",
                @"open camera portrait": @"portrait",
                @"camera portrait 2x": @"portrait 2x",
                @"open camera portrait 2x": @"portrait 2x",
                @"camera front": @"front",
                @"camera selfie": @"front",
                @"open camera front": @"front",
                @"open camera selfie": @"front",
                @"camera slomo": @"slomo",
                @"open camera slomo": @"slomo",
                @"camera timelapse": @"timelapse",
                @"open camera timelapse": @"timelapse",
                @"camera cinematic": @"cinematic",
                @"open camera cinematic": @"cinematic",
                @"camera pano": @"pano",
                @"open camera pano": @"pano"
            }
        },
        @{
            @"key": @"mute",
            @"name": @"Mute",
            @"icon": @"speaker.slash.fill",
            @"prefixes": @[@"mute "],
            @"suffixes": @[@"on", @"off", @"toggle"],
            @"displaySuffixes": @[@"On", @"Off", @"Toggle"],
            @"exactMatches": @{ @"mute": @"toggle" }
        }
    ];
    
    for (NSDictionary *def in definitions) {
        NSDictionary *exactMatches = def[@"exactMatches"];
        if (exactMatches && exactMatches[lower]) {
            NSString *suffix = exactMatches[lower];
            NSUInteger idx = [def[@"suffixes"] indexOfObject:suffix];
            NSString *displaySuffix = def[@"displaySuffixes"][idx];
            return @{
                @"key": def[@"key"],
                @"name": def[@"name"],
                @"icon": def[@"icon"],
                @"currentSuffix": suffix,
                @"currentDisplaySuffix": displaySuffix,
                @"suffixes": def[@"suffixes"],
                @"displaySuffixes": def[@"displaySuffixes"],
                @"matchedPrefix": @"",
                @"prefixes": def[@"prefixes"]
            };
        }
        
        for (NSString *prefix in def[@"prefixes"]) {
            if ([lower hasPrefix:prefix]) {
                NSString *suffix = [lower substringFromIndex:prefix.length];
                NSUInteger idx = [def[@"suffixes"] indexOfObject:suffix];
                if (idx != NSNotFound) {
                    NSString *displaySuffix = def[@"displaySuffixes"][idx];
                    return @{
                        @"key": def[@"key"],
                        @"name": def[@"name"],
                        @"icon": def[@"icon"],
                        @"currentSuffix": suffix,
                        @"currentDisplaySuffix": displaySuffix,
                        @"suffixes": def[@"suffixes"],
                        @"displaySuffixes": def[@"displaySuffixes"],
                        @"matchedPrefix": prefix,
                        @"prefixes": def[@"prefixes"]
                    };
                }
            }
        }
    }
    
    return nil;
}

- (void)registerKMMacroName:(NSString *)name forUid:(NSString *)uid {
    if (!name.length || !uid.length) return;
    NSMutableDictionary *dict = _config[@"kmNamesByUuid"];
    if (!dict) {
        dict = [NSMutableDictionary dictionary];
        _config[@"kmNamesByUuid"] = dict;
    } else if (![dict isKindOfClass:[NSMutableDictionary class]]) {
        dict = [dict mutableCopy];
        _config[@"kmNamesByUuid"] = dict;
    }
    if ([dict[uid] isEqualToString:name]) return;
    dict[uid] = name;
    [self saveConfig];
}

- (void)registerKMMacroNamesBatch:(NSDictionary<NSString *, NSString *> *)map {
    if (!map || map.count == 0) return;
    NSMutableDictionary *dict = _config[@"kmNamesByUuid"];
    if (!dict) {
        dict = [NSMutableDictionary dictionary];
        _config[@"kmNamesByUuid"] = dict;
    } else if (![dict isKindOfClass:[NSMutableDictionary class]]) {
        dict = [dict mutableCopy];
        _config[@"kmNamesByUuid"] = dict;
    }
    BOOL changed = NO;
    for (NSString *uid in map) {
        NSString *name = map[uid];
        if (uid.length > 0 && name.length > 0 && ![dict[uid] isEqualToString:name]) {
            dict[uid] = name;
            changed = YES;
        }
    }
    if (changed) {
        [self saveConfig];
    }
}

- (NSString *)nameForKMMacroUid:(NSString *)uid {
    if (!uid.length) return nil;
    return _config[@"kmNamesByUuid"][uid];
}


- (NSString *)saveAppTriggerWithPrefix:(NSString *)prefix names:(NSArray<NSString *> *)names bundleIds:(NSArray<NSString *> *)bundleIds replacing:(NSString *)oldKey {
    if (bundleIds.count == 0) return oldKey;
    NSDictionary<NSString *, NSString *> *verbs = @{@"app_exit_": @"Exit", @"app_hold_": @"Long Press"};
    NSString *verb = verbs[prefix] ?: @"Launch";
    NSString *newKey = [prefix stringByAppendingString:bundleIds.firstObject];
    // The name says which apps: "Launch Safari, Notes" (a long one wraps in the lists)
    NSMutableArray<NSString *> *shown = [NSMutableArray array];
    for (NSUInteger i = 0; i < bundleIds.count; i++) [shown addObject:(i < names.count && names[i].length) ? names[i] : bundleIds[i]];
    NSString *name = [NSString stringWithFormat:@"%@ %@", verb, [shown componentsJoinedByString:@", "]];

    // Everything else it had (its own name, run mode...) stays with it
    NSDictionary *previous = [self triggerDataForKey:(oldKey ?: newKey)];
    NSMutableDictionary *data = [previous isKindOfClass:[NSDictionary class]] ? [previous mutableCopy] : [NSMutableDictionary dictionary];
    data[@"name"] = name;
    data[@"enabled"] = previous[@"enabled"] ?: @YES;
    data[@"actions"] = previous[@"actions"] ?: @[];
    if (bundleIds.count > 1) data[@"apps"] = bundleIds;
    else [data removeObjectForKey:@"apps"];

    BOOL moved = oldKey && ![oldKey isEqualToString:newKey];
    BOOL favorite = moved && [self isTriggerFavorite:oldKey];
    [self updateTrigger:newKey withData:data];
    if (moved) {
        // A favorite stays one, in the same place
        NSMutableArray *favorites = favorite ? [[self orderedFavorites] mutableCopy] : nil;
        NSUInteger place = favorite ? [favorites indexOfObject:oldKey] : NSNotFound;
        [self removeTrigger:oldKey];
        if (favorite && place != NSNotFound) {
            [favorites replaceObjectAtIndex:place withObject:newKey];
            [self setOrderedFavorites:favorites];
        }
    }
    return newKey;
}

// One item of an app icon's long-press menu. Its key stays what it was when the item was made, so
// changing the apps never moves the actions, the favourite or the place in the list.
- (NSString *)saveAppMenuTriggerWithName:(NSString *)name icon:(NSString *)icon bundleIds:(NSArray<NSString *> *)bundleIds replacing:(NSString *)oldKey {
    if (bundleIds.count == 0) return oldKey;
    NSString *key = oldKey;
    if (!key.length) {
        NSString *base = [@"app_menu_" stringByAppendingString:bundleIds.firstObject];
        key = base;
        if ([self triggerDataForKey:key]) {
            // The first item of an app has the bare key, so the next one takes the next free number
            NSInteger highest = 1;
            NSString *numbered = [base stringByAppendingString:@"_"];
            for (NSString *other in [self allConfiguredTriggerKeys]) {
                if (![other hasPrefix:numbered]) continue;
                NSInteger n = [[other substringFromIndex:numbered.length] integerValue];
                if (n > highest) highest = n;
            }
            key = [NSString stringWithFormat:@"%@_%ld", base, (long)(highest + 1)];
        }
    }
    NSDictionary *previous = [self triggerDataForKey:key];
    NSMutableDictionary *data = [previous isKindOfClass:[NSDictionary class]] ? [previous mutableCopy] : [NSMutableDictionary dictionary];
    NSString *trimmed = [name stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    data[@"name"] = trimmed.length ? trimmed : @"Menu Item";
    data[@"icon"] = icon.length ? icon : @"bolt.fill";
    data[@"apps"] = bundleIds;
    data[@"enabled"] = previous[@"enabled"] ?: @YES;
    data[@"actions"] = previous[@"actions"] ?: @[];
    // The menu shows this name, so it is not a custom name on top of one
    [data removeObjectForKey:@"customName"];
    [self updateTrigger:key withData:data];
    return key;
}

@end

// A Set Variable action in words: "Set x to 5", "Add 1 to x", "Set x to Random 1–6"...
@implementation RCConfigManager (SetVariableText)
+ (NSString *)setVariableText:(NSDictionary *)dict {
    NSString *name = [dict[@"name"] description] ?: @"Variable";
    NSString *value = [dict[@"value"] description] ?: @"";
    NSString *op = [[dict[@"op"] description] lowercaseString] ?: @"set";
    if ([op isEqualToString:@"add"]) return [NSString stringWithFormat:@"Add %@ to %@", value, name];
    if ([op isEqualToString:@"subtract"]) return [NSString stringWithFormat:@"Subtract %@ from %@", value, name];
    if ([op isEqualToString:@"multiply"]) return [NSString stringWithFormat:@"Multiply %@ by %@", name, value];
    if ([op isEqualToString:@"divide"]) return [NSString stringWithFormat:@"Divide %@ by %@", name, value];
    if ([op isEqualToString:@"round"]) {
        if (!value.length || [value isEqualToString:@"0"]) return [NSString stringWithFormat:@"Round %@", name];
        return [NSString stringWithFormat:@"Round %@ to %@ Decimal%@", name, value, [value isEqualToString:@"1"] ? @"" : @"s"];
    }
    if ([op isEqualToString:@"random"]) return [NSString stringWithFormat:@"Set %@ to Random %@–%@", name, dict[@"min"] ?: @"?", dict[@"max"] ?: @"?"];
    if ([op isEqualToString:@"command"]) return [NSString stringWithFormat:@"Set %@ to Output of %@", name, value];
    if ([op isEqualToString:@"command_number"]) return [NSString stringWithFormat:@"Set %@ to Number from %@", name, value];
    return [NSString stringWithFormat:@"Set %@ to %@", name, value.length ? value : @"nothing"];
}
@end
