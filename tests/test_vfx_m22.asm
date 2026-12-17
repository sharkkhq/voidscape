// tests/test_vfx_m22.asm — Native Spine for Milestone M22 3D VFX, Overheads & Live AudioHost Test

import "std/host_exe.asm" as host
import "std/os/fs.asm" as osfs
import "std/os/vm.asm" as vm
import "std/os/audio.asm" as os_audio
import "client/pulse_audio.asm" as pulse_audio
import "std/mem.asm" as smem
import "std/str.asm" as sstr
import "std/hash/crc32.asm" as crc32
import "std/hash/crc32c.asm" as crc32c
import "std/enc/bitstream.asm" as bs
import "std/compress/deflate.asm" as deflate
import "std/compress/gzip.asm" as gzip
import "std/compress/bzip2.asm" as bzip2
import "std/crypto/xtea.asm" as xtea
import "build/gen/audio/mixer.hydro.asm" as mixer_mod
import "build/gen/client/audio_host.hydro.asm" as audio_host
import "build/gen/render/sw_fb.hydro.asm" as swfb
import "build/gen/render/camera.hydro.asm" as cam_mod
import "build/gen/render/terrain.hydro.asm" as terrain
import "build/gen/common/rs578_cache.hydro.asm" as rs578
import "render/raster_fast.asm" as rfast
import "build/gen/render/raster3d.hydro.asm" as rast
import "build/gen/client/cache_assets.hydro.asm" as assets
import "build/gen/client/vfx.hydro.asm" as vfx
import "build/gen/tests/test_vfx_m22.hydro.asm" as tmain

org host.ORG_BASE

emit host.header_wx(entry=host._start, text_end=text_end, mem_end=mem_end)
emit host.start_main(entry_fn=tmain.run_test)

if_abi linux
	emit os_audio.rodata
	emit pulse_audio.rodata
end
emit crc32.rodata
emit crc32c.rodata
emit deflate.rodata
emit bzip2.rodata
emit rs578.rodata
emit tmain.rodata

emit osfs.text
emit vm.text
emit os_audio.text
emit pulse_audio.text
emit smem.text
emit sstr.text
emit crc32.text
emit crc32c.text
emit bs.text
emit deflate.text
emit gzip.text
emit bzip2.text
emit xtea.text
emit mixer_mod.text
emit audio_host.text
emit swfb.text
emit cam_mod.text
emit terrain.text
emit rs578.text
emit rfast.text
emit rast.text
emit assets.text
emit assets.rodata
emit vfx.text
emit tmain.text

align host.PAGE_SIZE
text_end:
emit host.footer
mem_end:
