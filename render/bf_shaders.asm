// render/bf_shaders.asm — Voidscape Multi-ISA Bifrost Shader Bundle Module
// Zero-byte-on-import, zero-global, pin-safe portable Sapphire module (all 6 ABIs).
// Emits target-native GPU + AOT CPU SIMD shaders into RX `.text` right next to `bf_fill_shaders`
// so every AArch64 `addr.near` stays well within +-32 KiB.
//
// Root executable spines emit:
//   emit bf_shaders.text

module_version 1, 0, 0

import "std/bifrost/types.asm" as bt
import "std/bifrost/shaders.asm" as sh

// ---- Hydro FFI Constants ----
// hydro: const BF_SHADER_SET_SIZE: u64 = 384
// hydro: const BF_SHADER_ENTRIES_BYTES: u64 = 2048

BF_SHADER_SET_SIZE      = 384 // advise:ignore prefix-stutter
BF_SHADER_ENTRIES_BYTES = 2048 // advise:ignore prefix-stutter

// BfShaderSet: 6 ProgramKind.BUNDLE descriptors (384 bytes, C layout)
struct BfShaderSet, layout=c
	sky_vs:       bt.Program  // +0
	sky_fs:       bt.Program  // +64
	game_vs:      bt.Program  // +128
	game_fs:      bt.Program  // +192
	game_pick_fs: bt.Program  // +256
	pick_only_fs: bt.Program  // +320
end
assert BfShaderSet.SIZE == 384
assert BfShaderSet.sky_vs == 0
assert BfShaderSet.sky_fs == 64
assert BfShaderSet.game_vs == 128
assert BfShaderSet.game_fs == 192
assert BfShaderSet.game_pick_fs == 256
assert BfShaderSet.pick_only_fs == 320

// ---- Public Contracts (<= 4 GP args, pin-safe, all 6 ABIs) ----

// hydro: function bf_fill_shaders(out_set: *BfShaderSet, entries_buf: *u8): u32
contract bf_fill_shaders
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0
	clobbers  abi.volatile, abi.lr, flags
	stack_max 128
	stack_net 0
end

contract _zero_u64
	inputs    abi.arg0, abi.arg1
	outputs   none
	clobbers  abi.t0, abi.t1, flags
	stack_max 0
	stack_net 0
end

contract _fill_entry
	inputs    abi.arg0, abi.arg1, abi.arg2, abi.arg3
	outputs   none
	clobbers  abi.t0, flags
	stack_max 0
	stack_net 0
end

contract _init_bundle
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   none
	clobbers  abi.t0, flags
	stack_max 0
	stack_net 0
end

contract _fill_platform_bundles
	inputs    abi.arg0, abi.arg1
	outputs   none
	clobbers  abi.volatile, abi.lr, flags
	stack_max 64
	stack_net 0
end

region text, align=16

_zero_u64:
	do
		let dst @ abi.arg0, len @ abi.arg1, off @ abi.t0, z @ abi.t1
		off = 0
		z = 0
		while off <u len do
			mem64[dst + off] = z
			off += 8
		end
		ret
	end

_fill_entry:
	do
		let ep @ abi.arg0, isa @ abi.arg1, ptr @ abi.arg2, sz @ abi.arg3, t0 @ abi.t0
		mem32[ep + bt.ProgramEntry.isa_id] = isa:32
		t0:32 = bt.ProgramKind.NATIVE
		mem32[ep + bt.ProgramEntry.prog + bt.Program.kind] = t0:32
		mem32[ep + bt.ProgramEntry.prog + bt.Program.isa_id] = isa:32
		mem64[ep + bt.ProgramEntry.prog + bt.Program.code_ptr] = ptr
		mem64[ep + bt.ProgramEntry.prog + bt.Program.code_bytes] = sz
		ret
	end

_init_bundle:
	do
		let pp @ abi.arg0, ep @ abi.arg1, cnt @ abi.arg2, t0 @ abi.t0
		t0:32 = bt.ProgramKind.BUNDLE
		mem32[pp + bt.Program.kind] = t0:32
		mem64[pp + bt.Program.code_ptr] = ep
		mem64[pp + bt.Program.code_bytes] = cnt
		ret
	end

bf_fill_shaders: // advise:ignore prefix-stutter
	do
		let a0 @ abi.arg0, a1 @ abi.arg1
		let out @ abi.s0, ent @ abi.s1, r0 @ abi.ret0
		frame save abi.lr, abi.s0, abi.s1, outargs 32, align 16
			if a0 == 0 then
				r0 = 0
				goto .done
			end
			if a1 == 0 then
				r0 = 0
				goto .done
			end
			out := a0
			ent := a1

			a0 := out
			movi @a1, BfShaderSet.SIZE
			invoke _zero_u64

			a0 := ent
			movi @a1, BF_SHADER_ENTRIES_BYTES
			invoke _zero_u64

			a0 := out
			a1 := ent
			invoke _fill_platform_bundles

			r0 = 1
			.done:
		end
		ret
	end

if_abi sysv_x64
	_fill_platform_bundles:
		do
			let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3
			let out @ abi.s0, ent @ abi.s1, t0 @ abi.t0
			frame save abi.lr, abi.s0, abi.s1, outargs 32, align 16
				out := a0
				ent := a1

				// 1. sky_vs (AMD_RDNA2, AMD_RDNA3, CPU_AVX2, CPU_SSE2)
				a0 := ent
				a1 = bt.IsaId.AMD_RDNA2
				addr.near @a2, _rdna2_sky_vs
				movi @a3, _rdna2_sky_vs.SIZE
				invoke _fill_entry
				movi @t0, _rdna2_sky_vs.FULLREGS
				mem32[ent + bt.ProgramEntry.prog + bt.Program.full_regs] = t0:32
				movi @t0, _rdna2_sky_vs.CONSTVEC4S
				mem32[ent + bt.ProgramEntry.prog + bt.Program.const_vec4s] = t0:32
				a0 := ent
				a0 += bt.ProgramEntry.SIZE
				a1 = bt.IsaId.AMD_RDNA3
				addr.near @a2, _rdna3_sky_vs
				movi @a3, _rdna3_sky_vs.SIZE
				invoke _fill_entry
				movi @t0, _rdna3_sky_vs.FULLREGS
				mem32[ent + bt.ProgramEntry.SIZE + bt.ProgramEntry.prog + bt.Program.full_regs] = t0:32
				movi @t0, _rdna3_sky_vs.CONSTVEC4S
				mem32[ent + bt.ProgramEntry.SIZE + bt.ProgramEntry.prog + bt.Program.const_vec4s] = t0:32
				a0 := ent
				a0 += bt.ProgramEntry.SIZE * 2
				a1 = bt.IsaId.CPU_AVX2
				addr.near @a2, _avx2_sky_vs
				a3 = 0
				invoke _fill_entry
				a0 := ent
				a0 += bt.ProgramEntry.SIZE * 3
				a1 = bt.IsaId.CPU_SSE2
				addr.near @a2, _sse2_sky_vs
				a3 = 0
				invoke _fill_entry
				a0 := out
				a0 += BfShaderSet.sky_vs
				a1 := ent
				a2 = 4
				invoke _init_bundle

				// 2. sky_fs
				ent += bt.ProgramEntry.SIZE * 4
				a0 := ent
				a1 = bt.IsaId.AMD_RDNA2
				addr.near @a2, _rdna2_sky_fs
				movi @a3, _rdna2_sky_fs.SIZE
				invoke _fill_entry
				movi @t0, _rdna2_sky_fs.FULLREGS
				mem32[ent + bt.ProgramEntry.prog + bt.Program.full_regs] = t0:32
				movi @t0, _rdna2_sky_fs.CONSTVEC4S
				mem32[ent + bt.ProgramEntry.prog + bt.Program.const_vec4s] = t0:32
				a0 := ent
				a0 += bt.ProgramEntry.SIZE
				a1 = bt.IsaId.AMD_RDNA3
				addr.near @a2, _rdna3_sky_fs
				movi @a3, _rdna3_sky_fs.SIZE
				invoke _fill_entry
				movi @t0, _rdna3_sky_fs.FULLREGS
				mem32[ent + bt.ProgramEntry.SIZE + bt.ProgramEntry.prog + bt.Program.full_regs] = t0:32
				movi @t0, _rdna3_sky_fs.CONSTVEC4S
				mem32[ent + bt.ProgramEntry.SIZE + bt.ProgramEntry.prog + bt.Program.const_vec4s] = t0:32
				a0 := ent
				a0 += bt.ProgramEntry.SIZE * 2
				a1 = bt.IsaId.CPU_AVX2
				addr.near @a2, _avx2_sky_fs
				a3 = 0
				invoke _fill_entry
				a0 := ent
				a0 += bt.ProgramEntry.SIZE * 3
				a1 = bt.IsaId.CPU_SSE2
				addr.near @a2, _sse2_sky_fs
				a3 = 0
				invoke _fill_entry
				a0 := out
				a0 += BfShaderSet.sky_fs
				a1 := ent
				a2 = 4
				invoke _init_bundle

				// 3. game_vs
				ent += bt.ProgramEntry.SIZE * 4
				a0 := ent
				a1 = bt.IsaId.AMD_RDNA2
				addr.near @a2, _rdna2_game_vs
				movi @a3, _rdna2_game_vs.SIZE
				invoke _fill_entry
				movi @t0, _rdna2_game_vs.FULLREGS
				mem32[ent + bt.ProgramEntry.prog + bt.Program.full_regs] = t0:32
				movi @t0, _rdna2_game_vs.CONSTVEC4S
				mem32[ent + bt.ProgramEntry.prog + bt.Program.const_vec4s] = t0:32
				a0 := ent
				a0 += bt.ProgramEntry.SIZE
				a1 = bt.IsaId.AMD_RDNA3
				addr.near @a2, _rdna3_game_vs
				movi @a3, _rdna3_game_vs.SIZE
				invoke _fill_entry
				movi @t0, _rdna3_game_vs.FULLREGS
				mem32[ent + bt.ProgramEntry.SIZE + bt.ProgramEntry.prog + bt.Program.full_regs] = t0:32
				movi @t0, _rdna3_game_vs.CONSTVEC4S
				mem32[ent + bt.ProgramEntry.SIZE + bt.ProgramEntry.prog + bt.Program.const_vec4s] = t0:32
				a0 := ent
				a0 += bt.ProgramEntry.SIZE * 2
				a1 = bt.IsaId.CPU_AVX2
				addr.near @a2, _avx2_game_vs
				a3 = 0
				invoke _fill_entry
				a0 := ent
				a0 += bt.ProgramEntry.SIZE * 3
				a1 = bt.IsaId.CPU_SSE2
				addr.near @a2, _sse2_game_vs
				a3 = 0
				invoke _fill_entry
				a0 := out
				a0 += BfShaderSet.game_vs
				a1 := ent
				a2 = 4
				invoke _init_bundle

				// 4. game_fs
				ent += bt.ProgramEntry.SIZE * 4
				a0 := ent
				a1 = bt.IsaId.AMD_RDNA2
				addr.near @a2, _rdna2_game_fs
				movi @a3, _rdna2_game_fs.SIZE
				invoke _fill_entry
				movi @t0, _rdna2_game_fs.FULLREGS
				mem32[ent + bt.ProgramEntry.prog + bt.Program.full_regs] = t0:32
				movi @t0, _rdna2_game_fs.CONSTVEC4S
				mem32[ent + bt.ProgramEntry.prog + bt.Program.const_vec4s] = t0:32
				a0 := ent
				a0 += bt.ProgramEntry.SIZE
				a1 = bt.IsaId.AMD_RDNA3
				addr.near @a2, _rdna3_game_fs
				movi @a3, _rdna3_game_fs.SIZE
				invoke _fill_entry
				movi @t0, _rdna3_game_fs.FULLREGS
				mem32[ent + bt.ProgramEntry.SIZE + bt.ProgramEntry.prog + bt.Program.full_regs] = t0:32
				movi @t0, _rdna3_game_fs.CONSTVEC4S
				mem32[ent + bt.ProgramEntry.SIZE + bt.ProgramEntry.prog + bt.Program.const_vec4s] = t0:32
				a0 := ent
				a0 += bt.ProgramEntry.SIZE * 2
				a1 = bt.IsaId.CPU_AVX2
				addr.near @a2, _avx2_game_fs
				a3 = 0
				invoke _fill_entry
				a0 := ent
				a0 += bt.ProgramEntry.SIZE * 3
				a1 = bt.IsaId.CPU_SSE2
				addr.near @a2, _sse2_game_fs
				a3 = 0
				invoke _fill_entry
				a0 := out
				a0 += BfShaderSet.game_fs
				a1 := ent
				a2 = 4
				invoke _init_bundle

				// 5. game_pick_fs
				ent += bt.ProgramEntry.SIZE * 4
				a0 := ent
				a1 = bt.IsaId.AMD_RDNA2
				addr.near @a2, _rdna2_game_pick_fs
				movi @a3, _rdna2_game_pick_fs.SIZE
				invoke _fill_entry
				movi @t0, _rdna2_game_pick_fs.FULLREGS
				mem32[ent + bt.ProgramEntry.prog + bt.Program.full_regs] = t0:32
				movi @t0, _rdna2_game_pick_fs.CONSTVEC4S
				mem32[ent + bt.ProgramEntry.prog + bt.Program.const_vec4s] = t0:32
				a0 := ent
				a0 += bt.ProgramEntry.SIZE
				a1 = bt.IsaId.AMD_RDNA3
				addr.near @a2, _rdna3_game_pick_fs
				movi @a3, _rdna3_game_pick_fs.SIZE
				invoke _fill_entry
				movi @t0, _rdna3_game_pick_fs.FULLREGS
				mem32[ent + bt.ProgramEntry.SIZE + bt.ProgramEntry.prog + bt.Program.full_regs] = t0:32
				movi @t0, _rdna3_game_pick_fs.CONSTVEC4S
				mem32[ent + bt.ProgramEntry.SIZE + bt.ProgramEntry.prog + bt.Program.const_vec4s] = t0:32
				a0 := ent
				a0 += bt.ProgramEntry.SIZE * 2
				a1 = bt.IsaId.CPU_AVX2
				addr.near @a2, _avx2_game_pick_fs
				a3 = 0
				invoke _fill_entry
				a0 := ent
				a0 += bt.ProgramEntry.SIZE * 3
				a1 = bt.IsaId.CPU_SSE2
				addr.near @a2, _sse2_game_pick_fs
				a3 = 0
				invoke _fill_entry
				a0 := out
				a0 += BfShaderSet.game_pick_fs
				a1 := ent
				a2 = 4
				invoke _init_bundle

				// 6. pick_only_fs
				ent += bt.ProgramEntry.SIZE * 4
				a0 := ent
				a1 = bt.IsaId.AMD_RDNA2
				addr.near @a2, _rdna2_pick_only_fs
				movi @a3, _rdna2_pick_only_fs.SIZE
				invoke _fill_entry
				movi @t0, _rdna2_pick_only_fs.FULLREGS
				mem32[ent + bt.ProgramEntry.prog + bt.Program.full_regs] = t0:32
				movi @t0, _rdna2_pick_only_fs.CONSTVEC4S
				mem32[ent + bt.ProgramEntry.prog + bt.Program.const_vec4s] = t0:32
				a0 := ent
				a0 += bt.ProgramEntry.SIZE
				a1 = bt.IsaId.AMD_RDNA3
				addr.near @a2, _rdna3_pick_only_fs
				movi @a3, _rdna3_pick_only_fs.SIZE
				invoke _fill_entry
				movi @t0, _rdna3_pick_only_fs.FULLREGS
				mem32[ent + bt.ProgramEntry.SIZE + bt.ProgramEntry.prog + bt.Program.full_regs] = t0:32
				movi @t0, _rdna3_pick_only_fs.CONSTVEC4S
				mem32[ent + bt.ProgramEntry.SIZE + bt.ProgramEntry.prog + bt.Program.const_vec4s] = t0:32
				a0 := ent
				a0 += bt.ProgramEntry.SIZE * 2
				a1 = bt.IsaId.CPU_AVX2
				addr.near @a2, _avx2_pick_only_fs
				a3 = 0
				invoke _fill_entry
				a0 := ent
				a0 += bt.ProgramEntry.SIZE * 3
				a1 = bt.IsaId.CPU_SSE2
				addr.near @a2, _sse2_pick_only_fs
				a3 = 0
				invoke _fill_entry
				a0 := out
				a0 += BfShaderSet.pick_only_fs
				a1 := ent
				a2 = 4
				invoke _init_bundle
			end
			ret
		end
