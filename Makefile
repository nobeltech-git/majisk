# Rootful:  make package FINALPACKAGE=1
# Rootless: make package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=rootless
TARGET := iphone:clang:16.5:15.0
ARCHS = arm64 arm64e
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = CCEdit
CCEdit_FILES = Tweak.x CCELayout.c CCEStore.m CCEModuleInfo.m CCETileLabels.m CCEGallery.m CCEEditor.m
CCEdit_CFLAGS = -fobjc-arc -Wall -Wextra -Wno-unused-parameter
CCEdit_FRAMEWORKS = UIKit QuartzCore

include $(THEOS_MAKE_PATH)/tweak.mk

test::
	$(MAKE) -C tests
