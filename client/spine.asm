// client/spine.asm — Voidscape Native Zero-Linker Executable Spine (voidscape-client)
// Targets:
//   - darwin (darwin_a64, darwin_x64): std/macho64_exe.asm (hdr_cocoa_bss + got_cocoa + fixups_cocoa + start_main)
//   - linux  (sysv_x64, aapcs64):      std/elf64_exe.asm   (wx)
//   - win64  (win64_x64, win64_a64):   std/pe64_exe.asm    (headers)

import "std/abi/window.asm" as wabi
import "std/os/window.asm" as win
import "std/os/vm.asm" as vm
import "std/os/fs.asm" as osfs
import "std/os/time.asm" as ostime
import "std/os/net.asm" as osnet
import "std/os/audio.asm" as os_audio
import "client/pulse_audio.asm" as pulse_audio
import "std/mem.asm" as mem
import "std/str.asm" as sstr
import "std/hash/crc32.asm" as crc32
import "std/hash/crc32c.asm" as crc32c
import "std/compress/deflate.asm" as deflate
import "std/compress/gzip.asm" as gzip
import "std/compress/bzip2.asm" as bzip2
import "std/compress/lz4.asm" as lz4
import "std/cli.asm" as cli
import "std/crypto/fe25519.asm" as fe
import "std/crypto/x25519.asm" as x25519
import "std/crypto/chacha20_poly1305.asm" as cc
import "std/crypto/sha256.asm" as sha
import "std/crypto/blake3.asm" as blake3
import "std/crypto/noise.asm" as noise
import "std/crypto/xtea.asm" as xtea
import "std/crypto/random.asm" as rng
import "std/enc/bitstream.asm" as bs
import "std/bifrost/types.asm" as bt
import "std/bifrost/bifrost.asm" as bf
import "std/bifrost/auto.asm" as bfa
import "render/bf_shaders.asm" as bfsh
import "render/rhi.asm" as rhi
import "build/gen/audio/mixer.hydro.asm" as mixer_mod
import "build/gen/audio/rs_synth.hydro.asm" as rs_synth
import "build/gen/audio/rs_midi.hydro.asm" as rs_midi
import "build/gen/render/sw_fb.hydro.asm" as fb
import "build/gen/render/camera.hydro.asm" as cam_mod
import "build/gen/render/terrain.hydro.asm" as terr_mod
import "build/gen/engine/world/collision.hydro.asm" as col
import "build/gen/engine/world/pathfind.hydro.asm" as pathfind
import "build/gen/common/rpak.hydro.asm" as rpak
import "build/gen/common/vpak_loader.hydro.asm" as vpak
import "build/gen/common/rs578_cache.hydro.asm" as rs578
import "build/gen/render/skel_anim.hydro.asm" as skel_mod
import "render/raster_fast.asm" as rfast
import "build/gen/render/raster3d.hydro.asm" as rast
import "build/gen/client/cache_assets.hydro.asm" as assets
import "build/gen/client/vpak_scene.hydro.asm" as vpak_scene
import "build/gen/render/bf_render.hydro.asm" as bfr
import "build/gen/render/bf_mesh.hydro.asm" as bfmesh
import "build/gen/render/kit_mesh.hydro.asm" as kit_mod
import "build/gen/client/input.hydro.asm" as inp
import "build/gen/client/audio_host.hydro.asm" as audio_mod
import "build/gen/client/audio_bank.hydro.asm" as abank
import "build/gen/client/hud_panel.hydro.asm" as hud_mod
import "build/gen/engine/sim/era2009.hydro.asm" as era_mod
import "build/gen/engine/sim/skilling.hydro.asm" as skilling_mod
import "build/gen/client/ui_views.hydro.asm" as uiviews
import "build/gen/client/char_create.hydro.asm" as char_mod
import "build/gen/client/login_screen.hydro.asm" as login_mod
import "build/gen/client/examine.hydro.asm" as examine_mod
import "build/gen/client/vfx.hydro.asm" as vfx
import "build/gen/net/proto.hydro.asm" as proto
import "build/gen/net/sync.hydro.asm" as sync
import "build/gen/client/net_client.hydro.asm" as netc
import "build/gen/client/walk_pred.hydro.asm" as wpred
import "build/gen/client/main.hydro.asm" as cmain

if_abi darwin
	import "std/macho64_exe.asm" as mo_exe
	import "std/abi/darwin.asm" as dar
	import "std/os/macos_window.asm" as mac

	org 0x100000000

mach_hdr:
	emit mo_exe.hdr_cocoa_bss(entry=mo_exe._start, base=mach_hdr, text_end=text_end, data_seg=data_seg, linkedit_seg=linkedit_seg, linkedit_end=linkedit_end, bss_size=4096)

	emit mo_exe.start_main(entry_fn=_client_entry)

	emit mixer_mod.text
	emit rs_synth.text
	emit rs_midi.text
	emit fb.text
	emit cam_mod.text
	emit terr_mod.text
	emit col.text
	emit pathfind.text
	emit rpak.text
	emit vpak.text
	emit rs578.text
	emit rs578.rodata
	emit assets.rodata
	emit skel_mod.text
	emit skel_mod.rodata
	emit rfast.text
	emit rast.text
	emit assets.text
	emit vpak_scene.text
	emit bfa.core
	emit bf.swapchain
	emit bfsh.text
	emit bfr.text
	emit bfmesh.text
	emit kit_mod.text
	emit inp.text
	emit audio_mod.text
	emit abank.text
	emit hud_mod.text
	emit era_mod.text
	emit skilling_mod.text
	emit uiviews.text
	emit uiviews.rodata
	emit char_mod.text
	emit char_mod.rodata
	emit login_mod.text
	emit login_mod.rodata
	emit examine_mod.text
	emit examine_mod.rodata
	emit vfx.text
	emit rhi.text
	emit rhi.rodata
	emit proto.text
	emit sync.text
	emit netc.text
	emit wpred.text
	emit netc.rodata
	emit cmain.text
	emit cmain.rodata
	emit win.text
	emit mac.text
	emit mem.text
	emit osfs.text
	emit ostime.text
	emit osnet.text
	emit os_audio.text
	emit pulse_audio.text
	emit fe.text
	emit x25519.text
	emit cc.text
	emit sha.text
	emit blake3.text
	emit noise.text
	emit xtea.text
	emit rng.text
	emit bs.text
	emit sstr.text
	emit crc32.text
	emit crc32.rodata
	emit deflate.text
	emit deflate.rodata
	emit gzip.text
	emit bzip2.text
	emit bzip2.rodata
	emit lz4.text
	emit crc32c.text
	emit crc32c.rodata
	emit cli.text

	contract _client_entry
		inputs    abi.arg0, abi.arg1, abi.arg2
		outputs   abi.ret0
		clobbers  abi.volatile, abi.lr, flags
		stack_net 0
	end

	align 4
_client_entry:
	do
		let a3 @ abi.arg3
		frame save abi.lr, align 16
			addr.near @a3, data_seg
			invoke cmain.client_run
		end
		ret
	end

text_end:
	if_arch aarch64
		align 0x4000
	else
		align 0x1000
	end
data_seg:
	emit mo_exe.got_cocoa
linkedit_seg:
	emit mo_exe.fixups_cocoa(base=mach_hdr, data_seg=data_seg, linkedit_seg=linkedit_seg)
linkedit_end:

elseif_abi linux
	import "std/elf64_exe.asm" as elf_exe
	import "std/abi/linux.asm" as lsys
	import "std/os/linux.asm" as sys
	import "std/os/wayland.asm" as wl
	import "std/os/x11.asm" as x11_os
	import "std/os/linux_window.asm" as lwin

	org 0x400000
	emit elf_exe.wx(entry=_start, text_end=text_end, mem_end=mem_end)

	contract _sys_exit_group
		inputs    abi.arg0
		outputs   none
		clobbers  abi.ret0, abi.syscall_clobbers, flags
		stack_max 0
		noreturn
	end

	align 4
_sys_exit_group:
	do
		sys_trap lsys.SYS_EXIT_GROUP
	end

	align 4
_start:
	if_arch x86_64
		mov rdi, [rsp]
		lea rsi, [rsp + 8]
		lea rdx, [rsi + rdi * 8 + 8]
		and rsp, -16
		call cmain.client_main
		mov rdi, rax
		call _sys_exit_group
	elseif_arch aarch64
		ldr x0, [sp]
		add x1, sp, 8
		add x2, x0, 1
		add x2, x1, x2, lsl 3
		mov x9, sp
		and x9, x9, -16
		mov sp, x9
		bl cmain.client_main
		bl _sys_exit_group
	end

	emit mixer_mod.text
	emit rs_synth.text
	emit rs_midi.text
	emit fb.text
	emit cam_mod.text
	emit terr_mod.text
	emit col.text
	emit pathfind.text
	emit rpak.text
	emit vpak.text
	emit rs578.text
	emit rs578.rodata
	emit assets.rodata
	emit skel_mod.text
	emit skel_mod.rodata
	emit rfast.text
	emit rast.text
	emit assets.text
	emit vpak_scene.text
	emit bfa.core
	emit bf.swapchain
	emit bfsh.text
	emit bfr.text
	emit bfmesh.text
	emit kit_mod.text
	emit inp.text
	emit audio_mod.text
	emit abank.text
	emit hud_mod.text
	emit era_mod.text
	emit skilling_mod.text
	emit uiviews.text
	emit uiviews.rodata
	emit char_mod.text
	emit char_mod.rodata
	emit login_mod.text
	emit login_mod.rodata
	emit examine_mod.text
	emit examine_mod.rodata
	emit vfx.text
	emit rhi.text
	emit rhi.rodata
	emit proto.text
	emit sync.text
	emit netc.text
	emit wpred.text
	emit netc.rodata
	emit cmain.text
	emit cmain.rodata
	emit win.text
	emit mem.text
	emit sys.text
	emit sys.ipc
	emit sys.net
	emit wl.text
	emit x11_os.text
	emit lwin.text
	emit osfs.text
	emit ostime.text
	emit osnet.text
	emit os_audio.text
	emit pulse_audio.text
	emit os_audio.rodata
	emit pulse_audio.rodata
	emit fe.text
	emit x25519.text
	emit cc.text
	emit sha.text
	emit blake3.text
	emit noise.text
	emit xtea.text
	emit rng.text
	emit bs.text
	emit sstr.text
	emit crc32.text
	emit crc32.rodata
	emit deflate.text
	emit deflate.rodata
	emit gzip.text
	emit bzip2.text
	emit bzip2.rodata
	emit lz4.text
	emit crc32c.text
	emit crc32c.rodata
	emit cli.text

text_end:
	align 0x1000
mem_end:

elseif_abi win64
	import "std/pe64_exe.asm" as pe_exe
	import "std/abi/pe64.asm" as pe
	import "std/os/win32_csd.asm" as wcsd

	org 0
	emit pe_exe.headers(machine=pe.PE_HOST_MACHINE, entry=_start, text_start=text_start, text_end=text_end, rdata_start=rdata_start, rdata_end=rdata_end, data_start=data_start, data_vsize=0x1000, import_rva=idt_start, import_size=idt_end - idt_start, iat_rva=iat_start, iat_size=iat_end - iat_start)

text_start:
	contract _start
		inputs    none
		outputs   abi.ret0
		clobbers  abi.volatile, abi.lr, flags
		stack_net 0
	end

	align 4
_start:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3
		frame save abi.lr, outargs 32, align 16
			invoke osnet.init
			a0 = 0
			a1 = 0
			a2 = 0
			a3 = 0
			invoke cmain.client_run
		end
		ret
	end

	emit mixer_mod.text
	emit rs_synth.text
	emit rs_midi.text
	emit fb.text
	emit cam_mod.text
	emit terr_mod.text
	emit col.text
	emit pathfind.text
	emit rpak.text
	emit vpak.text
	emit skel_mod.text
	emit skel_mod.rodata
	emit rfast.text
	emit rast.text
	emit assets.text
	emit vpak_scene.text
	emit bfa.core
	emit bf.swapchain
	emit bfsh.text
	emit bfr.text
	emit bfmesh.text
	emit kit_mod.text
	emit inp.text
	emit audio_mod.text
	emit abank.text
	emit hud_mod.text
	emit era_mod.text
	emit skilling_mod.text
	emit vfx.text
	emit proto.text
	emit sync.text
	emit wpred.text
	emit win.text
	emit wcsd.text
	emit mem.text
	emit sstr.text
	emit osfs.text
	emit ostime.text
	emit osnet.text
	emit os_audio.text
	emit pulse_audio.text
	emit fe.text
	emit x25519.text
	emit cc.text
	emit sha.text
	emit blake3.text
	emit noise.text
	emit xtea.text
	emit rng.text
	emit bs.text
	emit crc32.text
	emit deflate.text
	emit gzip.text
	emit bzip2.text
	emit lz4.text
	emit crc32c.text
	emit cli.text
	// Group rodata-emitting modules right before rdata_start so AArch64 addr.near stays well within +-1 MiB
	emit rs578.text
	emit rhi.text
	emit netc.text
	emit uiviews.text
	emit char_mod.text
	emit login_mod.text
	emit examine_mod.text
	emit cmain.text

	align 0x1000
text_end:

rdata_start:
	emit rs578.rodata
	emit assets.rodata
	emit rhi.rodata
	emit netc.rodata
	emit uiviews.rodata
	emit char_mod.rodata
	emit login_mod.rodata
	emit examine_mod.rodata
	emit cmain.rodata
	emit crc32.rodata
	emit crc32c.rodata
	emit deflate.rodata
	emit bzip2.rodata
	emit bfa.pe_rdata
	emit osfs.rdata
	emit ostime.rdata
	emit osnet.rdata
	emit os_audio.rdata
	emit rng.rdata
	align 8
iat_start:
	emit bfa.pe_iat
	emit osfs.iat
	emit ostime.iat
	emit osnet.iat
	emit os_audio.iat
	emit rng.iat
iat_end:
	align 4
idt_start:
	emit bfa.pe_idt
	emit osfs.idt
	emit ostime.idt
	emit osnet.idt
	emit os_audio.idt
	emit rng.idt
	fill 20, 0
idt_end:
	align 0x1000
rdata_end:

data_start:
	fill 0x1000, 0
end
