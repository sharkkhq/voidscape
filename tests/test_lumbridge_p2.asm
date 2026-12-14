// tests/test_lumbridge_p2.asm — Native Spine for Lumbridge P2 End-to-End Test

import "std/host_exe.asm" as host
import "std/os/fs.asm" as osfs
import "std/os/vm.asm" as vm
import "std/str.asm" as sstr
import "std/mem.asm" as smem
import "std/toml.asm" as toml
import "std/hash/crc32c.asm" as crc32c
import "std/crypto/blake3.asm" as blake3
import "std/compress/lz4.asm" as lz4
import "script/host.asm" as script_host
import "build/gen/common/rpak.hydro.asm" as rpak
import "build/gen/common/content_loader.hydro.asm" as content
import "build/gen/common/vpak_loader.hydro.asm" as vpak
import "build/gen/toolkit/packer.hydro.asm" as packer
import "build/gen/server/region_vm.hydro.asm" as region_vm
import "build/gen/engine/world/collision.hydro.asm" as col
import "build/gen/engine/world/pathfind.hydro.asm" as pathfind
import "build/gen/tests/test_lumbridge_p2.hydro.asm" as tmain

org host.ORG_BASE

emit host.header_wx(entry=host._start, text_end=text_end, mem_end=mem_end)
emit host.start_main(entry_fn=tmain.run_test)

emit crc32c.rodata
emit script_host.rodata
emit content.rodata
emit packer.rodata
emit region_vm.rodata
emit tmain.rodata

emit osfs.text
emit vm.text
emit vm.text_jit
emit sstr.text
emit smem.text
emit toml.text
emit crc32c.text
emit blake3.text
emit lz4.text
emit script_host.text
emit rpak.text
emit content.text
emit vpak.text
emit packer.text
emit region_vm.text
emit col.text
emit pathfind.text
emit tmain.text

align host.PAGE_SIZE
text_end:
emit host.footer
mem_end:
