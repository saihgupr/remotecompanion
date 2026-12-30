#import <UIKit/UIKit.h>
#import "RCWidgetGrid.h"

NS_ASSUME_NONNULL_BEGIN

// A button widget drawn with UIKit, as RCButtonsWidget.swift draws it on the Home Screen: for the
// widget editor's preview (app) and the Control Center modules (tweak).
extern const CGFloat RCWidgetTileSpacing;
extern const CGFloat RCWidgetTileRadius;
extern const CGFloat RCWidgetWideTileRadius; // on medium and large widgets
extern const CGFloat RCWidgetHeaderHeight;

// One button: its icon and name. The background is left to the caller.
@interface RCWidgetTile : UIControl

@property (nonatomic, copy, readonly) NSString *buttonId;

// btn and slot as RCWidgetStore keeps them. size: 0 small, 1 medium, 2 large.
- (instancetype)initWithButton:(NSDictionary *)btn ofSlot:(NSDictionary *)slot size:(NSInteger)size tileSize:(CGSize)tileSize;

// Where a cell of the grid is on a card
+ (CGRect)frameForCell:(RCWidgetCell)cell columns:(NSInteger)columns rows:(NSInteger)rows header:(BOOL)header size:(NSInteger)size inCard:(CGSize)card;

// The bolt and the title, in a view as wide as the card's content and RCWidgetHeaderHeight tall
+ (void)addTitle:(NSString *)title toHeader:(UIView *)header;

@end

NS_ASSUME_NONNULL_END
