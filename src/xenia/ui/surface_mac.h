/**
 ******************************************************************************
 * Xenia : Xbox 360 Emulator Research Project                                 *
 ******************************************************************************
 * Copyright 2024 Ben Vanik. All rights reserved.                             *
 * Released under the BSD license - see LICENSE in the root for more details. *
 ******************************************************************************
 */

#ifndef XENIA_UI_SURFACE_MAC_H_
#define XENIA_UI_SURFACE_MAC_H_

#include <cstdint>

#include "xenia/ui/surface.h"

// Forward-declare so the header stays pure C++ (no Obj-C types visible to
// callers that may not compile as Objective-C++).
#ifdef __OBJC__
@class CAMetalLayer;
#else
typedef struct objc_object CAMetalLayer;
#endif

namespace xe {
namespace ui {

// Surface backed by a CAMetalLayer, used for Metal rendering on macOS.
class CAMetalLayerSurface : public Surface {
 public:
  explicit CAMetalLayerSurface(CAMetalLayer* layer);
  ~CAMetalLayerSurface() override;

  TypeIndex GetType() const override { return kTypeIndex_CAMetalLayer; }

  CAMetalLayer* layer() const { return layer_; }

 protected:
  bool GetSizeImpl(uint32_t& width_out, uint32_t& height_out) const override;

 private:
  CAMetalLayer* layer_;  // non-owning; lifetime is managed by the NSView
};

}  // namespace ui
}  // namespace xe

#endif  // XENIA_UI_SURFACE_MAC_H_
