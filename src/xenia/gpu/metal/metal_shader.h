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

#include <cstddef>
#include <cstdint>

#include "xenia/gpu/spirv_shader.h"
#include "xenia/gpu/xenos.h"

namespace xe {
namespace gpu {
namespace metal {

class MetalShader : public SpirvShader {
 public:
  class MetalTranslation : public SpirvTranslation {
   public:
    explicit MetalTranslation(MetalShader& shader, uint64_t modification)
        : SpirvTranslation(shader, modification) {}

    // Will hold compiled MTLLibrary (as void* to avoid ObjC in header).
    void* metal_library = nullptr;
  };

  explicit MetalShader(xenos::ShaderType shader_type, uint64_t ucode_data_hash,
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
