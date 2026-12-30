cmake_minimum_required(VERSION 4.5)
project(Use LANGUAGES CXX)

find_package(${mode} CONFIG REQUIRED)
if(NOT TARGET Vendor::implementation)
  message(FATAL_ERROR "${mode} did not discover TipProvider")
endif()
add_executable(use main.cpp)
target_link_libraries(use PRIVATE ${mode}::${mode})
