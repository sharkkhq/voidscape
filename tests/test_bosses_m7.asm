// tests/test_bosses_m7.asm — Milestone M7-B Verification Executable
// Proves bit-exact December 2009 Drop Table Engine & Boss Encounter State Machines:
//   1. Fight Cave 63-Wave [31, 15, 7, 3, 1] generator (waves 1, 7, 31, 62, 63) +
//      TzTok-Jad 50% healer spawn & 100%-heal respawn cycle
//   2. Barrows Chest (6 brothers -> 7 rolls & 1/102, RP clamp 880/1012),
//      Gem/Mega-Rare RoW compression (128->65, 128->15), weighted roll,
//      Summoning Charm independent 10,000-basis roll, and 1-clue global cap
//   3. Tormented Demon: 75% Fire Shield (40->10), Darklight 100-tick disable (40->40),
//      >= 31 dmg overhead prayer switch, and 100-tick shield reactivation
//   4. Corporeal Beast non-spear halving (50->25, spear 50->50) &
//      Wilderness Revenant <= 50% heal + 15-tick cooldown + finite heal charges

import "std/host_exe.asm" as host
import "std/os/io.asm" as io
import "std/os/vm.asm" as vm
import "build/gen/engine/npc/drops.hydro.asm" as drops
import "build/gen/engine/npc/bosses.hydro.asm" as bosses

// Compile-time struct & constant invariants
assert drops.DropEntry.SIZE == 12
assert drops.CHARM_NONE == 0
assert drops.CHARM_GOLD == 1
assert drops.CHARM_GREEN == 2
assert drops.CHARM_CRIMSON == 3
assert drops.CHARM_BLUE == 4
assert drops.GEM_SLOTS_BASE == 128
assert drops.GEM_SLOTS_ROW == 65
assert drops.MEGA_SLOTS_BASE == 128
assert drops.MEGA_SLOTS_ROW == 15

assert bosses.WaveSpawns.SIZE == 6
assert bosses.JadState.SIZE == 8
assert bosses.TdState.SIZE == 12
assert bosses.RevState.SIZE == 8
assert bosses.STYLE_MELEE == 0
assert bosses.STYLE_RANGED == 1
assert bosses.STYLE_MAGIC == 2
assert bosses.JAD_MAX_HP == 250
assert bosses.TD_MAX_HP == 326
assert bosses.CORP_MAX_HP == 2000
assert bosses.REV_HEAL_COOLDOWN == 15

// Arena layout inside 4 KiB vm.alloc_rw region
ARENA_BYTES   = 4096
OFF_WAVE      = 0     // 6 B   (WaveSpawns)
OFF_JAD       = 16    // 8 B   (JadState)
OFF_TD        = 32    // 12 B  (TdState)
OFF_REV       = 48    // 8 B   (RevState)
OFF_ENTRIES   = 64    // 36 B  (3 x DropEntry)

org host.ORG_BASE

emit host.header_wx(entry=host._start, text_end=text_end, mem_end=mem_end)
emit host.start_main(entry_fn=main)

msg_pass:
	byte "[PASS] test_bosses_m7\n"
msg_pass_end:
	MSG_PASS_LEN = 22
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
		let arena @ abi.s0, p0 @ abi.s1, p1 @ abi.s2, cnt @ abi.s3, scratch @ abi.s4

		frame save abi.lr, abi.s0, abi.s1, abi.s2, abi.s3, abi.s4, align 16
			// Allocate 4 KiB RW arena via std/os/vm.asm
			movi @a0, ARENA_BYTES
			invoke vm.alloc_rw
			if r0 == 0 then
				r0 = 1
				goto .done_nofree
			end
			arena := r0

			// ================================================================
			// 1. Fight Cave 63-Wave Generator & TzTok-Jad Healer Cycle
			// ================================================================
			p0 := arena
			p0 += OFF_WAVE

			// Wave 0 -> invalid (false)
			a0 = 0
			a1 := p0
			invoke bosses.fight_cave_generate_wave
			if r0 ~= 0 then
				r0 = 10
				goto .done
			end

			// Wave 64 -> invalid (false)
			a0 = 64
			a1 := p0
			invoke bosses.fight_cave_generate_wave
			if r0 ~= 0 then
				r0 = 11
				goto .done
			end

			// Wave 1 -> 1 Tz-Kih
			a0 = 1
			a1 := p0
			invoke bosses.fight_cave_generate_wave
			if r0 ~= 1 then
				r0 = 12
				goto .done
			end
			t0 = mem8[p0 + bosses.WaveSpawns.tz_kih]
			if t0 ~= 1 then
				r0 = 13
				goto .done
			end
			t0 = mem8[p0 + bosses.WaveSpawns.ket_zek]
			if t0 ~= 0 then
				r0 = 14
				goto .done
			end

			// Wave 7 -> 1 Tok-Xil
			a0 = 7
			a1 := p0
			invoke bosses.fight_cave_generate_wave
			if r0 ~= 1 then
				r0 = 15
				goto .done
			end
			t0 = mem8[p0 + bosses.WaveSpawns.tok_xil]
			if t0 ~= 1 then
				r0 = 16
				goto .done
			end
			t0 = mem8[p0 + bosses.WaveSpawns.tz_kih]
			if t0 ~= 0 then
				r0 = 17
				goto .done
			end

			// Wave 31 -> 1 Ket-Zek
			a0 = 31
			a1 := p0
			invoke bosses.fight_cave_generate_wave
			if r0 ~= 1 then
				r0 = 18
				goto .done
			end
			t0 = mem8[p0 + bosses.WaveSpawns.ket_zek]
			if t0 ~= 1 then
				r0 = 19
				goto .done
			end
			t0 = mem8[p0 + bosses.WaveSpawns.yt_mejkot]
			if t0 ~= 0 then
				r0 = 20
				goto .done
			end

			// Wave 62 -> 2 Ket-Zek
			a0 = 62
			a1 := p0
			invoke bosses.fight_cave_generate_wave
			if r0 ~= 1 then
				r0 = 21
				goto .done
			end
			t0 = mem8[p0 + bosses.WaveSpawns.ket_zek]
			if t0 ~= 2 then
				r0 = 22
				goto .done
			end
			t0 = mem8[p0 + bosses.WaveSpawns.jad]
			if t0 ~= 0 then
				r0 = 23
				goto .done
			end

			// Wave 63 -> 1 TzTok-Jad
			a0 = 63
			a1 := p0
			invoke bosses.fight_cave_generate_wave
			if r0 ~= 1 then
				r0 = 24
				goto .done
			end
			t0 = mem8[p0 + bosses.WaveSpawns.jad]
			if t0 ~= 1 then
				r0 = 25
				goto .done
			end
			t0 = mem8[p0 + bosses.WaveSpawns.ket_zek]
			if t0 ~= 0 then
				r0 = 26
				goto .done
			end

			// TzTok-Jad 50% healer spawn & 100%-heal respawn cycle
			p0 := arena
			p0 += OFF_JAD
			a0 := p0
			invoke bosses.jad_init

			// 250 -> 126 (> 50%): no healers
			a0 := p0
			a1 = 124
			invoke bosses.jad_on_damage
			if r0 ~= 0 then
				r0 = 27
				goto .done
			end

			// 126 -> 125 (== 50%): spawns 4 healers
			a0 := p0
			a1 = 1
			invoke bosses.jad_on_damage
			if r0 ~= 4 then
				r0 = 28
				goto .done
			end
			t0 = mem8[p0 + bosses.JadState.healers_spawned]
			if t0 ~= 1 then
				r0 = 29
				goto .done
			end

			// 125 -> 100: already spawned -> 0
			a0 := p0
			a1 = 25
			invoke bosses.jad_on_damage
			if r0 ~= 0 then
				r0 = 30
				goto .done
			end

			// Partial heal 100 -> 200 (< 250): healers_spawned stays 1
			a0 := p0
			a1 = 100
			invoke bosses.jad_on_heal
			t0 = mem8[p0 + bosses.JadState.healers_spawned]
			if t0 ~= 1 then
				r0 = 31
				goto .done
			end

			// Drop back below 50% (200 -> 120): no respawn since didn't hit 100%
			a0 := p0
			a1 = 80
			invoke bosses.jad_on_damage
			if r0 ~= 0 then
				r0 = 32
				goto .done
			end

			// Full heal 120 -> 250: resets healers_spawned = 0, healed_to_full = 1
			a0 := p0
			a1 = 200
			invoke bosses.jad_on_heal
			t0 = mem16[p0 + bosses.JadState.hp]
			if t0 ~= 250 then
				r0 = 33
				goto .done
			end
			t0 = mem8[p0 + bosses.JadState.healers_spawned]
			if t0 ~= 0 then
				r0 = 34
				goto .done
			end
			t0 = mem8[p0 + bosses.JadState.healed_to_full]
			if t0 ~= 1 then
				r0 = 35
				goto .done
			end

			// Crossing <= 50% again (250 -> 120) respawns 4 healers!
			a0 := p0
			a1 = 130
			invoke bosses.jad_on_damage
			if r0 ~= 4 then
				r0 = 36
				goto .done
			end

			// Edge case: Jad starting <= 50% HP (hp=100, healers_spawned=0) + u32::MAX heal overflow check
			a0 := p0
			invoke bosses.jad_init
			t0 = 100
			mem16[p0 + bosses.JadState.hp] = t0
			a0 := p0
			a1 = 10
			invoke bosses.jad_on_damage
			if r0 ~= 4 then
				r0 = 37
				goto .done
			end
			a0 := p0
			movi @a1, 0xFFFFFFFF
			invoke bosses.jad_on_heal
			t0 = mem16[p0 + bosses.JadState.hp]
			if t0 ~= 250 then
				r0 = 38
				goto .done
			end

			// ================================================================
			// 2. Barrows Chest, Gem/Mega-Rare RoW, Weighted Roll, Charms, Clue
			// ================================================================
			// Barrows: 6 brothers -> 7 rolls, denom 102; clamped above 6
			a0 = 6
			invoke drops.barrows_chest_rolls
			if r0 ~= 7 then
				r0 = 40
				goto .done
			end
			a0 = 9
			invoke drops.barrows_chest_rolls
			if r0 ~= 7 then
				r0 = 41
				goto .done
			end
			a0 = 6
			invoke drops.barrows_unique_denom
			if r0 ~= 102 then
				r0 = 42
				goto .done
			end
			a0 = 0
			invoke drops.barrows_unique_denom
			if r0 ~= 450 then
				r0 = 43
				goto .done
			end
			movi @a0, 880
			invoke drops.barrows_clamp_rp
			movi @t0, 880
			if r0 ~= t0 then
				r0 = 44
				goto .done
			end
			movi @a0, 1500
			invoke drops.barrows_clamp_rp
			movi @t0, 1012
			if r0 ~= t0 then
				r0 = 45
				goto .done
			end

			// Gem & Mega-Rare RoW compression (128->65, 128->15)
			a0 = 0
			invoke drops.drop_gem_table_denom
			if r0 ~= 128 then
				r0 = 46
				goto .done
			end
			a0 = 1
			invoke drops.drop_gem_table_denom
			if r0 ~= 65 then
				r0 = 47
				goto .done
			end
			a0 = 0
			invoke drops.drop_mega_rare_denom
			if r0 ~= 128 then
				r0 = 48
				goto .done
			end
			a0 = 1
			invoke drops.drop_mega_rare_denom
			if r0 ~= 15 then
				r0 = 49
				goto .done
			end

			// Weighted drop table roll: weights [20, 30, 50]
			p0 := arena
			p0 += OFF_ENTRIES
			t0 = 1001
			mem32[p0 + 0 + drops.DropEntry.item_id] = t0
			t0 = 1
			mem16[p0 + 0 + drops.DropEntry.qty_min] = t0
			mem16[p0 + 0 + drops.DropEntry.qty_max] = t0
			t0 = 20
			mem32[p0 + 0 + drops.DropEntry.weight] = t0

			t0 = 1002
			mem32[p0 + 12 + drops.DropEntry.item_id] = t0
			t0 = 1
			mem16[p0 + 12 + drops.DropEntry.qty_min] = t0
			mem16[p0 + 12 + drops.DropEntry.qty_max] = t0
			t0 = 30
			mem32[p0 + 12 + drops.DropEntry.weight] = t0

			t0 = 1003
			mem32[p0 + 24 + drops.DropEntry.item_id] = t0
			t0 = 1
			mem16[p0 + 24 + drops.DropEntry.qty_min] = t0
			mem16[p0 + 24 + drops.DropEntry.qty_max] = t0
			t0 = 50
			mem32[p0 + 24 + drops.DropEntry.weight] = t0

			// rng=19 -> index 0
			a0 := p0
			a1 = 3
			a2 = 100
			a3 = 19
			invoke drops.drop_roll_weighted
			if r0 ~= 0 then
				r0 = 50
				goto .done
			end
			// rng=20 -> index 1
			a0 := p0
			a1 = 3
			a2 = 100
			a3 = 20
			invoke drops.drop_roll_weighted
			if r0 ~= 1 then
				r0 = 51
				goto .done
			end
			// rng=50 -> index 2
			a0 := p0
			a1 = 3
			a2 = 100
			a3 = 50
			invoke drops.drop_roll_weighted
			if r0 ~= 2 then
				r0 = 52
				goto .done
			end
			// total_weight=128, rng=120 -> -1 (empty slot)
			a0 := p0
			a1 = 3
			a2 = 128
			a3 = 120
			invoke drops.drop_roll_weighted
			if r0 >=s 0 then
				r0 = 53
				goto .done
			end

			// Summoning Charm independent 10,000-basis roll (Waterfiend: 900/500/7900/200)
			movi @a0, 900
			movi @a1, 500
			movi @a2, 7900
			movi @a3, 200
			movi @a4, 0
			invoke drops.drop_roll_charm
			if r0 ~= drops.CHARM_GOLD then
				r0 = 54
				goto .done
			end

			movi @a0, 900
			movi @a1, 500
			movi @a2, 7900
			movi @a3, 200
			movi @a4, 900
			invoke drops.drop_roll_charm
			if r0 ~= drops.CHARM_GREEN then
				r0 = 55
				goto .done
			end

			movi @a0, 900
			movi @a1, 500
			movi @a2, 7900
			movi @a3, 200
			movi @a4, 1400
			invoke drops.drop_roll_charm
			if r0 ~= drops.CHARM_CRIMSON then
				r0 = 56
				goto .done
			end

			movi @a0, 900
			movi @a1, 500
			movi @a2, 7900
			movi @a3, 200
			movi @a4, 9300
			invoke drops.drop_roll_charm
			if r0 ~= drops.CHARM_BLUE then
				r0 = 57
				goto .done
			end

			movi @a0, 900
			movi @a1, 500
			movi @a2, 7900
			movi @a3, 200
			movi @a4, 9500
			invoke drops.drop_roll_charm
			if r0 ~= drops.CHARM_NONE then
				r0 = 58
				goto .done
			end

			// 1-clue global ownership cap
			a0 = 0
			invoke drops.drop_can_receive_clue
			if r0 ~= 1 then
				r0 = 59
				goto .done
			end
			a0 = 1
			invoke drops.drop_can_receive_clue
			if r0 ~= 0 then
				r0 = 60
				goto .done
			end

			// ================================================================
			// 3. Tormented Demon: 75% Shield, Darklight 100-tick, >=31 Switch
			// ================================================================
			p0 := arena
			p0 += OFF_TD
			a0 := p0
			a1 = bosses.STYLE_MAGIC
			a2 = bosses.STYLE_RANGED
			invoke bosses.td_init

			// Overhead prayer negates matching style (Magic -> 0)
			a0 := p0
			a1 = bosses.STYLE_MAGIC
			a2 = 40
			a3 = 0
			invoke bosses.td_on_hit
			if r0 ~= 0 then
				r0 = 70
				goto .done
			end

			// Active Fire Shield reduces 40 -> 10
			a0 := p0
			a1 = bosses.STYLE_MELEE
			a2 = 40
			a3 = 0
			invoke bosses.td_on_hit
			if r0 ~= 10 then
				r0 = 71
				goto .done
			end
			t0 = mem16[p0 + bosses.TdState.hp]
			movi @t1, 316
			if t0 ~= t1 then
				r0 = 72
				goto .done
			end

			// Darklight hit (raw 16 -> 4 through shield) disables shield for 100 ticks
			a0 := p0
			a1 = bosses.STYLE_MELEE
			a2 = 16
			a3 = 1
			invoke bosses.td_on_hit
			if r0 ~= 4 then
				r0 = 73
				goto .done
			end
			t0 = mem16[p0 + bosses.TdState.shield_off_ticks]
			if t0 ~= 100 then
				r0 = 74
				goto .done
			end

			// With shield disabled, 40 -> 40, and cum_dmg (14 + 40 = 54 >= 31) switches prayer to MELEE
			a0 := p0
			a1 = bosses.STYLE_MELEE
			a2 = 40
			a3 = 0
			invoke bosses.td_on_hit
			if r0 ~= 40 then
				r0 = 75
				goto .done
			end
			t0 = mem8[p0 + bosses.TdState.pray_style]
			if t0 ~= bosses.STYLE_MELEE then
				r0 = 76
				goto .done
			end
			t0 = mem16[p0 + bosses.TdState.cum_dmg]
			if t0 ~= 0 then
				r0 = 77
				goto .done
			end

			// Melee is now negated by overhead prayer
			a0 := p0
			a1 = bosses.STYLE_MELEE
			a2 = 40
			a3 = 0
			invoke bosses.td_on_hit
			if r0 ~= 0 then
				r0 = 78
				goto .done
			end

			// Advance 100 ticks -> Fire Shield reactivates (40 -> 10)
			cnt = 100
		.td_loop:
			a0 := p0
			invoke bosses.td_tick
			cnt -= 1
			if cnt ~= 0 then
				goto .td_loop
			end

			t0 = mem16[p0 + bosses.TdState.shield_off_ticks]
			if t0 ~= 0 then
				r0 = 79
				goto .done
			end

			a0 := p0
			a1 = bosses.STYLE_RANGED
			a2 = 40
			a3 = 0
			invoke bosses.td_on_hit
			if r0 ~= 10 then
				r0 = 80
				goto .done
			end

			// Edge case: td_on_hit when td.hp == 0 returns 0
			t0 = 0
			mem16[p0 + bosses.TdState.hp] = t0
			a0 := p0
			a1 = bosses.STYLE_RANGED
			a2 = 40
			a3 = 1
			invoke bosses.td_on_hit
			if r0 ~= 0 then
				r0 = 81
				goto .done
			end

			// ================================================================
			// 4. Corporeal Beast Non-Spear Halving & Revenant Heal + 15-Tick CD
			// ================================================================
			// Corporeal Beast: non-spear 50 -> 25, spear 50 -> 50
			a0 = 50
			a1 = 0
			invoke bosses.corp_apply_weapon_damage
			if r0 ~= 25 then
				r0 = 85
				goto .done
			end
			a0 = 50
			a1 = 1
			invoke bosses.corp_apply_weapon_damage
			if r0 ~= 50 then
				r0 = 86
				goto .done
			end

			// Revenant: max_hp=100, heals_left=2
			p0 := arena
			p0 += OFF_REV
			a0 := p0
			a1 = 100
			a2 = 2
			invoke bosses.rev_init

			// Above 50% (hp=51) and overhealed (hp=120 > max_hp=100) -> no heal
			t0 = 120
			mem16[p0 + bosses.RevState.hp] = t0
			a0 := p0
			invoke bosses.rev_try_heal
			if r0 ~= 0 then
				r0 = 87
				goto .done
			end
			t0 = 51
			mem16[p0 + bosses.RevState.hp] = t0
			a0 := p0
			invoke bosses.rev_try_heal
			if r0 ~= 0 then
				r0 = 87
				goto .done
			end

			// At 50% (hp=50) -> heals 25 (hp=75), heal_cd=15, heals_left=1
			t0 = 50
			mem16[p0 + bosses.RevState.hp] = t0
			a0 := p0
			invoke bosses.rev_try_heal
			if r0 ~= 25 then
				r0 = 88
				goto .done
			end
			t0 = mem16[p0 + bosses.RevState.hp]
			if t0 ~= 75 then
				r0 = 89
				goto .done
			end
			t0 = mem8[p0 + bosses.RevState.heal_cd]
			if t0 ~= 15 then
				r0 = 90
				goto .done
			end
			t0 = mem8[p0 + bosses.RevState.heals_left]
			if t0 ~= 1 then
				r0 = 91
				goto .done
			end

			// Drop back below 50% (hp=40) while on cooldown -> no heal
			t0 = 40
			mem16[p0 + bosses.RevState.hp] = t0
			a0 := p0
			invoke bosses.rev_try_heal
			if r0 ~= 0 then
				r0 = 92
				goto .done
			end

			// Tick 14 times (heal_cd == 1) -> still on cooldown
			cnt = 14
		.rev_loop14:
			a0 := p0
			invoke bosses.rev_tick
			cnt -= 1
			if cnt ~= 0 then
				goto .rev_loop14
			end
			a0 := p0
			invoke bosses.rev_try_heal
			if r0 ~= 0 then
				r0 = 93
				goto .done
			end

			// Tick 1 more time (heal_cd == 0) -> heals 25 (hp=65), heals_left=0
			a0 := p0
			invoke bosses.rev_tick
			a0 := p0
			invoke bosses.rev_try_heal
			if r0 ~= 25 then
				r0 = 94
				goto .done
			end
			t0 = mem16[p0 + bosses.RevState.hp]
			if t0 ~= 65 then
				r0 = 95
				goto .done
			end
			t0 = mem8[p0 + bosses.RevState.heals_left]
			if t0 ~= 0 then
				r0 = 96
				goto .done
			end

			// Tick 15 times -> out of heal charges -> no heal even at hp=40
			cnt = 15
		.rev_loop15:
			a0 := p0
			invoke bosses.rev_tick
			cnt -= 1
			if cnt ~= 0 then
				goto .rev_loop15
			end
			t0 = 40
			mem16[p0 + bosses.RevState.hp] = t0
			a0 := p0
			invoke bosses.rev_try_heal
			if r0 ~= 0 then
				r0 = 97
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

emit drops.text
emit bosses.text
emit vm.text
emit io.text

align host.PAGE_SIZE
text_end:
	emit host.footer
mem_end:
