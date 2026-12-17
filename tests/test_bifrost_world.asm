// tests/test_bifrost_world.asm — Native Spine for Milestone 2 Bifrost World Mesher Suite

import "std/host_exe.asm" as host
import "std/mem.asm" as smem
if_abi linux
	import "std/os/linux.asm" as lnx
end
import "std/os/fs.asm" as osfs
import "std/os/time.asm" as ostime
import "std/str.asm" as sstr
import "std/hash/crc32.asm" as crc32
import "std/hash/crc32c.asm" as crc32c
import "std/crypto/blake3.asm" as blake3
import "std/crypto/xtea.asm" as xtea
import "std/compress/deflate.asm" as deflate
import "std/compress/gzip.asm" as gzip
import "std/compress/bzip2.asm" as bzip2
import "std/compress/lz4.asm" as lz4
import "std/enc/bitstream.asm" as bs
import "std/bifrost/types.asm" as bt
import "std/bifrost/bifrost.asm" as bf
import "std/bifrost/auto.asm" as bfa
import "render/bf_shaders.asm" as bfsh
import "render/raster_fast.asm" as rfast
import "build/gen/engine/world/collision.hydro.asm" as col
import "build/gen/common/rpak.hydro.asm" as rpak
import "build/gen/common/vpak_loader.hydro.asm" as vpak
import "build/gen/render/camera.hydro.asm" as cam_mod
import "build/gen/render/terrain.hydro.asm" as terr_mod
import "build/gen/common/rs578_cache.hydro.asm" as rs578
import "build/gen/render/skel_anim.hydro.asm" as skel_mod
import "build/gen/render/sw_fb.hydro.asm" as swfb
import "build/gen/render/raster3d.hydro.asm" as rast
import "build/gen/client/cache_assets.hydro.asm" as assets
import "build/gen/client/vpak_scene.hydro.asm" as vpak_scene
import "build/gen/render/bf_render.hydro.asm" as bfr
import "build/gen/render/bf_mesh.hydro.asm" as bfmesh
import "build/gen/tests/test_bifrost_world.hydro.asm" as tmain

org host.ORG_BASE

emit host.header_wx(entry=host._start, text_end=text_end, mem_end=mem_end)
emit host.start_main(entry_fn=tmain.run_test)

emit smem.text
if_abi linux
	emit lnx.text
end
emit osfs.text
emit ostime.text
emit sstr.text
emit crc32.text
emit crc32.rodata
emit crc32c.text
emit crc32c.rodata
emit blake3.text
emit xtea.text
emit deflate.text
emit deflate.rodata
emit gzip.text
emit bzip2.text
emit bzip2.rodata
emit lz4.text
emit bs.text
emit bfa.core
emit bf.swapchain
emit bfsh.text
emit col.text
emit rpak.text
emit vpak.text
emit cam_mod.text
emit terr_mod.text
emit rs578.text
emit rs578.rodata
emit skel_mod.text
emit skel_mod.rodata
emit swfb.text
emit rfast.text
emit rast.text
emit assets.text
emit assets.rodata
emit vpak_scene.text
emit vpak_scene.rodata
emit bfr.text
emit bfmesh.text
emit tmain.text
emit tmain.rodata

align host.PAGE_SIZE
text_end:
emit host.footer
if_abi win64
	emit osfs.iat
	emit ostime.iat
	emit bfa.pe_iat
	emit osfs.idt
	emit ostime.idt
	emit bfa.pe_idt
	emit osfs.rdata
	emit ostime.rdata
	emit bfa.pe_rdata
end
mem_end:
