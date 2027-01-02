#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Closes screen's search, then runs next; right away when it isn't open. A push or pop made while the
// search is still closing is dropped, which left the screen showing its whole list again.
void RCCloseSearchThen(UISearchController *_Nullable search, UIViewController *screen, dispatch_block_t next);

NS_ASSUME_NONNULL_END
