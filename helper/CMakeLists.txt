# wxoffice-mcp, see README.md. Needs wxWidgets 3.2 or later (base and net).
cmake_minimum_required(VERSION 3.16)
project(wxoffice_mcp CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
if(NOT CMAKE_BUILD_TYPE AND NOT CMAKE_CONFIGURATION_TYPES)
  set(CMAKE_BUILD_TYPE Release)
endif()

find_package(wxWidgets REQUIRED COMPONENTS net base)
include(${wxWidgets_USE_FILE})

add_executable(wxoffice-mcp main.cpp setup.cpp settings.cpp)
target_link_libraries(wxoffice-mcp PRIVATE ${wxWidgets_LIBRARIES})
if(APPLE)
  # only what is used of the static library, and no symbols
  target_link_options(wxoffice-mcp PRIVATE -Wl,-dead_strip -Wl,-x)
endif()
