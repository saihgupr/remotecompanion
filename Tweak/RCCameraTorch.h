#import <Foundation/Foundation.h>

// The flashlight while an app is using the camera. iOS turns its own flashlight off then, and a torch
// lit from SpringBoard stops the app's camera. The app can light the torch of the camera it has open,
// as its own flash button does, so SpringBoard asks RemoteCompanion inside the app to do it.

NS_ASSUME_NONNULL_BEGIN

// In an app: ready to light the torch while its camera runs
void RCCameraTorchStartInApp(void);

// In SpringBoard: changed runs on the main thread when the torch changes, or a camera starts or stops
void RCCameraTorchStart(dispatch_block_t _Nullable changed);
// An app with RemoteCompanion in it is using a camera
BOOL RCCameraTorchInUse(void);
// 0 while off
float RCCameraTorchLevel(void);
// Away from the main thread it waits for the light. NO when it didn't change.
BOOL RCCameraTorchSet(float level);
// Runs play at once, or while a camera is in use, as soon as its app lets haptics through
void RCCameraPlayHaptic(dispatch_block_t play);

NS_ASSUME_NONNULL_END
