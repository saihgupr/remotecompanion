#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// A button widget as the Home Screen draws it (RemoteCompanionWidget/RCButtonsWidget.swift), to edit in
// place: tap a button to select it, hold and drag to move it, tap an empty place to add one.
@interface RCWidgetCanvasView : UIView

// The card for a size (0 small, 1 medium, 2 large), and how many buttons it shows
+ (CGSize)cardSizeForSize:(NSInteger)size;
+ (NSInteger)maxButtonsForSize:(NSInteger)size;

// slot: title, showHeader, tileStyle and buttons, as RCWidgetStore keeps them
- (void)showSlot:(NSDictionary<NSString *, id> *)slot size:(NSInteger)size selectedId:(nullable NSString *)selectedId;

// nil for a tap on the background
@property (nonatomic, copy, nullable) void (^onSelect)(NSString *_Nullable buttonId);
@property (nonatomic, copy, nullable) void (^onAdd)(UIView *sourceView);
@property (nonatomic, copy, nullable) void (^onEditTitle)(void);
@property (nonatomic, copy, nullable) void (^onMove)(NSInteger from, NSInteger to);

@end

NS_ASSUME_NONNULL_END
