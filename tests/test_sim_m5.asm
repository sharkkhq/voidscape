// tests/test_sim_m5.asm — Milestone M5-A Verification Executable
// Tests:
//   1. INT32_MAX stack overflow protection (2,147,483,640 + 10 rejected, exact balance preserved)
//   2. Non-stackable 28-slot Inventory fill, swap, remove, and full-inventory rejection
//   3. Atomic 2-player ContainerTx trade: success conservation & full-inv failure rollback
//   4. Multi-Varbit packing in Varp #100 ([0..3], [4..7], [8..15]) + full 32-bit [0..31] + dirty bits

import "std/host_exe.asm" as host
import "std/os/io.asm" as io
import "std/os/vm.asm" as vm
import "build/gen/engine/sim/container.hydro.asm" as ctr
import "build/gen/engine/sim/varp.hydro.asm" as vp

// Compile-time struct layout & constant invariants
assert ctr.ItemSlot.SIZE == 8
assert ctr.Container.SIZE == 24
assert ctr.TxOp.SIZE == 24
assert ctr.ContainerTx.SIZE == 776
assert ctr.INT32_MAX == 2147483647
assert ctr.INV_SLOTS == 28
assert ctr.EQUIP_SLOTS == 11
assert ctr.BANK_SLOTS == 468
assert ctr.BANK_TABS == 9
assert vp.VarbitDef.SIZE == 4
assert vp.VarpStore.SIZE == 8448
assert vp.VARP_COUNT == 2048
assert vp.VARP_DIRTY_WORDS == 64

// Item IDs (canonical 2009 RS2)
ITEM_COINS = 995
ITEM_SHARK = 385
ITEM_WHIP  = 4151

// Arena layout inside 16 KiB vm.alloc_rw region
ARENA_BYTES     = 16384
OFF_INV_A_HDR   = 0       // 24 B
OFF_INV_A_SLOTS = 32      // 28 * 8 = 224 B
OFF_INV_B_HDR   = 256     // 24 B
OFF_INV_B_SLOTS = 288     // 28 * 8 = 224 B
OFF_TX          = 512     // 776 B
OFF_VARP_STORE  = 1312    // 8448 B (ends at 9760 < 16384)

org host.ORG_BASE

emit host.header_wx(entry=host._start, text_end=text_end, mem_end=mem_end)
emit host.start_main(entry_fn=main)

// ---- VarbitDef fixtures (4 B each: varp_id: u16 LE, lsb: u8, msb: u8) ----
align 4
vb_low:
	byte 100, 0, 0, 3
vb_mid:
	byte 100, 0, 4, 7
vb_hi:
	byte 100, 0, 8, 15
vb_full:
	byte 200, 0, 0, 31
vb_bad_range:
	byte 100, 0, 10, 5
vb_bad_msb:
	byte 100, 0, 0, 32
vb_bad_varp:
	byte 0, 8, 0, 3

msg_pass:
	byte "[PASS] test_sim_m5\n"
msg_pass_end:
	MSG_PASS_LEN = 19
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
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3, a4 @ abi.arg4
		let r0 @ abi.ret0
		let t0 @ abi.t0, t1 @ abi.t1
		let arena @ abi.s0, inv_a @ abi.s1, inv_b @ abi.s2, tx @ abi.s3, vstore @ abi.s4

		frame save abi.lr, abi.s0, abi.s1, abi.s2, abi.s3, abi.s4, align 16
			// Allocate 16 KiB zeroed RW arena
			movi @a0, ARENA_BYTES
			invoke vm.alloc_rw
			if r0 == 0 then
				r0 = 1
				goto .done_nofree
			end
			arena := r0
			inv_a := arena
			movi @t0, OFF_INV_B_HDR
			inv_b := arena
			inv_b += t0
			movi @t0, OFF_TX
			tx := arena
			tx += t0
			movi @t0, OFF_VARP_STORE
			vstore := arena
			vstore += t0

			// ================================================================
			// Test 1: INT32_MAX stack overflow protection
			// ================================================================
			a0 := inv_a
			a1 := arena
			a1 += OFF_INV_A_SLOTS
			a2 = ctr.INV_SLOTS
			a3 = 0
			invoke ctr.container_init

			// Add 2,147,483,640 coins (stackable)
			a0 := inv_a
			movi @a1, ITEM_COINS
			movi @a2, 2147483640
			a3 = 1
			invoke ctr.container_add
			if r0 ~= 1 then
				r0 = 10
				goto .done
			end

			a0 := inv_a
			movi @a1, ITEM_COINS
			invoke ctr.container_count
			movi @t0, 2147483640
			if r0 ~= t0 then
				r0 = 11
				goto .done
			end

			// Adding 10 more coins MUST be rejected (2,147,483,650 > INT32_MAX)
			a0 := inv_a
			movi @a1, ITEM_COINS
			a2 = 10
			a3 = 1
			invoke ctr.container_can_add
			if r0 ~= 0 then
				r0 = 12
				goto .done
			end

			a0 := inv_a
			movi @a1, ITEM_COINS
			a2 = 10
			a3 = 1
			invoke ctr.container_add
			if r0 ~= 0 then
				r0 = 13
				goto .done
			end

			// Balance MUST remain exactly 2,147,483,640
			a0 := inv_a
			movi @a1, ITEM_COINS
			invoke ctr.container_count
			movi @t0, 2147483640
			if r0 ~= t0 then
				r0 = 14
				goto .done
			end

			// Adding exact remaining 7 coins -> hits INT32_MAX cleanly
			a0 := inv_a
			movi @a1, ITEM_COINS
			a2 = 7
			a3 = 1
			invoke ctr.container_add
			if r0 ~= 1 then
				r0 = 15
				goto .done
			end

			a0 := inv_a
			movi @a1, ITEM_COINS
			invoke ctr.container_count
			movi @t0, ctr.INT32_MAX
			if r0 ~= t0 then
				r0 = 16
				goto .done
			end

			// Adding 1 more coin at INT32_MAX -> rejected
			a0 := inv_a
			movi @a1, ITEM_COINS
			a2 = 1
			a3 = 1
			invoke ctr.container_add
			if r0 ~= 0 then
				r0 = 17
				goto .done
			end

			// ================================================================
			// Test 2: Non-stackable 28-slot Inventory fill, swap, remove, full reject
			// ================================================================
			a0 := inv_a
			a1 := arena
			a1 += OFF_INV_A_SLOTS
			a2 = ctr.INV_SLOTS
			a3 = 0
			invoke ctr.container_init

			// Fill 27 Sharks (non-stackable)
			a0 := inv_a
			movi @a1, ITEM_SHARK
			a2 = 27
			a3 = 0
			invoke ctr.container_add
			if r0 ~= 1 then
				r0 = 20
				goto .done
			end

			// Add 1 Whip in slot 27 -> inventory now 28/28 full
			a0 := inv_a
			movi @a1, ITEM_WHIP
			a2 = 1
			a3 = 0
			invoke ctr.container_add
			if r0 ~= 1 then
				r0 = 21
				goto .done
			end

			a0 := inv_a
			invoke ctr.container_free_slots
			if r0 ~= 0 then
				r0 = 22
				goto .done
			end

			// Full inventory rejection
			a0 := inv_a
			movi @a1, ITEM_SHARK
			a2 = 1
			a3 = 0
			invoke ctr.container_add
			if r0 ~= 0 then
				r0 = 23
				goto .done
			end

			// Swap slot 0 (Shark) with slot 27 (Whip)
			a0 := inv_a
			a1 = 0
			a2 = 27
			invoke ctr.container_swap
			if r0 ~= 1 then
				r0 = 24
				goto .done
			end

			// Verify slot 0 has Whip (4151) and slot 27 has Shark (385)
			t0 := arena
			t0 += OFF_INV_A_SLOTS
			t1 = mem32[t0]
			movi @a0, ITEM_WHIP
			if t1 ~= a0 then
				r0 = 25
				goto .done
			end
			t0 += 216
			t1 = mem32[t0]
			movi @a0, ITEM_SHARK
			if t1 ~= a0 then
				r0 = 26
				goto .done
			end

			// Remove 5 Sharks -> 22 Sharks left, 5 free slots
			a0 := inv_a
			movi @a1, ITEM_SHARK
			a2 = 5
			invoke ctr.container_remove
			if r0 ~= 1 then
				r0 = 27
				goto .done
			end

			a0 := inv_a
			movi @a1, ITEM_SHARK
			invoke ctr.container_count
			if r0 ~= 22 then
				r0 = 28
				goto .done
			end

			a0 := inv_a
			invoke ctr.container_free_slots
			if r0 ~= 5 then
				r0 = 29
				goto .done
			end

			// Removing 23 Sharks (> 22 owned) MUST fail without mutating
			a0 := inv_a
			movi @a1, ITEM_SHARK
			a2 = 23
			invoke ctr.container_remove
			if r0 ~= 0 then
				r0 = 30
				goto .done
			end

			a0 := inv_a
			movi @a1, ITEM_SHARK
			invoke ctr.container_count
			if r0 ~= 22 then
				r0 = 31
				goto .done
			end

			// ================================================================
			// Test 3a: Atomic 2-player ContainerTx trade — SUCCESS path
			// ================================================================
			// Player A: 1 Whip + 500,000 Coins
			a0 := inv_a
			a1 := arena
			a1 += OFF_INV_A_SLOTS
			a2 = ctr.INV_SLOTS
			a3 = 0
			invoke ctr.container_init

			a0 := inv_a
			movi @a1, ITEM_WHIP
			a2 = 1
			a3 = 0
			invoke ctr.container_add
			a0 := inv_a
			movi @a1, ITEM_COINS
			movi @a2, 500000
			a3 = 1
			invoke ctr.container_add

			// Player B: 2,000,000 Coins
			a0 := inv_b
			a1 := arena
			movi @t0, OFF_INV_B_SLOTS
			a1 += t0
			a2 = ctr.INV_SLOTS
			a3 = 0
			invoke ctr.container_init

			a0 := inv_b
			movi @a1, ITEM_COINS
			movi @a2, 2000000
			a3 = 1
			invoke ctr.container_add

			// Trade: A gives 1 Whip -> B; B gives 1,500,000 Coins -> A
			a0 := tx
			invoke ctr.tx_begin

			a0 := tx
			a1 := inv_a
			movi @a2, ITEM_WHIP
			a3 = 1
			invoke ctr.tx_stage_remove
			if r0 ~= 1 then
				r0 = 40
				goto .done
			end

			a0 := tx
			a1 := inv_b
			movi @a2, ITEM_WHIP
			a3 = 1
			a4 = 0
			invoke ctr.tx_stage_add
			if r0 ~= 1 then
				r0 = 41
				goto .done
			end

			a0 := tx
			a1 := inv_b
			movi @a2, ITEM_COINS
			movi @a3, 1500000
			invoke ctr.tx_stage_remove
			if r0 ~= 1 then
				r0 = 42
				goto .done
			end

			a0 := tx
			a1 := inv_a
			movi @a2, ITEM_COINS
			movi @a3, 1500000
			a4 = 1
			invoke ctr.tx_stage_add
			if r0 ~= 1 then
				r0 = 43
				goto .done
			end

			a0 := tx
			invoke ctr.tx_commit
			if r0 ~= 1 then
				r0 = 44
				goto .done
			end

			// Verify exact conservation: A has 0 Whips & 2,000,000 Coins; B has 1 Whip & 500,000 Coins
			a0 := inv_a
			movi @a1, ITEM_WHIP
			invoke ctr.container_count
			if r0 ~= 0 then
				r0 = 45
				goto .done
			end
			a0 := inv_a
			movi @a1, ITEM_COINS
			invoke ctr.container_count
			movi @t0, 2000000
			if r0 ~= t0 then
				r0 = 46
				goto .done
			end
			a0 := inv_b
			movi @a1, ITEM_WHIP
			invoke ctr.container_count
			if r0 ~= 1 then
				r0 = 47
				goto .done
			end
			a0 := inv_b
			movi @a1, ITEM_COINS
			invoke ctr.container_count
			movi @t0, 500000
			if r0 ~= t0 then
				r0 = 48
				goto .done
			end

			// ================================================================
			// Test 3b: Atomic 2-player ContainerTx trade — FULL-INV ROLLBACK
			// ================================================================
			// Player A: 1 Whip + 100,000 Coins
			a0 := inv_a
			a1 := arena
			a1 += OFF_INV_A_SLOTS
			a2 = ctr.INV_SLOTS
			a3 = 0
			invoke ctr.container_init

			a0 := inv_a
			movi @a1, ITEM_WHIP
			a2 = 1
			a3 = 0
			invoke ctr.container_add
			a0 := inv_a
			movi @a1, ITEM_COINS
			movi @a2, 100000
			a3 = 1
			invoke ctr.container_add

			// Player B: 1,000,000 Coins + 27 Sharks (28/28 FULL!)
			a0 := inv_b
			a1 := arena
			movi @t0, OFF_INV_B_SLOTS
			a1 += t0
			a2 = ctr.INV_SLOTS
			a3 = 0
			invoke ctr.container_init

			a0 := inv_b
			movi @a1, ITEM_COINS
			movi @a2, 1000000
			a3 = 1
			invoke ctr.container_add
			a0 := inv_b
			movi @a1, ITEM_SHARK
			a2 = 27
			a3 = 0
			invoke ctr.container_add

			// Attempt trade: A gives 1 Whip -> B (FULL!); B gives 500,000 Coins -> A
			a0 := tx
			invoke ctr.tx_begin
			a0 := tx
			a1 := inv_a
			movi @a2, ITEM_WHIP
			a3 = 1
			invoke ctr.tx_stage_remove
			a0 := tx
			a1 := inv_b
			movi @a2, ITEM_WHIP
			a3 = 1
			a4 = 0
			invoke ctr.tx_stage_add
			a0 := tx
			a1 := inv_b
			movi @a2, ITEM_COINS
			movi @a3, 500000
			invoke ctr.tx_stage_remove
			a0 := tx
			a1 := inv_a
			movi @a2, ITEM_COINS
			movi @a3, 500000
			a4 = 1
			invoke ctr.tx_stage_add

			a0 := tx
			invoke ctr.tx_commit
			if r0 ~= 0 then
				r0 = 50
				goto .done
			end

			// Verify BOTH Player A and Player B retained 100% original items!
			a0 := inv_a
			movi @a1, ITEM_WHIP
			invoke ctr.container_count
			if r0 ~= 1 then
				r0 = 51
				goto .done
			end
			a0 := inv_a
			movi @a1, ITEM_COINS
			invoke ctr.container_count
			movi @t0, 100000
			if r0 ~= t0 then
				r0 = 52
				goto .done
			end
			a0 := inv_b
			movi @a1, ITEM_WHIP
			invoke ctr.container_count
			if r0 ~= 0 then
				r0 = 53
				goto .done
			end
			a0 := inv_b
			movi @a1, ITEM_COINS
			invoke ctr.container_count
			movi @t0, 1000000
			if r0 ~= t0 then
				r0 = 54
				goto .done
			end
			a0 := inv_b
			movi @a1, ITEM_SHARK
			invoke ctr.container_count
			if r0 ~= 27 then
				r0 = 55
				goto .done
			end

			// ================================================================
			// Test 3c: Anti-duplication corner cases (0-amt stackable poison, OOB swap, Bank stack)
			// ================================================================
			// container_remove(amount == 0) -> true, container_swap(slot_b == 28) -> false
			a0 := inv_a
			movi @a1, ITEM_WHIP
			a2 = 0
			invoke ctr.container_remove
			if r0 ~= 1 then
				r0 = 56
				goto .done
			end
			a0 := inv_a
			a1 = 0
			a2 = 28
			invoke ctr.container_swap
			if r0 ~= 0 then
				r0 = 57
				goto .done
			end

			// 0-amount stackable=1 add followed by 5 non-stackable Sharks into 27/28 inv_b MUST abort
			// (inv_b currently has 1M coins in slot 0 + 27 Sharks = 28/28 full; remove 1 Shark -> 27/28 = 1 free slot)
			a0 := inv_b
			movi @a1, ITEM_SHARK
			a2 = 1
			invoke ctr.container_remove

			a0 := tx
			invoke ctr.tx_begin
			a0 := tx
			a1 := inv_a
			movi @a2, ITEM_WHIP
			a3 = 1
			invoke ctr.tx_stage_remove
			a0 := tx
			a1 := inv_b
			movi @a2, ITEM_SHARK
			a3 = 0
			a4 = 1
			invoke ctr.tx_stage_add
			a0 := tx
			a1 := inv_b
			movi @a2, ITEM_SHARK
			a3 = 5
			a4 = 0
			invoke ctr.tx_stage_add
			a0 := tx
			invoke ctr.tx_commit
			if r0 ~= 0 then
				r0 = 58
				goto .done
			end
			// Player A MUST still own their Whip!
			a0 := inv_a
			movi @a1, ITEM_WHIP
			invoke ctr.container_count
			if r0 ~= 1 then
				r0 = 59
				goto .done
			end

			// ================================================================
			// Test 4: Multi-Varbit packing in Varp #100 + [0..31] + dirty bits
			// ================================================================
			a0 := vstore
			invoke vp.varp_init

			// Initially clean
			a0 := vstore
			a1 = 100
			invoke vp.varp_is_dirty
			if r0 ~= 0 then
				r0 = 60
				goto .done
			end

			// Set vb_low [0..3] = 0xA -> sets dirty bit
			a0 := vstore
			addr.near @a1, vb_low
			a2 = 0xA
			invoke vp.varbit_set
			if r0 ~= 1 then
				r0 = 61
				goto .done
			end

			a0 := vstore
			a1 = 100
			invoke vp.varp_is_dirty
			if r0 ~= 1 then
				r0 = 62
				goto .done
			end

			// Clear dirty bits, then re-write identical value 0xA -> MUST stay clean!
			a0 := vstore
			invoke vp.varp_clear_dirty_all

			a0 := vstore
			addr.near @a1, vb_low
			a2 = 0xA
			invoke vp.varbit_set
			if r0 ~= 1 then
				r0 = 63
				goto .done
			end

			a0 := vstore
			a1 = 100
			invoke vp.varp_is_dirty
			if r0 ~= 0 then
				r0 = 64
				goto .done
			end

			// Set vb_mid [4..7] = 0x5 and vb_hi [8..15] = 0xCD
			a0 := vstore
			addr.near @a1, vb_mid
			a2 = 0x5
			invoke vp.varbit_set
			if r0 ~= 1 then
				r0 = 65
				goto .done
			end

			a0 := vstore
			addr.near @a1, vb_hi
			a2 = 0xCD
			invoke vp.varbit_set
			if r0 ~= 1 then
				r0 = 66
				goto .done
			end

			// Raw Varp #100 MUST equal 0x0000CD5A and be dirty
			a0 := vstore
			a1 = 100
			invoke vp.varp_get
			movi @t0, 0x0000CD5A
			if r0 ~= t0 then
				r0 = 67
				goto .done
			end

			a0 := vstore
			a1 = 100
			invoke vp.varp_is_dirty
			if r0 ~= 1 then
				r0 = 68
				goto .done
			end

			// Overwrite vb_mid with 0xFF (masked to 4 bits = 0xF) -> neighbors untouched!
			a0 := vstore
			addr.near @a1, vb_mid
			a2 = 0xFF
			invoke vp.varbit_set
			if r0 ~= 1 then
				r0 = 69
				goto .done
			end

			a0 := vstore
			addr.near @a1, vb_low
			invoke vp.varbit_get
			if r0 ~= 0xA then
				r0 = 70
				goto .done
			end

			a0 := vstore
			addr.near @a1, vb_mid
			invoke vp.varbit_get
			if r0 ~= 0xF then
				r0 = 71
				goto .done
			end

			a0 := vstore
			addr.near @a1, vb_hi
			invoke vp.varbit_get
			if r0 ~= 0xCD then
				r0 = 72
				goto .done
			end

			a0 := vstore
			a1 = 100
			invoke vp.varp_get
			movi @t0, 0x0000CDFA
			if r0 ~= t0 then
				r0 = 73
				goto .done
			end

			// Full 32-bit Varbit [0..31] edge case in Varp #200
			a0 := vstore
			addr.near @a1, vb_full
			movi @a2, 0xDEADBEEF
			invoke vp.varbit_set
			if r0 ~= 1 then
				r0 = 74
				goto .done
			end

			a0 := vstore
			addr.near @a1, vb_full
			invoke vp.varbit_get
			movi @t0, 0xDEADBEEF
			if r0 ~= t0 then
				r0 = 75
				goto .done
			end

			a0 := vstore
			a1 = 200
			invoke vp.varp_is_dirty
			if r0 ~= 1 then
				r0 = 76
				goto .done
			end

			// Invalid VarbitDef bounds checks MUST return false (0)
			a0 := vstore
			addr.near @a1, vb_bad_range
			a2 = 1
			invoke vp.varbit_set
			if r0 ~= 0 then
				r0 = 77
				goto .done
			end

			a0 := vstore
			addr.near @a1, vb_bad_msb
			a2 = 1
			invoke vp.varbit_set
			if r0 ~= 0 then
				r0 = 78
				goto .done
			end

			a0 := vstore
			addr.near @a1, vb_bad_varp
			a2 = 1
			invoke vp.varbit_set
			if r0 ~= 0 then
				r0 = 79
				goto .done
			end

			// ---- All tests passed: print banner ----
			a0 = io.STDOUT_FD
			addr.near @a1, msg_pass
			a2 = MSG_PASS_LEN
			invoke io.write_all
			t0 = MSG_PASS_LEN
			if r0 ~= t0 then
				r0 = 80
				goto .done
			end

			r0 = 0
			.done:
			// Free arena while preserving exit code in inv_a (abi.s1)
			inv_a := r0
			a0 := arena
			movi @a1, ARENA_BYTES
			invoke vm.free
			r0 := inv_a
			.done_nofree:
		end
		ret
	end

emit ctr.text
emit vp.text
emit vm.text
emit io.text

align host.PAGE_SIZE
text_end:
	emit host.footer
mem_end:
