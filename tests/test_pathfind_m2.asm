// tests/test_pathfind_m2.asm — Milestone M2-A Verification Executable
// Tests:
//   1. Straight & diagonal movement + corner-cutting wall block + reciprocal wall flags
//   2. Smart BFS routing around a U-shaped wall maze + closest reachable tile fallback
//   3. Safespot geometry (T-09): 2x2 NPC E/W priority & safespot trap + Tier-2 projectile LoS

import "std/host_exe.asm" as host
import "std/os/io.asm" as io
import "std/os/vm.asm" as vm
import "build/gen/common/types.hydro.asm" as types
import "build/gen/engine/world/collision.hydro.asm" as col
import "build/gen/engine/world/pathfind.hydro.asm" as pf

// Compile-time struct layout invariants
assert col.CollisionPlane.SIZE == 16392
assert pf.BfsScratch.SIZE == 20992
assert pf.StepQueue.SIZE == 264

// Arena layout inside 64 KiB vm.alloc_rw region
ARENA_BYTES   = 65536
OFF_GRID      = 0       // 16,392 B (aligned 8)
OFF_SCRATCH   = 16400   // 20,992 B (aligned 8)
OFF_STEPS     = 37400   // 264 B (aligned 8)
OFF_OUT_XY    = 37680   // 4 B (aligned 8)
STEP_YS_DELTA = pf.StepQueue.ys - pf.StepQueue.xs

org host.ORG_BASE

emit host.header_wx(entry=host._start, text_end=text_end, mem_end=mem_end)
emit host.start_main(entry_fn=main)

msg_pass:
	byte "[PASS] test_pathfind_m2\n"
msg_pass_end:
	MSG_PASS_LEN = 24
	assert (msg_pass_end - msg_pass) == MSG_PASS_LEN

contract main
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0
	clobbers  abi.volatile_gp, abi.lr, flags
	stack_max 96
	stack_net 0
end

align 16
main:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3, a4 @ abi.arg4, a5 @ abi.arg5
		let r0 @ abi.ret0
		let t0 @ abi.t0, t1 @ abi.t1
		let arena @ abi.s0, grid @ abi.s1, scratch @ abi.s2, steps @ abi.s3, out_xy @ abi.s4

		frame save abi.lr, abi.s0, abi.s1, abi.s2, abi.s3, abi.s4, align 16
			// Allocate 64 KiB zeroed RW arena via std/os/vm.asm
			movi @a0, ARENA_BYTES
			invoke vm.alloc_rw
			if r0 == 0 then
				r0 = 1
				goto .done_nofree
			end
			arena := r0
			grid := arena
			movi @t0, OFF_SCRATCH
			scratch := arena
			scratch += t0
			movi @t0, OFF_STEPS
			steps := arena
			steps += t0
			movi @t0, OFF_OUT_XY
			out_xy := arena
			out_xy += t0

			// ================================================================
			// Test 1: Straight & diagonal movement + corner-cutting wall block
			// ================================================================
			a0 := grid
			invoke col.clip_clear

			// Open East step (10,10) -> (11,10)
			a0 := grid
			a1 = 10
			a2 = 10
			a3 = 1
			a4 = 0
			invoke col.clip_can_step
			if r0 ~= 1 then
				r0 = 10
				goto .done
			end

			// Open NE diagonal step (10,10) -> (11,11)
			a0 := grid
			a1 = 10
			a2 = 10
			a3 = 1
			a4 = 1
			invoke col.clip_can_step
			if r0 ~= 1 then
				r0 = 11
				goto .done
			end

			// Place 1x1 solid pillar at (11,10) -> must block East AND NE corner-cutting!
			a0 := grid
			a1 = 11
			a2 = 10
			a3 = 1
			a4 = 1
			a5 = 1
			invoke col.clip_add_solid_loc

			// East blocked
			a0 := grid
			a1 = 10
			a2 = 10
			a3 = 1
			a4 = 0
			invoke col.clip_can_step
			if r0 ~= 0 then
				r0 = 12
				goto .done
			end

			// North still open
			a0 := grid
			a1 = 10
			a2 = 10
			a3 = 0
			a4 = 1
			invoke col.clip_can_step
			if r0 ~= 1 then
				r0 = 13
				goto .done
			end

			// NE diagonal MUST be blocked by corner-cutting rule because (11,10) is solid
			a0 := grid
			a1 = 10
			a2 = 10
			a3 = 1
			a4 = 1
			invoke col.clip_can_step
			if r0 ~= 0 then
				r0 = 14
				goto .done
			end

			// Reciprocal wall flag check: add East wall on (10,10) with blocks_proj = true
			a0 := grid
			invoke col.clip_clear

			a0 := grid
			a1 = 10
			a2 = 10
			a3 = col.DIR_EAST
			a4 = 1
			invoke col.clip_add_wall

			// Verify (10,10) has WALL_EAST | WALL_E_PROJ
			a0 := grid
			a1 = 10
			a2 = 10
			invoke col.clip_get
			t0 = types.CLIP_WALL_EAST | types.CLIP_WALL_E_PROJ
			if r0 ~= t0 then
				r0 = 15
				goto .done
			end

			// Verify (11,10) has reciprocal WALL_WEST | WALL_W_PROJ
			a0 := grid
			a1 = 11
			a2 = 10
			invoke col.clip_get
			movi @t0, types.CLIP_WALL_WEST | types.CLIP_WALL_W_PROJ
			if r0 ~= t0 then
				r0 = 16
				goto .done
			end

			// Walking East (10,10)->(11,10) and West (11,10)->(10,10) both blocked
			a0 := grid
			a1 = 10
			a2 = 10
			a3 = 1
			a4 = 0
			invoke col.clip_can_step
			if r0 ~= 0 then
				r0 = 17
				goto .done
			end

			a0 := grid
			a1 = 11
			a2 = 10
			a3 = -1
			a4 = 0
			invoke col.clip_can_step
			if r0 ~= 0 then
				r0 = 18
				goto .done
			end

			// ================================================================
			// Test 2: Smart BFS around U-shaped wall maze & closest fallback
			// ================================================================
			a0 := grid
			invoke col.clip_clear

			// Build U-shaped barrier trapping direct East route from (10,10) to (16,10):
			// Vertical wall: x=13, y=7..13 (size 1x7)
			a0 := grid
			a1 = 13
			a2 = 7
			a3 = 1
			a4 = 7
			a5 = 1
			invoke col.clip_add_solid_loc

			// Top wing: x=11..12, y=13 (size 2x1)
			a0 := grid
			a1 = 11
			a2 = 13
			a3 = 2
			a4 = 1
			a5 = 1
			invoke col.clip_add_solid_loc

			// Bottom wing: x=11..12, y=7 (size 2x1)
			a0 := grid
			a1 = 11
			a2 = 7
			a3 = 2
			a4 = 1
			a5 = 1
			invoke col.clip_add_solid_loc

			// Run BFS from (10,10) -> (16,10)
			a0 := grid
			a1 := scratch
			movi @a2, (10 << 16) | 10
			movi @a3, (16 << 16) | 10
			a4 := steps
			invoke pf.bfs_find_path
			if r0 ~= 1 then
				r0 = 20
				goto .done
			end

			// Must have > 6 steps (detoured around U-maze) and <= 64
			t0 = mem32[steps + pf.StepQueue.count]
			if t0 <=u 6 then
				r0 = 21
				goto .done
			end
			if t0 >u 64 then
				r0 = 22
				goto .done
			end

			// Final step must be exact destination (16, 10)
			t0 -= 1
			t0 <<= 1
			t0 += pf.StepQueue.xs
			t1 = mem16[steps + t0]
			if t1 ~= 16 then
				r0 = 23
				goto .done
			end
			t0 += STEP_YS_DELTA
			t1 = mem16[steps + t0]
			if t1 ~= 10 then
				r0 = 24
				goto .done
			end

			// Closest reachable tile fallback: 3x3 solid rock at (30,30)..(32,32)
			a0 := grid
			a1 = 30
			a2 = 30
			a3 = 3
			a4 = 3
			a5 = 1
			invoke col.clip_add_solid_loc

			// Path from (25,31) to solid center (31,31) -> must stop at (29,31)
			a0 := grid
			a1 := scratch
			movi @a2, (25 << 16) | 31
			movi @a3, (31 << 16) | 31
			a4 := steps
			invoke pf.bfs_find_path
			if r0 ~= 1 then
				r0 = 25
				goto .done
			end

			t0 = mem32[steps + pf.StepQueue.count]
			if t0 ~= 4 then
				r0 = 26
				goto .done
			end
			t0 -= 1
			t0 <<= 1
			t0 += pf.StepQueue.xs
			t1 = mem16[steps + t0]
			if t1 ~= 29 then
				r0 = 27
				goto .done
			end
			t0 += STEP_YS_DELTA
			t1 = mem16[steps + t0]
			if t1 ~= 31 then
				r0 = 28
				goto .done
			end

			// ================================================================
			// Test 3: Safespot geometry (T-09) & Tier-2 Projectile LoS
			// ================================================================
			a0 := grid
			invoke col.clip_clear

			// T-09a: 1x1 rock at (19,22) blocks ONLY NW diagonal for 2x2 NPC at (20,20)
			// Both West (19,20) and North (20,21) are clear; E/W priority MUST pick West (19,20)!
			a0 := grid
			a1 = 19
			a2 = 22
			a3 = 1
			a4 = 1
			a5 = 0
			invoke col.clip_add_solid_loc

			a0 := grid
			movi @a1, (20 << 16) | 20
			a2 = 2
			movi @a3, (18 << 16) | 24
			a4 := out_xy
			invoke pf.npc_dumb_step
			if r0 ~= 1 then
				r0 = 30
				goto .done
			end
			t0 = mem32[out_xy]
			movi @t1, (19 << 16) | 20
			if t0 ~= t1 then
				r0 = 31
				goto .done
			end

			// T-09b: Authentic 2x2 safespot behind 1x1 low fence (blocks_proj = false) at (20,22)
			// 2x2 NPC at (20,20), Player directly North at (20,24) -> NPC is safespotted (returns 0)!
			a0 := grid
			invoke col.clip_clear

			a0 := grid
			a1 = 20
			a2 = 22
			a3 = 1
			a4 = 1
			a5 = 0
			invoke col.clip_add_solid_loc

			a0 := grid
			movi @a1, (20 << 16) | 20
			a2 = 2
			movi @a3, (20 << 16) | 24
			a4 := out_xy
			invoke pf.npc_dumb_step
			if r0 ~= 0 then
				r0 = 32
				goto .done
			end

			// Tier-2 LoS over low fence (blocks_proj = false) MUST return true (1)
			a0 := grid
			a1 = 20
			a2 = 24
			a3 = 20
			a4 = 20
			invoke col.clip_has_los
			if r0 ~= 1 then
				r0 = 33
				goto .done
			end

			// Add river (CLIP_GROUND) at (20,23) -> LoS MUST STILL return true (1)
			a0 := grid
			a1 = 20
			a2 = 23
			movi @a3, types.CLIP_GROUND
			invoke col.clip_add_flag

			a0 := grid
			a1 = 20
			a2 = 24
			a3 = 20
			a4 = 20
			invoke col.clip_has_los
			if r0 ~= 1 then
				r0 = 34
				goto .done
			end

			// Add solid wall (blocks_proj = true) on South edge of (20,23) -> LoS MUST return false (0)
			a0 := grid
			a1 = 20
			a2 = 23
			a3 = col.DIR_SOUTH
			a4 = 1
			invoke col.clip_add_wall

			a0 := grid
			a1 = 20
			a2 = 24
			a3 = 20
			a4 = 20
			invoke col.clip_has_los
			if r0 ~= 0 then
				r0 = 35
				goto .done
			end

			// Solid pillar (blocks_proj = true) at (35,35) -> horizontal LoS (32,35)->(38,35) MUST return false (0)
			a0 := grid
			a1 = 35
			a2 = 35
			a3 = 1
			a4 = 1
			a5 = 1
			invoke col.clip_add_solid_loc

			a0 := grid
			a1 = 32
			a2 = 35
			a3 = 38
			a4 = 35
			invoke col.clip_has_los
			if r0 ~= 0 then
				r0 = 36
				goto .done
			end

			// ---- All tests passed: print banner ----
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
			// Free arena while preserving exit code in abi.s1
			grid := r0
			a0 := arena
			movi @a1, ARENA_BYTES
			invoke vm.free
			r0 := grid
			.done_nofree:
		end
		ret
	end

emit col.text
emit pf.text
emit vm.text
emit io.text

align host.PAGE_SIZE
text_end:
	emit host.footer
mem_end:
