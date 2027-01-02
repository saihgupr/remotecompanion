#import "RCScanViewController.h"
#import "RCScanOCR.h"
#import "RCToastPill.h"
#import <AVFoundation/AVFoundation.h>
#import <PhotosUI/PhotosUI.h>
#import <CoreMedia/CoreMedia.h>
#import <QuartzCore/QuartzCore.h>
#import <math.h>

static NSString *const kRCScanPrefLangCorrect = @"RCScanLanguageCorrection";

@interface RCScanViewController () <AVCaptureVideoDataOutputSampleBufferDelegate, AVCapturePhotoCaptureDelegate, PHPickerViewControllerDelegate> {
    RCScanMode _initialMode;
    BOOL _showingReview;
    BOOL _languageCorrection;
    BOOL _finished;
    BOOL _openedInitialPicker;
    BOOL _cameraRunning;
    BOOL _capturingPhoto;
    BOOL _torchOn;
    BOOL _has2xLens;
    BOOL _using2xLens;
    BOOL _copyingOut;
    CGFloat _zoom1xFactor;
    CGFloat _zoom2xFactor;
    NSTimeInterval _lastLiveSubmit;
    CGSize _lastLiveFrameSize;
    BOOL _isDragging;
    CGPoint _dragStart;
    CGPoint _dragCurrent;
    UITouch *_activeTouch;
}

// Camera pipeline
@property (nonatomic, strong) dispatch_queue_t sessionQueue;
@property (nonatomic, strong) dispatch_queue_t videoOutputQueue;
@property (nonatomic, strong) AVCaptureSession *captureSession;
@property (nonatomic, strong) AVCaptureDevice *videoDevice;
@property (nonatomic, strong) AVCaptureVideoDataOutput *videoOutput;
@property (nonatomic, strong) AVCapturePhotoOutput *photoOutput;
@property (nonatomic, strong) AVCaptureVideoPreviewLayer *previewLayer;
@property (nonatomic, strong) UIView *cameraContainerView;
@property (nonatomic, strong) UIView *liveBoxLayerContainer;

// Permission / empty camera state
@property (nonatomic, strong) UIView *permissionOverlay;

// Review (frozen frame / picked photo)
@property (nonatomic, strong) UIView *reviewContainerView;
@property (nonatomic, strong) UIImageView *reviewImageView;
@property (nonatomic, strong) UIView *reviewBoxesView;
@property (nonatomic, strong) CAShapeLayer *dimLayer;
@property (nonatomic, strong) CAShapeLayer *selectionBorderLayer;
@property (nonatomic, strong) UIImage *reviewImage;
@property (nonatomic, strong) NSArray<RCScanTextLine *> *liveLines;
@property (nonatomic, strong) NSArray<CALayer *> *liveBoxLayers;
@property (nonatomic, strong) NSArray<RCScanTextLine *> *reviewLines;
@property (nonatomic, strong) NSArray<CALayer *> *reviewBoxLayers;

// Shared chrome
@property (nonatomic, strong) UIButton *closeButton;
@property (nonatomic, strong) UIButton *torchButton;
@property (nonatomic, strong) UIButton *correctToggleButton;
@property (nonatomic, strong) UIView *bottomBar;
@property (nonatomic, strong) UIButton *photoButton;
@property (nonatomic, strong) UIButton *shutterButton;
@property (nonatomic, strong) UIButton *grabAllButton;
@property (nonatomic, strong) UIButton *retakeButton;
@property (nonatomic, strong) UIButton *zoomButton;
@property (nonatomic, strong) UILabel *hintLabel;
@property (nonatomic, strong) RCToastPillView *toastPill;

@end

@implementation RCScanViewController

- (instancetype)initWithMode:(RCScanMode)mode {
    if ((self = [super init])) {
        _initialMode = mode;
        _sessionQueue = dispatch_queue_create("com.saihgupr.remotecompanion.scan.session", DISPATCH_QUEUE_SERIAL);
        _videoOutputQueue = dispatch_queue_create("com.saihgupr.remotecompanion.scan.video", DISPATCH_QUEUE_SERIAL);
        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        _languageCorrection = ([defaults objectForKey:kRCScanPrefLangCorrect] == nil)
            ? YES
            : [defaults boolForKey:kRCScanPrefLangCorrect];
        self.modalPresentationStyle = UIModalPresentationFullScreen;
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    AVCaptureSession *session = _captureSession;
    AVCaptureDevice *dev = _videoDevice;
    if (session && session.running) {
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
            if (dev.hasTorch && dev.torchMode != AVCaptureTorchModeOff && [dev lockForConfiguration:nil]) {
                dev.torchMode = AVCaptureTorchModeOff;
                [dev unlockForConfiguration];
            }
            [session stopRunning];
        });
    }
}

- (BOOL)prefersStatusBarHidden {
    return YES;
}

- (UIStatusBarStyle)preferredStatusBarStyle {
    return UIStatusBarStyleLightContent;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];

    [self buildCameraViews];
    [self buildReviewViews];
    [self buildChrome];
    [self updateControlsForCurrentState];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(handleEnterBackground)
                                                 name:UIApplicationDidEnterBackgroundNotification
                                               object:nil];

    if (_initialMode == RCScanModeCamera) {
        [self ensureCameraPermissionAndStart];
    }
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (_initialMode == RCScanModePhoto && !_openedInitialPicker && !_showingReview && !_finished) {
        _openedInitialPicker = YES;
        [self presentPhotoPicker];
    } else if (_initialMode == RCScanModeCamera && !_showingReview && self.captureSession && !_cameraRunning) {
        [self startCameraSession];
    }
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self stopCameraSessionAndTorch];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect bounds = self.view.bounds;
    self.cameraContainerView.frame = bounds;
    self.previewLayer.frame = bounds;
    self.liveBoxLayerContainer.frame = bounds;
    self.reviewContainerView.frame = bounds;
    self.reviewImageView.frame = bounds;
    self.reviewBoxesView.frame = bounds;
    self.dimLayer.frame = bounds;
    self.selectionBorderLayer.frame = bounds;
    if (self.permissionOverlay) self.permissionOverlay.frame = bounds;

    UIEdgeInsets safe = self.view.safeAreaInsets;
    CGFloat topY = MAX(safe.top, 12.0) + 8.0;
    CGFloat btnSize = 40.0;

    self.closeButton.frame = CGRectMake(16.0, topY, btnSize, btnSize);

    CGFloat rightX = bounds.size.width - 16.0;
    CGFloat correctW = 68.0;
    rightX -= correctW;
    self.correctToggleButton.frame = CGRectMake(rightX, topY, correctW, btnSize);
    if (!self.torchButton.hidden) {
        rightX -= (btnSize + 10.0);
        self.torchButton.frame = CGRectMake(rightX, topY, btnSize, btnSize);
    }

    CGFloat bottomPad = MAX(safe.bottom, 16.0);
    CGFloat barH = 92.0;
    self.bottomBar.frame = CGRectMake(0, bounds.size.height - barH - bottomPad, bounds.size.width, barH);
    self.hintLabel.frame = CGRectMake(24.0, self.bottomBar.frame.origin.y - 34.0, bounds.size.width - 48.0, 24.0);
    self.zoomButton.frame = CGRectMake((bounds.size.width - 42.0) * 0.5, self.hintLabel.frame.origin.y - 50.0, 42.0, 42.0);

    CGFloat midY = barH * 0.5;
    if (_showingReview) {
        self.retakeButton.frame = CGRectMake(20.0, midY - 22.0, 112.0, 44.0);
        CGFloat copyW = MIN(180.0, bounds.size.width - 172.0);
        self.grabAllButton.frame = CGRectMake(bounds.size.width - 20.0 - copyW, midY - 22.0, copyW, 44.0);
    } else {
        self.photoButton.frame = CGRectMake(24.0, midY - 24.0, 48.0, 48.0);
        self.shutterButton.frame = CGRectMake((bounds.size.width - 74.0) * 0.5, midY - 37.0, 74.0, 74.0);
        self.grabAllButton.frame = CGRectMake(bounds.size.width - 128.0, midY - 22.0, 108.0, 44.0);
    }

    [self updateLiveBoxes];
    [self updateReviewBoxes];
    [self positionToastPill];
    [self updateVideoOrientation];
}

#pragma mark - View Construction

- (void)buildCameraViews {
    self.cameraContainerView = [[UIView alloc] initWithFrame:self.view.bounds];
    self.cameraContainerView.backgroundColor = [UIColor blackColor];
    [self.view addSubview:self.cameraContainerView];

    self.liveBoxLayerContainer = [[UIView alloc] initWithFrame:self.view.bounds];
    self.liveBoxLayerContainer.userInteractionEnabled = NO;
    [self.cameraContainerView addSubview:self.liveBoxLayerContainer];
}

- (void)buildReviewViews {
    self.reviewContainerView = [[UIView alloc] initWithFrame:self.view.bounds];
    self.reviewContainerView.backgroundColor = [UIColor blackColor];
    self.reviewContainerView.hidden = YES;
    self.reviewContainerView.multipleTouchEnabled = NO;
    [self.view addSubview:self.reviewContainerView];

    self.reviewImageView = [[UIImageView alloc] initWithFrame:self.view.bounds];
    self.reviewImageView.contentMode = UIViewContentModeScaleAspectFit;
    self.reviewImageView.userInteractionEnabled = NO;
    [self.reviewContainerView addSubview:self.reviewImageView];

    self.reviewBoxesView = [[UIView alloc] initWithFrame:self.view.bounds];
    self.reviewBoxesView.userInteractionEnabled = NO;
    [self.reviewContainerView addSubview:self.reviewBoxesView];

    self.dimLayer = [CAShapeLayer layer];
    self.dimLayer.fillRule = kCAFillRuleEvenOdd;
    self.dimLayer.fillColor = [UIColor colorWithWhite:0 alpha:0.42].CGColor;
    self.dimLayer.hidden = YES;
    [self.reviewContainerView.layer addSublayer:self.dimLayer];

    self.selectionBorderLayer = [CAShapeLayer layer];
    self.selectionBorderLayer.fillColor = [UIColor clearColor].CGColor;
    self.selectionBorderLayer.strokeColor = [UIColor whiteColor].CGColor;
    self.selectionBorderLayer.lineWidth = 1.5;
    self.selectionBorderLayer.shadowColor = [UIColor blackColor].CGColor;
    self.selectionBorderLayer.shadowOpacity = 0.5;
    self.selectionBorderLayer.shadowRadius = 2.0;
    self.selectionBorderLayer.shadowOffset = CGSizeZero;
    self.selectionBorderLayer.hidden = YES;
    [self.reviewContainerView.layer addSublayer:self.selectionBorderLayer];
}

- (UIButton *)glassCircleButtonWithSymbol:(NSString *)symbol fallback:(NSString *)fallback action:(SEL)action {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    btn.backgroundColor = [UIColor colorWithWhite:0 alpha:0.55];
    btn.tintColor = [UIColor whiteColor];
    btn.layer.cornerRadius = 20.0;
    btn.layer.borderWidth = 0.5;
    btn.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.22].CGColor;
    UIImage *img = [UIImage systemImageNamed:symbol] ?: [UIImage systemImageNamed:fallback];
    [btn setImage:img forState:UIControlStateNormal];
    [btn addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return btn;
}

- (void)buildChrome {
    self.closeButton = [self glassCircleButtonWithSymbol:@"xmark" fallback:@"xmark.circle" action:@selector(closeTapped)];
    [self.view addSubview:self.closeButton];

    self.torchButton = [self glassCircleButtonWithSymbol:@"flashlight.off.fill" fallback:@"bolt.slash.fill" action:@selector(torchTapped)];
    self.torchButton.hidden = YES;
    [self.view addSubview:self.torchButton];

    self.correctToggleButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.correctToggleButton.layer.cornerRadius = 20.0;
    self.correctToggleButton.layer.borderWidth = 0.5;
    self.correctToggleButton.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.22].CGColor;
    self.correctToggleButton.titleLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightSemibold];
    [self.correctToggleButton addTarget:self action:@selector(toggleLanguageCorrection) forControlEvents:UIControlEventTouchUpInside];
    [self updateCorrectToggleStyle];
    [self.view addSubview:self.correctToggleButton];

    self.hintLabel = [[UILabel alloc] init];
    self.hintLabel.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightMedium];
    self.hintLabel.textColor = [UIColor colorWithWhite:1 alpha:0.9];
    self.hintLabel.textAlignment = NSTextAlignmentCenter;
    self.hintLabel.shadowColor = [UIColor colorWithWhite:0 alpha:0.65];
    self.hintLabel.shadowOffset = CGSizeMake(0, 1);
    self.hintLabel.userInteractionEnabled = NO;
    [self.view addSubview:self.hintLabel];

    self.zoomButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.zoomButton.layer.cornerRadius = 21.0;
    self.zoomButton.layer.borderWidth = 0.75;
    self.zoomButton.titleLabel.font = [UIFont monospacedDigitSystemFontOfSize:13.0 weight:UIFontWeightBold];
    self.zoomButton.hidden = YES;
    [self.zoomButton addTarget:self action:@selector(zoomToggleTapped) forControlEvents:UIControlEventTouchUpInside];
    [self updateZoomButtonStyle];
    [self.view addSubview:self.zoomButton];

    self.bottomBar = [[UIView alloc] init];
    [self.view addSubview:self.bottomBar];

    self.photoButton = [self glassCircleButtonWithSymbol:@"photo.on.rectangle" fallback:@"photo" action:@selector(photoButtonTapped)];
    self.photoButton.layer.cornerRadius = 24.0;
    [self.bottomBar addSubview:self.photoButton];

    self.shutterButton = [UIButton buttonWithType:UIButtonTypeCustom];
    self.shutterButton.layer.cornerRadius = 37.0;
    self.shutterButton.layer.borderWidth = 4.0;
    self.shutterButton.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.45].CGColor;
    self.shutterButton.backgroundColor = [UIColor colorWithWhite:1 alpha:0.2];
    self.shutterButton.clipsToBounds = YES;
    [self.shutterButton addTarget:self action:@selector(shutterTapped) forControlEvents:UIControlEventTouchUpInside];
    UIView *inner = [[UIView alloc] initWithFrame:CGRectMake(8, 8, 58, 58)];
    inner.backgroundColor = [UIColor whiteColor];
    inner.layer.cornerRadius = 29.0;
    inner.userInteractionEnabled = NO;
    [self.shutterButton addSubview:inner];
    [self.bottomBar addSubview:self.shutterButton];

    self.retakeButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.retakeButton.backgroundColor = [UIColor colorWithWhite:0 alpha:0.6];
    self.retakeButton.tintColor = [UIColor whiteColor];
    self.retakeButton.layer.cornerRadius = 22.0;
    self.retakeButton.layer.borderWidth = 0.5;
    self.retakeButton.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.22].CGColor;
    self.retakeButton.titleLabel.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightSemibold];
    [self.retakeButton addTarget:self action:@selector(retakeTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.bottomBar addSubview:self.retakeButton];

    self.grabAllButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.grabAllButton.backgroundColor = [UIColor colorWithRed:1.0 green:0.84 blue:0.04 alpha:1.0];
    self.grabAllButton.tintColor = [UIColor blackColor];
    self.grabAllButton.layer.cornerRadius = 22.0;
    self.grabAllButton.titleLabel.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightBold];
    [self.grabAllButton setTitle:@"Copy All" forState:UIControlStateNormal];
    [self.grabAllButton addTarget:self action:@selector(copyAllTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.bottomBar addSubview:self.grabAllButton];
}

- (void)updateCorrectToggleStyle {
    if (_languageCorrection) {
        self.correctToggleButton.backgroundColor = [UIColor colorWithRed:1.0 green:0.84 blue:0.04 alpha:0.92];
        [self.correctToggleButton setTitleColor:[UIColor blackColor] forState:UIControlStateNormal];
        [self.correctToggleButton setTitle:@"Aa" forState:UIControlStateNormal];
    } else {
        self.correctToggleButton.backgroundColor = [UIColor colorWithWhite:0 alpha:0.55];
        [self.correctToggleButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        [self.correctToggleButton setTitle:@"Exact" forState:UIControlStateNormal];
    }
}

- (void)updateControlsForCurrentState {
    self.cameraContainerView.hidden = _showingReview;
    self.reviewContainerView.hidden = !_showingReview;
    self.photoButton.hidden = _showingReview;
    self.shutterButton.hidden = _showingReview;
    self.retakeButton.hidden = !_showingReview;

    if (_showingReview) {
        self.torchButton.hidden = YES;
        self.zoomButton.hidden = YES;
        [self.retakeButton setTitle:(_initialMode == RCScanModePhoto ? @"Photos" : @"Retake") forState:UIControlStateNormal];
        BOOL hasText = self.reviewLines.count > 0;
        self.grabAllButton.hidden = !hasText;
        self.hintLabel.text = hasText ? @"Tap a highlight or drag over text to copy" : @"";
    } else {
        self.torchButton.hidden = !(self.videoDevice && self.videoDevice.hasTorch);
        self.zoomButton.hidden = !_has2xLens;
        BOOL hasLive = self.liveLines.count > 0;
        self.grabAllButton.hidden = !hasLive;
        self.hintLabel.text = hasLive ? @"Tap text to copy, or shutter to freeze" : @"Point camera at text";
    }
    [self.view setNeedsLayout];
}

#pragma mark - Permission UI

- (void)showCameraUnavailableWithTitle:(NSString *)title message:(NSString *)message showSettings:(BOOL)showSettings {
    if (!self.permissionOverlay) {
        self.permissionOverlay = [[UIView alloc] initWithFrame:self.view.bounds];
        self.permissionOverlay.backgroundColor = [UIColor blackColor];
        [self.view insertSubview:self.permissionOverlay belowSubview:self.closeButton];
    }
    for (UIView *sub in [self.permissionOverlay.subviews copy]) [sub removeFromSuperview];

    UIStackView *stack = [[UIStackView alloc] init];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 14.0;
    stack.alignment = UIStackViewAlignmentCenter;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.permissionOverlay addSubview:stack];

    UIImageView *icon = [[UIImageView alloc] initWithImage:([UIImage systemImageNamed:@"camera.fill"] ?: [UIImage systemImageNamed:@"camera"])];
    icon.tintColor = [UIColor colorWithWhite:0.7 alpha:1.0];
    icon.contentMode = UIViewContentModeScaleAspectFit;
    [icon.heightAnchor constraintEqualToConstant:44].active = YES;
    [icon.widthAnchor constraintEqualToConstant:44].active = YES;
    [stack addArrangedSubview:icon];

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.text = title;
    titleLabel.textColor = [UIColor whiteColor];
    titleLabel.font = [UIFont systemFontOfSize:19 weight:UIFontWeightSemibold];
    titleLabel.textAlignment = NSTextAlignmentCenter;
    [stack addArrangedSubview:titleLabel];

    UILabel *msgLabel = [[UILabel alloc] init];
    msgLabel.text = message;
    msgLabel.textColor = [UIColor colorWithWhite:0.78 alpha:1.0];
    msgLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightRegular];
    msgLabel.textAlignment = NSTextAlignmentCenter;
    msgLabel.numberOfLines = 0;
    [stack addArrangedSubview:msgLabel];

    if (showSettings) {
        UIButton *settingsBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        settingsBtn.backgroundColor = [UIColor colorWithWhite:0.2 alpha:1.0];
        settingsBtn.tintColor = [UIColor whiteColor];
        settingsBtn.layer.cornerRadius = 10.0;
        settingsBtn.contentEdgeInsets = UIEdgeInsetsMake(10, 20, 10, 20);
        [settingsBtn setTitle:@"Open Settings" forState:UIControlStateNormal];
        [settingsBtn addTarget:self action:@selector(openSettingsTapped) forControlEvents:UIControlEventTouchUpInside];
        [stack addArrangedSubview:settingsBtn];
    }

    UIButton *pickBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    pickBtn.backgroundColor = [UIColor colorWithRed:1.0 green:0.84 blue:0.04 alpha:1.0];
    pickBtn.tintColor = [UIColor blackColor];
    pickBtn.layer.cornerRadius = 10.0;
    pickBtn.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    pickBtn.contentEdgeInsets = UIEdgeInsetsMake(10, 20, 10, 20);
    [pickBtn setTitle:@"Choose Photo" forState:UIControlStateNormal];
    [pickBtn addTarget:self action:@selector(photoButtonTapped) forControlEvents:UIControlEventTouchUpInside];
    [stack addArrangedSubview:pickBtn];

    [NSLayoutConstraint activateConstraints:@[
        [stack.centerXAnchor constraintEqualToAnchor:self.permissionOverlay.centerXAnchor],
        [stack.centerYAnchor constraintEqualToAnchor:self.permissionOverlay.centerYAnchor],
        [stack.leadingAnchor constraintGreaterThanOrEqualToAnchor:self.permissionOverlay.leadingAnchor constant:32],
        [stack.trailingAnchor constraintLessThanOrEqualToAnchor:self.permissionOverlay.trailingAnchor constant:-32],
    ]];
    self.shutterButton.hidden = YES;
    self.zoomButton.hidden = YES;
    self.hintLabel.text = @"";
}

#pragma mark - Camera Session

- (void)ensureCameraPermissionAndStart {
    AVAuthorizationStatus status = [AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeVideo];
    if (status == AVAuthorizationStatusAuthorized) {
        [self configureAndStartCamera];
        return;
    }
    if (status == AVAuthorizationStatusNotDetermined) {
        [AVCaptureDevice requestAccessForMediaType:AVMediaTypeVideo completionHandler:^(BOOL granted) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (self->_finished) return;
                if (granted) {
                    [self configureAndStartCamera];
                } else {
                    [self showCameraUnavailableWithTitle:@"Camera Access Needed"
                                                 message:@"Allow camera access in Settings to scan text, or choose a photo instead."
                                            showSettings:YES];
                }
            });
        }];
        return;
    }
    [self showCameraUnavailableWithTitle:@"Camera Access Needed"
                                 message:@"Allow camera access in Settings to scan text, or choose a photo instead."
                            showSettings:YES];
}

- (void)configureAndStartCamera {
    if (self.captureSession) {
        [self startCameraSession];
        return;
    }
    dispatch_async(self.sessionQueue, ^{
        // Prefer virtual multi-camera devices so optical 2x/telephoto and 1x switching work seamlessly.
        NSArray<AVCaptureDeviceType> *types = @[
            AVCaptureDeviceTypeBuiltInTripleCamera,
            AVCaptureDeviceTypeBuiltInDualCamera,
            AVCaptureDeviceTypeBuiltInDualWideCamera,
            AVCaptureDeviceTypeBuiltInWideAngleCamera,
        ];
        AVCaptureDeviceDiscoverySession *discovery = [AVCaptureDeviceDiscoverySession
            discoverySessionWithDeviceTypes:types
                                  mediaType:AVMediaTypeVideo
                                   position:AVCaptureDevicePositionBack];
        AVCaptureDevice *device = discovery.devices.firstObject ?: [AVCaptureDevice defaultDeviceWithDeviceType:AVCaptureDeviceTypeBuiltInWideAngleCamera
                                                                                                      mediaType:AVMediaTypeVideo
                                                                                                       position:AVCaptureDevicePositionBack];
        if (!device) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [self showCameraUnavailableWithTitle:@"No Camera Available"
                                             message:@"Choose a photo from your library to scan text."
                                        showSettings:NO];
            });
            return;
        }
        NSError *err = nil;
        AVCaptureDeviceInput *input = [AVCaptureDeviceInput deviceInputWithDevice:device error:&err];
        if (!input || err) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [self showCameraUnavailableWithTitle:@"Camera Unavailable"
                                             message:@"Choose a photo from your library to scan text."
                                        showSettings:NO];
            });
            return;
        }
        AVCaptureSession *session = [[AVCaptureSession alloc] init];
        [session beginConfiguration];
        if ([session canSetSessionPreset:AVCaptureSessionPresetPhoto]) {
            session.sessionPreset = AVCaptureSessionPresetPhoto;
        } else if ([session canSetSessionPreset:AVCaptureSessionPresetHigh]) {
            session.sessionPreset = AVCaptureSessionPresetHigh;
        }
        if ([session canAddInput:input]) [session addInput:input];

        AVCaptureVideoDataOutput *videoOut = [[AVCaptureVideoDataOutput alloc] init];
        videoOut.alwaysDiscardsLateVideoFrames = YES;
        videoOut.videoSettings = @{ (id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA) };
        [videoOut setSampleBufferDelegate:self queue:self.videoOutputQueue];
        if ([session canAddOutput:videoOut]) [session addOutput:videoOut];

        AVCapturePhotoOutput *photoOut = [[AVCapturePhotoOutput alloc] init];
        if ([session canAddOutput:photoOut]) [session addOutput:photoOut];

        [session commitConfiguration];

        // Compute 1x and 2x factors after activeFormat is locked in by sessionPreset.
        CGFloat zoom1x = 1.0;
        CGFloat zoom2x = 1.0;
        BOOL has2x = NO;
        NSArray<NSNumber *> *switchOvers = device.virtualDeviceSwitchOverVideoZoomFactors;
        if ([device.deviceType isEqualToString:AVCaptureDeviceTypeBuiltInTripleCamera]) {
            zoom1x = (switchOvers.firstObject.doubleValue > 1.0) ? switchOvers.firstObject.doubleValue : 2.0;
            zoom2x = zoom1x * 2.0;
            has2x = (zoom2x <= device.maxAvailableVideoZoomFactor && zoom2x > zoom1x + 0.01);
        } else if ([device.deviceType isEqualToString:AVCaptureDeviceTypeBuiltInDualCamera]) {
            zoom1x = 1.0;
            zoom2x = (switchOvers.firstObject.doubleValue > 1.0) ? switchOvers.firstObject.doubleValue : 2.0;
            has2x = (zoom2x <= device.maxAvailableVideoZoomFactor && zoom2x > zoom1x + 0.01);
        } else if ([device.deviceType isEqualToString:AVCaptureDeviceTypeBuiltInDualWideCamera]) {
            zoom1x = (switchOvers.firstObject.doubleValue > 1.0) ? switchOvers.firstObject.doubleValue : 2.0;
        }

        CGFloat initialZoom = has2x ? zoom2x : zoom1x;
        initialZoom = MAX(device.minAvailableVideoZoomFactor, MIN(initialZoom, device.maxAvailableVideoZoomFactor));
        if (fabs(device.videoZoomFactor - initialZoom) > 0.01 && [device lockForConfiguration:nil]) {
            device.videoZoomFactor = initialZoom;
            [device unlockForConfiguration];
        }

        [session startRunning];

        // Some formats reset videoZoomFactor on startRunning; enforce initial lens once live.
        if (fabs(device.videoZoomFactor - initialZoom) > 0.05 && [device lockForConfiguration:nil]) {
            device.videoZoomFactor = initialZoom;
            [device unlockForConfiguration];
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            self.videoDevice = device;
            self.captureSession = session;
            self.videoOutput = videoOut;
            self.photoOutput = photoOut;
            self->_cameraRunning = YES;
            self->_zoom1xFactor = zoom1x;
            self->_zoom2xFactor = zoom2x;
            self->_has2xLens = has2x;
            self->_using2xLens = has2x;
            [self updateZoomButtonStyle];

            [self.permissionOverlay removeFromSuperview];
            self.permissionOverlay = nil;

            self.previewLayer = [AVCaptureVideoPreviewLayer layerWithSession:session];
            self.previewLayer.videoGravity = AVLayerVideoGravityResizeAspectFill;
            self.previewLayer.frame = self.cameraContainerView.bounds;
            [self.cameraContainerView.layer insertSublayer:self.previewLayer atIndex:0];
            [self updateVideoOrientation];
            [self updateControlsForCurrentState];
        });
    });
}

