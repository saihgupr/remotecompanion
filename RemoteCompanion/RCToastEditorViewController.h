#import <UIKit/UIKit.h>

// The notification banner editor: title, message and icon over a live preview. Edits a
// Notification Banner action, or (with defaultTitle) an action's banner from Settings.
@interface RCToastEditorViewController : UITableViewController <UITextFieldDelegate>
- (instancetype)initWithToastTitle:(NSString *)title message:(NSString *)message icon:(NSString *)icon isNew:(BOOL)isNew;
@property (nonatomic, copy) void (^onSave)(NSString *title, NSString *message, NSString *icon);
// The trigger's actions: their Set Variable names go in the + menus on Title and Message
@property (nonatomic, copy) NSArray *variableActions;

// Settings > Notification Banners: the banner's own title and icon, used when the field is left
// empty, and what {status} stands for in the preview
@property (nonatomic, copy) NSString *defaultTitle;
@property (nonatomic, copy) NSString *defaultIcon;
@property (nonatomic, copy) NSString *previewStatus;
// Reset to Default (nil: nothing to reset)
@property (nonatomic, copy) void (^onReset)(void);
@end
