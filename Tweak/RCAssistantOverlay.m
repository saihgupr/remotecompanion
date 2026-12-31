#import "RCAssistantOverlay.h"
#import "RCSpawn.h"
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <errno.h>
#import <objc/message.h>
#import <unistd.h>

extern void SRLogMin(NSString *format, ...);
extern void RCMenuWakeScreenIfOff(void);

static RCAssistantOverlayExecutor g_executor = nil;
static RCAssistantOverlayConfigProvider g_configProvider = nil;

// The chat conversation lives for the session, so closing the overlay and opening Chat again
// picks up where it left off. New Chat clears it.
static NSMutableArray<NSDictionary<NSString *, id> *> *g_chatMessages = nil;
static NSUInteger const RCAssistantChatMaxMessages = 60;

static NSMutableArray<NSDictionary<NSString *, id> *> *RCAssistantChatMessages(void) {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        g_chatMessages = [NSMutableArray array];
    });
    return g_chatMessages;
}

void RCAssistantOverlayConfigure(RCAssistantOverlayExecutor executor,
                                 RCAssistantOverlayConfigProvider configProvider) {
    g_executor = [executor copy];
    g_configProvider = [configProvider copy];
}

// Fills and accents that follow the system appearance: white alpha on dark glass, black on light
static UIColor *RCAOFill(CGFloat darkAlpha, CGFloat lightAlpha) {
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
        BOOL light = traits.userInterfaceStyle == UIUserInterfaceStyleLight;
        return [UIColor colorWithWhite:light ? 0.0 : 1.0 alpha:light ? lightAlpha : darkAlpha];
    }];
}

static UIColor *RCAOAccent(void) {
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
        return traits.userInterfaceStyle == UIUserInterfaceStyleLight
            ? [UIColor systemBlueColor]
            : [UIColor colorWithRed:0.35 green:0.56 blue:1.0 alpha:1.0];
    }];
}

static UIColor *RCAOChipBlue(void) {
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
        return traits.userInterfaceStyle == UIUserInterfaceStyleLight
            ? [UIColor colorWithRed:0.0 green:0.478 blue:1.0 alpha:0.14]
            : [UIColor colorWithRed:0.30 green:0.50 blue:1.0 alpha:0.26];
    }];
}

static UIColor *RCAOUserBubble(void) {
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
        return traits.userInterfaceStyle == UIUserInterfaceStyleLight
            ? [UIColor systemBlueColor]
            : [UIColor colorWithRed:0.22 green:0.42 blue:1.0 alpha:0.92];
    }];
}

static UIColor *RCAOSuccess(void) {
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
        return traits.userInterfaceStyle == UIUserInterfaceStyleLight
            ? [UIColor colorWithRed:0.12 green:0.62 blue:0.25 alpha:1.0]
            : [UIColor colorWithRed:0.30 green:0.85 blue:0.45 alpha:1.0];
    }];
}

static UIColor *RCAOErrorText(void) {
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
        return traits.userInterfaceStyle == UIUserInterfaceStyleLight
            ? [UIColor colorWithRed:0.82 green:0.16 blue:0.12 alpha:1.0]
            : [UIColor colorWithRed:1.0 green:0.55 blue:0.50 alpha:1.0];
    }];
}

// The RC Assistant's mark from the Web UI and the widget: two comets around a core
static UIImage *RCAssistantMarkImage(CGFloat side, UIColor *color) {
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(side, side)];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *rendererContext) {
        CGFloat unit = side / 120.0;
        CGPoint center = CGPointMake(side / 2.0, side / 2.0);

        void (^ring)(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat) = ^(CGFloat radius, CGFloat width, CGFloat track, CGFloat comet, CGFloat startAngle) {
            UIBezierPath *trackPath = [UIBezierPath bezierPathWithArcCenter:center radius:radius * unit startAngle:0 endAngle:2.0 * M_PI clockwise:YES];
            trackPath.lineWidth = width * unit;
            [[color colorWithAlphaComponent:track] setStroke];
            [trackPath stroke];

            UIBezierPath *cometPath = [UIBezierPath bezierPathWithArcCenter:center radius:radius * unit startAngle:startAngle endAngle:startAngle + comet * 2.0 * M_PI clockwise:YES];
            cometPath.lineWidth = width * unit;
            cometPath.lineCapStyle = kCGLineCapRound;
            [color setStroke];
            [cometPath stroke];
        };
        ring(42.0, 8.4, 0.15, 0.24, -M_PI_2);
        ring(25.5, 8.8, 0.13, 0.20, M_PI_2);

        [color setFill];
        [[UIBezierPath bezierPathWithArcCenter:center radius:11.2 * unit startAngle:0 endAngle:2.0 * M_PI clockwise:YES] fill];
    }];
}

// Secure window so the overlay renders above apps, Control Center, and the Lock Screen.
@interface RCAssistantOverlayWindow : UIWindow
@end
@implementation RCAssistantOverlayWindow
- (BOOL)_shouldCreateContextAsSecure { return YES; }
@end

static UIWindowScene *RCAssistantOverlayWindowScene(void) {
    id app = [UIApplication sharedApplication];
    SEL wsmSel = NSSelectorFromString(@"windowSceneManager");
    id wsm = [app respondsToSelector:wsmSel] ? ((id (*)(id, SEL))objc_msgSend)(app, wsmSel) : nil;
    SEL embeddedSel = NSSelectorFromString(@"embeddedDisplayWindowScene");
    id scene = [wsm respondsToSelector:embeddedSel] ? ((id (*)(id, SEL))objc_msgSend)(wsm, embeddedSel) : nil;
    if ([scene isKindOfClass:[UIWindowScene class]]) return scene;
    for (UIScene *s in [UIApplication sharedApplication].connectedScenes) {
        if ([s isKindOfClass:[UIWindowScene class]]) return (UIWindowScene *)s;
    }
    return nil;
}

static BOOL RCAssistantOverlayDeviceIsLocked(void) {
    Class cls = NSClassFromString(@"SBLockScreenManager");
    if (!cls || ![cls respondsToSelector:@selector(sharedInstance)]) return NO;
    id mgr = ((id (*)(id, SEL))objc_msgSend)(cls, @selector(sharedInstance));
    SEL sel = NSSelectorFromString(@"isUILocked");
    if (!mgr || ![mgr respondsToSelector:sel]) return NO;
    return ((BOOL (*)(id, SEL))objc_msgSend)(mgr, sel);
}

static void rc_ao_move_fd_above_stdio(int *fd) {
    if (!fd || *fd < 0 || *fd > STDERR_FILENO) return;
    int moved = fcntl(*fd, F_DUPFD_CLOEXEC, 3);
    if (moved >= 0) {
        close(*fd);
        *fd = moved;
    }
}

static int rc_ao_posix_spawn(pid_t *pid,
                             const char *path,
                             const posix_spawn_file_actions_t *fileActions,
                             char *const argv[],
                             char *const envp[]) {
    posix_spawnattr_t attr;
    posix_spawnattr_init(&attr);
#ifdef POSIX_SPAWN_CLOEXEC_DEFAULT
    posix_spawnattr_setflags(&attr, POSIX_SPAWN_CLOEXEC_DEFAULT);
#endif
    int ret = posix_spawn(pid, path, fileActions, &attr, argv, envp);
    posix_spawnattr_destroy(&attr);
    return ret;
}

static BOOL RCAssistantShouldAutoDismissForSteps(NSArray *steps) {
    if (steps.count == 0) return YES;
    for (NSDictionary *step in steps) {
        if (![step isKindOfClass:[NSDictionary class]]) continue;
        if ([step[@"isQuery"] boolValue]) return NO;
        NSString *output = [step[@"output"] isKindOfClass:[NSString class]] ? step[@"output"] : @"";
        if (output.length > 0) return NO;
    }
    return YES;
}

static BOOL RCAssistantShouldDismissImmediatelyForSteps(NSArray *steps) {
    for (NSDictionary *step in steps) {
        if (![step isKindOfClass:[NSDictionary class]]) continue;
        NSString *cmd = [step[@"command"] isKindOfClass:[NSString class]] ? [step[@"command"] lowercaseString] : @"";
        if ([cmd isEqualToString:@"lock"] ||
            [cmd hasPrefix:@"lock-toggle"] ||
            [cmd isEqualToString:@"respring"] ||
            [cmd isEqualToString:@"safemode"] ||
            [cmd hasPrefix:@"open "]) {
            return YES;
        }
    }
    return NO;
}

typedef NS_ENUM(NSInteger, RCAssistantUIState) {
    RCAssistantUIStateIdle = 0,
    RCAssistantUIStateListening,
    RCAssistantUIStateThinking,
    RCAssistantUIStateResult,
    RCAssistantUIStateError,
};

@interface RCAssistantOverlayController : UIViewController <UITextFieldDelegate, UIGestureRecognizerDelegate>
@property (nonatomic, strong) RCAssistantOverlayWindow *window;
@property (nonatomic, strong) UIView *dimView;
@property (nonatomic, strong) UIView *cardContainer;
@property (nonatomic, strong) UIVisualEffectView *blurView;
@property (nonatomic, strong) NSLayoutConstraint *cardBottomConstraint;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UIButton *composeButton;
@property (nonatomic, strong) UIButton *closeButton;
@property (nonatomic, strong) UIView *grabberView;

// Orb / Voice readout
@property (nonatomic, strong) UIView *voiceSection;
@property (nonatomic, strong) UIView *micPulseOuter;
@property (nonatomic, strong) UIView *micPulseInner;
@property (nonatomic, strong) UIButton *orbButton;
@property (nonatomic, strong) UILabel *transcriptLabel;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;

// Reply & Steps
@property (nonatomic, strong) UIView *resultSection;
@property (nonatomic, strong) UILabel *replyLabel;
@property (nonatomic, strong) UIStackView *stepsStack;
@property (nonatomic, strong) UIScrollView *alternativesScroll;
@property (nonatomic, strong) UIStackView *alternativesStack;

// Chat transcript
@property (nonatomic, strong) UIView *chatSection;
@property (nonatomic, strong) UIScrollView *chatScroll;
@property (nonatomic, strong) UIStackView *chatStack;
@property (nonatomic, strong) NSLayoutConstraint *chatHeightConstraint;
@property (nonatomic, strong) NSMutableArray<NSDictionary<NSString *, id> *> *chatMessages;

// Routine Chips
@property (nonatomic, strong) UIScrollView *routinesScroll;
@property (nonatomic, strong) UIStackView *routinesStack;

// Composer Bar
@property (nonatomic, strong) UIView *composerView;
@property (nonatomic, strong) UITextField *textField;
@property (nonatomic, strong) UIButton *micButton;
@property (nonatomic, strong) UIButton *sendButton;

// State
@property (nonatomic, assign) RCAssistantOverlayMode mode;
@property (nonatomic, assign) RCAssistantUIState uiState;
@property (nonatomic, assign) BOOL dismissed;
@property (nonatomic, assign) BOOL isLocked;
@property (nonatomic, assign) BOOL showRoutineChips;
@property (nonatomic, assign) CGFloat keyboardOverlap;
@property (nonatomic, assign) NSTimeInterval autoSendSilenceSeconds;
@property (nonatomic, strong) NSArray<NSDictionary<NSString *, NSString *> *> *routines;
@property (nonatomic, copy) NSString *liveTranscript;
@property (nonatomic, copy, nullable) NSString *inlineHint;

// Timers
@property (nonatomic, strong, nullable) NSTimer *silenceTimer;
@property (nonatomic, strong, nullable) NSTimer *autoDismissTimer;
@property (nonatomic, assign) NSUInteger requestGeneration;

// Dictation subprocess (rc-dictate)
@property (nonatomic, strong) NSObject *dictateLock;
@property (nonatomic, assign) NSUInteger dictateGeneration;
@property (nonatomic, assign) pid_t dictatePid;
@property (nonatomic, assign) int dictateInFd;
@property (nonatomic, assign) BOOL dictating;
@property (nonatomic, assign) BOOL submittingDictation;
@property (nonatomic, assign) BOOL receivedSpeech;
@property (nonatomic, assign) BOOL voiceChatActive;
@property (nonatomic, copy, nullable) NSString *pendingUtteranceAfterStop;

@property (nonatomic, copy) void (^onDismiss)(void);
@end

@implementation RCAssistantOverlayController

- (instancetype)init {
    self = [super init];
    if (self) {
        _dictateLock = [NSObject new];
        _dictatePid = -1;
        _dictateInFd = -1;
        _autoSendSilenceSeconds = 1.2;
        _showRoutineChips = YES;
        _liveTranscript = @"";
        _routines = @[];
        _chatMessages = RCAssistantChatMessages();
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [self invalidateTimers];
    [self stopDictationWaitSeconds:0.0];
}

- (void)loadConfigSnapshot {
    NSDictionary *cfg = g_configProvider ? g_configProvider() : @{};
    NSDictionary *widgets = [cfg[@"widgets"] isKindOfClass:[NSDictionary class]] ? cfg[@"widgets"] : nil;
    NSDictionary *assistant = [widgets[@"assistant"] isKindOfClass:[NSDictionary class]] ? widgets[@"assistant"] : nil;
    if (assistant) {
        if ([assistant[@"showRoutineChips"] respondsToSelector:@selector(boolValue)]) {
            self.showRoutineChips = [assistant[@"showRoutineChips"] boolValue];
        }
        if ([assistant[@"autoSendSilenceSeconds"] respondsToSelector:@selector(doubleValue)]) {
            double v = [assistant[@"autoSendSilenceSeconds"] doubleValue];
            self.autoSendSilenceSeconds = (v <= 0.0) ? 0.0 : MIN(4.0, MAX(0.5, v));
        }
    }
    NSDictionary *rawRoutines = [cfg[@"assistantRoutines"] isKindOfClass:[NSDictionary class]] ? cfg[@"assistantRoutines"] : @{};
    NSMutableArray *list = [NSMutableArray array];
    for (NSString *phrase in [[rawRoutines allKeys] sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)]) {
        if (![phrase isKindOfClass:[NSString class]]) continue;
        NSString *trimmed = [phrase stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (!trimmed.length) continue;
        [list addObject:@{
            @"phrase": trimmed,
            @"label": [trimmed capitalizedString],
        }];
        if (list.count >= 8) break;
    }
    self.routines = list;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor clearColor];
    [self buildUI];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(handleKeyboardFrameChange:)
                                                 name:UIKeyboardWillChangeFrameNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(handleKeyboardFrameChange:)
                                                 name:UIKeyboardWillHideNotification
                                               object:nil];
}

// Border colors are CGColors, which don't follow a change of appearance on their own
- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (@available(iOS 13.0, *)) {
        if (![self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection]) return;
    }
    self.blurView.layer.borderColor = [RCAOFill(0.14, 0.10) resolvedColorWithTraitCollection:self.traitCollection].CGColor;
    self.composerView.layer.borderColor = [RCAOFill(0.12, 0.09) resolvedColorWithTraitCollection:self.traitCollection].CGColor;
    [self rebuildRoutineChips];
}

- (void)buildUI {
    UIView *view = self.view;

    self.dimView = [[UIView alloc] initWithFrame:view.bounds];
    self.dimView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.dimView.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
        return [UIColor colorWithWhite:0.0 alpha:traits.userInterfaceStyle == UIUserInterfaceStyleLight ? 0.22 : 0.32];
    }];
    self.dimView.alpha = 0.0;
    UITapGestureRecognizer *dimTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismissTapped)];
    [self.dimView addGestureRecognizer:dimTap];
    [view addSubview:self.dimView];

    self.cardContainer = [[UIView alloc] init];
    self.cardContainer.translatesAutoresizingMaskIntoConstraints = NO;
    self.cardContainer.layer.cornerRadius = 26.0;
    if (@available(iOS 13.0, *)) {
        self.cardContainer.layer.cornerCurve = kCACornerCurveContinuous;
    }
    self.cardContainer.layer.shadowColor = [UIColor blackColor].CGColor;
    self.cardContainer.layer.shadowOpacity = 0.42;
    self.cardContainer.layer.shadowRadius = 24.0;
    self.cardContainer.layer.shadowOffset = CGSizeMake(0, 10);
    [view addSubview:self.cardContainer];

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handleCardPan:)];
    pan.delegate = self;
    [self.cardContainer addGestureRecognizer:pan];

    // SystemChromeMaterial follows the system appearance: dark glass in dark mode, light in light
    UIBlurEffectStyle blurStyle = UIBlurEffectStyleSystemChromeMaterial;
    self.blurView = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:blurStyle]];
    self.blurView.translatesAutoresizingMaskIntoConstraints = NO;
    self.blurView.layer.cornerRadius = 26.0;
    if (@available(iOS 13.0, *)) {
        self.blurView.layer.cornerCurve = kCACornerCurveContinuous;
    }
    self.blurView.layer.masksToBounds = YES;
    self.blurView.layer.borderColor = [RCAOFill(0.14, 0.10) resolvedColorWithTraitCollection:self.traitCollection].CGColor;
    self.blurView.layer.borderWidth = 0.75;
    [self.cardContainer addSubview:self.blurView];

    UIView *content = self.blurView.contentView;
    content.backgroundColor = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits) {
        return traits.userInterfaceStyle == UIUserInterfaceStyleLight
            ? [UIColor colorWithWhite:1.0 alpha:0.30]
            : [UIColor colorWithRed:0.07 green:0.08 blue:0.12 alpha:0.35];
    }];

    UIStackView *rootStack = [[UIStackView alloc] init];
    rootStack.axis = UILayoutConstraintAxisVertical;
    rootStack.spacing = 12.0;
    rootStack.translatesAutoresizingMaskIntoConstraints = NO;
    [content addSubview:rootStack];

    // Top grabber
    UIView *grabberWrap = [[UIView alloc] init];
    grabberWrap.translatesAutoresizingMaskIntoConstraints = NO;
    self.grabberView = [[UIView alloc] init];
    self.grabberView.translatesAutoresizingMaskIntoConstraints = NO;
    self.grabberView.backgroundColor = RCAOFill(0.25, 0.22);
    self.grabberView.layer.cornerRadius = 2.0;
    [grabberWrap addSubview:self.grabberView];
    [NSLayoutConstraint activateConstraints:@[
        [grabberWrap.heightAnchor constraintEqualToConstant:6.0],
        [self.grabberView.centerXAnchor constraintEqualToAnchor:grabberWrap.centerXAnchor],
        [self.grabberView.centerYAnchor constraintEqualToAnchor:grabberWrap.centerYAnchor],
        [self.grabberView.widthAnchor constraintEqualToConstant:36.0],
        [self.grabberView.heightAnchor constraintEqualToConstant:4.0],
    ]];
    [rootStack addArrangedSubview:grabberWrap];

    // Header row
    UIStackView *header = [[UIStackView alloc] init];
    header.axis = UILayoutConstraintAxisHorizontal;
    header.alignment = UIStackViewAlignmentCenter;
    header.spacing = 8.0;

    UIImage *mark = [RCAssistantMarkImage(18.0, [UIColor whiteColor]) imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    UIImageView *markIcon = [[UIImageView alloc] initWithImage:mark];
    markIcon.tintColor = [UIColor labelColor];
    markIcon.contentMode = UIViewContentModeScaleAspectFit;
    [markIcon.widthAnchor constraintEqualToConstant:18.0].active = YES;
    [markIcon.heightAnchor constraintEqualToConstant:18.0].active = YES;
    [header addArrangedSubview:markIcon];

    self.titleLabel = [[UILabel alloc] init];
    self.titleLabel.text = @"RC Assistant";
    self.titleLabel.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightSemibold];
    self.titleLabel.textColor = [UIColor labelColor];
    [header addArrangedSubview:self.titleLabel];

    self.statusLabel = [[UILabel alloc] init];
    self.statusLabel.text = @"";
    self.statusLabel.font = [UIFont systemFontOfSize:12.0 weight:UIFontWeightMedium];
    self.statusLabel.textColor = [UIColor secondaryLabelColor];
    self.statusLabel.textAlignment = NSTextAlignmentRight;
    [self.statusLabel setContentHuggingPriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisHorizontal];
    [header addArrangedSubview:self.statusLabel];

    self.composeButton = [UIButton buttonWithType:UIButtonTypeSystem];
    UIImageSymbolConfiguration *newCfg = [UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightSemibold];
    [self.composeButton setImage:[UIImage systemImageNamed:@"square.and.pencil" withConfiguration:newCfg] forState:UIControlStateNormal];
    self.composeButton.tintColor = [UIColor secondaryLabelColor];
    self.composeButton.accessibilityLabel = @"New Chat";
    self.composeButton.hidden = YES;
    [self.composeButton addTarget:self action:@selector(newChatTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.composeButton.widthAnchor constraintEqualToConstant:28.0].active = YES;
    [self.composeButton.heightAnchor constraintEqualToConstant:28.0].active = YES;
    [header addArrangedSubview:self.composeButton];

    self.closeButton = [UIButton buttonWithType:UIButtonTypeSystem];
    UIImageSymbolConfiguration *xCfg = [UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightSemibold];
    [self.closeButton setImage:[UIImage systemImageNamed:@"xmark.circle.fill" withConfiguration:xCfg] forState:UIControlStateNormal];
    self.closeButton.tintColor = [UIColor secondaryLabelColor];
    [self.closeButton addTarget:self action:@selector(dismissTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.closeButton.widthAnchor constraintEqualToConstant:28.0].active = YES;
    [self.closeButton.heightAnchor constraintEqualToConstant:28.0].active = YES;
    [header addArrangedSubview:self.closeButton];
    [rootStack addArrangedSubview:header];

    // Voice / listening section
    self.voiceSection = [[UIView alloc] init];
    self.voiceSection.translatesAutoresizingMaskIntoConstraints = NO;
    self.micPulseOuter = [[UIView alloc] init];
    self.micPulseOuter.translatesAutoresizingMaskIntoConstraints = NO;
    self.micPulseOuter.backgroundColor = RCAOFill(0.12, 0.10);
    self.micPulseOuter.layer.cornerRadius = 38.0;

    self.micPulseInner = [[UIView alloc] init];
    self.micPulseInner.translatesAutoresizingMaskIntoConstraints = NO;
    self.micPulseInner.backgroundColor = RCAOFill(0.16, 0.12);
    self.micPulseInner.layer.cornerRadius = 30.0;

    self.orbButton = [UIButton buttonWithType:UIButtonTypeCustom];
    self.orbButton.translatesAutoresizingMaskIntoConstraints = NO;
    self.orbButton.backgroundColor = [UIColor colorWithWhite:0.15 alpha:1.0];
    self.orbButton.layer.cornerRadius = 24.0;
    UIImageSymbolConfiguration *orbCfg = [UIImageSymbolConfiguration configurationWithPointSize:20 weight:UIImageSymbolWeightSemibold];
    [self.orbButton setImage:[UIImage systemImageNamed:@"mic.fill" withConfiguration:orbCfg] forState:UIControlStateNormal];
    self.orbButton.tintColor = [UIColor labelColor];
    [self.orbButton addTarget:self action:@selector(orbTapped) forControlEvents:UIControlEventTouchUpInside];

    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    self.spinner.translatesAutoresizingMaskIntoConstraints = NO;
    self.spinner.color = [UIColor labelColor];
    self.spinner.hidesWhenStopped = YES;
    [self.orbButton addSubview:self.spinner];

    self.transcriptLabel = [[UILabel alloc] init];
    self.transcriptLabel.translatesAutoresizingMaskIntoConstraints = NO;
    self.transcriptLabel.font = [UIFont systemFontOfSize:19.0 weight:UIFontWeightMedium];
    self.transcriptLabel.textColor = [UIColor labelColor];
    self.transcriptLabel.numberOfLines = 3;
    self.transcriptLabel.userInteractionEnabled = YES;
    UITapGestureRecognizer *transcriptTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(transcriptTapped)];
    [self.transcriptLabel addGestureRecognizer:transcriptTap];

    [self.voiceSection addSubview:self.micPulseOuter];
    [self.voiceSection addSubview:self.micPulseInner];
    [self.voiceSection addSubview:self.orbButton];
    [self.voiceSection addSubview:self.transcriptLabel];
    // Keeps the voice row compact when it has no transcript to show. It only says how short the row
    // may be, so without this the card has a free height and can stretch to fill the screen.
    NSLayoutConstraint *voiceHeight = [self.voiceSection.heightAnchor constraintEqualToConstant:64.0];
    voiceHeight.priority = 750;
    [NSLayoutConstraint activateConstraints:@[
        voiceHeight,
        [self.voiceSection.heightAnchor constraintGreaterThanOrEqualToConstant:64.0],
        [self.orbButton.leadingAnchor constraintEqualToAnchor:self.voiceSection.leadingAnchor constant:12.0],
        [self.orbButton.centerYAnchor constraintEqualToAnchor:self.voiceSection.centerYAnchor],
        [self.orbButton.widthAnchor constraintEqualToConstant:48.0],
        [self.orbButton.heightAnchor constraintEqualToConstant:48.0],
        [self.micPulseInner.centerXAnchor constraintEqualToAnchor:self.orbButton.centerXAnchor],
        [self.micPulseInner.centerYAnchor constraintEqualToAnchor:self.orbButton.centerYAnchor],
        [self.micPulseInner.widthAnchor constraintEqualToConstant:60.0],
        [self.micPulseInner.heightAnchor constraintEqualToConstant:60.0],
        [self.micPulseOuter.centerXAnchor constraintEqualToAnchor:self.orbButton.centerXAnchor],
        [self.micPulseOuter.centerYAnchor constraintEqualToAnchor:self.orbButton.centerYAnchor],
        [self.micPulseOuter.widthAnchor constraintEqualToConstant:76.0],
        [self.micPulseOuter.heightAnchor constraintEqualToConstant:76.0],
        [self.spinner.centerXAnchor constraintEqualToAnchor:self.orbButton.centerXAnchor],
        [self.spinner.centerYAnchor constraintEqualToAnchor:self.orbButton.centerYAnchor],
        [self.transcriptLabel.leadingAnchor constraintEqualToAnchor:self.orbButton.trailingAnchor constant:18.0],
        [self.transcriptLabel.trailingAnchor constraintEqualToAnchor:self.voiceSection.trailingAnchor constant:-4.0],
        [self.transcriptLabel.centerYAnchor constraintEqualToAnchor:self.voiceSection.centerYAnchor],
        [self.transcriptLabel.topAnchor constraintGreaterThanOrEqualToAnchor:self.voiceSection.topAnchor constant:4.0],
        [self.transcriptLabel.bottomAnchor constraintLessThanOrEqualToAnchor:self.voiceSection.bottomAnchor constant:-4.0],
    ]];
    [rootStack addArrangedSubview:self.voiceSection];

    // Result / reply section
    self.resultSection = [[UIView alloc] init];
    self.resultSection.translatesAutoresizingMaskIntoConstraints = NO;
    self.resultSection.hidden = YES;

    UIStackView *resultStack = [[UIStackView alloc] init];
    resultStack.axis = UILayoutConstraintAxisVertical;
    resultStack.spacing = 8.0;
    resultStack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.resultSection addSubview:resultStack];

    self.replyLabel = [[UILabel alloc] init];
    self.replyLabel.font = [UIFont systemFontOfSize:16.0 weight:UIFontWeightMedium];
    self.replyLabel.textColor = [UIColor labelColor];
    self.replyLabel.numberOfLines = 4;
    [resultStack addArrangedSubview:self.replyLabel];

    self.stepsStack = [[UIStackView alloc] init];
    self.stepsStack.axis = UILayoutConstraintAxisVertical;
    self.stepsStack.spacing = 4.0;
    [resultStack addArrangedSubview:self.stepsStack];

    self.alternativesScroll = [[UIScrollView alloc] init];
    self.alternativesScroll.showsHorizontalScrollIndicator = NO;
    self.alternativesScroll.hidden = YES;
    self.alternativesStack = [[UIStackView alloc] init];
    self.alternativesStack.axis = UILayoutConstraintAxisHorizontal;
    self.alternativesStack.spacing = 8.0;
    self.alternativesStack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.alternativesScroll addSubview:self.alternativesStack];
    [NSLayoutConstraint activateConstraints:@[
        [self.alternativesScroll.heightAnchor constraintEqualToConstant:34.0],
        [self.alternativesStack.leadingAnchor constraintEqualToAnchor:self.alternativesScroll.contentLayoutGuide.leadingAnchor],
        [self.alternativesStack.trailingAnchor constraintEqualToAnchor:self.alternativesScroll.contentLayoutGuide.trailingAnchor],
        [self.alternativesStack.topAnchor constraintEqualToAnchor:self.alternativesScroll.contentLayoutGuide.topAnchor],
        [self.alternativesStack.bottomAnchor constraintEqualToAnchor:self.alternativesScroll.contentLayoutGuide.bottomAnchor],
        [self.alternativesStack.heightAnchor constraintEqualToAnchor:self.alternativesScroll.frameLayoutGuide.heightAnchor],
    ]];
    [resultStack addArrangedSubview:self.alternativesScroll];

    [NSLayoutConstraint activateConstraints:@[
        [resultStack.topAnchor constraintEqualToAnchor:self.resultSection.topAnchor],
        [resultStack.bottomAnchor constraintEqualToAnchor:self.resultSection.bottomAnchor],
        [resultStack.leadingAnchor constraintEqualToAnchor:self.resultSection.leadingAnchor],
        [resultStack.trailingAnchor constraintEqualToAnchor:self.resultSection.trailingAnchor],
    ]];
    [rootStack addArrangedSubview:self.resultSection];

    // Chat transcript section
    self.chatSection = [[UIView alloc] init];
    self.chatSection.translatesAutoresizingMaskIntoConstraints = NO;
    self.chatSection.hidden = YES;

    self.chatScroll = [[UIScrollView alloc] init];
    self.chatScroll.translatesAutoresizingMaskIntoConstraints = NO;
    self.chatScroll.showsVerticalScrollIndicator = YES;
    self.chatScroll.alwaysBounceVertical = YES;
    [self.chatSection addSubview:self.chatScroll];

    self.chatStack = [[UIStackView alloc] init];
    self.chatStack.axis = UILayoutConstraintAxisVertical;
    self.chatStack.spacing = 10.0;
    self.chatStack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.chatScroll addSubview:self.chatStack];

    self.chatHeightConstraint = [self.chatSection.heightAnchor constraintEqualToConstant:0.0];
    self.chatHeightConstraint.priority = 999;
    [NSLayoutConstraint activateConstraints:@[
        self.chatHeightConstraint,
        [self.chatScroll.topAnchor constraintEqualToAnchor:self.chatSection.topAnchor],
        [self.chatScroll.bottomAnchor constraintEqualToAnchor:self.chatSection.bottomAnchor],
        [self.chatScroll.leadingAnchor constraintEqualToAnchor:self.chatSection.leadingAnchor],
        [self.chatScroll.trailingAnchor constraintEqualToAnchor:self.chatSection.trailingAnchor],
        [self.chatStack.topAnchor constraintEqualToAnchor:self.chatScroll.contentLayoutGuide.topAnchor],
        [self.chatStack.bottomAnchor constraintEqualToAnchor:self.chatScroll.contentLayoutGuide.bottomAnchor],
        [self.chatStack.leadingAnchor constraintEqualToAnchor:self.chatScroll.contentLayoutGuide.leadingAnchor],
        [self.chatStack.trailingAnchor constraintEqualToAnchor:self.chatScroll.contentLayoutGuide.trailingAnchor],
        [self.chatStack.widthAnchor constraintEqualToAnchor:self.chatScroll.frameLayoutGuide.widthAnchor],
    ]];
    [rootStack addArrangedSubview:self.chatSection];

    // Routine chips row
    self.routinesScroll = [[UIScrollView alloc] init];
    self.routinesScroll.showsHorizontalScrollIndicator = NO;
    self.routinesScroll.hidden = YES;
    self.routinesStack = [[UIStackView alloc] init];
    self.routinesStack.axis = UILayoutConstraintAxisHorizontal;
    self.routinesStack.spacing = 8.0;
    self.routinesStack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.routinesScroll addSubview:self.routinesStack];
    [NSLayoutConstraint activateConstraints:@[
        [self.routinesScroll.heightAnchor constraintEqualToConstant:32.0],
        [self.routinesStack.leadingAnchor constraintEqualToAnchor:self.routinesScroll.contentLayoutGuide.leadingAnchor],
        [self.routinesStack.trailingAnchor constraintEqualToAnchor:self.routinesScroll.contentLayoutGuide.trailingAnchor],
        [self.routinesStack.topAnchor constraintEqualToAnchor:self.routinesScroll.contentLayoutGuide.topAnchor],
        [self.routinesStack.bottomAnchor constraintEqualToAnchor:self.routinesScroll.contentLayoutGuide.bottomAnchor],
        [self.routinesStack.heightAnchor constraintEqualToAnchor:self.routinesScroll.frameLayoutGuide.heightAnchor],
    ]];
    [rootStack addArrangedSubview:self.routinesScroll];

    // Composer pill
    self.composerView = [[UIView alloc] init];
    self.composerView.translatesAutoresizingMaskIntoConstraints = NO;
    self.composerView.backgroundColor = RCAOFill(0.10, 0.08);
    self.composerView.layer.cornerRadius = 22.0;
    if (@available(iOS 13.0, *)) {
        self.composerView.layer.cornerCurve = kCACornerCurveContinuous;
    }
    self.composerView.layer.borderColor = [RCAOFill(0.12, 0.09) resolvedColorWithTraitCollection:self.traitCollection].CGColor;
    self.composerView.layer.borderWidth = 0.5;

    self.textField = [[UITextField alloc] init];
    self.textField.translatesAutoresizingMaskIntoConstraints = NO;
    self.textField.delegate = self;
    self.textField.textColor = [UIColor labelColor];
    self.textField.tintColor = [UIColor colorWithRed:0.45 green:0.65 blue:1.0 alpha:1.0];
    self.textField.font = [UIFont systemFontOfSize:16.0];
    self.textField.returnKeyType = UIReturnKeySend;
    self.textField.clearButtonMode = UITextFieldViewModeNever;
    self.textField.autocorrectionType = UITextAutocorrectionTypeYes;
    self.textField.attributedPlaceholder = [[NSAttributedString alloc]
        initWithString:@"Ask RemoteCompanion…"
            attributes:@{NSForegroundColorAttributeName: [UIColor placeholderTextColor]}];
    [self.textField addTarget:self action:@selector(textFieldChanged:) forControlEvents:UIControlEventEditingChanged];

    self.micButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.micButton.translatesAutoresizingMaskIntoConstraints = NO;
    UIImageSymbolConfiguration *compCfg = [UIImageSymbolConfiguration configurationWithPointSize:16 weight:UIImageSymbolWeightSemibold];
    [self.micButton setImage:[UIImage systemImageNamed:@"mic.fill" withConfiguration:compCfg] forState:UIControlStateNormal];
    self.micButton.tintColor = [UIColor secondaryLabelColor];
    [self.micButton addTarget:self action:@selector(micToggleTapped) forControlEvents:UIControlEventTouchUpInside];

    self.sendButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.sendButton.translatesAutoresizingMaskIntoConstraints = NO;
    UIImageSymbolConfiguration *sendCfg = [UIImageSymbolConfiguration configurationWithPointSize:26 weight:UIImageSymbolWeightSemibold];
    [self.sendButton setImage:[UIImage systemImageNamed:@"arrow.up.circle.fill" withConfiguration:sendCfg] forState:UIControlStateNormal];
    self.sendButton.tintColor = RCAOAccent();
    self.sendButton.enabled = NO;
    self.sendButton.alpha = 0.35;
    [self.sendButton addTarget:self action:@selector(sendTapped) forControlEvents:UIControlEventTouchUpInside];

    [self.composerView addSubview:self.textField];
    [self.composerView addSubview:self.micButton];
    [self.composerView addSubview:self.sendButton];
    [NSLayoutConstraint activateConstraints:@[
        [self.composerView.heightAnchor constraintEqualToConstant:44.0],
        [self.textField.leadingAnchor constraintEqualToAnchor:self.composerView.leadingAnchor constant:16.0],
        [self.textField.centerYAnchor constraintEqualToAnchor:self.composerView.centerYAnchor],
        [self.micButton.leadingAnchor constraintEqualToAnchor:self.textField.trailingAnchor constant:6.0],
        [self.micButton.centerYAnchor constraintEqualToAnchor:self.composerView.centerYAnchor],
        [self.micButton.widthAnchor constraintEqualToConstant:32.0],
        [self.micButton.heightAnchor constraintEqualToConstant:32.0],
        [self.sendButton.leadingAnchor constraintEqualToAnchor:self.micButton.trailingAnchor constant:4.0],
        [self.sendButton.trailingAnchor constraintEqualToAnchor:self.composerView.trailingAnchor constant:-6.0],
        [self.sendButton.centerYAnchor constraintEqualToAnchor:self.composerView.centerYAnchor],
        [self.sendButton.widthAnchor constraintEqualToConstant:32.0],
        [self.sendButton.heightAnchor constraintEqualToConstant:32.0],
    ]];
    [rootStack addArrangedSubview:self.composerView];

    self.cardBottomConstraint = [self.cardContainer.bottomAnchor constraintEqualToAnchor:view.safeAreaLayoutGuide.bottomAnchor constant:-12.0];
    NSLayoutConstraint *preferWide = [self.cardContainer.widthAnchor constraintEqualToConstant:520.0];
    preferWide.priority = UILayoutPriorityDefaultHigh;
    [NSLayoutConstraint activateConstraints:@[
        [self.cardContainer.centerXAnchor constraintEqualToAnchor:view.centerXAnchor],
        [self.cardContainer.widthAnchor constraintLessThanOrEqualToConstant:520.0],
        [self.cardContainer.leadingAnchor constraintGreaterThanOrEqualToAnchor:view.leadingAnchor constant:14.0],
        [self.cardContainer.trailingAnchor constraintLessThanOrEqualToAnchor:view.trailingAnchor constant:-14.0],
        preferWide,
        self.cardBottomConstraint,
        [self.cardContainer.topAnchor constraintGreaterThanOrEqualToAnchor:view.safeAreaLayoutGuide.topAnchor constant:8.0],
        [self.blurView.topAnchor constraintEqualToAnchor:self.cardContainer.topAnchor],
        [self.blurView.bottomAnchor constraintEqualToAnchor:self.cardContainer.bottomAnchor],
        [self.blurView.leadingAnchor constraintEqualToAnchor:self.cardContainer.leadingAnchor],
        [self.blurView.trailingAnchor constraintEqualToAnchor:self.cardContainer.trailingAnchor],
        [rootStack.topAnchor constraintEqualToAnchor:content.topAnchor constant:10.0],
        [rootStack.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-14.0],
        [rootStack.leadingAnchor constraintEqualToAnchor:content.leadingAnchor constant:16.0],
        [rootStack.trailingAnchor constraintEqualToAnchor:content.trailingAnchor constant:-16.0],
    ]];
}

#pragma mark - Presentation & Mode

- (void)presentWithMode:(RCAssistantOverlayMode)mode initialUtterance:(nullable NSString *)initialUtterance {
    [self loadConfigSnapshot];
    self.isLocked = RCAssistantOverlayDeviceIsLocked();
    [self rebuildRoutineChips];

    self.cardContainer.transform = CGAffineTransformMakeTranslation(0, 60);
    self.cardContainer.alpha = 0.0;
    [self.view layoutIfNeeded];

    [UIView animateWithDuration:0.28 delay:0 usingSpringWithDamping:0.84 initialSpringVelocity:0.3 options:UIViewAnimationOptionCurveEaseOut animations:^{
        self.dimView.alpha = 1.0;
        self.cardContainer.alpha = 1.0;
        self.cardContainer.transform = CGAffineTransformIdentity;
    } completion:nil];

    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];

    NSString *trimmed = [initialUtterance stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (trimmed.length > 0) {
        if (mode == RCAssistantOverlayModeChat) {
            [self switchToMode:RCAssistantOverlayModeChat];
        } else {
            self.mode = RCAssistantOverlayModeType;
        }
        self.textField.text = trimmed;
        [self updateSendButtonState];
        [self submitUtterance:trimmed];
        return;
    }

    [self switchToMode:mode];
}

- (void)switchToMode:(RCAssistantOverlayMode)mode {
    [self cancelAutoDismissTimer];
    [self stopDictationWaitSeconds:0.0];
    [self cancelSilenceTimer];
    self.voiceChatActive = NO;
    self.mode = mode;
    self.inlineHint = nil;
    self.composeButton.hidden = (mode != RCAssistantOverlayModeChat);
    self.chatSection.hidden = (mode != RCAssistantOverlayModeChat);

    if (mode == RCAssistantOverlayModeTalk) {
        [self.textField resignFirstResponder];
        self.voiceSection.hidden = NO;
        self.resultSection.hidden = YES;
        self.uiState = RCAssistantUIStateListening;
        self.liveTranscript = @"";
        self.receivedSpeech = NO;
        self.transcriptLabel.textColor = [UIColor secondaryLabelColor];
        self.transcriptLabel.text = @"Listening…";
        self.statusLabel.text = @"";
        [self updateOrbAppearance];
        [self updateRoutineVisibility];
        [self startDictation];
    } else if (mode == RCAssistantOverlayModeChat) {
        [self.textField resignFirstResponder];
        self.voiceSection.hidden = YES;
        self.resultSection.hidden = YES;
        self.uiState = RCAssistantUIStateIdle;
        self.liveTranscript = @"";
        self.receivedSpeech = NO;
        [self rebuildChatTranscriptScrollToBottom:NO];
        [self updateOrbAppearance];
        [self updateRoutineVisibility];
        // Chat opens in voice chat with the mic on; the keyboard waits for a tap on the text field
        self.voiceChatActive = YES;
        self.statusLabel.text = @"Listening…";
        [self startDictation];
    } else {
        self.voiceSection.hidden = YES;
        self.resultSection.hidden = YES;
        self.uiState = RCAssistantUIStateIdle;
        self.statusLabel.text = self.isLocked ? @"Locked" : @"";
        [self updateOrbAppearance];
        [self updateRoutineVisibility];
        if (!self.isLocked) {
            [self.textField becomeFirstResponder];
        } else {
            self.resultSection.hidden = NO;
            self.replyLabel.textColor = [UIColor secondaryLabelColor];
            self.replyLabel.text = @"Tap the mic to talk, or unlock to type.";
        }
    }
}

