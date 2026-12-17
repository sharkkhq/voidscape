// server/spine.asm — Native Cross-OS Executable Spine for voidscape-server (Milestone M11)
// Builds natively across Linux, macOS, and Windows (PE32+).

import "std/cli.asm" as cli
import "std/os/fs.asm" as osfs
import "std/os/time.asm" as ostime
import "std/os/vm.asm" as vm
import "std/os/net.asm" as osnet
import "net/nb_send.asm" as nbsend
import "std/os/poll.asm" as poll
import "std/str.asm" as sstr
import "std/mem.asm" as smem
import "std/fmt.asm" as sfmt
import "std/toml.asm" as toml
import "std/hash/crc32c.asm" as crc32c
import "std/crypto/blake3.asm" as blake3
import "std/ds/hashmap.asm" as hm
import "std/compress/lz4.asm" as lz4
import "std/storage/wal.asm" as wal
import "std/storage/kkv.asm" as kkv
import "std/crypto/fe25519.asm" as fe
import "std/crypto/x25519.asm" as x25519
import "std/crypto/chacha20_poly1305.asm" as cc
import "std/crypto/sha256.asm" as sha
import "std/crypto/blake2b.asm" as blake2b
import "std/crypto/argon2.asm" as argon2
import "std/crypto/sha512.asm" as sha512
import "std/crypto/ed25519.asm" as ed25519
import "std/crypto/noise.asm" as noise
import "std/crypto/random.asm" as rng
import "std/enc/bitstream.asm" as bs
import "common/crash.asm" as crash
import "script/host.asm" as script_host
import "../build/gen/engine/sim/xp.hydro.asm" as xp
import "../build/gen/engine/sim/container.hydro.asm" as cont
import "../build/gen/engine/sim/varp.hydro.asm" as varp_mod
import "../build/gen/engine/sim/combat.hydro.asm" as combat
import "../build/gen/engine/sim/prayer.hydro.asm" as prayer
import "../build/gen/engine/sim/farming.hydro.asm" as farming
import "../build/gen/engine/sim/era2009.hydro.asm" as era
import "../build/gen/engine/sim/skilling.hydro.asm" as skilling
import "../build/gen/engine/econ/ge.hydro.asm" as ge
import "../build/gen/engine/npc/drops.hydro.asm" as drops
import "../build/gen/engine/npc/bosses.hydro.asm" as bosses
import "../build/gen/engine/world/collision.hydro.asm" as col
import "../build/gen/engine/world/pathfind.hydro.asm" as pathfind
import "../build/gen/net/proto.hydro.asm" as proto
import "../build/gen/net/sync.hydro.asm" as sync
import "../build/gen/server/world.hydro.asm" as world
import "../build/gen/server/gameplay.hydro.asm" as gameplay
import "../build/gen/server/quest_vm.hydro.asm" as qvm_mod
import "../build/gen/server/region_vm.hydro.asm" as region_vm
import "../build/gen/server/persist.hydro.asm" as persist
import "../build/gen/common/rpak.hydro.asm" as rpak
import "../build/gen/common/vpak_loader.hydro.asm" as vpak
import "../build/gen/common/content_loader.hydro.asm" as content
import "../build/gen/server/auth.hydro.asm" as auth
import "../build/gen/server/spatial.hydro.asm" as spatial
import "../build/gen/server/reactor.hydro.asm" as reactor
import "../build/gen/server/main.hydro.asm" as srv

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
			invoke osnet.init
			a0 = 0
			a1 = 0
			a2 = 0
			invoke srv.server_main
		end
		ret
	end

	emit cli.text
	emit osfs.text
	emit ostime.text
	emit vm.text
	emit vm.text_jit
	emit osnet.text
	emit nbsend.text
	emit poll.text
	emit sstr.text
	emit smem.text
	emit sfmt.text
	emit toml.text
	emit crc32c.text
	emit blake3.text
	emit hm.text
	emit lz4.text
	emit wal.text
	emit kkv.text
	emit fe.text
	emit x25519.text
	emit cc.text
	emit sha.text
	emit blake2b.text
	emit argon2.text
	emit sha512.text
	emit ed25519.text
	emit noise.text
	emit rng.text
	emit bs.text
	emit crash.text
	emit script_host.text
	emit xp.text
	emit cont.text
	emit varp_mod.text
	emit combat.text
	emit prayer.text
	emit farming.text
	emit era.text
	emit skilling.text
	emit ge.text
	emit drops.text
	emit bosses.text
	emit col.text
	emit pathfind.text
	emit proto.text
	emit sync.text
	emit world.text
	emit gameplay.text
	emit qvm_mod.text
	emit region_vm.text
	emit persist.text
	emit rpak.text
	emit vpak.text
	emit content.text
	emit auth.text
	emit spatial.text
	emit reactor.text
	emit srv.text

	align 0x1000
text_end:

rdata_start:
	emit crc32c.rodata
	emit sha512.rodata
	emit ed25519.rodata
	emit script_host.rodata
	emit world.rodata
	emit gameplay.rodata
	emit qvm_mod.rodata
	emit region_vm.rodata
	emit content.rodata
	emit reactor.rodata
	emit srv.rodata
	emit osfs.rdata
	emit ostime.rdata
	emit vm.rdata
	emit osnet.rdata
	emit nbsend.rdata
	emit poll.rdata
	emit rng.rdata
	align 8
iat_start:
	emit osfs.iat
	emit ostime.iat
	emit vm.iat
	emit osnet.iat
	emit nbsend.iat
	emit poll.iat
	emit rng.iat
iat_end:
	align 4
idt_start:
	emit osfs.idt
	emit ostime.idt
	emit vm.idt
	emit osnet.idt
	emit nbsend.idt
	emit poll.idt
	emit rng.idt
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
	emit host.start_main(entry_fn=srv.server_main)

	// Read-only data
	emit crc32c.rodata
	emit sha512.rodata
	emit ed25519.rodata
	emit script_host.rodata
	emit world.rodata
	emit gameplay.rodata
	emit qvm_mod.rodata
	emit region_vm.rodata
	emit content.rodata
	emit reactor.rodata
	emit srv.rodata

	// Code regions
	emit cli.text
	emit osfs.text
	emit ostime.text
	emit vm.text
	emit vm.text_jit
	emit osnet.text
	emit nbsend.text
	emit poll.text
	emit sstr.text
	emit smem.text
	emit sfmt.text
	emit toml.text
	emit crc32c.text
	emit blake3.text
	emit hm.text
	emit lz4.text
	emit wal.text
	emit kkv.text
	emit fe.text
	emit x25519.text
	emit cc.text
	emit sha.text
	emit blake2b.text
	emit argon2.text
	emit sha512.text
	emit ed25519.text
	emit noise.text
	emit rng.text
	emit bs.text
	emit crash.text
	emit script_host.text
	emit xp.text
	emit cont.text
	emit varp_mod.text
	emit combat.text
	emit prayer.text
	emit farming.text
	emit era.text
	emit skilling.text
	emit ge.text
	emit drops.text
	emit bosses.text
	emit col.text
	emit pathfind.text
	emit proto.text
	emit sync.text
	emit world.text
	emit gameplay.text
	emit qvm_mod.text
	emit region_vm.text
	emit persist.text
	emit rpak.text
	emit vpak.text
	emit content.text
	emit auth.text
	emit spatial.text
	emit reactor.text
	emit srv.text

	align host.PAGE_SIZE
text_end:
	emit host.footer
mem_end:
end
