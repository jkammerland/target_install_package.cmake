# Android APK packaging probe

Build an unsigned APK with CMake 4.5+, Ninja, a JDK, and an Android SDK containing build tools, a platform and the NDK. Set `ANDROID_HOME` to the SDK and `ANDROID_NDK` to its installed NDK directory. From the repository root, run

```sh
cmake -S examples/android-apk -B build/apk -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$ANDROID_NDK/build/cmake/android.toolchain.cmake" \
  -DANDROID_ABI=arm64-v8a -DANDROID_PLATFORM=android-26 -DCMAKE_BUILD_TYPE=Release
cmake --build build/apk
(cd build/apk && cpack && unzip -l tip-probe.apk)
```

Check for `AndroidManifest.xml` and `lib/arm64-v8a/libprobe.so`. All install destinations in this example are relative. Setting `CPACK_SET_DESTDIR OFF` lets CPack stage the manifest at the archive root without the host install prefix. The probe contains no launchable activity and requires signing before device installation.
