file(WRITE "${root}/src/demo.cppm" "export module demo;\nexport int answer(){return 42;}\n")
file(
  APPEND "${root}/src/CMakeLists.txt"
  [=[
cmake_policy(SET CMP0155 NEW)
add_library(demo STATIC)
target_compile_features(demo PUBLIC cxx_std_20)
target_sources(demo PUBLIC FILE_SET CXX_MODULES FILES demo.cppm)
target_install_package(demo CMAKE_CONFIG_DESTINATION share/cmake/demo)
]=])
run("${CMAKE_COMMAND}"
    -S
    "${root}/src"
    -B
    "${build}"
    ${generator}
    -DCMAKE_BUILD_TYPE=Release)
run("${CMAKE_COMMAND}" --build "${build}" --config Release)
run("${CMAKE_COMMAND}"
    --install
    "${build}"
    --prefix
    "${prefix}"
    --config
    Release)
file(RENAME "${prefix}" "${root}/moved")
file(GLOB metadata "${root}/moved/share/cmake/demo/demo-modules/*.cmake")
if(NOT metadata)
  message(FATAL_ERROR "Missing installed module metadata")
endif()

file(WRITE "${root}/use/main.cpp" "import demo;\nint main(){return answer()!=42;}\n")
file(
  WRITE "${root}/use/CMakeLists.txt"
  [=[
cmake_minimum_required(VERSION 3.28)
project(use LANGUAGES CXX)
find_package(demo REQUIRED CONFIG)
get_target_property(modules demo::demo IMPORTED_CXX_MODULES_RELEASE)
if(NOT modules)
  message(FATAL_ERROR "Missing imported module information for Release")
endif()
add_executable(use main.cpp)
target_link_libraries(use PRIVATE demo::demo)
]=])
run("${CMAKE_COMMAND}"
    -S
    "${root}/use"
    -B
    "${root}/consumer"
    ${generator}
    "-DCMAKE_PREFIX_PATH=${root}/moved"
    -DCMAKE_BUILD_TYPE=Release)
run("${CMAKE_COMMAND}" --build "${root}/consumer" --config Release)
