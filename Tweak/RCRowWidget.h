#import <UIKit/UIKit.h>

// A widget size iOS doesn't have: as wide as medium, one icon high. RC's widgets only, on iPhone.
//
// It borrows the extra large size, which is for iPad. Without RC, iOS leaves the widget out and closes the
// gap. It stays in the saved layout until the layout is changed.

// Call before SpringBoard builds its layouts (from %ctor)
void RCRowWidgetInstall(void);
