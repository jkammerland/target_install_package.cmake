cmake_minimum_required(VERSION 3.25)

set(root "${TIP_LAYOUT_TEST_ROOT}/check-${CASE}")
file(REMOVE_RECURSE "${root}")
file(MAKE_DIRECTORY "${root}/src")
set(prefix "${root}/prefix")
set(build "${root}/build")
set(generator -G "${TIP_CMAKE_GENERATOR}")
list(APPEND generator "-DCMAKE_CXX_COMPILER=${TIP_CXX_COMPILER}")
foreach(var IN ITEMS MAKE_PROGRAM TOOLCHAIN_FILE GENERATOR_PLATFORM GENERATOR_TOOLSET)
  if(TIP_CMAKE_${var})
    list(APPEND generator "-DCMAKE_${var}=${TIP_CMAKE_${var}}")
  endif()
endforeach()

function(run)
  execute_process(COMMAND ${ARGV} COMMAND_ERROR_IS_FATAL ANY)
endfunction()

file(WRITE "${root}/src/CMakeLists.txt" "cmake_minimum_required(VERSION 3.25)\nproject(check VERSION 1.0 LANGUAGES CXX)\ninclude(\"${TIP_REPO_ROOT}/target_install_package.cmake\")\n")
file(WRITE "${root}/src/lib.cpp" "int value(){return 42;}\n")

include("${CMAKE_CURRENT_LIST_DIR}/checks/${CASE}.cmake")
