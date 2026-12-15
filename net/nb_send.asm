// net/nb_send.asm — Single-Call Non-Blocking TCP Send & Cross-OS Shutdown Signal Setup
// Zero-byte-on-import, pin-safe portable Sapphire module across Linux, macOS, and Windows.
// Never loops after sending K > 0 bytes: returns K immediately so non-blocking tx_buf
// never re-transmits already-sent ciphertext on -EAGAIN.
//
// Root spines emit:
//   emit nbsend.text
//   (and on win64: emit nbsend.rdata / nbsend.iat / nbsend.idt)

module_version 1, 0, 0

if_abi linux
	import "std/abi/linux.asm" as sys

	_SIG_IGN       = 1
	_SIG_BLOCK     = 0
	_SFD_NONBLOCK  = 0x800
	_SFD_CLOEXEC   = 0x80000
	_SFD_FLAGS     = _SFD_NONBLOCK | _SFD_CLOEXEC
	_STOP_SIG_MASK = (1 << (sys.SIGINT - 1)) | (1 << (sys.SIGTERM - 1))

	struct KernelSigAction, layout=c
		sa_handler:  u64
		sa_flags:    u64
		sa_restorer: u64
		sa_mask:     u64
	end
	assert KernelSigAction.SIZE == 32
	assert KernelSigAction.sa_handler == 0
	assert KernelSigAction.sa_flags == 8
	assert KernelSigAction.sa_restorer == 16
	assert KernelSigAction.sa_mask == 24
elseif_abi darwin
	import "std/abi/darwin.asm" as dar

	_DAR_SYS_SIGACTION = 46
	_DAR_SIG_IGN       = 1
	_DAR_SIGINT        = 2
	_DAR_SIGPIPE       = 13
	_DAR_SIGTERM       = 15
	_DAR_EVFILT_SIGNAL = -6
	_DAR_EV_SIG_FLAGS  = dar.EV_ADD | dar.EV_ENABLE | dar.EV_CLEAR

	struct DarwinSigAction, layout=c
		sa_handler: u64
		sa_tramp:   u64
		sa_mask:    u32
		sa_flags:   u32
	end
	assert DarwinSigAction.SIZE == 24
	assert DarwinSigAction.sa_handler == 0
	assert DarwinSigAction.sa_tramp == 8
	assert DarwinSigAction.sa_mask == 16
	assert DarwinSigAction.sa_flags == 20
elseif_abi win64
	_WSAEWOULDBLOCK = 10035
	_WIN_SEND_CLAMP = 0x40000000
	_NEG_EAGAIN     = -11

	contract iat_send
		callback
			inputs    abi.arg0, abi.arg1, abi.arg2, abi.arg3
			outputs   abi.ret0
			clobbers  abi.volatile, flags
			stack_max 0
			stack_net 0
		end

		contract iat_WSAGetLastError
			callback
				inputs    none
				outputs   abi.ret0
				clobbers  abi.volatile, flags
				stack_max 0
				stack_net 0
			end
		end

		// hydro: function send_some(fd: i32, buf: *const u8, len: usize): isize
		if_abi win64
			contract send_some
				inputs    abi.arg0, abi.arg1, abi.arg2
				outputs   abi.ret0
				clobbers  abi.volatile, abi.lr, flags
				stack_max 128
				stack_net 0
			end
		else
			contract send_some
				inputs    abi.arg0, abi.arg1, abi.arg2
				outputs   abi.ret0
				clobbers  abi.arg0, abi.arg1, abi.arg2, abi.arg3, abi.arg4, abi.arg5, abi.t0, abi.syscall_clobbers, flags
				stack_max 48
				stack_net 0
			end
		end

		// hydro: function setup_shutdown_signals(poller_handle: i64, stop_user_data: u64): i64
		if_abi win64
			contract setup_shutdown_signals
				inputs    abi.arg0, abi.arg1
				outputs   abi.ret0
				clobbers  none
				stack_max 0
				stack_net 0
			end
		else
			contract setup_shutdown_signals
				inputs    abi.arg0, abi.arg1
				outputs   abi.ret0
				clobbers  abi.volatile_gp, abi.syscall_clobbers, flags
				stack_max 160
				stack_net 0
			end
		end

		region text
		align 16
		send_some:
			if_abi linux
				do
					let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3, a4 @ abi.arg4, a5 @ abi.arg5
					let rv @ abi.ret0, t0 @ abi.t0
					let fd @ abi.s0, cur @ abi.s1, rem @ abi.s2
					frame save abi.s0, abi.s1, abi.s2, align 16
						if a2 == 0 then
							rv = 0
							goto .done
						end
						fd = a0
						cur = a1
						rem = a2
						.retry:
						a0 = fd
						a1 = cur
						a2 = rem
						movi @a3, sys.MSG_NOSIGNAL
						a4 = 0
						a5 = 0
						if_arch x86
							mov r10, @a3
						elseif_arch aarch64
						end
						sys_trap sys.SYS_SENDTO
						t0 = -sys.EINTR
						if rv == t0 then
							goto .retry
						end
						.done:
					end
					ret
				end
		elseif_abi darwin
			do
				let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3, a4 @ abi.arg4, a5 @ abi.arg5
				let rv @ abi.ret0, t0 @ abi.t0
				let fd @ abi.s0, cur @ abi.s1, rem @ abi.s2
				frame save abi.s0, abi.s1, abi.s2, align 16
					if a2 == 0 then
						rv = 0
						goto .done
					end
					fd = a0
					cur = a1
					rem = a2
					.retry:
					a0 = fd
					a1 = cur
					a2 = rem
					a3 = 0
					a4 = 0
					a5 = 0
					if_arch aarch64
						mov x16, dar.SYS_SENDTO
						svc 0x80
						b.cc .ok
						neg x0, x0
						.ok:
					elseif_arch x86_64
						xor r10d, r10d
						mov eax, 0x2000000 | dar.SYS_SENDTO
						syscall
						jnc .ok
						neg rax
						.ok:
					end
					t0 = -dar.EINTR
					if rv == t0 then
						goto .retry
					end
					.done:
				end
				ret
			end
		elseif_abi win64
			if_arch aarch64
				frame save x29, x30, align 16
					cbz x2, .w_zero
					movi x9, _WIN_SEND_CLAMP
					cmp x2, x9
					csel x2, x2, x9, lo
					mov w3, 0
					call [iat_send] using x8
					sxtw x0, w0
					cmp x0, 0
					b.ge .w_done
					call [iat_WSAGetLastError] using x8
					movi w9, _WSAEWOULDBLOCK
					cmp w0, w9
					b.eq .w_again
					mov x0, -1
					b .w_done
					.w_again:
						mov x0, _NEG_EAGAIN
						b .w_done
					.w_zero:
						mov x0, 0
					.w_done:
				end
				ret
			elseif_arch x86_64
				frame outargs 32, align 16
					test r8, r8
					jz .w_zero
					mov eax, _WIN_SEND_CLAMP
					cmp r8, rax
					cmova r8, rax
					xor r9d, r9d
					call [iat_send] // advise:contract iat_send
					movsxd rax, eax
					test rax, rax
					jge .w_done
					call [iat_WSAGetLastError] // advise:contract iat_WSAGetLastError
					cmp eax, _WSAEWOULDBLOCK
					je .w_again
					mov rax, -1
					jmp .w_done
					.w_again:
						mov rax, _NEG_EAGAIN
						jmp .w_done
					.w_zero:
						xor eax, eax
					.w_done:
				end
				ret
			end
			end

			align 16
		setup_shutdown_signals:
			if_abi linux
				do
					let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3
					let rv @ abi.ret0, t0 @ abi.t0, t1 @ abi.t1
					frame locals(act: KernelSigAction, sigmask: u64), align 16
						// 1. Ignore SIGPIPE via rt_sigaction(SIGPIPE, &act, NULL, 8)
						addr_stack @t0, frame.act
						t1 = _SIG_IGN
						mem64[t0 + KernelSigAction.sa_handler] = t1
						t1 = 0
						mem64[t0 + KernelSigAction.sa_flags] = t1
						mem64[t0 + KernelSigAction.sa_restorer] = t1
						mem64[t0 + KernelSigAction.sa_mask] = t1
						a0 = sys.SIGPIPE
						a1 = t0
						a2 = 0
						a3 = 8
						if_arch x86
							mov r10, @a3
						elseif_arch aarch64
						end
						sys_trap sys.SYS_RT_SIGACTION

						// 2. Block SIGINT | SIGTERM via rt_sigprocmask(SIG_BLOCK, &sigmask, NULL, 8)
						addr_stack @t0, frame.sigmask
						movi @t1, _STOP_SIG_MASK
						mem64[t0] = t1
						a0 = _SIG_BLOCK
						a1 = t0
						a2 = 0
						a3 = 8
						if_arch x86
							mov r10, @a3
						elseif_arch aarch64
						end
						sys_trap sys.SYS_RT_SIGPROCMASK
						if rv <s 0 then
							rv = -1
							goto .done
						end

						// 3. Create non-blocking CLOEXEC signalfd4(-1, &sigmask, 8, SFD_NONBLOCK | SFD_CLOEXEC)
						addr_stack @t0, frame.sigmask
						a0 = -1
						a1 = t0
						a2 = 8
						movi @a3, _SFD_FLAGS
						if_arch x86
							mov r10, @a3
						elseif_arch aarch64
						end
						sys_trap sys.SYS_SIGNALFD4
						if rv <s 0 then
							rv = -1
						end
						.done:
					end
					ret
				end
		elseif_abi darwin
			do
				let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3, a4 @ abi.arg4, a5 @ abi.arg5
				let rv @ abi.ret0, t0 @ abi.t0, t1 @ abi.t1
				let kq @ abi.s0, udata @ abi.s1
				frame save abi.s0, abi.s1, locals(act: DarwinSigAction, kev0: dar.Kevent, kev1: dar.Kevent), align 16
					kq = a0
					udata = a1

					// 1. Ignore SIGPIPE, SIGINT, SIGTERM via BSD sigaction(sig, &act, NULL)
					addr_stack @t0, frame.act
					t1 = _DAR_SIG_IGN
					mem64[t0 + DarwinSigAction.sa_handler] = t1
					t1 = 0
					mem64[t0 + DarwinSigAction.sa_tramp] = t1
					mem32[t0 + DarwinSigAction.sa_mask] = t1:32
					mem32[t0 + DarwinSigAction.sa_flags] = t1:32

					a0 = _DAR_SIGPIPE
					a1 = t0
					a2 = 0
					if_arch aarch64
						mov x16, _DAR_SYS_SIGACTION
						svc 0x80
					elseif_arch x86_64
						mov eax, 0x2000000 | _DAR_SYS_SIGACTION
						syscall
					end

					addr_stack @t0, frame.act
					a0 = _DAR_SIGINT
					a1 = t0
					a2 = 0
					if_arch aarch64
						mov x16, _DAR_SYS_SIGACTION
						svc 0x80
					elseif_arch x86_64
						mov eax, 0x2000000 | _DAR_SYS_SIGACTION
						syscall
					end

					addr_stack @t0, frame.act
					a0 = _DAR_SIGTERM
					a1 = t0
					a2 = 0
					if_arch aarch64
						mov x16, _DAR_SYS_SIGACTION
						svc 0x80
					elseif_arch x86_64
						mov eax, 0x2000000 | _DAR_SYS_SIGACTION
						syscall
					end

					// 2. Register EVFILT_SIGNAL for SIGINT & SIGTERM on kqueue poller_handle
					if kq >=s 0 then
						addr_stack @t0, frame.kev0
						t1 = _DAR_SIGINT
						mem64[t0 + dar.Kevent.ident] = t1
						t1 = _DAR_EVFILT_SIGNAL
						mem16[t0 + dar.Kevent.filter] = t1
						t1 = _DAR_EV_SIG_FLAGS
						mem16[t0 + dar.Kevent.flags] = t1
						t1 = 0
						mem32[t0 + dar.Kevent.fflags] = t1:32
						mem64[t0 + dar.Kevent.data] = t1
						mem64[t0 + dar.Kevent.udata] = udata

						addr_stack @t0, frame.kev1
						t1 = _DAR_SIGTERM
						mem64[t0 + dar.Kevent.ident] = t1
						t1 = _DAR_EVFILT_SIGNAL
						mem16[t0 + dar.Kevent.filter] = t1
						t1 = _DAR_EV_SIG_FLAGS
						mem16[t0 + dar.Kevent.flags] = t1
						t1 = 0
						mem32[t0 + dar.Kevent.fflags] = t1:32
						mem64[t0 + dar.Kevent.data] = t1
						mem64[t0 + dar.Kevent.udata] = udata

						addr_stack @a1, frame.kev0
						a0 = kq
						a2 = 2
						a3 = 0
						a4 = 0
						a5 = 0
						if_arch aarch64
							mov x16, dar.SYS_KEVENT
							svc 0x80
						elseif_arch x86_64
							xor r10d, r10d
							mov eax, 0x2000000 | dar.SYS_KEVENT
							syscall
						end
					end

					rv = -1
				end
				ret
			end
		elseif_abi win64
			do
				let rv @ abi.ret0
				rv = -1
				ret
			end
			end
		end

		if_abi win64
			dll_import nbsend_ws2, "ws2_32.dll"
				send
				WSAGetLastError
			end

			region iat, align=8
				emit nbsend_ws2_iat
			end

			region idt, align=4
				emit nbsend_ws2_idt
			end

			region rdata, align=8
				emit nbsend_ws2_rdata
			end
		end
