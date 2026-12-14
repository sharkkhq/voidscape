// render/raster_fast.asm — Native Dual-Arch Hot Software Rasterizer Kernels
// Portable across sysv_x64, darwin_x64, win64_x64, aapcs64, darwin_a64, win64_a64.
// Uses only ABI-volatile FP/SIMD regs (xmm0..xmm5 on x86_64, s0..s7 on AArch64).
//
// Root spines emit:
//   emit raster_fast.text

module_version 1, 0, 0

// HalfScanArgs (88 bytes, C layout):
//   +0  depth:     *f32
//   +8  color:     *u32
//   +16 pick:      *u32
//   +24 stride_b:  u64
//   +32 py_start:  i32
//   +36 py_end:    i32
//   +40 iw:        i32
//   +44 final_col: u32
//   +48 pick_id:   u32
//   +52 xl_f:      f32
//   +56 xr_f:      f32
//   +60 dxl:       f32
//   +64 dxr:       f32
//   +68 z_row:     f32
//   +72 dz_dy:     f32
//   +76 dz_dx:     f32
//   +80 sx0:       f32
//   +84 wf:        f32
//
// hydro: function raster_scan_half(args: *const u8)
contract raster_scan_half
	inputs    abi.arg0
	outputs   none
	clobbers  abi.volatile, flags
	stack_max 64
	stack_net 0
end

// ClearRowArgs (32 bytes, C layout):
//   +0  color:   *u32
//   +8  depth:   *f32
//   +16 pick:    *u32
//   +24 count:   u32
//   +28 row_col: u32
//
// hydro: function rt3d_clear_row(args: *const u8)
contract rt3d_clear_row
	inputs    abi.arg0
	outputs   none
	clobbers  abi.volatile, flags
	stack_max 0
	stack_net 0
end

// XformVertsArgs (80 bytes, C layout):
//   +0  vx:      *const i16
//   +8  vy:      *const i16
//   +16 vz:      *const i16
//   +24 mvp:     *const f32
//   +32 csx:     *f32
//   +40 csy:     *f32
//   +48 csz:     *f32
//   +56 ccode:   *u8
//   +64 vc:      u32
//   +68 half_wf: f32
//   +72 half_hf: f32
//   +76 _pad:    u32
//
// TriFastArgs (32 bytes, C layout):
//   +0  rt:        *RenderTarget3D (color@0, depth@8, pick@16, w@24, h@28, stride@32)
//   +8  s9:        *const f32      (sx0,sy0,sz0, sx1,sy1,sz1, sx2,sy2,sz2)
//   +16 final_col: u32
//   +20 pick_id:   u32
//   +24 two_sided: u32
//   +28 _pad:      u32
//
// hydro: function raster_tri_fast(args: *const u8)
contract raster_tri_fast
	inputs    abi.arg0
	outputs   none
	clobbers  abi.volatile, abi.lr, flags
	stack_max 256
	stack_net 0
end

// hydro: function raster_xform_verts(args: *const u8): u32
contract raster_xform_verts
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_max 64
	stack_net 0
end

region text

