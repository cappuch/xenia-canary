/**
 ******************************************************************************
 * Xenia : Xbox 360 Emulator Research Project                                 *
 ******************************************************************************
 * Copyright 2024 Ben Vanik. All rights reserved.                             *
 * Released under the BSD license - see LICENSE in the root for more details. *
 ******************************************************************************
 */

#ifndef XENIA_GPU_METAL_METAL_SHARED_MEMORY_H_
#define XENIA_GPU_METAL_METAL_SHARED_MEMORY_H_

#include <utility>

#include "xenia/gpu/shared_memory.h"
#include "xenia/gpu/trace_writer.h"
#include "xenia/memory.h"

namespace xe {
namespace gpu {
namespace metal {

class MetalCommandProcessor;

// Manages a 512 MB MTLBuffer (MTLStorageModeShared) mirroring Xbox 360
// physical memory for GPU vertex/index/texture access.
//
// Unlike D3D12 which uses sparse tiled resources, Metal allocates the full
// buffer upfront. MTLStorageModeShared means CPU and GPU share the same
// physical page — uploads are simple memcpy into the buffer contents pointer.
//
// MTL object handles are stored as void* so this header stays plain C++.
class MetalSharedMemory : public SharedMemory {
 public:
  MetalSharedMemory(MetalCommandProcessor& command_processor, Memory& memory,
                    TraceWriter& trace_writer);
  ~MetalSharedMemory() override;

  bool Initialize();
  void Shutdown(bool from_destructor = false);
  void ClearCache() override;

  // id<MTLBuffer> as void*; callers bridge to id<MTLBuffer> in .mm files.
  void* GetBuffer() const { return buffer_; }

  // Ensures [start, start+length) guest bytes are reflected in the MTLBuffer.
  void RequestRangeForRead(uint32_t start, uint32_t length);

 protected:
  // Metal has no sparse allocation; whole buffer is allocated upfront.
  bool AllocateSparseHostGpuMemoryRange(uint32_t offset_allocations,
                                        uint32_t length_allocations) override;

  bool UploadRanges(const std::pair<uint32_t, uint32_t>* upload_page_ranges,
                    uint32_t num_upload_ranges) override;

 private:
  MetalCommandProcessor& command_processor_;
  TraceWriter& trace_writer_;

  // id<MTLBuffer> stored as void* (retained via __bridge_retained).
  void* buffer_ = nullptr;
  // Raw CPU pointer into the MTLBuffer (valid for MTLStorageModeShared).
  void* buffer_contents_ = nullptr;
};

}  // namespace metal
}  // namespace gpu
}  // namespace xe

#endif  // XENIA_GPU_METAL_METAL_SHARED_MEMORY_H_
