/**
 ******************************************************************************
 * Xenia : Xbox 360 Emulator Research Project                                 *
 ******************************************************************************
 * Copyright 2024 Ben Vanik. All rights reserved.                             *
 * Released under the BSD license - see LICENSE in the root for more details. *
 ******************************************************************************
 */

#import <Metal/Metal.h>

#include "xenia/gpu/metal/metal_pipeline_cache.h"

#include <cstring>

#include "xenia/base/assert.h"
#include "xenia/base/logging.h"
#include "xenia/base/xxhash.h"
#include "xenia/gpu/metal/metal_command_processor.h"
#include "xenia/gpu/registers.h"
#include "xenia/gpu/spirv_shader_translator.h"
#include "xenia/gpu/xenos.h"

namespace xe {
namespace gpu {
namespace metal {

MetalPipelineCache::MetalPipelineCache(MetalCommandProcessor& command_processor,
                                       const RegisterFile& register_file)
    : command_processor_(command_processor), register_file_(register_file) {}

MetalPipelineCache::~MetalPipelineCache() { Shutdown(); }

bool MetalPipelineCache::Initialize() {
  // Features(false) = minimal feature set; we don't have a VulkanDevice here.
  // native_2x_msaa/edram_fsi all false — Metal backend doesn't use FSI yet.
  shader_translator_ = std::make_unique<SpirvShaderTranslator>(
      SpirvShaderTranslator::Features(false), false, false, false);
  return true;
}

void MetalPipelineCache::Shutdown() {
  ClearCache();
  shader_translator_.reset();
}

void MetalPipelineCache::ClearCache() {
  // Release all cached MTLRenderPipelineState objects.
  for (auto& [key, pipeline_ptr] : pipeline_cache_) {
    if (pipeline_ptr) {
      id<MTLRenderPipelineState> pso =
          (__bridge_transfer id<MTLRenderPipelineState>)pipeline_ptr;
      (void)pso;
    }
  }
  pipeline_cache_.clear();

  // Release all cached MTLDepthStencilState objects.
  for (auto& [key, ds_ptr] : depth_state_cache_) {
    if (ds_ptr) {
      id<MTLDepthStencilState> ds =
          (__bridge_transfer id<MTLDepthStencilState>)ds_ptr;
      (void)ds;
    }
  }
  depth_state_cache_.clear();

  // Delete all shader objects.
  for (auto& [hash, shader] : shaders_) {
    delete shader;
  }
  shaders_.clear();
}

MetalShader* MetalPipelineCache::LoadShader(xenos::ShaderType shader_type,
                                             const uint32_t* host_address,
                                             uint32_t dword_count) {
  const uint64_t data_hash =
      XXH3_64bits(host_address, dword_count * sizeof(uint32_t));
  auto it = shaders_.find(data_hash);
  if (it != shaders_.end()) {
    return it->second;
  }
  auto* shader = new MetalShader(shader_type, data_hash, host_address,
                                 dword_count, std::endian::big);
  shaders_.emplace(data_hash, shader);
  return shader;
}

void* MetalPipelineCache::GetOrCreatePipeline(const PipelineKey& key,
                                               MetalShader* vertex_shader,
                                               MetalShader* pixel_shader) {
  auto it = pipeline_cache_.find(key);
  if (it != pipeline_cache_.end()) {
    return it->second;
  }

  if (!vertex_shader || !pixel_shader) {
    return nullptr;
  }

  void* device_ptr = command_processor_.GetMetalDevice();
  if (!device_ptr) return nullptr;
  id<MTLDevice> device = (__bridge id<MTLDevice>)device_ptr;

  // Translate shaders if needed.
  auto* vs_translation = static_cast<MetalShader::MetalTranslation*>(
      vertex_shader->GetOrCreateTranslation(key.vertex_shader_modification));
  auto* ps_translation = static_cast<MetalShader::MetalTranslation*>(
      pixel_shader->GetOrCreateTranslation(key.pixel_shader_modification));

  if (!vs_translation->metal_function) {
    if (!vs_translation->CompileMSL(device_ptr)) {
      XELOGE("MetalPipelineCache: vertex shader MSL compilation failed");
      pipeline_cache_.emplace(key, nullptr);
      return nullptr;
    }
  }
  if (!ps_translation->metal_function) {
    if (!ps_translation->CompileMSL(device_ptr)) {
      XELOGE("MetalPipelineCache: pixel shader MSL compilation failed");
      pipeline_cache_.emplace(key, nullptr);
      return nullptr;
    }
  }

  id<MTLFunction> vs_fn =
      (__bridge id<MTLFunction>)vs_translation->metal_function;
  id<MTLFunction> ps_fn =
      (__bridge id<MTLFunction>)ps_translation->metal_function;

  MTLRenderPipelineDescriptor* desc =
      [[MTLRenderPipelineDescriptor alloc] init];
  desc.vertexFunction = vs_fn;
  desc.fragmentFunction = ps_fn;

  // Colour attachment.
  desc.colorAttachments[0].pixelFormat =
      static_cast<MTLPixelFormat>(key.rt0_format);
  if (key.blend_enable) {
    desc.colorAttachments[0].blendingEnabled = YES;
    desc.colorAttachments[0].sourceRGBBlendFactor =
        static_cast<MTLBlendFactor>(key.src_blend);
    desc.colorAttachments[0].destinationRGBBlendFactor =
        static_cast<MTLBlendFactor>(key.dst_blend);
    desc.colorAttachments[0].rgbBlendOperation =
        static_cast<MTLBlendOperation>(key.blend_op);
    desc.colorAttachments[0].sourceAlphaBlendFactor =
        static_cast<MTLBlendFactor>(key.src_blend);
    desc.colorAttachments[0].destinationAlphaBlendFactor =
        static_cast<MTLBlendFactor>(key.dst_blend);
    desc.colorAttachments[0].alphaBlendOperation =
        static_cast<MTLBlendOperation>(key.blend_op);
  }

  // Depth attachment.
  if (key.depth_format) {
    desc.depthAttachmentPixelFormat =
        static_cast<MTLPixelFormat>(key.depth_format);
  }

  NSError* error = nil;
  id<MTLRenderPipelineState> pso =
      [device newRenderPipelineStateWithDescriptor:desc error:&error];
  if (!pso) {
    XELOGE("MetalPipelineCache: MTLRenderPipelineState creation failed: {}",
           error ? [[error localizedDescription] UTF8String] : "unknown");
    pipeline_cache_.emplace(key, nullptr);
    return nullptr;
  }

  void* pso_ptr = (__bridge_retained void*)pso;
  pipeline_cache_.emplace(key, pso_ptr);
  return pso_ptr;
}

void* MetalPipelineCache::GetOrCreateDepthStencilState(bool depth_test,
                                                        bool depth_write,
                                                        uint32_t depth_func) {
  const uint32_t key =
      (uint32_t(depth_test) << 0) | (uint32_t(depth_write) << 1) |
      (depth_func << 2);
  auto it = depth_state_cache_.find(key);
  if (it != depth_state_cache_.end()) {
    return it->second;
  }

  void* device_ptr = command_processor_.GetMetalDevice();
  if (!device_ptr) return nullptr;
  id<MTLDevice> device = (__bridge id<MTLDevice>)device_ptr;

  MTLDepthStencilDescriptor* desc = [[MTLDepthStencilDescriptor alloc] init];
  desc.depthWriteEnabled = depth_write ? YES : NO;
  desc.depthCompareFunction = depth_test
                                  ? static_cast<MTLCompareFunction>(depth_func)
                                  : MTLCompareFunctionAlways;

  id<MTLDepthStencilState> ds =
      [device newDepthStencilStateWithDescriptor:desc];
  void* ds_ptr = ds ? (__bridge_retained void*)ds : nullptr;
  depth_state_cache_.emplace(key, ds_ptr);
  return ds_ptr;
}

SpirvShaderTranslator::Modification
MetalPipelineCache::GetCurrentVertexShaderModification(
    const Shader& shader,
    Shader::HostVertexShaderType host_vertex_shader_type,
    uint32_t interpolator_mask) const {
  assert_true(shader.type() == xenos::ShaderType::kVertex);
  assert_true(shader.is_ucode_analyzed());
  const auto& regs = register_file_;

  SpirvShaderTranslator::Modification modification(
      shader_translator_->GetDefaultVertexShaderModification(
          shader.GetDynamicAddressableRegisterCount(
              regs.Get<reg::SQ_PROGRAM_CNTL>().vs_num_reg),
          host_vertex_shader_type));

  modification.vertex.interpolator_mask = interpolator_mask;
  return modification;
}

SpirvShaderTranslator::Modification
MetalPipelineCache::GetCurrentPixelShaderModification(
    const Shader& shader, uint32_t interpolator_mask,
    uint32_t param_gen_pos) const {
  assert_true(shader.type() == xenos::ShaderType::kPixel);
  assert_true(shader.is_ucode_analyzed());
  const auto& regs = register_file_;

  SpirvShaderTranslator::Modification modification(
      shader_translator_->GetDefaultPixelShaderModification(
          shader.GetDynamicAddressableRegisterCount(
              regs.Get<reg::SQ_PROGRAM_CNTL>().ps_num_reg)));

  modification.pixel.interpolator_mask = interpolator_mask;
  if (param_gen_pos != UINT32_MAX) {
    modification.pixel.param_gen_enable = 1;
    modification.pixel.param_gen_interpolator = param_gen_pos;
  }
  return modification;
}

}  // namespace metal
}  // namespace gpu
}  // namespace xe
