// toolkit/spine.asm — Native Cross-OS Executable Spine for voidscape-toolkit
// Builds natively across Linux, macOS, and Windows (PE32+).

import "std/cli.asm" as cli
import "std/os/fs.asm" as osfs
import "std/os/vm.asm" as vm
import "std/os/watch.asm" as watch
import "std/str.asm" as sstr
import "std/mem.asm" as smem
import "std/fmt.asm" as sfmt
import "std/toml.asm" as toml
import "std/hash/crc32c.asm" as crc32c
import "std/crypto/blake3.asm" as blake3
import "std/compress/lz4.asm" as lz4
import "../build/gen/common/rpak.hydro.asm" as rpak
import "../build/gen/toolkit/packer.hydro.asm" as packer
import "../build/gen/toolkit/main.hydro.asm" as tk

if_abi win64
	import "std/pe64_exe.asm" as pe_exe
	import "std/abi/pe64.asm" as pe

	org 0
	emit pe_exe.headers(machine=pe.PE_HOST_MACHINE, entry=_start, text_start=text_start, text_end=text_end, rdata_start=rdata_start, rdata_end=rdata_end, data_start=data_start, data_vsize=0x1000, import_rva=idt_start, import_size=idt_end - idt_start, iat_rva=iat_start, iat_size=iat_end - iat_start)

text_start:
	contract _start
		inputs    none
		outputs   abi.ret0
		clobbers  abi.volatile, abi.lr, flags
		stack_net 0
	end

	align 4
_start:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2
		frame save abi.lr, outargs 32, align 16
			a0 = 0
			a1 = 0
			a2 = 0
			invoke tk.toolkit_main
		end
		ret
	end

	emit cli.text
	emit osfs.text
	emit vm.text
	emit watch.text
	emit sstr.text
	emit smem.text
	emit sfmt.text
	emit toml.text
	emit crc32c.text
	emit blake3.text
	emit lz4.text
	emit rpak.text
	emit packer.text
	emit tk.text

	align 0x1000
text_end:

rdata_start:
	emit crc32c.rodata
	emit packer.rodata
	emit tk.rodata
	emit osfs.rdata
	emit vm.rdata
	emit watch.rdata
	align 8
iat_start:
	emit osfs.iat
	emit vm.iat
	emit watch.iat
iat_end:
	align 4
idt_start:
	emit osfs.idt
	emit vm.idt
	emit watch.idt
	fill 20, 0
idt_end:
	align 0x1000
rdata_end:

data_start:
	fill 0x1000, 0

else
	import "std/host_exe.asm" as host

	org host.ORG_BASE

	emit host.header_wx(entry=host._start, text_end=text_end, mem_end=mem_end)
	emit host.start_main(entry_fn=tk.toolkit_main)

	// Read-only data
	emit crc32c.rodata
	emit packer.rodata
	emit tk.rodata

	// Code regions
	emit cli.text
	emit osfs.text
	emit vm.text
	emit watch.text
	emit sstr.text
	emit smem.text
	emit sfmt.text
	emit toml.text
	emit crc32c.text
	emit blake3.text
	emit lz4.text
	emit rpak.text
	emit packer.text
	emit tk.text

	align host.PAGE_SIZE
text_end:
	emit host.footer
mem_end:
end
