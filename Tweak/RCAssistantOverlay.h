#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, RCAssistantOverlayMode) {
    RCAssistantOverlayModeTalk = 0,
    RCAssistantOverlayModeType = 1,
    RCAssistantOverlayModeChat = 2,
};

typedef NSDictionary<NSString *, id> * _Nonnull (^RCAssistantOverlayExecutor)(NSString *utterance);
typedef NSDictionary<NSString *, id> * _Nonnull (^RCAssistantOverlayConfigProvider)(void);

void RCAssistantOverlayConfigure(RCAssistantOverlayExecutor executor,
                                 RCAssistantOverlayConfigProvider configProvider);

/// Shows (or switches mode on) the floating Siri-like RC Assistant overlay over any app,
/// the Home Screen, or the Lock Screen. Safe to call from any thread.
void RCAssistantOverlayShow(RCAssistantOverlayMode mode, NSString * _Nullable initialUtterance);

/// Dismisses the overlay if it is currently visible. Safe to call from any thread.
void RCAssistantOverlayDismiss(void);

/// Returns YES if the overlay is currently visible.
BOOL RCAssistantOverlayIsVisible(void);

NS_ASSUME_NONNULL_END
