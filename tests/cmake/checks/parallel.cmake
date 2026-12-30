file(
  APPEND "${root}/src/CMakeLists.txt"
  [=[
set_property(GLOBAL PROPERTY INSTALL_PARALLEL ON)
add_subdirectory(left)
add_subdirectory(right)
]=])
foreach(side IN ITEMS left right)
  file(WRITE "${root}/src/${side}/${side}.cpp" "int ${side}(){return 21;}\n")
  file(WRITE "${root}/src/${side}/CMakeLists.txt" "add_library(${side} STATIC ${side}.cpp)\n" "target_install_package(${side} EXPORT_NAME Pair)\n"
                                                  "install(FILES ${side}.cpp DESTINATION sources COMPONENT Development)\n")
endforeach()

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
    --config
    Release
    --component
    Development
    --prefix
    "${prefix}"
    --parallel
    2)
file(RENAME "${prefix}" "${root}/moved")
foreach(side IN ITEMS left right)
  run("${CMAKE_COMMAND}" -E compare_files "${root}/src/${side}/${side}.cpp" "${root}/moved/sources/${side}.cpp")
endforeach()

file(WRITE "${root}/use/main.cpp" "int left(); int right(); int main(){return left()+right()!=42;}\n")
file(
  WRITE "${root}/use/CMakeLists.txt"
  [=[
cmake_minimum_required(VERSION 3.25)
project(use LANGUAGES CXX)
find_package(Pair REQUIRED CONFIG)
add_executable(use main.cpp)
target_link_libraries(use PRIVATE Pair::left Pair::right)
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
