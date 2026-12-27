#import <UIKit/UIKit.h>

// Editor for the Play Tone / Stop Tone action (`tone play {...}` / `tone stop`).
@interface RCToneEditorViewController : UITableViewController
@property (nonatomic, copy) NSArray *variableActions;
@property (nonatomic, copy) void (^onSave)(NSString *command);
- (instancetype)initWithCommand:(NSString *)command;
@end
