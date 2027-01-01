#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import "RCWidgetGrid.h"

NS_ASSUME_NONNULL_BEGIN

extern NSString *const RCWidgetAppGroupID;
extern NSString *const RCWidgetExtensionBundleID;
extern NSString *const RCWidgetSnapshotFileName;
extern NSString *const RCWidgetReloadDarwinNotification;
// Its state is the slot of a button widget that was just removed
extern NSString *const RCWidgetRemovedDarwinNotification;
extern NSString *const RCWidgetButtonKeyPrefix;

extern NSString *const RCWidgetKindAssistant;
extern NSString *const RCWidgetKindButtonsPrefix;

extern const NSInteger RCWidgetSlotCount;
extern const NSInteger RCWidgetMaxButtons; // what the largest grid holds
extern const NSInteger RCWidgetSizeCount;
extern const NSInteger RCWidgetSizeRow; // "Thin": medium's width and one icon high: only with the tweak (RCRowWidget)

extern NSString *const RCWidgetTargetTypeWidgetButton;
extern NSString *const RCWidgetTargetTypeTrigger;
extern NSString *const RCWidgetTargetTypeRoutine;
extern NSString *const RCWidgetTargetTypeAssistant;
// A button's "iconStyle", when its icon isn't the normal one: tiny in the corner, or none
extern NSString *const RCWidgetIconStyleCorner;
extern NSString *const RCWidgetIconStyleNone;
// A button's "iconScale", in percent, and "iconFit", which makes the icon as large as there's room for. Both have
// a value for each size, and aren't there when none is set. A single value counts for every size.
extern const NSInteger RCWidgetLeastIconScale;
extern const NSInteger RCWidgetMostIconScale;
extern NSString *const RCWidgetTargetTypeValue; // only shows a value; a tap reads it again
// The app and the tweak: the values shown on widgets changed
extern NSString *const RCWidgetValuesDarwinNotification;

extern NSString *const RCWidgetTileStyleNeutral;
extern NSString *const RCWidgetTileStyleBadge;
extern NSString *const RCWidgetTileStylePlain; // icons without a background

@interface RCWidgetStore : NSObject

/// Shared App Group container URL, or nil if unavailable in the current process.
/// Falls back to scanning /var/mobile/Containers/Shared/AppGroup metadata for SpringBoard.
+ (nullable NSURL *)sharedContainerURL;

/// Full path to the secret-free rc_widgets.json snapshot file.
+ (nullable NSString *)snapshotFilePath;

/// A widget's grid, as in RCButtonsWidgetView. size: 0 small, 1 medium, 2 large, 3 thin (RCWidgetSizeRow).
/// Each size keeps its rows however many buttons there are, except a small widget whose rows were
/// never set: it has as many as it needs, up to two (two with manual positions
/// or a larger button).
+ (NSInteger)columnsInSlot:(nullable NSDictionary *)slot size:(NSInteger)size;
+ (NSInteger)rowsInSlot:(nullable NSDictionary *)slot size:(NSInteger)size count:(NSInteger)count;
/// Whether the buttons are where they were put ("manual" in the slot and "places" in each button, both
/// with a value for each size), or else one after the other
+ (BOOL)isManualSlot:(nullable NSDictionary *)slot size:(NSInteger)size;
/// The columns and rows a button covers with automatic positions ("spans" in the button), @[] for one of each
+ (NSArray<NSNumber *> *)spanOfButton:(nullable NSDictionary *)btn size:(NSInteger)size;
/// Where each button goes, @[] for one that isn't shown (see RCWidgetGrid)
+ (NSArray<RCWidgetCellArray *> *)cellsInSlot:(nullable NSDictionary *)slot size:(NSInteger)size;
+ (NSInteger)shownInSlot:(nullable NSDictionary *)slot size:(NSInteger)size;
/// Whether one more button would be shown
+ (BOOL)hasRoomInSlot:(nullable NSDictionary *)slot size:(NSInteger)size;
/// Its own Show Name ("hideName", for both on and off), or else the widget's Show Names
+ (BOOL)showsNameOfButton:(nullable NSDictionary *)btn inSlot:(nullable NSDictionary *)slot;
/// Its own Tile Style, or else the widget's
+ (NSString *)tileStyleOfButton:(nullable NSDictionary *)btn inSlot:(nullable NSDictionary *)slot;
/// A button's icon settings, a value for each size
+ (NSArray<NSNumber *> *)iconScalesOfButton:(nullable NSDictionary *)btn;
+ (NSArray<NSNumber *> *)iconFitsOfButton:(nullable NSDictionary *)btn;
/// The button as it's drawn at this size, with one "iconScale" and "iconFit"
+ (NSDictionary *)button:(NSDictionary *)btn atSize:(NSInteger)size;
/// Rows there's room for, and columns
+ (NSInteger)mostRowsForSize:(NSInteger)size;
+ (NSInteger)mostColumnsForSize:(NSInteger)size;

/// Values. A button whose "value" is an RC command shows what that command answers. The tweak keeps the
/// answers, by button id, in a file beside the snapshot.
+ (NSDictionary<NSString *, NSString *> *)savedValues;
/// NO when they're the ones already there
+ (BOOL)saveValues:(NSDictionary<NSString *, NSString *> *)values;
/// Icons and colors a command gave to buttons, by button id: "icon" and "tint", each with the one in the
/// settings it stands in for ("iconFor", "tintFor"). Choosing another in the settings ends it.
+ (NSDictionary<NSString *, NSDictionary<NSString *, NSString *> *> *)savedLooks;
+ (BOOL)saveLooks:(NSDictionary<NSString *, NSDictionary<NSString *, NSString *> *> *)looks;
/// By its number or its title
+ (nullable NSDictionary<NSString *, id> *)slotNamed:(NSString *)name inSlots:(NSArray<NSDictionary<NSString *, id> *> *)slots;
/// The widgets in this one's place in Control Center ("controlCenterStack"), in order: itself, and any others
/// that are there. Only those that are added.
+ (NSArray<NSNumber *> *)controlCenterStackOfSlot:(nullable NSDictionary *)slot inConfig:(nullable NSDictionary *)config;
/// The one shown there last, by the number of the widget whose place it is
+ (NSDictionary<NSString *, NSNumber *> *)savedControlCenterShown;
+ (BOOL)saveControlCenterShown:(NSDictionary<NSString *, NSNumber *> *)shown;
/// The slot with each value in its button's "valueText" and the saved looks, for RCWidgetTile
+ (nullable NSDictionary<NSString *, id> *)slot:(nullable NSDictionary<NSString *, id> *)slot withValues:(NSDictionary<NSString *, NSString *> *)values;

/// Returns the WidgetKit kind string for a 1-based button slot (1..RCWidgetSlotCount).
+ (NSString *)widgetKindForSlot:(NSInteger)slot;

/// Returns all known WidgetKit kind identifiers (assistant + button slots).
+ (NSArray<NSString *> *)allWidgetKinds;
// Asks SpringBoard to take a removed button widget off the Home Screen
+ (void)removePlacedWidgetsForSlot:(NSInteger)slot;

/// Supported button tint names shared 1:1 with RemoteCompanionWidget.
+ (NSArray<NSString *> *)availableTintNames;
/// A color's name, or "#rrggbb" for any other. nil for anything else.
+ (nullable NSString *)tintFrom:(nullable id)raw;
+ (NSString *)displayNameForTintName:(nullable NSString *)tintName;
+ (UIColor *)uiColorForTintName:(nullable NSString *)tintName;

/// Supported button tile styles shared 1:1 with RemoteCompanionWidget.
+ (NSArray<NSString *> *)availableTileStyles;
+ (NSString *)displayNameForTileStyle:(nullable NSString *)style;
+ (NSString *)sanitizedTileStyle:(nullable id)raw;
+ (UIColor *)glyphColorForTintName:(nullable NSString *)tintName;
+ (UIColor *)badgeGlyphColorForTintName:(nullable NSString *)tintName;

/// Default assistant widget settings dictionary.
+ (NSMutableDictionary<NSString *, id> *)defaultAssistantSettings;

/// Default empty slot dictionary for a 1-based slot index.
+ (NSMutableDictionary<NSString *, id> *)defaultSlotDictionary:(NSInteger)slot;

/// Normalizes raw config[@"widgets"] into a mutable, valid schema containing assistant + slots 1..RCWidgetSlotCount.
+ (NSMutableDictionary<NSString *, id> *)normalizedWidgetsConfig:(nullable id)rawWidgets;

/// Button widgets are added one by one, up to RCWidgetSlotCount: iOS needs every kind declared when the app is built.
/// widgets: a normalized config. Its added slots, in order.
+ (NSArray<NSMutableDictionary<NSString *, id> *> *)addedSlotsInWidgets:(NSDictionary<NSString *, id> *)widgets;
/// Adds the first free slot and returns its number, 0 when all are in use.
+ (NSInteger)addSlotToWidgets:(NSMutableDictionary<NSString *, id> *)widgets;
/// Puts a slot back to its defaults, not added.
+ (void)removeSlot:(NSInteger)slot fromWidgets:(NSMutableDictionary<NSString *, id> *)widgets;

/// Finds a slot dictionary (1-based) in raw config[@"widgets"].
// A button widget's title until it gets one of its own, and its name on the Add Widget screen
+ (NSString *)defaultTitleForSlot:(NSInteger)slot;
+ (nullable NSDictionary<NSString *, id> *)slotDictionaryForSlot:(NSInteger)slot inConfig:(nullable NSDictionary *)config;

/// Finds a button dictionary by slot (1-based) and button id in raw config[@"widgets"].
+ (nullable NSDictionary<NSString *, id> *)buttonDictionaryForSlot:(NSInteger)slot
                                                           buttonId:(NSString *)buttonId
                                                           inConfig:(nullable NSDictionary *)config;

/// Builds a strictly secret-free snapshot dictionary ready to encode as rc_widgets.json.
+ (NSDictionary<NSString *, id> *)snapshotDictionaryFromConfig:(nullable NSDictionary *)config;

/// Writes rc_widgets.json atomically if changed (or always when force=YES).
/// Returns YES when a new snapshot was written.
+ (BOOL)writeSnapshotFromConfig:(nullable NSDictionary *)config force:(BOOL)force;

/// Requests WidgetKit timeline reload via ChronoServices (safe dynamic lookup) and Darwin notification.
+ (void)requestTimelineReload;
/// nil: all that are shown
+ (void)requestTimelineReloadOfKinds:(nullable NSArray<NSString *> *)kinds;

/// iOS 14 and 15 only read the Add Widget list when an app is registered, so the app registers itself again
/// when the list has changed since last time. For the app, as it goes to the background.
+ (void)registerAppIfListingChanged;

/// Generates a short stable button id ("btn-<8 hex>").
+ (NSString *)newButtonId;

@end

NS_ASSUME_NONNULL_END
