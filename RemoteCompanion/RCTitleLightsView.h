#import <UIKit/UIKit.h>

// A strand of Christmas lights drawn around the main screen's large title: the wire follows
// the outline of every letter, and the bulbs sit on the wire, so the whole word is wrapped in
// lights. Decoration only: it ignores touches, stays out of VoiceOver, and holds still with
// Reduce Motion on. The caller decides when it is on screen by adding and removing it.
@interface RCTitleLightsView : UIView

// Draws around this label's text. The view takes the label's bounds so its coordinates match
// the letters the label draws.
- (void)attachToLabel:(UILabel *)label;

@end
