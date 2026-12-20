#import <UIKit/UIKit.h>

// The alphabet index down the left edge of the Triggers list: a star for
// Favorites, then one letter per category initial, scrubbed with a finger. The
// rail stays out of sight until a finger lands in the left margin, then fades
// away when it lifts. The table glides to the first category filed under the
// letter, a small floating capsule lists every category under it, and each new
// letter ticks the haptic.
// A finger may slide right off the rail into that capsule and up or down its
// rows to settle on any one of them. On lift the index settles on the category
// and the scroll indicator stays out of the way.
//
// It floats over the screen rather than scrolling with the table, so it is
// added to the view controller's view and given the table it drives.

// The rail's look, picked in Settings > Layout > Triggers > Index Bar, and the
// popup it opens beside the letters follows it. Plain is the letters alone over
// the list, with today's popup. Glass, Dots and Card put something behind the
// letters, so they read against the row they sit on.
typedef NS_ENUM(NSInteger, RCIndexRailStyle) {
    RCIndexRailStylePlain = 0, // the letters alone, over the list
    RCIndexRailStyleGlass,     // the letters on a frosted pill
    RCIndexRailStyleDots,      // a filled dot around each letter
    RCIndexRailStyleCard,      // the letters on an opaque card
};

// Where Settings keeps the chosen style
extern NSString *const RCIndexRailStyleKey;
// That style, Glass when none was picked
RCIndexRailStyle RCIndexRailStyleCurrent(void);

@interface RCSectionIndexBar : UIView

@property (nonatomic, weak) UITableView *tableView;

// The chrome above the list's first row: the navigation bar, the large title
// and the category bar, measured from the top of the view. The rail stays
// below it, so it never covers a chip.
@property (nonatomic, assign) CGFloat topChrome;

// The table's sections, in the order the table shows them. The rail draws one
// entry per distinct initial (Favorites gets a star) and jumps to the first
// section with that initial. Icons are UIImage or NSNull and only appear in the
// floating capsule.
- (void)setSectionTitles:(NSArray<NSString *> *)titles icons:(NSArray *)icons;

// Recomputes the rail for the host's current size and safe area. Call from
// viewDidLayoutSubviews.
- (void)layoutInView:(UIView *)host;

// Grid mode, an empty list or a single category all leave nothing to scrub.
// With the rail available it is still invisible at rest: a finger landing in
// the left margin wakes it, and it fades out again on lift.
- (void)setShown:(BOOL)shown animated:(BOOL)animated;

// A finger on the table wins over a glide that is still running.
- (void)cancelScrollAnimation;

// Picks up a style chosen in Settings while the rail is on screen.
- (void)reloadStyle;

@end
