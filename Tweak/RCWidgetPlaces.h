#import <Foundation/Foundation.h>

// After a restart, iOS runs without the jailbreak at first. RC's widgets don't exist then, so iOS takes
// them off the Home Screen and Today View for good. This remembers where they were and puts them back.

// Call once SpringBoard is up: puts back what's missing, and remembers the layout whenever it changes
void RCWidgetPlacesWatch(void);

// Call before SpringBoard loads the layout, which can save it again (from %ctor)
void RCWidgetPlacesStart(void);

// The icon layout `now` with RC's widgets that are only in `before` put back where they were, or nil when
// there are none
NSDictionary *RCWidgetPlacesMerged(NSDictionary *now, NSDictionary *before);
