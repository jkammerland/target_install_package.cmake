file(WRITE "${root}/src/middle.cpp" "int value(); int middle(){return value();}\n")
file(WRITE "${root}/src/wrapper.cpp" "int wrapper(){return 0;}\n")
file(WRITE "${root}/src/app.cpp" "int middle(); int main(){return middle()!=42;}\n")
file(APPEND "${root}/src/CMakeLists.txt" "include(\"${TIP_REPO_ROOT}/export_cpack.cmake\")\n")
file(
  APPEND "${root}/src/CMakeLists.txt"
  [=[
add_subdirectory(program)
if(scenario STREQUAL "parent")
  target_deploy_package(app COMPONENT Deploy)
endif()
]=])
file(
  WRITE "${root}/src/program/CMakeLists.txt"
  [=[
set(CMAKE_WINDOWS_EXPORT_ALL_SYMBOLS ON)
add_library(tip_leaf SHARED ../lib.cpp)
add_library(tip_middle SHARED ../middle.cpp)
add_library(bridge INTERFACE IMPORTED)
add_library(local_api INTERFACE IMPORTED)
target_link_libraries(local_api INTERFACE tip_middle)
target_link_libraries(bridge INTERFACE tip_leaf)
target_link_libraries(tip_middle PRIVATE bridge)
if(CMAKE_SYSTEM_NAME STREQUAL "Linux" AND scenario STREQUAL "regular")
  set_target_properties(tip_leaf PROPERTIES VERSION 2.1 SOVERSION 2)
endif()
if(UNIX)
  set_property(TARGET tip_middle PROPERTY LIBRARY_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/private")
endif()

add_executable(app ../app.cpp)
add_library(wrapper STATIC ../wrapper.cpp)
target_link_libraries(wrapper INTERFACE local_api)
target_link_libraries(app PRIVATE wrapper)
file(GENERATE OUTPUT "${CMAKE_BINARY_DIR}/app-$<CONFIG>.txt" CONTENT "$<TARGET_FILE:app>")

if(scenario STREQUAL "implicit")
  export_cpack(GENERATORS TGZ)
elseif(scenario STREQUAL "mixed")
  export_cpack(GENERATORS TGZ COMPONENTS Deploy Runtime)
else()
  export_cpack(GENERATORS TGZ COMPONENTS Deploy ADDITIONAL_CPACK_VARS CPACK_SET_DESTDIR OFF)
endif()

if(NOT scenario STREQUAL "parent")
  target_deploy_package(app COMPONENT Deploy)
endif()
if(scenario STREQUAL "collision")
  target_install_package(tip_leaf COMPONENT Deploy)
elseif(scenario STREQUAL "manual")
  install(FILES ../lib.cpp DESTINATION share COMPONENT Deploy)
elseif(scenario STREQUAL "duplicate")
  target_deploy_package(app COMPONENT Deploy)
elseif(scenario STREQUAL "regular")
  target_install_package(app)
  set(CMAKE_INSTALL_LIBDIR private/lib)
  target_deploy_package(app COMPONENT Second)
endif()
]=])

function(check_invalid scenario expected)
  execute_process(
    COMMAND "${CMAKE_COMMAND}" -S "${root}/src" -B "${root}/${scenario}" ${generator} "-Dscenario=${scenario}"
    RESULT_VARIABLE status
    ERROR_VARIABLE message)
  if(status EQUAL 0 OR NOT message MATCHES "${expected}")
    message(FATAL_ERROR "Unexpected result for ${scenario}: ${message}")
  endif()
endfunction()
check_invalid(parent "directory that defines")
check_invalid(implicit "Select COMPONENTS explicitly")
check_invalid(mixed "alone to avoid duplicate")
check_invalid(collision "conflicts with an ordinary")
check_invalid(manual "conflicts with an ordinary")
check_invalid(duplicate "Duplicate deployment")

function(check_payload directory)
  file(
    GLOB_RECURSE payload
    RELATIVE "${directory}"
    "${directory}/*")
  list(LENGTH payload count)
  if(CMAKE_HOST_SYSTEM_NAME STREQUAL "Linux" AND scenario STREQUAL "regular")
    file(GLOB_RECURSE links "${directory}/libtip_leaf.so" "${directory}/libtip_leaf.so.2")
    foreach(link IN LISTS links)
      if(NOT IS_SYMLINK "${link}" OR NOT EXISTS "${link}")
        message(FATAL_ERROR "Expected a working version symlink: ${link}")
      endif()
    endforeach()
    list(LENGTH links link_count)
    if(NOT count EQUAL 5 OR NOT link_count EQUAL 2)
      message(FATAL_ERROR "Expected both version links and three binaries, got ${payload}")
    endif()
  elseif(NOT count EQUAL 3)
    message(FATAL_ERROR "Expected one executable and two shared libraries, got ${payload}")
  endif()
  if(WIN32)
    set(suffix ".exe")
  endif()
  run("${CMAKE_COMMAND}" -E env --unset=LD_LIBRARY_PATH --unset=DYLD_LIBRARY_PATH "${directory}/bin/app${suffix}")
endfunction()

foreach(scenario IN ITEMS standalone regular)
  set(build "${root}/build-${scenario}")
  set(prefix "${root}/stage-${scenario}")
  run("${CMAKE_COMMAND}"
      -S
      "${root}/src"
      -B
      "${build}"
      ${generator}
      "-Dscenario=${scenario}"
      -DCMAKE_BUILD_TYPE=Release
      -DCMAKE_INSTALL_LIBDIR=lib
      -DCMAKE_INSTALL_BINDIR=bin)
  run("${CMAKE_COMMAND}" --build "${build}" --config Release)
  file(READ "${build}/app-Release.txt" app)
  run("${app}")

  set(strip "")
  if(UNIX)
    set(strip --strip)
  endif()
  run("${CMAKE_COMMAND}"
      --install
      "${build}"
      --config
      Release
      --prefix
      "${prefix}"
      --component
      Deploy
      ${strip})
  file(STRINGS "${build}/install_manifest_Deploy.txt" installed)
  set(unique "${installed}")
  list(REMOVE_DUPLICATES unique)
  if(NOT "${unique}" STREQUAL "${installed}")
    message(FATAL_ERROR "Duplicate deployment rules: ${installed}")
  endif()

  if(scenario STREQUAL "regular")
    run("${CMAKE_COMMAND}"
        --install
        "${build}"
        --config
        Release
        --prefix
        "${root}/second"
        --component
        Second)
  endif()
  run("${CMAKE_COMMAND}"
      --install
      "${build}"
      --config
      Release
      --prefix
      "${root}/ordinary-${scenario}")
  file(GLOB_RECURSE extras "${root}/ordinary-${scenario}/*tip_leaf*" "${root}/ordinary-${scenario}/*tip_middle*")
  if(extras)
    message(FATAL_ERROR "Unexpected deployment artifacts: ${extras}")
  endif()

  set(packages "${root}/packages-${scenario}")
  run("${CMAKE_CPACK_COMMAND}"
      --config
      "${build}/CPackConfig.cmake"
      -C
      Release
      -B
      "${packages}")
  file(GLOB archives "${packages}/*.tar.gz")
  list(LENGTH archives count)
  if(NOT count EQUAL 1)
    message(FATAL_ERROR "Expected one deployment archive: ${archives}")
  endif()

  # Neither the install nor the archive may rely on the original build directory.
  file(RENAME "${build}" "${build}-hidden")
  file(RENAME "${prefix}" "${prefix}-moved")
  check_payload("${prefix}-moved")
  if(scenario STREQUAL "regular")
    check_payload("${root}/second")
  endif()
  file(ARCHIVE_EXTRACT INPUT "${archives}" DESTINATION "${prefix}-extracted")
  check_payload("${prefix}-extracted")
endforeach()

# A provider built in a separate project is outside the deployment boundary.
file(
  WRITE "${root}/provider/CMakeLists.txt"
  [=[
cmake_minimum_required(VERSION 4.5)
project(provider LANGUAGES CXX)
set(CMAKE_WINDOWS_EXPORT_ALL_SYMBOLS ON)
add_library(external SHARED ../src/lib.cpp)
install(TARGETS external EXPORT provider)
install(EXPORT provider FILE ProviderConfig.cmake DESTINATION cmake)
]=])
run("${CMAKE_COMMAND}"
    -S
    "${root}/provider"
    -B
    "${root}/provider-build"
    ${generator}
    -DCMAKE_BUILD_TYPE=Release)
run("${CMAKE_COMMAND}" --build "${root}/provider-build" --config Release)
run("${CMAKE_COMMAND}"
    --install
    "${root}/provider-build"
    --config
    Release
    --prefix
    "${root}/sdk")

file(WRITE "${root}/client/CMakeLists.txt" "cmake_minimum_required(VERSION 4.5)\nproject(client LANGUAGES CXX)\ninclude(\"${TIP_REPO_ROOT}/target_install_package.cmake\")\n")
file(
  APPEND "${root}/client/CMakeLists.txt"
  [=[
find_package(Provider CONFIG REQUIRED)
add_library(api INTERFACE)
target_link_libraries(api INTERFACE external)
add_executable(client main.cpp)
target_link_libraries(client PRIVATE api)
target_deploy_package(client COMPONENT Client)
]=])
file(WRITE "${root}/client/main.cpp" "int value(); int main(){return value()!=42;}\n")
run("${CMAKE_COMMAND}"
    -S
    "${root}/client"
    -B
    "${root}/client-build"
    ${generator}
    -DCMAKE_BUILD_TYPE=Release
    "-DProvider_DIR=${root}/sdk/cmake")
run("${CMAKE_COMMAND}" --build "${root}/client-build" --config Release)
run("${CMAKE_COMMAND}"
    --install
    "${root}/client-build"
    --config
    Release
    --component
    Client
    --prefix
    "${root}/client-stage")
file(
  GLOB_RECURSE files
  RELATIVE "${root}/client-stage"
  "${root}/client-stage/*")
if(NOT files STREQUAL "bin/client" AND NOT files STREQUAL "bin/client.exe")
  message(FATAL_ERROR "Unexpected imported provider payload: ${files}")
endif()
