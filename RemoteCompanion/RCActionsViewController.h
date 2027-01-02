#import <UIKit/UIKit.h>

@interface RCActionsViewController : UITableViewController

- (instancetype)initWithTriggerKey:(NSString *)triggerKey;
// Split View: the trigger this screen edits (it moves with a multi-finger count)
@property (nonatomic, readonly, copy) NSString *triggerKey;

// For a widget button's own action: only the list of actions is used, opened as soon as the screen
// (kept out of sight) is up. One that takes a value or a choice asks for it over the list.
@property (nonatomic, assign) BOOL picksSingleAction;
// With it: opens the editor of the action the trigger has, instead of the list
@property (nonatomic, assign) BOOL editsSingleAction;
// The list, or something over it, is still to open or open
@property (nonatomic, readonly) BOOL isPicking;
// Split View: shown in the pane beside the list - no back chevron, an inline title, and an
// open value editor is committed whenever the screen leaves (a pane teardown never sets
// isMovingFromParentViewController)
@property (nonatomic, assign) BOOL embeddedInSplit;
// Split View: the pane sits on a rounded card, so its background and bar use that surface
// colour (nil keeps the plain main background)
@property (nonatomic, strong) UIColor *splitSurfaceColor;
// Split View: called after the trigger is deleted here, so the pane can close
@property (nonatomic, copy) void (^onTriggerDeleted)(NSString *key);
// Split View: the pane is closing or replacing this screen - commit an open value editor
- (void)prepareToLeaveSplit;
// The debugger view of one run (from the Running page): its current action highlighted, read-only
- (instancetype)initWithTriggerKey:(NSString *)triggerKey followingRun:(NSString *)runID;
// The If editor's condition list (add-on conditions included), for Settings > Rules' condition picker
+ (NSArray<NSDictionary *> *)ifConditionDefinitions;

@end
