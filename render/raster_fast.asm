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
	stack_max 128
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
	stack_max 384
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

// ModelFacesArgs (112 bytes, C layout):
//   +0   rt:         *RenderTarget3D
//   +8   csx:        *const f32
//   +16  csy:        *const f32
//   +24  csz:        *const f32
//   +32  ccode:      *const u8
//   +40  fa:         *const u16
//   +48  fb:         *const u16
//   +56  fc_idx:     *const u16
//   +64  face_rgb:   *const u32
//   +72  face_ndotl: *const u32
//   +80  vc:         u32
//   +84  face_count: u32
//   +88  pick_id:    u32
//   +92  two_sided:  u32
//   +96  rot_shift:  u32
//   +100 fog_q8:     u32
//   +104 fog_rgba:   u32
//   +108 _pad:       u32
//
// hydro: function raster_model_faces_fast(args: *const u8): u32
contract raster_model_faces_fast
	inputs    abi.arg0
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_max 640
	stack_net 0
end

region text

align 16
raster_scan_half:
	if_arch x86
		if_abi win64
			frame save rbx, rbp, rsi, r12, r13, r14, locals(tmp: u8[48]), align 16
				mov rbx, rcx

				mov r12d, dword [rbx + 32]
				mov r13d, dword [rbx + 36]
				cmp r12d, r13d
				jge .hs_w_ret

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

			.hs_w_row:
				// Branchless ix0 = clamp_ceil(xl_f - 0.5, 0, iw) -> eax
				movaps xmm3, xmm0
				subss xmm3, xmm5
				pxor xmm4, xmm4
				maxss xmm3, xmm4
				minss xmm3, dword [rbx + 84]
				cvttss2si eax, xmm3
				cvtsi2ss xmm4, eax
				ucomiss xmm4, xmm3
				adc eax, 0

				// Branchless ix1 = clamp_ceil(xr_f - 0.5, 0, iw) -> edx
				movaps xmm3, xmm1
				subss xmm3, xmm5
				pxor xmm4, xmm4
				maxss xmm3, xmm4
				minss xmm3, dword [rbx + 84]
				cvttss2si edx, xmm3
				cvtsi2ss xmm4, edx
				ucomiss xmm4, xmm3
				adc edx, 0

				sub edx, eax
				jle .hs_w_next_row

				// z = z_row + ((ix0 + 0.5) - sx0) * dz_dx -> xmm3; dz_dx -> xmm4
				cvtsi2ss xmm3, eax
				addss xmm3, xmm5
				subss xmm3, dword [rbx + 80]
				movss xmm4, dword [rbx + 76]
				mulss xmm3, xmm4
				addss xmm3, xmm2

				mov r11d, edx
				shl rax, 2
				lea r8, [rbp + rax]
				lea r9, [rsi + rax]
				lea r10, [r12 + rax]
				mov eax, dword [rbx + 44]
				mov ecx, dword [rbx + 48]
				test ecx, ecx
				jz .hs_w_nopick

			.hs_w_pick:
				ucomiss xmm3, dword [r8]
				jae .hs_w_skip_pick
				movss dword [r8], xmm3
				mov dword [r9], eax
				mov dword [r10], ecx
			.hs_w_skip_pick:
				addss xmm3, xmm4
				add r8, 4
				add r9, 4
				add r10, 4
				sub r11d, 1
				jnz .hs_w_pick
				jmp .hs_w_next_row

			.hs_w_nopick:
				ucomiss xmm3, dword [r8]
				jae .hs_w_skip_nopick
				movss dword [r8], xmm3
				mov dword [r9], eax
			.hs_w_skip_nopick:
				addss xmm3, xmm4
				add r8, 4
				add r9, 4
				sub r11d, 1
				jnz .hs_w_nopick

			.hs_w_next_row:
				addss xmm0, dword [rbx + 60]
				addss xmm1, dword [rbx + 64]
				addss xmm2, dword [rbx + 72]
				add rbp, r14
				add rsi, r14
				add r12, r14
				sub r13d, 1
				jnz .hs_w_row

			.hs_w_ret:
			end
			ret
		else
			push rbx
			push rbp
			push rsi
			push r12
			push r13
			push r14
			mov rbx, rdi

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

			// Hoist loop-invariant vectors into SysV volatile xmm5..xmm15
			// xmm0 = [xl_f, xr_f, 0, 0], xmm10 = [dxl, dxr, 0, 0]
			movss xmm0, dword [rbx + 52]
			movss xmm1, dword [rbx + 56]
			unpcklps xmm0, xmm1
			movss xmm10, dword [rbx + 60]
			movss xmm11, dword [rbx + 64]
			unpcklps xmm10, xmm11
			movss xmm2, dword [rbx + 68]
			mov ecx, 0x3F000000
			movd xmm5, ecx
			pshufd xmm5, xmm5, 0
			movss xmm6, dword [rbx + 84]
			pshufd xmm6, xmm6, 0
			pxor xmm7, xmm7
			movss xmm8, dword [rbx + 76]
			movss xmm12, dword [rbx + 72]
			movss xmm11, dword [rbx + 80]

		.hs_row:
			// Branchless 2-wide SSE2 [ix0, ix1] = clamp_ceil([xl_f, xr_f] - 0.5, 0, iw)
			movaps xmm3, xmm0
			subps xmm3, xmm5
			maxps xmm3, xmm7
			minps xmm3, xmm6
			cvttps2dq xmm4, xmm3
			cvtdq2ps xmm1, xmm4
			cmpps xmm1, xmm3, 1
			psubd xmm4, xmm1
			movd eax, xmm4
			pshufd xmm1, xmm4, 1
			movd edx, xmm1

			sub edx, eax
			jle .hs_next_row

			// z = z_row + ((ix0 + 0.5) - sx0) * dz_dx -> xmm3
			cvtdq2ps xmm3, xmm4
			addss xmm3, xmm5
			subss xmm3, xmm11
			mulss xmm3, xmm8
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
			jz .hs_nopick_entry

			// 4-wide SSE2 SIMD path when span >= 4 pixels (with pick)
			cmp r11d, 4
			jb .hs_pick
			movaps xmm9, xmm3
			addss xmm3, xmm8
			unpcklps xmm9, xmm3
			addss xmm3, xmm8
			movaps xmm4, xmm3
			addss xmm3, xmm8
			unpcklps xmm4, xmm3
			movlhps xmm9, xmm4
			movaps xmm13, xmm8
			addss xmm13, xmm13
			addss xmm13, xmm13
			pshufd xmm13, xmm13, 0
			movd xmm14, eax
			pshufd xmm14, xmm14, 0
			movd xmm15, ecx
			pshufd xmm15, xmm15, 0

		.hs_pick4:
			movups xmm4, oword [r8]
			movaps xmm3, xmm9
			cmpps xmm3, xmm4, 1
			movmskps edx, xmm3
			test edx, edx
			jz .hs_pick4_next
			minps xmm4, xmm9
			movups oword [r8], xmm4
			movdqu xmm1, oword [r9]
			movaps xmm4, xmm14
			xorps xmm4, xmm1
			andps xmm4, xmm3
			xorps xmm4, xmm1
			movdqu oword [r9], xmm4
			movdqu xmm1, oword [r10]
			movaps xmm4, xmm15
			xorps xmm4, xmm1
			andps xmm4, xmm3
			xorps xmm4, xmm1
			movdqu oword [r10], xmm4
		.hs_pick4_next:
			addps xmm9, xmm13
			add r8, 16
			add r9, 16
			add r10, 16
			sub r11d, 4
			cmp r11d, 4
			jae .hs_pick4

			test r11d, r11d
			jz .hs_next_row
			movaps xmm3, xmm9

		.hs_pick:
			ucomiss xmm3, dword [r8]
			jae .hs_skip_pick
			movss dword [r8], xmm3
			mov dword [r9], eax
			mov dword [r10], ecx
		.hs_skip_pick:
			addss xmm3, xmm8
			add r8, 4
			add r9, 4
			add r10, 4
			sub r11d, 1
			jnz .hs_pick
			jmp .hs_next_row

		.hs_nopick_entry:
			cmp r11d, 4
			jb .hs_nopick
			movaps xmm9, xmm3
			addss xmm3, xmm8
			unpcklps xmm9, xmm3
			addss xmm3, xmm8
			movaps xmm4, xmm3
			addss xmm3, xmm8
			unpcklps xmm4, xmm3
			movlhps xmm9, xmm4
			movaps xmm13, xmm8
			addss xmm13, xmm13
			addss xmm13, xmm13
			pshufd xmm13, xmm13, 0
			movd xmm14, eax
			pshufd xmm14, xmm14, 0

		.hs_nopick4:
			movups xmm4, oword [r8]
			movaps xmm3, xmm9
			cmpps xmm3, xmm4, 1
			movmskps edx, xmm3
			test edx, edx
			jz .hs_nopick4_next
			minps xmm4, xmm9
			movups oword [r8], xmm4
			movdqu xmm1, oword [r9]
			movaps xmm4, xmm14
			xorps xmm4, xmm1
			andps xmm4, xmm3
			xorps xmm4, xmm1
			movdqu oword [r9], xmm4
		.hs_nopick4_next:
			addps xmm9, xmm13
			add r8, 16
			add r9, 16
			sub r11d, 4
			cmp r11d, 4
			jae .hs_nopick4

			test r11d, r11d
			jz .hs_next_row
			movaps xmm3, xmm9

		.hs_nopick:
			ucomiss xmm3, dword [r8]
			jae .hs_skip_nopick
			movss dword [r8], xmm3
			mov dword [r9], eax
		.hs_skip_nopick:
			addss xmm3, xmm8
			add r8, 4
			add r9, 4
			sub r11d, 1
			jnz .hs_nopick

		.hs_next_row:
			addps xmm0, xmm10
			addss xmm2, xmm12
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
		end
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

		if_abi win64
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
		else
			// Hoist all 4 MVP columns & constants into SysV volatile xmm6..xmm15
			movups xmm6, oword [rbp + 0]
			movups xmm7, oword [rbp + 16]
			movups xmm8, oword [rbp + 32]
			movups xmm9, oword [rbp + 48]
			mov ecx, 0x38D1B717
			movd xmm10, ecx
			mov ecx, 0x58635FA9
			movd xmm11, ecx
			pxor xmm12, xmm12
			mov ecx, 0x3F800000
			movd xmm13, ecx
			movss xmm14, dword [rbx + 68]
			movss xmm15, dword [rbx + 72]
			mov ecx, 0x80000000
			movd xmm5, ecx

		.xfs_lp:
			movsx ecx, word [r8]
			cvtsi2ss xmm0, ecx
			pshufd xmm0, xmm0, 0
			mulps xmm0, xmm6

			movsx ecx, word [r9]
			cvtsi2ss xmm1, ecx
			pshufd xmm1, xmm1, 0
			mulps xmm1, xmm7
			addps xmm0, xmm1

			movsx ecx, word [r10]
			cvtsi2ss xmm1, ecx
			pshufd xmm1, xmm1, 0
			mulps xmm1, xmm8
			addps xmm0, xmm1
			addps xmm0, xmm9

			pshufd xmm2, xmm0, 0xAA
			pshufd xmm3, xmm0, 0xFF

			ucomiss xmm3, xmm10
			jbe .xfs_behind
			ucomiss xmm11, xmm3
			jb .xfs_behind
			ucomiss xmm2, xmm12
			jb .xfs_behind

			xor edx, edx
			pshufd xmm1, xmm0, 0x55
			movaps xmm4, xmm3
			xorps xmm4, xmm5

			ucomiss xmm4, xmm0
			jbe .xfs_c1
			or edx, 1
		.xfs_c1:
			ucomiss xmm0, xmm3
			jbe .xfs_c2
			or edx, 2
		.xfs_c2:
			ucomiss xmm4, xmm1
			jbe .xfs_c3
			or edx, 4
		.xfs_c3:
			ucomiss xmm1, xmm3
			jbe .xfs_c4
			or edx, 8
		.xfs_c4:
			movaps xmm4, xmm13
			divss xmm4, xmm3

			mulss xmm0, xmm4
			mulss xmm0, xmm14
			addss xmm0, xmm14
			movss dword [r12], xmm0

			mulss xmm1, xmm4
			mulss xmm1, xmm15
			movaps xmm0, xmm15
			subss xmm0, xmm1
			movss dword [r13], xmm0

			mulss xmm2, xmm4
			movss dword [r14], xmm2
			mov byte [rsi], dl
			and eax, edx
			jmp .xfs_next

		.xfs_behind:
			mov dword [r12], 0
			mov dword [r13], 0
			mov dword [r14], 0
			mov byte [rsi], 16
			and eax, 16

		.xfs_next:
			add r8, 2
			add r9, 2
			add r10, 2
			add r12, 4
			add r13, 4
			add r14, 4
			add rsi, 1
			sub r11d, 1
			jnz .xfs_lp
		end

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
		if_abi win64
			frame save rbx, locals(buf: u8[160]), align 16
				mov rbx, rcx

				// Copy s9[0..8] as 32-bit dwords to avoid 16B-store/4B-load forwarding stalls
				mov r8, qword [rbx + 8]
				mov eax, dword [r8 + 0]
				mov edx, dword [r8 + 4]
				mov ecx, dword [r8 + 8]
				mov dword [rsp + frame.buf + 96], eax
				mov dword [rsp + frame.buf + 100], edx
				mov dword [rsp + frame.buf + 104], ecx
				mov eax, dword [r8 + 12]
				mov edx, dword [r8 + 16]
				mov ecx, dword [r8 + 20]
				mov dword [rsp + frame.buf + 108], eax
				mov dword [rsp + frame.buf + 112], edx
				mov dword [rsp + frame.buf + 116], ecx
				mov eax, dword [r8 + 24]
				mov edx, dword [r8 + 28]
				mov ecx, dword [r8 + 32]
				mov dword [rsp + frame.buf + 120], eax
				mov dword [rsp + frame.buf + 124], edx
				mov dword [rsp + frame.buf + 128], ecx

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

				// Branchless 3-vertex sort by ascending Y using SSE2 packed vectors
				// v0 = [sx0, sy0, sz0, ?] -> xmm0, v1 -> xmm1, v2 -> xmm2
				movups xmm0, oword [rsp + frame.buf + 96]
				movups xmm1, oword [rsp + frame.buf + 108]
				movss xmm2, dword [rsp + frame.buf + 120]
				movss xmm3, dword [rsp + frame.buf + 124]
				unpcklps xmm2, xmm3
				movss xmm3, dword [rsp + frame.buf + 128]
				movlhps xmm2, xmm3

				// CAS(v0, v1)
				movaps xmm3, xmm1
				cmpps xmm3, xmm0, 1
				pshufd xmm3, xmm3, 0x55
				movaps xmm4, xmm0
				xorps xmm4, xmm1
				andps xmm4, xmm3
				xorps xmm0, xmm4
				xorps xmm1, xmm4

				// CAS(v1, v2)
				movaps xmm3, xmm2
				cmpps xmm3, xmm1, 1
				pshufd xmm3, xmm3, 0x55
				movaps xmm4, xmm1
				xorps xmm4, xmm2
				andps xmm4, xmm3
				xorps xmm1, xmm4
				xorps xmm2, xmm4

				// CAS(v0, v1)
				movaps xmm3, xmm1
				cmpps xmm3, xmm0, 1
				pshufd xmm3, xmm3, 0x55
				movaps xmm4, xmm0
				xorps xmm4, xmm1
				andps xmm4, xmm3
				xorps xmm0, xmm4
				xorps xmm1, xmm4

				// Store sorted v0, v1, v2 back as 32-bit floats
				movss dword [rsp + frame.buf + 96], xmm0
				pshufd xmm3, xmm0, 1
				movss dword [rsp + frame.buf + 100], xmm3
				pshufd xmm3, xmm0, 2
				movss dword [rsp + frame.buf + 104], xmm3
				movss dword [rsp + frame.buf + 108], xmm1
				pshufd xmm3, xmm1, 1
				movss dword [rsp + frame.buf + 112], xmm3
				pshufd xmm3, xmm1, 2
				movss dword [rsp + frame.buf + 116], xmm3
				movss dword [rsp + frame.buf + 120], xmm2
				pshufd xmm3, xmm2, 1
				movss dword [rsp + frame.buf + 124], xmm3
				pshufd xmm3, xmm2, 2
				movss dword [rsp + frame.buf + 128], xmm3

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

				// Branchless py0, py1, py2 = clamp_ceil(sy - 0.5, 0, ih)
				mov ecx, 0x3F000000
				movd xmm4, ecx
				pxor xmm3, xmm3
				// py0
				movss xmm0, dword [rsp + frame.buf + 100]
				subss xmm0, xmm4
				maxss xmm0, xmm3
				minss xmm0, xmm5
				cvttss2si eax, xmm0
				cvtsi2ss xmm1, eax
				ucomiss xmm1, xmm0
				adc eax, 0
				mov dword [rsp + frame.buf + 136], eax

				// py1
				movss xmm0, dword [rsp + frame.buf + 112]
				subss xmm0, xmm4
				maxss xmm0, xmm3
				minss xmm0, xmm5
				cvttss2si eax, xmm0
				cvtsi2ss xmm1, eax
				ucomiss xmm1, xmm0
				adc eax, 0
				mov dword [rsp + frame.buf + 140], eax

				// py2
				movss xmm0, dword [rsp + frame.buf + 124]
				subss xmm0, xmm4
				maxss xmm0, xmm3
				minss xmm0, xmm5
				cvttss2si eax, xmm0
				cvtsi2ss xmm1, eax
				ucomiss xmm1, xmm0
				adc eax, 0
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

				// slope01 = (sx1 - sx0) / dy01 -> xmm1; slope02 -> xmm2; branchless min/max
				movss xmm1, dword [rsp + frame.buf + 108]
				subss xmm1, dword [rsp + frame.buf + 96]
				divss xmm1, xmm0
				movss xmm2, dword [rsp + frame.buf + 132]
				movaps xmm3, xmm1
				minss xmm3, xmm2
				maxss xmm1, xmm2
				movss dword [rsp + frame.buf + 60], xmm3
				movss dword [rsp + frame.buf + 64], xmm1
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

				lea rcx, [rsp + frame.buf]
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

				lea rcx, [rsp + frame.buf]
				call raster_scan_half

			.tf_ret:
			end
			ret
		else
			// Fused SysV x64 triangle setup + inline scanline rasterizer (zero HalfScanArgs, zero raster_scan_half calls!)
			frame save rbx, rbp, r12, r13, r14, locals(buf: u8[64]), align 16
				mov r8, qword [rdi + 8]
				// Load v0=[sx0,sy0,sz0,0]->xmm0, v1->xmm1, v2->xmm2 (32-bit loads: zero forwarding stalls)
				movss xmm0, dword [r8 + 0]
				movss xmm3, dword [r8 + 4]
				unpcklps xmm0, xmm3
				movss xmm3, dword [r8 + 8]
				movlhps xmm0, xmm3

				movss xmm1, dword [r8 + 12]
				movss xmm3, dword [r8 + 16]
				unpcklps xmm1, xmm3
				movss xmm3, dword [r8 + 20]
				movlhps xmm1, xmm3

				movss xmm2, dword [r8 + 24]
				movss xmm3, dword [r8 + 28]
				unpcklps xmm2, xmm3
				movss xmm3, dword [r8 + 32]
				movlhps xmm2, xmm3

				// area = (sx1 - sx0)*(sy2 - sy0) - (sx2 - sx0)*(sy1 - sy0) -> xmm5
				movaps xmm3, xmm1
				subps xmm3, xmm0
				movaps xmm4, xmm2
				subps xmm4, xmm0
				pshufd xmm5, xmm4, 1
				mulss xmm5, xmm3
				pshufd xmm6, xmm3, 1
				mulss xmm6, xmm4
				subss xmm5, xmm6

				// if two_sided != 0 and area > 0.0 -> swap v1, v2 and negate area
				mov eax, dword [rdi + 24]
				test eax, eax
				jz .tfs_area_chk
				pxor xmm7, xmm7
				ucomiss xmm5, xmm7
				jbe .tfs_area_chk
				movaps xmm6, xmm1
				movaps xmm1, xmm2
				movaps xmm2, xmm6
				mov ecx, 0x80000000
				movd xmm6, ecx
				xorps xmm5, xmm6

			.tfs_area_chk:
				// neg_area = -area; require 0.0001 <= neg_area <= 1.0e15
				mov ecx, 0x80000000
				movd xmm6, ecx
				movaps xmm4, xmm5
				xorps xmm4, xmm6
				mov ecx, 0x38D1B717
				movd xmm3, ecx
				ucomiss xmm4, xmm3
				jb .tfs_ret
				mov ecx, 0x58635FA9
				movd xmm3, ecx
				ucomiss xmm3, xmm4
				jb .tfs_ret

				// Packed min/max across all 3 vertices: xmm6=[min_x,min_y,min_z], xmm7=[max_x,max_y,max_z]
				movaps xmm6, xmm0
				minps xmm6, xmm1
				minps xmm6, xmm2
				movaps xmm7, xmm0
				maxps xmm7, xmm1
				maxps xmm7, xmm2

				// Check all sz in [0.0, 1.0e15] using min_z & max_z
				pxor xmm4, xmm4
				pshufd xmm8, xmm6, 2
				ucomiss xmm8, xmm4
				jb .tfs_ret
				pshufd xmm8, xmm7, 2
				ucomiss xmm3, xmm8
				jb .tfs_ret

				// Off-screen X/Y & dy02 cull BEFORE 1/area division and dz_dx/dz_dy!
				mov r9, qword [rdi + 0]
				mov eax, dword [r9 + 24]
				mov edx, dword [r9 + 28]
				cvtsi2ss xmm9, eax
				cvtsi2ss xmm10, edx
				// min_x >= wf or max_x <= 0.0
				ucomiss xmm6, xmm9
				jae .tfs_ret
				ucomiss xmm7, xmm4
				jbe .tfs_ret
				// min_y >= hf or max_y <= 0.0 or (max_y - min_y) <= 0.0001
				pshufd xmm8, xmm6, 1
				pshufd xmm11, xmm7, 1
				ucomiss xmm8, xmm10
				jae .tfs_ret
				ucomiss xmm11, xmm4
				jbe .tfs_ret
				subss xmm11, xmm8
				mov ecx, 0x38D1B717
				movd xmm3, ecx
				ucomiss xmm11, xmm3
				jbe .tfs_ret

				// Compute 2-wide [dz_dy, dz_dx] in parallel using unsorted v0, v1, v2!
				// inv_area = 1.0 / area -> xmm4
				mov ecx, 0x3F800000
				movd xmm4, ecx
				divss xmm4, xmm5
				// (v1 - v2) * sz0 + (v2 - v0) * sz1 + (v0 - v1) * sz2
				movaps xmm3, xmm1
				subps xmm3, xmm2
				pshufd xmm5, xmm0, 0xAA
				mulps xmm3, xmm5
				movaps xmm6, xmm2
				subps xmm6, xmm0
				pshufd xmm5, xmm1, 0xAA
				mulps xmm6, xmm5
				addps xmm3, xmm6
				movaps xmm6, xmm0
				subps xmm6, xmm1
				pshufd xmm5, xmm2, 0xAA
				mulps xmm6, xmm5
				addps xmm3, xmm6
				// lane 0 *= -inv_area -> dz_dy (xmm12); lane 1 *= +inv_area -> dz_dx (xmm8)
				pshufd xmm8, xmm3, 1
				mulss xmm8, xmm4
				mov ecx, 0x80000000
				movd xmm5, ecx
				xorps xmm4, xmm5
				movaps xmm12, xmm3
				mulss xmm12, xmm4

				// Branchless 3-vertex sort by ascending Y: xmm0 (v0) <= xmm1 (v1) <= xmm2 (v2)
				movaps xmm3, xmm1
				cmpps xmm3, xmm0, 1
				pshufd xmm3, xmm3, 0x55
				movaps xmm4, xmm0
				xorps xmm4, xmm1
				andps xmm4, xmm3
				xorps xmm0, xmm4
				xorps xmm1, xmm4

				movaps xmm3, xmm2
				cmpps xmm3, xmm1, 1
				pshufd xmm3, xmm3, 0x55
				movaps xmm4, xmm1
				xorps xmm4, xmm2
				andps xmm4, xmm3
				xorps xmm1, xmm4
				xorps xmm2, xmm4

				movaps xmm3, xmm1
				cmpps xmm3, xmm0, 1
				pshufd xmm3, xmm3, 0x55
				movaps xmm4, xmm0
				xorps xmm4, xmm1
				andps xmm4, xmm3
				xorps xmm0, xmm4
				xorps xmm1, xmm4

				// Branchless 4-wide [py0, py1, py2] = clamp_ceil([sy0, sy1, sy2] - 0.5, 0, hf)
				mov ecx, 0x3F000000
				movd xmm5, ecx
				pshufd xmm5, xmm5, 0
				pxor xmm7, xmm7
				pshufd xmm3, xmm0, 1
				pshufd xmm4, xmm1, 1
				unpcklps xmm3, xmm4
				pshufd xmm4, xmm2, 1
				movlhps xmm3, xmm4
				subps xmm3, xmm5
				maxps xmm3, xmm7
				pshufd xmm4, xmm10, 0
				minps xmm3, xmm4
				cvttps2dq xmm4, xmm3
				cvtdq2ps xmm6, xmm4
				cmpps xmm6, xmm3, 1
				psubd xmm4, xmm6
				movd eax, xmm4
				pshufd xmm6, xmm4, 1
				movd edx, xmm6
				pshufd xmm6, xmm4, 2
				movd ecx, xmm6
				cmp eax, ecx
				jge .tfs_ret

				// Save sorted v0, v1, v2, py0/py1/py2, slope02, pick_id
				movaps oword [rsp + frame.buf + 0], xmm0
				movaps oword [rsp + frame.buf + 16], xmm1
				movaps oword [rsp + frame.buf + 32], xmm2
				// slope02 = (sx2 - sx0) / (sy2 - sy0)
				movaps xmm3, xmm2
				subps xmm3, xmm0
				pshufd xmm4, xmm3, 1
				divss xmm3, xmm4
				movss dword [rsp + frame.buf + 48], xmm3
				mov dword [rsp + frame.buf + 52], edx
				mov dword [rsp + frame.buf + 56], ecx
				mov ebx, dword [rdi + 16]
				mov r10d, dword [rdi + 20]
				mov dword [rsp + frame.buf + 60], r10d

				// Broadcast constant wf -> xmm6, dz4 -> xmm13, col4 -> xmm14, pick4 -> xmm15
				pshufd xmm6, xmm9, 0
				movaps xmm11, xmm0
				movaps xmm13, xmm8
				addss xmm13, xmm13
				addss xmm13, xmm13
				pshufd xmm13, xmm13, 0
				movd xmm14, ebx
				pshufd xmm14, xmm14, 0
				movd xmm15, r10d
				pshufd xmm15, xmm15, 0

				// Compute initial row pointers ONCE at py0 * stride_b
				mov r14d, dword [r9 + 32]
				shl r14, 2
				movsxd r10, eax
				imul r10, r14
				mov rbp, qword [r9 + 8]
				add rbp, r10
				mov rsi, qword [r9 + 0]
				add rsi, r10
				mov r12, qword [r9 + 16]
				add r12, r10

				// Top half: py0 (eax) < py1 (edx) and (sy1 - sy0) > 0.0001
				sub edx, eax
				jle .tfs_bot
				pshufd xmm3, xmm1, 1
				pshufd xmm4, xmm0, 1
				subss xmm3, xmm4
				mov ecx, 0x38D1B717
				movd xmm10, ecx
				ucomiss xmm3, xmm10
				jbe .tfs_skip_top

				// slope01 = (sx1 - sx0) / dy01 -> xmm10; slope02 -> xmm4
				movaps xmm10, xmm1
				subss xmm10, xmm0
				divss xmm10, xmm3
				movss xmm4, dword [rsp + frame.buf + 48]
				// Branchless [dxl, dxr] = [min(slope01, slope02), max(slope01, slope02)] -> xmm10
				movaps xmm3, xmm10
				minss xmm3, xmm4
				maxss xmm10, xmm4
				unpcklps xmm3, xmm10
				movaps xmm10, xmm3

				// fy0 = (py0 + 0.5) - sy0 -> xmm3
				cvtsi2ss xmm3, eax
				addss xmm3, xmm5
				pshufd xmm4, xmm0, 1
				subss xmm3, xmm4
				// [xl_f, xr_f] = [sx0, sx0] + [fy0, fy0] * [dxl, dxr] -> xmm0
				unpcklps xmm0, xmm0
				movaps xmm4, xmm3
				unpcklps xmm4, xmm4
				mulps xmm4, xmm10
				addps xmm0, xmm4
				// z_row = sz0 + fy0 * dz_dy -> xmm2
				movss xmm2, dword [rsp + frame.buf + 8]
				mulss xmm3, xmm12
				addss xmm2, xmm3

				mov r13d, edx
				xor edi, edi
				jmp .tfs_row

			.tfs_skip_top:
				// Advance row pointers by (py1 - py0) * stride_b when top half has dy01 <= 0.0001
				movsxd r10, edx
				imul r10, r14
				add rbp, r10
				add rsi, r10
				add r12, r10

			.tfs_bot:
				// Bottom half: py1 < py2 and (sy2 - sy1) > 0.0001
				mov eax, dword [rsp + frame.buf + 52]
				mov edx, dword [rsp + frame.buf + 56]
				sub edx, eax
				jle .tfs_ret
				movaps xmm0, oword [rsp + frame.buf + 0]
				movaps xmm1, oword [rsp + frame.buf + 16]
				movaps xmm2, oword [rsp + frame.buf + 32]
				pshufd xmm3, xmm2, 1
				pshufd xmm4, xmm1, 1
				subss xmm3, xmm4
				mov ecx, 0x38D1B717
				movd xmm10, ecx
				ucomiss xmm3, xmm10
				jbe .tfs_ret

				// slope12 = (sx2 - sx1) / dy12 -> xmm9; slope02 -> xmm4
				movaps xmm9, xmm2
				subss xmm9, xmm1
				divss xmm9, xmm3
				movss xmm4, dword [rsp + frame.buf + 48]

				// fy1 = py1 + 0.5 -> xmm3
				cvtsi2ss xmm3, eax
				addss xmm3, xmm5
				// dy_l = fy1 - sy0 -> xmm10
				movaps xmm10, xmm3
				subss xmm10, dword [rsp + frame.buf + 4]
				// z_row = sz0 + dy_l * dz_dy -> xmm2
				movaps xmm2, xmm10
				mulss xmm2, xmm12
				addss xmm2, dword [rsp + frame.buf + 8]
				// x_long = sx0 + dy_l * slope02 -> xmm10
				mulss xmm10, xmm4
				addss xmm10, xmm0
				// x_short = sx1 + (fy1 - sy1) * slope12 -> xmm3
				subss xmm3, dword [rsp + frame.buf + 20]
				mulss xmm3, xmm9
				addss xmm3, xmm1

				// if sx1 < sx0 + (sy1 - sy0) * slope02 -> swap (x_long, x_short) & (slope02, slope12)
				movss xmm0, dword [rsp + frame.buf + 20]
				subss xmm0, dword [rsp + frame.buf + 4]
				mulss xmm0, xmm4
				addss xmm0, dword [rsp + frame.buf + 0]
				ucomiss xmm1, xmm0
				jb .tfs_bot_swap
				movaps xmm0, xmm10
				unpcklps xmm0, xmm3
				movaps xmm10, xmm4
				unpcklps xmm10, xmm9
				jmp .tfs_bot_go
			.tfs_bot_swap:
				movaps xmm0, xmm3
				unpcklps xmm0, xmm10
				movaps xmm10, xmm9
				unpcklps xmm10, xmm4
			.tfs_bot_go:
				mov r13d, edx
				mov edi, 1

			.tfs_row:
				// Branchless 2-wide SSE2 [ix0, ix1] = clamp_ceil([xl_f, xr_f] - 0.5, 0, iw)
				movaps xmm3, xmm0
				subps xmm3, xmm5
				maxps xmm3, xmm7
				minps xmm3, xmm6
				cvttps2dq xmm4, xmm3
				cvtdq2ps xmm1, xmm4
				cmpps xmm1, xmm3, 1
				psubd xmm4, xmm1
				movd eax, xmm4
				pshufd xmm1, xmm4, 1
				movd edx, xmm1

				sub edx, eax
				jle .tfs_next_row

				// z = z_row + ((ix0 + 0.5) - sx0) * dz_dx -> xmm3
				cvtdq2ps xmm3, xmm4
				addss xmm3, xmm5
				subss xmm3, xmm11
				mulss xmm3, xmm8
				addss xmm3, xmm2

				mov r11d, edx
				shl rax, 2
				lea r8, [rbp + rax]
				lea r9, [rsi + rax]
				lea r10, [r12 + rax]
				mov ecx, dword [rsp + frame.buf + 60]
				test ecx, ecx
				jz .tfs_nopick_entry

				cmp r11d, 4
				jb .tfs_pick
				movaps xmm9, xmm3
				addss xmm3, xmm8
				unpcklps xmm9, xmm3
				addss xmm3, xmm8
				movaps xmm4, xmm3
				addss xmm3, xmm8
				unpcklps xmm4, xmm3
				movlhps xmm9, xmm4

			.tfs_pick4:
				movups xmm4, oword [r8]
				movaps xmm3, xmm9
				cmpps xmm3, xmm4, 1
				movmskps edx, xmm3
				test edx, edx
				jz .tfs_pick4_next
				cmp edx, 15
				jne .tfs_pick4_part
				movups oword [r8], xmm9
				movdqu oword [r9], xmm14
				movdqu oword [r10], xmm15
				jmp .tfs_pick4_next
			.tfs_pick4_part:
				minps xmm4, xmm9
				movups oword [r8], xmm4
				movdqu xmm1, oword [r9]
				movaps xmm4, xmm14
				xorps xmm4, xmm1
				andps xmm4, xmm3
				xorps xmm4, xmm1
				movdqu oword [r9], xmm4
				movdqu xmm1, oword [r10]
				movaps xmm4, xmm15
				xorps xmm4, xmm1
				andps xmm4, xmm3
				xorps xmm4, xmm1
				movdqu oword [r10], xmm4
			.tfs_pick4_next:
				addps xmm9, xmm13
				add r8, 16
				add r9, 16
				add r10, 16
				sub r11d, 4
				cmp r11d, 4
				jae .tfs_pick4

				test r11d, r11d
				jz .tfs_next_row
				movaps xmm3, xmm9

			.tfs_pick:
				ucomiss xmm3, dword [r8]
				jae .tfs_skip_pick
				movss dword [r8], xmm3
				mov dword [r9], ebx
				mov dword [r10], ecx
			.tfs_skip_pick:
				addss xmm3, xmm8
				add r8, 4
				add r9, 4
				add r10, 4
				sub r11d, 1
				jnz .tfs_pick
				jmp .tfs_next_row

			.tfs_nopick_entry:
				cmp r11d, 4
				jb .tfs_nopick
				movaps xmm9, xmm3
				addss xmm3, xmm8
				unpcklps xmm9, xmm3
				addss xmm3, xmm8
				movaps xmm4, xmm3
				addss xmm3, xmm8
				unpcklps xmm4, xmm3
				movlhps xmm9, xmm4

			.tfs_nopick4:
				movups xmm4, oword [r8]
				movaps xmm3, xmm9
				cmpps xmm3, xmm4, 1
				movmskps edx, xmm3
				test edx, edx
				jz .tfs_nopick4_next
				cmp edx, 15
				jne .tfs_nopick4_part
				movups oword [r8], xmm9
				movdqu oword [r9], xmm14
				jmp .tfs_nopick4_next
			.tfs_nopick4_part:
				minps xmm4, xmm9
				movups oword [r8], xmm4
				movdqu xmm1, oword [r9]
				movaps xmm4, xmm14
				xorps xmm4, xmm1
				andps xmm4, xmm3
				xorps xmm4, xmm1
				movdqu oword [r9], xmm4
			.tfs_nopick4_next:
				addps xmm9, xmm13
				add r8, 16
				add r9, 16
				sub r11d, 4
				cmp r11d, 4
				jae .tfs_nopick4

				test r11d, r11d
				jz .tfs_next_row
				movaps xmm3, xmm9

			.tfs_nopick:
				ucomiss xmm3, dword [r8]
				jae .tfs_skip_nopick
				movss dword [r8], xmm3
				mov dword [r9], ebx
			.tfs_skip_nopick:
				addss xmm3, xmm8
				add r8, 4
				add r9, 4
				sub r11d, 1
				jnz .tfs_nopick

			.tfs_next_row:
				addps xmm0, xmm10
				addss xmm2, xmm12
				add rbp, r14
				add rsi, r14
				add r12, r14
				sub r13d, 1
				jnz .tfs_row

				test edi, edi
				jz .tfs_bot

			.tfs_ret:
			end
			ret
		end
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

	align 16
raster_model_faces_fast:
	if_arch x86
		frame save rbx, rbp, rsi, rdi, r12, r13, r14, locals(buf: u8[128]), align 16
			if_abi win64
				mov rbx, rcx
			else
				mov rbx, rdi
			end

			mov dword [rsp + frame.buf + 72], 0
			mov r13d, dword [rbx + 84]
			test r13d, r13d
			jz .mf_done

			// Populate constant TriFastArgs fields at [rsp + frame.buf + 0..31]
			mov rax, qword [rbx + 0]
			mov qword [rsp + frame.buf + 0], rax
			lea rax, [rsp + frame.buf + 32]
			mov qword [rsp + frame.buf + 8], rax
			mov eax, dword [rbx + 88]
			mov dword [rsp + frame.buf + 20], eax
			mov eax, dword [rbx + 92]
			mov dword [rsp + frame.buf + 24], eax
			mov dword [rsp + frame.buf + 28], 0

			// Precompute fog lerp constants once per model
			mov eax, dword [rbx + 100]
			cmp eax, 256
			jbe .mf_fog_ok
			mov eax, 256
		.mf_fog_ok:
			mov dword [rsp + frame.buf + 92], eax
			test eax, eax
			jz .mf_fog_done
			mov ecx, 256
			sub ecx, eax
			mov dword [rsp + frame.buf + 76], ecx
			mov edx, dword [rbx + 104]
			mov ecx, edx
			shr ecx, 16
			and ecx, 0xFF
			imul ecx, eax
			mov dword [rsp + frame.buf + 80], ecx
			mov ecx, edx
			shr ecx, 8
			and ecx, 0xFF
			imul ecx, eax
			mov dword [rsp + frame.buf + 84], ecx
			and edx, 0xFF
			imul edx, eax
			mov dword [rsp + frame.buf + 88], edx
		.mf_fog_done:

			mov rbp, qword [rbx + 8]
			mov r14, qword [rbx + 64]
			xor r12d, r12d

		.mf_loop:
			// Skip transparent faces: (face_rgb[fi] >> 24) == 0
			mov eax, dword [r14 + r12 * 4]
			test eax, 0xFF000000
			jz .mf_next

			// Load vertex indices ia, ib, ic
			mov r8, qword [rbx + 40]
			movzx r9d, word [r8 + r12 * 2]
			mov r8, qword [rbx + 48]
			movzx r10d, word [r8 + r12 * 2]
			mov r8, qword [rbx + 56]
			movzx r11d, word [r8 + r12 * 2]

			// Bounds check ia < vc && ib < vc && ic < vc
			mov ecx, dword [rbx + 80]
			cmp r9d, ecx
			jae .mf_next
			cmp r10d, ecx
			jae .mf_next
			cmp r11d, ecx
			jae .mf_next

			// Outcode check: frustum cull & near-plane straddler detection
			mov r8, qword [rbx + 32]
			movzx ecx, byte [r8 + r9]
			movzx edx, byte [r8 + r10]
			movzx esi, byte [r8 + r11]
			mov edi, ecx
			and edi, edx
			and edi, esi
			jnz .mf_next
			or ecx, edx
			or ecx, esi
			test ecx, 16
			jnz .mf_straddler

			// Early signed area & backface cull BEFORE lighting/fog (winding A=r9, C=r11, B=r10)
			mov r8, qword [rbx + 16]
			movss xmm0, dword [rbp + r9 * 4]
			movss xmm1, dword [r8 + r9 * 4]
			movss xmm2, dword [rbp + r11 * 4]
			movss xmm3, dword [r8 + r11 * 4]
			movss xmm4, dword [rbp + r10 * 4]
			movss xmm5, dword [r8 + r10 * 4]

			subss xmm2, xmm0
			subss xmm5, xmm1
			mulss xmm2, xmm5
			subss xmm4, xmm0
			subss xmm3, xmm1
			mulss xmm4, xmm3
			subss xmm2, xmm4

			cmp dword [rbx + 92], 0
			jnz .mf_area_abs
			mov ecx, 0x80000000
			movd xmm0, ecx
			xorps xmm2, xmm0
			jmp .mf_area_chk
		.mf_area_abs:
			mov ecx, 0x7FFFFFFF
			movd xmm0, ecx
			andps xmm2, xmm0
		.mf_area_chk:
			mov ecx, 0x38D1B717
			movd xmm0, ecx
			ucomiss xmm2, xmm0
			jb .mf_next
			mov ecx, 0x58635FA9
			movd xmm0, ecx
			ucomiss xmm0, xmm2
			jb .mf_next

			// Surviving face: populate s9[0..8] for (A=r9, C=r11, B=r10)
			mov ecx, dword [rbp + r9 * 4]
			mov dword [rsp + frame.buf + 32], ecx
			mov ecx, dword [r8 + r9 * 4]
			mov dword [rsp + frame.buf + 36], ecx
			mov ecx, dword [rbp + r11 * 4]
			mov dword [rsp + frame.buf + 44], ecx
			mov ecx, dword [r8 + r11 * 4]
			mov dword [rsp + frame.buf + 48], ecx
			mov ecx, dword [rbp + r10 * 4]
			mov dword [rsp + frame.buf + 56], ecx
			mov ecx, dword [r8 + r10 * 4]
			mov dword [rsp + frame.buf + 60], ecx
			mov r8, qword [rbx + 24]
			mov ecx, dword [r8 + r9 * 4]
			mov dword [rsp + frame.buf + 40], ecx
			mov ecx, dword [r8 + r11 * 4]
			mov dword [rsp + frame.buf + 52], ecx
			mov ecx, dword [r8 + r10 * 4]
			mov dword [rsp + frame.buf + 64], ecx

			// Precomputed integer face lighting: nd = ((face_ndotl[fi] >> rot_shift) as i8) as i32
			mov r8, qword [rbx + 72]
			mov edx, dword [r8 + r12 * 4]
			mov ecx, dword [rbx + 96]
			shr edx, cl
			movsx edx, dl
			test edx, edx
			jns .mf_nd_ok
			cmp dword [rbx + 92], 0
			jz .mf_nd_zero
			neg edx
			jmp .mf_nd_ok
		.mf_nd_zero:
			xor edx, edx
		.mf_nd_ok:
			imul edx, edx, 148
			sar edx, 7
			add edx, 108

			// Shade RGB channels
			mov ecx, eax
			shr ecx, 16
			and ecx, 0xFF
			imul ecx, edx
			shr ecx, 8
			cmp ecx, 255
			jbe .mf_r_ok
			mov ecx, 255
		.mf_r_ok:
			mov esi, eax
			shr esi, 8
			and esi, 0xFF
			imul esi, edx
			shr esi, 8
			cmp esi, 255
			jbe .mf_g_ok
			mov esi, 255
		.mf_g_ok:
			and eax, 0xFF
			imul eax, edx
			shr eax, 8
			cmp eax, 255
			jbe .mf_b_ok
			mov eax, 255
		.mf_b_ok:

			// Optional fog lerp
			mov edx, dword [rsp + frame.buf + 92]
			test edx, edx
			jz .mf_pack_col
			mov edx, dword [rsp + frame.buf + 76]
			imul ecx, edx
			add ecx, dword [rsp + frame.buf + 80]
			shr ecx, 8
			imul esi, edx
			add esi, dword [rsp + frame.buf + 84]
			shr esi, 8
			imul eax, edx
			add eax, dword [rsp + frame.buf + 88]
			shr eax, 8

		.mf_pack_col:
			shl ecx, 16
			shl esi, 8
			or eax, ecx
			or eax, esi
			or eax, 0xFF000000
			mov dword [rsp + frame.buf + 16], eax

			if_abi win64
				lea rcx, [rsp + frame.buf]
			else
				lea rdi, [rsp + frame.buf]
			end
			call raster_tri_fast
			jmp .mf_next

		.mf_straddler:
			mov dword [rsp + frame.buf + 72], 1

		.mf_next:
			add r12, 1
			cmp r12d, r13d
			jb .mf_loop

		.mf_done:
			mov eax, dword [rsp + frame.buf + 72]
		end
		ret
	elseif_arch aarch64
		stp x19, x20, [sp, #-192]!
		stp x21, x22, [sp, #16]
		stp x23, x24, [sp, #32]
		stp x25, x26, [sp, #48]
		str x30, [sp, #64]

		mov x19, x0
		str wzr, [sp, #148]
		ldr w21, [x19, #84]
		cbz w21, .a64_mf_done

		// Populate constant TriFastArgs fields at [sp + 80..111]
		ldr x1, [x19, #0]
		str x1, [sp, #80]
		add x1, sp, #112
		str x1, [sp, #88]
		ldr w1, [x19, #88]
		str w1, [sp, #100]
		ldr w1, [x19, #92]
		str w1, [sp, #104]
		str wzr, [sp, #108]

		// Precompute fog lerp constants once per model
		ldr w1, [x19, #100]
		cmp w1, #256
		b.ls .a64_mf_fog_ok
		mov w1, #256
	.a64_mf_fog_ok:
		str w1, [sp, #168]
		cbz w1, .a64_mf_fog_done
		mov w2, #256
		sub w2, w2, w1
		str w2, [sp, #152]
		ldr w3, [x19, #104]
		lsr w2, w3, #16
		and w2, w2, #0xFF
		mul w2, w2, w1
		str w2, [sp, #156]
		lsr w2, w3, #8
		and w2, w2, #0xFF
		mul w2, w2, w1
		str w2, [sp, #160]
		and w2, w3, #0xFF
		mul w2, w2, w1
		str w2, [sp, #164]
	.a64_mf_fog_done:

		ldr x22, [x19, #64]
		ldr x23, [x19, #32]
		ldr x24, [x19, #8]
		ldr x25, [x19, #16]
		ldr w26, [x19, #80]
		mov x20, #0

	.a64_mf_loop:
		// Skip transparent faces
		lsl x9, x20, #2
		add x9, x22, x9
		ldr w0, [x9]
		tst w0, #0xFF000000
		b.eq .a64_mf_next

		// Load vertex indices ia (w9), ib (w10), ic (w11)
		lsl x12, x20, #1
		ldr x13, [x19, #40]
		add x13, x13, x12
		ldrh w9, [x13]
		ldr x13, [x19, #48]
		add x13, x13, x12
		ldrh w10, [x13]
		ldr x13, [x19, #56]
		add x13, x13, x12
		ldrh w11, [x13]

		// Bounds check ia < vc && ib < vc && ic < vc
		cmp w9, w26
		b.hs .a64_mf_next
		cmp w10, w26
		b.hs .a64_mf_next
		cmp w11, w26
		b.hs .a64_mf_next

		// Outcode check
		add x13, x23, x9
		ldrb w1, [x13]
		add x13, x23, x10
		ldrb w2, [x13]
		add x13, x23, x11
		ldrb w3, [x13]
		and w4, w1, w2
		and w4, w4, w3
		cbnz w4, .a64_mf_next
		orr w4, w1, w2
		orr w4, w4, w3
		tst w4, #16
		b.ne .a64_mf_straddler

		// Early signed area & backface cull (winding A=x9, C=x11, B=x10)
		lsl x12, x9, #2
		lsl x13, x11, #2
		lsl x14, x10, #2
		add x15, x24, x12
		ldr s0, [x15]
		add x15, x25, x12
		ldr s1, [x15]
		add x15, x24, x13
		ldr s2, [x15]
		add x15, x25, x13
		ldr s3, [x15]
		add x15, x24, x14
		ldr s4, [x15]
		add x15, x25, x14
		ldr s5, [x15]

		fsub s6, s2, s0
		fsub s7, s5, s1
		fmul s6, s6, s7
		fsub s7, s4, s0
		fsub s3, s3, s1
		fmsub s6, s7, s3, s6

		ldr w4, [x19, #92]
		cbnz w4, .a64_mf_abs
		fneg s6, s6
		b .a64_mf_achk
	.a64_mf_abs:
		fabs s6, s6
	.a64_mf_achk:
		mov w5, #0xB717
		movk w5, #0x38D1, lsl #16
		fmov s7, w5
		fcmp s6, s7
		b.lt .a64_mf_next
		mov w5, #0x5FA9
		movk w5, #0x5863, lsl #16
		fmov s7, w5
		fcmp s7, s6
		b.lt .a64_mf_next

		// Surviving face: populate s9[0..8] at [sp + 112..144]
		str s0, [sp, #112]
		str s1, [sp, #116]
		str s2, [sp, #124]
		add x15, x25, x13
		ldr s3, [x15]
		str s3, [sp, #128]
		str s4, [sp, #136]
		str s5, [sp, #140]
		ldr x15, [x19, #24]
		add x1, x15, x12
		ldr w2, [x1]
		str w2, [sp, #120]
		add x1, x15, x13
		ldr w2, [x1]
		str w2, [sp, #132]
		add x1, x15, x14
		ldr w2, [x1]
		str w2, [sp, #144]

		// Precomputed integer face lighting
		ldr x1, [x19, #72]
		lsl x2, x20, #2
		add x1, x1, x2
		ldr w2, [x1]
		ldr w3, [x19, #96]
		lsr w2, w2, w3
		sxtb w2, w2
		cmp w2, #0
		b.ge .a64_mf_nd_ok
		cbz w4, .a64_mf_nd_z
		neg w2, w2
		b .a64_mf_nd_ok
	.a64_mf_nd_z:
		mov w2, #0
	.a64_mf_nd_ok:
		mov w3, #148
		mul w2, w2, w3
		asr w2, w2, #7
		add w2, w2, #108

		// Shade RGB channels
		lsr w3, w0, #16
		and w3, w3, #0xFF
		mul w3, w3, w2
		lsr w3, w3, #8
		cmp w3, #255
		b.ls .a64_mf_r_ok
		mov w3, #255
	.a64_mf_r_ok:
		lsr w4, w0, #8
		and w4, w4, #0xFF
		mul w4, w4, w2
		lsr w4, w4, #8
		cmp w4, #255
		b.ls .a64_mf_g_ok
		mov w4, #255
	.a64_mf_g_ok:
		and w5, w0, #0xFF
		mul w5, w5, w2
		lsr w5, w5, #8
		cmp w5, #255
		b.ls .a64_mf_b_ok
		mov w5, #255
	.a64_mf_b_ok:

		// Optional fog lerp
		ldr w6, [sp, #168]
		cbz w6, .a64_mf_pack
		ldr w6, [sp, #152]
		ldr w7, [sp, #156]
		madd w3, w3, w6, w7
		lsr w3, w3, #8
		ldr w7, [sp, #160]
		madd w4, w4, w6, w7
		lsr w4, w4, #8
		ldr w7, [sp, #164]
		madd w5, w5, w6, w7
		lsr w5, w5, #8

	.a64_mf_pack:
		mov w6, #0x0000
		movk w6, #0xFF00, lsl #16
		orr w5, w5, w6
		orr w5, w5, w3, lsl #16
		orr w5, w5, w4, lsl #8
		str w5, [sp, #96]

		add x0, sp, #80
		bl raster_tri_fast
		b .a64_mf_next

	.a64_mf_straddler:
		mov w1, #1
		str w1, [sp, #148]

	.a64_mf_next:
		add x20, x20, #1
		cmp w20, w21
		b.lo .a64_mf_loop

	.a64_mf_done:
		ldr w0, [sp, #148]
		ldr x30, [sp, #64]
		ldp x25, x26, [sp, #48]
		ldp x23, x24, [sp, #32]
		ldp x21, x22, [sp, #16]
		ldp x19, x20, [sp], #192
		ret
	end

end
