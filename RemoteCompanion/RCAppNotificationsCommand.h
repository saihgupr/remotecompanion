#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// App Notifications action: temporarily mutes, unmutes, or toggles notifications for specific
// apps inside SpringBoard without modifying iOS Settings > Notifications or Focus modes.
// Stored as a single command string:
//   app-notifications {"apps":["com.amazon.Amazon"],"duration":3600,"mode":"mute"}
@interface RCAppNotificationsCommand : NSObject

@property (nonatomic, copy) NSString *mode; // @"mute", @"unmute", @"toggle"
@property (nonatomic, copy) NSArray<NSString *> *apps;
@property (nonatomic, assign) NSInteger durationSeconds; // 0 = until re-enabled

+ (BOOL)isAppNotificationsCommand:(nullable NSString *)command;
+ (nullable instancetype)commandWithString:(nullable NSString *)command;
- (instancetype)initWithMode:(NSString *)mode
                        apps:(nullable NSArray<NSString *> *)apps
             durationSeconds:(NSInteger)durationSeconds;

- (NSString *)string;

+ (NSInteger)parseDurationSeconds:(nullable NSString *)text;
+ (NSString *)formatDurationSeconds:(NSInteger)seconds;

- (NSString *)actionTitle;
- (NSString *)appsSummaryWithResolver:(nullable NSString * _Nullable (^)(NSString *bundleId))resolver;
- (NSString *)actionAccentTextWithResolver:(nullable NSString * _Nullable (^)(NSString *bundleId))resolver;
- (nullable NSString *)actionDetailText;
- (NSString *)singleLineSummaryWithResolver:(nullable NSString * _Nullable (^)(NSString *bundleId))resolver;
- (nullable NSString *)bannerSubtitleWithResolver:(nullable NSString * _Nullable (^)(NSString *bundleId))resolver;

@end

NS_ASSUME_NONNULL_END
