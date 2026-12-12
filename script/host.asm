// script/host.asm — Voidscape Kahlua Lua 5.5 + Cross-OS W^X JIT Host Bridge
// Zero-byte-on-import portable Sapphire module (sysv_x64, aapcs64, darwin_a64, darwin_x64).
// Pin-safe (never touches abi.s5 / r15 / x28).
//
// Root executable spines emit:
//   emit vm.text
//   emit vm.text_jit
//   emit script_host.text
//   emit script_host.rodata

module_version 1, 0, 0

import "kahlua/lib.asm" as klua
import "std/os/vm.asm" as vm

// ---- Hydro FFI Constants ----
// hydro: const SCRIPT_DOMAIN_SIZE: u64 = 312
// hydro: const KAHLUA_VM_SIZE: u64 = 256
// hydro: const KAHLUA_VAL_SIZE: u64 = 16
// hydro: const KAHLUA_ERR_OK: i32 = 0
// hydro: const KAHLUA_ERR_COMP: i32 = 1
// hydro: const KAHLUA_ERR_RT: i32 = 2
// hydro: const KAHLUA_ERR_FUEL: i32 = 3
// hydro: const KAHLUA_ERR_OOM: i32 = 4
// hydro: const KAHLUA_TAG_NIL: u32 = 0
// hydro: const KAHLUA_TAG_BOOL: u32 = 1
// hydro: const KAHLUA_TAG_INT: u32 = 2
// hydro: const KAHLUA_TAG_FLOAT: u32 = 3
// hydro: const KAHLUA_TAG_STR: u32 = 4
// hydro: const KAHLUA_TAG_TABLE: u32 = 5
// hydro: const KAHLUA_TAG_CLOSURE: u32 = 6
// hydro: const KAHLUA_TAG_NATIVE: u32 = 7
// hydro: const KAHLUA_TAG_HANDLE: u32 = 8

KAHLUA_VM_SIZE     = klua.KAHLUA_VM_SIZE
KAHLUA_VAL_SIZE    = klua.KAHLUA_VAL_SIZE
KAHLUA_ERR_OK      = klua.KAHLUA_ERR_OK
KAHLUA_ERR_COMP    = klua.KAHLUA_ERR_COMP
KAHLUA_ERR_RT      = klua.KAHLUA_ERR_RT
KAHLUA_ERR_FUEL    = klua.KAHLUA_ERR_FUEL
KAHLUA_ERR_OOM     = klua.KAHLUA_ERR_OOM
KAHLUA_TAG_NIL     = klua.KAHLUA_TAG_NIL
KAHLUA_TAG_BOOL    = klua.KAHLUA_TAG_BOOL
KAHLUA_TAG_INT     = klua.KAHLUA_TAG_INT
KAHLUA_TAG_FLOAT   = klua.KAHLUA_TAG_FLOAT
KAHLUA_TAG_STR     = klua.KAHLUA_TAG_STR
KAHLUA_TAG_TABLE   = klua.KAHLUA_TAG_TABLE
KAHLUA_TAG_CLOSURE = klua.KAHLUA_TAG_CLOSURE
KAHLUA_TAG_NATIVE  = klua.KAHLUA_TAG_NATIVE
KAHLUA_TAG_HANDLE  = klua.KAHLUA_TAG_HANDLE

_JIT_TRAMP_BYTES = 4096

// ---- ScriptDomain Descriptor (312 bytes, 8-byte aligned) ----
// `vm_buf` is at offset 0 so `&dom.vm_buf == dom`.
struct ScriptDomain, layout=c
	vm_buf:      u8[256]  // +0    Kahlua VmState (256 bytes)
	heap_ptr:    u64      // +256  Caller-owned GC heap base (vm.alloc_rw)
	heap_bytes:  u64      // +264  Caller-owned GC heap byte size
	jit_procs:   u64      // +272  Darwin JitProcs* (0 on Linux or interpreter-only)
	jit_tramp:   u64      // +280  Darwin MAP_JIT hook trampoline page (0 on Linux / no-JIT)
	host_ctx:    u64      // +288  Opaque host context pointer
	eval_count:  u64      // +296  Total domain_eval invocations
	fault_count: u64      // +304  Total non-zero error results from eval/call
end
assert ScriptDomain.vm_buf == 0
assert ScriptDomain.SIZE == 312

SCRIPT_DOMAIN_SIZE = ScriptDomain.SIZE

// ---- Public Contracts & Hydro FFI Declarations ----

// hydro: function domain_init(dom: *u8, heap_bytes: u64, jit_procs: u64): i32
contract domain_init
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0
	clobbers  abi.volatile, abi.lr, flags
	stack_net 0
end

// hydro: function domain_destroy(dom: *u8)
contract domain_destroy
	inputs    abi.arg0
	outputs   none
	clobbers  abi.volatile, abi.lr, flags
	stack_net 0
end

// hydro: function domain_enable_jit(dom: *u8, jit_procs: u64): i32
contract domain_enable_jit
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0
	clobbers  abi.volatile, abi.lr, flags
	stack_net 0
end

// hydro: function domain_eval(dom: *u8, src: *const u8, src_len: u64, fuel: u64, out_buf: *u8, out_cap: u64): (u64, i32)
contract domain_eval
	inputs    abi.arg0, abi.arg1, abi.arg2, abi.arg3, abi.arg4, abi.arg5
	outputs   abi.ret0, abi.ret1
	clobbers  abi.volatile, abi.lr, flags
	stack_net 0
end

// hydro: function domain_call_global(dom: *u8, name: *const u8, name_len: u64, args: *const u8, nargs: u32, fuel: u64): i32
contract domain_call_global
	inputs    abi.arg0, abi.arg1, abi.arg2, abi.arg3, abi.arg4, abi.arg5
	outputs   abi.ret0
	clobbers  abi.volatile, abi.lr, flags
	stack_net 0
end

// hydro: function domain_register_native(dom: *u8, name: *const u8, name_len: u64, native_id: u32): i32
contract domain_register_native
	inputs    abi.arg0, abi.arg1, abi.arg2, abi.arg3
	outputs   abi.ret0
	clobbers  abi.volatile_gp, abi.lr, flags
	stack_net 0
end

// hydro: function domain_set_dispatch(dom: *u8, dispatch_fn: u64)
contract domain_set_dispatch
	inputs    abi.arg0, abi.arg1
	outputs   none
	clobbers  abi.volatile_gp, abi.lr, flags
	stack_net 0
end

// hydro: function domain_new_ext_str(dom: *u8, ptr: *const u8, len: u64): *u8
contract domain_new_ext_str
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0
	clobbers  abi.volatile_gp, abi.lr, flags
	stack_net 0
end

// hydro: function domain_set_global_str(dom: *u8, name: *const u8, name_len: u64, kstr_ptr: *u8): i32
contract domain_set_global_str
	inputs    abi.arg0, abi.arg1, abi.arg2, abi.arg3
	outputs   abi.ret0
	clobbers  abi.volatile_gp, abi.lr, flags
	stack_net 0
end

// hydro: function domain_set_host_ctx(dom: *u8, ctx: u64)
contract domain_set_host_ctx
	inputs    abi.arg0, abi.arg1
	outputs   none
	clobbers  abi.volatile_gp, abi.lr, flags
	stack_net 0
end

// ---- Internal W^X JIT Hook Contracts ----

if_abi darwin
	contract _host_jit_alloc_darwin
		inputs    abi.arg0, abi.arg1
		outputs   abi.ret0
		clobbers  abi.volatile, abi.lr, flags
		stack_net 0
	end

	contract _host_jit_seal_darwin
		inputs    abi.arg0, abi.arg1
		outputs   abi.ret0
		clobbers  abi.volatile, abi.lr, flags
		stack_net 0
	end
else
	contract _host_jit_alloc_generic
		inputs    abi.arg0
		outputs   abi.ret0
		clobbers  abi.volatile, abi.lr, flags
		stack_net 0
	end

	contract _host_jit_seal_generic
		inputs    abi.arg0, abi.arg1
		outputs   abi.ret0
		clobbers  abi.volatile, abi.lr, flags
		stack_net 0
	end
end

contract _host_jit_free
	inputs    abi.arg0, abi.arg1
	outputs   abi.ret0
	clobbers  abi.volatile, abi.lr, flags
	stack_net 0
end

// ---- Emittable Regions ----

region rodata
	emit klua.rodata
end

region text, align=16

// ---- Internal W^X JIT Hook Implementations ----

if_abi darwin
	// _host_jit_alloc_darwin(arg0=size, arg1=jit_procs) -> ret0=rw_ptr (or 0)
	// Allocates aligned(size, 16 KiB) + 16 KiB so jit_procs is stashed at [ptr + aligned]
	// for _host_jit_seal_darwin (which executes from __TEXT while APRR is in RW mode).
	align 16
	_host_jit_alloc_darwin:
		do
			let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2
			let r0 @ abi.ret0, t0 @ abi.t0
			let s_aligned @ abi.s0, s_total @ abi.s1, s_procs @ abi.s2, s_ptr @ abi.s3
			frame save abi.lr, abi.s0, abi.s1, abi.s2, abi.s3, align 16
				s_procs := a1
				s_ptr = 0

				// s_aligned = (size + 16383) & ~16383; s_total = s_aligned + 16384
				t0 := a0
				movi @a1, 16383
				t0 += a1
				movi @a1, ~16383
				t0 &= a1
				if t0 == 0 then
					movi @t0, 16384
				end
				s_aligned := t0
				movi @a1, 16384
				s_total := t0
				s_total += a1

				a0 := s_total
				invoke vm.jit_alloc
				if r0 ~= 0 then
					s_ptr := r0
					a0 := s_ptr
					a1 := s_total
					a2 := s_procs
					invoke vm.jit_write_begin
					if r0 <s 0 then
						a0 := s_ptr
						a1 := s_total
						invoke vm.jit_free
						s_ptr = 0
					else
						mem64[s_ptr + s_aligned] = s_procs
					end
				end
				r0 := s_ptr
			end
			ret
		end

	// _host_jit_seal_darwin(arg0=ptr, arg1=size) -> ret0=rx_ptr (or 0)
	// Executes directly from __TEXT (always RX even when MAP_JIT APRR is in RW mode).
	align 16
	_host_jit_seal_darwin:
		do
			let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2
			let r0 @ abi.ret0, t0 @ abi.t0
			let s_ptr @ abi.s0
			frame save abi.lr, abi.s0, align 16
				s_ptr := a0
				t0 := a1
				movi @a2, 16383
				t0 += a2
				movi @a2, ~16383
				t0 &= a2
				if t0 == 0 then
					movi @t0, 16384
				end
				a2 = mem64[s_ptr + t0]
				invoke vm.jit_seal
				if r0 <s 0 then
					r0 = 0
				else
					r0 := s_ptr
				end
			end
			ret
		end
else
	// _host_jit_alloc_generic(arg0=size) -> ret0=rw_ptr (or 0)
	align 16
	_host_jit_alloc_generic:
		do
			tail_invoke vm.jit_alloc
		end

	// _host_jit_seal_generic(arg0=ptr, arg1=size) -> ret0=rx_ptr (or 0)
	align 16
	_host_jit_seal_generic:
		do
			let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2
			let r0 @ abi.ret0
			let s_ptr @ abi.s0
			frame save abi.lr, abi.s0, align 16
				s_ptr := a0
				a2 = 0
				invoke vm.jit_seal
				if r0 <s 0 then
					r0 = 0
				else
					r0 := s_ptr
				end
			end
			ret
		end
end

// _host_jit_free(arg0=ptr, arg1=size) -> ret0=0
if_abi darwin
	align 16
	_host_jit_free:
		do
			let a0 @ abi.arg0, a1 @ abi.arg1, r0 @ abi.ret0, t0 @ abi.t0
			if a0 == 0 then
				r0 = 0
				ret
			end
			if a1 == 0 then
				r0 = 0
				ret
			end
			frame save abi.lr, align 16
				movi @t0, 16383
				a1 += t0
				movi @t0, ~16383
				a1 &= t0
				if a1 == 0 then
					movi @a1, 16384
				end
				movi @t0, 16384
				a1 += t0
				invoke vm.jit_free
				r0 = 0
			end
			ret
		end
else
	align 16
	_host_jit_free:
		do
			let a0 @ abi.arg0, a1 @ abi.arg1, r0 @ abi.ret0
			if a0 == 0 then
				r0 = 0
				ret
			end
			if a1 == 0 then
				r0 = 0
				ret
			end
			frame save abi.lr, align 16
				invoke vm.jit_free
				r0 = 0
			end
			ret
		end
end

// ---- Public Host Bridge Routines ----

// domain_enable_jit(arg0=dom, arg1=jit_procs) -> ret0=0 on success, -1 on error
if_abi darwin
	align 16
	domain_enable_jit:
		do
			let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3
			let r0 @ abi.ret0, t0 @ abi.t0
			let s_dom @ abi.s0, s_procs @ abi.s1, s_tramp @ abi.s2, s_res @ abi.s3

			if a0 == 0 then
				r0 = -1
				ret
			end

			frame save abi.lr, abi.s0, abi.s1, abi.s2, abi.s3, align 16
				s_dom := a0
				s_procs := a1
				s_res = 0
				mem64[s_dom + ScriptDomain.jit_procs] = s_procs

				if s_procs ~= 0 then
					s_tramp = mem64[s_dom + ScriptDomain.jit_tramp]
					if s_tramp == 0 then
						movi @a0, _JIT_TRAMP_BYTES
						invoke vm.jit_alloc
						if r0 == 0 then
							s_res = -1
						else
							s_tramp := r0
							a0 := s_tramp
							movi @a1, _JIT_TRAMP_BYTES
							a2 := s_procs
							invoke vm.jit_write_begin
							if r0 <s 0 then
								a0 := s_tramp
								movi @a1, _JIT_TRAMP_BYTES
								invoke vm.jit_free
								s_tramp = 0
								s_res = -1
							else
								// Populate literal pool at tramp + 0x40 (only alloc trampoline needed in MAP_JIT)
								mem64[s_tramp + 0x40] = s_procs
								addr @t0, _host_jit_alloc_darwin
								mem64[s_tramp + 0x48] = t0

								if_arch aarch64
									// +0x00 tramp_alloc(x0=size): ldr x1, .+0x40; ldr x9, .+0x44; br x9
									mov w9, 0x0201
									movk w9, 0x5800, lsl 16
									str w9, [@s_tramp, 0x00]
									mov w9, 0x0229
									movk w9, 0x5800, lsl 16
									str w9, [@s_tramp, 0x04]
									mov w9, 0x0120
									movk w9, 0xd61f, lsl 16
									str w9, [@s_tramp, 0x08]
								elseif_arch x86_64
									// +0x00 tramp_alloc(rdi=size): mov rsi, [rip+0x39]; jmp qword [rip+0x3b]
									mov dword [@s_tramp + 0x00], 0x39358b48
									mov dword [@s_tramp + 0x04], 0xff000000
									mov dword [@s_tramp + 0x08], 0x00003b25
									mov byte [@s_tramp + 0x0c], 0
								end

								a0 := s_tramp
								movi @a1, _JIT_TRAMP_BYTES
								a2 := s_procs
								invoke vm.jit_seal
								if r0 <s 0 then
									a0 := s_tramp
									movi @a1, _JIT_TRAMP_BYTES
									invoke vm.jit_free
									s_tramp = 0
									s_res = -1
								else
									mem64[s_dom + ScriptDomain.jit_tramp] = s_tramp
									a0 := s_dom
									a1 := s_tramp
									addr @a2, _host_jit_seal_darwin
									addr @a3, _host_jit_free
									invoke klua.kahlua_set_jit_hooks
								end
							end
						end
					end
				end

				r0 := s_res
			end
			ret
		end
else
	align 16
	domain_enable_jit:
		do
			let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3
			let r0 @ abi.ret0
			let s_dom @ abi.s0

			if a0 == 0 then
				r0 = -1
				ret
			end

			frame save abi.lr, abi.s0, align 16
				s_dom := a0
				mem64[s_dom + ScriptDomain.jit_procs] = a1
				a0 := s_dom
				addr @a1, _host_jit_alloc_generic
				addr @a2, _host_jit_seal_generic
				addr @a3, _host_jit_free
				invoke klua.kahlua_set_jit_hooks
				r0 = 0
			end
			ret
		end
end

// domain_init(arg0=dom, arg1=heap_bytes, arg2=jit_procs) -> ret0=KAHLUA_ERR_* (0=OK)
align 16
domain_init:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2
		let r0 @ abi.ret0, t0 @ abi.t0
		let s_dom @ abi.s0, s_bytes @ abi.s1, s_procs @ abi.s2, s_heap @ abi.s3

		if a0 == 0 then
			r0 = KAHLUA_ERR_OOM
			ret
		end
		if a1 == 0 then
			r0 = KAHLUA_ERR_OOM
			ret
		end

		frame save abi.lr, abi.s0, abi.s1, abi.s2, abi.s3, align 16
			s_dom := a0
			s_bytes := a1
			s_procs := a2
			s_heap = 0

			t0 = 0
			mem64[s_dom + ScriptDomain.heap_ptr] = t0
			mem64[s_dom + ScriptDomain.heap_bytes] = t0
			mem64[s_dom + ScriptDomain.jit_procs] = t0
			mem64[s_dom + ScriptDomain.jit_tramp] = t0
			mem64[s_dom + ScriptDomain.host_ctx] = t0
			mem64[s_dom + ScriptDomain.eval_count] = t0
			mem64[s_dom + ScriptDomain.fault_count] = t0

			a0 := s_bytes
			invoke vm.alloc_rw
			if r0 == 0 then
				r0 = KAHLUA_ERR_OOM
			else
				s_heap := r0
				mem64[s_dom + ScriptDomain.heap_ptr] = s_heap
				mem64[s_dom + ScriptDomain.heap_bytes] = s_bytes

				a0 := s_dom
				a1 := s_heap
				a2 := s_bytes
				invoke klua.kahlua_init
				if r0:32 ~= 0 then
					s_procs := r0
					a0 := s_heap
					a1 := s_bytes
					invoke vm.free
					t0 = 0
					mem64[s_dom + ScriptDomain.heap_ptr] = t0
					mem64[s_dom + ScriptDomain.heap_bytes] = t0
					r0 := s_procs
				else
					a0 := s_dom
					a1 := s_procs
					invoke domain_enable_jit
					r0 = KAHLUA_ERR_OK
				end
			end
		end
		ret
	end

// domain_destroy(arg0=dom)
align 16
domain_destroy:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, t0 @ abi.t0
		let s_dom @ abi.s0, s_ptr @ abi.s1, s_sz @ abi.s2

		if a0 == 0 then
			ret
		end

		frame save abi.lr, abi.s0, abi.s1, abi.s2, align 16
			s_dom := a0

			a0 := s_dom
			invoke klua.kahlua_destroy

			s_ptr = mem64[s_dom + ScriptDomain.jit_tramp]
			if s_ptr ~= 0 then
				a0 := s_ptr
				movi @a1, _JIT_TRAMP_BYTES
				invoke vm.jit_free
				t0 = 0
				mem64[s_dom + ScriptDomain.jit_tramp] = t0
			end

			s_ptr = mem64[s_dom + ScriptDomain.heap_ptr]
			s_sz = mem64[s_dom + ScriptDomain.heap_bytes]
			if s_ptr ~= 0 then
				if s_sz ~= 0 then
					a0 := s_ptr
					a1 := s_sz
					invoke vm.free
				end
			end

			t0 = 0
			mem64[s_dom + ScriptDomain.heap_ptr] = t0
			mem64[s_dom + ScriptDomain.heap_bytes] = t0
			mem64[s_dom + ScriptDomain.jit_procs] = t0
			mem64[s_dom + ScriptDomain.host_ctx] = t0
		end
		ret
	end

// domain_eval(arg0=dom, arg1=src, arg2=src_len, arg3=fuel, arg4=out_buf, arg5=out_cap) -> (ret0=out_len, ret1=err)
align 16
domain_eval:
	do
		let a0 @ abi.arg0
		let r0 @ abi.ret0, r1 @ abi.ret1, t0 @ abi.t0
		let s_dom @ abi.s0
		if a0 == 0 then
			r0 = 0
			r1 = KAHLUA_ERR_RT
			ret
		end
		frame save abi.lr, abi.s0, align 16
			s_dom := a0
			invoke klua.kahlua_eval
			t0 = mem64[s_dom + ScriptDomain.eval_count]
			t0 += 1
			mem64[s_dom + ScriptDomain.eval_count] = t0
			if r1:32 ~= 0 then
				t0 = mem64[s_dom + ScriptDomain.fault_count]
				t0 += 1
				mem64[s_dom + ScriptDomain.fault_count] = t0
			end
		end
		ret
	end

// domain_call_global(arg0=dom, arg1=name, arg2=name_len, arg3=args, arg4=nargs, arg5=fuel) -> ret0=err
align 16
domain_call_global:
	do
		let a0 @ abi.arg0, r0 @ abi.ret0, t0 @ abi.t0
		let s_dom @ abi.s0
		if a0 == 0 then
			r0 = KAHLUA_ERR_RT
			ret
		end
		frame save abi.lr, abi.s0, align 16
			s_dom := a0
			invoke klua.kahlua_call_global
			if r0:32 ~= 0 then
				t0 = mem64[s_dom + ScriptDomain.fault_count]
				t0 += 1
				mem64[s_dom + ScriptDomain.fault_count] = t0
			end
		end
		ret
	end

// domain_register_native(arg0=dom, arg1=name, arg2=name_len, arg3=native_id) -> ret0=err
align 16
domain_register_native:
	do
		tail_invoke klua.kahlua_register_native
	end

// domain_set_dispatch(arg0=dom, arg1=dispatch_fn)
align 16
domain_set_dispatch:
	do
		tail_invoke klua.kahlua_set_host_dispatch
	end

// domain_new_ext_str(arg0=dom, arg1=ptr, arg2=len) -> ret0=kstr_ptr
align 16
domain_new_ext_str:
	do
		tail_invoke klua.kahlua_new_ext_str
	end

// domain_set_global_str(arg0=dom, arg1=name, arg2=name_len, arg3=kstr_ptr) -> ret0=err
align 16
domain_set_global_str:
	do
		tail_invoke klua.kahlua_set_global_str
	end

// domain_set_host_ctx(arg0=dom, arg1=ctx)
align 16
domain_set_host_ctx:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1
		if a0 == 0 then
			ret
		end
		mem64[a0 + ScriptDomain.host_ctx] = a1
		tail_invoke klua.kahlua_set_host_ctx
	end

	emit klua.text

end
