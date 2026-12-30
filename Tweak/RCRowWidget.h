#import <UIKit/UIKit.h>

// A widget size iOS doesn't have: as wide as medium, one icon high. RC's widgets only, on iPhone.
//
// It borrows the extra large size, which is for iPad. Without RC, iOS leaves the widget out and closes the
// gap. It stays in the saved layout until the layout is changed.

// Call before SpringBoard builds its layouts (from %ctor)
void RCRowWidgetInstall(void);

// Whether this home screen icon is one of RC's button widgets, and its size now
BOOL RCRowWidgetCanUse(id icon);
BOOL RCRowWidgetIsMedium(id icon);
BOOL RCRowWidgetIsRow(id icon);

// Changes the widget of this SBIconView to one row, or back to medium
void RCRowWidgetSet(UIView *iconView, BOOL row);
