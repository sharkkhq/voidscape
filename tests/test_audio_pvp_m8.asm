// tests/test_audio_pvp_m8.asm — Milestone M8-A Verification Executable
// Proves:
//   1. 32-voice pure-integer Q15/Q16 spatial audio mixer (audio/mixer.hydro):
//      - silence when empty
//      - RS2 Chebyshev spatial attenuation (dist=0 > dist=7 > dist=16 == 0)
//      - stereo panning (East -> R > L, West -> L > R)
//      - multi-voice saturating clamp to +32767 / -32768 without wrap
//      - 32-voice slot cap (33rd voice returns -1)
//   2. 2009 PvP/BH Worlds, EP Hotzones, Pre-Feb 2011 Gravestones & Brawling Gloves (engine/sim/pvp.hydro):
//      - PvP/BH combat bracket delta & attackability
//      - EP accrual (75k P2P / 25k F2P risk, +25% hotzone / +10% coolzone, 0..100 clamp)
//      - Gravestone base timers (180..360s), Repair (-> 300s), Bless (<70 rejected, >=70 -> 3600s)
//      - Brawling Gloves (T-17): 1.0x / 1.5x / 4.0x Q2 multipliers + all 13 exact charge caps

import "std/host_exe.asm" as host
import "std/os/io.asm" as io
import "std/os/vm.asm" as vm
import "build/gen/audio/mixer.hydro.asm" as mixer
import "build/gen/engine/sim/pvp.hydro.asm" as pvp

// Compile-time struct & constant invariants
assert mixer.AudioVoice.SIZE == 48
assert mixer.AudioMixer.SIZE == 1552
assert mixer.MIXER_MAX_VOICES == 32
assert mixer.SFX_MAX_TILE_DIST == 15
assert pvp.EP_MIN_RISK_F2P == 25000
assert pvp.EP_MIN_RISK_P2P == 75000
assert pvp.GRAVE_REPAIR_SECS == 300
assert pvp.GRAVE_BLESS_SECS == 3600
assert pvp.BRAWL_COUNT == 13

// Arena layout inside 4 KiB vm.alloc_rw region
ARENA_BYTES = 4096
OFF_MIXER   = 0     // 1552 B (aligned 8)
OFF_PCM_POS = 1600  // 16 B (8 x i16 = +20000)
OFF_PCM_NEG = 1632  // 16 B (8 x i16 = -20000)
OFF_OUT_BUF = 1664  // 64 B (16 stereo frames = 32 x i16)
OFF_LR_OUT  = 1760  // 8 B  (2 x u32)

org host.ORG_BASE

emit host.header_wx(entry=host._start, text_end=text_end, mem_end=mem_end)
emit host.start_main(entry_fn=main)

msg_pass:
	byte "[PASS] test_audio_pvp_m8 (T-17)\n"
msg_pass_end:
	MSG_PASS_LEN = 32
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
		let arena @ abi.s0, mx @ abi.s1, pcm_pos @ abi.s2, pcm_neg @ abi.s3, out_buf @ abi.s4, lr_out @ abi.s5

		frame save abi.lr, abi.s0, abi.s1, abi.s2, abi.s3, abi.s4, abi.s5, align 16
			// Allocate 4 KiB RW arena via std/os/vm.asm
			movi @a0, ARENA_BYTES
			invoke vm.alloc_rw
			if r0 == 0 then
				r0 = 1
				goto .done_nofree
			end
			arena := r0
			mx := arena
			pcm_pos := arena
			pcm_pos += OFF_PCM_POS
			pcm_neg := arena
			pcm_neg += OFF_PCM_NEG
			out_buf := arena
			out_buf += OFF_OUT_BUF
			lr_out := arena
			lr_out += OFF_LR_OUT

			// Populate test PCM buffers: 8 samples of +20000 and 8 samples of -20000
			movi @t0, 20000
			mem16[pcm_pos + 0] = t0
			mem16[pcm_pos + 2] = t0
			mem16[pcm_pos + 4] = t0
			mem16[pcm_pos + 6] = t0
			mem16[pcm_pos + 8] = t0
			mem16[pcm_pos + 10] = t0
			mem16[pcm_pos + 12] = t0
			mem16[pcm_pos + 14] = t0

			// -20000 as 16-bit two's complement = 0xB1E0 (45536)
			movi @t0, 45536
			mem16[pcm_neg + 0] = t0
			mem16[pcm_neg + 2] = t0
			mem16[pcm_neg + 4] = t0
			mem16[pcm_neg + 6] = t0
			mem16[pcm_neg + 8] = t0
			mem16[pcm_neg + 10] = t0
			mem16[pcm_neg + 12] = t0
			mem16[pcm_neg + 14] = t0

			// ================================================================
			// 1. Audio Mixer: Silence when empty
			// ================================================================
			a0 := mx
			invoke mixer.mixer_init

			movi @t0, 0x1234
			mem16[out_buf + 0] = t0
			mem16[out_buf + 2] = t0
			mem16[out_buf + 4] = t0
			mem16[out_buf + 6] = t0

			a0 := mx
			a1 := out_buf
			a2 = 2
			invoke mixer.mixer_render_stereo_i16

			t0 = mem16[out_buf + 0]
			if t0 ~= 0 then
				r0 = 10
				goto .done
			end
			t0 = mem16[out_buf + 2]
			if t0 ~= 0 then
				r0 = 11
				goto .done
			end
			t0 = mem16[out_buf + 4]
			if t0 ~= 0 then
				r0 = 12
				goto .done
			end
			t0 = mem16[out_buf + 6]
			if t0 ~= 0 then
				r0 = 13
				goto .done
			end

			// ================================================================
			// 2. Audio Mixer: Spatial attenuation (dist=0 > dist=7 > dist=16 == 0)
			// ================================================================
			// dist=0: (dx=0, dy=0, base=32768) -> L=32768, R=32768
			a0 = 0
			a1 = 0
			movi @a2, 32768
			a3 := lr_out
			invoke mixer.mixer_calc_spatial_gains
			t0 = mem32[lr_out + 0]
			movi @t1, 32768
			if t0 ~= t1 then
				r0 = 14
				goto .done
			end
			t0 = mem32[lr_out + 4]
			if t0 ~= t1 then
				r0 = 15
				goto .done
			end

			// dist=7: (dx=0, dy=7, base=32768) -> 32768 * (16 - 7) / 16 = 18432
			a0 = 0
			a1 = 7
			movi @a2, 32768
			a3 := lr_out
			invoke mixer.mixer_calc_spatial_gains
			t0 = mem32[lr_out + 0]
			movi @t1, 18432
			if t0 ~= t1 then
				r0 = 16
				goto .done
			end
			t0 = mem32[lr_out + 4]
			if t0 ~= t1 then
				r0 = 17
				goto .done
			end

			// dist=16: (dx=16, dy=0, base=32768) -> L=0, R=0
			a0 = 16
			a1 = 0
			movi @a2, 32768
			a3 := lr_out
			invoke mixer.mixer_calc_spatial_gains
			t0 = mem32[lr_out + 0]
			if t0 ~= 0 then
				r0 = 18
				goto .done
			end
			t0 = mem32[lr_out + 4]
			if t0 ~= 0 then
				r0 = 19
				goto .done
			end

			// Edge case: dx = INT32_MIN (0x80000000) -> L=0, R=0 without abs overflow
			movi @a0, 0x80000000
			a1 = 0
			movi @a2, 32768
			a3 := lr_out
			invoke mixer.mixer_calc_spatial_gains
			t0 = mem32[lr_out + 0]
			if t0 ~= 0 then
				r0 = 19
				goto .done
			end
			t0 = mem32[lr_out + 4]
			if t0 ~= 0 then
				r0 = 19
				goto .done
			end

			// ================================================================
			// 3. Audio Mixer: Stereo panning (East -> R > L, West -> L > R)
			// ================================================================
			a0 := mx
			invoke mixer.mixer_init
			a0 := mx
			a1 = 100
			a2 = 100
			invoke mixer.mixer_set_listener

			// Sound to the East at (106, 100): dx = +6 -> R > L
			a0 := mx
			a1 := pcm_pos
			a2 = 8
			a3 = 106
			a4 = 100
			invoke mixer.mixer_play_sfx
			if r0 ~= 0 then
				r0 = 20
				goto .done
			end

			a0 := mx
			a1 := out_buf
			a2 = 1
			invoke mixer.mixer_render_stereo_i16
			t0 = mem16[out_buf + 0]
			t1 = mem16[out_buf + 2]
			if t0 == 0 then
				r0 = 21
				goto .done
			end
			if t1 <=u t0 then
				r0 = 22
				goto .done
			end

			// Sound to the West at (94, 100): dx = -6 -> L > R
			a0 := mx
			invoke mixer.mixer_init
			a0 := mx
			a1 = 100
			a2 = 100
			invoke mixer.mixer_set_listener

			a0 := mx
			a1 := pcm_pos
			a2 = 8
			a3 = 94
			a4 = 100
			invoke mixer.mixer_play_sfx
			if r0 ~= 0 then
				r0 = 23
				goto .done
			end

			a0 := mx
			a1 := out_buf
			a2 = 1
			invoke mixer.mixer_render_stereo_i16
			t0 = mem16[out_buf + 0]
			t1 = mem16[out_buf + 2]
			if t1 == 0 then
				r0 = 24
				goto .done
			end
			if t0 <=u t1 then
				r0 = 25
				goto .done
			end

			// ================================================================
			// 4. Audio Mixer: Multi-voice saturation clamping (+32767 / -32768)
			// ================================================================
			// Positive saturation: 3 voices x (+20000) = +60000 -> clamped to +32767
			a0 := mx
			invoke mixer.mixer_init

			a0 := mx
			a1 := pcm_pos
			a2 = 8
			a3 = 0
			a4 = 0
			invoke mixer.mixer_play_sfx
			a0 := mx
			a1 := pcm_pos
			a2 = 8
			a3 = 0
			a4 = 0
			invoke mixer.mixer_play_sfx
			a0 := mx
			a1 := pcm_pos
			a2 = 8
			a3 = 0
			a4 = 0
			invoke mixer.mixer_play_sfx

			a0 := mx
			a1 := out_buf
			a2 = 1
			invoke mixer.mixer_render_stereo_i16
			t0 = mem16[out_buf + 0]
			movi @t1, 32767
			if t0 ~= t1 then
				r0 = 26
				goto .done
			end
			t0 = mem16[out_buf + 2]
			if t0 ~= t1 then
				r0 = 27
				goto .done
			end

			// Negative saturation: 3 voices x (-20000) = -60000 -> clamped to -32768 (0x8000)
			a0 := mx
			invoke mixer.mixer_init

			a0 := mx
			a1 := pcm_neg
			a2 = 8
			a3 = 0
			a4 = 0
			invoke mixer.mixer_play_sfx
			a0 := mx
			a1 := pcm_neg
			a2 = 8
			a3 = 0
			a4 = 0
			invoke mixer.mixer_play_sfx
			a0 := mx
			a1 := pcm_neg
			a2 = 8
			a3 = 0
			a4 = 0
			invoke mixer.mixer_play_sfx

			a0 := mx
			a1 := out_buf
			a2 = 1
			invoke mixer.mixer_render_stereo_i16
			t0 = mem16[out_buf + 0]
			movi @t1, 0x8000
			if t0 ~= t1 then
				r0 = 28
				goto .done
			end
			t0 = mem16[out_buf + 2]
			if t0 ~= t1 then
				r0 = 29
				goto .done
			end

			// 32-voice cap: fill 32 slots, 33rd returns -1
			a0 := mx
			invoke mixer.mixer_init
			// Reuse lr_out as loop counter storage to avoid clobbering regs
			t0 = 0
			mem32[lr_out + 0] = t0
		.fill_voices:
			t0 = mem32[lr_out + 0]
			if t0 >=u 32 then
				goto .fill_voices_done
			end
			a0 := mx
			a1 := pcm_pos
			a2 = 8
			a3 = 0
			a4 = 0
			invoke mixer.mixer_play_sfx
			t0 = mem32[lr_out + 0]
			if r0 ~= t0 then
				r0 = 30
				goto .done
			end
			t0 += 1
			mem32[lr_out + 0] = t0
			goto .fill_voices
		.fill_voices_done:
			// 33rd voice must return -1 (0xFFFFFFFF as i32)
			a0 := mx
			a1 := pcm_pos
			a2 = 8
			a3 = 0
			a4 = 0
			invoke mixer.mixer_play_sfx
			movi @t0, -1
			// Compare low 32 bits via u32 store/load
			mem32[lr_out + 0] = r0
			mem32[lr_out + 4] = t0
			t0 = mem32[lr_out + 0]
			t1 = mem32[lr_out + 4]
			if t0 ~= t1 then
				r0 = 31
				goto .done
			end

			// 48.16 cursor_q16 >= (2^32 << 16): non-looping stops, looping wraps cleanly
			a0 := mx
			invoke mixer.mixer_init
			a0 := mx
			a1 := pcm_pos
			a2 = 8
			a3 = 0
			a4 = 0
			invoke mixer.mixer_play_sfx
			// Voice 0 starts at AudioMixer.voices (+16); cursor_q16 at +16 (+32 total), active at +32 (+48), looping at +33 (+49)
			movi @t0, 0x0001000000000000
			mem64[mx + 32] = t0
			a0 := mx
			a1 := out_buf
			a2 = 1
			invoke mixer.mixer_render_stereo_i16
			t0 = mem8[mx + 48]
			if t0 ~= 0 then
				r0 = 32
				goto .done
			end
			t0 = mem16[out_buf + 0]
			if t0 ~= 0 then
				r0 = 33
				goto .done
			end

			// Now looping = 1 with cursor_q16 = 0x0001000000000000 -> wraps to idx 0, renders +20000, stays active
			a0 := mx
			a1 := pcm_pos
			a2 = 8
			a3 = 0
			a4 = 0
			invoke mixer.mixer_play_sfx
			movi @t0, 0x0001000000000000
			mem64[mx + 32] = t0
			t0 = 1
			mem8[mx + 49] = t0
			a0 := mx
			a1 := out_buf
			a2 = 1
			invoke mixer.mixer_render_stereo_i16
			t0 = mem8[mx + 48]
			if t0 ~= 1 then
				r0 = 34
				goto .done
			end
			t0 = mem16[out_buf + 0]
			movi @t1, 20000
			if t0 ~= t1 then
				r0 = 35
				goto .done
			end

			// ================================================================
			// 5. PvP/BH Combat Brackets
			// ================================================================
			// CL 100, Wildy 0 -> delta == 15
			a0 = 100
			a1 = 0
			invoke pvp.pvp_bracket_delta
			if r0 ~= 15 then
				r0 = 40
				goto .done
			end

			// CL 100, Wildy 20 -> delta == 35
			a0 = 100
			a1 = 20
			invoke pvp.pvp_bracket_delta
			if r0 ~= 35 then
				r0 = 41
				goto .done
			end

			// Attackability: CL 100 vs 115 @ Wildy 0 -> true (1); vs 116 -> false (0)
			a0 = 100
			a1 = 115
			a2 = 0
			invoke pvp.pvp_can_attack
			if r0 ~= 1 then
				r0 = 42
				goto .done
			end
			a0 = 100
			a1 = 116
			a2 = 0
			invoke pvp.pvp_can_attack
			if r0 ~= 0 then
				r0 = 43
				goto .done
			end
			// CL 100 vs 85 @ Wildy 0 -> true (1); vs 84 -> false (0)
			a0 = 100
			a1 = 85
			a2 = 0
			invoke pvp.pvp_can_attack
			if r0 ~= 1 then
				r0 = 44
				goto .done
			end
			a0 = 100
			a1 = 84
			a2 = 0
			invoke pvp.pvp_can_attack
			if r0 ~= 0 then
				r0 = 45
				goto .done
			end

			// ================================================================
			// 6. EP Hotzone Accrual
			// ================================================================
			// 75k P2P hotzone 30m -> +25%
			a0 = 0
			movi @a1, 75000
			a2 = 1
			a3 = 1
			a4 = 30
			invoke pvp.pvp_ep_tick_accrue
			if r0 ~= 25 then
				r0 = 50
				goto .done
			end

			// 50k P2P hotzone 30m -> +0% (below 75k P2P threshold)
			a0 = 0
			movi @a1, 50000
			a2 = 1
			a3 = 1
			a4 = 30
			invoke pvp.pvp_ep_tick_accrue
			if r0 ~= 0 then
				r0 = 51
				goto .done
			end

			// 25k F2P hotzone 30m -> +25%
			a0 = 0
			movi @a1, 25000
			a2 = 0
			a3 = 1
			a4 = 30
			invoke pvp.pvp_ep_tick_accrue
			if r0 ~= 25 then
				r0 = 52
				goto .done
			end

			// 75k P2P coolzone 30m -> +10%
			a0 = 0
			movi @a1, 75000
			a2 = 1
			a3 = 0
			a4 = 30
			invoke pvp.pvp_ep_tick_accrue
			if r0 ~= 10 then
				r0 = 53
				goto .done
			end

			// Clamp to 100% (including u32::MAX minutes_elapsed without overflow)
			a0 = 90
			movi @a1, 75000
			a2 = 1
			a3 = 1
			a4 = 30
			invoke pvp.pvp_ep_tick_accrue
			if r0 ~= 100 then
				r0 = 54
				goto .done
			end
			a0 = 0
			movi @a1, 75000
			a2 = 1
			a3 = 1
			movi @a4, 0xFFFFFFFF
			invoke pvp.pvp_ep_tick_accrue
			if r0 ~= 100 then
				r0 = 55
				goto .done
			end

			// ================================================================
			// 7. Pre-Feb 2011 Gravestones (180..360s, Repair -> 300s, Bless -> 3600s)
			// ================================================================
			a0 = 0
			invoke pvp.gravestone_base_secs
			if r0 ~= 180 then
				r0 = 60
				goto .done
			end
			a0 = 1
			invoke pvp.gravestone_base_secs
			if r0 ~= 240 then
				r0 = 61
				goto .done
			end
			a0 = 2
			invoke pvp.gravestone_base_secs
			if r0 ~= 300 then
				r0 = 62
				goto .done
			end
			a0 = 3
			invoke pvp.gravestone_base_secs
			if r0 ~= 360 then
				r0 = 63
				goto .done
			end

			// Repair: 120s -> 300s; 360s stays 360s
			a0 = 120
			invoke pvp.gravestone_repair
			if r0 ~= 300 then
				r0 = 64
				goto .done
			end
			a0 = 360
			invoke pvp.gravestone_repair
			if r0 ~= 360 then
				r0 = 65
				goto .done
			end

			// Bless: Prayer 69 rejected (stays 180s); Prayer 70 -> 3600s
			a0 = 180
			a1 = 69
			invoke pvp.gravestone_bless
			if r0 ~= 180 then
				r0 = 66
				goto .done
			end
			a0 = 180
			a1 = 70
			invoke pvp.gravestone_bless
			movi @t0, 3600
			if r0 ~= t0 then
				r0 = 67
				goto .done
			end

			// ================================================================
			// 8. Brawling Gloves (T-17): Q2 multipliers & all 13 exact charge caps
			// ================================================================
			// Normal world -> 4 (1.0x)
			a0 = 0
			a1 = 0
			invoke pvp.brawling_xp_mult_q2
			if r0 ~= 4 then
				r0 = 70
				goto .done
			end
			a0 = 0
			a1 = 1
			invoke pvp.brawling_xp_mult_q2
			if r0 ~= 4 then
				r0 = 71
				goto .done
			end
			// PvP world outside Wildy -> 6 (1.5x)
			a0 = 1
			a1 = 0
			invoke pvp.brawling_xp_mult_q2
			if r0 ~= 6 then
				r0 = 72
				goto .done
			end
			// PvP world inside Wildy -> 16 (4.0x)
			a0 = 1
			a1 = 1
			invoke pvp.brawling_xp_mult_q2
			if r0 ~= 16 then
				r0 = 73
				goto .done
			end

			// All 13 exact 2009 initial charge caps
			a0 = pvp.BRAWL_AGILITY
			invoke pvp.brawling_initial_charges
			movi @t0, 439
			if r0 ~= t0 then
				r0 = 80
				goto .done
			end

			a0 = pvp.BRAWL_COOKING
			invoke pvp.brawling_initial_charges
			movi @t0, 1202
			if r0 ~= t0 then
				r0 = 81
				goto .done
			end

			a0 = pvp.BRAWL_FIREMAKING
			invoke pvp.brawling_initial_charges
			movi @t0, 1277
			if r0 ~= t0 then
				r0 = 82
				goto .done
			end

			a0 = pvp.BRAWL_FISHING
			invoke pvp.brawling_initial_charges
			movi @t0, 442
			if r0 ~= t0 then
				r0 = 83
				goto .done
			end

			a0 = pvp.BRAWL_HUNTER
			invoke pvp.brawling_initial_charges
			movi @t0, 336
			if r0 ~= t0 then
				r0 = 84
				goto .done
			end

			a0 = pvp.BRAWL_MINING
			invoke pvp.brawling_initial_charges
			movi @t0, 700
			if r0 ~= t0 then
				r0 = 85
				goto .done
			end

			a0 = pvp.BRAWL_PRAYER
			invoke pvp.brawling_initial_charges
			movi @t0, 1274
			if r0 ~= t0 then
				r0 = 86
				goto .done
			end

			a0 = pvp.BRAWL_SMITHING
			invoke pvp.brawling_initial_charges
			movi @t0, 434
			if r0 ~= t0 then
				r0 = 87
				goto .done
			end

			a0 = pvp.BRAWL_THIEVING
			invoke pvp.brawling_initial_charges
			movi @t0, 715
			if r0 ~= t0 then
				r0 = 88
				goto .done
			end

			a0 = pvp.BRAWL_WOODCUTTING
			invoke pvp.brawling_initial_charges
			movi @t0, 925
			if r0 ~= t0 then
				r0 = 89
				goto .done
			end

			a0 = pvp.BRAWL_MELEE
			invoke pvp.brawling_initial_charges
			movi @t0, 3188
			if r0 ~= t0 then
				r0 = 90
				goto .done
			end

			a0 = pvp.BRAWL_RANGED
			invoke pvp.brawling_initial_charges
			movi @t0, 797
			if r0 ~= t0 then
				r0 = 91
				goto .done
			end

			a0 = pvp.BRAWL_MAGIC
			invoke pvp.brawling_initial_charges
			movi @t0, 797
			if r0 ~= t0 then
				r0 = 92
				goto .done
			end

			// Invalid glove_id -> 0
			a0 = 13
			invoke pvp.brawling_initial_charges
			if r0 ~= 0 then
				r0 = 93
				goto .done
			end

			// Print pass banner
			a0 = io.STDOUT_FD
			addr @a1, msg_pass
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
			lr_out := r0
			a0 := arena
			movi @a1, ARENA_BYTES
			invoke vm.free
			r0 := lr_out

		.done_nofree:
		end
		ret
	end

emit mixer.text
emit pvp.text
emit vm.text
emit io.text

align host.PAGE_SIZE
text_end:
	emit host.footer
mem_end:
