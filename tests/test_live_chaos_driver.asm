// tests/test_live_chaos_driver.asm — Native Spine for Live Protocol & Process Chaos Driver

import "std/host_exe.asm" as host
import "std/cli.asm" as cli
import "std/os/fs.asm" as osfs
import "std/os/time.asm" as ostime
import "std/os/vm.asm" as vm
import "std/os/net.asm" as osnet
import "std/str.asm" as sstr
import "std/mem.asm" as smem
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
import "build/gen/net/proto.hydro.asm" as proto
import "build/gen/net/sync.hydro.asm" as sync
import "build/gen/server/auth.hydro.asm" as auth
import "build/gen/client/net_client.hydro.asm" as netc
import "build/gen/tests/test_live_chaos_driver.hydro.asm" as tmain

org host.ORG_BASE

emit host.header_wx(entry=host._start, text_end=text_end, mem_end=mem_end)
emit host.start_main(entry_fn=tmain.driver_main)

emit sha512.rodata
emit ed25519.rodata
emit netc.rodata
emit tmain.rodata

emit cli.text
emit osfs.text
emit ostime.text
emit vm.text
emit osnet.text
emit sstr.text
emit smem.text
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
emit proto.text
emit sync.text
emit auth.text
emit netc.text
emit tmain.text

align host.PAGE_SIZE
text_end:
	emit host.footer
mem_end:
