FINALPACKAGE=1
THEOS ?= /opt/theos
ARCHS = arm64
TARGET := iphone:clang:latest:14.0
THEOS_PACKAGE_SCHEME ?= rootless

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = RemoteCompanion

RemoteCompanion_FILES = main.m RCAppDelegate.m RCConfigManager.m RCTriggersViewController.m RCActionsViewController.m RCActionPickerViewController.m RCSettingsViewController.m RCBackup.m RCBannersViewController.m RCIntegrationsViewController.m RCHASettingsViewController.m RCKMSettingsViewController.m RCMQTTSettingsViewController.m RCAudioStreamSettingsViewController.m RCMQTTClient.m RCMQTTTriggerViewController.m RCNFCTriggerViewController.m RCShortcutPickerViewController.m RCTextInputViewController.m RCAppPickerViewController.m RCServerClient.m RCWiFiTriggerViewController.m RCLocationTriggerViewController.m RCBluetoothTriggerViewController.m RCAudioOutputTriggerViewController.m RCUITweaker.m RCNotificationTriggerViewController.m RCScheduledTriggerViewController.m RCChainTriggerViewController.m RCHAEntityPickerViewController.m RCKMMacroPickerViewController.m
RemoteCompanion_FRAMEWORKS = UIKit Foundation UserNotifications CoreNFC MobileCoreServices LocalAuthentication JavaScriptCore CoreLocation MapKit
RemoteCompanion_CFLAGS = -fobjc-arc
RemoteCompanion_FILES += RCNewTriggerViewController.m RCNotificationTapTriggerViewController.m RCNotificationEditorViewController.m RCNotifyCommand.m
RemoteCompanion_FILES += RCIAmLazySettingsViewController.m
RemoteCompanion_FILES += RCWhatsNew.m
RemoteCompanion_FILES += RCTriggerPickerViewController.m
RemoteCompanion_LDFLAGS = -lc++
RemoteCompanion_CODESIGN_FLAGS = -SEntitlements.plist
RemoteCompanion_FILES += RCConditionPickerViewController.m
RemoteCompanion_FILES += RCGesturesViewController.m RCPlayGestureViewController.m RCGestureDetailViewController.m
RemoteCompanion_FILES += RCMenuEditorViewController.m
RemoteCompanion_FILES += RCScreenActions.m
RemoteCompanion_RESOURCE_FILES = Info.plist Icon.png AppIcon60x60@2x.png AppIcon60x60@3x.png Entitlements.plist HolidayPresent@2x.png HolidayPresent@3x.png
RemoteCompanion_INSTALL_PATH = /Applications
RemoteCompanion_FILES += RCDevicePickerViewController.m
RemoteCompanion_FILES += RCBatteryTriggerViewController.m
RemoteCompanion_FILES += RCTestKitViewController.m RCTestReportViewController.m RCTestKitSetupViewController.m RCTestKitCoverageViewController.m

# Shared UI components
RemoteCompanion_FILES += RCCategoryBar.m RCActionTile.m RCTriggersGrid.m RCTriggerIcons.m
RemoteCompanion_FILES += RCSectionIndexBar.m
RemoteCompanion_FILES += RCToastPill.m
RemoteCompanion_FILES += RCSectionCardView.m
RemoteCompanion_FILES += RCHolidayMode.m RCSnowfallView.m
RemoteCompanion_FILES += RCActionsViewController+Selection.m
RemoteCompanion_FILES += RCFocusPickerViewController.m
RemoteCompanion_FILES += RCWebUIAccessViewController.m
RemoteCompanion_FILES += RCRunningViewController.m
RemoteCompanion_FILES += RCRunHistoryViewController.m
RemoteCompanion_FILES += RCVariablesViewController.m RCVariableIcon.m RCSetVariableViewController.m RCVariableConditionViewController.m RCNumberSettingViewController.m RCSymbolPickerViewController.m RCCommandPickerViewController.m RCTimeRangeViewController.m
RemoteCompanion_FILES += RCAddOnCatalog.m RCAddOnsViewController.m RCAddOnDetailViewController.m RCAddOnActionsViewController.m RCAddOnOptionsViewController.m RCAddOnExpandCell.m RCAddOnTriggersViewController.m RCAddOnListViewController.m
RemoteCompanion_FILES += RCSequenceEditedTriggerViewController.m
RemoteCompanion_FILES += RCInlineRowItem.m RCInlineRowChip.m RCInlineRowEditor.m RCInlineRowSequenceView.m
RemoteCompanion_FILES += RCDelayPrototypeGalleryViewController.m RCDelayPrototypeKit.m
RemoteCompanion_FILES += RCDelayStepperC2.m RCDelayStepperC3.m RCDelayStepperC4.m RCDelayStepperC5.m RCDelayStepperC6.m
RemoteCompanion_FILES += RCFunctionsMenuPrototypeKit.m RCFunctionsMenuPrototypeGalleryViewController.m
RemoteCompanion_FILES += RCFunctionsMenuP1.m RCFunctionsMenuP2.m RCFunctionsMenuP3.m RCFunctionsMenuP4.m RCFunctionsMenuP5.m RCFunctionsMenuP6.m

# Reorganized Settings submenus
RemoteCompanion_FILES += RCSettingsPageViewController.m RCSliderCell.m RCLayoutPreview.m
RemoteCompanion_FILES += RCTweaksViewController.m
RemoteCompanion_FILES += RCFocusTriggerViewController.m
RemoteCompanion_FILES += RCControlCenterTriggerViewController.m
RemoteCompanion_FILES += RCSSHSettingsViewController.m
RemoteCompanion_FILES += RCSSHHostEditorViewController.m
RemoteCompanion_FILES += RCSSHActionEditorViewController.m
RemoteCompanion_FILES += RCTerminalCommandEditorViewController.m
RemoteCompanion_FILES += RCRCClientSettingsViewController.m
RemoteCompanion_FILES += RCRCClientEditorViewController.m
RemoteCompanion_FILES += RCRemoteActionEditorViewController.m
RemoteCompanion_FILES += RCHTTPAction.m RCHTTPRequestEditorViewController.m
RemoteCompanion_FILES += RCDevAnnotateAction.m RCDevAnnotateEditorViewController.m
RemoteCompanion_FILES += RCClearNotificationsCommand.m RCClearNotificationsEditorViewController.m
RemoteCompanion_FILES += RCTimerCommand.m RCTimerEditorViewController.m RCTimerEditorVariants.m
RemoteCompanion_FILES += RCConfigManager+AppExclusions.m RCExcludedAppsViewController.m
RemoteCompanion_FILES += RCSetupShortcuts.m

include $(THEOS_MAKE_PATH)/application.mk
