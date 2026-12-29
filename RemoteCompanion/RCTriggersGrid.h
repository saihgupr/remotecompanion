#import <UIKit/UIKit.h>

// The Triggers screen in Compact: its sections as a grid of tiles. The screen keeps its data and
// does the work; the grid asks it what to show and tells it what was tapped.
//   Tap: open the trigger.  Long press: run it now.  Swipe left: its controls (favorite, turn off,
//   share, delete) in place of its icon and name, until it's swiped back or something else is touched.
//   Edit mode: a star on each tile (favorite or not), a minus on the ones that can be deleted,
//   and favorites can be dragged to reorder them.

@protocol RCTriggersGridSource <NSObject>
- (NSInteger)gridSectionCount;
- (NSString *)gridTitleForSection:(NSInteger)section;
- (NSArray<NSString *> *)gridKeysInSection:(NSInteger)section;
- (BOOL)gridSectionIsFavorites:(NSInteger)section;
- (NSString *)gridNameForTrigger:(NSString *)key;
- (NSString *)gridDetailForTrigger:(NSString *)key; // its default name under a name of the user's own, or nil
- (NSString *)gridIconForTrigger:(NSString *)key;
- (UIImage *)gridImageForTrigger:(NSString *)key; // an app's icon, or nil
- (NSInteger)gridActionCountForTrigger:(NSString *)key;
- (NSString *)gridOffIntegrationForTrigger:(NSString *)key; // "MQTT" when its integration is switched off, else nil
- (BOOL)gridTriggerIsFavorite:(NSString *)key;
- (BOOL)gridCanDeleteTrigger:(NSString *)key;
- (void)gridOpenTrigger:(NSString *)key;
- (void)gridRunTrigger:(NSString *)key fromView:(UIView *)view;
- (void)gridToggleFavorite:(NSString *)key;
- (void)gridDeleteTrigger:(NSString *)key fromView:(UIView *)view;
- (void)gridMoveFavoriteFrom:(NSInteger)from to:(NSInteger)to;
- (void)gridDidScroll:(UIScrollView *)scrollView;
@optional
// Its controls on a swipe. A trigger without actions has nothing to turn off
- (BOOL)gridTriggerIsOff:(NSString *)key;
- (void)gridToggleTrigger:(NSString *)key;
- (void)gridShareTrigger:(NSString *)key fromView:(UIView *)view;
// A Chained Trigger's steps' icons, shown scrolling across its tile (nil for any other trigger), and
// its letter tag's badge (nil for none)
- (NSArray<UIImage *> *)gridStepImagesForTrigger:(NSString *)key;
- (UIImage *)gridStepsLetterForTrigger:(NSString *)key;
// Drag callbacks for inline search settling and deep-pull refresh
- (void)gridWillBeginDragging:(UIScrollView *)scrollView;
- (void)gridWillEndDragging:(UIScrollView *)scrollView withVelocity:(CGPoint)velocity targetContentOffset:(inout CGPoint *)targetContentOffset;
- (void)gridDidEndDragging:(UIScrollView *)scrollView willDecelerate:(BOOL)decelerate;
- (void)gridDidEndDecelerating:(UIScrollView *)scrollView;
// Return NO while searching so Favorites cannot be reordered from a filtered subset
- (BOOL)gridAllowsFavoriteReordering;
@end

@interface RCTriggersGrid : NSObject <UICollectionViewDataSource, UICollectionViewDelegateFlowLayout, UIGestureRecognizerDelegate>
@property (nonatomic, strong, readonly) UICollectionView *collectionView;
@property (nonatomic, weak) id<RCTriggersGridSource> source;
@property (nonatomic, assign) BOOL editing;
// Split View: the trigger shown in the pane (nil: none), its tile highlighted
@property (nonatomic, copy) NSString *selectedKey;
// Called when the tiles are laid out anew after a rotation under a covering page: the list is back at its top
@property (nonatomic, copy) void (^onLayoutRestored)(void);
// Split View: beside the pane, the most tiles per row it draws (0: whatever the setting says)
@property (nonatomic, assign) NSInteger splitMaxPerRow;
// Shown under the last section (the app's name and version)
@property (nonatomic, strong) UIView *footerView;
- (instancetype)initWithSource:(id<RCTriggersGridSource>)source;
- (void)reload;
// Puts a tile swiped open back
- (void)closeControls;
@end
