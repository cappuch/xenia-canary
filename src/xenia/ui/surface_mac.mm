/**
 ******************************************************************************
 * Xenia : Xbox 360 Emulator Research Project                                 *
 ******************************************************************************
 * Copyright 2024 Ben Vanik. All rights reserved.                             *
 * Released under the BSD license - see LICENSE in the root for more details. *
 ******************************************************************************
 */

#import <QuartzCore/CAMetalLayer.h>

#include "xenia/ui/surface_mac.h"

namespace xe {
namespace ui {

CAMetalLayerSurface::CAMetalLayerSurface(CAMetalLayer* layer) : layer_(layer) {}

CAMetalLayerSurface::~CAMetalLayerSurface() = default;

bool CAMetalLayerSurface::GetSizeImpl(uint32_t& width_out,
                                      uint32_t& height_out) const {
  if (!layer_) {
    width_out = 0;
    height_out = 0;
    return false;
  }
  CGSize size = layer_.drawableSize;
  width_out = static_cast<uint32_t>(size.width);
  height_out = static_cast<uint32_t>(size.height);
  return (width_out > 0 && height_out > 0);
}

}  // namespace ui
}  // namespace xe
