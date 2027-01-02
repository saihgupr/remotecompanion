#import "RCWidgetEditorViewController.h"
#import "RCHapticPattern.h"
#import "RCHapticPatternViewController.h"
#import "RCWidgetButtonTriggerViewController.h"
#import "RCWidgetCanvasView.h"
#import "RCWidgetStore.h"
#import "RCConfigManager.h"
#import "RCSymbolPickerViewController.h"
#import "RCTriggerPickerViewController.h"
#import "RCTriggersViewController.h"
#import "RCTriggerIcons.h"
#import "RCRoutinePickerViewController.h"
#import "RCActionsViewController.h"
#import "RCSettingsPageViewController.h"
#import "RCCommandPickerViewController.h"
#import "RCColorPicker.h"
#import <notify.h>

static const NSUInteger kMaxLabelLength = 32; // as RCWidgetStore keeps them
static const NSUInteger kMaxTitleLength = 40;

// The rows under the widget: its own settings, or the selected button's
static NSString *const RowTitle = @"title";
static NSString *const RowHeader = @"header";
static NSString *const RowStyle = @"style";
static NSString *const RowIconPosition = @"iconPosition";
static NSString *const RowColumns = @"columns";
static NSString *const RowRows = @"rows";
static NSString *const RowPosition = @"position";
static NSString *const RowWidth = @"width";
static NSString *const RowHeight = @"height";
static NSString *const RowShowNames = @"showNames";
static NSString *const RowTapEffect = @"tapEffect";
static NSString *const RowControlCenter = @"controlCenter";
static NSString *const RowName = @"name";
static NSString *const RowShowName = @"showName";
static NSString *const RowIconStyle = @"iconStyle";
static NSString *const RowIconFit = @"iconFit";
static NSString *const RowIconSize = @"iconSize";
static NSString *const RowIcon = @"icon";
static NSString *const RowColor = @"color";
static NSString *const RowHaptic = @"haptic";
static NSString *const RowTap = @"tap";
static NSString *const RowActions = @"actions";
static NSString *const RowValue = @"value";
static NSString *const RowRemove = @"remove";
static NSString *const RowRemoveWidget = @"removeWidget";

// What a tap can run, as the menus name it
static NSString *const kTapWidgetTrigger = @"Widget Trigger";
static NSString *const kTapTrigger = @"Existing Trigger";
static NSString *const kTapAction = @"Single Action";
static NSString *const kTapRoutine = @"Saved Assistant Routine";
static NSString *const kTapTalk = @"RC Assistant (Talk)";
static NSString *const kTapType = @"RC Assistant (Type)";

// What a tap runs, with the name, icon and color a new button for it gets
typedef void (^RCWidgetTargetPicked)(NSString *_Nullable label, NSString *_Nullable icon, NSString *_Nullable tint, NSString *type, NSString *ref);

@interface RCWidgetEditorViewController () <UITextFieldDelegate>
@property (nonatomic, assign) NSInteger slotNumber;
@property (nonatomic, strong) NSMutableDictionary<NSString *, id> *widgetsConfig;
@property (nonatomic, strong) NSMutableDictionary<NSString *, id> *slotDict;
@property (nonatomic, strong) NSMutableArray<NSMutableDictionary<NSString *, id> *> *buttons;
@property (nonatomic, copy, nullable) NSString *selectedId;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UISegmentedControl *sizeControl;
@property (nonatomic, strong) RCWidgetCanvasView *canvas;
@property (nonatomic, strong) UILabel *captionLabel;
@property (nonatomic, strong) UIBarButtonItem *addItem;
@property (nonatomic, weak) UITextField *activeField;
@property (nonatomic, strong, nullable) RCActionsViewController *picking; // see pickAction
@property (nonatomic, copy, nullable) RCWidgetCellArray *addPlace; // the empty place that was tapped, for the new button
@property (nonatomic, assign) NSInteger addSize;                   // and the size it's in
@end

@implementation RCWidgetEditorViewController {
    int _valuesToken;
}

- (instancetype)initWithSlot:(NSInteger)slot {
    self = [super init];
    if (self) {
        _slotNumber = MAX(1, MIN(RCWidgetSlotCount, slot));
        _valuesToken = NOTIFY_TOKEN_INVALID;
    }
    return self;
}

- (void)loadSlotState {
    self.widgetsConfig = [RCWidgetStore normalizedWidgetsConfig:[RCConfigManager sharedManager].widgetsConfig];
    NSMutableArray *slots = self.widgetsConfig[@"slots"];
    for (NSMutableDictionary *s in slots) {
        if ([s[@"slot"] integerValue] == self.slotNumber) {
            self.slotDict = s;
            break;
        }
    }
    if (!self.slotDict) {
        self.slotDict = [RCWidgetStore defaultSlotDictionary:self.slotNumber];
        [slots addObject:self.slotDict];
    }
    NSArray *raw = [self.slotDict[@"buttons"] isKindOfClass:[NSArray class]] ? self.slotDict[@"buttons"] : @[];
    self.buttons = [NSMutableArray array];
    for (NSDictionary *b in raw) {
        [self.buttons addObject:[b mutableCopy]];
    }
    self.slotDict[@"buttons"] = self.buttons;
    if (![self selectedButton]) self.selectedId = nil;
}

- (void)persistSlotState {
    self.slotDict[@"buttons"] = self.buttons;
    [RCConfigManager sharedManager].widgetsConfig = self.widgetsConfig;
    [self updateCanvas];
}

- (nullable NSMutableDictionary *)selectedButton {
    for (NSMutableDictionary *btn in self.buttons) {
        if ([btn[@"id"] isEqualToString:self.selectedId]) return btn;
    }
    return nil;
}

// Shows a button's settings under the widget, or the widget's own for nil
- (void)selectButton:(nullable NSString *)buttonId {
    [self.view endEditing:YES]; // saves a name being typed under the button it belongs to
    self.selectedId = buttonId;
    NSUInteger idx = [self.buttons indexOfObjectPassingTest:^BOOL(NSDictionary *btn, __unused NSUInteger i, __unused BOOL *stop) {
        return [btn[@"id"] isEqualToString:buttonId];
    }];
    if (idx == NSNotFound) {
        self.selectedId = nil;
    } else {
        // A size too small to show it gives way to one that does
        NSInteger size = self.sizeControl.selectedSegmentIndex;
        for (NSInteger other = 0; other < 3 && ![self showsButtonAtIndex:idx size:size]; other++) {
            if ([self showsButtonAtIndex:idx size:other]) size = self.sizeControl.selectedSegmentIndex = other;
        }
    }
    [self reloadEditor];
}

- (BOOL)showsButtonAtIndex:(NSUInteger)idx size:(NSInteger)size {
    return [RCWidgetStore cellsInSlot:self.slotDict size:size][idx].count > 0;
}

- (void)reloadEditor {
    [self updateCanvas];
    [self updateBarButtons];
    [self.tableView reloadData];
}

- (void)updateBarButtons {
    // Full once no size has a place left
    BOOL room = NO;
    for (NSInteger size = 0; size < 3; size++) room = room || [RCWidgetStore hasRoomInSlot:self.slotDict size:size];
    self.addItem.enabled = room && (NSInteger)self.buttons.count < RCWidgetMaxButtons;
    UIBarButtonItem *done = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(doneTapped)];
    self.navigationItem.rightBarButtonItems = self.selectedId ? @[done, self.addItem] : @[self.addItem];
}

- (void)doneTapped {
    [self selectButton:nil];
}

- (void)addTapped {
    self.addPlace = nil;
    [self showAddButtonMenuFrom:self.addItem];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [self loadSlotState];
    self.title = [RCWidgetStore defaultTitleForSlot:self.slotNumber];
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.addItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(addTapped)];
    self.addItem.accessibilityLabel = @"Add Button";

    self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStyleInsetGrouped];
    self.tableView.delegate = self;
    self.tableView.dataSource = self;
    self.tableView.translatesAutoresizingMaskIntoConstraints = NO;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    self.tableView.estimatedRowHeight = 52.0;
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    if (@available(iOS 15.0, *)) {
        self.tableView.sectionHeaderTopPadding = 0;
    }

    [self.view addSubview:self.tableView];
    [NSLayoutConstraint activateConstraints:@[
        [self.tableView.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [self.tableView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.tableView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.tableView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
    ]];

    [self buildPreviewHeader];
    [self applyTweaks];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(applyTweaks) name:@"RCConfigTweaksChangedNotification" object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(keyboardWillChangeFrame:) name:UIKeyboardWillChangeFrameNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(finishTyping) name:UIApplicationWillResignActiveNotification object:nil];
}

// The preview shows the values the tweak has, and new ones as they come
- (void)watchValues {
    if (_valuesToken != NOTIFY_TOKEN_INVALID) return;
    __weak typeof(self) weakSelf = self;
    notify_register_dispatch(RCWidgetValuesDarwinNotification.UTF8String, &_valuesToken, dispatch_get_main_queue(), ^(__unused int token) {
        if (weakSelf.view.window) [weakSelf updateCanvas];
    });
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self watchValues];
    [self loadSlotState];
    [self reloadEditor];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self.view endEditing:YES];
}

// Leaving the app saves a name or title still being typed
- (void)finishTyping {
    [self.view endEditing:YES];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self sizeHeader];
}

- (void)keyboardWillChangeFrame:(NSNotification *)note {
    if (!self.view.window) return;
    CGRect keyboard = [self.view convertRect:[note.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue] fromView:nil];
    CGFloat overlap = MAX(0.0, CGRectGetMaxY(self.view.bounds) - self.view.safeAreaInsets.bottom - CGRectGetMinY(keyboard));
    self.tableView.contentInset = UIEdgeInsetsMake(0, 0, overlap, 0);
    self.tableView.verticalScrollIndicatorInsets = self.tableView.contentInset;
    if (overlap > 0 && self.activeField) {
        CGRect field = [self.activeField convertRect:self.activeField.bounds toView:self.tableView];
        [self.tableView scrollRectToVisible:CGRectInset(field, 0, -16) animated:YES];
    }
}

- (void)dealloc {
    if (_valuesToken != NOTIFY_TOKEN_INVALID) notify_cancel(_valuesToken);
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)applyTweaks {
    RCConfigManager *cm = [RCConfigManager sharedManager];
    CGFloat mainBG = [cm tweakValueForKey:@"mainBackground" defaultVal:0.09];
    UIColor *bg = [cm tweakColorForKey:@"settingsBackground" defaultVal:mainBG];
    self.view.backgroundColor = bg;
    self.tableView.backgroundColor = bg;
    self.tableView.separatorColor = [cm tweakColorForKey:@"separators" defaultVal:0.30];
    self.captionLabel.textColor = [UIColor secondaryLabelColor];
    if (self.activeField) return; // its row would be replaced while typing
    [self reloadEditor];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if ([self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection]) [self applyTweaks];
}

#pragma mark - Widget

- (void)buildPreviewHeader {
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width ?: 390, 250)];

    self.sizeControl = [[UISegmentedControl alloc] initWithItems:@[@"Small", @"Medium", @"Large"]];
    self.sizeControl.selectedSegmentIndex = 1;
    self.sizeControl.translatesAutoresizingMaskIntoConstraints = NO;
    [self.sizeControl addTarget:self action:@selector(sizeChanged:) forControlEvents:UIControlEventValueChanged];
    [header addSubview:self.sizeControl];

    self.canvas = [[RCWidgetCanvasView alloc] init];
    self.canvas.translatesAutoresizingMaskIntoConstraints = NO;
    // Drawn at its exact size; the caption takes up what rounding leaves over
    [self.canvas setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
    [self.canvas setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
    [header addSubview:self.canvas];
    __weak typeof(self) weakSelf = self;
    self.canvas.onSelect = ^(NSString *buttonId) {
        [weakSelf selectButton:buttonId];
        [[[UISelectionFeedbackGenerator alloc] init] selectionChanged];
    };
    self.canvas.onAdd = ^(UIView *source, RCWidgetCellArray *place) {
        weakSelf.addPlace = place;
        weakSelf.addSize = weakSelf.sizeControl.selectedSegmentIndex;
        [weakSelf showAddButtonMenuFrom:source];
    };
    self.canvas.onEditTitle = ^{ [weakSelf editTitle]; };
    self.canvas.onMove = ^(NSInteger from, NSInteger to) { [weakSelf moveButtonFrom:from to:to]; };
    self.canvas.onPlace = ^(NSArray<RCWidgetCellArray *> *cells) {
        [weakSelf setCells:cells size:weakSelf.sizeControl.selectedSegmentIndex];
        [weakSelf persistSlotState];
    };

    self.captionLabel = [[UILabel alloc] init];
    self.captionLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    self.captionLabel.adjustsFontForContentSizeCategory = YES;
    self.captionLabel.textColor = [UIColor secondaryLabelColor];
    self.captionLabel.textAlignment = NSTextAlignmentCenter;
    self.captionLabel.numberOfLines = 0;
    self.captionLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [header addSubview:self.captionLabel];

    // The header's width is set by the table, and is 0 for a moment
    NSLayoutConstraint *trailing = [self.captionLabel.trailingAnchor constraintEqualToAnchor:header.trailingAnchor constant:-24];
    NSLayoutConstraint *bottom = [self.captionLabel.bottomAnchor constraintEqualToAnchor:header.bottomAnchor constant:-12];
    trailing.priority = bottom.priority = UILayoutPriorityRequired - 1;
    [NSLayoutConstraint activateConstraints:@[
        [self.sizeControl.topAnchor constraintEqualToAnchor:header.topAnchor constant:12],
        [self.sizeControl.centerXAnchor constraintEqualToAnchor:header.centerXAnchor],
        [self.sizeControl.widthAnchor constraintEqualToConstant:230],
        [self.canvas.topAnchor constraintEqualToAnchor:self.sizeControl.bottomAnchor constant:12],
        [self.canvas.centerXAnchor constraintEqualToAnchor:header.centerXAnchor],
        [self.captionLabel.topAnchor constraintEqualToAnchor:self.canvas.bottomAnchor constant:10],
        [self.captionLabel.leadingAnchor constraintEqualToAnchor:header.leadingAnchor constant:24],
        trailing, bottom,
    ]];

    self.tableView.tableHeaderView = header;
    [self updateCanvas];
}

- (void)sizeHeader {
    UIView *header = self.tableView.tableHeaderView;
    CGFloat width = self.tableView.bounds.size.width;
    if (!header || width <= 0) return;
    CGFloat height = ceil([header systemLayoutSizeFittingSize:CGSizeMake(width, 0) withHorizontalFittingPriority:UILayoutPriorityRequired
                                      verticalFittingPriority:UILayoutPriorityFittingSizeLevel].height);
    if (fabs(header.frame.size.height - height) < 0.5 && fabs(header.frame.size.width - width) < 0.5) return;
    header.frame = CGRectMake(0, 0, width, height);
    self.tableView.tableHeaderView = header;
}

- (void)sizeChanged:(UISegmentedControl *)sender {
    NSUInteger idx = self.selectedId ? [self.buttons indexOfObjectIdenticalTo:[self selectedButton]] : NSNotFound;
    if (idx != NSNotFound && ![self showsButtonAtIndex:idx size:sender.selectedSegmentIndex]) {
        [self selectButton:nil];
        return;
    }
    [self updateCanvas];
    if (self.selectedId) [self.tableView reloadData]; // its width and height
    else [self.tableView reloadSections:[NSIndexSet indexSetWithIndex:0] withRowAnimation:UITableViewRowAnimationNone]; // its columns and rows
}

- (void)updateCanvas {
    if (!self.canvas) return;
    NSInteger size = self.sizeControl.selectedSegmentIndex;
    [self.canvas showSlot:[RCWidgetStore slot:self.slotDict withValues:[RCWidgetStore savedValues]] size:size selectedId:self.selectedId];

    NSInteger count = (NSInteger)self.buttons.count, shown = [RCWidgetStore shownInSlot:self.slotDict size:size];
    if (count == 0) self.captionLabel.text = @"Tap + to add a button.";
    else if (shown < count) self.captionLabel.text = [NSString stringWithFormat:@"This size shows %ld of %ld buttons.", (long)shown, (long)count];
    else if ([RCWidgetStore isManualSlot:self.slotDict size:size]) self.captionLabel.text = @"Tap a button to edit it. Hold and drag to place it.";
    else self.captionLabel.text = count == 1 ? @"Tap the button to edit it." : @"Tap a button to edit it. Hold and drag to move it.";
    [self sizeHeader];
}

// Keeps where every button is in a size. One that isn't shown gets the first place that comes free.
- (void)setCells:(NSArray<RCWidgetCellArray *> *)cells size:(NSInteger)size {
    [self.buttons enumerateObjectsUsingBlock:^(NSMutableDictionary *btn, NSUInteger i, __unused BOOL *stop) {
        NSMutableArray *places = [btn[@"places"] mutableCopy] ?: [@[@[], @[], @[]] mutableCopy];
        places[(NSUInteger)size] = cells[i];
        btn[@"places"] = places;
    }];
}

// Before a button is added or removed, so that the others stay
- (void)keepManualCells {
    for (NSInteger size = 0; size < 3; size++) {
        if ([RCWidgetStore isManualSlot:self.slotDict size:size]) [self setCells:[RCWidgetStore cellsInSlot:self.slotDict size:size] size:size];
    }
}

// The buttons keep their sizes when the positions change between manual and automatic
- (void)setSpansFromCells:(NSArray<RCWidgetCellArray *> *)cells size:(NSInteger)size {
    [self.buttons enumerateObjectsUsingBlock:^(NSMutableDictionary *btn, NSUInteger i, __unused BOOL *stop) {
        RCWidgetCell cell = RCWidgetCellFromArray(cells[i]);
        if (cell.columns) [self setSpan:@[@(cell.columns), @(cell.rows)] ofButton:btn size:size];
    }];
}

- (void)setSpan:(NSArray<NSNumber *> *)span ofButton:(NSMutableDictionary *)btn size:(NSInteger)size {
    NSMutableArray *spans = [btn[@"spans"] mutableCopy] ?: [NSMutableArray array];
    while ((NSInteger)spans.count < 3) [spans addObject:@[]];
    spans[(NSUInteger)size] = span;
    btn[@"spans"] = spans;
}

- (void)resizeCellsToSpansAtSize:(NSInteger)size {
    NSArray<RCWidgetCellArray *> *cells = [RCWidgetStore cellsInSlot:self.slotDict size:size];
    for (NSUInteger i = 0; i < self.buttons.count; i++) {
        NSArray<NSNumber *> *span = [RCWidgetStore spanOfButton:self.buttons[i] size:size];
        RCWidgetCell cell = RCWidgetCellFromArray(cells[i]);
        if (!span.count || !cell.columns || (span[0].integerValue == cell.columns && span[1].integerValue == cell.rows)) continue;
        cells = RCWidgetCellsByResizing(cells, (NSInteger)i, span[0].integerValue, span[1].integerValue,
                                        [self gridNumberForColumns:YES], [self gridNumberForColumns:NO]);
    }
    [self setCells:cells size:size];
}

- (void)positionChanged:(UISegmentedControl *)sender {
    NSInteger size = self.sizeControl.selectedSegmentIndex;
    BOOL manual = sender.selectedSegmentIndex == 1;
    if ([RCWidgetStore isManualSlot:self.slotDict size:size] == manual) return;
    // It starts as it is now, or as it was when it was last manual
    BOOL placed = NO;
    for (NSDictionary *btn in self.buttons) placed = placed || [btn[@"places"][(NSUInteger)size] count];
    if (manual && !placed) [self setCells:[RCWidgetStore cellsInSlot:self.slotDict size:size] size:size];
    if (!manual) [self setSpansFromCells:[RCWidgetStore cellsInSlot:self.slotDict size:size] size:size];
    NSMutableArray *sizes = [self.slotDict[@"manual"] mutableCopy];
    sizes[(NSUInteger)size] = @(manual);
    self.slotDict[@"manual"] = sizes;
    if (manual && placed) [self resizeCellsToSpansAtSize:size];
    [[[UISelectionFeedbackGenerator alloc] init] selectionChanged];
    [self persistSlotState];
    [self updateBarButtons];
}

// Whether every button that was shown still is, no smaller than before
static BOOL keepsButtons(NSArray<RCWidgetCellArray *> *before, NSArray<RCWidgetCellArray *> *after, NSUInteger except) {
    for (NSUInteger i = 0; i < before.count; i++) {
        RCWidgetCell was = RCWidgetCellFromArray(before[i]), is = RCWidgetCellFromArray(after[i]);
        if (i != except && was.columns && (is.columns != was.columns || is.rows != was.rows)) return NO;
    }
    return YES;
}

// A larger button never hides another one: without room for all, the widget gets one more column or row
- (void)spanChanged:(UIStepper *)stepper {
    NSInteger size = self.sizeControl.selectedSegmentIndex;
    NSUInteger idx = [self.buttons indexOfObjectIdenticalTo:[self selectedButton]];
    if (idx == NSNotFound) return;
    BOOL wide = stepper.tag, manual = [RCWidgetStore isManualSlot:self.slotDict size:size];
    NSArray<RCWidgetCellArray *> *cells = [RCWidgetStore cellsInSlot:self.slotDict size:size];
    RCWidgetCell cell = RCWidgetCellFromArray(cells[idx]);
    NSInteger number = (NSInteger)stepper.value, columns = wide ? number : cell.columns, rows = wide ? cell.rows : number;
    BOOL larger = number > (wide ? cell.columns : cell.rows);
    NSMutableDictionary *btn = self.buttons[idx];
    NSString *key = wide ? @"columns" : @"rows";
    NSArray *spansBefore = btn[@"spans"], *gridBefore = self.slotDict[key];
    if (!manual) [self setSpan:@[@(columns), @(rows)] ofButton:btn size:size];
    NSInteger most = wide ? [RCWidgetStore mostColumnsForSize:size] : [RCWidgetStore mostRowsForSize:size];
    BOOL done = NO;
    for (NSInteger grid = [self gridNumberForColumns:wide]; !done && grid <= most; grid++) {
        if (grid != [self gridNumberForColumns:wide]) [self setGridNumber:grid forColumns:wide];
        NSArray *after = manual ? RCWidgetCellsByResizing(cells, (NSInteger)idx, columns, rows, [self gridNumberForColumns:YES], [self gridNumberForColumns:NO])
                                : [RCWidgetStore cellsInSlot:self.slotDict size:size];
        RCWidgetCell now = RCWidgetCellFromArray(after[idx]);
        done = !larger || (now.columns == columns && now.rows == rows && keepsButtons(cells, after, idx));
        if (done && manual) [self setCells:after size:size];
    }
    if (!done) {
        btn[@"spans"] = spansBefore;
        self.slotDict[key] = gridBefore;
        stepper.value = wide ? cell.columns : cell.rows;
        self.captionLabel.text = @"There is no room for a larger button.";
        [self sizeHeader];
        return;
    }
    stepper.maximumValue = [self gridNumberForColumns:wide];
    UITableViewCell *row = [self.tableView cellForRowAtIndexPath:[self pathOfRow:wide ? RowWidth : RowHeight]];
    row.detailTextLabel.text = [NSString stringWithFormat:@"%ld", (long)number];
    [row setNeedsLayout];
    [self persistSlotState];
    [self updateBarButtons];
}

- (void)setGridNumber:(NSInteger)number forColumns:(BOOL)columns {
    NSString *key = columns ? @"columns" : @"rows";
    NSMutableArray *sizes = [self.slotDict[key] mutableCopy];
    sizes[(NSUInteger)self.sizeControl.selectedSegmentIndex] = @(number);
    self.slotDict[key] = sizes;
}

- (void)iconSizeChanged:(UIStepper *)stepper {
    NSMutableDictionary *btn = [self selectedButton];
    if (!btn) return;
    NSInteger scale = (NSInteger)stepper.value;
    NSMutableArray<NSNumber *> *scales = [[RCWidgetStore iconScalesOfButton:btn] mutableCopy];
    scales[(NSUInteger)self.sizeControl.selectedSegmentIndex] = @(scale);
    btn[@"iconScale"] = scales;
    UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:[self pathOfRow:RowIconSize]];
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%ld%%", (long)scale];
    [cell setNeedsLayout];
    [self persistSlotState];
}

- (void)moveButtonFrom:(NSInteger)from to:(NSInteger)to {
    if (from == to || from < 0 || to < 0 || MAX(from, to) >= (NSInteger)self.buttons.count) return;
    NSMutableDictionary *moved = self.buttons[(NSUInteger)from];
    [self.buttons removeObjectAtIndex:(NSUInteger)from];
    [self.buttons insertObject:moved atIndex:(NSUInteger)to];
    [self persistSlotState];
}

#pragma mark - Table Data Source

- (void)applyCardStyleToCell:(UITableViewCell *)cell {
    RCConfigManager *cm = [RCConfigManager sharedManager];
    cell.backgroundColor = [cm tweakColorForKey:@"blockBackground" defaultVal:0.12];
    UIView *selBg = [[UIView alloc] init];
    selBg.backgroundColor = [cm tweakColorForKey:@"selectionHighlight" defaultVal:0.15];
    cell.selectedBackgroundView = selBg;
    cell.layer.borderColor = [cm tweakColorForKey:@"borders" defaultVal:0.14].CGColor;
    cell.layer.borderWidth = 1.0;
    cell.contentView.backgroundColor = [UIColor clearColor];
    cell.layer.masksToBounds = YES;
}

// The selected button's Fit Icon to Button, at the size shown
- (BOOL)fitsIcon {
    return [[RCWidgetStore iconFitsOfButton:[self selectedButton]][(NSUInteger)self.sizeControl.selectedSegmentIndex] boolValue];
}

- (NSArray<NSArray<NSString *> *> *)rows {
    NSDictionary *btn = [self selectedButton];
    if (!btn) {
        NSArray *look = @[RowTitle, RowHeader, RowShowNames, RowStyle, RowIconPosition, RowTapEffect];
        NSArray *layout = @[RowColumns, RowRows, RowPosition];
        return [RCConfigManager supportsControlCenterButtons] ? @[layout, look, @[RowControlCenter], @[RowRemoveWidget]] : @[layout, look, @[RowRemoveWidget]];
    }
    BOOL shown = [btn[@"value"] length] > 0, hasIcon = ![btn[@"iconStyle"] isEqual:RCWidgetIconStyleNone];
    // A button without its normal icon always has its name: it would be empty
    NSArray *look = shown || !btn[@"iconStyle"] ? @[RowName, RowShowName, RowStyle, RowIconStyle] : @[RowName, RowStyle, RowIconStyle];
    if (!btn[@"iconStyle"]) look = [look arrayByAddingObject:RowIconFit]; // in the corner it stays small
    if (hasIcon && !(!btn[@"iconStyle"] && [self fitsIcon])) look = [look arrayByAddingObject:RowIconSize];
    if (hasIcon) look = [look arrayByAddingObjectsFromArray:@[RowIcon, RowColor]];
    // The size comes first, to see the widget while it changes
    NSMutableArray *behavior = [@[RowTap] mutableCopy];
    if ([self buttonHasActions:btn] || [btn[@"targetType"] isEqualToString:RCWidgetTargetTypeRoutine]) [behavior addObject:RowActions];
    [behavior insertObject:RowValue atIndex:shown ? 0 : behavior.count];
    [behavior addObject:RowHaptic];
    return @[@[RowWidth, RowHeight], behavior, look, @[RowRemove]];
}

- (NSIndexPath *)pathOfRow:(NSString *)row {
    NSArray<NSArray<NSString *> *> *rows = [self rows];
    for (NSUInteger section = 0; section < rows.count; section++) {
        NSUInteger place = [rows[section] indexOfObject:row];
        if (place != NSNotFound) return [NSIndexPath indexPathForRow:(NSInteger)place inSection:(NSInteger)section];
    }
    return [NSIndexPath indexPathForRow:NSNotFound inSection:0];
}

- (NSString *)rowAtIndexPath:(NSIndexPath *)indexPath {
    return [self rows][(NSUInteger)indexPath.section][(NSUInteger)indexPath.row];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return (NSInteger)[self rows].count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)[self rows][(NSUInteger)section].count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (section == 0) return [self layoutTitle];
    if (section == (self.selectedId ? 2 : 1)) return @"Appearance";
    return self.selectedId && section == 1 ? @"Behavior" : nil;
}

- (NSString *)layoutTitle {
    return [NSString stringWithFormat:@"%@ Layout", @[@"Small", @"Medium", @"Large"][(NSUInteger)self.sizeControl.selectedSegmentIndex]];
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (self.selectedId) {
        if (section == 1) return [[self selectedButton][@"value"] length] ? @"Values update by themselves. The Home Screen may take a moment to show a change." : nil;
        if (section != 2 || [[self selectedButton][@"iconStyle"] isEqual:RCWidgetIconStyleNone]) return nil;
        return @"The icon grows as far as its button has room. Each widget size has its own icon size.";
    }
    if (section == 2 && [RCConfigManager supportsControlCenterButtons]) {
        return [RCConfigManager controlCenterSupportInstalled]
            ? @"Shows this widget in Control Center too. Choose a size, then add it under its title in Settings > Control Center."
            : @"Shows this widget in Control Center too, which needs CCSupport. Install it from Havoc or your package manager, choose a size here, then add the widget in Settings > Control Center.";
    }
    if (section > 1) return nil;
    if (section == 0) return @"Each size has its own. Names are hidden on buttons too small for them. With Manual, buttons can go anywhere. Tap a button to change its size.";
    return @"The header applies to medium and large widgets, and the icon position to wide buttons. Neutral Slate matches the app's tiles. Badge Well sets each icon in a solid tinted circle. Plain shows icons without a background.";
}

// What a tap does while a value has nothing else to run
- (NSString *)nameOfValueTapForButton:(NSDictionary *)btn {
    return [btn[@"value"] isKindOfClass:[NSString class]] && [btn[@"value"] caseInsensitiveCompare:@"now-playing"] == NSOrderedSame ? @"Open Playing App" : @"Update Value";
}

- (BOOL)buttonHasActions:(NSDictionary *)btn {
    NSString *type = btn[@"targetType"];
    return ([type isEqualToString:RCWidgetTargetTypeWidgetButton] || [type isEqualToString:RCWidgetTargetTypeTrigger]) && [btn[@"targetRef"] length];
}

- (UITableViewCell *)cellWithText:(NSString *)text detail:(nullable NSString *)detail {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    [self applyCardStyleToCell:cell];
    cell.textLabel.text = text;
    cell.textLabel.textColor = [UIColor labelColor];
    cell.detailTextLabel.text = detail;
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    return cell;
}

// As a trigger in the list: an icon, a name, and what it is under it
- (UITableViewCell *)listCellWithText:(NSString *)text detail:(NSString *)detail icon:(nullable NSString *)icon {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    [self applyCardStyleToCell:cell];
    cell.textLabel.text = text;
    cell.textLabel.textColor = [UIColor labelColor];
    cell.detailTextLabel.text = detail;
    cell.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    UIImageSymbolConfiguration *symbol = [UIImageSymbolConfiguration configurationWithPointSize:20 weight:UIImageSymbolWeightRegular];
    UIImage *image = RCDrawnIconNamed(icon, 22) ?: [UIImage systemImageNamed:icon ?: @"" withConfiguration:symbol] ?: [UIImage systemImageNamed:@"bolt.fill" withConfiguration:symbol];
    // The same width for all, so that the names line up
    CGSize room = CGSizeMake(30, 30), size = image.size;
    CGFloat scale = MIN(1.0, MIN(room.width / size.width, room.height / size.height));
    size = CGSizeMake(size.width * scale, size.height * scale);
    UIImage *drawn = [[[UIGraphicsImageRenderer alloc] initWithSize:room] imageWithActions:^(__unused UIGraphicsImageRendererContext *context) {
        [image drawInRect:CGRectMake((room.width - size.width) / 2, (room.height - size.height) / 2, size.width, size.height)];
    }];
    cell.imageView.image = [drawn imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    cell.imageView.tintColor = [UIColor systemGrayColor];
    return cell;
}

// The names of a trigger's actions, one after the other
- (NSString *)actionsOfTrigger:(NSString *)key {
    NSArray *actions = [[RCConfigManager sharedManager] triggerDataForKey:key][@"actions"];
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (id action in [actions isKindOfClass:[NSArray class]] ? actions : @[]) [names addObject:[[RCConfigManager sharedManager] nameForCommand:action truncate:YES] ?: @""];
    return names.count ? [names componentsJoinedByString:@" > "] : @"No Actions";
}

// The kind of thing a tap runs, named as in the menu that changes it
- (NSString *)kindOfTapForButton:(NSDictionary *)btn {
    NSString *type = btn[@"targetType"], *ref = btn[@"targetRef"];
    if ([type isEqualToString:RCWidgetTargetTypeValue]) return [self nameOfValueTapForButton:btn];
    if ([type isEqualToString:RCWidgetTargetTypeAssistant]) return [ref isEqualToString:@"type"] ? kTapType : kTapTalk;
    if ([type isEqualToString:RCWidgetTargetTypeRoutine]) return kTapRoutine;
    if ([[RCConfigManager sharedManager] isWidgetAction:ref]) return kTapAction;
    return [type isEqualToString:RCWidgetTargetTypeWidgetButton] ? kTapWidgetTrigger : kTapTrigger;
}

- (UITableViewCell *)tapCellForButton:(NSDictionary *)btn {
    UITableViewCell *cell = [self cellWithText:@"When Tapped" detail:[self kindOfTapForButton:btn]];
    cell.detailTextLabel.adjustsFontSizeToFitWidth = YES;
    cell.detailTextLabel.minimumScaleFactor = 0.8;
    UIImageSymbolConfiguration *small = [UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightSemibold];
    UIImageView *arrows = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.up.chevron.down" withConfiguration:small]];
    arrows.tintColor = [UIColor tertiaryLabelColor];
    cell.accessoryView = arrows;
    return cell;
}

// The action, the trigger or the routine itself, to edit it
- (UITableViewCell *)actionCellForButton:(NSDictionary *)btn {
    NSString *ref = btn[@"targetRef"];
    RCConfigManager *cm = [RCConfigManager sharedManager];
    NSString *text, *detail, *icon;
    id own = [self ownActionOfButton:btn];
    if ([btn[@"targetType"] isEqualToString:RCWidgetTargetTypeRoutine]) {
        text = ref;
        detail = @"Routine";
        icon = @"sparkles";
    } else if (own) {
        text = [cm nameForCommand:own truncate:NO];
        detail = @"Action";
        icon = [self iconForAction:own];
    } else {
        text = [cm displayNameForTrigger:ref];
        detail = [self actionsOfTrigger:ref];
        icon = [self iconOfTrigger:ref];
    }
    UITableViewCell *cell = [self listCellWithText:text detail:detail icon:icon];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (UITableViewCell *)valueCellForButton:(NSDictionary *)btn {
    NSDictionary *value = [btn[@"value"] length] ? [RCCommandPickerViewController rowForCommand:btn[@"value"]] : nil;
    UITableViewCell *cell = [self listCellWithText:value ? value[@"title"] : @"None" detail:@"Value" icon:value ? [self iconInRow:value] : @"minus.circle"];
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (UITableViewCell *)switchCellWithText:(NSString *)text on:(BOOL)on action:(SEL)action {
    UITableViewCell *cell = [self cellWithText:text detail:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    UISwitch *toggle = [[UISwitch alloc] init];
    toggle.on = on;
    [toggle addTarget:self action:action forControlEvents:UIControlEventValueChanged];
    cell.accessoryView = toggle;
    return cell;
}

- (UITableViewCell *)fieldCellWithText:(NSString *)text value:(NSString *)value placeholder:(NSString *)placeholder {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    [self applyCardStyleToCell:cell];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    UILabel *label = [[UILabel alloc] init];
    label.text = text;
    label.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    [label setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [label setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    UITextField *field = [[UITextField alloc] init];
    field.text = value;
    field.placeholder = placeholder;
    field.font = label.font;
    field.textColor = [UIColor secondaryLabelColor];
    field.textAlignment = NSTextAlignmentRight;
    field.clearButtonMode = UITextFieldViewModeWhileEditing;
    field.autocapitalizationType = UITextAutocapitalizationTypeWords;
    field.returnKeyType = UIReturnKeyDone;
    field.accessibilityLabel = text;
    field.delegate = self;
    [field addTarget:self action:@selector(fieldChanged:) forControlEvents:UIControlEventEditingChanged];
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[label, field]];
    row.spacing = 12;
    row.translatesAutoresizingMaskIntoConstraints = NO;
    [cell.contentView addSubview:row];
    [NSLayoutConstraint activateConstraints:@[
        [row.leadingAnchor constraintEqualToAnchor:cell.contentView.layoutMarginsGuide.leadingAnchor],
        [row.trailingAnchor constraintEqualToAnchor:cell.contentView.layoutMarginsGuide.trailingAnchor],
        [row.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor],
        [row.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor],
        [row.heightAnchor constraintGreaterThanOrEqualToConstant:44],
    ]];
    return cell;
}

- (UITableViewCell *)colorCellForButton:(NSDictionary *)btn {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    [self applyCardStyleToCell:cell];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    [RCWidgetEditorViewController addColorGridToCell:cell tint:btn[@"tint"] target:self action:@selector(colorTapped:)];
    return cell;
}

// A ring of all colors around the custom one, or filled with them while a named one is chosen
+ (UIImage *)rainbowAround:(nullable UIColor *)color {
    CGFloat side = 33.0; // as the other dots
    CGPoint middle = CGPointMake(side / 2, side / 2);
    return [[[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(side, side)] imageWithActions:^(__unused UIGraphicsImageRendererContext *context) {
        for (NSInteger degree = 0; degree < 360; degree += 3) {
            UIBezierPath *wedge = [UIBezierPath bezierPath];
            [wedge moveToPoint:middle];
            [wedge addArcWithCenter:middle radius:side / 2 startAngle:degree * M_PI / 180.0 endAngle:(degree + 4) * M_PI / 180.0 clockwise:YES];
            [wedge closePath];
            [[UIColor colorWithHue:degree / 360.0 saturation:0.85 brightness:1.0 alpha:1.0] setFill];
            [wedge fill];
        }
        if (!color) return;
        [color setFill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(4.5, 4.5, side - 9.0, side - 9.0)] fill];
        CGFloat red = 0, green = 0, blue = 0;
        [color getRed:&red green:&green blue:&blue alpha:NULL];
        UIColor *ink = red * 0.299 + green * 0.587 + blue * 0.114 > 0.65 ? [UIColor blackColor] : [UIColor whiteColor];
        UIImage *mark = [[UIImage systemImageNamed:@"checkmark" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightBold]] imageWithTintColor:ink renderingMode:UIImageRenderingModeAlwaysOriginal];
        [mark drawAtPoint:CGPointMake(middle.x - mark.size.width / 2, middle.y - mark.size.height / 2)];
    }] imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
}

+ (void)addColorGridToCell:(UITableViewCell *)cell tint:(NSString *)tint target:(id)target action:(SEL)action {
    UIStackView *grid = [[UIStackView alloc] init];
    grid.axis = UILayoutConstraintAxisVertical;
    grid.spacing = 4;
    grid.translatesAutoresizingMaskIntoConstraints = NO;
    NSArray<NSString *> *tints = [RCWidgetStore availableTintNames];
    UIStackView *row = nil;
    NSUInteger places = 14; // two rows of seven, the last one empty
    for (NSUInteger i = 0; i < places; i++) {
        if (i % 7 == 0) {
            row = [[UIStackView alloc] init];
            row.distribution = UIStackViewDistributionFillEqually;
            [grid addArrangedSubview:row];
        }
        if (i > tints.count) {
            [row addArrangedSubview:[[UIView alloc] init]];
            continue;
        }
        BOOL rainbow = i == tints.count, chosen = rainbow ? [tint hasPrefix:@"#"] : [tints[i] isEqualToString:tint];
        UIButton *dot = [UIButton buttonWithType:UIButtonTypeSystem];
        if (rainbow) [dot setImage:[self rainbowAround:chosen ? [RCWidgetStore uiColorForTintName:tint] : nil] forState:UIControlStateNormal];
        else [dot setImage:[UIImage systemImageNamed:chosen ? @"checkmark.circle.fill" : @"circle.fill"
                              withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:28 weight:UIImageSymbolWeightRegular]]
             forState:UIControlStateNormal];
        if (!rainbow) dot.tintColor = [RCWidgetStore uiColorForTintName:tints[i]];
        dot.tag = (NSInteger)i;
        dot.accessibilityLabel = rainbow ? @"Custom Color" : [RCWidgetStore displayNameForTintName:tints[i]];
        if (rainbow && chosen) dot.accessibilityValue = [RCWidgetStore displayNameForTintName:tint];
        if (chosen) dot.accessibilityTraits |= UIAccessibilityTraitSelected;
        [dot.heightAnchor constraintEqualToConstant:44].active = YES;
        [dot addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
        [row addArrangedSubview:dot];
    }
    [cell.contentView addSubview:grid];
    [NSLayoutConstraint activateConstraints:@[
        [grid.leadingAnchor constraintEqualToAnchor:cell.contentView.leadingAnchor constant:8],
        [grid.trailingAnchor constraintEqualToAnchor:cell.contentView.trailingAnchor constant:-8],
        [grid.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:6],
        [grid.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-6],
    ]];
}

- (NSInteger)gridNumberForColumns:(BOOL)columns {
    NSInteger size = self.sizeControl.selectedSegmentIndex;
    return columns ? [RCWidgetStore columnsInSlot:self.slotDict size:size] : [RCWidgetStore rowsInSlot:self.slotDict size:size count:RCWidgetMaxButtons];
}

- (UITableViewCell *)stepperCellForColumns:(BOOL)columns {
    NSInteger size = self.sizeControl.selectedSegmentIndex, number = [self gridNumberForColumns:columns];
    return [self stepperCellWithText:columns ? @"Columns" : @"Rows" number:number most:columns ? [RCWidgetStore mostColumnsForSize:size] : [RCWidgetStore mostRowsForSize:size]
                                 tag:columns action:@selector(gridChanged:)];
}

// How many columns or rows the selected button covers
- (UITableViewCell *)stepperCellForWidth:(BOOL)wide {
    NSUInteger idx = [self.buttons indexOfObjectIdenticalTo:[self selectedButton]];
    RCWidgetCell cell = idx == NSNotFound ? (RCWidgetCell){0, 0, 1, 1} : RCWidgetCellFromArray([RCWidgetStore cellsInSlot:self.slotDict size:self.sizeControl.selectedSegmentIndex][idx]);
    return [self stepperCellWithText:wide ? @"Width" : @"Height" number:wide ? cell.columns : cell.rows most:[self gridNumberForColumns:wide]
                                 tag:wide action:@selector(spanChanged:)];
}

- (UITableViewCell *)stepperCellWithText:(NSString *)text number:(NSInteger)number most:(NSInteger)most tag:(NSInteger)tag action:(SEL)action {
    UITableViewCell *cell = [self cellWithText:text detail:[NSString stringWithFormat:@"%ld", (long)number]];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    UIStepper *stepper = [[UIStepper alloc] init];
    stepper.minimumValue = 1;
    stepper.maximumValue = most;
    stepper.value = number;
    stepper.tag = tag;
    stepper.accessibilityLabel = text;
    [stepper addTarget:self action:action forControlEvents:UIControlEventValueChanged];
    cell.accessoryView = stepper;
    return cell;
}

- (UITableViewCell *)choiceCellWithText:(NSString *)text choices:(NSArray<NSString *> *)choices selected:(NSInteger)selected action:(SEL)action {
    UITableViewCell *cell = [self cellWithText:text detail:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    UISegmentedControl *control = [[UISegmentedControl alloc] initWithItems:choices];
    control.selectedSegmentIndex = selected;
    for (NSUInteger i = 0; i < choices.count; i++) [control setWidth:choices.count > 2 ? 64.0 : 76.0 forSegmentAtIndex:i];
    [control sizeToFit];
    [control addTarget:self action:action forControlEvents:UIControlEventValueChanged];
    cell.accessoryView = control;
    return cell;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSString *row = [self rowAtIndexPath:indexPath];
    NSDictionary *btn = [self selectedButton];

    if (row == RowTitle) return [self fieldCellWithText:@"Title" value:[self.slotDict[@"title"] description] placeholder:[RCWidgetStore defaultTitleForSlot:self.slotNumber]];
    if (row == RowName) return [self fieldCellWithText:@"Name" value:btn[@"label"] placeholder:btn[@"label"]];
    if (row == RowHeader) return [self switchCellWithText:@"Show Header" on:[self.slotDict[@"showHeader"] boolValue] action:@selector(showHeaderChanged:)];
    if (row == RowColumns || row == RowRows) return [self stepperCellForColumns:row == RowColumns];
    if (row == RowWidth || row == RowHeight) return [self stepperCellForWidth:row == RowWidth];
    if (row == RowPosition) {
        BOOL manual = [RCWidgetStore isManualSlot:self.slotDict size:self.sizeControl.selectedSegmentIndex];
        return [self choiceCellWithText:@"Position" choices:@[@"Automatic", @"Manual"] selected:manual ? 1 : 0 action:@selector(positionChanged:)];
    }
    if (row == RowShowNames) return [self switchCellWithText:@"Show Names" on:[self.slotDict[@"showNames"] boolValue] action:@selector(showNamesChanged:)];
    if (row == RowShowName) return [self switchCellWithText:@"Show Name" on:[RCWidgetStore showsNameOfButton:btn inSlot:self.slotDict] action:@selector(showNameChanged:)];
    if (row == RowIconStyle) {
        NSInteger style = [btn[@"iconStyle"] isEqual:RCWidgetIconStyleNone] ? 2 : [btn[@"iconStyle"] isEqual:RCWidgetIconStyleCorner] ? 1 : 0;
        return [self choiceCellWithText:@"Icon Style" choices:@[@"Normal", @"Corner", @"None"] selected:style action:@selector(iconStyleChanged:)];
    }
    if (row == RowIconFit) return [self switchCellWithText:@"Fit Icon to Button" on:[self fitsIcon] action:@selector(iconFitChanged:)];
    if (row == RowIconSize) {
        NSInteger scale = [[RCWidgetStore iconScalesOfButton:btn][(NSUInteger)self.sizeControl.selectedSegmentIndex] integerValue];
        UITableViewCell *cell = [self stepperCellWithText:@"Icon Size" number:scale most:RCWidgetMostIconScale tag:0 action:@selector(iconSizeChanged:)];
        UIStepper *stepper = (UIStepper *)cell.accessoryView;
        stepper.minimumValue = RCWidgetLeastIconScale;
        stepper.stepValue = 25;
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%ld%%", (long)scale];
        return cell;
    }
    if (row == RowTapEffect) return [self switchCellWithText:@"Tap Effect" on:[self.slotDict[@"tapEffect"] boolValue] action:@selector(tapEffectChanged:)];
    if (row == RowColor) return [self colorCellForButton:btn];
    if (row == RowStyle) {
        NSUInteger style = [[RCWidgetStore availableTileStyles] indexOfObject:[RCWidgetStore tileStyleOfButton:btn inSlot:self.slotDict]];
        return [self choiceCellWithText:@"Tile Style" choices:@[@"Neutral", @"Badge", @"Plain"] selected:(NSInteger)style action:@selector(tileStyleChanged:)];
    }
    if (row == RowControlCenter) return [self controlCenterCell];
    if (row == RowIconPosition) {
        return [self choiceCellWithText:@"Icon Position" choices:@[@"Top", @"Left"] selected:[self.slotDict[@"iconLeft"] boolValue] ? 1 : 0 action:@selector(iconPositionChanged:)];
    }
    if (row == RowIcon) {
        UITableViewCell *cell = [self cellWithText:@"Icon" detail:nil];
        UIImageView *symbol = [[UIImageView alloc] initWithImage:RCDrawnIconNamed(btn[@"icon"], 17) ?: [UIImage systemImageNamed:btn[@"icon"]] ?: [UIImage systemImageNamed:@"bolt.fill"]];
        symbol.tintColor = [RCWidgetStore uiColorForTintName:btn[@"tint"]];
        symbol.contentMode = UIViewContentModeScaleAspectFit;
        symbol.frame = CGRectMake(0, 0, 26, 24);
        cell.accessoryView = symbol;
        return cell;
    }
    if (row == RowHaptic) {
        UITableViewCell *cell = [self cellWithText:@"Haptic Feedback" detail:[RCHapticPattern displayName:[self hapticPatternForButton:btn]]];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return cell;
    }
    if (row == RowValue) return [self valueCellForButton:btn];
    if (row == RowTap) return [self tapCellForButton:btn];
    if (row == RowActions) return [self actionCellForButton:btn];
    UITableViewCell *cell = [self cellWithText:row == RowRemoveWidget ? @"Remove Widget" : [btn[@"targetType"] isEqualToString:RCWidgetTargetTypeValue] ? @"Remove Value" : @"Remove Button" detail:nil];
    cell.textLabel.textColor = [UIColor systemRedColor];
    return cell;
}

#pragma mark - Table Delegate

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    NSString *row = [self rowAtIndexPath:indexPath];
    NSDictionary *btn = [self selectedButton];
    if (row == RowIcon) [self pickIcon];
    else if (row == RowHaptic) [self pickHaptic];
    else if (row == RowValue) [self pickValue];
    else if (row == RowRemove) [self confirmRemovingButton];
    else if (row == RowRemoveWidget) [self removeWidget];
    else if (row == RowTap) [self showTapMenuFrom:[tableView cellForRowAtIndexPath:indexPath]];
    else if (row == RowActions && [btn[@"targetType"] isEqualToString:RCWidgetTargetTypeRoutine]) [self pickRoutine:[self switchForButton:btn]];
    else if (row == RowActions && [[RCConfigManager sharedManager] isWidgetAction:btn[@"targetRef"]]) [self showActionMenuFrom:[tableView cellForRowAtIndexPath:indexPath]];
    else if (row == RowActions && [self buttonHasActions:btn]) {
        [self.navigationController pushViewController:[[RCActionsViewController alloc] initWithTriggerKey:btn[@"targetRef"]] animated:YES];
    }
}

#pragma mark - Name and Title

- (NSUInteger)maxLengthForField {
    return self.selectedId ? kMaxLabelLength : kMaxTitleLength;
}

- (void)textFieldDidBeginEditing:(UITextField *)field {
    self.activeField = field;
}

- (BOOL)textFieldShouldReturn:(UITextField *)field {
    [field resignFirstResponder];
    return YES;
}

// The widget follows along while typing; saved when done, as saving redraws the real widget too
- (void)fieldChanged:(UITextField *)field {
    if (field.markedTextRange) return;
    if (field.text.length > [self maxLengthForField]) field.text = [field.text substringToIndex:[field.text rangeOfComposedCharacterSequenceAtIndex:[self maxLengthForField]].location];
    [self takeTextFromField:field];
    [self updateCanvas];
}

- (void)takeTextFromField:(UITextField *)field {
    NSString *text = [field.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"";
    if (!self.selectedId) self.slotDict[@"title"] = text;
    else if (text.length) [self selectedButton][@"label"] = text;
}

- (void)textFieldDidEndEditing:(UITextField *)field {
    self.activeField = nil;
    [self takeTextFromField:field];
    NSDictionary *btn = [self selectedButton];
    if (btn) field.text = btn[@"label"];
    [self persistSlotState];
    // Its action goes by the same name in the log and on the Running screen
    if ([[RCConfigManager sharedManager] isWidgetAction:btn[@"targetRef"]]) {
        [[RCConfigManager sharedManager] setCustomName:btn[@"label"] forTrigger:btn[@"targetRef"]];
    }
}

#pragma mark - Editing Flows

- (void)showHeaderChanged:(UISwitch *)sender {
    self.slotDict[@"showHeader"] = @(sender.on);
    [self persistSlotState];
}

- (void)tapEffectChanged:(UISwitch *)sender {
    self.slotDict[@"tapEffect"] = @(sender.on);
    [self persistSlotState];
}

// The pattern a tap on the button plays: its own, or else its trigger's, or a light tap
- (NSString *)hapticPatternForButton:(NSDictionary *)btn {
    if (btn[@"haptic"]) return btn[@"haptic"];
    NSString *type = btn[@"targetType"];
    if ([type isEqualToString:RCWidgetTargetTypeAssistant]) return @"none";
    if ([type isEqualToString:RCWidgetTargetTypeRoutine]) return @"light";
    NSString *pattern = [[RCConfigManager sharedManager] hapticPatternForTrigger:btn[@"targetRef"]];
    return [pattern isEqualToString:@"none"] ? @"light" : pattern;
}

- (void)gridChanged:(UIStepper *)stepper {
    BOOL columns = stepper.tag;
    [self setGridNumber:(NSInteger)stepper.value forColumns:columns];
    UITableViewCell *cell = [self.tableView cellForRowAtIndexPath:[self pathOfRow:columns ? RowColumns : RowRows]];
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%ld", (long)stepper.value];
    [cell setNeedsLayout];
    [self persistSlotState];
    [self updateBarButtons];
}

- (void)showNamesChanged:(UISwitch *)sender {
    self.slotDict[@"showNames"] = @(sender.on);
    [self persistSlotState];
}

- (void)showNameChanged:(UISwitch *)sender {
    NSMutableDictionary *btn = [self selectedButton];
    if (!btn) return;
    // As the widget's Show Names it follows that one again
    if (sender.on == [self.slotDict[@"showNames"] boolValue]) [btn removeObjectForKey:@"hideName"];
    else btn[@"hideName"] = sender.on ? @NO : @YES;
    [self persistSlotState];
}

- (void)iconStyleChanged:(UISegmentedControl *)sender {
    NSMutableDictionary *btn = [self selectedButton];
    if (!btn) return;
    // Show Name, Fit Icon to Button, Icon Size, Icon and Color come and go with it
    [self changeRowsOfButton:^{
        if (sender.selectedSegmentIndex == 0) [btn removeObjectForKey:@"iconStyle"];
        else btn[@"iconStyle"] = sender.selectedSegmentIndex == 1 ? RCWidgetIconStyleCorner : RCWidgetIconStyleNone;
    }];
    [[[UISelectionFeedbackGenerator alloc] init] selectionChanged];
    [self persistSlotState];
}

- (void)iconFitChanged:(UISwitch *)sender {
    NSMutableDictionary *btn = [self selectedButton];
    if (!btn || [self fitsIcon] == sender.on) return;
    NSMutableArray<NSNumber *> *fits = [[RCWidgetStore iconFitsOfButton:btn] mutableCopy];
    fits[(NSUInteger)self.sizeControl.selectedSegmentIndex] = @(sender.on);
    [self changeRowsOfButton:^{ btn[@"iconFit"] = fits; }]; // Icon Size
    [self persistSlotState];
}

// Adds and removes the rows of the selected button that a change shows or hides
- (void)changeRowsOfButton:(void (^)(void))change {
    NSArray<NSArray<NSString *> *> *before = [self rows];
    change();
    NSArray<NSArray<NSString *> *> *after = [self rows];
    NSMutableArray *gone = [NSMutableArray array], *added = [NSMutableArray array];
    for (NSUInteger section = 0; section < before.count; section++) {
        [before[section] enumerateObjectsUsingBlock:^(NSString *row, NSUInteger i, __unused BOOL *stop) {
            if (![after[section] containsObject:row]) [gone addObject:[NSIndexPath indexPathForRow:(NSInteger)i inSection:(NSInteger)section]];
        }];
        [after[section] enumerateObjectsUsingBlock:^(NSString *row, NSUInteger i, __unused BOOL *stop) {
            if (![before[section] containsObject:row]) [added addObject:[NSIndexPath indexPathForRow:(NSInteger)i inSection:(NSInteger)section]];
        }];
    }
    [self.tableView performBatchUpdates:^{
        [self.tableView deleteRowsAtIndexPaths:gone withRowAnimation:UITableViewRowAnimationFade];
        [self.tableView insertRowsAtIndexPaths:added withRowAnimation:UITableViewRowAnimationFade];
    } completion:nil];
}

- (UITableViewCell *)controlCenterCell {
    UITableViewCell *cell = [self cellWithText:@"Control Center" detail:nil];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    NSArray<NSString *> *sizes = @[@"Off", @"Small", @"Medium", @"Large"];
    NSInteger current = [self.slotDict[@"controlCenter"] integerValue];
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    [button setTitle:sizes[(NSUInteger)current] forState:UIControlStateNormal];
    [button sizeToFit];
    NSMutableArray<UIAction *> *choices = [NSMutableArray array];
    __weak typeof(self) weakSelf = self;
    [sizes enumerateObjectsUsingBlock:^(NSString *name, NSUInteger i, __unused BOOL *stop) {
        UIAction *choice = [UIAction actionWithTitle:name image:nil identifier:nil handler:^(__unused UIAction *action) { [weakSelf setControlCenterSize:(NSInteger)i]; }];
        choice.state = (NSInteger)i == current ? UIMenuElementStateOn : UIMenuElementStateOff;
        [choices addObject:choice];
    }];
    button.menu = [UIMenu menuWithTitle:@"" children:choices];
    button.showsMenuAsPrimaryAction = YES;
    button.accessibilityLabel = [@"Control Center, " stringByAppendingString:sizes[(NSUInteger)current]];
    cell.accessoryView = button;
    return cell;
}

- (void)setControlCenterSize:(NSInteger)size {
    self.slotDict[@"controlCenter"] = @(size);
    [self persistSlotState];
    [self.tableView reloadRowsAtIndexPaths:@[[self pathOfRow:RowControlCenter]] withRowAnimation:UITableViewRowAnimationNone];
}

- (void)iconPositionChanged:(UISegmentedControl *)sender {
    self.slotDict[@"iconLeft"] = @(sender.selectedSegmentIndex == 1);
    [[[UISelectionFeedbackGenerator alloc] init] selectionChanged];
    [self persistSlotState];
}

- (void)tileStyleChanged:(UISegmentedControl *)sender {
    NSString *style = [RCWidgetStore availableTileStyles][(NSUInteger)sender.selectedSegmentIndex];
    NSMutableDictionary *btn = [self selectedButton];
    if (!btn) self.slotDict[@"tileStyle"] = style;
    // As the widget's it follows that one again
    else if ([style isEqualToString:[RCWidgetStore sanitizedTileStyle:self.slotDict[@"tileStyle"]]]) [btn removeObjectForKey:@"tileStyle"];
    else btn[@"tileStyle"] = style;
    [[[UISelectionFeedbackGenerator alloc] init] selectionChanged];
    [self persistSlotState];
}

- (void)editTitle {
    [self selectButton:nil];
    NSIndexPath *path = [self pathOfRow:RowTitle];
    [self.tableView scrollToRowAtIndexPath:path atScrollPosition:UITableViewScrollPositionNone animated:NO];
    [self.tableView layoutIfNeeded];
    UIStackView *row = [self.tableView cellForRowAtIndexPath:path].contentView.subviews.firstObject;
    if ([row isKindOfClass:[UIStackView class]]) [row.arrangedSubviews.lastObject becomeFirstResponder];
}

- (void)colorTapped:(UIButton *)sender {
    if (sender.tag == (NSInteger)[RCWidgetStore availableTintNames].count) {
        [self pickColorFrom:sender];
        return;
    }
    [self selectedButton][@"tint"] = [RCWidgetStore availableTintNames][(NSUInteger)sender.tag];
    [[[UISelectionFeedbackGenerator alloc] init] selectionChanged];
    [self.view endEditing:YES];
    [self persistSlotState];
    [self.tableView reloadData];
}

- (void)pickColorFrom:(UIView *)source {
    [self.view endEditing:YES];
    __weak typeof(self) weakSelf = self;
    [RCColorPicker showFrom:self source:source color:[RCWidgetStore uiColorForTintName:[self selectedButton][@"tint"]] changed:^(NSString *tint) {
        [weakSelf selectedButton][@"tint"] = tint;
        [weakSelf updateCanvas];
    } settled:^{
        [weakSelf persistSlotState];
        [weakSelf.tableView reloadData];
    }];
}

- (void)pickIcon {
    NSDictionary *btn = [self selectedButton];
    RCSymbolPickerViewController *picker = [[RCSymbolPickerViewController alloc] initWithSelectedSymbol:btn[@"icon"] allowsNone:NO];
    picker.listsTriggerIcons = YES;
    if ([btn[@"targetType"] isEqualToString:RCWidgetTargetTypeTrigger]) picker.suggestedIcon = RCDrawnIconNameForTrigger(btn[@"targetRef"]);
    __weak typeof(self) weakSelf = self;
    picker.onPick = ^(NSString *name) {
        [weakSelf selectedButton][@"icon"] = name.length ? name : @"bolt.fill";
        [weakSelf persistSlotState];
    };
    [self.navigationController pushViewController:picker animated:YES];
}

- (void)pickHaptic {
    RCHapticPatternViewController *picker = [[RCHapticPatternViewController alloc] initWithPattern:[self hapticPatternForButton:[self selectedButton]] allowsNone:YES];
    __weak typeof(self) weakSelf = self;
    picker.onPick = ^(NSString *pattern) {
        [weakSelf selectedButton][@"haptic"] = pattern;
        [weakSelf persistSlotState];
    };
    [self.navigationController pushViewController:picker animated:YES];
}

+ (void)confirmRemovingSlot:(NSInteger)slot from:(UIViewController *)presenter completion:(void (^)(BOOL))completion {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Remove Widget?" message:@"It's also removed from the Home Screen. Its buttons are removed too. Their triggers stay." preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:^(__unused UIAlertAction *a) { completion(NO); }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Remove" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *a) {
        NSMutableDictionary *widgets = [RCWidgetStore normalizedWidgetsConfig:[RCConfigManager sharedManager].widgetsConfig];
        [RCWidgetStore removeSlot:slot fromWidgets:widgets];
        [RCConfigManager sharedManager].widgetsConfig = widgets;
        [[RCConfigManager sharedManager] removeUnusedWidgetActions];
        [RCWidgetStore removePlacedWidgetsForSlot:slot];
        completion(YES);
    }]];
    [presenter presentViewController:alert animated:YES completion:nil];
}

- (void)removeWidget {
    [self.view endEditing:YES];
    __weak typeof(self) weakSelf = self;
    [RCWidgetEditorViewController confirmRemovingSlot:self.slotNumber from:self completion:^(BOOL removed) {
        if (removed) [weakSelf.navigationController popViewControllerAnimated:YES];
    }];
}

// The message says what happens to what it runs: its own action goes with it, a trigger doesn't
- (void)confirmRemovingButton {
    [self.view endEditing:YES];
    NSDictionary *btn = [self selectedButton];
    if (!btn) return;
    NSString *title = [btn[@"targetType"] isEqualToString:RCWidgetTargetTypeValue] ? @"Remove Value?" : @"Remove Button?";
    NSString *message = [self ownActionOfButton:btn] ? @"Its action is removed too." : [self buttonHasActions:btn] ? @"Its trigger stays." : nil;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    __weak typeof(self) weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Remove" style:UIAlertActionStyleDestructive handler:^(__unused UIAlertAction *a) {
        [weakSelf removeSelectedButton];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)removeSelectedButton {
    NSMutableDictionary *btn = [self selectedButton];
    if (!btn) return;
    [self keepManualCells];
    [self.buttons removeObjectIdenticalTo:btn];
    [self persistSlotState];
    [[RCConfigManager sharedManager] removeUnusedWidgetActions];
    [self selectButton:nil];
}

- (void)showAddButtonMenuFrom:(id)source {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Add Button" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    RCWidgetTargetPicked picked = ^(NSString *label, NSString *icon, NSString *tint, NSString *type, NSString *ref) {
        [weakSelf appendButtonWithLabel:label icon:icon tint:tint targetType:type targetRef:ref];
    };
    [self addTriggersToSheet:sheet from:nil picked:picked];
    [sheet addAction:[UIAlertAction actionWithTitle:kTapAction style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        [weakSelf pickNewAction:picked];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Value" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        [weakSelf addValue];
    }]];
    [self addTargetsToSheet:sheet from:nil picked:picked];
    [self configurePopover:sheet from:source];
    [self presentViewController:sheet animated:YES completion:nil];
}

