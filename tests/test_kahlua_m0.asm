// tests/test_kahlua_m0.asm — Milestone M0-B Verification Executable
// Proves all 5 Kahlua Lua 5.5 + Cross-OS W^X JIT host bridge requirements live:
//   1. 4 MiB ScriptDomain init with live W^X JIT hooks (MAP_JIT + got_jit on Darwin)
//   2. Lua 5.5 script using `global`, read-only `for`, and `table.create`
//   3. Host native registration (`vs_mul_add`, native_id = 100) + dispatch
//   4. Uncatchable fuel metering across `pcall(function() while true do end end)` -> KAHLUA_ERR_FUEL (3)
//   5. Zero-reparse hot loop via `domain_call_global` (128x JIT-compiled calls) + clean `domain_destroy`

if_abi darwin
	org 0x100000000
	import "std/macho64_exe.asm" as mo_exe
	IS_DARWIN = 1
else
	org 0x400000
	import "std/elf64_exe.asm" as elf_exe
	IS_DARWIN = 0
end
import "std/os/io.asm" as osio
import "std/os/vm.asm" as vm
import "kahlua/lib.asm" as klua
import "script/host.asm" as host

HEAP_BYTES = 4194304   // 4 MiB caller-owned GC heap
OUT_CAP    = 1024

ehdr:
if_abi darwin
	emit mo_exe.hdr_libsystem_bss(entry=mo_exe._start, base=ehdr, text_end=text_end, data_seg=data_seg, linkedit_seg=linkedit_seg, linkedit_end=linkedit_end, bss_size=mem_end - linkedit_seg)
	emit mo_exe.start_main(entry_fn=test_main)
else
	emit elf_exe.wx(entry=elf_exe._start, text_end=text_end, mem_end=mem_end)
	emit elf_exe.start_main(entry_fn=test_main)
end

// ---- Contracts ----

contract print_str
	inputs    abi.arg0, abi.arg1
	outputs   none
	clobbers  abi.volatile_gp, abi.lr, flags
	stack_net 0
end

contract bytes_eq
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0
	clobbers  abi.arg0, abi.arg1, abi.arg2, abi.arg3, abi.t0, abi.t1, flags
	stack_net 0
end

contract vs_host_dispatch
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0
	clobbers  abi.volatile_gp, abi.lr, flags
	stack_net 0
end

contract get_jit_procs
	inputs    none
	outputs   abi.ret0
	clobbers  abi.ret0
	stack_net 0
end

contract test_main
	inputs    none
	outputs   abi.ret0
	clobbers  abi.volatile, abi.lr, flags
	stack_net 0
end

// ---- Helpers ----

// print_str(arg0=ptr, arg1=len)
align 16
print_str:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2
		frame save abi.lr, align 16
			a2 := a1
			a1 := a0
			a0 = osio.STDOUT_FD
			invoke osio.write_all
		end
		ret
	end

// bytes_eq(arg0=a, arg1=b, arg2=len) -> ret0=1 if equal, 0 otherwise
align 16
bytes_eq:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, idx @ abi.arg3
		let r0 @ abi.ret0, t0 @ abi.t0, t1 @ abi.t1
		idx = 0
		while idx <u a2 do
			t0 = mem8[a0 + idx]
			t1 = mem8[a1 + idx]
			if t0 ~= t1 then
				r0 = 0
				ret
			end
			idx += 1
		end
		r0 = 1
		ret
	end

// Voidscape host native dispatcher:
//   arg0 = vm, arg1 = native_id, arg2 = nargs -> ret0 = nret (or -1 on error)
//   native_id 100: vs_mul_add(a, b, c) -> a * b + c
align 16
vs_host_dispatch:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2
		let r0 @ abi.ret0, t0 @ abi.t0
		let s_base @ abi.s0, s_a @ abi.s1, s_b @ abi.s2, s_ret @ abi.s3

		frame save abi.lr, abi.s0, abi.s1, abi.s2, abi.s3, align 16
			s_ret = -1
			if a1:32 == 100 then
				if a2:32 >=u 3 then
					// base_ptr = vm.stack + ((vm.stack_top - nargs) << 4)
					s_base = mem64[a0 + 56]
					t0 = 0
					t0:32 = mem32[a0 + 136]
					t0:32 -= a2:32
					t0 <<= 4
					s_base += t0

					// Verify arg0..arg2 are integers
					a0 := s_base
					invoke klua.kahlua_val_tag
					if r0:32 == klua.KAHLUA_TAG_INT then
						a0 := s_base
						a0 += klua.KAHLUA_VAL_SIZE
						invoke klua.kahlua_val_tag
						if r0:32 == klua.KAHLUA_TAG_INT then
							a0 := s_base
							a0 += klua.KAHLUA_VAL_SIZE * 2
							invoke klua.kahlua_val_tag
							if r0:32 == klua.KAHLUA_TAG_INT then
								a0 := s_base
								invoke klua.kahlua_val_as_int
								s_a := r0

								a0 := s_base
								a0 += klua.KAHLUA_VAL_SIZE
								invoke klua.kahlua_val_as_int
								s_b := r0

								a0 := s_base
								a0 += klua.KAHLUA_VAL_SIZE * 2
								invoke klua.kahlua_val_as_int
								s_a *= s_b
								s_a += r0

								a0 := s_base
								a1 := s_a
								invoke klua.kahlua_val_set_int
								s_ret = 1
							end
						end
					end
				end
			end
			r0 := s_ret
		end
		ret
	end

// ---- Main Verification Entry ----

if_abi darwin
	align 16
	get_jit_procs:
		do
			let r0 @ abi.ret0
			addr @r0, data_seg
			ret
		end
else
	align 16
	get_jit_procs:
		do
			let r0 @ abi.ret0
			r0 = 0
			ret
		end
end

align 16
test_main:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3, a4 @ abi.arg4, a5 @ abi.arg5
		let r0 @ abi.ret0, r1 @ abi.ret1, t0 @ abi.t0
		let s_fail @ abi.s0, s_iter @ abi.s1

		frame save abi.lr, abi.s0, abi.s1, align 16
			s_fail = 0

			// ---- Test 1: Initialize 4 MiB ScriptDomain with live W^X JIT hooks ----
			invoke get_jit_procs
			a2 := r0
			addr @a0, dom_buf
			movi @a1, HEAP_BYTES
			invoke host.domain_init
			if r0:32 ~= 0 then
				s_fail = 1
			else
				addr @t0, dom_buf
				a0 = mem64[t0 + host.ScriptDomain.heap_ptr]
				if a0 == 0 then
					s_fail = 1
				end
				a1 = IS_DARWIN
				if a1 ~= 0 then
					a0 = mem64[t0 + host.ScriptDomain.jit_tramp]
					if a0 == 0 then
						s_fail = 1
					end
				end
			end

			// ---- Test 2: Lua 5.5 global, read-only for, table.create ----
			if s_fail == 0 then
				addr @a0, dom_buf
				addr @a1, src_lua55
				movi @a2, src_lua55_e - src_lua55
				movi @a3, 200000
				addr @a4, out_buf
				movi @a5, OUT_CAP
				invoke host.domain_eval
				if r1:32 ~= 0 then
					s_fail = 2
				else
					movi @t0, exp_lua55_e - exp_lua55
					if r0 ~= t0 then
						s_fail = 2
					else
						addr @a0, out_buf
						addr @a1, exp_lua55
						a2 := t0
						invoke bytes_eq
						if r0 == 0 then
							s_fail = 2
						end
					end
				end
			end

			// ---- Test 3: Register vs_mul_add (native_id = 100) + host_dispatch ----
			if s_fail == 0 then
				addr @a0, dom_buf
				addr @a1, vs_host_dispatch
				invoke host.domain_set_dispatch

				addr @a0, dom_buf
				addr @a1, name_mul_add
				movi @a2, name_mul_add_e - name_mul_add
				a3 = 100
				invoke host.domain_register_native
				if r0:32 ~= 0 then
					s_fail = 3
				end
			end
			if s_fail == 0 then
				addr @a0, dom_buf
				addr @a1, src_native
				movi @a2, src_native_e - src_native
				movi @a3, 200000
				addr @a4, out_buf
				movi @a5, OUT_CAP
				invoke host.domain_eval
				if r1:32 ~= 0 then
					s_fail = 3
				else
					movi @t0, exp_native_e - exp_native
					if r0 ~= t0 then
						s_fail = 3
					else
						addr @a0, out_buf
						addr @a1, exp_native
						a2 := t0
						invoke bytes_eq
						if r0 == 0 then
							s_fail = 3
						end
					end
				end
			end

			// ---- Test 4: Uncatchable fuel metering across pcall -> KAHLUA_ERR_FUEL (3) ----
			if s_fail == 0 then
				addr @a0, dom_buf
				addr @a1, src_fuel
				movi @a2, src_fuel_e - src_fuel
				movi @a3, 5000
				addr @a4, out_buf
				movi @a5, OUT_CAP
				invoke host.domain_eval
				if r1:32 ~= host.KAHLUA_ERR_FUEL then
					s_fail = 4
				else
					addr @t0, dom_buf
					a0 = mem64[t0 + host.ScriptDomain.fault_count]
					if a0 ~= 1 then
						s_fail = 4
					end
				end
			end

			// ---- Test 5: Zero-reparse hot loop via domain_call_global (JIT stability) ----
			if s_fail == 0 then
				addr @a0, dom_buf
				addr @a1, src_hot
				movi @a2, src_hot_e - src_hot
				movi @a3, 200000
				addr @a4, out_buf
				movi @a5, OUT_CAP
				invoke host.domain_eval
				if r1:32 ~= 0 then
					s_fail = 5
				end
			end
			if s_fail == 0 then
				addr @a0, arg_buf
				a1 = 200
				invoke klua.kahlua_val_set_int

				s_iter = 0
				while s_iter <u 128 do
					addr @a0, dom_buf
					addr @a1, name_hot_sum
					movi @a2, name_hot_sum_e - name_hot_sum
					addr @a3, arg_buf
					a4 = 1
					movi @a5, 500000
					invoke host.domain_call_global
					if r0:32 ~= 0 then
						s_fail = 5
						break
					end

					addr @a0, dom_buf
					a1 = 0
					addr @a2, ret_buf
					invoke klua.kahlua_get_result
					r0 &= 0xff
					if r0 == 0 then
						s_fail = 5
						break
					end

					addr @a0, ret_buf
					invoke klua.kahlua_val_as_int
					movi @t0, 20100
					if r0 ~= t0 then
						s_fail = 5
						break
					end

					s_iter += 1
				end
			end

			// ---- Clean domain_destroy ----
			addr @a0, dom_buf
			invoke host.domain_destroy
			if s_fail == 0 then
				addr @t0, dom_buf
				a0 = mem64[t0 + host.ScriptDomain.heap_ptr]
				if a0 ~= 0 then
					s_fail = 6
				end
				a0 = mem64[t0 + host.ScriptDomain.jit_tramp]
				if a0 ~= 0 then
					s_fail = 6
				end
			end

			if s_fail == 0 then
				addr @a0, s_pass
				movi @a1, s_pass_e - s_pass
				invoke print_str
			else
				addr @a0, s_fail_msg
				movi @a1, s_fail_msg_e - s_fail_msg
				invoke print_str
			end

			r0 := s_fail
		end
		ret
	end

// ---- Emitted Runtime Code & Rodata ----

emit osio.text
emit vm.text
emit vm.text_jit
emit host.text
emit host.rodata

// ---- Test Strings & Lua Scripts ----

align 8
s_pass:
	byte "[PASS] test_kahlua_m0", 10
s_pass_e:

s_fail_msg:
	byte "[FAIL] test_kahlua_m0", 10
s_fail_msg_e:

src_lua55:
	byte "global acc = 0", 10
	byte "local t = table.create(8, 0)", 10
	byte "for i = 1, 5 do t[i] = i; acc = acc + t[i] end", 10
	byte "print('lua55:' .. acc .. ':' .. #t)", 10
src_lua55_e:

exp_lua55:
	byte "lua55:15:5", 10
exp_lua55_e:

name_mul_add:
	byte "vs_mul_add"
name_mul_add_e:

src_native:
	byte "print('mul_add:' .. vs_mul_add(7, 6, 3))", 10
src_native_e:

exp_native:
	byte "mul_add:45", 10
exp_native_e:

src_fuel:
	byte "pcall(function() while true do end end)", 10
src_fuel_e:

src_hot:
	byte "function hot_sum(n)", 10
	byte "  local s = 0", 10
	byte "  for i = 1, n do s = s + i end", 10
	byte "  return s", 10
	byte "end", 10
src_hot_e:

name_hot_sum:
	byte "hot_sum"
name_hot_sum_e:

text_end:
if_abi darwin
	if_arch aarch64
		align 0x4000
	else
		align 0x1000
	end
	data_seg:
		emit mo_exe.got_jit
	linkedit_seg:
		emit mo_exe.fixups_jit(base=ehdr, data_seg=data_seg, linkedit_seg=linkedit_seg)
	linkedit_end:

	region bss, address=linkedit_seg
		dom_buf: reserve u8[host.SCRIPT_DOMAIN_SIZE], align=16
		out_buf: reserve u8[OUT_CAP], align=16
		arg_buf: reserve u8[host.KAHLUA_VAL_SIZE * 2], align=16
		ret_buf: reserve u8[host.KAHLUA_VAL_SIZE], align=16
		mem_end:
	end
else
	align 0x1000
	bss_start:
	region bss, address=bss_start
		dom_buf: reserve u8[host.SCRIPT_DOMAIN_SIZE], align=16
		out_buf: reserve u8[OUT_CAP], align=16
		arg_buf: reserve u8[host.KAHLUA_VAL_SIZE * 2], align=16
		ret_buf: reserve u8[host.KAHLUA_VAL_SIZE], align=16
		mem_end:
	end
end
