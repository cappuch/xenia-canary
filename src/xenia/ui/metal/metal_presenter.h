/**
 ******************************************************************************
 * Xenia : Xbox 360 Emulator Research Project                                 *
 ******************************************************************************
 * Copyright 2024 Ben Vanik. All rights reserved.                             *
 * Released under the BSD license - see LICENSE in the root for more details. *
 ******************************************************************************
 */

#ifndef XENIA_UI_METAL_METAL_PRESENTER_H_
#define XENIA_UI_METAL_METAL_PRESENTER_H_

#include <cstdint>
#include <functional>
#include <memory>

#include "xenia/ui/metal/metal_provider.h"
#include "xenia/ui/presenter.h"
#include "xenia/ui/surface.h"

#ifdef __OBJC__
#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>
#endif  // __OBJC__

namespace xe {
namespace ui {
namespace metal {

// UIDrawContext subclass carrying the Metal command buffer for this frame so
// that ImmediateDrawer implementations can encode UI draw calls into it.
class MetalUIDrawContext final : public UIDrawContext {
 public:
  MetalUIDrawContext(Presenter& presenter, uint32_t render_target_width,
                     uint32_t render_target_height
#ifdef __OBJC__
                     ,
                     id<MTLCommandBuffer> command_buffer,
                     id<MTLRenderCommandEncoder> encoder
#endif  // __OBJC__
                     )
      : UIDrawContext(presenter, render_target_width, render_target_height)
#ifdef __OBJC__
        ,
        command_buffer_(command_buffer),
        encoder_(encoder)
#endif  // __OBJC__
  {
  }

#ifdef __OBJC__
  id<MTLCommandBuffer> command_buffer() const { return command_buffer_; }
  id<MTLRenderCommandEncoder> encoder() const { return encoder_; }
#endif  // __OBJC__

 private:
#ifdef __OBJC__
  id<MTLCommandBuffer> command_buffer_;
  id<MTLRenderCommandEncoder> encoder_;
#else
  void* command_buffer_ = nullptr;
  void* encoder_ = nullptr;
#endif  // __OBJC__
};

class MetalPresenter final : public Presenter {
 public:
  static std::unique_ptr<MetalPresenter> Create(
      HostGpuLossCallback host_gpu_loss_callback, MetalProvider* provider);

  ~MetalPresenter() override;

  Surface::TypeFlags GetSupportedSurfaceTypes() const override;

  bool CaptureGuestOutput(RawImage& image_out) override;

 protected:
  SurfacePaintConnectResult ConnectOrReconnectPaintingToSurfaceFromUIThread(
      Surface& new_surface, uint32_t new_surface_width,
      uint32_t new_surface_height, bool was_paintable,
      bool& is_vsync_implicit_out) override;

  void DisconnectPaintingFromSurfaceFromUIThreadImpl() override;

  bool RefreshGuestOutputImpl(
      uint32_t mailbox_index, uint32_t frontbuffer_width,
      uint32_t frontbuffer_height,
      std::function<bool(GuestOutputRefreshContext& context)> refresher,
      bool& is_8bpc_out_ref) override;

  PaintResult PaintAndPresentImpl(bool execute_ui_drawers) override;

 private:
  explicit MetalPresenter(HostGpuLossCallback host_gpu_loss_callback,
                          MetalProvider* provider)
      : Presenter(host_gpu_loss_callback), provider_(provider) {}

  bool Initialize();

  MetalProvider* provider_;

  // The CAMetalLayer we are currently connected to (nil when disconnected).
  // Stored as void* so the header doesn't require Objective-C.
  void* metal_layer_ = nullptr;

  // Width/height recorded when we last (re)connected.
  uint32_t connected_surface_width_ = 0;
  uint32_t connected_surface_height_ = 0;

  // Guest output mailbox textures (one per mailbox slot).
  // Stored as void* (actually id<MTLTexture>).
  static constexpr uint32_t kGuestOutputTextureCount = kGuestOutputMailboxSize;
  void* guest_output_textures_[kGuestOutputTextureCount] = {};
  uint32_t guest_output_texture_width_ = 0;
  uint32_t guest_output_texture_height_ = 0;
};

// GuestOutputRefreshContext that carries a Metal texture for the GPU emulation
// thread to render into.
class MetalGuestOutputRefreshContext final
    : public Presenter::GuestOutputRefreshContext {
 public:
  MetalGuestOutputRefreshContext(bool& is_8bpc_out_ref
#ifdef __OBJC__
                                 ,
                                 id<MTLTexture> texture
#endif  // __OBJC__
                                 )
      : GuestOutputRefreshContext(is_8bpc_out_ref)
#ifdef __OBJC__
        ,
        texture_(texture)
#endif  // __OBJC__
  {
  }

#ifdef __OBJC__
  id<MTLTexture> texture() const { return texture_; }
#endif  // __OBJC__

 private:
#ifdef __OBJC__
  id<MTLTexture> texture_;
#else
  void* texture_ = nullptr;
#endif  // __OBJC__
};

}  // namespace metal
}  // namespace ui
}  // namespace xe

#endif  // XENIA_UI_METAL_METAL_PRESENTER_H_
