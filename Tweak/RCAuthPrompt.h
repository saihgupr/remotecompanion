#import <Foundation/Foundation.h>

// Authenticate: asks for Face ID or Touch ID (and, when allowed, the device passcode) from
// SpringBoard, for a step of a trigger's actions or a trigger that requires it. Runs on a
// trigger's thread and waits for the answer; on the main thread it fails at once.
//   reason: the text under the prompt (Touch ID and the passcode screen show it; Face ID
//           shows it only when Face ID fails)
//   allowPasscode: YES lets the device passcode stand in when Face ID or Touch ID fails or
//                  isn't set up
//   timeout: seconds (0 or less: no limit); the prompt closes when it runs out
//   stopped: checked while waiting; YES closes the prompt (the run was stopped)
//   detail: set to a short reason for the log when it doesn't pass
typedef NS_ENUM(NSInteger, RCAuthResult) {
    RCAuthPassed = 0,
    RCAuthFailed,       // not recognized, or locked out
    RCAuthCancelled,    // Cancel, or closed by the system (another app, the lock button)
    RCAuthUnavailable,  // no Face ID, Touch ID or passcode set up
    RCAuthTimedOut,
    RCAuthStopped,
};

RCAuthResult RCAuthPromptRun(NSString *reason, BOOL allowPasscode, double timeout, BOOL (^stopped)(void), NSString **detail);

// Whether one of RC's own prompts is up (main thread or not), so Touch ID triggers leave the
// sensor to it
BOOL RCAuthPromptActive(void);

// A word for the log and the run record
NSString *RCAuthResultName(RCAuthResult result);