elseif_abi darwin_x64
	_fill_platform_bundles:
		do
			let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3
			let out @ abi.s0, ent @ abi.s1
			frame save abi.lr, abi.s0, abi.s1, outargs 32, align 16
				out := a0
				ent := a1

				a0 := ent
				a1 = bt.IsaId.APPLE_MSL
				addr.near @a2, _msl_sky_vs
				movi @a3, _msl_sky_vs.SIZE
				invoke _fill_entry
				a0 := ent
				a0 += bt.ProgramEntry.SIZE
				a1 = bt.IsaId.CPU_AVX2
				addr.near @a2, _avx2_sky_vs
				a3 = 0
				invoke _fill_entry
				a0 := ent
				a0 += bt.ProgramEntry.SIZE * 2
				a1 = bt.IsaId.CPU_SSE2
				addr.near @a2, _sse2_sky_vs
				a3 = 0
				invoke _fill_entry
				a0 := out
				a0 += BfShaderSet.sky_vs
				a1 := ent
				a2 = 3
				invoke _init_bundle

				ent += bt.ProgramEntry.SIZE * 3
				a0 := ent
				a1 = bt.IsaId.APPLE_MSL
				addr.near @a2, _msl_sky_fs
				movi @a3, _msl_sky_fs.SIZE
				invoke _fill_entry
				a0 := ent
				a0 += bt.ProgramEntry.SIZE
				a1 = bt.IsaId.CPU_AVX2
				addr.near @a2, _avx2_sky_fs
				a3 = 0
				invoke _fill_entry
				a0 := ent
				a0 += bt.ProgramEntry.SIZE * 2
				a1 = bt.IsaId.CPU_SSE2
				addr.near @a2, _sse2_sky_fs
				a3 = 0
				invoke _fill_entry
				a0 := out
				a0 += BfShaderSet.sky_fs
				a1 := ent
				a2 = 3
				invoke _init_bundle

				ent += bt.ProgramEntry.SIZE * 3
				a0 := ent
				a1 = bt.IsaId.APPLE_MSL
				addr.near @a2, _msl_game_vs
				movi @a3, _msl_game_vs.SIZE
				invoke _fill_entry
				a0 := ent
				a0 += bt.ProgramEntry.SIZE
				a1 = bt.IsaId.CPU_AVX2
				addr.near @a2, _avx2_game_vs
				a3 = 0
				invoke _fill_entry
				a0 := ent
				a0 += bt.ProgramEntry.SIZE * 2
				a1 = bt.IsaId.CPU_SSE2
				addr.near @a2, _sse2_game_vs
				a3 = 0
				invoke _fill_entry
				a0 := out
				a0 += BfShaderSet.game_vs
				a1 := ent
				a2 = 3
				invoke _init_bundle

				ent += bt.ProgramEntry.SIZE * 3
				a0 := ent
				a1 = bt.IsaId.APPLE_MSL
				addr.near @a2, _msl_game_fs
				movi @a3, _msl_game_fs.SIZE
				invoke _fill_entry
				a0 := ent
				a0 += bt.ProgramEntry.SIZE
				a1 = bt.IsaId.CPU_AVX2
				addr.near @a2, _avx2_game_fs
				a3 = 0
				invoke _fill_entry
				a0 := ent
				a0 += bt.ProgramEntry.SIZE * 2
				a1 = bt.IsaId.CPU_SSE2
				addr.near @a2, _sse2_game_fs
				a3 = 0
				invoke _fill_entry
				a0 := out
				a0 += BfShaderSet.game_fs
				a1 := ent
				a2 = 3
				invoke _init_bundle

				ent += bt.ProgramEntry.SIZE * 3
				a0 := ent
				a1 = bt.IsaId.APPLE_MSL
				addr.near @a2, _msl_game_pick_fs
				movi @a3, _msl_game_pick_fs.SIZE
				invoke _fill_entry
				a0 := ent
				a0 += bt.ProgramEntry.SIZE
				a1 = bt.IsaId.CPU_AVX2
				addr.near @a2, _avx2_game_pick_fs
				a3 = 0
				invoke _fill_entry
				a0 := ent
				a0 += bt.ProgramEntry.SIZE * 2
				a1 = bt.IsaId.CPU_SSE2
				addr.near @a2, _sse2_game_pick_fs
				a3 = 0
				invoke _fill_entry
				a0 := out
				a0 += BfShaderSet.game_pick_fs
				a1 := ent
				a2 = 3
				invoke _init_bundle

				ent += bt.ProgramEntry.SIZE * 3
				a0 := ent
				a1 = bt.IsaId.APPLE_MSL
				addr.near @a2, _msl_pick_only_fs
				movi @a3, _msl_pick_only_fs.SIZE
				invoke _fill_entry
				a0 := ent
				a0 += bt.ProgramEntry.SIZE
				a1 = bt.IsaId.CPU_AVX2
				addr.near @a2, _avx2_pick_only_fs
				a3 = 0
				invoke _fill_entry
				a0 := ent
				a0 += bt.ProgramEntry.SIZE * 2
				a1 = bt.IsaId.CPU_SSE2
				addr.near @a2, _sse2_pick_only_fs
				a3 = 0
				invoke _fill_entry
				a0 := out
				a0 += BfShaderSet.pick_only_fs
				a1 := ent
				a2 = 3
				invoke _init_bundle
			end
			ret
		end
elseif_abi win64_x64
	_fill_platform_bundles:
		do
			let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3
			let out @ abi.s0, ent @ abi.s1
			frame save abi.lr, abi.s0, abi.s1, outargs 32, align 16
				out := a0
				ent := a1

				a0 := ent
				a1 = bt.IsaId.CPU_AVX2
				addr.near @a2, _avx2_sky_vs
				a3 = 0
				invoke _fill_entry
				a0 := ent
				a0 += bt.ProgramEntry.SIZE
				a1 = bt.IsaId.CPU_SSE2
				addr.near @a2, _sse2_sky_vs
				a3 = 0
				invoke _fill_entry
				a0 := out
				a0 += BfShaderSet.sky_vs
				a1 := ent
				a2 = 2
				invoke _init_bundle

				ent += bt.ProgramEntry.SIZE * 2
				a0 := ent
				a1 = bt.IsaId.CPU_AVX2
				addr.near @a2, _avx2_sky_fs
				a3 = 0
				invoke _fill_entry
				a0 := ent
				a0 += bt.ProgramEntry.SIZE
				a1 = bt.IsaId.CPU_SSE2
				addr.near @a2, _sse2_sky_fs
				a3 = 0
				invoke _fill_entry
				a0 := out
				a0 += BfShaderSet.sky_fs
				a1 := ent
				a2 = 2
				invoke _init_bundle

				ent += bt.ProgramEntry.SIZE * 2
				a0 := ent
				a1 = bt.IsaId.CPU_AVX2
				addr.near @a2, _avx2_game_vs
				a3 = 0
				invoke _fill_entry
				a0 := ent
				a0 += bt.ProgramEntry.SIZE
				a1 = bt.IsaId.CPU_SSE2
				addr.near @a2, _sse2_game_vs
				a3 = 0
				invoke _fill_entry
				a0 := out
				a0 += BfShaderSet.game_vs
				a1 := ent
				a2 = 2
				invoke _init_bundle

				ent += bt.ProgramEntry.SIZE * 2
				a0 := ent
				a1 = bt.IsaId.CPU_AVX2
				addr.near @a2, _avx2_game_fs
				a3 = 0
				invoke _fill_entry
				a0 := ent
				a0 += bt.ProgramEntry.SIZE
				a1 = bt.IsaId.CPU_SSE2
				addr.near @a2, _sse2_game_fs
				a3 = 0
				invoke _fill_entry
				a0 := out
				a0 += BfShaderSet.game_fs
				a1 := ent
				a2 = 2
				invoke _init_bundle

				ent += bt.ProgramEntry.SIZE * 2
				a0 := ent
				a1 = bt.IsaId.CPU_AVX2
				addr.near @a2, _avx2_game_pick_fs
				a3 = 0
				invoke _fill_entry
				a0 := ent
				a0 += bt.ProgramEntry.SIZE
				a1 = bt.IsaId.CPU_SSE2
				addr.near @a2, _sse2_game_pick_fs
				a3 = 0
				invoke _fill_entry
				a0 := out
				a0 += BfShaderSet.game_pick_fs
				a1 := ent
				a2 = 2
				invoke _init_bundle

				ent += bt.ProgramEntry.SIZE * 2
				a0 := ent
				a1 = bt.IsaId.CPU_AVX2
				addr.near @a2, _avx2_pick_only_fs
				a3 = 0
				invoke _fill_entry
				a0 := ent
				a0 += bt.ProgramEntry.SIZE
				a1 = bt.IsaId.CPU_SSE2
				addr.near @a2, _sse2_pick_only_fs
				a3 = 0
				invoke _fill_entry
				a0 := out
				a0 += BfShaderSet.pick_only_fs
				a1 := ent
				a2 = 2
				invoke _init_bundle
			end
			ret
		end
