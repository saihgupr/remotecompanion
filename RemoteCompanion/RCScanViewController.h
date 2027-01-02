#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, RCScanMode) {
    RCScanModeCamera = 0,
    RCScanModePhoto = 1,
};

typedef NS_ENUM(NSInteger, RCScanResultStatus) {
    RCScanResultStatusCopied = 0,
    RCScanResultStatusCancelled = 1,
    RCScanResultStatusError = 2,
};

@interface RCScanViewController : UIViewController

@property (nonatomic, copy, nullable) NSString *sessionId;
@property (nonatomic, copy, nullable) void (^completion)(RCScanResultStatus status, NSString * _Nullable text, NSString * _Nullable errorMessage);

- (instancetype)initWithMode:(RCScanMode)mode;

@end

NS_ASSUME_NONNULL_END
