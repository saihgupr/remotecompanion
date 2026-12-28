#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Choose a haptic pattern: tapping one plays it. Custom patterns are recorded by tapping a rhythm.
@interface RCHapticPatternViewController : UITableViewController

// Each choice as it's made or, with savesWithButton, the one chosen when Save is tapped
@property (nonatomic, copy, nullable) void (^onPick)(NSString *pattern);
// Shown as a card with Cancel and Save, for a new or edited action
@property (nonatomic, assign) BOOL savesWithButton;

- (instancetype)initWithPattern:(nullable NSString *)pattern allowsNone:(BOOL)allowsNone;

@end

NS_ASSUME_NONNULL_END
