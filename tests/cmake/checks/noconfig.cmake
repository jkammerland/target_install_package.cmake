file(APPEND "${root}/src/CMakeLists.txt" "add_library(sample STATIC lib.cpp)\ntarget_install_package(sample)\n")
run("${CMAKE_COMMAND}"
    -S
    "${root}/src"
    -B
    "${build}"
    ${generator}
    -DCMAKE_BUILD_TYPE=)
run("${CMAKE_COMMAND}" --build "${build}")
run("${CMAKE_COMMAND}" --install "${build}" --prefix "${prefix}")

file(WRITE "${root}/use/main.cpp" "int value(); int main(){return value()!=42;}\n")
file(
  WRITE "${root}/use/CMakeLists.txt"
  [=[
cmake_minimum_required(VERSION 3.25)
project(use LANGUAGES CXX)
find_package(sample REQUIRED CONFIG)
add_executable(use main.cpp)
target_link_libraries(use PRIVATE sample::sample)
]=])

foreach(config IN ITEMS RelWithDebInfo MinSizeRel)
  run("${CMAKE_COMMAND}"
      -S
      "${root}/use"
      -B
      "${root}/${config}"
      ${generator}
      "-DCMAKE_PREFIX_PATH=${prefix}"
      "-DCMAKE_BUILD_TYPE=${config}")
  run("${CMAKE_COMMAND}" --build "${root}/${config}")
endforeach()
