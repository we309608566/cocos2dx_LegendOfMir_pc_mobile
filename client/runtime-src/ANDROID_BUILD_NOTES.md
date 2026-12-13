# Android build notes

## Engine and toolchain

- The Android Studio project targets the Cocos2d-x 3.10 API.
- The engine is pinned at `client/cocos2d-x` to commit `67f4be538b96f9506c30e56e7e5266c0b34e9d26` (tag `cocos2d-x-3.10`).
- The legacy project uses Android SDK platform 22, Build Tools 22.0.1, Gradle 2.4, Java 8 for Gradle, and NDK r10c.
- CI checks out only the engine directories needed by this Android target and sets `NDK_MODULE_PATH` from the original project layout.

## Native client integration

- Android.mk compiles the native client classes under `Classes/`, the WIL/WZL reader sources under `Classes/mir/`, and `luaExtra/lua_cocos2dx_extratools.cpp`.
- AppDelegate registers the project-specific Lua extensions after the standard Cocos Lua modules.
- The text-field header uses the portable Cocos include path `ui/UITextField.h`.

## APK assets and versions

- The Gradle pre-build task copies `client/src/` and the project-root `client/config.json` into the APK assets.
- If `client/res/` is present, it is copied into the APK as well.
- APK versioning starts at `0.0.1`; the CI workflow increments the patch component and Android versionCode only after a successful APK build.

## Known resource limitation

The current repository snapshot does not contain `client/res/`. The repository README states that the original `MirApp.rar` does not include this resource directory. The app can package its Lua entry scripts and launcher configuration, but the login UI and in-game scenes still need the original resource files before those flows can be considered complete.
