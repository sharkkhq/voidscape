// tests/test_input_m4.asm — Milestone M4-A Verification Executable
// Verifies Authentic 2009 RS2 Input Router (client/input.hydro):
//   1. Context menu priority & higher-level Attack demotion below Walk here
//   2. Viewport clamping at 640x480 & 3440x1440 (plus hit-testing)
//   3. Rotated minimap click-to-walk unprojection at yaw = 0, 90, 180, 270 deg
//   4. 4px inventory drag deadzone + drag_abort reset
//   5. Canonical 2009 F1-F5 & Esc hotkey tab switches

import "std/host_exe.asm" as host
import "std/os/io.asm" as io
import "std/os/vm.asm" as vm
import "build/gen/client/input.hydro.asm" as inp

// Compile-time struct layout invariants
assert inp.ContextMenuEntry.SIZE == 16
assert inp.DragState.SIZE == 28
assert inp.InputRouter.SIZE == 324

// Arena layout inside 4 KiB vm.alloc_rw region
ARENA_BYTES = 4096
OFF_ROUTER  = 0     // 324 B
OFF_ENTRY   = 384   // 16 B scratch ContextMenuEntry

// IEEE-754 f32 bit patterns for minimap unprojection tests
F32_ZERO       = 0x00000000 //  0.0
F32_NEG16      = 0xC1800000 // -16.0 px (4 tiles UP at 4 px/tile)
F32_4P0        = 0x40800000 //  4.0 px/tile
F32_YAW_0      = 0x00000000 //  0 deg   (0.0 rad)
F32_YAW_90     = 0x3FC90FDB //  90 deg  (pi/2 rad)
F32_YAW_180    = 0x40490FDB //  180 deg (pi rad)
F32_YAW_270    = 0x4096CBE4 //  270 deg (3*pi/2 rad)
F32_NAN        = 0x7FC00000 //  quiet NaN
F32_INF        = 0x7F800000 //  +Inf
F32_HUGE       = 0x70000000 //  huge finite f32 (> 1e29)

PLAYER_TX = 3222
PLAYER_TY = 3218

org host.ORG_BASE

emit host.header_wx(entry=host._start, text_end=text_end, mem_end=mem_end)
emit host.start_main(entry_fn=main)

msg_pass:
	byte "[PASS] test_input_m4\n"
msg_pass_end:
	MSG_PASS_LEN = 21
	assert (msg_pass_end - msg_pass) == MSG_PASS_LEN

// Helper: push_entry(router: *InputRouter, scratch: *ContextMenuEntry, act: u16, prio: u16) -> ok: u64
contract push_entry
	inputs    abi.arg0, abi.arg1, abi.arg2, abi.arg3
	outputs   abi.ret0
	clobbers  abi.volatile, abi.lr, flags
	stack_max 64
	stack_net 0
end

align 16
push_entry:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3
		let t0 @ abi.t0

		frame save abi.lr, align 16
			mem16[a1 + inp.ContextMenuEntry.action_code] = a2
			mem16[a1 + inp.ContextMenuEntry.priority] = a3
			t0 = 0
			mem8[a1 + inp.ContextMenuEntry.target_kind] = t0
			mem8[a1 + inp.ContextMenuEntry.target_sub] = t0
			mem16[a1 + inp.ContextMenuEntry._pad] = t0
			mem32[a1 + inp.ContextMenuEntry.target_id] = t0:32
			mem32[a1 + inp.ContextMenuEntry.label_id] = t0:32
			invoke inp.ctx_menu_push
		end
		ret
	end

contract main
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0
	clobbers  abi.volatile, abi.lr, flags
	stack_max 128
	stack_net 0
end

align 16
main:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3, a4 @ abi.arg4, a5 @ abi.arg5
		let r0 @ abi.ret0, r1 @ abi.ret1
		let t0 @ abi.t0, t1 @ abi.t1
		let arena @ abi.s0, router @ abi.s1, entry @ abi.s2, mx @ abi.s3, my @ abi.s4

		frame save abi.lr, abi.s0, abi.s1, abi.s2, abi.s3, abi.s4, align 16
			movi @a0, ARENA_BYTES
			invoke vm.alloc_rw
			if r0 == 0 then
				r0 = 1
				goto .done_nofree
			end
			arena := r0
			router := arena
			movi @t0, OFF_ENTRY
			entry := arena
			entry += t0

			a0 := router
			invoke inp.input_init

			// ================================================================
			// Test 1A: Context Menu Priority — Goblin (lvl 2) vs Player (lvl 50)
			// Attack (prio 30) MUST sort ABOVE Walk here (prio 50)
			// ================================================================
			a0 := router
			a1 := entry
			a2 = inp.ACT_CANCEL
			a3 = inp.PRIO_CANCEL
			invoke push_entry
			if r0 ~= 1 then
				r0 = 10
				goto .done
			end

			a0 := router
			a1 := entry
			a2 = inp.ACT_EXAMINE
			a3 = inp.PRIO_EXAMINE
			invoke push_entry

			a0 := router
			a1 := entry
			a2 = inp.ACT_WALK_HERE
			a3 = inp.PRIO_WALK_HERE
			invoke push_entry

			// Add Attack for Goblin (npc_id=1001, npc_combat=2, player_combat=50)
			a0 := router
			a1 = 1001
			a2 = 2
			a3 = 50
			invoke inp.ctx_menu_add_attack
			if r0 ~= 1 then
				r0 = 11
				goto .done
			end

			// Sort & open at (320, 240) in 640x480
			a0 := router
			a1 = 320
			a2 = 240
			a3 = 640
			a4 = 480
			invoke inp.ctx_menu_sort_and_open

			// Verify count == 4 and menu_open == 1
			t0:32 = mem32[router + inp.InputRouter.menu_count]
			if t0 ~= 4 then
				r0 = 12
				goto .done
			end
			t0 = mem8[router + inp.InputRouter.menu_open]
			if t0 ~= 1 then
				r0 = 13
				goto .done
			end

			// Verify sorted order: [0]=ATTACK, [1]=WALK_HERE, [2]=EXAMINE, [3]=CANCEL
			t0 = mem16[router + inp.InputRouter.menu + 0 * 16 + inp.ContextMenuEntry.action_code]
			if t0 ~= inp.ACT_ATTACK then
				r0 = 14
				goto .done
			end
			t0 = mem16[router + inp.InputRouter.menu + 1 * 16 + inp.ContextMenuEntry.action_code]
			if t0 ~= inp.ACT_WALK_HERE then
				r0 = 15
				goto .done
			end
			t0 = mem16[router + inp.InputRouter.menu + 2 * 16 + inp.ContextMenuEntry.action_code]
			if t0 ~= inp.ACT_EXAMINE then
				r0 = 16
				goto .done
			end
			t0 = mem16[router + inp.InputRouter.menu + 3 * 16 + inp.ContextMenuEntry.action_code]
			if t0 ~= inp.ACT_CANCEL then
				r0 = 17
				goto .done
			end

			// Verify ctx_menu_hit_row inside row 0, row 3, and outside
			mx:32 = mem32[router + inp.InputRouter.menu_x]
			my:32 = mem32[router + inp.InputRouter.menu_y]
			a0 := router
			a1 := mx
			a1 += 10
			a2 := my
			a2 += inp.CTX_MENU_HDR_H + 5
			invoke inp.ctx_menu_hit_row
			if r0 ~= 0 then
				r0 = 18
				goto .done
			end

			a0 := router
			a1 := mx
			a1 += 10
			a2 := my
			a2 += inp.CTX_MENU_HDR_H + 3 * inp.CTX_MENU_ROW_H + 5
			invoke inp.ctx_menu_hit_row
			if r0 ~= 3 then
				r0 = 19
				goto .done
			end

			// Outside left edge -> -1
			a0 := router
			a1 := mx
			a1 -= 1
			a2 := my
			a2 += inp.CTX_MENU_HDR_H + 5
			invoke inp.ctx_menu_hit_row
			t0 = -1
			if r0:32 ~= t0:32 then
				r0 = 20
				goto .done
			end

			// Extreme negative py -> -1 (no i32 underflow)
			a0 := router
			a1 := mx
			a1 += 10
			movi @a2, 0x80000005
			invoke inp.ctx_menu_hit_row
			t0 = -1
			if r0:32 ~= t0:32 then
				r0 = 20
				goto .done
			end

			// Closed menu -> ctx_menu_hit_row MUST return -1
			t0 = 0
			mem8[router + inp.InputRouter.menu_open] = t0
			a0 := router
			a1 := mx
			a1 += 10
			a2 := my
			a2 += inp.CTX_MENU_HDR_H + 5
			invoke inp.ctx_menu_hit_row
			t0 = -1
			if r0:32 ~= t0:32 then
				r0 = 20
				goto .done
			end

			// ================================================================
			// Test 1B: High-level NPC (lvl 126) vs Player (lvl 50)
			// Attack (prio 60) MUST be demoted BELOW Walk here (50) & ABOVE Examine (70) / Cancel (80)
			// ================================================================
			a0 := router
			invoke inp.ctx_menu_clear

			a0 := router
			a1 := entry
			a2 = inp.ACT_CANCEL
			a3 = inp.PRIO_CANCEL
			invoke push_entry

			a0 := router
			a1 := entry
			a2 = inp.ACT_EXAMINE
			a3 = inp.PRIO_EXAMINE
			invoke push_entry

			a0 := router
			a1 := entry
			a2 = inp.ACT_WALK_HERE
			a3 = inp.PRIO_WALK_HERE
			invoke push_entry

			// Add Attack for High-level NPC (npc_id=2002, npc_combat=126, player_combat=50)
			a0 := router
			a1 = 2002
			a2 = 126
			a3 = 50
			invoke inp.ctx_menu_add_attack

			a0 := router
			a1 = 320
			a2 = 240
			a3 = 640
			a4 = 480
			invoke inp.ctx_menu_sort_and_open

			// Verify sorted order: [0]=WALK_HERE, [1]=ATTACK, [2]=EXAMINE, [3]=CANCEL
			t0 = mem16[router + inp.InputRouter.menu + 0 * 16 + inp.ContextMenuEntry.action_code]
			if t0 ~= inp.ACT_WALK_HERE then
				r0 = 21
				goto .done
			end
			t0 = mem16[router + inp.InputRouter.menu + 1 * 16 + inp.ContextMenuEntry.action_code]
			if t0 ~= inp.ACT_ATTACK then
				r0 = 22
				goto .done
			end
			t0 = mem16[router + inp.InputRouter.menu + 2 * 16 + inp.ContextMenuEntry.action_code]
			if t0 ~= inp.ACT_EXAMINE then
				r0 = 23
				goto .done
			end
			t0 = mem16[router + inp.InputRouter.menu + 3 * 16 + inp.ContextMenuEntry.action_code]
			if t0 ~= inp.ACT_CANCEL then
				r0 = 24
				goto .done
			end

			// ================================================================
			// Test 2: Viewport Clamping at 640x480 and 3440x1440
			// ================================================================
			// 2A: Click (638, 478) in 640x480
			a0 := router
			a1 = 638
			a2 = 478
			a3 = 640
			a4 = 480
			invoke inp.ctx_menu_sort_and_open

			mx:32 = mem32[router + inp.InputRouter.menu_x]
			my:32 = mem32[router + inp.InputRouter.menu_y]
			t0:32 = mem32[router + inp.InputRouter.menu_w]
			t1:32 = mem32[router + inp.InputRouter.menu_h]
			if mx:32 <s 0 then
				r0 = 30
				goto .done
			end
			if my:32 <s 0 then
				r0 = 31
				goto .done
			end
			mx:32 += t0:32
			if mx:32 >s 640 then
				r0 = 32
				goto .done
			end
			my:32 += t1:32
			if my:32 >s 480 then
				r0 = 33
				goto .done
			end

			// 2B: Click (3439, 1439) in 3440x1440
			a0 := router
			movi @a1, 3439
			movi @a2, 1439
			movi @a3, 3440
			movi @a4, 1440
			invoke inp.ctx_menu_sort_and_open

			mx:32 = mem32[router + inp.InputRouter.menu_x]
			my:32 = mem32[router + inp.InputRouter.menu_y]
			t0:32 = mem32[router + inp.InputRouter.menu_w]
			t1:32 = mem32[router + inp.InputRouter.menu_h]
			if mx:32 <s 0 then
				r0 = 34
				goto .done
			end
			if my:32 <s 0 then
				r0 = 35
				goto .done
			end
			mx:32 += t0:32
			movi @a0, 3440
			if mx:32 >s a0:32 then
				r0 = 36
				goto .done
			end
			my:32 += t1:32
			movi @a0, 1440
			if my:32 >s a0:32 then
				r0 = 37
				goto .done
			end

			// ================================================================
			// Test 3: Rotated Minimap Click-to-Walk (yaw = 0, 90, 180, 270 deg)
			// Click 4 tiles UP on minimap (dx=0.0, dy=-16.0, px_per_tile=4.0)
			// ================================================================
			// 3A: yaw = 0 deg -> (px, py + 4) = (3222, 3222)
			a0 = F32_ZERO
			movi @a1, F32_NEG16
			movi @a2, F32_4P0
			a3 = F32_YAW_0
			movi @a4, PLAYER_TX
			movi @a5, PLAYER_TY
			invoke inp.minimap_click_to_tile
			movi @t0, PLAYER_TX
			movi @t1, PLAYER_TY + 4
			if r0:32 ~= t0:32 then
				r0 = 40
				goto .done
			end
			if r1:32 ~= t1:32 then
				r0 = 41
				goto .done
			end

			// 3B: yaw = 90 deg CW -> (px + 4, py) = (3226, 3218)
			a0 = F32_ZERO
			movi @a1, F32_NEG16
			movi @a2, F32_4P0
			movi @a3, F32_YAW_90
			movi @a4, PLAYER_TX
			movi @a5, PLAYER_TY
			invoke inp.minimap_click_to_tile
			movi @t0, PLAYER_TX + 4
			movi @t1, PLAYER_TY
			if r0:32 ~= t0:32 then
				r0 = 42
				goto .done
			end
			if r1:32 ~= t1:32 then
				r0 = 43
				goto .done
			end

			// 3C: yaw = 180 deg -> (px, py - 4) = (3222, 3214)
			a0 = F32_ZERO
			movi @a1, F32_NEG16
			movi @a2, F32_4P0
			movi @a3, F32_YAW_180
			movi @a4, PLAYER_TX
			movi @a5, PLAYER_TY
			invoke inp.minimap_click_to_tile
			movi @t0, PLAYER_TX
			movi @t1, PLAYER_TY - 4
			if r0:32 ~= t0:32 then
				r0 = 44
				goto .done
			end
			if r1:32 ~= t1:32 then
				r0 = 45
				goto .done
			end

			// 3D: yaw = 270 deg -> (px - 4, py) = (3218, 3218)
			a0 = F32_ZERO
			movi @a1, F32_NEG16
			movi @a2, F32_4P0
			movi @a3, F32_YAW_270
			movi @a4, PLAYER_TX
			movi @a5, PLAYER_TY
			invoke inp.minimap_click_to_tile
			movi @t0, PLAYER_TX - 4
			movi @t1, PLAYER_TY
			if r0:32 ~= t0:32 then
				r0 = 46
				goto .done
			end
			if r1:32 ~= t1:32 then
				r0 = 47
				goto .done
			end

			// 3E: NaN / +Inf cam_yaw_rad and huge click_dx_px -> safely return (PLAYER_TX, PLAYER_TY)
			a0 = F32_ZERO
			movi @a1, F32_NEG16
			movi @a2, F32_4P0
			movi @a3, F32_NAN
			movi @a4, PLAYER_TX
			movi @a5, PLAYER_TY
			invoke inp.minimap_click_to_tile
			movi @t0, PLAYER_TX
			movi @t1, PLAYER_TY
			if r0:32 ~= t0:32 then
				r0 = 48
				goto .done
			end
			if r1:32 ~= t1:32 then
				r0 = 48
				goto .done
			end

			a0 = F32_ZERO
			movi @a1, F32_NEG16
			movi @a2, F32_4P0
			movi @a3, F32_INF
			movi @a4, PLAYER_TX
			movi @a5, PLAYER_TY
			invoke inp.minimap_click_to_tile
			movi @t0, PLAYER_TX
			movi @t1, PLAYER_TY
			if r0:32 ~= t0:32 then
				r0 = 49
				goto .done
			end
			if r1:32 ~= t1:32 then
				r0 = 49
				goto .done
			end

			movi @a0, F32_HUGE
			movi @a1, F32_NEG16
			movi @a2, F32_4P0
			a3 = F32_YAW_0
			movi @a4, PLAYER_TX
			movi @a5, PLAYER_TY
			invoke inp.minimap_click_to_tile
			movi @t0, PLAYER_TX
			movi @t1, PLAYER_TY
			if r0:32 ~= t0:32 then
				r0 = 49
				goto .done
			end
			if r1:32 ~= t1:32 then
				r0 = 49
				goto .done
			end

			// ================================================================
			// Test 4: 4px Drag Deadzone + drag_abort
			// ================================================================
			a0 := router
			a1 = 1          // Inventory container
			a2 = 5          // Slot 5
			movi @a3, 4151  // Abyssal whip
			a4 = 100
			a5 = 200
			invoke inp.drag_begin

			// Move by (3, 0) -> MUST NOT start drag (3^2 < 4^2)
			a0 := router
			a1 = 103
			a2 = 200
			invoke inp.drag_update
			if r0 ~= 0 then
				r0 = 50
				goto .done
			end
			t0 = mem8[router + inp.InputRouter.drag + inp.DragState.started]
			if t0 ~= 0 then
				r0 = 51
				goto .done
			end

			// Move by (4, 0) -> MUST start drag (4^2 >= 4^2)
			a0 := router
			a1 = 104
			a2 = 200
			invoke inp.drag_update
			if r0 ~= 1 then
				r0 = 52
				goto .done
			end
			t0 = mem8[router + inp.InputRouter.drag + inp.DragState.started]
			if t0 ~= 1 then
				r0 = 53
				goto .done
			end

			// Abort drag -> active == 0, started == 0, item_id == 0
			a0 := router
			invoke inp.drag_abort
			t0 = mem8[router + inp.InputRouter.drag + inp.DragState.active]
			if t0 ~= 0 then
				r0 = 54
				goto .done
			end
			t0 = mem8[router + inp.InputRouter.drag + inp.DragState.started]
			if t0 ~= 0 then
				r0 = 55
				goto .done
			end
			t0:32 = mem32[router + inp.InputRouter.drag + inp.DragState.item_id]
			if t0 ~= 0 then
				r0 = 56
				goto .done
			end

			// ================================================================
			// Test 5: F1-F5 & Esc Hotkey Tab Switches
			// ================================================================
			a0 := router
			a1 = inp.KEY_F1
			invoke inp.input_handle_hotkey
			if r0 ~= 1 then
				r0 = 60
				goto .done
			end
			t0 = mem8[router + inp.InputRouter.active_tab]
			if t0 ~= inp.TAB_COMBAT then
				r0 = 61
				goto .done
			end

			a0 := router
			a1 = inp.KEY_F2
			invoke inp.input_handle_hotkey
			t0 = mem8[router + inp.InputRouter.active_tab]
			if t0 ~= inp.TAB_INVENTORY then
				r0 = 62
				goto .done
			end

			a0 := router
			a1 = inp.KEY_F3
			invoke inp.input_handle_hotkey
			t0 = mem8[router + inp.InputRouter.active_tab]
			if t0 ~= inp.TAB_PRAYER then
				r0 = 63
				goto .done
			end

			a0 := router
			a1 = inp.KEY_F4
			invoke inp.input_handle_hotkey
			t0 = mem8[router + inp.InputRouter.active_tab]
			if t0 ~= inp.TAB_MAGIC then
				r0 = 64
				goto .done
			end

			a0 := router
			a1 = inp.KEY_F5
			invoke inp.input_handle_hotkey
			t0 = mem8[router + inp.InputRouter.active_tab]
			if t0 ~= inp.TAB_EQUIPMENT then
				r0 = 65
				goto .done
			end

			// Esc first closes open context menu (from Test 2), then second Esc switches to Inventory
			a0 := router
			a1 = inp.KEY_ESC
			invoke inp.input_handle_hotkey
			t0 = mem8[router + inp.InputRouter.menu_open]
			if t0 ~= 0 then
				r0 = 66
				goto .done
			end

			a0 := router
			a1 = inp.KEY_ESC
			invoke inp.input_handle_hotkey
			t0 = mem8[router + inp.InputRouter.active_tab]
			if t0 ~= inp.TAB_INVENTORY then
				r0 = 67
				goto .done
			end

			// Unknown key -> returns 0
			a0 := router
			a1 = 999
			invoke inp.input_handle_hotkey
			if r0 ~= 0 then
				r0 = 68
				goto .done
			end

			// ---- All tests passed: print banner ----
			a0 = io.STDOUT_FD
			addr.near @a1, msg_pass
			a2 = MSG_PASS_LEN
			invoke io.write_all
			t0 = MSG_PASS_LEN
			if r0 ~= t0 then
				r0 = 70
				goto .done
			end

			r0 = 0
			.done:
			// Free arena while preserving exit code in router (abi.s1)
			router := r0
			a0 := arena
			movi @a1, ARENA_BYTES
			invoke vm.free
			r0 := router
			.done_nofree:
		end
		ret
	end

emit inp.text
emit vm.text
emit io.text

align host.PAGE_SIZE
text_end:
	emit host.footer
mem_end:
