/**
 ******************************************************************************
 * Xenia : Xbox 360 Emulator Research Project                                 *
 ******************************************************************************
 * Copyright 2024 Ben Vanik. All rights reserved.                             *
 * Released under the BSD license - see LICENSE in the root for more details. *
 ******************************************************************************
 */

#include "xenia/ui/metal/metal_provider.h"

#include <memory>

#import <Metal/Metal.h>

#include "xenia/base/logging.h"
#include "xenia/ui/metal/metal_immediate_drawer.h"
#include "xenia/ui/metal/metal_presenter.h"

namespace xe {
namespace ui {
namespace metal {

// static
std::unique_ptr<MetalProvider> MetalProvider::Create(bool with_gpu_emulation,
                                                     bool with_presentation) {
  auto provider = std::unique_ptr<MetalProvider>(new MetalProvider());

  id<MTLDevice> device = MTLCreateSystemDefaultDevice();
  if (!device) {
    XELOGE("MetalProvider: MTLCreateSystemDefaultDevice() returned nil");
    return nullptr;
  }
  provider->device_opaque_ = (__bridge_retained void*)device;

  if (with_presentation) {
    id<MTLCommandQueue> queue = [device newCommandQueue];
    if (!queue) {
      XELOGE("MetalProvider: failed to create MTLCommandQueue");
      return nullptr;
    }
    provider->command_queue_opaque_ = (__bridge_retained void*)queue;
  }

  return provider;
}

MetalProvider::~MetalProvider() {
  if (command_queue_opaque_) {
    // Release the retained ObjC object.
    id<MTLCommandQueue> queue =
        (__bridge_transfer id<MTLCommandQueue>)command_queue_opaque_;
    (void)queue;
    command_queue_opaque_ = nullptr;
  }
  if (device_opaque_) {
    id<MTLDevice> device =
        (__bridge_transfer id<MTLDevice>)device_opaque_;
    (void)device;
    device_opaque_ = nullptr;
  }
}

std::unique_ptr<Presenter> MetalProvider::CreatePresenter(
    Presenter::HostGpuLossCallback host_gpu_loss_callback) {
  return MetalPresenter::Create(host_gpu_loss_callback, this);
}

std::unique_ptr<ImmediateDrawer> MetalProvider::CreateImmediateDrawer() {
  return std::make_unique<MetalImmediateDrawer>(this);
}

}  // namespace metal
}  // namespace ui
}  // namespace xe
