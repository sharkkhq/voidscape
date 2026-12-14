// tests/test_render_m1.asm — Milestone M1-A native verification suite
// Verifies 3D OrbitCamera, 64x64 Lumbridge TerrainChunk, and Software 3D Depth + R32_UINT Picking Rasterizer
// at both 640x480 and 1920x1080, plus orbital camera CRC32C change and determinism.

import "std/host_exe.asm" as host
import "std/os/io.asm" as io
import "std/os/vm.asm" as vm
import "std/hash/crc32c.asm" as crc32c
import "build/gen/render/camera.hydro.asm" as cam_mod
import "build/gen/render/terrain.hydro.asm" as terr_mod
import "render/raster_fast.asm" as rfast
import "build/gen/render/raster3d.hydro.asm" as rast

// Compile-time layout & constant invariants
assert cam_mod.OrbitCamera.SIZE == 120
assert terr_mod.TerrainTile.SIZE == 8
assert terr_mod.TerrainChunk.SIZE == 32776
assert rast.RenderTarget3D.SIZE == 40
assert terr_mod.PICK_TILE == 1
assert terr_mod.PICK_NPC == 3
assert terr_mod.PICK_PLAYER == 4

// Slab offsets (25 MiB total)
OFF_COLOR = 0
OFF_DEPTH = 8388608
OFF_PICK  = 16777216
OFF_CHUNK = 25165824
OFF_CAM   = 25231360
OFF_RT    = 25231616
OFF_BOX_P = 25231680
OFF_BOX_G = 25231712
OFF_NDC   = 25231744
SLAB_SIZE = 26214400

// IEEE-754 f32 bit patterns
F32_ZERO  = 0x00000000
F32_0P1   = 0x3DCCCCCD
F32_0P5   = 0x3F000000
F32_0P6   = 0x3F19999A
F32_0P65  = 0x3F266666
F32_0P7   = 0x3F333333
F32_0P9   = 0x3F666666
F32_1P3   = 0x3FA66666
F32_1P8   = 0x3FE66666
F32_26P0  = 0x41D00000
F32_30P0  = 0x41F00000
F32_30P5  = 0x41F40000
F32_32P0  = 0x42000000
F32_32P5  = 0x42020000
F32_35P5  = 0x420E0000
F32_38P0  = 0x42180000
F32_50P0  = 0x42480000
F32_QNAN  = 0x7FC00000

SKY_RGBA    = 0xFF6FA8DC
PLAYER_RGBA = 0xFF3366CC
GOBLIN_RGBA = 0xFF44AA44

org host.ORG_BASE

emit host.header_wx(entry=host._start, text_end=text_end, mem_end=mem_end)
emit host.start_main(entry_fn=main)

msg_pass:
	byte "[PASS] test_render_m1\n"
msg_pass_end:
	MSG_PASS_LEN = 22
	assert (msg_pass_end - msg_pass) == MSG_PASS_LEN

// render_and_verify_res(slab: *u8, w: u32, h: u32) -> err: u64 (0 = pass)
contract render_and_verify_res
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0
	clobbers  abi.volatile, abi.lr, flags
	stack_max 96
	stack_net 0
end

