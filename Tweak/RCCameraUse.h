#import <Foundation/Foundation.h>

// Whether an app is using a camera. iOS announces the power of each one, in every app.

NS_ASSUME_NONNULL_BEGIN

typedef NS_OPTIONS(NSUInteger, RCCameraUse) {
    RCCameraUseNone = 0,
    RCCameraUseRear = 1 << 0,
    RCCameraUseFront = 1 << 1,
};

// flashlightOnly: whether the rear camera has power for iOS's flashlight, and not for an app. started and
// stopped run on the main thread. Going from one camera to the other is neither.
void RCCameraUseStart(BOOL (^flashlightOnly)(void), dispatch_block_t started, dispatch_block_t stopped);
RCCameraUse RCCameraUseNow(void);

NS_ASSUME_NONNULL_END
