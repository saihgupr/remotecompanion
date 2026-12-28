#import <UIKit/UIKit.h>

// The Triggers screen: a table (List) or a grid of tiles (Compact), chosen in Settings
@interface RCTriggersViewController : UIViewController <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UIRefreshControl *refreshControl;
- (instancetype)initWithStyle:(UITableViewStyle)style;
- (void)openSettings;
- (void)addNewItem;
- (void)openTriggerWithKey:(NSString *)triggerKey;
// Opens a trigger's actions: in the pane when Split View takes it, else pushed as before
- (BOOL)showTriggerKey:(NSString *)triggerKey;
// A flow screen (New Trigger's editors: NFC, Location, ...) that finishes by replacing itself
// with the new trigger's actions screen: in the pane when Split View takes it (the container
// pops back to the list), else in the screen's own place in the stack
+ (void)replaceFlowScreen:(UIViewController *)screen withTriggerKey:(NSString *)triggerKey;
// A flow screen that opens the new trigger's actions over itself (an add-on's trigger list):
// in the pane when Split View takes it, else pushed as before
+ (void)openFromFlowScreen:(UIViewController *)screen withTriggerKey:(NSString *)triggerKey;
// Split View: returns YES when the trigger was shown in the pane; NO (nothing changed) when
// the pane is not in use here, so the caller pushes the actions screen as it always did
@property (nonatomic, copy) BOOL (^splitTriggerHandler)(NSString *triggerKey);
// Split View: the trigger shown in the pane (nil: none selected), drawn as the selected row/tile
@property (nonatomic, copy) NSString *highlightedTriggerKey;
// Split View: the list sits beside the pane, so the Compact grid caps at three tiles per row
@property (nonatomic, assign) BOOL splitPaneOpen;
// What the New Trigger menu offers: {title, section, icon, and "key" for a built-in trigger or "kind"
// (the prefix of its keys) for one that's created}, for Test Kit > Coverage
+ (NSArray<NSDictionary *> *)newTriggerCatalog;
@end

@interface RCTriggersViewController (Icons)
// A trigger's icon in any list of triggers: an add-on's picture, else iconImageForTrigger:size:
+ (UIImage *)listIconForTrigger:(NSString *)triggerKey size:(CGFloat)size;
// An app's icon, the phone drawing, or its symbol (with a created trigger's letter), and a chained
// trigger's drawn from its steps. size: the symbol's point size.
+ (UIImage *)iconImageForTrigger:(NSString *)triggerKey size:(CGFloat)size;
// A chained trigger's icon, drawn from its first two steps' icons (nil for any other trigger)
+ (UIImage *)chainIconForTrigger:(NSString *)triggerKey size:(CGFloat)size;
// The SF Symbol nearest to a trigger's icon, where only a symbol fits (a widget button)
+ (NSString *)iconNameForTrigger:(NSString *)triggerKey;
@end
