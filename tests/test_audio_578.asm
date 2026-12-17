// tests/test_audio_578.asm — Native Spine for Build 578 Audio Engine Verification

import "std/host_exe.asm" as host
import "std/os/fs.asm" as osfs
import "std/os/vm.asm" as vm
import "std/os/audio.asm" as os_audio
import "client/pulse_audio.asm" as pulse_audio
import "std/mem.asm" as smem
import "std/hash/crc32c.asm" as crc32c
import "std/crypto/blake3.asm" as blake3
import "std/compress/lz4.asm" as lz4
import "build/gen/render/camera.hydro.asm" as cam_mod
import "build/gen/engine/world/collision.hydro.asm" as col
import "build/gen/common/rpak.hydro.asm" as rpak
import "build/gen/common/vpak_loader.hydro.asm" as vpak
import "build/gen/audio/mixer.hydro.asm" as mixer_mod
import "build/gen/audio/rs_synth.hydro.asm" as rs_synth
import "build/gen/audio/rs_midi.hydro.asm" as rs_midi
import "build/gen/client/audio_host.hydro.asm" as audio_host
import "build/gen/client/audio_bank.hydro.asm" as abank
import "build/gen/tests/test_audio_578.hydro.asm" as tmain

org host.ORG_BASE

emit host.header_wx(entry=host._start, text_end=text_end, mem_end=mem_end)
emit host.start_main(entry_fn=tmain.run_test)

if_abi linux
	emit os_audio.rodata
	emit pulse_audio.rodata
end
emit crc32c.rodata
emit tmain.rodata

emit osfs.text
emit vm.text
emit os_audio.text
emit pulse_audio.text
emit smem.text
emit crc32c.text
emit blake3.text
emit lz4.text
emit cam_mod.text
emit col.text
emit rpak.text
emit vpak.text
emit mixer_mod.text
emit rs_synth.text
emit rs_midi.text
emit audio_host.text
emit abank.text
emit tmain.text

align host.PAGE_SIZE
text_end:
emit host.footer
mem_end:
