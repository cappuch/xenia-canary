/**
 ******************************************************************************
 * Xenia : Xbox 360 Emulator Research Project                                 *
 ******************************************************************************
 * Copyright 2024 Ben Vanik. All rights reserved.                             *
 * Released under the BSD license - see LICENSE in the root for more details. *
 ******************************************************************************
 */

#include "xenia/ui/metal/metal_immediate_drawer.h"

#include <cstdint>
#include <memory>

#include "xenia/ui/immediate_drawer.h"

namespace xe {
namespace ui {
namespace metal {

// A minimal ImmediateTexture that holds no GPU resources (stub).
class MetalImmediateTexture final : public ImmediateTexture {
 public:
  MetalImmediateTexture(uint32_t width, uint32_t height)
      : ImmediateTexture(width, height) {}
  ~MetalImmediateTexture() override = default;
};

MetalImmediateDrawer::MetalImmediateDrawer(MetalProvider* provider)
    : provider_(provider) {}

std::unique_ptr<ImmediateTexture> MetalImmediateDrawer::CreateTexture(
    uint32_t width, uint32_t height, ImmediateTextureFilter /*filter*/,
    bool /*is_repeated*/, const uint8_t* /*data*/) {
  // Stub: return a texture object that carries width/height but no GPU data.
  return std::make_unique<MetalImmediateTexture>(width, height);
}

void MetalImmediateDrawer::BeginDrawBatch(
    const ImmediateDrawBatch& /*batch*/) {}

void MetalImmediateDrawer::Draw(const ImmediateDraw& /*draw*/) {}

void MetalImmediateDrawer::EndDrawBatch() {}

}  // namespace metal
}  // namespace ui
}  // namespace xe
