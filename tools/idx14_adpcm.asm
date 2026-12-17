// tools/idx14_adpcm.asm — Standalone Build 578 idx 14 Vorbis -> IMA-ADPCM Transcoder Spine

import "std/host_exe.asm" as host
import "std/os/fs.asm" as osfs
import "std/os/vm.asm" as vm
import "std/mem.asm" as smem
import "std/enc/bitstream.asm" as bs
import "std/math_f64_bits.asm" as fb
import "std/audio/ogg.asm" as ogg
import "std/audio/vorbis.asm" as vorbis
import "build/gen/tools/idx14_adpcm.hydro.asm" as tmain

org host.ORG_BASE

emit host.header_wx(entry=host._start, text_end=text_end, mem_end=mem_end)
emit host.start_main(entry_fn=tmain.run_main)

emit ogg.rodata
emit vorbis.rodata
emit tmain.rodata

emit osfs.text
emit vm.text
emit smem.text
emit bs.text
emit fb.text
emit ogg.text
emit vorbis.text
emit tmain.text

align host.PAGE_SIZE
text_end:
emit host.footer
mem_end:
