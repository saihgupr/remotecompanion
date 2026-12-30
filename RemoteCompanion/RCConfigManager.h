#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

@interface RCConfigManager : NSObject

@property (nonatomic, assign) BOOL masterEnabled;
@property (nonatomic, assign) BOOL tcpEnabled;
@property (nonatomic, assign) BOOL webUIEnabled;
// Allow other devices to start the AudioStream streaming server through
// /api/audiostream/start. Off by default.
@property (nonatomic, assign) BOOL audiostreamAutoStart;
// Who can reach the Web UI: @"any" (the default), @"networks" (only on webUINetworks) or @"local" (this iPhone only)
@property (nonatomic, copy) NSString *webUIAccess;
// Wi-Fi network names the Web UI can be reached on when webUIAccess is @"networks"
@property (nonatomic, copy) NSArray<NSString *> *webUINetworks;
// Optional API token for Web UI / remote HTTP access to privileged actions (root, sudo, exec)
@property (nonatomic, copy) NSString *webUIApiToken;
// RC Assistant default player for bare "play <name>" (auto, spotify, music)
@property (nonatomic, copy) NSString *assistantDefaultMusicPlayer;
// Allow RC Assistant commands to unlock the device using the saved passcode
@property (nonatomic, assign) BOOL assistantAllowUnlock;
// RC Assistant custom phrase -> command routines
@property (nonatomic, copy, readonly) NSDictionary<NSString *, NSString *> *assistantRoutines;
// Home Screen / Lock Screen WidgetKit configuration (slots 1-4 + Assistant widget settings)
@property (nonatomic, copy) NSDictionary<NSString *, id> *widgetsConfig;
// Hold lists (and row swipe actions) still while a status bar, bottom bar,
// or edge swipe gesture is being executed. Off by default.
@property (nonatomic, assign) BOOL freezeListsDuringGestures;
// The tweak's log: @"off", @"minimal" (the default: triggers, actions, conditions, errors)
// or @"full" (every step, for chasing a bug)
@property (nonatomic, copy) NSString *logLevel;
// Swipe Triggers: a distance in points (how far a kind of swipe trigger needs a swipe to go, or
// how close to the side a side-edge swipe has to start) under its config key. Setting the default
// removes the key, so the tweak keeps its own default.
- (double)swipeSettingForKey:(NSString *)key defaultValue:(double)defaultValue;
// Settings locked against changes by accident (the slider's lock, held): their config keys, in
// "lockedSettings". The app, the Web UI and Adjust on Screen all leave a locked value alone.
- (BOOL)isSettingLocked:(NSString *)key;
- (void)setSetting:(NSString *)key locked:(BOOL)locked;
- (void)setSwipeSetting:(double)value forKey:(NSString *)key defaultValue:(double)defaultValue;
// Seconds after a volume press within which the other volume button completes an Up then Down
// (or Down then Up) sequence: 0.15 to 0.8, default 0.38
@property (nonatomic, assign) double volumeSequenceWindow;
// Seconds a Power press waits for the next click before the clicks count (a double, triple or
// quadruple click): 0.10 to 0.8, default 0.4
@property (nonatomic, assign) double powerClickWindow;
// Wait for a second click before waking when Power is pressed with the screen off, so multi-clicks
// run without waking the screen (off by default: Power wakes immediately and still counts as click 1).
@property (nonatomic, assign) BOOL powerClicksWithScreenOff;
// Seconds a Home press waits for the next click (double, triple or quadruple): 0.25 to 0.8, default 0.35
@property (nonatomic, assign) double homeClickWindow;
// Seconds a Volume Up or Down press is held before it counts as a hold: 0.2 to 0.8, default 0.35
@property (nonatomic, assign) double volumeHoldTime;
// Seconds a Power press is held before it counts as a long press: 0.3 to 0.75, default 0.5
@property (nonatomic, assign) double powerHoldTime;
// Seconds a finger rests on the Touch ID sensor before it counts as a Hold rather than a Tap:
// 0.2 to 0.8, default 0.35
@property (nonatomic, assign) double touchIdHoldTime;
// Seconds a touch on the status bar is held before it counts as a hold: 0.2 to 0.8, default 0.3
@property (nonatomic, assign) double statusBarHoldTime;
// Seconds a second status bar tap can follow the first and still count as a double tap; single
// taps and the system's scroll to top wait this long where a double tap trigger is set: 0.2 to 0.8, default 0.35
@property (nonatomic, assign) double statusBarDoubleTapWindow;
// Settings > Banners: actions that show a banner when a trigger runs them (built by RCBannersViewController)
@property (nonatomic, copy) NSArray<NSDictionary *> *bannerActions;
// Actions with a banner of their own that have been switched off in Settings > Banners
@property (nonatomic, copy) NSArray<NSString *> *bannerOptOut;
// Changed banner words, by action: { title, message, icon }, each only when it was changed
@property (nonatomic, copy) NSDictionary<NSString *, NSDictionary *> *bannerTexts;
// A notification banner that comes while the screen is off turns the display on
@property (nonatomic, assign) BOOL toastsWakeScreen;
// A notification banner that comes while the screen is off is saved and shown when the screen turns on (on by default)
@property (nonatomic, assign) BOOL bannersWaitForScreenOn;
// Unlock Device and lock toggle skip unlocking while the proximity sensor is covered, such as
// in a pocket. Off by default (Settings > Security).
@property (nonatomic, assign) BOOL onlyUnlockOutOfPocket;
@property (nonatomic, assign) BOOL nfcEnabled;
// Seconds the NFC scan keeps going after the screen turns off (0: only while the screen is on)
@property (nonatomic, assign) double nfcScreenOffSeconds;
// Experimental NFC: the system's own background reader reads tags while the screen is on (iPhone XS and later)
@property (nonatomic, assign) BOOL nfcBackgroundReading;
+ (BOOL)nfcBackgroundReadingSupported;
// Run History: how many runs of each trigger are kept (0 for none; 10 unless set)
@property (nonatomic, assign) NSInteger runHistoryCount;
@property (nonatomic, assign) BOOL rootEnabled;
// The root helper only runs shell commands when SpringBoard asks it to. Turn this on to let
// scripts, terminals and other tools call it directly. Off by default (Settings > Advanced
// Settings > Security).
@property (nonatomic, assign) BOOL allowDirectRootHelper;
// Unlocks Developer Mode actions in the action picker (Settings > Diagnostics).
// Off by default.
@property (nonatomic, assign) BOOL developerMode;
// Prevent the display from waking when external power connects or disconnects while the
// screen is off or dimmed. Off by default (Settings > iOS Tweaks).
@property (nonatomic, assign) BOOL disableWakeOnPower;
// Stop iOS from playing the charging haptic/chime when external power connects.
// Off by default (Settings > iOS Tweaks).
@property (nonatomic, assign) BOOL disablePowerConnectedHaptics;
// Turn off notification vibration while the device is unlocked (banners and sounds still work).
// Off by default (Settings > iOS Tweaks).
@property (nonatomic, assign) BOOL disableUnlockedNotificationVibration;
// Forward notifications to a paired Apple Watch even while the iPhone is unlocked.
// Off by default (Settings > iOS Tweaks).
@property (nonatomic, assign) BOOL sendNotificationsToWatchWhenUnlocked;
// Keep audio playing when the device locks in supported video apps, the way Picture in Picture does.
// Off by default (Settings > iOS Tweaks).
@property (nonatomic, assign) BOOL keepAudioPlayingWhenLocked;
// Hide the floating AssistiveTouch button while AssistiveTouch keeps running, so a connected
// accessory's gestures still work. Off by default (Settings > iOS Tweaks).
@property (nonatomic, assign) BOOL hideAssistiveTouchButton;
// Lift Control Center's modules into the empty band under its status bar, so less of the
// screen goes unused at the top. Off by default (Settings > iOS Tweaks).
@property (nonatomic, assign) BOOL removeControlCenterTopGap;
// Hide the ••• multitasking button at the top center of the screen in landscape on iPad, so it
// no longer sits over the split view. Off by default (Settings > iOS Tweaks).
@property (nonatomic, assign) BOOL hideMultitaskingButton;
// Hide the notification that says the iPhone could not turn Airplane Mode on or off on a
// paired Apple Watch. Off by default (Settings > iOS Tweaks).
@property (nonatomic, assign) BOOL hideWatchAirplaneAlerts;
@property (nonatomic, assign) BOOL haEnabled;
@property (nonatomic, copy) NSString *haUrl;
@property (nonatomic, copy) NSString *haToken;
@property (nonatomic, assign) BOOL kmEnabled;
@property (nonatomic, copy) NSString *kmUrl;
@property (nonatomic, copy) NSString *kmUser;
@property (nonatomic, copy) NSString *kmPassword;
@property (nonatomic, assign) BOOL mqttEnabled;
@property (nonatomic, copy) NSString *mqttHost;
@property (nonatomic, assign) NSInteger mqttPort;
@property (nonatomic, copy) NSString *mqttUser;
@property (nonatomic, copy) NSString *mqttPassword;
@property (nonatomic, copy) NSString *mqttClientId;
@property (nonatomic, copy) NSString *mqttTopicPrefix;
// A trigger or action that needs an integration which is switched off: still listed and still
// editable, but dimmed with the integration's name, so it is clear why it does nothing.
- (NSString *)offIntegrationNameForTrigger:(NSString *)triggerKey;
- (NSString *)offIntegrationNameForAction:(id)actionItem;
@property (nonatomic, strong) NSArray<NSDictionary *> *sshHosts;
- (void)addOrUpdateSSHHost:(NSDictionary *)host;
- (void)deleteSSHHostWithId:(NSString *)hostId;
- (NSDictionary *)sshHostForId:(NSString *)hostId;
// Other devices running the RemoteCompanion Web UI, for the Remote RC action
@property (nonatomic, strong) NSArray<NSDictionary *> *rcClients;
- (void)addOrUpdateRCClient:(NSDictionary *)client;
- (void)deleteRCClientWithId:(NSString *)clientId;
- (NSDictionary *)rcClientForId:(NSString *)clientId;


