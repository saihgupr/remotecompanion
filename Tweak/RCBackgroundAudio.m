// RCBackgroundAudio is loaded into supported video apps by RCBackgroundAudio.plist.
//
// Settings > iOS Tweaks > Keep Audio When Locked turns it on. iOS pauses an AVPlayer that is
// still attached to a visible AVPlayerLayer when the device locks. Picture in Picture detaches
// the player from that layer, which is why PiP keeps playing on the lock screen. This does the
// same detach just before the lock takes the app down, and puts the layer back when the app is
// active again. Nothing is resumed after a pause; the audio simply never stops.
//
// The switch lives in the SpringBoard tweak's config, which a sandboxed app cannot read, so the
// tweak publishes it as the state of the Darwin notification below.

#import <AVFoundation/AVFoundation.h>
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <notify.h>
#import <objc/message.h>
#import <objc/runtime.h>

#define kRCKeepAudioPlayingLocked "com.pizzaman.rc.keep_audio_playing"
#define kRCDeviceWillLock "com.pizzaman.rc.device_will_lock"

#if DEBUG
#define RCAudioDiagnostics 1
#else
#define RCAudioDiagnostics 0
#endif

static NSHashTable<AVPlayerLayer *> *gRCAudioLayers = nil;
static NSMapTable<AVPlayerLayer *, AVPlayer *> *gRCAudioDetached = nil;
static NSObject *gRCAudioLock = nil;
static volatile BOOL gRCAudioOn = NO;
static volatile BOOL gRCAudioProtectPlayback = NO;
static CFAbsoluteTime gRCAudioProtectUntil = 0;
#if RCAudioDiagnostics
static volatile int gRCAudioSetPlayerLogs = 0;
#endif
static BOOL gRCAudioAudioHooksInstalled = NO;
static int gRCAudioEnabledToken = NOTIFY_TOKEN_INVALID;
static int gRCAudioLockToken = NOTIFY_TOKEN_INVALID;
static int gRCAudioBlankToken = NOTIFY_TOKEN_INVALID;
static void (*gRCAudioOriginalSetPlayer)(id, SEL, AVPlayer *) = NULL;
static void (*gRCAudioOriginalPause)(id, SEL) = NULL;
static void (*gRCAudioOriginalSetRate)(id, SEL, float) = NULL;
static BOOL (*gRCAudioOriginalSetActive)(id, SEL, BOOL, NSError **) = NULL;
static BOOL (*gRCAudioOriginalSetActiveOptions)(id, SEL, BOOL, NSUInteger, NSError **) = NULL;
static BOOL (*gRCAudioOriginalSetActiveOne)(id, SEL, BOOL) = NULL;
static BOOL (*gRCAudioOriginalSetCategory)(id, SEL, id, id, NSUInteger, NSError **) = NULL;
static void (*gRCAudioOriginalSetMuted)(id, SEL, BOOL) = NULL;
static void (*gRCAudioOriginalSetVolume)(id, SEL, float) = NULL;
static void (*gRCAudioOriginalReplaceItem)(id, SEL, AVPlayerItem *) = NULL;
static void (*gRCAudioOriginalSetCurrentItem)(id, SEL, AVPlayerItem *) = NULL;
static void (*gRCAudioOriginalRemoveAllItems)(id, SEL) = NULL;

#if RCAudioDiagnostics
// A diagnostic trail in the app's own Documents folder. The app is sandboxed, so this is the
// one place it can leave a log the phone can read over SSH. NSFileProtectionNone keeps writes
// working while the device is locked. This is compiled out of release builds.
static void RCAudioFileLog(NSString *format, ...) {
    va_list args;
    va_start(args, format);
    NSString *message = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);

    NSLog(@"[RCBackgroundAudio] %@", message);

    static NSObject *logLock = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ logLock = [NSObject new]; });
    @synchronized (logLock) {
        @autoreleasepool {
            NSFileManager *fm = [NSFileManager defaultManager];
            NSString *dir = [NSHomeDirectory() stringByAppendingPathComponent:@"Documents"];
            [fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];
            NSString *path = [dir stringByAppendingPathComponent:@"RCBackgroundAudio.log"];
            if (![fm fileExistsAtPath:path]) {
                [fm createFileAtPath:path contents:nil attributes:@{NSFileProtectionKey: NSFileProtectionNone}];
            }
            [fm setAttributes:@{NSFileProtectionKey: NSFileProtectionNone} ofItemAtPath:path error:nil];
            NSFileHandle *handle = [NSFileHandle fileHandleForWritingAtPath:path];
            if (!handle) return;
            NSString *line = [NSString stringWithFormat:@"%@ %@\n", [NSDate date], message];
            @try {
                [handle seekToEndOfFile];
                [handle writeData:[line dataUsingEncoding:NSUTF8StringEncoding]];
                [handle closeFile];
            } @catch (__unused NSException *exception) {
            }
        }
    }
}
#else
#define RCAudioFileLog(...) do {} while (0)
#endif

#if RCAudioDiagnostics
static void RCAudioLogAudioSession(NSString *tag) {
    AVAudioSession *session = [AVAudioSession sharedInstance];
    BOOL active = NO;
    SEL activeSel = NSSelectorFromString(@"isActive");
    if ([session respondsToSelector:activeSel]) {
        active = ((BOOL (*)(id, SEL))objc_msgSend)(session, activeSel);
    }
    RCAudioFileLog(@"%@ audioSession category=%@ mode=%@ active=%d otherAudio=%d outputVolume=%.2f",
                   tag, session.category, session.mode, active, session.isOtherAudioPlaying, session.outputVolume);
}
#else
#define RCAudioLogAudioSession(...) do {} while (0)
#endif

static void RCAudioApplyBackgroundPolicy(AVPlayer *player) {
    if (!player) return;
    if (@available(iOS 15.0, *)) {
        player.audiovisualBackgroundPlaybackPolicy = AVPlayerAudiovisualBackgroundPlaybackPolicyContinuesIfPossible;
    }
}

#if RCAudioDiagnostics
static NSUInteger RCAudioLayerCount(void) {
    @synchronized (gRCAudioLock) {
        return gRCAudioLayers.count;
    }
}
#endif

static BOOL RCAudioHasDetachedPlayers(void) {
    @synchronized (gRCAudioLock) {
        return gRCAudioDetached.count > 0;
    }
}

static void RCAudioRememberLayer(AVPlayerLayer *layer, AVPlayer *player) {
    if (!layer) return;
    if (gRCAudioOn) RCAudioApplyBackgroundPolicy(player);
    @synchronized (gRCAudioLock) {
        [gRCAudioLayers addObject:layer];
    }
}

static BOOL RCAudioProtectionActive(void) {
    if (!gRCAudioProtectPlayback) return NO;
    if (CFAbsoluteTimeGetCurrent() > gRCAudioProtectUntil) {
        gRCAudioProtectPlayback = NO;
        return NO;
    }
    return YES;
}

// A player can call stop on its own when the app backgrounds, which reaches -[AVPlayer pause].
// While the device is locking, that stop is held off for the detached player for a few seconds;
// nothing is resumed later because nothing was allowed to pause.
static BOOL RCAudioShouldProtectPlayer(AVPlayer *player) {
    if (!player || !gRCAudioOn || !RCAudioProtectionActive()) return NO;
    @synchronized (gRCAudioLock) {
        for (AVPlayer *detached in gRCAudioDetached.objectEnumerator) {
            if (detached == player) return YES;
        }
    }
    return NO;
}

#if RCAudioDiagnostics
static void RCAudioLogPlayerState(AVPlayer *player, NSString *tag) {
    if (!player) return;
    AVPlayerItem *item = player.currentItem;
    NSUInteger audioTracks = item.asset.tracks.count;
    RCAudioFileLog(@"%@ player=%p rate=%.2f status=%ld muted=%d volume=%.2f itemStatus=%ld tracks=%lu error=%@",
                   tag, player, player.rate, (long)player.timeControlStatus,
                   player.isMuted, player.volume, (long)item.status,
                   (unsigned long)audioTracks, item.error);
}
#else
#define RCAudioLogPlayerState(...) do {} while (0)
#endif

// Replaces -[AVPlayerLayer setPlayer:]
static void RCAudioSetPlayer(id self, SEL _cmd, AVPlayer *player) {
    if (gRCAudioOriginalSetPlayer) gRCAudioOriginalSetPlayer(self, _cmd, player);
#if RCAudioDiagnostics
    if (gRCAudioSetPlayerLogs < 120) {
        gRCAudioSetPlayerLogs++;
        if (player) {
            RCAudioFileLog(@"setPlayer layer=%p player=%p rate=%.2f status=%ld",
                           self, player, player.rate, (long)player.timeControlStatus);
        } else {
            RCAudioFileLog(@"setPlayer layer=%p player=nil", self);
        }
    }
#endif
    RCAudioRememberLayer((AVPlayerLayer *)self, player);
}

// Diagnostic only: tells us whether the app itself (or AVFoundation) pauses the player.
static void RCAudioPause(id self, SEL _cmd) {
    if (!gRCAudioOn) {
        if (gRCAudioOriginalPause) gRCAudioOriginalPause(self, _cmd);
        return;
    }
    AVPlayer *player = (AVPlayer *)self;
    if (RCAudioShouldProtectPlayer(player)) {
        RCAudioLogPlayerState(player, @"pause SUPPRESSED");
        return;
    }
    RCAudioFileLog(@"AVPlayer pause player=%p rate=%.2f status=%ld",
                   player, player.rate, (long)player.timeControlStatus);
#if RCAudioDiagnostics
    NSArray<NSString *> *stack = [NSThread callStackSymbols];
    if (stack.count > 15) stack = [stack subarrayWithRange:NSMakeRange(0, 15)];
    RCAudioFileLog(@"pause stack:\n%@", [stack componentsJoinedByString:@"\n"]);
#endif
    if (gRCAudioOriginalPause) gRCAudioOriginalPause(self, _cmd);
}

static void RCAudioSetRate(id self, SEL _cmd, float rate) {
    if (!gRCAudioOn) {
        if (gRCAudioOriginalSetRate) gRCAudioOriginalSetRate(self, _cmd, rate);
        return;
    }
    if (rate == 0.0f) {
        AVPlayer *player = (AVPlayer *)self;
        if (RCAudioShouldProtectPlayer(player)) {
            RCAudioLogPlayerState(player, @"setRate:0 SUPPRESSED");
            return;
        }
        RCAudioFileLog(@"AVPlayer setRate:0 player=%p currentRate=%.2f status=%ld",
                       player, player.rate, (long)player.timeControlStatus);
#if RCAudioDiagnostics
        NSArray<NSString *> *stack = [NSThread callStackSymbols];
        if (stack.count > 15) stack = [stack subarrayWithRange:NSMakeRange(0, 15)];
        RCAudioFileLog(@"setRate:0 stack:\n%@", [stack componentsJoinedByString:@"\n"]);
#endif
    }
    if (gRCAudioOriginalSetRate) gRCAudioOriginalSetRate(self, _cmd, rate);
}

static BOOL RCAudioSetActive(id self, SEL _cmd, BOOL active, NSError **error) {
    if (!gRCAudioOn) {
        return gRCAudioOriginalSetActive ? gRCAudioOriginalSetActive(self, _cmd, active, error) : NO;
    }
    if (!active && RCAudioProtectionActive()) {
        RCAudioFileLog(@"setActive:NO SUPPRESSED");
        return YES;
    }
    RCAudioLogAudioSession([NSString stringWithFormat:@"setActive:%d before", active]);
    BOOL result = gRCAudioOriginalSetActive ? gRCAudioOriginalSetActive(self, _cmd, active, error) : NO;
    RCAudioLogAudioSession([NSString stringWithFormat:@"setActive:%d after", active]);
    return result;
}

static BOOL RCAudioSetActiveOptions(id self, SEL _cmd, BOOL active, NSUInteger options, NSError **error) {
    if (!gRCAudioOn) {
        return gRCAudioOriginalSetActiveOptions ? gRCAudioOriginalSetActiveOptions(self, _cmd, active, options, error) : NO;
    }
    if (!active && RCAudioProtectionActive()) {
        RCAudioFileLog(@"setActive:NO options=%lu SUPPRESSED", (unsigned long)options);
        return YES;
    }
    RCAudioLogAudioSession([NSString stringWithFormat:@"setActive:%d options=%lu before", active, (unsigned long)options]);
    BOOL result = gRCAudioOriginalSetActiveOptions ? gRCAudioOriginalSetActiveOptions(self, _cmd, active, options, error) : NO;
    RCAudioLogAudioSession([NSString stringWithFormat:@"setActive:%d options=%lu after", active, (unsigned long)options]);
    return result;
}

static BOOL RCAudioSetActiveOne(id self, SEL _cmd, BOOL active) {
    if (!gRCAudioOn) {
        return gRCAudioOriginalSetActiveOne ? gRCAudioOriginalSetActiveOne(self, _cmd, active) : YES;
    }
    if (!active && RCAudioProtectionActive()) {
        RCAudioFileLog(@"setActive:NO (one-arg) SUPPRESSED");
        return YES;
    }
    RCAudioFileLog(@"setActive:%d (one-arg) before", active);
    BOOL result = gRCAudioOriginalSetActiveOne ? gRCAudioOriginalSetActiveOne(self, _cmd, active) : YES;
    RCAudioFileLog(@"setActive:%d (one-arg) after", active);
    return result;
}

static BOOL RCAudioSetCategory(id self, SEL _cmd, id category, id mode, NSUInteger options, NSError **error) {
    if (!gRCAudioOn) {
        return gRCAudioOriginalSetCategory ? gRCAudioOriginalSetCategory(self, _cmd, category, mode, options, error) : NO;
    }
    RCAudioFileLog(@"setCategory:%@ mode:%@ options=%lu before", category, mode, (unsigned long)options);
    BOOL result = gRCAudioOriginalSetCategory ? gRCAudioOriginalSetCategory(self, _cmd, category, mode, options, error) : NO;
    RCAudioFileLog(@"setCategory:%@ mode:%@ options=%lu after result=%d", category, mode, (unsigned long)options, result);
    return result;
}

static void RCAudioSetMuted(id self, SEL _cmd, BOOL muted) {
    if (!gRCAudioOn) {
        if (gRCAudioOriginalSetMuted) gRCAudioOriginalSetMuted(self, _cmd, muted);
        return;
    }
    AVPlayer *player = (AVPlayer *)self;
    RCAudioFileLog(@"AVPlayer setMuted:%d player=%p rate=%.2f status=%ld", muted, player, player.rate, (long)player.timeControlStatus);
    if (muted && RCAudioShouldProtectPlayer(player)) {
        RCAudioFileLog(@"AVPlayer setMuted:%d SUPPRESSED", muted);
        return;
    }
    if (gRCAudioOriginalSetMuted) gRCAudioOriginalSetMuted(self, _cmd, muted);
}

static void RCAudioSetVolume(id self, SEL _cmd, float volume) {
    if (!gRCAudioOn) {
        if (gRCAudioOriginalSetVolume) gRCAudioOriginalSetVolume(self, _cmd, volume);
        return;
    }
    AVPlayer *player = (AVPlayer *)self;
    RCAudioFileLog(@"AVPlayer setVolume:%.2f player=%p rate=%.2f status=%ld", volume, player, player.rate, (long)player.timeControlStatus);
    if (volume <= 0.0f && RCAudioShouldProtectPlayer(player)) {
        RCAudioFileLog(@"AVPlayer setVolume:%.2f SUPPRESSED", volume);
        return;
    }
    if (gRCAudioOriginalSetVolume) gRCAudioOriginalSetVolume(self, _cmd, volume);
}

// Some players tear the item down as part of their stop. Keep the current item while the
// device is locking; replacing it with nil would silence the player even with rate at 1.
static void RCAudioReplaceItem(id self, SEL _cmd, AVPlayerItem *item) {
    if (!gRCAudioOn) {
        if (gRCAudioOriginalReplaceItem) gRCAudioOriginalReplaceItem(self, _cmd, item);
        return;
    }
    AVPlayer *player = (AVPlayer *)self;
    RCAudioFileLog(@"AVPlayer replaceCurrentItem:%p player=%p rate=%.2f status=%ld",
                   item, player, player.rate, (long)player.timeControlStatus);
    if (!item && RCAudioShouldProtectPlayer(player)) {
        RCAudioFileLog(@"AVPlayer replaceCurrentItem:nil SUPPRESSED");
        return;
    }
    if (gRCAudioOriginalReplaceItem) gRCAudioOriginalReplaceItem(self, _cmd, item);
}

static void RCAudioSetCurrentItem(id self, SEL _cmd, AVPlayerItem *item) {
    if (!gRCAudioOn) {
        if (gRCAudioOriginalSetCurrentItem) gRCAudioOriginalSetCurrentItem(self, _cmd, item);
        return;
    }
    AVPlayer *player = (AVPlayer *)self;
    RCAudioFileLog(@"AVPlayer setCurrentItem:%p player=%p rate=%.2f status=%ld",
                   item, player, player.rate, (long)player.timeControlStatus);
    if (!item && RCAudioShouldProtectPlayer(player)) {
        RCAudioFileLog(@"AVPlayer setCurrentItem:nil SUPPRESSED");
        return;
    }
    if (gRCAudioOriginalSetCurrentItem) gRCAudioOriginalSetCurrentItem(self, _cmd, item);
}

