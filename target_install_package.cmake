cmake_minimum_required(VERSION 3.25)

get_property(
  _LFG_INITIALIZED GLOBAL
  PROPERTY "list_file_include_guard_cmake_INITIALIZED"
  SET)
if(_LFG_INITIALIZED)
  list_file_include_guard(VERSION 7.6.0)
else()
  message(VERBOSE "including <${CMAKE_CURRENT_FUNCTION_LIST_FILE}>, without list_file_include_guard")

  # ~~~
  # Include guard won't work if you have 2 files defining the same function, as it works per file (and not filename).
  # include_guard()
  # ~~~
endif()

if(NOT COMMAND GNUInstallDirs)
  include(GNUInstallDirs)
endif()
if(NOT COMMAND CMakePackageConfigHelpers)
  include(CMakePackageConfigHelpers)
endif()

# Set policy for install() DESTINATION path normalization if supported
if(POLICY CMP0177)
  cmake_policy(SET CMP0177 NEW)
endif()

# Show log level tip only once per CMake run
if(COMMAND project_log)
  project_log(STATUS "Tip: Use --log-level=VERBOSE for installation details, --log-level=DEBUG for all settings")
else()
  message(STATUS "[target_install_package][STATUS] Tip: Use --log-level=VERBOSE for installation details, --log-level=DEBUG for all settings")
endif()

# ~~~
# Create a CMake installation target for a given library or executable.
#
# This function sets up installation rules for headers, libraries, config files,
# and CMake export files for a target. It is intended to be used in projects that
# want to package their libraries and provide standardized installation paths.
#
# AUTOMATIC FINALIZATION:
# - target_install_package() can be called at any time and in any order
# - Multiple targets can share the same EXPORT_NAME without explicit coordination
# - Each export is finalized automatically at the end of CMAKE_SOURCE_DIR (top-level)
#
# API:
#   target_install_package(TARGET_NAME
#     NAMESPACE <namespace>
#     ALIAS_NAME <alias_name>
#     VERSION <version>
#     COMPATIBILITY <compatibility>
#     ARCH_INDEPENDENT
#     EXPORT_NAME <export_name>
#     CONFIG_TEMPLATE <template_path>
#     INCLUDE_DESTINATION <include_dest>
#     MODULE_DESTINATION <module_dest>
#     SOURCE_DESTINATION <source_dest>
#     SOURCE_FILE_SET_FROM_TARGET_SOURCES <file_set>
#     SOURCE_LIBRARY_TYPE <STATIC|SHARED|OBJECT|AUTO>
#     SOURCE_LIBRARY_ALIAS <alias>
#     SOURCE_FILE_SET_PROPERTIES <file_set> <property> <boolean> [...]
#     CMAKE_CONFIG_DESTINATION <config_dest>
#     COMPONENT <component>
#     DEBUG_POSTFIX <postfix>
#     ADDITIONAL_FILES <files...>
#     ADDITIONAL_FILES_BUILD_DEPENDS <targets-or-files...>
#     ADDITIONAL_FILES_DESTINATION <dest>
#     ADDITIONAL_FILES_COMPONENTS <components...>
#     ADDITIONAL_TARGETS <targets...>
#     PUBLIC_DEPENDENCIES <deps...>
#     INCLUDE_ON_FIND_PACKAGE <files...>
#     COMPONENT_DEPENDENCIES <component> <deps...> [<component> <deps...>]...
#     CPS
#     CPS_PACKAGE_NAME <package_name>
#     CPS_PROJECT <project_name>
#     CPS_NO_PROJECT_METADATA
#     CPS_APPENDIX <appendix_name>
#     CPS_DESTINATION <destination>
#     CPS_LOWER_CASE_FILE
#     CPS_VERSION <version>
#     CPS_COMPAT_VERSION <version>
#     CPS_VERSION_SCHEMA <schema>
#     CPS_DEFAULT_TARGETS <targets...>
#     CPS_DEFAULT_CONFIGURATIONS <configs...>
#     CPS_LICENSE <license>
#     CPS_DEFAULT_LICENSE <license>
#     CPS_DESCRIPTION <description>
#     CPS_HOMEPAGE_URL <url>
#     CPS_PERMISSIONS <permissions...>
#     CPS_CONFIGURATIONS <configs...>
#     CPS_CXX_MODULES_DIRECTORY <directory>
#     CPS_COMPONENT <component>
#     CPS_EXCLUDE_FROM_ALL
#     SBOM
#     SBOM_NAME <sbom_name>
#     SBOM_PROJECT <project_name>
#     SBOM_NO_PROJECT_METADATA
#     SBOM_DESTINATION <destination>
#     SBOM_VERSION <version>
#     SBOM_LICENSE <license>
#     SBOM_DEFAULT_LICENSE <license>
#     SBOM_DESCRIPTION <description>
#     SBOM_HOMEPAGE_URL <url>
#     SBOM_PACKAGE_URL <url>
#     SBOM_FORMAT <format>
#     DISABLE_RPATH)
#
#   SBOM on CMake 4.3 and 4.4 requires CMAKE_EXPERIMENTAL_GENERATE_SBOM.
#
# Parameters:
#   TARGET_NAME                  - Name of the target to install.
#   NAMESPACE                    - CMake namespace for the export (default: `${TARGET_NAME}::`).
#   ALIAS_NAME                   - Custom alias name for the exported target (default: `${TARGET_NAME}`).
#   VERSION                      - Version of the package (default: `${PROJECT_VERSION}`).
#   COMPATIBILITY                - Version compatibility mode (default: "SameMajorVersion").
#   ARCH_INDEPENDENT             - Disable architecture suitability checks in the generated package version file.
#   EXPORT_NAME                  - Name of the CMake export file (default: `${TARGET_NAME}`).
#   CONFIG_TEMPLATE              - Optional path to a CMake config template.
#                                  Source of truth for resolution order:
#                                  docs/template_resolution.md#source-of-truth
#   INCLUDE_DESTINATION          - Destination for installed headers (default: `${CMAKE_INSTALL_INCLUDEDIR}`).
#   MODULE_DESTINATION           - Destination for C++20 modules (default: `${CMAKE_INSTALL_INCLUDEDIR}`).
#   SOURCE_DESTINATION           - Destination for CMake 4.4 SOURCES file sets (default: `${CMAKE_INSTALL_DATADIR}/${EXPORT_NAME}/src`).
#   SOURCE_FILE_SET_FROM_TARGET_SOURCES
#                              - Creates a CMake 4.4 SOURCES file set from an interface library's ordinary target sources. Only
#                                files that can be deterministically resolved inside the target's source or binary directory are accepted.
#   SOURCE_LIBRARY_TYPE          - Creates an opt-in consumer-local library from installed SOURCES file sets. Supports STATIC,
#                                  SHARED, OBJECT, or AUTO (uses BUILD_SHARED_LIBS at consumer configure time). Requires CMake 4.4+.
#   SOURCE_LIBRARY_ALIAS         - Consumer alias suffix for SOURCE_LIBRARY_TYPE (default: `${ALIAS_NAME}_source`).
#   SOURCE_FILE_SET_PROPERTIES   - CMake 4.4 source file-set property triples: `<file_set> <property> <boolean>`. Supported properties are
#                                  `SKIP_LINTING`, `SKIP_PRECOMPILE_HEADERS`, `SKIP_UNITY_BUILD_INCLUSION`, and `CXX_SCAN_FOR_MODULES`.
#   CMAKE_CONFIG_DESTINATION     - Destination for CMake config files (default: `${CMAKE_INSTALL_DATADIR}/cmake/${EXPORT_NAME}`).
#   COMPONENT                    - Optional runtime component name. Development files stay in the shared `Development` component.
#                                  If omitted, uses default "Runtime" and "Development" components.
#   DEBUG_POSTFIX                - Per-target debug postfix, including an explicit empty string. Otherwise preserves the final target property, then defaults to "d".
#   ADDITIONAL_FILES             - Additional files to install, relative to source dir.
#   ADDITIONAL_FILES_DESTINATION - Destination for additional files (default: install prefix root).
#   ADDITIONAL_FILES_COMPONENTS  - Optional install components for additional files. If omitted, files use the development component.
#   ADDITIONAL_TARGETS           - Additional targets to include in the same export set.
#   PUBLIC_DEPENDENCIES          - Package global dependencies (always loaded regardless of components).
#   INCLUDE_ON_FIND_PACKAGE     - Additional CMake files to include when package is found.
#   COMPONENT_DEPENDENCIES       - Component-specific dependencies (pairs: component name, dependencies).
#   CPS                          - Generate Common Package Specification metadata for the whole export with CMake 4.3+.
#   CPS_*                        - Options forwarded to install(PACKAGE_INFO ...). CPS version metadata defaults from VERSION unless CPS_PROJECT inherits it.
#                                  If CPS_DEFAULT_TARGETS is omitted, only static, shared, and interface library aliases are default CPS targets.
#                                  On CMake 4.3 and 4.4, this wrapper rejects executables and CMake MODULE_LIBRARY targets for CPS exports.
#   SBOM                         - Generate a software bill of materials for the whole export with CMake 4.3+ install(SBOM).
#   SBOM_*                       - Options used to configure install(SBOM ...). SBOM_NAME defaults to EXPORT_NAME. SBOM project metadata is resolved at
#                                  target_install_package() call time and emitted explicitly with CMake project inheritance disabled.
#                                  All SBOM calls for the same export must use the same metadata inheritance mode.
#                                  SBOM version metadata defaults from explicit SBOM_VERSION, then explicit wrapper VERSION, then selected
#                                  call-time project VERSION. Wrapper effective VERSION fallback only applies when SBOM_PROJECT was not explicit.
#                                  SBOM_LICENSE sets the SPDX document data license. SBOM_DEFAULT_LICENSE (CMake 4.5+) sets the declared
#                                  license of targets without SPDX_LICENSE. On CMake 4.5+, an inherited project SPDX_LICENSE fills both.
#                                  On CMake 4.3 and 4.4, CMAKE_EXPERIMENTAL_GENERATE_SBOM must be set to that version's non-boolean
#                                  activation value. CMake 4.5+ provides install(SBOM) without an experiment gate.
#                                  Exports sharing one SBOM_NAME are aggregated with CMake 4.4+ and must use identical metadata.
#   DISABLE_RPATH                - Disable automatic RPATH configuration for Unix/Linux/macOS (default: OFF).
#
# Behavior:
#   - Installs headers, libraries, and config files for the target.
#   - Handles both legacy PUBLIC_HEADER and modern FILE_SET installation.
#   - Installs public and interface SOURCES file sets with CMake 4.4+.
#   - Can create an installable SOURCES file set from ordinary target sources with CMake 4.4+.
#   - Can create a consumer-local library from installed SOURCES file sets with CMake 4.4+.
#   - Applies requested consumer-build hygiene controls to public and interface SOURCES file sets with CMake 4.4+.
#   - Supports C++20 modules (CMake 3.28+).
#   - Generates CMake config files with version and dependency handling.
#   - Supports multi-config builds with automatic debug postfix handling.
#   - Allows custom installation destinations and component separation.
#   - Automatically configures RPATH on Unix/Linux/macOS for relocatable installations (skipped for system directories like /usr).
#
# Examples:
#   # Basic installation
#   target_install_package(my_library)
#
#   # Custom version and runtime component
#   target_install_package(my_library
#     VERSION 1.2.3
#     COMPONENT "Core")  # Creates Core runtime files and installs SDK files in Development
#
#   # Multi-config with default debug postfix "d", e.g if debug then -> my_libraryd.so
#   target_install_package(my_library
#     DEBUG_POSTFIX "d")
#
#   # Install additional files
#   target_install_package(my_library
#     ADDITIONAL_FILES
#     "docs/readme.md"
#     "docs/license.txt"
#     ADDITIONAL_FILES_DESTINATION "doc"
#     ADDITIONAL_FILES_COMPONENTS Development)
#
#   # Custom alias name for exported target
#   # Consumer will use cbor::tags instead of cbor_tags::cbor_tags
#   target_install_package(cbor_tags
#     NAMESPACE cbor::
#     ALIAS_NAME tags)
#
#   # Disable automatic RPATH for system-wide installation
#   target_install_package(system_library
#     DISABLE_RPATH)
# ~~~
function(target_install_package _tip_target_name)
  # Preserve empty arguments and literal semicolons through the public forwarding wrapper.
  set(_tip_forward_call "target_prepare_package(")
  math(EXPR _tip_last_argument "${ARGC} - 1")
  foreach(_tip_argument_index RANGE 0 ${_tip_last_argument})
    set(_tip_argument "${ARGV${_tip_argument_index}}")
    set(_tip_bracket_equals "=")
    while("${_tip_argument}" MATCHES "\\]${_tip_bracket_equals}\\]")
      string(APPEND _tip_bracket_equals "=")
    endwhile()
    string(APPEND _tip_forward_call " [${_tip_bracket_equals}[${_tip_argument}]${_tip_bracket_equals}]")
  endforeach()
  string(APPEND _tip_forward_call ")")
  cmake_language(EVAL CODE "${_tip_forward_call}")

  # ~~~
  # Finalization is handled automatically via deferred calls.
  # This allows target_install_package to be called at any time and in any order.
  # The actual finalization happens at the end of the configuration (CMAKE_SOURCE_DIR)
  # ~~~
endfunction(target_install_package)

# Register a standalone runtime component independently of any SDK export.
function(target_deploy_package executable)
  cmake_parse_arguments(PARSE_ARGV 1 deploy "" "COMPONENT" "")
  if(CMAKE_VERSION VERSION_LESS 4.5)
    message(FATAL_ERROR "target_deploy_package requires CMake 4.5 or newer.")
  endif()
  if(NOT ARGC EQUAL 3
     OR NOT ARGV1 STREQUAL "COMPONENT"
     OR NOT deploy_COMPONENT
     OR deploy_COMPONENT MATCHES ";")
    message(FATAL_ERROR "Expected target_deploy_package(<executable> COMPONENT <name>).")
  endif()
  if(NOT TARGET "${executable}")
    message(FATAL_ERROR "Unknown deployment executable '${executable}'.")
  endif()

  get_target_property(kind "${executable}" TYPE)
  get_target_property(imported "${executable}" IMPORTED)
  get_target_property(alias "${executable}" ALIASED_TARGET)
  get_target_property(bundle "${executable}" MACOSX_BUNDLE)
  if(NOT kind STREQUAL "EXECUTABLE"
     OR imported
     OR alias
     OR bundle)
    message(FATAL_ERROR "Deployment requires a local non-bundle executable, got '${executable}'.")
  endif()

  # Only the defining directory can see all of its local imported dependencies.
  get_target_property(owner "${executable}" BINARY_DIR)
  if(NOT owner STREQUAL CMAKE_CURRENT_BINARY_DIR)
    message(FATAL_ERROR "Call target_deploy_package in the directory that defines '${executable}' so directory-scoped imports are visible.")
  endif()

  # Reserve names before generating install rules so registration order is immaterial.
  get_property(names GLOBAL PROPERTY _TIP_DEPLOYMENT_COMPONENTS)
  if(deploy_COMPONENT IN_LIST names)
    message(FATAL_ERROR "Duplicate deployment component '${deploy_COMPONENT}'.")
  endif()
  if(NOT names)
    cmake_language(DEFER DIRECTORY "${CMAKE_SOURCE_DIR}" CALL _tip_finalize_deployments)
  endif()

  # Non-global imported targets are visible only in the registering directory.
  if(UNIX AND NOT CMAKE_CURRENT_SOURCE_DIR STREQUAL CMAKE_SOURCE_DIR)
    get_property(
      scheduled
      DIRECTORY
      PROPERTY _TIP_LOCAL_DEPLOYMENTS
      SET)
    if(NOT scheduled)
      cmake_language(DEFER CALL _tip_capture_deploy_links)
    endif()
    set_property(
      DIRECTORY
      APPEND
      PROPERTY _TIP_LOCAL_DEPLOYMENTS "${deploy_COMPONENT}")
  endif()

  set_property(GLOBAL APPEND PROPERTY _TIP_DEPLOYMENT_COMPONENTS "${deploy_COMPONENT}")
  set_property(GLOBAL PROPERTY "_TIP_DEPLOY_${deploy_COMPONENT}_TARGET" "${executable}")
  foreach(dir IN ITEMS BINDIR LIBDIR)
    if(IS_ABSOLUTE "${CMAKE_INSTALL_${dir}}")
      message(FATAL_ERROR "Deployment requires relative CMAKE_INSTALL_${dir}.")
    endif()
    set_property(GLOBAL PROPERTY "_TIP_DEPLOY_${deploy_COMPONENT}_${dir}" "${CMAKE_INSTALL_${dir}}")
  endforeach()
endfunction()

function(_tip_capture_deploy_links)
  get_property(
    names
    DIRECTORY
    PROPERTY _TIP_LOCAL_DEPLOYMENTS)
  foreach(component IN LISTS names)
    get_property(app GLOBAL PROPERTY "_TIP_DEPLOY_${component}_TARGET")
    if(CMAKE_CONFIGURATION_TYPES)
      foreach(config IN LISTS CMAKE_CONFIGURATION_TYPES)
        _tip_collect_deploy_links("${app}" "${component}" "${config}")
      endforeach()
    else()
      _tip_collect_deploy_links("${app}" "${component}" "${CMAKE_BUILD_TYPE}")
    endif()
  endforeach()
endfunction()

function(_tip_collect_deploy_links app component config)
  set(pending "${app}")
  set(visited "")
  set(libraries "")
  while(NOT "${pending}" STREQUAL "")
    list(POP_FRONT pending item)
    get_target_property(alias "${item}" ALIASED_TARGET)
    if(alias)
      set(item "${alias}")
    endif()
    if(item IN_LIST visited)
      continue()
    endif()
    list(APPEND visited "${item}")

    get_target_property(kind "${item}" TYPE)
    get_target_property(imported "${item}" IMPORTED)
    if(kind STREQUAL "SHARED_LIBRARY" AND NOT imported)
      get_target_property(framework "${item}" FRAMEWORK)
      if(framework)
        message(FATAL_ERROR "Deployment of macOS framework '${item}' requires explicit framework packaging.")
      endif()
      list(APPEND libraries "${item}")
    endif()

    # Follow concrete link edges for loader setup. CMake handles collection.
    set(links "")
    foreach(property IN ITEMS LINK_LIBRARIES INTERFACE_LINK_LIBRARIES INTERFACE_LINK_LIBRARIES_DIRECT)
      get_property(
        edges
        TARGET "${item}"
        PROPERTY "${property}")
      list(APPEND links ${edges})
    endforeach()
    foreach(link IN LISTS links)
      _tip_link_target_for_configuration(next unresolved "${link}" "${config}")
      if(TARGET "${next}")
        list(APPEND pending "${next}")
      elseif(unresolved)
        message(WARNING "Cannot infer loader paths through '${link}' on '${item}'. Verify deployed library lookup.")
      endif()
    endforeach()
  endwhile()
  set_property(GLOBAL PROPERTY "_TIP_DEPLOY_${component}_LIBS_${config}" "${libraries}")
endfunction()

# Only extend paths owned by this module. Producer overrides also apply to deployment.
function(_tip_deploy_rpath item entry)
  get_target_property(path "${item}" INSTALL_RPATH)
  get_target_property(disabled "${item}" TARGET_INSTALL_PACKAGE_DISABLE_RPATH)
  get_property(
    computed
    TARGET "${item}"
    PROPERTY TARGET_INSTALL_PACKAGE_COMPUTED_RPATHS)
  if(NOT disabled AND (NOT path OR computed))
    list(APPEND computed "${entry}")
    list(REMOVE_DUPLICATES computed)
    set_target_properties("${item}" PROPERTIES INSTALL_RPATH "${computed}" TARGET_INSTALL_PACKAGE_COMPUTED_RPATHS "${computed}")
  endif()
endfunction()

function(_tip_deploy_library_paths app component libdir config origin)
  set(key "_TIP_DEPLOY_${component}_LIBS_${config}")
  get_property(
    captured GLOBAL
    PROPERTY "${key}"
    SET)
  if(NOT captured)
    _tip_collect_deploy_links("${app}" "${component}" "${config}")
  endif()
  get_property(libraries GLOBAL PROPERTY "${key}")
  set(config_args "")
  if(CMAKE_CONFIGURATION_TYPES)
    set(config_args CONFIGURATIONS "${config}")
  endif()

  foreach(item IN LISTS libraries)
    _tip_deploy_rpath("${item}" "${origin}")
    # CMake requires a direct install rule to rewrite a private library's RPATH.
    # Let the native dependency rule alone copy and patch the shared binary.
    install(
      TARGETS "${item}"
      LIBRARY DESTINATION "${libdir}"
              ${config_args}
              COMPONENT "${component}"
              EXCLUDE_FROM_ALL NAMELINK_ONLY)
  endforeach()
endfunction()

function(_tip_finalize_deployments)
  get_property(names GLOBAL PROPERTY _TIP_DEPLOYMENT_COMPONENTS)
  get_property(done GLOBAL PROPERTY _TIP_DEPLOYMENTS_DONE)
  if(done OR NOT names)
    return()
  endif()
  set_property(GLOBAL PROPERTY _TIP_DEPLOYMENTS_DONE TRUE)

  # Flush ordinary exports first, even when deployment was registered first.
  get_property(exports GLOBAL PROPERTY _CMAKE_PACKAGE_REGISTERED_EXPORTS)
  foreach(export IN LISTS exports)
    _auto_finalize_single_export("${export}")
  endforeach()
  get_cmake_property(ordinary COMPONENTS)
  foreach(component IN LISTS names)
    if(component IN_LIST ordinary)
      message(FATAL_ERROR "Deployment component '${component}' conflicts with an ordinary install component.")
    endif()
    get_property(app GLOBAL PROPERTY "_TIP_DEPLOY_${component}_TARGET")
    get_property(bin GLOBAL PROPERTY "_TIP_DEPLOY_${component}_BINDIR")
    get_property(lib GLOBAL PROPERTY "_TIP_DEPLOY_${component}_LIBDIR")
    _tip_install_configuration_prefix(prefix "${app}")
    string(PREPEND bin "${prefix}")
    string(PREPEND lib "${prefix}")

    if(UNIX
       AND NOT CMAKE_SKIP_INSTALL_RPATH
       AND NOT CMAKE_SKIP_RPATH)
      set(origin "$ORIGIN")
      if(APPLE)
        set(origin "@loader_path")
      endif()
      _tip_compute_relative_install_path(relative "${bin}" "${lib}")
      _tip_deploy_rpath("${app}" "${origin}/${relative}")
      if(CMAKE_CONFIGURATION_TYPES)
        foreach(config IN LISTS CMAKE_CONFIGURATION_TYPES)
          _tip_deploy_library_paths("${app}" "${component}" "${lib}" "${config}" "${origin}")
        endforeach()
      else()
        _tip_deploy_library_paths("${app}" "${component}" "${lib}" "${CMAKE_BUILD_TYPE}" "${origin}")
      endif()
    endif()

    install(
      TARGETS "${app}" RUNTIME_DEPENDENCY_TARGETS
      RUNTIME DESTINATION "${bin}"
              COMPONENT "${component}"
              EXCLUDE_FROM_ALL
      LIBRARY DESTINATION "${lib}"
              COMPONENT "${component}"
              EXCLUDE_FROM_ALL NAMELINK_SKIP)
  endforeach()
endfunction()

function(_tip_capture_config_template_context _tip_export_prefix _tip_template)
  if(NOT EXISTS "${_tip_template}")
    project_log(FATAL_ERROR "User-provided config template not found: ${_tip_template}")
  endif()

  set(_tip_generated_placeholders
      PACKAGE_INIT
      PACKAGE_CMAKE_INSTALL_PREFIX
      PACKAGE_COMPONENT_DEPENDENCIES_CONTENT
      PACKAGE_PUBLIC_DEPENDENCIES_CONTENT
      PACKAGE_INCLUDE_ON_FIND_PACKAGE
      PACKAGE_SOURCE_FILE_SET_PROPERTIES_CONTENT
      PACKAGE_CONSUMER_LOCAL_SOURCE_TARGETS_CONTENT
      PACKAGE_COMPONENT_TARGET_MAP)
  file(READ "${_tip_template}" _tip_template_content)
  string(REGEX MATCHALL "@[A-Za-z_][A-Za-z0-9_]*@" _tip_template_placeholders "${_tip_template_content}")
  list(REMOVE_DUPLICATES _tip_template_placeholders)
  foreach(_tip_placeholder IN LISTS _tip_template_placeholders)
    string(REGEX REPLACE "^@|@$" "" _tip_variable "${_tip_placeholder}")

    # Package-generated placeholders are supplied after every target has registered.
    if(_tip_variable IN_LIST _tip_generated_placeholders OR _tip_variable MATCHES "^(ARG_|_tip_)")
      continue()
    endif()

    set(_tip_context_property "${_tip_export_prefix}_TEMPLATE_VARIABLE_${_tip_variable}")
    get_property(
      _tip_context_set GLOBAL
      PROPERTY "${_tip_context_property}"
      SET)
    get_property(_tip_context_value GLOBAL PROPERTY "${_tip_context_property}")
    if(_tip_context_set AND NOT "${_tip_context_value}" STREQUAL "${${_tip_variable}}")
      project_log(FATAL_ERROR "Conflicting CONFIG_TEMPLATE substitution '${_tip_variable}' for the same export: '${_tip_context_value}' vs '${${_tip_variable}}'.")
    endif()
    set_property(GLOBAL PROPERTY "${_tip_context_property}" "${${_tip_variable}}")
    set_property(GLOBAL APPEND PROPERTY "${_tip_export_prefix}_TEMPLATE_VARIABLES" "${_tip_variable}")
  endforeach()
endfunction()

function(_tip_configure_package_template _tip_template _tip_output _tip_destination _tip_export_prefix)
  get_property(_tip_variables GLOBAL PROPERTY "${_tip_export_prefix}_TEMPLATE_VARIABLES")
  if(_tip_variables)
    # Native package helpers also have locals such as options. Route caller substitutions
    # through private names so those helpers cannot shadow them or expand their values twice.
    file(READ "${_tip_template}" _tip_template_content)
    foreach(_tip_variable IN LISTS _tip_variables)
      string(SHA256 _tip_variable_hash "${_tip_variable}")
      set(_tip_captured_name "_tip_captured_${_tip_variable_hash}")
      get_property("${_tip_captured_name}" GLOBAL PROPERTY "${_tip_export_prefix}_TEMPLATE_VARIABLE_${_tip_variable}")
      string(REPLACE "@${_tip_variable}@" "@${_tip_captured_name}@" _tip_template_content "${_tip_template_content}")
    endforeach()

    set_property(
      DIRECTORY
      APPEND
      PROPERTY CMAKE_CONFIGURE_DEPENDS "${_tip_template}")
    set(_tip_template "${_tip_output}.tip-template.in")
    file(WRITE "${_tip_template}" "${_tip_template_content}")
  endif()

  configure_package_config_file(
    "${_tip_template}" "${_tip_output}"
    INSTALL_DESTINATION "${_tip_destination}"
    PATH_VARS CMAKE_INSTALL_PREFIX)
endfunction()

function(_tip_find_target_install_package_resource_file file_name out_var)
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

function(_tip_resolve_absolute_paths RESULT_VAR BASE_DIR)
  set(_tip_resolved_paths "")
  foreach(_tip_path IN LISTS ARGN)
    if(IS_ABSOLUTE "${_tip_path}")
      list(APPEND _tip_resolved_paths "${_tip_path}")
    else()
      cmake_path(
        ABSOLUTE_PATH
        _tip_path
        BASE_DIRECTORY
        "${BASE_DIR}"
        NORMALIZE
        OUTPUT_VARIABLE
        _tip_absolute_path)
      list(APPEND _tip_resolved_paths "${_tip_absolute_path}")
    endif()
  endforeach()

  set(${RESULT_VAR}
      "${_tip_resolved_paths}"
      PARENT_SCOPE)
endfunction()

function(_tip_is_automatic_header_file_set_include OUT_VAR TARGET_NAME INCLUDE_DIRECTORY)
  set(_tip_is_automatic_include FALSE)
  get_target_property(_tip_header_sets ${TARGET_NAME} INTERFACE_HEADER_SETS)
  foreach(_tip_header_set IN LISTS _tip_header_sets)
    get_target_property(_tip_header_base_dirs ${TARGET_NAME} HEADER_DIRS_${_tip_header_set})
    foreach(_tip_header_base_dir IN LISTS _tip_header_base_dirs)
      if("${INCLUDE_DIRECTORY}" STREQUAL "$<BUILD_INTERFACE:${_tip_header_base_dir}>")
        set(_tip_is_automatic_include TRUE)
        break()
      endif()
    endforeach()
    if(_tip_is_automatic_include)
      break()
    endif()
  endforeach()
  set(${OUT_VAR}
      ${_tip_is_automatic_include}
      PARENT_SCOPE)
endfunction()

function(_tip_validate_consumer_local_source_library TARGET_NAME LIBRARY_TYPE LIBRARY_ALIAS)
  if("${LIBRARY_TYPE}" STREQUAL "")
    return()
  endif()

  if(CMAKE_VERSION VERSION_LESS "4.4")
    project_log(FATAL_ERROR "SOURCE_LIBRARY_TYPE requires CMake 4.4 or newer.")
  endif()

  if(NOT LIBRARY_TYPE MATCHES "^(STATIC|SHARED|OBJECT|AUTO)$")
    project_log(FATAL_ERROR "SOURCE_LIBRARY_TYPE for target '${TARGET_NAME}' must be STATIC, SHARED, OBJECT, or AUTO.")
  endif()

  if("${LIBRARY_ALIAS}" STREQUAL "" OR "${LIBRARY_ALIAS}" MATCHES "::")
    project_log(FATAL_ERROR "SOURCE_LIBRARY_ALIAS for target '${TARGET_NAME}' must be a non-namespaced target name.")
  endif()

  get_target_property(_tip_target_type ${TARGET_NAME} TYPE)
  if(NOT _tip_target_type MATCHES "^(INTERFACE|STATIC|SHARED|OBJECT)_LIBRARY$")
    project_log(FATAL_ERROR "SOURCE_LIBRARY_TYPE supports library targets only; '${TARGET_NAME}' is ${_tip_target_type}.")
  endif()

  get_target_property(_tip_source_sets ${TARGET_NAME} INTERFACE_SOURCE_SETS)
  if(NOT _tip_source_sets OR _tip_source_sets MATCHES "-NOTFOUND$")
    project_log(FATAL_ERROR "SOURCE_LIBRARY_TYPE for target '${TARGET_NAME}' requires an INTERFACE SOURCES file set.")
  endif()

  get_target_property(_tip_module_sets ${TARGET_NAME} INTERFACE_CXX_MODULE_SETS)
  if(_tip_module_sets AND NOT _tip_module_sets MATCHES "-NOTFOUND$")
    project_log(FATAL_ERROR "SOURCE_LIBRARY_TYPE for target '${TARGET_NAME}' does not support C++ module file sets.")
  endif()

  get_target_property(_tip_target_source_dir ${TARGET_NAME} SOURCE_DIR)
  get_target_property(_tip_target_binary_dir ${TARGET_NAME} BINARY_DIR)
  foreach(
    _tip_private_property IN
    ITEMS COMPILE_DEFINITIONS
          COMPILE_OPTIONS
          COMPILE_FEATURES
          INCLUDE_DIRECTORIES
          LINK_LIBRARIES
          LINK_OPTIONS
          LINK_DIRECTORIES)
    get_target_property(_tip_private_values ${TARGET_NAME} ${_tip_private_property})
    if(NOT _tip_private_values OR _tip_private_values MATCHES "-NOTFOUND$")
      continue()
    endif()

    foreach(_tip_private_value IN LISTS _tip_private_values)
      if(_tip_private_property STREQUAL "INCLUDE_DIRECTORIES")
        _tip_is_automatic_header_file_set_include(_tip_automatic_header_include ${TARGET_NAME} "${_tip_private_value}")
        if(_tip_automatic_header_include)
          continue()
        endif()
      endif()
      if("${_tip_private_value}" MATCHES "\\$<")
        project_log(FATAL_ERROR "SOURCE_LIBRARY_TYPE for target '${TARGET_NAME}' does not support generator expressions in ${_tip_private_property}: '${_tip_private_value}'.")
      endif()
      string(FIND "${_tip_private_value}" "${_tip_target_source_dir}" _tip_source_dir_index)
      string(FIND "${_tip_private_value}" "${_tip_target_binary_dir}" _tip_binary_dir_index)
      if(NOT _tip_source_dir_index EQUAL -1 OR NOT _tip_binary_dir_index EQUAL -1)
        project_log(FATAL_ERROR
                    "SOURCE_LIBRARY_TYPE for target '${TARGET_NAME}' cannot relocate ${_tip_private_property} entry '${_tip_private_value}'. Use an exported target or an install-tree path.")
      endif()
    endforeach()
  endforeach()
endfunction()

function(_tip_append_consumer_local_source_library_content OUT_VAR EXPORT_PROPERTY_PREFIX NAMESPACE TARGETS TARGET_NAME)
  get_property(_tip_library_type GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_SOURCE_LIBRARY_TYPE")
  if("${_tip_library_type}" STREQUAL "")
    return()
  endif()

  get_property(_tip_target_alias GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_ALIAS_NAME")
  get_property(_tip_library_alias GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_SOURCE_LIBRARY_ALIAS")
  get_property(_tip_source_file_set_properties GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_SOURCE_FILE_SET_PROPERTIES")
  set(_tip_imported_target "${NAMESPACE}${_tip_target_alias}")
  set(_tip_public_alias "${NAMESPACE}${_tip_library_alias}")
  string(SHA256 _tip_library_hash "${_tip_imported_target}:${_tip_public_alias}")
  string(SUBSTRING "${_tip_library_hash}" 0 16 _tip_library_hash)
  set(_tip_internal_target "_tip_consumer_source_${_tip_library_hash}")
  set(_tip_variable_prefix "_tip_consumer_source_${_tip_library_hash}")

  get_target_property(_tip_source_sets ${TARGET_NAME} INTERFACE_SOURCE_SETS)
  foreach(_tip_source_set IN LISTS _tip_source_sets)
    get_target_property(_tip_source_files ${TARGET_NAME} SOURCE_SET_${_tip_source_set})
    foreach(_tip_source_file IN LISTS _tip_source_files)
      if("${_tip_source_file}" MATCHES "\\$<")
        project_log(FATAL_ERROR "SOURCE_LIBRARY_TYPE for target '${TARGET_NAME}' does not support generator expressions in SOURCES file set '${_tip_source_set}'.")
      endif()
    endforeach()
  endforeach()

  set(_tip_private_link_libraries "")
  get_target_property(_tip_link_libraries ${TARGET_NAME} LINK_LIBRARIES)
  if(_tip_link_libraries AND NOT _tip_link_libraries MATCHES "-NOTFOUND$")
    foreach(_tip_link_library IN LISTS _tip_link_libraries)
      set(_tip_exported_link_target "${_tip_link_library}")
      if(TARGET "${_tip_link_library}")
        get_target_property(_tip_aliased_link_target "${_tip_link_library}" ALIASED_TARGET)
        if(_tip_aliased_link_target AND NOT _tip_aliased_link_target MATCHES "-NOTFOUND$")
          set(_tip_exported_link_target "${_tip_aliased_link_target}")
        endif()
      endif()
      list(FIND TARGETS "${_tip_exported_link_target}" _tip_exported_target_index)
      if(_tip_exported_target_index EQUAL -1)
        list(APPEND _tip_private_link_libraries "${_tip_link_library}")
      else()
        get_property(_tip_link_library_alias GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${_tip_exported_link_target}_ALIAS_NAME")
        list(APPEND _tip_private_link_libraries "${NAMESPACE}${_tip_link_library_alias}")
      endif()
    endforeach()
  endif()

  set(_tip_content "")
  string(APPEND _tip_content "# Consumer-local source library for ${_tip_imported_target}.\n")
  string(APPEND _tip_content "if(NOT TARGET ${_tip_internal_target})\n")
  if(_tip_library_type STREQUAL "AUTO")
    string(APPEND _tip_content "  if(BUILD_SHARED_LIBS)\n    set(${_tip_variable_prefix}_type SHARED)\n  else()\n    set(${_tip_variable_prefix}_type STATIC)\n  endif()\n")
  else()
    string(APPEND _tip_content "  set(${_tip_variable_prefix}_type ${_tip_library_type})\n")
  endif()
  string(APPEND _tip_content "  get_target_property(${_tip_variable_prefix}_sets ${_tip_imported_target} INTERFACE_SOURCE_SETS)\n")
  string(
    APPEND
    _tip_content
    "  if(NOT ${_tip_variable_prefix}_sets OR ${_tip_variable_prefix}_sets MATCHES \"-NOTFOUND$\")\n    message(FATAL_ERROR \"Package '${_tip_imported_target}' is missing its installed SOURCES file sets.\")\n  endif()\n"
  )
  string(APPEND _tip_content "  set(${_tip_variable_prefix}_files)\n")
  string(
    APPEND
    _tip_content
    "  foreach(${_tip_variable_prefix}_set IN LISTS ${_tip_variable_prefix}_sets)\n    get_target_property(${_tip_variable_prefix}_set_files ${_tip_imported_target} SOURCE_SET_\${${_tip_variable_prefix}_set})\n    list(APPEND ${_tip_variable_prefix}_files \${${_tip_variable_prefix}_set_files})\n  endforeach()\n"
  )
  string(APPEND _tip_content "  if(NOT ${_tip_variable_prefix}_files)\n    message(FATAL_ERROR \"Package '${_tip_imported_target}' has no installed source files.\")\n  endif()\n")
  string(APPEND _tip_content "  add_library(${_tip_internal_target} \${${_tip_variable_prefix}_type})\n")
  string(APPEND _tip_content
         "  if(WIN32 AND \"\${${_tip_variable_prefix}_type}\" STREQUAL \"SHARED\")\n    set_property(TARGET ${_tip_internal_target} PROPERTY WINDOWS_EXPORT_ALL_SYMBOLS ON)\n  endif()\n")
  string(
    APPEND
    _tip_content
    "  foreach(${_tip_variable_prefix}_set IN LISTS ${_tip_variable_prefix}_sets)\n    get_target_property(${_tip_variable_prefix}_set_dirs ${_tip_imported_target} SOURCE_DIRS_\${${_tip_variable_prefix}_set})\n    get_target_property(${_tip_variable_prefix}_set_files ${_tip_imported_target} SOURCE_SET_\${${_tip_variable_prefix}_set})\n    target_sources(${_tip_internal_target} PRIVATE FILE_SET \"\${${_tip_variable_prefix}_set}\" TYPE SOURCES BASE_DIRS \${${_tip_variable_prefix}_set_dirs} FILES \${${_tip_variable_prefix}_set_files})\n  endforeach()\n"
  )

  list(LENGTH _tip_source_file_set_properties _tip_source_file_set_property_count)
  set(_tip_source_file_set_property_index 0)
  while(_tip_source_file_set_property_index LESS _tip_source_file_set_property_count)
    list(GET _tip_source_file_set_properties ${_tip_source_file_set_property_index} _tip_source_file_set_name)
    math(EXPR _tip_source_file_set_property_index "${_tip_source_file_set_property_index} + 1")
    list(GET _tip_source_file_set_properties ${_tip_source_file_set_property_index} _tip_source_file_set_property)
    math(EXPR _tip_source_file_set_property_index "${_tip_source_file_set_property_index} + 1")
    list(GET _tip_source_file_set_properties ${_tip_source_file_set_property_index} _tip_source_file_set_value)
    math(EXPR _tip_source_file_set_property_index "${_tip_source_file_set_property_index} + 1")
    string(APPEND _tip_content
           "  set_property(FILE_SET [==[${_tip_source_file_set_name}]==] TARGET ${_tip_internal_target} PROPERTY [==[${_tip_source_file_set_property}]==] [==[${_tip_source_file_set_value}]==])\n")
  endwhile()

  foreach(_tip_private_property IN ITEMS COMPILE_DEFINITIONS COMPILE_OPTIONS COMPILE_FEATURES INCLUDE_DIRECTORIES LINK_OPTIONS LINK_DIRECTORIES)
    get_target_property(_tip_private_values ${TARGET_NAME} ${_tip_private_property})
    if(NOT _tip_private_values OR _tip_private_values MATCHES "-NOTFOUND$")
      continue()
    endif()

    if(_tip_private_property STREQUAL "COMPILE_DEFINITIONS")
      set(_tip_private_command target_compile_definitions)
    elseif(_tip_private_property STREQUAL "COMPILE_OPTIONS")
      set(_tip_private_command target_compile_options)
    elseif(_tip_private_property STREQUAL "COMPILE_FEATURES")
      set(_tip_private_command target_compile_features)
    elseif(_tip_private_property STREQUAL "INCLUDE_DIRECTORIES")
      set(_tip_private_command target_include_directories)
    elseif(_tip_private_property STREQUAL "LINK_OPTIONS")
      set(_tip_private_command target_link_options)
    elseif(_tip_private_property STREQUAL "LINK_DIRECTORIES")
      set(_tip_private_command target_link_directories)
    endif()

    foreach(_tip_private_value IN LISTS _tip_private_values)
      if(_tip_private_property STREQUAL "INCLUDE_DIRECTORIES")
        _tip_is_automatic_header_file_set_include(_tip_automatic_header_include ${TARGET_NAME} "${_tip_private_value}")
        if(_tip_automatic_header_include)
          continue()
        endif()
      endif()
      string(APPEND _tip_content "  ${_tip_private_command}(${_tip_internal_target} PRIVATE [==[${_tip_private_value}]==])\n")
    endforeach()
  endforeach()
  foreach(_tip_private_link_library IN LISTS _tip_private_link_libraries)
    string(APPEND _tip_content "  target_link_libraries(${_tip_internal_target} PRIVATE [==[${_tip_private_link_library}]==])\n")
  endforeach()

  foreach(
    _tip_public_property IN
    ITEMS COMPILE_DEFINITIONS
          COMPILE_OPTIONS
          COMPILE_FEATURES
          INCLUDE_DIRECTORIES
          LINK_OPTIONS
          LINK_DIRECTORIES
          LINK_LIBRARIES)
    if(_tip_public_property STREQUAL "COMPILE_DEFINITIONS")
      set(_tip_public_command target_compile_definitions)
    elseif(_tip_public_property STREQUAL "COMPILE_OPTIONS")
      set(_tip_public_command target_compile_options)
    elseif(_tip_public_property STREQUAL "COMPILE_FEATURES")
      set(_tip_public_command target_compile_features)
    elseif(_tip_public_property STREQUAL "INCLUDE_DIRECTORIES")
      set(_tip_public_command target_include_directories)
    elseif(_tip_public_property STREQUAL "LINK_OPTIONS")
      set(_tip_public_command target_link_options)
    elseif(_tip_public_property STREQUAL "LINK_DIRECTORIES")
      set(_tip_public_command target_link_directories)
    elseif(_tip_public_property STREQUAL "LINK_LIBRARIES")
      set(_tip_public_command target_link_libraries)
    endif()

    string(APPEND _tip_content "  get_target_property(${_tip_variable_prefix}_${_tip_public_property} ${_tip_imported_target} INTERFACE_${_tip_public_property})\n")
    string(
      APPEND
      _tip_content
      "  if(${_tip_variable_prefix}_${_tip_public_property} AND NOT ${_tip_variable_prefix}_${_tip_public_property} MATCHES \"-NOTFOUND$\")\n    ${_tip_public_command}(${_tip_internal_target} PUBLIC \${${_tip_variable_prefix}_${_tip_public_property}})\n  endif()\n"
    )
  endforeach()
  string(APPEND _tip_content "  get_target_property(${_tip_variable_prefix}_system_includes ${_tip_imported_target} INTERFACE_SYSTEM_INCLUDE_DIRECTORIES)\n")
  string(
    APPEND
    _tip_content
    "  if(${_tip_variable_prefix}_system_includes AND NOT ${_tip_variable_prefix}_system_includes MATCHES \"-NOTFOUND$\")\n    target_include_directories(${_tip_internal_target} SYSTEM PUBLIC \${${_tip_variable_prefix}_system_includes})\n  endif()\n"
  )
  string(APPEND _tip_content "  get_target_property(${_tip_variable_prefix}_pic ${_tip_imported_target} INTERFACE_POSITION_INDEPENDENT_CODE)\n")
  string(
    APPEND
    _tip_content
    "  if(NOT ${_tip_variable_prefix}_pic MATCHES \"-NOTFOUND$\" AND NOT \"\${${_tip_variable_prefix}_pic}\" STREQUAL \"\")\n    set_property(TARGET ${_tip_internal_target} PROPERTY POSITION_INDEPENDENT_CODE \"\${${_tip_variable_prefix}_pic}\")\n  endif()\n"
  )
  string(APPEND _tip_content "  add_library(${_tip_public_alias} ALIAS ${_tip_internal_target})\n")
  string(APPEND _tip_content "endif()\n")

  set(${OUT_VAR}
      "${${OUT_VAR}}${_tip_content}"
      PARENT_SCOPE)
endfunction()

function(_tip_apply_source_file_set_properties TARGET_NAME)
  set(_tip_source_file_set_properties ${ARGN})
  if(NOT _tip_source_file_set_properties)
    return()
  endif()

  if(CMAKE_VERSION VERSION_LESS "4.4")
    project_log(FATAL_ERROR "SOURCE_FILE_SET_PROPERTIES requires CMake 4.4 or newer.")
  endif()

  list(LENGTH _tip_source_file_set_properties _tip_source_file_set_property_count)
  math(EXPR _tip_source_file_set_property_remainder "${_tip_source_file_set_property_count} % 3")
  if(NOT _tip_source_file_set_property_remainder EQUAL 0)
    project_log(FATAL_ERROR "SOURCE_FILE_SET_PROPERTIES for target '${TARGET_NAME}' requires `<file_set> <property> <boolean>` triples.")
  endif()

  get_target_property(_tip_interface_source_sets ${TARGET_NAME} INTERFACE_SOURCE_SETS)
  if(NOT _tip_interface_source_sets OR _tip_interface_source_sets MATCHES "-NOTFOUND$")
    set(_tip_interface_source_sets "")
  endif()

  set(_tip_supported_source_file_set_properties SKIP_LINTING SKIP_PRECOMPILE_HEADERS SKIP_UNITY_BUILD_INCLUSION CXX_SCAN_FOR_MODULES)
  set(_tip_boolean_values
      ON
      OFF
      TRUE
      FALSE
      YES
      NO
      Y
      N
      1
      0)
  set(_tip_source_file_set_property_index 0)
  while(_tip_source_file_set_property_index LESS _tip_source_file_set_property_count)
    list(GET _tip_source_file_set_properties ${_tip_source_file_set_property_index} _tip_source_file_set_name)
    math(EXPR _tip_source_file_set_property_index "${_tip_source_file_set_property_index} + 1")
    list(GET _tip_source_file_set_properties ${_tip_source_file_set_property_index} _tip_source_file_set_property)
    math(EXPR _tip_source_file_set_property_index "${_tip_source_file_set_property_index} + 1")
    list(GET _tip_source_file_set_properties ${_tip_source_file_set_property_index} _tip_source_file_set_value)
    math(EXPR _tip_source_file_set_property_index "${_tip_source_file_set_property_index} + 1")

    if(NOT _tip_source_file_set_name IN_LIST _tip_interface_source_sets)
      project_log(FATAL_ERROR "SOURCE_FILE_SET_PROPERTIES file set '${_tip_source_file_set_name}' does not name an INTERFACE SOURCES file set on target '${TARGET_NAME}'.")
    endif()

    get_property(
      _tip_source_file_set_type FILE_SET "${_tip_source_file_set_name}"
      TARGET "${TARGET_NAME}"
      PROPERTY TYPE)
    if(NOT _tip_source_file_set_type STREQUAL "SOURCES")
      project_log(FATAL_ERROR "SOURCE_FILE_SET_PROPERTIES file set '${_tip_source_file_set_name}' on target '${TARGET_NAME}' must have type SOURCES.")
    endif()

    if(NOT _tip_source_file_set_property IN_LIST _tip_supported_source_file_set_properties)
      project_log(FATAL_ERROR "Unsupported SOURCE_FILE_SET_PROPERTIES property '${_tip_source_file_set_property}'. Supported properties: ${_tip_supported_source_file_set_properties}.")
    endif()

    string(TOUPPER "${_tip_source_file_set_value}" _tip_source_file_set_value_upper)
    if(NOT _tip_source_file_set_value_upper IN_LIST _tip_boolean_values)
      project_log(FATAL_ERROR "SOURCE_FILE_SET_PROPERTIES value '${_tip_source_file_set_value}' for '${_tip_source_file_set_property}' must be a boolean.")
    endif()

    set_property(
      FILE_SET "${_tip_source_file_set_name}"
      TARGET "${TARGET_NAME}"
      PROPERTY "${_tip_source_file_set_property}" "${_tip_source_file_set_value}")
    project_log(DEBUG "  Set ${_tip_source_file_set_property}=${_tip_source_file_set_value} on SOURCES file set '${_tip_source_file_set_name}'")
  endwhile()
endfunction()

function(_tip_add_source_file_set_from_target_sources TARGET_NAME FILE_SET_NAME)
  if(CMAKE_VERSION VERSION_LESS "4.4")
    project_log(FATAL_ERROR "SOURCE_FILE_SET_FROM_TARGET_SOURCES requires CMake 4.4 or newer.")
  endif()

  if("${FILE_SET_NAME}" STREQUAL "")
    project_log(FATAL_ERROR "SOURCE_FILE_SET_FROM_TARGET_SOURCES requires a file-set name for target '${TARGET_NAME}'.")
  endif()

  get_target_property(_tip_target_type ${TARGET_NAME} TYPE)
  if(NOT _tip_target_type STREQUAL "INTERFACE_LIBRARY")
    project_log(
      FATAL_ERROR
      "SOURCE_FILE_SET_FROM_TARGET_SOURCES supports INTERFACE_LIBRARY targets only; '${TARGET_NAME}' is ${_tip_target_type}. Extracting a binary library's implementation sources would expose them to consumers."
    )
  endif()

  get_target_property(_tip_target_source_dir ${TARGET_NAME} SOURCE_DIR)
  get_target_property(_tip_target_binary_dir ${TARGET_NAME} BINARY_DIR)
  if(NOT _tip_target_source_dir OR NOT _tip_target_binary_dir)
    project_log(FATAL_ERROR "SOURCE_FILE_SET_FROM_TARGET_SOURCES could not determine source and binary directories for target '${TARGET_NAME}'.")
  endif()

  get_target_property(_tip_existing_source_sets ${TARGET_NAME} INTERFACE_SOURCE_SETS)
  if(NOT _tip_existing_source_sets OR _tip_existing_source_sets MATCHES "-NOTFOUND$")
    set(_tip_existing_source_sets "")
  endif()
  if(FILE_SET_NAME IN_LIST _tip_existing_source_sets)
    project_log(FATAL_ERROR "SOURCE_FILE_SET_FROM_TARGET_SOURCES file set '${FILE_SET_NAME}' already exists on target '${TARGET_NAME}'.")
  endif()

  get_target_property(_tip_target_sources ${TARGET_NAME} SOURCES)
  if(_tip_target_sources MATCHES "-NOTFOUND$")
    set(_tip_target_sources "")
  endif()
  get_target_property(_tip_target_interface_sources ${TARGET_NAME} INTERFACE_SOURCES)
  if(_tip_target_interface_sources MATCHES "-NOTFOUND$")
    set(_tip_target_interface_sources "")
  endif()
  set(_tip_candidate_sources ${_tip_target_sources} ${_tip_target_interface_sources})
  if(NOT _tip_candidate_sources)
    project_log(FATAL_ERROR "SOURCE_FILE_SET_FROM_TARGET_SOURCES found no ordinary sources on target '${TARGET_NAME}'.")
  endif()

  set(_tip_existing_source_set_files "")
  foreach(_tip_existing_source_set IN LISTS _tip_existing_source_sets)
    get_target_property(_tip_existing_source_set_entries ${TARGET_NAME} SOURCE_SET_${_tip_existing_source_set})
    foreach(_tip_existing_source_set_entry IN LISTS _tip_existing_source_set_entries)
      if(NOT _tip_existing_source_set_entry MATCHES "\\$<")
        if(IS_ABSOLUTE "${_tip_existing_source_set_entry}")
          set(_tip_existing_source_set_file "${_tip_existing_source_set_entry}")
        else()
          cmake_path(
            ABSOLUTE_PATH
            _tip_existing_source_set_entry
            BASE_DIRECTORY
            "${_tip_target_source_dir}"
            NORMALIZE
            OUTPUT_VARIABLE
            _tip_existing_source_set_file)
        endif()
        list(APPEND _tip_existing_source_set_files "${_tip_existing_source_set_file}")
      endif()
    endforeach()
  endforeach()

  set(_tip_header_extensions
      .h
      .hh
      .hpp
      .hxx
      .h++
      .inl
      .ipp
      .tpp)
  set(_tip_module_extensions .cppm .ixx .mpp .mxx)
  set(_tip_extracted_sources "")
  foreach(_tip_candidate_source IN LISTS _tip_candidate_sources)
    if("${_tip_candidate_source}" MATCHES "\\$<")
      project_log(FATAL_ERROR
                  "SOURCE_FILE_SET_FROM_TARGET_SOURCES cannot extract generator expression '${_tip_candidate_source}' from target '${TARGET_NAME}'. Add an explicit SOURCES file set instead.")
    endif()

    if(IS_ABSOLUTE "${_tip_candidate_source}")
      cmake_path(NORMAL_PATH _tip_candidate_source OUTPUT_VARIABLE _tip_candidate_source_path)
    else()
      cmake_path(
        ABSOLUTE_PATH
        _tip_candidate_source
        BASE_DIRECTORY
        "${_tip_target_source_dir}"
        NORMALIZE
        OUTPUT_VARIABLE
        _tip_candidate_source_path)
    endif()

    cmake_path(IS_PREFIX _tip_target_source_dir "${_tip_candidate_source_path}" NORMALIZE _tip_candidate_in_source_tree)
    cmake_path(IS_PREFIX _tip_target_binary_dir "${_tip_candidate_source_path}" NORMALIZE _tip_candidate_in_binary_tree)
    if(NOT _tip_candidate_in_source_tree AND NOT _tip_candidate_in_binary_tree)
      project_log(FATAL_ERROR "SOURCE_FILE_SET_FROM_TARGET_SOURCES source '${_tip_candidate_source}' on target '${TARGET_NAME}' is outside the target source and binary directories.")
    endif()

    get_filename_component(_tip_candidate_extension "${_tip_candidate_source_path}" LAST_EXT)
    string(TOLOWER "${_tip_candidate_extension}" _tip_candidate_extension)
    if(_tip_candidate_extension IN_LIST _tip_header_extensions)
      project_log(FATAL_ERROR "SOURCE_FILE_SET_FROM_TARGET_SOURCES source '${_tip_candidate_source}' on target '${TARGET_NAME}' is a header. Keep headers in a HEADERS file set.")
    endif()
    if(_tip_candidate_extension IN_LIST _tip_module_extensions)
      project_log(FATAL_ERROR "SOURCE_FILE_SET_FROM_TARGET_SOURCES source '${_tip_candidate_source}' on target '${TARGET_NAME}' is a C++ module interface. Keep modules in a CXX_MODULES file set.")
    endif()

    if(NOT EXISTS "${_tip_candidate_source_path}")
      get_property(
        _tip_candidate_generated
        SOURCE "${_tip_candidate_source_path}" TARGET_DIRECTORY "${TARGET_NAME}"
        PROPERTY GENERATED)
      if(NOT _tip_candidate_generated)
        project_log(FATAL_ERROR "SOURCE_FILE_SET_FROM_TARGET_SOURCES source '${_tip_candidate_source}' on target '${TARGET_NAME}' does not exist and is not marked GENERATED.")
      endif()
    endif()

    if(_tip_candidate_source_path IN_LIST _tip_existing_source_set_files)
      project_log(FATAL_ERROR "SOURCE_FILE_SET_FROM_TARGET_SOURCES source '${_tip_candidate_source}' on target '${TARGET_NAME}' is already in an explicit source file set.")
    endif()
    if(NOT _tip_candidate_source_path IN_LIST _tip_extracted_sources)
      list(APPEND _tip_extracted_sources "${_tip_candidate_source_path}")
    endif()
  endforeach()

  if(NOT _tip_extracted_sources)
    project_log(FATAL_ERROR "SOURCE_FILE_SET_FROM_TARGET_SOURCES found no extractable sources on target '${TARGET_NAME}'.")
  endif()

  set(_tip_source_base_dirs "${_tip_target_source_dir}" "${_tip_target_binary_dir}")
  cmake_path(IS_PREFIX _tip_target_source_dir "${_tip_target_binary_dir}" NORMALIZE _tip_source_dir_contains_binary_dir)
  cmake_path(IS_PREFIX _tip_target_binary_dir "${_tip_target_source_dir}" NORMALIZE _tip_binary_dir_contains_source_dir)
  if(_tip_source_dir_contains_binary_dir)
    set(_tip_source_base_dirs "${_tip_target_source_dir}")
  elseif(_tip_binary_dir_contains_source_dir)
    set(_tip_source_base_dirs "${_tip_target_binary_dir}")
  endif()

  set(_tip_installed_relative_paths "")
  set(_tip_installed_relative_path_sources "")
  foreach(_tip_extracted_source IN LISTS _tip_extracted_sources)
    set(_tip_installed_relative_path "")
    foreach(_tip_source_base_dir IN LISTS _tip_source_base_dirs)
      cmake_path(IS_PREFIX _tip_source_base_dir "${_tip_extracted_source}" NORMALIZE _tip_source_in_base_dir)
      if(_tip_source_in_base_dir)
        set(_tip_source_path "${_tip_extracted_source}")
        cmake_path(RELATIVE_PATH _tip_source_path BASE_DIRECTORY "${_tip_source_base_dir}" OUTPUT_VARIABLE _tip_installed_relative_path)
        break()
      endif()
    endforeach()

    if("${_tip_installed_relative_path}" STREQUAL "")
      project_log(FATAL_ERROR "SOURCE_FILE_SET_FROM_TARGET_SOURCES could not map source '${_tip_extracted_source}' on target '${TARGET_NAME}' to an installed relative path.")
    endif()

    list(FIND _tip_installed_relative_paths "${_tip_installed_relative_path}" _tip_installed_relative_path_index)
    if(NOT _tip_installed_relative_path_index EQUAL -1)
      list(GET _tip_installed_relative_path_sources ${_tip_installed_relative_path_index} _tip_colliding_source)
      project_log(
        FATAL_ERROR
        "SOURCE_FILE_SET_FROM_TARGET_SOURCES sources '${_tip_colliding_source}' and '${_tip_extracted_source}' on target '${TARGET_NAME}' have the same installed relative path '${_tip_installed_relative_path}'."
      )
    endif()
    list(APPEND _tip_installed_relative_paths "${_tip_installed_relative_path}")
    list(APPEND _tip_installed_relative_path_sources "${_tip_extracted_source}")
  endforeach()

  target_sources(
    ${TARGET_NAME}
    INTERFACE FILE_SET
              ${FILE_SET_NAME}
              TYPE
              SOURCES
              BASE_DIRS
              ${_tip_source_base_dirs}
              FILES
              ${_tip_extracted_sources})

  # Raw INTERFACE_SOURCES cannot contain build-tree paths in an exported target.
  # The file set above is their relocatable exported representation.
  set_property(TARGET ${TARGET_NAME} PROPERTY INTERFACE_SOURCES "")
endfunction()

function(_tip_store_export_property EXPORT_PROPERTY_PREFIX EXPORT_NAME PROPERTY_SUFFIX VALUE DESCRIPTION)
  get_property(_tip_existing GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_${PROPERTY_SUFFIX}")

  # An explicitly empty namespace is meaningful and must agree across the export.
  if(PROPERTY_SUFFIX STREQUAL "NAMESPACE")
    get_property(
      _tip_namespace_set GLOBAL
      PROPERTY "${EXPORT_PROPERTY_PREFIX}_${PROPERTY_SUFFIX}"
      SET)
    if(_tip_namespace_set AND NOT "${_tip_existing}" STREQUAL "${VALUE}")
      project_log(FATAL_ERROR "Conflicting ${DESCRIPTION} for export '${EXPORT_NAME}': '${_tip_existing}' vs '${VALUE}'")
    endif()
    set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_${PROPERTY_SUFFIX}" "${VALUE}")
    return()
  endif()

  if(NOT DEFINED _tip_existing OR "${_tip_existing}" STREQUAL "")
    set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_${PROPERTY_SUFFIX}" "${VALUE}")
    return()
  endif()

  if(NOT "${VALUE}" STREQUAL "" AND NOT "${_tip_existing}" STREQUAL "${VALUE}")
    project_log(FATAL_ERROR "Conflicting ${DESCRIPTION} for export '${EXPORT_NAME}': '${_tip_existing}' vs '${VALUE}'")
  endif()
endfunction()

function(_tip_append_export_property_unique EXPORT_PROPERTY_PREFIX PROPERTY_SUFFIX)
  set(_tip_values ${ARGN})
  list(LENGTH _tip_values _tip_values_count)
  if(_tip_values_count EQUAL 0)
    return()
  endif()

  get_property(_tip_existing GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_${PROPERTY_SUFFIX}")
  set(_tip_updated ${_tip_existing} ${_tip_values})
  list(REMOVE_DUPLICATES _tip_updated)
  set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_${PROPERTY_SUFFIX}" "${_tip_updated}")
endfunction()

function(_tip_derive_cps_compat_version OUT_VAR VERSION COMPATIBILITY VERSION_SCHEMA)
  set(_tip_compat_version "")

  if(NOT "${VERSION_SCHEMA}" STREQUAL "" AND NOT "${VERSION_SCHEMA}" STREQUAL "simple")
    set(${OUT_VAR}
        ""
        PARENT_SCOPE)
    return()
  endif()

  if("${COMPATIBILITY}" STREQUAL "ExactVersion"
     OR "${COMPATIBILITY}" STREQUAL "SamePatchVersion"
     OR "${COMPATIBILITY}" STREQUAL "SameFullVersion")
    set(${OUT_VAR}
        ""
        PARENT_SCOPE)
    return()
  endif()

  if("${COMPATIBILITY}" STREQUAL "AnyNewerVersion")
    set(_tip_compat_version "0.0.0")
  elseif("${VERSION}" MATCHES "^([0-9]+)(\\.([0-9]+))?(\\.([0-9]+))?.*$")
    set(_tip_major "${CMAKE_MATCH_1}")
    set(_tip_minor "${CMAKE_MATCH_3}")
    if(_tip_minor STREQUAL "")
      set(_tip_minor "0")
    endif()

    if("${COMPATIBILITY}" STREQUAL "SameMajorVersion")
      set(_tip_compat_version "${_tip_major}.0.0")
    elseif("${COMPATIBILITY}" STREQUAL "SameMinorVersion")
      set(_tip_compat_version "${_tip_major}.${_tip_minor}.0")
    elseif("${COMPATIBILITY}" STREQUAL "SemanticVersion")
      if(_tip_major EQUAL 0)
        set(_tip_compat_version "0.${_tip_minor}.0")
      else()
        set(_tip_compat_version "${_tip_major}.0.0")
      endif()
    endif()
  endif()

  set(${OUT_VAR}
      "${_tip_compat_version}"
      PARENT_SCOPE)
endfunction()

function(_tip_is_cmake_boolean_literal OUT_VAR VALUE)
  string(TOUPPER "${VALUE}" _tip_upper_value)

  if("${_tip_upper_value}" MATCHES "^(0|1|ON|OFF|YES|NO|TRUE|FALSE|Y|N|IGNORE|NOTFOUND)$" OR "${_tip_upper_value}" MATCHES ".*-NOTFOUND$")
    set(${OUT_VAR}
        TRUE
        PARENT_SCOPE)
  else()
    set(${OUT_VAR}
        FALSE
        PARENT_SCOPE)
  endif()
endfunction()

function(_tip_validate_sbom_activation EXPORT_NAME)
  if(CMAKE_VERSION VERSION_LESS "4.3")
    project_log(FATAL_ERROR "SBOM metadata requires CMake 4.3 or newer because it uses install(SBOM).")
  endif()

  # CMake 4.5 provides install(SBOM) as a stable command; only 4.3 and 4.4 gate it behind an experiment.
  if(CMAKE_VERSION VERSION_GREATER_EQUAL "4.5")
    return()
  endif()

  if(NOT DEFINED CMAKE_EXPERIMENTAL_GENERATE_SBOM OR "${CMAKE_EXPERIMENTAL_GENERATE_SBOM}" STREQUAL "")
    project_log(FATAL_ERROR "SBOM metadata for export '${EXPORT_NAME}' requires CMAKE_EXPERIMENTAL_GENERATE_SBOM to be set to the activation value for this CMake version.")
  endif()

  _tip_is_cmake_boolean_literal(_tip_sbom_activation_is_boolean "${CMAKE_EXPERIMENTAL_GENERATE_SBOM}")
  if(_tip_sbom_activation_is_boolean)
    project_log(FATAL_ERROR "SBOM metadata for export '${EXPORT_NAME}' requires CMAKE_EXPERIMENTAL_GENERATE_SBOM " "to be set to the activation value for this CMake version, not a boolean toggle "
                "such as '${CMAKE_EXPERIMENTAL_GENERATE_SBOM}'.")
  endif()
endfunction()

function(_tip_resolve_sbom_export_metadata EXPORT_NAME OUT_PREFIX)
  set(_tip_export_property_prefix "_CMAKE_PACKAGE_EXPORT_${EXPORT_NAME}")
  foreach(
    _tip_property IN
    ITEMS VERSION
          VERSION_EXPLICIT
          SBOM_NAME
          SBOM_PROJECT
          SBOM_DESTINATION
          SBOM_VERSION
          SBOM_VERSION_EXPLICIT
          SBOM_INHERITED_VERSION
          SBOM_LICENSE
          SBOM_DEFAULT_LICENSE
          SBOM_INHERITED_LICENSE
          SBOM_DESCRIPTION
          SBOM_INHERITED_DESCRIPTION
          SBOM_HOMEPAGE_URL
          SBOM_INHERITED_HOMEPAGE_URL
          SBOM_PACKAGE_URL
          SBOM_FORMAT
          SBOM_METADATA_MODE
          SBOM_EXPERIMENTAL_VALUE)
    get_property(_tip_${_tip_property} GLOBAL PROPERTY "${_tip_export_property_prefix}_${_tip_property}")
  endforeach()

  if("${_tip_SBOM_NAME}" STREQUAL "")
    set(_tip_SBOM_NAME "${EXPORT_NAME}")
  endif()

  set(_tip_effective_version "")
  if(_tip_SBOM_VERSION_EXPLICIT)
    set(_tip_effective_version "${_tip_SBOM_VERSION}")
  elseif(_tip_VERSION_EXPLICIT)
    set(_tip_effective_version "${_tip_VERSION}")
  elseif(NOT "${_tip_SBOM_INHERITED_VERSION}" STREQUAL "")
    set(_tip_effective_version "${_tip_SBOM_INHERITED_VERSION}")
  elseif("${_tip_SBOM_PROJECT}" STREQUAL "")
    set(_tip_effective_version "${_tip_VERSION}")
  endif()

  set(_tip_effective_license "${_tip_SBOM_LICENSE}")
  if("${_tip_effective_license}" STREQUAL "")
    set(_tip_effective_license "${_tip_SBOM_INHERITED_LICENSE}")
  endif()

  # CMake 4.5 project inheritance uses the project SPDX_LICENSE for both the document data license
  # and the declared license of targets without SPDX_LICENSE. Mirror that for the explicit snapshot.
  set(_tip_effective_default_license "${_tip_SBOM_DEFAULT_LICENSE}")
  if("${_tip_effective_default_license}" STREQUAL "" AND CMAKE_VERSION VERSION_GREATER_EQUAL "4.5")
    set(_tip_effective_default_license "${_tip_SBOM_INHERITED_LICENSE}")
  endif()

  set(_tip_effective_description "${_tip_SBOM_DESCRIPTION}")
  if("${_tip_effective_description}" STREQUAL "")
    set(_tip_effective_description "${_tip_SBOM_INHERITED_DESCRIPTION}")
  endif()

  set(_tip_effective_homepage_url "${_tip_SBOM_HOMEPAGE_URL}")
  if("${_tip_effective_homepage_url}" STREQUAL "")
    set(_tip_effective_homepage_url "${_tip_SBOM_INHERITED_HOMEPAGE_URL}")
  endif()

  set(${OUT_PREFIX}_NAME
      "${_tip_SBOM_NAME}"
      PARENT_SCOPE)
  set(${OUT_PREFIX}_DESTINATION
      "${_tip_SBOM_DESTINATION}"
      PARENT_SCOPE)
  set(${OUT_PREFIX}_VERSION
      "${_tip_effective_version}"
      PARENT_SCOPE)
  set(${OUT_PREFIX}_LICENSE
      "${_tip_effective_license}"
      PARENT_SCOPE)
  set(${OUT_PREFIX}_DEFAULT_LICENSE
      "${_tip_effective_default_license}"
      PARENT_SCOPE)
  set(${OUT_PREFIX}_DESCRIPTION
      "${_tip_effective_description}"
      PARENT_SCOPE)
  set(${OUT_PREFIX}_HOMEPAGE_URL
      "${_tip_effective_homepage_url}"
      PARENT_SCOPE)
  set(${OUT_PREFIX}_PACKAGE_URL
      "${_tip_SBOM_PACKAGE_URL}"
      PARENT_SCOPE)
  set(${OUT_PREFIX}_FORMAT
      "${_tip_SBOM_FORMAT}"
      PARENT_SCOPE)
  set(${OUT_PREFIX}_METADATA_MODE
      "${_tip_SBOM_METADATA_MODE}"
      PARENT_SCOPE)
  set(${OUT_PREFIX}_EXPERIMENTAL_VALUE
      "${_tip_SBOM_EXPERIMENTAL_VALUE}"
      PARENT_SCOPE)
endfunction()

function(_tip_finalize_all_sboms)
  get_property(_tip_sboms_finalized GLOBAL PROPERTY "_TIP_SBOMS_FINALIZED")
  if(_tip_sboms_finalized)
    return()
  endif()

  get_property(_tip_sbom_group_hashes GLOBAL PROPERTY "_TIP_SBOM_GROUP_HASHES")
  foreach(_tip_sbom_group_hash IN LISTS _tip_sbom_group_hashes)
    get_property(_tip_sbom_name GLOBAL PROPERTY "_TIP_SBOM_GROUP_${_tip_sbom_group_hash}_NAME")
    get_property(_tip_sbom_exports GLOBAL PROPERTY "_TIP_SBOM_GROUP_${_tip_sbom_group_hash}_EXPORTS")
    list(REMOVE_DUPLICATES _tip_sbom_exports)

    foreach(_tip_sbom_export IN LISTS _tip_sbom_exports)
      get_property(_tip_export_finalized GLOBAL PROPERTY "_CMAKE_PACKAGE_EXPORT_${_tip_sbom_export}_FINALIZED")
      if(NOT _tip_export_finalized)
        finalize_package(EXPORT_NAME "${_tip_sbom_export}")
      endif()
    endforeach()

    list(GET _tip_sbom_exports 0 _tip_reference_export)
    _tip_resolve_sbom_export_metadata("${_tip_reference_export}" _tip_reference)

    foreach(_tip_sbom_export IN LISTS _tip_sbom_exports)
      _tip_resolve_sbom_export_metadata("${_tip_sbom_export}" _tip_candidate)
      foreach(
        _tip_field IN
        ITEMS NAME
              DESTINATION
              VERSION
              LICENSE
              DEFAULT_LICENSE
              DESCRIPTION
              HOMEPAGE_URL
              PACKAGE_URL
              FORMAT
              METADATA_MODE
              EXPERIMENTAL_VALUE)
        if(NOT "${_tip_candidate_${_tip_field}}" STREQUAL "${_tip_reference_${_tip_field}}")
          string(REPLACE "_" " " _tip_field_description "${_tip_field}")
          string(TOLOWER "${_tip_field_description}" _tip_field_description)
          project_log(
            FATAL_ERROR
            "Conflicting SBOM ${_tip_field_description} for SBOM '${_tip_sbom_name}' across exports '${_tip_reference_export}' and '${_tip_sbom_export}': '${_tip_reference_${_tip_field}}' vs '${_tip_candidate_${_tip_field}}'."
          )
        endif()
      endforeach()
    endforeach()

    # Restore the call-time activation value for the experimental CMake 4.3 and 4.4 command.
    if(CMAKE_VERSION VERSION_LESS "4.5")
      set(CMAKE_EXPERIMENTAL_GENERATE_SBOM "${_tip_reference_EXPERIMENTAL_VALUE}")
    endif()
    _tip_validate_sbom_activation("${_tip_reference_export}")

    if(CMAKE_VERSION VERSION_GREATER_EQUAL "4.4")
      set(_tip_sbom_args SBOM "${_tip_sbom_name}" EXPORTS ${_tip_sbom_exports})
    else()
      list(GET _tip_sbom_exports 0 _tip_sbom_export)
      set(_tip_sbom_args SBOM "${_tip_sbom_name}" EXPORT "${_tip_sbom_export}")
    endif()
    list(APPEND _tip_sbom_args NO_PROJECT_METADATA)

    # CMake 4.5 names the document license DATA_LICENSE; CMake 4.3 and 4.4 call the same field LICENSE.
    set(_tip_sbom_license_keyword LICENSE)
    if(CMAKE_VERSION VERSION_GREATER_EQUAL "4.5")
      set(_tip_sbom_license_keyword DATA_LICENSE)
    endif()

    foreach(
      _tip_field IN
      ITEMS DESTINATION
            VERSION
            LICENSE
            DEFAULT_LICENSE
            DESCRIPTION
            HOMEPAGE_URL
            PACKAGE_URL
            FORMAT)
      set(_tip_keyword "${_tip_field}")
      if(_tip_field STREQUAL "LICENSE")
        set(_tip_keyword "${_tip_sbom_license_keyword}")
      endif()
      if(NOT "${_tip_reference_${_tip_field}}" STREQUAL "")
        list(APPEND _tip_sbom_args "${_tip_keyword}" "${_tip_reference_${_tip_field}}")
      endif()
    endforeach()

    install(${_tip_sbom_args})
    project_log(STATUS "SBOM '${_tip_sbom_name}' is ready for exports: [${_tip_sbom_exports}]")
  endforeach()

  set_property(GLOBAL PROPERTY "_TIP_SBOMS_FINALIZED" TRUE)
endfunction()

function(_tip_component_dependency_property_name OUT_VAR EXPORT_PROPERTY_PREFIX COMPONENT_NAME)
  string(SHA256 _tip_component_hash "${COMPONENT_NAME}")
  set(${OUT_VAR}
      "${EXPORT_PROPERTY_PREFIX}_COMPONENT_DEPENDENCY_${_tip_component_hash}"
      PARENT_SCOPE)
endfunction()

function(_tip_cpack_component_dependency_property_name OUT_VAR COMPONENT_NAME)
  string(SHA256 _tip_component_hash "${COMPONENT_NAME}")
  set(${OUT_VAR}
      "_TIP_CPACK_COMPONENT_DEPENDENCY_${_tip_component_hash}"
      PARENT_SCOPE)
endfunction()

function(_tip_append_cpack_component_dependencies COMPONENT_NAME)
  set(_tip_dependencies ${ARGN})
  if(NOT _tip_dependencies)
    return()
  endif()

  list(REMOVE_ITEM _tip_dependencies "${COMPONENT_NAME}")
  list(REMOVE_DUPLICATES _tip_dependencies)
  if(NOT _tip_dependencies)
    return()
  endif()

  _tip_cpack_component_dependency_property_name(_tip_component_dependency_property "${COMPONENT_NAME}")
  get_property(_tip_existing_dependencies GLOBAL PROPERTY "${_tip_component_dependency_property}")
  set(_tip_updated_dependencies ${_tip_existing_dependencies} ${_tip_dependencies})
  list(REMOVE_ITEM _tip_updated_dependencies "${COMPONENT_NAME}")
  list(REMOVE_DUPLICATES _tip_updated_dependencies)
  set_property(GLOBAL PROPERTY "${_tip_component_dependency_property}" "${_tip_updated_dependencies}")
endfunction()

function(_tip_dependency_keywords out_var)
  set(${out_var}
      "REQUIRED;COMPONENTS;OPTIONAL_COMPONENTS;CONFIG;MODULE;QUIET;EXACT;NO_MODULE;GLOBAL;NO_POLICY_SCOPE;REGISTRY_VIEW;BYPASS_PROVIDER;UNWIND_INCLUDE;NAMES;CONFIGS;HINTS;PATHS;PATH_SUFFIXES;NO_DEFAULT_PATH;NO_PACKAGE_ROOT_PATH;NO_CMAKE_PATH;NO_CMAKE_ENVIRONMENT_PATH;NO_SYSTEM_ENVIRONMENT_PATH;NO_CMAKE_PACKAGE_REGISTRY;NO_CMAKE_SYSTEM_PATH;NO_CMAKE_SYSTEM_PACKAGE_REGISTRY;CMAKE_FIND_ROOT_PATH_BOTH;ONLY_CMAKE_FIND_ROOT_PATH;NO_CMAKE_FIND_ROOT_PATH"
      PARENT_SCOPE)
endfunction()

function(_tip_find_package_expression_without_required OUT_VAR DEPENDENCY_EXPRESSION)
  # Keep the original CMake quoting and escapes when emitting the consumer call.
  string(REGEX MATCHALL "\"([^\"\\\\]|\\\\.)*\"|([^ \t\r\n\"\\\\]|\\\\.)+" _tip_dependency_args "${DEPENDENCY_EXPRESSION}")
  _tip_dependency_keywords(keywords)
  set(_tip_optional_dependency_args "")
  set(after_required FALSE)

  foreach(arg IN LISTS _tip_dependency_args)
    if(arg STREQUAL "REQUIRED")
      set(after_required TRUE)
      continue()
    endif()

    # REQUIRED may introduce an implicit component list.
    if(after_required AND NOT arg IN_LIST keywords)
      list(APPEND _tip_optional_dependency_args COMPONENTS)
    endif()
    set(after_required FALSE)
    list(APPEND _tip_optional_dependency_args "${arg}")
  endforeach()

  string(JOIN " " _tip_optional_dependency_expression ${_tip_optional_dependency_args})
  set(${OUT_VAR}
      "${_tip_optional_dependency_expression}"
      PARENT_SCOPE)
endfunction()

function(_tip_find_package_expression_package_name OUT_VAR DEPENDENCY_EXPRESSION)
  separate_arguments(_tip_dependency_args UNIX_COMMAND "${DEPENDENCY_EXPRESSION}")
  list(GET _tip_dependency_args 0 _tip_dependency_package_name)
  set(${OUT_VAR}
      "${_tip_dependency_package_name}"
      PARENT_SCOPE)
endfunction()

# ~~~
# Register one target for deferred package finalization.
#
# This legacy implementation entry point validates and stores target metadata for
# target_install_package(). It is not public API.
#
# Internal signature:
#   target_prepare_package(TARGET_NAME
#     NAMESPACE <namespace>
#     ALIAS_NAME <alias_name>
#     VERSION <version>
#     COMPATIBILITY <compatibility>
#     ARCH_INDEPENDENT
#     EXPORT_NAME <export_name>
#     CONFIG_TEMPLATE <template_path>
#     INCLUDE_DESTINATION <include_dest>
#     MODULE_DESTINATION <module_dest>
#     SOURCE_DESTINATION <source_dest>
#     SOURCE_FILE_SET_FROM_TARGET_SOURCES <file_set>
#     SOURCE_FILE_SET_PROPERTIES <file_set> <property> <boolean> [...]
#     CMAKE_CONFIG_DESTINATION <config_dest>
#     COMPONENT <component>
#     DEBUG_POSTFIX <postfix>
#     ADDITIONAL_FILES <files...>
#     ADDITIONAL_FILES_BUILD_DEPENDS <targets-or-files...>
#     ADDITIONAL_FILES_DESTINATION <dest>
#     ADDITIONAL_TARGETS <targets...>
#     PUBLIC_DEPENDENCIES <deps...>
#     INCLUDE_ON_FIND_PACKAGE <files...>
#     COMPONENT_DEPENDENCIES <component> <deps...> [<component> <deps...>]...
#     CPS
#     CPS_PACKAGE_NAME <package_name>
#     CPS_PROJECT <project_name>
#     CPS_NO_PROJECT_METADATA
#     CPS_APPENDIX <appendix_name>
#     CPS_DESTINATION <destination>
#     CPS_LOWER_CASE_FILE
#     CPS_VERSION <version>
#     CPS_COMPAT_VERSION <version>
#     CPS_VERSION_SCHEMA <schema>
#     CPS_DEFAULT_TARGETS <targets...>
#     CPS_DEFAULT_CONFIGURATIONS <configs...>
#     CPS_LICENSE <license>
#     CPS_DEFAULT_LICENSE <license>
#     CPS_DESCRIPTION <description>
#     CPS_HOMEPAGE_URL <url>
#     CPS_PERMISSIONS <permissions...>
#     CPS_CONFIGURATIONS <configs...>
#     CPS_CXX_MODULES_DIRECTORY <directory>
#     CPS_COMPONENT <component>
#     CPS_EXCLUDE_FROM_ALL
#     SBOM
#     SBOM_NAME <sbom_name>
#     SBOM_PROJECT <project_name>
#     SBOM_NO_PROJECT_METADATA
#     SBOM_DESTINATION <destination>
#     SBOM_VERSION <version>
#     SBOM_LICENSE <license>
#     SBOM_DEFAULT_LICENSE <license>
#     SBOM_DESCRIPTION <description>
#     SBOM_HOMEPAGE_URL <url>
#     SBOM_PACKAGE_URL <url>
#     SBOM_FORMAT <format>)
#
# SBOM on CMake 4.3 and 4.4 requires CMAKE_EXPERIMENTAL_GENERATE_SBOM.
#
# See target_install_package() for parameter descriptions.
# CONFIG_TEMPLATE resolution source of truth:
# docs/template_resolution.md#source-of-truth
# ~~~
function(target_prepare_package _tip_target_name)
  # Capture caller substitutions before nonreserved implementation locals shadow their names.
  # Only inspect the two routing arguments here; the complete parser below validates them.
  set(_tip_registration_export "${_tip_target_name}")
  set(_tip_registration_template "")
  set(_tip_registration_index 1)
  while(_tip_registration_index LESS ARGC)
    set(_tip_registration_keyword "${ARGV${_tip_registration_index}}")
    math(EXPR _tip_registration_index "${_tip_registration_index} + 1")
    if(_tip_registration_keyword STREQUAL "EXPORT_NAME")
      set(_tip_registration_export "${ARGV${_tip_registration_index}}")
    elseif(_tip_registration_keyword STREQUAL "CONFIG_TEMPLATE")
      set(_tip_registration_template "${ARGV${_tip_registration_index}}")
    endif()
  endwhile()
  if(NOT _tip_registration_export)
    set(_tip_registration_export "${_tip_target_name}")
  endif()
  if(_tip_registration_template)
    _tip_resolve_absolute_paths(_tip_registration_template "${CMAKE_CURRENT_SOURCE_DIR}" "${_tip_registration_template}")
    if(EXISTS "${_tip_registration_template}")
      _tip_capture_config_template_context("_CMAKE_PACKAGE_EXPORT_${_tip_registration_export}" "${_tip_registration_template}")
    endif()
  endif()

  set(TARGET_NAME "${_tip_target_name}")

  # Check for deprecated parameters BEFORE parsing
  if("RUNTIME_COMPONENT" IN_LIST ARGN OR "DEVELOPMENT_COMPONENT" IN_LIST ARGN)
    message(FATAL_ERROR "RUNTIME_COMPONENT and DEVELOPMENT_COMPONENT parameters are deprecated. "
                        "Use COMPONENT instead to name runtime files. Development files are installed in the shared Development component.")
  endif()

  # Parse function arguments
  set(options
      DISABLE_RPATH
      ARCH_INDEPENDENT
      CPS
      CPS_NO_PROJECT_METADATA
      CPS_LOWER_CASE_FILE
      CPS_EXCLUDE_FROM_ALL
      SBOM
      SBOM_NO_PROJECT_METADATA)
  set(oneValueArgs
      NAMESPACE
      ALIAS_NAME
      VERSION
      COMPATIBILITY
      EXPORT_NAME
      CONFIG_TEMPLATE
      INCLUDE_DESTINATION
      MODULE_DESTINATION
      SOURCE_DESTINATION
      SOURCE_FILE_SET_FROM_TARGET_SOURCES
      SOURCE_LIBRARY_TYPE
      SOURCE_LIBRARY_ALIAS
      CMAKE_CONFIG_DESTINATION
      COMPONENT
      DEBUG_POSTFIX
      ADDITIONAL_FILES_DESTINATION
      LAYOUT
      CPS_PACKAGE_NAME
      CPS_PROJECT
      CPS_APPENDIX
      CPS_DESTINATION
      CPS_VERSION
      CPS_COMPAT_VERSION
      CPS_VERSION_SCHEMA
      CPS_LICENSE
      CPS_DEFAULT_LICENSE
      CPS_DESCRIPTION
      CPS_HOMEPAGE_URL
      CPS_CXX_MODULES_DIRECTORY
      CPS_COMPONENT
      SBOM_NAME
      SBOM_PROJECT
      SBOM_DESTINATION
      SBOM_VERSION
      SBOM_LICENSE
      SBOM_DEFAULT_LICENSE
      SBOM_DESCRIPTION
      SBOM_HOMEPAGE_URL
      SBOM_PACKAGE_URL
      SBOM_FORMAT)
  set(multiValueArgs
      ADDITIONAL_FILES
      ADDITIONAL_FILES_COMPONENTS
      ADDITIONAL_FILES_BUILD_DEPENDS
      ADDITIONAL_TARGETS
      PUBLIC_DEPENDENCIES
      INCLUDE_ON_FIND_PACKAGE
      PUBLIC_CMAKE_FILES
      COMPONENT_DEPENDENCIES
      SOURCE_FILE_SET_PROPERTIES
      CPS_DEFAULT_TARGETS
      CPS_DEFAULT_CONFIGURATIONS
      CPS_PERMISSIONS
      CPS_CONFIGURATIONS)
  # Function calls share the caller's policy scope, so keep CMP0174 NEW private to this parse.
  cmake_policy(PUSH)
  if(POLICY CMP0174)
    cmake_policy(SET CMP0174 NEW)
  endif()
  cmake_parse_arguments(PARSE_ARGV 1 ARG "${options}" "${oneValueArgs}" "${multiValueArgs}")
  cmake_policy(POP)
  if(ARG_UNPARSED_ARGUMENTS)
    project_log(FATAL_ERROR "Unknown arguments for target_install_package('${TARGET_NAME}'): ${ARG_UNPARSED_ARGUMENTS}")
  endif()

  # CMake 3.25 cannot distinguish an explicit empty one-value argument via PARSE_ARGV alone.
  # Inspect the original arguments to reject missing values while preserving explicit empties.
  set(_tip_keywords ${options} ${oneValueArgs} ${multiValueArgs})
  set(_tip_argument_index 1)
  while(_tip_argument_index LESS ARGC)
    set(_tip_keyword "${ARGV${_tip_argument_index}}")
    math(EXPR _tip_argument_index "${_tip_argument_index} + 1")
    if(_tip_keyword IN_LIST oneValueArgs)
      set(_tip_value "${ARGV${_tip_argument_index}}")
      if(_tip_argument_index GREATER_EQUAL ARGC OR _tip_value IN_LIST _tip_keywords)
        project_log(FATAL_ERROR "Keyword '${_tip_keyword}' requires a value for target_install_package('${TARGET_NAME}').")
      endif()
      if(_tip_keyword STREQUAL "VERSION" AND "${_tip_value}" STREQUAL "")
        project_log(FATAL_ERROR "Keyword 'VERSION' requires a nonempty value for target_install_package('${TARGET_NAME}').")
      endif()
      set("ARG_${_tip_keyword}" "${_tip_value}")
      list(REMOVE_ITEM ARG_KEYWORDS_MISSING_VALUES "${_tip_keyword}")
      math(EXPR _tip_argument_index "${_tip_argument_index} + 1")
    endif()
  endwhile()
  if(ARG_KEYWORDS_MISSING_VALUES)
    project_log(FATAL_ERROR "Keywords require values for target_install_package('${TARGET_NAME}'): ${ARG_KEYWORDS_MISSING_VALUES}")
  endif()

  # Store DISABLE_RPATH as a target property for later use
  if(ARG_DISABLE_RPATH)
    set_target_properties(${TARGET_NAME} PROPERTIES TARGET_INSTALL_PACKAGE_DISABLE_RPATH TRUE)
  endif()

  # Handle backward compatibility: PUBLIC_CMAKE_FILES -> INCLUDE_ON_FIND_PACKAGE
  if(ARG_PUBLIC_CMAKE_FILES)
    if(ARG_INCLUDE_ON_FIND_PACKAGE)
      project_log(FATAL_ERROR "Cannot specify both PUBLIC_CMAKE_FILES and INCLUDE_ON_FIND_PACKAGE. Use INCLUDE_ON_FIND_PACKAGE instead.")
    endif()
    set(ARG_INCLUDE_ON_FIND_PACKAGE ${ARG_PUBLIC_CMAKE_FILES})
    project_log(DEBUG "  Using deprecated PUBLIC_CMAKE_FILES parameter. Consider migrating to INCLUDE_ON_FIND_PACKAGE.")
  endif()

  # Check if target exists
  if(NOT TARGET ${TARGET_NAME})
    project_log(FATAL_ERROR "Target '${TARGET_NAME}' does not exist.")
  endif()

  # Validate additional targets
  if(ARG_ADDITIONAL_TARGETS)
    foreach(ADD_TARGET ${ARG_ADDITIONAL_TARGETS})
      if(NOT TARGET ${ADD_TARGET})
        project_log(FATAL_ERROR "Additional target '${ADD_TARGET}' does not exist.")
      endif()
    endforeach()
    project_log(DEBUG "  Including additional targets in export: ${ARG_ADDITIONAL_TARGETS}")
  endif()

  project_log(DEBUG "Preparing installation for '${TARGET_NAME}'...")

  # Resolve install layout for this target Priority: per-target LAYOUT > global TIP_INSTALL_LAYOUT (cache) > Filesystem Hierarchy Standard (FHS, system package conventions)
  set(_tip_layout "")
  if(ARG_LAYOUT)
    set(_tip_layout "${ARG_LAYOUT}")
  elseif(DEFINED TIP_INSTALL_LAYOUT)
    set(_tip_layout "${TIP_INSTALL_LAYOUT}")
  else()
    set(_tip_layout "fhs")
  endif()
  string(TOLOWER "${_tip_layout}" _tip_layout)
  set_target_properties(${TARGET_NAME} PROPERTIES TARGET_INSTALL_PACKAGE_LAYOUT "${_tip_layout}")
  project_log(DEBUG "  Install layout for '${TARGET_NAME}': ${_tip_layout}")

  set(_tip_version_explicit FALSE)
  if(NOT "${ARG_VERSION}" STREQUAL "")
    set(_tip_version_explicit TRUE)
  endif()
  set(_tip_cps_version_explicit FALSE)
  if(NOT "${ARG_CPS_VERSION}" STREQUAL "")
    set(_tip_cps_version_explicit TRUE)
  endif()
  set(_tip_sbom_version_explicit FALSE)
  if(NOT "${ARG_SBOM_VERSION}" STREQUAL "")
    set(_tip_sbom_version_explicit TRUE)
  endif()

  # Handle VERSION specially since it has PROJECT_VERSION fallback logic
  if(NOT DEFINED ARG_VERSION)
    if(PROJECT_VERSION)
      set(ARG_VERSION "${PROJECT_VERSION}")
      project_log(DEBUG "  Version not provided, using PROJECT_VERSION: ${ARG_VERSION}")
    else()
      set(ARG_VERSION "0.0.0")
      project_log(WARNING "  Version not provided and PROJECT_VERSION is not set. Defaulting to 0.0.0.")
    endif()
  endif()

  # EXPORT_NAME defaults to target name
  if(NOT ARG_EXPORT_NAME)
    set(ARG_EXPORT_NAME "${TARGET_NAME}")
    project_log(DEBUG "  Export name not provided, using target name: ${ARG_EXPORT_NAME}")
  endif()

  set(_tip_alias_name_explicit FALSE)
  if(NOT "${ARG_ALIAS_NAME}" STREQUAL "")
    set(_tip_alias_name_explicit TRUE)
  endif()
  set(_tip_component_explicit FALSE)
  if(NOT "${ARG_COMPONENT}" STREQUAL "")
    set(_tip_component_explicit TRUE)
  endif()

  # ALIAS_NAME defaults to target name. If the target already has EXPORT_NAME, preserve that as the effective installed name.
  if(NOT ARG_ALIAS_NAME)
    get_target_property(_tip_existing_target_export_name ${TARGET_NAME} EXPORT_NAME)
    if(_tip_existing_target_export_name AND NOT _tip_existing_target_export_name MATCHES "-NOTFOUND$")
      set(ARG_ALIAS_NAME "${_tip_existing_target_export_name}")
      project_log(DEBUG "  Alias name not provided, using existing EXPORT_NAME: ${ARG_ALIAS_NAME}")
    else()
      set(ARG_ALIAS_NAME "${TARGET_NAME}")
      project_log(DEBUG "  Alias name not provided, using target name: ${ARG_ALIAS_NAME}")
    endif()
  endif()

  # NAMESPACE defaults to EXPORT_NAME::
  if(NOT DEFINED ARG_NAMESPACE)
    set(ARG_NAMESPACE "${ARG_EXPORT_NAME}::")
    project_log(DEBUG "  Namespace not provided, using export name: ${ARG_NAMESPACE}")
  endif()

  if(NOT "${ARG_SOURCE_LIBRARY_ALIAS}" STREQUAL "" AND "${ARG_SOURCE_LIBRARY_TYPE}" STREQUAL "")
    project_log(FATAL_ERROR "SOURCE_LIBRARY_ALIAS requires SOURCE_LIBRARY_TYPE for target '${TARGET_NAME}'.")
  endif()
  if(NOT ARG_SOURCE_LIBRARY_ALIAS)
    set(ARG_SOURCE_LIBRARY_ALIAS "${ARG_ALIAS_NAME}_source")
  endif()

  # Handle CMAKE_CONFIG_DESTINATION using EXPORT_NAME instead of TARGET_NAME
  if(NOT ARG_CMAKE_CONFIG_DESTINATION)
    if(NOT CMAKE_INSTALL_DATADIR)
      set(CMAKE_INSTALL_DATADIR "share")
    endif()
    set(ARG_CMAKE_CONFIG_DESTINATION "${CMAKE_INSTALL_DATADIR}/cmake/${ARG_EXPORT_NAME}")
    project_log(DEBUG "  CMake config destination not provided, using default: ${ARG_CMAKE_CONFIG_DESTINATION}")
  endif()

  if(NOT ARG_SOURCE_DESTINATION)
    if(NOT CMAKE_INSTALL_DATADIR)
      set(CMAKE_INSTALL_DATADIR "share")
    endif()
    set(ARG_SOURCE_DESTINATION "${CMAKE_INSTALL_DATADIR}/${ARG_EXPORT_NAME}/src")
    project_log(DEBUG "  Source destination not provided, using default: ${ARG_SOURCE_DESTINATION}")
  endif()

  # BREAKING CHANGE: Validate against deprecated component names Users should use COMPONENT instead for cleaner naming
  if(ARG_COMPONENT AND (ARG_COMPONENT STREQUAL "Runtime" OR ARG_COMPONENT STREQUAL "Development"))
    message(
      FATAL_ERROR
        "COMPONENT name '${ARG_COMPONENT}' is deprecated. " "The purpose of COMPONENT is to create meaningful component groups that differ from the default 'Runtime'/'Development'. "
        "Use COMPONENT with a descriptive name (e.g., 'Core', 'Graphics', 'Network') to separate components logically. " "If you want default behavior, simply omit the COMPONENT parameter entirely.")
  endif()

  # Set default values using the helper function (skip NAMESPACE and EXPORT_NAME as they're already handled)
  _set_default_args(
    ARG_COMPATIBILITY
    "SameMajorVersion"
    "Compatibility"
    ARG_INCLUDE_DESTINATION
    "${CMAKE_INSTALL_INCLUDEDIR}"
    "Include destination"
    ARG_MODULE_DESTINATION
    "${CMAKE_INSTALL_INCLUDEDIR}"
    "Module destination"
    ARG_ADDITIONAL_FILES_DESTINATION
    "."
    "Additional files destination")

  # Validate compatibility parameter
  set(_tip_legacy_compatibility AnyNewerVersion SameMajorVersion SameMinorVersion ExactVersion)
  set(_tip_cmake_44_compatibility SamePatchVersion SameFullVersion SemanticVersion)
  set(_tip_valid_compatibility ${_tip_legacy_compatibility})
  if(CMAKE_VERSION VERSION_GREATER_EQUAL "4.4")
    list(APPEND _tip_valid_compatibility ${_tip_cmake_44_compatibility})
  endif()

  if(NOT ARG_COMPATIBILITY IN_LIST _tip_valid_compatibility)
    if(ARG_COMPATIBILITY IN_LIST _tip_cmake_44_compatibility)
      project_log(FATAL_ERROR "COMPATIBILITY '${ARG_COMPATIBILITY}' requires CMake 4.4 or newer.")
    endif()
    project_log(FATAL_ERROR "Invalid COMPATIBILITY '${ARG_COMPATIBILITY}'. Supported values: ${_tip_valid_compatibility}")
  endif()

  if(CMAKE_VERSION VERSION_GREATER_EQUAL "4.4" AND ARG_COMPATIBILITY STREQUAL "ExactVersion")
    message(DEPRECATION "COMPATIBILITY ExactVersion is deprecated by CMake 4.4. Use SamePatchVersion to ignore tweak, or SameFullVersion to require every version component to match.")
  endif()

  set(_tip_cps_specific_requested FALSE)
  foreach(
    _tip_cps_arg IN
    ITEMS ARG_CPS_PACKAGE_NAME
          ARG_CPS_PROJECT
          ARG_CPS_APPENDIX
          ARG_CPS_DESTINATION
          ARG_CPS_VERSION
          ARG_CPS_COMPAT_VERSION
          ARG_CPS_VERSION_SCHEMA
          ARG_CPS_DEFAULT_TARGETS
          ARG_CPS_DEFAULT_CONFIGURATIONS
          ARG_CPS_LICENSE
          ARG_CPS_DEFAULT_LICENSE
          ARG_CPS_DESCRIPTION
          ARG_CPS_HOMEPAGE_URL
          ARG_CPS_PERMISSIONS
          ARG_CPS_CONFIGURATIONS
          ARG_CPS_CXX_MODULES_DIRECTORY
          ARG_CPS_COMPONENT)
    if(DEFINED ${_tip_cps_arg} AND NOT "${${_tip_cps_arg}}" STREQUAL "")
      set(_tip_cps_specific_requested TRUE)
    endif()
  endforeach()
  if(ARG_CPS_NO_PROJECT_METADATA
     OR ARG_CPS_LOWER_CASE_FILE
     OR ARG_CPS_EXCLUDE_FROM_ALL)
    set(_tip_cps_specific_requested TRUE)
  endif()

  if(_tip_cps_specific_requested AND NOT ARG_CPS)
    project_log(FATAL_ERROR "CPS-specific options require the CPS flag for target '${TARGET_NAME}'.")
  endif()

  if(ARG_CPS)
    if(CMAKE_VERSION VERSION_LESS "4.3")
      project_log(FATAL_ERROR "CPS package metadata requires CMake 4.3 or newer because it uses install(PACKAGE_INFO).")
    endif()

    if(NOT "${ARG_CPS_PROJECT}" STREQUAL "" AND ARG_CPS_NO_PROJECT_METADATA)
      project_log(FATAL_ERROR "CPS_PROJECT and CPS_NO_PROJECT_METADATA cannot be used together.")
    endif()

    if(NOT "${ARG_CPS_APPENDIX}" STREQUAL "")
      set(_tip_cps_appendix_forbidden "")
      foreach(
        _tip_cps_appendix_arg IN
        ITEMS ARG_CPS_PROJECT
              ARG_CPS_VERSION
              ARG_CPS_COMPAT_VERSION
              ARG_CPS_VERSION_SCHEMA
              ARG_CPS_DEFAULT_TARGETS
              ARG_CPS_DEFAULT_CONFIGURATIONS
              ARG_CPS_LICENSE
              ARG_CPS_DESCRIPTION
              ARG_CPS_HOMEPAGE_URL)
        if(DEFINED ${_tip_cps_appendix_arg} AND NOT "${${_tip_cps_appendix_arg}}" STREQUAL "")
          string(REGEX REPLACE "^ARG_" "" _tip_cps_appendix_name "${_tip_cps_appendix_arg}")
          list(APPEND _tip_cps_appendix_forbidden "${_tip_cps_appendix_name}")
        endif()
      endforeach()

      if(_tip_cps_appendix_forbidden)
        project_log(FATAL_ERROR "CPS_APPENDIX cannot be combined with: ${_tip_cps_appendix_forbidden}")
      endif()
    endif()
  endif()

  set(_tip_sbom_specific_requested FALSE)
  foreach(
    _tip_sbom_arg IN
    ITEMS ARG_SBOM_NAME
          ARG_SBOM_PROJECT
          ARG_SBOM_DESTINATION
          ARG_SBOM_VERSION
          ARG_SBOM_LICENSE
          ARG_SBOM_DEFAULT_LICENSE
          ARG_SBOM_DESCRIPTION
          ARG_SBOM_HOMEPAGE_URL
          ARG_SBOM_PACKAGE_URL
          ARG_SBOM_FORMAT)
    if(DEFINED ${_tip_sbom_arg} AND NOT "${${_tip_sbom_arg}}" STREQUAL "")
      set(_tip_sbom_specific_requested TRUE)
    endif()
  endforeach()
  if(ARG_SBOM_NO_PROJECT_METADATA)
    set(_tip_sbom_specific_requested TRUE)
  endif()

  if(_tip_sbom_specific_requested AND NOT ARG_SBOM)
    project_log(FATAL_ERROR "SBOM-specific options require the SBOM flag for target '${TARGET_NAME}'.")
  endif()

  if(ARG_SBOM)
    _tip_validate_sbom_activation("${ARG_EXPORT_NAME}")

    if(NOT "${ARG_SBOM_PACKAGE_URL}" STREQUAL "" AND CMAKE_VERSION VERSION_LESS "4.4")
      project_log(FATAL_ERROR "SBOM_PACKAGE_URL requires CMake 4.4 or newer because CMake 4.3 does not accept PACKAGE_URL in install(SBOM).")
    endif()
    if(NOT "${ARG_SBOM_DEFAULT_LICENSE}" STREQUAL "" AND CMAKE_VERSION VERSION_LESS "4.5")
      project_log(FATAL_ERROR "SBOM_DEFAULT_LICENSE requires CMake 4.5 or newer because CMake 4.3 and 4.4 do not accept DEFAULT_LICENSE in install(SBOM).")
    endif()

    set(_tip_effective_sbom_name "${ARG_SBOM_NAME}")
    if("${_tip_effective_sbom_name}" STREQUAL "")
      set(_tip_effective_sbom_name "${ARG_EXPORT_NAME}")
    endif()

    if(NOT "${ARG_SBOM_PROJECT}" STREQUAL "" AND ARG_SBOM_NO_PROJECT_METADATA)
      project_log(FATAL_ERROR "SBOM_PROJECT and SBOM_NO_PROJECT_METADATA cannot be used together.")
    endif()

    set(_tip_sbom_metadata_project "")
    if(NOT ARG_SBOM_NO_PROJECT_METADATA)
      if(NOT "${ARG_SBOM_PROJECT}" STREQUAL "")
        set(_tip_sbom_metadata_project "${ARG_SBOM_PROJECT}")
        set(_tip_sbom_project_source_var "${ARG_SBOM_PROJECT}_SOURCE_DIR")
        if(NOT DEFINED ${_tip_sbom_project_source_var})
          project_log(FATAL_ERROR "SBOM_PROJECT '${ARG_SBOM_PROJECT}' is not visible from target '${TARGET_NAME}'.")
        endif()
      else()
        if("${_tip_effective_sbom_name}" STREQUAL "${PROJECT_NAME}")
          set(_tip_sbom_metadata_project "${PROJECT_NAME}")
        endif()
      endif()
    endif()

    if(ARG_SBOM_NO_PROJECT_METADATA)
      set(_tip_sbom_metadata_mode "none")
    elseif(NOT "${_tip_sbom_metadata_project}" STREQUAL "")
      set(_tip_sbom_metadata_mode "project:${_tip_sbom_metadata_project}")
    else()
      set(_tip_sbom_metadata_mode "explicit")
    endif()
  endif()

  # Store configuration in global properties for finalize_package
  set(EXPORT_PROPERTY_PREFIX "_CMAKE_PACKAGE_EXPORT_${ARG_EXPORT_NAME}")

  get_property(_tip_export_finalized GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_FINALIZED")
  if(_tip_export_finalized)
    project_log(FATAL_ERROR "Export '${ARG_EXPORT_NAME}' has already been finalized. Target '${TARGET_NAME}' cannot be added after finalize_package().")
  endif()

  _tip_store_export_property("${EXPORT_PROPERTY_PREFIX}" "${ARG_EXPORT_NAME}" "TARGET_${TARGET_NAME}_SOURCE_FILE_SET_FROM_TARGET_SOURCES" "${ARG_SOURCE_FILE_SET_FROM_TARGET_SOURCES}"
                             "SOURCE_FILE_SET_FROM_TARGET_SOURCES for target '${TARGET_NAME}'")

  if(ARG_CONFIG_TEMPLATE)
    _tip_resolve_absolute_paths(ARG_CONFIG_TEMPLATE "${CMAKE_CURRENT_SOURCE_DIR}" "${ARG_CONFIG_TEMPLATE}")
    list(GET ARG_CONFIG_TEMPLATE 0 ARG_CONFIG_TEMPLATE)
    if(NOT EXISTS "${ARG_CONFIG_TEMPLATE}")
      project_log(FATAL_ERROR "User-provided config template not found: ${ARG_CONFIG_TEMPLATE}")
    endif()
  endif()

  if(ARG_INCLUDE_ON_FIND_PACKAGE)
    _tip_resolve_absolute_paths(ARG_INCLUDE_ON_FIND_PACKAGE "${CMAKE_CURRENT_SOURCE_DIR}" ${ARG_INCLUDE_ON_FIND_PACKAGE})
  endif()

  # Get existing targets for this export (if any)
  get_property(EXISTING_TARGETS GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGETS")
  if(EXISTING_TARGETS)
    list(APPEND EXISTING_TARGETS ${TARGET_NAME} ${ARG_ADDITIONAL_TARGETS})
  else()
    set(EXISTING_TARGETS ${TARGET_NAME} ${ARG_ADDITIONAL_TARGETS})
  endif()
  list(REMOVE_DUPLICATES EXISTING_TARGETS)

  # Store per-target component configuration. COMPONENT names runtime files only; SDK files are always part of the shared Development component.
  get_property(
    _tip_existing_alias_name_set GLOBAL
    PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_ALIAS_NAME"
    SET)
  if(_tip_existing_alias_name_set)
    get_property(_tip_existing_alias_name GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_ALIAS_NAME")
    get_property(_tip_existing_alias_name_explicit GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_ALIAS_NAME_EXPLICIT")
    if(_tip_alias_name_explicit)
      if(_tip_existing_alias_name_explicit AND NOT "${_tip_existing_alias_name}" STREQUAL "${ARG_ALIAS_NAME}")
        project_log(FATAL_ERROR "Conflicting ALIAS_NAME for target '${TARGET_NAME}' in export '${ARG_EXPORT_NAME}': '${_tip_existing_alias_name}' vs '${ARG_ALIAS_NAME}'")
      endif()
    elseif(NOT "${_tip_existing_alias_name}" STREQUAL "")
      set(ARG_ALIAS_NAME "${_tip_existing_alias_name}")
      if(_tip_existing_alias_name_explicit)
        set(_tip_alias_name_explicit TRUE)
      endif()
    endif()
  endif()

  get_property(
    _tip_existing_component_set GLOBAL
    PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_COMPONENT"
    SET)
  if(_tip_existing_component_set)
    get_property(_tip_existing_component GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_COMPONENT")
    get_property(_tip_existing_component_explicit GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_COMPONENT_EXPLICIT")
    if(_tip_component_explicit)
      if(_tip_existing_component_explicit AND NOT "${_tip_existing_component}" STREQUAL "${ARG_COMPONENT}")
        project_log(FATAL_ERROR "Conflicting COMPONENT for target '${TARGET_NAME}' in export '${ARG_EXPORT_NAME}': '${_tip_existing_component}' vs '${ARG_COMPONENT}'")
      endif()
    elseif(NOT "${_tip_existing_component}" STREQUAL "")
      set(ARG_COMPONENT "${_tip_existing_component}")
      if(_tip_existing_component_explicit)
        set(_tip_component_explicit TRUE)
      endif()
    endif()
  endif()

  if(ARG_COMPONENT)
    set(RUNTIME_COMPONENT_NAME "${ARG_COMPONENT}")
  else()
    set(RUNTIME_COMPONENT_NAME "Runtime")
  endif()
  set(DEVELOPMENT_COMPONENT_NAME "Development")

  set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_RUNTIME_COMPONENT" "${RUNTIME_COMPONENT_NAME}")
  set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_DEVELOPMENT_COMPONENT" "${DEVELOPMENT_COMPONENT_NAME}")
  set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_COMPONENT" "${ARG_COMPONENT}")
  set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_COMPONENT_EXPLICIT" "${_tip_component_explicit}")
  set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_ALIAS_NAME" "${ARG_ALIAS_NAME}")
  set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_ALIAS_NAME_EXPLICIT" "${_tip_alias_name_explicit}")
  set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_SOURCE_LIBRARY_TYPE" "${ARG_SOURCE_LIBRARY_TYPE}")
  set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_SOURCE_LIBRARY_ALIAS" "${ARG_SOURCE_LIBRARY_ALIAS}")

  if(ARG_SOURCE_FILE_SET_PROPERTIES)
    get_property(_tip_existing_source_file_set_properties GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_SOURCE_FILE_SET_PROPERTIES")
    if(_tip_existing_source_file_set_properties AND NOT "${_tip_existing_source_file_set_properties}" STREQUAL "${ARG_SOURCE_FILE_SET_PROPERTIES}")
      project_log(FATAL_ERROR "Conflicting SOURCE_FILE_SET_PROPERTIES for target '${TARGET_NAME}' in export '${ARG_EXPORT_NAME}'.")
    endif()
    set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_SOURCE_FILE_SET_PROPERTIES" "${ARG_SOURCE_FILE_SET_PROPERTIES}")
  endif()

  foreach(_tip_additional_target IN LISTS ARG_ADDITIONAL_TARGETS)
    get_property(
      _tip_additional_target_component_set GLOBAL
      PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${_tip_additional_target}_RUNTIME_COMPONENT"
      SET)
    if(NOT _tip_additional_target_component_set)
      set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${_tip_additional_target}_RUNTIME_COMPONENT" "${RUNTIME_COMPONENT_NAME}")
      set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${_tip_additional_target}_DEVELOPMENT_COMPONENT" "${DEVELOPMENT_COMPONENT_NAME}")
      set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${_tip_additional_target}_COMPONENT" "${ARG_COMPONENT}")
      set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${_tip_additional_target}_COMPONENT_EXPLICIT" FALSE)

      get_target_property(_tip_additional_target_export_name ${_tip_additional_target} EXPORT_NAME)
      if(_tip_additional_target_export_name AND NOT _tip_additional_target_export_name MATCHES "-NOTFOUND$")
        set(_tip_additional_target_alias_name "${_tip_additional_target_export_name}")
      else()
        set(_tip_additional_target_alias_name "${_tip_additional_target}")
      endif()
      set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${_tip_additional_target}_ALIAS_NAME" "${_tip_additional_target_alias_name}")
      set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${_tip_additional_target}_ALIAS_NAME_EXPLICIT" FALSE)
      set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${_tip_additional_target}_DEVELOPMENT_COMPONENT_EXPLICIT" FALSE)
    endif()

    get_target_property(_tip_additional_target_layout ${_tip_additional_target} TARGET_INSTALL_PACKAGE_LAYOUT)
    if(NOT _tip_additional_target_layout)
      set_target_properties(${_tip_additional_target} PROPERTIES TARGET_INSTALL_PACKAGE_LAYOUT "${_tip_layout}")
    endif()
  endforeach()

  # Store whether DEVELOPMENT_COMPONENT was explicitly specified (Always false now since we only use COMPONENT parameter)
  set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_DEVELOPMENT_COMPONENT_EXPLICIT" FALSE)
  project_log(DEBUG "  DEVELOPMENT_COMPONENT_EXPLICIT for '${TARGET_NAME}': FALSE")

  # Destinations belong to individual targets; grouped exports may span different child projects.
  foreach(_tip_registered_target IN ITEMS ${TARGET_NAME} ${ARG_ADDITIONAL_TARGETS})
    set(_tip_target_prefix "${EXPORT_PROPERTY_PREFIX}_TARGET_${_tip_registered_target}")
    get_property(
      _tip_context_registered GLOBAL
      PROPERTY "${_tip_target_prefix}_SOURCE_DIR"
      SET)
    if(_tip_registered_target STREQUAL TARGET_NAME OR NOT _tip_context_registered)
      set_property(GLOBAL PROPERTY "${_tip_target_prefix}_SOURCE_DIR" "${CMAKE_CURRENT_SOURCE_DIR}")
      foreach(_tip_destination IN ITEMS INCLUDE_DESTINATION MODULE_DESTINATION SOURCE_DESTINATION)
        set_property(GLOBAL PROPERTY "${_tip_target_prefix}_${_tip_destination}" "${ARG_${_tip_destination}}")
      endforeach()
      foreach(_tip_install_variable IN ITEMS CMAKE_INSTALL_LIBDIR CMAKE_INSTALL_BINDIR CMAKE_INSTALL_DATADIR CMAKE_INSTALL_RPATH CMAKE_SKIP_INSTALL_RPATH)
        set_property(GLOBAL PROPERTY "${_tip_target_prefix}_${_tip_install_variable}" "${${_tip_install_variable}}")
      endforeach()
      if(DEFINED ARG_DEBUG_POSTFIX)
        set_property(GLOBAL PROPERTY "${_tip_target_prefix}_DEBUG_POSTFIX" "${ARG_DEBUG_POSTFIX}")
      endif()

      # Target-local lookup lets runtime dependencies span independently finalized exports.
      get_property(
        _tip_target_exports
        TARGET ${_tip_registered_target}
        PROPERTY _TIP_INSTALL_EXPORT_PREFIXES)
      list(APPEND _tip_target_exports "${EXPORT_PROPERTY_PREFIX}")
      list(REMOVE_DUPLICATES _tip_target_exports)
      set_property(TARGET ${_tip_registered_target} PROPERTY _TIP_INSTALL_EXPORT_PREFIXES "${_tip_target_exports}")
    endif()
  endforeach()

  # Store export-level configuration (shared settings)
  set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGETS" "${EXISTING_TARGETS}")
  if(_tip_version_explicit)
    set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_VERSION_EXPLICIT" TRUE)
  endif()
  _tip_store_export_property("${EXPORT_PROPERTY_PREFIX}" "${ARG_EXPORT_NAME}" "NAMESPACE" "${ARG_NAMESPACE}" "namespace")
  _tip_store_export_property("${EXPORT_PROPERTY_PREFIX}" "${ARG_EXPORT_NAME}" "VERSION" "${ARG_VERSION}" "version")
  _tip_store_export_property("${EXPORT_PROPERTY_PREFIX}" "${ARG_EXPORT_NAME}" "COMPATIBILITY" "${ARG_COMPATIBILITY}" "compatibility")
  _tip_store_export_property("${EXPORT_PROPERTY_PREFIX}" "${ARG_EXPORT_NAME}" "ARCH_INDEPENDENT" "${ARG_ARCH_INDEPENDENT}" "architecture independence")
  _tip_store_export_property("${EXPORT_PROPERTY_PREFIX}" "${ARG_EXPORT_NAME}" "CONFIG_TEMPLATE" "${ARG_CONFIG_TEMPLATE}" "config template")
  _tip_store_export_property("${EXPORT_PROPERTY_PREFIX}" "${ARG_EXPORT_NAME}" "CMAKE_CONFIG_DESTINATION" "${ARG_CMAKE_CONFIG_DESTINATION}" "CMake config destination")

  if(ARG_CPS)
    set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_CPS" TRUE)
    if(_tip_cps_version_explicit)
      set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_CPS_VERSION_EXPLICIT" TRUE)
    endif()

    foreach(
      _tip_cps_one_value IN
      ITEMS CPS_PACKAGE_NAME
            CPS_PROJECT
            CPS_APPENDIX
            CPS_DESTINATION
            CPS_VERSION
            CPS_COMPAT_VERSION
            CPS_VERSION_SCHEMA
            CPS_LICENSE
            CPS_DEFAULT_LICENSE
            CPS_DESCRIPTION
            CPS_HOMEPAGE_URL
            CPS_CXX_MODULES_DIRECTORY
            CPS_COMPONENT)
      set(_tip_cps_arg_var "ARG_${_tip_cps_one_value}")
      if(DEFINED ${_tip_cps_arg_var} AND NOT "${${_tip_cps_arg_var}}" STREQUAL "")
        string(REPLACE "_" " " _tip_cps_description "${_tip_cps_one_value}")
        string(TOLOWER "${_tip_cps_description}" _tip_cps_description)
        _tip_store_export_property("${EXPORT_PROPERTY_PREFIX}" "${ARG_EXPORT_NAME}" "${_tip_cps_one_value}" "${${_tip_cps_arg_var}}" "${_tip_cps_description}")
      endif()
    endforeach()

    foreach(_tip_cps_multi_value IN ITEMS CPS_DEFAULT_TARGETS CPS_DEFAULT_CONFIGURATIONS CPS_PERMISSIONS CPS_CONFIGURATIONS)
      set(_tip_cps_arg_var "ARG_${_tip_cps_multi_value}")
      if(DEFINED ${_tip_cps_arg_var} AND NOT "${${_tip_cps_arg_var}}" STREQUAL "")
        _tip_append_export_property_unique("${EXPORT_PROPERTY_PREFIX}" "${_tip_cps_multi_value}" ${${_tip_cps_arg_var}})
      endif()
    endforeach()

    if(ARG_CPS_NO_PROJECT_METADATA)
      set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_CPS_NO_PROJECT_METADATA" TRUE)
    endif()
    if(ARG_CPS_LOWER_CASE_FILE)
      set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_CPS_LOWER_CASE_FILE" TRUE)
    endif()
    if(ARG_CPS_EXCLUDE_FROM_ALL)
      set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_CPS_EXCLUDE_FROM_ALL" TRUE)
    endif()
  endif()

  if(ARG_SBOM)
    set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_SBOM" TRUE)
    _tip_store_export_property("${EXPORT_PROPERTY_PREFIX}" "${ARG_EXPORT_NAME}" "SBOM_METADATA_MODE" "${_tip_sbom_metadata_mode}" "SBOM metadata inheritance mode")
    # The activation value only exists for CMake 4.3 and 4.4; a leftover value on 4.5+ must not create conflicts.
    if(CMAKE_VERSION VERSION_LESS "4.5")
      _tip_store_export_property("${EXPORT_PROPERTY_PREFIX}" "${ARG_EXPORT_NAME}" "SBOM_EXPERIMENTAL_VALUE" "${CMAKE_EXPERIMENTAL_GENERATE_SBOM}" "SBOM experimental activation value")
    endif()
    if(_tip_sbom_version_explicit)
      set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_SBOM_VERSION_EXPLICIT" TRUE)
    endif()

    foreach(
      _tip_sbom_one_value IN
      ITEMS SBOM_NAME
            SBOM_PROJECT
            SBOM_DESTINATION
            SBOM_VERSION
            SBOM_LICENSE
            SBOM_DEFAULT_LICENSE
            SBOM_DESCRIPTION
            SBOM_HOMEPAGE_URL
            SBOM_PACKAGE_URL
            SBOM_FORMAT)
      set(_tip_sbom_arg_var "ARG_${_tip_sbom_one_value}")
      if(DEFINED ${_tip_sbom_arg_var} AND NOT "${${_tip_sbom_arg_var}}" STREQUAL "")
        string(REPLACE "_" " " _tip_sbom_description "${_tip_sbom_one_value}")
        string(TOLOWER "${_tip_sbom_description}" _tip_sbom_description)
        _tip_store_export_property("${EXPORT_PROPERTY_PREFIX}" "${ARG_EXPORT_NAME}" "${_tip_sbom_one_value}" "${${_tip_sbom_arg_var}}" "${_tip_sbom_description}")
      endif()
    endforeach()

    if(ARG_SBOM_NO_PROJECT_METADATA)
      set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_SBOM_NO_PROJECT_METADATA" TRUE)
    endif()

    if(NOT "${_tip_sbom_metadata_project}" STREQUAL "")
      set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_SBOM_INHERITED_PROJECT_METADATA" TRUE)

      set(_tip_sbom_project_version_var "${_tip_sbom_metadata_project}_VERSION")
      if(NOT _tip_sbom_version_explicit
         AND NOT _tip_version_explicit
         AND DEFINED ${_tip_sbom_project_version_var}
         AND NOT "${${_tip_sbom_project_version_var}}" STREQUAL "")
        _tip_store_export_property("${EXPORT_PROPERTY_PREFIX}" "${ARG_EXPORT_NAME}" "SBOM_INHERITED_VERSION" "${${_tip_sbom_project_version_var}}" "SBOM inherited project version")
      endif()

      # The project license fills the data license and, on CMake 4.5+, the default declared license.
      set(_tip_sbom_inherited_license_used FALSE)
      if("${ARG_SBOM_LICENSE}" STREQUAL "")
        set(_tip_sbom_inherited_license_used TRUE)
      elseif(CMAKE_VERSION VERSION_GREATER_EQUAL "4.5" AND "${ARG_SBOM_DEFAULT_LICENSE}" STREQUAL "")
        set(_tip_sbom_inherited_license_used TRUE)
      endif()
      set(_tip_sbom_project_license_var "${_tip_sbom_metadata_project}_SPDX_LICENSE")
      if(_tip_sbom_inherited_license_used
         AND DEFINED ${_tip_sbom_project_license_var}
         AND NOT "${${_tip_sbom_project_license_var}}" STREQUAL "")
        _tip_store_export_property("${EXPORT_PROPERTY_PREFIX}" "${ARG_EXPORT_NAME}" "SBOM_INHERITED_LICENSE" "${${_tip_sbom_project_license_var}}" "SBOM inherited project license")
      endif()

      set(_tip_sbom_project_description_var "${_tip_sbom_metadata_project}_DESCRIPTION")
      if("${ARG_SBOM_DESCRIPTION}" STREQUAL ""
         AND DEFINED ${_tip_sbom_project_description_var}
         AND NOT "${${_tip_sbom_project_description_var}}" STREQUAL "")
        _tip_store_export_property("${EXPORT_PROPERTY_PREFIX}" "${ARG_EXPORT_NAME}" "SBOM_INHERITED_DESCRIPTION" "${${_tip_sbom_project_description_var}}" "SBOM inherited project description")
      endif()

      set(_tip_sbom_project_homepage_var "${_tip_sbom_metadata_project}_HOMEPAGE_URL")
      if("${ARG_SBOM_HOMEPAGE_URL}" STREQUAL ""
         AND DEFINED ${_tip_sbom_project_homepage_var}
         AND NOT "${${_tip_sbom_project_homepage_var}}" STREQUAL "")
        _tip_store_export_property("${EXPORT_PROPERTY_PREFIX}" "${ARG_EXPORT_NAME}" "SBOM_INHERITED_HOMEPAGE_URL" "${${_tip_sbom_project_homepage_var}}" "SBOM inherited project homepage URL")
      endif()
    endif()

    string(SHA256 _tip_sbom_group_hash "${_tip_effective_sbom_name}")
    get_property(_tip_sbom_group_name GLOBAL PROPERTY "_TIP_SBOM_GROUP_${_tip_sbom_group_hash}_NAME")
    if(NOT "${_tip_sbom_group_name}" STREQUAL "" AND NOT "${_tip_sbom_group_name}" STREQUAL "${_tip_effective_sbom_name}")
      project_log(FATAL_ERROR "Internal SBOM name hash collision between '${_tip_sbom_group_name}' and '${_tip_effective_sbom_name}'.")
    endif()
    set_property(GLOBAL PROPERTY "_TIP_SBOM_GROUP_${_tip_sbom_group_hash}_NAME" "${_tip_effective_sbom_name}")

    get_property(_tip_sbom_group_exports GLOBAL PROPERTY "_TIP_SBOM_GROUP_${_tip_sbom_group_hash}_EXPORTS")
    if(CMAKE_VERSION VERSION_LESS "4.4"
       AND _tip_sbom_group_exports
       AND NOT ARG_EXPORT_NAME IN_LIST _tip_sbom_group_exports)
      project_log(FATAL_ERROR
                  "SBOM_NAME '${_tip_effective_sbom_name}' is already registered for export '${_tip_sbom_group_exports}'. Aggregating multiple export sets into one SBOM requires CMake 4.4 or newer.")
    endif()
    list(APPEND _tip_sbom_group_exports "${ARG_EXPORT_NAME}")
    list(REMOVE_DUPLICATES _tip_sbom_group_exports)
    set_property(GLOBAL PROPERTY "_TIP_SBOM_GROUP_${_tip_sbom_group_hash}_EXPORTS" "${_tip_sbom_group_exports}")

    get_property(_tip_sbom_group_hashes GLOBAL PROPERTY "_TIP_SBOM_GROUP_HASHES")
    list(APPEND _tip_sbom_group_hashes "${_tip_sbom_group_hash}")
    list(REMOVE_DUPLICATES _tip_sbom_group_hashes)
    set_property(GLOBAL PROPERTY "_TIP_SBOM_GROUP_HASHES" "${_tip_sbom_group_hashes}")
  endif()

  get_property(
    _tip_current_source_dir_set GLOBAL
    PROPERTY "${EXPORT_PROPERTY_PREFIX}_CURRENT_SOURCE_DIR"
    SET)
  if(NOT _tip_current_source_dir_set)
    set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_CURRENT_SOURCE_DIR" "${CMAKE_CURRENT_SOURCE_DIR}")
  endif()

  get_property(
    _tip_current_binary_dir_set GLOBAL
    PROPERTY "${EXPORT_PROPERTY_PREFIX}_CURRENT_BINARY_DIR"
    SET)
  if(NOT _tip_current_binary_dir_set)
    set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_CURRENT_BINARY_DIR" "${CMAKE_CURRENT_BINARY_DIR}")
  endif()

  # For config files, use the shared development component for the export.
  get_property(EXISTING_CONFIG_COMPONENT GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_CONFIG_DEVELOPMENT_COMPONENT")
  if(NOT EXISTING_CONFIG_COMPONENT)
    set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_CONFIG_DEVELOPMENT_COMPONENT" "${DEVELOPMENT_COMPONENT_NAME}")
  endif()

  # Store lists
  if(DEFINED ARG_ADDITIONAL_FILES_BUILD_DEPENDS)
    if(CMAKE_VERSION VERSION_LESS 4.5 OR NOT ARG_ADDITIONAL_FILES)
      project_log(FATAL_ERROR "ADDITIONAL_FILES_BUILD_DEPENDS requires CMake 4.5 or newer and ADDITIONAL_FILES.")
    endif()
  endif()

  if(ARG_ADDITIONAL_FILES)
    set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_FILE_DEPENDS" "${ARG_ADDITIONAL_FILES_BUILD_DEPENDS}")
    set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_ADDITIONAL_FILES" "${ARG_ADDITIONAL_FILES}")
    set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_ADDITIONAL_FILES_DESTINATION" "${ARG_ADDITIONAL_FILES_DESTINATION}")
    set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_ADDITIONAL_FILES_SOURCE_DIR" "${CMAKE_CURRENT_SOURCE_DIR}")
    set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_ADDITIONAL_FILES_COMPONENTS" "${ARG_ADDITIONAL_FILES_COMPONENTS}")
  elseif(ARG_ADDITIONAL_FILES_COMPONENTS)
    project_log(FATAL_ERROR "ADDITIONAL_FILES_COMPONENTS requires ADDITIONAL_FILES for target '${TARGET_NAME}'.")
  endif()

  # Append to existing dependencies and CMake files
  if(ARG_PUBLIC_DEPENDENCIES)
    get_property(EXISTING_DEPS GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_PUBLIC_DEPENDENCIES")
    if(EXISTING_DEPS)
      list(APPEND EXISTING_DEPS ${ARG_PUBLIC_DEPENDENCIES})
      list(REMOVE_DUPLICATES EXISTING_DEPS)
    else()
      set(EXISTING_DEPS ${ARG_PUBLIC_DEPENDENCIES})
    endif()
    set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_PUBLIC_DEPENDENCIES" "${EXISTING_DEPS}")
  endif()

  if(ARG_INCLUDE_ON_FIND_PACKAGE)
    get_property(EXISTING_CMAKE_FILES GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_INCLUDE_ON_FIND_PACKAGE")
    if(EXISTING_CMAKE_FILES)
      list(APPEND EXISTING_CMAKE_FILES ${ARG_INCLUDE_ON_FIND_PACKAGE})
      list(REMOVE_DUPLICATES EXISTING_CMAKE_FILES)
    else()
      set(EXISTING_CMAKE_FILES ${ARG_INCLUDE_ON_FIND_PACKAGE})
    endif()
    set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_INCLUDE_ON_FIND_PACKAGE" "${EXISTING_CMAKE_FILES}")
  endif()

  # Handle component-dependent dependencies
  if(ARG_COMPONENT_DEPENDENCIES)
    set(_tip_raw_component_deps ${ARG_COMPONENT_DEPENDENCIES})
    list(LENGTH _tip_raw_component_deps _tip_raw_count)
    math(EXPR _tip_component_dep_remainder "${_tip_raw_count} % 2")
    if(NOT _tip_component_dep_remainder EQUAL 0)
      project_log(FATAL_ERROR "Ambiguous COMPONENT_DEPENDENCIES for export '${ARG_EXPORT_NAME}'. " "Pass exact component/dependency pairs. Repeat the component for multiple dependencies, "
                  "for example: COMPONENT_DEPENDENCIES graphics \"OpenGL REQUIRED\" graphics \"glfw3 REQUIRED\".")
    endif()

    set(_tip_normalized_component_deps "")
    _tip_dependency_keywords(_tip_component_dep_keywords)

    set(_tip_index 0)
    while(_tip_index LESS _tip_raw_count)
      list(GET _tip_raw_component_deps ${_tip_index} _tip_component_name)
      if(_tip_component_name STREQUAL "")
        project_log(FATAL_ERROR "COMPONENT_DEPENDENCIES: Component name cannot be empty")
      endif()
      if(_tip_component_name MATCHES "[ \t\r\n]")
        project_log(FATAL_ERROR "Ambiguous COMPONENT_DEPENDENCIES for export '${ARG_EXPORT_NAME}'. " "'${_tip_component_name}' is not a valid component key. "
                    "Pass exact component/dependency pairs and repeat the component for multiple dependencies.")
      endif()

      string(TOUPPER "${_tip_component_name}" _tip_component_name_upper)
      list(FIND _tip_component_dep_keywords "${_tip_component_name_upper}" _tip_component_name_keyword_index)
      if(_tip_component_name STREQUAL _tip_component_name_upper AND NOT _tip_component_name_keyword_index EQUAL -1)
        project_log(FATAL_ERROR "Ambiguous COMPONENT_DEPENDENCIES for export '${ARG_EXPORT_NAME}'. " "'${_tip_component_name}' looks like a find_dependency() option, not a component name. "
                    "Pass exact component/dependency pairs and quote option-bearing dependencies.")
      endif()

      math(EXPR _tip_dependency_index "${_tip_index} + 1")
      list(GET _tip_raw_component_deps ${_tip_dependency_index} _tip_component_dep_list)
      if(_tip_component_dep_list STREQUAL "")
        project_log(FATAL_ERROR "COMPONENT_DEPENDENCIES entry for '${_tip_component_name}' does not list any dependencies")
      endif()

      list(APPEND _tip_normalized_component_deps "${_tip_component_name}" "${_tip_component_dep_list}")
      math(EXPR _tip_index "${_tip_index} + 2")
    endwhile()

    get_property(_tip_component_names GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_COMPONENT_DEPENDENCY_COMPONENTS")
    if(NOT _tip_component_names)
      set(_tip_component_names "")
    endif()

    list(LENGTH _tip_normalized_component_deps _tip_norm_count)
    set(_tip_norm_index 0)
    while(_tip_norm_index LESS _tip_norm_count)
      list(GET _tip_normalized_component_deps ${_tip_norm_index} _tip_component)
      math(EXPR _tip_norm_index "${_tip_norm_index} + 1")
      list(GET _tip_normalized_component_deps ${_tip_norm_index} _tip_dependencies)
      math(EXPR _tip_norm_index "${_tip_norm_index} + 1")

      if(NOT _tip_component IN_LIST _tip_component_names)
        list(APPEND _tip_component_names "${_tip_component}")
      endif()

      _tip_component_dependency_property_name(_tip_component_property "${EXPORT_PROPERTY_PREFIX}" "${_tip_component}")
      get_property(_tip_existing_deps GLOBAL PROPERTY "${_tip_component_property}")

      if(_tip_existing_deps)
        set(_tip_dep_list ${_tip_existing_deps} ${_tip_dependencies})
      else()
        set(_tip_dep_list ${_tip_dependencies})
      endif()

      list(REMOVE_DUPLICATES _tip_dep_list)
      set_property(GLOBAL PROPERTY "${_tip_component_property}" "${_tip_dep_list}")
    endwhile()

    if(_tip_component_names)
      list(REMOVE_DUPLICATES _tip_component_names)
      set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_COMPONENT_DEPENDENCY_COMPONENTS" "${_tip_component_names}")
    endif()

    set(_tip_component_dep_pairs "")
    foreach(_tip_component ${_tip_component_names})
      _tip_component_dependency_property_name(_tip_component_property "${EXPORT_PROPERTY_PREFIX}" "${_tip_component}")
      get_property(_tip_component_deps GLOBAL PROPERTY "${_tip_component_property}")
      list(APPEND _tip_component_dep_pairs "${_tip_component}" "${_tip_component_deps}")
    endforeach()
    project_log(DEBUG "  Component dependencies for export '${ARG_EXPORT_NAME}': ${_tip_component_dep_pairs}")
  endif()

  # Track this export for auto-finalization
  get_property(REGISTERED_EXPORTS GLOBAL PROPERTY "_CMAKE_PACKAGE_REGISTERED_EXPORTS")
  if(NOT ARG_EXPORT_NAME IN_LIST REGISTERED_EXPORTS)
    list(APPEND REGISTERED_EXPORTS ${ARG_EXPORT_NAME})
    set_property(GLOBAL PROPERTY "_CMAKE_PACKAGE_REGISTERED_EXPORTS" ${REGISTERED_EXPORTS})

    # Schedule automatic finalization for this export at the end of configuration
    project_log(DEBUG "  Scheduling automatic finalization for export '${ARG_EXPORT_NAME}' at end of configuration")
    cmake_language(EVAL CODE "cmake_language(DEFER DIRECTORY \"${CMAKE_SOURCE_DIR}\" CALL _auto_finalize_single_export \"${ARG_EXPORT_NAME}\")")
  endif()

  if(ARG_SBOM)
    get_property(_tip_sbom_finalization_scheduled GLOBAL PROPERTY "_TIP_SBOM_FINALIZATION_SCHEDULED")
    if(NOT _tip_sbom_finalization_scheduled)
      set_property(GLOBAL PROPERTY "_TIP_SBOM_FINALIZATION_SCHEDULED" TRUE)
      cmake_language(EVAL CODE "cmake_language(DEFER DIRECTORY \"${CMAKE_SOURCE_DIR}\" CALL _tip_finalize_all_sboms)")
    endif()
  endif()

  project_log(VERBOSE "Target '${TARGET_NAME}' configured successfully for export '${ARG_EXPORT_NAME}'")
endfunction(target_prepare_package)

# ~~~
# Helper: Determine whether a target contributes runtime payload through this wrapper.
#
# Runtime components are reserved for artifacts a consumer may need at execution time.
# Static, interface, and object targets contribute SDK/config payload only.
# ~~~
function(_tip_target_has_runtime_payload OUT_VAR TARGET_NAME)
  set(_tip_has_runtime_payload FALSE)

  if(TARGET "${TARGET_NAME}")
    get_target_property(_tip_target_type "${TARGET_NAME}" TYPE)
    if(_tip_target_type STREQUAL "EXECUTABLE"
       OR _tip_target_type STREQUAL "SHARED_LIBRARY"
       OR _tip_target_type STREQUAL "MODULE_LIBRARY")
      set(_tip_has_runtime_payload TRUE)
    endif()
  endif()

  set(${OUT_VAR}
      "${_tip_has_runtime_payload}"
      PARENT_SCOPE)
endfunction()

# ~~~
# Helper: Collect component information from all targets in an export.
#
# This internal helper function gathers component assignments across all targets
# in an export for logging and debugging purposes. It abstracts the complex
# component collection logic from the main finalize_package() flow.
#
# Returns via parent scope variables:
#   ALL_RUNTIME_COMPONENTS - List of unique runtime components
#   ALL_DEVELOPMENT_COMPONENTS - List of unique development components
#   ALL_COMPONENTS - List of unique other components
#   COMPONENT_TARGET_MAP - List of "component:target" mappings for debugging
# ~~~
function(_collect_export_components EXPORT_PROPERTY_PREFIX TARGETS)
  set(ALL_RUNTIME_COMPONENTS "")
  set(ALL_DEVELOPMENT_COMPONENTS "")
  set(ALL_COMPONENTS "")
  set(COMPONENT_TARGET_MAP "")

  foreach(TARGET_NAME ${TARGETS})
    get_property(TARGET_RUNTIME_COMP GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_RUNTIME_COMPONENT")
    get_property(TARGET_DEV_COMP GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_DEVELOPMENT_COMPONENT")

    if(TARGET_DEV_COMP)
      set(DEV_COMPONENT_NAME "${TARGET_DEV_COMP}")
    else()
      set(DEV_COMPONENT_NAME "Development")
    endif()

    _tip_target_has_runtime_payload(_tip_has_runtime_payload "${TARGET_NAME}")
    if(_tip_has_runtime_payload)
      # Prefer the canonical component names stored by target_prepare_package().
      if(TARGET_RUNTIME_COMP)
        set(RUNTIME_COMPONENT_NAME "${TARGET_RUNTIME_COMP}")
      else()
        set(RUNTIME_COMPONENT_NAME "Runtime")
      endif()

      list(APPEND ALL_RUNTIME_COMPONENTS ${RUNTIME_COMPONENT_NAME})
      list(APPEND COMPONENT_TARGET_MAP "${RUNTIME_COMPONENT_NAME}:${TARGET_NAME}")
    endif()

    list(APPEND ALL_DEVELOPMENT_COMPONENTS ${DEV_COMPONENT_NAME})
    list(APPEND COMPONENT_TARGET_MAP "${DEV_COMPONENT_NAME}:${TARGET_NAME}")
  endforeach()

  # Remove duplicates
  if(ALL_RUNTIME_COMPONENTS)
    list(REMOVE_DUPLICATES ALL_RUNTIME_COMPONENTS)
  endif()
  if(ALL_DEVELOPMENT_COMPONENTS)
    list(REMOVE_DUPLICATES ALL_DEVELOPMENT_COMPONENTS)
  endif()

  # Return values to parent scope
  set(ALL_RUNTIME_COMPONENTS
      "${ALL_RUNTIME_COMPONENTS}"
      PARENT_SCOPE)
  set(ALL_DEVELOPMENT_COMPONENTS
      "${ALL_DEVELOPMENT_COMPONENTS}"
      PARENT_SCOPE)
  set(ALL_COMPONENTS
      "${ALL_COMPONENTS}"
      PARENT_SCOPE)
  set(COMPONENT_TARGET_MAP
      "${COMPONENT_TARGET_MAP}"
      PARENT_SCOPE)
endfunction(_collect_export_components)

# ~~~
# Helper: Build CMake component arguments for install() commands.
#
# This internal helper returns one COMPONENT argument for the requested component
# name. COMPONENT_PREFIX is kept only for older internal callers.
#
# Parameters:
#   VAR_PREFIX - Variable name prefix for the output arguments
#   COMPONENT_PREFIX - Optional runtime component name (e.g., "Core", "GUI")
#   COMPONENT_TYPE - Component type: "Runtime" or "Development"
#
# Returns via parent scope:
#   ${VAR_PREFIX}_ARGS - CMake arguments for install() command (e.g., "COMPONENT Runtime")
#
# Examples:
#   _build_component_args(TARGET "" "Runtime") → "COMPONENT Runtime"
# ~~~
function(_build_component_args VAR_PREFIX COMPONENT_PREFIX COMPONENT_TYPE)
  if(NOT COMPONENT_TYPE)
    set(${VAR_PREFIX}_ARGS
        ""
        PARENT_SCOPE)
    return()
  endif()

  if(COMPONENT_PREFIX AND COMPONENT_TYPE STREQUAL "Runtime")
    set(COMPONENT_NAME "${COMPONENT_PREFIX}")
  else()
    set(COMPONENT_NAME "${COMPONENT_TYPE}")
  endif()

  set(${VAR_PREFIX}_ARGS
      COMPONENT ${COMPONENT_NAME}
      PARENT_SCOPE)
endfunction()

function(_tip_install_additional_files EXPORT_PROPERTY_PREFIX TARGET_NAME TARGET_DEV_COMPONENT_ARGS)
  # Install additional files associated with this target
  get_property(TARGET_ADDITIONAL_FILES GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_ADDITIONAL_FILES")
  if(TARGET_ADDITIONAL_FILES)
    get_property(TARGET_ADDITIONAL_FILES_DESTINATION GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_ADDITIONAL_FILES_DESTINATION")
    get_property(TARGET_ADDITIONAL_FILES_SOURCE_DIR GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_ADDITIONAL_FILES_SOURCE_DIR")
    get_property(TARGET_ADDITIONAL_FILES_COMPONENTS GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_ADDITIONAL_FILES_COMPONENTS")

    if(NOT TARGET_ADDITIONAL_FILES_DESTINATION)
      # Install to the install prefix root by default Using '.' ensures DESTINATION resolves to ${CMAKE_INSTALL_PREFIX}
      set(TARGET_ADDITIONAL_FILES_DESTINATION ".")
    endif()
    if(NOT TARGET_ADDITIONAL_FILES_SOURCE_DIR)
      get_target_property(TARGET_ADDITIONAL_FILES_SOURCE_DIR ${TARGET_NAME} SOURCE_DIR)
      if(NOT TARGET_ADDITIONAL_FILES_SOURCE_DIR)
        set(TARGET_ADDITIONAL_FILES_SOURCE_DIR "${CMAKE_CURRENT_SOURCE_DIR}")
      endif()
    endif()

    # Explicit prerequisites allow the payload to be produced at build time.
    get_property(dependencies GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_FILE_DEPENDS")
    set(build_args "")
    if(NOT "${dependencies}" STREQUAL "")
      set(build_args BUILD_DEPENDS)
      foreach(dependency IN LISTS dependencies)
        # Deferred install rules run at the root, so restore the registering directory.
        if(NOT TARGET "${dependency}" AND NOT dependency MATCHES "\\$<")
          cmake_path(ABSOLUTE_PATH dependency BASE_DIRECTORY "${TARGET_ADDITIONAL_FILES_SOURCE_DIR}" NORMALIZE)
        endif()
        list(APPEND build_args "${dependency}")
      endforeach()
    endif()

    foreach(FILE_PATH IN LISTS TARGET_ADDITIONAL_FILES)
      cmake_path(
        ABSOLUTE_PATH
        FILE_PATH
        BASE_DIRECTORY
        "${TARGET_ADDITIONAL_FILES_SOURCE_DIR}"
        NORMALIZE
        OUTPUT_VARIABLE
        SRC_FILE_PATH)

      # Only explicitly named build outputs can be absent at configure time.
      cmake_path(IS_PREFIX CMAKE_BINARY_DIR "${SRC_FILE_PATH}" NORMALIZE in_build_tree)
      if(NOT EXISTS "${SRC_FILE_PATH}"
         AND NOT
             (build_args
              AND in_build_tree
              AND IS_ABSOLUTE "${FILE_PATH}"))
        project_log(FATAL_ERROR "  Additional file to install not found for '${TARGET_NAME}': ${SRC_FILE_PATH}")
      endif()

      set(TARGET_ADDITIONAL_FILES_DEST_PATH "${TARGET_ADDITIONAL_FILES_DESTINATION}")

      if(TARGET_ADDITIONAL_FILES_COMPONENTS)
        foreach(_tip_additional_file_component IN LISTS TARGET_ADDITIONAL_FILES_COMPONENTS)
          install(
            FILES "${SRC_FILE_PATH}"
            DESTINATION "${TARGET_ADDITIONAL_FILES_DEST_PATH}"
            COMPONENT "${_tip_additional_file_component}"
            ${build_args})
        endforeach()
      else()
        install(
          FILES "${SRC_FILE_PATH}"
          DESTINATION "${TARGET_ADDITIONAL_FILES_DEST_PATH}"
          ${TARGET_DEV_COMPONENT_ARGS} ${build_args})
      endif()
      project_log(DEBUG "  Installing additional file for '${TARGET_NAME}': ${SRC_FILE_PATH} -> ${TARGET_ADDITIONAL_FILES_DEST_PATH}")
    endforeach()
  endif()
endfunction()

# Resolve the same configuration prefix for artifact installation and runtime lookup.
function(_tip_install_configuration_prefix OUT_VAR TARGET_NAME)
  get_target_property(_tip_layout ${TARGET_NAME} TARGET_INSTALL_PACKAGE_LAYOUT)
  if(NOT _tip_layout OR _tip_layout STREQUAL "fhs")
    set(_tip_prefix "")
  elseif(_tip_layout STREQUAL "split_debug")
    set(_tip_prefix "$<$<CONFIG:Debug>:debug/>")
  elseif(_tip_layout STREQUAL "split_all")
    set(_tip_prefix "$<$<BOOL:$<CONFIG>>:$<LOWER_CASE:$<CONFIG>>/>")
  else()
    project_log(FATAL_ERROR "Invalid LAYOUT '${_tip_layout}'. Valid values: fhs, split_debug, split_all")
  endif()
  set(${OUT_VAR}
      "${_tip_prefix}"
      PARENT_SCOPE)
endfunction()

# Resolve literal target links and bounded configuration selectors without interpreting
# arbitrary link flags or guessing names embedded in other generator expressions.
function(_tip_link_target_for_configuration OUT_VAR UNRESOLVED_OUT LINK_ITEM CONFIGURATION)
  set(_tip_link "${LINK_ITEM}")
  set(${UNRESOLVED_OUT}
      FALSE
      PARENT_SCOPE)
  string(TOUPPER "${CONFIGURATION}" _tip_configuration)
  while(TRUE)
    if(TARGET "${_tip_link}")
      set(${OUT_VAR}
          "${_tip_link}"
          PARENT_SCOPE)
      return()
    elseif(_tip_link MATCHES "^\\$<(LINK_ONLY|BUILD_INTERFACE|TARGET_NAME_IF_EXISTS):(.*)>$")
      set(_tip_link "${CMAKE_MATCH_2}")
    else()
      set(_tip_negated FALSE)
      if(_tip_link MATCHES "^\\$<\\$<CONFIG:([^>]*)>:(.*)>$")
        set(_tip_configurations "${CMAKE_MATCH_1}")
        set(_tip_payload "${CMAKE_MATCH_2}")
      elseif(_tip_link MATCHES "^\\$<\\$<NOT:\\$<CONFIG:([^>]*)>>:(.*)>$")
        set(_tip_configurations "${CMAKE_MATCH_1}")
        set(_tip_payload "${CMAKE_MATCH_2}")
        set(_tip_negated TRUE)
      else()
        if(_tip_link MATCHES "\\$<" AND NOT _tip_link MATCHES "^\\$<INSTALL_INTERFACE:.*>$")
          set(${UNRESOLVED_OUT}
              TRUE
              PARENT_SCOPE)
        endif()
        break()
      endif()

      string(TOUPPER "${_tip_configurations}" _tip_configurations)
      string(REPLACE "," ";" _tip_configurations "${_tip_configurations}")
      set(_tip_selected FALSE)
      if(_tip_configuration IN_LIST _tip_configurations OR _tip_configuration STREQUAL _tip_configurations)
        set(_tip_selected TRUE)
      endif()
      if((_tip_selected AND NOT _tip_negated) OR (NOT _tip_selected AND _tip_negated))
        set(_tip_link "${_tip_payload}")
      else()
        break()
      endif()
    endif()
  endwhile()
  set(${OUT_VAR}
      ""
      PARENT_SCOPE)
endfunction()

function(_tip_append_linked_install_rpaths OUT_VAR TARGET_NAME FROM_DESTINATION LOADER_ORIGIN)
  set(_tip_paths "${${OUT_VAR}}")
  if(CMAKE_CONFIGURATION_TYPES)
    foreach(_tip_configuration IN LISTS CMAKE_CONFIGURATION_TYPES)
      set(_tip_config_paths "")
      _tip_append_linked_install_rpaths_for_configuration(_tip_config_paths "${TARGET_NAME}" "${FROM_DESTINATION}" "${LOADER_ORIGIN}" "${_tip_configuration}")
      foreach(_tip_path IN LISTS _tip_config_paths)
        list(APPEND _tip_paths "$<$<CONFIG:${_tip_configuration}>:${_tip_path}>")
      endforeach()
    endforeach()
  else()
    _tip_append_linked_install_rpaths_for_configuration(_tip_paths "${TARGET_NAME}" "${FROM_DESTINATION}" "${LOADER_ORIGIN}" "${CMAKE_BUILD_TYPE}")
  endif()
  set(${OUT_VAR}
      "${_tip_paths}"
      PARENT_SCOPE)
endfunction()

# Append runtime paths for registered shared libraries reached through linked targets.
# Follow aliases and interface/static intermediaries, independent of export finalization order.
function(_tip_append_linked_install_rpaths_for_configuration OUT_VAR TARGET_NAME FROM_DESTINATION LOADER_ORIGIN CONFIGURATION)
  set(_tip_pending "${TARGET_NAME}")
  set(_tip_visited "")
  set(_tip_paths "${${OUT_VAR}}")
  while(NOT "${_tip_pending}" STREQUAL "")
    list(POP_FRONT _tip_pending _tip_dependency)
    if(NOT TARGET "${_tip_dependency}")
      continue()
    endif()
    get_target_property(_tip_aliased_target "${_tip_dependency}" ALIASED_TARGET)
    if(_tip_aliased_target)
      set(_tip_dependency "${_tip_aliased_target}")
    endif()
    if(_tip_dependency IN_LIST _tip_visited)
      continue()
    endif()
    list(APPEND _tip_visited "${_tip_dependency}")

    get_target_property(_tip_dependency_type "${_tip_dependency}" TYPE)
    if(_tip_dependency_type STREQUAL "SHARED_LIBRARY" AND NOT _tip_dependency STREQUAL TARGET_NAME)
      get_property(
        _tip_exports
        TARGET "${_tip_dependency}"
        PROPERTY _TIP_INSTALL_EXPORT_PREFIXES)
      _tip_install_configuration_prefix(_tip_prefix "${_tip_dependency}")
      foreach(_tip_export IN LISTS _tip_exports)
        get_property(_tip_libdir GLOBAL PROPERTY "${_tip_export}_TARGET_${_tip_dependency}_CMAKE_INSTALL_LIBDIR")
        _tip_compute_relative_install_path(_tip_relative "${FROM_DESTINATION}" "${_tip_prefix}${_tip_libdir}")
        if(NOT "${_tip_relative}" STREQUAL "")
          if(IS_ABSOLUTE "${_tip_relative}")
            list(APPEND _tip_paths "${_tip_relative}")
          elseif(_tip_relative STREQUAL ".")
            list(APPEND _tip_paths "${LOADER_ORIGIN}")
          else()
            list(APPEND _tip_paths "${LOADER_ORIGIN}/${_tip_relative}")
          endif()
        endif()
      endforeach()
    endif()

    # Direct-link injections are usage requirements too. Do not prune EXCLUDE targets:
    # exclusion changes the direct link list, but a target may still be needed indirectly.
    foreach(_tip_link_property IN ITEMS LINK_LIBRARIES INTERFACE_LINK_LIBRARIES INTERFACE_LINK_LIBRARIES_DIRECT)
      get_property(
        _tip_links
        TARGET "${_tip_dependency}"
        PROPERTY ${_tip_link_property})
      foreach(_tip_link IN LISTS _tip_links)
        _tip_link_target_for_configuration(_tip_link_target _tip_unresolved_link "${_tip_link}" "${CONFIGURATION}")
        if(_tip_unresolved_link)
          string(SHA256 _tip_warning_key "${TARGET_NAME}:${_tip_dependency}:${_tip_link}")
          get_property(_tip_warned GLOBAL PROPERTY "_TIP_RPATH_UNRESOLVED_${_tip_warning_key}")
          if(NOT _tip_warned)
            project_log(
              WARNING
              "Automatic RPATH cannot resolve link expression '${_tip_link}' on '${_tip_dependency}' for '${TARGET_NAME}'. Set INSTALL_RPATH explicitly if this dependency uses a custom install destination."
            )
            set_property(GLOBAL PROPERTY "_TIP_RPATH_UNRESOLVED_${_tip_warning_key}" TRUE)
          endif()
        endif()
        if(TARGET "${_tip_link_target}")
          list(APPEND _tip_pending "${_tip_link_target}")
        endif()
      endforeach()
    endforeach()
  endwhile()
  set(${OUT_VAR}
      "${_tip_paths}"
      PARENT_SCOPE)
endfunction()

# ~~~
# Compute the path from one install destination to another using a dummy prefix so
# results remain relocatable. Resolve layout generator expressions at generation time.
# ~~~
function(_tip_compute_relative_install_path RESULT_VAR FROM_DESTINATION TO_DESTINATION)
  set(${RESULT_VAR}
      ""
      PARENT_SCOPE)

  if("${TO_DESTINATION}" STREQUAL "")
    return()
  endif()

  cmake_path(IS_ABSOLUTE TO_DESTINATION TO_IS_ABSOLUTE)
  if(TO_IS_ABSOLUTE)
    set(${RESULT_VAR}
        "${TO_DESTINATION}"
        PARENT_SCOPE)
    return()
  endif()

  if("${TO_DESTINATION}" MATCHES "\\$<" OR "${FROM_DESTINATION}" MATCHES "\\$<")
    set(_tip_from "$<PATH:ABSOLUTE_PATH,NORMALIZE,${FROM_DESTINATION},/target_install_package_prefix>")
    set(_tip_to "$<PATH:ABSOLUTE_PATH,NORMALIZE,${TO_DESTINATION},/target_install_package_prefix>")
    set(${RESULT_VAR}
        "$<PATH:RELATIVE_PATH,${_tip_to},${_tip_from}>"
        PARENT_SCOPE)
    return()
  endif()

  set(_tip_dummy_prefix "/target_install_package_prefix")

  if("${FROM_DESTINATION}" STREQUAL "")
    set(_tip_from ".")
  else()
    set(_tip_from "${FROM_DESTINATION}")
  endif()

  cmake_path(IS_ABSOLUTE _tip_from FROM_IS_ABSOLUTE)
  if(FROM_IS_ABSOLUTE)
    set(_from_abs "${_tip_from}")
  else()
    set(_from_abs "${_tip_dummy_prefix}")
    cmake_path(APPEND _from_abs "${_tip_from}")
  endif()
  cmake_path(NORMAL_PATH _from_abs)

  set(_to_abs "${_tip_dummy_prefix}")
  cmake_path(APPEND _to_abs "${TO_DESTINATION}")
  cmake_path(NORMAL_PATH _to_abs)

  file(RELATIVE_PATH _relative "${_from_abs}" "${_to_abs}")
  if(_relative STREQUAL "")
    set(_relative ".")
  endif()

  cmake_path(NORMAL_PATH _relative OUTPUT_VARIABLE _relative)

  set(${RESULT_VAR}
      "${_relative}"
      PARENT_SCOPE)
endfunction()

# Helper to setup CPack component relationships
# ~~~
# Finalize and install a registered package export.
#
# This legacy implementation entry point is invoked by deferred auto-finalization.
# It is not public API.
#
# Under the hood:
# 1. Collects all targets and their configurations from global properties
# 2. Aggregates PUBLIC_DEPENDENCIES from all targets (with deduplication)
# 3. Generates unified CMake export files containing all targets
# 4. Creates package config files with all aggregated dependencies
# 5. Installs each target with its individual component assignments
#
# Internal signature:
#   finalize_package(EXPORT_NAME <export_name>)
#
# Parameters:
#   EXPORT_NAME - Name of the export to finalize (required)
# ~~~
function(finalize_package)
  # Parse arguments
  set(options "")
  set(oneValueArgs EXPORT_NAME)
  set(multiValueArgs "")
  cmake_parse_arguments(ARG "${options}" "${oneValueArgs}" "${multiValueArgs}" ${ARGN})

  if(NOT ARG_EXPORT_NAME)
    project_log(FATAL_ERROR "EXPORT_NAME is required for finalize_package()")
  endif()

  # Check if this export has already been finalized
  get_property(is_finalized GLOBAL PROPERTY "_CMAKE_PACKAGE_EXPORT_${ARG_EXPORT_NAME}_FINALIZED")
  if(is_finalized)
    project_log(DEBUG "Export '${ARG_EXPORT_NAME}' has already been finalized, skipping")
    return()
  endif()

  # Retrieve stored configuration
  set(EXPORT_PROPERTY_PREFIX "_CMAKE_PACKAGE_EXPORT_${ARG_EXPORT_NAME}")

  get_property(TARGETS GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGETS")
  if(NOT TARGETS)
    project_log(FATAL_ERROR "No targets prepared for export '${ARG_EXPORT_NAME}'")
  endif()

  foreach(_tip_source_target IN LISTS TARGETS)
    get_property(_tip_source_file_set_from_target_sources GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${_tip_source_target}_SOURCE_FILE_SET_FROM_TARGET_SOURCES")
    if(NOT "${_tip_source_file_set_from_target_sources}" STREQUAL "")
      _tip_add_source_file_set_from_target_sources(${_tip_source_target} "${_tip_source_file_set_from_target_sources}")
    endif()

    get_property(_tip_source_file_set_properties GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${_tip_source_target}_SOURCE_FILE_SET_PROPERTIES")
    if(_tip_source_file_set_properties)
      _tip_apply_source_file_set_properties(${_tip_source_target} ${_tip_source_file_set_properties})
    endif()

    get_property(_tip_source_library_type GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${_tip_source_target}_SOURCE_LIBRARY_TYPE")
    get_property(_tip_source_library_alias GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${_tip_source_target}_SOURCE_LIBRARY_ALIAS")
    _tip_validate_consumer_local_source_library(${_tip_source_target} "${_tip_source_library_type}" "${_tip_source_library_alias}")
  endforeach()

  # Get all stored properties
  get_property(NAMESPACE GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_NAMESPACE")
  get_property(VERSION GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_VERSION")
  get_property(COMPATIBILITY GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_COMPATIBILITY")
  get_property(ARCH_INDEPENDENT GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_ARCH_INDEPENDENT")
  get_property(CONFIG_TEMPLATE GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_CONFIG_TEMPLATE")
  get_property(CMAKE_CONFIG_DESTINATION GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_CMAKE_CONFIG_DESTINATION")
  get_property(CONFIG_DEV_COMPONENT GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_CONFIG_DEVELOPMENT_COMPONENT")
  get_property(CURRENT_SOURCE_DIR GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_CURRENT_SOURCE_DIR")
  get_property(CURRENT_BINARY_DIR GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_CURRENT_BINARY_DIR")
  get_property(PUBLIC_DEPENDENCIES GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_PUBLIC_DEPENDENCIES")
  get_property(INCLUDE_ON_FIND_PACKAGE GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_INCLUDE_ON_FIND_PACKAGE")
  get_property(COMPONENT_DEPENDENCY_COMPONENTS GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_COMPONENT_DEPENDENCY_COMPONENTS")
  get_property(CPS_ENABLED GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_CPS")
  get_property(CPS_PACKAGE_NAME GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_CPS_PACKAGE_NAME")
  get_property(CPS_PROJECT GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_CPS_PROJECT")
  get_property(CPS_NO_PROJECT_METADATA GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_CPS_NO_PROJECT_METADATA")
  get_property(CPS_APPENDIX GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_CPS_APPENDIX")
  get_property(CPS_DESTINATION GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_CPS_DESTINATION")
  get_property(CPS_LOWER_CASE_FILE GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_CPS_LOWER_CASE_FILE")
  get_property(CPS_VERSION GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_CPS_VERSION")
  get_property(CPS_VERSION_EXPLICIT GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_CPS_VERSION_EXPLICIT")
  get_property(CPS_COMPAT_VERSION GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_CPS_COMPAT_VERSION")
  get_property(CPS_VERSION_SCHEMA GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_CPS_VERSION_SCHEMA")
  get_property(CPS_DEFAULT_TARGETS GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_CPS_DEFAULT_TARGETS")
  get_property(CPS_DEFAULT_CONFIGURATIONS GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_CPS_DEFAULT_CONFIGURATIONS")
  get_property(CPS_LICENSE GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_CPS_LICENSE")
  get_property(CPS_DEFAULT_LICENSE GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_CPS_DEFAULT_LICENSE")
  get_property(CPS_DESCRIPTION GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_CPS_DESCRIPTION")
  get_property(CPS_HOMEPAGE_URL GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_CPS_HOMEPAGE_URL")
  get_property(CPS_PERMISSIONS GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_CPS_PERMISSIONS")
  get_property(CPS_CONFIGURATIONS GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_CPS_CONFIGURATIONS")
  get_property(CPS_CXX_MODULES_DIRECTORY GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_CPS_CXX_MODULES_DIRECTORY")
  get_property(CPS_COMPONENT GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_CPS_COMPONENT")
  get_property(CPS_EXCLUDE_FROM_ALL GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_CPS_EXCLUDE_FROM_ALL")
  get_property(SBOM_ENABLED GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_SBOM")
  get_property(SBOM_EXPERIMENTAL_VALUE GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_SBOM_EXPERIMENTAL_VALUE")
  get_property(SBOM_METADATA_MODE GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_SBOM_METADATA_MODE")
  get_property(SBOM_NAME GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_SBOM_NAME")
  get_property(SBOM_PROJECT GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_SBOM_PROJECT")
  get_property(SBOM_NO_PROJECT_METADATA GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_SBOM_NO_PROJECT_METADATA")
  get_property(SBOM_INHERITED_PROJECT_METADATA GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_SBOM_INHERITED_PROJECT_METADATA")
  get_property(SBOM_DESTINATION GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_SBOM_DESTINATION")
  get_property(SBOM_VERSION GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_SBOM_VERSION")
  get_property(SBOM_VERSION_EXPLICIT GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_SBOM_VERSION_EXPLICIT")
  get_property(SBOM_INHERITED_VERSION GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_SBOM_INHERITED_VERSION")
  get_property(SBOM_LICENSE GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_SBOM_LICENSE")
  get_property(SBOM_INHERITED_LICENSE GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_SBOM_INHERITED_LICENSE")
  get_property(SBOM_DESCRIPTION GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_SBOM_DESCRIPTION")
  get_property(SBOM_INHERITED_DESCRIPTION GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_SBOM_INHERITED_DESCRIPTION")
  get_property(SBOM_HOMEPAGE_URL GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_SBOM_HOMEPAGE_URL")
  get_property(SBOM_INHERITED_HOMEPAGE_URL GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_SBOM_INHERITED_HOMEPAGE_URL")
  get_property(SBOM_FORMAT GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_SBOM_FORMAT")
  get_property(VERSION_EXPLICIT GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_VERSION_EXPLICIT")

  # Collect component information for logging and debugging
  _collect_export_components("${EXPORT_PROPERTY_PREFIX}" "${TARGETS}")

  list(LENGTH TARGETS target_count)
  if(target_count EQUAL 1)
    set(target_label "target")
  else()
    set(target_label "targets")
  endif()

  # Collect all unique components
  set(ALL_UNIQUE_COMPONENTS)
  if(ALL_RUNTIME_COMPONENTS)
    list(APPEND ALL_UNIQUE_COMPONENTS ${ALL_RUNTIME_COMPONENTS})
  endif()
  if(ALL_DEVELOPMENT_COMPONENTS)
    list(APPEND ALL_UNIQUE_COMPONENTS ${ALL_DEVELOPMENT_COMPONENTS})
  endif()
  if(ALL_COMPONENTS)
    list(APPEND ALL_UNIQUE_COMPONENTS ${ALL_COMPONENTS})
  endif()
  foreach(TARGET_NAME ${TARGETS})
    get_property(TARGET_ADDITIONAL_FILES GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_ADDITIONAL_FILES")
    get_property(TARGET_ADDITIONAL_FILES_COMPONENTS GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_ADDITIONAL_FILES_COMPONENTS")
    if(TARGET_ADDITIONAL_FILES AND TARGET_ADDITIONAL_FILES_COMPONENTS)
      list(APPEND ALL_UNIQUE_COMPONENTS ${TARGET_ADDITIONAL_FILES_COMPONENTS})
    endif()
  endforeach()

  # Remove duplicates and create single log line
  if(ALL_UNIQUE_COMPONENTS)
    list(REMOVE_DUPLICATES ALL_UNIQUE_COMPONENTS)
    project_log(VERBOSE "Export '${ARG_EXPORT_NAME}' finalizing ${target_count} ${target_label}: [${TARGETS}] with components: [${ALL_UNIQUE_COMPONENTS}]")

    # Component registration for CPack auto-detection Components are registered directly in the global property for export_cpack to consume
    get_property(detected_components GLOBAL PROPERTY "_TIP_DETECTED_COMPONENTS")

    # Add all unique components from this export
    foreach(component ${ALL_UNIQUE_COMPONENTS})
      if(NOT component IN_LIST detected_components)
        list(APPEND detected_components "${component}")
      endif()
    endforeach()

    if(detected_components)
      list(REMOVE_DUPLICATES detected_components)
      set_property(GLOBAL PROPERTY "_TIP_DETECTED_COMPONENTS" "${detected_components}")
    endif()

    if(ALL_RUNTIME_COMPONENTS)
      get_property(_tip_detected_runtime_components GLOBAL PROPERTY "_TIP_DETECTED_RUNTIME_COMPONENTS")
      foreach(component ${ALL_RUNTIME_COMPONENTS})
        if(NOT component IN_LIST _tip_detected_runtime_components)
          list(APPEND _tip_detected_runtime_components "${component}")
        endif()
      endforeach()
      if(_tip_detected_runtime_components)
        list(REMOVE_DUPLICATES _tip_detected_runtime_components)
        set_property(GLOBAL PROPERTY "_TIP_DETECTED_RUNTIME_COMPONENTS" "${_tip_detected_runtime_components}")
      endif()
    endif()
  else()
    project_log(VERBOSE "Export '${ARG_EXPORT_NAME}' finalizing ${target_count} ${target_label}: [${TARGETS}]")
  endif()

  set(_tip_export_target_components ${ALL_RUNTIME_COMPONENTS} ${ALL_DEVELOPMENT_COMPONENTS})
  if(_tip_export_target_components)
    list(REMOVE_DUPLICATES _tip_export_target_components)
    foreach(_tip_development_component IN LISTS ALL_DEVELOPMENT_COMPONENTS)
      _tip_append_cpack_component_dependencies("${_tip_development_component}" ${_tip_export_target_components})
    endforeach()
  endif()

  set(_tip_cps_exported_target_names "")
  set(_tip_cps_default_target_names "")
  set(_tip_cps_default_target_types STATIC_LIBRARY SHARED_LIBRARY INTERFACE_LIBRARY)
  # CPS written by CMake 4.3 and 4.4 is readable by CMake 4.3 and 4.4 consumers, which cannot import executable or
  # module components. CMake 4.5 writes a CPS version that only CMake 4.5+ consumers read, and they import both.
  set(_tip_cps_unsupported_target_types "")
  if(CMAKE_VERSION VERSION_LESS "4.5")
    set(_tip_cps_unsupported_target_types EXECUTABLE MODULE_LIBRARY)
  endif()
  set(_tip_exported_alias_names "")
  set(_tip_source_library_alias_names "")
  set(PACKAGE_SOURCE_FILE_SET_PROPERTIES_CONTENT "")

  # Install each target separately with its own components
  set(_tip_export_has_source_sets FALSE)
  set(_tip_module_export_args "")
  foreach(TARGET_NAME ${TARGETS})
    set(_tip_target_prefix "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}")
    foreach(_tip_destination IN ITEMS INCLUDE_DESTINATION MODULE_DESTINATION SOURCE_DESTINATION)
      get_property(${_tip_destination} GLOBAL PROPERTY "${_tip_target_prefix}_${_tip_destination}")
    endforeach()
    foreach(_tip_install_variable IN ITEMS CMAKE_INSTALL_LIBDIR CMAKE_INSTALL_BINDIR CMAKE_INSTALL_DATADIR CMAKE_INSTALL_RPATH CMAKE_SKIP_INSTALL_RPATH)
      get_property(${_tip_install_variable} GLOBAL PROPERTY "${_tip_target_prefix}_${_tip_install_variable}")
    endforeach()

    # Honor explicit wrapper choices, otherwise preserve the target's final property (including empty).
    get_target_property(TARGET_TYPE ${TARGET_NAME} TYPE)
    if(TARGET_TYPE MATCHES "LIBRARY")
      get_property(
        _tip_postfix_explicit GLOBAL
        PROPERTY "${_tip_target_prefix}_DEBUG_POSTFIX"
        SET)
      get_property(
        _tip_postfix_set
        TARGET ${TARGET_NAME}
        PROPERTY DEBUG_POSTFIX
        SET)
      if(_tip_postfix_explicit)
        get_property(_tip_postfix GLOBAL PROPERTY "${_tip_target_prefix}_DEBUG_POSTFIX")
        set_property(TARGET ${TARGET_NAME} PROPERTY DEBUG_POSTFIX "${_tip_postfix}")
      elseif(NOT _tip_postfix_set)
        set_property(TARGET ${TARGET_NAME} PROPERTY DEBUG_POSTFIX "d")
      endif()
    endif()

    # Legacy file properties are interpreted relative to the registration directory, not the deferred root.
    get_property(_tip_source_dir GLOBAL PROPERTY "${_tip_target_prefix}_SOURCE_DIR")
    foreach(_tip_file_property IN ITEMS PUBLIC_HEADER PRIVATE_HEADER RESOURCE)
      get_target_property(_tip_files ${TARGET_NAME} ${_tip_file_property})
      if(NOT _tip_files OR _tip_files MATCHES "-NOTFOUND$")
        continue()
      endif()
      set(_tip_absolute_files "")
      foreach(_tip_file IN LISTS _tip_files)
        if(_tip_file MATCHES "\\$<")
          list(APPEND _tip_absolute_files "$<$<NOT:$<STREQUAL:${_tip_file},>>:$<PATH:ABSOLUTE_PATH,NORMALIZE,${_tip_file},${_tip_source_dir}>>")
        else()
          _tip_resolve_absolute_paths(_tip_absolute_file "${_tip_source_dir}" "${_tip_file}")
          list(APPEND _tip_absolute_files "${_tip_absolute_file}")
        endif()
      endforeach()
      set_property(TARGET ${TARGET_NAME} PROPERTY ${_tip_file_property} "${_tip_absolute_files}")
    endforeach()

    get_property(TARGET_RUNTIME_COMP GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_RUNTIME_COMPONENT")
    get_property(TARGET_DEV_COMP GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_DEVELOPMENT_COMPONENT")
    get_property(TARGET_ALIAS_NAME GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_ALIAS_NAME")
    get_property(TARGET_ALIAS_NAME_EXPLICIT GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_ALIAS_NAME_EXPLICIT")

    if(NOT TARGET_ALIAS_NAME_EXPLICIT)
      get_target_property(_tip_existing_target_export_name ${TARGET_NAME} EXPORT_NAME)
      if(_tip_existing_target_export_name AND NOT _tip_existing_target_export_name MATCHES "-NOTFOUND$")
        set(TARGET_ALIAS_NAME "${_tip_existing_target_export_name}")
      endif()
    endif()

    if("${TARGET_ALIAS_NAME}" STREQUAL "")
      set(TARGET_ALIAS_NAME "${TARGET_NAME}")
    endif()

    if(TARGET_ALIAS_NAME IN_LIST _tip_exported_alias_names)
      project_log(FATAL_ERROR "Duplicate exported target name '${TARGET_ALIAS_NAME}' in export '${ARG_EXPORT_NAME}'. Use unique ALIAS_NAME values for each target.")
    endif()
    if(TARGET_ALIAS_NAME IN_LIST _tip_source_library_alias_names)
      project_log(FATAL_ERROR
                  "Consumer-local source alias '${TARGET_ALIAS_NAME}' in export '${ARG_EXPORT_NAME}' conflicts with exported target name '${TARGET_ALIAS_NAME}'. Use a unique SOURCE_LIBRARY_ALIAS.")
    endif()
    list(APPEND _tip_exported_alias_names "${TARGET_ALIAS_NAME}")
    list(APPEND _tip_cps_exported_target_names "${TARGET_ALIAS_NAME}")

    get_property(_tip_source_library_type GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_SOURCE_LIBRARY_TYPE")
    if(NOT "${_tip_source_library_type}" STREQUAL "")
      get_property(_tip_source_library_alias GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_SOURCE_LIBRARY_ALIAS")
      if(_tip_source_library_alias IN_LIST _tip_exported_alias_names)
        project_log(
          FATAL_ERROR
          "Consumer-local source alias '${_tip_source_library_alias}' for target '${TARGET_NAME}' in export '${ARG_EXPORT_NAME}' conflicts with an exported target name. Use a unique SOURCE_LIBRARY_ALIAS."
        )
      endif()
      if(_tip_source_library_alias IN_LIST _tip_source_library_alias_names)
        project_log(FATAL_ERROR "Duplicate consumer-local source alias '${_tip_source_library_alias}' in export '${ARG_EXPORT_NAME}'. Use unique SOURCE_LIBRARY_ALIAS values for each target.")
      endif()
      list(APPEND _tip_source_library_alias_names "${_tip_source_library_alias}")
    endif()

    get_target_property(_tip_cps_target_type ${TARGET_NAME} TYPE)
    if(CPS_ENABLED AND _tip_cps_target_type IN_LIST _tip_cps_unsupported_target_types)
      project_log(
        FATAL_ERROR
        "CPS package metadata for export '${ARG_EXPORT_NAME}' does not support target '${TARGET_NAME}' of type '${_tip_cps_target_type}' on CMake ${CMAKE_VERSION}. CMake 4.3 and 4.4 CPS consumers cannot import executables or module libraries. Put them in a separate non-CPS export, or produce the package with CMake 4.5 or newer."
      )
    endif()
    if(_tip_cps_target_type IN_LIST _tip_cps_default_target_types)
      list(APPEND _tip_cps_default_target_names "${TARGET_ALIAS_NAME}")
    endif()

    if(TARGET_RUNTIME_COMP)
      set(TARGET_RUNTIME_COMPONENT_ARGS COMPONENT "${TARGET_RUNTIME_COMP}")
    else()
      _build_component_args(TARGET_RUNTIME_COMPONENT "" "Runtime")
    endif()

    if(TARGET_DEV_COMP)
      set(TARGET_DEV_COMPONENT_ARGS COMPONENT "${TARGET_DEV_COMP}")
    else()
      _build_component_args(TARGET_DEV_COMPONENT "" "Development")
    endif()

    if(TARGET_DEV_COMP)
      set(TARGET_NAMELINK_COMPONENT_ARGS NAMELINK_COMPONENT "${TARGET_DEV_COMP}")
    else()
      set(TARGET_NAMELINK_COMPONENT_ARGS NAMELINK_COMPONENT Development)
    endif()

    # Set the export name for the target if different from target name
    if(NOT TARGET_ALIAS_NAME STREQUAL TARGET_NAME)
      set_property(TARGET ${TARGET_NAME} PROPERTY EXPORT_NAME ${TARGET_ALIAS_NAME})
      project_log(DEBUG "Set EXPORT_NAME '${TARGET_ALIAS_NAME}' for target '${TARGET_NAME}'")
    endif()

    get_property(_tip_target_source_file_set_properties GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_SOURCE_FILE_SET_PROPERTIES")
    if(_tip_target_source_file_set_properties)
      list(LENGTH _tip_target_source_file_set_properties _tip_target_source_file_set_property_count)
      set(_tip_target_source_file_set_property_index 0)
      while(_tip_target_source_file_set_property_index LESS _tip_target_source_file_set_property_count)
        list(GET _tip_target_source_file_set_properties ${_tip_target_source_file_set_property_index} _tip_source_file_set_name)
        math(EXPR _tip_target_source_file_set_property_index "${_tip_target_source_file_set_property_index} + 1")
        list(GET _tip_target_source_file_set_properties ${_tip_target_source_file_set_property_index} _tip_source_file_set_property)
        math(EXPR _tip_target_source_file_set_property_index "${_tip_target_source_file_set_property_index} + 1")
        list(GET _tip_target_source_file_set_properties ${_tip_target_source_file_set_property_index} _tip_source_file_set_value)
        math(EXPR _tip_target_source_file_set_property_index "${_tip_target_source_file_set_property_index} + 1")

        string(APPEND PACKAGE_SOURCE_FILE_SET_PROPERTIES_CONTENT
               "set_property(FILE_SET \"${_tip_source_file_set_name}\" TARGET \"${NAMESPACE}${TARGET_ALIAS_NAME}\" PROPERTY \"${_tip_source_file_set_property}\" \"${_tip_source_file_set_value}\")\n")
      endwhile()
    endif()

    # Primary install with export (to base components)
    set(INSTALL_ARGS TARGETS ${TARGET_NAME} EXPORT ${ARG_EXPORT_NAME})

    # ~~~
    # Add destination and component for each target type
    # Platform-specific installation destinations:
    # - RUNTIME: Executables and Windows DLLs → bin/
    #   (DLLs must be in bin/ to be found by executables on Windows)
    # - LIBRARY: Unix shared libraries (.so, .dylib) → lib/
    # - ARCHIVE: Static libraries and Windows import libs → lib/
    #   (Import .lib files are development artifacts, not runtime)
    # ~~~
    _tip_install_configuration_prefix(_tip_cfgdir "${TARGET_NAME}")

    list(
      APPEND
      INSTALL_ARGS
      LIBRARY
      DESTINATION
      "${_tip_cfgdir}${CMAKE_INSTALL_LIBDIR}"
      ${TARGET_RUNTIME_COMPONENT_ARGS}
      ${TARGET_NAMELINK_COMPONENT_ARGS}
      ARCHIVE
      DESTINATION
      "${_tip_cfgdir}${CMAKE_INSTALL_LIBDIR}"
      ${TARGET_DEV_COMPONENT_ARGS}
      RUNTIME
      DESTINATION
      "${_tip_cfgdir}${CMAKE_INSTALL_BINDIR}"
      ${TARGET_RUNTIME_COMPONENT_ARGS})

    # Handle header file sets
    get_target_property(TARGET_INTERFACE_HEADER_SETS ${TARGET_NAME} INTERFACE_HEADER_SETS)
    get_target_property(TARGET_PUBLIC_HEADERS ${TARGET_NAME} PUBLIC_HEADER)

    if(TARGET_INTERFACE_HEADER_SETS)
      foreach(CURRENT_SET_NAME ${TARGET_INTERFACE_HEADER_SETS})
        list(
          APPEND
          INSTALL_ARGS
          FILE_SET
          ${CURRENT_SET_NAME}
          DESTINATION
          ${INCLUDE_DESTINATION}
          ${TARGET_DEV_COMPONENT_ARGS})
      endforeach()
    endif()

    if(TARGET_PUBLIC_HEADERS)
      list(APPEND INSTALL_ARGS PUBLIC_HEADER DESTINATION ${INCLUDE_DESTINATION} ${TARGET_DEV_COMPONENT_ARGS})
    endif()

    get_target_property(TARGET_PRIVATE_HEADERS ${TARGET_NAME} PRIVATE_HEADER)
    if(TARGET_PRIVATE_HEADERS)
      list(APPEND INSTALL_ARGS PRIVATE_HEADER DESTINATION "${INCLUDE_DESTINATION}" ${TARGET_DEV_COMPONENT_ARGS})
    endif()
    get_target_property(TARGET_RESOURCES ${TARGET_NAME} RESOURCE)
    if(TARGET_RESOURCES)
      list(APPEND INSTALL_ARGS RESOURCE DESTINATION "${CMAKE_INSTALL_DATADIR}" ${TARGET_DEV_COMPONENT_ARGS})
    endif()

    # Handle installable source file sets. All public and interface file sets must be listed when the target is exported.
    if(CMAKE_VERSION VERSION_GREATER_EQUAL "4.4")
      get_target_property(TARGET_INTERFACE_SOURCE_SETS ${TARGET_NAME} INTERFACE_SOURCE_SETS)
      if(TARGET_INTERFACE_SOURCE_SETS AND NOT TARGET_INTERFACE_SOURCE_SETS MATCHES "-NOTFOUND$")
        set(_tip_export_has_source_sets TRUE)
        if(CPS_ENABLED)
          project_log(
            FATAL_ERROR
            "CPS package metadata for export '${ARG_EXPORT_NAME}' does not support SOURCES file sets. CMake install(PACKAGE_INFO) omits source-set metadata from CPS output. Use the authoritative Config.cmake export or move source-only targets to a non-CPS export."
          )
        endif()
        foreach(CURRENT_SOURCE_SET_NAME IN LISTS TARGET_INTERFACE_SOURCE_SETS)
          list(
            APPEND
            INSTALL_ARGS
            FILE_SET
            "${CURRENT_SOURCE_SET_NAME}"
            DESTINATION
            "${SOURCE_DESTINATION}"
            ${TARGET_DEV_COMPONENT_ARGS})
        endforeach()
      endif()
    endif()

    # Handle C++20 modules
    if(CMAKE_VERSION VERSION_GREATER_EQUAL "3.28")
      get_target_property(TARGET_INTERFACE_MODULE_SETS ${TARGET_NAME} INTERFACE_CXX_MODULE_SETS)
      if(TARGET_INTERFACE_MODULE_SETS)
        set(_tip_module_export_args CXX_MODULES_DIRECTORY "${ARG_EXPORT_NAME}-modules")
        foreach(CURRENT_MODULE_SET_NAME ${TARGET_INTERFACE_MODULE_SETS})
          list(
            APPEND
            INSTALL_ARGS
            FILE_SET
            ${CURRENT_MODULE_SET_NAME}
            DESTINATION
            ${MODULE_DESTINATION}
            ${TARGET_DEV_COMPONENT_ARGS})
        endforeach()
      endif()
    endif()

    # Configure RPATH for Unix/Linux/macOS if not disabled
    get_target_property(TARGET_DISABLE_RPATH ${TARGET_NAME} TARGET_INSTALL_PACKAGE_DISABLE_RPATH)

    if(WIN32)
      project_log(DEBUG "Skipping RPATH configuration on Windows for '${TARGET_NAME}'")
    elseif(CMAKE_SKIP_INSTALL_RPATH)
      project_log(DEBUG "Skipping RPATH due to CMAKE_SKIP_INSTALL_RPATH for '${TARGET_NAME}'")
    elseif(TARGET_DISABLE_RPATH)
      project_log(DEBUG "Skipping RPATH due to DISABLE_RPATH parameter for '${TARGET_NAME}'")
    endif()

    if(NOT WIN32
       AND NOT CMAKE_SKIP_INSTALL_RPATH
       AND NOT TARGET_DISABLE_RPATH)
      get_target_property(TARGET_TYPE ${TARGET_NAME} TYPE)

      if(TARGET_TYPE STREQUAL "EXECUTABLE"
         OR TARGET_TYPE STREQUAL "SHARED_LIBRARY"
         OR TARGET_TYPE STREQUAL "MODULE_LIBRARY")
        # Check if RPATH is already configured
        get_target_property(TARGET_RPATH ${TARGET_NAME} INSTALL_RPATH)

        # Only set defaults if NO RPATH is configured anywhere
        if(NOT TARGET_RPATH AND NOT CMAKE_INSTALL_RPATH)
          set(DEFAULT_RPATHS)

          if(APPLE)
            if(TARGET_TYPE STREQUAL "EXECUTABLE")
              set(_tip_loader_origin "@executable_path")
            else()
              set(_tip_loader_origin "@loader_path")
            endif()
          else()
            set(_tip_loader_origin "\$ORIGIN")
          endif()

          set(_tip_library_destination "${_tip_cfgdir}${CMAKE_INSTALL_LIBDIR}")
          if(TARGET_TYPE STREQUAL "EXECUTABLE")
            set(_tip_target_destination "${_tip_cfgdir}${CMAKE_INSTALL_BINDIR}")
          else()
            set(_tip_target_destination "${_tip_library_destination}")
          endif()
          _tip_append_linked_install_rpaths(DEFAULT_RPATHS "${TARGET_NAME}" "${_tip_target_destination}" "${_tip_loader_origin}")

          # Retain the directory-local defaults for unregistered runtime dependencies.
          if(TARGET_TYPE STREQUAL "EXECUTABLE")
            _tip_compute_relative_install_path(_tip_relative "${_tip_target_destination}" "${_tip_library_destination}")
            if(IS_ABSOLUTE "${_tip_relative}")
              list(APPEND DEFAULT_RPATHS "${_tip_relative}")
            elseif(_tip_relative STREQUAL ".")
              list(APPEND DEFAULT_RPATHS "${_tip_loader_origin}")
            elseif(NOT "${_tip_relative}" STREQUAL "")
              list(APPEND DEFAULT_RPATHS "${_tip_loader_origin}/${_tip_relative}")
            endif()
          endif()
          list(APPEND DEFAULT_RPATHS "${_tip_loader_origin}")

          list(FILTER DEFAULT_RPATHS EXCLUDE REGEX "^$")
          list(REMOVE_DUPLICATES DEFAULT_RPATHS)

          if(DEFAULT_RPATHS)
            set_target_properties(${TARGET_NAME} PROPERTIES INSTALL_RPATH "${DEFAULT_RPATHS}")

            set_property(TARGET ${TARGET_NAME} PROPERTY TARGET_INSTALL_PACKAGE_COMPUTED_RPATHS "${DEFAULT_RPATHS}")

            project_log(DEBUG "Configured default INSTALL_RPATH for '${TARGET_NAME}': ${DEFAULT_RPATHS}")
          endif()
        else()
          if(TARGET_RPATH)
            project_log(DEBUG "Target '${TARGET_NAME}' already has INSTALL_RPATH: ${TARGET_RPATH}")
          else()
            project_log(DEBUG "Using global CMAKE_INSTALL_RPATH for '${TARGET_NAME}': ${CMAKE_INSTALL_RPATH}")
          endif()
        endif()
      endif()
    endif()

    # Execute single install with prefix-based component names
    install(${INSTALL_ARGS})

    _tip_install_additional_files("${EXPORT_PROPERTY_PREFIX}" "${TARGET_NAME}" "${TARGET_DEV_COMPONENT_ARGS}")
  endforeach()

  # Install CMake package metadata with the shared SDK component for this export.
  set(CONFIG_COMPONENTS "")
  if(ALL_DEVELOPMENT_COMPONENTS)
    set(CONFIG_COMPONENTS ${ALL_DEVELOPMENT_COMPONENTS})
  else()
    set(CONFIG_COMPONENTS Development)
  endif()
  list(REMOVE_DUPLICATES CONFIG_COMPONENTS)
  list(GET CONFIG_COMPONENTS 0 FIRST_CONFIG_COMPONENT)
  set(CONFIG_COMPONENT_ARGS COMPONENT ${FIRST_CONFIG_COMPONENT})

  # Install targets export file with config component CMake automatically handles configuration-specific exports
  foreach(_tip_config_component IN LISTS CONFIG_COMPONENTS)
    install(
      EXPORT ${ARG_EXPORT_NAME}
      FILE ${ARG_EXPORT_NAME}Targets.cmake
      ${_tip_module_export_args}
      NAMESPACE "${NAMESPACE}"
      DESTINATION ${CMAKE_CONFIG_DESTINATION}
      COMPONENT "${_tip_config_component}")
  endforeach()

  if(CPS_ENABLED)
    if(CMAKE_VERSION VERSION_LESS "4.3")
      project_log(FATAL_ERROR "CPS package metadata requires CMake 4.3 or newer because it uses install(PACKAGE_INFO).")
    endif()

    set(_tip_cps_explicit_version "")
    if(CPS_VERSION_EXPLICIT)
      set(_tip_cps_explicit_version "${CPS_VERSION}")
    endif()

    if("${CPS_PACKAGE_NAME}" STREQUAL "")
      set(CPS_PACKAGE_NAME "${ARG_EXPORT_NAME}")
    endif()

    set(_tip_cps_effective_version "${CPS_VERSION}")
    if("${_tip_cps_effective_version}" STREQUAL "")
      if(VERSION_EXPLICIT OR "${CPS_PROJECT}" STREQUAL "")
        set(_tip_cps_effective_version "${VERSION}")
      elseif(NOT "${CPS_COMPAT_VERSION}" STREQUAL "" OR NOT "${CPS_VERSION_SCHEMA}" STREQUAL "")
        set(_tip_cps_project_version_var "${CPS_PROJECT}_VERSION")
        if(DEFINED ${_tip_cps_project_version_var} AND NOT "${${_tip_cps_project_version_var}}" STREQUAL "")
          set(_tip_cps_effective_version "${${_tip_cps_project_version_var}}")
        else()
          project_log(FATAL_ERROR "CPS_COMPAT_VERSION or CPS_VERSION_SCHEMA for export '${ARG_EXPORT_NAME}' requires explicit CPS_VERSION/VERSION or a CPS_PROJECT with version metadata.")
        endif()
      endif()
    endif()

    if(NOT "${CPS_PROJECT}" STREQUAL "" AND CPS_NO_PROJECT_METADATA)
      project_log(FATAL_ERROR "CPS_PROJECT and CPS_NO_PROJECT_METADATA cannot be used together for export '${ARG_EXPORT_NAME}'.")
    endif()

    if(NOT "${CPS_APPENDIX}" STREQUAL "")
      set(_tip_cps_appendix_forbidden "")
      foreach(
        _tip_cps_appendix_option IN
        ITEMS CPS_PROJECT
              CPS_VERSION
              CPS_COMPAT_VERSION
              CPS_VERSION_SCHEMA
              CPS_DEFAULT_TARGETS
              CPS_DEFAULT_CONFIGURATIONS
              CPS_LICENSE
              CPS_DESCRIPTION
              CPS_HOMEPAGE_URL)
        set(_tip_cps_appendix_value "${${_tip_cps_appendix_option}}")

        if(NOT "${_tip_cps_appendix_value}" STREQUAL "")
          list(APPEND _tip_cps_appendix_forbidden "${_tip_cps_appendix_option}")
        endif()
      endforeach()

      if(_tip_cps_appendix_forbidden)
        project_log(FATAL_ERROR "CPS_APPENDIX cannot be combined with export-level CPS options for export '${ARG_EXPORT_NAME}': ${_tip_cps_appendix_forbidden}")
      endif()
    endif()

    set(_tip_cps_args PACKAGE_INFO "${CPS_PACKAGE_NAME}" EXPORT "${ARG_EXPORT_NAME}")

    if(NOT "${CPS_PROJECT}" STREQUAL "")
      list(APPEND _tip_cps_args PROJECT "${CPS_PROJECT}")
    elseif(CPS_NO_PROJECT_METADATA)
      list(APPEND _tip_cps_args NO_PROJECT_METADATA)
    endif()

    if(NOT "${CPS_APPENDIX}" STREQUAL "")
      list(APPEND _tip_cps_args APPENDIX "${CPS_APPENDIX}")
    endif()
    if(NOT "${CPS_DESTINATION}" STREQUAL "")
      list(APPEND _tip_cps_args DESTINATION "${CPS_DESTINATION}")
    endif()
    if(CPS_LOWER_CASE_FILE)
      list(APPEND _tip_cps_args LOWER_CASE_FILE)
    endif()

    if("${CPS_APPENDIX}" STREQUAL "")
      if(NOT "${_tip_cps_effective_version}" STREQUAL "")
        list(APPEND _tip_cps_args VERSION "${_tip_cps_effective_version}")

        set(_tip_cps_effective_compat_version "${CPS_COMPAT_VERSION}")
        if("${_tip_cps_effective_compat_version}" STREQUAL "")
          _tip_derive_cps_compat_version(_tip_cps_effective_compat_version "${_tip_cps_effective_version}" "${COMPATIBILITY}" "${CPS_VERSION_SCHEMA}")
          if(COMPATIBILITY STREQUAL "SamePatchVersion" OR COMPATIBILITY STREQUAL "ExactVersion")
            project_log(
              WARNING
              "CPS cannot represent COMPATIBILITY '${COMPATIBILITY}' exactly for export '${ARG_EXPORT_NAME}'. Omitting COMPAT_VERSION makes CPS require the package version. Set CPS_COMPAT_VERSION explicitly to override this stricter behavior."
            )
          endif()
        endif()
        if(NOT "${_tip_cps_effective_compat_version}" STREQUAL "")
          list(APPEND _tip_cps_args COMPAT_VERSION "${_tip_cps_effective_compat_version}")
        endif()

        if(NOT "${CPS_VERSION_SCHEMA}" STREQUAL "")
          list(APPEND _tip_cps_args VERSION_SCHEMA "${CPS_VERSION_SCHEMA}")
        endif()
      endif()

      set(_tip_cps_effective_default_targets ${CPS_DEFAULT_TARGETS})
      list(LENGTH _tip_cps_effective_default_targets _tip_cps_effective_default_target_count)
      if(_tip_cps_effective_default_target_count EQUAL 0)
        set(_tip_cps_effective_default_targets ${_tip_cps_default_target_names})
        list(REMOVE_DUPLICATES _tip_cps_effective_default_targets)
        list(LENGTH _tip_cps_effective_default_targets _tip_cps_effective_default_target_count)
      endif()
      if(_tip_cps_effective_default_target_count GREATER 0)
        foreach(_tip_cps_default_target IN LISTS _tip_cps_effective_default_targets)
          if(NOT _tip_cps_default_target IN_LIST _tip_cps_exported_target_names)
            project_log(FATAL_ERROR "CPS_DEFAULT_TARGETS entry '${_tip_cps_default_target}' is not an exported target name for export '${ARG_EXPORT_NAME}'.")
          endif()
        endforeach()
        list(APPEND _tip_cps_args DEFAULT_TARGETS ${_tip_cps_effective_default_targets})
      endif()

      if(NOT "${CPS_DEFAULT_CONFIGURATIONS}" STREQUAL "")
        list(APPEND _tip_cps_args DEFAULT_CONFIGURATIONS ${CPS_DEFAULT_CONFIGURATIONS})
      endif()
    endif()

    if(NOT "${CPS_LICENSE}" STREQUAL "")
      list(APPEND _tip_cps_args LICENSE "${CPS_LICENSE}")
    endif()
    if(NOT "${CPS_DEFAULT_LICENSE}" STREQUAL "")
      list(APPEND _tip_cps_args DEFAULT_LICENSE "${CPS_DEFAULT_LICENSE}")
    endif()
    if(NOT "${CPS_DESCRIPTION}" STREQUAL "")
      list(APPEND _tip_cps_args DESCRIPTION "${CPS_DESCRIPTION}")
    endif()
    if(NOT "${CPS_HOMEPAGE_URL}" STREQUAL "")
      list(APPEND _tip_cps_args HOMEPAGE_URL "${CPS_HOMEPAGE_URL}")
    endif()
    if(NOT "${CPS_PERMISSIONS}" STREQUAL "")
      list(APPEND _tip_cps_args PERMISSIONS ${CPS_PERMISSIONS})
    endif()
    if(NOT "${CPS_CONFIGURATIONS}" STREQUAL "")
      list(APPEND _tip_cps_args CONFIGURATIONS ${CPS_CONFIGURATIONS})
    endif()
    if(NOT "${CPS_CXX_MODULES_DIRECTORY}" STREQUAL "")
      list(APPEND _tip_cps_args CXX_MODULES_DIRECTORY "${CPS_CXX_MODULES_DIRECTORY}")
    endif()
    if(NOT "${CPS_COMPONENT}" STREQUAL "")
      list(APPEND _tip_cps_args COMPONENT "${CPS_COMPONENT}")
    else()
      list(APPEND _tip_cps_args ${CONFIG_COMPONENT_ARGS})
    endif()
    if(CPS_EXCLUDE_FROM_ALL)
      list(APPEND _tip_cps_args EXCLUDE_FROM_ALL)
    endif()

    install(${_tip_cps_args})
    project_log(STATUS "CPS package '${CPS_PACKAGE_NAME}' is ready for export '${ARG_EXPORT_NAME}'")
  endif()

  # Create package version file using CMake's canonical ConfigVersion naming. Keep the historical -config-version alias for compatibility with existing installs/tests.
  set(VERSION_FILENAME "${ARG_EXPORT_NAME}ConfigVersion.cmake")
  set(VERSION_FILE_PATH "${CURRENT_BINARY_DIR}/${VERSION_FILENAME}")
  set(LEGACY_VERSION_FILENAME "${ARG_EXPORT_NAME}-config-version.cmake")
  set(LEGACY_VERSION_FILE_PATH "${CURRENT_BINARY_DIR}/${LEGACY_VERSION_FILENAME}")

  set(_tip_version_file_args "${VERSION_FILE_PATH}" VERSION ${VERSION} COMPATIBILITY ${COMPATIBILITY})
  if(ARCH_INDEPENDENT)
    list(APPEND _tip_version_file_args ARCH_INDEPENDENT)
  endif()
  write_basic_package_version_file(${_tip_version_file_args})

  if(NOT VERSION_FILENAME STREQUAL LEGACY_VERSION_FILENAME)
    configure_file("${VERSION_FILE_PATH}" "${LEGACY_VERSION_FILE_PATH}" COPYONLY)
  endif()

  # Prepare public dependencies content
  set(PACKAGE_PUBLIC_DEPENDENCIES_CONTENT "")
  set(_tip_package_public_content_required FALSE)
  if(_tip_export_has_source_sets)
    set(_tip_package_public_content_required TRUE)
    string(APPEND PACKAGE_PUBLIC_DEPENDENCIES_CONTENT
           "if(CMAKE_VERSION VERSION_LESS \"4.4\")\n  message(FATAL_ERROR \"Package '${ARG_EXPORT_NAME}' contains SOURCES file sets and requires CMake 4.4 or newer.\")\nendif()\n")
  endif()
  if(PUBLIC_DEPENDENCIES)
    set(_tip_package_public_content_required TRUE)
    foreach(dep ${PUBLIC_DEPENDENCIES})
      string(APPEND PACKAGE_PUBLIC_DEPENDENCIES_CONTENT "find_dependency(${dep})\n")
    endforeach()
    project_log(VERBOSE "Public dependencies for export '${ARG_EXPORT_NAME}':\n${PACKAGE_PUBLIC_DEPENDENCIES_CONTENT}")
  endif()

  # Prepare component dependencies content for template substitution
  set(PACKAGE_COMPONENT_DEPENDENCIES_CONTENT "")
  set(_tip_find_package_components ${ALL_UNIQUE_COMPONENTS} ${COMPONENT_DEPENDENCY_COMPONENTS})
  foreach(TARGET_NAME IN LISTS TARGETS)
    get_property(_tip_target_component_explicit GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_COMPONENT_EXPLICIT")
    if(_tip_target_component_explicit)
      get_property(_tip_target_runtime_component GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGET_${TARGET_NAME}_RUNTIME_COMPONENT")
      list(APPEND _tip_find_package_components "${_tip_target_runtime_component}")
    endif()
  endforeach()
  if(_tip_find_package_components)
    list(REMOVE_DUPLICATES _tip_find_package_components)
    set(_tip_known_find_components "")
    foreach(component_name ${_tip_find_package_components})
      _tip_component_dependency_property_name(_tip_component_property "${EXPORT_PROPERTY_PREFIX}" "${component_name}")
      get_property(component_deps GLOBAL PROPERTY "${_tip_component_property}")
      list(APPEND _tip_known_find_components "${component_name}")
      string(APPEND PACKAGE_COMPONENT_DEPENDENCIES_CONTENT "if(\"${component_name}\" IN_LIST ${ARG_EXPORT_NAME}_FIND_COMPONENTS)\n")
      string(APPEND PACKAGE_COMPONENT_DEPENDENCIES_CONTENT "  set(${ARG_EXPORT_NAME}_${component_name}_FOUND TRUE)\n")

      set(_tip_component_dep_list ${component_deps})
      foreach(component_dep IN LISTS _tip_component_dep_list)
        _tip_find_package_expression_package_name(_tip_component_dep_package_name "${component_dep}")
        _tip_find_package_expression_without_required(_tip_component_dep_optional_expression "${component_dep}")
        string(APPEND PACKAGE_COMPONENT_DEPENDENCIES_CONTENT "  if(${ARG_EXPORT_NAME}_FIND_REQUIRED_${component_name})\n")
        string(APPEND PACKAGE_COMPONENT_DEPENDENCIES_CONTENT "    find_dependency(${component_dep})\n")
        string(APPEND PACKAGE_COMPONENT_DEPENDENCIES_CONTENT "  else()\n")
        string(APPEND PACKAGE_COMPONENT_DEPENDENCIES_CONTENT "    if(CMAKE_VERSION VERSION_GREATER_EQUAL 4.1 AND CMAKE_FIND_REQUIRED)\n")
        string(APPEND PACKAGE_COMPONENT_DEPENDENCIES_CONTENT "      find_package(${_tip_component_dep_optional_expression} QUIET OPTIONAL)\n")
        string(APPEND PACKAGE_COMPONENT_DEPENDENCIES_CONTENT "    else()\n")
        string(APPEND PACKAGE_COMPONENT_DEPENDENCIES_CONTENT "      find_package(${_tip_component_dep_optional_expression} QUIET)\n")
        string(APPEND PACKAGE_COMPONENT_DEPENDENCIES_CONTENT "    endif()\n")
        string(APPEND PACKAGE_COMPONENT_DEPENDENCIES_CONTENT "    if(NOT ${_tip_component_dep_package_name}_FOUND)\n")
        string(APPEND PACKAGE_COMPONENT_DEPENDENCIES_CONTENT "      set(${ARG_EXPORT_NAME}_${component_name}_FOUND FALSE)\n")
        string(APPEND PACKAGE_COMPONENT_DEPENDENCIES_CONTENT "    endif()\n")
        string(APPEND PACKAGE_COMPONENT_DEPENDENCIES_CONTENT "  endif()\n")
      endforeach()

      string(APPEND PACKAGE_COMPONENT_DEPENDENCIES_CONTENT "endif()\n")
    endforeach()

    if(_tip_known_find_components)
      list(REMOVE_DUPLICATES _tip_known_find_components)
      project_log(VERBOSE "Component dependencies for export '${ARG_EXPORT_NAME}' apply to find_package components: ${_tip_known_find_components}")
    endif()
  endif()

  # Store component information for config template
  set(PACKAGE_COMPONENT_TARGET_MAP "")
  if(COMPONENT_TARGET_MAP)
    set(PACKAGE_COMPONENT_TARGET_MAP "# Component to target mapping\n")
    foreach(mapping ${COMPONENT_TARGET_MAP})
      string(APPEND PACKAGE_COMPONENT_TARGET_MAP "# ${mapping}\n")
    endforeach()
  endif()

  set(PACKAGE_CONSUMER_LOCAL_SOURCE_TARGETS_CONTENT "")
  foreach(TARGET_NAME IN LISTS TARGETS)
    _tip_append_consumer_local_source_library_content(PACKAGE_CONSUMER_LOCAL_SOURCE_TARGETS_CONTENT "${EXPORT_PROPERTY_PREFIX}" "${NAMESPACE}" "${TARGETS}" "${TARGET_NAME}")
  endforeach()
  set(_tip_has_consumer_local_source_targets FALSE)
  if(NOT "${PACKAGE_CONSUMER_LOCAL_SOURCE_TARGETS_CONTENT}" STREQUAL "")
    set(_tip_has_consumer_local_source_targets TRUE)
  endif()

  # Source of truth for CONFIG_TEMPLATE resolution: docs/template_resolution.md#source-of-truth
  set(CONFIG_TEMPLATE_TO_USE "")
  if(CONFIG_TEMPLATE)
    if(EXISTS "${CONFIG_TEMPLATE}")
      set(CONFIG_TEMPLATE_TO_USE "${CONFIG_TEMPLATE}")
      project_log(DEBUG "  Using user-provided config template: ${CONFIG_TEMPLATE_TO_USE}")
    else()
      project_log(FATAL_ERROR "  User-provided config template not found: ${CONFIG_TEMPLATE}")
    endif()
  endif()

  # Fallback to the packaged generic template.
  if(NOT CONFIG_TEMPLATE_TO_USE)
    _tip_find_target_install_package_resource_file("generic-config.cmake.in" CONFIG_TEMPLATE_TO_USE)
    project_log(DEBUG "  Using generic config template: ${CONFIG_TEMPLATE_TO_USE}")
  endif()

  # Prepare CMake files to include on find_package
  set(PACKAGE_INCLUDE_ON_FIND_PACKAGE "")
  if(INCLUDE_ON_FIND_PACKAGE)
    project_log(DEBUG "Processing CMake files to include on find_package for export '${ARG_EXPORT_NAME}':")
    foreach(cmake_file ${INCLUDE_ON_FIND_PACKAGE})
      if(IS_ABSOLUTE "${cmake_file}")
        set(SRC_CMAKE_FILE "${cmake_file}")
      else()
        set(SRC_CMAKE_FILE "${CURRENT_SOURCE_DIR}/${cmake_file}")
      endif()

      if(NOT EXISTS "${SRC_CMAKE_FILE}")
        project_log(WARNING "  CMake file to include on find_package not found: ${SRC_CMAKE_FILE}")
        continue()
      endif()

      get_filename_component(file_name "${cmake_file}" NAME)

      foreach(_tip_config_component IN LISTS CONFIG_COMPONENTS)
        install(
          FILES "${SRC_CMAKE_FILE}"
          DESTINATION "${CMAKE_CONFIG_DESTINATION}"
          COMPONENT "${_tip_config_component}")
      endforeach()

      string(APPEND PACKAGE_INCLUDE_ON_FIND_PACKAGE "include(\"\${CMAKE_CURRENT_LIST_DIR}/${file_name}\")\n")
    endforeach()
  endif()

  # Validate template contains required placeholders for provided parameters
  _validate_config_template_placeholders(
    "${CONFIG_TEMPLATE_TO_USE}"
    "${ARG_EXPORT_NAME}"
    "${INCLUDE_ON_FIND_PACKAGE}"
    "${_tip_package_public_content_required}"
    "${_tip_find_package_components}"
    "${_tip_has_consumer_local_source_targets}"
    "${PACKAGE_SOURCE_FILE_SET_PROPERTIES_CONTENT}")

  # Generate correct config filename following CMake conventions Use <PackageName>Config.cmake format (exact case + "Config.cmake")
  set(CONFIG_FILENAME "${ARG_EXPORT_NAME}Config.cmake")

  # Configure and generate package config file using correct filename
  _tip_configure_package_template("${CONFIG_TEMPLATE_TO_USE}" "${CURRENT_BINARY_DIR}/${CONFIG_FILENAME}" "${CMAKE_CONFIG_DESTINATION}" "${EXPORT_PROPERTY_PREFIX}")

  # Install config files using correct filename with config component
  foreach(_tip_config_component IN LISTS CONFIG_COMPONENTS)
    install(
      FILES "${CURRENT_BINARY_DIR}/${CONFIG_FILENAME}" "${VERSION_FILE_PATH}" "${LEGACY_VERSION_FILE_PATH}"
      DESTINATION ${CMAKE_CONFIG_DESTINATION}
      COMPONENT "${_tip_config_component}")
  endforeach()

  # Log package status with component information
  if(ALL_UNIQUE_COMPONENTS)
    project_log(STATUS "Export package '${ARG_EXPORT_NAME}' is ready with components: [${ALL_UNIQUE_COMPONENTS}]")
  else()
    project_log(STATUS "Export package '${ARG_EXPORT_NAME}' is ready")
  endif()

  # Log installation instructions
  project_log(VERBOSE "To install: cmake --install <build_dir> [--component <name>] [--prefix <path>]")

  # Log detailed component information at VERBOSE level
  if(ALL_UNIQUE_COMPONENTS)
    project_log(VERBOSE "Available components in export '${ARG_EXPORT_NAME}': [${ALL_UNIQUE_COMPONENTS}]")
    project_log(VERBOSE "Install specific component: cmake --install <build_dir> --component <component_name>")
  endif()

  # Mark this export as finalized
  set_property(GLOBAL PROPERTY "_CMAKE_PACKAGE_EXPORT_${ARG_EXPORT_NAME}_FINALIZED" TRUE)

  # Clean up global properties (optional, but good practice)
  set_property(GLOBAL PROPERTY "${EXPORT_PROPERTY_PREFIX}_TARGETS" "")
endfunction(finalize_package)

# ~~~
# Helper function to set default values for multiple arguments
# Takes triplets of: variable_name, default_value, log_description
# Example: _set_default_args(ARG_NAMESPACE "${TARGET_NAME}::" "Namespace" ARG_VERSION "1.0.0" "Version")
# ~~~
function(_set_default_args)
  set(args ${ARGN})
  list(LENGTH args arg_count)

  # Process arguments in groups of 3
  math(EXPR max_index "${arg_count} - 1")
  set(index 0)

  while(index LESS_EQUAL max_index)
    # Get the triplet
    list(GET args ${index} var_name)
    math(EXPR index "${index} + 1")
    if(index GREATER max_index)
      break()
    endif()

    list(GET args ${index} default_value)
    math(EXPR index "${index} + 1")
    if(index GREATER max_index)
      break()
    endif()

    list(GET args ${index} description)
    math(EXPR index "${index} + 1")

    # Set default if variable is not set in parent scope
    if(NOT DEFINED ${var_name} OR "${${var_name}}" STREQUAL "")
      set(${var_name}
          "${default_value}"
          PARENT_SCOPE)
      project_log(DEBUG "  ${description} not provided, using default: ${default_value}")
    endif()
  endwhile()
endfunction()

get_property(
  PL_INITIALIZED GLOBAL
  PROPERTY "PROJECT_LOG_INITIALIZED"
  SET)
if(NOT PL_INITIALIZED)
  function(project_log level)
    # Simplified mock implementation

    # Default context if PROJECT_NAME is not set
    set(context "cmake")
    if(PROJECT_NAME)
      set(context "${PROJECT_NAME}")
    endif()

    # Collect all arguments after the level
    set(msg "")
    if(ARGV)
      list(REMOVE_AT ARGV 0) # Remove the level argument
      string(JOIN " " msg ${ARGV})
    endif()

    # Construct and output the message
    message(${level} "[${context}][${level}] ${msg}")
  endfunction()
endif()

# ~~~
# Internal function that is automatically called at the end of configuration
# to finalize a single package export that hasn't been explicitly finalized
# ~~~
function(_auto_finalize_single_export EXPORT_NAME)
  # Check if already finalized to avoid duplicate finalization
  get_property(is_finalized GLOBAL PROPERTY "_CMAKE_PACKAGE_EXPORT_${EXPORT_NAME}_FINALIZED")
  if(NOT is_finalized)
    project_log(DEBUG "Auto-finalizing export '${EXPORT_NAME}'")
    finalize_package(EXPORT_NAME ${EXPORT_NAME})
    set_property(GLOBAL PROPERTY "_CMAKE_PACKAGE_EXPORT_${EXPORT_NAME}_FINALIZED" TRUE)
  else()
    project_log(DEBUG "Export '${EXPORT_NAME}' already finalized, skipping")
  endif()
endfunction()

# Template validation helper function
function(
  _validate_config_template_placeholders
  template_path
  export_name
  include_files
  public_deps
  component_deps
  consumer_local_source_targets
  source_file_set_properties)
  # Read template content to validate required placeholders exist
  if(NOT EXISTS "${template_path}")
    project_log(FATAL_ERROR "Template file does not exist: ${template_path}")
    return()
  endif()

  file(READ "${template_path}" template_content)

  # Check for required placeholders based on provided parameters
  set(missing_placeholders)

  # Always required placeholder
  if(NOT template_content MATCHES "@ARG_EXPORT_NAME@")
    list(APPEND missing_placeholders "@ARG_EXPORT_NAME@")
  endif()

  # Check placeholders that depend on parameters being provided
  if(include_files AND NOT template_content MATCHES "@PACKAGE_INCLUDE_ON_FIND_PACKAGE@")
    list(APPEND missing_placeholders "@PACKAGE_INCLUDE_ON_FIND_PACKAGE@")
  endif()

  if(public_deps AND NOT template_content MATCHES "@PACKAGE_PUBLIC_DEPENDENCIES_CONTENT@")
    list(APPEND missing_placeholders "@PACKAGE_PUBLIC_DEPENDENCIES_CONTENT@")
  endif()

  if(component_deps AND NOT template_content MATCHES "@PACKAGE_COMPONENT_DEPENDENCIES_CONTENT@")
    list(APPEND missing_placeholders "@PACKAGE_COMPONENT_DEPENDENCIES_CONTENT@")
  endif()

  if(consumer_local_source_targets AND NOT template_content MATCHES "@PACKAGE_CONSUMER_LOCAL_SOURCE_TARGETS_CONTENT@")
    list(APPEND missing_placeholders "@PACKAGE_CONSUMER_LOCAL_SOURCE_TARGETS_CONTENT@")
  endif()

  if(source_file_set_properties AND NOT template_content MATCHES "@PACKAGE_SOURCE_FILE_SET_PROPERTIES_CONTENT@")
    list(APPEND missing_placeholders "@PACKAGE_SOURCE_FILE_SET_PROPERTIES_CONTENT@")
  endif()

  # Report missing placeholders with actionable error message
  if(missing_placeholders)
    set(error_msg "Template '${template_path}' is missing required placeholders for export '${export_name}':")
    foreach(placeholder ${missing_placeholders})
      string(APPEND error_msg "\n  Missing: ${placeholder}")
    endforeach()

    string(APPEND error_msg "\n\nTo fix this, add the missing placeholders to your template file.")
    string(APPEND error_msg "\nRefer to the generic template for guidance:")
    string(APPEND error_msg "\n  ${CMAKE_CURRENT_FUNCTION_LIST_DIR}/generic-config.cmake.in")
    string(APPEND error_msg "\n  ${CMAKE_CURRENT_FUNCTION_LIST_DIR}/cmake/generic-config.cmake.in")

    project_log(FATAL_ERROR "${error_msg}")
  endif()
endfunction()
