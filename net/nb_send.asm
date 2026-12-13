// net/nb_send.asm — Single-Call Non-Blocking TCP Send (Exact Partial-Byte Accounting)
// Zero-byte-on-import, pin-safe portable Sapphire module across Linux, macOS, and Windows.
// Never loops after sending K > 0 bytes: returns K immediately so non-blocking tx_buf
// never re-transmits already-sent ciphertext on -EAGAIN.
//
// Root spines emit:
//   emit nbsend.text

module_version 1, 0, 0

if_abi linux
	import "std/abi/linux.asm" as sys
elseif_abi darwin
	import "std/abi/darwin.asm" as dar
elseif_abi win64
	import "std/os/net.asm" as osnet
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
	do
		frame align 16
			invoke osnet.send_all
		end
		ret
	end
	end
end
