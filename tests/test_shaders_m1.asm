// tests/test_shaders_m1.asm — Milestone M1-B Portable GPU Shader & RHI Verification Suite
// Emits and validates world_vs, world_fs, pick_fs across apple_msl, spirv10, amd_rdna2, adreno_a7xx,
// verifies exact SPIR-V magic (0x07230203) on all 3 SPIR-V modules, and verifies rhi.rhi_query_caps.

import "std/host_exe.asm" as host
import "std/os/io.asm" as io
import "render/shaders/world.asm" as world_sh
import "render/rhi.asm" as rhi

// Compile-time layout invariants
assert world_sh.FrameUniforms.SIZE == 64
assert world_sh.WorldVertex.SIZE == 32
assert rhi.RhiCaps.SIZE == 32

SPIRV_MAGIC = 0x07230203

org host.ORG_BASE

emit host.header_wx(entry=host._start, text_end=text_end, mem_end=mem_end)
emit host.start_main(entry_fn=main)

msg_pass:
	byte "[PASS] test_shaders_m1 (apple_msl, spirv10, amd_rdna2, adreno_a7xx)\n"
msg_pass_end:
	MSG_PASS_LEN = 68
	assert (msg_pass_end - msg_pass) == MSG_PASS_LEN

contract main
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0
	clobbers  abi.volatile_gp, abi.lr, flags
	stack_max 128
	stack_net 0
end

align 16
main:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2
		let r0 @ abi.ret0, t0 @ abi.t0, t1 @ abi.t1

		frame save abi.lr, locals(caps: u8[32]), align 16
			// ---- 1. Verify SPIR-V magic (0x07230203) on all 3 lowered SPIR-V 1.0 modules ----
			movi @t1:32, SPIRV_MAGIC

			addr.near @a0, world_sh.vs_spv
			t0:32 = mem32[a0]
			if t0:32 ~= t1:32 then
				r0 = 1
				goto .done
			end

			addr.near @a0, world_sh.fs_spv
			t0:32 = mem32[a0]
			if t0:32 ~= t1:32 then
				r0 = 2
				goto .done
			end

			addr.near @a0, world_sh.pick_fs_spv
			t0:32 = mem32[a0]
			if t0:32 ~= t1:32 then
				r0 = 3
				goto .done
			end

			// ---- 2. Verify non-zero sizes for all 12 lowered shader blobs across 4 GPU targets ----
			movi @t0:32, world_sh.vs_msl.SIZE
			if t0:32 == 0 then
				r0 = 10
				goto .done
			end
			movi @t0:32, world_sh.fs_msl.SIZE
			if t0:32 == 0 then
				r0 = 11
				goto .done
			end
			movi @t0:32, world_sh.pick_fs_msl.SIZE
			if t0:32 == 0 then
				r0 = 12
				goto .done
			end

			movi @t0:32, world_sh.vs_spv.SIZE
			if t0:32 <u 20 then
				r0 = 13
				goto .done
			end
			movi @t0:32, world_sh.fs_spv.SIZE
			if t0:32 <u 20 then
				r0 = 14
				goto .done
			end
			movi @t0:32, world_sh.pick_fs_spv.SIZE
			if t0:32 <u 20 then
				r0 = 15
				goto .done
			end

			movi @t0:32, world_sh.vs_rdna2.SIZE
			if t0:32 == 0 then
				r0 = 16
				goto .done
			end
			movi @t0:32, world_sh.fs_rdna2.SIZE
			if t0:32 == 0 then
				r0 = 17
				goto .done
			end
			movi @t0:32, world_sh.pick_fs_rdna2.SIZE
			if t0:32 == 0 then
				r0 = 18
				goto .done
			end

			movi @t0:32, world_sh.vs_adreno.SIZE
			if t0:32 == 0 then
				r0 = 19
				goto .done
			end
			movi @t0:32, world_sh.fs_adreno.SIZE
			if t0:32 == 0 then
				r0 = 20
				goto .done
			end
			movi @t0:32, world_sh.pick_fs_adreno.SIZE
			if t0:32 == 0 then
				r0 = 21
				goto .done
			end

			// ---- 3. Verify rhi.rhi_query_caps null guard & populated descriptor ----
			a0 = 0
			invoke rhi.rhi_query_caps
			if r0 ~= 0 then
				r0 = 30
				goto .done
			end

			addr_stack @a0, frame.caps
			invoke rhi.rhi_query_caps
			if r0 ~= 1 then
				r0 = 31
				goto .done
			end

			addr_stack @a0, frame.caps
			t0:32 = mem32[a0 + rhi.RhiCaps.backend_id]
			if t0:32 <u rhi.RHI_BACKEND_METAL then
				r0 = 32
				goto .done
			end
			if t0:32 >u rhi.RHI_BACKEND_ADRENO then
				r0 = 33
				goto .done
			end

			t0:32 = mem32[a0 + rhi.RhiCaps.world_vs_bytes]
			if t0:32 == 0 then
				r0 = 34
				goto .done
			end
			t0:32 = mem32[a0 + rhi.RhiCaps.world_fs_bytes]
			if t0:32 == 0 then
				r0 = 35
				goto .done
			end
			t0:32 = mem32[a0 + rhi.RhiCaps.pick_fs_bytes]
			if t0:32 == 0 then
				r0 = 36
				goto .done
			end

			t0:32 = mem32[a0 + rhi.RhiCaps._pad]
			if t0:32 ~= 0 then
				r0 = 37
				goto .done
			end

			// ---- 4. All checks passed: print banner & exit 0 ----
			a0 = io.STDOUT_FD
			addr.near @a1, msg_pass
			a2 = MSG_PASS_LEN
			invoke io.write_all
			t0 = MSG_PASS_LEN
			if r0 ~= t0 then
				r0 = 40
				goto .done
			end

			r0 = 0
			.done:
		end
		ret
	end

emit rhi.text
emit io.text

// Emit target-native RHI shader blobs + all 4 cross-GPU shader target regions
emit rhi.rodata
emit world_sh.shaders_apple_msl
emit world_sh.shaders_spirv10
emit world_sh.shaders_amd_rdna2
emit world_sh.shaders_adreno_a7xx

// Compile-time non-zero & alignment assertions on emitted blobs
assert world_sh.vs_msl.SIZE > 0
assert world_sh.fs_msl.SIZE > 0
assert world_sh.pick_fs_msl.SIZE > 0
assert world_sh.vs_spv.SIZE >= 20
assert world_sh.fs_spv.SIZE >= 20
assert world_sh.pick_fs_spv.SIZE >= 20
assert (world_sh.vs_spv.SIZE & 3) == 0
assert (world_sh.fs_spv.SIZE & 3) == 0
assert (world_sh.pick_fs_spv.SIZE & 3) == 0
assert world_sh.vs_rdna2.SIZE > 0
assert world_sh.fs_rdna2.SIZE > 0
assert world_sh.pick_fs_rdna2.SIZE > 0
assert world_sh.vs_adreno.SIZE > 0
assert world_sh.fs_adreno.SIZE > 0
assert world_sh.pick_fs_adreno.SIZE > 0

align host.PAGE_SIZE
text_end:
	emit host.footer
mem_end:
