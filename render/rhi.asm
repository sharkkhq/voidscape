// render/rhi.asm — Voidscape Multi-Backend RHI Descriptor Layer
// Zero-byte-on-import, pin-safe portable Sapphire module (sysv_x64, aapcs64, darwin_a64, darwin_x64).
// Never touches abi.s5 / r15 / x28.
//
// Root executable spines emit:
//   emit rhi.text
//   emit rhi.rodata

module_version 1, 0, 0

import "render/shaders/world.asm" as world_sh

// ---- Hydro FFI Constants ----
// hydro: const RHI_BACKEND_SW: u32 = 0
// hydro: const RHI_BACKEND_METAL: u32 = 1
// hydro: const RHI_BACKEND_VULKAN: u32 = 2
// hydro: const RHI_BACKEND_D3D12: u32 = 3
// hydro: const RHI_BACKEND_AMD_RDNA: u32 = 4
// hydro: const RHI_BACKEND_ADRENO: u32 = 5
// hydro: const CAP_DEPTH32F: u32 = 1
// hydro: const CAP_MRT_R32U: u32 = 2
// hydro: const CAP_PUSH_CONST_128: u32 = 4
// hydro: const CAP_NATIVE_SHADERS: u32 = 8
// hydro: const CAPS_SIZE: u64 = 32

RHI_BACKEND_SW       = 0 // advise:ignore prefix-stutter enum-opportunity
RHI_BACKEND_METAL    = 1 // advise:ignore prefix-stutter
RHI_BACKEND_VULKAN   = 2 // advise:ignore prefix-stutter
RHI_BACKEND_D3D12    = 3 // advise:ignore prefix-stutter
RHI_BACKEND_AMD_RDNA = 4 // advise:ignore prefix-stutter
RHI_BACKEND_ADRENO   = 5 // advise:ignore prefix-stutter

CAP_DEPTH32F       = 1
CAP_MRT_R32U       = 2
CAP_PUSH_CONST_128 = 4
CAP_NATIVE_SHADERS = 8

_DEFAULT_FLAGS = CAP_DEPTH32F | CAP_MRT_R32U | CAP_PUSH_CONST_128 | CAP_NATIVE_SHADERS

if_abi darwin
	_PREFERRED_BACKEND = RHI_BACKEND_METAL
	_MAX_TEX_DIM       = 16384
	_MSAA_SAMPLES      = 4
else
	_PREFERRED_BACKEND = RHI_BACKEND_VULKAN
	_MAX_TEX_DIM       = 16384
	_MSAA_SAMPLES      = 4
end

// ---- RhiCaps Descriptor (32 bytes, C layout) ----
struct RhiCaps, layout=c
	backend_id:     u32  // +0   preferred native backend ID (RHI_BACKEND_*)
	flags:          u32  // +4   capability bitmask (CAP_*)
	max_tex_dim:    u32  // +8   maximum 2D texture dimension in texels
	msaa_samples:   u32  // +12  maximum hardware MSAA sample count
	world_vs_bytes: u32  // +16  target-native compiled world_vs byte length
	world_fs_bytes: u32  // +20  target-native compiled world_fs byte length
	pick_fs_bytes:  u32  // +24  target-native compiled pick_fs byte length
	_pad:           u32  // +28  reserved padding (zeroed)
end
assert RhiCaps.SIZE == 32

CAPS_SIZE = RhiCaps.SIZE

// ---- Public Contract & Hydro FFI Declaration ----

// hydro: function rhi_query_caps(out: *u8): u32
contract rhi_query_caps
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.t0, flags
	stack_max 0
	stack_net 0
end

// ---- Target-Native Compiled Shader Blobs (0 bytes emitted until `emit rhi.rodata`) ----
region rodata
if_abi darwin
	align 16
	_world_vs_blob:
		emit world_sh.world_vs as apple_msl
		align 16
	_world_fs_blob:
		emit world_sh.world_fs as apple_msl
		align 16
	_pick_fs_blob:
		emit world_sh.pick_fs as apple_msl
	else
		align 16
	_world_vs_blob:
		emit world_sh.world_vs as spirv10
		align 16
	_world_fs_blob:
		emit world_sh.world_fs as spirv10
		align 16
	_pick_fs_blob:
		emit world_sh.pick_fs as spirv10
end
end

// ---- Executable Code Region (0 bytes emitted until `emit rhi.text`) ----
region text
// rhi_query_caps(arg0=out: *RhiCaps) -> ret0=1 on success, 0 if out == NULL
align 16
rhi_query_caps: // advise:ignore prefix-stutter
	do
		let out @ abi.arg0, t0 @ abi.t0, r0 @ abi.ret0

		if out == 0 then
			r0 = 0
			ret
		end

		t0:32 = _PREFERRED_BACKEND
		mem32[out + RhiCaps.backend_id] = t0:32

		t0:32 = _DEFAULT_FLAGS
		mem32[out + RhiCaps.flags] = t0:32

		t0:32 = _MAX_TEX_DIM
		mem32[out + RhiCaps.max_tex_dim] = t0:32

		t0:32 = _MSAA_SAMPLES
		mem32[out + RhiCaps.msaa_samples] = t0:32

		movi @t0:32, _world_vs_blob.SIZE
		mem32[out + RhiCaps.world_vs_bytes] = t0:32

		movi @t0:32, _world_fs_blob.SIZE
		mem32[out + RhiCaps.world_fs_bytes] = t0:32

		movi @t0:32, _pick_fs_blob.SIZE
		mem32[out + RhiCaps.pick_fs_bytes] = t0:32

		t0:32 = 0
		mem32[out + RhiCaps._pad] = t0:32

		r0 = 1
		ret
	end
end
