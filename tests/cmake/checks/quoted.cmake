file(
  WRITE "${root}/prefix REQUIRED here/QuotedDepConfig.cmake"
  [=[
if(NOT QuotedDep_FIND_COMPONENTS STREQUAL "Widgets")
  message(FATAL_ERROR "Lost implicit component")
endif()
]=])
file(
  APPEND "${root}/src/CMakeLists.txt"
  [=[
add_library(sample INTERFACE)
target_install_package(sample COMPONENT_DEPENDENCIES
  Extra "QuotedDep REQUIRED Widgets CONFIG PATHS \"${CMAKE_SOURCE_DIR}/../prefix REQUIRED here\" NO_DEFAULT_PATH"
  Missing "TipAbsent REQUIRED CONFIG PATHS \"${CMAKE_SOURCE_DIR}/missing\" NO_DEFAULT_PATH")
]=])
run("${CMAKE_COMMAND}" -S "${root}/src" -B "${build}" ${generator})
run("${CMAKE_COMMAND}" --install "${build}" --prefix "${prefix}")

file(
  WRITE "${root}/use/CMakeLists.txt"
  [=[
cmake_minimum_required(VERSION 3.25)
project(use NONE)
set(CMAKE_FIND_REQUIRED ON)
find_package(sample REQUIRED CONFIG ${mode} Extra OPTIONAL_COMPONENTS Missing)
if(NOT sample_Extra_FOUND OR sample_Missing_FOUND)
  message(FATAL_ERROR "Incorrect component availability")
endif()
]=])
foreach(mode IN ITEMS COMPONENTS OPTIONAL_COMPONENTS)
  run("${CMAKE_COMMAND}"
      -S
      "${root}/use"
      -B
      "${root}/${mode}"
      ${generator}
      "-DCMAKE_PREFIX_PATH=${prefix}"
      "-Dmode=${mode}")
endforeach()