// The button's own action: its settings, or another one
- (void)showActionMenuFrom:(id)source {
    id action = [self ownActionOfButton:[self selectedButton]];
    if (![self canEditAction:action]) {
        [self pickOtherAction];
        return;
    }
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:[[RCConfigManager sharedManager] nameForCommand:action truncate:YES] message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    [sheet addAction:[UIAlertAction actionWithTitle:@"Edit Action" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        [weakSelf editOwnAction];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Change Action" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) {
        [weakSelf pickOtherAction];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self configurePopover:sheet from:source];
    [self presentViewController:sheet animated:YES completion:nil];
}

// All have an editor but those that close the app in front
- (BOOL)canEditAction:(id)action {
    NSString *command = [action isKindOfClass:[NSDictionary class]] ? action[@"command"] : action;
    if (![command isKindOfClass:[NSString class]]) return action != nil;
    return ![@[@"kill current", @"kill front", @"kill foreground", @"kill current app", @"kill front app"] containsObject:command.lowercaseString];
}

// Everything a tap can run, with a tick at what it runs now. Choosing that one again picks another of its kind.
- (void)showTapMenuFrom:(id)source {
    NSDictionary *btn = [self selectedButton];
    if (!btn) return;
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"When Tapped" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    __weak typeof(self) weakSelf = self;
    RCWidgetTargetPicked picked = [self switchForButton:btn];
    if ([btn[@"value"] length]) {
        [self addChoice:[self nameOfValueTapForButton:btn] toSheet:sheet from:btn handler:^{
            picked(nil, nil, nil, RCWidgetTargetTypeValue, @"value");
        }];
    }
    [self addTriggersToSheet:sheet from:btn picked:picked];
    BOOL ownAction = [[RCConfigManager sharedManager] isWidgetAction:btn[@"targetRef"]];
    [self addChoice:kTapAction toSheet:sheet from:btn handler:^{
        if (ownAction) [weakSelf pickOtherAction];
        else [weakSelf pickNewAction:picked];
    }];
    [self addTargetsToSheet:sheet from:btn picked:picked];
    [self configurePopover:sheet from:source];
    [self presentViewController:sheet animated:YES completion:nil];
}

// With a tick at the one the button has
- (void)addChoice:(NSString *)title toSheet:(UIAlertController *)sheet from:(nullable NSDictionary *)btn handler:(void (^)(void))handler {
    UIAlertAction *choice = [UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *a) { handler(); }];
    if (btn && [title isEqualToString:[self kindOfTapForButton:btn]]) {
        @try { [choice setValue:@YES forKey:@"checked"]; } @catch (__unused NSException *e) {}
    }
    [sheet addAction:choice];
}

// The button stays and runs something else. Its name and icon follow, unless they were changed or it shows a value.
- (RCWidgetTargetPicked)switchForButton:(NSDictionary *)btn {
    __weak typeof(self) weakSelf = self;
    NSString *buttonId = btn[@"id"];
    return ^(NSString *label, NSString *icon, __unused NSString *tint, NSString *type, NSString *ref) {
        [weakSelf setTargetType:type targetRef:ref label:label icon:icon ofButton:buttonId];
    };
}

// The name and the icon a button gets from what it runs: @[name, icon]
- (nullable NSArray<NSString *> *)lookFromTargetOfButton:(NSDictionary *)btn {
    NSString *kind = [self kindOfTapForButton:btn], *ref = btn[@"targetRef"];
    if (kind == kTapTalk) return @[@"Talk", @"mic.fill"];
    if (kind == kTapType) return @[@"Type", @"keyboard"];
    if (kind == kTapRoutine) return @[[ref capitalizedString], @"sparkles"];
    id own = [self ownActionOfButton:btn];
    if (own) return @[[self labelForAction:own], [self iconForAction:own]];
    return [self buttonHasActions:btn] ? @[[[RCConfigManager sharedManager] displayNameForTrigger:ref] ?: @"", [self iconOfTrigger:ref]] : nil;
}

- (void)setTargetType:(NSString *)type targetRef:(NSString *)ref label:(nullable NSString *)label icon:(nullable NSString *)icon ofButton:(NSString *)buttonId {
    for (NSMutableDictionary *btn in self.buttons) {
        if (![btn[@"id"] isEqualToString:buttonId]) continue;
        NSArray<NSString *> *look = [btn[@"value"] length] ? nil : [self lookFromTargetOfButton:btn];
        if (look && label.length && [btn[@"label"] isEqualToString:[self shortLabel:look[0]]]) btn[@"label"] = [self shortLabel:label];
        if (look && icon.length && [btn[@"icon"] isEqualToString:look[1]]) btn[@"icon"] = icon;
        btn[@"targetType"] = type;
        btn[@"targetRef"] = ref;
    }
    [self persistSlotState];
    [[RCConfigManager sharedManager] removeUnusedWidgetActions]; // the one it had
    [self.tableView reloadData];
}

// A new trigger with a list of actions of its own, or one there already is. For a button that changes to a new
// one, it starts with the button's name, icon and color, and with its action.
- (void)addTriggersToSheet:(UIAlertController *)sheet from:(nullable NSDictionary *)btn picked:(RCWidgetTargetPicked)picked {
    __weak typeof(self) weakSelf = self;
    id own = btn ? [self ownActionOfButton:btn] : nil;
    NSString *buttonId = [btn[@"value"] length] ? nil : btn[@"id"]; // a value keeps its own look
    [self addChoice:kTapWidgetTrigger toSheet:sheet from:btn handler:^{
        RCWidgetButtonTriggerViewController *vc = [[RCWidgetButtonTriggerViewController alloc] initWithTriggerKey:nil];
        if (buttonId) [vc startWithName:btn[@"label"] icon:btn[@"icon"] tint:btn[@"tint"]];
        vc.onCreated = ^(NSString *triggerKey, NSString *name, NSString *icon, NSString *tint) {
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            [strongSelf loadSlotState];
            for (NSMutableDictionary *button in strongSelf.buttons) {
                if (![button[@"id"] isEqualToString:buttonId]) continue;
                button[@"label"] = [strongSelf shortLabel:name];
                button[@"icon"] = icon;
                button[@"tint"] = tint;
            }
            if (own) [[RCConfigManager sharedManager] setActions:@[own] forTrigger:triggerKey];
            picked(name, icon, tint, RCWidgetTargetTypeWidgetButton, triggerKey);
            RCActionsViewController *actionsVC = [[RCActionsViewController alloc] initWithTriggerKey:triggerKey];
            NSMutableArray *vcs = [strongSelf.navigationController.viewControllers mutableCopy];
            [vcs removeLastObject];
            [vcs addObject:actionsVC];
            [strongSelf.navigationController setViewControllers:vcs animated:YES];
        };
        [weakSelf.navigationController pushViewController:vc animated:YES];
    }];
    [self addChoice:kTapTrigger toSheet:sheet from:btn handler:^{
        [weakSelf pickExistingTrigger:picked];
    }];
}

// What else a tap can run, for a new button and for one there already is
- (void)addTargetsToSheet:(UIAlertController *)sheet from:(nullable NSDictionary *)btn picked:(RCWidgetTargetPicked)picked {
    __weak typeof(self) weakSelf = self;
    [self addChoice:kTapRoutine toSheet:sheet from:btn handler:^{
        if ([RCConfigManager sharedManager].assistantRoutines.count) {
            [weakSelf pickRoutine:picked];
            return;
        }
        UIAlertController *none = [UIAlertController alertControllerWithTitle:@"No Routines" message:@"Add routines in Settings > RC Assistant first." preferredStyle:UIAlertControllerStyleAlert];
        [none addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [weakSelf presentViewController:none animated:YES completion:nil];
    }];
    [self addChoice:kTapTalk toSheet:sheet from:btn handler:^{
        picked(@"Talk", @"mic.fill", @"blue", RCWidgetTargetTypeAssistant, @"talk");
    }];
    [self addChoice:kTapType toSheet:sheet from:btn handler:^{
        picked(@"Type", @"keyboard", @"indigo", RCWidgetTargetTypeAssistant, @"type");
    }];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
}

- (void)addValue {
    RCCommandPickerViewController *picker = [[RCCommandPickerViewController alloc] initWithSelectedCommand:@""];
    picker.forWidget = YES;
    __weak typeof(self) weakSelf = self;
    picker.onPick = ^(NSString *command, __unused BOOL number) {
        NSDictionary *row = [RCCommandPickerViewController rowForCommand:command];
        BOOL custom = [row[@"title"] isEqualToString:command];
        [weakSelf appendButtonWithLabel:custom ? @"Value" : row[@"title"] icon:[weakSelf iconInRow:row] tint:nil targetType:RCWidgetTargetTypeValue targetRef:@"value" value:command];
    };
    [self.navigationController pushViewController:picker animated:YES];
}

- (NSString *)iconInRow:(NSDictionary *)row {
    return [UIImage systemImageNamed:row[@"icon"]] ? row[@"icon"] : row[@"fallbackIcon"] ?: @"terminal";
}

// The name and the icon follow the value, if they are its own
- (void)pickValue {
    NSDictionary *btn = [self selectedButton];
    BOOL alone = [btn[@"targetType"] isEqualToString:RCWidgetTargetTypeValue];
    RCCommandPickerViewController *picker = [[RCCommandPickerViewController alloc] initWithSelectedCommand:btn[@"value"]];
    picker.forWidget = YES;
    picker.allowsNone = !alone;
    __weak typeof(self) weakSelf = self;
    picker.onPick = ^(NSString *command, __unused BOOL number) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        NSMutableDictionary *button = [strongSelf selectedButton];
        if (!button) return;
        if ([button[@"value"] length] && command.length) {
            NSDictionary *former = [RCCommandPickerViewController rowForCommand:button[@"value"]], *row = [RCCommandPickerViewController rowForCommand:command];
            if ([button[@"label"] isEqualToString:former[@"title"]]) button[@"label"] = [row[@"title"] isEqualToString:command] ? @"Value" : row[@"title"];
            if ([button[@"icon"] isEqualToString:[strongSelf iconInRow:former]]) button[@"icon"] = [strongSelf iconInRow:row];
        }
        button[@"value"] = command.length ? command : nil;
        [strongSelf persistSlotState];
        [strongSelf.tableView reloadData];
    };
    [self.navigationController pushViewController:picker animated:YES];
}

// The list of actions belongs to the screen of a trigger's actions, so one of those runs it out of
// sight, on a trigger that's only there meanwhile. With a former action, its editor opens instead of the list,
// and picked is called only if it changed.
- (void)pickAction:(void (^)(id action))picked {
    [self openPickerForAction:nil picked:picked];
}

- (void)openPickerForAction:(nullable id)former picked:(void (^)(id action))picked {
    if (self.picking) return;
    [self.view endEditing:YES];
    [[RCConfigManager sharedManager] removeUnusedWidgetActions]; // one left by closing the app while picking
    NSString *key = [RCWidgetButtonTriggerViewController nextTriggerKey];
    [[RCConfigManager sharedManager] updateTrigger:key withData:@{ @"enabled": @NO, @"actions": former ? @[former] : @[], @"widgetAction": @YES }];
    RCActionsViewController *screen = [[RCActionsViewController alloc] initWithTriggerKey:key];
    screen.picksSingleAction = YES;
    screen.editsSingleAction = former != nil;
    self.picking = screen;
    [self addChildViewController:screen];
    screen.view.frame = self.view.bounds;
    screen.view.hidden = YES;
    [self.view addSubview:screen.view];
    [screen didMoveToParentViewController:self];
    [self waitForPick:picked former:former closedFor:0];
}

// Some actions close the list before they ask for more, so without one yet it waits a little
- (void)waitForPick:(void (^)(id action))picked former:(nullable id)former closedFor:(NSInteger)closedFor {
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) self = weakSelf;
        RCActionsViewController *screen = self.picking;
        if (!screen) return;
        NSArray *actions = [[RCConfigManager sharedManager] triggerDataForKey:screen.triggerKey][@"actions"];
        id action = [actions isKindOfClass:[NSArray class]] ? actions.firstObject : nil;
        if (former && [action isEqual:former]) action = nil;
        if (screen.isPicking || (!action && closedFor < 8)) {
            [self waitForPick:picked former:former closedFor:screen.isPicking ? 0 : closedFor + 1];
            return;
        }
        [screen willMoveToParentViewController:nil];
        [screen.view removeFromSuperview];
        [screen removeFromParentViewController];
        self.picking = nil;
        [[RCConfigManager sharedManager] removeTrigger:screen.triggerKey];
        if (action) picked(action);
    });
}

- (NSString *)labelForAction:(id)action {
    NSString *name = [[[RCConfigManager sharedManager] nameForCommand:action truncate:NO] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return [self shortLabel:name];
}

- (NSString *)shortLabel:(NSString *)name {
    return name.length > kMaxLabelLength ? [name substringToIndex:[name rangeOfComposedCharacterSequenceAtIndex:kMaxLabelLength].location] : name;
}

- (NSString *)iconForAction:(id)action {
    NSString *icon = [[RCConfigManager sharedManager] iconForCommand:action];
    return icon.length && [UIImage systemImageNamed:icon] ? icon : @"bolt.fill";
}

// An action of the button's own, without a trigger in the list for it
- (void)pickNewAction:(RCWidgetTargetPicked)picked {
    __weak typeof(self) weakSelf = self;
    [self pickAction:^(id action) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        NSString *key = [RCWidgetButtonTriggerViewController nextTriggerKey];
        [[RCConfigManager sharedManager] updateTrigger:key withData:@{ @"enabled": @YES, @"actions": @[action], @"widgetAction": @YES }];
        picked([strongSelf labelForAction:action], [strongSelf iconForAction:action], nil, RCWidgetTargetTypeWidgetButton, key);
        [[RCConfigManager sharedManager] setCustomName:[strongSelf selectedButton][@"label"] forTrigger:key];
    }];
}

- (void)pickOtherAction {
    [self replaceOwnActionFrom:nil];
}

- (void)editOwnAction {
    id action = [self ownActionOfButton:[self selectedButton]];
    if (action) [self replaceOwnActionFrom:action];
}

- (void)replaceOwnActionFrom:(nullable id)former {
    __weak typeof(self) weakSelf = self;
    [self openPickerForAction:former picked:^(id action) {
        NSMutableDictionary *button = [weakSelf selectedButton];
        if (button) [weakSelf replaceActionOfButton:button with:action];
    }];
}

// The name and the icon follow the action, unless they were changed
- (void)replaceActionOfButton:(NSMutableDictionary *)btn with:(id)action {
    RCConfigManager *cm = [RCConfigManager sharedManager];
    NSString *key = btn[@"targetRef"];
    id former = [self ownActionOfButton:btn];
    if (!former || [btn[@"label"] isEqualToString:[self labelForAction:former]]) btn[@"label"] = [self labelForAction:action];
    if (!former || [btn[@"icon"] isEqualToString:[self iconForAction:former]]) btn[@"icon"] = [self iconForAction:action];
    [cm setActions:@[action] forTrigger:key];
    [cm setCustomName:btn[@"label"] forTrigger:key];
    [self persistSlotState];
    [self.tableView reloadData];
}

- (nullable id)ownActionOfButton:(NSDictionary *)btn {
    if (![[RCConfigManager sharedManager] isWidgetAction:btn[@"targetRef"]]) return nil;
    NSArray *actions = [[RCConfigManager sharedManager] triggerDataForKey:btn[@"targetRef"]][@"actions"];
    return [actions isKindOfClass:[NSArray class]] ? actions.firstObject : nil;
}

- (void)appendButtonWithLabel:(NSString *)label icon:(NSString *)icon tint:(NSString *)tint targetType:(NSString *)targetType targetRef:(NSString *)targetRef {
    [self appendButtonWithLabel:label icon:icon tint:tint targetType:targetType targetRef:targetRef value:nil];
}

- (void)appendButtonWithLabel:(NSString *)label icon:(NSString *)icon tint:(NSString *)tint targetType:(NSString *)targetType targetRef:(NSString *)targetRef value:(nullable NSString *)value {
    NSMutableDictionary *btn = [@{
        @"id": [RCWidgetStore newButtonId],
        @"label": label.length ? label : @"Action",
        @"icon": icon.length ? icon : @"bolt.fill",
        @"tint": tint.length ? tint : @"blue",
        @"targetType": targetType,
        @"targetRef": targetRef,
    } mutableCopy];
    btn[@"value"] = value;
    [self.view endEditing:YES];
    [self keepManualCells];
    [self.buttons addObject:btn];
    if (self.addPlace && [RCWidgetStore isManualSlot:self.slotDict size:self.addSize]) {
        NSMutableArray *places = [@[@[], @[], @[]] mutableCopy];
        places[(NSUInteger)self.addSize] = self.addPlace;
        btn[@"places"] = places;
    }
    self.addPlace = nil;
    [self persistSlotState];
    [self selectButton:btn[@"id"]];
}

- (void)pickExistingTrigger:(RCWidgetTargetPicked)picked {
    RCTriggerPickerViewController *picker = [[RCTriggerPickerViewController alloc] initWithTitle:@"Existing Trigger" excludingTrigger:nil];
    picker.excludedPrefixes = @[@"rule_", @"watch_"]; // a widget button can't run these
    __weak typeof(self) weakSelf = self;
    __weak RCTriggerPickerViewController *weakPicker = picker;
    picker.onSelected = ^(NSString *key) {
        // Closed by the screen that opened it, as for Stop Trigger: while searching, the picker itself
        // is presenting the search field
        UIViewController *opener = weakPicker.navigationController.presentingViewController;
        [opener dismissViewControllerAnimated:YES completion:^{ [weakSelf useTrigger:key picked:picked]; }];
    };
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:picker];
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)useTrigger:(NSString *)key picked:(RCWidgetTargetPicked)picked {
    RCConfigManager *cm = [RCConfigManager sharedManager];
    NSDictionary *data = [cm triggerDataForKey:key];
    NSString *tint = [data[@"tint"] isKindOfClass:[NSString class]] ? data[@"tint"] : nil;
    NSString *type = [key hasPrefix:RCWidgetButtonKeyPrefix] ? RCWidgetTargetTypeWidgetButton : RCWidgetTargetTypeTrigger;
    picked([cm displayNameForTrigger:key], [self iconOfTrigger:key], tint, type, key);
}

// The one it has in the list, unless it has one of its own
- (NSString *)iconOfTrigger:(NSString *)key {
    NSString *icon = [[RCConfigManager sharedManager] triggerDataForKey:key][@"icon"];
    if ([icon isKindOfClass:[NSString class]] && icon.length) return icon;
    return RCDrawnIconNameForTrigger(key) ?: [RCTriggersViewController iconNameForTrigger:key] ?: @"bolt.fill";
}

- (void)pickRoutine:(RCWidgetTargetPicked)picked {
    RCRoutinePickerViewController *picker = [[RCRoutinePickerViewController alloc] initWithTitle:@"Saved Assistant Routine"];
    __weak RCRoutinePickerViewController *weakPicker = picker;
    picker.onSelected = ^(NSString *phrase) {
        // Closed by the screen that opened it, as in pickExistingTrigger
        UIViewController *opener = weakPicker.navigationController.presentingViewController;
        [opener dismissViewControllerAnimated:YES completion:^{
            picked([phrase capitalizedString], @"sparkles", @"purple", RCWidgetTargetTypeRoutine, phrase);
        }];
    };
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:picker];
    [self presentViewController:nav animated:YES completion:nil];
}

// source: the view or bar button the menu belongs to, for iPad
- (void)configurePopover:(UIAlertController *)sheet from:(id)source {
    UIPopoverPresentationController *pop = sheet.popoverPresentationController;
    if (!pop) return;
    if ([source isKindOfClass:[UIBarButtonItem class]]) {
        pop.barButtonItem = source;
        return;
    }
    UIView *view = [source window] ? source : self.view;
    pop.sourceView = view;
    pop.sourceRect = view.bounds;
}

@end
