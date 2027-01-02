#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

// screen capture [PATH] [SCALE] [QUALITY] [grid [SPACING]]: a JPEG of the screen as SpringBoard shows
// it (default /var/mobile/tmp/rc-screen.jpg, at 0.5 of its size in points, JPEG quality 0.6). PATH
// must be in /var/mobile/tmp or /tmp. "grid" draws labelled lines every SPACING points (default 100)
// so a point can be read off the picture. Replies "PATH WIDTHxHEIGHT BYTES bytes".
//
// screen settle [MAX]: waits until the screen stops changing (a page sliding in, an app opening),
// at most MAX seconds (default 3). Replies "Settled after N ms" or "Still changing after N ms".
//
// Text on the screen, read with Apple's text recognition (Vision, in SpringBoard), so any drawn
// text counts, in any app. Never on SpringBoard's main thread (from it, these run on their own):
// screen ocr [fast] [--json]: every line of text with its box in points
// screen copy: every line of text on the screen to the clipboard (the reply is the text)
// screen copy rect [SECONDS]: drag a box to copy text inside it (20 s default, 120 max)
// screen find "Text": where the best match is
// screen tap "Text": waits for the screen to settle, then taps it
// screen wait "Text" [SECONDS]: waits until it shows and the screen has settled (default 10 s, at most 120)
NSString *RCScreenCommand(NSString *cmd);

// tap "Text": the older tap command's text form, the same as screen tap "Text".
// Never on SpringBoard's main thread (from it, it runs on its own).
NSString *RCScreenTapText(NSString *text);

// The screen as a picture at full pixels, for reading after someone has picked an area. Main thread.
UIImage *RCScreenGrabImage(void);

// Every line on the screen, one per line; nil with *error set. Never on the main thread.
NSString *RCScreenAllText(NSString **error);

// The text in `shot` that `rect` touches, whole lines so no word is cut, one per line; nil with
// *error set. Never on the main thread.
NSString *RCScreenTextInRect(UIImage *shot, CGRect rect, NSString **error);

// Waits until the screen stops changing, at most `maxSeconds`: YES when it did. Not on the main
// thread (returns NO at once there). *waited: how long it took.
BOOL RCScreenSettle(double maxSeconds, double *waited);

// Draws a screen grab (always upright) into the current image context the way the screen is turned
// now, at `scale` times its size in points. Main thread.
void RCScreenDrawShot(UIImage *shot, double scale);

// The Text on Screen condition: whether a line on screen has this text (case doesn't matter).
// NO from the main thread, or when the screen can't be read.
BOOL RCScreenShowsText(NSString *text);