static void RCAudioRemoveAllItems(id self, SEL _cmd) {
    if (!gRCAudioOn) {
        if (gRCAudioOriginalRemoveAllItems) gRCAudioOriginalRemoveAllItems(self, _cmd);
        return;
    }
    AVPlayer *player = (AVPlayer *)self;
    RCAudioFileLog(@"AVQueuePlayer removeAllItems player=%p rate=%.2f status=%ld",
                   player, player.rate, (long)player.timeControlStatus);
    if (RCAudioShouldProtectPlayer(player)) {
        RCAudioFileLog(@"AVQueuePlayer removeAllItems SUPPRESSED");
        return;
    }
    if (gRCAudioOriginalRemoveAllItems) gRCAudioOriginalRemoveAllItems(self, _cmd);
}

static BOOL RCAudioReadNotifyState(int token) {
    uint64_t state = 0;
    return token != NOTIFY_TOKEN_INVALID && notify_get_state(token, &state) == NOTIFY_STATUS_OK && state != 0;
}

// YES while the device is locking. lockstate is posted by SpringBoard as it locks;
// hasBlankedScreen covers the screen already being off, where lockstate can arrive later. When
// neither name can be read at all, detach anyway: keeping the audio going is what the switch is
// for, even if that means Picture in Picture may not start.
static BOOL RCAudioDeviceLocking(void) {
    if (RCAudioReadNotifyState(gRCAudioLockToken)) return YES;
    if (RCAudioReadNotifyState(gRCAudioBlankToken)) return YES;
    if (gRCAudioLockToken == NOTIFY_TOKEN_INVALID && gRCAudioBlankToken == NOTIFY_TOKEN_INVALID) return YES;
    return NO;
}

static void RCAudioDetachNow(BOOL force) {
    if (!gRCAudioOn) {
        RCAudioFileLog(@"detach skipped: switch off");
        return;
    }
    BOOL locking = RCAudioDeviceLocking();
    if (!force && !locking) {
        RCAudioFileLog(@"detach skipped: not locking (appState=%ld lock=%d blank=%d)",
                       (long)[UIApplication sharedApplication].applicationState,
                       RCAudioReadNotifyState(gRCAudioLockToken),
                       RCAudioReadNotifyState(gRCAudioBlankToken));
        return;
    }

    RCAudioLogAudioSession(@"before detach");
    NSArray<AVPlayerLayer *> *layers = nil;
    @synchronized (gRCAudioLock) {
        layers = gRCAudioLayers.allObjects;
    }
    NSUInteger detached = 0;
    for (AVPlayerLayer *layer in layers) {
        AVPlayer *player = layer.player;
        // A paused video has no audio to preserve; detaching it would only wake the audio
        // session and do pointless bookkeeping.
        if (!player || player.rate <= 0.0f) continue;
        RCAudioApplyBackgroundPolicy(player);
        @synchronized (gRCAudioLock) {
            [gRCAudioDetached setObject:player forKey:layer];
        }
        layer.player = nil;
        detached++;
    }
    RCAudioFileLog(@"detach force=%d appState=%ld lock=%d blank=%d layers=%lu detached=%lu",
                   force, (long)[UIApplication sharedApplication].applicationState,
                   RCAudioReadNotifyState(gRCAudioLockToken),
                   RCAudioReadNotifyState(gRCAudioBlankToken),
                   (unsigned long)layers.count, (unsigned long)detached);
    if (detached > 0) {
        gRCAudioProtectPlayback = YES;
        gRCAudioProtectUntil = CFAbsoluteTimeGetCurrent() + 8.0;
        RCAudioFileLog(@"holding the app's stop for %lu detached player(s) for 8s", (unsigned long)detached);
        AVAudioSession *session = [AVAudioSession sharedInstance];
        NSError *categoryError = nil;
        NSError *activeError = nil;
        BOOL categoryOK = [session setCategory:AVAudioSessionCategoryPlayback mode:AVAudioSessionModeMoviePlayback options:0 error:&categoryError];
        BOOL activeOK = [session setActive:YES error:&activeError];
        RCAudioFileLog(@"activate audio session category=%d active=%d categoryError=%@ activeError=%@",
                       categoryOK, activeOK, categoryError, activeError);
        (void)categoryOK;
        (void)activeOK;
    }
    RCAudioLogAudioSession(@"after detach");
}

static void RCAudioDetach(void) {
    RCAudioDetachNow(NO);
}

static void RCAudioReattach(void) {
    if (!RCAudioHasDetachedPlayers()) {
        gRCAudioProtectPlayback = NO;
        return;
    }
    RCAudioLogAudioSession(@"before reattach");
    NSMutableArray<NSArray *> *pairs = [NSMutableArray array];
    @synchronized (gRCAudioLock) {
        for (AVPlayerLayer *layer in gRCAudioDetached.keyEnumerator) {
            AVPlayer *player = [gRCAudioDetached objectForKey:layer];
            if (player) [pairs addObject:@[ layer, player ]];
        }
        [gRCAudioDetached removeAllObjects];
    }
    for (NSArray *pair in pairs) {
        AVPlayerLayer *layer = pair[0];
        AVPlayer *player = pair[1];
        if (!layer.player) layer.player = player;
    }
    if (pairs.count) {
        RCAudioFileLog(@"reattach %lu layer(s) appState=%ld",
                       (unsigned long)pairs.count,
                       (long)[UIApplication sharedApplication].applicationState);
    }
    gRCAudioProtectPlayback = NO;
    RCAudioLogAudioSession(@"after reattach");
}

static void RCAudioInstallAudioHooks(void) {
    if (gRCAudioAudioHooksInstalled) return;
    gRCAudioAudioHooksInstalled = YES;

    Method pause = class_getInstanceMethod([AVPlayer class], @selector(pause));
    if (pause) {
        gRCAudioOriginalPause = (void *)method_getImplementation(pause);
        method_setImplementation(pause, (IMP)RCAudioPause);
    }
    Method setRate = class_getInstanceMethod([AVPlayer class], @selector(setRate:));
    if (setRate) {
        gRCAudioOriginalSetRate = (void *)method_getImplementation(setRate);
        method_setImplementation(setRate, (IMP)RCAudioSetRate);
    }
    Method setActive = class_getInstanceMethod([AVAudioSession class], @selector(setActive:error:));
    if (setActive) {
        gRCAudioOriginalSetActive = (void *)method_getImplementation(setActive);
        method_setImplementation(setActive, (IMP)RCAudioSetActive);
    }
    Method setActiveOptions = class_getInstanceMethod([AVAudioSession class], @selector(setActive:withOptions:error:));
    if (setActiveOptions) {
        gRCAudioOriginalSetActiveOptions = (void *)method_getImplementation(setActiveOptions);
        method_setImplementation(setActiveOptions, (IMP)RCAudioSetActiveOptions);
    }
    Method setActiveOne = class_getInstanceMethod([AVAudioSession class], NSSelectorFromString(@"setActive:"));
    if (setActiveOne) {
        gRCAudioOriginalSetActiveOne = (void *)method_getImplementation(setActiveOne);
        method_setImplementation(setActiveOne, (IMP)RCAudioSetActiveOne);
    }
    Method setCategory = class_getInstanceMethod([AVAudioSession class], @selector(setCategory:mode:options:error:));
    if (setCategory) {
        gRCAudioOriginalSetCategory = (void *)method_getImplementation(setCategory);
        method_setImplementation(setCategory, (IMP)RCAudioSetCategory);
    }
    Method setMuted = class_getInstanceMethod([AVPlayer class], @selector(setMuted:));
    if (setMuted) {
        gRCAudioOriginalSetMuted = (void *)method_getImplementation(setMuted);
        method_setImplementation(setMuted, (IMP)RCAudioSetMuted);
    }
    Method setVolume = class_getInstanceMethod([AVPlayer class], @selector(setVolume:));
    if (setVolume) {
        gRCAudioOriginalSetVolume = (void *)method_getImplementation(setVolume);
        method_setImplementation(setVolume, (IMP)RCAudioSetVolume);
    }
    Method replaceItem = class_getInstanceMethod([AVPlayer class], @selector(replaceCurrentItemWithPlayerItem:));
    if (replaceItem) {
        gRCAudioOriginalReplaceItem = (void *)method_getImplementation(replaceItem);
        method_setImplementation(replaceItem, (IMP)RCAudioReplaceItem);
    }
    Method setCurrentItem = class_getInstanceMethod([AVPlayer class], NSSelectorFromString(@"setCurrentItem:"));
    if (setCurrentItem) {
        gRCAudioOriginalSetCurrentItem = (void *)method_getImplementation(setCurrentItem);
        method_setImplementation(setCurrentItem, (IMP)RCAudioSetCurrentItem);
    }
    Class queueClass = NSClassFromString(@"AVQueuePlayer");
    Method removeAllItems = queueClass ? class_getInstanceMethod(queueClass, NSSelectorFromString(@"removeAllItems")) : NULL;
    if (removeAllItems) {
        gRCAudioOriginalRemoveAllItems = (void *)method_getImplementation(removeAllItems);
        method_setImplementation(removeAllItems, (IMP)RCAudioRemoveAllItems);
    }
    RCAudioFileLog(@"AVPlayer pause hook %@ setRate %@ mute/volume %@/%@ replaceItem %@/%@ audioSession hooks %@/%@/%@/%@",
                   pause ? @"installed" : @"missing", setRate ? @"installed" : @"missing",
                   setMuted ? @"installed" : @"missing", setVolume ? @"installed" : @"missing",
                   replaceItem ? @"installed" : @"missing", removeAllItems ? @"installed" : @"missing",
                   setActive ? @"installed" : @"missing", setActiveOptions ? @"installed" : @"missing",
                   setActiveOne ? @"installed" : @"missing", setCategory ? @"installed" : @"missing");
    RCAudioFileLog(@"AVPlayerViewController %@", NSClassFromString(@"AVPlayerViewController") ? @"present" : @"absent");
}

static void RCAudioReadEnabled(void) {
    uint64_t state = 0;
    if (gRCAudioEnabledToken == NOTIFY_TOKEN_INVALID) {
        RCAudioFileLog(@"switch state unreadable: no token");
        return;
    }
    uint32_t status = notify_get_state(gRCAudioEnabledToken, &state);
    if (status != NOTIFY_STATUS_OK) {
        RCAudioFileLog(@"switch state unreadable: notify_get_state=%u", status);
        return;
    }
    BOOL on = state != 0;
    if (on == gRCAudioOn) return;
    gRCAudioOn = on;
    RCAudioFileLog(@"Keep Audio When Locked %@", on ? @"on" : @"off");
    if (!on) {
        gRCAudioProtectPlayback = NO;
        return;
    }
    RCAudioInstallAudioHooks();
    // Players made while the switch was off keep whatever policy the app gave them; bring
    // the ones already on screen up to date now.
    NSArray<AVPlayerLayer *> *layers = nil;
    @synchronized (gRCAudioLock) {
        layers = gRCAudioLayers.allObjects;
    }
    for (AVPlayerLayer *layer in layers) RCAudioApplyBackgroundPolicy(layer.player);
}

static BOOL RCAudioAppIsActive(void) {
    return [UIApplication sharedApplication].applicationState == UIApplicationStateActive;
}

// Between willResignActive and didEnterBackground, when a late lock notification can still be
// acted on. In the background the app may already be in Picture in Picture, whose layer must be
// left alone.
static BOOL RCAudioAppIsInactive(void) {
    return [UIApplication sharedApplication].applicationState == UIApplicationStateInactive;
}

static void RCAudioStart(void) {
    gRCAudioLock = [NSObject new];
    gRCAudioLayers = [NSHashTable weakObjectsHashTable];
    gRCAudioDetached = [NSMapTable weakToStrongObjectsMapTable];

    uint32_t enabledStatus = NOTIFY_STATUS_OK;
    uint32_t lockStatus = NOTIFY_STATUS_OK;
    uint32_t blankStatus = NOTIFY_STATUS_OK;
    int token = NOTIFY_TOKEN_INVALID;
    enabledStatus = notify_register_check(kRCKeepAudioPlayingLocked, &token);
    if (enabledStatus == NOTIFY_STATUS_OK) {
        gRCAudioEnabledToken = token;
    }
    token = NOTIFY_TOKEN_INVALID;
    lockStatus = notify_register_check("com.apple.springboard.lockstate", &token);
    if (lockStatus == NOTIFY_STATUS_OK) {
        gRCAudioLockToken = token;
    }
    token = NOTIFY_TOKEN_INVALID;
    blankStatus = notify_register_check("com.apple.springboard.hasBlankedScreen", &token);
    if (blankStatus == NOTIFY_STATUS_OK) {
        gRCAudioBlankToken = token;
    }
    RCAudioReadEnabled();
    RCAudioFileLog(@"start bundle=%@ tokens(switch=%u/%d lock=%u/%d blank=%u/%d) on=%d",
                   [NSBundle mainBundle].bundleIdentifier,
                   enabledStatus, gRCAudioEnabledToken,
                   lockStatus, gRCAudioLockToken,
                   blankStatus, gRCAudioBlankToken,
                   gRCAudioOn);

    int dispatchToken = NOTIFY_TOKEN_INVALID;
    notify_register_dispatch(kRCKeepAudioPlayingLocked, &dispatchToken, dispatch_get_main_queue(), ^(int t) {
        RCAudioReadEnabled();
        // Turning the switch off while the app is in the background leaves the layer detached
        // until the app is active again; attaching it in the background would pause the audio.
        if (!gRCAudioOn && RCAudioAppIsActive()) RCAudioReattach();
    });

    // SpringBoard posts this just before it locks, earlier than willResignActive. Only a
    // foreground app detaches: with Picture in Picture already up the app is in the background
    // and its PiP layer must be left alone.
    int willLockToken = NOTIFY_TOKEN_INVALID;
    notify_register_dispatch(kRCDeviceWillLock, &willLockToken, dispatch_get_main_queue(), ^(int t) {
        if (!gRCAudioOn) return;
        RCAudioFileLog(@"device_will_lock appState=%ld lock=%d blank=%d layers=%lu",
                       (long)[UIApplication sharedApplication].applicationState,
                       RCAudioReadNotifyState(gRCAudioLockToken),
                       RCAudioReadNotifyState(gRCAudioBlankToken),
                       (unsigned long)RCAudioLayerCount());
        if (!RCAudioAppIsActive() && !RCAudioAppIsInactive()) {
            RCAudioFileLog(@"device_will_lock ignored: app not foreground/inactive");
            return;
        }
        RCAudioDetachNow(YES);
        // A lock can be refused (a call is up, say). If the app is still in front and the
        // device never locked, put the video back instead of leaving it blank.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (RCAudioAppIsActive() && !RCAudioDeviceLocking()) {
                RCAudioFileLog(@"lock did not happen; reattaching");
                RCAudioReattach();
            }
        });
    });

    // A lock that arrives a moment after the app resigns is still caught.
    dispatchToken = NOTIFY_TOKEN_INVALID;
    notify_register_dispatch("com.apple.springboard.lockstate", &dispatchToken, dispatch_get_main_queue(), ^(int t) {
        if (!gRCAudioOn) return;
        uint64_t state = 0;
        notify_get_state(t, &state);
        RCAudioFileLog(@"lockstate=%llu appState=%ld", (unsigned long long)state,
                       (long)[UIApplication sharedApplication].applicationState);
        if (RCAudioAppIsInactive()) RCAudioDetach();
    });
    dispatchToken = NOTIFY_TOKEN_INVALID;
    notify_register_dispatch("com.apple.springboard.hasBlankedScreen", &dispatchToken, dispatch_get_main_queue(), ^(int t) {
        if (!gRCAudioOn) return;
        uint64_t state = 0;
        notify_get_state(t, &state);
        RCAudioFileLog(@"hasBlankedScreen=%llu appState=%ld", (unsigned long long)state,
                       (long)[UIApplication sharedApplication].applicationState);
        if (RCAudioAppIsInactive()) RCAudioDetach();
    });

    Method setPlayer = class_getInstanceMethod([AVPlayerLayer class], @selector(setPlayer:));
    if (setPlayer) {
        gRCAudioOriginalSetPlayer = (void *)method_getImplementation(setPlayer);
        method_setImplementation(setPlayer, (IMP)RCAudioSetPlayer);
    }
    RCAudioFileLog(@"AVPlayerLayer setPlayer hook %@", setPlayer ? @"installed" : @"missing");


    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserverForName:UIApplicationWillResignActiveNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *note) {
        if (!gRCAudioOn) return;
        RCAudioFileLog(@"willResignActive appState=%ld lock=%d blank=%d layers=%lu",
                       (long)[UIApplication sharedApplication].applicationState,
                       RCAudioReadNotifyState(gRCAudioLockToken),
                       RCAudioReadNotifyState(gRCAudioBlankToken),
                       (unsigned long)RCAudioLayerCount());
        RCAudioLogAudioSession(@"willResignActive");
        RCAudioDetach();
    }];
    [center addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *note) {
        RCAudioFileLog(@"didBecomeActive appState=%ld", (long)[UIApplication sharedApplication].applicationState);
        RCAudioLogAudioSession(@"didBecomeActive");
        RCAudioReattach();
    }];
}

__attribute__((constructor)) static void RCBackgroundAudioInit(void) {
    @autoreleasepool {
        RCAudioFileLog(@"loaded into %@", [NSBundle mainBundle].bundleIdentifier);
        // The filter is the allowlist; it loads this dylib only into supported apps.
        RCAudioStart();
    }
}
