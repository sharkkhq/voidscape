// render/shaders/world.asm — Voidscape Portable GPU Shaders (world_vs, world_fs, pick_fs)
// Zero-byte-on-import portable Sapphire shader module.
// Lowers identically at assembly time to Apple MSL, Khronos SPIR-V 1.0, AMD RDNA 2, and Qualcomm Adreno A7xx.

module_version 1, 0, 0

// ---- Uniform & Vertex Layouts ----

// FrameUniforms: 4x4 column-major view-projection matrix (64 B, strictly inside SPIR-V 128 B PushConstant minimum).
struct FrameUniforms, layout=c
	view_proj: f32[16]     // +0..+63  4x4 view-projection matrix (u0..u15)
end
assert FrameUniforms.SIZE == 64

// WorldVertex: compact 32-byte world geometry vertex (terrain, roofs, walls, props, NPCs).
struct WorldVertex, layout=c
	pos:           f32[3]  // +0..+11  world-space position (x, y, z)
	normal_packed: u32     // +12      octahedral / SNORM8x4 packed normal
	color_rgba:    u32     // +16      packed RGBA8 vertex color
	uv_packed:     u32     // +20      packed 16.16 / UNORM16x2 texture coords
	pick_id:       u32     // +24      entity / tile pick identifier for R32_UINT pick pass
	flags:         u32     // +28      material / foliage / animation flags
end
assert WorldVertex.SIZE == 32

// ---- Portable GPU Shaders (0 bytes emitted on declaration) ----

// 1. world_vs: transforms vertex position by view_proj (u0..u15), passes lit color, fog depth & pick_id varyings.
//    Varying map:
//      v8..v11 -> bary(0..3): RGBA vertex color
//      v12     -> bary(4):    clip-space depth for distance fog
//      v13     -> bary(5):    pick_id (f32-encoded integer ID for pick_fs)
shader vertex world_vs
	uniform m00 @ 0
	uniform m01 @ 1
	uniform m02 @ 2
	uniform m03 @ 3
	uniform m10 @ 4
	uniform m11 @ 5
	uniform m12 @ 6
	uniform m13 @ 7
	uniform m20 @ 8
	uniform m21 @ 9
	uniform m22 @ 10
	uniform m23 @ 11
	uniform m30 @ 12
	uniform m31 @ 13
	uniform m32 @ 14
	uniform m33 @ 15

	let px @ v0, py @ v1, pz @ v2, pw @ v3
	let ox @ v4, oy @ v5, oz @ v6, ow @ v7
	let cr @ v8, cg @ v9, cb @ v10, ca @ v11
	let fz @ v12, pid @ v13, coeff @ v14

	// Copy color and pick_id attributes before writing v0..v3 (Adreno r1 aliasing rule)
	cr  = in_col.x
	cg  = in_col.y
	cb  = in_col.z
	ca  = in_col.w
	pid = in_uv.x

	px = in_pos.x
	py = in_pos.y
	pz = in_pos.z
	pw = in_pos.w

	coeff = m00
	ox    = fmul(coeff, px)
	coeff = m01
	ox    = fma(coeff, py, ox)
	coeff = m02
	ox    = fma(coeff, pz, ox)
	coeff = m03
	ox    = fma(coeff, pw, ox)

	coeff = m10
	oy    = fmul(coeff, px)
	coeff = m11
	oy    = fma(coeff, py, oy)
	coeff = m12
	oy    = fma(coeff, pz, oy)
	coeff = m13
	oy    = fma(coeff, pw, oy)

	coeff = m20
	oz    = fmul(coeff, px)
	coeff = m21
	oz    = fma(coeff, py, oz)
	coeff = m22
	oz    = fma(coeff, pz, oz)
	coeff = m23
	oz    = fma(coeff, pw, oz)

	coeff = m30
	ow    = fmul(coeff, px)
	coeff = m31
	ow    = fma(coeff, py, ow)
	coeff = m32
	ow    = fma(coeff, pz, ow)
	coeff = m33
	ow    = fma(coeff, pw, ow)

	fz = oz
	end_shader
end

// 2. world_fs: outputs shaded RGBA color with directional light & distance fog tint.
//    Uses uniforms u0..u7 (32 B, strictly within SPIR-V PushConstant 128 B cap & disjoint AMD RDNA2/3 FS SGPRs).
shader fragment world_fs
	mrt 0, rgba

	uniform light_r     @ 0
	uniform light_g     @ 1
	uniform light_b     @ 2
	uniform ambient     @ 3
	uniform fog_r       @ 4
	uniform fog_g       @ 5
	uniform fog_b       @ 6
	uniform fog_density @ 7

	let out_r @ v0, out_g @ v1, out_b @ v2, out_a @ v3
	let fog_z @ v4, fog_t @ v5, inv_t @ v6
	let tmp   @ v7, amb   @ v8, zero  @ v9, one @ v10

	out_r = bary(0)
	out_g = bary(1)
	out_b = bary(2)
	out_a = bary(3)
	fog_z = bary_last(4)

	zero = 0.0
	one  = 1.0
	amb  = ambient

	// Directional light + ambient floor
	tmp   = light_r
	tmp   = fadd(tmp, amb)
	out_r = fmul(out_r, tmp)

	tmp   = light_g
	tmp   = fadd(tmp, amb)
	out_g = fmul(out_g, tmp)

	tmp   = light_b
	tmp   = fadd(tmp, amb)
	out_b = fmul(out_b, tmp)

	// Linear distance fog factor clamped to [0.0, 1.0]
	tmp   = fog_density
	fog_t = fmul(fog_z, tmp)
	fog_t = fmax(fog_t, zero)
	fog_t = fmin(fog_t, one)
	inv_t = fsub(one, fog_t)

	// Blend shaded RGB toward fog tint
	tmp   = fog_r
	out_r = fmul(out_r, inv_t)
	out_r = fma(tmp, fog_t, out_r)

	tmp   = fog_g
	out_g = fmul(out_g, inv_t)
	out_g = fma(tmp, fog_t, out_g)

	tmp   = fog_b
	out_b = fmul(out_b, inv_t)
	out_b = fma(tmp, fog_t, out_b)

	end_shader
end

// 3. pick_fs: outputs exact 32-bit pick_id to MRT 0 (R32_UINT integer render target).
shader fragment pick_fs
	mrt 0, r32u

	let pick_out @ v0, half @ v1

	pick_out = bary_last(5)
	half     = 0.5
	pick_out = fadd(pick_out, half)
	pick_out = f32_to_u32(pick_out)
	end_shader
end

// ---- Target-Selectable Lowered Shader Regions (0 bytes emitted until `emit`) ----

region shaders_apple_msl
align 16
vs_msl:
	emit world_vs as apple_msl
	align 16
fs_msl:
	emit world_fs as apple_msl
	align 16
pick_fs_msl:
	emit pick_fs as apple_msl
end

region shaders_spirv10
align 16
vs_spv:
	emit world_vs as spirv10
	align 16
fs_spv:
	emit world_fs as spirv10
	align 16
pick_fs_spv:
	emit pick_fs as spirv10
end

region shaders_amd_rdna2
align 128
vs_rdna2:
	emit world_vs as amd_rdna2
	align 128
fs_rdna2:
	emit world_fs as amd_rdna2
	align 128
pick_fs_rdna2:
	emit pick_fs as amd_rdna2
end

region shaders_adreno_a7xx
align 128
vs_adreno:
	emit world_vs as adreno_a7xx
	align 128
fs_adreno:
	emit world_fs as adreno_a7xx
	align 128
pick_fs_adreno:
	emit pick_fs as adreno_a7xx
end
