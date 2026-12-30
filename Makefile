ARCHS = armv7
TARGET = iphone:clang:9.3:9.0
INSTALL_TARGET_PROCESSES = SpringBoard
THEOS_PLATFORM_DEB_COMPRESSION_TYPE = gzip

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = Pad15
Pad15_FILES = Tweak.x
Pad15_CFLAGS = -fobjc-arc -Wno-deprecated-declarations
Pad15_FRAMEWORKS = UIKit QuartzCore CoreGraphics

include $(THEOS_MAKE_PATH)/tweak.mk
