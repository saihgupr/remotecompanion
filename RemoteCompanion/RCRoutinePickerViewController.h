#import <UIKit/UIKit.h>

// The assistant's saved routines with their commands, and a search field: the routine counterpart of
// RCTriggerPickerViewController. Shows a Cancel button when it's the root of a presented navigation
// stack.
@interface RCRoutinePickerViewController : UITableViewController

- (instancetype)initWithTitle:(NSString *)title;

// The caller closes the picker
@property (nonatomic, copy) void (^onSelected)(NSString *phrase);

@end
