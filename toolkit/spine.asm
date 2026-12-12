// toolkit/spine.asm — Native Cross-OS Executable Spine for voidscape-toolkit
// Builds natively via std/host_exe.asm for Linux, macOS, and Windows.

import "std/host_exe.asm" as host
import "std/cli.asm" as cli
import "std/os/fs.asm" as osfs
import "std/os/vm.asm" as vm
import "std/str.asm" as sstr
import "std/mem.asm" as smem
import "std/fmt.asm" as sfmt
import "std/toml.asm" as toml
import "std/hash/crc32c.asm" as crc32c
import "std/crypto/blake3.asm" as blake3
import "std/compress/lz4.asm" as lz4
import "../build/gen/toolkit/main.hydro.asm" as tk

org host.ORG_BASE

emit host.header_wx(entry=host._start, text_end=text_end, mem_end=mem_end)
emit host.start_main(entry_fn=tk.toolkit_main)

// Read-only data
emit crc32c.rodata
emit tk.rodata

// Code regions
emit cli.text
emit osfs.text
emit vm.text
emit sstr.text
emit smem.text
emit sfmt.text
emit toml.text
emit crc32c.text
emit blake3.text
emit lz4.text
emit tk.text

align host.PAGE_SIZE
text_end:
emit host.footer
mem_end:
