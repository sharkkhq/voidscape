// tests/test_client_m13.asm — Native Spine for Milestone M13 Client Presentation, Audio & Mesh Cache Test

import "std/host_exe.asm" as host
import "std/os/fs.asm" as osfs
import "std/os/vm.asm" as vm
import "std/os/audio.asm" as os_audio
import "client/pulse_audio.asm" as pulse_audio
import "std/mem.asm" as smem
import "build/gen/audio/mixer.hydro.asm" as mixer_mod
import "build/gen/client/audio_host.hydro.asm" as audio_host
import "build/gen/render/kit_mesh.hydro.asm" as kit_mesh
import "build/gen/client/hud_panel.hydro.asm" as hud_panel
import "build/gen/tests/test_client_m13.hydro.asm" as tmain

org host.ORG_BASE

emit host.header_wx(entry=host._start, text_end=text_end, mem_end=mem_end)
emit host.start_main(entry_fn=tmain.run_test)

if_abi linux
	emit os_audio.rodata
	emit pulse_audio.rodata
end
emit tmain.rodata

emit osfs.text
emit vm.text
emit os_audio.text
emit pulse_audio.text
emit smem.text
emit mixer_mod.text
emit audio_host.text
emit kit_mesh.text
emit hud_panel.text
emit tmain.text

align host.PAGE_SIZE
text_end:
emit host.footer
mem_end:
