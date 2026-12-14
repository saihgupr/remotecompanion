#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@class RCAssistantContext;
@class RCAssistantPolicy;
@class RCAssistantPlan;

typedef RCAssistantPlan * _Nullable (^RCAssistantFallbackResolver)(NSString *utterance, RCAssistantContext *context, RCAssistantPolicy *policy);

@interface RCAssistantStep : NSObject
@property (nonatomic, copy) NSString *intent;
@property (nonatomic, copy) NSString *command;
@property (nonatomic, copy) NSString *summary;
@property (nonatomic, assign) double confidence;
@property (nonatomic, assign) BOOL requiresUnlockOptIn;
@property (nonatomic, assign) BOOL requiresToken;
@property (nonatomic, assign) BOOL isQuery;
@property (nonatomic, assign) BOOL runsOffMainThread;
@property (nonatomic, copy, nullable) NSString *matchedTarget;
- (NSDictionary<NSString *, id> *)toDictionary;
@end

@interface RCAssistantPlan : NSObject
@property (nonatomic, assign) BOOL ok;
@property (nonatomic, assign) BOOL matched;
@property (nonatomic, copy) NSString *code;
@property (nonatomic, copy, nullable) NSString *error;
@property (nonatomic, copy) NSString *normalizedText;
@property (nonatomic, copy) NSString *spokenReply;
@property (nonatomic, copy) NSArray<RCAssistantStep *> *steps;
@property (nonatomic, copy) NSArray<NSDictionary<NSString *, id> *> *alternatives;
- (NSDictionary<NSString *, id> *)toDictionary;
@end

@interface RCAssistantContext : NSObject
@property (nonatomic, copy, nullable) NSDictionary<NSString *, NSString *> *routines;
@property (nonatomic, assign) BOOL hasSavedPasscode;
@property (nonatomic, copy) NSString *deviceKind;

// Lazy discovery providers (called at most once per parse, only when an intent needs them).
@property (nonatomic, copy, nullable) NSArray<NSDictionary<NSString *, id> *> * (^appsProvider)(void);
@property (nonatomic, copy, nullable) NSArray<NSDictionary<NSString *, id> *> * (^triggersProvider)(void);
@property (nonatomic, copy, nullable) NSArray<NSString *> * (^bluetoothProvider)(void);
@property (nonatomic, copy, nullable) NSArray<NSString *> * (^airplayProvider)(void);
@property (nonatomic, copy, nullable) NSArray<NSString *> * (^focusProvider)(void);
@property (nonatomic, copy, nullable) BOOL (^hasAddOnActionProvider)(NSString *addOnId, NSString * _Nullable command);
// Add-on-declared assistant phrases: @{phrase, command, name, intent}; phrase may contain {device}.
@property (nonatomic, copy, nullable) NSArray<NSDictionary<NSString *, id> *> * (^addOnPhrasesProvider)(void);
@property (nonatomic, copy, nullable) NSString *defaultMusicPlayer;
// Other devices set up as Remote RC Clients, as @{@"id", @"name"} dicts (never tokens or hosts).
// Lazy like the providers above: called at most once per parse, only for clauses that name a device.
@property (nonatomic, copy, nullable) NSArray<NSDictionary<NSString *, id> *> * (^remoteClientsProvider)(void);
@end

@interface RCAssistantPolicy : NSObject
@property (nonatomic, assign) BOOL allowUnlock;
@property (nonatomic, assign) NSUInteger maxSteps;
@property (nonatomic, assign) double minAppScore;
@property (nonatomic, assign) double minDeviceScore;
@property (nonatomic, assign) double minTriggerScore;
@property (nonatomic, copy) NSString *source;
@property (nonatomic, copy, nullable) RCAssistantFallbackResolver fallbackResolver;
+ (instancetype)defaultPolicy;
@end

</// Optional checker for add-on commands whose action declared assistant phrases. Set by the host
/// (the tweak, which links the add-on loader); unset means no add-on command validates this way.
typedef BOOL (^RCAssistantAddOnActionChecker)(NSString *command);
void RCAssistantSetAddOnAssistantActionChecker(RCAssistantAddOnActionChecker _Nullable checker);

/// Validates whether a single RC command is permitted for the RC Assistant.
BOOL RCAssistantValidateCommand(NSString *command,
                                  BOOL * _Nullable outRequiresUnlockOptIn,
                                  BOOL * _Nullable outRequiresToken,
                                  NSString * _Nullable * _Nullable outRejectReason);

/// Validates a routine target (single safe command or semicolon-separated chain up to 3 commands).
BOOL RCAssistantValidateRoutineTarget(NSString *target,
                                        NSArray<NSString *> * _Nullable * _Nullable outCommands,
                                        NSString * _Nullable * _Nullable outRejectReason);

/// Normalizes a raw user/ASR utterance (lowercases, strips wake/politeness prefixes & spoken numbers).
NSString *RCAssistantNormalizeUtterance(NSString *raw);

/// Parses a natural-language utterance into a validated execution plan.
RCAssistantPlan *RCAssistantParse(NSString *utterance,
                                  RCAssistantContext * _Nullable context,
                                  RCAssistantPolicy * _Nullable policy);

NS_ASSUME_NONNULL_END
