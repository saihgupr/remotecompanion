FINALPACKAGE=1
THEOS ?= /opt/theos
ARCHS = arm64
TARGET := iphone:clang:16.5:14.0
THEOS_PACKAGE_SCHEME ?= rootless

include $(THEOS)/makefiles/common.mk

APPEX_NAME = RemoteCompanionWidget

RemoteCompanionWidget_FILES = RCWidgetModels.swift RCButtonsWidget.swift RCAssistantWidget.swift RCWidgetBundle.swift
# RC's drawn trigger icons (see the bridging header)
RemoteCompanionWidget_FILES += ../RemoteCompanion/RCTriggerIcons.m ../RemoteCompanion/RCTriggerCatalog.m
RemoteCompanionWidget_CFLAGS = -fobjc-arc
RemoteCompanionWidget_SWIFT_BRIDGING_HEADER = RemoteCompanionWidget-Bridging-Header.h
RemoteCompanionWidget_FRAMEWORKS = WidgetKit SwiftUI Foundation UIKit
RemoteCompanionWidget_SWIFTFLAGS = -swift-version 5
RemoteCompanionWidget_CODESIGN_FLAGS = -SEntitlements.plist
RemoteCompanionWidget_INSTALL_PATH = /Applications/RemoteCompanion.app/PlugIns

include $(THEOS_MAKE_PATH)/appex.mk
