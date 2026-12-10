#import "RCAuthPrompt.h"
#import <LocalAuthentication/LocalAuthentication.h>
#import <stdatomic.h>

void RCMenuWakeScreenIfOff(void); // Tweak.x

static atomic_int g_rcAuthPromptsUp = 0;

BOOL RCAuthPromptActive(void) {
    return atomic_load(&g_rcAuthPromptsUp) > 0;
}

NSString *RCAuthResultName(RCAuthResult result) {
    switch (result) {
        case RCAuthPassed: return @"passed";
        case RCAuthFailed: return @"failed";
        case RCAuthCancelled: return @"cancelled";
        case RCAuthUnavailable: return @"unavailable";
        case RCAuthTimedOut: return @"timed out";
        case RCAuthStopped: return @"stopped";
    }
    return @"failed";
}

static RCAuthResult rc_auth_result_for_error(NSError *error, NSString **detail) {
    if (detail) *detail = [NSString stringWithFormat:@"%@ (%ld)", error.localizedDescription ?: @"", (long)error.code];
    switch (error.code) {
        case LAErrorUserCancel:
        case LAErrorSystemCancel:
        case LAErrorAppCancel:
        case LAErrorUserFallback: // only with Face ID or Touch ID alone, where the button is hidden
            return RCAuthCancelled;
        case LAErrorPasscodeNotSet:
        case LAErrorBiometryNotAvailable:
        case LAErrorBiometryNotEnrolled:
            return RCAuthUnavailable;
        default:
            return RCAuthFailed;
    }
}

RCAuthResult RCAuthPromptRun(NSString *reason, BOOL allowPasscode, double timeout, BOOL (^stopped)(void), NSString **detail) {
    if (detail) *detail = nil;
    if ([NSThread isMainThread]) {
        if (detail) *detail = @"can't wait on the main thread";
        return RCAuthFailed;
    }
    if (!reason.length) reason = @"Confirm to continue.";

    LAContext *context = [[LAContext alloc] init];
    LAPolicy policy = allowPasscode ? LAPolicyDeviceOwnerAuthentication : LAPolicyDeviceOwnerAuthenticationWithBiometrics;
    // Face ID or Touch ID alone: no Enter Password button (it would only end the step)
    if (!allowPasscode) context.localizedFallbackTitle = @"";

    NSError *canError = nil;
    if (![context canEvaluatePolicy:policy error:&canError]) {
        return rc_auth_result_for_error(canError, detail);
    }

    __block BOOL success = NO;
    __block NSError *replyError = nil;
    dispatch_semaphore_t reply = dispatch_semaphore_create(0);

    // The prompt can't be seen on a dark screen
    RCMenuWakeScreenIfOff();
    atomic_fetch_add(&g_rcAuthPromptsUp, 1);
    [context evaluatePolicy:policy localizedReason:reason reply:^(BOOL ok, NSError *error) {
        success = ok;
        replyError = error;
        dispatch_semaphore_signal(reply);
    }];

    RCAuthResult result = RCAuthFailed;
    BOOL closedByUs = NO;
    CFAbsoluteTime deadline = timeout > 0 ? CFAbsoluteTimeGetCurrent() + timeout : 0;
    while (YES) {
        if (dispatch_semaphore_wait(reply, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.2 * NSEC_PER_SEC))) == 0) break;
        if (stopped && stopped()) { result = RCAuthStopped; closedByUs = YES; break; }
        if (deadline && CFAbsoluteTimeGetCurrent() >= deadline) { result = RCAuthTimedOut; closedByUs = YES; break; }
    }
    if (closedByUs) {
        // Closes the prompt; its reply (AppCancel) follows, wait for it briefly so the sensor is
        // free again before the run goes on
        [context invalidate];
        dispatch_semaphore_wait(reply, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2 * NSEC_PER_SEC)));
        if (detail) *detail = result == RCAuthStopped ? @"the run was stopped" : @"no answer in time";
    } else if (success) {
        result = RCAuthPassed;
    } else {
        result = rc_auth_result_for_error(replyError, detail);
    }
    // The finger's lift after a Touch ID match reaches the sensor's HID events a moment later:
    // keep Touch ID triggers away from it
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
        atomic_fetch_sub(&g_rcAuthPromptsUp, 1);
    });
    return result;
}