+ (instancetype)sharedManager;

- (NSArray<NSString *> *)allTriggerKeys;
// Settings > Rules. Each rule is a private trigger entry (key starts with "rule_") that keeps its
// watched trigger and conditions beside its actions, so the normal action editor edits it.
// ruleKeys is in the order the Rules screen shows; these keys never appear in trigger lists.
- (NSArray<NSString *> *)ruleKeys;
- (NSDictionary *)ruleDataForKey:(NSString *)ruleKey;
- (NSString *)createRuleForTrigger:(NSString *)triggerKey;
- (void)deleteRuleForKey:(NSString *)ruleKey;
- (NSString *)defaultRuleNameForKey:(NSString *)ruleKey;
// The "When" part of a rule: a trigger name, or "Command contains player next" for an event rule
- (NSString *)whenDescriptionForRule:(NSDictionary *)rule;
+ (NSArray<NSString *> *)multiFingerTriggerKeys;
// Moves a trigger to another version of its gesture (a finger count, a part of the status bar),
// carrying its actions, name, letter tag, exclusions and run history, and pointing everything that
// uses it (Chained Triggers, rules, widget buttons, Favorites, actions that run it) at the new key.
// Returns the new key, the same key when nothing moves, or nil when the new key already has one.
- (NSString *)moveTrigger:(NSString *)triggerKey toKey:(NSString *)newKey;
+ (NSArray<NSString *> *)builtInTriggerKeys;
- (NSArray<NSString *> *)allConfiguredTriggerKeys;
- (NSString *)displayNameForTrigger:(NSString *)triggerKey;
// Whether a trigger can have a name of its own: the ones the user makes, not the built-in ones
+ (BOOL)canRenameTrigger:(NSString *)triggerKey;
// A name the user gave a trigger, or nil; setting nil or "" goes back to its default
- (NSString *)customNameForTrigger:(NSString *)triggerKey;
- (void)setCustomName:(NSString *)name forTrigger:(NSString *)triggerKey;
// A letter tag of the user's own (one letter or digit, shown on the trigger's icon), or nil
- (NSString *)letterTagForTrigger:(NSString *)triggerKey;
// Saves one (uppercased; only its first letter or digit is kept), or takes it off when empty
- (void)setLetterTag:(NSString *)tag forTrigger:(NSString *)triggerKey;
- (NSString *)defaultNameForTrigger:(NSString *)triggerKey;
- (BOOL)isTriggerEnabled:(NSString *)triggerKey;
// Turned off by the user: it has actions and doesn't run them. One without actions is only not set up yet
- (BOOL)isTriggerTurnedOff:(NSString *)triggerKey;
- (void)setTriggerEnabled:(BOOL)enabled forTrigger:(NSString *)triggerKey;
- (BOOL)isTriggerFavorite:(NSString *)triggerKey;
- (void)setTriggerFavorite:(BOOL)favorite forTrigger:(NSString *)triggerKey;
- (NSArray<NSString *> *)orderedFavorites;
- (void)setOrderedFavorites:(NSArray<NSString *> *)favorites;
- (NSArray *)actionsForTrigger:(NSString *)triggerKey;
- (void)setActions:(NSArray *)actions forTrigger:(NSString *)triggerKey;
- (NSDictionary *)triggerDataForKey:(NSString *)triggerKey;
- (void)updateTrigger:(NSString *)triggerKey withData:(NSDictionary *)data;
- (void)removeTrigger:(NSString *)triggerKey;
// A widget button's own action is kept as a trigger with a widgetAction mark. It's part of the button:
// no list of triggers has it, and it goes when the button does.
- (BOOL)isWidgetAction:(NSString *)triggerKey;
- (void)removeUnusedWidgetActions;
+ (BOOL)defaultHapticsForTrigger:(NSString *)triggerKey;
- (BOOL)isHapticsEnabledForTrigger:(NSString *)triggerKey;
- (void)setHapticsEnabled:(BOOL)enabled forTrigger:(NSString *)triggerKey;
// The trigger's haptic pattern (see RCHapticPattern), "none" when its haptics are off
- (NSString *)hapticPatternForTrigger:(NSString *)triggerKey;
- (void)setHapticPattern:(NSString *)pattern forTrigger:(NSString *)triggerKey;
- (BOOL)isToastsEnabledForTrigger:(NSString *)triggerKey;
- (void)setToastsEnabled:(BOOL)enabled forTrigger:(NSString *)triggerKey;

// Saves an App Launch ("app_launch_"), App Exit ("app_exit_") or Long Press App Icon
// ("app_hold_") trigger for these apps and returns its key, which is the first app's. The actions
// of the trigger it replaces (oldKey), or of one that already exists for the first app, are kept.
// Two or more apps are stored in the trigger's "apps" list.
- (NSString *)saveAppTriggerWithPrefix:(NSString *)prefix names:(NSArray<NSString *> *)names bundleIds:(NSArray<NSString *> *)bundleIds replacing:(NSString *)oldKey;

// Saves one item of an app icon's long-press menu ("app_menu_") and returns its key. The name is
// the label the menu shows, the icon an SF Symbol. A new item's key is the first app's, with _2,
// _3... after it for the next items of the same app; an item keeps its key when its apps change.
- (NSString *)saveAppMenuTriggerWithName:(NSString *)name icon:(NSString *)icon bundleIds:(NSArray<NSString *> *)bundleIds replacing:(NSString *)oldKey;
- (void)renameTrigger:(NSString *)triggerKey toName:(NSString *)newName;
- (NSArray<NSString *> *)nfcTriggerKeys;

// Notification triggers: tapping a Notification action's notification runs notiftap_<its tap ID>,
// a button of its long-press menu notifbtn_<the button's ID> (see RCNotifyCommand)
- (NSArray<NSString *> *)notificationTapTriggerKeys;   // both kinds
// Every Notification action, and each of its buttons: @{ kind: tap|button, trigger, index, title,
// key? (the trigger it runs), tap?, button?, buttonID?, buttonTitle? }
- (NSArray<NSDictionary *> *)notificationActionEntries;
- (NSDictionary *)notificationEntryForTriggerKey:(NSString *)triggerKey;
// The trigger an entry runs, giving a notification a tap ID (saved) when it has none
- (NSString *)triggerKeyForNotificationEntry:(NSDictionary *)entry;
// Links an entry (of the same kind) to that trigger; others linked to it lose the link
- (void)linkNotificationEntry:(NSDictionary *)entry toTriggerKey:(NSString *)triggerKey;
+ (NSString *)tapIDInNotifyCommand:(NSString *)command;
+ (NSString *)titleInNotifyCommand:(NSString *)command;
+ (NSString *)newNotificationTapID;

