#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// A widget as a file to give to someone else: its look, its buttons and the actions they run.
@interface RCWidgetShare : NSObject

// Asks first, then shows the share sheet. source: what it points at on an iPad.
+ (void)shareSlot:(NSInteger)slot from:(UIViewController *)presenter source:(nullable UIView *)source;

// The widget in a file, nil with an error for any other file. Only what a widget can have is kept.
+ (nullable NSDictionary<NSString *, id> *)widgetInData:(NSData *)data error:(NSError **)error;
+ (BOOL)isWidgetData:(NSData *)data;

// For showing it: the widget, as RCWidgetStore keeps one, and a button's actions
+ (NSDictionary<NSString *, id> *)slotOfWidget:(NSDictionary<NSString *, id> *)widget;
+ (NSArray *)actionsOfButton:(NSDictionary<NSString *, id> *)button inWidget:(NSDictionary<NSString *, id> *)widget;

// Adds it as a new widget with triggers of its own. Returns its slot, 0 when there's no room.
+ (NSInteger)addWidget:(NSDictionary<NSString *, id> *)widget;

@end

// Shows what a widget from a file does before it's added
@interface RCWidgetImportViewController : UITableViewController
- (instancetype)initWithWidget:(NSDictionary<NSString *, id> *)widget added:(void (^)(NSInteger slot))added;
@end

NS_ASSUME_NONNULL_END
