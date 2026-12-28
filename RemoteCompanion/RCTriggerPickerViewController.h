#import <UIKit/UIKit.h>

// The triggers that have actions, grouped like the Triggers screen, with their icons and actions,
// and a search field. Used by the Stop Trigger action. Shows a Cancel button when it's the root of
// a presented navigation stack.
@interface RCTriggerPickerViewController : UITableViewController

// excludedKey: left out of the list (the trigger whose actions are being edited)
- (instancetype)initWithTitle:(NSString *)title excludingTrigger:(NSString *)excludedKey;

// The trigger the action uses now: ticked, and listed even if it no longer has actions
@property (nonatomic, copy) NSString *currentKey;
// Rules can watch a trigger that has no actions yet: show every built-in trigger and every
// configured one, with or without actions. Off for the Stop Trigger list.
@property (nonatomic, assign) BOOL listsEveryTrigger;
// Rules can also watch a CLI command or a log line: show those in an Events section above the
// triggers. Off for the Stop Trigger list.
@property (nonatomic, assign) BOOL listsEventSources;
// Leaves out keys that start with any of these
@property (nonatomic, copy) NSArray<NSString *> *excludedPrefixes;
// Shown below the list
@property (nonatomic, copy) NSString *footerText;
// The caller closes the picker
@property (nonatomic, copy) void (^onSelected)(NSString *triggerKey);

@end
