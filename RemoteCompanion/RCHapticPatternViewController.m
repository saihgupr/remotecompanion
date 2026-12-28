#import "RCHapticPatternViewController.h"
#import "RCHapticPattern.h"
#import "RCConfigManager.h"
#import <QuartzCore/QuartzCore.h>

// A touch after this long without one starts a new recording
static const NSTimeInterval RCHapticRecordingPause = 2.0;

static UIColor *RCHapticBackground(void) {
    RCConfigManager *cm = [RCConfigManager sharedManager];
    return [cm tweakColorForKey:@"settingsBackground" defaultVal:[cm tweakValueForKey:@"mainBackground" defaultVal:0.09]];
}

#pragma mark - Timeline

// The steps of a pattern left to right: dots for taps, bars for holds
@interface RCHapticTimelineView : UIView
@property (nonatomic, copy) NSString *pattern;
@end

@implementation RCHapticTimelineView

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor clearColor];
        self.contentMode = UIViewContentModeRedraw;
    }
    return self;
}

- (void)setPattern:(NSString *)pattern {
    _pattern = [pattern copy];
    [self setNeedsDisplay];
}

- (void)drawRect:(CGRect)rect {
    NSArray<NSDictionary *> *steps = [RCHapticPattern stepsForPattern:self.pattern];
    if (!steps.count) return;
    NSDictionary *last = steps.lastObject;
    // Short patterns keep their proportions instead of filling the width
    double length = MAX([last[@"start"] doubleValue] + [last[@"length"] doubleValue], 1.5);
    CGFloat dot = 10, width = self.bounds.size.width - dot;
    [[UIColor systemBlueColor] setFill];
    for (NSDictionary *step in steps) {
        CGFloat x = width * [step[@"start"] doubleValue] / length;
        CGFloat w = dot + width * [step[@"length"] doubleValue] / length;
        CGRect mark = CGRectMake(x, CGRectGetMidY(self.bounds) - dot / 2, w, dot);
        [[UIBezierPath bezierPathWithRoundedRect:mark cornerRadius:dot / 2] fill];
    }
}

@end

#pragma mark - Recorder

@interface RCHapticRecorderViewController : UIViewController
@property (nonatomic, copy) NSString *pattern;
@property (nonatomic, copy) void (^onSave)(NSString *pattern);
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *touches;
@property (nonatomic, assign) CFTimeInterval firstTouch;
@property (nonatomic, assign) CFTimeInterval touchStart;
@property (nonatomic, assign) CFTimeInterval lastTouchEnd;
@property (nonatomic, strong) UIControl *pad;
@property (nonatomic, strong) RCHapticTimelineView *timeline;
@property (nonatomic, strong) UILabel *detail;
@property (nonatomic, strong) UIButton *playButton;
@end

@implementation RCHapticRecorderViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Record Pattern";
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    self.view.backgroundColor = RCHapticBackground();
    self.touches = [NSMutableArray array];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemSave target:self action:@selector(saveTapped)];

    UIColor *block = [[RCConfigManager sharedManager] tweakColorForKey:@"blockBackground" defaultVal:0.12];
    self.pad = [[UIControl alloc] init];
    self.pad.translatesAutoresizingMaskIntoConstraints = NO;
    self.pad.backgroundColor = block;
    self.pad.layer.cornerRadius = 20;
    self.pad.layer.cornerCurve = kCACornerCurveContinuous;
    self.pad.isAccessibilityElement = YES;
    self.pad.accessibilityLabel = @"Pattern";
    self.pad.accessibilityHint = @"Tap a rhythm";
    self.pad.accessibilityTraits = UIAccessibilityTraitAllowsDirectInteraction;
    [self.pad addTarget:self action:@selector(touchBegan) forControlEvents:UIControlEventTouchDown];
    [self.pad addTarget:self action:@selector(touchEnded) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];

    UILabel *hint = [[UILabel alloc] init];
    hint.translatesAutoresizingMaskIntoConstraints = NO;
    hint.text = @"Tap a rhythm here.\nHold for a longer vibration.";
    hint.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    hint.textColor = [UIColor secondaryLabelColor];
    hint.textAlignment = NSTextAlignmentCenter;
    hint.numberOfLines = 0;
    [self.pad addSubview:hint];

    self.timeline = [[RCHapticTimelineView alloc] init];
    self.timeline.translatesAutoresizingMaskIntoConstraints = NO;
    self.detail = [[UILabel alloc] init];
    self.detail.translatesAutoresizingMaskIntoConstraints = NO;
    self.detail.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
    self.detail.textColor = [UIColor secondaryLabelColor];
    self.detail.textAlignment = NSTextAlignmentCenter;

    self.playButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.playButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self.playButton setTitle:@"Play" forState:UIControlStateNormal];
    self.playButton.titleLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    [self.playButton addTarget:self action:@selector(playTapped) forControlEvents:UIControlEventTouchUpInside];

    for (UIView *view in @[self.pad, self.timeline, self.detail, self.playButton]) [self.view addSubview:view];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [self.pad.topAnchor constraintEqualToAnchor:safe.topAnchor constant:16],
        [self.pad.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:20],
        [self.pad.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-20],
        [self.timeline.topAnchor constraintEqualToAnchor:self.pad.bottomAnchor constant:20],
        [self.timeline.leadingAnchor constraintEqualToAnchor:self.pad.leadingAnchor],
        [self.timeline.trailingAnchor constraintEqualToAnchor:self.pad.trailingAnchor],
        [self.timeline.heightAnchor constraintEqualToConstant:24],
        [self.detail.topAnchor constraintEqualToAnchor:self.timeline.bottomAnchor constant:8],
        [self.detail.leadingAnchor constraintEqualToAnchor:self.pad.leadingAnchor],
        [self.detail.trailingAnchor constraintEqualToAnchor:self.pad.trailingAnchor],
        [self.playButton.topAnchor constraintEqualToAnchor:self.detail.bottomAnchor constant:12],
        [self.playButton.centerXAnchor constraintEqualToAnchor:safe.centerXAnchor],
        [self.playButton.widthAnchor constraintGreaterThanOrEqualToConstant:120],
        [self.playButton.heightAnchor constraintEqualToConstant:44],
        [self.playButton.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-16],
        [hint.centerXAnchor constraintEqualToAnchor:self.pad.centerXAnchor],
        [hint.centerYAnchor constraintEqualToAnchor:self.pad.centerYAnchor],
        [hint.leadingAnchor constraintGreaterThanOrEqualToAnchor:self.pad.leadingAnchor constant:16],
    ]];
    [self showPattern];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [RCHapticPattern stop];
}

- (void)showPattern {
    self.timeline.pattern = self.pattern;
    self.detail.text = [RCHapticPattern detailText:self.pattern] ?: @" ";
    self.playButton.enabled = self.pattern != nil;
    self.navigationItem.rightBarButtonItem.enabled = self.pattern != nil;
}

- (void)touchBegan {
    CFTimeInterval now = CACurrentMediaTime();
    if (self.touches.count && now - self.lastTouchEnd > RCHapticRecordingPause) [self.touches removeAllObjects];
    if (!self.touches.count) self.firstTouch = now;
    self.touchStart = now;
    [RCHapticPattern play:@"medium"];
    self.pad.alpha = 0.6;
}

- (void)touchEnded {
    if (self.touchStart <= 0) return;
    CFTimeInterval now = CACurrentMediaTime();
    [self.touches addObject:@{ @"start": @(self.touchStart - self.firstTouch), @"length": @(now - self.touchStart) }];
    self.touchStart = 0;
    self.lastTouchEnd = now;
    [UIView animateWithDuration:0.15 delay:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{ self.pad.alpha = 1; } completion:nil];
    self.pattern = [RCHapticPattern patternFromTouches:self.touches];
    [self showPattern];
}

- (void)playTapped {
    [self.touches removeAllObjects]; // the next touch records a new one
    [RCHapticPattern play:self.pattern];
}

- (void)saveTapped {
    if (!self.pattern) return;
    if (self.onSave) self.onSave(self.pattern);
    [self.navigationController popViewControllerAnimated:YES];
}

@end

#pragma mark - Pattern list

@interface RCHapticPatternViewController ()
@property (nonatomic, copy) NSArray<NSString *> *patterns;
@property (nonatomic, copy) NSString *pattern;
@property (nonatomic, copy) NSString *custom;
@end

@implementation RCHapticPatternViewController

- (instancetype)initWithPattern:(NSString *)pattern allowsNone:(BOOL)allowsNone {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _patterns = allowsNone ? [@[@"none"] arrayByAddingObjectsFromArray:[RCHapticPattern names]] : [RCHapticPattern names];
        _pattern = [RCHapticPattern normalized:pattern] ?: @"medium";
        if ([_pattern hasPrefix:@"pattern "]) _custom = _pattern;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Haptic Feedback";
    self.navigationItem.largeTitleDisplayMode = UINavigationItemLargeTitleDisplayModeNever;
    if (self.savesWithButton) {
        self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(close)];
        self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemSave target:self action:@selector(saveTapped)];
    }
    self.tableView.backgroundColor = RCHapticBackground();
    self.tableView.separatorColor = [[RCConfigManager sharedManager] tweakColorForKey:@"separators" defaultVal:0.30];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [RCHapticPattern stop];
}

- (void)close {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)saveTapped {
    if (self.onPick) self.onPick(self.pattern);
    [self close];
}

- (void)choose:(NSString *)pattern {
    self.pattern = pattern;
    [self.tableView reloadData];
    if (!self.savesWithButton && self.onPick) self.onPick(pattern);
}

- (void)record {
    RCHapticRecorderViewController *recorder = [[RCHapticRecorderViewController alloc] init];
    recorder.pattern = self.custom;
    __weak typeof(self) weakSelf = self;
    recorder.onSave = ^(NSString *pattern) {
        weakSelf.custom = pattern;
        [weakSelf choose:pattern];
    };
    [self.navigationController pushViewController:recorder animated:YES];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 2;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? (NSInteger)self.patterns.count : (self.custom ? 2 : 1);
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 0 ? @"Patterns" : @"Custom";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    RCConfigManager *cm = [RCConfigManager sharedManager];
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:nil];
    cell.backgroundColor = [cm tweakColorForKey:@"blockBackground" defaultVal:0.12];
    UIView *selected = [[UIView alloc] init];
    selected.backgroundColor = [cm tweakColorForKey:@"selectionHighlight" defaultVal:0.15];
    cell.selectedBackgroundView = selected;
    cell.textLabel.textColor = [UIColor labelColor];
    if (indexPath.section == 1 && indexPath.row == (self.custom ? 1 : 0)) {
        cell.textLabel.text = @"Record Pattern";
        cell.textLabel.textColor = [UIColor systemBlueColor];
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        return cell;
    }
    NSString *pattern = indexPath.section == 0 ? self.patterns[indexPath.row] : self.custom;
    cell.textLabel.text = indexPath.section == 0 ? [RCHapticPattern displayName:pattern] : @"Recorded";
    cell.detailTextLabel.text = [RCHapticPattern detailText:pattern];
    cell.accessoryType = [pattern isEqualToString:self.pattern] ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 1 && indexPath.row == (self.custom ? 1 : 0)) {
        [self record];
        return;
    }
    NSString *pattern = indexPath.section == 0 ? self.patterns[indexPath.row] : self.custom;
    [self choose:pattern];
    [RCHapticPattern play:pattern];
}

@end