- (void)rebuildRoutineChips {
    for (UIView *sub in [self.routinesStack.arrangedSubviews copy]) {
        [self.routinesStack removeArrangedSubview:sub];
        [sub removeFromSuperview];
    }
    for (NSUInteger i = 0; i < self.routines.count; i++) {
        NSDictionary *item = self.routines[i];
        UIButton *chip = [UIButton buttonWithType:UIButtonTypeSystem];
        chip.tag = (NSInteger)i;
        [chip setTitle:item[@"label"] forState:UIControlStateNormal];
        [chip setTitleColor:[UIColor labelColor] forState:UIControlStateNormal];
        chip.titleLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightMedium];
        chip.backgroundColor = RCAOFill(0.11, 0.08);
        chip.contentEdgeInsets = UIEdgeInsetsMake(6, 12, 6, 12);
        chip.layer.cornerRadius = 15.0;
        chip.layer.borderColor = [RCAOFill(0.14, 0.10) resolvedColorWithTraitCollection:self.traitCollection].CGColor;
        chip.layer.borderWidth = 0.5;
        [chip addTarget:self action:@selector(routineChipTapped:) forControlEvents:UIControlEventTouchUpInside];
        [self.routinesStack addArrangedSubview:chip];
    }
}

- (void)updateRoutineVisibility {
    BOOL chat = (self.mode == RCAssistantOverlayModeChat);
    BOOL shouldShow = self.showRoutineChips && self.routines.count > 0 &&
                      (chat ? (self.chatMessages.count == 0 && self.uiState != RCAssistantUIStateThinking)
                            : (self.uiState == RCAssistantUIStateIdle || (self.uiState == RCAssistantUIStateListening && !self.receivedSpeech)));
    self.routinesScroll.hidden = !shouldShow;
}

- (void)updateOrbAppearance {
    BOOL listening = (self.dictating && (self.uiState == RCAssistantUIStateListening || self.mode == RCAssistantOverlayModeChat)) ||
                     (self.mode == RCAssistantOverlayModeChat && self.voiceChatActive);
    BOOL thinking = (self.uiState == RCAssistantUIStateThinking);

    self.micPulseOuter.hidden = thinking;
    self.micPulseInner.hidden = thinking;
    if (thinking) {
        self.orbButton.backgroundColor = RCAOFill(0.16, 0.10);
        [self.orbButton setImage:nil forState:UIControlStateNormal];
        [self.spinner startAnimating];
    } else if (listening) {
        self.orbButton.backgroundColor = [UIColor colorWithWhite:0.15 alpha:1.0];
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:20 weight:UIImageSymbolWeightSemibold];
        [self.orbButton setImage:[UIImage systemImageNamed:@"waveform" withConfiguration:cfg] forState:UIControlStateNormal];
        [self.spinner stopAnimating];
    } else {
        self.orbButton.backgroundColor = RCAOFill(0.18, 0.12);
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:20 weight:UIImageSymbolWeightSemibold];
        [self.orbButton setImage:[UIImage systemImageNamed:@"mic.fill" withConfiguration:cfg] forState:UIControlStateNormal];
        [self.spinner stopAnimating];
        self.micPulseOuter.transform = CGAffineTransformIdentity;
        self.micPulseInner.transform = CGAffineTransformIdentity;
    }

    // The waveform is white on the dark orb in both modes; the other orb glyphs follow the text
    self.orbButton.tintColor = listening ? [UIColor whiteColor] : [UIColor labelColor];
    self.micButton.tintColor = listening ? [UIColor labelColor] : [UIColor secondaryLabelColor];
}

- (void)updateSendButtonState {
    NSString *trimmed = [self.textField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    BOOL enabled = trimmed.length > 0 && self.uiState != RCAssistantUIStateThinking;
    self.sendButton.enabled = enabled;
    self.sendButton.alpha = enabled ? 1.0 : 0.35;
}

#pragma mark - Actions

- (void)dismissTapped {
    [self dismissAnimated:YES];
}

- (void)orbTapped {
    [self cancelAutoDismissTimer];
    if (self.uiState == RCAssistantUIStateThinking) return;
    if (self.dictating) {
        [self finishDictationAndSubmit];
    } else {
        [self switchToMode:RCAssistantOverlayModeTalk];
    }
}

- (void)transcriptTapped {
    if (self.uiState == RCAssistantUIStateThinking) return;
    NSString *text = self.liveTranscript ?: @"";
    [self stopDictationWaitSeconds:0.0];
    [self cancelSilenceTimer];
    self.textField.text = text;
    [self updateSendButtonState];
    [self switchToMode:RCAssistantOverlayModeType];
}

- (void)micToggleTapped {
    [self cancelAutoDismissTimer];
    if (self.mode == RCAssistantOverlayModeChat) {
        if (self.uiState == RCAssistantUIStateThinking) {
            // Between turns of a voice chat: tapping the mic stops it coming back on
            if (self.voiceChatActive) {
                self.voiceChatActive = NO;
                [self updateOrbAppearance];
            }
            return;
        }
        if (self.dictating) {
            self.voiceChatActive = NO;
            [self finishDictationAndSubmit];
        } else {
            self.voiceChatActive = YES;
            self.statusLabel.text = @"Listening…";
            [self startDictation];
        }
        return;
    }
    if (self.dictating) {
        [self finishDictationAndSubmit];
    } else {
        [self switchToMode:RCAssistantOverlayModeTalk];
    }
}

- (void)sendTapped {
    if (self.uiState == RCAssistantUIStateThinking) return;
    NSString *text = [self.textField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!text.length) return;
    [self submitUtterance:text];
}

- (void)routineChipTapped:(UIButton *)sender {
    if (self.uiState == RCAssistantUIStateThinking) return;
    NSInteger idx = sender.tag;
    if (idx < 0 || idx >= (NSInteger)self.routines.count) return;
    NSString *phrase = self.routines[(NSUInteger)idx][@"phrase"];
    if (!phrase.length) return;
    [self stopDictationWaitSeconds:0.0];
    [self cancelSilenceTimer];
    self.textField.text = phrase;
    [self updateSendButtonState];
    [self submitUtterance:phrase];
}

- (void)alternativeChipTapped:(UIButton *)sender {
    if (self.uiState == RCAssistantUIStateThinking) return;
    NSString *title = [sender titleForState:UIControlStateNormal];
    if (!title.length) return;
    self.textField.text = title;
    [self updateSendButtonState];
    [self submitUtterance:title];
}

- (void)newChatTapped {
    if (self.uiState == RCAssistantUIStateThinking) return;
    [self.chatMessages removeAllObjects];
    self.statusLabel.text = @"";
    self.textField.text = @"";
    [self updateSendButtonState];
    [self rebuildChatTranscriptScrollToBottom:NO];
    [self updateRoutineVisibility];
}

- (void)textFieldChanged:(UITextField *)field {
    [self cancelAutoDismissTimer];
    [self updateSendButtonState];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [self sendTapped];
    return YES;
}

- (void)handleCardPan:(UIPanGestureRecognizer *)pan {
    CGPoint translation = [pan translationInView:self.view];
    CGPoint velocity = [pan velocityInView:self.view];
    if (pan.state == UIGestureRecognizerStateChanged) {
        if (translation.y > 0) {
            self.cardContainer.transform = CGAffineTransformMakeTranslation(0, translation.y * 0.85);
            self.dimView.alpha = MAX(0.0, 1.0 - translation.y / 260.0);
        }
    } else if (pan.state == UIGestureRecognizerStateEnded || pan.state == UIGestureRecognizerStateCancelled) {
        if (translation.y > 90.0 || velocity.y > 600.0) {
            [self dismissAnimated:YES];
        } else {
            [UIView animateWithDuration:0.22 delay:0 usingSpringWithDamping:0.85 initialSpringVelocity:0.2 options:0 animations:^{
                self.cardContainer.transform = CGAffineTransformIdentity;
                self.dimView.alpha = 1.0;
            } completion:nil];
        }
    }
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldReceiveTouch:(UITouch *)touch {
    if ([touch.view isKindOfClass:[UIControl class]] ||
        [touch.view isDescendantOfView:self.routinesScroll] ||
        [touch.view isDescendantOfView:self.alternativesScroll] ||
        [touch.view isDescendantOfView:self.chatScroll]) {
        return NO;
    }
    return YES;
}

#pragma mark - Keyboard Tracking

- (void)handleKeyboardFrameChange:(NSNotification *)note {
    if (self.dismissed) return;
    NSDictionary *info = note.userInfo;
    CGRect endFrame = [info[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    double duration = [info[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    UIViewAnimationOptions opts = ([info[UIKeyboardAnimationCurveUserInfoKey] unsignedIntegerValue] << 16);

    CGFloat overlap = 0.0;
    if (![note.name isEqualToString:UIKeyboardWillHideNotification]) {
        CGRect viewBounds = self.view.bounds;
        overlap = MAX(0.0, CGRectGetMaxY(viewBounds) - endFrame.origin.y);
    }
    CGFloat safeBottom = self.view.safeAreaInsets.bottom;
    CGFloat offset = (overlap > safeBottom) ? -(overlap - safeBottom + 10.0) : -12.0;

    self.keyboardOverlap = overlap;
    self.cardBottomConstraint.constant = offset;
    [self updateChatHeight];
    __weak typeof(self) weakSelf = self;
    [UIView animateWithDuration:MAX(0.15, duration) delay:0 options:opts animations:^{
        [self.view layoutIfNeeded];
    } completion:^(__unused BOOL finished) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (strongSelf.mode == RCAssistantOverlayModeChat) {
            [strongSelf scrollChatToBottomAnimated:NO];
        }
    }];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self updateChatHeight];
}

#pragma mark - Execution & Rendering

- (void)submitUtterance:(NSString *)rawUtterance {
    NSString *utterance = [rawUtterance stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (!utterance.length) return;
    if (!g_executor) return;

    BOOL chat = (self.mode == RCAssistantOverlayModeChat);
    [self cancelAutoDismissTimer];
    [self cancelSilenceTimer];
    [self stopDictationWaitSeconds:0.0];
    if (!chat) [self.textField resignFirstResponder];

    NSUInteger gen = ++self.requestGeneration;
    self.uiState = RCAssistantUIStateThinking;
    self.statusLabel.text = @"Thinking…";
    if (chat) {
        self.voiceSection.hidden = YES;
        self.resultSection.hidden = YES;
        self.chatSection.hidden = NO;
        self.routinesScroll.hidden = YES;
        self.textField.text = @"";
        // Clear the spoken turn so the mic can restart listening for the next one
        self.liveTranscript = @"";
        self.receivedSpeech = NO;
        [self appendChatMessage:@{ @"role": @"user", @"text": utterance }];
    } else {
        self.voiceSection.hidden = NO;
        self.resultSection.hidden = YES;
        self.routinesScroll.hidden = YES;
        self.transcriptLabel.textColor = [UIColor labelColor];
        self.transcriptLabel.text = utterance;
    }
    [self updateOrbAppearance];
    [self updateSendButtonState];

    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSDictionary *resp = g_executor(utterance) ?: @{ @"ok": @NO, @"error": @"No response" };
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf || strongSelf.dismissed || strongSelf.requestGeneration != gen) return;
            [strongSelf renderResponse:resp];
        });
    });
}

- (UIView *)stepRowForStep:(NSDictionary *)step {
    NSString *summary = [step[@"summary"] isKindOfClass:[NSString class]] ? step[@"summary"] : @"";
    NSString *cmd = [step[@"command"] isKindOfClass:[NSString class]] ? step[@"command"] : @"";
    NSString *stepOut = [step[@"output"] isKindOfClass:[NSString class]] ? step[@"output"] : @"";
    BOOL stepErr = [stepOut hasPrefix:@"Error:"];

    UIStackView *row = [[UIStackView alloc] init];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.alignment = UIStackViewAlignmentFirstBaseline;
    row.spacing = 6.0;

    UILabel *dot = [[UILabel alloc] init];
    dot.text = stepErr ? @"✕" : @"●";
    dot.font = [UIFont systemFontOfSize:11.0 weight:UIFontWeightBold];
    dot.textColor = stepErr ? [UIColor systemRedColor] : RCAOSuccess();
    [dot setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    [row addArrangedSubview:dot];

    UILabel *label = [[UILabel alloc] init];
    NSMutableAttributedString *attr = [[NSMutableAttributedString alloc]
        initWithString:(summary.length ? summary : cmd)
            attributes:@{
                NSFontAttributeName: [UIFont systemFontOfSize:13.0 weight:UIFontWeightMedium],
                NSForegroundColorAttributeName: [UIColor labelColor],
            }];
    if (cmd.length && ![summary isEqualToString:cmd]) {
        [attr appendAttributedString:[[NSAttributedString alloc]
            initWithString:[NSString stringWithFormat:@"  %@", cmd]
                attributes:@{
                    NSFontAttributeName: [UIFont monospacedSystemFontOfSize:11.5 weight:UIFontWeightRegular],
                    NSForegroundColorAttributeName: [UIColor secondaryLabelColor],
                }]];
    }
    label.attributedText = attr;
    label.numberOfLines = 0;
    [row addArrangedSubview:label];
    return row;
}

- (void)renderResponse:(NSDictionary *)resp {
    BOOL ok = [resp[@"ok"] boolValue];
    NSArray *steps = [resp[@"steps"] isKindOfClass:[NSArray class]] ? resp[@"steps"] : @[];
    NSString *reply = [resp[@"spokenReply"] isKindOfClass:[NSString class]] ? resp[@"spokenReply"] : @"";
    NSString *err = [resp[@"error"] isKindOfClass:[NSString class]] ? resp[@"error"] : @"";
    NSArray *alts = [resp[@"alternatives"] isKindOfClass:[NSArray class]] ? resp[@"alternatives"] : @[];

    if (self.mode == RCAssistantOverlayModeChat) {
        [self renderChatResponseWithOK:ok steps:steps reply:reply error:err alternatives:alts];
        return;
    }

    if (ok && RCAssistantShouldDismissImmediatelyForSteps(steps)) {
        [[[UINotificationFeedbackGenerator alloc] init] notificationOccurred:UINotificationFeedbackTypeSuccess];
        [self dismissAnimated:YES];
        return;
    }

    self.uiState = ok ? RCAssistantUIStateResult : RCAssistantUIStateError;
    self.voiceSection.hidden = YES;
    self.resultSection.hidden = NO;
    self.routinesScroll.hidden = YES;
    self.statusLabel.text = ok ? @"Done" : @"Couldn't run";
    [self updateOrbAppearance];
    [self updateSendButtonState];

    self.replyLabel.textColor = ok ? [UIColor labelColor] : RCAOErrorText();
    self.replyLabel.text = reply.length ? reply : (err.length ? err : (ok ? @"Done" : @"Couldn't understand that."));

    for (UIView *sub in [self.stepsStack.arrangedSubviews copy]) {
        [self.stepsStack removeArrangedSubview:sub];
        [sub removeFromSuperview];
    }

    for (NSDictionary *step in steps) {
        if (![step isKindOfClass:[NSDictionary class]]) continue;
        [self.stepsStack addArrangedSubview:[self stepRowForStep:step]];
    }

    for (UIView *sub in [self.alternativesStack.arrangedSubviews copy]) {
        [self.alternativesStack removeArrangedSubview:sub];
        [sub removeFromSuperview];
    }
    if (!ok && alts.count > 0) {
        for (NSDictionary *alt in alts) {
            if (![alt isKindOfClass:[NSDictionary class]]) continue;
            NSString *name = [alt[@"name"] isKindOfClass:[NSString class]] ? alt[@"name"] : @"";
            if (!name.length) continue;
            UIButton *chip = [UIButton buttonWithType:UIButtonTypeSystem];
            [chip setTitle:name forState:UIControlStateNormal];
            [chip setTitleColor:[UIColor labelColor] forState:UIControlStateNormal];
            chip.titleLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightMedium];
            chip.backgroundColor = RCAOChipBlue();
            chip.contentEdgeInsets = UIEdgeInsetsMake(6, 12, 6, 12);
            chip.layer.cornerRadius = 15.0;
            [chip addTarget:self action:@selector(alternativeChipTapped:) forControlEvents:UIControlEventTouchUpInside];
            [self.alternativesStack addArrangedSubview:chip];
        }
        self.alternativesScroll.hidden = (self.alternativesStack.arrangedSubviews.count == 0);
    } else {
        self.alternativesScroll.hidden = YES;
    }

    if (ok) {
        self.textField.text = @"";
        [self updateSendButtonState];
        [[[UINotificationFeedbackGenerator alloc] init] notificationOccurred:UINotificationFeedbackTypeSuccess];
        if (RCAssistantShouldAutoDismissForSteps(steps)) {
            [self scheduleAutoDismissAfter:2.2];
        }
    } else {
        [[[UINotificationFeedbackGenerator alloc] init] notificationOccurred:UINotificationFeedbackTypeError];
    }
}

#pragma mark - Chat

- (void)renderChatResponseWithOK:(BOOL)ok
                           steps:(NSArray *)steps
                           reply:(NSString *)reply
                           error:(NSString *)err
                    alternatives:(NSArray *)alts {
    NSString *text = reply.length ? reply : (err.length ? err : (ok ? @"Done" : @"Couldn't understand that."));
    NSMutableDictionary<NSString *, id> *message = [@{
        @"role": @"assistant",
        @"text": text,
        @"ok": @(ok),
    } mutableCopy];
    if (steps.count) message[@"steps"] = steps;
    if (!ok && alts.count) message[@"alternatives"] = alts;
    [self appendChatMessage:[message copy]];

    self.uiState = ok ? RCAssistantUIStateResult : RCAssistantUIStateError;
    self.statusLabel.text = ok ? @"" : @"Couldn't run";
    [self updateOrbAppearance];
    [self updateSendButtonState];
    if (ok) {
        [[[UINotificationFeedbackGenerator alloc] init] notificationOccurred:UINotificationFeedbackTypeSuccess];
    } else {
        [[[UINotificationFeedbackGenerator alloc] init] notificationOccurred:UINotificationFeedbackTypeError];
    }
    // A voice chat keeps the mic on: listen again for the next command after this reply
    if (self.voiceChatActive && self.mode == RCAssistantOverlayModeChat && !self.dismissed) {
        self.liveTranscript = @"";
        self.receivedSpeech = NO;
        self.textField.text = @"";
        [self updateSendButtonState];
        self.statusLabel.text = @"Listening…";
        [self startDictation];
    }
}

- (void)appendChatMessage:(NSDictionary<NSString *, id> *)message {
    [self.chatMessages addObject:message];
    if (self.chatMessages.count > RCAssistantChatMaxMessages) {
        [self.chatMessages removeObjectsInRange:NSMakeRange(0, self.chatMessages.count - RCAssistantChatMaxMessages)];
    }
    [self rebuildChatTranscriptScrollToBottom:YES];
    [self updateRoutineVisibility];
}

- (void)rebuildChatTranscriptScrollToBottom:(BOOL)animated {
    for (UIView *sub in [self.chatStack.arrangedSubviews copy]) {
        [self.chatStack removeArrangedSubview:sub];
        [sub removeFromSuperview];
    }
    if (self.chatMessages.count == 0) {
        [self.chatStack addArrangedSubview:[self chatIntroView]];
    } else {
        for (NSDictionary *message in self.chatMessages) {
            if (![message isKindOfClass:[NSDictionary class]]) continue;
            [self.chatStack addArrangedSubview:[self chatBubbleForMessage:message]];
        }
    }
    [self updateChatHeight];
    [self.view layoutIfNeeded];
    [self scrollChatToBottomAnimated:animated];
}

- (void)scrollChatToBottomAnimated:(BOOL)animated {
    CGFloat bottom = MAX(0.0, self.chatScroll.contentSize.height - self.chatScroll.bounds.size.height);
    [self.chatScroll setContentOffset:CGPointMake(0.0, bottom) animated:animated];
}

- (void)updateChatHeight {
    if (self.mode != RCAssistantOverlayModeChat || self.chatSection.hidden) return;
    CGFloat viewWidth = self.view.bounds.size.width;
    CGFloat viewHeight = self.view.bounds.size.height;
    if (viewWidth < 120.0 || viewHeight < 120.0) return;

    // The card is 16 in from each side of its content, and up to 520 wide
    CGFloat width = MIN(viewWidth - 60.0, 488.0);
    CGSize fit = [self.chatStack systemLayoutSizeFittingSize:CGSizeMake(width, 0.0)
                               withHorizontalFittingPriority:UILayoutPriorityRequired
                                     verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
    // Leave room for the header, the composer and the space the keyboard takes
    CGFloat room = viewHeight - self.keyboardOverlap - 190.0;
    CGFloat maxHeight = MAX(96.0, MIN(340.0, room));
    CGFloat height = MIN(MAX(ceil(fit.height), 64.0), maxHeight);
    if (fabs(self.chatHeightConstraint.constant - height) < 0.5) return;
    self.chatHeightConstraint.constant = height;
}

- (UIView *)chatIntroView {
    UIView *wrapper = [[UIView alloc] init];
    wrapper.translatesAutoresizingMaskIntoConstraints = NO;

    UIStackView *column = [[UIStackView alloc] init];
    column.axis = UILayoutConstraintAxisVertical;
    column.spacing = 5.0;
    column.translatesAutoresizingMaskIntoConstraints = NO;
    [wrapper addSubview:column];

    UILabel *title = [[UILabel alloc] init];
    title.text = @"Chat with RC Assistant";
    title.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightSemibold];
    title.textColor = [UIColor labelColor];
    title.numberOfLines = 0;
    [column addArrangedSubview:title];

    UILabel *body = [[UILabel alloc] init];
    body.text = self.isLocked
        ? @"Tap the mic and speak. Your conversation stays here until you start a new one."
        : @"Ask anything below, or tap the mic. Your conversation stays here until you start a new one.";
    body.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightRegular];
    body.textColor = [UIColor secondaryLabelColor];
    body.numberOfLines = 0;
    [column addArrangedSubview:body];

    [NSLayoutConstraint activateConstraints:@[
        [column.topAnchor constraintEqualToAnchor:wrapper.topAnchor constant:4.0],
        [column.bottomAnchor constraintEqualToAnchor:wrapper.bottomAnchor constant:-4.0],
        [column.leadingAnchor constraintEqualToAnchor:wrapper.leadingAnchor],
        [column.trailingAnchor constraintEqualToAnchor:wrapper.trailingAnchor],
    ]];
    return wrapper;
}

- (UIView *)chatBubbleForMessage:(NSDictionary<NSString *, id> *)message {
    BOOL user = [message[@"role"] isEqualToString:@"user"];
    BOOL ok = [message[@"ok"] boolValue];

    UIView *wrapper = [[UIView alloc] init];
    wrapper.translatesAutoresizingMaskIntoConstraints = NO;

    UIView *bubble = [[UIView alloc] init];
    bubble.translatesAutoresizingMaskIntoConstraints = NO;
    bubble.layer.cornerRadius = 16.0;
    if (@available(iOS 13.0, *)) {
        bubble.layer.cornerCurve = kCACornerCurveContinuous;
    }
    bubble.backgroundColor = user ? RCAOUserBubble() : RCAOFill(0.10, 0.08);
    [wrapper addSubview:bubble];

    UIStackView *body = [[UIStackView alloc] init];
    body.axis = UILayoutConstraintAxisVertical;
    body.spacing = 6.0;
    body.translatesAutoresizingMaskIntoConstraints = NO;
    [bubble addSubview:body];

    NSString *text = [message[@"text"] isKindOfClass:[NSString class]] ? message[@"text"] : @"";
    UILabel *label = [[UILabel alloc] init];
    label.text = text;
    label.numberOfLines = 0;
    if (user) {
        label.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightMedium];
        label.textColor = [UIColor whiteColor];
    } else {
        label.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightRegular];
        label.textColor = ok ? [UIColor labelColor] : RCAOErrorText();
    }
    [body addArrangedSubview:label];

    NSArray *steps = [message[@"steps"] isKindOfClass:[NSArray class]] ? message[@"steps"] : @[];
    for (NSDictionary *step in steps) {
        if (![step isKindOfClass:[NSDictionary class]]) continue;
        [body addArrangedSubview:[self stepRowForStep:step]];
    }

    NSArray *alts = [message[@"alternatives"] isKindOfClass:[NSArray class]] ? message[@"alternatives"] : @[];
    for (NSDictionary *alt in alts) {
        if (![alt isKindOfClass:[NSDictionary class]]) continue;
        NSString *name = [alt[@"name"] isKindOfClass:[NSString class]] ? alt[@"name"] : @"";
        if (!name.length) continue;
        UIButton *chip = [UIButton buttonWithType:UIButtonTypeSystem];
        [chip setTitle:name forState:UIControlStateNormal];
        [chip setTitleColor:[UIColor labelColor] forState:UIControlStateNormal];
        chip.titleLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightMedium];
        chip.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
        chip.contentEdgeInsets = UIEdgeInsetsMake(6, 10, 6, 10);
        chip.backgroundColor = RCAOChipBlue();
        chip.layer.cornerRadius = 12.0;
        [chip addTarget:self action:@selector(alternativeChipTapped:) forControlEvents:UIControlEventTouchUpInside];
        [body addArrangedSubview:chip];
    }

    [NSLayoutConstraint activateConstraints:@[
        [bubble.topAnchor constraintEqualToAnchor:wrapper.topAnchor],
        [bubble.bottomAnchor constraintEqualToAnchor:wrapper.bottomAnchor],
        [body.topAnchor constraintEqualToAnchor:bubble.topAnchor constant:9.0],
        [body.bottomAnchor constraintEqualToAnchor:bubble.bottomAnchor constant:-9.0],
        [body.leadingAnchor constraintEqualToAnchor:bubble.leadingAnchor constant:12.0],
        [body.trailingAnchor constraintEqualToAnchor:bubble.trailingAnchor constant:-12.0],
    ]];
    if (user) {
        [NSLayoutConstraint activateConstraints:@[
            [bubble.trailingAnchor constraintEqualToAnchor:wrapper.trailingAnchor],
            [bubble.leadingAnchor constraintGreaterThanOrEqualToAnchor:wrapper.leadingAnchor constant:44.0],
        ]];
    } else {
        [NSLayoutConstraint activateConstraints:@[
            [bubble.leadingAnchor constraintEqualToAnchor:wrapper.leadingAnchor],
            [bubble.trailingAnchor constraintLessThanOrEqualToAnchor:wrapper.trailingAnchor constant:-18.0],
        ]];
    }
    return wrapper;
}

#pragma mark - Timers

- (void)invalidateTimers {
    [self cancelSilenceTimer];
    [self cancelAutoDismissTimer];
}

- (void)cancelSilenceTimer {
    [self.silenceTimer invalidate];
    self.silenceTimer = nil;
}

- (void)scheduleSilenceTimer {
    [self cancelSilenceTimer];
    if (self.autoSendSilenceSeconds <= 0.0 || !self.receivedSpeech || !self.dictating) return;
    __weak typeof(self) weakSelf = self;
    self.silenceTimer = [NSTimer scheduledTimerWithTimeInterval:self.autoSendSilenceSeconds repeats:NO block:^(__unused NSTimer *t) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf || strongSelf.dismissed || !strongSelf.dictating) return;
        [strongSelf finishDictationAndSubmit];
    }];
}

- (void)cancelAutoDismissTimer {
    [self.autoDismissTimer invalidate];
    self.autoDismissTimer = nil;
}

- (void)scheduleAutoDismissAfter:(NSTimeInterval)seconds {
    [self cancelAutoDismissTimer];
    __weak typeof(self) weakSelf = self;
    self.autoDismissTimer = [NSTimer scheduledTimerWithTimeInterval:seconds repeats:NO block:^(__unused NSTimer *t) {
        [weakSelf dismissAnimated:YES];
    }];
}

#pragma mark - Dictation Bridge (rc-dictate)

- (void)finishDictationAndSubmit {
    if (self.submittingDictation) return;
    self.submittingDictation = YES;
    [self cancelSilenceTimer];
    self.statusLabel.text = @"Finishing…";
    [self stopDictationWaitSeconds:0.8];
    NSString *finalText = [self.liveTranscript stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    self.submittingDictation = NO;
    if (finalText.length > 0) {
        [self submitUtterance:finalText];
    } else {
        self.statusLabel.text = @"No speech heard";
        [self updateOrbAppearance];
        if (self.voiceChatActive && self.mode == RCAssistantOverlayModeChat && !self.dismissed) {
            self.liveTranscript = @"";
            self.receivedSpeech = NO;
            self.statusLabel.text = @"Listening…";
            [self startDictation];
        }
    }
}

- (void)startDictation {
    if (self.dismissed) return;
    NSString *toolPath = rc_tool_path(@"rc-dictate");
    if (!toolPath) {
        SRLogMin(@"[RCAssistantOverlay] rc-dictate not found");
        [self fallbackToTypeWithHint:@"Mic unavailable — type a command"];
        return;
    }

    [self stopDictationWaitSeconds:0.0];

    int inPipe[2] = { -1, -1 };
    int outPipe[2] = { -1, -1 };
    if (pipe(inPipe) != 0) {
        [self fallbackToTypeWithHint:@"Mic unavailable — type a command"];
        return;
    }
    if (pipe(outPipe) != 0) {
        close(inPipe[0]);
        close(inPipe[1]);
        [self fallbackToTypeWithHint:@"Mic unavailable — type a command"];
        return;
    }

    int devNull = open("/dev/null", O_WRONLY);
    rc_ao_move_fd_above_stdio(&inPipe[0]);
    rc_ao_move_fd_above_stdio(&inPipe[1]);
    rc_ao_move_fd_above_stdio(&outPipe[0]);
    rc_ao_move_fd_above_stdio(&outPipe[1]);
    rc_ao_move_fd_above_stdio(&devNull);

    posix_spawn_file_actions_t actions;
    posix_spawn_file_actions_init(&actions);
    posix_spawn_file_actions_adddup2(&actions, inPipe[0], STDIN_FILENO);
    posix_spawn_file_actions_adddup2(&actions, outPipe[1], STDOUT_FILENO);
    if (devNull >= 0) {
        posix_spawn_file_actions_adddup2(&actions, devNull, STDERR_FILENO);
        if (devNull > STDERR_FILENO) posix_spawn_file_actions_addclose(&actions, devNull);
    }
    if (inPipe[0] > STDERR_FILENO) posix_spawn_file_actions_addclose(&actions, inPipe[0]);
    if (inPipe[1] > STDERR_FILENO) posix_spawn_file_actions_addclose(&actions, inPipe[1]);
    if (outPipe[0] > STDERR_FILENO) posix_spawn_file_actions_addclose(&actions, outPipe[0]);
    if (outPipe[1] > STDERR_FILENO) posix_spawn_file_actions_addclose(&actions, outPipe[1]);

    char *argv[] = { (char *)toolPath.fileSystemRepresentation, NULL };
    pid_t pid = -1;
    int err = rc_ao_posix_spawn(&pid, argv[0], &actions, argv, environ);
    posix_spawn_file_actions_destroy(&actions);
    if (devNull >= 0) close(devNull);
    close(inPipe[0]);
    close(outPipe[1]);

    if (err != 0 || pid <= 0) {
        SRLogMin(@"[RCAssistantOverlay] Failed to spawn rc-dictate: %d", err);
        close(inPipe[1]);
        close(outPipe[0]);
        [self fallbackToTypeWithHint:@"Mic unavailable — type a command"];
        return;
    }

#ifdef F_SETNOSIGPIPE
    fcntl(inPipe[1], F_SETNOSIGPIPE, 1);
#endif

    NSUInteger gen = 0;
    @synchronized (self.dictateLock) {
        self.dictateGeneration++;
        gen = self.dictateGeneration;
        self.dictatePid = pid;
        self.dictateInFd = inPipe[1];
    }

    self.dictating = YES;
    [self updateOrbAppearance];

    int readFd = outPipe[0];
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSMutableData *buf = [NSMutableData data];
        char chunk[2048];
        while (true) {
            ssize_t n = read(readFd, chunk, sizeof(chunk));
            if (n < 0 && errno == EINTR) continue;
            if (n <= 0) break;
            [buf appendBytes:chunk length:(NSUInteger)n];
            while (true) {
                const uint8_t *bytes = buf.bytes;
                NSUInteger len = buf.length;
                NSUInteger nl = NSNotFound;
                for (NSUInteger i = 0; i < len; i++) {
                    if (bytes[i] == '\n') { nl = i; break; }
                }
                if (nl == NSNotFound) break;
                NSData *lineData = [buf subdataWithRange:NSMakeRange(0, nl)];
                [buf replaceBytesInRange:NSMakeRange(0, nl + 1) withBytes:NULL length:0];
                if (lineData.length == 0) continue;
                id parsed = [NSJSONSerialization JSONObjectWithData:lineData options:0 error:nil];
                if (![parsed isKindOfClass:[NSDictionary class]]) continue;
                NSDictionary *event = parsed;
                dispatch_async(dispatch_get_main_queue(), ^{
                    __strong typeof(weakSelf) strongSelf = weakSelf;
                    if (!strongSelf) return;
                    [strongSelf handleDictateEvent:event generation:gen];
                });
            }
        }
        close(readFd);
        int status = 0;
        waitpid(pid, &status, 0);
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) strongSelf = weakSelf;
            if (!strongSelf) return;
            @synchronized (strongSelf.dictateLock) {
                if (strongSelf.dictateGeneration == gen) {
                    strongSelf.dictatePid = -1;
                    if (strongSelf.dictateInFd >= 0) {
                        close(strongSelf.dictateInFd);
                        strongSelf.dictateInFd = -1;
                    }
                    strongSelf.dictating = NO;
                    [strongSelf updateOrbAppearance];
                }
            }
        });
    });
}

- (void)handleDictateEvent:(NSDictionary *)event generation:(NSUInteger)gen {
    @synchronized (self.dictateLock) {
        if (self.dictateGeneration != gen) return;
    }
    if (self.dismissed) return;

    NSString *type = [event[@"type"] description] ?: @"";
    if ([type isEqualToString:@"level"]) {
        if (!self.dictating) return;
        double clamped = MIN(1.0, MAX(0.0, [event[@"v"] doubleValue]));
        CGFloat innerScale = 1.0 + (CGFloat)clamped * 0.34;
        CGFloat outerScale = 1.0 + (CGFloat)clamped * 0.56;
        [UIView animateWithDuration:0.08 animations:^{
            self.micPulseInner.transform = CGAffineTransformMakeScale(innerScale, innerScale);
            self.micPulseOuter.transform = CGAffineTransformMakeScale(outerScale, outerScale);
            self.micPulseInner.alpha = 0.25 + (CGFloat)clamped * 0.45;
            self.micPulseOuter.alpha = 0.14 + (CGFloat)clamped * 0.38;
        }];
    } else if ([type isEqualToString:@"partial"] || [type isEqualToString:@"final"]) {
        NSString *speech = [event[@"text"] isKindOfClass:[NSString class]] ? event[@"text"] : @"";
        if (!speech.length) return;
        self.receivedSpeech = YES;
        self.liveTranscript = speech;
        self.transcriptLabel.textColor = [UIColor labelColor];
        self.transcriptLabel.text = speech;
        if (self.mode == RCAssistantOverlayModeChat) {
            self.textField.text = speech;
            [self updateSendButtonState];
        } else {
            self.routinesScroll.hidden = YES;
        }
        if ([type isEqualToString:@"partial"]) {
            [self scheduleSilenceTimer];
        }
    } else if ([type isEqualToString:@"error"]) {
        NSString *msg = [event[@"message"] description] ?: @"Mic error";
        SRLogMin(@"[RCAssistantOverlay] Dictation error: %@", msg);
        [self fallbackToTypeWithHint:@"Mic unavailable — type a command"];
    }
}

- (void)fallbackToTypeWithHint:(NSString *)hint {
    [self stopDictationWaitSeconds:0.0];
    [self cancelSilenceTimer];
    self.voiceChatActive = NO;
    if (self.mode == RCAssistantOverlayModeChat) {
        self.uiState = RCAssistantUIStateIdle;
        self.statusLabel.text = hint;
        self.textField.text = @"";
        [self updateSendButtonState];
        [self updateOrbAppearance];
        [self updateRoutineVisibility];
        if (!self.isLocked) {
            [self.textField becomeFirstResponder];
        }
        return;
    }
    self.mode = RCAssistantOverlayModeType;
    self.uiState = RCAssistantUIStateIdle;
    self.voiceSection.hidden = YES;
    self.resultSection.hidden = NO;
    self.alternativesScroll.hidden = YES;
    for (UIView *sub in [self.stepsStack.arrangedSubviews copy]) {
        [self.stepsStack removeArrangedSubview:sub];
        [sub removeFromSuperview];
    }
    self.replyLabel.textColor = [UIColor secondaryLabelColor];
    self.replyLabel.text = hint;
    self.statusLabel.text = @"";
    [self updateOrbAppearance];
    [self updateRoutineVisibility];
    if (!self.isLocked) {
        [self.textField becomeFirstResponder];
    }
}

- (void)stopDictationWaitSeconds:(NSTimeInterval)waitSeconds {
    pid_t pid = -1;
    int inFd = -1;
    @synchronized (self.dictateLock) {
        pid = self.dictatePid;
        inFd = self.dictateInFd;
        self.dictateInFd = -1;
        if (waitSeconds <= 0.0) {
            self.dictateGeneration++;
            self.dictatePid = -1;
        }
    }
    if (inFd >= 0) {
        const char *stopMsg = "stop\n";
        (void)write(inFd, stopMsg, 5);
        close(inFd);
    }
    if (pid > 0) {
        if (waitSeconds > 0.0) {
            CFAbsoluteTime deadline = CFAbsoluteTimeGetCurrent() + waitSeconds;
            while (CFAbsoluteTimeGetCurrent() < deadline) {
                pid_t curPid = -1;
                @synchronized (self.dictateLock) {
                    curPid = self.dictatePid;
                }
                if (curPid <= 0) {
                    pid = -1;
                    break;
                }
                [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
                                         beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
            }
            [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
                                     beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
        }
        if (pid > 0) {
            kill(pid, SIGTERM);
            @synchronized (self.dictateLock) {
                self.dictateGeneration++;
                self.dictatePid = -1;
            }
        }
    }
    self.dictating = NO;
}

#pragma mark - Dismiss

- (void)dismissAnimated:(BOOL)animated {
    if (self.dismissed) return;
    self.dismissed = YES;
    self.voiceChatActive = NO;
    [self invalidateTimers];
    [self stopDictationWaitSeconds:0.0];
    [self.textField resignFirstResponder];

    RCAssistantOverlayWindow *win = self.window;
    void (^cleanup)(void) = ^{
        win.hidden = YES;
        self.window = nil;
        if (self.onDismiss) self.onDismiss();
    };
    if (!animated) {
        cleanup();
        return;
    }
    [UIView animateWithDuration:0.18 delay:0 options:UIViewAnimationOptionCurveEaseIn animations:^{
        self.dimView.alpha = 0.0;
        self.cardContainer.alpha = 0.0;
        self.cardContainer.transform = CGAffineTransformMakeTranslation(0, 40);
    } completion:^(__unused BOOL finished) {
        cleanup();
    }];
}

@end

static RCAssistantOverlayController *g_activeOverlay = nil;

void RCAssistantOverlayShow(RCAssistantOverlayMode mode, NSString * _Nullable initialUtterance) {
    dispatch_block_t work = ^{
        RCMenuWakeScreenIfOff();
        if (g_activeOverlay && !g_activeOverlay.dismissed) {
            if (initialUtterance.length) {
                [g_activeOverlay presentWithMode:mode initialUtterance:initialUtterance];
            } else {
                [g_activeOverlay switchToMode:mode];
            }
            return;
        }
        UIWindowScene *scene = RCAssistantOverlayWindowScene();
        RCAssistantOverlayWindow *window = scene
            ? [[RCAssistantOverlayWindow alloc] initWithWindowScene:scene]
            : [[RCAssistantOverlayWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
        window.frame = [UIScreen mainScreen].bounds;
        window.windowLevel = UIWindowLevelAlert + 2600.0;
        window.backgroundColor = [UIColor clearColor];

        RCAssistantOverlayController *vc = [[RCAssistantOverlayController alloc] init];
        vc.window = window;
        __weak typeof(vc) weakVC = vc;
        vc.onDismiss = ^{
            if (g_activeOverlay == weakVC) g_activeOverlay = nil;
        };
        g_activeOverlay = vc;
        window.rootViewController = vc;
        [window makeKeyAndVisible];
        [vc presentWithMode:mode initialUtterance:initialUtterance];
    };
    if ([NSThread isMainThread]) work();
    else dispatch_async(dispatch_get_main_queue(), work);
}

void RCAssistantOverlayDismiss(void) {
    dispatch_block_t work = ^{
        [g_activeOverlay dismissAnimated:YES];
    };
    if ([NSThread isMainThread]) work();
    else dispatch_async(dispatch_get_main_queue(), work);
}

BOOL RCAssistantOverlayIsVisible(void) {
    return (g_activeOverlay != nil && !g_activeOverlay.dismissed);
}
