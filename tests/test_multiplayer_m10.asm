// tests/test_multiplayer_m10.asm — Native Spine for Milestone M10 Multi-Client Integration Test

import "std/host_exe.asm" as host
import "std/os/fs.asm" as osfs
import "std/os/time.asm" as ostime
import "std/os/vm.asm" as vm
import "std/os/net.asm" as osnet
import "std/os/poll.asm" as poll
import "std/mem.asm" as smem
import "std/crypto/fe25519.asm" as fe
import "std/crypto/x25519.asm" as x25519
import "std/crypto/chacha20_poly1305.asm" as cc
import "std/crypto/sha256.asm" as sha
import "std/crypto/noise.asm" as noise
import "std/crypto/random.asm" as rng
import "std/enc/bitstream.asm" as bs
import "build/gen/engine/world/collision.hydro.asm" as col
import "build/gen/engine/world/pathfind.hydro.asm" as pathfind
import "build/gen/net/proto.hydro.asm" as proto
import "build/gen/net/sync.hydro.asm" as sync
import "build/gen/server/world.hydro.asm" as world
import "build/gen/server/reactor.hydro.asm" as reactor
import "build/gen/client/net_client.hydro.asm" as netc
import "build/gen/tests/test_multiplayer_m10.hydro.asm" as tmain

org host.ORG_BASE

emit host.header_wx(entry=host._start, text_end=text_end, mem_end=mem_end)
emit host.start_main(entry_fn=tmain.run_test)

emit reactor.rodata
emit netc.rodata
emit tmain.rodata

emit osfs.text
emit ostime.text
emit vm.text
emit osnet.text
emit poll.text
emit smem.text
emit fe.text
emit x25519.text
emit cc.text
emit sha.text
emit noise.text
emit rng.text
emit bs.text
emit col.text
emit pathfind.text
emit proto.text
emit sync.text
emit world.text
emit reactor.text
emit netc.text
emit tmain.text

align host.PAGE_SIZE
text_end:
emit host.footer
mem_end:
