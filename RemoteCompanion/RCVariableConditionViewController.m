#import "RCVariableConditionViewController.h"
#import "RCStrings.h"
#import "RCNotifyCommand.h"
#import "RCAddOnCatalog.h"
#import "RCConfigManager.h"
#import "RCServerClient.h"
#import "RCVariableEditorParts.h"

typedef NS_ENUM(NSInteger, RCVariableConditionSection) {
    RCVariableConditionSectionCompare = 0,
    RCVariableConditionSectionVariable,
    RCVariableConditionSectionValue,
    RCVariableConditionSectionCount
};

// The comparisons: code, tile title, phrase title, icon, whether it takes a value, and what it checks
static NSArray<NSDictionary *> *RCVariableComparisons(void) {
    static NSArray *list;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        list = @[
            @{ @"op": @"is", @"title": RCLocalized(@"Is"), @"phrase": @"Is", @"icon": @"equal", @"value": @YES,
               @"message": RCLocalized(@"True when the variable equals this text or number. Letter case doesn't matter.") },
            @{ @"op": @"is_not", @"title": RCLocalized(@"Is Not"), @"phrase": @"Is Not", @"icon": @"notequal", @"fallbackIcon": @"xmark", @"value": @YES,
               @"message": RCLocalized(@"True when the variable doesn't equal this text or number. Letter case doesn't matter.") },
            @{ @"op": @"contains", @"title": RCLocalized(@"Contains"), @"phrase": @"Contains", @"icon": @"text.magnifyingglass", @"fallbackIcon": @"magnifyingglass", @"value": @YES,
               @"message": RCLocalized(@"True when this text appears anywhere in the variable. Letter case doesn't matter.") },
            @{ @"op": @"above", @"title": RCLocalized(@"Above"), @"phrase": @"Is Above", @"icon": @"greaterthan", @"value": @YES, @"number": @YES,
               @"message": RCLocalized(@"True when the variable is a number greater than this one.") },
            @{ @"op": @"below", @"title": RCLocalized(@"Below"), @"phrase": @"Is Below", @"icon": @"lessthan", @"value": @YES, @"number": @YES,
               @"message": RCLocalized(@"True when the variable is a number less than this one.") },
            @{ @"op": @"not_empty", @"title": RCLocalized(@"Has Value"), @"phrase": @"Has Any Value", @"icon": @"checkmark.circle",
               @"message": RCLocalized(@"True when the variable has any value.") },
            @{ @"op": @"empty", @"title": RCLocalized(@"No Value"), @"phrase": @"Has No Value", @"icon": @"circle.dashed", @"fallbackIcon": @"circle",
               @"message": RCLocalized(@"True when the variable has no value or was never set.") },
        ];
    });
    return list;
}

#pragma mark - Comparison chips

static const CGFloat RCVariableChipHeight = 44.0;
static const CGFloat RCVariableChipPadding = 13.0;
static const CGFloat RCVariableChipIconGap = 7.0;
static const CGFloat RCVariableChipSpacing = 8.0;

// One comparison as a capsule: its symbol, then its name
@interface RCVariableChip : UIControl
@property (nonatomic, copy) NSString *op;
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *titleLabel;
- (instancetype)initWithComparison:(NSDictionary *)comparison;
@end

@interface RCVariableChip ()
@property (nonatomic, assign, readonly) CGFloat chipHeight;
- (void)applyStyle;
@end

@implementation RCVariableChip

- (instancetype)initWithComparison:(NSDictionary *)comparison {
    self = [super initWithFrame:CGRectZero];
    if (self) {
        _op = comparison[@"op"];
        self.layer.masksToBounds = YES;
        self.accessibilityLabel = comparison[@"title"];
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;

        UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightSemibold];
        UIImage *icon = [UIImage systemImageNamed:comparison[@"icon"] withConfiguration:config];
        if (!icon && comparison[@"fallbackIcon"]) icon = [UIImage systemImageNamed:comparison[@"fallbackIcon"] withConfiguration:config];
        _iconView = [[UIImageView alloc] initWithImage:icon];
        _iconView.contentMode = UIViewContentModeScaleAspectFit;

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.text = comparison[@"title"];
        UIFont *base = [UIFont systemFontOfSize:14.0 weight:UIFontWeightMedium];
        _titleLabel.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleSubheadline] scaledFontForFont:base];
        _titleLabel.adjustsFontSizeToFitWidth = YES;
        _titleLabel.minimumScaleFactor = 0.8;
        _titleLabel.numberOfLines = 1;

        [self addSubview:_iconView];
        [self addSubview:_titleLabel];
        [self applyStyle];
    }
    return self;
}

- (CGFloat)chipHeight {
    return MAX(RCVariableChipHeight, ceil(self.titleLabel.font.lineHeight) + 16.0);
}

- (CGSize)intrinsicContentSize {
    CGFloat height = self.chipHeight;
    CGFloat textWidth = ceil([self.titleLabel sizeThatFits:CGSizeMake(CGFLOAT_MAX, height)].width);
    CGFloat iconWidth = self.iconView.image ? self.iconView.image.size.width : 13.0;
    return CGSizeMake(ceil(RCVariableChipPadding * 2.0 + iconWidth + RCVariableChipIconGap + textWidth), height);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat height = CGRectGetHeight(self.bounds);
    CGFloat width = CGRectGetWidth(self.bounds);
    self.layer.cornerRadius = height / 2.0;
    CGFloat iconWidth = self.iconView.image ? self.iconView.image.size.width : 13.0;
    CGFloat iconHeight = self.iconView.image ? self.iconView.image.size.height : 13.0;
    CGFloat textWidth = ceil([self.titleLabel sizeThatFits:CGSizeMake(CGFLOAT_MAX, height)].width);
    CGFloat contentWidth = MIN(MAX(0, width - RCVariableChipPadding * 2.0), iconWidth + RCVariableChipIconGap + textWidth);
    CGFloat x = floor((width - contentWidth) / 2.0);
    self.iconView.frame = CGRectMake(x, floor((height - iconHeight) / 2.0), iconWidth, iconHeight);
    self.titleLabel.frame = CGRectMake(CGRectGetMaxX(self.iconView.frame) + RCVariableChipIconGap,
                                       0,
                                       MAX(0, contentWidth - iconWidth - RCVariableChipIconGap),
                                       height);
}

- (void)setSelected:(BOOL)selected {
    [super setSelected:selected];
    [self applyStyle];
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.6 : 1.0;
}

- (void)applyStyle {
    RCConfigManager *cm = [RCConfigManager sharedManager];
    UIColor *orange = [UIColor systemOrangeColor];
    self.backgroundColor = self.selected ? [orange colorWithAlphaComponent:0.13] : [cm tweakColorForKey:@"blockBackground" defaultVal:0.12];
    self.layer.borderWidth = self.selected ? 1.0 : 0.0;
    self.layer.borderColor = [orange colorWithAlphaComponent:0.46].CGColor;
    self.iconView.tintColor = self.selected ? orange : [UIColor labelColor];
    self.titleLabel.textColor = self.selected ? orange : [UIColor labelColor];
    if (self.selected) self.accessibilityTraits |= UIAccessibilityTraitSelected;
    else self.accessibilityTraits &= ~UIAccessibilityTraitSelected;
}

@end

// Lays the capsules left to right, wrapping to a new row when the next one doesn't fit
@interface RCVariableChipFlowView : UIView
@property (nonatomic, copy) NSArray<RCVariableChip *> *chips;
@property (nonatomic, assign) CGFloat preferredWidth;
- (CGFloat)heightForWidth:(CGFloat)width;
@end

@interface RCVariableChipFlowView ()
- (CGFloat)layoutChipsInWidth:(CGFloat)width assigning:(BOOL)assign;
@end

@implementation RCVariableChipFlowView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.translatesAutoresizingMaskIntoConstraints = NO;
        _preferredWidth = 320.0;
    }
    return self;
}

- (void)setChips:(NSArray<RCVariableChip *> *)chips {
    for (RCVariableChip *chip in _chips) [chip removeFromSuperview];
    _chips = [chips copy];
    for (RCVariableChip *chip in _chips) [self addSubview:chip];
    [self invalidateIntrinsicContentSize];
    [self setNeedsLayout];
}

- (CGFloat)layoutChipsInWidth:(CGFloat)width assigning:(BOOL)assign {
    if (width <= 0 || !self.chips.count) return 0;
    CGFloat x = 0, y = 0, rowHeight = 0;
    for (RCVariableChip *chip in self.chips) {
        CGSize size = chip.intrinsicContentSize;
        CGFloat chipWidth = MIN(ceil(size.width), width);
        if (x > 0 && x + chipWidth > width + 0.5) {
            x = 0;
            y += rowHeight + RCVariableChipSpacing;
            rowHeight = 0;
        }
        if (assign) chip.frame = CGRectMake(x, y, chipWidth, size.height);
        x += chipWidth + RCVariableChipSpacing;
        rowHeight = MAX(rowHeight, size.height);
    }
    return y + rowHeight;
}

- (CGFloat)heightForWidth:(CGFloat)width {
    return [self layoutChipsInWidth:width assigning:NO];
}

- (CGSize)intrinsicContentSize {
    CGFloat width = self.preferredWidth > 0 ? self.preferredWidth : 320.0;
    return CGSizeMake(UIViewNoIntrinsicMetric, [self heightForWidth:width]);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self layoutChipsInWidth:CGRectGetWidth(self.bounds) assigning:YES];
}

@end

@interface RCVariableConditionViewController () <UITextFieldDelegate>
@property (nonatomic, copy) NSDictionary *original;
@property (nonatomic, copy) NSString *comparison;
@property (nonatomic, strong) NSArray<RCVariableChip *> *chips;
@property (nonatomic, strong) RCVariableChipFlowView *chipFlow;
@property (nonatomic, strong) UIButton *variableButton;
@property (nonatomic, strong) UITextField *nameField;
@property (nonatomic, strong) UITextField *valueField;
@property (nonatomic, strong) RCSetVariableFooter *compareFooter;
@property (nonatomic, strong) RCSetVariableFooter *variableFooter;
@property (nonatomic, strong) NSArray<NSString *> *runNames;
@property (nonatomic, strong) NSArray<NSString *> *savedNames;
@property (nonatomic, strong) NSArray<NSString *> *triggerSavedNames;
@property (nonatomic, copy) NSString *pickedName;
@property (nonatomic, assign) BOOL typingNewName;
@end

@implementation RCVariableConditionViewController

+ (NSString *)titleForComparison:(NSString *)comparison {
    for (NSDictionary *c in RCVariableComparisons()) if ([c[@"op"] isEqualToString:comparison]) return c[@"phrase"];
    return RCLocalized(@"Is");
}

- (instancetype)initWithCondition:(NSDictionary *)condition otherActions:(NSArray *)otherActions {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (self) {
        _original = condition;
        NSString *comparison = [[condition[@"comparison"] description] lowercaseString] ?: @"is";
        _comparison = @"is";
        for (NSDictionary *c in RCVariableComparisons()) if ([c[@"op"] isEqualToString:comparison]) _comparison = comparison;

        NSMutableOrderedSet *run = [NSMutableOrderedSet orderedSet], *saved = [NSMutableOrderedSet orderedSet];
        for (id item in otherActions) {
            if (![item isKindOfClass:[NSDictionary class]] || ![[item[@"type"] description] isEqualToString:@"set_variable"]) continue;
            NSString *name = [item[@"name"] description];
            if (!RCSetVariableNameValid(name)) continue;
            if ([[item[@"scope"] description] isEqualToString:@"run"]) [run addObject:name];
            else [saved addObject:name];
        }
        // A waiting Notification action's answer
        NSString *response = [RCNotifyCommand responseVariableIn:otherActions];
        if (response) [run addObject:response];
        _runNames = [run.array sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
        _triggerSavedNames = saved.array;
        _savedNames = [self mergedSaved:@[]];

        NSString *name = [condition[@"variable"] description];
        if (RCSetVariableNameValid(name)) _pickedName = name;
        // Nothing to pick from yet: start with the name field
        _typingNewName = !_pickedName && !_runNames.count && !_savedNames.count;
        self.title = RCLocalized(@"Variable");
    }
    return self;
}

- (NSArray<NSString *> *)mergedSaved:(NSArray<NSString *> *)phoneNames {
    NSMutableOrderedSet *all = [NSMutableOrderedSet orderedSetWithArray:phoneNames];
    [all addObjectsFromArray:self.triggerSavedNames ?: @[]];
    [all minusSet:[NSSet setWithArray:self.runNames ?: @[]]];
    return [all.array sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
}

- (NSDictionary *)currentComparison {
    for (NSDictionary *c in RCVariableComparisons()) if ([c[@"op"] isEqualToString:self.comparison]) return c;
    return RCVariableComparisons().firstObject;
}

- (BOOL)needsValue {
    return [[self currentComparison][@"value"] boolValue];
}

- (UITextField *)makeField {
    UITextField *field = [[UITextField alloc] init];
    field.autocorrectionType = UITextAutocorrectionTypeNo;
    field.autocapitalizationType = UITextAutocapitalizationTypeNone;
    field.spellCheckingType = UITextSpellCheckingTypeNo;
    field.clearButtonMode = UITextFieldViewModeWhileEditing;
    field.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    field.delegate = self;
    field.returnKeyType = UIReturnKeyDone;
    field.translatesAutoresizingMaskIntoConstraints = NO;
    [field addTarget:self action:@selector(updateState) forControlEvents:UIControlEventEditingChanged];
    return field;
}

// One capsule per comparison; the flow wraps them into as many rows as the width needs
- (RCVariableChipFlowView *)makeChipFlow {
    RCVariableChipFlowView *flow = [[RCVariableChipFlowView alloc] init];
    NSMutableArray<RCVariableChip *> *chips = [NSMutableArray array];
    for (NSDictionary *comparison in RCVariableComparisons()) {
        RCVariableChip *chip = [[RCVariableChip alloc] initWithComparison:comparison];
        [chip addTarget:self action:@selector(chipTapped:) forControlEvents:UIControlEventTouchUpInside];
        [chips addObject:chip];
    }
    flow.chips = chips;
    return flow;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    RCConfigManager *cm = [RCConfigManager sharedManager];
    UIColor *bg = [cm tweakColorForKey:@"mainBackground" defaultVal:0.09];
    self.view.backgroundColor = bg;
    self.tableView.backgroundColor = bg;
    self.tableView.separatorColor = [cm tweakColorForKey:@"separators" defaultVal:0.30];
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeInteractive;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 50;
    self.tableView.sectionFooterHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedSectionFooterHeight = 30;

    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(cancel)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemSave target:self action:@selector(save)];

    self.nameField = [self makeField];
    self.nameField.placeholder = RCLocalized(@"count");
    // SF Mono at body size reads wider and heavier than the system labels beside it
    self.nameField.font = [UIFont monospacedSystemFontOfSize:[UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline].pointSize weight:UIFontWeightRegular];
    self.valueField = [self makeField];
    self.valueField.text = [self.original[@"expectedValue"] description];
    UIButton *insert = [UIButton buttonWithType:UIButtonTypeSystem];
    [insert setImage:[UIImage systemImageNamed:@"plus.circle"] forState:UIControlStateNormal];
    insert.frame = CGRectMake(0, 0, 36, 36);
    insert.showsMenuAsPrimaryAction = YES;
    insert.accessibilityLabel = RCLocalized(@"Insert Variable");
    self.valueField.rightView = insert;
    self.valueField.rightViewMode = UITextFieldViewModeAlways;

    self.variableButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.variableButton.titleLabel.font = [UIFont monospacedSystemFontOfSize:[UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline].pointSize weight:UIFontWeightRegular];
    // A value, not an action: white like the Name and Value fields, with a quiet arrow
    [self.variableButton setTitleColor:[UIColor labelColor] forState:UIControlStateNormal];
    self.variableButton.tintColor = [UIColor tertiaryLabelColor];
    // Left-aligned like the text fields, the arrow after the name with a gap
    self.variableButton.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    self.variableButton.semanticContentAttribute = UISemanticContentAttributeForceRightToLeft;
    self.variableButton.imageEdgeInsets = UIEdgeInsetsMake(0, 10, 0, -10);
    self.variableButton.contentEdgeInsets = UIEdgeInsetsMake(0, 0, 0, 10);
    [self.variableButton setImage:[UIImage systemImageNamed:@"chevron.up.chevron.down"] forState:UIControlStateNormal];
    self.variableButton.showsMenuAsPrimaryAction = YES;
    self.variableButton.translatesAutoresizingMaskIntoConstraints = NO;

    self.compareFooter = [[RCSetVariableFooter alloc] initWithReuseIdentifier:nil];
    self.variableFooter = [[RCSetVariableFooter alloc] initWithReuseIdentifier:nil];

    self.chipFlow = [self makeChipFlow];
    self.chips = self.chipFlow.chips;

    [self applyComparison];
    [self rebuildMenus];
    [self updateState];
    [self loadSavedNames];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (!self.original && self.typingNewName) [self.nameField becomeFirstResponder];
}

// Rotation and split view change how many capsules fit a row; re-measure the row once
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:RCVariableConditionSectionCompare]];
    CGFloat width = cell ? CGRectGetWidth(cell.contentView.bounds) : MAX(0, CGRectGetWidth(self.tableView.bounds) - 40.0);
    if (width <= 0 || fabs(width - self.chipFlow.preferredWidth) < 0.5) return;
    self.chipFlow.preferredWidth = width;
    [self.chipFlow invalidateIntrinsicContentSize];
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        [UIView performWithoutAnimation:^{
            [strongSelf.tableView beginUpdates];
            [strongSelf.tableView endUpdates];
        }];
    });
}

- (void)loadSavedNames {
    __weak typeof(self) weakSelf = self;
    [[RCServerClient sharedClient] executeCommand:@"var list" completion:^(NSString *output, NSError *error) {
        NSData *data = [output dataUsingEncoding:NSUTF8StringEncoding];
        id parsed = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        if (![parsed isKindOfClass:[NSDictionary class]] || ![parsed count]) return;
        NSArray *phoneNames = [parsed allKeys];
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf || !strongSelf.isViewLoaded) return;
            strongSelf.savedNames = [strongSelf mergedSaved:phoneNames];
            [strongSelf rebuildMenus];
        });
    }];
}

#pragma mark - State

- (void)rebuildMenus {
    __weak typeof(self) weakSelf = self;
    UIAction *(^pick)(NSString *) = ^UIAction *(NSString *name) {
        UIAction *action = [UIAction actionWithTitle:name image:nil identifier:nil handler:^(__unused UIAction *a) {
            [weakSelf pickVariable:name];
        }];
        if (!weakSelf.typingNewName && [weakSelf.pickedName isEqualToString:name]) action.state = UIMenuElementStateOn;
        return action;
    };
    NSMutableArray *runNames = [self.runNames mutableCopy], *savedNames = [self.savedNames mutableCopy];
    if (self.pickedName && ![runNames containsObject:self.pickedName] && ![savedNames containsObject:self.pickedName]) {
        [savedNames addObject:self.pickedName];
    }
    NSMutableArray *runItems = [NSMutableArray array];
    for (NSString *name in runNames) [runItems addObject:pick(name)];
    NSMutableArray *children = [NSMutableArray array];
    if (runItems.count) [children addObject:[UIMenu menuWithTitle:RCLocalized(@"This Run") image:nil identifier:nil options:UIMenuOptionsDisplayInline children:runItems]];
    [children addObjectsFromArray:[RCAddOnCatalog savedVariableMenus:savedNames item:^UIMenuElement *(NSString *name) { return pick(name); }]];
    UIAction *other = [UIAction actionWithTitle:RCLocalized(@"Other Name") image:[UIImage systemImageNamed:@"plus"] identifier:nil handler:^(__unused UIAction *a) {
        [weakSelf startTypingName];
    }];
    if (self.typingNewName) other.state = UIMenuElementStateOn;
    [children addObject:[UIMenu menuWithTitle:@"" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:@[other]]];
    self.variableButton.menu = [UIMenu menuWithTitle:@"" children:children];
    NSString *title = self.typingNewName ? @"Other Name" : (self.pickedName ?: @"Choose");
    [self.variableButton setTitle:title forState:UIControlStateNormal];

    __weak UITextField *weakField = self.valueField;
    ((UIButton *)self.valueField.rightView).menu = RCVariableInsertMenu(self.runNames, self.savedNames, ^(NSString *name) {
        [weakSelf insertVariable:name intoField:weakField];
    });
}

- (void)pickVariable:(NSString *)name {
    BOOL wasTyping = self.typingNewName;
    self.pickedName = name;
    self.typingNewName = NO;
    [self rebuildMenus];
    if (wasTyping) [self reloadSection:RCVariableConditionSectionVariable];
    [self updateState];
}

- (void)startTypingName {
    if (self.typingNewName) return;
    self.typingNewName = YES;
    self.nameField.text = nil;
    [self rebuildMenus];
    [self reloadSection:RCVariableConditionSectionVariable];
    [self updateState];
    [self.nameField becomeFirstResponder];
}

- (void)reloadSection:(NSInteger)section {
    [UIView performWithoutAnimation:^{
        [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:section] withRowAnimation:UITableViewRowAnimationNone];
    }];
}

- (void)applyComparison {
    NSDictionary *c = [self currentComparison];
    for (RCVariableChip *chip in self.chips) chip.selected = [chip.op isEqualToString:self.comparison];
    self.compareFooter.label.text = c[@"message"];
    self.valueField.keyboardType = [c[@"number"] boolValue] ? UIKeyboardTypeNumbersAndPunctuation : UIKeyboardTypeDefault;
    self.valueField.placeholder = [c[@"number"] boolValue] ? RCLocalized(@"Number or {variable}") : RCLocalized(@"Text, number or {variable}");
    [self.valueField reloadInputViews];
}

- (NSString *)trimmed:(NSString *)text {
    return [text ?: @"" stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
}

- (NSString *)chosenName {
    if (!self.typingNewName) return self.pickedName;
    NSString *name = [self trimmed:self.nameField.text];
    return RCSetVariableNameValid(name) ? name : nil;
}

- (void)setFooter:(RCSetVariableFooter *)footer text:(NSString *)text color:(UIColor *)color {
    BOOL changed = ![footer.label.text isEqualToString:text];
    footer.label.text = text;
    footer.label.textColor = color;
    if (changed && self.tableView.window) {
        [UIView performWithoutAnimation:^{
            [self.tableView beginUpdates];
            [self.tableView endUpdates];
        }];
    }
}

- (void)updateState {
    NSString *typed = [self trimmed:self.nameField.text];
    NSString *text = @"The variable to check.";
    UIColor *color = [UIColor secondaryLabelColor];
    if (self.typingNewName) {
        if (typed.length && !RCSetVariableNameValid(typed)) {
            text = [typed isEqualToString:@"round"] ? @"\"round\" is reserved." : @"Letters, digits and _ only, not starting with a digit.";
            color = [UIColor systemRedColor];
        } else {
            text = @"A variable this trigger doesn't set, such as one another trigger saves.";
        }
    }
    [self setFooter:self.variableFooter text:text color:color];
    BOOL valueOK = !self.needsValue || [self trimmed:self.valueField.text].length > 0;
    self.navigationItem.rightBarButtonItem.enabled = [self chosenName] != nil && valueOK;
}

#pragma mark - Actions

- (void)chipTapped:(RCVariableChip *)chip {
    if ([chip.op isEqualToString:self.comparison]) return;
    BOOL hadValue = self.needsValue;
    self.comparison = chip.op;
    [self applyComparison];
    if (hadValue != self.needsValue) {
        [self reloadSection:RCVariableConditionSectionValue];
    } else {
        [UIView performWithoutAnimation:^{
            [self.tableView beginUpdates];
            [self.tableView endUpdates];
        }];
    }
    [self updateState];
    [[[UISelectionFeedbackGenerator alloc] init] selectionChanged];
}

// Text values get {name} at the cursor; Above and Below take one number, so it replaces the field
- (void)insertVariable:(NSString *)name intoField:(UITextField *)field {
    if (!field) return;
    NSString *token = [NSString stringWithFormat:@"{%@}", name];
    if ([[self currentComparison][@"number"] boolValue]) {
        field.text = token;
    } else if (field.isFirstResponder && field.selectedTextRange) {
        [field replaceRange:field.selectedTextRange withText:token];
    } else {
        field.text = [(field.text ?: @"") stringByAppendingString:token];
    }
    [self updateState];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    if (textField == self.nameField && self.needsValue) [self.valueField becomeFirstResponder];
    else [textField resignFirstResponder];
    return NO;
}

- (void)cancel {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)save {
    NSString *name = [self chosenName];
    if (!name) return;
    NSString *value = self.needsValue ? [self trimmed:self.valueField.text] : @"";
    NSString *comparison = self.comparison;
    void (^onSave)(NSString *, NSString *, NSString *) = self.onSave;
    [self.view endEditing:YES];
    [self dismissViewControllerAnimated:YES completion:^{
        if (onSave) onSave(name, comparison, value);
    }];
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return RCVariableConditionSectionCount;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    switch (section) {
        case RCVariableConditionSectionCompare: return 1;
        case RCVariableConditionSectionVariable: return self.typingNewName ? 2 : 1;
        default: return self.needsValue ? 1 : 0;
    }
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == RCVariableConditionSectionCompare ? @"Compare" : nil;
}

- (UIView *)tableView:(UITableView *)tableView viewForFooterInSection:(NSInteger)section {
    if (section == RCVariableConditionSectionCompare) return self.compareFooter;
    if (section == RCVariableConditionSectionVariable) return self.variableFooter;
    return nil;
}

- (CGFloat)tableView:(UITableView *)tableView heightForFooterInSection:(NSInteger)section {
    if (section == RCVariableConditionSectionValue) return CGFLOAT_MIN;
    return UITableViewAutomaticDimension;
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    if (section == RCVariableConditionSectionValue && !self.needsValue) return CGFLOAT_MIN;
    return UITableViewAutomaticDimension;
}

- (UITableViewCell *)plainCell {
    RCConfigManager *cm = [RCConfigManager sharedManager];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.backgroundColor = [cm tweakColorForKey:@"blockBackground" defaultVal:0.12];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    return cell;
}

// A row with a label on the left and a control filling the rest (kept controls move between cells)
- (UITableViewCell *)cellWithLabel:(NSString *)labelText control:(UIView *)control {
    UITableViewCell *cell = [self plainCell];
    [control removeFromSuperview];
    UILabel *label = [[UILabel alloc] init];
    label.text = labelText;
    label.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    label.translatesAutoresizingMaskIntoConstraints = NO;
    [label setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [label setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [cell.contentView addSubview:label];
    [cell.contentView addSubview:control];
    UILayoutGuide *margins = cell.contentView.layoutMarginsGuide;
    [NSLayoutConstraint activateConstraints:@[
        [label.leadingAnchor constraintEqualToAnchor:margins.leadingAnchor],
        [label.centerYAnchor constraintEqualToAnchor:cell.contentView.centerYAnchor],
        [label.widthAnchor constraintGreaterThanOrEqualToConstant:90],
        [control.leadingAnchor constraintEqualToAnchor:label.trailingAnchor constant:12],
        [control.trailingAnchor constraintEqualToAnchor:margins.trailingAnchor],
        [control.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor],
        [control.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor],
        [control.heightAnchor constraintGreaterThanOrEqualToConstant:48],
    ]];
    return cell;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    switch (indexPath.section) {
        case RCVariableConditionSectionCompare: {
            UITableViewCell *cell = [self plainCell];
            cell.backgroundColor = [UIColor clearColor];
            // The cell spans the inset grouped card; measure the chips against that width
            self.chipFlow.preferredWidth = MAX(0, CGRectGetWidth(tableView.bounds) - 40.0);
            [self.chipFlow removeFromSuperview];
            [cell.contentView addSubview:self.chipFlow];
            [NSLayoutConstraint activateConstraints:@[
                [self.chipFlow.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor],
                [self.chipFlow.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor],
                [self.chipFlow.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor],
                [self.chipFlow.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor],
            ]];
            return cell;
        }
        case RCVariableConditionSectionVariable:
            if (indexPath.row == 0) return [self cellWithLabel:@"Variable" control:self.variableButton];
            return [self cellWithLabel:@"Name" control:self.nameField];
        default:
            return [self cellWithLabel:@"Value" control:self.valueField];
    }
}

@end