align 16
raster_scan_half:
	if_arch x86
		push rbx
		push rbp
		push rsi
		push r12
		push r13
		push r14
		if_abi win64
			mov rbx, rcx
		else
			mov rbx, rdi
		end

		mov r12d, dword [rbx + 32]
		mov r13d, dword [rbx + 36]
		cmp r12d, r13d
		jge .hs_ret

		mov r14, qword [rbx + 24]
		movsxd rax, r12d
		imul rax, r14
		mov rbp, qword [rbx + 0]
		add rbp, rax
		mov rsi, qword [rbx + 8]
		add rsi, rax
		sub r13d, r12d
		mov r12, qword [rbx + 16]
		add r12, rax

		movss xmm0, dword [rbx + 52]
		movss xmm1, dword [rbx + 56]
		movss xmm2, dword [rbx + 68]
		mov ecx, 0x3F000000
		movd xmm5, ecx

	.hs_row:
		// ix0 = clamp_ceil(xl_f - 0.5, 0, iw) -> eax
		movaps xmm3, xmm0
		subss xmm3, xmm5
		pxor xmm4, xmm4
		ucomiss xmm3, xmm4
		jbe .hs_ix0_zero
		movss xmm4, dword [rbx + 84]
		ucomiss xmm3, xmm4
		jae .hs_ix0_max
		cvttss2si eax, xmm3
		cvtsi2ss xmm4, eax
		ucomiss xmm4, xmm3
		jae .hs_ix0_done
		add eax, 1
		jmp .hs_ix0_done
	.hs_ix0_zero:
		xor eax, eax
		jmp .hs_ix0_done
	.hs_ix0_max:
		mov eax, dword [rbx + 40]
	.hs_ix0_done:

		// ix1 = clamp_ceil(xr_f - 0.5, 0, iw) -> edx
		movaps xmm3, xmm1
		subss xmm3, xmm5
		pxor xmm4, xmm4
		ucomiss xmm3, xmm4
		jbe .hs_ix1_zero
		movss xmm4, dword [rbx + 84]
		ucomiss xmm3, xmm4
		jae .hs_ix1_max
		cvttss2si edx, xmm3
		cvtsi2ss xmm4, edx
		ucomiss xmm4, xmm3
		jae .hs_ix1_done
		add edx, 1
		jmp .hs_ix1_done
	.hs_ix1_zero:
		xor edx, edx
		jmp .hs_ix1_done
	.hs_ix1_max:
		mov edx, dword [rbx + 40]
	.hs_ix1_done:

		sub edx, eax
		jle .hs_next_row

		// z = z_row + ((ix0 + 0.5) - sx0) * dz_dx -> xmm3; dz_dx -> xmm4
		cvtsi2ss xmm3, eax
		addss xmm3, xmm5
		subss xmm3, dword [rbx + 80]
		movss xmm4, dword [rbx + 76]
		mulss xmm3, xmm4
		addss xmm3, xmm2

		// Pixel pointers: r8=depth, r9=color, r10=pick; r11d=cnt; eax=final_col; ecx=pick_id
		mov r11d, edx
		shl rax, 2
		lea r8, [rbp + rax]
		lea r9, [rsi + rax]
		lea r10, [r12 + rax]
		mov eax, dword [rbx + 44]
		mov ecx, dword [rbx + 48]
		test ecx, ecx
		jz .hs_nopick

	.hs_pick:
		movss xmm5, dword [r8]
		ucomiss xmm5, xmm3
		jbe .hs_skip_pick
		movss dword [r8], xmm3
		mov dword [r9], eax
		mov dword [r10], ecx
	.hs_skip_pick:
		addss xmm3, xmm4
		add r8, 4
		add r9, 4
		add r10, 4
		sub r11d, 1
		jnz .hs_pick
		mov ecx, 0x3F000000
		movd xmm5, ecx
		jmp .hs_next_row

	.hs_nopick:
		movss xmm5, dword [r8]
		ucomiss xmm5, xmm3
		jbe .hs_skip_nopick
		movss dword [r8], xmm3
		mov dword [r9], eax
	.hs_skip_nopick:
		addss xmm3, xmm4
		add r8, 4
		add r9, 4
		sub r11d, 1
		jnz .hs_nopick
		mov ecx, 0x3F000000
		movd xmm5, ecx

	.hs_next_row:
		addss xmm0, dword [rbx + 60]
		addss xmm1, dword [rbx + 64]
		addss xmm2, dword [rbx + 72]
		add rbp, r14
		add rsi, r14
		add r12, r14
		sub r13d, 1
		jnz .hs_row

	.hs_ret:
		pop r14
		pop r13
		pop r12
		pop rsi
		pop rbp
		pop rbx
		ret
	elseif_arch aarch64
		stp x19, x20, [sp, #-48]!
		stp x21, x22, [sp, #16]
		stp x23, x24, [sp, #32]

		mov x19, x0
		ldr w9, [x19, #32]
		ldr w10, [x19, #36]
		cmp w9, w10
		b.ge .a64_hs_ret

		sub w24, w10, w9
		ldr x23, [x19, #24]
		sxtw x11, w9
		mul x11, x11, x23
		ldr x20, [x19, #0]
		add x20, x20, x11
		ldr x21, [x19, #8]
		add x21, x21, x11
		ldr x22, [x19, #16]
		add x22, x22, x11

		ldr s0, [x19, #52]
		ldr s1, [x19, #56]
		ldr s2, [x19, #68]
		fmov s7, #0.5

	.a64_hs_row:
		// ix0 -> w1
		fsub s3, s0, s7
		fcmp s3, #0.0
		b.le .a64_ix0_z
		ldr s4, [x19, #84]
		fcmp s3, s4
		b.ge .a64_ix0_m
		fcvtzs w1, s3
		scvtf s4, w1
		fcmp s4, s3
		b.ge .a64_ix0_d
		add w1, w1, #1
		b .a64_ix0_d
	.a64_ix0_z:
		mov w1, #0
		b .a64_ix0_d
	.a64_ix0_m:
		ldr w1, [x19, #40]
	.a64_ix0_d:

		// ix1 -> w2
		fsub s3, s1, s7
		fcmp s3, #0.0
		b.le .a64_ix1_z
		ldr s4, [x19, #84]
		fcmp s3, s4
		b.ge .a64_ix1_m
		fcvtzs w2, s3
		scvtf s4, w2
		fcmp s4, s3
		b.ge .a64_ix1_d
		add w2, w2, #1
		b .a64_ix1_d
	.a64_ix1_z:
		mov w2, #0
		b .a64_ix1_d
	.a64_ix1_m:
		ldr w2, [x19, #40]
	.a64_ix1_d:

		subs w4, w2, w1
		b.le .a64_hs_next

		// z -> s3, dz_dx -> s4
		scvtf s3, w1
		fadd s3, s3, s7
		ldr s5, [x19, #80]
		fsub s3, s3, s5
		ldr s4, [x19, #76]
		fmul s3, s3, s4
		fadd s3, s3, s2

		mov w9, w1
		lsl x9, x9, #2
		add x1, x20, x9
		add x2, x21, x9
		add x3, x22, x9
		ldr w5, [x19, #44]
		ldr w6, [x19, #48]
		cbz w6, .a64_hs_nopick

	.a64_hs_pick:
		ldr s5, [x1]
		fcmp s5, s3
		b.le .a64_hs_sp
		str s3, [x1]
		str w5, [x2]
		str w6, [x3]
	.a64_hs_sp:
		fadd s3, s3, s4
		add x1, x1, #4
		add x2, x2, #4
		add x3, x3, #4
		subs w4, w4, #1
		b.ne .a64_hs_pick
		b .a64_hs_next

	.a64_hs_nopick:
		ldr s5, [x1]
		fcmp s5, s3
		b.le .a64_hs_sn
		str s3, [x1]
		str w5, [x2]
	.a64_hs_sn:
		fadd s3, s3, s4
		add x1, x1, #4
		add x2, x2, #4
		subs w4, w4, #1
		b.ne .a64_hs_nopick

	.a64_hs_next:
		ldr s3, [x19, #60]
		ldr s4, [x19, #64]
		ldr s5, [x19, #72]
		fadd s0, s0, s3
		fadd s1, s1, s4
		fadd s2, s2, s5
		add x20, x20, x23
		add x21, x21, x23
		add x22, x22, x23
		subs w24, w24, #1
		b.ne .a64_hs_row

	.a64_hs_ret:
		ldp x23, x24, [sp, #32]
		ldp x21, x22, [sp, #16]
		ldp x19, x20, [sp], #48
		ret
	end

	align 16
rt3d_clear_row:
	if_arch x86
		if_abi win64
			mov rax, rcx
		else
			mov rax, rdi
		end
		mov r11d, dword [rax + 24]
		test r11d, r11d
		jz .clr_done
		mov r8, qword [rax + 0]
		mov r9, qword [rax + 8]
		mov r10, qword [rax + 16]
		mov eax, dword [rax + 28]
		mov edx, 0x3F800000

		movd xmm0, eax
		pshufd xmm0, xmm0, 0
		movd xmm1, edx
		pshufd xmm1, xmm1, 0
		pxor xmm2, xmm2

	.clr_vec:
		cmp r11d, 4
		jb .clr_tail_chk
		movdqu oword [r8], xmm0
		movdqu oword [r9], xmm1
		movdqu oword [r10], xmm2
		add r8, 16
		add r9, 16
		add r10, 16
		sub r11d, 4
		jmp .clr_vec

	.clr_tail_chk:
		test r11d, r11d
		jz .clr_done
	.clr_tail:
		mov dword [r8], eax
		mov dword [r9], edx
		mov dword [r10], 0
		add r8, 4
		add r9, 4
		add r10, 4
		sub r11d, 1
		jnz .clr_tail

	.clr_done:
		ret
	elseif_arch aarch64
		ldr w4, [x0, #24]
		cbz w4, .a64_clr_done
		ldr x1, [x0, #0]
		ldr x2, [x0, #8]
		ldr x3, [x0, #16]
		ldr w5, [x0, #28]
		mov w6, #0x0000
		movk w6, #0x3F80, lsl #16

		orr x7, x5, x5, lsl #32
		orr x9, x6, x6, lsl #32
		mov x10, #0

	.a64_clr_vec:
		cmp w4, #2
		b.lo .a64_clr_tail_chk
		str x7, [x1], #8
		str x9, [x2], #8
		str x10, [x3], #8
		sub w4, w4, #2
		b .a64_clr_vec

	.a64_clr_tail_chk:
		cbz w4, .a64_clr_done
		str w5, [x1]
		str w6, [x2]
		str wzr, [x3]

	.a64_clr_done:
		ret
	end

	align 16
raster_xform_verts:
	if_arch x86
		push rbx
		push rbp
		push rsi
		push r12
		push r13
		push r14
		if_abi win64
			mov rbx, rcx
		else
			mov rbx, rdi
		end

		mov eax, 0xFF
		mov r11d, dword [rbx + 64]
		test r11d, r11d
		jz .xf_done

		mov r8, qword [rbx + 0]
		mov r9, qword [rbx + 8]
		mov r10, qword [rbx + 16]
		mov rbp, qword [rbx + 24]
		mov r12, qword [rbx + 32]
		mov r13, qword [rbx + 40]
		mov r14, qword [rbx + 48]
		mov rsi, qword [rbx + 56]

	.xf_lp:
		// SSE2 4-wide matrix-vector multiply: xmm0 = [cx, cy, cz, cw]
		movsx ecx, word [r8]
		cvtsi2ss xmm0, ecx
		pshufd xmm0, xmm0, 0
		movups xmm1, oword [rbp + 0]
		mulps xmm0, xmm1

		movsx ecx, word [r9]
		cvtsi2ss xmm1, ecx
		pshufd xmm1, xmm1, 0
		movups xmm2, oword [rbp + 16]
		mulps xmm1, xmm2
		addps xmm0, xmm1

		movsx ecx, word [r10]
		cvtsi2ss xmm1, ecx
		pshufd xmm1, xmm1, 0
		movups xmm2, oword [rbp + 32]
		mulps xmm1, xmm2
		addps xmm0, xmm1

		movups xmm1, oword [rbp + 48]
		addps xmm0, xmm1

		// Extract cz -> xmm2, cw -> xmm3
		pshufd xmm2, xmm0, 0xAA
		pshufd xmm3, xmm0, 0xFF

		// Check cw > 0.0001 and 1.0e15 >= cw and cz >= 0.0
		mov ecx, 0x38D1B717
		movd xmm4, ecx
		ucomiss xmm3, xmm4
		jbe .xf_behind
		mov ecx, 0x58635FA9
		movd xmm4, ecx
		ucomiss xmm4, xmm3
		jb .xf_behind
		pxor xmm4, xmm4
		ucomiss xmm2, xmm4
		jb .xf_behind

		// Compute outcode in edx: bit0 cx<-cw, bit1 cx>cw, bit2 cy<-cw, bit3 cy>cw
		xor edx, edx
		pshufd xmm1, xmm0, 0x55
		// -cw -> xmm4
		mov ecx, 0x80000000
		movd xmm4, ecx
		xorps xmm4, xmm3

		ucomiss xmm4, xmm0
		jbe .xf_c1
		or edx, 1
	.xf_c1:
		ucomiss xmm0, xmm3
		jbe .xf_c2
		or edx, 2
	.xf_c2:
		ucomiss xmm4, xmm1
		jbe .xf_c3
		or edx, 4
	.xf_c3:
		ucomiss xmm1, xmm3
		jbe .xf_c4
		or edx, 8
	.xf_c4:
		// inv_w = 1.0 / cw -> xmm4
		mov ecx, 0x3F800000
		movd xmm4, ecx
		divss xmm4, xmm3

		// csx = half_wf + cx * inv_w * half_wf
		movss xmm5, dword [rbx + 68]
		mulss xmm0, xmm4
		mulss xmm0, xmm5
		addss xmm0, xmm5
		movss dword [r12], xmm0

		// csy = half_hf - cy * inv_w * half_hf
		movss xmm5, dword [rbx + 72]
		mulss xmm1, xmm4
		mulss xmm1, xmm5
		movaps xmm0, xmm5
		subss xmm0, xmm1
		movss dword [r13], xmm0

		// csz = cz * inv_w
		mulss xmm2, xmm4
		movss dword [r14], xmm2
		mov byte [rsi], dl
		and eax, edx
		jmp .xf_next

	.xf_behind:
		mov dword [r12], 0
		mov dword [r13], 0
		mov dword [r14], 0
		mov byte [rsi], 16
		and eax, 16

	.xf_next:
		add r8, 2
		add r9, 2
		add r10, 2
		add r12, 4
		add r13, 4
		add r14, 4
		add rsi, 1
		sub r11d, 1
		jnz .xf_lp

	.xf_done:
		pop r14
		pop r13
		pop r12
		pop rsi
		pop rbp
		pop rbx
		ret
	elseif_arch aarch64
		stp x19, x20, [sp, #-64]!
		stp x21, x22, [sp, #16]
		stp x23, x24, [sp, #32]
		stp x25, x26, [sp, #48]

		mov x19, x0
		mov w0, #0xFF
		ldr w26, [x19, #64]
		cbz w26, .a64_xf_done

		ldr x1, [x19, #0]
		ldr x2, [x19, #8]
		ldr x3, [x19, #16]
		ldr x20, [x19, #24]
		ldr x21, [x19, #32]
		ldr x22, [x19, #40]
		ldr x23, [x19, #48]
		ldr x24, [x19, #56]

	.a64_xf_lp:
		ldrsh w9, [x1], #2
		ldrsh w10, [x2], #2
		ldrsh w11, [x3], #2
		scvtf s0, w9
		scvtf s1, w10
		scvtf s2, w11

		// cx -> s3
		ldr s4, [x20, #0]
		ldr s5, [x20, #16]
		ldr s6, [x20, #32]
		ldr s7, [x20, #48]
		fmul s3, s4, s0
		fmadd s3, s5, s1, s3
		fmadd s3, s6, s2, s3
		fadd s3, s3, s7

		// cy -> s4
		ldr s5, [x20, #4]
		ldr s6, [x20, #20]
		ldr s7, [x20, #36]
		fmul s4, s5, s0
		fmadd s4, s6, s1, s4
		fmadd s4, s7, s2, s4
		ldr s7, [x20, #52]
		fadd s4, s4, s7

		// cz -> s5
		ldr s6, [x20, #8]
		ldr s7, [x20, #24]
		fmul s5, s6, s0
		fmadd s5, s7, s1, s5
		ldr s6, [x20, #40]
		ldr s7, [x20, #56]
		fmadd s5, s6, s2, s5
		fadd s5, s5, s7

		// cw -> s6
		ldr s7, [x20, #12]
		fmul s6, s7, s0
		ldr s7, [x20, #28]
		fmadd s6, s7, s1, s6
		ldr s7, [x20, #44]
		fmadd s6, s7, s2, s6
		ldr s7, [x20, #60]
		fadd s6, s6, s7

		// Check cw > 0.0001 and 1.0e15 >= cw and cz >= 0.0
		mov w9, #0xB717
		movk w9, #0x38D1, lsl #16
		fmov s7, w9
		fcmp s6, s7
		b.le .a64_xf_behind
		mov w9, #0x5FA9
		movk w9, #0x5863, lsl #16
		fmov s7, w9
		fcmp s7, s6
		b.lt .a64_xf_behind
		fcmp s5, #0.0
		b.lt .a64_xf_behind

		mov w12, #0
		fneg s7, s6
		fcmp s3, s7
		b.ge .a64_c1
		orr w12, w12, #1
	.a64_c1:
		fcmp s3, s6
		b.le .a64_c2
		orr w12, w12, #2
	.a64_c2:
		fcmp s4, s7
		b.ge .a64_c3
		orr w12, w12, #4
	.a64_c3:
		fcmp s4, s6
		b.le .a64_c4
		orr w12, w12, #8
	.a64_c4:
		fmov s7, #1.0
		fdiv s7, s7, s6

		ldr s0, [x19, #68]
		fmul s3, s3, s7
		fmadd s3, s3, s0, s0
		str s3, [x21], #4

		ldr s1, [x19, #72]
		fmul s4, s4, s7
		fmsub s4, s4, s1, s1
		str s4, [x22], #4

		fmul s5, s5, s7
		str s5, [x23], #4
		strb w12, [x24], #1
		and w0, w0, w12
		b .a64_xf_next

	.a64_xf_behind:
		str wzr, [x21], #4
		str wzr, [x22], #4
		str wzr, [x23], #4
		mov w12, #16
		strb w12, [x24], #1
		and w0, w0, #16

	.a64_xf_next:
		subs w26, w26, #1
		b.ne .a64_xf_lp

	.a64_xf_done:
		ldp x25, x26, [sp, #48]
		ldp x23, x24, [sp, #32]
		ldp x21, x22, [sp, #16]
		ldp x19, x20, [sp], #64
		ret
	end

	align 16
raster_tri_fast:
	if_arch x86
		frame save rbx, locals(buf: u8[160]), align 16
			if_abi win64
				mov rbx, rcx
			else
				mov rbx, rdi
			end

			// Copy s9[0..8] to [rsp + frame.buf + 96..128] so we can sort in-place
			mov r8, qword [rbx + 8]
			movups xmm0, oword [r8 + 0]
			movups xmm1, oword [r8 + 16]
			mov eax, dword [r8 + 32]
			movups oword [rsp + frame.buf + 96], xmm0
			movups oword [rsp + frame.buf + 112], xmm1
			mov dword [rsp + frame.buf + 128], eax

			// area = (sx1 - sx0) * (sy2 - sy0) - (sx2 - sx0) * (sy1 - sy0) -> xmm0
			movss xmm0, dword [rsp + frame.buf + 108]
			subss xmm0, dword [rsp + frame.buf + 96]
			movss xmm1, dword [rsp + frame.buf + 124]
			subss xmm1, dword [rsp + frame.buf + 100]
			mulss xmm0, xmm1
			movss xmm2, dword [rsp + frame.buf + 120]
			subss xmm2, dword [rsp + frame.buf + 96]
			movss xmm3, dword [rsp + frame.buf + 112]
			subss xmm3, dword [rsp + frame.buf + 100]
			mulss xmm2, xmm3
			subss xmm0, xmm2

			// if two_sided != 0 and area > 0.0 -> swap v1, v2 and negate area
			mov eax, dword [rbx + 24]
			test eax, eax
			jz .tf_chk_area
			pxor xmm1, xmm1
			ucomiss xmm0, xmm1
			jbe .tf_chk_area
			mov eax, dword [rsp + frame.buf + 108]
			mov edx, dword [rsp + frame.buf + 120]
			mov dword [rsp + frame.buf + 108], edx
			mov dword [rsp + frame.buf + 120], eax
			mov eax, dword [rsp + frame.buf + 112]
			mov edx, dword [rsp + frame.buf + 124]
			mov dword [rsp + frame.buf + 112], edx
			mov dword [rsp + frame.buf + 124], eax
			mov eax, dword [rsp + frame.buf + 116]
			mov edx, dword [rsp + frame.buf + 128]
			mov dword [rsp + frame.buf + 116], edx
			mov dword [rsp + frame.buf + 128], eax
			mov ecx, 0x80000000
			movd xmm1, ecx
			xorps xmm0, xmm1

		.tf_chk_area:
			// neg_area = -area; require 0.0001 <= neg_area <= 1.0e15
			mov ecx, 0x80000000
			movd xmm1, ecx
			movaps xmm2, xmm0
			xorps xmm2, xmm1
			mov ecx, 0x38D1B717
			movd xmm3, ecx
			ucomiss xmm2, xmm3
			jb .tf_ret
			mov ecx, 0x58635FA9
			movd xmm3, ecx
			ucomiss xmm3, xmm2
			jb .tf_ret

			// Check sz0, sz1, sz2 in [0.0, 1.0e15]
			pxor xmm4, xmm4
			movss xmm1, dword [rsp + frame.buf + 104]
			ucomiss xmm1, xmm4
			jb .tf_ret
			ucomiss xmm3, xmm1
			jb .tf_ret
			movss xmm1, dword [rsp + frame.buf + 116]
			ucomiss xmm1, xmm4
			jb .tf_ret
			ucomiss xmm3, xmm1
			jb .tf_ret
			movss xmm1, dword [rsp + frame.buf + 128]
			ucomiss xmm1, xmm4
			jb .tf_ret
			ucomiss xmm3, xmm1
			jb .tf_ret

			// inv_area = 1.0 / area -> xmm5
			mov ecx, 0x3F800000
			movd xmm5, ecx
			divss xmm5, xmm0

			// dz_dx = ((sy1 - sy2)*sz0 + (sy2 - sy0)*sz1 + (sy0 - sy1)*sz2) * inv_area -> [rsp + frame.buf + 76]
			movss xmm0, dword [rsp + frame.buf + 112]
			subss xmm0, dword [rsp + frame.buf + 124]
			mulss xmm0, dword [rsp + frame.buf + 104]
			movss xmm1, dword [rsp + frame.buf + 124]
			subss xmm1, dword [rsp + frame.buf + 100]
			mulss xmm1, dword [rsp + frame.buf + 116]
			addss xmm0, xmm1
			movss xmm1, dword [rsp + frame.buf + 100]
			subss xmm1, dword [rsp + frame.buf + 112]
			mulss xmm1, dword [rsp + frame.buf + 128]
			addss xmm0, xmm1
			mulss xmm0, xmm5
			movss dword [rsp + frame.buf + 76], xmm0

			// dz_dy = ((sx2 - sx1)*sz0 + (sx0 - sx2)*sz1 + (sx1 - sx0)*sz2) * inv_area -> [rsp + frame.buf + 72]
			movss xmm0, dword [rsp + frame.buf + 120]
			subss xmm0, dword [rsp + frame.buf + 108]
			mulss xmm0, dword [rsp + frame.buf + 104]
			movss xmm1, dword [rsp + frame.buf + 96]
			subss xmm1, dword [rsp + frame.buf + 120]
			mulss xmm1, dword [rsp + frame.buf + 116]
			addss xmm0, xmm1
			movss xmm1, dword [rsp + frame.buf + 108]
			subss xmm1, dword [rsp + frame.buf + 96]
			mulss xmm1, dword [rsp + frame.buf + 128]
			addss xmm0, xmm1
			mulss xmm0, xmm5
			movss dword [rsp + frame.buf + 72], xmm0

			// Sort vertices by ascending Y: sy0 <= sy1 <= sy2
			movss xmm0, dword [rsp + frame.buf + 112]
			ucomiss xmm0, dword [rsp + frame.buf + 100]
			jae .tf_s1
			mov eax, dword [rsp + frame.buf + 96]
			mov edx, dword [rsp + frame.buf + 108]
			mov dword [rsp + frame.buf + 96], edx
			mov dword [rsp + frame.buf + 108], eax
			mov eax, dword [rsp + frame.buf + 100]
			mov edx, dword [rsp + frame.buf + 112]
			mov dword [rsp + frame.buf + 100], edx
			mov dword [rsp + frame.buf + 112], eax
			mov eax, dword [rsp + frame.buf + 104]
			mov edx, dword [rsp + frame.buf + 116]
			mov dword [rsp + frame.buf + 104], edx
			mov dword [rsp + frame.buf + 116], eax
		.tf_s1:
			movss xmm0, dword [rsp + frame.buf + 124]
			ucomiss xmm0, dword [rsp + frame.buf + 112]
			jae .tf_s_done
			mov eax, dword [rsp + frame.buf + 108]
			mov edx, dword [rsp + frame.buf + 120]
			mov dword [rsp + frame.buf + 108], edx
			mov dword [rsp + frame.buf + 120], eax
			mov eax, dword [rsp + frame.buf + 112]
			mov edx, dword [rsp + frame.buf + 124]
			mov dword [rsp + frame.buf + 112], edx
			mov dword [rsp + frame.buf + 124], eax
			mov eax, dword [rsp + frame.buf + 116]
			mov edx, dword [rsp + frame.buf + 128]
			mov dword [rsp + frame.buf + 116], edx
			mov dword [rsp + frame.buf + 128], eax
			movss xmm0, dword [rsp + frame.buf + 112]
			ucomiss xmm0, dword [rsp + frame.buf + 100]
			jae .tf_s_done
			mov eax, dword [rsp + frame.buf + 96]
			mov edx, dword [rsp + frame.buf + 108]
			mov dword [rsp + frame.buf + 96], edx
			mov dword [rsp + frame.buf + 108], eax
			mov eax, dword [rsp + frame.buf + 100]
			mov edx, dword [rsp + frame.buf + 112]
			mov dword [rsp + frame.buf + 100], edx
			mov dword [rsp + frame.buf + 112], eax
			mov eax, dword [rsp + frame.buf + 104]
			mov edx, dword [rsp + frame.buf + 116]
			mov dword [rsp + frame.buf + 104], edx
			mov dword [rsp + frame.buf + 116], eax
		.tf_s_done:

			// Load RenderTarget3D dims & off-screen rejection
			mov r9, qword [rbx + 0]
			mov eax, dword [r9 + 24]
			mov edx, dword [r9 + 28]
			mov dword [rsp + frame.buf + 40], eax
			mov dword [rsp + frame.buf + 152], edx
			cvtsi2ss xmm4, eax
			cvtsi2ss xmm5, edx
			movss dword [rsp + frame.buf + 84], xmm4
			movss dword [rsp + frame.buf + 148], xmm5

			// Off-screen X cull: min_x >= wf or max_x <= 0.0
			movss xmm0, dword [rsp + frame.buf + 96]
			movaps xmm1, xmm0
			movss xmm2, dword [rsp + frame.buf + 108]
			minss xmm0, xmm2
			maxss xmm1, xmm2
			movss xmm2, dword [rsp + frame.buf + 120]
			minss xmm0, xmm2
			maxss xmm1, xmm2
			ucomiss xmm0, xmm4
			jae .tf_ret
			pxor xmm3, xmm3
			ucomiss xmm1, xmm3
			jbe .tf_ret

			// Off-screen Y cull & dy02 check
			movss xmm0, dword [rsp + frame.buf + 100]
			movss xmm2, dword [rsp + frame.buf + 124]
			ucomiss xmm0, xmm5
			jae .tf_ret
			ucomiss xmm2, xmm3
			jbe .tf_ret
			movaps xmm1, xmm2
			subss xmm1, xmm0
			mov ecx, 0x38D1B717
			movd xmm3, ecx
			ucomiss xmm1, xmm3
			jbe .tf_ret

			// slope02 = (sx2 - sx0) / dy02 -> [rsp + frame.buf + 132]
			movss xmm0, dword [rsp + frame.buf + 120]
			subss xmm0, dword [rsp + frame.buf + 96]
			divss xmm0, xmm1
			movss dword [rsp + frame.buf + 132], xmm0

			// Compute py0, py1, py2 = clamp_ceil(sy - 0.5, 0, ih)
			mov ecx, 0x3F000000
			movd xmm4, ecx
			// py0
			movss xmm0, dword [rsp + frame.buf + 100]
			subss xmm0, xmm4
			pxor xmm3, xmm3
			ucomiss xmm0, xmm3
			jbe .tf_py0_z
			ucomiss xmm0, xmm5
			jae .tf_py0_m
			cvttss2si eax, xmm0
			cvtsi2ss xmm1, eax
			ucomiss xmm1, xmm0
			jae .tf_py0_d
			add eax, 1
			jmp .tf_py0_d
		.tf_py0_z:
			xor eax, eax
			jmp .tf_py0_d
		.tf_py0_m:
			mov eax, edx
		.tf_py0_d:
			mov dword [rsp + frame.buf + 136], eax

			// py1
			movss xmm0, dword [rsp + frame.buf + 112]
			subss xmm0, xmm4
			ucomiss xmm0, xmm3
			jbe .tf_py1_z
			ucomiss xmm0, xmm5
			jae .tf_py1_m
			cvttss2si eax, xmm0
			cvtsi2ss xmm1, eax
			ucomiss xmm1, xmm0
			jae .tf_py1_d
			add eax, 1
			jmp .tf_py1_d
		.tf_py1_z:
			xor eax, eax
			jmp .tf_py1_d
		.tf_py1_m:
			mov eax, edx
		.tf_py1_d:
			mov dword [rsp + frame.buf + 140], eax

			// py2
			movss xmm0, dword [rsp + frame.buf + 124]
			subss xmm0, xmm4
			ucomiss xmm0, xmm3
			jbe .tf_py2_z
			ucomiss xmm0, xmm5
			jae .tf_py2_m
			cvttss2si eax, xmm0
			cvtsi2ss xmm1, eax
			ucomiss xmm1, xmm0
			jae .tf_py2_d
			add eax, 1
			jmp .tf_py2_d
		.tf_py2_z:
			xor eax, eax
			jmp .tf_py2_d
		.tf_py2_m:
			mov eax, edx
		.tf_py2_d:
			mov dword [rsp + frame.buf + 144], eax

			cmp dword [rsp + frame.buf + 136], eax
			jge .tf_ret

			// Fill constant HalfScanArgs fields from rt & TriFastArgs
			mov rax, qword [r9 + 8]
			mov qword [rsp + frame.buf + 0], rax
			mov rax, qword [r9 + 0]
			mov qword [rsp + frame.buf + 8], rax
			mov rax, qword [r9 + 16]
			mov qword [rsp + frame.buf + 16], rax
			mov eax, dword [r9 + 32]
			shl rax, 2
			mov qword [rsp + frame.buf + 24], rax
			mov eax, dword [rbx + 16]
			mov dword [rsp + frame.buf + 44], eax
			mov eax, dword [rbx + 20]
			mov dword [rsp + frame.buf + 48], eax
			mov eax, dword [rsp + frame.buf + 96]
			mov dword [rsp + frame.buf + 80], eax

			// Top half: py0 < py1 and (sy1 - sy0) > 0.0001
			mov eax, dword [rsp + frame.buf + 136]
			mov edx, dword [rsp + frame.buf + 140]
			cmp eax, edx
			jge .tf_bot
			movss xmm0, dword [rsp + frame.buf + 112]
			subss xmm0, dword [rsp + frame.buf + 100]
			mov ecx, 0x38D1B717
			movd xmm1, ecx
			ucomiss xmm0, xmm1
			jbe .tf_bot

			// slope01 = (sx1 - sx0) / dy01 -> xmm1; slope02 -> xmm2
			movss xmm1, dword [rsp + frame.buf + 108]
			subss xmm1, dword [rsp + frame.buf + 96]
			divss xmm1, xmm0
			movss xmm2, dword [rsp + frame.buf + 132]
			ucomiss xmm1, xmm2
			jb .tf_top_swap
			movss dword [rsp + frame.buf + 60], xmm2
			movss dword [rsp + frame.buf + 64], xmm1
			jmp .tf_top_go
		.tf_top_swap:
			movss dword [rsp + frame.buf + 60], xmm1
			movss dword [rsp + frame.buf + 64], xmm2
		.tf_top_go:
			mov dword [rsp + frame.buf + 32], eax
			mov dword [rsp + frame.buf + 36], edx
			cvtsi2ss xmm0, eax
			mov ecx, 0x3F000000
			movd xmm3, ecx
			addss xmm0, xmm3
			subss xmm0, dword [rsp + frame.buf + 100]
			movss xmm1, dword [rsp + frame.buf + 60]
			mulss xmm1, xmm0
			addss xmm1, dword [rsp + frame.buf + 96]
			movss dword [rsp + frame.buf + 52], xmm1
			movss xmm1, dword [rsp + frame.buf + 64]
			mulss xmm1, xmm0
			addss xmm1, dword [rsp + frame.buf + 96]
			movss dword [rsp + frame.buf + 56], xmm1
			movss xmm1, dword [rsp + frame.buf + 72]
			mulss xmm1, xmm0
			addss xmm1, dword [rsp + frame.buf + 104]
			movss dword [rsp + frame.buf + 68], xmm1

			if_abi win64
				lea rcx, [rsp + frame.buf]
			else
				lea rdi, [rsp + frame.buf]
			end
			call raster_scan_half

		.tf_bot:
			// Bottom half: py1 < py2 and (sy2 - sy1) > 0.0001
			mov eax, dword [rsp + frame.buf + 140]
			mov edx, dword [rsp + frame.buf + 144]
			cmp eax, edx
			jge .tf_ret
			movss xmm0, dword [rsp + frame.buf + 124]
			subss xmm0, dword [rsp + frame.buf + 112]
			mov ecx, 0x38D1B717
			movd xmm1, ecx
			ucomiss xmm0, xmm1
			jbe .tf_ret

			// slope12 -> xmm1, slope02 -> xmm2
			movss xmm1, dword [rsp + frame.buf + 120]
			subss xmm1, dword [rsp + frame.buf + 108]
			divss xmm1, xmm0
			movss xmm2, dword [rsp + frame.buf + 132]

			// fy1 = py1 + 0.5 -> xmm3
			cvtsi2ss xmm3, eax
			mov ecx, 0x3F000000
			movd xmm4, ecx
			addss xmm3, xmm4

			// x_long = sx0 + (fy1 - sy0) * slope02 -> xmm4
			movaps xmm4, xmm3
			subss xmm4, dword [rsp + frame.buf + 100]
			movaps xmm0, xmm4
			mulss xmm4, xmm2
			addss xmm4, dword [rsp + frame.buf + 96]

			// z_row = sz0 + (fy1 - sy0) * dz_dy -> [rsp + frame.buf + 68]
			mulss xmm0, dword [rsp + frame.buf + 72]
			addss xmm0, dword [rsp + frame.buf + 104]
			movss dword [rsp + frame.buf + 68], xmm0

			// x_short = sx1 + (fy1 - sy1) * slope12 -> xmm5
			movaps xmm5, xmm3
			subss xmm5, dword [rsp + frame.buf + 112]
			mulss xmm5, xmm1
			addss xmm5, dword [rsp + frame.buf + 108]

			// if sx1 < sx0 + (sy1 - sy0) * slope02 -> swap left/right
			movss xmm0, dword [rsp + frame.buf + 112]
			subss xmm0, dword [rsp + frame.buf + 100]
			mulss xmm0, xmm2
			addss xmm0, dword [rsp + frame.buf + 96]
			movss xmm3, dword [rsp + frame.buf + 108]
			ucomiss xmm3, xmm0
			jb .tf_bot_swap
			movss dword [rsp + frame.buf + 52], xmm4
			movss dword [rsp + frame.buf + 56], xmm5
			movss dword [rsp + frame.buf + 60], xmm2
			movss dword [rsp + frame.buf + 64], xmm1
			jmp .tf_bot_go
		.tf_bot_swap:
			movss dword [rsp + frame.buf + 52], xmm5
			movss dword [rsp + frame.buf + 56], xmm4
			movss dword [rsp + frame.buf + 60], xmm1
			movss dword [rsp + frame.buf + 64], xmm2
		.tf_bot_go:
			mov dword [rsp + frame.buf + 32], eax
			mov dword [rsp + frame.buf + 36], edx

			if_abi win64
				lea rcx, [rsp + frame.buf]
			else
				lea rdi, [rsp + frame.buf]
			end
			call raster_scan_half

		.tf_ret:
		end
		ret
	elseif_arch aarch64
		stp x19, x30, [sp, #-176]!
		mov x19, x0

		// Copy s9[0..8] to [sp + 112..144] (HalfScanArgs lives at [sp + 16..103])
		ldr x1, [x19, #8]
		ldr w2, [x1, #0]
		str w2, [sp, #112]
		ldr w2, [x1, #4]
		str w2, [sp, #116]
		ldr w2, [x1, #8]
		str w2, [sp, #120]
		ldr w2, [x1, #12]
		str w2, [sp, #124]
		ldr w2, [x1, #16]
		str w2, [sp, #128]
		ldr w2, [x1, #20]
		str w2, [sp, #132]
		ldr w2, [x1, #24]
		str w2, [sp, #136]
		ldr w2, [x1, #28]
		str w2, [sp, #140]
		ldr w2, [x1, #32]
		str w2, [sp, #144]

		// area -> s0
		ldr s0, [sp, #124]
		ldr s1, [sp, #112]
		fsub s0, s0, s1
		ldr s2, [sp, #140]
		ldr s3, [sp, #116]
		fsub s2, s2, s3
		fmul s0, s0, s2
		ldr s4, [sp, #136]
		fsub s4, s4, s1
		ldr s5, [sp, #128]
		fsub s5, s5, s3
		fmsub s0, s4, s5, s0

		ldr w2, [x19, #24]
		cbz w2, .a64_tf_area
		fcmp s0, #0.0
		b.le .a64_tf_area
		ldr w2, [sp, #124]
		ldr w3, [sp, #136]
		str w3, [sp, #124]
		str w2, [sp, #136]
		ldr w2, [sp, #128]
		ldr w3, [sp, #140]
		str w3, [sp, #128]
		str w2, [sp, #140]
		ldr w2, [sp, #132]
		ldr w3, [sp, #144]
		str w3, [sp, #132]
		str w2, [sp, #144]
		fneg s0, s0

	.a64_tf_area:
		fneg s1, s0
		mov w2, #0xB717
		movk w2, #0x38D1, lsl #16
		fmov s2, w2
		fcmp s1, s2
		b.lt .a64_tf_ret
		mov w2, #0x5FA9
		movk w2, #0x5863, lsl #16
		fmov s3, w2
		fcmp s3, s1
		b.lt .a64_tf_ret

		ldr s1, [sp, #120]
		fcmp s1, #0.0
		b.lt .a64_tf_ret
		fcmp s3, s1
		b.lt .a64_tf_ret
		ldr s1, [sp, #132]
		fcmp s1, #0.0
		b.lt .a64_tf_ret
		fcmp s3, s1
		b.lt .a64_tf_ret
		ldr s1, [sp, #144]
		fcmp s1, #0.0
		b.lt .a64_tf_ret
		fcmp s3, s1
		b.lt .a64_tf_ret

		fmov s7, #1.0
		fdiv s7, s7, s0

		// dz_dx -> [sp + 16 + 76 = 92]
		ldr s0, [sp, #128]
		ldr s1, [sp, #140]
		fsub s0, s0, s1
		ldr s2, [sp, #120]
		fmul s0, s0, s2
		ldr s1, [sp, #140]
		ldr s2, [sp, #116]
		fsub s1, s1, s2
		ldr s3, [sp, #132]
		fmadd s0, s1, s3, s0
		ldr s1, [sp, #116]
		ldr s2, [sp, #128]
		fsub s1, s1, s2
		ldr s3, [sp, #144]
		fmadd s0, s1, s3, s0
		fmul s0, s0, s7
		str s0, [sp, #92]

		// dz_dy -> [sp + 16 + 72 = 88]
		ldr s0, [sp, #136]
		ldr s1, [sp, #124]
		fsub s0, s0, s1
		ldr s2, [sp, #120]
		fmul s0, s0, s2
		ldr s1, [sp, #112]
		ldr s2, [sp, #136]
		fsub s1, s1, s2
		ldr s3, [sp, #132]
		fmadd s0, s1, s3, s0
		ldr s1, [sp, #124]
		ldr s2, [sp, #112]
		fsub s1, s1, s2
		ldr s3, [sp, #144]
		fmadd s0, s1, s3, s0
		fmul s0, s0, s7
		str s0, [sp, #88]

		// Sort vertices by ascending Y
		ldr s0, [sp, #128]
		ldr s1, [sp, #116]
		fcmp s0, s1
		b.ge .a64_s1
		ldr w2, [sp, #112]
		ldr w3, [sp, #124]
		str w3, [sp, #112]
		str w2, [sp, #124]
		ldr w2, [sp, #116]
		ldr w3, [sp, #128]
		str w3, [sp, #116]
		str w2, [sp, #128]
		ldr w2, [sp, #120]
		ldr w3, [sp, #132]
		str w3, [sp, #120]
		str w2, [sp, #132]
	.a64_s1:
		ldr s0, [sp, #140]
		ldr s1, [sp, #128]
		fcmp s0, s1
		b.ge .a64_sd
		ldr w2, [sp, #124]
		ldr w3, [sp, #136]
		str w3, [sp, #124]
		str w2, [sp, #136]
		ldr w2, [sp, #128]
		ldr w3, [sp, #140]
		str w3, [sp, #128]
		str w2, [sp, #140]
		ldr w2, [sp, #132]
		ldr w3, [sp, #144]
		str w3, [sp, #132]
		str w2, [sp, #144]
		ldr s0, [sp, #128]
		ldr s1, [sp, #116]
		fcmp s0, s1
		b.ge .a64_sd
		ldr w2, [sp, #112]
		ldr w3, [sp, #124]
		str w3, [sp, #112]
		str w2, [sp, #124]
		ldr w2, [sp, #116]
		ldr w3, [sp, #128]
		str w3, [sp, #116]
		str w2, [sp, #128]
		ldr w2, [sp, #120]
		ldr w3, [sp, #132]
		str w3, [sp, #120]
		str w2, [sp, #132]
	.a64_sd:

		ldr x1, [x19, #0]
		ldr w2, [x1, #24]
		ldr w3, [x1, #28]
		str w2, [sp, #56]
		scvtf s4, w2
		scvtf s5, w3
		str s4, [sp, #100]

		// Offscreen X/Y cull
		ldr s0, [sp, #112]
		fmov s1, s0
		ldr s2, [sp, #124]
		fminnm s0, s0, s2
		fmaxnm s1, s1, s2
		ldr s2, [sp, #136]
		fminnm s0, s0, s2
		fmaxnm s1, s1, s2
		fcmp s0, s4
		b.ge .a64_tf_ret
		fcmp s1, #0.0
		b.le .a64_tf_ret

		ldr s0, [sp, #116]
		ldr s2, [sp, #140]
		fcmp s0, s5
		b.ge .a64_tf_ret
		fcmp s2, #0.0
		b.le .a64_tf_ret
		fsub s1, s2, s0
		mov w4, #0xB717
		movk w4, #0x38D1, lsl #16
		fmov s3, w4
		fcmp s1, s3
		b.le .a64_tf_ret

		// slope02 -> [sp + 148]
		ldr s0, [sp, #136]
		ldr s2, [sp, #112]
		fsub s0, s0, s2
		fdiv s0, s0, s1
		str s0, [sp, #148]

		// py0, py1, py2 -> [sp + 152, 156, 160]
		fmov s6, #0.5
		ldr s0, [sp, #116]
		fsub s0, s0, s6
		fcmp s0, #0.0
		b.le .a64_p0z
		fcmp s0, s5
		b.ge .a64_p0m
		fcvtzs w4, s0
		scvtf s1, w4
		fcmp s1, s0
		b.ge .a64_p0d
		add w4, w4, #1
		b .a64_p0d
	.a64_p0z: mov w4, #0
	b .a64_p0d
	.a64_p0m: mov w4, w3
	.a64_p0d: str w4, [sp, #152]

	ldr s0, [sp, #128]
	fsub s0, s0, s6
	fcmp s0, #0.0
	b.le .a64_p1z
	fcmp s0, s5
	b.ge .a64_p1m
	fcvtzs w5, s0
	scvtf s1, w5
	fcmp s1, s0
	b.ge .a64_p1d
	add w5, w5, #1
	b .a64_p1d
	.a64_p1z: mov w5, #0
	b .a64_p1d
	.a64_p1m: mov w5, w3
	.a64_p1d: str w5, [sp, #156]

	ldr s0, [sp, #140]
	fsub s0, s0, s6
	fcmp s0, #0.0
	b.le .a64_p2z
	fcmp s0, s5
	b.ge .a64_p2m
	fcvtzs w6, s0
	scvtf s1, w6
	fcmp s1, s0
	b.ge .a64_p2d
	add w6, w6, #1
	b .a64_p2d
	.a64_p2z: mov w6, #0
	b .a64_p2d
	.a64_p2m: mov w6, w3
	.a64_p2d: str w6, [sp, #160]

	cmp w4, w6
	b.ge .a64_tf_ret

	// Fill HalfScanArgs at [sp + 16]
	ldr x2, [x1, #8]
	str x2, [sp, #16]
	ldr x2, [x1, #0]
	str x2, [sp, #24]
	ldr x2, [x1, #16]
	str x2, [sp, #32]
	ldr w2, [x1, #32]
	lsl x2, x2, #2
	str x2, [sp, #40]
	ldr w2, [x19, #16]
	str w2, [sp, #60]
	ldr w2, [x19, #20]
	str w2, [sp, #64]
	ldr w2, [sp, #112]
	str w2, [sp, #96]

	// Top half
	ldr w4, [sp, #152]
	ldr w5, [sp, #156]
	cmp w4, w5
	b.ge .a64_tf_bot
	ldr s0, [sp, #128]
	ldr s1, [sp, #116]
	fsub s0, s0, s1
	mov w2, #0xB717
	movk w2, #0x38D1, lsl #16
	fmov s2, w2
	fcmp s0, s2
	b.le .a64_tf_bot
	ldr s1, [sp, #124]
	ldr s2, [sp, #112]
	fsub s1, s1, s2
	fdiv s1, s1, s0
	ldr s2, [sp, #148]
	fcmp s1, s2
	b.lt .a64_tsw
	str s2, [sp, #76]
	str s1, [sp, #80]
	b .a64_tgo
	.a64_tsw:
		str s1, [sp, #76]
		str s2, [sp, #80]
	.a64_tgo:
		str w4, [sp, #48]
		str w5, [sp, #52]
		scvtf s0, w4
		fmov s6, #0.5
		fadd s0, s0, s6
		ldr s1, [sp, #116]
		fsub s0, s0, s1
		ldr s3, [sp, #112]
		ldr s1, [sp, #76]
		fmadd s1, s1, s0, s3
		str s1, [sp, #68]
		ldr s1, [sp, #80]
		fmadd s1, s1, s0, s3
		str s1, [sp, #72]
		ldr s1, [sp, #88]
		ldr s3, [sp, #120]
		fmadd s1, s1, s0, s3
		str s1, [sp, #84]
		add x0, sp, #16
		bl raster_scan_half

	.a64_tf_bot:
		ldr w4, [sp, #156]
		ldr w5, [sp, #160]
		cmp w4, w5
		b.ge .a64_tf_ret
		ldr s0, [sp, #140]
		ldr s1, [sp, #128]
		fsub s0, s0, s1
		mov w2, #0xB717
		movk w2, #0x38D1, lsl #16
		fmov s2, w2
		fcmp s0, s2
		b.le .a64_tf_ret
		ldr s1, [sp, #136]
		ldr s2, [sp, #124]
		fsub s1, s1, s2
		fdiv s1, s1, s0
		ldr s2, [sp, #148]
		scvtf s3, w4
		fmov s6, #0.5
		fadd s3, s3, s6
		ldr s0, [sp, #116]
		fsub s0, s3, s0
		ldr s4, [sp, #112]
		fmadd s4, s0, s2, s4
		ldr s5, [sp, #88]
		ldr s7, [sp, #120]
		fmadd s5, s0, s5, s7
		str s5, [sp, #84]
		ldr s5, [sp, #128]
		fsub s5, s3, s5
		ldr s7, [sp, #124]
		fmadd s5, s5, s1, s7
		ldr s0, [sp, #128]
		ldr s7, [sp, #116]
		fsub s0, s0, s7
		ldr s7, [sp, #112]
		fmadd s0, s0, s2, s7
		ldr s7, [sp, #124]
		fcmp s7, s0
		b.lt .a64_bsw
		str s4, [sp, #68]
		str s5, [sp, #72]
		str s2, [sp, #76]
		str s1, [sp, #80]
		b .a64_bgo
	.a64_bsw:
		str s5, [sp, #68]
		str s4, [sp, #72]
		str s1, [sp, #76]
		str s2, [sp, #80]
	.a64_bgo:
		str w4, [sp, #48]
		str w5, [sp, #52]
		add x0, sp, #16
		bl raster_scan_half

	.a64_tf_ret:
		ldp x19, x30, [sp], #176
		ret
	end

end
