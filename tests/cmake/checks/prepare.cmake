file(APPEND "${root}/src/CMakeLists.txt" "add_subdirectory(assets)\n")
file(WRITE "${root}/src/assets/input.txt" "asset dependency")
file(
  WRITE "${root}/src/assets/CMakeLists.txt"
  [=[
add_library(sample INTERFACE)
add_custom_target(generate_assets
  COMMAND "${CMAKE_COMMAND}" -E copy "${CMAKE_SOURCE_DIR}/lib.cpp" "${CMAKE_BINARY_DIR}/assets.txt")
target_install_package(sample ADDITIONAL_FILES "${CMAKE_BINARY_DIR}/assets.txt"
  ADDITIONAL_FILES_BUILD_DEPENDS generate_assets input.txt ADDITIONAL_FILES_COMPONENTS Assets)

add_library(unrelated STATIC "${CMAKE_SOURCE_DIR}/lib.cpp")
target_install_package(unrelated)
file(GENERATE OUTPUT "${CMAKE_BINARY_DIR}/unrelated-$<CONFIG>" CONTENT "$<TARGET_FILE:unrelated>")
]=])
run("${CMAKE_COMMAND}"
    -S
    "${root}/src"
    -B
    "${build}"
    ${generator}
    -DCMAKE_BUILD_TYPE=Release)
run("${CMAKE_COMMAND}"
    --build
    "${build}"
    --config
    Release
    --target
    install_prep/Assets)
file(READ "${build}/unrelated-Release" unrelated)
if(EXISTS "${unrelated}")
  message(FATAL_ERROR "Assets preparation built an unrelated library")
endif()

run("${CMAKE_COMMAND}"
    --install
    "${build}"
    --config
    Release
    --prefix
    "${prefix}"
    --component
    Assets)
run("${CMAKE_COMMAND}" -E compare_files "${root}/src/lib.cpp" "${prefix}/assets.txt")

# Replacing the list also restores the default component and validation.
file(APPEND "${root}/src/assets/CMakeLists.txt" "target_install_package(sample ADDITIONAL_FILES input.txt)\n")
run("${CMAKE_COMMAND}"
    -S
    "${root}/src"
    -B
    "${root}/replace"
    ${generator}
    -DCMAKE_BUILD_TYPE=Release)
run("${CMAKE_COMMAND}"
    --install
    "${root}/replace"
    --config
    Release
    --component
    Assets
    --prefix
    "${root}/old")
if(EXISTS "${root}/old/input.txt")
  message(FATAL_ERROR "Replacement retained the previous component")
endif()
run("${CMAKE_COMMAND}" --build "${root}/replace" --config Release)
run("${CMAKE_COMMAND}"
    --install
    "${root}/replace"
    --config
    Release
    --component
    Development
    --prefix
    "${root}/new")
run("${CMAKE_COMMAND}" -E compare_files "${root}/src/assets/input.txt" "${root}/new/input.txt")

file(
  APPEND "${root}/src/assets/CMakeLists.txt"
  [=[
target_install_package(sample ADDITIONAL_FILES "${CMAKE_BINARY_DIR}/a.txt" missing.txt ADDITIONAL_FILES_BUILD_DEPENDS generate_assets)
]=])
execute_process(
  COMMAND "${CMAKE_COMMAND}" -S "${root}/src" -B "${root}/invalid" ${generator}
  RESULT_VARIABLE result
  ERROR_VARIABLE diagnostic)
if(result EQUAL 0 OR NOT diagnostic MATCHES "Additional file to install not found")
  message(FATAL_ERROR "Expected a missing file diagnostic, got ${diagnostic}")
endif()