// The passcode Unlock Device and Lock Toggle use is kept in the tweak's Keychain item, not in
// the config: "unlock saved" and "lock-toggle saved" unlock with it. Completions run on the
// main queue.
+ (void)saveUnlockPasscode:(NSString *)passcode completion:(void (^)(NSString *error))completion;
+ (void)checkUnlockPasscodeSaved:(void (^)(BOOL saved))completion;
+ (void)forgetUnlockPasscode:(void (^)(NSString *error))completion;
// Whether a passcode was saved when the app last asked (YES until it has), so "unlock saved"
// and "lock-toggle saved" can read "(Ask for Passcode)" without one
+ (BOOL)unlockPasscodeSaved;
// Whether an Unlock Device or Lock Toggle action will enter a passcode (its own, or the saved one)
+ (BOOL)commandUnlocksWithPasscode:(NSString *)command;
// The passcode an older "unlock 1234" or "lock-toggle 1234" action holds in plain text (nil for
// "saved", none, or another command), with the command it belongs to ("unlock" or "lock-toggle")
+ (NSString *)plainPasscodeInCommand:(NSString *)command base:(NSString **)base;
- (NSArray<NSDictionary *> *)notificationTriggers;
- (void)setNotificationTriggers:(NSArray<NSDictionary *> *)triggers;
- (void)saveConfig;
- (void)loadConfig;
- (void)stopBackgroundNFC;
- (void)resumeBackgroundNFC;

// UI Color Tweaks
- (NSDictionary *)colorTweaks;
- (void)setColorTweaks:(NSDictionary *)tweaks;
- (CGFloat)tweakValueForKey:(NSString *)key defaultVal:(CGFloat)defaultVal;
- (UIColor *)tweakColorForKey:(NSString *)key defaultVal:(CGFloat)defaultVal;

// Command Helpers
// A Brightness Up/Down command's optional step, trimmed; NO for any other command
+ (BOOL)brightnessStepForCommand:(NSString *)command up:(BOOL *)up step:(NSString **)step;
// A time typed with a unit: "30" or "30s" seconds, "5m" minutes, "2h" hours, and sums like
// "1h30m". unitSeconds comes back as the last unit written (0 when none was), so a plain number
// can keep the unit its editor shows.
+ (BOOL)secondsFromDurationText:(NSString *)text seconds:(double *)seconds unitSeconds:(double *)unitSeconds;
// "30 s", "5 min", "1 h 30 min": a number of seconds the way a row shows it
+ (NSString *)durationTextForSeconds:(double)seconds;
// A Delay action's value, formatted: "5 min", or the value as typed when it is a variable
+ (NSString *)durationTextForCommandValue:(NSString *)value;
// The biggest whole unit a number of seconds fits (3600, 60 or 1), and its name ("h", "min", "s")
+ (double)naturalDurationUnitForSeconds:(double)seconds;
+ (NSString *)durationUnitNameForSeconds:(double)unitSeconds;
// A time the way a sequence keeps it when a unit was chosen: "5m", "2h", or "300s"
+ (NSString *)durationCommandValueForSeconds:(double)seconds unitSeconds:(double)unitSeconds;
- (NSString *)nameForCommand:(id)cmd truncate:(BOOL)shouldTruncate;
- (NSString *)nameForBundleId:(NSString *)bundleId;
- (NSString *)iconForCommand:(id)cmd;
- (NSDictionary *)toggleInfoForCommand:(NSString *)cmd;
// Vibration settings, the way this iOS version's Settings shows them: one Haptics menu from
// iOS 17 (over the same two on/off values), the two switches by their names before that
+ (BOOL)hasHomeButton;
// "Face ID" or "Touch ID", for this iPhone
+ (NSString *)biometryName;
// The Authenticate step, as the app and the Web UI add it
+ (NSDictionary *)authenticateStep;
+ (BOOL)isAuthenticateStep:(id)item;
// Whether a trigger can be a step of a Chained Trigger: quick, deliberate ones (buttons, screen
// gestures, NFC tags...), never states or times. The tweak has the same rule (RCChainStepAllowed).
+ (BOOL)canBeChainStep:(NSString *)triggerKey;
// A step of a Chained Trigger with no actions of its own (not listed on the Triggers screen)
- (BOOL)isChainStepOnly:(NSString *)triggerKey;
// Whether this phone has the Dynamic Island (for its condition)
+ (BOOL)hasDynamicIsland;
+ (NSArray<NSString *> *)bottomBarTriggerKeys;
// Whether the Apple Watch app is installed, so Watch features make sense on this device
+ (BOOL)watchFeaturesAvailable;
+ (BOOL)usesHapticsMenu;
+ (NSString *)vibrationNameForSilentMode:(BOOL)silent;
// A "shortcut:" action: its shortcut name, whether it runs silently (-i) and its text input (-p);
// and an action from those (input nil for none)
+ (NSString *)shortcutNameForAction:(NSString *)action silent:(BOOL *)silent input:(NSString **)input;
+ (NSString *)shortcutActionWithName:(NSString *)name silent:(BOOL)silent input:(NSString *)input;
// Focus modes (the Set Focus action, the Focus condition) came with iOS 15
+ (BOOL)supportsFocus;
+ (BOOL)supportsControlCenterButtons;
+ (BOOL)controlCenterSupportInstalled;
- (BOOL)isActionDisabled:(id)actionItem;
- (id)toggleActionDisabled:(id)actionItem;
- (void)registerKMMacroName:(NSString *)name forUid:(NSString *)uid;
- (void)registerKMMacroNamesBatch:(NSDictionary<NSString *, NSString *> *)map;
- (NSString *)nameForKMMacroUid:(NSString *)uid;

// API Token Generation
- (NSString *)generateRandomApiToken;

// Backup/Restore
- (BOOL)importConfigFromJSON:(NSData *)jsonData error:(NSError **)error;

extern NSString *const RCConfigChangedNotification;

@end

@interface RCConfigManager (SetVariableText)
+ (NSString *)setVariableText:(NSDictionary *)dict;
@end
