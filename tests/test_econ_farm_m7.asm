// tests/test_econ_farm_m7.asm — Milestone M7-A Verification Executable
// Proves bit-exact December 2009 Grand Exchange, QP Trade Limit & Farming Engine:
//   - T-06: GE +/-5% guide price band (reject 94 & 106 on guide 100, accept 95..105),
//           price-time order matching at resting maker's price + buyer surplus refund,
//           partial -> completed transitions, 4h buy limit remaining,
//           and 2009 QP Trade Limit (0/10/75/270 QP F2P & P2P).
//   - T-07: RS2 Global Farming 20-min Herb growth clock windows,
//           Compost 0.5x & Supercompost 0.2x disease scaling + protected 0 disease,
//           GROWING -> DISEASED -> cure -> GROWING -> READY, DISEASED -> DEAD,
//           Magic Secateurs +10% save boost, and minimum harvest lives (3/4/5).

import "std/host_exe.asm" as host
import "std/os/io.asm" as io
import "std/os/vm.asm" as vm
import "build/gen/engine/econ/ge.hydro.asm" as ge
import "build/gen/engine/sim/farming.hydro.asm" as farm

// Compile-time struct & constant invariants
assert ge.GeOffer.SIZE == 48
assert ge.GeBook.SIZE == 3080
assert ge.GE_EMPTY == 0
assert ge.GE_ACTIVE == 1
assert ge.GE_PARTIAL == 2
assert ge.GE_COMPLETED == 3
assert ge.GE_ABORTED == 4
assert ge.GE_MAX_OFFERS == 64
assert ge.GE_BUY_WINDOW_TICKS == 24000

assert farm.FarmPatch.SIZE == 16
assert farm.PATCH_EMPTY == 0
assert farm.PATCH_GROWING == 1
assert farm.PATCH_DISEASED == 2
assert farm.PATCH_DEAD == 3
assert farm.PATCH_READY == 4
assert farm.COMPOST_NONE == 0
assert farm.COMPOST_NORMAL == 1
assert farm.COMPOST_SUPER == 2

// Arena layout inside 4 KiB vm.alloc_rw region
ARENA_BYTES = 4096
OFF_BOOK    = 0     // 3080 B (aligned 8)
OFF_OFFER   = 3136  // 48 B   (aligned 64)
OFF_PATCH   = 3200  // 16 B   (aligned 64)

// Offsets of slots 0, 1, 2 inside GeBook (offers starts at +8, stride 48)
SLOT0_OFF   = 8
SLOT1_OFF   = 56
SLOT2_OFF   = 104

org host.ORG_BASE

emit host.header_wx(entry=host._start, text_end=text_end, mem_end=mem_end)
emit host.start_main(entry_fn=main)

msg_pass:
	byte "[PASS] test_econ_farm_m7 (T-06, T-07)\n"
msg_pass_end:
	MSG_PASS_LEN = 38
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
		let arena @ abi.s0, book @ abi.s1, offer @ abi.s2, patch @ abi.s3, scratch @ abi.s4

		frame save abi.lr, abi.s0, abi.s1, abi.s2, abi.s3, abi.s4, align 16
			// Allocate 4 KiB RW arena via std/os/vm.asm
			movi @a0, ARENA_BYTES
			invoke vm.alloc_rw
			if r0 == 0 then
				r0 = 1
				goto .done_nofree
			end
			arena := r0
			book := arena
			offer := arena
			offer += OFF_OFFER
			patch := arena
			patch += OFF_PATCH

			// ================================================================
			// 1. T-06: Grand Exchange +/-5% Guide Price Band
			// ================================================================
			a0 = 100
			invoke ge.ge_guide_min
			if r0 ~= 95 then
				r0 = 10
				goto .done
			end

			a0 = 100
			invoke ge.ge_guide_max
			if r0 ~= 105 then
				r0 = 11
				goto .done
			end

			// Ceil rounding on guide 101: ceil(101 * 105 / 100) == 107, floor(101 * 95 / 100) == 95
			a0 = 101
			invoke ge.ge_guide_min
			if r0 ~= 95 then
				r0 = 11
				goto .done
			end
			a0 = 101
			invoke ge.ge_guide_max
			if r0 ~= 107 then
				r0 = 11
				goto .done
			end

			// Reject 94 and 106 on guide 100
			a0 = 94
			a1 = 100
			invoke ge.ge_price_in_band
			if r0 ~= 0 then
				r0 = 12
				goto .done
			end

			a0 = 106
			a1 = 100
			invoke ge.ge_price_in_band
			if r0 ~= 0 then
				r0 = 13
				goto .done
			end

			// Accept 95, 100, 105 on guide 100
			a0 = 95
			a1 = 100
			invoke ge.ge_price_in_band
			if r0 ~= 1 then
				r0 = 14
				goto .done
			end

			a0 = 100
			a1 = 100
			invoke ge.ge_price_in_band
			if r0 ~= 1 then
				r0 = 15
				goto .done
			end

			a0 = 105
			a1 = 100
			invoke ge.ge_price_in_band
			if r0 ~= 1 then
				r0 = 16
				goto .done
			end

			// ================================================================
			// 2. T-06: GE Order Book Matching & Buyer Surplus Refund
			// ================================================================
			a0 := book
			invoke ge.ge_book_init

			// Out-of-band offer (price 94 on guide 100) must be rejected (< 0)
			t0 = 0
			mem32[offer + ge.GeOffer.offer_id] = t0
			t0 = 1
			mem32[offer + ge.GeOffer.player_id] = t0
			movi @t0, 4151
			mem32[offer + ge.GeOffer.item_id] = t0
			t0 = 94
			mem32[offer + ge.GeOffer.unit_price] = t0
			t0 = 10
			mem32[offer + ge.GeOffer.qty_total] = t0
			t0 = 0
			mem32[offer + ge.GeOffer.qty_filled] = t0
			mem64[offer + ge.GeOffer.coins_settled] = t0
			t0 = 100
			mem64[offer + ge.GeOffer.created_tick] = t0
			t0 = 1
			mem8[offer + ge.GeOffer.is_sell] = t0
			t0 = 0
			mem8[offer + ge.GeOffer.state] = t0

			a0 := book
			a1 := offer
			a2 = 100
			invoke ge.ge_place_and_match
			t0 = 1
			t0 = -t0
			if r0 ~= t0 then
				r0 = 17
				goto .done
			end

			// Out-of-band offer (price 106 on guide 100) must also be rejected (-1)
			t0 = 106
			mem32[offer + ge.GeOffer.unit_price] = t0
			a0 := book
			a1 := offer
			a2 = 100
			invoke ge.ge_place_and_match
			t0 = 1
			t0 = -t0
			if r0 ~= t0 then
				r0 = 18
				goto .done
			end

			// Place resting Sell: 10 @ 100 (guide 100) -> slot 0, ACTIVE
			t0 = 100
			mem32[offer + ge.GeOffer.unit_price] = t0
			a0 := book
			a1 := offer
			a2 = 100
			invoke ge.ge_place_and_match
			if r0 ~= 0 then
				r0 = 20
				goto .done
			end

			scratch := book
			scratch += SLOT0_OFF
			t0 = mem8[scratch + ge.GeOffer.state]
			if t0 ~= ge.GE_ACTIVE then
				r0 = 21
				goto .done
			end

			// Incoming Buy: 6 @ 105 -> crosses Sell 10 @ 100 at exec_price = 100!
			// Buyer gets surplus refund (105 - 100) * 6 = 30, COMPLETED (6/6).
			// Seller gets coins_settled = 600, PARTIAL (6/10).
			t0 = 2
			mem32[offer + ge.GeOffer.player_id] = t0
			t0 = 105
			mem32[offer + ge.GeOffer.unit_price] = t0
			t0 = 6
			mem32[offer + ge.GeOffer.qty_total] = t0
			t0 = 101
			mem64[offer + ge.GeOffer.created_tick] = t0
			t0 = 0
			mem8[offer + ge.GeOffer.is_sell] = t0

			a0 := book
			a1 := offer
			a2 = 100
			invoke ge.ge_place_and_match
			if r0 ~= 1 then
				r0 = 22
				goto .done
			end

			// Verify Seller (slot 0): PARTIAL, 6/10 filled, 600 coins settled
			scratch := book
			scratch += SLOT0_OFF
			t0 = mem8[scratch + ge.GeOffer.state]
			if t0 ~= ge.GE_PARTIAL then
				r0 = 23
				goto .done
			end
			t0 = mem32[scratch + ge.GeOffer.qty_filled]
			if t0 ~= 6 then
				r0 = 24
				goto .done
			end
			t0 = mem64[scratch + ge.GeOffer.coins_settled]
			movi @t1, 600
			if t0 ~= t1 then
				r0 = 25
				goto .done
			end

			// Verify Buyer (slot 1): COMPLETED, 6/6 filled, 30 coins surplus refund
			scratch := book
			scratch += SLOT1_OFF
			t0 = mem8[scratch + ge.GeOffer.state]
			if t0 ~= ge.GE_COMPLETED then
				r0 = 26
				goto .done
			end
			t0 = mem32[scratch + ge.GeOffer.qty_filled]
			if t0 ~= 6 then
				r0 = 27
				goto .done
			end
			t0 = mem64[scratch + ge.GeOffer.coins_settled]
			if t0 ~= 30 then
				r0 = 28
				goto .done
			end

			// Second Buy: 4 @ 100 -> completes resting Sell (10/10, coins_settled == 1000)
			t0 = 3
			mem32[offer + ge.GeOffer.player_id] = t0
			t0 = 100
			mem32[offer + ge.GeOffer.unit_price] = t0
			t0 = 4
			mem32[offer + ge.GeOffer.qty_total] = t0
			t0 = 102
			mem64[offer + ge.GeOffer.created_tick] = t0
			t0 = 0
			mem8[offer + ge.GeOffer.is_sell] = t0

			a0 := book
			a1 := offer
			a2 = 100
			invoke ge.ge_place_and_match
			if r0 ~= 2 then
				r0 = 29
				goto .done
			end

			scratch := book
			scratch += SLOT0_OFF
			t0 = mem8[scratch + ge.GeOffer.state]
			if t0 ~= ge.GE_COMPLETED then
				r0 = 30
				goto .done
			end
			t0 = mem32[scratch + ge.GeOffer.qty_filled]
			if t0 ~= 10 then
				r0 = 31
				goto .done
			end
			t0 = mem64[scratch + ge.GeOffer.coins_settled]
			movi @t1, 1000
			if t0 ~= t1 then
				r0 = 32
				goto .done
			end

			scratch := book
			scratch += SLOT2_OFF
			t0 = mem8[scratch + ge.GeOffer.state]
			if t0 ~= ge.GE_COMPLETED then
				r0 = 33
				goto .done
			end
			t0 = mem64[scratch + ge.GeOffer.coins_settled]
			if t0 ~= 0 then
				r0 = 34
				goto .done
			end

			// Buy limit remaining helper
			movi @a0, 300
			movi @a1, 1000
			invoke ge.ge_buy_limit_remaining
			movi @t0, 700
			if r0 ~= t0 then
				r0 = 35
				goto .done
			end

			movi @a0, 1200
			movi @a1, 1000
			invoke ge.ge_buy_limit_remaining
			if r0 ~= 0 then
				r0 = 36
				goto .done
			end

			// Verify b.next_id = 0xFFFFFFFF wraps cleanly to 1 (never 0)
			movi @t0, 0xFFFFFFFF
			mem32[book + ge.GeBook.next_id] = t0
			t0 = 4
			mem32[offer + ge.GeOffer.player_id] = t0
			t0 = 100
			mem32[offer + ge.GeOffer.unit_price] = t0
			t0 = 1
			mem32[offer + ge.GeOffer.qty_total] = t0
			a0 := book
			a1 := offer
			a2 = 100
			invoke ge.ge_place_and_match
			if r0 <s 0 then
				r0 = 37
				goto .done
			end
			t0 = mem32[book + ge.GeBook.next_id]
			if t0 ~= 1 then
				r0 = 38
				goto .done
			end

			// ================================================================
			// 3. T-06: 2009 QP Trade Limit (5k..10k F2P, 5k..60k P2P)
			// ================================================================
			// 0 QP -> 5000
			a0 = 0
			a1 = 1
			invoke ge.trade_limit_2009
			movi @t0, 5000
			if r0 ~= t0 then
				r0 = 40
				goto .done
			end

			// 10 QP -> 5000
			a0 = 10
			a1 = 1
			invoke ge.trade_limit_2009
			movi @t0, 5000
			if r0 ~= t0 then
				r0 = 41
				goto .done
			end

			// 75 QP P2P -> 18750
			a0 = 75
			a1 = 1
			invoke ge.trade_limit_2009
			movi @t0, 18750
			if r0 ~= t0 then
				r0 = 42
				goto .done
			end

			// 270 QP P2P -> 60000
			movi @a0, 270
			a1 = 1
			invoke ge.trade_limit_2009
			movi @t0, 60000
			if r0 ~= t0 then
				r0 = 43
				goto .done
			end

			// 270 QP F2P -> 10000
			movi @a0, 270
			a1 = 0
			invoke ge.trade_limit_2009
			movi @t0, 10000
			if r0 ~= t0 then
				r0 = 44
				goto .done
			end

			// ================================================================
			// 4. T-07: RS2 Global Farming Growth Clock Windows (20-min Herbs)
			// ================================================================
			// prev=19, cur=20, cycle=20 -> 1
			a0 = 19
			a1 = 20
			a2 = 20
			invoke farm.farming_windows_crossed
			if r0 ~= 1 then
				r0 = 50
				goto .done
			end

			// prev=20, cur=39, cycle=20 -> 0
			a0 = 20
			a1 = 39
			a2 = 20
			invoke farm.farming_windows_crossed
			if r0 ~= 0 then
				r0 = 51
				goto .done
			end

			// prev=0, cur=80, cycle=20 -> 4
			a0 = 0
			a1 = 80
			a2 = 20
			invoke farm.farming_windows_crossed
			if r0 ~= 4 then
				r0 = 52
				goto .done
			end

			// ================================================================
			// 5. T-07: Compost 0.5x / Supercompost 0.2x Disease & Protection
			// ================================================================
			// base=50, NONE, unprotected -> 50
			a0 = 50
			a1 = farm.COMPOST_NONE
			a2 = 0
			invoke farm.farming_disease_chance_q8
			if r0 ~= 50 then
				r0 = 53
				goto .done
			end

			// base=50, NORMAL (0.5x), unprotected -> 25
			a0 = 50
			a1 = farm.COMPOST_NORMAL
			a2 = 0
			invoke farm.farming_disease_chance_q8
			if r0 ~= 25 then
				r0 = 54
				goto .done
			end

			// base=50, SUPER (0.2x), unprotected -> 10
			a0 = 50
			a1 = farm.COMPOST_SUPER
			a2 = 0
			invoke farm.farming_disease_chance_q8
			if r0 ~= 10 then
				r0 = 55
				goto .done
			end

			// base=50, NONE, protected -> 0
			a0 = 50
			a1 = farm.COMPOST_NONE
			a2 = 1
			invoke farm.farming_disease_chance_q8
			if r0 ~= 0 then
				r0 = 56
				goto .done
			end

			// base=2, SUPER, unprotected -> min 1
			a0 = 2
			a1 = farm.COMPOST_SUPER
			a2 = 0
			invoke farm.farming_disease_chance_q8
			if r0 ~= 1 then
				r0 = 57
				goto .done
			end

			// ================================================================
			// 6. T-07: Lifecycle (GROWING -> DISEASED -> cure -> GROWING -> READY)
			// ================================================================
			a0 := patch
			movi @a1, 207
			a2 = 4
			a3 = 20
			a4 = 50
			a5 = farm.COMPOST_NONE
			invoke farm.farming_plant

			t0 = mem8[patch + farm.FarmPatch.state]
			if t0 ~= farm.PATCH_GROWING then
				r0 = 60
				goto .done
			end
			t0 = mem8[patch + farm.FarmPatch.lives]
			if t0 ~= 3 then
				r0 = 61
				goto .done
			end

			// Disease roll: rng_byte = 10 (< 50) -> DISEASED
			a0 := patch
			a1 = 10
			invoke farm.farming_advance_cycle
			t0 = mem8[patch + farm.FarmPatch.state]
			if t0 ~= farm.PATCH_DISEASED then
				r0 = 62
				goto .done
			end

			// Cure: DISEASED -> GROWING
			a0 := patch
			invoke farm.farming_cure
			if r0 ~= 1 then
				r0 = 63
				goto .done
			end
			t0 = mem8[patch + farm.FarmPatch.state]
			if t0 ~= farm.PATCH_GROWING then
				r0 = 64
				goto .done
			end

			// Advance 4 healthy cycles (rng_byte = 200 >= 50) -> stage 4, READY
			a0 := patch
			a1 = 200
			invoke farm.farming_advance_cycle
			a0 := patch
			a1 = 200
			invoke farm.farming_advance_cycle
			a0 := patch
			a1 = 200
			invoke farm.farming_advance_cycle
			a0 := patch
			a1 = 200
			invoke farm.farming_advance_cycle

			t0 = mem8[patch + farm.FarmPatch.stage]
			if t0 ~= 4 then
				r0 = 65
				goto .done
			end
			t0 = mem8[patch + farm.FarmPatch.state]
			if t0 ~= farm.PATCH_READY then
				r0 = 66
				goto .done
			end

			// Verify advance_cycle on PATCH_READY is a no-op, and max_stage == 0 plants READY
			a0 := patch
			a1 = 0
			invoke farm.farming_advance_cycle
			t0 = mem8[patch + farm.FarmPatch.state]
			if t0 ~= farm.PATCH_READY then
				r0 = 66
				goto .done
			end

			// ================================================================
			// 7. T-07: DISEASED -> DEAD
			// ================================================================
			a0 := patch
			movi @a1, 207
			a2 = 4
			a3 = 20
			a4 = 50
			a5 = farm.COMPOST_NONE
			invoke farm.farming_plant

			a0 := patch
			a1 = 0
			invoke farm.farming_advance_cycle
			t0 = mem8[patch + farm.FarmPatch.state]
			if t0 ~= farm.PATCH_DISEASED then
				r0 = 67
				goto .done
			end

			a0 := patch
			a1 = 255
			invoke farm.farming_advance_cycle
			t0 = mem8[patch + farm.FarmPatch.state]
			if t0 ~= farm.PATCH_DEAD then
				r0 = 68
				goto .done
			end

			// Verify advance_cycle & harvest_one on PATCH_DEAD are safe no-ops
			a0 := patch
			a1 = 200
			invoke farm.farming_advance_cycle
			t0 = mem8[patch + farm.FarmPatch.state]
			if t0 ~= farm.PATCH_DEAD then
				r0 = 69
				goto .done
			end
			a0 := patch
			a1 = 1
			a2 = 0
			invoke farm.farming_harvest_one
			if r0 ~= 0 then
				r0 = 69
				goto .done
			end

			// Verify max_stage == 0 plants directly as PATCH_READY
			a0 := patch
			movi @a1, 207
			a2 = 0
			a3 = 20
			a4 = 50
			a5 = farm.COMPOST_NONE
			invoke farm.farming_plant
			t0 = mem8[patch + farm.FarmPatch.state]
			if t0 ~= farm.PATCH_READY then
				r0 = 69
				goto .done
			end

			// ================================================================
			// 8. T-07: Minimum Harvest Lives (3 / 4 / 5) & Magic Secateurs +10%
			// ================================================================
			// COMPOST_NONE -> 3 lives
			a0 := patch
			movi @a1, 207
			a2 = 1
			a3 = 20
			a4 = 0
			a5 = farm.COMPOST_NONE
			invoke farm.farming_plant
			a0 := patch
			a1 = 200
			invoke farm.farming_advance_cycle

			// Magic Secateurs save check: roll 52 saves with secateurs (55%), fails without (50%)
			a0 := patch
			a1 = 1
			a2 = 52
			invoke farm.farming_harvest_one
			if r0 ~= 1 then
				r0 = 70
				goto .done
			end
			t0 = mem8[patch + farm.FarmPatch.lives]
			if t0 ~= 3 then
				r0 = 71
				goto .done
			end

			// 3 guaranteed non-save picks (rng=99) deplete COMPOST_NONE patch
			a0 := patch
			a1 = 0
			a2 = 99
			invoke farm.farming_harvest_one
			if r0 ~= 1 then
				r0 = 72
				goto .done
			end
			a0 := patch
			a1 = 0
			a2 = 99
			invoke farm.farming_harvest_one
			if r0 ~= 1 then
				r0 = 73
				goto .done
			end
			a0 := patch
			a1 = 0
			a2 = 99
			invoke farm.farming_harvest_one
			if r0 ~= 1 then
				r0 = 74
				goto .done
			end
			t0 = mem8[patch + farm.FarmPatch.state]
			if t0 ~= farm.PATCH_EMPTY then
				r0 = 75
				goto .done
			end
			a0 := patch
			a1 = 0
			a2 = 99
			invoke farm.farming_harvest_one
			if r0 ~= 0 then
				r0 = 76
				goto .done
			end

			// COMPOST_NORMAL -> 4 lives
			a0 := patch
			movi @a1, 207
			a2 = 1
			a3 = 20
			a4 = 0
			a5 = farm.COMPOST_NORMAL
			invoke farm.farming_plant
			t0 = mem8[patch + farm.FarmPatch.lives]
			if t0 ~= 4 then
				r0 = 77
				goto .done
			end
			a0 := patch
			a1 = 200
			invoke farm.farming_advance_cycle
			a0 := patch
			a1 = 0
			a2 = 99
			invoke farm.farming_harvest_one
			a0 := patch
			a1 = 0
			a2 = 99
			invoke farm.farming_harvest_one
			a0 := patch
			a1 = 0
			a2 = 99
			invoke farm.farming_harvest_one
			t0 = mem8[patch + farm.FarmPatch.state]
			if t0 ~= farm.PATCH_READY then
				r0 = 78
				goto .done
			end
			a0 := patch
			a1 = 0
			a2 = 99
			invoke farm.farming_harvest_one
			if r0 ~= 1 then
				r0 = 79
				goto .done
			end
			t0 = mem8[patch + farm.FarmPatch.state]
			if t0 ~= farm.PATCH_EMPTY then
				r0 = 80
				goto .done
			end

			// COMPOST_SUPER -> 5 lives
			a0 := patch
			movi @a1, 207
			a2 = 1
			a3 = 20
			a4 = 0
			a5 = farm.COMPOST_SUPER
			invoke farm.farming_plant
			t0 = mem8[patch + farm.FarmPatch.lives]
			if t0 ~= 5 then
				r0 = 81
				goto .done
			end
			a0 := patch
			a1 = 200
			invoke farm.farming_advance_cycle
			a0 := patch
			a1 = 0
			a2 = 99
			invoke farm.farming_harvest_one
			a0 := patch
			a1 = 0
			a2 = 99
			invoke farm.farming_harvest_one
			a0 := patch
			a1 = 0
			a2 = 99
			invoke farm.farming_harvest_one
			a0 := patch
			a1 = 0
			a2 = 99
			invoke farm.farming_harvest_one
			t0 = mem8[patch + farm.FarmPatch.state]
			if t0 ~= farm.PATCH_READY then
				r0 = 82
				goto .done
			end
			a0 := patch
			a1 = 0
			a2 = 99
			invoke farm.farming_harvest_one
			if r0 ~= 1 then
				r0 = 83
				goto .done
			end
			t0 = mem8[patch + farm.FarmPatch.state]
			if t0 ~= farm.PATCH_EMPTY then
				r0 = 84
				goto .done
			end

			// All tests passed!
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

		.done:
			scratch := r0
			a0 := arena
			movi @a1, ARENA_BYTES
			invoke vm.free
			r0 := scratch

		.done_nofree:
		end
		ret
	end

emit ge.text
emit farm.text
emit vm.text
emit io.text

align host.PAGE_SIZE
text_end:
	emit host.footer
mem_end:
