/**
 ******************************************************************************
 * Xenia : Xbox 360 Emulator Research Project                                 *
 ******************************************************************************
 * Copyright 2024 Ben Vanik. All rights reserved.                             *
 * Released under the BSD license - see LICENSE in the root for more details. *
 ******************************************************************************
 */

#ifndef XENIA_UI_METAL_METAL_IMMEDIATE_DRAWER_H_
#define XENIA_UI_METAL_METAL_IMMEDIATE_DRAWER_H_

#include <cstdint>
#include <memory>

#include "xenia/ui/immediate_drawer.h"
#include "xenia/ui/metal/metal_provider.h"

namespace xe {
namespace ui {
namespace metal {

// Stub ImmediateDrawer for the Metal backend. All methods are implemented as
// no-ops so the Metal presenter compiles and links correctly. A full
// implementation would use Metal render command encoders to draw textured
// triangles for the Dear ImGui / profiler overlays.
class MetalImmediateDrawer final : public ImmediateDrawer {
 public:
  explicit MetalImmediateDrawer(MetalProvider* provider);
  ~MetalImmediateDrawer() override = default;

  std::unique_ptr<ImmediateTexture> CreateTexture(
      uint32_t width, uint32_t height, ImmediateTextureFilter filter,
      bool is_repeated, const uint8_t* data) override;

  void BeginDrawBatch(const ImmediateDrawBatch& batch) override;
  void Draw(const ImmediateDraw& draw) override;
  void EndDrawBatch() override;

 private:
  MetalProvider* provider_;
};

}  // namespace metal
}  // namespace ui
}  // namespace xe

#endif  // XENIA_UI_METAL_METAL_IMMEDIATE_DRAWER_H_
