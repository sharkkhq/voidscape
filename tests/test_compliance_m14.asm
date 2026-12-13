// tests/test_compliance_m14.asm — Native Spine for Milestone M14 2009 Compliance & Crash Record Test

import "std/host_exe.asm" as host
import "std/os/fs.asm" as osfs
import "std/os/vm.asm" as vm
import "std/mem.asm" as smem
import "std/toml.asm" as toml
import "common/crash.asm" as crash
import "build/gen/engine/sim/era2009.hydro.asm" as era
import "build/gen/tests/test_compliance_m14.hydro.asm" as tmain

org host.ORG_BASE

emit host.header_wx(entry=host._start, text_end=text_end, mem_end=mem_end)
emit host.start_main(entry_fn=tmain.run_test)

emit tmain.rodata

emit osfs.text
emit vm.text
emit smem.text
emit toml.text
emit crash.text
emit era.text
emit tmain.text

align host.PAGE_SIZE
text_end:
	emit host.footer
mem_end:
