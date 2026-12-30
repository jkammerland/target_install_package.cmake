file(WRITE "${root}/src/middle.cpp" "int value(); int middle(){return value();}\n")
file(WRITE "${root}/src/app.cpp" "int middle(); int main(){return middle()!=42;}\n")
file(APPEND "${root}/src/CMakeLists.txt" "include(\"${TIP_REPO_ROOT}/export_cpack.cmake\")\n")
file(
  APPEND "${root}/src/CMakeLists.txt"
  [=[
set(CMAKE_WINDOWS_EXPORT_ALL_SYMBOLS ON)
add_library(tip_leaf SHARED lib.cpp)
add_library(tip_middle SHARED middle.cpp)
target_link_libraries(tip_middle PRIVATE tip_leaf)
# Transitive targets without their own installation rule need the loader path at link time.
set_property(TARGET tip_middle PROPERTY BUILD_WITH_INSTALL_RPATH ON)
if(CHECK_UNCONFIGURED)
  set_property(TARGET tip_middle PROPERTY INSTALL_RPATH "")
elseif(APPLE)
  set_property(TARGET tip_middle PROPERTY INSTALL_RPATH "@loader_path")
elseif(UNIX)
  set_property(TARGET tip_middle PROPERTY INSTALL_RPATH "$ORIGIN")
endif()

add_executable(app app.cpp)
target_link_libraries(app PRIVATE tip_middle)
target_install_package(app RUNTIME_DEPENDENCY_COMPONENT Deploy)
target_install_package(app EXPORT_NAME Other RUNTIME_DEPENDENCY_COMPONENT Second)
export_cpack(GENERATORS TGZ)
]=])
execute_process(COMMAND "${CMAKE_COMMAND}" -S "${root}/src" -B "${build}" ${generator} -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_LIBDIR=lib -DCMAKE_INSTALL_BINDIR=bin
                ERROR_VARIABLE messages COMMAND_ERROR_IS_FATAL ANY)
if(messages MATCHES "omits manual install components")
  message(FATAL_ERROR "Deployment components should be opt-in: ${messages}")
endif()
run("${CMAKE_COMMAND}" --build "${build}" --config Release)
foreach(component IN ITEMS Deploy Second)
  set(prefix "${root}/stage-${component}")
  run("${CMAKE_COMMAND}"
      --install
      "${build}"
      --prefix
      "${prefix}"
      --config
      Release
      --component
      "${component}")
  file(RENAME "${prefix}" "${root}/moved-${component}")
  file(
    GLOB_RECURSE payload
    RELATIVE "${root}/moved-${component}"
    "${root}/moved-${component}/*")
  list(LENGTH payload count)
  if(NOT count EQUAL 3)
    message(FATAL_ERROR "Expected one executable and two shared libraries, got ${payload}")
  endif()
  if(WIN32)
    set(suffix ".exe")
  endif()
  run("${CMAKE_COMMAND}" -E env --unset=LD_LIBRARY_PATH --unset=DYLD_LIBRARY_PATH "${root}/moved-${component}/bin/app${suffix}")
endforeach()

# EXCLUDE_FROM_ALL keeps the ordinary package free of deployment-only libraries.
run("${CMAKE_COMMAND}"
    --install
    "${build}"
    --config
    Release
    --prefix
    "${root}/ordinary")
file(GLOB_RECURSE extras "${root}/ordinary/*tip_leaf*" "${root}/ordinary/*tip_middle*")
if(extras)
  message(FATAL_ERROR "Unexpected deployment artifacts: ${extras}")
endif()

if(UNIX)
  execute_process(COMMAND "${CMAKE_COMMAND}" -S "${root}/src" -B "${root}/warning" ${generator} -DCHECK_UNCONFIGURED=ON ERROR_VARIABLE diagnostic COMMAND_ERROR_IS_FATAL ANY)
  if(NOT diagnostic MATCHES "BUILD_WITH_INSTALL_RPATH")
    message(FATAL_ERROR "Missing private library deployment warning: ${diagnostic}")
  endif()
endif()
