// tests/test_loopback_m2.asm — Milestone M2 Live Loopback Integration Test
// Proves a REAL LIVE TCP 127.0.0.1 MULTIPLAYER SESSION end-to-end:
//   1. Ephemeral TCP loopback listen + connect + accept (zero thread races)
//   2. Live 3-message Noise_XX_25519_ChaChaPoly_SHA256 handshake over TCP -> split
//   3. Encrypted C2S_LOGIN -> S2C_LOGIN_OK + S2C_REBUILD_NORMAL + S2C_ORBS_UPDATE
//   4. Encrypted C2S_WALK(dest=(36,32), run=1) -> Smart BFS + 2 authoritative 600ms ticks
//   5. Encrypted bit-packed S2C_GPI_SYNC (x2) + S2C_ORBS_UPDATE -> client decodes MOVE_RUN
//      deltas to exact (36, 32) and asserts run energy drained (100 -> 98)

import "std/host_exe.asm" as host
import "std/os/io.asm" as io
import "std/os/vm.asm" as vm
import "std/os/net.asm" as osnet
import "std/crypto/fe25519.asm" as fe
import "std/crypto/x25519.asm" as x25519
import "std/crypto/chacha20_poly1305.asm" as cc
import "std/crypto/sha256.asm" as sha
import "std/crypto/noise.asm" as noise
import "std/crypto/random.asm" as rng
import "std/enc/bitstream.asm" as bs
import "build/gen/engine/world/collision.hydro.asm" as col
import "build/gen/engine/world/pathfind.hydro.asm" as pathfind
import "build/gen/net/proto.hydro.asm" as proto
import "build/gen/net/sync.hydro.asm" as sync
import "build/gen/server/world.hydro.asm" as world

// Compile-time invariants
assert world.WorldState.SIZE <= 131072
assert world.PlayerSlot.SIZE == 284
assert sync.PlayerSyncDelta.SIZE == 16
assert proto.PktHeader.SIZE == 4
assert proto.PktWalk.SIZE == 6
assert proto.PktLoginOk.SIZE == 8
assert proto.PktRebuildNormal.SIZE == 10
assert proto.PktOrbsUpdate.SIZE == 8

WORLD_ARENA_BYTES = 131072
LOOPBACK_IPV4_NET = 0x0100007F
PROLOGUE_LEN      = 12
PLAYER1_OFF       = world.WorldState.players + world.PlayerSlot.SIZE

org host.ORG_BASE

emit host.header_wx(entry=host._start, text_end=text_end, mem_end=mem_end)
emit host.start_main(entry_fn=main)

// ---- Read-only fixtures ----
align 8
noise_prologue:
	byte "RS2009_v0578"
noise_prologue_end:
	assert (noise_prologue_end - noise_prologue) == PROLOGUE_LEN

// C2S_WALK payload: dest_x=36, dest_y=32, run_ctrl=1, _pad=0
align 8
walk_payload:
	word 36, 32
	byte 1, 0
walk_payload_end:
	assert (walk_payload_end - walk_payload) == 6

msg_pass:
	byte "[PASS] test_loopback_m2 (TCP + Noise_XX + Smart BFS + GPI sync)\n"
msg_pass_end:
	MSG_PASS_LEN = 64
	assert (msg_pass_end - msg_pass) == MSG_PASS_LEN

// ---- Helper Contracts ----

contract tcp_recv_exact
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0
	clobbers  abi.volatile_gp, abi.lr, flags
	stack_max 256
	stack_net 0
end

contract tcp_send_noise
	inputs    abi.arg0, abi.arg1, abi.arg2, abi.arg3, abi.arg4
	outputs   abi.ret0
	clobbers  abi.volatile_gp, abi.lr, flags
	stack_max 2048
	stack_net 0
end

contract tcp_recv_noise
	inputs    abi.arg0, abi.arg1, abi.arg2, abi.arg3, abi.arg4
	outputs   abi.ret0
	clobbers  abi.volatile_gp, abi.lr, flags
	stack_max 2048
	stack_net 0
end

contract main
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0
	clobbers  abi.volatile_gp, abi.lr, flags
	stack_max 6144
	stack_net 0
end

// ---- Helpers ----

// tcp_recv_exact(fd, dst, need) -> 0 on success, -1 on EOF/timeout
align 16
tcp_recv_exact:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2
		let r0 @ abi.ret0
		let fd @ abi.s0, dst @ abi.s1, need @ abi.s2, got @ abi.s3, retries @ abi.s4

		frame save abi.lr, abi.s0, abi.s1, abi.s2, abi.s3, abi.s4, align 16
			fd := a0
			dst := a1
			need := a2
			got = 0
			retries = 0

			while got <u need do
				a0 := fd
				a1 := dst
				a1 += got
				a2 := need
				a2 -= got
				invoke osnet.recv_some
				if r0 >s 0 then
					got += r0
					retries = 0
				elseif r0 == 0 then
					r0 = -1
					goto .done
				else
					retries += 1
					if retries >u 4000 then
						r0 = -1
						goto .done
					end
				end
			end
			r0 = 0
			.done:
		end
		ret
	end

// tcp_send_noise(fd, cs, opcode, payload, plen) -> 0 on success, -1 on error
align 16
tcp_send_noise:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3, a4 @ abi.arg4
		let r0 @ abi.ret0
		let fd @ abi.s0, cstate @ abi.s1, wlen @ abi.s2

		frame save abi.lr, abi.s0, abi.s1, abi.s2, locals(pt: u8[256], wire: u8[288]), align 16
			fd := a0
			cstate := a1

			// frame_write(pt, 256, opcode, payload, plen)
			addr_stack @a0, frame.pt
			a1 = 256
			// a2=opcode, a3=payload, a4=plen already in place!
			invoke proto.frame_write
			if r0 == 0 then
				r0 = -1
				goto .done
			end
			wlen := r0

			// noise_seal_frame(cstate, pt, flen, wire, 288)
			a0 := cstate
			addr_stack @a1, frame.pt
			a2 := wlen
			addr_stack @a3, frame.wire
			a4 = 288
			invoke proto.noise_seal_frame
			if r0 == 0 then
				r0 = -1
				goto .done
			end
			wlen := r0

			// send_all(fd, wire, wlen)
			a0 := fd
			addr_stack @a1, frame.wire
			a2 := wlen
			invoke osnet.send_all
			if r0 ~= wlen then
				r0 = -1
				goto .done
			end
			r0 = 0
			.done:
		end
		ret
	end

// tcp_recv_noise(fd, cs, out_pt, cap, out_hdr) -> payload_len >= 0 on success, -1 on error
align 16
tcp_recv_noise:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3, a4 @ abi.arg4
		let r0 @ abi.ret0
		let t0 @ abi.t0, t1 @ abi.t1
		let fd @ abi.s0, cstate @ abi.s1, out_pt @ abi.s2, cap @ abi.s3, out_hdr @ abi.s4

		frame save abi.lr, abi.s0, abi.s1, abi.s2, abi.s3, abi.s4, locals(wire: u8[288], poff: u64), align 16
			fd := a0
			cstate := a1
			out_pt := a2
			cap := a3
			out_hdr := a4

			// Read 2-byte LE ct_len
			a0 := fd
			addr_stack @a1, frame.wire
			a2 = 2
			invoke tcp_recv_exact
			if r0 ~= 0 then
				r0 = -1
				goto .done
			end

			addr_stack @t0, frame.wire
			t1 = mem16[t0 + 0]
			if t1 <u proto.NOISE_TAG_SIZE then
				r0 = -1
				goto .done
			end
			if t1 >u 286 then
				r0 = -1
				goto .done
			end

			// Read ct_len bytes into wire[2..]
			a0 := fd
			addr_stack @a1, frame.wire + 2
			a2 := t1
			invoke tcp_recv_exact
			if r0 ~= 0 then
				r0 = -1
				goto .done
			end

			// Recompute wire_len = ct_len + 2
			addr_stack @t0, frame.wire
			t1 = mem16[t0 + 0]
			t1 += 2

			// noise_open_frame(cstate, wire, wire_len, out_pt, cap)
			a0 := cstate
			addr_stack @a1, frame.wire
			a2 := t1
			a3 := out_pt
			a4 := cap
			invoke proto.noise_open_frame
			if r0 <s 0 then
				r0 = -1
				goto .done
			end

			// frame_read(out_pt, pt_len, out_hdr, &poff)
			a1 := r0
			a0 := out_pt
			a2 := out_hdr
			addr_stack @a3, frame.poff
			invoke proto.frame_read
			if r0 == 0 then
				r0 = -1
				goto .done
			end

			r0 = mem16[out_hdr + proto.PktHeader.length]
			.done:
		end
		ret
	end

// ---- Main Loopback Test ----

