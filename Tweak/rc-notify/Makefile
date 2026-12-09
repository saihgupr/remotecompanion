TARGET := iphone:clang:latest:14.0
ARCHS = arm64 arm64e

include $(THEOS)/makefiles/common.mk

# iOS 14 can't read the signed class data pointers that newer Xcode compilers add to arm64e builds:
# libobjc crashes loading the binary on A12 and later (SpringBoard respring loop with RemoteCommand
# or the Control Center provider). Leave them unsigned, as iOS 15 and later also accept.
ADDITIONAL_CFLAGS += -fno-ptrauth-objc-class-ro

TOOL_NAME = rc-notify

rc-notify_FILES = rc-notify.m
rc-notify_CFLAGS = -fobjc-arc
rc-notify_FRAMEWORKS = Foundation UIKit UserNotifications
rc-notify_CODESIGN_FLAGS = -Sentitlements.plist
rc-notify_INSTALL_PATH = /usr/bin

include $(THEOS_MAKE_PATH)/tool.mk
