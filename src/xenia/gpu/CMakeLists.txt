add_library(xenia-gpu STATIC)
xe_platform_sources(xenia-gpu ${CMAKE_CURRENT_SOURCE_DIR})
if(APPLE)
  # On macOS: keep spirv_* sources (used by the Metal backend via SPIRV-Cross),
  # but exclude Vulkan-specific glslang dependency.
  # spirv_cross_SOURCE_DIR is set by FetchContent_MakeAvailable(spirv_cross).
  target_include_directories(xenia-gpu PRIVATE
    $<$<BOOL:${spirv_cross_SOURCE_DIR}>:${spirv_cross_SOURCE_DIR}>
    ${PROJECT_SOURCE_DIR}/third_party/SPIRV-Cross
  )
  target_link_libraries(xenia-gpu PUBLIC dxbc fmt snappy xxhash xenia-base xenia-ui)
  if(TARGET spirv-cross-msl)
    target_link_libraries(xenia-gpu PUBLIC spirv-cross-msl spirv-cross-core)
  endif()
else()
  target_include_directories(xenia-gpu PRIVATE
    ${PROJECT_SOURCE_DIR}/third_party/Vulkan-Headers/include
    ${PROJECT_SOURCE_DIR}/third_party/glslang
  )
  target_link_libraries(xenia-gpu PUBLIC dxbc fmt glslang-spirv snappy xxhash xenia-base xenia-ui)
endif()
xe_target_defaults(xenia-gpu)

if(APPLE)
  add_subdirectory(metal)
endif()

if(XENIA_BUILD_MISC)
  # Shader compiler tool
  add_executable(xenia-gpu-shader-compiler
    ${CMAKE_CURRENT_SOURCE_DIR}/shader_compiler_main.cc
  )
  if(WIN32)
    target_sources(xenia-gpu-shader-compiler PRIVATE
      ${PROJECT_SOURCE_DIR}/src/xenia/base/console_app_main_win.cc)
  else()
    target_sources(xenia-gpu-shader-compiler PRIVATE
      ${PROJECT_SOURCE_DIR}/src/xenia/base/console_app_main_posix.cc)
  endif()
  target_include_directories(xenia-gpu-shader-compiler PRIVATE
    ${PROJECT_SOURCE_DIR}/third_party/Vulkan-Headers/include
    ${PROJECT_SOURCE_DIR}/third_party/glslang
  )
  target_link_libraries(xenia-gpu-shader-compiler PRIVATE
    dxbc fmt glslang-spirv snappy xenia-base xenia-gpu xenia-ui xenia-ui-vulkan
  )
  xe_target_defaults(xenia-gpu-shader-compiler)
endif()
