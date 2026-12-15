APP_STL := gnustl_static

APP_CPPFLAGS := -frtti -DCC_ENABLE_CHIPMUNK_INTEGRATION=1 -std=c++11 -fsigned-char
APP_LDFLAGS := -latomic

# Keep the legacy Cocos 3.10 build on a widely supported 32-bit ARM ABI.
APP_ABI := armeabi-v7a

# GLES2 headers are unavailable in the NDK's default android-3 sysroot.
# Android 2.3 (API 9) provides the GLES2 platform headers used by Cocos2d-x.
APP_PLATFORM := android-9


ifeq ($(NDK_DEBUG),1)
  APP_CPPFLAGS += -DCOCOS2D_DEBUG=1
  APP_OPTIM := debug
else
  APP_CPPFLAGS += -DNDEBUG
  APP_OPTIM := release
endif