elseif_abi darwin_a64
	_fill_platform_bundles:
		do
			let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3
			let out @ abi.s0, ent @ abi.s1
			frame save abi.lr, abi.s0, abi.s1, outargs 32, align 16
				out := a0
				ent := a1

				a0 := ent
				a1 = bt.IsaId.APPLE_MSL
				addr.near @a2, _msl_sky_vs
				movi @a3, _msl_sky_vs.SIZE
				invoke _fill_entry
				a0 := ent
				a0 += bt.ProgramEntry.SIZE
				a1 = bt.IsaId.CPU_NEON
				addr.near @a2, _neon_sky_vs
				a3 = 0
				invoke _fill_entry
				a0 := out
				a0 += BfShaderSet.sky_vs
				a1 := ent
				a2 = 2
				invoke _init_bundle

				ent += bt.ProgramEntry.SIZE * 2
				a0 := ent
				a1 = bt.IsaId.APPLE_MSL
				addr.near @a2, _msl_sky_fs
				movi @a3, _msl_sky_fs.SIZE
				invoke _fill_entry
				a0 := ent
				a0 += bt.ProgramEntry.SIZE
				a1 = bt.IsaId.CPU_NEON
				addr.near @a2, _neon_sky_fs
				a3 = 0
				invoke _fill_entry
				a0 := out
				a0 += BfShaderSet.sky_fs
				a1 := ent
				a2 = 2
				invoke _init_bundle

				ent += bt.ProgramEntry.SIZE * 2
				a0 := ent
				a1 = bt.IsaId.APPLE_MSL
				addr.near @a2, _msl_game_vs
				movi @a3, _msl_game_vs.SIZE
				invoke _fill_entry
				a0 := ent
				a0 += bt.ProgramEntry.SIZE
				a1 = bt.IsaId.CPU_NEON
				addr.near @a2, _neon_game_vs
				a3 = 0
				invoke _fill_entry
				a0 := out
				a0 += BfShaderSet.game_vs
				a1 := ent
				a2 = 2
				invoke _init_bundle

				ent += bt.ProgramEntry.SIZE * 2
				a0 := ent
				a1 = bt.IsaId.APPLE_MSL
				addr.near @a2, _msl_game_fs
				movi @a3, _msl_game_fs.SIZE
				invoke _fill_entry
				a0 := ent
				a0 += bt.ProgramEntry.SIZE
				a1 = bt.IsaId.CPU_NEON
				addr.near @a2, _neon_game_fs
				a3 = 0
				invoke _fill_entry
				a0 := out
				a0 += BfShaderSet.game_fs
				a1 := ent
				a2 = 2
				invoke _init_bundle

				ent += bt.ProgramEntry.SIZE * 2
				a0 := ent
				a1 = bt.IsaId.APPLE_MSL
				addr.near @a2, _msl_game_pick_fs
				movi @a3, _msl_game_pick_fs.SIZE
				invoke _fill_entry
				a0 := ent
				a0 += bt.ProgramEntry.SIZE
				a1 = bt.IsaId.CPU_NEON
				addr.near @a2, _neon_game_pick_fs
				a3 = 0
				invoke _fill_entry
				a0 := out
				a0 += BfShaderSet.game_pick_fs
				a1 := ent
				a2 = 2
				invoke _init_bundle

				ent += bt.ProgramEntry.SIZE * 2
				a0 := ent
				a1 = bt.IsaId.APPLE_MSL
				addr.near @a2, _msl_pick_only_fs
				movi @a3, _msl_pick_only_fs.SIZE
				invoke _fill_entry
				a0 := ent
				a0 += bt.ProgramEntry.SIZE
				a1 = bt.IsaId.CPU_NEON
				addr.near @a2, _neon_pick_only_fs
				a3 = 0
				invoke _fill_entry
				a0 := out
				a0 += BfShaderSet.pick_only_fs
				a1 := ent
				a2 = 2
				invoke _init_bundle
			end
			ret
		end
elseif_arch aarch64
	_fill_platform_bundles:
		do
			let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3
			let out @ abi.s0, ent @ abi.s1, t0 @ abi.t0
			frame save abi.lr, abi.s0, abi.s1, outargs 32, align 16
				out := a0
				ent := a1

				a0 := ent
				a1 = bt.IsaId.ADRENO_A7XX
				addr.near @a2, _adreno_sky_vs
				movi @a3, _adreno_sky_vs.SIZE
				invoke _fill_entry
				movi @t0, _adreno_sky_vs.FULLREGS
				mem32[ent + bt.ProgramEntry.prog + bt.Program.full_regs] = t0:32
				movi @t0, _adreno_sky_vs.CONSTVEC4S
				mem32[ent + bt.ProgramEntry.prog + bt.Program.const_vec4s] = t0:32
				a0 := ent
				a0 += bt.ProgramEntry.SIZE
				a1 = bt.IsaId.CPU_NEON
				addr.near @a2, _neon_sky_vs
				a3 = 0
				invoke _fill_entry
				a0 := out
				a0 += BfShaderSet.sky_vs
				a1 := ent
				a2 = 2
				invoke _init_bundle

				ent += bt.ProgramEntry.SIZE * 2
				a0 := ent
				a1 = bt.IsaId.ADRENO_A7XX
				addr.near @a2, _adreno_sky_fs
				movi @a3, _adreno_sky_fs.SIZE
				invoke _fill_entry
				movi @t0, _adreno_sky_fs.FULLREGS
				mem32[ent + bt.ProgramEntry.prog + bt.Program.full_regs] = t0:32
				movi @t0, _adreno_sky_fs.CONSTVEC4S
				mem32[ent + bt.ProgramEntry.prog + bt.Program.const_vec4s] = t0:32
				a0 := ent
				a0 += bt.ProgramEntry.SIZE
				a1 = bt.IsaId.CPU_NEON
				addr.near @a2, _neon_sky_fs
				a3 = 0
				invoke _fill_entry
				a0 := out
				a0 += BfShaderSet.sky_fs
				a1 := ent
				a2 = 2
				invoke _init_bundle

				ent += bt.ProgramEntry.SIZE * 2
				a0 := ent
				a1 = bt.IsaId.ADRENO_A7XX
				addr.near @a2, _adreno_game_vs
				movi @a3, _adreno_game_vs.SIZE
				invoke _fill_entry
				movi @t0, _adreno_game_vs.FULLREGS
				mem32[ent + bt.ProgramEntry.prog + bt.Program.full_regs] = t0:32
				movi @t0, _adreno_game_vs.CONSTVEC4S
				mem32[ent + bt.ProgramEntry.prog + bt.Program.const_vec4s] = t0:32
				a0 := ent
				a0 += bt.ProgramEntry.SIZE
				a1 = bt.IsaId.CPU_NEON
				addr.near @a2, _neon_game_vs
				a3 = 0
				invoke _fill_entry
				a0 := out
				a0 += BfShaderSet.game_vs
				a1 := ent
				a2 = 2
				invoke _init_bundle

				ent += bt.ProgramEntry.SIZE * 2
				a0 := ent
				a1 = bt.IsaId.ADRENO_A7XX
				addr.near @a2, _adreno_game_fs
				movi @a3, _adreno_game_fs.SIZE
				invoke _fill_entry
				movi @t0, _adreno_game_fs.FULLREGS
				mem32[ent + bt.ProgramEntry.prog + bt.Program.full_regs] = t0:32
				movi @t0, _adreno_game_fs.CONSTVEC4S
				mem32[ent + bt.ProgramEntry.prog + bt.Program.const_vec4s] = t0:32
				a0 := ent
				a0 += bt.ProgramEntry.SIZE
				a1 = bt.IsaId.CPU_NEON
				addr.near @a2, _neon_game_fs
				a3 = 0
				invoke _fill_entry
				a0 := out
				a0 += BfShaderSet.game_fs
				a1 := ent
				a2 = 2
				invoke _init_bundle

				ent += bt.ProgramEntry.SIZE * 2
				a0 := ent
				a1 = bt.IsaId.ADRENO_A7XX
				addr.near @a2, _adreno_game_pick_fs
				movi @a3, _adreno_game_pick_fs.SIZE
				invoke _fill_entry
				movi @t0, _adreno_game_pick_fs.FULLREGS
				mem32[ent + bt.ProgramEntry.prog + bt.Program.full_regs] = t0:32
				movi @t0, _adreno_game_pick_fs.CONSTVEC4S
				mem32[ent + bt.ProgramEntry.prog + bt.Program.const_vec4s] = t0:32
				a0 := ent
				a0 += bt.ProgramEntry.SIZE
				a1 = bt.IsaId.CPU_NEON
				addr.near @a2, _neon_game_pick_fs
				a3 = 0
				invoke _fill_entry
				a0 := out
				a0 += BfShaderSet.game_pick_fs
				a1 := ent
				a2 = 2
				invoke _init_bundle

				ent += bt.ProgramEntry.SIZE * 2
				a0 := ent
				a1 = bt.IsaId.ADRENO_A7XX
				addr.near @a2, _adreno_pick_only_fs
				movi @a3, _adreno_pick_only_fs.SIZE
				invoke _fill_entry
				movi @t0, _adreno_pick_only_fs.FULLREGS
				mem32[ent + bt.ProgramEntry.prog + bt.Program.full_regs] = t0:32
				movi @t0, _adreno_pick_only_fs.CONSTVEC4S
				mem32[ent + bt.ProgramEntry.prog + bt.Program.const_vec4s] = t0:32
				a0 := ent
				a0 += bt.ProgramEntry.SIZE
				a1 = bt.IsaId.CPU_NEON
				addr.near @a2, _neon_pick_only_fs
				a3 = 0
				invoke _fill_entry
				a0 := out
				a0 += BfShaderSet.pick_only_fs
				a1 := ent
				a2 = 2
				invoke _init_bundle
			end
			ret
		end
end

// ---- Embedded Target-Native GPU + AOT CPU SIMD Shader Blobs (inside RX .text) ----

if_abi sysv_x64
	align 256
	_rdna2_sky_vs:
		emit sh.sky_vs as amd_rdna2
		align 256
	_rdna2_sky_fs:
		emit sh.sky_fs as amd_rdna2
		align 256
	_rdna2_game_vs:
		emit sh.game_vs as amd_rdna2
		align 256
	_rdna2_game_fs:
		emit sh.game_fs as amd_rdna2
		align 256
	_rdna2_game_pick_fs:
		emit sh.game_pick_fs as amd_rdna2
		align 256
	_rdna2_pick_only_fs:
		emit sh.pick_only_fs as amd_rdna2

		align 256
	_rdna3_sky_vs:
		emit sh.sky_vs as amd_rdna3
		align 256
	_rdna3_sky_fs:
		emit sh.sky_fs as amd_rdna3
		align 256
	_rdna3_game_vs:
		emit sh.game_vs as amd_rdna3
		align 256
	_rdna3_game_fs:
		emit sh.game_fs as amd_rdna3
		align 256
	_rdna3_game_pick_fs:
		emit sh.game_pick_fs as amd_rdna3
		align 256
	_rdna3_pick_only_fs:
		emit sh.pick_only_fs as amd_rdna3
	elseif_abi darwin
		align 16
	_msl_sky_vs:
		emit sh.sky_vs as apple_msl
		align 16
	_msl_sky_fs:
		emit sh.sky_fs as apple_msl
		align 16
	_msl_game_vs:
		emit sh.game_vs as apple_msl
		align 16
	_msl_game_fs:
		emit sh.game_fs as apple_msl
		align 16
	_msl_game_pick_fs:
		emit sh.game_pick_fs as apple_msl
		align 16
	_msl_pick_only_fs:
		emit sh.pick_only_fs as apple_msl
	elseif_arch aarch64
		align 128
	_adreno_sky_vs:
		emit sh.sky_vs as adreno_a7xx
		align 128
	_adreno_sky_fs:
		emit sh.sky_fs as adreno_a7xx
		align 128
	_adreno_game_vs:
		emit sh.game_vs as adreno_a7xx
		align 128
	_adreno_game_fs:
		emit sh.game_fs as adreno_a7xx
		align 128
	_adreno_game_pick_fs:
		emit sh.game_pick_fs as adreno_a7xx
		align 128
	_adreno_pick_only_fs:
		emit sh.pick_only_fs as adreno_a7xx
end

if_arch x86_64
	align 16
	_avx2_sky_vs:
		emit sh.sky_vs as cpu_x64_avx2
		align 16
	_avx2_sky_fs:
		emit sh.sky_fs as cpu_x64_avx2
		align 16
	_avx2_game_vs:
		emit sh.game_vs as cpu_x64_avx2
		align 16
	_avx2_game_fs:
		emit sh.game_fs as cpu_x64_avx2
		align 16
	_avx2_game_pick_fs:
		emit sh.game_pick_fs as cpu_x64_avx2
		align 16
	_avx2_pick_only_fs:
		emit sh.pick_only_fs as cpu_x64_avx2

		align 16
	_sse2_sky_vs:
		emit sh.sky_vs as cpu_x64_sse2
		align 16
	_sse2_sky_fs:
		emit sh.sky_fs as cpu_x64_sse2
		align 16
	_sse2_game_vs:
		emit sh.game_vs as cpu_x64_sse2
		align 16
	_sse2_game_fs:
		emit sh.game_fs as cpu_x64_sse2
		align 16
	_sse2_game_pick_fs:
		emit sh.game_pick_fs as cpu_x64_sse2
		align 16
	_sse2_pick_only_fs:
		emit sh.pick_only_fs as cpu_x64_sse2
	elseif_arch aarch64
		align 16
	_neon_sky_vs:
		emit sh.sky_vs as cpu_a64_neon
		align 16
	_neon_sky_fs:
		emit sh.sky_fs as cpu_a64_neon
		align 16
	_neon_game_vs:
		emit sh.game_vs as cpu_a64_neon
		align 16
	_neon_game_fs:
		emit sh.game_fs as cpu_a64_neon
		align 16
	_neon_game_pick_fs:
		emit sh.game_pick_fs as cpu_a64_neon
		align 16
	_neon_pick_only_fs:
		emit sh.pick_only_fs as cpu_a64_neon
end

end