align 16
main:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3, a4 @ abi.arg4
		let r0 @ abi.ret0, r1 @ abi.ret1
		let t0 @ abi.t0, t1 @ abi.t1
		let w_ptr @ abi.s0, lfd @ abi.s1, cli_fd @ abi.s2, srv_fd @ abi.s3, cli_x @ abi.s4, cli_y @ abi.s5

		frame save abi.lr, abi.s0, abi.s1, abi.s2, abi.s3, abi.s4, abi.s5, locals(exit_code: i64, cli_st: noise.NoiseState, srv_st: noise.NoiseState, cli_cfg: noise.NoiseConfig, srv_cfg: noise.NoiseConfig, cli_tx: noise.NoiseCipher, cli_rx: noise.NoiseCipher, srv_tx: noise.NoiseCipher, srv_rx: noise.NoiseCipher, mp: noise.MessageParams, keys: u8[128], buf_a: u8[256], buf_b: u8[256], hdr: proto.PktHeader, self_out: sync.PlayerSyncDelta, pkt_tmp: u8[16]), align 16
			w_ptr = 0
			lfd = -1
			cli_fd = -1
			srv_fd = -1
			cli_x = 0
			cli_y = 0

			// Allocate 64 KiB RW arena for WorldState
			movi @a0, WORLD_ARENA_BYTES
			invoke vm.alloc_rw
			if r0 == 0 then
				r0 = 1
				goto .cleanup
			end
			w_ptr := r0

			// Initialize Lumbridge WorldState
			a0 := w_ptr
			invoke world.world_init

			// ================================================================
			// 1. Live TCP 127.0.0.1:<ephemeral> listen + connect + accept
			// ================================================================
			movi @a0, LOOPBACK_IPV4_NET
			a1 = 0
			a2 = 8
			invoke osnet.tcp_listen
			if r0 <s 0 then
				r0 = 2
				goto .cleanup
			end
			lfd := r0

			a0 := lfd
			invoke osnet.local_port
			if r0 <=s 0 then
				r0 = 3
				goto .cleanup
			end
			cli_x := r0  // temporarily hold ephemeral port

			a0 := lfd
			a1 = 1
			invoke osnet.set_nonblock

			// Client connects to 127.0.0.1:<ephemeral>
			movi @a0, LOOPBACK_IPV4_NET
			a1 := cli_x
			invoke osnet.tcp_connect
			if r0 <s 0 then
				r0 = 4
				goto .cleanup
			end
			cli_fd := r0

			a0 := cli_fd
			a1 = 1
			invoke osnet.set_nonblock

			// Server accepts connection (non-blocking, bounded retry for loopback queue)
			cli_y = 0
			srv_fd = -1
			while srv_fd <s 0 do
				a0 := lfd
				a1 = 1
				invoke osnet.tcp_accept
				if r0 >=s 0 then
					srv_fd := r0
				else
					cli_y += 1
					if cli_y >u 4000 then
						r0 = 5
						goto .cleanup
					end
				end
			end
			cli_y = 0

			// ================================================================
			// 2. Live 3-Message Noise_XX Handshake over TCP Sockets
			// ================================================================
			addr_stack @a0, frame.keys
			a1 = 128
			invoke rng.fill_bytes
			if r0 ~= 0 then
				r0 = 10
				goto .cleanup
			end

			// Client NoiseConfig (NOISE_PAT_XX, NOISE_INITIATOR)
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

			// Server NoiseConfig (NOISE_PAT_XX, NOISE_RESPONDER)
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

			addr_stack @a0, frame.cli_st
			addr_stack @a1, frame.cli_cfg
			invoke noise.init
			if r0 == 0 then
				r0 = 11
				goto .cleanup
			end

			addr_stack @a0, frame.srv_st
			addr_stack @a1, frame.srv_cfg
			invoke noise.init
			if r0 == 0 then
				r0 = 12
				goto .cleanup
			end

			// Msg 1: Client -> TCP -> Server (-> e)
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
				r0 = 13
				goto .cleanup
			end
			cli_x := r0  // m1_len

			a0 := cli_fd
			addr_stack @a1, frame.buf_a
			a2 := cli_x
			invoke osnet.send_all
			if r0 ~= cli_x then
				r0 = 14
				goto .cleanup
			end

			a0 := srv_fd
			addr_stack @a1, frame.buf_b
			a2 := cli_x
			invoke tcp_recv_exact
			if r0 ~= 0 then
				r0 = 15
				goto .cleanup
			end

			addr_stack @t0, frame.mp
			addr_stack @t1, frame.buf_b
			mem64[t0 + noise.MessageParams.src] = t1
			mem64[t0 + noise.MessageParams.src_len] = cli_x
			addr_stack @t1, frame.buf_a
			mem64[t0 + noise.MessageParams.dst] = t1
			t1 = 256
			mem64[t0 + noise.MessageParams.dst_cap] = t1
			addr_stack @a0, frame.srv_st
			a1 := t0
			invoke noise.read_message
			if r1 == 0 then
				r0 = 16
				goto .cleanup
			end

			// Msg 2: Server -> TCP -> Client (<- e, ee, s, es)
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
				r0 = 17
				goto .cleanup
			end
			cli_x := r0  // m2_len

			a0 := srv_fd
			addr_stack @a1, frame.buf_a
			a2 := cli_x
			invoke osnet.send_all
			if r0 ~= cli_x then
				r0 = 18
				goto .cleanup
			end

			a0 := cli_fd
			addr_stack @a1, frame.buf_b
			a2 := cli_x
			invoke tcp_recv_exact
			if r0 ~= 0 then
				r0 = 19
				goto .cleanup
			end

			addr_stack @t0, frame.mp
			addr_stack @t1, frame.buf_b
			mem64[t0 + noise.MessageParams.src] = t1
			mem64[t0 + noise.MessageParams.src_len] = cli_x
			addr_stack @t1, frame.buf_a
			mem64[t0 + noise.MessageParams.dst] = t1
			t1 = 256
			mem64[t0 + noise.MessageParams.dst_cap] = t1
			addr_stack @a0, frame.cli_st
			a1 := t0
			invoke noise.read_message
			if r1 == 0 then
				r0 = 20
				goto .cleanup
			end

			// Msg 3: Client -> TCP -> Server (-> s, se)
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
				r0 = 21
				goto .cleanup
			end
			cli_x := r0  // m3_len

			a0 := cli_fd
			addr_stack @a1, frame.buf_a
			a2 := cli_x
			invoke osnet.send_all
			if r0 ~= cli_x then
				r0 = 22
				goto .cleanup
			end

			a0 := srv_fd
			addr_stack @a1, frame.buf_b
			a2 := cli_x
			invoke tcp_recv_exact
			if r0 ~= 0 then
				r0 = 23
				goto .cleanup
			end

			addr_stack @t0, frame.mp
			addr_stack @t1, frame.buf_b
			mem64[t0 + noise.MessageParams.src] = t1
			mem64[t0 + noise.MessageParams.src_len] = cli_x
			addr_stack @t1, frame.buf_a
			mem64[t0 + noise.MessageParams.dst] = t1
			t1 = 256
			mem64[t0 + noise.MessageParams.dst_cap] = t1
			addr_stack @a0, frame.srv_st
			a1 := t0
			invoke noise.read_message
			if r1 == 0 then
				r0 = 24
				goto .cleanup
			end

			// Split into bidirectional Noise_XX transport ciphers
			addr_stack @a0, frame.cli_st
			addr_stack @a1, frame.cli_tx
			addr_stack @a2, frame.cli_rx
			invoke noise.split
			if r0 == 0 then
				r0 = 25
				goto .cleanup
			end

			addr_stack @a0, frame.srv_st
			addr_stack @a1, frame.srv_tx
			addr_stack @a2, frame.srv_rx
			invoke noise.split
			if r0 == 0 then
				r0 = 26
				goto .cleanup
			end

			// ================================================================
			// 3. Encrypted C2S_LOGIN -> S2C_LOGIN_OK + S2C_REBUILD_NORMAL + S2C_ORBS_UPDATE
			// ================================================================
			a0 := cli_fd
			addr_stack @a1, frame.cli_tx
			a2 = proto.C2S_LOGIN
			a3 = 0
			a4 = 0
			invoke tcp_send_noise
			if r0 ~= 0 then
				r0 = 30
				goto .cleanup
			end

			// Server receives C2S_LOGIN
			a0 := srv_fd
			addr_stack @a1, frame.srv_rx
			addr_stack @a2, frame.buf_a
			a3 = 256
			addr_stack @a4, frame.hdr
			invoke tcp_recv_noise
			if r0 <s 0 then
				r0 = 31
				goto .cleanup
			end
			t0 = mem16[stack + frame.hdr + proto.PktHeader.opcode]
			if t0 ~= proto.C2S_LOGIN then
				r0 = 32
				goto .cleanup
			end

			// Server adds player at (32, 32)
			a0 := w_ptr
			a1 = 32
			a2 = 32
			invoke world.world_add_player
			if r0 ~= 1 then
				r0 = 33
				goto .cleanup
			end

			// Server sends S2C_LOGIN_OK (pid=1, spawn=(32,32), plane=0, rights=0)
			t0 = 1
			mem16[stack + frame.pkt_tmp + proto.PktLoginOk.player_idx] = t0
			t0 = 32
			mem16[stack + frame.pkt_tmp + proto.PktLoginOk.spawn_x] = t0
			mem16[stack + frame.pkt_tmp + proto.PktLoginOk.spawn_y] = t0
			t0 = 0
			mem8[stack + frame.pkt_tmp + proto.PktLoginOk.plane] = t0
			mem8[stack + frame.pkt_tmp + proto.PktLoginOk.rights] = t0

			a0 := srv_fd
			addr_stack @a1, frame.srv_tx
			a2 = proto.S2C_LOGIN_OK
			addr_stack @a3, frame.pkt_tmp
			a4 = 8
			invoke tcp_send_noise
			if r0 ~= 0 then
				r0 = 34
				goto .cleanup
			end

			// Server sends S2C_REBUILD_NORMAL (region=(50,50), player=(32,32), plane=0)
			t0 = 50
			mem16[stack + frame.pkt_tmp + proto.PktRebuildNormal.region_x] = t0
			mem16[stack + frame.pkt_tmp + proto.PktRebuildNormal.region_y] = t0
			t0 = 32
			mem16[stack + frame.pkt_tmp + proto.PktRebuildNormal.player_x] = t0
			mem16[stack + frame.pkt_tmp + proto.PktRebuildNormal.player_y] = t0
			t0 = 0
			mem8[stack + frame.pkt_tmp + proto.PktRebuildNormal.plane] = t0
			mem8[stack + frame.pkt_tmp + proto.PktRebuildNormal._pad] = t0

			a0 := srv_fd
			addr_stack @a1, frame.srv_tx
			a2 = proto.S2C_REBUILD_NORMAL
			addr_stack @a3, frame.pkt_tmp
			a4 = 10
			invoke tcp_send_noise
			if r0 ~= 0 then
				r0 = 35
				goto .cleanup
			end

			// Server sends S2C_ORBS_UPDATE (hp=10/10, pray=1/1, run=100, summ=1)
			t0 = 10
			mem8[stack + frame.pkt_tmp + proto.PktOrbsUpdate.hp_cur] = t0
			mem8[stack + frame.pkt_tmp + proto.PktOrbsUpdate.hp_max] = t0
			t0 = 1
			mem8[stack + frame.pkt_tmp + proto.PktOrbsUpdate.pray_cur] = t0
			mem8[stack + frame.pkt_tmp + proto.PktOrbsUpdate.pray_max] = t0
			t0 = 100
			mem8[stack + frame.pkt_tmp + proto.PktOrbsUpdate.run_energy] = t0
			t0 = 1
			mem8[stack + frame.pkt_tmp + proto.PktOrbsUpdate.summ_cur] = t0
			t0 = 0
			mem8[stack + frame.pkt_tmp + proto.PktOrbsUpdate.flags] = t0
			mem8[stack + frame.pkt_tmp + proto.PktOrbsUpdate._pad] = t0

			a0 := srv_fd
			addr_stack @a1, frame.srv_tx
			a2 = proto.S2C_ORBS_UPDATE
			addr_stack @a3, frame.pkt_tmp
			a4 = 8
			invoke tcp_send_noise
			if r0 ~= 0 then
				r0 = 36
				goto .cleanup
			end

			// Client receives & verifies S2C_LOGIN_OK
			a0 := cli_fd
			addr_stack @a1, frame.cli_rx
			addr_stack @a2, frame.buf_a
			a3 = 256
			addr_stack @a4, frame.hdr
			invoke tcp_recv_noise
			if r0 ~= 8 then
				r0 = 37
				goto .cleanup
			end
			t0 = mem16[stack + frame.hdr + proto.PktHeader.opcode]
			if t0 ~= proto.S2C_LOGIN_OK then
				r0 = 38
				goto .cleanup
			end
			t0 = mem16[stack + frame.buf_a + 4 + proto.PktLoginOk.player_idx]
			if t0 ~= 1 then
				r0 = 39
				goto .cleanup
			end
			cli_x = mem16[stack + frame.buf_a + 4 + proto.PktLoginOk.spawn_x]
			cli_y = mem16[stack + frame.buf_a + 4 + proto.PktLoginOk.spawn_y]
			if cli_x ~= 32 then
				r0 = 40
				goto .cleanup
			end
			if cli_y ~= 32 then
				r0 = 40
				goto .cleanup
			end

			// Client receives & verifies S2C_REBUILD_NORMAL
			a0 := cli_fd
			addr_stack @a1, frame.cli_rx
			addr_stack @a2, frame.buf_a
			a3 = 256
			addr_stack @a4, frame.hdr
			invoke tcp_recv_noise
			if r0 ~= 10 then
				r0 = 41
				goto .cleanup
			end
			t0 = mem16[stack + frame.hdr + proto.PktHeader.opcode]
			if t0 ~= proto.S2C_REBUILD_NORMAL then
				r0 = 42
				goto .cleanup
			end
			t0 = mem16[stack + frame.buf_a + 4 + proto.PktRebuildNormal.region_x]
			if t0 ~= 50 then
				r0 = 43
				goto .cleanup
			end

			// Client receives & verifies initial S2C_ORBS_UPDATE (run_energy == 100)
			a0 := cli_fd
			addr_stack @a1, frame.cli_rx
			addr_stack @a2, frame.buf_a
			a3 = 256
			addr_stack @a4, frame.hdr
			invoke tcp_recv_noise
			if r0 ~= 8 then
				r0 = 44
				goto .cleanup
			end
			t0 = mem16[stack + frame.hdr + proto.PktHeader.opcode]
			if t0 ~= proto.S2C_ORBS_UPDATE then
				r0 = 45
				goto .cleanup
			end
			t0 = mem8[stack + frame.buf_a + 4 + proto.PktOrbsUpdate.run_energy]
			if t0 ~= 100 then
				r0 = 46
				goto .cleanup
			end

			// ================================================================
			// 4. Encrypted C2S_WALK(dest=(36,32), run=1) -> Smart BFS + 2 Ticks + GPI Sync
			// ================================================================
			a0 := cli_fd
			addr_stack @a1, frame.cli_tx
			a2 = proto.C2S_WALK
			addr.near @a3, walk_payload
			a4 = 6
			invoke tcp_send_noise
			if r0 ~= 0 then
				r0 = 50
				goto .cleanup
			end

			// Server receives & decrypts C2S_WALK
			a0 := srv_fd
			addr_stack @a1, frame.srv_rx
			addr_stack @a2, frame.buf_a
			a3 = 256
			addr_stack @a4, frame.hdr
			invoke tcp_recv_noise
			if r0 ~= 6 then
				r0 = 51
				goto .cleanup
			end
			t0 = mem16[stack + frame.hdr + proto.PktHeader.opcode]
			if t0 ~= proto.C2S_WALK then
				r0 = 52
				goto .cleanup
			end

			// Server queues Smart BFS path from decoded C2S_WALK
			a0 := w_ptr
			a1 = 1
			a2 = mem16[stack + frame.buf_a + 4 + proto.PktWalk.dest_x]
			a3 = mem16[stack + frame.buf_a + 4 + proto.PktWalk.dest_y]
			a4 = mem8[stack + frame.buf_a + 4 + proto.PktWalk.run_ctrl]
			invoke world.world_queue_walk
			if r0 == 0 then
				r0 = 53
				goto .cleanup
			end

			// Tick 1: step world -> encode GPI -> encrypt & send over TCP
			a0 := w_ptr
			invoke world.world_step_tick

			a0 := w_ptr
			a1 = 1
			addr_stack @a2, frame.buf_b
			a3 = 256
			invoke world.world_build_gpi
			if r0 == 0 then
				r0 = 54
				goto .cleanup
			end
			a4 := r0
			a0 := srv_fd
			addr_stack @a1, frame.srv_tx
			a2 = proto.S2C_GPI_SYNC
			addr_stack @a3, frame.buf_b
			invoke tcp_send_noise
			if r0 ~= 0 then
				r0 = 55
				goto .cleanup
			end

			// Tick 2: step world -> encode GPI -> encrypt & send over TCP
			a0 := w_ptr
			invoke world.world_step_tick

			a0 := w_ptr
			a1 = 1
			addr_stack @a2, frame.buf_b
			a3 = 256
			invoke world.world_build_gpi
			if r0 == 0 then
				r0 = 56
				goto .cleanup
			end
			a4 := r0
			a0 := srv_fd
			addr_stack @a1, frame.srv_tx
			a2 = proto.S2C_GPI_SYNC
			addr_stack @a3, frame.buf_b
			invoke tcp_send_noise
			if r0 ~= 0 then
				r0 = 57
				goto .cleanup
			end

			// Server sends updated S2C_ORBS_UPDATE with drained run_energy from WorldState
			movi @t0, PLAYER1_OFF
			t1 := w_ptr
			t1 += t0
			t0 = mem8[t1 + world.PlayerSlot.hp_cur]
			mem8[stack + frame.pkt_tmp + proto.PktOrbsUpdate.hp_cur] = t0
			t0 = mem8[t1 + world.PlayerSlot.hp_max]
			mem8[stack + frame.pkt_tmp + proto.PktOrbsUpdate.hp_max] = t0
			t0 = mem8[t1 + world.PlayerSlot.pray_cur]
			mem8[stack + frame.pkt_tmp + proto.PktOrbsUpdate.pray_cur] = t0
			t0 = mem8[t1 + world.PlayerSlot.pray_max]
			mem8[stack + frame.pkt_tmp + proto.PktOrbsUpdate.pray_max] = t0
			t0 = mem8[t1 + world.PlayerSlot.run_energy]
			mem8[stack + frame.pkt_tmp + proto.PktOrbsUpdate.run_energy] = t0
			t0 = mem8[t1 + world.PlayerSlot.summ_cur]
			mem8[stack + frame.pkt_tmp + proto.PktOrbsUpdate.summ_cur] = t0
			t0 = mem8[t1 + world.PlayerSlot.run_enabled]
			mem8[stack + frame.pkt_tmp + proto.PktOrbsUpdate.flags] = t0
			t0 = 0
			mem8[stack + frame.pkt_tmp + proto.PktOrbsUpdate._pad] = t0

			a0 := srv_fd
			addr_stack @a1, frame.srv_tx
			a2 = proto.S2C_ORBS_UPDATE
			addr_stack @a3, frame.pkt_tmp
			a4 = 8
			invoke tcp_send_noise
			if r0 ~= 0 then
				r0 = 58
				goto .cleanup
			end

			// ================================================================
			// 5. Client Receives & Decodes GPI Sync (x2) + Orbs & Verifies (36, 32)
			// ================================================================

			// Receive Tick 1 S2C_GPI_SYNC
			a0 := cli_fd
			addr_stack @a1, frame.cli_rx
			addr_stack @a2, frame.buf_a
			a3 = 256
			addr_stack @a4, frame.hdr
			invoke tcp_recv_noise
			if r0 <=s 0 then
				r0 = 60
				goto .cleanup
			end
			t0 = mem16[stack + frame.hdr + proto.PktHeader.opcode]
			if t0 ~= proto.S2C_GPI_SYNC then
				r0 = 61
				goto .cleanup
			end

			a1 := r0
			addr_stack @a0, frame.buf_a + 4
			addr_stack @a2, frame.self_out
			a3 = 0
			a4 = 0
			invoke sync.gpi_decode_local
			if r0 ~= 0 then
				r0 = 62
				goto .cleanup
			end
			t0 = mem8[stack + frame.self_out + sync.PlayerSyncDelta.move_kind]
			if t0 ~= sync.MOVE_RUN then
				r0 = 63
				goto .cleanup
			end

			// Apply Tick 1 dir1 + dir2 to client local (cli_x, cli_y)
			a0 = mem8[stack + frame.self_out + sync.PlayerSyncDelta.dir1]
			invoke world.dir_dx
			cli_x += r0
			a0 = mem8[stack + frame.self_out + sync.PlayerSyncDelta.dir1]
			invoke world.dir_dy
			cli_y += r0
			a0 = mem8[stack + frame.self_out + sync.PlayerSyncDelta.dir2]
			invoke world.dir_dx
			cli_x += r0
			a0 = mem8[stack + frame.self_out + sync.PlayerSyncDelta.dir2]
			invoke world.dir_dy
			cli_y += r0

			if cli_x ~= 34 then
				r0 = 64
				goto .cleanup
			end
			if cli_y ~= 32 then
				r0 = 64
				goto .cleanup
			end

			// Receive Tick 2 S2C_GPI_SYNC
			a0 := cli_fd
			addr_stack @a1, frame.cli_rx
			addr_stack @a2, frame.buf_a
			a3 = 256
			addr_stack @a4, frame.hdr
			invoke tcp_recv_noise
			if r0 <=s 0 then
				r0 = 65
				goto .cleanup
			end
			t0 = mem16[stack + frame.hdr + proto.PktHeader.opcode]
			if t0 ~= proto.S2C_GPI_SYNC then
				r0 = 66
				goto .cleanup
			end

			a1 := r0
			addr_stack @a0, frame.buf_a + 4
			addr_stack @a2, frame.self_out
			a3 = 0
			a4 = 0
			invoke sync.gpi_decode_local
			if r0 ~= 0 then
				r0 = 67
				goto .cleanup
			end
			t0 = mem8[stack + frame.self_out + sync.PlayerSyncDelta.move_kind]
			if t0 ~= sync.MOVE_RUN then
				r0 = 68
				goto .cleanup
			end

			// Apply Tick 2 dir1 + dir2 -> exact destination (36, 32)!
			a0 = mem8[stack + frame.self_out + sync.PlayerSyncDelta.dir1]
			invoke world.dir_dx
			cli_x += r0
			a0 = mem8[stack + frame.self_out + sync.PlayerSyncDelta.dir1]
			invoke world.dir_dy
			cli_y += r0
			a0 = mem8[stack + frame.self_out + sync.PlayerSyncDelta.dir2]
			invoke world.dir_dx
			cli_x += r0
			a0 = mem8[stack + frame.self_out + sync.PlayerSyncDelta.dir2]
			invoke world.dir_dy
			cli_y += r0

			if cli_x ~= 36 then
				r0 = 69
				goto .cleanup
			end
			if cli_y ~= 32 then
				r0 = 69
				goto .cleanup
			end

			// Receive updated S2C_ORBS_UPDATE & assert run energy drained (100 -> 98)
			a0 := cli_fd
			addr_stack @a1, frame.cli_rx
			addr_stack @a2, frame.buf_a
			a3 = 256
			addr_stack @a4, frame.hdr
			invoke tcp_recv_noise
			if r0 ~= 8 then
				r0 = 70
				goto .cleanup
			end
			t0 = mem16[stack + frame.hdr + proto.PktHeader.opcode]
			if t0 ~= proto.S2C_ORBS_UPDATE then
				r0 = 71
				goto .cleanup
			end
			t0 = mem8[stack + frame.buf_a + 4 + proto.PktOrbsUpdate.run_energy]
			if t0 ~= 98 then
				r0 = 72
				goto .cleanup
			end

			// Cross-check authoritative WorldState matches client decoded state
			t0 = mem64[w_ptr + world.WorldState.tick_count]
			if t0 ~= 2 then
				r0 = 73
				goto .cleanup
			end
			movi @t0, PLAYER1_OFF
			t1 := w_ptr
			t1 += t0
			t0 = mem16[t1 + world.PlayerSlot.x]
			if t0 ~= 36 then
				r0 = 74
				goto .cleanup
			end
			t0 = mem16[t1 + world.PlayerSlot.y]
			if t0 ~= 32 then
				r0 = 75
				goto .cleanup
			end

			// ================================================================
			// 6. Print PASS banner & clean up sockets + arena
			// ================================================================
			a0 = io.STDOUT_FD
			addr.near @a1, msg_pass
			a2 = MSG_PASS_LEN
			invoke io.write_all
			t0 = MSG_PASS_LEN
			if r0 ~= t0 then
				r0 = 80
				goto .cleanup
			end
			r0 = 0

			.cleanup:
			mem64[stack + frame.exit_code] = r0
			if cli_fd >=s 0 then
				a0 := cli_fd
				invoke osnet.close
			end
			if srv_fd >=s 0 then
				a0 := srv_fd
				invoke osnet.close
			end
			if lfd >=s 0 then
				a0 := lfd
				invoke osnet.close
			end
			if w_ptr ~= 0 then
				a0 := w_ptr
				movi @a1, WORLD_ARENA_BYTES
				invoke vm.free
			end
			r0 = mem64[stack + frame.exit_code]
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
emit col.text
emit pathfind.text
emit proto.text
emit sync.text
emit world.text
emit osnet.text
emit vm.text
emit io.text
emit world.rodata

align host.PAGE_SIZE
text_end:
	emit host.footer
mem_end:
