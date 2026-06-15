# Copyright 2024 Ben Vanik. All rights reserved.
# Released under the BSD license - see LICENSE in the root for more details.

add_library(xenia-gpu-metal STATIC
  metal_command_processor.h
  metal_command_processor.mm
  metal_graphics_system.h
  metal_graphics_system.cc
  metal_pipeline_cache.h
  metal_pipeline_cache.mm
  metal_shader.h
  metal_shader.mm
  metal_shared_memory.h
  metal_shared_memory.mm
)

target_include_directories(xenia-gpu-metal PRIVATE
  $<$<BOOL:${spirv_cross_SOURCE_DIR}>:${spirv_cross_SOURCE_DIR}>
  ${PROJECT_SOURCE_DIR}/third_party/SPIRV-Cross
)

target_link_libraries(xenia-gpu-metal PUBLIC
  xenia-gpu
  xenia-base
)

if(APPLE)
  target_link_libraries(xenia-gpu-metal PRIVATE
    xenia-ui-metal
    "-framework Metal"
  )
  if(TARGET spirv-cross-msl)
    target_link_libraries(xenia-gpu-metal PRIVATE
      spirv-cross-msl
      spirv-cross-core
      spirv-cross-glsl
    )
  endif()
endif()

xe_target_defaults(xenia-gpu-metal)
