/**
 ******************************************************************************
 * Xenia : Xbox 360 Emulator Research Project                                 *
 ******************************************************************************
 * Copyright 2024 Ben Vanik. All rights reserved.                             *
 * Released under the BSD license - see LICENSE in the root for more details. *
 ******************************************************************************
 */

#import <Metal/Metal.h>

#include "xenia/gpu/metal/metal_shared_memory.h"

#include <cstring>

#include "xenia/base/logging.h"
#include "xenia/gpu/metal/metal_command_processor.h"
#include "xenia/memory.h"

namespace xe {
namespace gpu {
namespace metal {

MetalSharedMemory::MetalSharedMemory(MetalCommandProcessor& command_processor,
                                     Memory& memory, TraceWriter& trace_writer)
    : SharedMemory(memory),
      command_processor_(command_processor),
      trace_writer_(trace_writer) {}

MetalSharedMemory::~MetalSharedMemory() { Shutdown(true); }

bool MetalSharedMemory::Initialize() {
  if (!InitializeCommon()) {
    return false;
  }

  // Obtain the Metal device from the command processor's graphics system.
  void* device_ptr = command_processor_.GetMetalDevice();
  if (!device_ptr) {
    XELOGE("MetalSharedMemory: no MTLDevice available");
    return false;
  }
  id<MTLDevice> device = (__bridge id<MTLDevice>)device_ptr;

  // Allocate the full 512 MB shared buffer upfront.
  // MTLStorageModeShared means CPU and GPU share the same physical pages —
  // no explicit synchronisation or staging is required.
  id<MTLBuffer> buf = [device newBufferWithLength:kBufferSize
                                          options:MTLResourceStorageModeShared];
  if (!buf) {
    XELOGE("MetalSharedMemory: failed to allocate {} MB MTLBuffer",
           kBufferSize / (1024 * 1024));
    return false;
  }
  buffer_ = (__bridge_retained void*)buf;
  buffer_contents_ = [buf contents];

  XELOGD("MetalSharedMemory: allocated {} MB shared buffer",
         kBufferSize / (1024 * 1024));
  return true;
}

void MetalSharedMemory::Shutdown(bool from_destructor) {
  if (buffer_) {
    id<MTLBuffer> buf = (__bridge_transfer id<MTLBuffer>)buffer_;
    (void)buf;
    buffer_ = nullptr;
    buffer_contents_ = nullptr;
  }
  ShutdownCommon();
}

void MetalSharedMemory::ClearCache() { SharedMemory::ClearCache(); }

void MetalSharedMemory::RequestRangeForRead(uint32_t start, uint32_t length) {
  RequestRange(start, length);
}

bool MetalSharedMemory::AllocateSparseHostGpuMemoryRange(
    uint32_t offset_allocations, uint32_t length_allocations) {
  // The full buffer is allocated upfront; nothing to do per-range.
  return true;
}

bool MetalSharedMemory::UploadRanges(
    const std::pair<uint32_t, uint32_t>* upload_page_ranges,
    uint32_t num_upload_ranges) {
  if (!buffer_contents_ || !num_upload_ranges) return true;

  for (uint32_t i = 0; i < num_upload_ranges; ++i) {
    const uint32_t page_first = upload_page_ranges[i].first;
    const uint32_t page_count = upload_page_ranges[i].second;
    const uint32_t byte_offset = page_first << page_size_log2();
    const uint32_t byte_length = page_count << page_size_log2();

    // Mark valid before copy so any concurrent invalidation isn't missed.
    MakeRangeValid(byte_offset, byte_length, false);

    std::memcpy(static_cast<uint8_t*>(buffer_contents_) + byte_offset,
                memory().TranslatePhysical<const uint8_t*>(byte_offset),
                byte_length);
  }
  return true;
}

}  // namespace metal
}  // namespace gpu
}  // namespace xe
