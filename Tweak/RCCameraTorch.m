#import "RCCameraTorch.h"
#import <AVFoundation/AVFoundation.h>
#import <notify.h>
#import <signal.h>
#import <errno.h>

// They carry the app's process ID in the upper half. The lower half is the brightness in thousandths,
// with kRCTorchReady added in the state an app reports.
static const char *const kRCTorchSet = "com.saihgupr.remotecompanion.torch.set";
static const char *const kRCHapticsAllow = "com.saihgupr.remotecompanion.torch.haptics";
static const char *const kRCHapticsAllowed = "com.saihgupr.remotecompanion.torch.haptics.allowed";
static const char *const kRCTorchState = "com.saihgupr.remotecompanion.torch.state";
static const uint64_t kRCTorchReady = 0x10000;

static uint64_t rc_torch_packed(pid_t pid, float level) {
    return ((uint64_t)(uint32_t)pid << 32) | (uint64_t)lroundf(MAX(0.0f, MIN(1.0f, level)) * 1000.0f);
}

static float rc_torch_level_in(uint64_t state) { return (state & 0xFFFF) / 1000.0f; }

#pragma mark - In the app

@interface RCCameraTorchReporter : NSObject
@end

static RCCameraTorchReporter *g_reporter;
static dispatch_queue_t g_queue, g_hapticsQueue;
static __weak AVCaptureSession *g_session;
static AVCaptureDevice *g_device; // the one watched: the running camera's, nil when it has no torch, such as the front one
static int g_setToken = NOTIFY_TOKEN_INVALID, g_stateToken = NOTIFY_TOKEN_INVALID;

static AVCaptureDevice *rc_torch_device(AVCaptureSession *session) {
    if (!session.isRunning) return nil;
    for (AVCaptureInput *input in session.inputs) {
        if (![input isKindOfClass:[AVCaptureDeviceInput class]]) continue;
        AVCaptureDevice *device = ((AVCaptureDeviceInput *)input).device;
        if (device.hasTorch) return device;
    }
    return nil; // the rear one's torch would stop the front camera
}

// On g_queue
static void rc_torch_report(void) {
    uint64_t was = 0, now = 0;
    notify_get_state(g_stateToken, &was);
    if (g_session.isRunning) now = rc_torch_packed(getpid(), g_device.torchMode == AVCaptureTorchModeOff ? 0 : g_device.torchLevel) | kRCTorchReady;
    else if ((pid_t)(was >> 32) != getpid()) return; // another app's camera
    if (was == now) return;
    notify_set_state(g_stateToken, now);
    notify_post(kRCTorchState);
}

// On g_queue
static void rc_torch_watch(void) {
    AVCaptureDevice *device = rc_torch_device(g_session);
    if (device != g_device) {
        for (NSString *key in @[@"torchMode", @"torchLevel"]) {
            [g_device removeObserver:g_reporter forKeyPath:key];
            [device addObserver:g_reporter forKeyPath:key options:0 context:NULL];
        }
        g_device = device;
    }
    rc_torch_report();
}

// On g_queue
static void rc_torch_apply(float level) {
    AVCaptureDevice *device = g_device;
    if (!device || ![device lockForConfiguration:nil]) return;
    @try {
        if (level <= 0) {
            if ([device isTorchModeSupported:AVCaptureTorchModeOff]) device.torchMode = AVCaptureTorchModeOff;
        } else if (device.isTorchAvailable && [device isTorchModeSupported:AVCaptureTorchModeOn]) {
            // A warm phone allows less than full brightness
            if (![device setTorchModeOnWithLevel:level error:nil]) [device setTorchModeOnWithLevel:AVCaptureMaxAvailableTorchLevel error:nil];
        }
    } @catch (__unused NSException *exception) {
    }
    [device unlockForConfiguration];
}

// iOS plays no haptics, from any app, while one records sound, unless the one recording allows it
static const NSTimeInterval kRCHapticsTime = 2.0;

static void rc_torch_allow_haptics(void) {
    static NSUInteger asked = 0;
    static BOOL before = NO;
    AVAudioSession *audio = [AVAudioSession sharedInstance];
    if (asked++ == 0) before = audio.allowHapticsAndSystemSoundsDuringRecording;
    [audio setAllowHapticsAndSystemSoundsDuringRecording:YES error:nil];
    notify_post(kRCHapticsAllowed);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kRCHapticsTime * NSEC_PER_SEC)), g_hapticsQueue, ^{
        if (--asked == 0) [audio setAllowHapticsAndSystemSoundsDuringRecording:before error:nil];
    });
}

@implementation RCCameraTorchReporter

- (void)observeValueForKeyPath:(__unused NSString *)path ofObject:(__unused id)object change:(__unused NSDictionary *)change context:(__unused void *)context {
    dispatch_async(g_queue, ^{ rc_torch_watch(); });
}

- (void)sessionChanged:(NSNotification *)notification {
    AVCaptureSession *session = notification.object;
    if (![session isKindOfClass:[AVCaptureSession class]]) return;
    dispatch_async(g_queue, ^{
        // An app can have a second one, such as for scanning codes
        if (session != g_session && g_session.isRunning && !session.isRunning) return;
        if (session != g_session) {
            // Changing to another camera doesn't always restart the session
            [g_session removeObserver:g_reporter forKeyPath:@"inputs"];
            g_session = session;
            [session addObserver:g_reporter forKeyPath:@"inputs" options:0 context:NULL];
        }
        if (g_setToken == NOTIFY_TOKEN_INVALID) {
            notify_register_check(kRCTorchState, &g_stateToken);
            notify_register_dispatch(kRCTorchSet, &g_setToken, g_queue, ^(int token) {
                uint64_t wanted = 0;
                if (notify_get_state(token, &wanted) != NOTIFY_STATUS_OK || (pid_t)(wanted >> 32) != getpid()) return;
                rc_torch_watch(); // it may have changed cameras
                rc_torch_apply(rc_torch_level_in(wanted));
            });
            static int hapticsToken;
            notify_register_dispatch(kRCHapticsAllow, &hapticsToken, g_hapticsQueue, ^(__unused int token) {
                if (g_session.isRunning) rc_torch_allow_haptics();
            });
        }
        rc_torch_watch();
    });
}

@end

void RCCameraTorchStartInApp(void) {
    g_reporter = [RCCameraTorchReporter new];
    dispatch_queue_attr_t quick = dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INTERACTIVE, 0);
    g_queue = dispatch_queue_create("com.saihgupr.remotecompanion.torch", quick);
    g_hapticsQueue = dispatch_queue_create("com.saihgupr.remotecompanion.torch.haptics", quick); // so they don't wait for the light
    for (NSNotificationName name in @[AVCaptureSessionDidStartRunningNotification, AVCaptureSessionDidStopRunningNotification,
                                      AVCaptureSessionWasInterruptedNotification, AVCaptureSessionInterruptionEndedNotification]) {
        [[NSNotificationCenter defaultCenter] addObserver:g_reporter selector:@selector(sessionChanged:) name:name object:nil];
    }
}

#pragma mark - In SpringBoard

// Main thread: a haptic waiting for the app, and until when it lets them through
static dispatch_block_t g_waitingHaptic;
static CFAbsoluteTime g_hapticsUntil = 0;

static void rc_play_waiting(void) {
    dispatch_block_t play = g_waitingHaptic;
    g_waitingHaptic = nil;
    if (play) play();
}

static int g_sbSetToken = NOTIFY_TOKEN_INVALID, g_sbStateToken = NOTIFY_TOKEN_INVALID;

static void rc_dispatch_main(dispatch_block_t block) {
    if ([NSThread isMainThread]) block();
    else dispatch_async(dispatch_get_main_queue(), block);
}

void RCCameraTorchStart(dispatch_block_t changed) {
    static int allowedToken;
    notify_register_dispatch(kRCHapticsAllowed, &allowedToken, dispatch_get_main_queue(), ^(__unused int token) {
        g_hapticsUntil = CFAbsoluteTimeGetCurrent() + kRCHapticsTime * 0.75;
        rc_play_waiting();
    });
    notify_register_check(kRCTorchSet, &g_sbSetToken);
    notify_register_dispatch(kRCTorchState, &g_sbStateToken, dispatch_get_main_queue(), ^(__unused int token) { if (changed) changed(); });
}

// 0 without a camera to use. An app that was closed can't take its state back.
static uint64_t rc_torch_state(void) {
    uint64_t state = 0;
    if (g_sbStateToken == NOTIFY_TOKEN_INVALID || notify_get_state(g_sbStateToken, &state) != NOTIFY_STATUS_OK || !(state & kRCTorchReady)) return 0;
    return kill((pid_t)(state >> 32), 0) == 0 || errno == EPERM ? state : 0;
}

BOOL RCCameraTorchInUse(void) { return rc_torch_state() != 0; }

float RCCameraTorchLevel(void) { return rc_torch_level_in(rc_torch_state()); }

BOOL RCCameraTorchSet(float level) {
    uint64_t state = rc_torch_state();
    if (!state) return NO;
    notify_set_state(g_sbSetToken, rc_torch_packed((pid_t)(state >> 32), level));
    notify_post(kRCTorchSet);
    notify_post(kRCHapticsAllow); // one often follows
    if ([NSThread isMainThread]) return YES;
    for (int i = 0; i < 200; i++) {
        if ((RCCameraTorchLevel() > 0) == (level > 0)) return YES;
        usleep(5000);
    }
    return NO;
}

void RCCameraPlayHaptic(dispatch_block_t play) {
    if (!rc_torch_state()) {
        play();
        return;
    }
    rc_dispatch_main(^{
        if (CFAbsoluteTimeGetCurrent() < g_hapticsUntil) {
            play();
            return;
        }
        rc_play_waiting();
        g_waitingHaptic = play;
        notify_post(kRCHapticsAllow);
        // Without an answer it plays anyway
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 5), dispatch_get_main_queue(), ^{
            if (g_waitingHaptic == play) rc_play_waiting();
        });
    });
}
