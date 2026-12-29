# The screen library (see screen.h), built into the Linux and Windows apps.
#   Linux: libvpx's static library, so nothing more has to be installed to run FluidLink.
#   Windows: libvpx from vcpkg (scripts/windows-vpx.ps1), found through FL_VPX.
cmake_minimum_required(VERSION 3.13)
project(fluidlink_screen LANGUAGES CXX)

if(WIN32)
  set(FL_VPX "$ENV{FL_VPX}" CACHE PATH "Folder with libvpx's include and lib")
  find_library(VPX_LIB NAMES vpx vpxmd vpxmt PATHS "${FL_VPX}/lib" NO_DEFAULT_PATH REQUIRED)
  add_library(fluidlink_screen SHARED screen.cc win.cc)
  target_include_directories(fluidlink_screen PRIVATE "${FL_VPX}/include")
  target_compile_definitions(fluidlink_screen PRIVATE NOMINMAX _HAS_EXCEPTIONS=0)
  target_compile_options(fluidlink_screen PRIVATE /utf-8 /W3 /EHsc)
  # vcpkg's static libvpx brings the C runtime with it.
  set_property(TARGET fluidlink_screen PROPERTY MSVC_RUNTIME_LIBRARY "MultiThreaded")
  target_link_libraries(fluidlink_screen PRIVATE "${VPX_LIB}" d3d11 dxgi wtsapi32 user32 gdi32)
  target_compile_features(fluidlink_screen PRIVATE cxx_std_17)
else()
  find_package(PkgConfig REQUIRED)
  pkg_check_modules(FLX REQUIRED IMPORTED_TARGET x11 xext xtst xfixes xrandr)
  find_library(VPX_LIB NAMES libvpx.a REQUIRED)
  add_library(fluidlink_screen SHARED screen.cc x11.cc)
  target_link_libraries(fluidlink_screen PRIVATE "${VPX_LIB}" PkgConfig::FLX pthread m ${CMAKE_DL_LIBS})
  pkg_check_modules(FLW REQUIRED IMPORTED_TARGET libpipewire-0.3 gio-unix-2.0)
  add_library(fluidlink_wayland SHARED wayland.cc)
  target_link_libraries(fluidlink_wayland PRIVATE PkgConfig::FLW)
  # PipeWire's headers warn under -Wall with C++.
  target_compile_options(fluidlink_wayland PRIVATE -Wno-missing-field-initializers -Wno-pedantic)
  foreach(t fluidlink_screen fluidlink_wayland)
    target_compile_features(${t} PRIVATE cxx_std_17)
    # Always fast: a debug build of this can't keep up with a screen.
    target_compile_options(${t} PRIVATE -O3 -Wall -fvisibility=hidden)
    set_target_properties(${t} PROPERTIES BUILD_RPATH_USE_ORIGIN ON INSTALL_RPATH "$ORIGIN" BUILD_RPATH "$ORIGIN")
  endforeach()
  target_link_options(fluidlink_screen PRIVATE "-Wl,--exclude-libs,ALL")
endif()
