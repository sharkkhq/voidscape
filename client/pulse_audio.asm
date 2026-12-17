// client/pulse_audio.asm — Zero-Libc Linux AF_UNIX PulseAudio Native Protocol v16 AudioProcs Backend
// Works on WSLg (/mnt/wslg/PulseServer) & PipeWire-Pulse / PulseAudio Linux (/run/user/1000/pulse/native)
// with zero .so dependencies. On non-Linux ABIs (Darwin/Win64), exports a clean ERR_UNSUPPORTED stub.

import "std/os/audio.asm" as os_audio

if_abi linux
	import "std/abi/linux.asm" as sys
end

PULSE_CTX_BYTES = 128

if_abi none
else
	// hydro: function init_procs(procs: *u8, ctx: *u8): i64
	contract init_procs
		inputs    abi.arg0, abi.arg1
		outputs   abi.ret0
		clobbers  abi.volatile, abi.lr, flags
		stack_max 64
		stack_net 0
	end
end

if_abi linux

	_AF_UNIX      = 1
	_SOCK_STREAM  = 1
	_SOCK_CLOEXEC = 0x80000
	_MSG_DONTWAIT = 0x40
	_MSG_NOSIGNAL = 0x4000
	_EAGAIN       = -11

	struct PulseCtx, layout=c
		fd:           i32
		stream_idx:   u32
		credit_bytes: u32
		rx_state:     u32
		rx_have:      u32
		rx_need:      u32
		rx_chan:      u32
		dead:         u32
		rx_buf:       u8[96]
	end
	assert PulseCtx.SIZE == PULSE_CTX_BYTES

	region rodata

		_path_wslg:
			byte "/mnt/wslg/PulseServer", 0
		_path_run1000:
			byte "/run/user/1000/pulse/native", 0

		// Pre-encoded PulseAudio v16 PA_COMMAND_AUTH (cmd=8, seq=0, ver=16, 256B anonymous cookie) — 296 B
		_pkt_auth:
			byte 0x00, 0x00, 0x01, 0x14, 0xFF, 0xFF, 0xFF, 0xFF, 0,0,0,0, 0,0,0,0, 0,0,0,0
			byte 'L', 0,0,0,8,  'L', 0,0,0,0,  'L', 0,0,0,16
			byte 'x', 0,0,1,0
			qword 0, 0, 0, 0
			qword 0, 0, 0, 0
			qword 0, 0, 0, 0
			qword 0, 0, 0, 0
			qword 0, 0, 0, 0
			qword 0, 0, 0, 0
			qword 0, 0, 0, 0
			qword 0, 0, 0, 0

		// Pre-encoded PulseAudio v16 PA_COMMAND_SET_CLIENT_NAME (cmd=9, seq=1, proplist application.name="Voidscape") — 70 B
		_pkt_name:
			byte 0x00, 0x00, 0x00, 0x32, 0xFF, 0xFF, 0xFF, 0xFF, 0,0,0,0, 0,0,0,0, 0,0,0,0
			byte 'L', 0,0,0,9,  'L', 0,0,0,1
			byte 'P', 't', "application.name", 0
			byte 'L', 0,0,0,10, 'x', 0,0,0,10, "Voidscape", 0, 'N'

		// Pre-encoded PulseAudio v16 PA_COMMAND_CREATE_PLAYBACK_STREAM (48000 Hz, 2ch, S16LE, corked=0, adjust_latency=1) — 99 B
		_pkt_create:
			byte 0x00, 0x00, 0x00, 0x4F, 0xFF, 0xFF, 0xFF, 0xFF, 0,0,0,0, 0,0,0,0, 0,0,0,0
			byte 'L', 0,0,0,3,  'L', 0,0,0,2
			byte 'a', 3, 2, 0x00, 0x00, 0xBB, 0x80
			byte 'm', 2, 1, 2
			byte 'L', 0xFF, 0xFF, 0xFF, 0xFF, 'N'
			byte 'L', 0x00, 0x00, 0x40, 0x00
			byte '0'
			byte 'L', 0x00, 0x00, 0x20, 0x00
			byte 'L', 0x00, 0x00, 0x04, 0x00
			byte 'L', 0x00, 0x00, 0x04, 0x00
			byte 'L', 0,0,0,0
			byte 'v', 2, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00
			byte '0','0','0','0','0','0','0'
			byte '0','1','P','N'
			byte '1','0'
			byte '0','0','0'

	end

	region text

		// Reads big-endian u32 from mem8[a0 + 0..3]
		_rd_be32:
			do
				let a0 @ abi.arg0, r0 @ abi.ret0, t0 @ abi.t0, t1 @ abi.t1
				t0:32 = mem8[a0 + 0]
				t0:32 <<= 24
				t1:32 = mem8[a0 + 1]
				t1:32 <<= 16
				t0:32 |= t1:32
				t1:32 = mem8[a0 + 2]
				t1:32 <<= 8
				t0:32 |= t1:32
				t1:32 = mem8[a0 + 3]
				t0:32 |= t1:32
				r0:32 = t0:32
				ret
			end

		// Writes big-endian u32 (a1) to mem8[a0 + 0..3]
		_wr_be32:
			do
				let a0 @ abi.arg0, a1 @ abi.arg1, t0 @ abi.t0
				t0:32 = a1:32
				t0:32 >>= 24
				mem8[a0 + 0] = t0:32
				t0:32 = a1:32
				t0:32 >>= 16
				mem8[a0 + 1] = t0:32
				t0:32 = a1:32
				t0:32 >>= 8
				mem8[a0 + 2] = t0:32
				mem8[a0 + 3] = a1:32
				ret
			end

		// _send_all(fd: i32, buf: *const u8, len: u64) -> i64 (0 OK, <0 err)
		_send_all:
			do
				let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3, a4 @ abi.arg4, a5 @ abi.arg5
				let r0 @ abi.ret0, t0 @ abi.t0
				let s_fd @ abi.s0, s_buf @ abi.s1, s_rem @ abi.s2
				frame save abi.s0, abi.s1, abi.s2, align 16
					s_fd  = a0
					s_buf = a1
					s_rem = a2
					.sa_lp:
					if s_rem == 0 then
						r0 = 0
						goto .sa_done
					end
					a0 = s_fd
					a1 = s_buf
					a2 = s_rem
					movi @a3, _MSG_NOSIGNAL
					a4 = 0
					a5 = 0
					if_arch x86
						mov r10, @a3
					elseif_arch aarch64
					end
					sys_trap sys.SYS_SENDTO
					if r0 <=s 0 then
						movi @t0, -4
						if r0 == t0 then
							goto .sa_lp // EINTR
						end
						movi @t0, _EAGAIN
						if r0 == t0 then
							goto .sa_lp // brief retry on partial non-blocking write
						end
						r0 = os_audio.ERR_IO
						goto .sa_done
					end
					s_buf += r0
					s_rem -= r0
					goto .sa_lp
					.sa_done:
				end
				ret
			end

		// _recv_exact(fd: i32, buf: *u8, len: u64) -> i64 (0 OK, <0 err)
		_recv_exact:
			do
				let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3, a4 @ abi.arg4, a5 @ abi.arg5
				let r0 @ abi.ret0, t0 @ abi.t0
				let s_fd @ abi.s0, s_buf @ abi.s1, s_rem @ abi.s2
				frame save abi.s0, abi.s1, abi.s2, align 16
					s_fd  = a0
					s_buf = a1
					s_rem = a2
					.re_lp:
					if s_rem == 0 then
						r0 = 0
						goto .re_done
					end
					a0 = s_fd
					a1 = s_buf
					a2 = s_rem
					a3 = 0
					a4 = 0
					a5 = 0
					if_arch x86
						mov r10, @a3
					elseif_arch aarch64
					end
					sys_trap sys.SYS_RECVFROM
					if r0 <=s 0 then
						movi @t0, -4
						if r0 == t0 then
							goto .re_lp // EINTR
						end
						r0 = os_audio.ERR_IO
						goto .re_done
					end
					s_buf += r0
					s_rem -= r0
					goto .re_lp
					.re_done:
				end
				ret
			end

		// _recv_pkt_blocking(fd: i32, body_dst: *u8, body_cap: u64) -> i64 (body_len >= 0, or <0 err)
		_recv_pkt_blocking:
			do
				let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2
				let r0 @ abi.ret0, t0 @ abi.t0
				let s_fd @ abi.s0, s_dst @ abi.s1, s_cap @ abi.s2, s_len @ abi.s3, s_rem @ abi.s4
				frame save abi.lr, abi.s0, abi.s1, abi.s2, abi.s3, abi.s4, locals(hdr: u8[20], dump: u8[64]), align 16
					s_fd  = a0
					s_dst = a1
					s_cap = a2
					a0 = s_fd
					addr_stack @a1, frame.hdr
					a2 = 20
					invoke _recv_exact
					if r0 <s 0 then
						goto .rpb_done
					end
					addr_stack @a0, frame.hdr
					invoke _rd_be32
					s_len = r0
					if s_len == 0 then
						r0 = 0
						goto .rpb_done
					end
					t0 = s_len
					if t0 >u s_cap then
						t0 = s_cap
					end
					s_rem = s_len
					s_rem -= t0
					if t0 >u 0 then
						a0 = s_fd
						a1 = s_dst
						a2 = t0
						invoke _recv_exact
						if r0 <s 0 then
							goto .rpb_done
						end
					end
					.rpb_drain:
					if s_rem == 0 then
						r0 = s_len
						goto .rpb_done
					end
					t0 = s_rem
					if t0 >u 64 then
						t0 = 64
					end
					a0 = s_fd
					addr_stack @a1, frame.dump
					a2 = t0
					invoke _recv_exact
					if r0 <s 0 then
						goto .rpb_done
					end
					s_rem -= t0
					goto .rpb_drain
					.rpb_done:
				end
				ret
			end

		// _connect_unix(path_z: *const u8) -> i64 (fd >= 0 or <0 err)
		_connect_unix:
			do
				let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2
				let r0 @ abi.ret0, t0 @ abi.t0, t1 @ abi.t1
				let s_path @ abi.s0, s_fd @ abi.s1, s_len @ abi.s2
				frame save abi.s0, abi.s1, abi.s2, locals(sa: u8[112]), align 16
					s_path = a0
					a0 = _AF_UNIX
					movi @a1, _SOCK_STREAM | _SOCK_CLOEXEC
					a2 = 0
					sys_trap sys.SYS_SOCKET
					if r0 <s 0 then
						goto .cu_done
					end
					s_fd = r0

					// Zero sockaddr_un (112B) & write sun_family = AF_UNIX (1) + path
					addr_stack @t0, frame.sa
					t1 = 0
					a0 = 0
					.cu_z:
					if t1 <u 112 then
						a1 = t0
						a1 += t1
						mem64[a1] = a0
						t1 += 8
						goto .cu_z
					end
					t1 = _AF_UNIX
					mem16[t0] = t1:32
					s_len = 0
					.cu_cp:
					if s_len <u 107 then
						a0 = s_path
						a0 += s_len
						t1:32 = mem8[a0]
						a1 = t0
						a1 += 2
						a1 += s_len
						mem8[a1] = t1:32
						if t1:32 == 0 then
							goto .cu_conn
						end
						s_len += 1
						goto .cu_cp
					end
					.cu_conn:
					a0 = s_fd
					addr_stack @a1, frame.sa
					a2 = s_len
					a2 += 3
					sys_trap sys.SYS_CONNECT
					if r0 <s 0 then
						a0 = s_fd
						sys_trap sys.SYS_CLOSE
						r0 = os_audio.ERR_OPEN
						goto .cu_done
					end
					r0 = s_fd
					.cu_done:
				end
				ret
			end

		// _drain_rx(ctx: *PulseCtx) — non-blockingly drains PulseAudio control packets & credits PA_COMMAND_REQUEST (61)
		_drain_rx:
			do
				let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3, a4 @ abi.arg4, a5 @ abi.arg5
				let r0 @ abi.ret0, t0 @ abi.t0, t1 @ abi.t1
				let s_ctx @ abi.s0, s_fd @ abi.s1, s_lim @ abi.s2
				frame save abi.lr, abi.s0, abi.s1, abi.s2, locals(trash: u8[64]), align 16
					s_ctx = a0
					s_fd:32 = mem32[s_ctx + PulseCtx.fd]
					if s_fd:32 <s 0 then
						goto .dr_done
					end
					s_lim = 0
					.dr_lp:
					if s_lim >=u 32 then
						goto .dr_done
					end
					s_lim += 1

					t0:32 = mem32[s_ctx + PulseCtx.rx_state]
					if t0:32 == 0 then
						// State 0: accumulate 20-byte pstream header in rx_buf[0..19]
						t0:32 = mem32[s_ctx + PulseCtx.rx_have]
						t1 = 20
						t1 -= t0
						a0 = s_fd
						a1 = s_ctx
						a1 += PulseCtx.rx_buf
						a1 += t0
						a2 = t1
						movi @a3, _MSG_DONTWAIT
						a4 = 0
						a5 = 0
						if_arch x86
							mov r10, @a3
						elseif_arch aarch64
						end
						sys_trap sys.SYS_RECVFROM
						movi @t0, _EAGAIN
						if r0 == t0 then
							goto .dr_done
						end
						movi @t0, -4
						if r0 == t0 then
							goto .dr_done
						end
						if r0 <=s 0 then
							t0 = 1
							mem32[s_ctx + PulseCtx.dead] = t0:32
							goto .dr_done
						end
						t0:32 = mem32[s_ctx + PulseCtx.rx_have]
						t0 += r0
						mem32[s_ctx + PulseCtx.rx_have] = t0:32
						if t0 <u 20 then
							goto .dr_done
						end
						// Header complete: parse length & channel
						a0 = s_ctx
						a0 += PulseCtx.rx_buf
						invoke _rd_be32
						mem32[s_ctx + PulseCtx.rx_need] = r0:32
						a0 = s_ctx
						a0 += PulseCtx.rx_buf + 4
						invoke _rd_be32
						mem32[s_ctx + PulseCtx.rx_chan] = r0:32
						t1 = 0
						mem32[s_ctx + PulseCtx.rx_have] = t1:32
						t0:32 = mem32[s_ctx + PulseCtx.rx_need]
						if t0:32 == 0 then
							goto .dr_lp
						end
						t0 = 1
						mem32[s_ctx + PulseCtx.rx_state] = t0:32
						goto .dr_lp
					end

					// State 1: accumulate rx_need body bytes (store first 96B in rx_buf, discard tail)
					t0:32 = mem32[s_ctx + PulseCtx.rx_have]
					t1:32 = mem32[s_ctx + PulseCtx.rx_need]
					if t0 <u 96 then
						a2 = t1
						a2 -= t0
						a3 = t0
						a3 += a2
						if a3 >u 96 then
							a2 = 96
							a2 -= t0
						end
						a1 = s_ctx
						a1 += PulseCtx.rx_buf
						a1 += t0
					else
						a2 = t1
						a2 -= t0
						if a2 >u 64 then
							a2 = 64
						end
						addr_stack @a1, frame.trash
					end
					a0 = s_fd
					movi @a3, _MSG_DONTWAIT
					a4 = 0
					a5 = 0
					if_arch x86
						mov r10, @a3
					elseif_arch aarch64
					end
					sys_trap sys.SYS_RECVFROM
					movi @t0, _EAGAIN
					if r0 == t0 then
						goto .dr_done
					end
					movi @t0, -4
					if r0 == t0 then
						goto .dr_done
					end
					if r0 <=s 0 then
						t0 = 1
						mem32[s_ctx + PulseCtx.dead] = t0:32
						goto .dr_done
					end
					t0:32 = mem32[s_ctx + PulseCtx.rx_have]
					t0 += r0
					mem32[s_ctx + PulseCtx.rx_have] = t0:32
					t1:32 = mem32[s_ctx + PulseCtx.rx_need]
					if t0 <u t1 then
						goto .dr_done
					end
					// Body complete: check if PA_COMMAND_REQUEST (chan=0xFFFFFFFF, len>=20, cmd=61)
					t0:32 = mem32[s_ctx + PulseCtx.rx_chan]
					movi @a0, 0xFFFFFFFF
					if t0:32 == a0:32 then
						if t1:32 >=u 20 then
							a0 = s_ctx
							a0 += PulseCtx.rx_buf + 1
							invoke _rd_be32
							if r0:32 == 61 then
								a0 = s_ctx
								a0 += PulseCtx.rx_buf + 11
								invoke _rd_be32
								t0:32 = mem32[s_ctx + PulseCtx.stream_idx]
								if r0:32 == t0:32 then
									a0 = s_ctx
									a0 += PulseCtx.rx_buf + 16
									invoke _rd_be32
									t0:32 = mem32[s_ctx + PulseCtx.credit_bytes]
									t0:32 += r0:32
									mem32[s_ctx + PulseCtx.credit_bytes] = t0:32
								end
							end
						end
					end
					t0 = 0
					mem32[s_ctx + PulseCtx.rx_state] = t0:32
					mem32[s_ctx + PulseCtx.rx_have]  = t0:32
					mem32[s_ctx + PulseCtx.rx_need]  = t0:32
					goto .dr_lp
					.dr_done:
				end
				ret
			end

		// AudioProcs.open(user_ctx: *PulseCtx, cfg: *const AudioConfig) -> i64
		_pa_open:
			do
				let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2
				let r0 @ abi.ret0, t0 @ abi.t0, t1 @ abi.t1
				let s_ctx @ abi.s0, s_fd @ abi.s1, s_tries @ abi.s2
				frame save abi.lr, abi.s0, abi.s1, abi.s2, locals(body: u8[96]), align 16
					s_ctx = a0
					// Zero PulseCtx
					t0 = 0
					t1 = 0
					.po_z:
					if t0 <u PULSE_CTX_BYTES then
						a1 = s_ctx
						a1 += t0
						mem64[a1] = t1
						t0 += 8
						goto .po_z
					end
					t0 = -1
					mem32[s_ctx + PulseCtx.fd] = t0:32

					// Try WSLg PulseServer first, then /run/user/1000/pulse/native
					addr @a0, _path_wslg
					invoke _connect_unix
					if r0 <s 0 then
						addr @a0, _path_run1000
						invoke _connect_unix
						if r0 <s 0 then
							r0 = os_audio.ERR_OPEN
							goto .po_done
						end
					end
					s_fd = r0
					mem32[s_ctx + PulseCtx.fd] = s_fd:32

					// 1. PA_COMMAND_AUTH (296 B)
					a0 = s_fd
					addr @a1, _pkt_auth
					a2 = 296
					invoke _send_all
					if r0 <s 0 then
						goto .po_fail
					end
					a0 = s_fd
					addr_stack @a1, frame.body
					a2 = 96
					invoke _recv_pkt_blocking
					if r0 <s 15 then
						goto .po_fail
					end
					addr_stack @a0, frame.body
					a0 += 1
					invoke _rd_be32
					if r0:32 ~= 2 then
						goto .po_fail
					end

					// 2. PA_COMMAND_SET_CLIENT_NAME (70 B)
					a0 = s_fd
					addr @a1, _pkt_name
					a2 = 70
					invoke _send_all
					if r0 <s 0 then
						goto .po_fail
					end
					a0 = s_fd
					addr_stack @a1, frame.body
					a2 = 96
					invoke _recv_pkt_blocking
					if r0 <s 15 then
						goto .po_fail
					end

					// 3. PA_COMMAND_CREATE_PLAYBACK_STREAM (99 B)
					a0 = s_fd
					addr @a1, _pkt_create
					a2 = 99
					invoke _send_all
					if r0 <s 0 then
						goto .po_fail
					end

					s_tries = 0
					.po_wait_create:
					if s_tries >=u 16 then
						goto .po_fail
					end
					s_tries += 1
					a0 = s_fd
					addr_stack @a1, frame.body
					a2 = 96
					invoke _recv_pkt_blocking
					if r0 <s 25 then
						goto .po_wait_create
					end
					addr_stack @a0, frame.body
					a0 += 1
					invoke _rd_be32
					if r0:32 ~= 2 then
						goto .po_wait_create
					end
					addr_stack @a0, frame.body
					a0 += 6
					invoke _rd_be32
					if r0:32 ~= 2 then
						goto .po_wait_create
					end

					// Extract stream_idx (body[11..15]) & initial credit_bytes (body[21..25])
					addr_stack @a0, frame.body
					a0 += 11
					invoke _rd_be32
					mem32[s_ctx + PulseCtx.stream_idx] = r0:32
					addr_stack @a0, frame.body
					a0 += 21
					invoke _rd_be32
					mem32[s_ctx + PulseCtx.credit_bytes] = r0:32

					// Flip fd to O_NONBLOCK for zero-stall 60 FPS frame pumping
					a0 = s_fd
					a1 = sys.F_GETFL
					a2 = 0
					sys_trap sys.SYS_FCNTL
					if r0 >=s 0 then
						t0 = r0
						t0 |= sys.O_NONBLOCK
						a0 = s_fd
						a1 = sys.F_SETFL
						a2 = t0
						sys_trap sys.SYS_FCNTL
					end
					r0 = os_audio.OK
					goto .po_done

					.po_fail:
					a0 = s_fd
					sys_trap sys.SYS_CLOSE
					t0 = -1
					mem32[s_ctx + PulseCtx.fd] = t0:32
					r0 = os_audio.ERR_OPEN
					.po_done:
				end
				ret
			end

		// AudioProcs.write(user_ctx: *PulseCtx, pcm_ptr: *const u8, frames: u32) -> i64 (frames consumed)
		_pa_write:
			do
				let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2
				let r0 @ abi.ret0, t0 @ abi.t0
				let s_ctx @ abi.s0, s_pcm @ abi.s1, s_frames @ abi.s2, s_bytes @ abi.s3, s_fd @ abi.s4
				frame save abi.lr, abi.s0, abi.s1, abi.s2, abi.s3, abi.s4, locals(hdr: u8[20]), align 16
					s_ctx    = a0
					s_pcm    = a1
					s_frames:32 = a2:32
					s_fd:32  = mem32[s_ctx + PulseCtx.fd]
					if s_fd:32 <s 0 then
						r0 = s_frames
						goto .pw_done
					end
					t0:32 = mem32[s_ctx + PulseCtx.dead]
					if t0:32 ~= 0 then
						r0 = s_frames
						goto .pw_done
					end

					// Always drain incoming PA_COMMAND_REQUEST credits first
					a0 = s_ctx
					invoke _drain_rx
					t0:32 = mem32[s_ctx + PulseCtx.dead]
					if t0:32 ~= 0 then
						r0 = s_frames
						goto .pw_done
					end
					if s_frames == 0 then
						r0 = 0
						goto .pw_done
					end
					if s_pcm == 0 then
						r0 = 0
						goto .pw_done
					end

					t0:32 = mem32[s_ctx + PulseCtx.credit_bytes]
					t0:32 >>= 2 // 4 bytes per stereo S16LE frame
					if t0:32 == 0 then
						r0 = 0
						goto .pw_done
					end
					if s_frames >u t0 then
						s_frames = t0
					end
					if s_frames >u 1024 then
						s_frames = 1024
					end
					s_bytes = s_frames
					s_bytes <<= 2

					// Build 20-byte pstream data header: [len_be, stream_idx_be, 0, 0, 0]
					addr_stack @a0, frame.hdr
					a1 = s_bytes
					invoke _wr_be32
					addr_stack @a0, frame.hdr
					a0 += 4
					a1:32 = mem32[s_ctx + PulseCtx.stream_idx]
					invoke _wr_be32
					addr_stack @t0, frame.hdr
					a1 = 0
					mem32[t0 + 8]  = a1:32
					mem32[t0 + 12] = a1:32
					mem32[t0 + 16] = a1:32

					a0 = s_fd
					addr_stack @a1, frame.hdr
					a2 = 20
					invoke _send_all
					if r0 <s 0 then
						t0 = 1
						mem32[s_ctx + PulseCtx.dead] = t0:32
						r0 = s_frames
						goto .pw_done
					end
					a0 = s_fd
					a1 = s_pcm
					a2 = s_bytes
					invoke _send_all
					if r0 <s 0 then
						t0 = 1
						mem32[s_ctx + PulseCtx.dead] = t0:32
						r0 = s_frames
						goto .pw_done
					end

					t0:32 = mem32[s_ctx + PulseCtx.credit_bytes]
					t0:32 -= s_bytes:32
					mem32[s_ctx + PulseCtx.credit_bytes] = t0:32
					r0 = s_frames
					.pw_done:
				end
				ret
			end

		_pa_pause:
			do
				let r0 @ abi.ret0
				r0 = 0
				ret
			end

		_pa_close:
			do
				let a0 @ abi.arg0, r0 @ abi.ret0, t0 @ abi.t0
				let s_ctx @ abi.s0
				frame save abi.s0, align 16
					s_ctx = a0
					t0:32 = mem32[s_ctx + PulseCtx.fd]
					if t0:32 >=s 0 then
						a0 = t0
						sys_trap sys.SYS_CLOSE
					end
					t0 = -1
					mem32[s_ctx + PulseCtx.fd] = t0:32
					r0 = 0
				end
				ret
			end

		// Public: init_procs(procs: *AudioProcs, ctx: *PulseCtx) -> i64 (0 OK)
		init_procs:
			do
				let a0 @ abi.arg0, a1 @ abi.arg1, r0 @ abi.ret0, t0 @ abi.t0
				if a0 == 0 then
					r0 = os_audio.ERR_INVALID
					ret
				end
				if a1 == 0 then
					r0 = os_audio.ERR_INVALID
					ret
				end
				addr @t0, _pa_open
				mem64[a0 + os_audio.AudioProcs.open] = t0
				addr @t0, _pa_write
				mem64[a0 + os_audio.AudioProcs.write] = t0
				addr @t0, _pa_pause
				mem64[a0 + os_audio.AudioProcs.pause] = t0
				addr @t0, _pa_close
				mem64[a0 + os_audio.AudioProcs.close] = t0
				mem64[a0 + os_audio.AudioProcs.user_ctx] = a1
				r0 = os_audio.OK
				ret
			end

	end

else

	region rodata
	end

	region text
		init_procs:
			do
				let r0 @ abi.ret0
				r0 = os_audio.ERR_UNSUPPORTED
				ret
			end
	end

end
