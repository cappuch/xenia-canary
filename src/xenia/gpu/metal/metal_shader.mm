/**
 ******************************************************************************
 * Xenia : Xbox 360 Emulator Research Project                                 *
 ******************************************************************************
 * Copyright 2024 Ben Vanik. All rights reserved.                             *
 * Released under the BSD license - see LICENSE in the root for more details. *
 ******************************************************************************
 */

#import <Metal/Metal.h>

#include "xenia/gpu/metal/metal_shader.h"

#include <cstddef>
#include <cstdint>
#include <string>
#include <vector>

#include "spirv_cross/spirv_msl.hpp"

#include "xenia/base/logging.h"

namespace xe {
namespace gpu {
namespace metal {

// ── MetalTranslation ─────────────────────────────────────────────────────────

MetalShader::MetalTranslation::~MetalTranslation() {
  if (metal_function) {
    id<MTLFunction> fn =
        (__bridge_transfer id<MTLFunction>)metal_function;
    (void)fn;
    metal_function = nullptr;
  }
  if (metal_library) {
    id<MTLLibrary> lib =
        (__bridge_transfer id<MTLLibrary>)metal_library;
    (void)lib;
    metal_library = nullptr;
  }
}

bool MetalShader::MetalTranslation::CompileMSL(void* mtl_device) {
  if (compilation_failed) return false;
  if (metal_function) return true;  // already compiled

  const std::vector<uint8_t>& spirv_bytes = translated_binary();
  if (spirv_bytes.empty() || spirv_bytes.size() % sizeof(uint32_t) != 0) {
    XELOGE("MetalTranslation: invalid SPIR-V binary (size={})",
           spirv_bytes.size());
    compilation_failed = true;
    return false;
  }

  const uint32_t* words =
      reinterpret_cast<const uint32_t*>(spirv_bytes.data());
  const size_t word_count = spirv_bytes.size() / sizeof(uint32_t);

  try {
    spirv_cross::CompilerMSL compiler(words, word_count);
    spirv_cross::CompilerMSL::Options opts;
    opts.platform = spirv_cross::CompilerMSL::Options::Platform::macOS;
    opts.msl_version =
        spirv_cross::CompilerMSL::Options::make_msl_version(2, 1);
    compiler.set_msl_options(opts);
    msl_source = compiler.compile();
  } catch (const std::exception& e) {
    XELOGE("MetalTranslation: SPIRV-Cross failed: {}", e.what());
    compilation_failed = true;
    return false;
  }

  id<MTLDevice> device = (__bridge id<MTLDevice>)mtl_device;
  NSString* src = [NSString stringWithUTF8String:msl_source.c_str()];
  NSError* err = nil;
  id<MTLLibrary> lib = [device newLibraryWithSource:src options:nil error:&err];
  if (!lib) {
    XELOGE("MetalTranslation: MTLLibrary compilation failed: {}",
           err ? [[err localizedDescription] UTF8String] : "unknown");
    compilation_failed = true;
    return false;
  }

  id<MTLFunction> fn = [lib newFunctionWithName:@"main0"];
  if (!fn) {
    XELOGE("MetalTranslation: 'main0' not found in compiled MTLLibrary");
    compilation_failed = true;
    return false;
  }

  metal_library = (__bridge_retained void*)lib;
  metal_function = (__bridge_retained void*)fn;
  return true;
}

// ── MetalShader ──────────────────────────────────────────────────────────────

MetalShader::MetalShader(xenos::ShaderType shader_type,
                         uint64_t ucode_data_hash,
                         const uint32_t* ucode_dwords,
                         size_t ucode_dword_count,
                         std::endian ucode_source_endian)
    : SpirvShader(shader_type, ucode_data_hash, ucode_dwords, ucode_dword_count,
                  ucode_source_endian) {}

MetalShader::~MetalShader() = default;

Shader::Translation* MetalShader::CreateTranslationInstance(
    uint64_t modification) {
  return new MetalTranslation(*this, modification);
}

}  // namespace metal
}  // namespace gpu
}  // namespace xe