- (void)startCameraSession {
    if (!self.captureSession || _cameraRunning || _finished) return;
    _cameraRunning = YES;
    dispatch_async(self.sessionQueue, ^{
        if (!self.captureSession.running) [self.captureSession startRunning];
    });
}

- (void)stopCameraSessionAndTorch {
    _cameraRunning = NO;
    _torchOn = NO;
    AVCaptureSession *session = self.captureSession;
    AVCaptureDevice *device = self.videoDevice;
    if (session) {
        dispatch_async(self.sessionQueue, ^{
            if (device.hasTorch && device.torchMode != AVCaptureTorchModeOff && [device lockForConfiguration:nil]) {
                device.torchMode = AVCaptureTorchModeOff;
                [device unlockForConfiguration];
            }
            if (session.running) [session stopRunning];
        });
    }
    [self updateTorchButtonIcon];
}

- (AVCaptureVideoOrientation)currentVideoOrientation {
    UIInterfaceOrientation io = UIInterfaceOrientationPortrait;
    if (self.view.window.windowScene) {
        io = self.view.window.windowScene.interfaceOrientation;
    }
    switch (io) {
        case UIInterfaceOrientationLandscapeLeft: return AVCaptureVideoOrientationLandscapeLeft;
        case UIInterfaceOrientationLandscapeRight: return AVCaptureVideoOrientationLandscapeRight;
        case UIInterfaceOrientationPortraitUpsideDown: return AVCaptureVideoOrientationPortraitUpsideDown;
        default: return AVCaptureVideoOrientationPortrait;
    }
}

- (void)updateVideoOrientation {
    AVCaptureVideoOrientation vo = [self currentVideoOrientation];
    if (self.previewLayer.connection.isVideoOrientationSupported) {
        self.previewLayer.connection.videoOrientation = vo;
    }
    AVCaptureConnection *dataConn = [self.videoOutput connectionWithMediaType:AVMediaTypeVideo];
    if (dataConn.isVideoOrientationSupported) {
        dataConn.videoOrientation = vo;
    }
    AVCaptureConnection *photoConn = [self.photoOutput connectionWithMediaType:AVMediaTypeVideo];
    if (photoConn.isVideoOrientationSupported) {
        photoConn.videoOrientation = vo;
    }
}

#pragma mark - Live Frame OCR

- (void)captureOutput:(AVCaptureOutput *)output
didOutputSampleBuffer:(CMSampleBufferRef)sampleBuffer
       fromConnection:(AVCaptureConnection *)connection {
    if (_showingReview || _finished || _capturingPhoto || _copyingOut) return;
    NSTimeInterval now = CFAbsoluteTimeGetCurrent();
    // Throttle live OCR to ~3–4 fps so battery and heat stay low.
    if (now - _lastLiveSubmit < 0.28) return;
    CVPixelBufferRef pb = CMSampleBufferGetImageBuffer(sampleBuffer);
    if (!pb) return;
    _lastLiveSubmit = now;
    CGSize frameSize = CGSizeMake(CVPixelBufferGetWidth(pb), CVPixelBufferGetHeight(pb));
    __weak typeof(self) weakSelf = self;
    [RCScanOCR recognizeLivePixelBuffer:pb
                            orientation:kCGImagePropertyOrientationUp
                     languageCorrection:_languageCorrection
                             completion:^(NSArray<RCScanTextLine *> *lines) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || self->_showingReview || self->_finished || self->_copyingOut) return;
        self->_lastLiveFrameSize = frameSize;
        self.liveLines = lines ?: @[];
        [self updateLiveBoxes];
        [self updateControlsForCurrentState];
    }];
}

- (CGRect)aspectFillRectForContentSize:(CGSize)content inBounds:(CGRect)bounds {
    if (content.width <= 0 || content.height <= 0 || bounds.size.width <= 0 || bounds.size.height <= 0) return CGRectZero;
    CGFloat scale = MAX(bounds.size.width / content.width, bounds.size.height / content.height);
    CGFloat w = content.width * scale;
    CGFloat h = content.height * scale;
    return CGRectMake(bounds.origin.x + (bounds.size.width - w) * 0.5,
                      bounds.origin.y + (bounds.size.height - h) * 0.5,
                      w, h);
}

- (CGRect)aspectFitRectForContentSize:(CGSize)content inBounds:(CGRect)bounds {
    if (content.width <= 0 || content.height <= 0 || bounds.size.width <= 0 || bounds.size.height <= 0) return CGRectZero;
    CGFloat scale = MIN(bounds.size.width / content.width, bounds.size.height / content.height);
    CGFloat w = content.width * scale;
    CGFloat h = content.height * scale;
    return CGRectMake(bounds.origin.x + (bounds.size.width - w) * 0.5,
                      bounds.origin.y + (bounds.size.height - h) * 0.5,
                      w, h);
}

- (void)updateLiveBoxes {
    for (CALayer *sub in [self.liveBoxLayerContainer.layer.sublayers copy]) [sub removeFromSuperlayer];
    self.liveBoxLayers = @[];
    if (_showingReview || !self.liveLines.count) return;
    CGRect contentRect = [self aspectFillRectForContentSize:_lastLiveFrameSize inBounds:self.liveBoxLayerContainer.bounds];
    if (CGRectIsEmpty(contentRect)) return;

    NSMutableArray<CALayer *> *layers = [NSMutableArray arrayWithCapacity:self.liveLines.count];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    for (RCScanTextLine *line in self.liveLines) {
        CGRect frame = CGRectInset([self viewRectForNormalizedRect:line.normalizedRect imageRect:contentRect], -3.0, -2.0);
        CALayer *box = [CALayer layer];
        box.frame = frame;
        box.backgroundColor = [UIColor colorWithRed:1.0 green:0.84 blue:0.04 alpha:0.20].CGColor;
        box.borderColor = [UIColor colorWithRed:1.0 green:0.84 blue:0.04 alpha:0.82].CGColor;
        box.borderWidth = 1.25;
        box.cornerRadius = 4.0;
        [self.liveBoxLayerContainer.layer addSublayer:box];
        [layers addObject:box];
    }
    [CATransaction commit];
    self.liveBoxLayers = layers;
}

#pragma mark - Photo Capture & Review

- (void)shutterTapped {
    if (_capturingPhoto || !self.photoOutput || !_cameraRunning) return;
    _capturingPhoto = YES;
    self.shutterButton.enabled = NO;
    UIImpactFeedbackGenerator *haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
    [haptic impactOccurred];
    [self updateVideoOrientation];
    AVCapturePhotoSettings *settings = [AVCapturePhotoSettings photoSettings];
    if (self.videoDevice.hasTorch && _torchOn && self.photoOutput.supportedFlashModes.count) {
        if ([self.photoOutput.supportedFlashModes containsObject:@(AVCaptureFlashModeOn)]) {
            settings.flashMode = AVCaptureFlashModeOff;
        }
    }
    [self.photoOutput capturePhotoWithSettings:settings delegate:self];
}

- (void)captureOutput:(AVCapturePhotoOutput *)output
didFinishProcessingPhoto:(AVCapturePhoto *)photo
                error:(NSError *)error {
    _capturingPhoto = NO;
    dispatch_async(dispatch_get_main_queue(), ^{
        self.shutterButton.enabled = YES;
        if (self->_finished) return;
        if (error || !photo) {
            [self showToastTitle:@"Capture failed" message:nil icon:@"xmark.circle.fill" autoHide:1.5];
            return;
        }
        NSData *data = [photo fileDataRepresentation];
        UIImage *img = data ? [UIImage imageWithData:data] : nil;
        if (!img) {
            [self showToastTitle:@"Capture failed" message:nil icon:@"xmark.circle.fill" autoHide:1.5];
            return;
        }
        [self stopCameraSessionAndTorch];
        [self enterReviewWithImage:img];
    });
}

- (void)enterReviewWithImage:(UIImage *)rawImage {
    UIImage *normalized = [RCScanOCR normalizedImage:rawImage maxDimension:2048.0];
    if (!normalized) {
        [self showToastTitle:@"Couldn't read image" message:nil icon:@"xmark.circle.fill" autoHide:1.5];
        return;
    }
    _showingReview = YES;
    _isDragging = NO;
    self.reviewImage = normalized;
    self.reviewImageView.image = normalized;
    self.reviewLines = @[];
    self.liveLines = @[];
    [self updateLiveBoxes];
    [self updateReviewBoxes];
    [self updateControlsForCurrentState];
    [self runReviewOCR];
}

- (void)runReviewOCR {
    UIImage *img = self.reviewImage;
    if (!img) return;
    [self showToastTitle:@"Reading…" message:nil icon:@"text.viewfinder" autoHide:0];
    __weak typeof(self) weakSelf = self;
    [RCScanOCR recognizeInImage:img
                       accurate:YES
             languageCorrection:_languageCorrection
                     completion:^(NSArray<RCScanTextLine *> *lines, NSError *error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || self->_finished || self.reviewImage != img) return;
        if (error || !lines.count) {
            self.reviewLines = @[];
            [self updateReviewBoxes];
            [self updateControlsForCurrentState];
            [self showToastTitle:(error ? @"Couldn't read text" : @"No text found")
                         message:nil
                            icon:@"xmark.circle.fill"
                        autoHide:1.8];
            return;
        }
        self.reviewLines = lines;
        [self hideToast];
        [self updateReviewBoxes];
        [self updateControlsForCurrentState];
    }];
}

- (void)updateReviewBoxes {
    for (CALayer *sub in [self.reviewBoxesView.layer.sublayers copy]) [sub removeFromSuperlayer];
    self.reviewBoxLayers = @[];
    if (!_showingReview || !self.reviewImage || !self.reviewLines.count) return;
    CGRect imgRect = [self aspectFitRectForContentSize:self.reviewImage.size inBounds:self.reviewBoxesView.bounds];
    if (CGRectIsEmpty(imgRect)) return;

    NSSet<RCScanTextLine *> *highlighted = nil;
    if (_isDragging) {
        CGRect dragRect = [self currentDragRect];
        CGRect normDrag = [self normalizedRectFromViewRect:dragRect imageRect:imgRect];
        highlighted = [NSSet setWithArray:[RCScanOCR linesIntersectingRect:normDrag inLines:self.reviewLines]];
    }

    NSMutableArray<CALayer *> *layers = [NSMutableArray arrayWithCapacity:self.reviewLines.count];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    for (RCScanTextLine *line in self.reviewLines) {
        CGRect frame = [self viewRectForNormalizedRect:line.normalizedRect imageRect:imgRect];
        frame = CGRectInset(frame, -3.0, -2.0);
        BOOL selected = highlighted ? [highlighted containsObject:line] : NO;
        CALayer *box = [CALayer layer];
        box.frame = frame;
        box.backgroundColor = selected
            ? [UIColor colorWithRed:0.20 green:0.78 blue:0.35 alpha:0.36].CGColor
            : [UIColor colorWithRed:1.0 green:0.84 blue:0.04 alpha:0.22].CGColor;
        box.borderColor = selected
            ? [UIColor colorWithRed:0.20 green:0.78 blue:0.35 alpha:0.95].CGColor
            : [UIColor colorWithRed:1.0 green:0.84 blue:0.04 alpha:0.85].CGColor;
        box.borderWidth = selected ? 2.0 : 1.25;
        box.cornerRadius = 4.0;
        [self.reviewBoxesView.layer addSublayer:box];
        [layers addObject:box];
    }
    [CATransaction commit];
    self.reviewBoxLayers = layers;
}

- (CGRect)viewRectForNormalizedRect:(CGRect)r imageRect:(CGRect)imgRect {
    return CGRectMake(imgRect.origin.x + r.origin.x * imgRect.size.width,
                      imgRect.origin.y + r.origin.y * imgRect.size.height,
                      r.size.width * imgRect.size.width,
                      r.size.height * imgRect.size.height);
}

- (CGRect)normalizedRectFromViewRect:(CGRect)v imageRect:(CGRect)imgRect {
    if (imgRect.size.width <= 0 || imgRect.size.height <= 0) return CGRectZero;
    CGRect inter = CGRectIntersection(CGRectStandardize(v), imgRect);
    if (CGRectIsNull(inter)) return CGRectZero;
    return CGRectMake((inter.origin.x - imgRect.origin.x) / imgRect.size.width,
                      (inter.origin.y - imgRect.origin.y) / imgRect.size.height,
                      inter.size.width / imgRect.size.width,
                      inter.size.height / imgRect.size.height);
}

#pragma mark - Touch Selection in Review Mode

- (CGRect)currentDragRect {
    CGRect raw = CGRectMake(_dragStart.x, _dragStart.y, _dragCurrent.x - _dragStart.x, _dragCurrent.y - _dragStart.y);
    CGRect clamped = CGRectIntersection(CGRectStandardize(raw), self.reviewContainerView.bounds);
    return CGRectIsNull(clamped) ? CGRectZero : clamped;
}

- (void)updateSelectionOverlay {
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    if (_isDragging) {
        CGRect rect = [self currentDragRect];
        if (rect.size.width >= 6.0 || rect.size.height >= 6.0) {
            UIBezierPath *dim = [UIBezierPath bezierPathWithRect:self.reviewContainerView.bounds];
            UIBezierPath *hole = [UIBezierPath bezierPathWithRect:rect];
            [dim appendPath:hole];
            self.dimLayer.path = dim.CGPath;
            self.dimLayer.hidden = NO;
            self.selectionBorderLayer.path = hole.CGPath;
            self.selectionBorderLayer.hidden = NO;
        } else {
            self.dimLayer.hidden = YES;
            self.selectionBorderLayer.hidden = YES;
        }
    } else {
        self.dimLayer.hidden = YES;
        self.selectionBorderLayer.hidden = YES;
    }
    [CATransaction commit];
    [self updateReviewBoxes];
}

- (NSInteger)indexOfLineAtPoint:(CGPoint)point
                        inLines:(NSArray<RCScanTextLine *> *)lines
                    contentRect:(CGRect)contentRect
                        padding:(CGFloat)padding {
    if (CGRectIsEmpty(contentRect) || !lines.count) return NSNotFound;
    NSInteger exactIdx = NSNotFound;
    CGFloat exactDist = CGFLOAT_MAX;
    NSInteger nearIdx = NSNotFound;
    CGFloat nearDist = CGFLOAT_MAX;
    for (NSUInteger i = 0; i < lines.count; i++) {
        CGRect raw = [self viewRectForNormalizedRect:lines[i].normalizedRect imageRect:contentRect];
        CGFloat dx = CGRectGetMidX(raw) - point.x;
        CGFloat dy = CGRectGetMidY(raw) - point.y;
        CGFloat distSq = dx * dx + dy * dy;
        if (CGRectContainsPoint(raw, point)) {
            if (distSq < exactDist) {
                exactDist = distSq;
                exactIdx = (NSInteger)i;
            }
        } else if (CGRectContainsPoint(CGRectInset(raw, -padding, -padding), point)) {
            if (distSq < nearDist) {
                nearDist = distSq;
                nearIdx = (NSInteger)i;
            }
        }
    }
    return (exactIdx != NSNotFound) ? exactIdx : nearIdx;
}

- (void)highlightLayer:(CALayer *)layer {
    if (!layer) return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    layer.backgroundColor = [UIColor colorWithRed:0.20 green:0.78 blue:0.35 alpha:0.45].CGColor;
    layer.borderColor = [UIColor colorWithRed:0.20 green:0.78 blue:0.35 alpha:1.0].CGColor;
    layer.borderWidth = 2.0;
    [CATransaction commit];
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (_finished || _copyingOut || _activeTouch) return;
    UITouch *touch = [touches anyObject];
    if (!touch) return;
    CGPoint pt = [touch locationInView:self.view];
    // Ignore touches on top/bottom chrome areas and the zoom pill.
    if (CGRectContainsPoint(self.bottomBar.frame, pt) || pt.y < MAX(self.view.safeAreaInsets.top, 12.0) + 56.0) return;
    if (!self.zoomButton.hidden && CGRectContainsPoint(CGRectInset(self.zoomButton.frame, -6.0, -6.0), pt)) return;

    if (!_showingReview) {
        if (_capturingPhoto || !self.liveLines.count) return;
        CGPoint livePt = [touch locationInView:self.liveBoxLayerContainer];
        CGRect contentRect = [self aspectFillRectForContentSize:_lastLiveFrameSize inBounds:self.liveBoxLayerContainer.bounds];
        NSInteger idx = [self indexOfLineAtPoint:livePt inLines:self.liveLines contentRect:contentRect padding:10.0];
        if (idx != NSNotFound) {
            if ((NSUInteger)idx < self.liveBoxLayers.count) {
                [self highlightLayer:self.liveBoxLayers[(NSUInteger)idx]];
            }
            [self copyAndFinishWithText:self.liveLines[(NSUInteger)idx].text];
        }
        return;
    }

    if (!self.reviewLines.count) return;
    _activeTouch = touch;
    _dragStart = [touch locationInView:self.reviewContainerView];
    _dragCurrent = _dragStart;
    _isDragging = YES;
    [self updateSelectionOverlay];
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (!_activeTouch || ![touches containsObject:_activeTouch]) return;
    _dragCurrent = [_activeTouch locationInView:self.reviewContainerView];
    [self updateSelectionOverlay];
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (!_activeTouch || ![touches containsObject:_activeTouch]) return;
    _dragCurrent = [_activeTouch locationInView:self.reviewContainerView];
    CGRect dragRect = [self currentDragRect];
    _activeTouch = nil;
    _isDragging = NO;
    [self updateSelectionOverlay];

    CGRect imgRect = [self aspectFitRectForContentSize:self.reviewImage.size inBounds:self.reviewBoxesView.bounds];
    if (CGRectIsEmpty(imgRect)) return;

    if (dragRect.size.width < 10.0 && dragRect.size.height < 10.0) {
        // Single tap: copy the tapped highlighted line (closest match with padding).
        NSInteger idx = [self indexOfLineAtPoint:_dragCurrent inLines:self.reviewLines contentRect:imgRect padding:8.0];
        if (idx != NSNotFound) {
            if ((NSUInteger)idx < self.reviewBoxLayers.count) {
                [self highlightLayer:self.reviewBoxLayers[(NSUInteger)idx]];
            }
            [self copyAndFinishWithText:self.reviewLines[(NSUInteger)idx].text];
        }
        return;
    }

    // Drag selection: copy every line intersecting the rectangle.
    CGRect normDrag = [self normalizedRectFromViewRect:dragRect imageRect:imgRect];
    NSArray<RCScanTextLine *> *hits = [RCScanOCR linesIntersectingRect:normDrag inLines:self.reviewLines];
    if (!hits.count) {
        [self showToastTitle:@"No text in box" message:nil icon:@"text.viewfinder" autoHide:1.2];
        return;
    }
    NSString *text = [RCScanOCR joinedTextFromLines:hits];
    if (text.length) [self copyAndFinishWithText:text];
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (_activeTouch && ![touches containsObject:_activeTouch]) return;
    _activeTouch = nil;
    _isDragging = NO;
    [self updateSelectionOverlay];
}

#pragma mark - PHPickerViewController

- (void)presentPhotoPicker {
    [self stopCameraSessionAndTorch];
    PHPickerConfiguration *cfg = [[PHPickerConfiguration alloc] init];
    cfg.selectionLimit = 1;
    cfg.filter = [PHPickerFilter imagesFilter];
    PHPickerViewController *picker = [[PHPickerViewController alloc] initWithConfiguration:cfg];
    picker.delegate = self;
    picker.modalPresentationStyle = UIModalPresentationFullScreen;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results {
    [picker dismissViewControllerAnimated:YES completion:^{
        if (self->_finished) return;
        PHPickerResult *first = results.firstObject;
        if (!first) {
            if (self->_initialMode == RCScanModePhoto && !self->_showingReview) {
                [self finishWithStatus:RCScanResultStatusCancelled text:nil error:nil];
            } else if (!self->_showingReview && self->_initialMode == RCScanModeCamera) {
                [self startCameraSession];
            }
            return;
        }
        NSItemProvider *provider = first.itemProvider;
        if (![provider canLoadObjectOfClass:[UIImage class]]) {
            [self showToastTitle:@"Unsupported image" message:nil icon:@"xmark.circle.fill" autoHide:1.6];
            return;
        }
        [provider loadObjectOfClass:[UIImage class] completionHandler:^(id<NSItemProviderReading> object, NSError *error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (self->_finished) return;
                UIImage *img = [object isKindOfClass:[UIImage class]] ? (UIImage *)object : nil;
                if (!img || error) {
                    [self showToastTitle:@"Couldn't load photo" message:nil icon:@"xmark.circle.fill" autoHide:1.6];
                    if (self->_initialMode == RCScanModePhoto && !self->_showingReview) {
                        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.9 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                            [self finishWithStatus:RCScanResultStatusError text:nil error:@"Couldn't load photo"];
                        });
                    }
                    return;
                }
                [self enterReviewWithImage:img];
            });
        }];
    }];
}

#pragma mark - Actions

- (void)closeTapped {
    [self finishWithStatus:RCScanResultStatusCancelled text:nil error:nil];
}

- (void)photoButtonTapped {
    [self presentPhotoPicker];
}

- (void)retakeTapped {
    if (_initialMode == RCScanModePhoto) {
        [self presentPhotoPicker];
        return;
    }
    _showingReview = NO;
    _isDragging = NO;
    self.reviewImage = nil;
    self.reviewImageView.image = nil;
    self.reviewLines = @[];
    [self hideToast];
    [self updateSelectionOverlay];
    [self updateControlsForCurrentState];
    [self startCameraSession];
}

- (void)copyAllTapped {
    NSArray<RCScanTextLine *> *lines = _showingReview ? self.reviewLines : self.liveLines;
    if (!lines.count) return;
    NSString *text = [RCScanOCR joinedTextFromLines:lines];
    if (!text.length) return;
    [self copyAndFinishWithText:text];
}

- (void)toggleLanguageCorrection {
    _languageCorrection = !_languageCorrection;
    [[NSUserDefaults standardUserDefaults] setBool:_languageCorrection forKey:kRCScanPrefLangCorrect];
    [self updateCorrectToggleStyle];
    [self showToastTitle:(_languageCorrection ? @"Language correction on" : @"Exact characters")
                 message:nil
                    icon:@"textformat"
                autoHide:1.1];
    if (_showingReview && self.reviewImage) {
        [self runReviewOCR];
    }
}

- (void)zoomToggleTapped {
    if (!_has2xLens || !self.videoDevice) return;
    _using2xLens = !_using2xLens;
    CGFloat target = _using2xLens ? _zoom2xFactor : _zoom1xFactor;
    UIImpactFeedbackGenerator *haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [haptic impactOccurred];
    self.liveLines = @[];
    [self updateLiveBoxes];
    [self updateZoomButtonStyle];
    AVCaptureDevice *device = self.videoDevice;
    dispatch_async(self.sessionQueue, ^{
        CGFloat clamped = MAX(device.minAvailableVideoZoomFactor, MIN(target, device.maxAvailableVideoZoomFactor));
        if ([device lockForConfiguration:nil]) {
            [device cancelVideoZoomRamp];
            [device rampToVideoZoomFactor:clamped withRate:18.0];
            [device unlockForConfiguration];
        }
    });
}

- (void)updateZoomButtonStyle {
    if (_using2xLens) {
        self.zoomButton.backgroundColor = [UIColor colorWithWhite:0 alpha:0.65];
        self.zoomButton.layer.borderColor = [UIColor colorWithRed:1.0 green:0.84 blue:0.04 alpha:0.85].CGColor;
        [self.zoomButton setTitleColor:[UIColor colorWithRed:1.0 green:0.84 blue:0.04 alpha:1.0] forState:UIControlStateNormal];
        [self.zoomButton setTitle:@"2×" forState:UIControlStateNormal];
    } else {
        self.zoomButton.backgroundColor = [UIColor colorWithWhite:0 alpha:0.55];
        self.zoomButton.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.35].CGColor;
        [self.zoomButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        [self.zoomButton setTitle:@"1×" forState:UIControlStateNormal];
    }
}

- (void)torchTapped {
    AVCaptureDevice *device = self.videoDevice;
    if (!device || !device.hasTorch) return;
    _torchOn = !_torchOn;
    BOOL turnOn = _torchOn;
    dispatch_async(self.sessionQueue, ^{
        if ([device lockForConfiguration:nil]) {
            device.torchMode = turnOn ? AVCaptureTorchModeOn : AVCaptureTorchModeOff;
            [device unlockForConfiguration];
        }
    });
    [self updateTorchButtonIcon];
}

- (void)updateTorchButtonIcon {
    NSString *sym = _torchOn ? @"flashlight.on.fill" : @"flashlight.off.fill";
    NSString *fb = _torchOn ? @"bolt.fill" : @"bolt.slash.fill";
    UIImage *img = [UIImage systemImageNamed:sym] ?: [UIImage systemImageNamed:fb];
    [self.torchButton setImage:img forState:UIControlStateNormal];
    self.torchButton.backgroundColor = _torchOn
        ? [UIColor colorWithRed:1.0 green:0.84 blue:0.04 alpha:0.92]
        : [UIColor colorWithWhite:0 alpha:0.55];
    self.torchButton.tintColor = _torchOn ? [UIColor blackColor] : [UIColor whiteColor];
}

- (void)openSettingsTapped {
    NSURL *url = [NSURL URLWithString:UIApplicationOpenSettingsURLString];
    if (url) [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
}

- (void)handleEnterBackground {
    [self stopCameraSessionAndTorch];
}

#pragma mark - Toast & Completion

- (void)positionToastPill {
    if (!self.toastPill) return;
    CGFloat w = self.view.bounds.size.width;
    if (w <= 0) return;
    CGFloat topY = MAX(self.view.safeAreaInsets.top, 12.0) + 60.0;
    CGFloat maxW = [RCToastPillView maxPillWidthForScreenWidth:w];
    CGSize sz = [RCToastPillView sizeForTitle:self.toastPill.pillTitle
                                      message:self.toastPill.pillMessage
                                     iconName:self.toastPill.pillIconName
                                 wrapsMessage:NO
                                     maxWidth:maxW];
    self.toastPill.frame = CGRectMake(round((w - sz.width) * 0.5), topY, sz.width, sz.height);
}

- (void)showToastTitle:(NSString *)title message:(NSString *)message icon:(NSString *)icon autoHide:(NSTimeInterval)delay {
    [self hideToast];
    RCToastPillView *pill = [[RCToastPillView alloc] initWithTitle:title message:message iconName:icon];
    pill.userInteractionEnabled = NO;
    [self.view addSubview:pill];
    self.toastPill = pill;
    [self positionToastPill];
    if (delay > 0) {
        __weak RCToastPillView *weakPill = pill;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (self.toastPill == weakPill) [self hideToast];
        });
    }
}

- (void)hideToast {
    [self.toastPill removeFromSuperview];
    self.toastPill = nil;
}

- (void)copyAndFinishWithText:(NSString *)text {
    if (_finished || _copyingOut || !text.length) return;
    _copyingOut = YES;
    [UIPasteboard generalPasteboard].string = text;
    UINotificationFeedbackGenerator *haptic = [[UINotificationFeedbackGenerator alloc] init];
    [haptic notificationOccurred:UINotificationFeedbackTypeSuccess];
    [self showToastTitle:@"Copied" message:nil icon:@"checkmark.circle.fill" autoHide:0];
    self.view.userInteractionEnabled = NO;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self finishWithStatus:RCScanResultStatusCopied text:text error:nil];
    });
}

- (void)finishWithStatus:(RCScanResultStatus)status text:(NSString *)text error:(NSString *)errorMessage {
    if (_finished) return;
    _finished = YES;
    [self stopCameraSessionAndTorch];
    void (^cb)(RCScanResultStatus, NSString *, NSString *) = self.completion;
    self.completion = nil;
    if (cb) cb(status, text, errorMessage);
}

@end
