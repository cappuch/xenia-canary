/**
 ******************************************************************************
 * Xenia : Xbox 360 Emulator Research Project                                 *
 ******************************************************************************
 * Copyright 2024 Ben Vanik. All rights reserved.                             *
 * Released under the BSD license - see LICENSE in the root for more details. *
 ******************************************************************************
 */

#ifndef XENIA_GPU_METAL_METAL_PIPELINE_CACHE_H_
#define XENIA_GPU_METAL_METAL_PIPELINE_CACHE_H_

#include <cstdint>
#include <cstring>
#include <unordered_map>

#include "xenia/gpu/metal/metal_shader.h"
#include "xenia/gpu/register_file.h"
#include "xenia/gpu/spirv_shader_translator.h"
#include "xenia/gpu/xenos.h"

namespace xe {
namespace gpu {
namespace metal {

class MetalCommandProcessor;

// Maps compact pipeline descriptors to cached MTLRenderPipelineState and
// MTLDepthStencilState objects. All MTL handles stored as void* (ObjC-free).
class MetalPipelineCache {
 public:
  explicit MetalPipelineCache(MetalCommandProcessor& command_processor,
                              const RegisterFile& register_file);
  ~MetalPipelineCache();

  bool Initialize();
  void Shutdown();
  void ClearCache();

  // ── Pipeline key ──────────────────────────────────────────────────────────
  struct PipelineKey {
    uint64_t vertex_shader_hash = 0;
    uint64_t vertex_shader_modification = 0;
    uint64_t pixel_shader_hash = 0;
    uint64_t pixel_shader_modification = 0;

    // Rasterizer
    uint32_t fill_mode_wireframe : 1;
    uint32_t cull_mode           : 2;  // 0=none 1=front 2=back
    uint32_t front_face_ccw      : 1;

    // Blend (RT0 only)
    uint32_t blend_enable : 1;
    uint32_t src_blend    : 5;
    uint32_t dst_blend    : 5;
    uint32_t blend_op     : 3;

    // Depth / stencil
    uint32_t depth_test_enable  : 1;
    uint32_t depth_write_enable : 1;
    uint32_t depth_func         : 3;  // maps to MTLCompareFunction

    // Pixel formats
    uint32_t rt0_format   : 8;  // MTLPixelFormat for colour attachment 0
    uint32_t depth_format : 4;  // 0=none else MTLPixelFormat

    uint32_t _pad : 1;

    PipelineKey()
        : fill_mode_wireframe(0), cull_mode(0), front_face_ccw(0),
          blend_enable(0), src_blend(0), dst_blend(0), blend_op(0),
          depth_test_enable(0), depth_write_enable(0), depth_func(0),
          rt0_format(0), depth_format(0), _pad(0) {}

    bool operator==(const PipelineKey& o) const {
      return std::memcmp(this, &o, sizeof(*this)) == 0;
    }
  };

  struct PipelineKeyHash {
    size_t operator()(const PipelineKey& k) const noexcept {
      const uint8_t* p = reinterpret_cast<const uint8_t*>(&k);
      size_t h = 14695981039346656037ULL;
      for (size_t i = 0; i < sizeof(k); ++i) {
        h ^= p[i];
        h *= 1099511628211ULL;
      }
      return h;
    }
  };

  // Returns cached/new id<MTLRenderPipelineState> as void*, or nullptr.
  void* GetOrCreatePipeline(const PipelineKey& key,
                             MetalShader* vertex_shader,
                             MetalShader* pixel_shader);

  // Returns cached/new id<MTLDepthStencilState> as void*.
  void* GetOrCreateDepthStencilState(bool depth_test, bool depth_write,
                                     uint32_t depth_func);

  // Returns current shader modification based on register state.
  SpirvShaderTranslator::Modification GetCurrentVertexShaderModification(
      const Shader& shader,
      Shader::HostVertexShaderType host_vertex_shader_type,
      uint32_t interpolator_mask) const;
  SpirvShaderTranslator::Modification GetCurrentPixelShaderModification(
      const Shader& shader, uint32_t interpolator_mask,
      uint32_t param_gen_pos) const;

  // Translates and loads shaders. Returns nullptr on failure.
  MetalShader* LoadShader(xenos::ShaderType shader_type,
                          const uint32_t* host_address,
                          uint32_t dword_count);

 private:
  MetalCommandProcessor& command_processor_;
  const RegisterFile& register_file_;

  std::unique_ptr<SpirvShaderTranslator> shader_translator_;

  // Shader microcode hash → MetalShader*
  std::unordered_map<uint64_t, MetalShader*> shaders_;

  // Pipeline cache: PipelineKey → id<MTLRenderPipelineState> (void*)
  std::unordered_map<PipelineKey, void*, PipelineKeyHash> pipeline_cache_;

  // Depth state cache: packed uint32 → id<MTLDepthStencilState> (void*)
  std::unordered_map<uint32_t, void*> depth_state_cache_;
};

}  // namespace metal
}  // namespace gpu
}  // namespace xe

#endif  // XENIA_GPU_METAL_METAL_PIPELINE_CACHE_H_
