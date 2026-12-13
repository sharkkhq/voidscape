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
// hydro: const RHI_SHADER_WORLD_VS: u32 = 0
// hydro: const RHI_SHADER_WORLD_FS: u32 = 1
// hydro: const RHI_SHADER_PICK_FS: u32 = 2
// hydro: const RHI_MAX_DRAWS: u32 = 256
// hydro: const RHI_DRAW_CMD_SIZE: u64 = 32
// hydro: const RHI_CMD_RING_SIZE: u64 = 8224

RHI_BACKEND_SW       = 0 // advise:ignore prefix-stutter enum-opportunity
RHI_BACKEND_METAL    = 1 // advise:ignore prefix-stutter
RHI_BACKEND_VULKAN   = 2 // advise:ignore prefix-stutter
RHI_BACKEND_D3D12    = 3 // advise:ignore prefix-stutter
RHI_BACKEND_AMD_RDNA = 4 // advise:ignore prefix-stutter
RHI_BACKEND_ADRENO   = 5 // advise:ignore prefix-stutter

RHI_SHADER_WORLD_VS = 0 // advise:ignore prefix-stutter enum-opportunity
RHI_SHADER_WORLD_FS = 1 // advise:ignore prefix-stutter
RHI_SHADER_PICK_FS  = 2 // advise:ignore prefix-stutter

RHI_MAX_DRAWS = 256 // advise:ignore prefix-stutter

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

// ---- RhiDrawCmd Descriptor (32 bytes, C layout) ----
struct RhiDrawCmd, layout=c
	mesh_slot:   u32  // +0   mesh buffer slot index
	vert_count:  u32  // +4   vertex count to submit
	entity_pick: u32  // +8   packed R32_UINT entity pick ID
	color_rgba:  u32  // +12  packed RGBA8 tint/material color
	pos_x_q8:    i32  // +16  world X position (Q24.8 fixed point)
	pos_y_q8:    i32  // +20  world Y position (Q24.8 fixed point)
	pos_z_q8:    i32  // +24  world Z position (Q24.8 fixed point)
	flags:       u32  // +28  draw state flags
end
assert RhiDrawCmd.SIZE == 32

RHI_DRAW_CMD_SIZE = RhiDrawCmd.SIZE // advise:ignore prefix-stutter

// ---- RhiCmdRing Frame Command Ring (32-byte header + 256 * 32-byte cmds = 8224 bytes, C layout) ----
struct RhiCmdRing, layout=c
	backend_id:     u32       // +0   active native backend ID (RHI_BACKEND_*)
	draw_count:     u32       // +4   number of queued draw commands
	dropped_count:  u32       // +8   overflow draw commands dropped this frame
	frame_seq:      u32       // +12  monotonic frame sequence number
	viewport_w:     u32       // +16  viewport width in pixels
	viewport_h:     u32       // +20  viewport height in pixels
	sun_dir_packed: u32       // +24  packed directional sun vector
	fog_color:      u32       // +28  packed RGBA8 fog color
	cmds:           u8[8192]  // +32  256 * RhiDrawCmd command slots
end
assert RhiCmdRing.cmds == 32
assert RhiCmdRing.SIZE == 8224

RHI_CMD_RING_SIZE = RhiCmdRing.SIZE // advise:ignore prefix-stutter

// ---- Public Contracts & Hydro FFI Declarations ----

// hydro: function rhi_query_caps(out: *u8): u32
contract rhi_query_caps
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.t0, flags
	stack_max 0
	stack_net 0
end

// hydro: function rhi_get_shader_size(kind: u32): u32
contract rhi_get_shader_size
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  flags
	stack_max 0
	stack_net 0
end

// hydro: function rhi_get_shader_ptr(kind: u32): *const u8
contract rhi_get_shader_ptr
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  flags
	stack_max 0
	stack_net 0
end

// hydro: function rhi_cmd_reset(ring: *u8, viewport_w: u32, viewport_h: u32, frame_seq: u32): u32
contract rhi_cmd_reset
	inputs    abi.arg0, abi.arg1, abi.arg2, abi.arg3
	outputs   abi.ret0
	clobbers  abi.t0, flags
	stack_max 0
	stack_net 0
end

// hydro: function rhi_cmd_push(ring: *u8, cmd: *const u8): u32
contract rhi_cmd_push
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0
	clobbers  abi.t0, abi.t1, flags
	stack_max 0
	stack_net 0
end

// hydro: function rhi_cmd_count(ring: *const u8): u32
contract rhi_cmd_count
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  flags
	stack_max 0
	stack_net 0
end

// ---- Target-Native Compiled Shader Blobs (0 bytes emitted until `emit rhi.rodata`) ----
region rodata
if_abi darwin
	align 16
	_world_vs_blob:
		emit world_sh.world_vs as apple_msl
	_world_vs_blob_end:
		align 16
	_world_fs_blob:
		emit world_sh.world_fs as apple_msl
	_world_fs_blob_end:
		align 16
	_pick_fs_blob:
		emit world_sh.pick_fs as apple_msl
	_pick_fs_blob_end:
	else
		align 16
	_world_vs_blob:
		emit world_sh.world_vs as spirv10
	_world_vs_blob_end:
		align 16
	_world_fs_blob:
		emit world_sh.world_fs as spirv10
	_world_fs_blob_end:
		align 16
	_pick_fs_blob:
		emit world_sh.pick_fs as spirv10
	_pick_fs_blob_end:
end
	_WORLD_VS_SIZE = _world_vs_blob_end - _world_vs_blob
	_WORLD_FS_SIZE = _world_fs_blob_end - _world_fs_blob
	_PICK_FS_SIZE  = _pick_fs_blob_end - _pick_fs_blob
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

		movi @t0:32, _WORLD_VS_SIZE
		mem32[out + RhiCaps.world_vs_bytes] = t0:32

		movi @t0:32, _WORLD_FS_SIZE
		mem32[out + RhiCaps.world_fs_bytes] = t0:32

		movi @t0:32, _PICK_FS_SIZE
		mem32[out + RhiCaps.pick_fs_bytes] = t0:32

		t0:32 = 0
		mem32[out + RhiCaps._pad] = t0:32

		r0 = 1
		ret
	end

// rhi_get_shader_size(arg0=kind: u32) -> ret0=byte size of target-native shader blob, or 0 if kind > 2
align 16
rhi_get_shader_size: // advise:ignore prefix-stutter
	do
		let kind @ abi.arg0, r0 @ abi.ret0

		if kind:32 == RHI_SHADER_WORLD_VS then
			movi @r0:32, _WORLD_VS_SIZE
			ret
		end
		if kind:32 == RHI_SHADER_WORLD_FS then
			movi @r0:32, _WORLD_FS_SIZE
			ret
		end
		if kind:32 == RHI_SHADER_PICK_FS then
			movi @r0:32, _PICK_FS_SIZE
			ret
		end

		r0 = 0
		ret
	end

// rhi_get_shader_ptr(arg0=kind: u32) -> ret0=PC/RIP-relative pointer to shader blob, or 0 if kind > 2
align 16
rhi_get_shader_ptr: // advise:ignore prefix-stutter
	do
		let kind @ abi.arg0, r0 @ abi.ret0

		if kind:32 == RHI_SHADER_WORLD_VS then
			addr.near @r0, _world_vs_blob
			ret
		end
		if kind:32 == RHI_SHADER_WORLD_FS then
			addr.near @r0, _world_fs_blob
			ret
		end
		if kind:32 == RHI_SHADER_PICK_FS then
			addr.near @r0, _pick_fs_blob
			ret
		end

		r0 = 0
		ret
	end

// rhi_cmd_reset(arg0=ring: *RhiCmdRing, arg1=viewport_w: u32, arg2=viewport_h: u32, arg3=frame_seq: u32) -> ret0=1 or 0 if ring == NULL
align 16
rhi_cmd_reset: // advise:ignore prefix-stutter
	do
		let ring @ abi.arg0, vw @ abi.arg1, vh @ abi.arg2, fseq @ abi.arg3
		let t0 @ abi.t0, r0 @ abi.ret0

		if ring == 0 then
			r0 = 0
			ret
		end

		t0:32 = _PREFERRED_BACKEND
		mem32[ring + RhiCmdRing.backend_id] = t0:32

		t0:32 = 0
		mem32[ring + RhiCmdRing.draw_count] = t0:32
		mem32[ring + RhiCmdRing.dropped_count] = t0:32
		mem32[ring + RhiCmdRing.frame_seq] = fseq:32
		mem32[ring + RhiCmdRing.viewport_w] = vw:32
		mem32[ring + RhiCmdRing.viewport_h] = vh:32
		mem32[ring + RhiCmdRing.sun_dir_packed] = t0:32
		mem32[ring + RhiCmdRing.fog_color] = t0:32

		r0 = 1
		ret
	end

// rhi_cmd_push(arg0=ring: *RhiCmdRing, arg1=cmd: *const RhiDrawCmd) -> ret0=1 on enqueue, 0 on NULL or overflow
align 16
rhi_cmd_push: // advise:ignore prefix-stutter
	do
		let ring @ abi.arg0, cmd @ abi.arg1
		let t0 @ abi.t0, t1 @ abi.t1, r0 @ abi.ret0

		if ring == 0 then
			r0 = 0
			ret
		end
		if cmd == 0 then
			r0 = 0
			ret
		end

		t0:32 = mem32[ring + RhiCmdRing.draw_count]
		if t0:32 >=u RHI_MAX_DRAWS then
			t1:32 = mem32[ring + RhiCmdRing.dropped_count]
			t0:32 = t1:32
			t0:32 += 1
			if t0:32 ~= 0 then
				mem32[ring + RhiCmdRing.dropped_count] = t0:32
			end
			r0 = 0
			ret
		end

		t1:32 = t0:32
		t1:32 += 1
		mem32[ring + RhiCmdRing.draw_count] = t1:32

		t0 <<= 5
		t0 += ring
		t0 += RhiCmdRing.cmds

		t1:32 = mem32[cmd + 0]
		mem32[t0 + 0] = t1:32
		t1:32 = mem32[cmd + 4]
		mem32[t0 + 4] = t1:32
		t1:32 = mem32[cmd + 8]
		mem32[t0 + 8] = t1:32
		t1:32 = mem32[cmd + 12]
		mem32[t0 + 12] = t1:32
		t1:32 = mem32[cmd + 16]
		mem32[t0 + 16] = t1:32
		t1:32 = mem32[cmd + 20]
		mem32[t0 + 20] = t1:32
		t1:32 = mem32[cmd + 24]
		mem32[t0 + 24] = t1:32
		t1:32 = mem32[cmd + 28]
		mem32[t0 + 28] = t1:32

		r0 = 1
		ret
	end

// rhi_cmd_count(arg0=ring: *const RhiCmdRing) -> ret0=draw_count, or 0 if ring == NULL
align 16
rhi_cmd_count: // advise:ignore prefix-stutter
	do
		let ring @ abi.arg0, r0 @ abi.ret0

		if ring == 0 then
			r0 = 0
			ret
		end

		r0:32 = mem32[ring + RhiCmdRing.draw_count]
		ret
	end
end
