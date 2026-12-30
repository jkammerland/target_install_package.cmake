cmake_minimum_required(VERSION 3.25)

get_property(
  _LFG_INITIALIZED GLOBAL
  PROPERTY "list_file_include_guard_cmake_INITIALIZED"
  SET)
if(_LFG_INITIALIZED)
  list_file_include_guard(VERSION 7.5.0)
else()
  if(COMMAND project_log)
    project_log(VERBOSE "including <${CMAKE_CURRENT_FUNCTION_LIST_FILE}>, without list_file_include_guard")
  else()
    message(VERBOSE "including <${CMAKE_CURRENT_FUNCTION_LIST_FILE}>, without list_file_include_guard")
  endif()
endif()

# Ensure project_log is available (simple fallback if not defined elsewhere)
if(NOT COMMAND project_log)
  function(project_log level)
    set(msg "")
    if(ARGV)
      list(REMOVE_AT ARGV 0)
      string(JOIN " " msg ${ARGV})
    endif()
    message(${level} "[export_cpack][${level}] ${msg}")
  endfunction()
endif()

include(GNUInstallDirs)

# Set policy for install() DESTINATION path normalization if supported
if(POLICY CMP0177)
  cmake_policy(SET CMP0177 NEW)
endif()

# ~~~
# Automatically configure CPack based on target_install_package components and metadata.
#
# This function sets up CPack configuration with smart defaults derived from project
# properties and installed components. It automatically detects platform-appropriate
# package generators and configures component relationships.
#
# IMPORTANT: This function uses deferred execution to ensure all components are registered
# before CPack is configured. It automatically includes CPack at the end of configuration,
# so you should NOT manually call include(CPack) after using this function.
#
# Important: CPack only supports one package configuration per build tree,
# since it packs everything that has been included with install(...).
# This function can only be called once. If you have multiple packages to build, use CMake options to
# select which one to configure:
#   option(BUILD_PACKAGE_A "Build package A" ON)
#   option(BUILD_PACKAGE_B "Build package B" OFF)
#   if(BUILD_PACKAGE_A)
#     export_cpack(PACKAGE_NAME "PackageA" ...)
#   elseif(BUILD_PACKAGE_B)
#     export_cpack(PACKAGE_NAME "PackageB" ...)
#   endif()
#
# API:
#   export_cpack(
#     [PACKAGE_NAME <name>]
#     [PACKAGE_VERSION <version>]
#     [PACKAGE_VENDOR <vendor>]
#     [PACKAGE_CONTACT <contact>]
#     [PACKAGE_DESCRIPTION <description>]
#     [PACKAGE_HOMEPAGE_URL <url>]
#     [PACKAGE_LICENSE <license-id>]
#     [LICENSE_FILE <path>]
#     [GENERATORS <generator1> <generator2> ...]
#     [APPIMAGE_DESKTOP_FILE <path>]
#     [APPIMAGE_ICON_FILE <path>]
#     [APPIMAGE_TOOL_EXECUTABLE <path-or-program>]
#     [APPIMAGE_PATCHELF_EXECUTABLE <path-or-program>]
#     [COMPONENTS <component1> <component2> ...]
#     [COMPONENT_GROUPS]
#     [DEFAULT_COMPONENTS <component1> <component2> ...]
#     [ENABLE_COMPONENT_INSTALL]
#     [ARCHIVE_FORMAT <format>]
#     [COMPRESSION_LEVEL <0-19>]
#     [ARCHIVE_COMPRESSION_LEVEL <0-19>]
#     [DEBIAN_COMPRESSION_TYPE <gzip|bzip2|xz|lzma|zstd>]
#     [DEBIAN_COMPRESSION_LEVEL <0-19>]
#     [ARCHIVE_UID <uid>]
#     [ARCHIVE_GID <gid>]
#     [NO_DEFAULT_GENERATORS]
#     [GPG_SIGNING_KEY <fingerprint_or_key_id>]
#     [GPG_PASSPHRASE_FILE <path>]
#     [SIGNING_METHOD <detached|embedded|both>]
#     [GPG_KEYSERVER <keyserver_url>]
#     [GENERATE_CHECKSUMS]
#     [CHECKSUMS <algorithm1> <algorithm2> ...]
#     [CONTAINER_NAME <name>]
#     [CONTAINER_TAG <tag>]
#     [CONTAINER_RUNTIME <podman|docker>]
#     [CONTAINER_ENTRYPOINT </path/in/rootfs>]
#     [CONTAINER_ARCHIVE_FORMAT <oci-archive|docker-archive>]
#     [CONTAINER_COMPONENTS <component1> <component2> ...]
#     [CONTAINER_ROOTFS_OVERLAYS <dir1> <dir2> ...]
#     [ADDITIONAL_CPACK_VARS <var1> <value1> <var2> <value2> ...]
#   )
#
# Parameters:
#   PACKAGE_NAME            - Name of the package (default: ${PROJECT_NAME} where export_cpack is called)
#   PACKAGE_VERSION         - Version of the package (default: ${PROJECT_VERSION} where export_cpack is called)
#   PACKAGE_VENDOR          - Vendor/organization name (default: derived from PROJECT_HOMEPAGE_URL)
#   PACKAGE_CONTACT         - Contact information (default: derived from maintainer info)
#   PACKAGE_DESCRIPTION     - Package description (default: ${PROJECT_DESCRIPTION})
#   PACKAGE_HOMEPAGE_URL    - Project homepage URL (default: ${PROJECT_HOMEPAGE_URL})
#   PACKAGE_LICENSE         - Package license identifier for package metadata such as RPM License: (default: Unknown)
#   LICENSE_FILE            - Path to CPack's license resource file; relative paths use the calling source directory (default: auto-detected there)
#   GENERATORS              - Explicit list of CPack generators to use (TGZ, DEB, RPM, CONTAINER, etc.)
#   APPIMAGE_DESKTOP_FILE   - Source path of the installed .desktop file used by the AppImage generator
#   APPIMAGE_ICON_FILE      - Source path of the installed PNG, SVG, or XPM icon referenced by the desktop file
#   APPIMAGE_TOOL_EXECUTABLE - Optional appimagetool executable override (default: appimagetool from PATH)
#   APPIMAGE_PATCHELF_EXECUTABLE - Optional patchelf executable override (default: patchelf from PATH)
#   COMPONENTS              - Explicit list of components to package (default: auto-detected)
#   COMPONENT_GROUPS        - Enable component grouping (default: auto-detected from prefixes)
#   DEFAULT_COMPONENTS      - Components selected by default in installers that honor CPack DISABLED metadata.
#                             Defaults to detected runtime-payload components, or Development when no runtime payload exists.
#   ENABLE_COMPONENT_INSTALL - Force component-based installation
#   ARCHIVE_FORMAT          - Select one archive generator when GENERATORS is omitted; cannot be combined with GENERATORS.
#   COMPRESSION_LEVEL       - Generic CPack compression level. Requires CMake 4.3+; 0 selects the backend default.
#   ARCHIVE_COMPRESSION_LEVEL - Archive-specific compression level. Requires a selected binary archive generator and CMake 4.3+.
#                               The level is validated against both binary and source archive generators because CPack writes it to both configs.
#   DEBIAN_COMPRESSION_TYPE - Debian compression algorithm (gzip, bzip2, xz, lzma, or zstd). Requires a selected binary or source DEB generator.
#   DEBIAN_COMPRESSION_LEVEL - Debian-specific compression level. Requires a selected binary or source DEB generator and CMake 4.3+.
#   ARCHIVE_UID             - Numeric UID from 0 to 2147483647 passed to CPack's Archive generator (requires CMake 4.3+). Tar and ZIP formats store it;
#                             7Z formats and CPack's FreeBSD generator ignore it.
#   ARCHIVE_GID             - Numeric GID from 0 to 2147483647 passed to CPack's Archive generator (requires CMake 4.3+). Tar and ZIP formats store it;
#                             7Z formats and CPack's FreeBSD generator ignore it.
#   NO_DEFAULT_GENERATORS   - Don't set default generators based on platform
#   CHECKSUMS               - Package checksum algorithms. Supports MD5, SHA1, SHA2, and SHA3 variants accepted by CMake.
#   GENERATE_CHECKSUMS      - Compatibility alias: ON selects SHA256 and SHA512; OFF selects none. Cannot be combined with CHECKSUMS.
#   CONTAINER_NAME          - Name for container image when using CONTAINER generator (default: lowercase package name)
#   CONTAINER_TAG           - Tag for container image when using CONTAINER generator (default: package version)
#   CONTAINER_RUNTIME       - Explicit runtime command for container build/save (default: podman)
#   CONTAINER_ENTRYPOINT    - Entrypoint path inside the container rootfs. If omitted, exactly one executable must be discoverable.
#   CONTAINER_ARCHIVE_FORMAT - Archive format for saved image (default: oci-archive for podman, docker-archive for docker)
#   CONTAINER_COMPONENTS    - Components merged into the container rootfs (default: DEFAULT_COMPONENTS)
#   CONTAINER_ROOTFS_OVERLAYS - Directories whose contents are merged into the rootfs after components
#   ADDITIONAL_CPACK_VARS   - Additional CPack variables as key-value pairs
#                             Can override any auto-detected or explicit settings, including compression and architecture
#
# Behavior:
#   - Automatically detects components from previous target_install_package calls
#   - Registers runtime components only for targets with runtime payloads
#   - Defaults to ZIP on Windows and TGZ elsewhere; native package formats require explicit GENERATORS.
#   - Records CPack component metadata and maps component dependencies to DEB Depends/RPM Requires when component packaging is enabled
#   - Handles both single-component and multi-component packages
#   - Integrates with existing CMake project metadata
#
# Auto-detected components and their typical usage:
#   - Runtime or named COMPONENT values: shared libraries, modules, and executables needed at runtime
#   - Development: Headers, static/import libraries, namelinks, CMake config files, and CPS metadata by default
#   - Component dependencies: Development records dependencies on runtime components registered for the same export.
#     Dependencies between runtime components are not inferred from target_link_libraries(); set CPACK_COMPONENT_<NAME>_DEPENDS through ADDITIONAL_CPACK_VARS.
#   - Manual install components omitted from the registered package set produce a warning unless COMPONENTS explicitly selects the package set.
#
# Examples:
#   # Basic usage with auto-detection (CPack is automatically included)
#   export_cpack()
#   # No need to call include(CPack) - it's done automatically
#
#   # Custom package with specific generators
#   export_cpack(
#     PACKAGE_NAME "MyLib"
#     PACKAGE_VENDOR "Acme Corp"
#     GENERATORS "TGZ;DEB;RPM"
#     DEFAULT_COMPONENTS "Runtime"
#   )
#
#   # Development package with custom components
#   export_cpack(
#     GENERATORS "ZIP"
#     COMPONENTS "Development;Tools;Documentation"
#     COMPONENT_GROUPS
#   )
#
#   # Store deterministic numeric ownership in tar or ZIP archive entries
#   export_cpack(
#     GENERATORS "TGZ"
#     ARCHIVE_UID 0
#     ARCHIVE_GID 0
#   )
#
#   # Override architecture detection for special cases
#   export_cpack(
#     GENERATORS "DEB;RPM"
#     ADDITIONAL_CPACK_VARS
#       CPACK_DEBIAN_PACKAGE_ARCHITECTURE "all"  # Architecture-independent package
#       CPACK_RPM_PACKAGE_ARCHITECTURE "noarch"
#   )
#
#   # AppImage is Linux-only, requires CMake 4.2+, and is never selected by default.
#   # The desktop and icon source files must also be installed with install(FILES ...).
#   export_cpack(
#     GENERATORS AppImage
#     APPIMAGE_DESKTOP_FILE packaging/com.example.app.desktop
#     APPIMAGE_ICON_FILE packaging/com.example.app.svg
#   )
#
#   # Generate container image alongside traditional packages
#   export_cpack(
#     PACKAGE_NAME "MyApp"
#     GENERATORS "TGZ;CONTAINER"   # CONTAINER generates FROM-scratch container
#     CONTAINER_NAME "myapp"        # Defaults to lowercase package name
#     CONTAINER_TAG "latest"        # Defaults to package version
#     CONTAINER_RUNTIME "podman"    # Explicit runtime; defaults to podman
#   )
# ~~~
function(_tip_find_export_cpack_resource_file file_name out_var)
  set(_tip_resource_candidates "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/${file_name}" "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/cmake/${file_name}")
  foreach(_tip_resource_candidate IN LISTS _tip_resource_candidates)
    if(EXISTS "${_tip_resource_candidate}")
      set(${out_var}
          "${_tip_resource_candidate}"
          PARENT_SCOPE)
      return()
    endif()
  endforeach()

  project_log(FATAL_ERROR "Package resource '${file_name}' not found. Checked: ${_tip_resource_candidates}")
endfunction()

function(_tip_finalize_registered_exports_for_cpack)
  if(NOT COMMAND _auto_finalize_single_export)
    return()
  endif()

  get_property(_tip_registered_exports GLOBAL PROPERTY "_CMAKE_PACKAGE_REGISTERED_EXPORTS")
  foreach(_tip_export_name IN LISTS _tip_registered_exports)
    get_property(_tip_export_finalized GLOBAL PROPERTY "_CMAKE_PACKAGE_EXPORT_${_tip_export_name}_FINALIZED")
    if(NOT _tip_export_finalized)
      project_log(DEBUG "Finalizing export '${_tip_export_name}' before CPack configuration")
      _auto_finalize_single_export("${_tip_export_name}")
    endif()
  endforeach()
endfunction()

function(_tip_validate_cpack_compression_level argument_name value max_level)
  if(NOT "${value}" MATCHES "^[0-9]+$")
    project_log(FATAL_ERROR "${argument_name} must be an integer from 0 to ${max_level}, got: ${value}")
  endif()

  string(REGEX REPLACE "^0+" "" _tip_normalized_level "${value}")
  if(_tip_normalized_level STREQUAL "")
    set(_tip_normalized_level 0)
  endif()
  string(LENGTH "${_tip_normalized_level}" _tip_compression_level_length)
  string(LENGTH "${max_level}" _tip_max_compression_level_length)
  if(_tip_compression_level_length GREATER _tip_max_compression_level_length OR (_tip_compression_level_length EQUAL _tip_max_compression_level_length AND "${_tip_normalized_level}" STRGREATER
                                                                                                                                                           "${max_level}"))
    project_log(FATAL_ERROR "${argument_name} must be an integer from 0 to ${max_level}, got: ${value}")
  endif()
endfunction()

function(_tip_cpack_option_value_is_set out_var value)
  if(NOT "${value}" STREQUAL "" AND NOT "${value}" MATCHES "(^|-)NOTFOUND$")
    set(${out_var}
        TRUE
        PARENT_SCOPE)
  else()
    set(${out_var}
        FALSE
        PARENT_SCOPE)
  endif()
endfunction()

function(_tip_validate_archive_owner_id argument_name value)
  if(NOT "${value}" MATCHES "^[0-9]+$")
    project_log(FATAL_ERROR "${argument_name} must be an integer from 0 to 2147483647, got: '${value}'")
  endif()

  string(REGEX REPLACE "^0+" "" _tip_normalized_owner_id "${value}")
  if(_tip_normalized_owner_id STREQUAL "")
    set(_tip_normalized_owner_id 0)
  endif()
  string(LENGTH "${_tip_normalized_owner_id}" _tip_owner_id_length)
  if(_tip_owner_id_length GREATER 10 OR (_tip_owner_id_length EQUAL 10 AND "${_tip_normalized_owner_id}" STRGREATER "2147483647"))
    project_log(FATAL_ERROR "${argument_name} must be an integer from 0 to 2147483647, got: '${value}'")
  endif()
endfunction()

function(export_cpack)
  # Check if export_cpack has already been called (not deferred execution)
  get_property(cpack_config_stored GLOBAL PROPERTY "_TIP_CPACK_CONFIG_STORED")
  if(cpack_config_stored)
    set(error_msg
        "export_cpack() can only be called once per build tree. "
        "CPack only supports one package configuration per build directory. "
        "If you have multiple packages, use CMake options to select which one to build:\n"
        "  option(BUILD_PACKAGE_A \"Build package A\" ON)\n"
        "  if(BUILD_PACKAGE_A)\n"
        "    export_cpack(...)\n"
        "  endif()")
    if(COMMAND project_log)
      project_log(FATAL_ERROR "${error_msg}")
    else()
      message(FATAL_ERROR "[export_cpack] ${error_msg}")
    endif()
  endif()

  # Parse original arguments before deferring: CMake lists cannot round-trip arbitrary
  # scalar strings, especially embedded semicolons, empty values, or trailing backslashes.
  set(_tip_options COMPONENT_GROUPS ENABLE_COMPONENT_INSTALL NO_DEFAULT_GENERATORS)
  set(_tip_one_value_args
      PACKAGE_NAME
      PACKAGE_VERSION
      PACKAGE_VENDOR
      PACKAGE_CONTACT
      PACKAGE_DESCRIPTION
      PACKAGE_HOMEPAGE_URL
      PACKAGE_LICENSE
      LICENSE_FILE
      ARCHIVE_FORMAT
      APPIMAGE_DESKTOP_FILE
      APPIMAGE_ICON_FILE
      APPIMAGE_TOOL_EXECUTABLE
      APPIMAGE_PATCHELF_EXECUTABLE
      COMPRESSION_LEVEL
      ARCHIVE_COMPRESSION_LEVEL
      DEBIAN_COMPRESSION_TYPE
      DEBIAN_COMPRESSION_LEVEL
      ARCHIVE_UID
      ARCHIVE_GID
      GPG_SIGNING_KEY
      GPG_PASSPHRASE_FILE
      SIGNING_METHOD
      GPG_KEYSERVER
      GENERATE_CHECKSUMS
      CONTAINER_NAME
      CONTAINER_TAG
      CONTAINER_RUNTIME
      CONTAINER_ENTRYPOINT
      CONTAINER_ARCHIVE_FORMAT)
  set(_tip_multi_value_args GENERATORS COMPONENTS DEFAULT_COMPONENTS CHECKSUMS CONTAINER_COMPONENTS CONTAINER_ROOTFS_OVERLAYS)
  set(_tip_keywords ${_tip_options} ${_tip_one_value_args} ${_tip_multi_value_args} ADDITIONAL_CPACK_VARS)
  set(_tip_explicit_keywords "")
  set(_tip_additional_count 0)
  set(_tip_index 0)
  while(_tip_index LESS ARGC)
    set(_tip_keyword "${ARGV${_tip_index}}")
    if(NOT _tip_keyword IN_LIST _tip_keywords)
      project_log(FATAL_ERROR "Unknown arguments for export_cpack(): ${_tip_keyword}")
    endif()
    list(APPEND _tip_explicit_keywords "${_tip_keyword}")
    math(EXPR _tip_index "${_tip_index} + 1")

    if(_tip_keyword IN_LIST _tip_options)
      set(_tip_value TRUE)
    elseif(_tip_keyword STREQUAL "ADDITIONAL_CPACK_VARS")
      set(_tip_pair_start ${_tip_additional_count})
      while(_tip_index LESS ARGC)
        set(_tip_name "${ARGV${_tip_index}}")
        if(_tip_name IN_LIST _tip_keywords)
          break()
        endif()
        if(NOT _tip_name MATCHES "^CPACK_[A-Za-z0-9_.+-]+$")
          project_log(FATAL_ERROR "ADDITIONAL_CPACK_VARS requires CPACK_ variable names, got: '${_tip_name}'")
        endif()
        math(EXPR _tip_index "${_tip_index} + 1")
        if(_tip_index EQUAL ARGC)
          project_log(FATAL_ERROR "ADDITIONAL_CPACK_VARS must contain key/value pairs, got an odd number of arguments.")
        endif()
        # Values may themselves equal public keywords, and may intentionally be empty.
        set_property(GLOBAL PROPERTY "_TIP_CPACK_ADDITIONAL_${_tip_additional_count}_NAME" "${_tip_name}")
        set_property(GLOBAL PROPERTY "_TIP_CPACK_ADDITIONAL_${_tip_additional_count}_VALUE" "${ARGV${_tip_index}}")
        math(EXPR _tip_index "${_tip_index} + 1")
        math(EXPR _tip_additional_count "${_tip_additional_count} + 1")
      endwhile()
      if(_tip_pair_start EQUAL _tip_additional_count)
        project_log(FATAL_ERROR "ADDITIONAL_CPACK_VARS must contain key/value pairs, got no arguments.")
      endif()
      continue()
    elseif(_tip_keyword STREQUAL "GENERATE_CHECKSUMS")
      set(_tip_value ON)
      if(_tip_index LESS ARGC AND NOT ARGV${_tip_index} IN_LIST _tip_keywords)
        string(TOUPPER "${ARGV${_tip_index}}" _tip_value)
        if(NOT _tip_value MATCHES "^(ON|TRUE|YES|1|OFF|FALSE|NO|0)$")
          project_log(FATAL_ERROR "GENERATE_CHECKSUMS must be ON or OFF when a value is provided, got: ${ARGV${_tip_index}}")
        endif()
        math(EXPR _tip_index "${_tip_index} + 1")
      endif()
    elseif(_tip_keyword IN_LIST _tip_one_value_args)
      if(_tip_index EQUAL ARGC OR ARGV${_tip_index} IN_LIST _tip_keywords)
        project_log(FATAL_ERROR "${_tip_keyword} requires a value.")
      endif()
      set(_tip_value "${ARGV${_tip_index}}")
      math(EXPR _tip_index "${_tip_index} + 1")
      # Empty descriptive metadata and optional signing values are meaningful.
      if(_tip_value STREQUAL ""
         AND NOT
             _tip_keyword
             MATCHES
             "^(PACKAGE_(VENDOR|CONTACT|DESCRIPTION|HOMEPAGE_URL|LICENSE)|LICENSE_FILE|GPG_(SIGNING_KEY|PASSPHRASE_FILE|KEYSERVER)|SIGNING_METHOD|CONTAINER_(NAME|TAG|RUNTIME|ENTRYPOINT|ARCHIVE_FORMAT))$"
      )
        project_log(FATAL_ERROR "${_tip_keyword} requires a non-empty value.")
      endif()
    else()
      set(_tip_value "")
      while(_tip_index LESS ARGC AND NOT ARGV${_tip_index} IN_LIST _tip_keywords)
        list(APPEND _tip_value "${ARGV${_tip_index}}")
        math(EXPR _tip_index "${_tip_index} + 1")
      endwhile()
      # CHECKSUMS with no algorithms explicitly disables automatic checksums.
      if(_tip_value STREQUAL "" AND NOT _tip_keyword STREQUAL "CHECKSUMS")
        project_log(FATAL_ERROR "${_tip_keyword} requires a value.")
      endif()

      # Composed argument blocks may repeat a list keyword. Retain prior values
      # in encounter order, while scalar keywords continue to use the last value.
      get_property(_tip_previous_values GLOBAL PROPERTY "_TIP_CPACK_ARG_${_tip_keyword}")
      if(NOT "${_tip_previous_values}" STREQUAL "")
        if(_tip_value STREQUAL "")
          set(_tip_value "${_tip_previous_values}")
        else()
          set(_tip_value "${_tip_previous_values};${_tip_value}")
        endif()
      endif()
    endif()
    set_property(GLOBAL PROPERTY "_TIP_CPACK_ARG_${_tip_keyword}" "${_tip_value}")
  endwhile()

  list(REMOVE_DUPLICATES _tip_explicit_keywords)
  set_property(GLOBAL PROPERTY "_TIP_CPACK_KEYWORDS" "${_tip_keywords}")
  set_property(GLOBAL PROPERTY "_TIP_CPACK_EXPLICIT_KEYWORDS" "${_tip_explicit_keywords}")
  set_property(GLOBAL PROPERTY "_TIP_CPACK_ADDITIONAL_COUNT" "${_tip_additional_count}")
  set_property(GLOBAL PROPERTY "_TIP_CPACK_CONFIG_SOURCE_DIR" "${CMAKE_CURRENT_SOURCE_DIR}")
  set_property(GLOBAL PROPERTY "_TIP_CPACK_CONFIG_PROJECT_NAME" "${PROJECT_NAME}")
  set_property(GLOBAL PROPERTY "_TIP_CPACK_CONFIG_PROJECT_VERSION" "${PROJECT_VERSION}")
  set_property(GLOBAL PROPERTY "_TIP_CPACK_CONFIG_PROJECT_DESCRIPTION" "${PROJECT_DESCRIPTION}")
  set_property(GLOBAL PROPERTY "_TIP_CPACK_CONFIG_PROJECT_HOMEPAGE_URL" "${PROJECT_HOMEPAGE_URL}")
  set_property(GLOBAL PROPERTY "_TIP_CPACK_CONFIG_STORED" TRUE)

  # Schedule deferred CPack configuration after package finalization
  get_property(cpack_defer_scheduled GLOBAL PROPERTY "_TIP_CPACK_DEFER_SCHEDULED")
  if(NOT cpack_defer_scheduled)
    # This will be called after all packages are finalized
    cmake_language(DEFER DIRECTORY ${CMAKE_SOURCE_DIR} CALL _execute_deferred_cpack_config)
    set_property(GLOBAL PROPERTY "_TIP_CPACK_DEFER_SCHEDULED" TRUE)
  endif()
endfunction()

# Helper function to store CPack variables in GLOBAL properties instead of CACHE This avoids persistence between CMake runs
function(_tip_store_cpack_var var_name var_value)
  set_property(GLOBAL PROPERTY "_TIP_CPACK_VAR_${var_name}" "${var_value}")
  # Track all CPack variable names for later retrieval
  get_property(all_vars GLOBAL PROPERTY "_TIP_CPACK_ALL_VARS")
  if(NOT var_name IN_LIST all_vars)
    list(APPEND all_vars "${var_name}")
    set_property(GLOBAL PROPERTY "_TIP_CPACK_ALL_VARS" "${all_vars}")
  endif()
endfunction()

function(_tip_mark_user_cpack_var var_name)
  get_property(user_vars GLOBAL PROPERTY "_TIP_CPACK_USER_VARS")
  if(NOT var_name IN_LIST user_vars)
    list(APPEND user_vars "${var_name}")
    set_property(GLOBAL PROPERTY "_TIP_CPACK_USER_VARS" "${user_vars}")
  endif()
endfunction()

function(_tip_cpack_var_is_user_set OUT_VAR var_name)
  get_property(user_vars GLOBAL PROPERTY "_TIP_CPACK_USER_VARS")
  if(var_name IN_LIST user_vars)
    set(${OUT_VAR}
        TRUE
        PARENT_SCOPE)
  else()
    set(${OUT_VAR}
        FALSE
        PARENT_SCOPE)
  endif()
endfunction()

function(_tip_cpack_var_is_stored OUT_VAR var_name)
  get_property(all_vars GLOBAL PROPERTY "_TIP_CPACK_ALL_VARS")
  if(var_name IN_LIST all_vars)
    set(${OUT_VAR}
        TRUE
        PARENT_SCOPE)
  else()
    set(${OUT_VAR}
        FALSE
        PARENT_SCOPE)
  endif()
endfunction()

function(_tip_read_cpack_var var_name OUT_VAR)
  get_property(current_value GLOBAL PROPERTY "_TIP_CPACK_VAR_${var_name}")
  set(${OUT_VAR}
      "${current_value}"
      PARENT_SCOPE)
endfunction()

function(_tip_append_cpack_list_var_unique var_name)
  get_property(current_value GLOBAL PROPERTY "_TIP_CPACK_VAR_${var_name}")
  set(updated_value "${current_value}")
  foreach(item ${ARGN})
    if(NOT item)
      continue()
    endif()
    if(NOT item IN_LIST updated_value)
      list(APPEND updated_value "${item}")
    endif()
  endforeach()
  _tip_store_cpack_var("${var_name}" "${updated_value}")
endfunction()

function(_tip_append_cpack_comma_var_unique var_name)
  get_property(current_value GLOBAL PROPERTY "_TIP_CPACK_VAR_${var_name}")
  string(REPLACE "," ";" current_items "${current_value}")

  set(updated_items "")
  foreach(item IN LISTS current_items)
    string(STRIP "${item}" item)
    if(item AND NOT item IN_LIST updated_items)
      list(APPEND updated_items "${item}")
    endif()
  endforeach()

  foreach(item ${ARGN})
    string(STRIP "${item}" item)
    if(item AND NOT item IN_LIST updated_items)
      list(APPEND updated_items "${item}")
    endif()
  endforeach()

  list(JOIN updated_items ", " updated_value)
  _tip_store_cpack_var("${var_name}" "${updated_value}")
endfunction()

function(_tip_cpack_component_dependency_property_name OUT_VAR COMPONENT_NAME)
  string(SHA256 _tip_component_hash "${COMPONENT_NAME}")
  set(${OUT_VAR}
      "_TIP_CPACK_COMPONENT_DEPENDENCY_${_tip_component_hash}"
      PARENT_SCOPE)
endfunction()

function(_tip_get_cpack_component_dependencies COMPONENT_NAME OUT_VAR)
  _tip_cpack_component_dependency_property_name(_tip_component_dependency_property "${COMPONENT_NAME}")
  get_property(_tip_component_dependencies GLOBAL PROPERTY "${_tip_component_dependency_property}")
  set(${OUT_VAR}
      "${_tip_component_dependencies}"
      PARENT_SCOPE)
endfunction()

function(_tip_component_list_has_cpack_dependencies OUT_VAR)
  set(_tip_has_dependencies FALSE)
  foreach(_tip_component IN LISTS ARGN)
    _tip_get_cpack_component_dependencies("${_tip_component}" _tip_component_dependencies)
    if(_tip_component_dependencies)
      set(_tip_has_dependencies TRUE)
      break()
    endif()
  endforeach()

  set(${OUT_VAR}
      "${_tip_has_dependencies}"
      PARENT_SCOPE)
endfunction()

function(_tip_component_list_has_stored_cpack_dependencies OUT_VAR)
  set(_tip_has_dependencies FALSE)
  foreach(_tip_component IN LISTS ARGN)
    string(TOUPPER "${_tip_component}" _tip_component_upper)
    _tip_read_cpack_var("CPACK_COMPONENT_${_tip_component_upper}_DEPENDS" _tip_component_dependencies)
    if(_tip_component_dependencies)
      set(_tip_has_dependencies TRUE)
      break()
    endif()
  endforeach()

  set(${OUT_VAR}
      "${_tip_has_dependencies}"
      PARENT_SCOPE)
endfunction()

function(_tip_read_cpack_component_var COMPONENT_NAME SUFFIX OUT_VAR)
  string(TOUPPER "${COMPONENT_NAME}" _tip_component_upper)
  foreach(_tip_var IN ITEMS "CPACK_COMPONENT_${COMPONENT_NAME}_${SUFFIX}" "CPACK_COMPONENT_${_tip_component_upper}_${SUFFIX}")
    _tip_cpack_var_is_stored(_tip_has_var "${_tip_var}")
    if(_tip_has_var)
      _tip_read_cpack_var("${_tip_var}" _tip_value)
      set(${OUT_VAR}
          "${_tip_value}"
          PARENT_SCOPE)
      return()
    endif()
  endforeach()

  set(${OUT_VAR}
      ""
      PARENT_SCOPE)
endfunction()

function(_tip_get_cpack_package_unit COMPONENT_NAME OUT_VAR)
  _tip_read_cpack_var(CPACK_COMPONENTS_GROUPING _tip_components_grouping)
  if(_tip_components_grouping STREQUAL "IGNORE")
    set(${OUT_VAR}
        "${COMPONENT_NAME}"
        PARENT_SCOPE)
    return()
  endif()

  _tip_read_cpack_component_var("${COMPONENT_NAME}" GROUP _tip_component_group)
  if(_tip_component_group)
    set(${OUT_VAR}
        "${_tip_component_group}"
        PARENT_SCOPE)
  else()
    set(${OUT_VAR}
        "${COMPONENT_NAME}"
        PARENT_SCOPE)
  endif()
endfunction()

function(_tip_cpack_component_depends_var PACKAGE_UNIT OUT_VAR OUT_USER_SET)
  string(TOUPPER "${PACKAGE_UNIT}" _tip_package_unit_upper)
  set(_tip_exact_var "CPACK_COMPONENT_${PACKAGE_UNIT}_DEPENDS")
  set(_tip_upper_var "CPACK_COMPONENT_${_tip_package_unit_upper}_DEPENDS")

  _tip_cpack_var_is_user_set(_tip_exact_is_user_set "${_tip_exact_var}")
  _tip_cpack_var_is_user_set(_tip_upper_is_user_set "${_tip_upper_var}")
  if(_tip_exact_is_user_set)
    set(${OUT_VAR}
        "${_tip_exact_var}"
        PARENT_SCOPE)
    set(${OUT_USER_SET}
        TRUE
        PARENT_SCOPE)
    return()
  elseif(_tip_upper_is_user_set)
    set(${OUT_VAR}
        "${_tip_upper_var}"
        PARENT_SCOPE)
    set(${OUT_USER_SET}
        TRUE
        PARENT_SCOPE)
    return()
  endif()

  _tip_cpack_var_is_stored(_tip_has_exact_var "${_tip_exact_var}")
  if(_tip_has_exact_var)
    set(${OUT_VAR}
        "${_tip_exact_var}"
        PARENT_SCOPE)
  else()
    set(${OUT_VAR}
        "${_tip_upper_var}"
        PARENT_SCOPE)
  endif()
  set(${OUT_USER_SET}
      FALSE
      PARENT_SCOPE)
endfunction()

function(_tip_get_rpm_component_package_name COMPONENT_NAME PACKAGE_NAME OUT_VAR)
  string(TOUPPER "${COMPONENT_NAME}" _tip_component_upper)

  _tip_cpack_var_is_stored(_tip_has_rpm_package_name CPACK_RPM_PACKAGE_NAME)
  if(_tip_has_rpm_package_name)
    _tip_read_cpack_var(CPACK_RPM_PACKAGE_NAME _tip_rpm_package_name)
  else()
    string(TOLOWER "${PACKAGE_NAME}" _tip_rpm_package_name)
  endif()

  _tip_read_cpack_var(CPACK_RPM_MAIN_COMPONENT _tip_rpm_main_component)
  string(TOUPPER "${_tip_rpm_main_component}" _tip_rpm_main_component_upper)
  if(_tip_rpm_main_component AND _tip_rpm_main_component_upper STREQUAL _tip_component_upper)
    set(_tip_component_package_name "${_tip_rpm_package_name}")
  else()
    set(_tip_component_package_name "${_tip_rpm_package_name}-${COMPONENT_NAME}")
    foreach(_tip_package_name_var IN ITEMS "CPACK_RPM_${COMPONENT_NAME}_PACKAGE_NAME" "CPACK_RPM_${_tip_component_upper}_PACKAGE_NAME")
      _tip_cpack_var_is_stored(_tip_has_package_name "${_tip_package_name_var}")
      if(_tip_has_package_name)
        _tip_read_cpack_var("${_tip_package_name_var}" _tip_component_package_name)
        break()
      endif()
    endforeach()
  endif()

  set(${OUT_VAR}
      "${_tip_component_package_name}"
      PARENT_SCOPE)
endfunction()

function(_tip_get_rpm_component_requires_var PACKAGE_UNIT OUT_VAR OUT_USER_SET)
  string(TOUPPER "${PACKAGE_UNIT}" _tip_package_unit_upper)
  set(_tip_exact_var "CPACK_RPM_${PACKAGE_UNIT}_PACKAGE_REQUIRES")
  set(_tip_upper_var "CPACK_RPM_${_tip_package_unit_upper}_PACKAGE_REQUIRES")

  _tip_cpack_var_is_user_set(_tip_exact_is_user_set "${_tip_exact_var}")
  _tip_cpack_var_is_user_set(_tip_upper_is_user_set "${_tip_upper_var}")
  if(_tip_exact_is_user_set)
    set(${OUT_VAR}
        "${_tip_exact_var}"
        PARENT_SCOPE)
    set(${OUT_USER_SET}
        TRUE
        PARENT_SCOPE)
    return()
  elseif(_tip_upper_is_user_set)
    set(${OUT_VAR}
        "${_tip_upper_var}"
        PARENT_SCOPE)
    set(${OUT_USER_SET}
        TRUE
        PARENT_SCOPE)
    return()
  endif()

  _tip_cpack_var_is_stored(_tip_has_exact_var "${_tip_exact_var}")
  if(_tip_has_exact_var)
    set(${OUT_VAR}
        "${_tip_exact_var}"
        PARENT_SCOPE)
  else()
    set(${OUT_VAR}
        "${_tip_upper_var}"
        PARENT_SCOPE)
  endif()
  set(${OUT_USER_SET}
      FALSE
      PARENT_SCOPE)
endfunction()

function(_tip_get_rpm_same_package_dependency PACKAGE_NAME OUT_VAR)
  _tip_read_cpack_var(CPACK_RPM_PACKAGE_VERSION _tip_rpm_version)
  if(NOT _tip_rpm_version)
    _tip_read_cpack_var(CPACK_PACKAGE_VERSION _tip_rpm_version)
  endif()
  string(REPLACE "-" "_" _tip_rpm_version "${_tip_rpm_version}")

  _tip_read_cpack_var(CPACK_RPM_PACKAGE_RELEASE _tip_rpm_release)
  if(NOT _tip_rpm_release)
    set(_tip_rpm_release "1")
  endif()
  _tip_read_cpack_var(CPACK_RPM_PACKAGE_RELEASE_DIST _tip_rpm_release_dist)
  if(_tip_rpm_release_dist)
    string(APPEND _tip_rpm_release "%{?dist}")
  endif()

  _tip_read_cpack_var(CPACK_RPM_PACKAGE_EPOCH _tip_rpm_epoch)
  if(_tip_rpm_epoch)
    set(_tip_rpm_evr "${_tip_rpm_epoch}:${_tip_rpm_version}-${_tip_rpm_release}")
  else()
    set(_tip_rpm_evr "${_tip_rpm_version}-${_tip_rpm_release}")
  endif()

  set(${OUT_VAR}
      "${PACKAGE_NAME} = ${_tip_rpm_evr}"
      PARENT_SCOPE)
endfunction()

function(_tip_configure_native_component_dependencies component_list package_name enable_deb enable_rpm)
  _tip_component_list_has_stored_cpack_dependencies(_tip_has_component_dependencies ${component_list})
  if(NOT _tip_has_component_dependencies)
    return()
  endif()

  _tip_read_cpack_var(CPACK_COMPONENTS_GROUPING _tip_components_grouping)
  if(_tip_components_grouping STREQUAL "ALL_COMPONENTS_IN_ONE")
    return()
  endif()

  set(_tip_package_units_with_dependencies "")
  foreach(_tip_component IN LISTS component_list)
    string(TOUPPER "${_tip_component}" _tip_component_upper)
    _tip_read_cpack_var("CPACK_COMPONENT_${_tip_component_upper}_DEPENDS" _tip_component_dependencies)
    if(NOT _tip_component_dependencies)
      continue()
    endif()

    _tip_get_cpack_package_unit("${_tip_component}" _tip_package_unit)
    foreach(_tip_dependency IN LISTS _tip_component_dependencies)
      if(NOT _tip_dependency IN_LIST component_list)
        continue()
      endif()

      _tip_get_cpack_package_unit("${_tip_dependency}" _tip_dependency_package_unit)
      if(_tip_dependency_package_unit STREQUAL _tip_package_unit)
        continue()
      endif()

      string(SHA256 _tip_package_unit_hash "${_tip_package_unit}")
      set(_tip_package_unit_deps_var "_tip_native_package_unit_deps_${_tip_package_unit_hash}")
      set(_tip_package_unit_deps ${${_tip_package_unit_deps_var}})
      if(NOT _tip_dependency_package_unit IN_LIST _tip_package_unit_deps)
        list(APPEND _tip_package_unit_deps "${_tip_dependency_package_unit}")
        set(${_tip_package_unit_deps_var} "${_tip_package_unit_deps}")
      endif()
      if(NOT _tip_package_unit IN_LIST _tip_package_units_with_dependencies)
        list(APPEND _tip_package_units_with_dependencies "${_tip_package_unit}")
      endif()
    endforeach()
  endforeach()

  if(NOT _tip_package_units_with_dependencies)
    return()
  endif()

  _tip_read_cpack_var(CPACK_DEB_COMPONENT_INSTALL _tip_deb_component_install)
  if(enable_deb AND _tip_deb_component_install)
    _tip_cpack_var_is_user_set(_tip_user_set_deb_component_depends CPACK_DEBIAN_ENABLE_COMPONENT_DEPENDS)
    if(NOT _tip_user_set_deb_component_depends)
      _tip_store_cpack_var(CPACK_DEBIAN_ENABLE_COMPONENT_DEPENDS ON)
    endif()

    foreach(_tip_package_unit IN LISTS _tip_package_units_with_dependencies)
      string(SHA256 _tip_package_unit_hash "${_tip_package_unit}")
      set(_tip_package_unit_deps_var "_tip_native_package_unit_deps_${_tip_package_unit_hash}")
      set(_tip_package_unit_deps ${${_tip_package_unit_deps_var}})
      list(REMOVE_DUPLICATES _tip_package_unit_deps)

      _tip_cpack_component_depends_var("${_tip_package_unit}" _tip_component_depends_var _tip_component_depends_user_set)
      if(NOT _tip_component_depends_user_set)
        _tip_store_cpack_var("${_tip_component_depends_var}" "${_tip_package_unit_deps}")
      endif()
    endforeach()
  endif()

  _tip_read_cpack_var(CPACK_RPM_COMPONENT_INSTALL _tip_rpm_component_install)
  if(NOT enable_rpm OR NOT _tip_rpm_component_install)
    return()
  endif()

  foreach(_tip_package_unit IN LISTS _tip_package_units_with_dependencies)
    string(SHA256 _tip_package_unit_hash "${_tip_package_unit}")
    set(_tip_package_unit_deps_var "_tip_native_package_unit_deps_${_tip_package_unit_hash}")
    set(_tip_package_unit_deps ${${_tip_package_unit_deps_var}})
    set(_tip_rpm_requires "")
    foreach(_tip_dependency_package_unit IN LISTS _tip_package_unit_deps)
      _tip_get_rpm_component_package_name("${_tip_dependency_package_unit}" "${package_name}" _tip_dependency_package_name)
      _tip_get_rpm_same_package_dependency("${_tip_dependency_package_name}" _tip_dependency_expression)
      list(APPEND _tip_rpm_requires "${_tip_dependency_expression}")
    endforeach()

    if(_tip_rpm_requires)
      _tip_get_rpm_component_requires_var("${_tip_package_unit}" _tip_requires_var _tip_requires_user_set)
      if(_tip_requires_user_set)
        project_log(DEBUG "Skipping generated RPM package Requires for '${_tip_package_unit}' because ${_tip_requires_var} was set by the user")
      else()
        _tip_cpack_var_is_stored(_tip_has_upper_requires "${_tip_requires_var}")
        if(NOT _tip_has_upper_requires)
          _tip_cpack_var_is_stored(_tip_has_global_requires CPACK_RPM_PACKAGE_REQUIRES)
          if(_tip_has_global_requires)
            _tip_read_cpack_var(CPACK_RPM_PACKAGE_REQUIRES _tip_global_requires)
            _tip_store_cpack_var("${_tip_requires_var}" "${_tip_global_requires}")
          endif()
        endif()

        _tip_append_cpack_comma_var_unique("${_tip_requires_var}" ${_tip_rpm_requires})
        project_log(DEBUG "Set RPM package Requires for package unit '${_tip_package_unit}': ${_tip_rpm_requires}")
      endif()
    endif()
  endforeach()
endfunction()

# Helper function to determine if component groups should be auto-enabled for legacy split SDK component names.
function(_should_auto_enable_component_groups component_list)
  foreach(component ${component_list})
    # Legacy compatibility: explicit COMPONENT_Development names can still be grouped when supplied directly to export_cpack().
    if(component MATCHES "^(.+)_Development$")
      set(_ENABLE_GROUPS
          TRUE
          PARENT_SCOPE)
      return()
    endif()
  endforeach()
  set(_ENABLE_GROUPS
      FALSE
      PARENT_SCOPE)
endfunction()

# Helper function to auto-detect and configure logical component groups
function(_configure_logical_component_groups component_list)
  set(logical_groups "")
  set(runtime_components "")
  set(development_components "")

  # Parse components to extract logical groups and categorize components
  foreach(component ${component_list})
    if(component MATCHES "^(.+)_Development$")
      # Legacy split SDK component pattern.
      set(group_name "${CMAKE_MATCH_1}")
      set(component_type "Development")

      # Collect unique group names
      if(NOT group_name IN_LIST logical_groups)
        list(APPEND logical_groups "${group_name}")
      endif()

      # Categorize as development component
      list(APPEND development_components "${component}")

      # Check if corresponding runtime component exists (without _Development suffix)
      if("${group_name}" IN_LIST component_list)
        list(APPEND runtime_components "${group_name}")
        if(NOT group_name IN_LIST logical_groups)
          list(APPEND logical_groups "${group_name}")
        endif()
      endif()
    elseif(component STREQUAL "Runtime")
      # Traditional standalone Runtime component
      list(APPEND runtime_components "${component}")
    elseif(component STREQUAL "Development")
      # Traditional standalone Development component
      list(APPEND development_components "${component}")
    else()
      # Legacy split SDK runtime component. Only add to runtime if there is a matching explicit _Development component.
      if("${component}_Development" IN_LIST component_list)
        list(APPEND runtime_components "${component}")
        if(NOT component IN_LIST logical_groups)
          list(APPEND logical_groups "${component}")
        endif()
      endif()
    endif()
  endforeach()

  # Create CPack component groups for each logical group
  foreach(group ${logical_groups})
    string(TOUPPER "${group}" group_upper)
    _tip_store_cpack_var(CPACK_COMPONENT_GROUP_${group_upper}_DISPLAY_NAME "${group} Components")
    _tip_store_cpack_var(CPACK_COMPONENT_GROUP_${group_upper}_DESCRIPTION "Components for ${group} functionality")
    _tip_store_cpack_var(CPACK_COMPONENT_GROUP_${group_upper}_EXPANDED TRUE)

    project_log(DEBUG "Created CPack component group: ${group}")
  endforeach()

  # Configure component group assignments and dependencies
  foreach(component ${component_list})
    string(TOUPPER "${component}" component_upper)
    set(dependencies "")

    if(component MATCHES "^(.+)_Development$")
      # Legacy split SDK component pattern.
      set(group_name "${CMAKE_MATCH_1}")
      string(TOUPPER "${group_name}" group_upper)

      _tip_store_cpack_var(CPACK_COMPONENT_${component_upper}_GROUP "${group_upper}")

      # Legacy dependency setup: split development components depend on their runtime component and global Runtime when present.
      if("${group_name}" IN_LIST component_list)
        list(APPEND dependencies "${group_name}")
      endif()
      # Add dependency on global Runtime if it exists and isn't the same as group_name
      if("Runtime" IN_LIST component_list AND NOT group_name STREQUAL "Runtime")
        list(APPEND dependencies "Runtime")
      endif()
    elseif("${component}_Development" IN_LIST component_list)
      # Legacy split SDK runtime component.
      string(TOUPPER "${component}" group_upper)
      _tip_store_cpack_var(CPACK_COMPONENT_${component_upper}_GROUP "${group_upper}")
      # Custom runtime components should depend on global Runtime if it exists and is different
      if("Runtime" IN_LIST component_list AND NOT component STREQUAL "Runtime")
        list(APPEND dependencies "Runtime")
      endif()
    else()
      # Traditional component - set up classic Runtime/Development dependency
      if(component STREQUAL "Development" AND "Runtime" IN_LIST component_list)
        list(APPEND dependencies "Runtime")
      endif()
    endif()

    _tip_get_cpack_component_dependencies("${component}" _tip_export_component_dependencies)
    if(_tip_export_component_dependencies)
      list(APPEND dependencies ${_tip_export_component_dependencies})
    endif()
    if(dependencies)
      list(REMOVE_ITEM dependencies "${component}")
      list(REMOVE_DUPLICATES dependencies)
      set(_tip_filtered_dependencies "")
      foreach(_tip_dependency IN LISTS dependencies)
        if(_tip_dependency IN_LIST component_list)
          list(APPEND _tip_filtered_dependencies "${_tip_dependency}")
        else()
          project_log(DEBUG "Skipping dependency '${_tip_dependency}' for component '${component}' because it is not in CPACK_COMPONENTS_ALL")
        endif()
      endforeach()
      set(dependencies ${_tip_filtered_dependencies})
    endif()
    if(dependencies)
      _tip_store_cpack_var(CPACK_COMPONENT_${component_upper}_DEPENDS "${dependencies}")
      project_log(DEBUG "Set dependency: ${component} depends on ${dependencies}")
    endif()
  endforeach()

  # Log the configuration
  if(logical_groups)
    project_log(STATUS "Auto-detected logical component groups: ${logical_groups}")
  endif()
  if(runtime_components)
    project_log(DEBUG "Runtime components: ${runtime_components}")
  endif()
  if(development_components)
    project_log(DEBUG "Development components: ${development_components}")
  endif()
endfunction()

# Helper function to map CMake system processor names to package manager architectures.
function(_tip_detect_package_architecture system_processor out_canonical out_deb out_rpm out_known)
  set(_TIP_ARCH_X64_PATTERNS "x86_64|AMD64|amd64")
  set(_TIP_ARCH_X86_PATTERNS "i[3-6]86|x86")
  set(_TIP_ARCH_ARM64_PATTERNS "aarch64|arm64|ARM64")
  set(_TIP_ARCH_ARM32_PATTERNS "armv7.*|arm")

  set(_TIP_ARCH_RECOGNIZED TRUE)
  if("${system_processor}" MATCHES ${_TIP_ARCH_X64_PATTERNS})
    set(_TIP_CANONICAL_ARCH "x64")
    set(_TIP_DEBIAN_ARCH "amd64")
    set(_TIP_RPM_ARCH "x86_64")
  elseif("${system_processor}" MATCHES ${_TIP_ARCH_X86_PATTERNS})
    set(_TIP_CANONICAL_ARCH "x86")
    set(_TIP_DEBIAN_ARCH "i386")
    set(_TIP_RPM_ARCH "i686")
  elseif("${system_processor}" MATCHES ${_TIP_ARCH_ARM64_PATTERNS})
    set(_TIP_CANONICAL_ARCH "arm64")
    set(_TIP_DEBIAN_ARCH "arm64")
    set(_TIP_RPM_ARCH "aarch64")
  elseif("${system_processor}" MATCHES ${_TIP_ARCH_ARM32_PATTERNS})
    set(_TIP_CANONICAL_ARCH "arm32")
    set(_TIP_DEBIAN_ARCH "armhf")
    set(_TIP_RPM_ARCH "armv7hl")
  else()
    set(_TIP_ARCH_RECOGNIZED FALSE)
    set(_TIP_CANONICAL_ARCH "${system_processor}")
    set(_TIP_DEBIAN_ARCH "${system_processor}")
    set(_TIP_RPM_ARCH "${system_processor}")
  endif()

  set(${out_canonical}
      "${_TIP_CANONICAL_ARCH}"
      PARENT_SCOPE)
  set(${out_deb}
      "${_TIP_DEBIAN_ARCH}"
      PARENT_SCOPE)
  set(${out_rpm}
      "${_TIP_RPM_ARCH}"
      PARENT_SCOPE)
  set(${out_known}
      "${_TIP_ARCH_RECOGNIZED}"
      PARENT_SCOPE)
endfunction()

function(_tip_resolve_appimage_program out_var argument_name configured_value default_name base_directory)
  if("${configured_value}" STREQUAL "")
    set(_tip_appimage_program_candidate "${default_name}")
  else()
    set(_tip_appimage_program_candidate "${configured_value}")
  endif()

  unset(_tip_appimage_program)
  if(_tip_appimage_program_candidate MATCHES "[/\\\\]")
    cmake_path(
      ABSOLUTE_PATH
      _tip_appimage_program_candidate
      BASE_DIRECTORY
      "${base_directory}"
      NORMALIZE
      OUTPUT_VARIABLE
      _tip_appimage_program_candidate)
    get_filename_component(_tip_appimage_program_directory "${_tip_appimage_program_candidate}" DIRECTORY)
    get_filename_component(_tip_appimage_program_name "${_tip_appimage_program_candidate}" NAME)
    find_program(
      _tip_appimage_program
      NAMES "${_tip_appimage_program_name}"
      PATHS "${_tip_appimage_program_directory}"
      NO_DEFAULT_PATH NO_CACHE)
  else()
    find_program(_tip_appimage_program NAMES "${_tip_appimage_program_candidate}" NO_CACHE)
  endif()

  if(NOT _tip_appimage_program)
    project_log(FATAL_ERROR "${argument_name} '${_tip_appimage_program_candidate}' was not found or is not executable. Install ${default_name}, add it to PATH, or pass an executable override.")
  endif()

  set(${out_var}
      "${_tip_appimage_program}"
      PARENT_SCOPE)
endfunction()

function(
  _tip_resolve_appimage_metadata_file
  out_path
  out_name
  argument_name
  configured_path
  base_directory
  kind)
  cmake_path(
    ABSOLUTE_PATH
    configured_path
    BASE_DIRECTORY
    "${base_directory}"
    NORMALIZE
    OUTPUT_VARIABLE
    _tip_appimage_metadata_path)
  if(NOT EXISTS "${_tip_appimage_metadata_path}" OR IS_DIRECTORY "${_tip_appimage_metadata_path}")
    project_log(FATAL_ERROR "${argument_name} must name an existing file, got: ${_tip_appimage_metadata_path}")
  endif()

  get_filename_component(_tip_appimage_metadata_name "${_tip_appimage_metadata_path}" NAME)
  string(REGEX MATCH "\\.[^.]*$" _tip_appimage_metadata_extension "${_tip_appimage_metadata_name}")
  if(kind STREQUAL "DESKTOP")
    if(NOT _tip_appimage_metadata_extension STREQUAL ".desktop")
      project_log(FATAL_ERROR "${argument_name} must have the case-sensitive .desktop extension, got: ${_tip_appimage_metadata_name}")
    endif()
  elseif(
    NOT _tip_appimage_metadata_extension STREQUAL ".png"
    AND NOT _tip_appimage_metadata_extension STREQUAL ".svg"
    AND NOT _tip_appimage_metadata_extension STREQUAL ".xpm")
    project_log(FATAL_ERROR "${argument_name} must have a case-sensitive .png, .svg, or .xpm extension, got: ${_tip_appimage_metadata_name}")
  endif()

  set(${out_path}
      "${_tip_appimage_metadata_path}"
      PARENT_SCOPE)
  set(${out_name}
      "${_tip_appimage_metadata_name}"
      PARENT_SCOPE)
endfunction()

function(_tip_validate_appimage_desktop_file desktop_path icon_name)
  file(STRINGS "${desktop_path}" _tip_appimage_desktop_lines ENCODING UTF-8)
  set(_tip_appimage_in_desktop_entry FALSE)
  set(_tip_appimage_has_desktop_entry FALSE)
  set(_tip_appimage_desktop_type "")
  set(_tip_appimage_desktop_name "")
  set(_tip_appimage_desktop_categories "")
  set(_tip_appimage_desktop_icon "")
  set(_tip_appimage_desktop_exec "")
  foreach(_tip_appimage_desktop_line IN LISTS _tip_appimage_desktop_lines)
    string(STRIP "${_tip_appimage_desktop_line}" _tip_appimage_desktop_line)
    if(_tip_appimage_desktop_line MATCHES "^\\[.*\\]$")
      if(_tip_appimage_desktop_line STREQUAL "[Desktop Entry]")
        set(_tip_appimage_in_desktop_entry TRUE)
        set(_tip_appimage_has_desktop_entry TRUE)
      else()
        set(_tip_appimage_in_desktop_entry FALSE)
      endif()
    elseif(_tip_appimage_in_desktop_entry AND _tip_appimage_desktop_line MATCHES "^([^=]+)=(.*)$")
      string(STRIP "${CMAKE_MATCH_1}" _tip_appimage_desktop_key)
      string(STRIP "${CMAKE_MATCH_2}" _tip_appimage_desktop_value)
      if(_tip_appimage_desktop_key STREQUAL "Type" AND "${_tip_appimage_desktop_type}" STREQUAL "")
        set(_tip_appimage_desktop_type "${_tip_appimage_desktop_value}")
      elseif(_tip_appimage_desktop_key STREQUAL "Name" AND "${_tip_appimage_desktop_name}" STREQUAL "")
        set(_tip_appimage_desktop_name "${_tip_appimage_desktop_value}")
      elseif(_tip_appimage_desktop_key STREQUAL "Categories" AND "${_tip_appimage_desktop_categories}" STREQUAL "")
        set(_tip_appimage_desktop_categories "${_tip_appimage_desktop_value}")
      elseif(_tip_appimage_desktop_key STREQUAL "Icon" AND "${_tip_appimage_desktop_icon}" STREQUAL "")
        set(_tip_appimage_desktop_icon "${_tip_appimage_desktop_value}")
      elseif(_tip_appimage_desktop_key STREQUAL "Exec" AND "${_tip_appimage_desktop_exec}" STREQUAL "")
        set(_tip_appimage_desktop_exec "${_tip_appimage_desktop_value}")
      endif()
    endif()
  endforeach()

  if(NOT _tip_appimage_has_desktop_entry)
    project_log(FATAL_ERROR "APPIMAGE_DESKTOP_FILE must contain a [Desktop Entry] section: ${desktop_path}")
  endif()
  if(NOT _tip_appimage_desktop_type STREQUAL "Application")
    project_log(FATAL_ERROR "APPIMAGE_DESKTOP_FILE must set Type=Application in [Desktop Entry]: ${desktop_path}")
  endif()
  if("${_tip_appimage_desktop_name}" STREQUAL "")
    project_log(FATAL_ERROR "APPIMAGE_DESKTOP_FILE must set a non-empty Name key in [Desktop Entry]: ${desktop_path}")
  endif()
  if("${_tip_appimage_desktop_categories}" STREQUAL "")
    project_log(FATAL_ERROR "APPIMAGE_DESKTOP_FILE must set a non-empty Categories key in [Desktop Entry]: ${desktop_path}")
  endif()
  if("${_tip_appimage_desktop_icon}" STREQUAL "")
    project_log(FATAL_ERROR "APPIMAGE_DESKTOP_FILE must set a non-empty Icon key in [Desktop Entry]: ${desktop_path}")
  endif()
  if(_tip_appimage_desktop_icon MATCHES "[/\\\\]")
    project_log(FATAL_ERROR "APPIMAGE_DESKTOP_FILE Icon must be an installed icon name, not a path: ${_tip_appimage_desktop_icon}")
  endif()
  get_filename_component(_tip_appimage_icon_stem "${icon_name}" NAME_WLE)
  if(NOT _tip_appimage_desktop_icon STREQUAL _tip_appimage_icon_stem)
    project_log(FATAL_ERROR "APPIMAGE_DESKTOP_FILE Icon '${_tip_appimage_desktop_icon}' must exactly match APPIMAGE_ICON_FILE basename without its final extension '${_tip_appimage_icon_stem}'.")
  endif()
  if("${_tip_appimage_desktop_exec}" STREQUAL "")
    project_log(FATAL_ERROR "APPIMAGE_DESKTOP_FILE must set a non-empty Exec key in [Desktop Entry]: ${desktop_path}")
  endif()
endfunction()

function(_tip_get_additional_cpack_pair index name_out value_out)
  get_property(_tip_name GLOBAL PROPERTY "_TIP_CPACK_ADDITIONAL_${index}_NAME")
  get_property(_tip_value GLOBAL PROPERTY "_TIP_CPACK_ADDITIONAL_${index}_VALUE")
  set(${name_out}
      "${_tip_name}"
      PARENT_SCOPE)
  set(${value_out}
      "${_tip_value}"
      PARENT_SCOPE)
endfunction()

# Internal function to execute the deferred CPack configuration
function(_execute_deferred_cpack_config)
  # Shadow every parsed name, including omitted options. Unsetting names would
  # expose same-named cache entries; explicit-keyword membership records presence.
  get_property(_tip_cpack_keywords GLOBAL PROPERTY "_TIP_CPACK_KEYWORDS")
  foreach(_tip_keyword IN LISTS _tip_cpack_keywords)
    set(ARG_${_tip_keyword} "")
  endforeach()

  get_property(_tip_cpack_parse_args GLOBAL PROPERTY "_TIP_CPACK_EXPLICIT_KEYWORDS")
  foreach(_tip_keyword IN LISTS _tip_cpack_parse_args)
    get_property(ARG_${_tip_keyword} GLOBAL PROPERTY "_TIP_CPACK_ARG_${_tip_keyword}")
  endforeach()
  get_property(_tip_additional_cpack_vars_pair_count GLOBAL PROPERTY "_TIP_CPACK_ADDITIONAL_COUNT")
  math(EXPR _tip_additional_cpack_vars_max_index "${_tip_additional_cpack_vars_pair_count} - 1")
  set(_tip_additional_cpack_vars_seen FALSE)
  if(_tip_additional_cpack_vars_pair_count GREATER 0)
    set(_tip_additional_cpack_vars_seen TRUE)
  endif()
  _tip_finalize_registered_exports_for_cpack()
  get_property(_tip_cpack_config_source_dir GLOBAL PROPERTY "_TIP_CPACK_CONFIG_SOURCE_DIR")
  if(NOT _tip_cpack_config_source_dir)
    set(_tip_cpack_config_source_dir "${CMAKE_CURRENT_SOURCE_DIR}")
  endif()
  get_property(_tip_cpack_config_project_name GLOBAL PROPERTY "_TIP_CPACK_CONFIG_PROJECT_NAME")
  get_property(_tip_cpack_config_project_version GLOBAL PROPERTY "_TIP_CPACK_CONFIG_PROJECT_VERSION")
  get_property(_tip_cpack_config_project_description GLOBAL PROPERTY "_TIP_CPACK_CONFIG_PROJECT_DESCRIPTION")
  get_property(_tip_cpack_config_project_homepage_url GLOBAL PROPERTY "_TIP_CPACK_CONFIG_PROJECT_HOMEPAGE_URL")

  # Validate combinations using the explicitly supplied keyword set.
  set(_tip_checksums_explicit FALSE)
  set(_tip_legacy_checksums_explicit FALSE)
  if("CHECKSUMS" IN_LIST _tip_cpack_parse_args)
    set(_tip_checksums_explicit TRUE)
  endif()
  if("GENERATE_CHECKSUMS" IN_LIST _tip_cpack_parse_args)
    set(_tip_legacy_checksums_explicit TRUE)
  endif()
  set(_tip_archive_uid_explicit FALSE)
  set(_tip_archive_gid_explicit FALSE)
  if("ARCHIVE_UID" IN_LIST _tip_cpack_parse_args)
    set(_tip_archive_uid_explicit TRUE)
  endif()
  if("ARCHIVE_GID" IN_LIST _tip_cpack_parse_args)
    set(_tip_archive_gid_explicit TRUE)
  endif()
  if(_tip_checksums_explicit AND _tip_legacy_checksums_explicit)
    project_log(FATAL_ERROR "CHECKSUMS and GENERATE_CHECKSUMS cannot be used together. Use CHECKSUMS for an explicit algorithm list.")
  endif()

  set(_tip_compression_level_explicit FALSE)
  set(_tip_archive_compression_level_explicit FALSE)
  set(_tip_debian_compression_type_explicit FALSE)
  set(_tip_debian_compression_level_explicit FALSE)
  foreach(_tip_compression_argument COMPRESSION_LEVEL ARCHIVE_COMPRESSION_LEVEL DEBIAN_COMPRESSION_TYPE DEBIAN_COMPRESSION_LEVEL)
    string(TOLOWER "${_tip_compression_argument}" _tip_compression_argument_lower)
    if(_tip_compression_argument IN_LIST _tip_cpack_parse_args)
      set("_tip_${_tip_compression_argument_lower}_explicit" TRUE)
    endif()
  endforeach()

  set(_tip_archive_uid_overridden FALSE)
  set(_tip_archive_gid_overridden FALSE)
  set(_tip_cpack_generator_overridden FALSE)
  set(_tip_cpack_generator_override "")
  if(_tip_additional_cpack_vars_seen)
    foreach(_tip_additional_cpack_var_index RANGE ${_tip_additional_cpack_vars_max_index})
      _tip_get_additional_cpack_pair(${_tip_additional_cpack_var_index} _tip_additional_cpack_var_name _tip_additional_cpack_var_value)
      if(_tip_additional_cpack_var_name STREQUAL "CPACK_ARCHIVE_UID")
        set(_tip_archive_uid_overridden TRUE)
      elseif(_tip_additional_cpack_var_name STREQUAL "CPACK_ARCHIVE_GID")
        set(_tip_archive_gid_overridden TRUE)
      elseif(_tip_additional_cpack_var_name STREQUAL "CPACK_GENERATOR")
        set(_tip_cpack_generator_overridden TRUE)
        set(_tip_cpack_generator_override "${_tip_additional_cpack_var_value}")
      endif()
    endforeach()
  endif()

  if((_tip_archive_uid_explicit OR _tip_archive_gid_explicit) AND CMAKE_VERSION VERSION_LESS "4.3")
    project_log(FATAL_ERROR "ARCHIVE_UID and ARCHIVE_GID require CMake 4.3 or newer because older CPack versions cannot control archive ownership.")
  endif()
  if(_tip_archive_uid_explicit)
    if(NOT _tip_archive_uid_overridden)
      _tip_validate_archive_owner_id(ARCHIVE_UID "${ARG_ARCHIVE_UID}")
    endif()
  endif()
  if(_tip_archive_gid_explicit)
    if(NOT _tip_archive_gid_overridden)
      _tip_validate_archive_owner_id(ARCHIVE_GID "${ARG_ARCHIVE_GID}")
    endif()
  endif()

  set(_tip_supported_checksum_algorithms
      MD5
      SHA1
      SHA224
      SHA256
      SHA384
      SHA512
      SHA3_224
      SHA3_256
      SHA3_384
      SHA3_512)
  set(_tip_explicit_checksum_algorithms "")
  foreach(_tip_checksum_algorithm IN LISTS ARG_CHECKSUMS)
    string(TOUPPER "${_tip_checksum_algorithm}" _tip_checksum_algorithm)
    if(NOT _tip_checksum_algorithm IN_LIST _tip_supported_checksum_algorithms)
      project_log(FATAL_ERROR "Unsupported CHECKSUMS algorithm '${_tip_checksum_algorithm}'. Supported values: ${_tip_supported_checksum_algorithms}")
    endif()
    list(APPEND _tip_explicit_checksum_algorithms "${_tip_checksum_algorithm}")
  endforeach()
  list(REMOVE_DUPLICATES _tip_explicit_checksum_algorithms)
  set(_tip_components_explicit FALSE)
  set(_tip_components_keyword "COMPONENTS")
  if(_tip_components_keyword IN_LIST _tip_cpack_parse_args)
    set(_tip_components_explicit TRUE)
  endif()

  # Set default package metadata from project properties
  if(NOT "PACKAGE_NAME" IN_LIST _tip_cpack_parse_args)
    set(ARG_PACKAGE_NAME "${_tip_cpack_config_project_name}")
  endif()

  if(NOT "PACKAGE_VERSION" IN_LIST _tip_cpack_parse_args)
    set(ARG_PACKAGE_VERSION "${_tip_cpack_config_project_version}")
    if(NOT ARG_PACKAGE_VERSION)
      set(ARG_PACKAGE_VERSION "1.0.0")
    endif()
  endif()

  if(NOT "PACKAGE_DESCRIPTION" IN_LIST _tip_cpack_parse_args)
    set(ARG_PACKAGE_DESCRIPTION "${_tip_cpack_config_project_description}")
    if(NOT ARG_PACKAGE_DESCRIPTION)
      set(ARG_PACKAGE_DESCRIPTION "Package created with target_install_package")
    endif()
  endif()

  if(NOT "PACKAGE_HOMEPAGE_URL" IN_LIST _tip_cpack_parse_args)
    set(ARG_PACKAGE_HOMEPAGE_URL "${_tip_cpack_config_project_homepage_url}")
  endif()

  if(NOT "PACKAGE_VENDOR" IN_LIST _tip_cpack_parse_args)
    if(ARG_PACKAGE_HOMEPAGE_URL)
      # Extract domain from homepage URL as vendor
      string(REGEX REPLACE "^https?://([^/]+).*" "\\1" ARG_PACKAGE_VENDOR "${ARG_PACKAGE_HOMEPAGE_URL}")
    else()
      set(ARG_PACKAGE_VENDOR "Unknown")
    endif()
  endif()

  if(NOT "PACKAGE_CONTACT" IN_LIST _tip_cpack_parse_args)
    set(ARG_PACKAGE_CONTACT "maintainer@${ARG_PACKAGE_VENDOR}")
  endif()

  # Resolve license files from the directory that called export_cpack(), not the deferred top-level directory.
  if(ARG_LICENSE_FILE)
    cmake_path(
      ABSOLUTE_PATH
      ARG_LICENSE_FILE
      BASE_DIRECTORY
      "${_tip_cpack_config_source_dir}"
      NORMALIZE
      OUTPUT_VARIABLE
      ARG_LICENSE_FILE)
  else()
    foreach(license_name LICENSE LICENSE.txt LICENSE.md COPYING COPYING.txt)
      if(EXISTS "${_tip_cpack_config_source_dir}/${license_name}")
        set(ARG_LICENSE_FILE "${_tip_cpack_config_source_dir}/${license_name}")
        break()
      endif()
    endforeach()
  endif()

  # Deployment duplicates the executable in a separate payload. Require an
  # explicit choice so the default runtime archive cannot mask missing libraries.
  get_property(deployments GLOBAL PROPERTY _TIP_DEPLOYMENT_COMPONENTS)
  if(deployments)
    _tip_finalize_deployments()
    if(NOT _tip_components_explicit)
      message(FATAL_ERROR "Select COMPONENTS explicitly for CPack. Choose one deployment (${deployments}) or ordinary components.")
    endif()
    foreach(deployment IN LISTS deployments)
      if(deployment IN_LIST ARG_COMPONENTS AND NOT "${ARG_COMPONENTS}" STREQUAL "${deployment}")
        message(FATAL_ERROR "Package deployment component '${deployment}' alone to avoid duplicate runtime files.")
      endif()
    endforeach()
  endif()

  # Registered components define the automatic package set. Manual install rules
  # are discoverable after export finalization, but must not silently disappear.
  get_cmake_property(_tip_install_components COMPONENTS)
  if(NOT _tip_components_explicit)
    get_property(detected_components GLOBAL PROPERTY "_TIP_DETECTED_COMPONENTS")
    if(detected_components)
      set(ARG_COMPONENTS "${detected_components}")
      set(_tip_omitted_components "${_tip_install_components}")
      list(REMOVE_ITEM _tip_omitted_components ${ARG_COMPONENTS})
      if(_tip_omitted_components)
        project_log(WARNING "export_cpack() omits manual install components: ${_tip_omitted_components}. Use COMPONENTS to explicitly select all components to package.")
      endif()
    else()
      set(ARG_COMPONENTS "${_tip_install_components}")
    endif()
  endif()

  # Set default components
  set(_tip_default_components_explicit TRUE)
  if(NOT ARG_DEFAULT_COMPONENTS)
    set(_tip_default_components_explicit FALSE)
    set(ARG_DEFAULT_COMPONENTS "")
    get_property(_tip_detected_runtime_components GLOBAL PROPERTY "_TIP_DETECTED_RUNTIME_COMPONENTS")
    foreach(_tip_default_component_candidate IN LISTS _tip_detected_runtime_components)
      if(_tip_default_component_candidate IN_LIST ARG_COMPONENTS)
        list(APPEND ARG_DEFAULT_COMPONENTS "${_tip_default_component_candidate}")
      endif()
    endforeach()
    if(NOT ARG_DEFAULT_COMPONENTS AND "Development" IN_LIST ARG_COMPONENTS)
      set(ARG_DEFAULT_COMPONENTS "Development")
    elseif(NOT ARG_DEFAULT_COMPONENTS)
      set(ARG_DEFAULT_COMPONENTS ${ARG_COMPONENTS})
    endif()
  endif()
  foreach(_tip_default_component IN LISTS ARG_DEFAULT_COMPONENTS)
    if(NOT _tip_default_component IN_LIST ARG_COMPONENTS)
      project_log(FATAL_ERROR "DEFAULT_COMPONENTS contains unknown component '${_tip_default_component}'. Known components: ${ARG_COMPONENTS}")
    endif()
  endforeach()

  # The default archive needs no native packaging tools. ARCHIVE_FORMAT is a
  # shorthand for selecting one archive; GENERATORS supplies the complete list.
  if("ARCHIVE_FORMAT" IN_LIST _tip_cpack_parse_args)
    if("GENERATORS" IN_LIST _tip_cpack_parse_args)
      project_log(FATAL_ERROR "ARCHIVE_FORMAT and GENERATORS cannot be used together. Select archive formats in GENERATORS when specifying a generator list.")
    endif()
    if(NOT ARG_ARCHIVE_FORMAT MATCHES "^(7Z(_(BZ2|DEFLATE|LZMA|LZMA2|PPMD|STORE|ZSTD))?|STGZ|TAR|TBZ2|TGZ|TXZ|TZ|TZST|ZIP(_(BZ2|DEFLATE|LZMA|LZMA2|STORE|ZSTD))?)$")
      project_log(FATAL_ERROR "ARCHIVE_FORMAT must name a CPack archive generator, got: ${ARG_ARCHIVE_FORMAT}")
    endif()
    set(ARG_GENERATORS "${ARG_ARCHIVE_FORMAT}")
  elseif(NOT ARG_GENERATORS AND NOT ARG_NO_DEFAULT_GENERATORS)
    if(WIN32)
      set(ARG_GENERATORS ZIP)
    else()
      set(ARG_GENERATORS TGZ)
    endif()
  endif()

  set(_tip_effective_binary_generators ${ARG_GENERATORS})
  if(NOT _tip_effective_binary_generators AND DEFINED CPACK_GENERATOR)
    set(_tip_effective_binary_generators ${CPACK_GENERATOR})
  endif()
  if(_tip_cpack_generator_overridden)
    set(_tip_effective_binary_generators ${_tip_cpack_generator_override})
  endif()

  if(_tip_archive_uid_explicit OR _tip_archive_gid_explicit)
    set(_tip_ignored_archive_ownership_generators "")
    foreach(_tip_generator IN LISTS _tip_effective_binary_generators)
      string(TOUPPER "${_tip_generator}" _tip_generator_upper)
      if(_tip_generator_upper MATCHES "^7Z($|_)" OR _tip_generator_upper STREQUAL "FREEBSD")
        list(APPEND _tip_ignored_archive_ownership_generators "${_tip_generator}")
      endif()
    endforeach()
    if(_tip_ignored_archive_ownership_generators)
      list(REMOVE_DUPLICATES _tip_ignored_archive_ownership_generators)
      string(JOIN ", " _tip_ignored_archive_ownership_generators_display ${_tip_ignored_archive_ownership_generators})
      project_log(WARNING
                  "ARCHIVE_UID and ARCHIVE_GID do not affect CPack generator(s): ${_tip_ignored_archive_ownership_generators_display}. Use a tar or ZIP archive generator to encode numeric ownership.")
    endif()
  endif()

  set(_tip_signing_key_for_validation "${ARG_GPG_SIGNING_KEY}")
  if(NOT _tip_signing_key_for_validation AND DEFINED ENV{GPG_SIGNING_KEY})
    set(_tip_signing_key_for_validation "$ENV{GPG_SIGNING_KEY}")
  endif()

  set(_tip_generators_upper "")
  set(_tip_has_deb_generator FALSE)
  set(_tip_has_rpm_generator FALSE)
  set(_tip_has_appimage_generator FALSE)
  set(_tip_has_non_rpm_generator FALSE)
  foreach(_tip_generator IN LISTS ARG_GENERATORS)
    string(TOUPPER "${_tip_generator}" _tip_generator_upper)
    list(APPEND _tip_generators_upper "${_tip_generator_upper}")
    if(_tip_generator_upper STREQUAL "DEB")
      set(_tip_has_deb_generator TRUE)
      set(_tip_has_non_rpm_generator TRUE)
    elseif(_tip_generator_upper STREQUAL "RPM")
      set(_tip_has_rpm_generator TRUE)
    elseif(_tip_generator_upper STREQUAL "APPIMAGE")
      set(_tip_has_appimage_generator TRUE)
      set(_tip_has_non_rpm_generator TRUE)
    else()
      set(_tip_has_non_rpm_generator TRUE)
    endif()
  endforeach()

  set(_tip_appimage_managed_cpack_vars CPACK_APPIMAGE_DESKTOP_FILE CPACK_PACKAGE_ICON CPACK_APPIMAGE_TOOL_EXECUTABLE CPACK_APPIMAGE_PATCHELF_EXECUTABLE)
  if(_tip_additional_cpack_vars_seen)
    foreach(_tip_appimage_additional_var_pair RANGE ${_tip_additional_cpack_vars_max_index})
      _tip_get_additional_cpack_pair(${_tip_appimage_additional_var_pair} _tip_appimage_additional_var_name _tip_appimage_additional_var_value)
      if(_tip_has_appimage_generator AND _tip_appimage_additional_var_name IN_LIST _tip_appimage_managed_cpack_vars)
        project_log(FATAL_ERROR "ADDITIONAL_CPACK_VARS cannot override AppImage-managed variable '${_tip_appimage_additional_var_name}'. Use the corresponding APPIMAGE_* argument instead.")
      endif()
      if(_tip_appimage_additional_var_name STREQUAL "CPACK_GENERATOR")
        foreach(_tip_appimage_additional_generator IN LISTS _tip_appimage_additional_var_value)
          string(TOUPPER "${_tip_appimage_additional_generator}" _tip_appimage_additional_generator_upper)
          if(_tip_appimage_additional_generator_upper STREQUAL "APPIMAGE" AND NOT _tip_has_appimage_generator)
            project_log(FATAL_ERROR "Select AppImage with export_cpack(GENERATORS AppImage), not ADDITIONAL_CPACK_VARS CPACK_GENERATOR. This enables AppImage prerequisite validation.")
          endif()
        endforeach()
      endif()
    endforeach()
  endif()

  set(_tip_appimage_arguments_requested FALSE)
  foreach(_tip_appimage_argument IN ITEMS APPIMAGE_DESKTOP_FILE APPIMAGE_ICON_FILE APPIMAGE_TOOL_EXECUTABLE APPIMAGE_PATCHELF_EXECUTABLE)
    if(NOT "${ARG_${_tip_appimage_argument}}" STREQUAL "")
      set(_tip_appimage_arguments_requested TRUE)
    endif()
  endforeach()
  if(_tip_appimage_arguments_requested AND NOT _tip_has_appimage_generator)
    project_log(FATAL_ERROR "APPIMAGE_* arguments require explicit opt-in with export_cpack(GENERATORS AppImage). AppImage is never a default generator.")
  endif()

  if(_tip_has_appimage_generator)
    if(CMAKE_VERSION VERSION_LESS "4.2")
      project_log(FATAL_ERROR "The AppImage CPack generator requires CMake 4.2 or newer, got CMake ${CMAKE_VERSION}.")
    endif()
    if(NOT CMAKE_HOST_SYSTEM_NAME STREQUAL "Linux")
      project_log(FATAL_ERROR "The AppImage CPack generator requires a Linux host, got ${CMAKE_HOST_SYSTEM_NAME}.")
    endif()
    if(NOT ARG_APPIMAGE_DESKTOP_FILE)
      project_log(FATAL_ERROR "GENERATORS AppImage requires APPIMAGE_DESKTOP_FILE pointing to the desktop file source that is installed by the project.")
    endif()
    if(NOT ARG_APPIMAGE_ICON_FILE)
      project_log(FATAL_ERROR "GENERATORS AppImage requires APPIMAGE_ICON_FILE pointing to the icon source that is installed by the project.")
    endif()

    _tip_resolve_appimage_metadata_file(_tip_appimage_desktop_path _tip_appimage_desktop_name APPIMAGE_DESKTOP_FILE "${ARG_APPIMAGE_DESKTOP_FILE}" "${_tip_cpack_config_source_dir}" DESKTOP)
    _tip_resolve_appimage_metadata_file(_tip_appimage_icon_path _tip_appimage_icon_name APPIMAGE_ICON_FILE "${ARG_APPIMAGE_ICON_FILE}" "${_tip_cpack_config_source_dir}" ICON)
    _tip_validate_appimage_desktop_file("${_tip_appimage_desktop_path}" "${_tip_appimage_icon_name}")

    _tip_resolve_appimage_program(_tip_appimage_tool APPIMAGE_TOOL_EXECUTABLE "${ARG_APPIMAGE_TOOL_EXECUTABLE}" appimagetool "${_tip_cpack_config_source_dir}")
    _tip_resolve_appimage_program(_tip_appimage_patchelf APPIMAGE_PATCHELF_EXECUTABLE "${ARG_APPIMAGE_PATCHELF_EXECUTABLE}" patchelf "${_tip_cpack_config_source_dir}")

    _tip_store_cpack_var(CPACK_APPIMAGE_DESKTOP_FILE "${_tip_appimage_desktop_name}")
    _tip_store_cpack_var(CPACK_PACKAGE_ICON "${_tip_appimage_icon_name}")
    _tip_store_cpack_var(CPACK_APPIMAGE_TOOL_EXECUTABLE "${_tip_appimage_tool}")
    _tip_store_cpack_var(CPACK_APPIMAGE_PATCHELF_EXECUTABLE "${_tip_appimage_patchelf}")
    project_log(VERBOSE "AppImage generation configured as one monolithic package; CPack does not split AppImages by component.")
  endif()
  set(_tip_compression_generators ${ARG_GENERATORS})
  if(NOT _tip_compression_generators AND DEFINED CPACK_GENERATOR)
    set(_tip_compression_generators ${CPACK_GENERATOR})
  endif()

  set(_tip_binary_selector_suffixes
      7Z
      BUNDLE
      CYGWIN
      DEB
      DRAGNDROP
      FREEBSD
      IFW
      NSIS
      INNOSETUP
      NUGET
      PRODUCTBUILD
      RPM
      STGZ
      TBZ2
      TGZ
      TXZ
      TZ
      WIX
      ZIP)
  set(_tip_source_selector_suffixes
      7Z
      CYGWIN
      RPM
      TBZ2
      TGZ
      TXZ
      TZ
      ZIP)
  set(_tip_binary_selector_var_names "")
  foreach(_tip_selector_suffix IN LISTS _tip_binary_selector_suffixes)
    list(APPEND _tip_binary_selector_var_names "CPACK_BINARY_${_tip_selector_suffix}")
  endforeach()
  set(_tip_source_selector_var_names "")
  foreach(_tip_selector_suffix IN LISTS _tip_source_selector_suffixes)
    list(APPEND _tip_source_selector_var_names "CPACK_SOURCE_${_tip_selector_suffix}")
  endforeach()
  set(_tip_default_binary_selector_generators "")
  if(CYGWIN)
    set(_tip_default_binary_selector_generators CYGWINBINARY)
  elseif(UNIX)
    set(_tip_default_binary_selector_generators STGZ TGZ)
    if(NOT APPLE)
      list(APPEND _tip_default_binary_selector_generators TZ)
    endif()
  else()
    set(_tip_default_binary_selector_generators NSIS)
  endif()
  set(_tip_default_source_selector_generators "")
  if(CYGWIN)
    set(_tip_default_source_selector_generators CYGWINSOURCE)
  elseif(UNIX)
    set(_tip_default_source_selector_generators TBZ2 TGZ TXZ TZ)
  else()
    set(_tip_default_source_selector_generators 7Z ZIP)
  endif()

  foreach(_tip_selector_suffix IN LISTS _tip_binary_selector_suffixes)
    set(_tip_selector_generator "${_tip_selector_suffix}")
    if(_tip_selector_suffix STREQUAL "CYGWIN")
      set(_tip_selector_generator CYGWINBINARY)
    endif()
    set(_tip_selector_var_name "CPACK_BINARY_${_tip_selector_suffix}")
    if(DEFINED ${_tip_selector_var_name})
      set("_tip_effective_${_tip_selector_var_name}" "${${_tip_selector_var_name}}")
    elseif(_tip_selector_generator IN_LIST _tip_default_binary_selector_generators)
      set("_tip_effective_${_tip_selector_var_name}" ON)
    else()
      set("_tip_effective_${_tip_selector_var_name}" OFF)
    endif()
  endforeach()
  foreach(_tip_selector_suffix IN LISTS _tip_source_selector_suffixes)
    set(_tip_selector_generator "${_tip_selector_suffix}")
    if(_tip_selector_suffix STREQUAL "CYGWIN")
      set(_tip_selector_generator CYGWINSOURCE)
    endif()
    set(_tip_selector_var_name "CPACK_SOURCE_${_tip_selector_suffix}")
    if(DEFINED ${_tip_selector_var_name})
      set("_tip_effective_${_tip_selector_var_name}" "${${_tip_selector_var_name}}")
    elseif(_tip_selector_generator IN_LIST _tip_default_source_selector_generators)
      set("_tip_effective_${_tip_selector_var_name}" ON)
    else()
      set("_tip_effective_${_tip_selector_var_name}" OFF)
    endif()
  endforeach()

  set(_tip_compression_level_overridden FALSE)
  set(_tip_archive_compression_level_overridden FALSE)
  set(_tip_debian_compression_type_overridden FALSE)
  set(_tip_debian_compression_level_overridden FALSE)

  set(_tip_effective_archive_compression_level "")
  if(DEFINED CPACK_ARCHIVE_COMPRESSION_LEVEL)
    set(_tip_effective_archive_compression_level "${CPACK_ARCHIVE_COMPRESSION_LEVEL}")
  endif()
  if(_tip_archive_compression_level_explicit)
    set(_tip_effective_archive_compression_level "${ARG_ARCHIVE_COMPRESSION_LEVEL}")
  endif()
  set(_tip_effective_debian_compression_level "")
  if(DEFINED CPACK_DEBIAN_COMPRESSION_LEVEL)
    set(_tip_effective_debian_compression_level "${CPACK_DEBIAN_COMPRESSION_LEVEL}")
  endif()
  if(_tip_debian_compression_level_explicit)
    set(_tip_effective_debian_compression_level "${ARG_DEBIAN_COMPRESSION_LEVEL}")
  endif()
  if(DEFINED CPACK_DEBIAN_COMPRESSION_TYPE)
    set(_tip_effective_debian_compression_type "${CPACK_DEBIAN_COMPRESSION_TYPE}")
  else()
    set(_tip_effective_debian_compression_type gzip)
  endif()
  if(_tip_debian_compression_type_explicit)
    set(_tip_effective_debian_compression_type "${ARG_DEBIAN_COMPRESSION_TYPE}")
  endif()

  set(_tip_source_generators "")
  if(DEFINED CPACK_SOURCE_GENERATOR)
    set(_tip_source_generators ${CPACK_SOURCE_GENERATOR})
  endif()
  if(_tip_additional_cpack_vars_seen)
    foreach(_tip_additional_cpack_var_index RANGE ${_tip_additional_cpack_vars_max_index})
      _tip_get_additional_cpack_pair(${_tip_additional_cpack_var_index} _tip_additional_cpack_var_name _tip_additional_cpack_var_value)
      if(_tip_additional_cpack_var_name STREQUAL "CPACK_GENERATOR")
        set(_tip_compression_generators ${_tip_additional_cpack_var_value})
      elseif(_tip_additional_cpack_var_name STREQUAL "CPACK_SOURCE_GENERATOR")
        set(_tip_source_generators ${_tip_additional_cpack_var_value})
      elseif(_tip_additional_cpack_var_name STREQUAL "CPACK_COMPRESSION_LEVEL")
        set(_tip_compression_level_overridden TRUE)
      elseif(_tip_additional_cpack_var_name STREQUAL "CPACK_ARCHIVE_COMPRESSION_LEVEL")
        set(_tip_archive_compression_level_overridden TRUE)
        set(_tip_effective_archive_compression_level "${_tip_additional_cpack_var_value}")
      elseif(_tip_additional_cpack_var_name STREQUAL "CPACK_DEBIAN_COMPRESSION_TYPE")
        set(_tip_debian_compression_type_overridden TRUE)
        set(_tip_effective_debian_compression_type "${_tip_additional_cpack_var_value}")
      elseif(_tip_additional_cpack_var_name STREQUAL "CPACK_DEBIAN_COMPRESSION_LEVEL")
        set(_tip_debian_compression_level_overridden TRUE)
        set(_tip_effective_debian_compression_level "${_tip_additional_cpack_var_value}")
      elseif(_tip_additional_cpack_var_name IN_LIST _tip_binary_selector_var_names OR _tip_additional_cpack_var_name IN_LIST _tip_source_selector_var_names)
        set("_tip_effective_${_tip_additional_cpack_var_name}" "${_tip_additional_cpack_var_value}")
      endif()
    endforeach()
  endif()
  if(NOT _tip_compression_generators)
    set(_tip_compression_generators "")
    foreach(_tip_selector_suffix IN LISTS _tip_binary_selector_suffixes)
      set(_tip_selector_generator "${_tip_selector_suffix}")
      if(_tip_selector_suffix STREQUAL "CYGWIN")
        set(_tip_selector_generator CYGWINBINARY)
      endif()
      set(_tip_selector_var_name "CPACK_BINARY_${_tip_selector_suffix}")
      if(_tip_effective_${_tip_selector_var_name})
        list(APPEND _tip_compression_generators "${_tip_selector_generator}")
      endif()
    endforeach()
  endif()
  if(NOT _tip_source_generators)
    set(_tip_source_generators "")
    foreach(_tip_selector_suffix IN LISTS _tip_source_selector_suffixes)
      set(_tip_selector_generator "${_tip_selector_suffix}")
      if(_tip_selector_suffix STREQUAL "CYGWIN")
        set(_tip_selector_generator CYGWINSOURCE)
      endif()
      set(_tip_selector_var_name "CPACK_SOURCE_${_tip_selector_suffix}")
      if(_tip_effective_${_tip_selector_var_name})
        list(APPEND _tip_source_generators "${_tip_selector_generator}")
      endif()
    endforeach()
  endif()
  _tip_cpack_option_value_is_set(_tip_effective_archive_compression_level_set "${_tip_effective_archive_compression_level}")
  _tip_cpack_option_value_is_set(_tip_effective_debian_compression_level_set "${_tip_effective_debian_compression_level}")
  set(_tip_compression_generators_upper "")
  set(_tip_has_effective_binary_deb_generator FALSE)
  foreach(_tip_compression_generator IN LISTS _tip_compression_generators)
    string(TOUPPER "${_tip_compression_generator}" _tip_compression_generator_upper)
    list(APPEND _tip_compression_generators_upper "${_tip_compression_generator_upper}")
    if(_tip_compression_generator_upper STREQUAL "DEB")
      set(_tip_has_effective_binary_deb_generator TRUE)
    endif()
  endforeach()
  set(_tip_source_generators_upper "")
  set(_tip_has_effective_deb_generator ${_tip_has_effective_binary_deb_generator})
  foreach(_tip_source_generator IN LISTS _tip_source_generators)
    string(TOUPPER "${_tip_source_generator}" _tip_source_generator_upper)
    list(APPEND _tip_source_generators_upper "${_tip_source_generator_upper}")
    if(_tip_source_generator_upper STREQUAL "DEB")
      set(_tip_has_effective_deb_generator TRUE)
    endif()
  endforeach()

  set(_tip_archive_generators
      7Z
      7Z_BZ2
      7Z_DEFLATE
      7Z_LZMA
      7Z_LZMA2
      7Z_PPMD
      7Z_STORE
      7Z_ZSTD
      TAR
      TBZ2
      TGZ
      TXZ
      TZ
      TZST
      STGZ
      ZIP
      ZIP_BZ2
      ZIP_DEFLATE
      ZIP_LZMA
      ZIP_LZMA2
      ZIP_STORE
      ZIP_ZSTD
      CYGWINBINARY
      CYGWINSOURCE
      FREEBSD)
  set(_tip_archive_zstd_generators 7Z_ZSTD TZST)
  set(_tip_archive_neutral_generators TAR TZ)
  set(_tip_has_binary_archive_generator FALSE)
  foreach(_tip_generator_upper IN LISTS _tip_compression_generators_upper)
    if(_tip_generator_upper IN_LIST _tip_archive_generators)
      set(_tip_has_binary_archive_generator TRUE)
    endif()
  endforeach()

  set(_tip_has_effective_archive_generator FALSE)
  set(_tip_archive_max_compression_level 19)
  set(_tip_all_generators_upper ${_tip_compression_generators_upper} ${_tip_source_generators_upper})
  foreach(_tip_generator_upper IN LISTS _tip_all_generators_upper)
    if(_tip_generator_upper IN_LIST _tip_archive_generators)
      set(_tip_has_effective_archive_generator TRUE)
      if(NOT _tip_generator_upper IN_LIST _tip_archive_zstd_generators AND NOT _tip_generator_upper IN_LIST _tip_archive_neutral_generators)
        set(_tip_archive_max_compression_level 9)
      endif()
    endif()
  endforeach()

  if(_tip_compression_level_explicit
     OR _tip_archive_compression_level_explicit
     OR _tip_debian_compression_level_explicit)
    if(CMAKE_VERSION VERSION_LESS "4.3")
      project_log(FATAL_ERROR "Compression level controls require CMake 4.3 or newer (running ${CMAKE_VERSION})")
    endif()
  endif()

  if(_tip_debian_compression_type_explicit AND NOT _tip_debian_compression_type_overridden)
    if(NOT _tip_has_effective_deb_generator)
      project_log(FATAL_ERROR "DEBIAN_COMPRESSION_TYPE requires the DEB generator")
    endif()
    string(TOLOWER "${ARG_DEBIAN_COMPRESSION_TYPE}" ARG_DEBIAN_COMPRESSION_TYPE)
    set(_tip_debian_compression_types gzip bzip2 xz lzma zstd)
    if(NOT ARG_DEBIAN_COMPRESSION_TYPE IN_LIST _tip_debian_compression_types)
      project_log(FATAL_ERROR "Unsupported DEBIAN_COMPRESSION_TYPE '${ARG_DEBIAN_COMPRESSION_TYPE}'. Supported values: ${_tip_debian_compression_types}")
    endif()
  endif()

  string(TOLOWER "${_tip_effective_debian_compression_type}" _tip_effective_debian_compression_type)
  if(_tip_effective_debian_compression_type STREQUAL "zstd")
    set(_tip_debian_max_compression_level 19)
  else()
    set(_tip_debian_max_compression_level 9)
  endif()

  if(_tip_archive_compression_level_explicit AND NOT _tip_archive_compression_level_overridden)
    if(NOT _tip_has_binary_archive_generator)
      project_log(FATAL_ERROR "ARCHIVE_COMPRESSION_LEVEL requires an archive generator")
    endif()
    _tip_validate_cpack_compression_level(ARCHIVE_COMPRESSION_LEVEL "${ARG_ARCHIVE_COMPRESSION_LEVEL}" "${_tip_archive_max_compression_level}")
  endif()

  if(_tip_debian_compression_level_explicit AND NOT _tip_debian_compression_level_overridden)
    if(NOT _tip_has_effective_deb_generator)
      project_log(FATAL_ERROR "DEBIAN_COMPRESSION_LEVEL requires the DEB generator")
    endif()
    _tip_validate_cpack_compression_level(DEBIAN_COMPRESSION_LEVEL "${ARG_DEBIAN_COMPRESSION_LEVEL}" "${_tip_debian_max_compression_level}")
  endif()

  if(_tip_compression_level_explicit AND NOT _tip_compression_level_overridden)
    set(_tip_generic_max_compression_level 19)
    if(_tip_has_effective_archive_generator
       AND NOT _tip_effective_archive_compression_level_set
       AND _tip_archive_max_compression_level EQUAL 9)
      set(_tip_generic_max_compression_level 9)
    endif()
    if(_tip_has_effective_deb_generator
       AND NOT _tip_effective_debian_compression_level_set
       AND _tip_debian_max_compression_level EQUAL 9)
      set(_tip_generic_max_compression_level 9)
    endif()
    _tip_validate_cpack_compression_level(COMPRESSION_LEVEL "${ARG_COMPRESSION_LEVEL}" "${_tip_generic_max_compression_level}")
  endif()

  if(_tip_signing_key_for_validation AND ARG_SIGNING_METHOD STREQUAL "embedded")
    if(NOT _tip_has_rpm_generator OR _tip_has_non_rpm_generator)
      project_log(FATAL_ERROR "SIGNING_METHOD 'embedded' only supports RPM generators. Use SIGNING_METHOD 'both' for mixed RPM and detached signatures.")
    endif()
  endif()

  if(_tip_archive_uid_explicit AND NOT _tip_archive_uid_overridden)
    _tip_store_cpack_var(CPACK_ARCHIVE_UID "${ARG_ARCHIVE_UID}")
  endif()
  if(_tip_archive_gid_explicit AND NOT _tip_archive_gid_overridden)
    _tip_store_cpack_var(CPACK_ARCHIVE_GID "${ARG_ARCHIVE_GID}")
  endif()

  # Configure basic CPack variables using GLOBAL properties
  _tip_store_cpack_var(CPACK_PACKAGE_NAME "${ARG_PACKAGE_NAME}")
  _tip_store_cpack_var(CPACK_PACKAGE_VERSION "${ARG_PACKAGE_VERSION}")
  _tip_store_cpack_var(CPACK_PACKAGE_VENDOR "${ARG_PACKAGE_VENDOR}")
  _tip_store_cpack_var(CPACK_PACKAGE_CONTACT "${ARG_PACKAGE_CONTACT}")
  _tip_store_cpack_var(CPACK_PACKAGE_DESCRIPTION_SUMMARY "${ARG_PACKAGE_DESCRIPTION}")

  if(DEFINED ARG_PACKAGE_HOMEPAGE_URL)
    _tip_store_cpack_var(CPACK_PACKAGE_HOMEPAGE_URL "${ARG_PACKAGE_HOMEPAGE_URL}")
  endif()

  if(ARG_LICENSE_FILE)
    if(WIN32 AND "WIX" IN_LIST ARG_GENERATORS)
      get_filename_component(_tip_license_extension "${ARG_LICENSE_FILE}" EXT)
      string(TOLOWER "${_tip_license_extension}" _tip_license_extension)
      if(NOT _tip_license_extension STREQUAL ".txt" AND NOT _tip_license_extension STREQUAL ".rtf")
        string(MAKE_C_IDENTIFIER "${ARG_PACKAGE_NAME}" _tip_package_license_id)
        set(_tip_wix_license_file "${CMAKE_CURRENT_BINARY_DIR}/${_tip_package_license_id}-wix-license.txt")
        configure_file("${ARG_LICENSE_FILE}" "${_tip_wix_license_file}" COPYONLY)
        set(ARG_LICENSE_FILE "${_tip_wix_license_file}")
        project_log(VERBOSE "Staged LICENSE_FILE for WiX using supported .txt extension: ${ARG_LICENSE_FILE}")
      endif()
    endif()
    _tip_store_cpack_var(CPACK_RESOURCE_FILE_LICENSE "${ARG_LICENSE_FILE}")
  endif()

  # Parse version components
  string(REPLACE "." ";" version_list "${ARG_PACKAGE_VERSION}")
  list(LENGTH version_list version_length)
  if(version_length GREATER_EQUAL 1)
    list(GET version_list 0 version_major)
    _tip_store_cpack_var(CPACK_PACKAGE_VERSION_MAJOR "${version_major}")
  endif()
  if(version_length GREATER_EQUAL 2)
    list(GET version_list 1 version_minor)
    _tip_store_cpack_var(CPACK_PACKAGE_VERSION_MINOR "${version_minor}")
  endif()
  if(version_length GREATER_EQUAL 3)
    list(GET version_list 2 version_patch)
    _tip_store_cpack_var(CPACK_PACKAGE_VERSION_PATCH "${version_patch}")
  endif()

  # Handle CONTAINER pseudo-generator
  if("CONTAINER" IN_LIST ARG_GENERATORS)
    # Check platform compatibility (warning only - user might have Docker Desktop)
    if(NOT CMAKE_SYSTEM_NAME STREQUAL "Linux")
      project_log(WARNING "Container generation uses Linux-specific tools (ldd). May not work fully on ${CMAKE_SYSTEM_NAME}")
    endif()

    # Replace CONTAINER with External in the generators list
    list(REMOVE_ITEM ARG_GENERATORS "CONTAINER")
    list(APPEND ARG_GENERATORS "External")

    # Configure External generator for container building
    _tip_find_export_cpack_resource_file("external_container_package.cmake" _tip_external_container_package_script)
    _tip_store_cpack_var(CPACK_EXTERNAL_PACKAGE_SCRIPT "${_tip_external_container_package_script}")
    _tip_store_cpack_var(CPACK_EXTERNAL_ENABLE_STAGING ON)
    _tip_store_cpack_var(CPACK_EXTERNAL_USER_ENABLE_MINIMAL_CONTAINER ON)

    # Set container name (default to lowercase package name)
    if(ARG_CONTAINER_NAME)
      set(container_name "${ARG_CONTAINER_NAME}")
    else()
      string(TOLOWER "${ARG_PACKAGE_NAME}" container_name)
    endif()
    if(NOT container_name MATCHES "^[a-z0-9]+([._:-]?[a-z0-9]+)*(/[a-z0-9]+([._-]?[a-z0-9]+)*)*$")
      project_log(FATAL_ERROR "CONTAINER_NAME must be a lowercase container image name without whitespace, got: ${container_name}")
    endif()
    string(FIND "${container_name}" ":" _tip_container_name_colon_index)
    if(NOT _tip_container_name_colon_index EQUAL -1)
      string(FIND "${container_name}" "/" _tip_container_name_slash_index)
      if(_tip_container_name_slash_index EQUAL -1 OR _tip_container_name_colon_index GREATER _tip_container_name_slash_index)
        project_log(FATAL_ERROR "CONTAINER_NAME must not include a tag. Use CONTAINER_TAG instead: ${container_name}")
      endif()
    endif()
    _tip_store_cpack_var(CPACK_EXTERNAL_USER_CONTAINER_NAME "${container_name}")

    # Set container tag (default to package version)
    if(ARG_CONTAINER_TAG)
      set(container_tag "${ARG_CONTAINER_TAG}")
    else()
      set(container_tag "${ARG_PACKAGE_VERSION}")
    endif()
    string(LENGTH "${container_tag}" container_tag_length)
    if(container_tag_length GREATER 128 OR NOT container_tag MATCHES "^[A-Za-z0-9_][A-Za-z0-9_.-]*$")
      project_log(FATAL_ERROR "CONTAINER_TAG must match Docker/Podman tag syntax, got: ${container_tag}")
    endif()
    _tip_store_cpack_var(CPACK_EXTERNAL_USER_CONTAINER_TAG "${container_tag}")

    if(ARG_CONTAINER_RUNTIME)
      set(container_runtime "${ARG_CONTAINER_RUNTIME}")
    else()
      set(container_runtime "podman")
    endif()
    if(NOT container_runtime STREQUAL "podman" AND NOT container_runtime STREQUAL "docker")
      project_log(FATAL_ERROR "CONTAINER_RUNTIME must be either 'podman' or 'docker', got: ${container_runtime}")
    endif()
    _tip_store_cpack_var(CPACK_EXTERNAL_USER_CONTAINER_RUNTIME "${container_runtime}")

    if(ARG_CONTAINER_ENTRYPOINT)
      _tip_store_cpack_var(CPACK_EXTERNAL_USER_CONTAINER_ENTRYPOINT "${ARG_CONTAINER_ENTRYPOINT}")
    endif()

    if(ARG_CONTAINER_ARCHIVE_FORMAT)
      set(container_archive_format "${ARG_CONTAINER_ARCHIVE_FORMAT}")
    elseif(container_runtime STREQUAL "podman")
      set(container_archive_format "oci-archive")
    else()
      set(container_archive_format "docker-archive")
    endif()
    if(NOT container_archive_format STREQUAL "oci-archive" AND NOT container_archive_format STREQUAL "docker-archive")
      project_log(FATAL_ERROR "CONTAINER_ARCHIVE_FORMAT must be 'oci-archive' or 'docker-archive', got: ${container_archive_format}")
    endif()
    if(container_runtime STREQUAL "docker" AND NOT container_archive_format STREQUAL "docker-archive")
      project_log(FATAL_ERROR "Docker runtime only supports CONTAINER_ARCHIVE_FORMAT docker-archive")
    endif()
    _tip_store_cpack_var(CPACK_EXTERNAL_USER_CONTAINER_ARCHIVE_FORMAT "${container_archive_format}")

    if(ARG_CONTAINER_COMPONENTS)
      set(container_components ${ARG_CONTAINER_COMPONENTS})
    else()
      set(container_components ${ARG_DEFAULT_COMPONENTS})
    endif()
    if(NOT container_components)
      project_log(FATAL_ERROR "CONTAINER_COMPONENTS resolved to an empty list. Set CONTAINER_COMPONENTS or DEFAULT_COMPONENTS explicitly.")
    endif()
    foreach(container_component IN LISTS container_components)
      if(NOT container_component IN_LIST ARG_COMPONENTS)
        project_log(FATAL_ERROR "CONTAINER_COMPONENTS contains unknown component '${container_component}'. Known components: ${ARG_COMPONENTS}")
      endif()
    endforeach()
    _tip_store_cpack_var(CPACK_EXTERNAL_USER_CONTAINER_COMPONENTS "${container_components}")

    if(ARG_CONTAINER_ROOTFS_OVERLAYS)
      set(container_rootfs_overlays "")
      foreach(container_rootfs_overlay IN LISTS ARG_CONTAINER_ROOTFS_OVERLAYS)
        cmake_path(
          ABSOLUTE_PATH
          container_rootfs_overlay
          BASE_DIRECTORY
          "${_tip_cpack_config_source_dir}"
          NORMALIZE
          OUTPUT_VARIABLE
          container_rootfs_overlay_abs)
        list(APPEND container_rootfs_overlays "${container_rootfs_overlay_abs}")
      endforeach()
      _tip_store_cpack_var(CPACK_EXTERNAL_USER_CONTAINER_ROOTFS_OVERLAYS "${container_rootfs_overlays}")
    endif()

    project_log(VERBOSE "Container generation configured: ${container_name}:${container_tag} using ${container_runtime}; components: ${container_components}")
  endif()

  # Set generators
  if(ARG_GENERATORS)
    string(REPLACE ";" ";" generators_str "${ARG_GENERATORS}")
    _tip_store_cpack_var(CPACK_GENERATOR "${generators_str}")
  endif()

  # Configure components
  if(ARG_COMPONENTS)
    _tip_store_cpack_var(CPACK_COMPONENTS_ALL "${ARG_COMPONENTS}")

    # Enable component installation if more than one component, explicit components were requested, or explicitly requested.
    list(LENGTH ARG_COMPONENTS component_count)
    if(component_count GREATER 1
       OR ARG_ENABLE_COMPONENT_INSTALL
       OR _tip_components_explicit)
      _tip_store_cpack_var(CPACK_ARCHIVE_COMPONENT_INSTALL ON)
      _tip_store_cpack_var(CPACK_DEB_COMPONENT_INSTALL ON)
      _tip_store_cpack_var(CPACK_RPM_COMPONENT_INSTALL ON)
      if("WIX" IN_LIST ARG_GENERATORS)
        _tip_store_cpack_var(CPACK_WIX_COMPONENT_INSTALL ON)
      endif()
    endif()

    # Mark non-default components as unselected by default for installers that honor CPack component metadata.
    if(ARG_DEFAULT_COMPONENTS)
      foreach(component ${ARG_COMPONENTS})
        string(TOUPPER ${component} component_upper)
        if(component IN_LIST ARG_DEFAULT_COMPONENTS)
          _tip_store_cpack_var(CPACK_COMPONENT_${component_upper}_DISABLED FALSE)
        else()
          _tip_store_cpack_var(CPACK_COMPONENT_${component_upper}_DISABLED TRUE)
        endif()
      endforeach()
    endif()

    # Configure component grouping (auto-detect logical groups from component naming)
    _should_auto_enable_component_groups("${ARG_COMPONENTS}")
    _tip_component_list_has_cpack_dependencies(_tip_has_export_component_dependencies ${ARG_COMPONENTS})
    if(ARG_COMPONENT_GROUPS
       OR _ENABLE_GROUPS
       OR _tip_has_export_component_dependencies)
      if(ARG_COMPONENT_GROUPS OR _ENABLE_GROUPS)
        _tip_store_cpack_var(CPACK_COMPONENTS_GROUPING "ONE_PER_GROUP")
      endif()

      # Auto-detect logical groups from component naming patterns
      _configure_logical_component_groups("${ARG_COMPONENTS}")
    endif()

    # Set component descriptions.
    get_property(_tip_detected_components GLOBAL PROPERTY "_TIP_DETECTED_COMPONENTS")
    foreach(component ${ARG_COMPONENTS})
      string(TOUPPER ${component} component_upper)

      if(component MATCHES "^(.+)_Development$")
        # Legacy split SDK component pattern.
        set(group_name "${CMAKE_MATCH_1}")
        _tip_store_cpack_var(CPACK_COMPONENT_${component_upper}_DESCRIPTION "${group_name} headers, static libraries, and development files")
        _tip_store_cpack_var(CPACK_COMPONENT_${component_upper}_DISPLAY_NAME "${group_name} Development")
      elseif("${component}_Development" IN_LIST ARG_COMPONENTS)
        # Legacy split SDK runtime component.
        _tip_store_cpack_var(CPACK_COMPONENT_${component_upper}_DESCRIPTION "${component} runtime libraries and executables")
        _tip_store_cpack_var(CPACK_COMPONENT_${component_upper}_DISPLAY_NAME "${component} Runtime")
      elseif(component STREQUAL "Runtime")
        _tip_store_cpack_var(CPACK_COMPONENT_${component_upper}_DESCRIPTION "Runtime libraries and executables")
        _tip_store_cpack_var(CPACK_COMPONENT_${component_upper}_DISPLAY_NAME "Runtime Files")
      elseif(component STREQUAL "Development")
        _tip_store_cpack_var(CPACK_COMPONENT_${component_upper}_DESCRIPTION "Headers, static libraries, and development files")
        _tip_store_cpack_var(CPACK_COMPONENT_${component_upper}_DISPLAY_NAME "Development Files")
      elseif(component STREQUAL "Tools")
        _tip_store_cpack_var(CPACK_COMPONENT_${component_upper}_DESCRIPTION "Command-line tools and utilities")
        _tip_store_cpack_var(CPACK_COMPONENT_${component_upper}_DISPLAY_NAME "Tools")
      elseif(component STREQUAL "Documentation")
        _tip_store_cpack_var(CPACK_COMPONENT_${component_upper}_DESCRIPTION "Documentation and examples")
        _tip_store_cpack_var(CPACK_COMPONENT_${component_upper}_DISPLAY_NAME "Documentation")
      elseif(component IN_LIST _tip_detected_components)
        _tip_store_cpack_var(CPACK_COMPONENT_${component_upper}_DESCRIPTION "${component} runtime libraries and executables")
        _tip_store_cpack_var(CPACK_COMPONENT_${component_upper}_DISPLAY_NAME "${component} Runtime")
      else()
        _tip_store_cpack_var(CPACK_COMPONENT_${component_upper}_DESCRIPTION "${component} component")
        _tip_store_cpack_var(CPACK_COMPONENT_${component_upper}_DISPLAY_NAME "${component}")
      endif()
    endforeach()
  endif()

  # Platform-specific configurations
  if(WIN32 AND "WIX" IN_LIST ARG_GENERATORS)
    # Generate a unique GUID for upgrades
    string(
      UUID
      CPACK_WIX_UPGRADE_GUID
      NAMESPACE
      "6BA7B810-9DAD-11D1-80B4-00C04FD430C8"
      NAME
      "${ARG_PACKAGE_NAME}"
      TYPE
      SHA1)
    _tip_store_cpack_var(CPACK_WIX_UPGRADE_GUID "${CPACK_WIX_UPGRADE_GUID}")
    _tip_store_cpack_var(CPACK_WIX_UNINSTALL ON)
  endif()

  if(UNIX AND NOT APPLE)
    _tip_detect_package_architecture("${CMAKE_SYSTEM_PROCESSOR}" _TIP_CANONICAL_ARCH _TIP_DEBIAN_PACKAGE_ARCHITECTURE _TIP_RPM_PACKAGE_ARCHITECTURE _TIP_ARCH_RECOGNIZED)

    # Debian-specific settings
    _tip_store_cpack_var(CPACK_DEBIAN_FILE_NAME "DEB-DEFAULT")
    _tip_store_cpack_var(CPACK_DEBIAN_PACKAGE_MAINTAINER "${ARG_PACKAGE_CONTACT}")

    if(_TIP_ARCH_RECOGNIZED)
      _tip_store_cpack_var(CPACK_DEBIAN_PACKAGE_ARCHITECTURE "${_TIP_DEBIAN_PACKAGE_ARCHITECTURE}")
    else()
      # Try dpkg if available for better detection
      find_program(DPKG_CMD dpkg)
      if(DPKG_CMD)
        execute_process(
          COMMAND ${DPKG_CMD} --print-architecture
          OUTPUT_VARIABLE _dpkg_arch
          OUTPUT_STRIP_TRAILING_WHITESPACE)
        _tip_store_cpack_var(CPACK_DEBIAN_PACKAGE_ARCHITECTURE "${_dpkg_arch}")
      else()
        _tip_store_cpack_var(CPACK_DEBIAN_PACKAGE_ARCHITECTURE "${CMAKE_SYSTEM_PROCESSOR}")
      endif()
    endif()

    # Set other Debian defaults
    _tip_store_cpack_var(CPACK_DEBIAN_PACKAGE_SECTION "devel")
    _tip_store_cpack_var(CPACK_DEBIAN_PACKAGE_PRIORITY "optional")

    # RPM-specific settings
    _tip_store_cpack_var(CPACK_RPM_FILE_NAME "RPM-DEFAULT")
    _tip_store_cpack_var(CPACK_RPM_PACKAGE_LICENSE "Unknown")
    if(ARG_PACKAGE_LICENSE)
      _tip_store_cpack_var(CPACK_RPM_PACKAGE_LICENSE "${ARG_PACKAGE_LICENSE}")
    elseif(ARG_LICENSE_FILE)
      project_log(VERBOSE "PACKAGE_LICENSE not set; RPM License metadata will remain 'Unknown' while LICENSE_FILE is used as CPack's license resource")
    endif()

    _tip_store_cpack_var(CPACK_RPM_PACKAGE_ARCHITECTURE "${_TIP_RPM_PACKAGE_ARCHITECTURE}")

    # Set other RPM defaults
    _tip_store_cpack_var(CPACK_RPM_PACKAGE_GROUP "Development/Libraries")
    _tip_store_cpack_var(CPACK_RPM_PACKAGE_RELEASE "1")
  endif()

  if(_tip_compression_level_explicit)
    _tip_store_cpack_var(CPACK_COMPRESSION_LEVEL "${ARG_COMPRESSION_LEVEL}")
  endif()
  if(_tip_archive_compression_level_explicit)
    _tip_store_cpack_var(CPACK_ARCHIVE_COMPRESSION_LEVEL "${ARG_ARCHIVE_COMPRESSION_LEVEL}")
  endif()
  if(_tip_debian_compression_type_explicit)
    _tip_store_cpack_var(CPACK_DEBIAN_COMPRESSION_TYPE "${ARG_DEBIAN_COMPRESSION_TYPE}")
  endif()
  if(_tip_debian_compression_level_explicit)
    _tip_store_cpack_var(CPACK_DEBIAN_COMPRESSION_LEVEL "${ARG_DEBIAN_COMPRESSION_LEVEL}")
  endif()

  # Set additional variables if provided
  if(_tip_additional_cpack_vars_seen)
    foreach(_tip_additional_cpack_var_index RANGE ${_tip_additional_cpack_vars_max_index})
      _tip_get_additional_cpack_pair(${_tip_additional_cpack_var_index} _tip_additional_cpack_var_name _tip_additional_cpack_var_value)
      _tip_store_cpack_var("${_tip_additional_cpack_var_name}" "${_tip_additional_cpack_var_value}")
      _tip_mark_user_cpack_var("${_tip_additional_cpack_var_name}")
    endforeach()
  endif()

  if(ARG_COMPONENTS)
    _tip_configure_native_component_dependencies("${ARG_COMPONENTS}" "${ARG_PACKAGE_NAME}" "${_tip_has_deb_generator}" "${_tip_has_rpm_generator}")
  endif()

  if(_tip_has_rpm_generator)
    set(_tip_rpm_excluded_dirs "")
    foreach(relative_dir "" "${CMAKE_INSTALL_BINDIR}" "${CMAKE_INSTALL_INCLUDEDIR}" "${CMAKE_INSTALL_LIBDIR}" "${CMAKE_INSTALL_DATADIR}")
      if(relative_dir)
        cmake_path(APPEND CMAKE_INSTALL_PREFIX "${relative_dir}" OUTPUT_VARIABLE absolute_dir)
      else()
        set(absolute_dir "${CMAKE_INSTALL_PREFIX}")
      endif()
      list(APPEND _tip_rpm_excluded_dirs "${absolute_dir}")
    endforeach()

    foreach(config_parent_relative_dir "${CMAKE_INSTALL_DATADIR}/cmake" "${CMAKE_INSTALL_LIBDIR}/cmake" "lib/cmake" "lib64/cmake")
      cmake_path(APPEND CMAKE_INSTALL_PREFIX "${config_parent_relative_dir}" OUTPUT_VARIABLE absolute_dir)
      list(APPEND _tip_rpm_excluded_dirs "${absolute_dir}")
    endforeach()

    _tip_append_cpack_list_var_unique(CPACK_RPM_EXCLUDE_FROM_AUTO_FILELIST_ADDITION ${_tip_rpm_excluded_dirs})
  endif()

  # Configure GPG signing if requested (must be before variable application)
  set(_tip_gpg_requires_rpmsign FALSE)
  if(ARG_SIGNING_METHOD STREQUAL "embedded")
    set(_tip_gpg_requires_rpmsign TRUE)
  elseif(ARG_SIGNING_METHOD STREQUAL "both" AND _tip_has_rpm_generator)
    set(_tip_gpg_requires_rpmsign TRUE)
  endif()

  set(_tip_effective_signing_key "${ARG_GPG_SIGNING_KEY}")
  if("${_tip_effective_signing_key}" STREQUAL "" AND DEFINED ENV{GPG_SIGNING_KEY})
    set(_tip_effective_signing_key "$ENV{GPG_SIGNING_KEY}")
  endif()

  if(_tip_checksums_explicit)
    set(_tip_checksum_algorithms ${_tip_explicit_checksum_algorithms})
  elseif(_tip_legacy_checksums_explicit)
    if(ARG_GENERATE_CHECKSUMS)
      set(_tip_checksum_algorithms SHA256 SHA512)
    else()
      set(_tip_checksum_algorithms "")
    endif()
  elseif(NOT "${_tip_effective_signing_key}" STREQUAL "")
    set(_tip_checksum_algorithms SHA256 SHA512)
  else()
    set(_tip_checksum_algorithms "")
  endif()

  set(_tip_post_build_checksum_algorithms ${_tip_checksum_algorithms})
  if(CMAKE_VERSION VERSION_GREATER_EQUAL "4.2")
    if(_tip_checksum_algorithms)
      _tip_store_cpack_var(CPACK_PACKAGE_CHECKSUM "${_tip_checksum_algorithms}")
    endif()
    set(_tip_post_build_checksum_algorithms "")
  endif()

  set(_tip_gpg_signing_options "")
  if(_tip_gpg_requires_rpmsign)
    list(APPEND _tip_gpg_signing_options REQUIRE_RPMSIGN)
  endif()
  _configure_gpg_signing(
    SIGNING_KEY
    "${ARG_GPG_SIGNING_KEY}"
    PASSPHRASE_FILE
    "${ARG_GPG_PASSPHRASE_FILE}"
    SIGNING_METHOD
    "${ARG_SIGNING_METHOD}"
    KEYSERVER
    "${ARG_GPG_KEYSERVER}"
    PACKAGE_NAME
    "${ARG_PACKAGE_NAME}"
    PACKAGE_VERSION
    "${ARG_PACKAGE_VERSION}"
    PACKAGE_CONTACT
    "${ARG_PACKAGE_CONTACT}"
    CHECKSUMS
    ${_tip_post_build_checksum_algorithms}
    ${_tip_gpg_signing_options})

  # Set all CPack variables from GLOBAL properties just before including CPack This avoids cache persistence between CMake runs
  get_property(all_cpack_vars GLOBAL PROPERTY "_TIP_CPACK_ALL_VARS")
  foreach(var_name ${all_cpack_vars})
    get_property(var_value GLOBAL PROPERTY "_TIP_CPACK_VAR_${var_name}")
    set(${var_name} "${var_value}")
  endforeach()

  # Ensure packaging never attempts to write to real system prefixes during CPack's internal install step. Use DESTDIR staging on UNIX-like systems so that install() destinations (e.g., lib, bin,
  # include) are rooted inside CPack's staging directory instead of absolute paths like /lib.
  if(UNIX)
    if(NOT DEFINED CPACK_SET_DESTDIR)
      set(CPACK_SET_DESTDIR ON)
    endif()
    # Keep a simple, portable layout inside the archive (lib/, bin/, include/ ...) rather than embedding /usr or other absolute prefixes.
    if(NOT DEFINED CPACK_PACKAGING_INSTALL_PREFIX)
      set(CPACK_PACKAGING_INSTALL_PREFIX "/")
    endif()
    # Avoid RPM "relocatable" warning when using DESTDIR staging. Relocatable RPMs and CPACK_SET_DESTDIR are incompatible. Users that need relocatable RPMs should explicitly set: -
    # CPACK_SET_DESTDIR=OFF - CPACK_RPM_PACKAGE_RELOCATABLE=ON - CPACK_RPM_RELOCATION_PATHS="/usr" (or desired prefix)
    if(NOT DEFINED CPACK_RPM_PACKAGE_RELOCATABLE)
      set(CPACK_RPM_PACKAGE_RELOCATABLE OFF)
    endif()
    if(NOT DEFINED CPACK_PACKAGE_RELOCATABLE)
      set(CPACK_PACKAGE_RELOCATABLE OFF)
    endif()
  endif()

  # Log configuration for debugging
  project_log(STATUS "CPack configured for package: ${ARG_PACKAGE_NAME} v${ARG_PACKAGE_VERSION}")
  if(ARG_GENERATORS)
    project_log(STATUS "CPack generators: ${ARG_GENERATORS}")
  endif()
  if(ARG_COMPONENTS)
    project_log(STATUS "CPack components: ${ARG_COMPONENTS}")
  endif()

  # Native packages are opt-in. Warn early if the selected backend cannot run
  # here, while still allowing generation of metadata for a packaging host.
  foreach(_tip_generator IN LISTS CPACK_GENERATOR)
    string(TOUPPER "${_tip_generator}" _tip_generator_upper)
    set(_tip_required_programs "")
    set(_tip_program_hints "")
    if(_tip_generator_upper STREQUAL "RPM")
      set(_tip_required_programs rpmbuild)
    elseif(_tip_generator_upper STREQUAL "WIX")
      if(CPACK_WIX_VERSION VERSION_GREATER_EQUAL "4")
        set(_tip_required_programs wix)
      else()
        set(_tip_required_programs candle light)
      endif()
      if(DEFINED ENV{WIX})
        list(APPEND _tip_program_hints "$ENV{WIX}" "$ENV{WIX}/bin")
      endif()
    elseif(_tip_generator_upper STREQUAL "DRAGNDROP")
      set(_tip_required_programs hdiutil)
    elseif(_tip_generator_upper STREQUAL "DEB")
      get_cmake_property(_tip_config_variables VARIABLES)
      foreach(_tip_config_variable IN LISTS _tip_config_variables)
        if(_tip_config_variable MATCHES "^CPACK_DEBIAN_(.*_)?PACKAGE_SHLIBDEPS$" AND ${_tip_config_variable})
          set(_tip_required_programs dpkg-shlibdeps)
        endif()
      endforeach()
    endif()

    foreach(_tip_program IN LISTS _tip_required_programs)
      unset(_tip_program_path)
      find_program(
        _tip_program_path
        NAMES "${_tip_program}"
        HINTS ${_tip_program_hints} NO_CACHE)
      if(NOT _tip_program_path)
        project_log(WARNING "CPack generator ${_tip_generator} requires '${_tip_program}' on the packaging host; it was not found. Install it before running cpack.")
      endif()
    endforeach()
  endforeach()

  # CPack emits a second CMake program. Escape metadata for that serialization.
  set(CPACK_VERBATIM_VARIABLES TRUE)
  include(CPack)

endfunction(_execute_deferred_cpack_config)

# Note: Component registration is now handled directly in target_install_package.cmake. The _TIP_DETECTED_COMPONENTS global property is populated by finalize_package() and consumed by export_cpack().
# for auto-detection of components.

# ~~~
# Internal function to configure GPG signing for packages
# ~~~
function(_configure_gpg_signing)
  set(options REQUIRE_RPMSIGN)
  set(oneValueArgs
      SIGNING_KEY
      PASSPHRASE_FILE
      SIGNING_METHOD
      KEYSERVER
      PACKAGE_NAME
      PACKAGE_VERSION
      PACKAGE_CONTACT)
  set(multiValueArgs CHECKSUMS)
  # Empty values are unset before CMP0174, so use a separate parse namespace
  # before assigning every ARG_* variable consumed here and by the signing template.
  # The private policy scope keeps empty forwarded values without an author warning or leaking the policy to callers.
  cmake_policy(PUSH)
  if(POLICY CMP0174)
    cmake_policy(SET CMP0174 NEW)
  endif()
  cmake_parse_arguments(PARSE_ARGV 0 _tip_signing_arg "${options}" "${oneValueArgs}" "${multiValueArgs}")
  cmake_policy(POP)
  foreach(_tip_signing_keyword IN LISTS options oneValueArgs multiValueArgs)
    set(ARG_${_tip_signing_keyword} "${_tip_signing_arg_${_tip_signing_keyword}}")
  endforeach()
  if(_tip_signing_arg_UNPARSED_ARGUMENTS)
    project_log(FATAL_ERROR "Unknown arguments for GPG signing configuration: ${_tip_signing_arg_UNPARSED_ARGUMENTS}")
  endif()

  # Set defaults with environment variable fallbacks
  if(NOT ARG_SIGNING_KEY AND DEFINED ENV{GPG_SIGNING_KEY})
    set(ARG_SIGNING_KEY "$ENV{GPG_SIGNING_KEY}")
  endif()

  if(NOT ARG_PASSPHRASE_FILE AND DEFINED ENV{GPG_PASSPHRASE_FILE})
    set(ARG_PASSPHRASE_FILE "$ENV{GPG_PASSPHRASE_FILE}")
  endif()

  if(ARG_SIGNING_METHOD
     AND NOT ARG_SIGNING_METHOD STREQUAL "detached"
     AND NOT ARG_SIGNING_METHOD STREQUAL "embedded"
     AND NOT ARG_SIGNING_METHOD STREQUAL "both")
    project_log(FATAL_ERROR "SIGNING_METHOD must be one of 'detached', 'embedded', or 'both', got: ${ARG_SIGNING_METHOD}")
  endif()

  if(ARG_SIGNING_METHOD AND NOT ARG_SIGNING_KEY)
    project_log(FATAL_ERROR "SIGNING_METHOD '${ARG_SIGNING_METHOD}' requires GPG_SIGNING_KEY or the GPG_SIGNING_KEY environment variable.")
  endif()

  if(NOT ARG_SIGNING_KEY AND NOT ARG_CHECKSUMS)
    return()
  endif()

  if(NOT ARG_SIGNING_METHOD)
    if(ARG_SIGNING_KEY)
      set(ARG_SIGNING_METHOD "detached")
    else()
      set(ARG_SIGNING_METHOD "none")
    endif()
  endif()

  if(NOT ARG_SIGNING_METHOD STREQUAL "detached"
     AND NOT ARG_SIGNING_METHOD STREQUAL "embedded"
     AND NOT ARG_SIGNING_METHOD STREQUAL "both"
     AND NOT ARG_SIGNING_METHOD STREQUAL "none")
    project_log(FATAL_ERROR "SIGNING_METHOD must be one of 'detached', 'embedded', or 'both', got: ${ARG_SIGNING_METHOD}")
  endif()

  if(NOT ARG_KEYSERVER)
    set(ARG_KEYSERVER "keyserver.ubuntu.com")
  endif()

  # Find GPG executable
  if(ARG_SIGNING_KEY)
    find_program(
      GPG_EXECUTABLE
      NAMES gpg2 gpg
      DOC "GNU Privacy Guard")
    if(NOT GPG_EXECUTABLE)
      project_log(FATAL_ERROR "GPG executable not found. Install GPG to enable package signing.")
    endif()
  else()
    set(GPG_EXECUTABLE "")
  endif()

  if(ARG_SIGNING_KEY AND ARG_REQUIRE_RPMSIGN)
    find_program(
      RPMSIGN_EXECUTABLE
      NAMES rpmsign
      DOC "RPM signing tool")
    if(NOT RPMSIGN_EXECUTABLE)
      project_log(FATAL_ERROR "rpmsign executable not found. Install rpm-sign to enable embedded RPM signing.")
    endif()
  else()
    set(RPMSIGN_EXECUTABLE "")
  endif()

  if(ARG_SIGNING_KEY
     AND ARG_PASSPHRASE_FILE
     AND ARG_REQUIRE_RPMSIGN)
    project_log(WARNING "GPG_PASSPHRASE_FILE is used for detached signatures only; embedded RPM signing uses rpmsign and the configured GPG agent.")
  endif()

  # Validate signing key exists
  if(ARG_SIGNING_KEY)
    execute_process(
      COMMAND ${GPG_EXECUTABLE} --list-secret-keys "${ARG_SIGNING_KEY}"
      RESULT_VARIABLE gpg_result
      OUTPUT_QUIET ERROR_QUIET)

    if(NOT gpg_result EQUAL 0)
      project_log(FATAL_ERROR "GPG signing key '${ARG_SIGNING_KEY}' not found in keyring or no private key available.")
    endif()
  endif()

  # Generate signing script
  _tip_find_export_cpack_resource_file("sign_packages.cmake.in" _tip_sign_packages_template)
  configure_file("${_tip_sign_packages_template}" "${CMAKE_BINARY_DIR}/sign_packages.cmake" @ONLY)

  # Set CPack post-build script
  _tip_store_cpack_var(CPACK_POST_BUILD_SCRIPTS "${CMAKE_BINARY_DIR}/sign_packages.cmake")

  if(ARG_SIGNING_KEY)
    project_log(STATUS "GPG package signing configured:")
    project_log(STATUS "  Signing key: ${ARG_SIGNING_KEY}")
    project_log(STATUS "  Signing method: ${ARG_SIGNING_METHOD}")
    project_log(STATUS "  Post-build checksums: ${ARG_CHECKSUMS}")
    project_log(STATUS "  Post-build script: ${CMAKE_BINARY_DIR}/sign_packages.cmake")
  else()
    project_log(STATUS "CPack checksum generation configured:")
    project_log(STATUS "  Post-build checksums: ${ARG_CHECKSUMS}")
    project_log(STATUS "  Post-build script: ${CMAKE_BINARY_DIR}/sign_packages.cmake")
  endif()

endfunction(_configure_gpg_signing)