align 16
render_and_verify_res:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3, a4 @ abi.arg4
		let r0 @ abi.ret0, r1 @ abi.ret1
		let slab @ abi.s0, w @ abi.s1, h @ abi.s2, h_player @ abi.s3, pick_exp @ abi.s4
		let t0 @ abi.t0, t1 @ abi.t1

		frame save abi.lr, abi.s0, abi.s1, abi.s2, abi.s3, abi.s4, align 16
			slab = a0
			w = a1
			h = a2

			// Configure RenderTarget3D at slab + OFF_RT
			movi @t0, OFF_RT
			t0 += slab
			mem64[t0 + rast.RenderTarget3D.color] = slab
			movi @t1, OFF_DEPTH
			t1 += slab
			mem64[t0 + rast.RenderTarget3D.depth] = t1
			movi @t1, OFF_PICK
			t1 += slab
			mem64[t0 + rast.RenderTarget3D.pick] = t1
			mem32[t0 + rast.RenderTarget3D.width] = w:32
			mem32[t0 + rast.RenderTarget3D.height] = h:32
			mem32[t0 + rast.RenderTarget3D.stride_px] = w:32
			t1 = 0
			mem32[t0 + rast.RenderTarget3D._pad] = t1:32

			// camera_update(cam, w, h)
			movi @a0, OFF_CAM
			a0 += slab
			a1 = w
			a2 = h
			invoke cam_mod.camera_update

			// rt3d_clear(rt, SKY_RGBA)
			movi @a0, OFF_RT
			a0 += slab
			movi @a1, SKY_RGBA
			invoke rast.rt3d_clear

			// render_terrain_visible(rt, cam, chunk, tick=1)
			movi @a0, OFF_RT
			a0 += slab
			movi @a1, OFF_CAM
			a1 += slab
			movi @a2, OFF_CHUNK
			a2 += slab
			a3 = 1
			invoke rast.render_terrain_visible

			// Query terrain height at Player (32, 32)
			movi @a0, OFF_CHUNK
			a0 += slab
			a1 = 32
			a2 = 32
			invoke terr_mod.terrain_height_at
			h_player = r0

			// Populate Player box: (32.5, h_player, 32.5, 0.7, 1.8, 0.7)
			movi @t0, OFF_BOX_P
			t0 += slab
			movi @t1, F32_32P5
			mem32[t0 + 0] = t1:32
			mem32[t0 + 4] = h_player:32
			mem32[t0 + 8] = t1:32
			movi @t1, F32_0P7
			mem32[t0 + 12] = t1:32
			movi @t1, F32_1P8
			mem32[t0 + 16] = t1:32
			movi @t1, F32_0P7
			mem32[t0 + 20] = t1:32

			// pick_exp = pick_pack(PICK_PLAYER, 1, 0)
			a0 = terr_mod.PICK_PLAYER
			a1 = 1
			a2 = 0
			invoke rast.pick_pack
			pick_exp = r0

			// render_box_entity(rt, cam, box_p, PLAYER_RGBA, pick_exp)
			movi @a0, OFF_RT
			a0 += slab
			movi @a1, OFF_CAM
			a1 += slab
			movi @a2, OFF_BOX_P
			a2 += slab
			movi @a3, PLAYER_RGBA
			a4 = pick_exp
			invoke rast.render_box_entity

			// Query terrain height at Goblin (35, 32)
			movi @a0, OFF_CHUNK
			a0 += slab
			a1 = 35
			a2 = 32
			invoke terr_mod.terrain_height_at

			// Populate Goblin box: (35.5, h_goblin, 32.5, 0.6, 1.3, 0.6)
			movi @t0, OFF_BOX_G
			t0 += slab
			movi @t1, F32_35P5
			mem32[t0 + 0] = t1:32
			mem32[t0 + 4] = r0:32
			movi @t1, F32_32P5
			mem32[t0 + 8] = t1:32
			movi @t1, F32_0P6
			mem32[t0 + 12] = t1:32
			movi @t1, F32_1P3
			mem32[t0 + 16] = t1:32
			movi @t1, F32_0P6
			mem32[t0 + 20] = t1:32

			// Render Goblin NPC box with pick_pack(PICK_NPC, 42, 0)
			a0 = terr_mod.PICK_NPC
			a1 = 42
			a2 = 0
			invoke rast.pick_pack
			a4 = r0
			movi @a0, OFF_RT
			a0 += slab
			movi @a1, OFF_CAM
			a1 += slab
			movi @a2, OFF_BOX_G
			a2 += slab
			movi @a3, GOBLIN_RGBA
			invoke rast.render_box_entity

			// ---- Verify Player center R32_UINT picking ----
			// player_cy = h_player + 0.9
			a0 = h_player
			movi @a1, F32_0P9
			invoke cam_mod.f32_add

			// camera_project(cam, 32.5, player_cy, 32.5, ndc)
			a2 = r0
			movi @a0, OFF_CAM
			a0 += slab
			movi @a1, F32_32P5
			movi @a3, F32_32P5
			movi @a4, OFF_NDC
			a4 += slab
			invoke cam_mod.camera_project
			if r0 == 0 then
				r0 = 10
				goto .done
			end

			// Convert NDC to pixel (px, py)
			movi @a0, OFF_NDC
			a0 += slab
			a1 = w
			a2 = h
			invoke cam_mod.camera_ndc_to_px

			// pick_sample(rt, px, py) == pick_pack(PICK_PLAYER, 1, 0)
			a2 := r1
			a1 := r0
			movi @a0, OFF_RT
			a0 += slab
			invoke rast.pick_sample
			if r0 ~= pick_exp then
				r0 = 11
				goto .done
			end

			// ---- Verify Goblin NPC center R32_UINT picking ----
			movi @t0, OFF_BOX_G
			t0 += slab
			a0 = mem32[t0 + 4]
			movi @a1, F32_0P65
			invoke cam_mod.f32_add

			a2 = r0
			movi @a0, OFF_CAM
			a0 += slab
			movi @a1, F32_35P5
			movi @a3, F32_32P5
			movi @a4, OFF_NDC
			a4 += slab
			invoke cam_mod.camera_project
			if r0 == 0 then
				r0 = 12
				goto .done
			end

			movi @a0, OFF_NDC
			a0 += slab
			a1 = w
			a2 = h
			invoke cam_mod.camera_ndc_to_px

			a2 := r1
			a1 := r0
			movi @a0, OFF_RT
			a0 += slab
			invoke rast.pick_sample
			h_player = r0

			a0 = terr_mod.PICK_NPC
			a1 = 42
			a2 = 0
			invoke rast.pick_pack
			if h_player ~= r0 then
				r0 = 13
				goto .done
			end

			// ---- Verify Terrain tile R32_UINT picking ----
			// Project clear courtyard tile (30.5, h(30, 32), 32.5)
			movi @a0, OFF_CHUNK
			a0 += slab
			a1 = 30
			a2 = 32
			invoke terr_mod.terrain_height_at

			a2 = r0
			movi @a0, OFF_CAM
			a0 += slab
			movi @a1, F32_30P5
			movi @a3, F32_32P5
			movi @a4, OFF_NDC
			a4 += slab
			invoke cam_mod.camera_project
			if r0 == 0 then
				r0 = 14
				goto .done
			end

			movi @a0, OFF_NDC
			a0 += slab
			a1 = w
			a2 = h
			invoke cam_mod.camera_ndc_to_px

			a2 := r1
			a1 := r0
			movi @a0, OFF_RT
			a0 += slab
			invoke rast.pick_sample
			r0:32 >>= 29
			if r0 ~= terr_mod.PICK_TILE then
				r0 = 15
				goto .done
			end

			r0 = 0
			.done:
		end
		ret
	end

contract main
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0
	clobbers  abi.volatile, abi.lr, flags
	stack_max 160
	stack_net 0
end

align 16
main:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3, a4 @ abi.arg4
		let r0 @ abi.ret0
		let slab @ abi.s0, crc1 @ abi.s1, crc2 @ abi.s2, t0 @ abi.t0

		frame save abi.lr, abi.s0, abi.s1, abi.s2, align 16
			// Allocate 25 MiB RW slab via std/os/vm.asm
			movi @a0, SLAB_SIZE
			invoke vm.alloc_rw
			if r0 == 0 then
				r0 = 1
				goto .done
			end
			slab = r0

			// Generate Lumbridge 64x64 TerrainChunk
			movi @a0, OFF_CHUNK
			a0 += slab
			invoke terr_mod.terrain_generate_lumbridge

			// Initialize OrbitCamera at (32.0, 0.0, 32.0)
			movi @a0, OFF_CAM
			a0 += slab
			movi @a1, F32_32P0
			a2 = F32_ZERO
			movi @a3, F32_32P0
			invoke cam_mod.camera_init

			// ---- 1. Render & verify picking at 640x480 ----
			a0 = slab
			a1 = 640
			a2 = 480
			invoke render_and_verify_res
			if r0 ~= 0 then
				goto .fail_free
			end

			// Compute CRC32C of 640x480 RGBA framebuffer
			a0 = slab
			movi @a1, 1228800
			invoke crc32c.hash
			if r0 == 0 then
				r0 = 20
				goto .fail_free
			end
			crc1 = r0

			// ---- 2. Orbit camera, re-render at 640x480, verify CRC changes & picking holds ----
			movi @a0, OFF_CAM
			a0 += slab
			movi @a1, F32_0P5
			movi @a2, F32_0P1
			invoke cam_mod.camera_orbit

			a0 = slab
			a1 = 640
			a2 = 480
			invoke render_and_verify_res
			if r0 ~= 0 then
				r0 += 20
				goto .fail_free
			end

			a0 = slab
			movi @a1, 1228800
			invoke crc32c.hash
			if r0 == 0 then
				r0 = 40
				goto .fail_free
			end
			if r0 == crc1 then
				r0 = 41
				goto .fail_free
			end
			crc2 = r0

			// ---- 3. Re-render identical orbited frame & verify deterministic CRC32C ----
			a0 = slab
			a1 = 640
			a2 = 480
			invoke render_and_verify_res
			if r0 ~= 0 then
				r0 += 40
				goto .fail_free
			end

			a0 = slab
			movi @a1, 1228800
			invoke crc32c.hash
			if r0 ~= crc2 then
				r0 = 60
				goto .fail_free
			end

			// ---- 4. Snap North & render & verify picking at 1920x1080 ----
			movi @a0, OFF_CAM
			a0 += slab
			invoke cam_mod.camera_snap_north

			a0 = slab
			a1 = 1920
			a2 = 1080
			invoke render_and_verify_res
			if r0 ~= 0 then
				r0 += 60
				goto .fail_free
			end

			// ---- 5. Near-plane straddling clip + zero-area & NaN triangle guards (64x64) ----
			movi @a0, OFF_CAM
			a0 += slab
			movi @a1, F32_32P0
			a2 = F32_ZERO
			movi @a3, F32_32P0
			invoke cam_mod.camera_init

			movi @a0, OFF_CAM
			a0 += slab
			a1 = 64
			a2 = 64
			invoke cam_mod.camera_update

			movi @t0, OFF_RT
			t0 += slab
			a0 = 64
			mem32[t0 + rast.RenderTarget3D.width] = a0:32
			mem32[t0 + rast.RenderTarget3D.height] = a0:32
			mem32[t0 + rast.RenderTarget3D.stride_px] = a0:32

			movi @a0, OFF_RT
			a0 += slab
			movi @a1, SKY_RGBA
			invoke rast.rt3d_clear

			// Straddling CCW ground triangle: v0=(26,0,30), v1=(32,0,50) [behind eye!], v2=(38,0,30)
			// Contains camera target (32,0,32) -> center pixel (32,32) MUST hit pick_id=999
			movi @t0, OFF_BOX_P
			t0 += slab
			movi @a0, F32_26P0
			mem32[t0 + 0] = a0:32
			a0 = F32_ZERO
			mem32[t0 + 4] = a0:32
			movi @a0, F32_30P0
			mem32[t0 + 8] = a0:32
			movi @a0, F32_32P0
			mem32[t0 + 12] = a0:32
			a0 = F32_ZERO
			mem32[t0 + 16] = a0:32
			movi @a0, F32_50P0
			mem32[t0 + 20] = a0:32
			movi @a0, F32_38P0
			mem32[t0 + 24] = a0:32
			a0 = F32_ZERO
			mem32[t0 + 28] = a0:32
			movi @a0, F32_30P0
			mem32[t0 + 32] = a0:32

			movi @a0, OFF_RT
			a0 += slab
			movi @a1, OFF_CAM
			a1 += slab
			movi @a2, OFF_BOX_P
			a2 += slab
			movi @a3, PLAYER_RGBA
			a4 = 999
			invoke rast.draw_tri_3d

			// Degenerate zero-area collinear triangle (v0 == v2) with pick_id=777 -> MUST be ignored
			movi @t0, OFF_BOX_P
			t0 += slab
			movi @a0, F32_26P0
			mem32[t0 + 24] = a0:32
			movi @a0, OFF_RT
			a0 += slab
			movi @a1, OFF_CAM
			a1 += slab
			movi @a2, OFF_BOX_P
			a2 += slab
			movi @a3, GOBLIN_RGBA
			a4 = 777
			invoke rast.draw_tri_3d

			// NaN vertex triangle with pick_id=777 -> MUST be ignored cleanly
			movi @t0, OFF_BOX_P
			t0 += slab
			movi @a0, F32_QNAN
			mem32[t0 + 0] = a0:32
			movi @a0, F32_38P0
			mem32[t0 + 24] = a0:32
			movi @a0, OFF_RT
			a0 += slab
			movi @a1, OFF_CAM
			a1 += slab
			movi @a2, OFF_BOX_P
			a2 += slab
			movi @a3, GOBLIN_RGBA
			a4 = 777
			invoke rast.draw_tri_3d

			movi @a0, OFF_RT
			a0 += slab
			a1 = 32
			a2 = 32
			invoke rast.pick_sample
			if r0 ~= 999 then
				r0 = 85
				goto .fail_free
			end

			// Free slab
			a0 = slab
			movi @a1, SLAB_SIZE
			invoke vm.free

			// Print [PASS] test_render_m1 and exit 0
			a0 = io.STDOUT_FD
			addr.near @a1, msg_pass
			a2 = MSG_PASS_LEN
			invoke io.write_all
			t0 = MSG_PASS_LEN
			if r0 ~= t0 then
				r0 = 90
				goto .done
			end

			r0 = 0
			goto .done

			.fail_free:
			crc1 = r0
			a0 = slab
			movi @a1, SLAB_SIZE
			invoke vm.free
			r0 = crc1

			.done:
		end
		ret
	end

emit cam_mod.text
emit terr_mod.text
emit rfast.text
emit rast.text
emit vm.text
emit crc32c.text
emit crc32c.rodata
emit io.text

align host.PAGE_SIZE
text_end:
	emit host.footer
mem_end:
