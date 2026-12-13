// tests/test_soak_m9.asm — Milestone M9 Deterministic Replay & 2,000-Player / 15,000-NPC Soak Benchmark
// Tests:
//   1. RrecHeader (64B), RrecEvent (16B), SoakEntity (16B) layout & header validation
//   2. Run 1: 20 authoritative ticks of 2,000 players + 15,000 NPCs -> asserts avg_ms_per_tick < 100 ms
//   3. Run 2: 20 ticks with identical seed -> asserts byte-identical 32-byte BLAKE3 state hash
//   4. Run 3: 20 ticks with different seed -> asserts 32-byte BLAKE3 state hash differs

import "std/host_exe.asm" as host
import "std/os/fs.asm" as osfs
import "std/os/vm.asm" as vm
import "std/os/time.asm" as ostime
import "std/fmt.asm" as fmt
import "std/algo.asm" as algo
import "std/crypto/blake3.asm" as blake3
import "build/gen/common/types.hydro.asm" as types
import "build/gen/engine/world/collision.hydro.asm" as col
import "build/gen/engine/world/pathfind.hydro.asm" as pf
import "build/gen/engine/sim/prayer.hydro.asm" as pray
import "build/gen/engine/sim/replay.hydro.asm" as replay

// Compile-time struct layout invariants
assert replay.RrecHeader.SIZE == 64
assert replay.RrecEvent.SIZE == 16
assert replay.SoakEntity.SIZE == 16
assert col.CollisionPlane.SIZE == 16392

// Arena layout inside 320 KiB vm.alloc_rw region
ARENA_BYTES = 327680
OFF_PLAYERS = 0         // 2,000 * 16 B = 32,000 B
OFF_NPCS    = 32768     // 15,000 * 16 B = 240,000 B
OFF_GRID    = 274432    // 16,392 B CollisionPlane
OFF_HASH1   = 294912    // 32 B BLAKE3 digest (Run 1)
OFF_HASH2   = 294944    // 32 B BLAKE3 digest (Run 2)
OFF_HASH3   = 294976    // 32 B BLAKE3 digest (Run 3)
OFF_HDR     = 295008    // 64 B RrecHeader

SOAK_TICKS      = 20
MAX_ELAPSED_NS  = 2000000000    // 20 ticks * 100 ms/tick = 2,000,000,000 ns
SEED_A          = 0x9E3779B97F4A7C15
SEED_B          = 0x123456789ABCDEF0

org host.ORG_BASE

emit host.header_wx(entry=host._start, text_end=text_end, mem_end=mem_end)
emit host.start_main(entry_fn=main)

msg_pass:
	byte "[PASS] test_soak_m9 (2000 players + 15000 NPCs x 20 ticks, deterministic BLAKE3 ok, avg < 100ms/tick)\n"
msg_pass_end:
	MSG_PASS_LEN = 102
	assert (msg_pass_end - msg_pass) == MSG_PASS_LEN

msg_metric_pre:
	byte "[INFO] test_soak_m9: 20 ticks total_ns="
msg_metric_pre_end:
	MSG_PRE_LEN = 39
	assert (msg_metric_pre_end - msg_metric_pre) == MSG_PRE_LEN

msg_nl:
	byte "\n"

// Prints unsigned 64-bit decimal integer in abi.arg0 to stdout
contract print_u64
	inputs    abi.arg0
	outputs   none
	clobbers  abi.volatile_gp, abi.lr, flags
	stack_max 128
	stack_net 0
end

align 16
print_u64:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2
		let r0 @ abi.ret0
		let ptr @ abi.s0

		frame save abi.lr, abi.s0, locals(buf: u8[32]), align 16
			a2 := a0
			addr_stack @ptr, frame.buf
			a0 := ptr
			a1 = 32
			invoke fmt.u64_dec

			a2 := r0
			a0 = 1
			a1 := ptr
			invoke osfs.write
		end
		ret
	end

contract main
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0
	clobbers  abi.volatile_gp, abi.lr, flags
	stack_max 256
	stack_net 0
end

align 16
main:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3, a4 @ abi.arg4, a5 @ abi.arg5
		let r0 @ abi.ret0
		let t0 @ abi.t0, t1 @ abi.t1
		let arena @ abi.s0, players @ abi.s1, npcs @ abi.s2, grid @ abi.s3, elapsed @ abi.s4

		frame save abi.lr, abi.s0, abi.s1, abi.s2, abi.s3, abi.s4, align 16
			// Allocate 320 KiB zeroed RW arena via std/os/vm.asm
			movi @a0, ARENA_BYTES
			invoke vm.alloc_rw
			if r0 == 0 then
				r0 = 1
				goto .done_nofree
			end
			arena := r0
			players := arena
			movi @t0, OFF_NPCS
			npcs := arena
			npcs += t0
			movi @t0, OFF_GRID
			grid := arena
			grid += t0

			// ================================================================
			// Test 1: RrecHeader init & validation
			// ================================================================
			movi @a0, OFF_HDR
			a0 += arena
			a1 = 100
			movi @a2, SEED_A
			movi @a3, SEED_B
			a4 = 42
			invoke replay.rrec_header_init

			movi @a0, OFF_HDR
			a0 += arena
			invoke replay.rrec_header_valid
			if r0 ~= 1 then
				r0 = 10
				goto .done
			end

			// ================================================================
			// Setup CollisionPlane with obstacles
			// ================================================================
			a0 := grid
			invoke col.clip_clear

			// 2x2 solid pillar at (30, 30)
			a0 := grid
			a1 = 30
			a2 = 30
			a3 = 2
			a4 = 2
			a5 = 1
			invoke col.clip_add_solid_loc

			// East wall at (15, 15)
			a0 := grid
			a1 = 15
			a2 = 15
			a3 = col.DIR_EAST
			a4 = 1
			invoke col.clip_add_wall

			// ================================================================
			// Test 2: Run 1 (20 ticks, 2000 players + 15000 NPCs, SEED_A)
			// ================================================================
			a0 := players
			a1 := npcs
			a2 := grid
			movi @a3, SEED_A
			a4 = SOAK_TICKS
			movi @a5, OFF_HASH1
			a5 += arena
			invoke replay.soak_run_deterministic
			elapsed := r0
			if elapsed == 0 then
				r0 = 19
				goto .done
			end

			// Assert avg_ms_per_tick < 100 ms (elapsed_ns < 2,000,000,000 ns)
			movi @t0, MAX_ELAPSED_NS
			if elapsed >=u t0 then
				r0 = 20
				goto .done
			end

			// Print measured timing in nanoseconds
			a0 = 1
			addr.near @a1, msg_metric_pre
			a2 = MSG_PRE_LEN
			invoke osfs.write

			a0 := elapsed
			invoke print_u64

			a0 = 1
			addr.near @a1, msg_nl
			a2 = 1
			invoke osfs.write

			// ================================================================
			// Test 3: Run 2 (identical SEED_A) -> byte-identical 32B BLAKE3
			// ================================================================
			a0 := players
			a1 := npcs
			a2 := grid
			movi @a3, SEED_A
			a4 = SOAK_TICKS
			movi @a5, OFF_HASH2
			a5 += arena
			invoke replay.soak_run_deterministic
			if r0 == 0 then
				r0 = 29
				goto .done
			end

			movi @a0, OFF_HASH1
			a0 += arena
			movi @a1, OFF_HASH2
			a1 += arena

			t0 = mem64[a0]
			t1 = mem64[a1]
			if t0 ~= t1 then
				r0 = 30
				goto .done
			end
			t0 = mem64[a0 + 8]
			t1 = mem64[a1 + 8]
			if t0 ~= t1 then
				r0 = 31
				goto .done
			end
			t0 = mem64[a0 + 16]
			t1 = mem64[a1 + 16]
			if t0 ~= t1 then
				r0 = 32
				goto .done
			end
			t0 = mem64[a0 + 24]
			t1 = mem64[a1 + 24]
			if t0 ~= t1 then
				r0 = 33
				goto .done
			end

			// ================================================================
			// Test 4: Run 3 (different SEED_B) -> 32B BLAKE3 MUST differ
			// ================================================================
			a0 := players
			a1 := npcs
			a2 := grid
			movi @a3, SEED_B
			a4 = SOAK_TICKS
			movi @a5, OFF_HASH3
			a5 += arena
			invoke replay.soak_run_deterministic
			if r0 == 0 then
				r0 = 39
				goto .done
			end

			movi @a0, OFF_HASH1
			a0 += arena
			movi @a1, OFF_HASH3
			a1 += arena
			a2 = 0

			t0 = mem64[a0]
			t1 = mem64[a1]
			if t0 ~= t1 then
				a2 = 1
			end
			t0 = mem64[a0 + 8]
			t1 = mem64[a1 + 8]
			if t0 ~= t1 then
				a2 = 1
			end
			t0 = mem64[a0 + 16]
			t1 = mem64[a1 + 16]
			if t0 ~= t1 then
				a2 = 1
			end
			t0 = mem64[a0 + 24]
			t1 = mem64[a1 + 24]
			if t0 ~= t1 then
				a2 = 1
			end
			if a2 == 0 then
				r0 = 40
				goto .done
			end

			// ---- All tests passed: print banner ----
			a0 = 1
			addr.near @a1, msg_pass
			a2 = MSG_PASS_LEN
			invoke osfs.write
			t0 = MSG_PASS_LEN
			if r0 ~= t0 then
				r0 = 50
				goto .done
			end

			r0 = 0
			.done:
			// Free arena while preserving exit code in abi.s1
			players := r0
			a0 := arena
			movi @a1, ARENA_BYTES
			invoke vm.free
			r0 := players
			.done_nofree:
		end
		ret
	end

emit replay.text
emit col.text
emit pf.text
emit pray.text
emit algo.text
emit blake3.text
emit ostime.text
emit fmt.text
emit vm.text
emit osfs.text

align host.PAGE_SIZE
text_end:
	emit host.footer
mem_end:
