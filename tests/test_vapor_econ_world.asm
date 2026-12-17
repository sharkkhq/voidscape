// tests/test_vapor_econ_world.asm — Native Spine for VAPOR Deterministic Chaos Suite #1
// Wires leaf vendor/vapor modules (never vapor/lib.asm) + Voidscape economy/combat/world modules.
// Populates PC-relative callback table via addr @t1, tmain.<fn> (zero relocations, W^X safe).

import "std/host_exe.asm" as host
import "std/os/fs.asm" as osfs
import "std/os/time.asm" as ostime
import "std/os/vm.asm" as vm
import "std/str.asm" as sstr
import "std/mem.asm" as smem
import "std/toml.asm" as toml
import "std/hash/crc32c.asm" as crc32c
import "std/crypto/blake3.asm" as blake3
import "std/ds/hashmap.asm" as hm
import "std/compress/lz4.asm" as lz4
import "std/storage/wal.asm" as wal
import "std/storage/kkv.asm" as kkv
import "std/enc/bitstream.asm" as bs

import "vapor/dispatch.asm" as vdisp
import "vapor/types.asm" as vtypes
import "vapor/net.asm" as vnet
import "vapor/storage.asm" as vsto
import "vapor/clock.asm" as vclk
import "vapor/coverage.asm" as vcov
import "vapor/engine.asm" as veng
import "vapor/scenario.asm" as vscn

import "build/gen/common/rpak.hydro.asm" as rpak
import "build/gen/common/content_loader.hydro.asm" as content
import "build/gen/engine/sim/xp.hydro.asm" as xp
import "build/gen/engine/sim/container.hydro.asm" as cont
import "build/gen/engine/sim/varp.hydro.asm" as varp_mod
import "build/gen/engine/sim/combat.hydro.asm" as combat
import "build/gen/engine/sim/prayer.hydro.asm" as prayer
import "build/gen/engine/sim/farming.hydro.asm" as farming
import "build/gen/engine/sim/era2009.hydro.asm" as era
import "build/gen/engine/sim/skilling.hydro.asm" as skilling
import "build/gen/engine/econ/ge.hydro.asm" as ge
import "build/gen/engine/npc/drops.hydro.asm" as drops
import "build/gen/engine/npc/bosses.hydro.asm" as bosses
import "build/gen/engine/world/collision.hydro.asm" as col
import "build/gen/engine/world/pathfind.hydro.asm" as pathfind
import "build/gen/net/sync.hydro.asm" as sync
import "build/gen/server/world.hydro.asm" as world
import "build/gen/server/persist.hydro.asm" as persist
import "build/gen/server/gameplay.hydro.asm" as gameplay
import "build/gen/tests/test_vapor_econ_world.hydro.asm" as tmain

org host.ORG_BASE

emit host.header_wx(entry=host._start, text_end=text_end, mem_end=mem_end)
emit host.start_main(entry_fn=host_main)

contract host_main
	inputs    none
	outputs   abi.ret0
	clobbers  abi.volatile, flags
	stack_net 0
end

align 16
host_main:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1
		let r0 @ abi.ret0
		let s_cb @ abi.s0, s_rc @ abi.s1
		let t1 @ abi.t1
		frame save abi.lr, abi.s0, abi.s1, align 16
			a0 = 4096
			invoke vm.alloc_rw
			if r0 == 0 then
				r0 = 1
			else
				s_cb := r0
				addr @t1, tmain.cap_apply_move
				mem64[s_cb + tmain.CbTable.apply_move_fn] = t1
				addr @t1, tmain.cap_step
				mem64[s_cb + tmain.CbTable.step_fn] = t1
				addr @t1, tmain.cap_check_inv
				mem64[s_cb + tmain.CbTable.check_inv_fn] = t1
				addr @t1, tmain.cap_snap_hash
				mem64[s_cb + tmain.CbTable.snap_hash_fn] = t1
				addr @t1, tmain.cap_reset
				mem64[s_cb + tmain.CbTable.reset_fn] = t1

				a0 := s_cb
				invoke tmain.run_test
				s_rc := r0

				a0 := s_cb
				a1 = 4096
				invoke vm.free
				r0 := s_rc
			end
		end
		ret
	end

emit crc32c.rodata
emit content.rodata
emit world.rodata
	emit gameplay.rodata
emit vscn.rodata
emit tmain.rodata

emit osfs.text
emit ostime.text
emit vm.text
emit sstr.text
emit smem.text
emit toml.text
emit crc32c.text
emit blake3.text
emit hm.text
emit lz4.text
emit wal.text
emit kkv.text
emit bs.text

emit vdisp.text
emit vtypes.text
emit vnet.text
emit vsto.text
emit vclk.text
emit vcov.text
emit veng.text
emit vscn.text

emit rpak.text
emit content.text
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
emit sync.text
emit world.text
emit persist.text
emit gameplay.text
emit tmain.text

align host.PAGE_SIZE
text_end:
	emit host.footer
mem_end:
