# Build with Theos as an alternative to build.sh:
#   make package THEOS_PACKAGE_SCHEME=rootless FINALPACKAGE=1
TARGET := iphone:clang:16.5:16.0
THEOS_PACKAGE_SCHEME = rootless
ARCHS = arm64
INSTALL_TARGET_PROCESSES = Siri assistantd assistant_service

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = KFNGemini
KFNGemini_FILES = KFNGemini.m SAIConfig.m SAIClient.m
KFNGemini_FRAMEWORKS = Foundation
KFNGemini_CFLAGS = -fobjc-arc -Wno-unused-function

include $(THEOS_MAKE_PATH)/tweak.mk

TOOL_NAME = kfngemini
kfngemini_FILES = kfngemini.m SAIConfig.m SAIClient.m
kfngemini_FRAMEWORKS = Foundation
kfngemini_CFLAGS = -fobjc-arc
kfngemini_CODESIGN_FLAGS = -Skfngemini.entitlements
include $(THEOS_MAKE_PATH)/tool.mk
