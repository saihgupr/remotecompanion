#import "RCCameraUse.h"
#import <notify.h>

static const char *const kRCCameraNames[] = {
    "com.apple.isp.frontcamerapower", // the front one first
    "com.apple.isp.backcamerapower",
    "com.apple.isp.backtelecamerapower",
    "com.apple.isp.backsuperwidecamerapower",
};
enum { kRCCameraCount = sizeof(kRCCameraNames) / sizeof(kRCCameraNames[0]) };

static int g_tokens[kRCCameraCount];
static BOOL (^g_flashlightOnly)(void);
static BOOL g_inUse = NO; // main thread: what was last told

RCCameraUse RCCameraUseNow(void) {
    if (!g_flashlightOnly) return RCCameraUseNone;
    RCCameraUse use = RCCameraUseNone;
    for (int i = 0; i < kRCCameraCount; i++) {
        uint64_t power = 0;
        if (notify_get_state(g_tokens[i], &power) == NOTIFY_STATUS_OK && power) use |= i == 0 ? RCCameraUseFront : RCCameraUseRear;
    }
    if (use == RCCameraUseRear && g_flashlightOnly()) return RCCameraUseNone;
    return use;
}

void RCCameraUseStart(BOOL (^flashlightOnly)(void), dispatch_block_t started, dispatch_block_t stopped) {
    if (g_flashlightOnly) return;
    static NSUInteger change = 0;
    void (^changed)(int) = ^(__unused int token) {
        NSUInteger this = ++change;
        // Several announcements come at once, and the power goes off for a moment between two cameras or modes
        NSTimeInterval wait = g_inUse ? 1.0 : 0.4;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(wait * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (this != change) return;
            BOOL inUse = RCCameraUseNow() != RCCameraUseNone;
            if (inUse == g_inUse) return;
            g_inUse = inUse;
            if (inUse) started();
            else stopped();
        });
    };
    for (int i = 0; i < kRCCameraCount; i++) {
        if (notify_register_dispatch(kRCCameraNames[i], &g_tokens[i], dispatch_get_main_queue(), changed) != NOTIFY_STATUS_OK) g_tokens[i] = NOTIFY_TOKEN_INVALID;
    }
    g_flashlightOnly = [flashlightOnly copy];
    g_inUse = RCCameraUseNow() != RCCameraUseNone; // in use since before SpringBoard started
}
