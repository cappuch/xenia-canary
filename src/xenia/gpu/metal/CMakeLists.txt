# Copyright 2024 Ben Vanik. All rights reserved.
# Released under the BSD license - see LICENSE in the root for more details.

add_library(xenia-gpu-metal STATIC)
xe_platform_sources(xenia-gpu-metal ${CMAKE_CURRENT_SOURCE_DIR})
target_link_libraries(xenia-gpu-metal PUBLIC xenia-gpu xenia-base)
if(APPLE)
  target_link_libraries(xenia-gpu-metal PRIVATE
    xenia-ui-metal
    "-framework Metal"
  )
endif()
xe_target_defaults(xenia-gpu-metal)
