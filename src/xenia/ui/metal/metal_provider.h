/**
 ******************************************************************************
 * Xenia : Xbox 360 Emulator Research Project                                 *
 ******************************************************************************
 * Copyright 2024 Ben Vanik. All rights reserved.                             *
 * Released under the BSD license - see LICENSE in the root for more details. *
 ******************************************************************************
 */

#ifndef XENIA_UI_METAL_METAL_PROVIDER_H_
#define XENIA_UI_METAL_METAL_PROVIDER_H_

#include <memory>

#include "xenia/ui/graphics_provider.h"

#ifdef __OBJC__
#import <Metal/Metal.h>
#endif  // __OBJC__

namespace xe {
namespace ui {
namespace metal {

class MetalProvider : public GraphicsProvider {
 public:
  static std::unique_ptr<MetalProvider> Create(bool with_gpu_emulation,
                                               bool with_presentation);

  ~MetalProvider() override;

#ifdef __OBJC__
  id<MTLDevice> device() const {
    return reinterpret_cast<id<MTLDevice>>(device_opaque_);
  }
  id<MTLCommandQueue> command_queue() const {
    return reinterpret_cast<id<MTLCommandQueue>>(command_queue_opaque_);
  }
#endif  // __OBJC__

  std::unique_ptr<Presenter> CreatePresenter(
      Presenter::HostGpuLossCallback host_gpu_loss_callback =
          Presenter::FatalErrorHostGpuLossCallback) override;

  std::unique_ptr<ImmediateDrawer> CreateImmediateDrawer() override;

 private:
  MetalProvider() = default;

  // Stored as void* so this header can be included from plain C++ files without
  // Objective-C. The .mm implementation casts to id<MTLDevice> /
  // id<MTLCommandQueue> as needed.
  void* device_opaque_ = nullptr;
  void* command_queue_opaque_ = nullptr;
};

}  // namespace metal
}  // namespace ui
}  // namespace xe

#endif  // XENIA_UI_METAL_METAL_PROVIDER_H_
