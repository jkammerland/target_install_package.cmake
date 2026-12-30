cmake_minimum_required(VERSION 4.5)
project(
  tip_apk
  VERSION 1.0.0
  LANGUAGES C)

if(NOT ANDROID)
  message(FATAL_ERROR "Configure this example with the Android NDK toolchain.")
endif()
include("../../cmake/load_target_install_package.cmake")

# Stage only the runtime payload in this packaging example.
add_library(probe SHARED probe.c)
install(TARGETS probe LIBRARY DESTINATION "lib/${ANDROID_ABI}")
install(FILES AndroidManifest.xml DESTINATION .)

export_cpack(
  GENERATORS
  APK
  ADDITIONAL_CPACK_VARS
  CPACK_SET_DESTDIR
  OFF
  CPACK_APK_SIGN
  OFF
  CPACK_PACKAGE_FILE_NAME
  tip-probe)
