// tests/test_render_m16.asm — Native Spine for Milestone M16 Render, Skeletal, Streaming & .rpak Regions Test

import "std/host_exe.asm" as host
import "std/os/fs.asm" as osfs
import "std/os/vm.asm" as vm
import "std/str.asm" as sstr
import "std/mem.asm" as smem
import "std/toml.asm" as toml
import "std/hash/crc32c.asm" as crc32c
import "std/crypto/blake3.asm" as blake3
import "std/compress/lz4.asm" as lz4
import "render/rhi.asm" as rhi
import "build/gen/render/kit_mesh.hydro.asm" as kit_mesh
import "build/gen/render/terrain.hydro.asm" as terrain
import "build/gen/common/rpak.hydro.asm" as rpak
import "build/gen/toolkit/packer.hydro.asm" as packer
import "build/gen/tests/test_render_m16.hydro.asm" as tmain

org host.ORG_BASE

emit host.header_wx(entry=host._start, text_end=text_end, mem_end=mem_end)
emit host.start_main(entry_fn=tmain.run_test)

emit crc32c.rodata
emit rhi.rodata
emit packer.rodata
emit tmain.rodata

emit osfs.text
emit vm.text
emit sstr.text
emit smem.text
emit toml.text
emit crc32c.text
emit blake3.text
emit lz4.text
emit rhi.text
emit kit_mesh.text
emit terrain.text
emit rpak.text
emit packer.text
emit tmain.text

align host.PAGE_SIZE
text_end:
	emit host.footer
mem_end:
