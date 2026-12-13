LOCAL_PATH := $(call my-dir)

include $(CLEAR_VARS)

LOCAL_MODULE := cocos2dlua_shared

LOCAL_MODULE_FILENAME := libcocos2dlua

# Keep Android's native module list aligned with the existing Win32 client sources.
LOCAL_SRC_FILES := \
../../../Classes/AppDelegate.cpp \
../../../Classes/CursorTextField.cpp \
../../../Classes/MapTileInfo.cpp \
../../../Classes/MirTileMap.cpp \
../../../Classes/MyCharSet.cpp \
../../../Classes/MyKeyInsert.cpp \
../../../Classes/MyTextField.cpp \
../../../Classes/ODClient.cpp \
../../../Classes/ODSocket.cpp \
../../../Classes/PixelCollision.cpp \
../../../Classes/RemindShader.cpp \
../../../Classes/RenderShader.cpp \
../../../Classes/SpriteX.cpp \
../../../Classes/mir/Common.cpp \
../../../Classes/mir/FileCache.cpp \
../../../Classes/mir/MirFileLoader.cpp \
../../../Classes/mir/RandomAccessFile.cpp \
../../../Classes/mir/WILReader.cpp \
../../../Classes/mir/WZLReader.cpp \
../../../luaExtra/lua_cocos2dx_extratools.cpp \
hellolua/main.cpp

# Resolve client, MIR/WIL/WZL, and local Lua binding headers.
LOCAL_C_INCLUDES := $(LOCAL_PATH)/../../../Classes $(LOCAL_PATH)/../../../Classes/mir $(LOCAL_PATH)/../../../luaExtra

# _COCOS_HEADER_ANDROID_BEGIN
# _COCOS_HEADER_ANDROID_END

LOCAL_STATIC_LIBRARIES := cocos2d_lua_static

# _COCOS_LIB_ANDROID_BEGIN
# _COCOS_LIB_ANDROID_END

include $(BUILD_SHARED_LIBRARY)

$(call import-module,scripting/lua-bindings/proj.android)

# _COCOS_LIB_IMPORT_ANDROID_BEGIN
# _COCOS_LIB_IMPORT_ANDROID_END
