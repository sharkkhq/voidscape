// tests/test_common_m0.asm — Milestone M0 native verification suite for common/types.hydro and engine/sim/xp.hydro

import "std/host_exe.asm" as host
import "std/os/io.asm" as io
import "build/gen/common/types.hydro.asm" as types
import "build/gen/engine/sim/xp.hydro.asm" as xp

// Compile-time layout & constant invariants
assert types.WorldTile.SIZE == 4
assert types.EntityHandle.SIZE == 4
assert types.ItemStack.SIZE == 8
assert types.WireHeader.SIZE == 4
assert types.SKILL_COUNT == 24
assert types.EQUIP_SLOT_COUNT == 11
assert types.CLIP_WALK_BLOCKED == (types.CLIP_GROUND | types.CLIP_GROUND_DECOR | types.CLIP_LOC)
assert xp.CombatStats.SIZE == 8
assert xp.MAX_SKILL_XP_TENTHS == 2000000000

org host.ORG_BASE

emit host.header_wx(entry=host._start, text_end=text_end, mem_end=mem_end)
emit host.start_main(entry_fn=main)

// ---- CombatStats fixtures (atk, str, def, hp, pray, rng, mag, summ) ----
align 8
stats_fresh:
	byte 1, 1, 1, 10, 1, 1, 1, 1
stats_max_nosumm:
	byte 99, 99, 99, 99, 99, 1, 1, 1
stats_max_2009:
	byte 99, 99, 99, 99, 99, 99, 99, 99
stats_96summ_98pray:
	byte 99, 99, 99, 99, 98, 99, 99, 96
stats_ranged_pure:
	byte 1, 1, 1, 99, 1, 99, 1, 1
stats_magic_pure:
	byte 1, 1, 1, 99, 1, 1, 99, 1

msg_pass:
	byte "[PASS] test_common_m0\n"
msg_pass_end:
	MSG_PASS_LEN = 22
	assert (msg_pass_end - msg_pass) == MSG_PASS_LEN

contract main
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0
	clobbers  abi.volatile_gp, abi.lr, flags
	stack_max 64
	stack_net 0
end

align 16
main:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2
		let r0 @ abi.ret0, r1 @ abi.ret1
		let saved @ abi.s0, t0 @ abi.t0

		frame save abi.lr, abi.s0, align 16
			// ---- 1. WorldTile pack/unpack & region_id ----
			a0 = 3222
			a1 = 3218
			a2 = 0
			invoke types.tile_pack
			saved = r0

			a0 = saved
			invoke types.tile_x
			if r0 ~= 3222 then
				r0 = 1
				goto .done
			end

			a0 = saved
			invoke types.tile_y
			if r0 ~= 3218 then
				r0 = 2
				goto .done
			end

			a0 = saved
			invoke types.tile_plane
			if r0 ~= 0 then
				r0 = 3
				goto .done
			end

			a0 = 16383
			a1 = 16383
			a2 = 3
			invoke types.tile_pack
			saved = r0

			a0 = saved
			invoke types.tile_x
			t0 = 16383
			if r0 ~= t0 then
				r0 = 4
				goto .done
			end

			a0 = saved
			invoke types.tile_y
			t0 = 16383
			if r0 ~= t0 then
				r0 = 5
				goto .done
			end

			a0 = saved
			invoke types.tile_plane
			if r0 ~= 3 then
				r0 = 6
				goto .done
			end

			// Lumbridge region_id(3222, 3218) == (50 << 8) | 50 == 12850
			a0 = 3222
			a1 = 3218
			invoke types.region_id
			t0 = 12850
			if r0 ~= t0 then
				r0 = 7
				goto .done
			end

			// ---- 2. EntityHandle pack/unpack ----
			a0 = 0x1234
			a1 = 0x0567
			invoke types.handle_make
			saved = r0

			a0 = saved
			invoke types.handle_gen
			t0 = 0x1234
			if r0 ~= t0 then
				r0 = 8
				goto .done
			end

			a0 = saved
			invoke types.handle_idx
			if r0 ~= 0x0567 then
				r0 = 9
				goto .done
			end

			// ---- 3. T-01: XP table & inverse binary search ----
			a0 = 0
			invoke xp.xp_for_level
			if r0 ~= 0 then
				r0 = 10
				goto .done
			end

			a0 = 1
			invoke xp.xp_for_level
			if r0 ~= 0 then
				r0 = 11
				goto .done
			end

			a0 = 2
			invoke xp.xp_for_level
			if r0 ~= 83 then
				r0 = 12
				goto .done
			end

			a0 = 10
			invoke xp.xp_for_level
			if r0 ~= 1154 then
				r0 = 13
				goto .done
			end

			a0 = 70
			invoke xp.xp_for_level
			movi @t0, 737627
			if r0 ~= t0 then
				r0 = 14
				goto .done
			end

			a0 = 92
			invoke xp.xp_for_level
			movi @t0, 6517253
			if r0 ~= t0 then
				r0 = 15
				goto .done
			end

			a0 = 99
			invoke xp.xp_for_level
			movi @t0, 13034431
			if r0 ~= t0 then
				r0 = 16
				goto .done
			end

			a0 = 120
			invoke xp.xp_for_level
			movi @t0, 13034431
			if r0 ~= t0 then
				r0 = 17
				goto .done
			end

			a0 = 0
			invoke xp.level_for_xp
			if r0 ~= 1 then
				r0 = 18
				goto .done
			end

			a0 = 82
			invoke xp.level_for_xp
			if r0 ~= 1 then
				r0 = 19
				goto .done
			end

			a0 = 83
			invoke xp.level_for_xp
			if r0 ~= 2 then
				r0 = 20
				goto .done
			end

			a0 = 1153
			invoke xp.level_for_xp
			if r0 ~= 9 then
				r0 = 21
				goto .done
			end

			a0 = 1154
			invoke xp.level_for_xp
			if r0 ~= 10 then
				r0 = 22
				goto .done
			end

			movi @a0, 13034430
			invoke xp.level_for_xp
			if r0 ~= 98 then
				r0 = 23
				goto .done
			end

			movi @a0, 13034431
			invoke xp.level_for_xp
			if r0 ~= 99 then
				r0 = 24
				goto .done
			end

			movi @a0, 200000000
			invoke xp.level_for_xp
			if r0 ~= 99 then
				r0 = 25
				goto .done
			end

			// ---- 4. T-02: December 2009 Combat Level Formula ----
			addr.near @a0, stats_fresh
			invoke xp.combat_level_base
			if r0 ~= 3 then
				r0 = 30
				goto .done
			end

			addr.near @a0, stats_fresh
			invoke xp.combat_level_summoning
			if r0 ~= 3 then
				r0 = 31
				goto .done
			end

			addr.near @a0, stats_max_nosumm
			invoke xp.combat_level_base
			if r0 ~= 126 then
				r0 = 32
				goto .done
			end

			addr.near @a0, stats_max_nosumm
			invoke xp.combat_level_summoning
			if r0 ~= 126 then
				r0 = 33
				goto .done
			end

			addr.near @a0, stats_max_2009
			invoke xp.combat_level_base
			if r0 ~= 126 then
				r0 = 34
				goto .done
			end

			addr.near @a0, stats_max_2009
			invoke xp.combat_level_summoning
			if r0 ~= 138 then
				r0 = 35
				goto .done
			end

			addr.near @a0, stats_96summ_98pray
			invoke xp.combat_level_summoning
			if r0 ~= 138 then
				r0 = 36
				goto .done
			end

			addr.near @a0, stats_ranged_pure
			invoke xp.combat_level_base
			if r0 ~= 73 then
				r0 = 37
				goto .done
			end

			addr.near @a0, stats_magic_pure
			invoke xp.combat_level_base
			if r0 ~= 73 then
				r0 = 38
				goto .done
			end

			// ---- 5. stat_random_threshold boundary checks ----
			a0 = 1
			a1 = 10
			a2 = 100
			invoke xp.stat_random_threshold
			if r0 ~= 11 then
				r0 = 40
				goto .done
			end

			a0 = 99
			a1 = 10
			a2 = 100
			invoke xp.stat_random_threshold
			if r0 ~= 101 then
				r0 = 41
				goto .done
			end

			a0 = 50
			a1 = 0
			a2 = 98
			invoke xp.stat_random_threshold
			if r0 ~= 50 then
				r0 = 42
				goto .done
			end

			a0 = 99
			a1 = 64
			a2 = 512
			invoke xp.stat_random_threshold
			if r0 ~= 256 then
				r0 = 43
				goto .done
			end

			a0 = 1
			a1 = 0
			a2 = 0
			invoke xp.stat_random_threshold
			if r0 ~= 1 then
				r0 = 44
				goto .done
			end

			a0 = 0
			a1 = 10
			a2 = 100
			invoke xp.stat_random_threshold
			if r0 ~= 11 then
				r0 = 45
				goto .done
			end

			// ---- 6. hit_chance_num_den & roll_hit_check edge cases ----
			// A == 0, D == 0 -> (0, 2), always miss
			a0 = 0
			a1 = 0
			invoke xp.hit_chance_num_den
			if r0 ~= 0 then
				r0 = 50
				goto .done
			end
			if r1 ~= 2 then
				r0 = 51
				goto .done
			end

			a0 = 0
			a1 = 0
			a2 = 0
			invoke xp.roll_hit_check
			if r0 ~= 0 then
				r0 = 52
				goto .done
			end

			// A == 0, D == 100 -> always miss
			a0 = 0
			a1 = 100
			a2 = 0
			invoke xp.roll_hit_check
			if r0 ~= 0 then
				r0 = 53
				goto .done
			end

			// A == D (10, 10) -> (10, 22) < 0.5
			a0 = 10
			a1 = 10
			invoke xp.hit_chance_num_den
			if r0 ~= 10 then
				r0 = 54
				goto .done
			end
			if r1 ~= 22 then
				r0 = 55
				goto .done
			end

			a0 = 10
			a1 = 10
			a2 = 0
			invoke xp.roll_hit_check
			if r0 ~= 1 then
				r0 = 56
				goto .done
			end

			a0 = 10
			a1 = 10
			a2 = 1
			a2 <<= 63
			invoke xp.roll_hit_check
			if r0 ~= 0 then
				r0 = 57
				goto .done
			end

			// A == D + 1 (11, 10) -> (12, 24) == exact 0.5
			a0 = 11
			a1 = 10
			invoke xp.hit_chance_num_den
			if r0 ~= 12 then
				r0 = 58
				goto .done
			end
			if r1 ~= 24 then
				r0 = 59
				goto .done
			end

			a0 = 11
			a1 = 10
			a2 = 1
			a2 <<= 63
			a2 -= 1
			invoke xp.roll_hit_check
			if r0 ~= 1 then
				r0 = 60
				goto .done
			end

			a0 = 11
			a1 = 10
			a2 = 1
			a2 <<= 63
			invoke xp.roll_hit_check
			if r0 ~= 0 then
				r0 = 61
				goto .done
			end

			// A >> D (10000, 10) -> (19990, 20002)
			a0 = 10000
			a1 = 10
			invoke xp.hit_chance_num_den
			t0 = 19990
			if r0 ~= t0 then
				r0 = 62
				goto .done
			end
			t0 = 20002
			if r1 ~= t0 then
				r0 = 63
				goto .done
			end

			a0 = 10000
			a1 = 10
			a2 = 1
			a2 <<= 63
			invoke xp.roll_hit_check
			if r0 ~= 1 then
				r0 = 64
				goto .done
			end

			a0 = 10000
			a1 = 10
			a2 = 0
			a2 -= 1
			invoke xp.roll_hit_check
			if r0 ~= 0 then
				r0 = 65
				goto .done
			end

			// Large rolls (100,000+ and > 2^32) must not overflow u64 or lose uniformity
			movi @a0, 150000
			movi @a1, 150000
			a2 = 1
			a2 <<= 63
			invoke xp.roll_hit_check
			if r0 ~= 0 then
				r0 = 66
				goto .done
			end

			movi @a0, 5000000000
			movi @a1, 5000000000
			a2 = 1
			a2 <<= 62
			invoke xp.roll_hit_check
			if r0 ~= 1 then
				r0 = 67
				goto .done
			end

			movi @a0, 5000000000
			movi @a1, 5000000000
			a2 = 1
			a2 <<= 63
			invoke xp.roll_hit_check
			if r0 ~= 0 then
				r0 = 68
				goto .done
			end

			// Extreme u64::MAX rolls must clamp cleanly without u64 shift wraparound
			a0 = 0
			a0 -= 1
			a1 = 0
			invoke xp.hit_chance_num_den
			if r1 == 0 then
				r0 = 69
				goto .done
			end
			if r0 >=u r1 then
				r0 = 69
				goto .done
			end

			// ---- All tests passed: print banner & exit 0 ----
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
		end
		ret
	end

emit types.text
emit xp.text
emit io.text

align host.PAGE_SIZE
text_end:
	emit host.footer
mem_end:
