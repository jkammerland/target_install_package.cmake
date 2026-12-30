cmake_minimum_required(VERSION 4.5)
if(NOT CMAKE_VERSION VERSION_LESS 4.6)
  message(FATAL_ERROR "This experiment uses the CMake 4.5 activation value. Check the experimental features guide for your version.")
endif()
set(CMAKE_EXPERIMENTAL_EXPORT_PACKAGE_DEPENDENCIES "1942b4fa-b2c5-4546-9385-83f254070067")
project(
  Compare
  VERSION 1.0
  LANGUAGES CXX)
include("../../cmake/load_target_install_package.cmake")

# Package and imported target intentionally have different names.
find_package(TipProvider CONFIG REQUIRED PATHS "${CMAKE_CURRENT_SOURCE_DIR}/provider" NO_DEFAULT_PATH)
foreach(mode IN ITEMS Native Explicit)
  add_library(${mode} STATIC value.cpp)
  target_link_libraries(${mode} PRIVATE Vendor::implementation)
endforeach()

install(TARGETS Native EXPORT Native)
install(
  EXPORT Native
  FILE NativeConfig.cmake
  DESTINATION share/cmake/Native
  NAMESPACE Native::
  EXPORT_PACKAGE_DEPENDENCIES)
target_install_package(Explicit PUBLIC_DEPENDENCIES "TipProvider CONFIG")
