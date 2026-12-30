file(
  WRITE "${root}/src/plugin.cpp"
  [=[
int value();
extern "C" int probe(){return value();}
]=])
file(
  WRITE "${root}/src/main.cpp"
  [=[
#include <dlfcn.h>
#include <cstdio>
int main(int argc, char **argv) {
  if (argc != 2) return 1;
  auto handle = dlopen(argv[1], RTLD_NOW);
  if (!handle) {
    std::puts(dlerror());
    return 2;
  }
  auto probe = reinterpret_cast<int (*)()>(dlsym(handle, "probe"));
  return !probe || probe() != 42;
}
]=])
file(
  APPEND "${root}/src/CMakeLists.txt"
  [=[
add_library(tip_plugin_support SHARED lib.cpp)
add_library(plugin MODULE plugin.cpp)
target_link_libraries(plugin PRIVATE tip_plugin_support)
target_install_package(plugin ADDITIONAL_TARGETS tip_plugin_support)

add_executable(loader main.cpp)
target_link_libraries(loader PRIVATE ${CMAKE_DL_LIBS})
install(TARGETS loader RUNTIME DESTINATION bin)
file(GENERATE OUTPUT "${CMAKE_BINARY_DIR}/plugin-$<CONFIG>" CONTENT "$<TARGET_FILE_NAME:plugin>")
]=])
run("${CMAKE_COMMAND}"
    -S
    "${root}/src"
    -B
    "${build}"
    ${generator}
    -DCMAKE_BUILD_TYPE=Release
    -DCMAKE_INSTALL_LIBDIR=lib)
run("${CMAKE_COMMAND}" --build "${build}" --config Release)
run("${CMAKE_COMMAND}"
    --install
    "${build}"
    --config
    Release
    --prefix
    "${prefix}")
file(RENAME "${prefix}" "${root}/moved")
file(READ "${build}/plugin-Release" plugin)
run("${CMAKE_COMMAND}"
    -E
    env
    --unset=LD_LIBRARY_PATH
    --unset=DYLD_LIBRARY_PATH
    "${root}/moved/bin/loader"
    "${root}/moved/lib/${plugin}")
