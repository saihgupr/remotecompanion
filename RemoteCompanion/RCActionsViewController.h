#import <UIKit/UIKit.h>

@interface RCActionsViewController : UITableViewController

- (instancetype)initWithTriggerKey:(NSString *)triggerKey;
// Split View: the trigger this screen edits (it moves with a multi-finger count)
@property (nonatomic, readonly, copy) NSString *triggerKey;
// Split View: shown in the pane beside the list - no back chevron, an inline title, and an
// open value editor is committed whenever the screen leaves (a pane teardown never sets
// isMovingFromParentViewController)
@property (nonatomic, assign) BOOL embeddedInSplit;
// Split View: the pane sits on a floating card (Dual Panels), so its background and bar use
// that surface colour; nil keeps the plain main background (Floating Sidebar)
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
