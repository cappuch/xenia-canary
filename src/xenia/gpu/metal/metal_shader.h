/**
 ******************************************************************************
 * Xenia : Xbox 360 Emulator Research Project                                 *
 ******************************************************************************
 * Copyright 2024 Ben Vanik. All rights reserved.                             *
 * Released under the BSD license - see LICENSE in the root for more details. *
 ******************************************************************************
 */

#ifndef XENIA_GPU_METAL_METAL_SHADER_H_
#define XENIA_GPU_METAL_METAL_SHADER_H_

#include <atomic>
#include <cstddef>
#include <cstdint>
#include <string>

#include "xenia/gpu/spirv_shader.h"
#include "xenia/gpu/xenos.h"

namespace xe {
namespace gpu {
namespace metal {

class MetalCommandProcessor;

class MetalShader : public SpirvShader {
 public:
  class MetalTranslation : public SpirvTranslation {
   public:
    explicit MetalTranslation(MetalShader& shader, uint64_t modification)
        : SpirvTranslation(shader, modification) {}
    ~MetalTranslation() override;

    std::string msl_source;
    void* metal_library = nullptr;   // id<MTLLibrary>, retained via __bridge_retained
    void* metal_function = nullptr;  // id<MTLFunction>, retained via __bridge_retained
    bool compilation_failed = false;

    // Translates translated_binary() SPIR-V → MSL → MTLLibrary/MTLFunction.
    // mtl_device is id<MTLDevice> cast to void*.
    bool CompileMSL(void* mtl_device);

    // Thread-safe claim: returns true if this thread should perform translation.
    bool TryClaimTranslation() {
      return !translation_claimed_.test_and_set(std::memory_order_acq_rel);
    }

   private:
    std::atomic_flag translation_claimed_ = ATOMIC_FLAG_INIT;
  };

  MetalShader(xenos::ShaderType shader_type, uint64_t ucode_data_hash,
              const uint32_t* ucode_dwords, size_t ucode_dword_count,
              std::endian ucode_source_endian = std::endian::big);
  ~MetalShader() override;

 protected:
  Translation* CreateTranslationInstance(uint64_t modification) override;
};

}  // namespace metal
}  // namespace gpu
}  // namespace xe

#endif  // XENIA_GPU_METAL_METAL_SHADER_H_
