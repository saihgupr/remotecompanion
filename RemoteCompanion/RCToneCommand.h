#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Play Tone / Ringtone action: plays a built-in ringtone, alert tone, or custom audio file
// (or stops the currently playing tone). Stored as a single command string:
//   tone stop
//   tone play {"ignoreSilent":false,"name":"Apex","path":"/Library/Ringtones/Apex.m4r","repeat":false,"volume":100}
@interface RCToneCommand : NSObject

@property (nonatomic, assign) BOOL isStop;
@property (nonatomic, copy, nullable) NSString *path;
@property (nonatomic, copy, nullable) NSString *name;
@property (nonatomic, assign) NSInteger volume; // 0..100, default 100
@property (nonatomic, assign) BOOL repeat;
@property (nonatomic, assign) BOOL ignoreSilent;

+ (BOOL)isToneCommand:(nullable NSString *)command;
+ (nullable instancetype)commandWithString:(nullable NSString *)command;

+ (instancetype)stopCommand;
- (instancetype)initWithPath:(nullable NSString *)path
                        name:(nullable NSString *)name
                      volume:(NSInteger)volume
                      repeat:(BOOL)repeat
                ignoreSilent:(BOOL)ignoreSilent;

- (NSString *)string;
- (NSString *)displayName;

+ (NSString *)customTonesDirectory;
+ (NSArray<NSDictionary<NSString *, NSString *> *> *)availableTones;
+ (NSString *)displayNameForTonePath:(NSString *)path;
+ (nullable NSString *)resolveTonePath:(nullable NSString *)nameOrPath;

- (NSString *)actionTitle;
- (nullable NSString *)actionAccentText;
- (nullable NSString *)actionDetailText;
- (NSString *)singleLineSummary;
- (nullable NSString *)bannerSubtitle;

@end

NS_ASSUME_NONNULL_END
