# KFN Gemini Siri tweak + terminal configuration tool, built together by Theos.
# All instance variables are declared before either instance makefile is included.
TARGET := iphone:clang:16.5:16.0
THEOS_PACKAGE_SCHEME = rootless
ARCHS = arm64
INSTALL_TARGET_PROCESSES = Siri assistantd assistant_service

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = KFNGemini
TOOL_NAME = kfngemini

KFNGemini_FILES = KFNGemini.m SAIConfig.m SAIClient.m
KFNGemini_FRAMEWORKS = Foundation
KFNGemini_CFLAGS = -fobjc-arc -Wno-unused-function

kfngemini_FILES = KFNConfigCLI.m SAIConfig.m SAIClient.m
kfngemini_FRAMEWORKS = Foundation
kfngemini_CFLAGS = -fobjc-arc
kfngemini_CODESIGN_FLAGS = -Skfngemini.entitlements

include $(THEOS_MAKE_PATH)/tweak.mk
include $(THEOS_MAKE_PATH)/tool.mk
