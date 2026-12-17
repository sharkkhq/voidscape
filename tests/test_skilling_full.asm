// tests/test_skilling_full.asm — Native Spine for 8-Gate Live TCP/Noise_XX Skilling Integration Suite

import "std/host_exe.asm" as host
import "std/os/fs.asm" as osfs
import "std/os/time.asm" as ostime
import "std/os/vm.asm" as vm
import "std/os/net.asm" as osnet
import "net/nb_send.asm" as nbsend
import "std/os/poll.asm" as poll
import "std/str.asm" as sstr
import "std/mem.asm" as smem
import "std/toml.asm" as toml
import "std/hash/crc32.asm" as crc32
import "std/hash/crc32c.asm" as crc32c
import "std/crypto/blake3.asm" as blake3
import "std/ds/hashmap.asm" as hm
import "std/compress/lz4.asm" as lz4
import "std/compress/deflate.asm" as deflate
import "std/compress/gzip.asm" as gzip
import "std/compress/bzip2.asm" as bzip2
import "std/crypto/xtea.asm" as xtea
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
import "script/host.asm" as script_host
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
import "build/gen/net/proto.hydro.asm" as proto
import "build/gen/net/sync.hydro.asm" as sync
import "build/gen/server/world.hydro.asm" as world
import "build/gen/server/gameplay.hydro.asm" as gameplay
import "build/gen/server/quest_vm.hydro.asm" as qvm_mod
import "build/gen/server/region_vm.hydro.asm" as region_vm
import "build/gen/server/persist.hydro.asm" as persist
import "build/gen/server/auth.hydro.asm" as auth
import "build/gen/server/reactor.hydro.asm" as reactor
import "build/gen/render/sw_fb.hydro.asm" as swfb
import "build/gen/render/camera.hydro.asm" as cam_mod
import "build/gen/render/terrain.hydro.asm" as terrain
import "build/gen/common/rs578_cache.hydro.asm" as rs578
import "render/raster_fast.asm" as rfast
import "build/gen/render/raster3d.hydro.asm" as rast
import "build/gen/client/cache_assets.hydro.asm" as assets
import "build/gen/client/net_client.hydro.asm" as netc
import "build/gen/client/ui_views.hydro.asm" as uiviews
import "build/gen/tests/test_skilling_full.hydro.asm" as tmain

org host.ORG_BASE

emit host.header_wx(entry=host._start, text_end=text_end, mem_end=mem_end)
emit host.start_main(entry_fn=tmain.run_test)

emit crc32.rodata
emit crc32c.rodata
emit deflate.rodata
emit bzip2.rodata
emit sha512.rodata
emit ed25519.rodata
emit script_host.rodata
emit content.rodata
emit qvm_mod.rodata
emit region_vm.rodata

emit osfs.text
emit ostime.text
emit vm.text
emit vm.text_jit
emit osnet.text
emit nbsend.text
emit poll.text
emit sstr.text
emit smem.text
emit toml.text
emit crc32.text
emit crc32c.text
emit blake3.text
emit hm.text
emit lz4.text
emit deflate.text
emit gzip.text
emit bzip2.text
emit xtea.text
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
emit script_host.text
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
emit proto.text
emit sync.text
emit world.text
emit gameplay.text
emit qvm_mod.text
emit region_vm.text
emit persist.text
emit auth.text
emit reactor.text
emit world.rodata
	emit gameplay.rodata
	emit reactor.rodata
emit swfb.text
emit cam_mod.text
emit terrain.text
emit rs578.text
emit rs578.rodata
emit rfast.text
emit rast.text
emit assets.text
emit assets.rodata
emit netc.text
emit netc.rodata
emit uiviews.text
emit tmain.text
emit uiviews.rodata
emit tmain.rodata

align host.PAGE_SIZE
text_end:
emit host.footer
mem_end:
