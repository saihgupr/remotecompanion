#import "RCSearchClose.h"

void RCCloseSearchThen(UISearchController *search, UIViewController *screen, dispatch_block_t next) {
    if (!search.isActive) { next(); return; }
    UIView *view = screen.view;
    view.userInteractionEnabled = NO; // a second tap would choose twice
    __block dispatch_block_t pending = next;
    dispatch_block_t run = ^{
        dispatch_block_t once = pending;
        pending = nil;
        if (!once) return;
        view.userInteractionEnabled = YES;
        once();
    };
    search.active = NO;
    id<UIViewControllerTransitionCoordinator> closing = search.transitionCoordinator ?: screen.transitionCoordinator;
    [closing animateAlongsideTransition:nil completion:^(__unused id<UIViewControllerTransitionCoordinatorContext> context) {
        dispatch_async(dispatch_get_main_queue(), run);
    }];
    // In case the search doesn't report that it closed
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), run);
}
