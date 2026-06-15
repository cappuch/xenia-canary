# Copyright 2024 Ben Vanik. All rights reserved.
# Released under the BSD license - see LICENSE in the root for more details.

add_library(xenia-ui-metal STATIC)

# All source files in this directory are macOS-only (.mm / Obj-C++).
if(APPLE)
  target_sources(xenia-ui-metal PRIVATE
    ${CMAKE_CURRENT_SOURCE_DIR}/metal_immediate_drawer.h
    ${CMAKE_CURRENT_SOURCE_DIR}/metal_immediate_drawer.mm
    ${CMAKE_CURRENT_SOURCE_DIR}/metal_presenter.h
    ${CMAKE_CURRENT_SOURCE_DIR}/metal_presenter.mm
    ${CMAKE_CURRENT_SOURCE_DIR}/metal_provider.h
    ${CMAKE_CURRENT_SOURCE_DIR}/metal_provider.mm
  )

  target_link_libraries(xenia-ui-metal PRIVATE
    "-framework Metal"
    "-framework QuartzCore"
    "-framework Cocoa"
  )
endif()

target_link_libraries(xenia-ui-metal PUBLIC
  xenia-ui
  xenia-base
)

xe_target_defaults(xenia-ui-metal)
