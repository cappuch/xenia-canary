/**
 ******************************************************************************
 * Xenia : Xbox 360 Emulator Research Project                                 *
 ******************************************************************************
 * Copyright 2024 Ben Vanik. All rights reserved.                             *
 * Released under the BSD license - see LICENSE in the root for more details. *
 ******************************************************************************
 */

#include "xenia/ui/metal/metal_presenter.h"

#include <cstdint>
#include <cstring>

#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>

#include "xenia/base/logging.h"
#include "xenia/ui/surface_mac.h"

namespace xe {
namespace ui {
namespace metal {

// ── helpers ────────────────────────────────────────────────────────────────

// Guest output pixel format: 10-bit RGB stored as A2B10G10R10 (matching the
// format used by the Vulkan backend: VK_FORMAT_A2B10G10R10_UNORM_PACK32).
// MTLPixelFormatBGR10A2Unorm is the closest Metal equivalent.
static constexpr MTLPixelFormat kGuestOutputMTLFormat =
    MTLPixelFormatBGR10A2Unorm;

// ── MetalPresenter::Create ─────────────────────────────────────────────────

// static
std::unique_ptr<MetalPresenter> MetalPresenter::Create(
    HostGpuLossCallback host_gpu_loss_callback, MetalProvider* provider) {
  auto presenter = std::unique_ptr<MetalPresenter>(
      new MetalPresenter(host_gpu_loss_callback, provider));
  if (!presenter->Initialize()) {
    return nullptr;
  }
  // InitializeCommonSurfaceIndependent sets up the Presenter base class
  // mailbox and related state.
  if (!presenter->InitializeCommonSurfaceIndependent()) {
    return nullptr;
  }
  return presenter;
}

MetalPresenter::~MetalPresenter() {
  // Release all guest-output textures.
  for (uint32_t i = 0; i < kGuestOutputTextureCount; ++i) {
    if (guest_output_textures_[i]) {
      id<MTLTexture> tex =
          (__bridge_transfer id<MTLTexture>)guest_output_textures_[i];
      (void)tex;
      guest_output_textures_[i] = nullptr;
    }
  }
  // metal_layer_ is a weak reference (not retained by us).
  metal_layer_ = nullptr;
}

bool MetalPresenter::Initialize() {
  // Nothing to initialise here yet; Metal objects are created on demand when
  // the surface is connected.
  return true;
}

// ── Surface type support ───────────────────────────────────────────────────

Surface::TypeFlags MetalPresenter::GetSupportedSurfaceTypes() const {
  return Surface::kTypeFlag_CAMetalLayer;
}

// ── Surface connection ─────────────────────────────────────────────────────

Presenter::SurfacePaintConnectResult
MetalPresenter::ConnectOrReconnectPaintingToSurfaceFromUIThread(
    Surface& new_surface, uint32_t new_surface_width,
    uint32_t new_surface_height, bool was_paintable,
    bool& is_vsync_implicit_out) {
  if (new_surface.GetType() != Surface::kTypeIndex_CAMetalLayer) {
    return SurfacePaintConnectResult::kFailureSurfaceUnusable;
  }

  auto& mac_surface = static_cast<CAMetalLayerSurface&>(new_surface);
  CAMetalLayer* layer = mac_surface.layer();
  if (!layer) {
    return SurfacePaintConnectResult::kFailureSurfaceUnusable;
  }

  id<MTLDevice> device =
      provider_->device();

  // Configure the layer.
  layer.device = device;
  layer.pixelFormat = MTLPixelFormatBGRA8Unorm;
  layer.framebufferOnly = YES;
  layer.drawableSize = CGSizeMake(new_surface_width, new_surface_height);

  // Store a weak (non-retained) reference to the layer. The layer is owned by
  // the window; we merely use it while connected.
  metal_layer_ = (__bridge void*)layer;
  connected_surface_width_ = new_surface_width;
  connected_surface_height_ = new_surface_height;

  // CAMetalLayer on macOS does not impose an implicit vsync wait in the
  // displayLink / paint path; vsync is handled by the Core Animation
  // compositing pipeline independently.
  is_vsync_implicit_out = false;

  return was_paintable ? SurfacePaintConnectResult::kSuccess
                       : SurfacePaintConnectResult::kSuccess;
}

void MetalPresenter::DisconnectPaintingFromSurfaceFromUIThreadImpl() {
  metal_layer_ = nullptr;
  connected_surface_width_ = 0;
  connected_surface_height_ = 0;
}

// ── Guest output refresh ───────────────────────────────────────────────────

bool MetalPresenter::RefreshGuestOutputImpl(
    uint32_t mailbox_index, uint32_t frontbuffer_width,
    uint32_t frontbuffer_height,
    std::function<bool(GuestOutputRefreshContext& context)> refresher,
    bool& is_8bpc_out_ref) {
  if (!frontbuffer_width || !frontbuffer_height) {
    return false;
  }

  id<MTLDevice> device =
      provider_->device();
  if (!device) {
    return false;
  }

  // (Re)create the guest output texture if the size changed.
  if (frontbuffer_width != guest_output_texture_width_ ||
      frontbuffer_height != guest_output_texture_height_) {
    // Release all existing textures.
    for (uint32_t i = 0; i < kGuestOutputTextureCount; ++i) {
      if (guest_output_textures_[i]) {
        id<MTLTexture> tex =
            (__bridge_transfer id<MTLTexture>)guest_output_textures_[i];
        (void)tex;
        guest_output_textures_[i] = nullptr;
      }
    }

    MTLTextureDescriptor* desc = [MTLTextureDescriptor
        texture2DDescriptorWithPixelFormat:kGuestOutputMTLFormat
                                     width:frontbuffer_width
                                    height:frontbuffer_height
                                 mipmapped:NO];
    desc.usage = MTLTextureUsageShaderRead | MTLTextureUsageRenderTarget;
    desc.storageMode = MTLStorageModePrivate;

    for (uint32_t i = 0; i < kGuestOutputTextureCount; ++i) {
      id<MTLTexture> tex = [device newTextureWithDescriptor:desc];
      if (!tex) {
        XELOGE("MetalPresenter: failed to create guest output texture {}", i);
        return false;
      }
      guest_output_textures_[i] = (__bridge_retained void*)tex;
    }
    guest_output_texture_width_ = frontbuffer_width;
    guest_output_texture_height_ = frontbuffer_height;
  }

  id<MTLTexture> texture =
      (__bridge id<MTLTexture>)guest_output_textures_[mailbox_index];

  MetalGuestOutputRefreshContext context(is_8bpc_out_ref, texture);
  return refresher(context);
}

// ── Paint and present ──────────────────────────────────────────────────────

Presenter::PaintResult MetalPresenter::PaintAndPresentImpl(
    bool execute_ui_drawers) {
  CAMetalLayer* layer = (__bridge CAMetalLayer*)metal_layer_;
  if (!layer) {
    return PaintResult::kNotPresented;
  }

  id<MTLCommandQueue> queue =
      provider_->command_queue();
  if (!queue) {
    return PaintResult::kNotPresented;
  }

  // Obtain the next drawable from the layer.
  id<CAMetalDrawable> drawable = [layer nextDrawable];
  if (!drawable) {
    // Drawable may be nil if the layer is not yet on screen.
    return PaintResult::kNotPresented;
  }

  id<MTLCommandBuffer> command_buffer = [queue commandBuffer];
  if (!command_buffer) {
    return PaintResult::kNotPresented;
  }

  // Acquire guest output (if any) for this frame.
  uint32_t mailbox_index = UINT32_MAX;
  GuestOutputProperties guest_props;
  GuestOutputPaintConfig paint_config;
  {
    auto consumer_lock =
        ConsumeGuestOutput(&mailbox_index, &guest_props, &paint_config);
    // consumer_lock is released at end of this block, before we encode.
  }

  // ── Build a render pass to the drawable texture ──────────────────────────
  MTLRenderPassDescriptor* pass_desc =
      [MTLRenderPassDescriptor renderPassDescriptor];
  pass_desc.colorAttachments[0].texture = drawable.texture;
  pass_desc.colorAttachments[0].loadAction = MTLLoadActionClear;
  pass_desc.colorAttachments[0].storeAction = MTLStoreActionStore;
  // Letterbox / background: solid black.
  pass_desc.colorAttachments[0].clearColor =
      MTLClearColorMake(0.0, 0.0, 0.0, 1.0);

  id<MTLRenderCommandEncoder> encoder =
      [command_buffer renderCommandEncoderWithDescriptor:pass_desc];

  // If there is guest output and a matching texture, blit it.
  // For a stub presenter we simply clear to black; a full implementation would
  // run the appropriate scaling / sharpening shader pipeline here.
  if (mailbox_index != UINT32_MAX && guest_props.IsActive() &&
      mailbox_index < kGuestOutputTextureCount &&
      guest_output_textures_[mailbox_index]) {
    // Full implementation: encode guest output draw calls using the paint flow
    // returned by GetGuestOutputPaintFlow(). For now this is intentionally
    // left as a clear-to-black stub.
    (void)paint_config;
  }

  // Execute UI drawers (overlays such as the profiler / Dear ImGui).
  if (execute_ui_drawers) {
    uint32_t rt_width =
        connected_surface_width_ ? connected_surface_width_ : 1;
    uint32_t rt_height =
        connected_surface_height_ ? connected_surface_height_ : 1;
    MetalUIDrawContext ui_ctx(*this, rt_width, rt_height,
                              command_buffer, encoder);
    ExecuteUIDrawersFromUIThread(ui_ctx);
  }

  [encoder endEncoding];

  // Schedule presentation and commit.
  [command_buffer presentDrawable:drawable];
  [command_buffer commit];

  return PaintResult::kPresented;
}

// ── Guest output capture ───────────────────────────────────────────────────

bool MetalPresenter::CaptureGuestOutput(RawImage& image_out) {
  // Not implemented for the stub.
  (void)image_out;
  return false;
}

}  // namespace metal
}  // namespace ui
}  // namespace xe
