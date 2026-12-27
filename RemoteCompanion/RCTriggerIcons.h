#import <UIKit/UIKit.h>

// A trigger's own icon, so the button and gesture triggers are told apart at a glance: a tiny
// phone with the pressed button filled in, or the touched part of the screen with a dot or an
// arrow, and what happens inside (2×, a clock for a hold, + for two buttons). A template image,
// so it takes the tint of wherever it's shown. nil for a trigger without one.
UIImage *RCTriggerIconImage(NSString *triggerKey, CGFloat pointSize);

// A plain symbol drawn in the same box, so icons with and without badges line up
UIImage *RCTriggerSymbolImage(NSString *symbolName, CGFloat pointSize);

// The same, with a letter in a small badge at the bottom right: a created trigger's first letter,
// so NFC tags, networks and devices of one kind are told apart. No letter: the plain symbol.
UIImage *RCTriggerLetterImage(NSString *symbolName, NSString *letter, CGFloat pointSize);
// A drawn trigger icon (RCTriggerIconImage's) with a letter tag at its bottom right, as created
// triggers have; whatever badge it had there gives way to the letter
UIImage *RCTriggerIconImageWithLetter(NSString *triggerKey, NSString *letter, CGFloat pointSize);

// A name the two functions above take in place of a symbol's: the Bluetooth logo, drawn (there's
// no symbol for it)
extern NSString *const RCBluetoothIconName;

// The Bluetooth logo on its own, about as tall as a symbol of this size: for rows and chips that
// show plain symbols. A template image.
UIImage *RCBluetoothIcon(CGFloat pointSize);

// A Triggers section's icon, by its title ("Volume Buttons", "NFC Tags"...): for the category
// chips and the section titles. A template symbol; nil for an unknown section.
UIImage *RCTriggerCategoryIcon(NSString *sectionTitle);

// The same for an action category ("Media", "Connectivity"...), and "Enabled". nil for an unknown one.
UIImage *RCActionCategoryIcon(NSString *sectionTitle);
// The same for Select Condition's sections (Time, Device, Power, Sound, Connectivity, Variables)
UIImage *RCConditionCategoryIcon(NSString *sectionTitle);

// Any trigger icon (a template image) with a letter in the bottom-right corner, cut out of a filled
// circle as a created trigger's letter is. The image as it is for no letter.
UIImage *RCTriggerImageAddingLetter(UIImage *base, NSString *letter);
// The same badge drawn into a context, in the bottom-right of a square (its icon's)
void RCTriggerDrawLetterBadge(CGContextRef context, CGRect square, NSString *letter);

// The drawn icons by name, kept where a symbol's name is (a widget button's icon):
// "rc.trigger.<key>" for a trigger's drawing, or RCBluetoothIconName.
// The name of a trigger's drawn icon; nil for a trigger that only has a symbol
NSString *RCDrawnIconNameForTrigger(NSString *triggerKey);
// The drawing for such a name, a template image; nil for any other name (a symbol's)
UIImage *RCDrawnIconNamed(NSString *name, CGFloat pointSize);
// The built-in triggers' drawn icons, and what one is called ("Status Bar Double Tap")
NSArray<NSString *> *RCDrawnIconNames(void);
NSString *RCDrawnIconTitle(NSString *name);
