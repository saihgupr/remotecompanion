#import "RCInlineRowItem.h"
#import "RCConfigManager.h"

#import <math.h>

NSString *const RCInlineRowValueChangedNotification = @"RCInlineRowValueChangedNotification";

// A typed number, or NO for "{name}" and anything unfinished.
static BOOL RCInlineRowNumberFromText(NSString *text, double *outValue) {
    NSString *trimmed = [text ?: @"" stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!trimmed.length) return NO;
    if ([trimmed hasPrefix:@"{"]) return NO;
    NSScanner *scanner = [NSScanner scannerWithString:[trimmed stringByReplacingOccurrencesOfString:@"," withString:@"."]];
    double value = 0;
    if (![scanner scanDouble:&value] || !scanner.isAtEnd) return NO;
    if (outValue) *outValue = value;
    return YES;
}

// A saved or Run Only variable's name
static BOOL RCInlineRowNameIsValid(NSString *name) {
    if (!name.length) return NO;
    NSCharacterSet *letters = [NSCharacterSet letterCharacterSet];
    NSCharacterSet *digits = [NSCharacterSet decimalDigitCharacterSet];
    unichar first = [name characterAtIndex:0];
    if (![letters characterIsMember:first] && first != '_') return NO;
    for (NSUInteger i = 1; i < name.length; i++) {
        unichar character = [name characterAtIndex:i];
        if (![letters characterIsMember:character] && ![digits characterIsMember:character] && character != '_') return NO;
    }
    return YES;
}

@implementation RCInlineRowItem

- (instancetype)init {
    self = [super init];
    if (self) {
        _minimumValue = 0;
        _maximumValue = 100;
        _step = 1;
        _unitSeconds = 1;
        _decimals = 0;
        _allowsRound = YES;
        _options = @[];
        _choiceIndex = 0;
    }
    return self;
}

- (NSString *)numberText {
    double number = self.numberValue / MAX(self.unitSeconds, 1.0);
    NSString *text = [NSString stringWithFormat:@"%.*f", (int)MAX(0, self.decimals), number];
    if (self.decimals > 0) {
        while ([text hasSuffix:@"0"]) text = [text substringToIndex:text.length - 1];
        if ([text hasSuffix:@"."]) text = [text substringToIndex:text.length - 1];
    }
    return text;
}

- (NSString *)choiceValue {
    if (self.choiceIndex < 0 || self.choiceIndex >= (NSInteger)self.options.count) return nil;
    if (self.optionValues.count == self.options.count) return self.optionValues[self.choiceIndex];
    return self.options[self.choiceIndex];
}

- (NSString *)displayValue {
    if (self.variableName.length) return [NSString stringWithFormat:@"{%@}", self.variableName];
    if (self.kind == RCInlineRowKindNumber) {
        NSString *unit = self.unit ?: @"";
        if (!unit.length) return [self numberText];
        return [NSString stringWithFormat:@"%@%@%@", [self numberText], self.unitNeedsSpace ? @" " : @"", unit];
    }
    if (self.kind == RCInlineRowKindChoice) {
        if (self.choiceIndex >= 0 && self.choiceIndex < (NSInteger)self.options.count) return self.options[self.choiceIndex];
        return @"Not set";
    }
    return self.textValue.length ? self.textValue : @"Not set";
}

- (NSString *)editableNumberText {
    if (self.variableName.length) return [NSString stringWithFormat:@"{%@}", self.variableName];
    return [self numberText];
}

- (void)applyEditableNumberText:(NSString *)text {
    NSString *trimmed = [text ?: @"" stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([trimmed hasPrefix:@"{"]) {
        NSString *name = [trimmed stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"{}"]];
        self.variableName = name.length ? name : nil;
        return;
    }
    if (self.durationStyle) {
        // "30", "5m" or "2h": seconds are the value, a plain number is in the unit on show
        double seconds = 0, unit = 0;
        if (![RCConfigManager secondsFromDurationText:trimmed seconds:&seconds unitSeconds:&unit]) return;
        if (unit <= 0) seconds *= MAX(self.unitSeconds, 1.0);
        self.variableName = nil;
        self.numberValue = seconds;
        if (unit > 0) {
            self.unitSeconds = unit;
            self.unit = [RCConfigManager durationUnitNameForSeconds:unit];
            self.step = unit;
            self.unitExplicit = YES;
        }
        return;
    }
    double number = 0;
    if (!RCInlineRowNumberFromText(trimmed, &number)) return;
    if (!self.allowsDecimals && floor(number) != number) return;
    self.variableName = nil;
    self.numberValue = number;
}

- (NSString *)command {
    if (self.commandBuilder) return self.commandBuilder(self);
    NSString *prefix = self.prefix ?: @"";
    if (self.kind == RCInlineRowKindText) {
        NSString *text = [self.textValue stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (!text.length) return nil;
        return [prefix stringByAppendingString:text];
    }
    if (self.kind == RCInlineRowKindChoice) {
        NSString *value = [self choiceValue];
        if (!value.length) return nil;
        return [prefix stringByAppendingString:value];
    }
    if (self.variableName.length) {
        if ([self.variableName isEqualToString:@"round"] && !self.allowsRound) return nil;
        if (!RCInlineRowNameIsValid(self.variableName)) return nil;
        return [NSString stringWithFormat:@"%@{%@}", prefix, self.variableName];
    }
    double number = self.numberValue;
    if (!self.allowsDecimals && floor(number) != number) return nil;
    if (number < self.minimumValue || number > self.maximumValue) return nil;
    // A chosen unit stays in the command, so the row and the editor open on it again
    if (self.durationStyle && self.unitExplicit) {
        return [prefix stringByAppendingString:[RCConfigManager durationCommandValueForSeconds:number unitSeconds:self.unitSeconds]];
    }
    NSString *text = self.allowsDecimals ? [NSString stringWithFormat:@"%.10g", number]
                                         : [NSString stringWithFormat:@"%ld", (long)llround(number)];
    return [prefix stringByAppendingString:text];
}

- (id)actionObject {
    if (self.actionBuilder) return self.actionBuilder(self);
    return [self command];
}

@end

void RCInlineRowNotifyValueChanged(RCInlineRowItem *item) {
    if (!item) return;
    [[NSNotificationCenter defaultCenter] postNotificationName:RCInlineRowValueChangedNotification object:item];
}
