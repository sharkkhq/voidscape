// tests/test_combat_m6.asm — Milestone M6-A Verification Executable
// Proves bit-exact December 2009 Combat Math & Prayer/Ancient Curses Engine:
//   - T-03: Melee max hit & attack roll (Whip + Piety + Void / Slayer Helm 7/6 / Salve(e) 1.20),
//           Ranged max hit (2009 Ranged Strength), Magic Void +30% acc, 70/30 Magic Defence Roll
//   - T-04: Dragon Claws ("Slice and Dice") all 5 cascading hit branches
//   - T-10: Turmoil (99 vs 99 -> 127/130/127), Soul Split 20% heal,
//           overhead & offensive mutual exclusion, fractional Prayer Drain (+20 bonus -> res 100)
//   - T-15: Ring of Recoil (dmg=25 -> 3, dmg=0 -> 0, shatter at 0 -> reset 40)
//   - T-16: Saradomin Brew (99 HP -> +16, 99 Def -> +21, 99 Atk -> 88, min 1) & Super Restore (+32)

import "std/host_exe.asm" as host
import "std/os/io.asm" as io
import "std/os/vm.asm" as vm
import "build/gen/engine/sim/combat.hydro.asm" as combat
import "build/gen/engine/sim/prayer.hydro.asm" as prayer

// Compile-time struct & constant invariants
assert combat.MeleeInput.SIZE == 44
assert combat.ClawHits.SIZE == 16
assert prayer.PrayerState.SIZE == 16
assert prayer.BOOK_STANDARD == 0
assert prayer.BOOK_CURSES == 1
assert prayer.DRAIN_PROTECT_ITEM == 2
assert prayer.DRAIN_PROTECT_SUMMONING == 12
assert prayer.DRAIN_PROTECT_MELEE == 12
assert prayer.DRAIN_SMITE == 18
assert prayer.DRAIN_PIETY == 24
assert prayer.DRAIN_CURSE_PROTECT_ITEM == 2
assert prayer.DRAIN_DEFLECT_MELEE == 12
assert prayer.DRAIN_SOUL_SPLIT == 18
assert prayer.DRAIN_TURMOIL == 18

// Arena layout inside 4 KiB vm.alloc_rw region
ARENA_BYTES     = 4096
OFF_MELEE_INP   = 0     // 44 B (aligned 4)
OFF_CLAW_HITS   = 64    // 16 B (aligned 4)
OFF_PRAY_STATE  = 128   // 16 B (aligned 4)
OFF_TURM_CUR    = 192   // 12 B (3 x u32)
OFF_TURM_TGT    = 208   // 12 B (3 x u32)
OFF_TURM_OUT    = 224   // 12 B (3 x u32)
OFF_RECOIL_REM  = 256   // 4 B  (u32)

org host.ORG_BASE

emit host.header_wx(entry=host._start, text_end=text_end, mem_end=mem_end)
emit host.start_main(entry_fn=main)

msg_pass:
	byte "[PASS] test_combat_m6 (T-03, T-04, T-10, T-15, T-16)\n"
msg_pass_end:
	MSG_PASS_LEN = 53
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
		let arena @ abi.s0, melee @ abi.s1, claws @ abi.s2, ps @ abi.s3, scratch @ abi.s4

		frame save abi.lr, abi.s0, abi.s1, abi.s2, abi.s3, abi.s4, align 16
			// Allocate 4 KiB RW arena via std/os/vm.asm
			movi @a0, ARENA_BYTES
			invoke vm.alloc_rw
			if r0 == 0 then
				r0 = 1
				goto .done_nofree
			end
			arena := r0
			melee := arena
			claws := arena
			claws += OFF_CLAW_HITS
			ps := arena
			ps += OFF_PRAY_STATE

			// ================================================================
			// 1. T-03: Melee Max Hit & Attack Roll (Whip + Piety + Modifiers)
			// ================================================================
			// Base: 99 Atk, 99 Str, Stance (0 Atk, +3 Agg Str), Whip (+82 Atk, +82 Str),
			// Piety (120% Atk, 123% Str), no Turmoil/Void/Slayer/Salve.
			t0 = 99
			mem32[melee + combat.MeleeInput.atk_lvl] = t0
			mem32[melee + combat.MeleeInput.str_lvl] = t0
			t0 = 0
			mem32[melee + combat.MeleeInput.stance_atk] = t0
			t0 = 3
			mem32[melee + combat.MeleeInput.stance_str] = t0
			t0 = 82
			mem32[melee + combat.MeleeInput.equip_atk] = t0
			mem32[melee + combat.MeleeInput.equip_str] = t0
			t0 = 120
			mem32[melee + combat.MeleeInput.pray_atk_pct] = t0
			t0 = 123
			mem32[melee + combat.MeleeInput.pray_str_pct] = t0
			t0 = 0
			mem32[melee + combat.MeleeInput.turmoil_atk_bonus] = t0
			mem32[melee + combat.MeleeInput.turmoil_str_bonus] = t0
			mem8[melee + combat.MeleeInput.void_melee] = t0
			mem8[melee + combat.MeleeInput.slayer_mask] = t0
			mem8[melee + combat.MeleeInput.salve_tier] = t0

			// Base Whip + Piety: max_hit == 30, atk_roll == 18396
			a0 := melee
			invoke combat.melee_max_hit
			if r0 ~= 30 then
				r0 = 10
				goto .done
			end

			a0 := melee
			invoke combat.melee_attack_roll
			movi @t0, 18396
			if r0 ~= t0 then
				r0 = 11
				goto .done
			end

			// Void Melee (+10% eff Str & Atk): max_hit == 33, atk_roll == 20148
			t0 = 1
			mem8[melee + combat.MeleeInput.void_melee] = t0
			a0 := melee
			invoke combat.melee_max_hit
			if r0 ~= 33 then
				r0 = 12
				goto .done
			end

			a0 := melee
			invoke combat.melee_attack_roll
			movi @t0, 20148
			if r0 ~= t0 then
				r0 = 13
				goto .done
			end

			// Black Mask / Slayer Helm (7/6): max_hit == 35, atk_roll == 21462
			t0 = 0
			mem8[melee + combat.MeleeInput.void_melee] = t0
			t0 = 1
			mem8[melee + combat.MeleeInput.slayer_mask] = t0
			a0 := melee
			invoke combat.melee_max_hit
			if r0 ~= 35 then
				r0 = 14
				goto .done
			end

			a0 := melee
			invoke combat.melee_attack_roll
			movi @t0, 21462
			if r0 ~= t0 then
				r0 = 15
				goto .done
			end

			// Salve Amulet (e) (1.20) overrides Slayer Helm (non-stacking): max_hit == 36, atk_roll == 22075
			t0 = 2
			mem8[melee + combat.MeleeInput.salve_tier] = t0
			a0 := melee
			invoke combat.melee_max_hit
			if r0 ~= 36 then
				r0 = 16
				goto .done
			end

			a0 := melee
			invoke combat.melee_attack_roll
			movi @t0, 22075
			if r0 ~= t0 then
				r0 = 17
				goto .done
			end

			// Salve Amulet normal (1.15, no slayer mask): max_hit == 34
			t0 = 0
			mem8[melee + combat.MeleeInput.slayer_mask] = t0
			t0 = 1
			mem8[melee + combat.MeleeInput.salve_tier] = t0
			a0 := melee
			invoke combat.melee_max_hit
			if r0 ~= 34 then
				r0 = 18
				goto .done
			end

			// Salve Amulet normal (1.15) + Slayer Helm (7/6): Slayer Helm wins (35, non-stacking)
			t0 = 1
			mem8[melee + combat.MeleeInput.slayer_mask] = t0
			a0 := melee
			invoke combat.melee_max_hit
			if r0 ~= 35 then
				r0 = 18
				goto .done
			end

			// Ranged Max Hit (2009 Ranged Strength): 99 Rng, Eagle Eye 115%, Accurate +3, +117 Str
			a0 = 99
			a1 = 115
			a2 = 3
			a3 = 117
			a4 = 0
			invoke combat.ranged_max_hit
			if r0 ~= 35 then
				r0 = 19
				goto .done
			end

			// Same Ranged with Void Ranged (+10%): max_hit == 38
			a0 = 99
			a1 = 115
			a2 = 3
			a3 = 117
			a4 = 1
			invoke combat.ranged_max_hit
			if r0 ~= 38 then
				r0 = 20
				goto .done
			end

			// Magic Attack Roll with Void Magic (+30%): 99 Mag, Mystic Might 115%, +100 Atk -> 25748
			a0 = 99
			a1 = 115
			a2 = 100
			a3 = 1
			invoke combat.magic_attack_roll
			movi @t0, 25748
			if r0 ~= t0 then
				r0 = 21
				goto .done
			end

			// 70/30 Magic Player Defence Roll
			// 99 Mag, 99 Def, +0 -> (29 + 69 + 8) * 64 = 6784
			a0 = 99
			a1 = 99
			a2 = 0
			invoke combat.magic_player_def_roll
			movi @t0, 6784
			if r0 ~= t0 then
				r0 = 22
				goto .done
			end

			// 1 Mag, 99 Def, +0 -> (29 + 0 + 8) * 64 = 2368
			a0 = 1
			a1 = 99
			a2 = 0
			invoke combat.magic_player_def_roll
			movi @t0, 2368
			if r0 ~= t0 then
				r0 = 23
				goto .done
			end

			// 99 Mag, 1 Def, +0 -> (0 + 69 + 8) * 64 = 4928 (70% Magic dominates!)
			a0 = 99
			a1 = 1
			a2 = 0
			invoke combat.magic_player_def_roll
			movi @t0, 4928
			if r0 ~= t0 then
				r0 = 24
				goto .done
			end

			// 99 Mag, 99 Def, -20 -> 106 * 44 = 4664
			a0 = 99
			a1 = 99
			movi @a2, -20
			invoke combat.magic_player_def_roll
			movi @t0, 4664
			if r0 ~= t0 then
				r0 = 25
				goto .done
			end

			// ================================================================
			// 2. T-04: Dragon Claws ("Slice and Dice") — All 5 Branches
			// ================================================================
			// Branch 1: max_hit=40, hit_mask=1, roll_val=12 -> [32, 16, 8, 9]
			a0 = 40
			a1 = 1
			a2 = 12
			a3 := claws
			invoke combat.dragon_claws_resolve
			t0 = mem32[claws + combat.ClawHits.h0]
			if t0 ~= 32 then
				r0 = 30
				goto .done
			end
			t0 = mem32[claws + combat.ClawHits.h1]
			if t0 ~= 16 then
				r0 = 31
				goto .done
			end
			t0 = mem32[claws + combat.ClawHits.h2]
			if t0 ~= 8 then
				r0 = 32
				goto .done
			end
			t0 = mem32[claws + combat.ClawHits.h3]
			if t0 ~= 9 then
				r0 = 33
				goto .done
			end

			// Branch 2: max_hit=40, hit_mask=2, roll_val=5 -> [0, 20, 10, 11]
			a0 = 40
			a1 = 2
			a2 = 5
			a3 := claws
			invoke combat.dragon_claws_resolve
			t0 = mem32[claws + combat.ClawHits.h0]
			if t0 ~= 0 then
				r0 = 34
				goto .done
			end
			t0 = mem32[claws + combat.ClawHits.h1]
			if t0 ~= 20 then
				r0 = 35
				goto .done
			end
			t0 = mem32[claws + combat.ClawHits.h2]
			if t0 ~= 10 then
				r0 = 36
				goto .done
			end
			t0 = mem32[claws + combat.ClawHits.h3]
			if t0 ~= 11 then
				r0 = 37
				goto .done
			end

			// Branch 3: max_hit=40, hit_mask=4, roll_val=4 -> [0, 0, 14, 15]
			a0 = 40
			a1 = 4
			a2 = 4
			a3 := claws
			invoke combat.dragon_claws_resolve
			t0 = mem32[claws + combat.ClawHits.h0]
			if t0 ~= 0 then
				r0 = 38
				goto .done
			end
			t0 = mem32[claws + combat.ClawHits.h1]
			if t0 ~= 0 then
				r0 = 39
				goto .done
			end
			t0 = mem32[claws + combat.ClawHits.h2]
			if t0 ~= 14 then
				r0 = 40
				goto .done
			end
			t0 = mem32[claws + combat.ClawHits.h3]
			if t0 ~= 15 then
				r0 = 41
				goto .done
			end

			// Branch 4: max_hit=40, hit_mask=8, roll_val=30 -> [0, 0, 0, 40]
			a0 = 40
			a1 = 8
			a2 = 30
			a3 := claws
			invoke combat.dragon_claws_resolve
			t0 = mem32[claws + combat.ClawHits.h0]
			if t0 ~= 0 then
				r0 = 42
				goto .done
			end
			t0 = mem32[claws + combat.ClawHits.h1]
			if t0 ~= 0 then
				r0 = 43
				goto .done
			end
			t0 = mem32[claws + combat.ClawHits.h2]
			if t0 ~= 0 then
				r0 = 44
				goto .done
			end
			t0 = mem32[claws + combat.ClawHits.h3]
			if t0 ~= 40 then
				r0 = 45
				goto .done
			end

			// Branch 5a: max_hit=40, hit_mask=0, roll_val=1 -> [0, 0, 1, 1]
			a0 = 40
			a1 = 0
			a2 = 1
			a3 := claws
			invoke combat.dragon_claws_resolve
			t0 = mem32[claws + combat.ClawHits.h0]
			if t0 ~= 0 then
				r0 = 46
				goto .done
			end
			t0 = mem32[claws + combat.ClawHits.h1]
			if t0 ~= 0 then
				r0 = 47
				goto .done
			end
			t0 = mem32[claws + combat.ClawHits.h2]
			if t0 ~= 1 then
				r0 = 48
				goto .done
			end
			t0 = mem32[claws + combat.ClawHits.h3]
			if t0 ~= 1 then
				r0 = 49
				goto .done
			end

			// Branch 5b: max_hit=40, hit_mask=0, roll_val=0 -> [0, 0, 0, 0]
			a0 = 40
			a1 = 0
			a2 = 0
			a3 := claws
			invoke combat.dragon_claws_resolve
			t0 = mem32[claws + combat.ClawHits.h2]
			if t0 ~= 0 then
				r0 = 50
				goto .done
			end
			t0 = mem32[claws + combat.ClawHits.h3]
			if t0 ~= 0 then
				r0 = 51
				goto .done
			end

			// ================================================================
			// 3. T-10: Turmoil, Soul Split, Exclusion Masks, Fractional Drain
			// ================================================================
			// Turmoil 99 vs 99 -> (127, 130, 127)
			scratch := arena
			scratch += OFF_TURM_CUR
			t0 = 99
			mem32[scratch + 0] = t0
			mem32[scratch + 4] = t0
			mem32[scratch + 8] = t0
			a0 := scratch
			scratch := arena
			scratch += OFF_TURM_TGT
			mem32[scratch + 0] = t0
			mem32[scratch + 4] = t0
			mem32[scratch + 8] = t0
			a1 := scratch
			scratch := arena
			scratch += OFF_TURM_OUT
			a2 := scratch
			invoke combat.turmoil_bonuses
			t0 = mem32[scratch + 0]
			if t0 ~= 127 then
				r0 = 60
				goto .done
			end
			t0 = mem32[scratch + 4]
			if t0 ~= 130 then
				r0 = 61
				goto .done
			end
			t0 = mem32[scratch + 8]
			if t0 ~= 127 then
				r0 = 62
				goto .done
			end

			// Turmoil cap check: 99 vs 200 -> still capped at (127, 130, 127)
			scratch := arena
			scratch += OFF_TURM_TGT
			t0 = 200
			mem32[scratch + 0] = t0
			mem32[scratch + 4] = t0
			mem32[scratch + 8] = t0
			a0 := arena
			a0 += OFF_TURM_CUR
			a1 := scratch
			scratch := arena
			scratch += OFF_TURM_OUT
			a2 := scratch
			invoke combat.turmoil_bonuses
			t0 = mem32[scratch + 0]
			if t0 ~= 127 then
				r0 = 63
				goto .done
			end
			t0 = mem32[scratch + 4]
			if t0 ~= 130 then
				r0 = 64
				goto .done
			end
			t0 = mem32[scratch + 8]
			if t0 ~= 127 then
				r0 = 65
				goto .done
			end

			// Soul Split 20% heal: 25 -> 5, 4 -> 0, 39 -> 7
			a0 = 25
			invoke prayer.soul_split_heal
			if r0 ~= 5 then
				r0 = 66
				goto .done
			end
			a0 = 4
			invoke prayer.soul_split_heal
			if r0 ~= 0 then
				r0 = 67
				goto .done
			end
			a0 = 39
			invoke prayer.soul_split_heal
			if r0 ~= 7 then
				r0 = 68
				goto .done
			end

			// Standard Prayer exclusion:
			// Protect Summoning (16) + Protect Magic (17) -> then Protect Melee (19)
			// Must clear Protect Magic (17) while KEEPING Protect Summoning (16)!
			a0 := ps
			a1 = prayer.BOOK_STANDARD
			a2 = 99
			a3 = 20
			invoke prayer.prayer_init

			a0 := ps
			a1 = prayer.PRAY_PROTECT_SUMMONING
			invoke prayer.prayer_toggle
			if r0 ~= 1 then
				r0 = 70
				goto .done
			end

			a0 := ps
			a1 = prayer.PRAY_PROTECT_MAGIC
			invoke prayer.prayer_toggle
			if r0 ~= 1 then
				r0 = 71
				goto .done
			end

			a0 := ps
			a1 = prayer.PRAY_PROTECT_MELEE
			invoke prayer.prayer_toggle
			if r0 ~= 1 then
				r0 = 72
				goto .done
			end

			// Expected active_mask == (1 << 16) | (1 << 19) == 0x90000
			t0 = mem32[ps + prayer.PrayerState.active_mask]
			movi @t1, 0x90000
			if t0 ~= t1 then
				r0 = 73
				goto .done
			end

			// Enable Ultimate Str (14), Incredible Reflexes (15), Steel Skin (13), then Piety (26)
			a0 := ps
			a1 = prayer.PRAY_STEEL_SKIN
			invoke prayer.prayer_toggle
			a0 := ps
			a1 = prayer.PRAY_ULTIMATE_STRENGTH
			invoke prayer.prayer_toggle
			a0 := ps
			a1 = prayer.PRAY_INCREDIBLE_REFLEXES
			invoke prayer.prayer_toggle
			a0 := ps
			a1 = prayer.PRAY_PIETY
			invoke prayer.prayer_toggle
			if r0 ~= 1 then
				r0 = 74
				goto .done
			end

			// Expected active_mask == (1 << 16) | (1 << 19) | (1 << 26) == 0x04090000
			t0 = mem32[ps + prayer.PrayerState.active_mask]
			movi @t1, 0x04090000
			if t0 ~= t1 then
				r0 = 75
				goto .done
			end

			// Ancient Curses exclusion:
			// Deflect Summoning (6) + Deflect Melee (9) -> then Soul Split (18) clears both!
			a0 := ps
			a1 = prayer.BOOK_CURSES
			a2 = 99
			a3 = 0
			invoke prayer.prayer_init

			a0 := ps
			a1 = prayer.CURSE_DEFLECT_SUMMONING
			invoke prayer.prayer_toggle
			a0 := ps
			a1 = prayer.CURSE_DEFLECT_MELEE
			invoke prayer.prayer_toggle
			a0 := ps
			a1 = prayer.CURSE_SOUL_SPLIT
			invoke prayer.prayer_toggle
			if r0 ~= 1 then
				r0 = 76
				goto .done
			end
			// Expected active_mask == (1 << 18) == 0x40000
			t0 = mem32[ps + prayer.PrayerState.active_mask]
			movi @t1, 0x40000
			if t0 ~= t1 then
				r0 = 77
				goto .done
			end

			// Leech Attack (10) + Leech Str (14) stack, then Turmoil (19) clears both Leech curses
			a0 := ps
			a1 = prayer.CURSE_LEECH_ATTACK
			invoke prayer.prayer_toggle
			a0 := ps
			a1 = prayer.CURSE_LEECH_STRENGTH
			invoke prayer.prayer_toggle
			a0 := ps
			a1 = prayer.CURSE_TURMOIL
			invoke prayer.prayer_toggle
			// Expected active_mask == (1 << 18) | (1 << 19) == 0xC0000
			t0 = mem32[ps + prayer.PrayerState.active_mask]
			movi @t1, 0xC0000
			if t0 ~= t1 then
				r0 = 78
				goto .done
			end

			// Invalid bit_idx >= 20 on Curses -> rejected without mutating active_mask
			a0 := ps
			a1 = 20
			invoke prayer.prayer_toggle
			if r0 ~= 0 then
				r0 = 79
				goto .done
			end
			t0 = mem32[ps + prayer.PrayerState.active_mask]
			movi @t1, 0xC0000
			if t0 ~= t1 then
				r0 = 79
				goto .done
			end

			// Fractional Prayer Drain:
			// +20 Prayer Bonus -> drain_resistance = 60 + 2*20 = 100
			// Piety (drain = 24): ticks 1..4 drain 0 pts (counter 24,48,72,96),
			// tick 5 drains 1 pt (counter = 120 - 100 = 20, points = 98)!
			a0 := ps
			a1 = prayer.BOOK_STANDARD
			a2 = 99
			a3 = 20
			invoke prayer.prayer_init

			// Invalid bit_idx >= 27 on Standard -> rejected; tick_drain with active_mask == 0 -> 0
			a0 := ps
			a1 = 27
			invoke prayer.prayer_toggle
			if r0 ~= 0 then
				r0 = 79
				goto .done
			end
			a0 := ps
			invoke prayer.prayer_tick_drain
			if r0 ~= 0 then
				r0 = 79
				goto .done
			end

			a0 := ps
			a1 = prayer.PRAY_PIETY
			invoke prayer.prayer_toggle

			// Tick 1..4 -> 0 drained
			a0 := ps
			invoke prayer.prayer_tick_drain
			if r0 ~= 0 then
				r0 = 80
				goto .done
			end
			a0 := ps
			invoke prayer.prayer_tick_drain
			if r0 ~= 0 then
				r0 = 81
				goto .done
			end
			a0 := ps
			invoke prayer.prayer_tick_drain
			if r0 ~= 0 then
				r0 = 82
				goto .done
			end
			a0 := ps
			invoke prayer.prayer_tick_drain
			if r0 ~= 0 then
				r0 = 83
				goto .done
			end
			t0 = mem32[ps + prayer.PrayerState.drain_counter]
			if t0 ~= 96 then
				r0 = 84
				goto .done
			end

			// Tick 5 -> 1 drained, points == 98, drain_counter == 20
			a0 := ps
			invoke prayer.prayer_tick_drain
			if r0 ~= 1 then
				r0 = 85
				goto .done
			end
			t0 = mem8[ps + prayer.PrayerState.points]
			if t0 ~= 98 then
				r0 = 86
				goto .done
			end
			t0 = mem32[ps + prayer.PrayerState.drain_counter]
			if t0 ~= 20 then
				r0 = 87
				goto .done
			end

			// Exhaustion check: 1 pt, +0 bonus (res 60), Piety (24) -> tick 3 zeroes points & active_mask
			a0 := ps
			a1 = prayer.BOOK_STANDARD
			a2 = 1
			a3 = 0
			invoke prayer.prayer_init
			a0 := ps
			a1 = prayer.PRAY_PIETY
			invoke prayer.prayer_toggle
			a0 := ps
			invoke prayer.prayer_tick_drain
			a0 := ps
			invoke prayer.prayer_tick_drain
			a0 := ps
			invoke prayer.prayer_tick_drain
			if r0 ~= 1 then
				r0 = 88
				goto .done
			end
			t0 = mem8[ps + prayer.PrayerState.points]
			if t0 ~= 0 then
				r0 = 89
				goto .done
			end
			t0 = mem32[ps + prayer.PrayerState.active_mask]
			if t0 ~= 0 then
				r0 = 90
				goto .done
			end

			// ================================================================
			// 4. T-15: Ring of Recoil (dmg=25 -> 3, dmg=0 -> 0, shatter -> 40)
			// ================================================================
			scratch := arena
			scratch += OFF_RECOIL_REM
			t0 = 40
			mem32[scratch] = t0

			// dmg=25 -> recoil 3, rem=37
			a0 = 25
			a1 := scratch
			invoke combat.ring_of_recoil_apply
			if r0 ~= 3 then
				r0 = 91
				goto .done
			end
			t0 = mem32[scratch]
			if t0 ~= 37 then
				r0 = 92
				goto .done
			end

			// dmg=0 -> recoil 0, rem unchanged (37)
			a0 = 0
			a1 := scratch
			invoke combat.ring_of_recoil_apply
			if r0 ~= 0 then
				r0 = 93
				goto .done
			end
			t0 = mem32[scratch]
			if t0 ~= 37 then
				r0 = 94
				goto .done
			end

			// Shatter: rem=3, dmg=40 (raw 5) -> recoil 3, rem resets to 40
			t0 = 3
			mem32[scratch] = t0
			a0 = 40
			a1 := scratch
			invoke combat.ring_of_recoil_apply
			if r0 ~= 3 then
				r0 = 95
				goto .done
			end
			t0 = mem32[scratch]
			if t0 ~= 40 then
				r0 = 96
				goto .done
			end

			// ================================================================
			// 5. T-16: Saradomin Brew & Super Restore
			// ================================================================
			a0 = 99
			invoke combat.sara_brew_heal
			if r0 ~= 16 then
				r0 = 100
				goto .done
			end

			a0 = 99
			invoke combat.sara_brew_def_boost
			if r0 ~= 21 then
				r0 = 101
				goto .done
			end

			a0 = 99
			invoke combat.sara_brew_drain
			if r0 ~= 88 then
				r0 = 102
				goto .done
			end

			a0 = 2
			invoke combat.sara_brew_drain
			if r0 ~= 1 then
				r0 = 103
				goto .done
			end

			a0 = 99
			invoke combat.super_restore_amount
			if r0 ~= 32 then
				r0 = 104
				goto .done
			end

			// All tests passed!
			a0 = io.STDOUT_FD
			addr.near @a1, msg_pass
			a2 = MSG_PASS_LEN
			invoke io.write_all
			t0 = MSG_PASS_LEN
			if r0 ~= t0 then
				r0 = 110
				goto .done
			end
			r0 = 0

		.done:
			// Preserve exit code across vm.free
			scratch := r0
			a0 := arena
			movi @a1, ARENA_BYTES
			invoke vm.free
			r0 := scratch

		.done_nofree:
		end
		ret
	end

emit combat.text
emit prayer.text
emit vm.text
emit io.text

align host.PAGE_SIZE
text_end:
	emit host.footer
mem_end:
