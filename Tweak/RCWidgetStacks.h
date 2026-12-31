#import <Foundation/Foundation.h>

// iOS's widget stacks on the Home Screen and in Today View. For the main thread.

// Each with its "place" (home or today), "page", "size", "id", "shown" (the ID of the widget it shows) and
// "widgets": the "id" and "title" of each, and "widget", its number, for RC's own button widgets
NSArray<NSDictionary<NSString *, id> *> *RCWidgetStacks(void);
// NO when it isn't there
BOOL RCWidgetStackShow(NSString *stack, NSString *widget);
