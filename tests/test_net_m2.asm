// tests/test_net_m2.asm — Milestone M2-B Native Verification Suite
// Proves:
//   1. Full in-memory Noise_XX_25519_ChaChaPoly_SHA256 3-message handshake -> split ->
//      encrypted C2S_WALK & S2C_LOGIN_OK framing + tampered ciphertext rejection.
//   2. Full bit-packed GPI Player Sync encode -> Noise_XX encrypt -> decrypt -> decode
//      round-trip (local 2-tile run + 4 nearby players with WALK, TELE, ANIMATION, HIT_1).

import "std/host_exe.asm" as host
import "std/os/io.asm" as io
import "std/crypto/fe25519.asm" as fe
import "std/crypto/x25519.asm" as x25519
import "std/crypto/chacha20_poly1305.asm" as cc
import "std/crypto/sha256.asm" as sha
import "std/crypto/noise.asm" as noise
import "std/crypto/random.asm" as rng
import "std/enc/bitstream.asm" as bs
import "build/gen/net/proto.hydro.asm" as proto
import "build/gen/net/sync.hydro.asm" as sync

// Compile-time wire layout & constant invariants
assert proto.PktHeader.SIZE == 4
assert proto.PktWalk.SIZE == 6
assert proto.PktLoginOk.SIZE == 8
assert proto.PktRebuildNormal.SIZE == 10
assert proto.PktOrbsUpdate.SIZE == 8
assert sync.PlayerSyncDelta.SIZE == 16
assert sync.NpcSyncDelta.SIZE == 16
assert proto.C2S_WALK == 0x0003
assert proto.S2C_LOGIN_OK == 0x0101
assert proto.S2C_GPI_SYNC == 0x0103

org host.ORG_BASE

emit host.header_wx(entry=host._start, text_end=text_end, mem_end=mem_end)
emit host.start_main(entry_fn=main)

// ---- Read-only test fixtures ----
align 8
noise_prologue:
	byte "RS2009_v0578"
noise_prologue_end:
	PROLOGUE_LEN = 12
	assert (noise_prologue_end - noise_prologue) == PROLOGUE_LEN

align 8
pkt_walk_fix:
	word 3222, 3218
	byte 1, 0
pkt_walk_fix_end:
	assert (pkt_walk_fix_end - pkt_walk_fix) == 6

align 8
pkt_login_fix:
	word 42, 3222, 3218
	byte 0, 2
pkt_login_fix_end:
	assert (pkt_login_fix_end - pkt_login_fix) == 8

// GPI Self: player_idx=42, MOVE_RUN(2), dir1=3, dir2=6, plane=0, x=0, y=0, MASK_ANIMATION(1), anim_id=808, hit1=0,0
align 8
gpi_self_in:
	word 42
	byte 2, 3, 6, 0
	word 0, 0, 0x0001, 808
	byte 0, 0
gpi_self_in_end:
	assert (gpi_self_in_end - gpi_self_in) == 16

// GPI 4 Nearby Players (4 * 16 = 64 bytes)
align 8
gpi_others_in:
	// [0] idx=101, WALK(1), dir1=5, MASK_ANIMATION(1), anim_id=1234
	word 101
	byte 1, 5, 0, 0
	word 0, 0, 0x0001, 1234
	byte 0, 0
	// [1] idx=202, TELE(3), plane=2, x=3225, y=3219, MASK_HIT_1(2), hit1_dmg=37, hit1_type=1
	word 202
	byte 3, 0, 0, 2
	word 3225, 3219, 0x0002, 0
	byte 37, 1
	// [2] idx=777, NONE(0), MASK_ANIMATION|MASK_HIT_1(3), anim_id=422, hit1_dmg=19, hit1_type=2
	word 777
	byte 0, 0, 0, 0
	word 0, 0, 0x0003, 422
	byte 19, 2
	// [3] idx=2046, NONE(0), no mask
	word 2046
	byte 0, 0, 0, 0
	word 0, 0, 0x0000, 0
	byte 0, 0
gpi_others_in_end:
	assert (gpi_others_in_end - gpi_others_in) == 64

msg_pass:
	byte "[PASS] test_net_m2\n"
msg_pass_end:
	MSG_PASS_LEN = 19
	assert (msg_pass_end - msg_pass) == MSG_PASS_LEN

contract main
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0
	clobbers  abi.volatile_gp, abi.lr, flags
	stack_max 4608
	stack_net 0
end

align 16
main:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3, a4 @ abi.arg4
		let r0 @ abi.ret0, r1 @ abi.ret1
		let t0 @ abi.t0, t1 @ abi.t1
		let sv0 @ abi.s0, sv1 @ abi.s1, sv2 @ abi.s2

		frame save abi.lr, abi.s0, abi.s1, abi.s2, locals(cli_st: noise.NoiseState, srv_st: noise.NoiseState, cli_cfg: noise.NoiseConfig, srv_cfg: noise.NoiseConfig, cli_tx: noise.NoiseCipher, cli_rx: noise.NoiseCipher, srv_tx: noise.NoiseCipher, srv_rx: noise.NoiseCipher, mp: noise.MessageParams, keys: u8[128], buf_a: u8[256], buf_b: u8[256], buf_c: u8[256], hdr: proto.PktHeader, poff: u64, self_out: sync.PlayerSyncDelta, others_out: u8[64]), align 16
			// ================================================================
			// Test 1: Noise_XX_25519_ChaChaPoly_SHA256 3-Message Handshake
			// ================================================================

			// Generate 128 bytes of CSPRNG key material (cli_s, cli_e, srv_s, srv_e)
			addr_stack @a0, frame.keys
			a1 = 128
			invoke rng.fill_bytes
			if r0 ~= 0 then
				r0 = 1
				goto .done
			end

			// Populate client NoiseConfig (NOISE_PAT_XX, NOISE_INITIATOR)
			t0 = noise.NOISE_PAT_XX
			mem32[stack + frame.cli_cfg + noise.NoiseConfig.pattern] = t0:32
			t0 = noise.NOISE_INITIATOR
			mem32[stack + frame.cli_cfg + noise.NoiseConfig.is_initiator] = t0:32
			addr.near @t0, noise_prologue
			mem64[stack + frame.cli_cfg + noise.NoiseConfig.prologue] = t0
			t0 = PROLOGUE_LEN
			mem64[stack + frame.cli_cfg + noise.NoiseConfig.prologue_len] = t0
			addr_stack @t0, frame.keys + 0
			mem64[stack + frame.cli_cfg + noise.NoiseConfig.s_priv] = t0
			t0 = 0
			mem64[stack + frame.cli_cfg + noise.NoiseConfig.s_pub] = t0
			addr_stack @t0, frame.keys + 32
			mem64[stack + frame.cli_cfg + noise.NoiseConfig.e_priv] = t0
			t0 = 0
			mem64[stack + frame.cli_cfg + noise.NoiseConfig.rs_pub] = t0

			// Populate server NoiseConfig (NOISE_PAT_XX, NOISE_RESPONDER)
			t0 = noise.NOISE_PAT_XX
			mem32[stack + frame.srv_cfg + noise.NoiseConfig.pattern] = t0:32
			t0 = noise.NOISE_RESPONDER
			mem32[stack + frame.srv_cfg + noise.NoiseConfig.is_initiator] = t0:32
			addr.near @t0, noise_prologue
			mem64[stack + frame.srv_cfg + noise.NoiseConfig.prologue] = t0
			t0 = PROLOGUE_LEN
			mem64[stack + frame.srv_cfg + noise.NoiseConfig.prologue_len] = t0
			addr_stack @t0, frame.keys + 64
			mem64[stack + frame.srv_cfg + noise.NoiseConfig.s_priv] = t0
			t0 = 0
			mem64[stack + frame.srv_cfg + noise.NoiseConfig.s_pub] = t0
			addr_stack @t0, frame.keys + 96
			mem64[stack + frame.srv_cfg + noise.NoiseConfig.e_priv] = t0
			t0 = 0
			mem64[stack + frame.srv_cfg + noise.NoiseConfig.rs_pub] = t0

			// Initialize both handshake states
			addr_stack @a0, frame.cli_st
			addr_stack @a1, frame.cli_cfg
			invoke noise.init
			if r0 == 0 then
				r0 = 2
				goto .done
			end

			addr_stack @a0, frame.srv_st
			addr_stack @a1, frame.srv_cfg
			invoke noise.init
			if r0 == 0 then
				r0 = 3
				goto .done
			end

			// Msg 1 (Client -> Server): -> e
			addr_stack @t0, frame.mp
			t1 = 0
			mem64[t0 + noise.MessageParams.src] = t1
			mem64[t0 + noise.MessageParams.src_len] = t1
			addr_stack @t1, frame.buf_a
			mem64[t0 + noise.MessageParams.dst] = t1
			t1 = 256
			mem64[t0 + noise.MessageParams.dst_cap] = t1
			addr_stack @a0, frame.cli_st
			a1 := t0
			invoke noise.write_message
			if r1 == 0 then
				r0 = 4
				goto .done
			end
			sv0 = r0

			addr_stack @t0, frame.mp
			addr_stack @t1, frame.buf_a
			mem64[t0 + noise.MessageParams.src] = t1
			mem64[t0 + noise.MessageParams.src_len] = sv0
			addr_stack @t1, frame.buf_b
			mem64[t0 + noise.MessageParams.dst] = t1
			t1 = 256
			mem64[t0 + noise.MessageParams.dst_cap] = t1
			addr_stack @a0, frame.srv_st
			a1 := t0
			invoke noise.read_message
			if r1 == 0 then
				r0 = 5
				goto .done
			end

			// Msg 2 (Server -> Client): <- e, ee, s, es
			addr_stack @t0, frame.mp
			t1 = 0
			mem64[t0 + noise.MessageParams.src] = t1
			mem64[t0 + noise.MessageParams.src_len] = t1
			addr_stack @t1, frame.buf_a
			mem64[t0 + noise.MessageParams.dst] = t1
			t1 = 256
			mem64[t0 + noise.MessageParams.dst_cap] = t1
			addr_stack @a0, frame.srv_st
			a1 := t0
			invoke noise.write_message
			if r1 == 0 then
				r0 = 6
				goto .done
			end
			sv0 = r0

			addr_stack @t0, frame.mp
			addr_stack @t1, frame.buf_a
			mem64[t0 + noise.MessageParams.src] = t1
			mem64[t0 + noise.MessageParams.src_len] = sv0
			addr_stack @t1, frame.buf_b
			mem64[t0 + noise.MessageParams.dst] = t1
			t1 = 256
			mem64[t0 + noise.MessageParams.dst_cap] = t1
			addr_stack @a0, frame.cli_st
			a1 := t0
			invoke noise.read_message
			if r1 == 0 then
				r0 = 7
				goto .done
			end

			// Msg 3 (Client -> Server): -> s, se
			addr_stack @t0, frame.mp
			t1 = 0
			mem64[t0 + noise.MessageParams.src] = t1
			mem64[t0 + noise.MessageParams.src_len] = t1
			addr_stack @t1, frame.buf_a
			mem64[t0 + noise.MessageParams.dst] = t1
			t1 = 256
			mem64[t0 + noise.MessageParams.dst_cap] = t1
			addr_stack @a0, frame.cli_st
			a1 := t0
			invoke noise.write_message
			if r1 == 0 then
				r0 = 8
				goto .done
			end
			sv0 = r0

			addr_stack @t0, frame.mp
			addr_stack @t1, frame.buf_a
			mem64[t0 + noise.MessageParams.src] = t1
			mem64[t0 + noise.MessageParams.src_len] = sv0
			addr_stack @t1, frame.buf_b
			mem64[t0 + noise.MessageParams.dst] = t1
			t1 = 256
			mem64[t0 + noise.MessageParams.dst_cap] = t1
			addr_stack @a0, frame.srv_st
			a1 := t0
			invoke noise.read_message
			if r1 == 0 then
				r0 = 9
				goto .done
			end

			// Split into bidirectional transport ciphers
			addr_stack @a0, frame.cli_st
			addr_stack @a1, frame.cli_tx
			addr_stack @a2, frame.cli_rx
			invoke noise.split
			if r0 == 0 then
				r0 = 10
				goto .done
			end

			addr_stack @a0, frame.srv_st
			addr_stack @a1, frame.srv_tx
			addr_stack @a2, frame.srv_rx
			invoke noise.split
			if r0 == 0 then
				r0 = 11
				goto .done
			end

			// ---- C2S_WALK frame_write -> noise_seal_frame -> tamper reject -> noise_open_frame -> frame_read ----
			addr_stack @a0, frame.buf_a
			a1 = 256
			a2 = proto.C2S_WALK
			addr.near @a3, pkt_walk_fix
			a4 = 6
			invoke proto.frame_write
			if r0 ~= 10 then
				r0 = 12
				goto .done
			end

			addr_stack @a0, frame.cli_tx
			addr_stack @a1, frame.buf_a
			a2 = 10
			addr_stack @a3, frame.buf_b
			a4 = 256
			invoke proto.noise_seal_frame
			if r0 ~= 28 then
				r0 = 13
				goto .done
			end

			// Tamper 1 bit in ciphertext and confirm rejection (< 0)
			addr_stack @sv0, frame.buf_b
			t0 = mem8[sv0 + 12]
			t0 ^= 0x01
			mem8[sv0 + 12] = t0

			addr_stack @a0, frame.srv_rx
			addr_stack @a1, frame.buf_b
			a2 = 28
			addr_stack @a3, frame.buf_c
			a4 = 256
			invoke proto.noise_open_frame
			if r0 >=s 0 then
				r0 = 14
				goto .done
			end

			// Restore bit and verify authentic frame decrypts cleanly (nonce did not advance)
			addr_stack @sv0, frame.buf_b
			t0 = mem8[sv0 + 12]
			t0 ^= 0x01
			mem8[sv0 + 12] = t0

			addr_stack @a0, frame.srv_rx
			addr_stack @a1, frame.buf_b
			a2 = 28
			addr_stack @a3, frame.buf_c
			a4 = 256
			invoke proto.noise_open_frame
			if r0 ~= 10 then
				r0 = 15
				goto .done
			end

			addr_stack @a0, frame.buf_c
			a1 = 10
			addr_stack @a2, frame.hdr
			addr_stack @a3, frame.poff
			invoke proto.frame_read
			if r0 == 0 then
				r0 = 16
				goto .done
			end

			addr_stack @sv0, frame.hdr
			t0 = mem16[sv0 + proto.PktHeader.length]
			if t0 ~= 6 then
				r0 = 17
				goto .done
			end
			t0 = mem16[sv0 + proto.PktHeader.opcode]
			if t0 ~= proto.C2S_WALK then
				r0 = 18
				goto .done
			end
			addr_stack @sv0, frame.poff
			t0 = mem64[sv0 + 0]
			if t0 ~= 4 then
				r0 = 19
				goto .done
			end

			// Verify C2S_WALK payload bytes
			addr_stack @sv0, frame.buf_c + 4
			t0 = mem16[sv0 + proto.PktWalk.dest_x]
			if t0 ~= 3222 then
				r0 = 20
				goto .done
			end
			t0 = mem16[sv0 + proto.PktWalk.dest_y]
			if t0 ~= 3218 then
				r0 = 21
				goto .done
			end
			t0 = mem8[sv0 + proto.PktWalk.run_ctrl]
			if t0 ~= 1 then
				r0 = 22
				goto .done
			end

			// ---- S2C_LOGIN_OK frame_write -> noise_seal_frame (srv_tx) -> noise_open_frame (cli_rx) ----
			addr_stack @a0, frame.buf_a
			a1 = 256
			a2 = proto.S2C_LOGIN_OK
			addr.near @a3, pkt_login_fix
			a4 = 8
			invoke proto.frame_write
			if r0 ~= 12 then
				r0 = 23
				goto .done
			end

			addr_stack @a0, frame.srv_tx
			addr_stack @a1, frame.buf_a
			a2 = 12
			addr_stack @a3, frame.buf_b
			a4 = 256
			invoke proto.noise_seal_frame
			if r0 ~= 30 then
				r0 = 24
				goto .done
			end

			addr_stack @a0, frame.cli_rx
			addr_stack @a1, frame.buf_b
			a2 = 30
			addr_stack @a3, frame.buf_c
			a4 = 256
			invoke proto.noise_open_frame
			if r0 ~= 12 then
				r0 = 25
				goto .done
			end

			addr_stack @a0, frame.buf_c
			a1 = 12
			addr_stack @a2, frame.hdr
			addr_stack @a3, frame.poff
			invoke proto.frame_read
			if r0 == 0 then
				r0 = 26
				goto .done
			end

			addr_stack @sv0, frame.hdr
			t0 = mem16[sv0 + proto.PktHeader.opcode]
			if t0 ~= proto.S2C_LOGIN_OK then
				r0 = 27
				goto .done
			end
			addr_stack @sv0, frame.buf_c + 4
			t0 = mem16[sv0 + proto.PktLoginOk.player_idx]
			if t0 ~= 42 then
				r0 = 28
				goto .done
			end
			t0 = mem16[sv0 + proto.PktLoginOk.spawn_x]
			if t0 ~= 3222 then
				r0 = 29
				goto .done
			end
			t0 = mem16[sv0 + proto.PktLoginOk.spawn_y]
			if t0 ~= 3218 then
				r0 = 30
				goto .done
			end
			t0 = mem8[sv0 + proto.PktLoginOk.rights]
			if t0 ~= 2 then
				r0 = 31
				goto .done
			end

			// ================================================================
			// Test 2: Bit-Packed GPI Player Sync over Noise_XX Round-Trip
			// ================================================================

			// Encode local 2-tile run + 4 nearby players (WALK, TELE, ANIMATION, HIT_1)
			addr_stack @a0, frame.buf_a
			a1 = 256
			addr.near @a2, gpi_self_in
			addr.near @a3, gpi_others_in
			a4 = 4
			invoke sync.gpi_encode_local
			if r0 == 0 then
				r0 = 40
				goto .done
			end
			sv0 = r0  // sv0 = gpi_len

			// Frame as S2C_GPI_SYNC into buf_b
			addr_stack @a0, frame.buf_b
			a1 = 256
			a2 = proto.S2C_GPI_SYNC
			addr_stack @a3, frame.buf_a
			a4 = sv0
			invoke proto.frame_write
			if r0 == 0 then
				r0 = 41
				goto .done
			end
			sv1 = r0  // sv1 = framed_len (4 + gpi_len)

			// Encrypt over Noise_XX (srv_tx -> buf_a)
			addr_stack @a0, frame.srv_tx
			addr_stack @a1, frame.buf_b
			a2 = sv1
			addr_stack @a3, frame.buf_a
			a4 = 256
			invoke proto.noise_seal_frame
			if r0 == 0 then
				r0 = 42
				goto .done
			end
			sv2 = r0  // sv2 = wire_len

			// Decrypt on client (cli_rx -> buf_c)
			addr_stack @a0, frame.cli_rx
			addr_stack @a1, frame.buf_a
			a2 = sv2
			addr_stack @a3, frame.buf_c
			a4 = 256
			invoke proto.noise_open_frame
			if r0 ~= sv1 then
				r0 = 43
				goto .done
			end

			// Unframe S2C_GPI_SYNC
			addr_stack @a0, frame.buf_c
			a1 = sv1
			addr_stack @a2, frame.hdr
			addr_stack @a3, frame.poff
			invoke proto.frame_read
			if r0 == 0 then
				r0 = 44
				goto .done
			end

			addr_stack @sv2, frame.hdr
			t0 = mem16[sv2 + proto.PktHeader.opcode]
			if t0 ~= proto.S2C_GPI_SYNC then
				r0 = 45
				goto .done
			end
			t0 = mem16[sv2 + proto.PktHeader.length]
			if t0 ~= sv0 then
				r0 = 46
				goto .done
			end

			// Decode GPI payload into self_out & others_out
			addr_stack @a0, frame.buf_c + 4
			a1 = sv0
			addr_stack @a2, frame.self_out
			addr_stack @a3, frame.others_out
			a4 = 4
			invoke sync.gpi_decode_local
			if r0 ~= 4 then
				r0 = 47
				goto .done
			end

			// Bit-for-bit verify all 16 bytes of self_out == gpi_self_in
			addr.near @sv0, gpi_self_in
			addr_stack @sv1, frame.self_out
			sv2 = 0
			while sv2 <u 16 do
				t0 = mem8[sv0 + sv2]
				t1 = mem8[sv1 + sv2]
				if t0 ~= t1 then
					r0 = 50
					goto .done
				end
				sv2 += 1
			end

			// Bit-for-bit verify all 64 bytes of others_out == gpi_others_in
			addr.near @sv0, gpi_others_in
			addr_stack @sv1, frame.others_out
			sv2 = 0
			while sv2 <u 64 do
				t0 = mem8[sv0 + sv2]
				t1 = mem8[sv1 + sv2]
				if t0 ~= t1 then
					r0 = 51
					goto .done
				end
				sv2 += 1
			end

			// ---- Test 3: Adversarial edge cases (unkeyed NoiseCipher & huge GPI len wraparound) ----
			// Zero srv_rx.has_key and verify noise_open_frame rejects unkeyed cipher (< 0) without OOB write
			t0 = 0
			mem64[stack + frame.srv_rx + noise.NoiseCipher.has_key] = t0
			addr_stack @a0, frame.srv_rx
			addr_stack @a1, frame.buf_a
			a2 = 24
			addr_stack @a3, frame.buf_c
			a4 = 8
			invoke proto.noise_open_frame
			if r0 >=s 0 then
				r0 = 52
				goto .done
			end

			// Verify gpi_decode_local rejects oversized len (prevents (len << 3) u64 wraparound)
			addr_stack @a0, frame.buf_c
			movi @a1, 0x2000000000000008
			addr_stack @a2, frame.self_out
			a3 = 0
			a4 = 0
			invoke sync.gpi_decode_local
			if r0 >=s 0 then
				r0 = 53
				goto .done
			end

			// ---- All tests passed: print banner & exit 0 ----
			a0 = io.STDOUT_FD
			addr.near @a1, msg_pass
			a2 = MSG_PASS_LEN
			invoke io.write_all
			t0 = MSG_PASS_LEN
			if r0 ~= t0 then
				r0 = 60
				goto .done
			end

			r0 = 0
			.done:
		end
		ret
	end

emit fe.text
emit x25519.text
emit cc.text
emit sha.text
emit noise.text
emit rng.text
emit bs.text
emit proto.text
emit sync.text
emit io.text

align host.PAGE_SIZE
text_end:
	emit host.footer
mem_end:
