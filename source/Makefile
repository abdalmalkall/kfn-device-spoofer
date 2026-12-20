ARCHS = arm64
TARGET = iphone:clang:16.5:16.0
THEOS_PACKAGE_SCHEME = rootless
INSTALL_TARGET_PROCESSES = Preferences AppStore SpringBoard Siri assistantd assistant_service SiriViewService

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = iOS26Spoofer KFNGemini
TOOL_NAME = kfngemini

iOS26Spoofer_FILES = Tweak.x KFNLockScreen.x KFNStatusBatteryNative.x KFNHomeGrid.x
iOS26Spoofer_CFLAGS = -fobjc-arc
iOS26Spoofer_FRAMEWORKS = UIKit Foundation QuartzCore

KFNGemini_FILES = gemini/KFNGemini.m gemini/SAIConfig.m gemini/SAIClient.m
KFNGemini_CFLAGS = -fobjc-arc -Wno-unused-function
KFNGemini_FRAMEWORKS = Foundation

kfngemini_FILES = gemini/KFNConfigCLI.m gemini/SAIConfig.m gemini/SAIClient.m
kfngemini_CFLAGS = -fobjc-arc
kfngemini_FRAMEWORKS = Foundation
kfngemini_CODESIGN_FLAGS = -Sgemini/kfngemini.entitlements

include $(THEOS_MAKE_PATH)/tweak.mk
include $(THEOS_MAKE_PATH)/tool.mk

SUBPROJECTS += prefs
include $(THEOS_MAKE_PATH)/aggregate.mk
