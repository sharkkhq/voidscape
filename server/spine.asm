// server/spine.asm — Native Cross-OS Executable Spine for voidscape-server
// Builds natively via std/host_exe.asm across all 6 ABIs (Linux, macOS, Windows).

import "std/host_exe.asm" as host
import "std/cli.asm" as cli
import "std/os/fs.asm" as osfs
import "std/os/time.asm" as ostime
import "std/str.asm" as sstr
import "std/mem.asm" as smem
import "std/fmt.asm" as sfmt
import "std/hash/crc32c.asm" as crc32c
import "std/storage/wal.asm" as wal
import "../build/gen/server/main.hydro.asm" as srv

org host.ORG_BASE

emit host.header_wx(entry=host._start, text_end=text_end, mem_end=mem_end)
emit host.start_main(entry_fn=srv.server_main)

// Read-only data
emit crc32c.rodata
emit srv.rodata

// Code regions
emit cli.text
emit osfs.text
emit ostime.text
emit sstr.text
emit smem.text
emit sfmt.text
emit crc32c.text
emit wal.text
emit srv.text

align host.PAGE_SIZE
text_end:
emit host.footer
mem_end:
