# language: make, file: Makefile
# Theos library target -- produces OxideCheat.dylib for arm64/arm64e iOS 14+.
# requires: THEOS + iOS SDK 16+ in $THEOS/sdks, and Dobby in vendor/.
TARGET = iphone:clang:latest:14.0
ARCHS = arm64 arm64e
INSTALL_TARGET_PROCESSES = Oxide

include $(THEOS)/makefiles/common.mk

LIBRARY_NAME = OxideCheat
OxideCheat_FILES = $(wildcard src/*.mm)
OxideCheat_CFLAGS = -fobjc-arc -std=c++17 -Isrc -Ivendor/include \
                    -DOCD_HAVE_DOBBY=1 -Wno-unused-function -Wno-unused-variable
OxideCheat_LDFLAGS = -Lvendor/lib -ldobby -undefined dynamic_lookup \
                      -Wl,-not_for_dyld_shared_cache
OxideCheat_FRAMEWORKS = UIKit Foundation QuartzCore CoreGraphics
OxideCheat_INSTALL = /usr/lib

include $(THEOS_MAKE_PATH)/library.mk
