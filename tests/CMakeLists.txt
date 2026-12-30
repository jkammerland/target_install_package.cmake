# cmake .. -DCMAKE_INSTALL_PREFIX=./install -DPROJECT_LOG_COLORS=ON --log-level=TRACE -Dtarget_install_package_BUILD_TESTS=ON && cmake --build . && cmake --install .

project(tests VERSION 1.0.0)

# Prefer a pre-installed fmt (CI/system) and fall back to CPM if unavailable.
find_package(fmt CONFIG QUIET)
if(fmt_FOUND)
  if(TARGET fmt::fmt AND NOT TARGET fmt)
    add_library(fmt ALIAS fmt::fmt)
  endif()
endif()

if(NOT TARGET fmt)
  include(get_cpm.cmake)
  set(FMT_INSTALL ON)
  cpmaddpackage("gh:fmtlib/fmt#53d006abfdc0653f7d3e4e180e694fcb720524b5")
endif()

# Use CMake's built-in property for position independent code instead of -fPIC.
if(TARGET fmt)
  get_target_property(_fmt_aliased fmt ALIASED_TARGET)
  if(_fmt_aliased)
    set(_fmt_target "${_fmt_aliased}")
  else()
    set(_fmt_target fmt)
  endif()

  get_target_property(_fmt_imported "${_fmt_target}" IMPORTED)
  if(NOT _fmt_imported)
    set_target_properties("${_fmt_target}" PROPERTIES POSITION_INDEPENDENT_CODE ON)
  endif()
endif()

add_library(static2 STATIC)
target_sources(
  static2
  PRIVATE src2.cpp
  PUBLIC FILE_SET HEADERS BASE_DIRS "${CMAKE_CURRENT_SOURCE_DIR}/include" FILES "include/static2/header.h")

# Test it works with both target_include_directories and FILE_SET
target_compile_definitions(static2 PUBLIC "STATIC=1")
target_configure_sources(
  static2
  PUBLIC
  OUTPUT_DIR
  ${CMAKE_CURRENT_BINARY_DIR}/include/static2
  BASE_DIRS
  ${CMAKE_CURRENT_BINARY_DIR}/include
  FILE_SET
  HEADERS
  FILES
  ${CMAKE_CURRENT_SOURCE_DIR}/include/static2/version.h.in)

target_configure_sources(
  static2
  PRIVATE
  OUTPUT_DIR
  ${CMAKE_CURRENT_BINARY_DIR}/include/static2
  FILE_SET
  private_headers
  BASE_DIRS
  ${CMAKE_CURRENT_BINARY_DIR}/include
  FILES
  ${CMAKE_CURRENT_SOURCE_DIR}/include/static2/internal.h.in)

target_compile_features(static2 PUBLIC cxx_std_17)
target_install_package(static2 EXPORT_NAME "my_static_package")

add_library(static1 STATIC)
target_sources(static1 PRIVATE src1.cpp)
target_compile_definitions(static1 PUBLIC "STATIC=1")
# Declare public headers for static1 Using FILE_SET (CMake 3.23+) PUBLIC headers (default file set name "HEADERS")
target_sources(static1 PUBLIC FILE_SET HEADERS BASE_DIRS "${CMAKE_CURRENT_SOURCE_DIR}/include" FILES "include/tests/header.h")
# PRIVATE headers (custom file set name)
target_sources(
  static1
  PRIVATE FILE_SET
          private_headers
          TYPE
          HEADERS
          BASE_DIRS
          "${CMAKE_CURRENT_SOURCE_DIR}/include"
          FILES
          "include/tests/internal.h")

# Link static2 to static1
target_link_libraries(static1 PRIVATE static2 fmt::fmt)

target_compile_features(static1 PUBLIC cxx_std_17)

# target_install_package(static1 ADDITIONAL_TARGETS static2) UPDATED THIS TO TEST
target_install_package(static1 EXPORT_NAME "my_static_package" PUBLIC_DEPENDENCIES "fmt CONFIG") # Same export as static2

add_library(shared1 SHARED)
target_sources(shared1 PRIVATE src1.cpp)
target_sources(
  shared1
  PUBLIC FILE_SET
         HEADERS
         BASE_DIRS
         "${CMAKE_CURRENT_SOURCE_DIR}/include"
         "${CMAKE_CURRENT_BINARY_DIR}/include"
         FILES
         "include/tests/header.h")
target_compile_definitions(shared1 PRIVATE "SHARED=1") # PRIVATE FOR TESTING
set_target_properties(shared1 PROPERTIES POSITION_INDEPENDENT_CODE ON)
target_link_libraries(shared1 PUBLIC fmt::fmt)
# Windows-specific: ensure import library is generated
if(WIN32)
  set_target_properties(shared1 PROPERTIES WINDOWS_EXPORT_ALL_SYMBOLS ON)
endif()

target_install_package(shared1 PUBLIC_DEPENDENCIES "fmt CONFIG")

add_library(interface1 INTERFACE)
target_include_directories(interface1 INTERFACE include)
target_compile_definitions(interface1 INTERFACE "INTERFACE=1")

add_executable(${PROJECT_NAME} main.cpp)
target_link_libraries(${PROJECT_NAME} PRIVATE static1 shared1 interface1)
target_compile_definitions(${PROJECT_NAME} PRIVATE "SHARED=1") # Need to re-enable because it is PRIVATE above
target_install_package(${PROJECT_NAME})

add_executable(bin0)
target_sources(bin0 PRIVATE src3.cpp)
target_link_libraries(bin0 PRIVATE fmt)
target_include_directories(bin0 PRIVATE include)
target_install_package(bin0 COMPONENT "Binaries")

add_library(component-devel SHARED)
target_sources(component-devel PRIVATE src4.cpp)
target_link_libraries(component-devel PRIVATE fmt)
target_sources(component-devel PUBLIC FILE_SET HEADERS BASE_DIRS "${CMAKE_CURRENT_SOURCE_DIR}/include" FILES "include/component/component-devel.hpp")

target_compile_features(component-devel PUBLIC cxx_std_17)
# Windows-specific: ensure import library is generated
if(WIN32)
  set_target_properties(component-devel PROPERTIES WINDOWS_EXPORT_ALL_SYMBOLS ON)
endif()
target_configure_sources(
  component-devel
  PUBLIC
  OUTPUT_DIR
  ${CMAKE_CURRENT_BINARY_DIR}/include/component
  BASE_DIRS
  ${CMAKE_CURRENT_BINARY_DIR}/include
  FILES
  include/component/configure_me.h)

target_install_package(component-devel COMPONENT "Developer")

set(_tip_layout_test_script "${CMAKE_CURRENT_SOURCE_DIR}/cmake/run_layout_matrix_test.cmake")
set(_tip_layout_test_root "${CMAKE_CURRENT_BINARY_DIR}/layout-matrix")
set(_tip_component_test_script "${CMAKE_CURRENT_SOURCE_DIR}/cmake/run_component_dependencies_test.cmake")
set(_tip_component_test_root "${CMAKE_CURRENT_BINARY_DIR}/component-dependencies")
set(_tip_installed_consumer_script "${CMAKE_CURRENT_SOURCE_DIR}/cmake/run_installed_consumer_test.cmake")
set(_tip_installed_consumer_test_root "${CMAKE_CURRENT_BINARY_DIR}/installed-consumer")
get_filename_component(_tip_repo_root "${CMAKE_CURRENT_LIST_DIR}/.." ABSOLUTE)

set(_tip_layout_test_common_args "-DTIP_REPO_ROOT=${_tip_repo_root}" "-DTIP_LAYOUT_TEST_ROOT=${_tip_layout_test_root}" "-DTIP_CMAKE_GENERATOR=${CMAKE_GENERATOR}")

if(CMAKE_MAKE_PROGRAM)
  list(APPEND _tip_layout_test_common_args "-DTIP_CMAKE_MAKE_PROGRAM=${CMAKE_MAKE_PROGRAM}")
endif()
if(CMAKE_C_COMPILER)
  list(APPEND _tip_layout_test_common_args "-DTIP_C_COMPILER=${CMAKE_C_COMPILER}")
endif()
if(CMAKE_CXX_COMPILER)
  list(APPEND _tip_layout_test_common_args "-DTIP_CXX_COMPILER=${CMAKE_CXX_COMPILER}")
endif()
if(CMAKE_TOOLCHAIN_FILE)
  list(APPEND _tip_layout_test_common_args "-DTIP_CMAKE_TOOLCHAIN_FILE=${CMAKE_TOOLCHAIN_FILE}")
endif()
if(CMAKE_GENERATOR_PLATFORM)
  list(APPEND _tip_layout_test_common_args "-DTIP_CMAKE_GENERATOR_PLATFORM=${CMAKE_GENERATOR_PLATFORM}")
endif()
if(CMAKE_GENERATOR_TOOLSET)
  list(APPEND _tip_layout_test_common_args "-DTIP_CMAKE_GENERATOR_TOOLSET=${CMAKE_GENERATOR_TOOLSET}")
endif()

enable_testing()
add_test(NAME tests_main COMMAND tests)

foreach(_tip_layout IN ITEMS fhs split_debug split_all)
  add_test(NAME "install_layout_${_tip_layout}" COMMAND ${CMAKE_COMMAND} "-DTIP_LAYOUT=${_tip_layout}" "-DTIP_LAYOUT_TEST_CONFIG=Debug" ${_tip_layout_test_common_args} -P "${_tip_layout_test_script}")
  set_tests_properties("install_layout_${_tip_layout}" PROPERTIES LABELS "install-layout")
endforeach()

foreach(_tip_layout IN ITEMS split_debug split_all)
  add_test(NAME "install_layout_${_tip_layout}_release" COMMAND ${CMAKE_COMMAND} "-DTIP_LAYOUT=${_tip_layout}" "-DTIP_LAYOUT_TEST_CONFIG=Release" ${_tip_layout_test_common_args} -P
                                                                "${_tip_layout_test_script}")
  set_tests_properties("install_layout_${_tip_layout}_release" PROPERTIES LABELS "install-layout")
endforeach()

foreach(_tip_middle_config IN ITEMS RelWithDebInfo MinSizeRel)
  string(TOLOWER "${_tip_middle_config}" _tip_middle_config_lower)
  add_test(NAME "install_layout_fhs_${_tip_middle_config_lower}" COMMAND ${CMAKE_COMMAND} "-DTIP_LAYOUT=fhs" "-DTIP_LAYOUT_TEST_CONFIG=${_tip_middle_config}" ${_tip_layout_test_common_args} -P
                                                                         "${_tip_layout_test_script}")
  set_tests_properties("install_layout_fhs_${_tip_middle_config_lower}" PROPERTIES LABELS "install-layout")

  add_test(NAME "install_layout_fhs_release_consumed_by_${_tip_middle_config_lower}"
           COMMAND ${CMAKE_COMMAND} "-DTIP_LAYOUT=fhs" "-DTIP_LAYOUT_TEST_CONFIG=Release" "-DTIP_LAYOUT_CONSUMER_CONFIG=${_tip_middle_config}" ${_tip_layout_test_common_args} -P
                   "${_tip_layout_test_script}")
  set_tests_properties("install_layout_fhs_release_consumed_by_${_tip_middle_config_lower}" PROPERTIES LABELS "install-layout;import-config-mapping")
endforeach()

set(_tip_component_test_common_args "-DTIP_REPO_ROOT=${_tip_repo_root}" "-DTIP_COMPONENT_TEST_ROOT=${_tip_component_test_root}" "-DTIP_COMPONENT_TEST_CONFIG=Debug"
                                    "-DTIP_CMAKE_GENERATOR=${CMAKE_GENERATOR}")

if(CMAKE_MAKE_PROGRAM)
  list(APPEND _tip_component_test_common_args "-DTIP_CMAKE_MAKE_PROGRAM=${CMAKE_MAKE_PROGRAM}")
endif()
if(CMAKE_C_COMPILER)
  list(APPEND _tip_component_test_common_args "-DTIP_C_COMPILER=${CMAKE_C_COMPILER}")
endif()
if(CMAKE_CXX_COMPILER)
  list(APPEND _tip_component_test_common_args "-DTIP_CXX_COMPILER=${CMAKE_CXX_COMPILER}")
endif()
if(CMAKE_TOOLCHAIN_FILE)
  list(APPEND _tip_component_test_common_args "-DTIP_CMAKE_TOOLCHAIN_FILE=${CMAKE_TOOLCHAIN_FILE}")
endif()
if(CMAKE_GENERATOR_PLATFORM)
  list(APPEND _tip_component_test_common_args "-DTIP_CMAKE_GENERATOR_PLATFORM=${CMAKE_GENERATOR_PLATFORM}")
endif()
if(CMAKE_GENERATOR_TOOLSET)
  list(APPEND _tip_component_test_common_args "-DTIP_CMAKE_GENERATOR_TOOLSET=${CMAKE_GENERATOR_TOOLSET}")
endif()

add_test(NAME component_dependencies COMMAND ${CMAKE_COMMAND} ${_tip_component_test_common_args} -P "${_tip_component_test_script}")
set_tests_properties(component_dependencies PROPERTIES LABELS "component-dependencies")

set(_tip_installed_consumer_main_install_config "$<CONFIG>")
if(NOT CMAKE_CONFIGURATION_TYPES)
  set(_tip_installed_consumer_main_install_config "${CMAKE_BUILD_TYPE}")
endif()

add_test(NAME installed_target_install_package_consumer
         COMMAND ${CMAKE_COMMAND} "-DTIP_REPO_ROOT=${_tip_repo_root}" "-DTIP_MAIN_BUILD_DIR=${CMAKE_BINARY_DIR}" "-DTIP_MAIN_INSTALL_CONFIG=${_tip_installed_consumer_main_install_config}"
                 "-DTIP_CONSUMER_TEST_ROOT=${_tip_installed_consumer_test_root}" "-DTIP_FMT_DIR=${fmt_DIR}" ${_tip_layout_test_common_args} -P "${_tip_installed_consumer_script}")
set_tests_properties(installed_target_install_package_consumer PROPERTIES LABELS "consumer;install")

# Exercise fresh consumers and the public check's failure diagnostics independently.
foreach(
  _tip_check_case IN
  ITEMS success
        missing-dependency
        broken-relocation
        no-tests
        cross-build
        cross-emulator
        cross-rooted
        bracket-values
        outside-prefix)
  add_test(NAME "installed_consumer_check_${_tip_check_case}"
           COMMAND ${CMAKE_COMMAND} "-DTIP_CHECK_CASE=${_tip_check_case}" "-DTIP_REPO_ROOT=${_tip_repo_root}" "-DTIP_CHECK_TEST_ROOT=${CMAKE_BINARY_DIR}/cc" ${_tip_layout_test_common_args} -P
                   "${CMAKE_CURRENT_SOURCE_DIR}/cmake/run_consumer_check_test.cmake")
  set_tests_properties("installed_consumer_check_${_tip_check_case}" PROPERTIES LABELS "consumer;install")
endforeach()

option(target_install_package_BUILD_PROOF_TESTS "Enable proof tests for known review findings" ON)
set(target_install_package_PROOF_CONTAINER_RUNTIME
    "podman"
    CACHE STRING "Container runtime used by container proof tests")
set(target_install_package_PROOF_SBOM_EXPERIMENTAL_VALUE
    ""
    CACHE STRING "CMake 4.3/4.4 experimental SBOM activation value used by SBOM proof tests (unused on CMake 4.5+)")
set(target_install_package_PROOF_OLD_CMAKE_COMMAND
    ""
    CACHE FILEPATH "Optional CMake 3.25-4.2 executable used to run old-CMake feature guard proofs from newer CMake test configurations")
set(target_install_package_PROOF_APPIMAGE_TOOL_EXECUTABLE
    ""
    CACHE FILEPATH "Optional appimagetool executable used by the live AppImage proof")
set(target_install_package_PROOF_APPIMAGE_PATCHELF_EXECUTABLE
    ""
    CACHE FILEPATH "Optional patchelf executable used by the live AppImage proof")
set(target_install_package_PROOF_APPIMAGE_RUNTIME_FILE
    ""
    CACHE FILEPATH "Optional pinned AppImage runtime used by the live AppImage proof")

if(target_install_package_BUILD_PROOF_TESTS)
  set(_tip_proof_test_root "${CMAKE_CURRENT_BINARY_DIR}/proofs")
  set(_tip_proof_script_dir "${CMAKE_CURRENT_SOURCE_DIR}/cmake")
  set(_tip_proof_common_args "-DTIP_REPO_ROOT=${_tip_repo_root}" "-DTIP_PROOF_TEST_ROOT=${_tip_proof_test_root}" "-DTIP_CMAKE_GENERATOR=${CMAKE_GENERATOR}")

  if(CMAKE_MAKE_PROGRAM)
    list(APPEND _tip_proof_common_args "-DTIP_CMAKE_MAKE_PROGRAM=${CMAKE_MAKE_PROGRAM}")
  endif()
  if(CMAKE_C_COMPILER)
    list(APPEND _tip_proof_common_args "-DTIP_C_COMPILER=${CMAKE_C_COMPILER}")
  endif()
  if(CMAKE_CXX_COMPILER)
    list(APPEND _tip_proof_common_args "-DTIP_CXX_COMPILER=${CMAKE_CXX_COMPILER}")
  endif()
  if(CMAKE_TOOLCHAIN_FILE)
    list(APPEND _tip_proof_common_args "-DTIP_CMAKE_TOOLCHAIN_FILE=${CMAKE_TOOLCHAIN_FILE}")
  endif()
  if(CMAKE_GENERATOR_PLATFORM)
    list(APPEND _tip_proof_common_args "-DTIP_CMAKE_GENERATOR_PLATFORM=${CMAKE_GENERATOR_PLATFORM}")
  endif()
  if(CMAKE_GENERATOR_TOOLSET)
    list(APPEND _tip_proof_common_args "-DTIP_CMAKE_GENERATOR_TOOLSET=${CMAKE_GENERATOR_TOOLSET}")
  endif()

  add_test(NAME proof_versioned_find_package COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_versioned_find_package_test.cmake")
  set_tests_properties(proof_versioned_find_package PROPERTIES LABELS "proof;review")

  if(CMAKE_VERSION VERSION_GREATER_EQUAL "4.4")
    add_test(NAME proof_cmake_44_version_compatibility COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_cmake_44_version_compatibility_test.cmake")
    set_tests_properties(proof_cmake_44_version_compatibility PROPERTIES LABELS "proof;review;cmake-4.4")

    add_test(NAME proof_multi_component_install COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_multi_component_install_test.cmake")
    set_tests_properties(proof_multi_component_install PROPERTIES LABELS "proof;review;cmake-4.4;install;components")

    if(target_install_package_PROOF_OLD_CMAKE_COMMAND)
      add_test(NAME proof_cmake_44_version_old_cmake_guard COMMAND "${target_install_package_PROOF_OLD_CMAKE_COMMAND}" ${_tip_proof_common_args} -P
                                                                   "${_tip_proof_script_dir}/proof_cmake_44_version_old_cmake_guard_test.cmake")
      set_tests_properties(proof_cmake_44_version_old_cmake_guard PROPERTIES LABELS "proof;review;cmake-4.4")
    endif()

    add_test(NAME proof_source_file_sets COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} "-DTIP_OLD_CMAKE_COMMAND=${target_install_package_PROOF_OLD_CMAKE_COMMAND}" -P
                                                 "${_tip_proof_script_dir}/proof_source_file_sets_test.cmake")
    set_tests_properties(proof_source_file_sets PROPERTIES LABELS "proof;review;cmake-4.4;sources")

    add_test(NAME proof_source_file_sets_failures COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_source_file_sets_failures_test.cmake")
    set_tests_properties(proof_source_file_sets_failures PROPERTIES LABELS "proof;review;cmake-4.4;sources")

    add_test(NAME proof_ordinary_source_extraction COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_ordinary_source_extraction_test.cmake")
    set_tests_properties(proof_ordinary_source_extraction PROPERTIES LABELS "proof;review;cmake-4.4;sources")

    add_test(NAME proof_ordinary_source_extraction_failures COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_ordinary_source_extraction_failures_test.cmake")
    set_tests_properties(proof_ordinary_source_extraction_failures PROPERTIES LABELS "proof;review;cmake-4.4;sources")

    add_test(NAME proof_consumer_local_source_libraries COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_consumer_local_source_libraries_test.cmake")
    set_tests_properties(proof_consumer_local_source_libraries PROPERTIES LABELS "proof;review;cmake-4.4;sources")

    add_test(NAME proof_consumer_local_source_library_failures COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_consumer_local_source_library_failures_test.cmake")
    set_tests_properties(proof_consumer_local_source_library_failures PROPERTIES LABELS "proof;review;cmake-4.4;sources")

    add_test(NAME proof_file_api_structural_package COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_file_api_structural_package_test.cmake")
    set_tests_properties(proof_file_api_structural_package PROPERTIES LABELS "proof;review;cmake-4.4;file-api")

    add_test(NAME proof_hybrid_sdk_package COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_hybrid_sdk_package_test.cmake")
    set_tests_properties(proof_hybrid_sdk_package PROPERTIES LABELS "proof;review;cmake-4.4;sources;example")
  else()
    add_test(NAME proof_cmake_44_version_old_cmake_guard COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_cmake_44_version_old_cmake_guard_test.cmake")
    set_tests_properties(proof_cmake_44_version_old_cmake_guard PROPERTIES LABELS "proof;review;cmake-4.4")
  endif()

  if(CMAKE_VERSION VERSION_LESS "4.4")
    add_test(NAME proof_source_file_sets_old_cmake_guard COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_source_file_sets_old_cmake_guard_test.cmake")
    set_tests_properties(proof_source_file_sets_old_cmake_guard PROPERTIES LABELS "proof;review;cmake-4.4;sources")
  elseif(target_install_package_PROOF_OLD_CMAKE_COMMAND)
    add_test(NAME proof_source_file_sets_old_cmake_guard COMMAND "${target_install_package_PROOF_OLD_CMAKE_COMMAND}" ${_tip_proof_common_args} -P
                                                                 "${_tip_proof_script_dir}/proof_source_file_sets_old_cmake_guard_test.cmake")
    set_tests_properties(proof_source_file_sets_old_cmake_guard PROPERTIES LABELS "proof;review;cmake-4.4;sources")
  endif()

  add_test(NAME proof_component_find_package COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_component_find_package_test.cmake")
  set_tests_properties(proof_component_find_package PROPERTIES LABELS "proof;review")

  add_test(NAME proof_cpack_component_metadata COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_cpack_component_metadata_test.cmake")
  set_tests_properties(proof_cpack_component_metadata PROPERTIES LABELS "proof;review;cpack")

  add_test(NAME proof_cpack_checksums COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_cpack_checksums_test.cmake")
  set_tests_properties(proof_cpack_checksums PROPERTIES LABELS "proof;review;cpack;checksums")

  if(CMAKE_VERSION VERSION_GREATER_EQUAL "4.2" AND CMAKE_HOST_SYSTEM_NAME STREQUAL "Linux")
    add_test(NAME proof_cpack_appimage_validation COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_cpack_appimage_validation_test.cmake")
    set_tests_properties(proof_cpack_appimage_validation PROPERTIES LABELS "proof;review;cpack;appimage;cmake-4.2")

    if(target_install_package_PROOF_APPIMAGE_TOOL_EXECUTABLE AND target_install_package_PROOF_APPIMAGE_PATCHELF_EXECUTABLE)
      add_test(
        NAME proof_cpack_appimage_real
        COMMAND
          ${CMAKE_COMMAND} ${_tip_proof_common_args} "-DTIP_APPIMAGE_TOOL_EXECUTABLE=${target_install_package_PROOF_APPIMAGE_TOOL_EXECUTABLE}"
          "-DTIP_APPIMAGE_PATCHELF_EXECUTABLE=${target_install_package_PROOF_APPIMAGE_PATCHELF_EXECUTABLE}" "-DTIP_APPIMAGE_RUNTIME_FILE=${target_install_package_PROOF_APPIMAGE_RUNTIME_FILE}" -P
          "${_tip_proof_script_dir}/proof_cpack_appimage_test.cmake")
      set_tests_properties(proof_cpack_appimage_real PROPERTIES LABELS "proof;review;cpack;appimage;cmake-4.2;live")
    else()
      message(STATUS "Skipping proof_cpack_appimage_real: set both AppImage proof executable paths to enable the live artifact proof")
    endif()
  endif()

  if(CMAKE_VERSION VERSION_LESS "4.2")
    add_test(NAME proof_cpack_appimage_old_cmake_guard COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_cpack_appimage_old_cmake_guard_test.cmake")
    set_tests_properties(proof_cpack_appimage_old_cmake_guard PROPERTIES LABELS "proof;review;cpack;appimage;cmake-4.2")
  elseif(target_install_package_PROOF_OLD_CMAKE_COMMAND)
    add_test(NAME proof_cpack_appimage_old_cmake_guard COMMAND "${target_install_package_PROOF_OLD_CMAKE_COMMAND}" ${_tip_proof_common_args} -P
                                                               "${_tip_proof_script_dir}/proof_cpack_appimage_old_cmake_guard_test.cmake")
    set_tests_properties(proof_cpack_appimage_old_cmake_guard PROPERTIES LABELS "proof;review;cpack;appimage;cmake-4.2")
  endif()

  if(CMAKE_VERSION VERSION_GREATER_EQUAL "4.3")
    set(_tip_cpack_compression_args ${_tip_proof_common_args} -DTIP_TEST_DEB=OFF)
    if(UNIX AND NOT APPLE)
      list(REMOVE_ITEM _tip_cpack_compression_args -DTIP_TEST_DEB=OFF)
      list(APPEND _tip_cpack_compression_args -DTIP_TEST_DEB=ON)
    endif()
    add_test(NAME proof_cpack_compression COMMAND ${CMAKE_COMMAND} ${_tip_cpack_compression_args} -P "${_tip_proof_script_dir}/proof_cpack_compression_test.cmake")
    set_tests_properties(proof_cpack_compression PROPERTIES LABELS "proof;review;cpack;compression;cmake-4.3")

    if(target_install_package_PROOF_OLD_CMAKE_COMMAND)
      add_test(NAME proof_cpack_compression_old_cmake_guard COMMAND "${target_install_package_PROOF_OLD_CMAKE_COMMAND}" ${_tip_proof_common_args} -P
                                                                    "${_tip_proof_script_dir}/proof_cpack_compression_old_cmake_guard_test.cmake")
      set_tests_properties(proof_cpack_compression_old_cmake_guard PROPERTIES LABELS "proof;review;cpack;compression;cmake-4.3")
    endif()

    add_test(NAME proof_archive_ownership COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_archive_ownership_test.cmake")
    set_tests_properties(proof_archive_ownership PROPERTIES LABELS "proof;review;cpack;reproducibility;cmake-4.3")

    if(target_install_package_PROOF_OLD_CMAKE_COMMAND)
      add_test(NAME proof_archive_ownership_old_cmake_guard COMMAND "${target_install_package_PROOF_OLD_CMAKE_COMMAND}" ${_tip_proof_common_args} -P
                                                                    "${_tip_proof_script_dir}/proof_archive_ownership_old_cmake_guard_test.cmake")
      set_tests_properties(proof_archive_ownership_old_cmake_guard PROPERTIES LABELS "proof;review;cpack;reproducibility;cmake-4.3")
    endif()
  else()
    add_test(NAME proof_cpack_compression_old_cmake_guard COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_cpack_compression_old_cmake_guard_test.cmake")
    set_tests_properties(proof_cpack_compression_old_cmake_guard PROPERTIES LABELS "proof;review;cpack;compression;cmake-4.3")
    add_test(NAME proof_archive_ownership_old_cmake_guard COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_archive_ownership_old_cmake_guard_test.cmake")
    set_tests_properties(proof_archive_ownership_old_cmake_guard PROPERTIES LABELS "proof;review;cpack;reproducibility;cmake-4.3")
  endif()

  if(CMAKE_VERSION VERSION_EQUAL "4.4.2")
    add_test(NAME proof_archive_reproducibility COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_archive_reproducibility_test.cmake")
    set_tests_properties(proof_archive_reproducibility PROPERTIES LABELS "proof;review;cpack;reproducibility;cmake-4.4")
  endif()

  add_test(NAME proof_cpack_native_component_dependencies COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_cpack_native_component_dependencies_test.cmake")
  set_tests_properties(proof_cpack_native_component_dependencies PROPERTIES LABELS "proof;review;cpack")

  add_test(NAME proof_cpack_single_component_filter COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_cpack_single_component_filter_test.cmake")
  set_tests_properties(proof_cpack_single_component_filter PROPERTIES LABELS "proof;review;cpack")

  foreach(_tip_cpack_proof defaults metadata_roundtrip argument_contract manual_components repeated_arguments scope_isolation)
    add_test(NAME proof_cpack_${_tip_cpack_proof} COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_cpack_${_tip_cpack_proof}_test.cmake")
    set_tests_properties(proof_cpack_${_tip_cpack_proof} PROPERTIES LABELS "proof;review;cpack")
  endforeach()

  add_test(NAME proof_cpack_call_site_context COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_cpack_call_site_context_test.cmake")
  set_tests_properties(proof_cpack_call_site_context PROPERTIES LABELS "proof;review;cpack")

  add_test(NAME proof_namelink_component COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_namelink_component_test.cmake")
  set_tests_properties(proof_namelink_component PROPERTIES LABELS "proof;review")

  add_test(NAME proof_substitution_mode_variables COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_substitution_mode_variables_test.cmake")
  set_tests_properties(proof_substitution_mode_variables PROPERTIES LABELS "proof;review")

  add_test(NAME proof_space_source_dir COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_space_source_dir_test.cmake")
  set_tests_properties(proof_space_source_dir PROPERTIES LABELS "proof;review")

  add_test(NAME proof_additional_targets_components COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_additional_targets_components_test.cmake")
  set_tests_properties(proof_additional_targets_components PROPERTIES LABELS "proof;review")

  add_test(NAME proof_executable_configure_sources COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_executable_configure_sources_test.cmake")
  set_tests_properties(proof_executable_configure_sources PROPERTIES LABELS "proof;review")

  add_test(NAME proof_library_relative_configure_sources COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_library_relative_configure_sources_test.cmake")
  set_tests_properties(proof_library_relative_configure_sources PROPERTIES LABELS "proof;review;install")

  add_test(NAME proof_additional_files_components COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_additional_files_components_test.cmake")
  set_tests_properties(proof_additional_files_components PROPERTIES LABELS "proof;review")

  add_test(NAME proof_basic_static_consumption COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_basic_static_consumption_test.cmake")
  set_tests_properties(proof_basic_static_consumption PROPERTIES LABELS "proof;review;consumer")

  add_test(NAME proof_unknown_arguments COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_unknown_arguments_test.cmake")
  set_tests_properties(proof_unknown_arguments PROPERTIES LABELS "proof;review")

  add_test(NAME proof_strict_validation COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_strict_validation_test.cmake")
  set_tests_properties(proof_strict_validation PROPERTIES LABELS "proof;review")

  add_test(NAME proof_export_alias_conflict COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_export_alias_conflict_test.cmake")
  set_tests_properties(proof_export_alias_conflict PROPERTIES LABELS "proof;review")

  if(UNIX)
    add_test(NAME proof_gpg_signing_methods COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_gpg_signing_methods_test.cmake")
    set_tests_properties(proof_gpg_signing_methods PROPERTIES LABELS "proof;review;signing")

    find_program(_tip_bash_for_verifier_proof bash)
    if(_tip_bash_for_verifier_proof)
      add_test(NAME proof_signed_verifier_key COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_signed_verifier_key_test.cmake")
      set_tests_properties(proof_signed_verifier_key PROPERTIES LABELS "proof;review;signing")

      add_test(NAME proof_release_tag_verifier COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_release_tag_verifier_test.cmake")
      set_tests_properties(proof_release_tag_verifier PROPERTIES LABELS "proof;review;signing;release")
    else()
      message(STATUS "Skipping proof_signed_verifier_key: bash is required")
    endif()
  else()
    message(STATUS "Skipping GPG signing proof tests: POSIX shell shims are required")
  endif()

  if(CMAKE_VERSION VERSION_GREATER_EQUAL "4.3")
    add_test(NAME proof_cps_package_info COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_cps_package_info_test.cmake")
    set_tests_properties(proof_cps_package_info PROPERTIES LABELS "proof;cps")

    # CMake 4.5 provides install(SBOM) without an experiment; CMake 4.3 and 4.4 need the activation value.
    if(CMAKE_VERSION VERSION_GREATER_EQUAL "4.5" OR NOT "${target_install_package_PROOF_SBOM_EXPERIMENTAL_VALUE}" STREQUAL "")
      add_test(NAME proof_sbom_install COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} "-DTIP_SBOM_EXPERIMENTAL_VALUE=${target_install_package_PROOF_SBOM_EXPERIMENTAL_VALUE}" -P
                                               "${_tip_proof_script_dir}/proof_sbom_install_test.cmake")
      set_tests_properties(proof_sbom_install PROPERTIES LABELS "proof;sbom")

      add_test(NAME proof_sbom_subdirectory_scope COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} "-DTIP_SBOM_EXPERIMENTAL_VALUE=${target_install_package_PROOF_SBOM_EXPERIMENTAL_VALUE}" -P
                                                          "${_tip_proof_script_dir}/proof_sbom_subdirectory_scope_test.cmake")
      set_tests_properties(proof_sbom_subdirectory_scope PROPERTIES LABELS "proof;sbom")

      add_test(NAME proof_sbom_metadata_conflict COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} "-DTIP_SBOM_EXPERIMENTAL_VALUE=${target_install_package_PROOF_SBOM_EXPERIMENTAL_VALUE}" -P
                                                         "${_tip_proof_script_dir}/proof_sbom_metadata_conflict_test.cmake")
      set_tests_properties(proof_sbom_metadata_conflict PROPERTIES LABELS "proof;sbom")

      if(CMAKE_VERSION VERSION_LESS "4.4")
        add_test(NAME proof_sbom_multi_export_guard COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} "-DTIP_SBOM_EXPERIMENTAL_VALUE=${target_install_package_PROOF_SBOM_EXPERIMENTAL_VALUE}" -P
                                                            "${_tip_proof_script_dir}/proof_sbom_multi_export_guard_test.cmake")
        set_tests_properties(proof_sbom_multi_export_guard PROPERTIES LABELS "proof;sbom;cmake-4.3")
      endif()
    endif()

    add_test(NAME proof_sbom_missing_gate COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_sbom_missing_gate_test.cmake")
    set_tests_properties(proof_sbom_missing_gate PROPERTIES LABELS "proof;sbom")

    if(target_install_package_PROOF_OLD_CMAKE_COMMAND)
      add_test(NAME proof_cps_old_cmake_guard COMMAND "${target_install_package_PROOF_OLD_CMAKE_COMMAND}" ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_cps_old_cmake_guard_test.cmake")
      set_tests_properties(proof_cps_old_cmake_guard PROPERTIES LABELS "proof;cps")

      add_test(NAME proof_sbom_old_cmake_guard COMMAND "${target_install_package_PROOF_OLD_CMAKE_COMMAND}" ${_tip_proof_common_args} -P
                                                       "${_tip_proof_script_dir}/proof_sbom_old_cmake_guard_test.cmake")
      set_tests_properties(proof_sbom_old_cmake_guard PROPERTIES LABELS "proof;sbom")
    endif()
  else()
    add_test(NAME proof_cps_old_cmake_guard COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_cps_old_cmake_guard_test.cmake")
    set_tests_properties(proof_cps_old_cmake_guard PROPERTIES LABELS "proof;cps")

    add_test(NAME proof_sbom_old_cmake_guard COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_sbom_old_cmake_guard_test.cmake")
    set_tests_properties(proof_sbom_old_cmake_guard PROPERTIES LABELS "proof;sbom")
  endif()

  find_program(_tip_bash bash)
  set(_tip_bash_supports_proofs FALSE)
  if(_tip_bash)
    execute_process(
      COMMAND "${_tip_bash}" -c "if (( BASH_VERSINFO[0] >= 4 )); then exit 0; else exit 1; fi"
      RESULT_VARIABLE _tip_bash_version_result
      OUTPUT_QUIET ERROR_QUIET)
    if(_tip_bash_version_result EQUAL 0)
      set(_tip_bash_supports_proofs TRUE)
    else()
      message(STATUS "Skipping shell proof tests: ${_tip_bash} is older than Bash 4")
    endif()
  endif()

  set(_tip_shell_proofs_supported FALSE)
  if(_tip_bash_supports_proofs)
    if(WIN32)
      message(STATUS "Skipping shell proof tests: ELF/ldd container proofs are not Windows-clean")
    else()
      set(_tip_shell_proofs_supported TRUE)
    endif()
  endif()

  if(_tip_shell_proofs_supported)
    find_program(_tip_python_for_sarif_proof NAMES python3 python)
    if(_tip_python_for_sarif_proof)
      add_test(NAME proof_cmake_sarif_runner COMMAND "${_tip_bash}" "${CMAKE_CURRENT_SOURCE_DIR}/proofs/prove_cmake_sarif_runner.sh" "${_tip_repo_root}" "${_tip_proof_test_root}/cmake-sarif-runner"
                                                     "${_tip_python_for_sarif_proof}")
      set_tests_properties(proof_cmake_sarif_runner PROPERTIES LABELS "proof;review;ci;sarif")
    else()
      message(STATUS "Skipping proof_cmake_sarif_runner: python is required")
    endif()

    add_test(NAME proof_build_minimal_container COMMAND "${_tip_bash}" "${CMAKE_CURRENT_SOURCE_DIR}/proofs/prove_build_minimal_container.sh" "${_tip_repo_root}"
                                                        "${_tip_proof_test_root}/build-minimal-container")
    set_tests_properties(proof_build_minimal_container PROPERTIES LABELS "proof;review;container")

    add_test(NAME proof_collect_runtime_deps COMMAND "${_tip_bash}" "${CMAKE_CURRENT_SOURCE_DIR}/proofs/prove_collect_runtime_deps.sh" "${_tip_repo_root}"
                                                     "${_tip_proof_test_root}/collect-runtime-deps")
    set_tests_properties(proof_collect_runtime_deps PROPERTIES LABELS "proof;review;container")

    add_test(NAME proof_external_container_package COMMAND "${_tip_bash}" "${CMAKE_CURRENT_SOURCE_DIR}/proofs/prove_external_container_package.sh" "${_tip_repo_root}"
                                                           "${_tip_proof_test_root}/external-container-package")
    set_tests_properties(proof_external_container_package PROPERTIES LABELS "proof;review;container")

    if(CMAKE_SYSTEM_NAME STREQUAL "Linux")
      add_test(NAME proof_cpack_external_container_archive COMMAND "${_tip_bash}" "${CMAKE_CURRENT_SOURCE_DIR}/proofs/prove_cpack_external_container_archive.sh" "${_tip_repo_root}"
                                                                   "${_tip_proof_test_root}/cpack-external-container-archive")
      set_tests_properties(proof_cpack_external_container_archive PROPERTIES LABELS "proof;review;container")
    endif()
  endif()

  find_program(_tip_container_runtime "${target_install_package_PROOF_CONTAINER_RUNTIME}")
  set(_tip_container_runtime_usable FALSE)
  if(NOT CMAKE_SYSTEM_NAME STREQUAL "Linux")
    message(STATUS "Skipping proof_container_flow: live scratch-container proof requires a Linux host")
  elseif(_tip_container_runtime)
    execute_process(
      COMMAND "${_tip_container_runtime}" info
      RESULT_VARIABLE _tip_container_runtime_info_result
      OUTPUT_QUIET ERROR_QUIET
      TIMEOUT 10)
    if(_tip_container_runtime_info_result EQUAL 0)
      set(_tip_container_runtime_usable TRUE)
    else()
      message(STATUS "Skipping proof_container_flow: ${target_install_package_PROOF_CONTAINER_RUNTIME} exists but is not usable")
    endif()
  endif()

  if(_tip_shell_proofs_supported AND _tip_container_runtime_usable)
    add_test(NAME proof_container_flow COMMAND "${_tip_bash}" "${CMAKE_CURRENT_SOURCE_DIR}/proofs/prove_container_flow.sh" "${_tip_repo_root}" "${_tip_proof_test_root}/container-flow"
                                               "${target_install_package_PROOF_CONTAINER_RUNTIME}")
    set_tests_properties(proof_container_flow PROPERTIES LABELS "proof;review;container")
  endif()
endif()

# Registration scope and argument semantics remain supported on the CMake 3.25 floor.
if(target_install_package_BUILD_PROOF_TESTS)
  foreach(_tip_registration_proof IN ITEMS registration_context debug_postfix missing_keyword_values)
    add_test(NAME proof_${_tip_registration_proof} COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_${_tip_registration_proof}_test.cmake")
    set_tests_properties(proof_${_tip_registration_proof} PROPERTIES LABELS "proof;review;registration")
  endforeach()
endif()

# CMP0174 and CMP0177 exist from CMake 3.31; registration and CPack configuration must not change them for callers.
if(target_install_package_BUILD_PROOF_TESTS AND POLICY CMP0174)
  add_test(NAME proof_policy_scope COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_policy_scope_test.cmake")
  set_tests_properties(proof_policy_scope PROPERTIES LABELS "proof;review;registration")
endif()

if(target_install_package_BUILD_PROOF_TESTS AND UNIX)
  add_test(NAME proof_registered_runtime_paths COMMAND ${CMAKE_COMMAND} ${_tip_proof_common_args} -P "${_tip_proof_script_dir}/proof_registered_runtime_paths_test.cmake")
  set_tests_properties(proof_registered_runtime_paths PROPERTIES LABELS "proof;review;registration;rpath")
endif()

# Run isolated producer and consumer builds with the parent toolchain.
function(_tip_install_check name)
  add_test(NAME "install_check_${name}" COMMAND "${CMAKE_COMMAND}" ${_tip_layout_test_common_args} "-DCASE=${name}" -P "${CMAKE_CURRENT_SOURCE_DIR}/cmake/install_check.cmake")
endfunction()

if(NOT CMAKE_CONFIGURATION_TYPES)
  _tip_install_check(noconfig)
endif()
_tip_install_check(quoted)

if(UNIX AND NOT CMAKE_CROSSCOMPILING)
  _tip_install_check(plugin)
endif()

if(CMAKE_VERSION VERSION_GREATER_EQUAL 3.28
   AND CMAKE_GENERATOR MATCHES "^Ninja"
   AND CMAKE_CXX_COMPILER_ID STREQUAL "Clang"
   AND CMAKE_CXX_COMPILER_VERSION VERSION_GREATER_EQUAL 16
   AND CMAKE_CXX_COMPILER_CLANG_SCAN_DEPS)
  _tip_install_check(modules)
endif()

if(CMAKE_VERSION VERSION_GREATER_EQUAL 4.5 AND CMAKE_GENERATOR MATCHES "Ninja|Makefiles|FASTBuild")
  _tip_install_check(prepare)
endif()

if(CMAKE_VERSION VERSION_GREATER_EQUAL 4.5
   AND NOT CMAKE_CROSSCOMPILING
   AND (UNIX OR WIN32))
  _tip_install_check(deploy)
endif()

if(CMAKE_VERSION VERSION_GREATER_EQUAL 4.5)
  _tip_install_check(automatic_sbom)
endif()

if(CMAKE_VERSION VERSION_GREATER_EQUAL 3.31)
  _tip_install_check(parallel)
endif()
