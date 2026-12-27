#import <UIKit/UIKit.h>

// One rule: its name and switch, the trigger it watches, its conditions, and whether its actions
// run instead of the trigger's own or as well as them. The actions themselves open in the normal
// action editor, editing the rule's private sequence.
@interface RCRuleEditorViewController : UITableViewController

- (instancetype)initWithRuleKey:(NSString *)ruleKey;

@end
