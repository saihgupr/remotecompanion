#import <UIKit/UIKit.h>

// Posted with the item as the object whenever an editor changes its value, so a row, a card and
// the sheet in front of it all read the same value.
extern NSString *const RCInlineRowValueChangedNotification;

typedef NS_ENUM(NSInteger, RCInlineRowKind) {
    RCInlineRowKindNumber = 0,
    RCInlineRowKindChoice,
    RCInlineRowKindText,
};

// One action's value, the way a row shows and edits it: a number with its unit, one of a few
// choices, or a line of text. It is also what turns back into a command ("set-vol 40").
@interface RCInlineRowItem : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *detail;
@property (nonatomic, copy) NSString *symbolName;
@property (nonatomic, assign) RCInlineRowKind kind;
// The editor's caption, and a number's unit
@property (nonatomic, copy) NSString *caption;
@property (nonatomic, copy) NSString *unit;
@property (nonatomic, assign) BOOL unitNeedsSpace;
// A time: s, min or h. unitSeconds is what numberValue and step count in, so 5 min is 300.
@property (nonatomic, assign) BOOL durationStyle;
@property (nonatomic, assign) double unitSeconds;
// The unit was chosen, so the command keeps it ("delay 5m") instead of only its seconds
@property (nonatomic, assign) BOOL unitExplicit;
@property (nonatomic, assign) double minimumValue;
@property (nonatomic, assign) double maximumValue;
@property (nonatomic, assign) double step;
@property (nonatomic, assign) NSInteger decimals;
// A step of 0.5 needs decimals to be typed and kept
@property (nonatomic, assign) BOOL allowsDecimals;
@property (nonatomic, assign) double numberValue;
// "{name}" instead of a number, like the shipping editor's variable fields
@property (nonatomic, copy) NSString *variableName;
// {round} only has a value inside a Repeat
@property (nonatomic, assign) BOOL allowsRound;
// A choice's options (what the chips read), and the values they stand for in the command
@property (nonatomic, copy) NSArray<NSString *> *options;
@property (nonatomic, copy) NSArray<NSString *> *optionValues;
@property (nonatomic, assign) NSInteger choiceIndex;
// On a number, a choice shown under the stepper (Wait Until: Continue / Stop when time runs out)
@property (nonatomic, copy) NSString *choiceCaption;
// A text value
@property (nonatomic, copy) NSString *textValue;
@property (nonatomic, copy) NSString *placeholder;
// The command the value belongs to ("delay ", "set-vol "), put back in front on save
@property (nonatomic, copy) NSString *prefix;
// For a value that isn't a plain prefix and text ("toast" keeps its subtitle and icon)
@property (nonatomic, copy) NSString *(^commandBuilder)(RCInlineRowItem *item);
// For a dictionary action (Wait Until), the stored item itself instead of a command string.
// Takes precedence over commandBuilder in -actionObject.
@property (nonatomic, copy) id (^actionBuilder)(RCInlineRowItem *item);
- (NSString *)numberText;
- (NSString *)displayValue;
// What the number field reads, and what typing in it sets
- (NSString *)editableNumberText;
- (void)applyEditableNumberText:(NSString *)text;
// The command this value makes, or nil when it isn't one (out of range, unfinished, empty)
- (NSString *)command;
// The stored action this value makes: the dictionary actionBuilder builds, or the command
// string. nil when the value isn't a whole action yet.
- (id)actionObject;
@end

void RCInlineRowNotifyValueChanged(RCInlineRowItem *item);
