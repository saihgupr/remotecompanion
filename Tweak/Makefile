FINALPACKAGE=1
THEOS_PACKAGE_COMPRESSION = gzip
THEOS ?= /opt/theos
THEOS_DEVICE_IP = iphone.local
INSTALL_TARGET_USER = mobile
TARGET := iphone:clang:latest:14.0
INSTALL_TARGET_PROCESSES = SpringBoard assistivetouchd

# Support for both rootless and roothide
ifeq ($(THEOS_PACKAGE_SCHEME),roothide)
ARCHS = arm64 arm64e
else ifeq ($(THEOS_PACKAGE_SCHEME),rootless)
ARCHS = arm64 arm64e
else
ARCHS = arm64 arm64e
endif

THEOS_PACKAGE_SCHEME ?= rootless

include $(THEOS)/makefiles/common.mk

# iOS 14 can't read the signed class data pointers that newer Xcode compilers add to arm64e builds:
# libobjc crashes loading the binary on A12 and later (SpringBoard respring loop with RemoteCommand
# or the Control Center provider). Leave them unsigned, as iOS 15 and later also accept.
ADDITIONAL_CFLAGS += -fno-ptrauth-objc-class-ro

TWEAK_NAME = RemoteCommand RCShortcutsHelper RCNFCReader RCWatchPing RCWatchNotify RCFindMyPing RCIAmLazyFix RCBackgroundAudio RCAssistiveTouch RCYouTube

# Lua source files
LUA_FILES = $(wildcard lua/*.c)

RemoteCommand_FILES = Tweak.x RCNFCManager.x $(LUA_FILES)
RemoteCommand_FILES += RCTestKit.x
RemoteCommand_FILES += RCGestures.m RCSwipeZones.m
RemoteCommand_FILES += RCMenuPrompt.m RCAuthPrompt.m
RemoteCommand_FILES += RCScreen.m
RemoteCommand_FILES += RCScreenSelect.m
RemoteCommand_FILES += RCScan.m
RemoteCommand_FILES += RCDevAnnotate.m
RemoteCommand_FILES += RCAddOns.m
RemoteCommand_FILES += RCWidgetPlaces.m
RemoteCommand_FILES += RCWidgetStacks.m
RemoteCommand_FILES += RCRowWidget.m
RemoteCommand_FILES += RCMQTT.m
RemoteCommand_FILES += RCCameraUse.m
RemoteCommand_FILES += RCLocationTriggers.m
RemoteCommand_FILES += RCAssistant.m
RemoteCommand_FILES += RCAssistantOverlay.m
# Shared with the app: the one toast pill (editor preview uses the same file)
RemoteCommand_FILES += ../RemoteCompanion/RCToastPill.m
RemoteCommand_FILES += ../RemoteCompanion/RCTriggerCatalog.m
RemoteCommand_FILES += ../RemoteCompanion/RCWidgetStore.m ../RemoteCompanion/RCWidgetGrid.m
# Button widgets as Control Center modules, drawn as in the app's widget editor
RemoteCommand_FILES += RCControlCenterWidget.m ../RemoteCompanion/RCWidgetTile.m ../RemoteCompanion/RCTriggerIcons.m
RemoteCommand_FILES += ../RemoteCompanion/RCHapticPattern.m
# Shared with the app: reading notify commands the way the Notification editor writes them
RemoteCommand_FILES += ../RemoteCompanion/RCNotifyCommand.m
RemoteCommand_FILES += ../RemoteCompanion/RCClearNotificationsCommand.m
RemoteCommand_FILES += ../RemoteCompanion/RCToneCommand.m
RemoteCommand_FILES += ../RemoteCompanion/RCAppNotificationsCommand.m
RemoteCommand_FILES += ../RemoteCompanion/RCTimerCommand.m
RemoteCommand_FILES += ../RemoteCompanion/RCSettingsPages.m
RemoteCommand_FILES += ../RemoteCompanion/RCDevAnnotateAction.m
RemoteCommand_FILES += ../RemoteCompanion/RCDocumentsPaths.m
RemoteCommand_CFLAGS = -fobjc-arc -Ilua -I../RemoteCompanion -DLUA_USE_IOS -Wno-unused-function -Wno-unused-variable
RemoteCommand_FRAMEWORKS = UIKit CoreNFC IOKit QuartzCore CoreLocation Security CoreMotion CoreBluetooth LocalAuthentication AVFoundation
RemoteCommand_LIBRARIES = sqlite3
RemoteCommand_PRIVATE_FRAMEWORKS = AppSupport MediaRemote MobileCoreServices FrontBoardServices BackBoardServices MediaPlayer DoNotDisturb BiometricKit AccessibilityUtilities
RemoteCommand_LDFLAGS += -F/opt/theos/sdks/iPhoneOS16.5.sdk/System/Library/PrivateFrameworks

# Loaded into siriactionsd, where it runs shortcuts (see RCShortcutsHelper.m)
RCShortcutsHelper_FILES = RCShortcutsHelper.m
RCShortcutsHelper_CFLAGS = -fno-objc-arc

# Loaded into nfcd, where it passes tags iOS's own reader detects to SpringBoard (Experimental NFC,
# see RCNFCReader.m)
RCNFCReader_FILES = RCNFCReader.m
RCNFCReader_CFLAGS = -fobjc-arc

# Loaded into companionfindlocallyd, where it passes Ping iPhone from an Apple Watch to SpringBoard
# (Watch Ping triggers, see RCWatchPing.m)
RCWatchPing_FILES = RCWatchPing.m
RCWatchPing_CFLAGS = -fobjc-arc

# Loaded into bulletindistributord, where it forwards --watch notifications to a paired Apple Watch
# (Force-to-Watch notifications, see RCWatchNotify.m)
RCWatchNotify_FILES = RCWatchNotify.m
RCWatchNotify_CFLAGS = -fobjc-arc

# Loaded into findmydeviced, where it passes Play Sound from Find My to SpringBoard
# (Find My Sound trigger, see RCFindMyPing.m)
RCFindMyPing_FILES = RCFindMyPing.m
RCFindMyPing_CFLAGS = -fobjc-arc

# Loaded into supported video apps, where it keeps audio playing when the device locks (see
# RCBackgroundAudio.m)
RCBackgroundAudio_FILES = RCBackgroundAudio.m
RCBackgroundAudio_CFLAGS = -fobjc-arc
RCBackgroundAudio_FRAMEWORKS = UIKit Foundation AVFoundation

# Loaded into com.apple.assistivetouchd, where it hides the floating nub (see RCAssistiveTouch.m)
RCAssistiveTouch_FILES = RCAssistiveTouch.m
RCAssistiveTouch_CFLAGS = -fobjc-arc
RCAssistiveTouch_FRAMEWORKS = UIKit Foundation
# Loaded into YouTube, where it adds the playing video's watch URL to its Now Playing info
# (player transfer / player pull, see RCYouTube.m)
RCYouTube_FILES = RCYouTube.m
RCYouTube_CFLAGS = -fobjc-arc
RCYouTube_FRAMEWORKS = Foundation MediaPlayer UIKit

# Loaded into ial (IAmLazy CLI) to avoid its mainQueue NSNotificationCenter deadlock
RCIAmLazyFix_FILES = RCIAmLazyFix.m
RCIAmLazyFix_CFLAGS = -fobjc-arc

include $(THEOS_MAKE_PATH)/tweak.mk

SUBPROJECTS += rc-root
SUBPROJECTS += rc-client
SUBPROJECTS += rc-screen
SUBPROJECTS += rc-notify
SUBPROJECTS += rc-ocr
SUBPROJECTS += rc-dictate
SUBPROJECTS += rc-party
SUBPROJECTS += rc-ccmodule
include $(THEOS_MAKE_PATH)/aggregate.mk
