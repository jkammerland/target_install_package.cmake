file(
  APPEND "${root}/src/CMakeLists.txt"
  [=[
add_library(automatic INTERFACE)
target_install_package(automatic)
add_library(custom INTERFACE)
target_install_package(custom SBOM SBOM_NAME custom SBOM_LICENSE MIT SBOM_DESTINATION share/custom)
]=])
run("${CMAKE_COMMAND}"
    -S
    "${root}/src"
    -B
    "${build}"
    ${generator}
    -DCMAKE_BUILD_TYPE=Release
    -DCMAKE_INSTALL_LIBDIR=lib
    -DCMAKE_INSTALL_SBOM_FORMATS=spdx)
run("${CMAKE_COMMAND}"
    --install
    "${build}"
    --config
    Release
    --prefix
    "${prefix}")

file(
  GLOB_RECURSE documents
  RELATIVE "${prefix}"
  "${prefix}/*.spdx.json")
list(SORT documents)
if(NOT documents STREQUAL "lib/sbom/automatic/automatic-Release.spdx.json;share/custom/custom-Release.spdx.json")
  message(FATAL_ERROR "Unexpected installed SBOMs: ${documents}")
endif()
foreach(document IN LISTS documents)
  file(READ "${prefix}/${document}" content)
  string(JSON size LENGTH "${content}" "@graph")
  if(size LESS 1)
    message(FATAL_ERROR "Empty graph in ${document}")
  endif()
endforeach()

run("${CMAKE_COMMAND}"
    --install
    "${build}"
    --config
    Release
    --component
    Development
    --prefix
    "${root}/sdk")
file(GLOB_RECURSE automatic_docs "${root}/sdk/lib/sbom/automatic/*.spdx.json")
if(automatic_docs OR NOT EXISTS "${root}/sdk/share/cmake/automatic/automaticConfig.cmake")
  message(FATAL_ERROR "Unexpected Development payload for the automatic export")
endif()
