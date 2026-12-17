// tests/test_vapor_client_render.asm — Native Spine for VAPOR Deterministic Chaos Suite #3

import "std/host_exe.asm" as host
import "std/os/fs.asm" as osfs
import "std/os/time.asm" as ostime
import "std/os/vm.asm" as vm
import "std/os/net.asm" as osnet
import "std/str.asm" as sstr
import "std/mem.asm" as smem
import "std/toml.asm" as toml
import "std/hash/crc32.asm" as crc32
import "std/hash/crc32c.asm" as crc32c
import "std/crypto/blake3.asm" as blake3
import "std/compress/lz4.asm" as lz4
import "std/compress/deflate.asm" as deflate
import "std/compress/gzip.asm" as gzip
import "std/compress/bzip2.asm" as bzip2
import "std/crypto/xtea.asm" as xtea
import "std/crypto/fe25519.asm" as fe
import "std/crypto/x25519.asm" as x25519
import "std/crypto/chacha20_poly1305.asm" as cc
import "std/crypto/sha256.asm" as sha
import "std/crypto/noise.asm" as noise
import "std/crypto/random.asm" as rng
import "std/enc/bitstream.asm" as bs

import "vapor/dispatch.asm" as vdisp
import "vapor/types.asm" as vtypes
import "vapor/net.asm" as vnet
import "vapor/storage.asm" as vsto
import "vapor/clock.asm" as vclk
import "vapor/coverage.asm" as vcov
import "vapor/engine.asm" as veng
import "vapor/scenario.asm" as vscn

import "build/gen/net/proto.hydro.asm" as proto
import "build/gen/net/sync.hydro.asm" as sync
import "build/gen/client/net_client.hydro.asm" as netc
import "build/gen/audio/mixer.hydro.asm" as mixer
import "build/gen/render/camera.hydro.asm" as cam_mod
import "build/gen/render/terrain.hydro.asm" as terrain
import "build/gen/render/sw_fb.hydro.asm" as swfb
import "build/gen/common/rpak.hydro.asm" as rpak
import "build/gen/common/rs578_cache.hydro.asm" as rs578
import "render/raster_fast.asm" as rfast
import "build/gen/render/raster3d.hydro.asm" as rast
import "build/gen/client/cache_assets.hydro.asm" as assets
import "build/gen/tests/test_vapor_client_render.hydro.asm" as tmain

org host.ORG_BASE

emit host.header_wx(entry=host._start, text_end=text_end, mem_end=mem_end)
emit host.start_main(entry_fn=host_main)

contract host_main
	inputs    none
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_net 0
end

align 16
host_main:
	do
		let a0 @ abi.arg0
		let t0 @ abi.t0, t1 @ abi.t1
		frame save abi.lr, align 16
			addr @t0, cb_table
			addr @t1, tmain.nc_apply_move
			mem64[t0 + tmain.VaporCbTable.nc_apply_move_fn] = t1
			addr @t1, tmain.nc_step
			mem64[t0 + tmain.VaporCbTable.nc_step_fn] = t1
			addr @t1, tmain.nc_check_inv
			mem64[t0 + tmain.VaporCbTable.nc_check_inv_fn] = t1
			addr @t1, tmain.nc_snap_hash
			mem64[t0 + tmain.VaporCbTable.nc_snap_hash_fn] = t1
			addr @t1, tmain.nc_reset
			mem64[t0 + tmain.VaporCbTable.nc_reset_fn] = t1

			addr @t1, tmain.cam_apply_move
			mem64[t0 + tmain.VaporCbTable.cam_apply_move_fn] = t1
			addr @t1, tmain.cam_step
			mem64[t0 + tmain.VaporCbTable.cam_step_fn] = t1
			addr @t1, tmain.cam_check_inv
			mem64[t0 + tmain.VaporCbTable.cam_check_inv_fn] = t1
			addr @t1, tmain.cam_snap_hash
			mem64[t0 + tmain.VaporCbTable.cam_snap_hash_fn] = t1
			addr @t1, tmain.cam_reset
			mem64[t0 + tmain.VaporCbTable.cam_reset_fn] = t1

			a0 := t0
			invoke tmain.run_test
		end
		ret
	end

emit crc32.rodata
emit crc32c.rodata
emit deflate.rodata
emit bzip2.rodata
emit vscn.rodata
emit rs578.rodata
emit netc.rodata
emit tmain.rodata

emit osfs.text
emit ostime.text
emit vm.text
emit osnet.text
emit sstr.text
emit smem.text
emit toml.text
emit crc32.text
emit crc32c.text
emit blake3.text
emit lz4.text
emit deflate.text
emit gzip.text
emit bzip2.text
emit xtea.text
emit fe.text
emit x25519.text
emit cc.text
emit sha.text
emit noise.text
emit rng.text
emit bs.text

emit vdisp.text
emit vtypes.text
emit vnet.text
emit vsto.text
emit vclk.text
emit vcov.text
emit veng.text
emit vscn.text

emit proto.text
emit sync.text
emit netc.text
emit mixer.text
emit cam_mod.text
emit terrain.text
emit swfb.text
emit rpak.text
emit rs578.text
emit rfast.text
emit rast.text
emit assets.text
emit assets.rodata
emit tmain.text

align host.PAGE_SIZE
text_end:
	emit host.footer

region bss, address=text_end
	cb_table: reserve u8[80], align=16
mem_end:
end
