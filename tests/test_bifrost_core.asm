// tests/test_bifrost_core.asm — Native Spine for Milestone 1 Core Bifrost 3D Test Suite
// Portable across Linux (sysv_x64, aapcs64), Darwin (darwin_a64, darwin_x64), Win64 (win64_x64, win64_a64).

import "std/host_exe.asm" as host
import "std/mem.asm" as smem
if_abi linux
	import "std/os/linux.asm" as lnx
end
import "std/os/fs.asm" as osfs
import "std/hash/crc32c.asm" as crc32c
import "std/bifrost/types.asm" as bt
import "std/bifrost/bifrost.asm" as bf
import "std/bifrost/auto.asm" as bfa
import "render/bf_shaders.asm" as bfsh
import "build/gen/render/camera.hydro.asm" as cam_mod
import "build/gen/render/bf_render.hydro.asm" as bfr
import "build/gen/tests/test_bifrost_core.hydro.asm" as tmain

org host.ORG_BASE

emit host.header_wx(entry=host._start, text_end=text_end, mem_end=mem_end)
emit host.start_main(entry_fn=tmain.run_test)

emit smem.text
if_abi linux
	emit lnx.text
end
emit osfs.text
emit crc32c.text
emit crc32c.rodata
emit bfa.core
emit bf.swapchain
emit bfsh.text
emit cam_mod.text
emit bfr.text
emit tmain.text
emit tmain.rodata

align host.PAGE_SIZE
text_end:
emit host.footer
if_abi win64
	emit osfs.iat
	emit bfa.pe_iat
	emit osfs.idt
	emit bfa.pe_idt
	emit osfs.rdata
	emit bfa.pe_rdata
end
mem_end:
