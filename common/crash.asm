// common/crash.asm — Voidscape Async-Signal-Safe Crash Record Writer
// Zero-byte-on-import, pin-safe portable Sapphire module (sysv_x64, aapcs64, darwin_a64).
// Never touches abi.s5 / r15 / x28. Zero malloc, zero printf — async-signal-safe syscalls only.
//
// Root executable spines emit:
//   emit crash.text

module_version 1, 0, 0

import "std/os/fs.asm" as osfs

// ---- Hydro FFI Constants ----
// hydro: const CRASH_MAGIC: u32 = 0x53524356
// hydro: const CRASH_VERSION: u32 = 1
// hydro: const CRASH_RECORD_SIZE: u64 = 64

CRASH_MAGIC   = 0x53524356 // advise:ignore prefix-stutter
CRASH_VERSION = 1 // advise:ignore prefix-stutter
_CRASH_NONE32 = 0xFFFFFFFF
_ERR_EINTR    = -4

// ---- CrashRecord (64 bytes, C layout) ----
struct CrashRecord, layout=c
	magic:       u32 // +0   0x53524356 ("VCRS" LE)
	version:     u32 // +4   record format version (1)
	signal:      u32 // +8   POSIX signal number / exception code
	err_kind:    u32 // +12  VmState.err_kind or subsystem error code
	fault_pc:    u64 // +16  faulting instruction pointer (RIP / PC)
	fault_sp:    u64 // +24  faulting stack pointer (RSP / SP)
	world_cycle: u64 // +32  active simulation tick cycle
	player_idx:  u32 // +40  active player index (or 0xFFFFFFFF)
	npc_idx:     u32 // +44  active NPC index (or 0xFFFFFFFF)
	frame_count: u32 // +48  captured stack frame count
	crc32c:      u32 // +52  optional record CRC32C checksum
	reserved:    u64 // +56  reserved / first frame slot (zeroed on init)
end
assert CrashRecord.SIZE == 64
assert CrashRecord.magic == 0
assert CrashRecord.version == 4
assert CrashRecord.signal == 8
assert CrashRecord.err_kind == 12
assert CrashRecord.fault_pc == 16
assert CrashRecord.fault_sp == 24
assert CrashRecord.world_cycle == 32
assert CrashRecord.player_idx == 40
assert CrashRecord.npc_idx == 44
assert CrashRecord.frame_count == 48
assert CrashRecord.crc32c == 52
assert CrashRecord.reserved == 56

CRASH_RECORD_SIZE = CrashRecord.SIZE // advise:ignore prefix-stutter

// ---- Public Contracts & Hydro FFI Declarations ----

// hydro: function crash_record_init(out: *u8, signal: u32, fault_pc: u64, fault_sp: u64): u32
contract crash_record_init
	inputs    abi.arg0, abi.arg1, abi.arg2, abi.arg3
	outputs   abi.ret0
	clobbers  abi.t0, flags
	stack_max 0
	stack_net 0
end

// hydro: function crash_record_write_fd(fd: i64, rec: *const u8): i64
if_abi win64
	contract crash_record_write_fd
		inputs    abi.arg0, abi.arg1
		outputs   abi.ret0
		clobbers  abi.volatile, abi.lr, flags
		stack_max 160
		stack_net 0
	end
else
	contract crash_record_write_fd
		inputs    abi.arg0, abi.arg1
		outputs   abi.ret0
		clobbers  abi.volatile_gp, abi.lr, flags
		stack_max 64
		stack_net 0
	end
end

// ---- Executable Code Region (0 bytes emitted until `emit crash.text`) ----
region text
// crash_record_init(arg0=out, arg1=signal, arg2=fault_pc, arg3=fault_sp) -> ret0=1 on non-null else 0
align 16
crash_record_init: // advise:ignore prefix-stutter
	do
		let out @ abi.arg0, sig @ abi.arg1, fpc @ abi.arg2, fsp @ abi.arg3, t0 @ abi.t0, r0 @ abi.ret0

		if out == 0 then
			r0 = 0
			ret
		end

		movi @t0:32, CRASH_MAGIC
		mem32[out + CrashRecord.magic] = t0:32

		t0:32 = CRASH_VERSION
		mem32[out + CrashRecord.version] = t0:32

		mem32[out + CrashRecord.signal] = sig:32

		t0 = 0
		mem32[out + CrashRecord.err_kind] = t0:32
		mem64[out + CrashRecord.fault_pc] = fpc
		mem64[out + CrashRecord.fault_sp] = fsp
		mem64[out + CrashRecord.world_cycle] = t0
		mem32[out + CrashRecord.frame_count] = t0:32
		mem32[out + CrashRecord.crc32c] = t0:32
		mem64[out + CrashRecord.reserved] = t0

		movi @t0:32, _CRASH_NONE32
		mem32[out + CrashRecord.player_idx] = t0:32
		mem32[out + CrashRecord.npc_idx] = t0:32

		r0 = 1
		ret
	end

// crash_record_write_fd(arg0=fd, arg1=rec) -> ret0=64 on full write, or < 0 on invalid fd / rec / write error.
// Loops over short writes and retries -EINTR (-4) using only async-signal-safe osfs.write.
align 16
crash_record_write_fd: // advise:ignore prefix-stutter
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, r0 @ abi.ret0, t0 @ abi.t0
		let fd_s @ abi.s0, ptr_s @ abi.s1, rem_s @ abi.s2

		if a0 <s 0 then
			r0 = -1
			ret
		end
		if a1 == 0 then
			r0 = -1
			ret
		end

		frame save abi.lr, abi.s0, abi.s1, abi.s2, align 16
			fd_s  := a0
			ptr_s := a1
			rem_s = CrashRecord.SIZE

			while rem_s >u 0 do
				a0 := fd_s
				a1 := ptr_s
				a2 := rem_s
				invoke osfs.write
				t0 = _ERR_EINTR
				if r0 == t0 then
					continue
				end
				if r0 <=s 0 then
					goto .done
				end
				ptr_s += r0
				rem_s -= r0
			end
			r0 = CrashRecord.SIZE
			.done:
		end
		ret
	end
end
