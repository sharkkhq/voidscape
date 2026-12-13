// tests/test_content_m12.asm — Native Spine for Milestone M12 Runtime .rpak Loader & Hot-Reload Test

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
import "build/gen/toolkit/packer.hydro.asm" as packer
import "build/gen/server/quest_vm.hydro.asm" as qvm_mod
import "build/gen/tests/test_content_m12.hydro.asm" as tmain

org host.ORG_BASE

emit host.header_wx(entry=host._start, text_end=text_end, mem_end=mem_end)
emit host.start_main(entry_fn=tmain.run_test)

emit crc32c.rodata
emit script_host.rodata
emit content.rodata
emit packer.rodata
emit qvm_mod.rodata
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
emit packer.text
emit qvm_mod.text
emit tmain.text

align host.PAGE_SIZE
text_end:
emit host.footer
mem_end:
