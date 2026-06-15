/**
 ******************************************************************************
 * Xenia : Xbox 360 Emulator Research Project                                 *
 ******************************************************************************
 * Copyright 2024 Ben Vanik. All rights reserved.                             *
 * Released under the BSD license - see LICENSE in the root for more details. *
 ******************************************************************************
 */

#import <Metal/Metal.h>

#include "xenia/gpu/metal/metal_command_processor.h"

#include "xenia/base/logging.h"
#include "xenia/gpu/metal/metal_graphics_system.h"
#include "xenia/gpu/metal/metal_shared_memory.h"
#include "xenia/ui/metal/metal_provider.h"

namespace xe {
namespace gpu {
namespace metal {

MetalCommandProcessor::MetalCommandProcessor(
    MetalGraphicsSystem* graphics_system, kernel::KernelState* kernel_state)
    : CommandProcessor(graphics_system, kernel_state) {}

MetalCommandProcessor::~MetalCommandProcessor() = default;

void* MetalCommandProcessor::GetMetalDevice() const {
  auto* gs = static_cast<MetalGraphicsSystem*>(graphics_system_);
  auto* provider =
      static_cast<xe::ui::metal::MetalProvider*>(gs->provider());
  return provider ? provider->device_opaque() : nullptr;
}

void MetalCommandProcessor::ClearCaches() {
  CommandProcessor::ClearCaches();
  if (shared_memory_) shared_memory_->ClearCache();
  if (pipeline_cache_) pipeline_cache_->ClearCache();
}

void MetalCommandProcessor::TracePlaybackWroteMemory(uint32_t base_ptr,
                                                     uint32_t length) {
  if (shared_memory_) {
    shared_memory_->MemoryInvalidationCallback(base_ptr, length, true);
  }
}

void MetalCommandProcessor::RestoreEdramSnapshot(const void* snapshot) {}

bool MetalCommandProcessor::SetupContext() {
  if (!CommandProcessor::SetupContext()) {
    return false;
  }

  shared_memory_ = std::make_unique<MetalSharedMemory>(
      *this, *memory_, trace_writer_);
  if (!shared_memory_->Initialize()) {
    XELOGE("MetalCommandProcessor: MetalSharedMemory initialization failed");
    return false;
  }

  pipeline_cache_ = std::make_unique<MetalPipelineCache>(
      *this, *register_file_);
  if (!pipeline_cache_->Initialize()) {
    XELOGE("MetalCommandProcessor: MetalPipelineCache initialization failed");
    return false;
  }

  XELOGD("MetalCommandProcessor: context set up (SharedMemory + PipelineCache)");
  return true;
}

void MetalCommandProcessor::ShutdownContext() {
  if (pipeline_cache_) {
    pipeline_cache_->Shutdown();
    pipeline_cache_.reset();
  }
  if (shared_memory_) {
    shared_memory_->Shutdown();
    shared_memory_.reset();
  }
  CommandProcessor::ShutdownContext();
}

bool MetalCommandProcessor::IssueDraw(xenos::PrimitiveType prim_type,
                                      uint32_t index_count,
                                      IndexBufferInfo* index_buffer_info,
                                      bool major_mode_explicit) {
  // TODO(metal): Implement draw path (vertex fetch, shader bind, pipeline
  // state object selection, encode render commands).
  return false;
}

bool MetalCommandProcessor::IssueCopy() {
  // TODO(metal): Implement resolve/copy path.
  return false;
}

}  // namespace metal
}  // namespace gpu
}  // namespace xe
