.PHONY: all clean check test server client toolkit test-m0 test-m1 test-m2 test-m3 test-m4 test-m5 test-m6 test-m7 test-m8 test-m9 test-m10 test-m11 test-m12 test-m13 test-m14 test-m15 test-m16 test-m17 test-m18 test-m19 test-m20 test-m21 test-m22 test-b1-sprites test-lumbridge-p2 test-correctness test-walk-pred test-combat-full test-skilling-full test-bifrost-core test-bifrost-world test-world-full test-live-chaos test-vapor-econ-world test-vapor-net-persist test-vapor-client-render test-vapor-chaos verify-cross-arch audit-release

ifeq ($(origin SAPPHIRE_ROOT), undefined)
  ifneq ($(wildcard $(HOME)/Projects/sapphire/sapphire),)
    SAPPHIRE_ROOT := $(HOME)/Projects/sapphire
  else
    SAPPHIRE_ROOT := $(HOME)/projects/sapphire
  endif
endif
SAPPHIRE      ?= $(SAPPHIRE_ROOT)/sapphire
HYDRO         ?= $(SAPPHIRE_ROOT)/hydro
STD_DIR       ?= $(SAPPHIRE_ROOT)/std

UNAME_S := $(shell uname -s)
UNAME_M := $(shell uname -m)
ifeq ($(UNAME_S),Darwin)
  ifeq ($(UNAME_M),arm64)
    HOST_ABI ?= darwin_a64
  else
    HOST_ABI ?= darwin_x64
  endif
  SIGN_FLAGS := --sign-macho
else ifeq ($(UNAME_M),x86_64)
  HOST_ABI ?= sysv_x64
  SIGN_FLAGS :=
else
  HOST_ABI ?= aapcs64
  SIGN_FLAGS :=
endif

CHECK_TARGETS       ?= sysv_x64,aapcs64,darwin_a64
CHECK_TARGETS_FULL  ?= sysv_x64,aapcs64,darwin_a64,darwin_x64,win64_a64
BUILD_DIR           := build/$(HOST_ABI)
GEN_DIR             := build/gen

HYDRO_CHECK_FLAGS := -S $(STD_DIR) -I . -I $(GEN_DIR) -I vendor/kahlua -I vendor/vapor
HYDRO_FLAGS       := -t portable $(HYDRO_CHECK_FLAGS)
SAPPHIRE_FLAGS    := -S $(STD_DIR) -I . -I $(GEN_DIR) -I vendor/kahlua -I vendor/vapor

all: server client toolkit

$(BUILD_DIR) $(GEN_DIR):
	@mkdir -p $@

# Pattern rule: compile any .hydro -> build/gen/<path>.hydro.asm
$(GEN_DIR)/%.hydro.asm: %.hydro | $(GEN_DIR)
	@mkdir -p $(dir $@)
	$(HYDRO) check $(HYDRO_CHECK_FLAGS) $<
	$(HYDRO) compile $(HYDRO_FLAGS) $< -o $@

# ---- Hydro Dependency Order (generated .hydro.asm imports) ----
$(GEN_DIR)/engine/world/pathfind.hydro.asm: $(GEN_DIR)/engine/world/collision.hydro.asm
$(GEN_DIR)/engine/sim/replay.hydro.asm: $(GEN_DIR)/engine/world/collision.hydro.asm $(GEN_DIR)/engine/world/pathfind.hydro.asm $(GEN_DIR)/engine/sim/prayer.hydro.asm
$(GEN_DIR)/render/raster3d.hydro.asm: render/raster_fast.asm $(GEN_DIR)/render/camera.hydro.asm $(GEN_DIR)/render/terrain.hydro.asm $(GEN_DIR)/common/rs578_cache.hydro.asm
$(GEN_DIR)/render/bf_render.hydro.asm: render/bf_shaders.asm $(GEN_DIR)/render/camera.hydro.asm
$(GEN_DIR)/render/bf_mesh.hydro.asm: $(GEN_DIR)/render/camera.hydro.asm $(GEN_DIR)/render/terrain.hydro.asm $(GEN_DIR)/common/rs578_cache.hydro.asm $(GEN_DIR)/common/vpak_loader.hydro.asm $(GEN_DIR)/render/skel_anim.hydro.asm $(GEN_DIR)/render/raster3d.hydro.asm $(GEN_DIR)/client/cache_assets.hydro.asm $(GEN_DIR)/client/vpak_scene.hydro.asm $(GEN_DIR)/render/bf_render.hydro.asm
$(GEN_DIR)/tests/test_bifrost_core.hydro.asm: $(GEN_DIR)/render/camera.hydro.asm $(GEN_DIR)/render/bf_render.hydro.asm
$(GEN_DIR)/tests/test_bifrost_world.hydro.asm: $(GEN_DIR)/render/camera.hydro.asm $(GEN_DIR)/render/terrain.hydro.asm $(GEN_DIR)/common/rs578_cache.hydro.asm $(GEN_DIR)/render/raster3d.hydro.asm $(GEN_DIR)/client/cache_assets.hydro.asm $(GEN_DIR)/client/vpak_scene.hydro.asm $(GEN_DIR)/render/bf_render.hydro.asm $(GEN_DIR)/render/bf_mesh.hydro.asm
$(GEN_DIR)/audio/rs_synth.hydro.asm: $(GEN_DIR)/render/camera.hydro.asm
$(GEN_DIR)/audio/rs_midi.hydro.asm: $(GEN_DIR)/common/rpak.hydro.asm $(GEN_DIR)/common/vpak_loader.hydro.asm $(GEN_DIR)/audio/rs_synth.hydro.asm
$(GEN_DIR)/client/audio_host.hydro.asm: $(GEN_DIR)/audio/mixer.hydro.asm
$(GEN_DIR)/client/audio_bank.hydro.asm: $(GEN_DIR)/common/rpak.hydro.asm $(GEN_DIR)/common/vpak_loader.hydro.asm $(GEN_DIR)/audio/mixer.hydro.asm $(GEN_DIR)/audio/rs_synth.hydro.asm $(GEN_DIR)/audio/rs_midi.hydro.asm $(GEN_DIR)/client/audio_host.hydro.asm
$(GEN_DIR)/client/audio_worker.hydro.asm: $(GEN_DIR)/common/vpak_loader.hydro.asm $(GEN_DIR)/audio/mixer.hydro.asm $(GEN_DIR)/client/audio_host.hydro.asm $(GEN_DIR)/client/audio_bank.hydro.asm
$(GEN_DIR)/client/net_client.hydro.asm: $(GEN_DIR)/net/proto.hydro.asm $(GEN_DIR)/net/sync.hydro.asm
$(GEN_DIR)/client/walk_pred.hydro.asm: $(GEN_DIR)/engine/world/collision.hydro.asm $(GEN_DIR)/engine/world/pathfind.hydro.asm $(GEN_DIR)/net/proto.hydro.asm $(GEN_DIR)/client/net_client.hydro.asm
$(GEN_DIR)/client/cache_assets.hydro.asm: $(GEN_DIR)/common/rs578_cache.hydro.asm $(GEN_DIR)/render/raster3d.hydro.asm $(GEN_DIR)/render/sw_fb.hydro.asm $(GEN_DIR)/render/terrain.hydro.asm
$(GEN_DIR)/client/ui_views.hydro.asm: $(GEN_DIR)/common/rs578_cache.hydro.asm $(GEN_DIR)/render/sw_fb.hydro.asm $(GEN_DIR)/client/net_client.hydro.asm $(GEN_DIR)/client/cache_assets.hydro.asm $(GEN_DIR)/engine/sim/era2009.hydro.asm $(GEN_DIR)/engine/sim/skilling.hydro.asm
$(GEN_DIR)/client/vfx.hydro.asm: $(GEN_DIR)/render/sw_fb.hydro.asm $(GEN_DIR)/render/camera.hydro.asm $(GEN_DIR)/render/terrain.hydro.asm $(GEN_DIR)/render/raster3d.hydro.asm $(GEN_DIR)/client/cache_assets.hydro.asm
$(GEN_DIR)/render/skel_anim.hydro.asm: $(GEN_DIR)/common/rs578_cache.hydro.asm
$(GEN_DIR)/client/vpak_scene.hydro.asm: $(GEN_DIR)/common/rpak.hydro.asm $(GEN_DIR)/engine/world/collision.hydro.asm $(GEN_DIR)/common/vpak_loader.hydro.asm $(GEN_DIR)/common/rs578_cache.hydro.asm $(GEN_DIR)/render/skel_anim.hydro.asm $(GEN_DIR)/client/cache_assets.hydro.asm $(GEN_DIR)/render/terrain.hydro.asm $(GEN_DIR)/render/camera.hydro.asm $(GEN_DIR)/render/raster3d.hydro.asm
$(GEN_DIR)/client/char_create.hydro.asm: $(GEN_DIR)/common/rpak.hydro.asm $(GEN_DIR)/common/vpak_loader.hydro.asm $(GEN_DIR)/common/rs578_cache.hydro.asm $(GEN_DIR)/render/skel_anim.hydro.asm $(GEN_DIR)/render/sw_fb.hydro.asm $(GEN_DIR)/render/camera.hydro.asm $(GEN_DIR)/render/raster3d.hydro.asm $(GEN_DIR)/client/cache_assets.hydro.asm $(GEN_DIR)/client/vpak_scene.hydro.asm
$(GEN_DIR)/client/login_screen.hydro.asm: $(GEN_DIR)/common/rs578_cache.hydro.asm $(GEN_DIR)/render/sw_fb.hydro.asm $(GEN_DIR)/client/cache_assets.hydro.asm $(GEN_DIR)/client/vpak_scene.hydro.asm
$(GEN_DIR)/client/main.hydro.asm: $(GEN_DIR)/render/sw_fb.hydro.asm $(GEN_DIR)/render/camera.hydro.asm $(GEN_DIR)/render/terrain.hydro.asm $(GEN_DIR)/common/rs578_cache.hydro.asm $(GEN_DIR)/render/raster3d.hydro.asm $(GEN_DIR)/client/cache_assets.hydro.asm $(GEN_DIR)/render/kit_mesh.hydro.asm $(GEN_DIR)/client/input.hydro.asm $(GEN_DIR)/net/proto.hydro.asm $(GEN_DIR)/client/net_client.hydro.asm $(GEN_DIR)/client/walk_pred.hydro.asm $(GEN_DIR)/client/audio_host.hydro.asm $(GEN_DIR)/client/audio_bank.hydro.asm $(GEN_DIR)/client/audio_worker.hydro.asm $(GEN_DIR)/client/hud_panel.hydro.asm $(GEN_DIR)/client/ui_views.hydro.asm $(GEN_DIR)/client/char_create.hydro.asm $(GEN_DIR)/client/login_screen.hydro.asm $(GEN_DIR)/client/examine.hydro.asm $(GEN_DIR)/client/vfx.hydro.asm $(GEN_DIR)/engine/world/collision.hydro.asm $(GEN_DIR)/engine/world/pathfind.hydro.asm $(GEN_DIR)/common/vpak_loader.hydro.asm $(GEN_DIR)/client/vpak_scene.hydro.asm $(GEN_DIR)/render/bf_render.hydro.asm $(GEN_DIR)/render/bf_mesh.hydro.asm
$(GEN_DIR)/server/world.hydro.asm: $(GEN_DIR)/engine/world/collision.hydro.asm $(GEN_DIR)/engine/world/pathfind.hydro.asm $(GEN_DIR)/net/sync.hydro.asm
$(GEN_DIR)/engine/sim/skilling.hydro.asm: $(GEN_DIR)/engine/sim/era2009.hydro.asm
$(GEN_DIR)/server/gameplay.hydro.asm: $(GEN_DIR)/common/types.hydro.asm $(GEN_DIR)/common/content_loader.hydro.asm $(GEN_DIR)/server/persist.hydro.asm $(GEN_DIR)/engine/sim/xp.hydro.asm $(GEN_DIR)/engine/sim/container.hydro.asm $(GEN_DIR)/engine/sim/varp.hydro.asm $(GEN_DIR)/engine/sim/combat.hydro.asm $(GEN_DIR)/engine/sim/prayer.hydro.asm $(GEN_DIR)/engine/sim/farming.hydro.asm $(GEN_DIR)/engine/sim/pvp.hydro.asm $(GEN_DIR)/engine/sim/era2009.hydro.asm $(GEN_DIR)/engine/sim/skilling.hydro.asm $(GEN_DIR)/engine/econ/ge.hydro.asm $(GEN_DIR)/engine/npc/drops.hydro.asm $(GEN_DIR)/engine/npc/bosses.hydro.asm $(GEN_DIR)/server/world.hydro.asm
$(GEN_DIR)/common/vpak_loader.hydro.asm: $(GEN_DIR)/common/rpak.hydro.asm $(GEN_DIR)/engine/world/collision.hydro.asm
$(GEN_DIR)/server/region_vm.hydro.asm: script/host.asm
$(GEN_DIR)/server/reactor.hydro.asm: $(GEN_DIR)/common/types.hydro.asm $(GEN_DIR)/net/proto.hydro.asm $(GEN_DIR)/engine/sim/combat.hydro.asm $(GEN_DIR)/server/world.hydro.asm $(GEN_DIR)/server/gameplay.hydro.asm $(GEN_DIR)/server/quest_vm.hydro.asm $(GEN_DIR)/server/region_vm.hydro.asm $(GEN_DIR)/server/persist.hydro.asm $(GEN_DIR)/server/auth.hydro.asm $(GEN_DIR)/common/content_loader.hydro.asm
$(GEN_DIR)/common/content_loader.hydro.asm: $(GEN_DIR)/common/rpak.hydro.asm
$(GEN_DIR)/server/main.hydro.asm: $(GEN_DIR)/server/world.hydro.asm $(GEN_DIR)/server/gameplay.hydro.asm $(GEN_DIR)/server/quest_vm.hydro.asm $(GEN_DIR)/server/region_vm.hydro.asm $(GEN_DIR)/server/persist.hydro.asm $(GEN_DIR)/common/vpak_loader.hydro.asm $(GEN_DIR)/common/content_loader.hydro.asm $(GEN_DIR)/server/reactor.hydro.asm $(GEN_DIR)/net/proto.hydro.asm $(GEN_DIR)/net/sync.hydro.asm
$(GEN_DIR)/toolkit/packer.hydro.asm: $(GEN_DIR)/common/rpak.hydro.asm
$(GEN_DIR)/toolkit/main.hydro.asm: $(GEN_DIR)/common/rpak.hydro.asm $(GEN_DIR)/toolkit/packer.hydro.asm
$(GEN_DIR)/tests/test_multiplayer_m10.hydro.asm: $(GEN_DIR)/server/world.hydro.asm $(GEN_DIR)/server/reactor.hydro.asm $(GEN_DIR)/client/net_client.hydro.asm
$(GEN_DIR)/tests/test_gameplay_m11.hydro.asm: $(GEN_DIR)/server/world.hydro.asm $(GEN_DIR)/server/gameplay.hydro.asm $(GEN_DIR)/server/quest_vm.hydro.asm $(GEN_DIR)/server/persist.hydro.asm $(GEN_DIR)/server/reactor.hydro.asm $(GEN_DIR)/client/net_client.hydro.asm
$(GEN_DIR)/tests/test_content_m12.hydro.asm: $(GEN_DIR)/common/rpak.hydro.asm $(GEN_DIR)/common/content_loader.hydro.asm $(GEN_DIR)/toolkit/packer.hydro.asm $(GEN_DIR)/server/quest_vm.hydro.asm
$(GEN_DIR)/tests/test_client_m13.hydro.asm: $(GEN_DIR)/audio/mixer.hydro.asm $(GEN_DIR)/client/audio_host.hydro.asm $(GEN_DIR)/render/kit_mesh.hydro.asm $(GEN_DIR)/client/hud_panel.hydro.asm
$(GEN_DIR)/tests/test_compliance_m14.hydro.asm: $(GEN_DIR)/engine/sim/era2009.hydro.asm
$(GEN_DIR)/tests/test_playable_m15.hydro.asm: $(GEN_DIR)/common/content_loader.hydro.asm $(GEN_DIR)/toolkit/packer.hydro.asm $(GEN_DIR)/render/sw_fb.hydro.asm $(GEN_DIR)/server/world.hydro.asm $(GEN_DIR)/server/gameplay.hydro.asm $(GEN_DIR)/server/quest_vm.hydro.asm $(GEN_DIR)/server/persist.hydro.asm $(GEN_DIR)/server/reactor.hydro.asm $(GEN_DIR)/client/net_client.hydro.asm
$(GEN_DIR)/tests/test_render_m16.hydro.asm: $(GEN_DIR)/render/kit_mesh.hydro.asm $(GEN_DIR)/render/terrain.hydro.asm $(GEN_DIR)/common/rpak.hydro.asm $(GEN_DIR)/toolkit/packer.hydro.asm
$(GEN_DIR)/tests/test_hardening_m17.hydro.asm: $(GEN_DIR)/server/auth.hydro.asm $(GEN_DIR)/server/spatial.hydro.asm $(GEN_DIR)/server/world.hydro.asm $(GEN_DIR)/server/gameplay.hydro.asm $(GEN_DIR)/server/quest_vm.hydro.asm $(GEN_DIR)/server/persist.hydro.asm $(GEN_DIR)/server/reactor.hydro.asm $(GEN_DIR)/client/net_client.hydro.asm $(GEN_DIR)/engine/sim/xp.hydro.asm
$(GEN_DIR)/common/rs578_cache.hydro.asm: $(GEN_DIR)/render/terrain.hydro.asm
$(GEN_DIR)/tests/test_gameplay_m18.hydro.asm: $(GEN_DIR)/common/rpak.hydro.asm $(GEN_DIR)/toolkit/packer.hydro.asm $(GEN_DIR)/engine/sim/era2009.hydro.asm $(GEN_DIR)/engine/sim/skilling.hydro.asm $(GEN_DIR)/server/world.hydro.asm $(GEN_DIR)/server/gameplay.hydro.asm $(GEN_DIR)/server/quest_vm.hydro.asm $(GEN_DIR)/server/persist.hydro.asm $(GEN_DIR)/server/reactor.hydro.asm $(GEN_DIR)/client/net_client.hydro.asm
$(GEN_DIR)/tests/test_rs578_m19.hydro.asm: $(GEN_DIR)/common/rs578_cache.hydro.asm $(GEN_DIR)/render/terrain.hydro.asm
$(GEN_DIR)/tests/test_render_m20.hydro.asm: $(GEN_DIR)/common/rs578_cache.hydro.asm $(GEN_DIR)/render/camera.hydro.asm $(GEN_DIR)/render/terrain.hydro.asm $(GEN_DIR)/render/raster3d.hydro.asm $(GEN_DIR)/render/sw_fb.hydro.asm $(GEN_DIR)/client/cache_assets.hydro.asm
$(GEN_DIR)/tests/test_ui_m21.hydro.asm: $(GEN_DIR)/render/sw_fb.hydro.asm $(GEN_DIR)/client/ui_views.hydro.asm $(GEN_DIR)/client/cache_assets.hydro.asm $(GEN_DIR)/client/net_client.hydro.asm $(GEN_DIR)/server/world.hydro.asm $(GEN_DIR)/server/gameplay.hydro.asm $(GEN_DIR)/server/reactor.hydro.asm
$(GEN_DIR)/tests/test_vfx_m22.hydro.asm: $(GEN_DIR)/render/sw_fb.hydro.asm $(GEN_DIR)/render/camera.hydro.asm $(GEN_DIR)/render/terrain.hydro.asm $(GEN_DIR)/render/raster3d.hydro.asm $(GEN_DIR)/client/vfx.hydro.asm $(GEN_DIR)/audio/mixer.hydro.asm $(GEN_DIR)/client/audio_host.hydro.asm
$(GEN_DIR)/tests/test_b1_sprites.hydro.asm: $(GEN_DIR)/common/rs578_cache.hydro.asm $(GEN_DIR)/render/terrain.hydro.asm
$(GEN_DIR)/tests/test_lumbridge_p2.hydro.asm: $(GEN_DIR)/common/rpak.hydro.asm $(GEN_DIR)/common/vpak_loader.hydro.asm $(GEN_DIR)/common/content_loader.hydro.asm $(GEN_DIR)/toolkit/packer.hydro.asm $(GEN_DIR)/engine/world/collision.hydro.asm $(GEN_DIR)/engine/world/pathfind.hydro.asm $(GEN_DIR)/server/world.hydro.asm $(GEN_DIR)/server/gameplay.hydro.asm $(GEN_DIR)/server/quest_vm.hydro.asm $(GEN_DIR)/server/region_vm.hydro.asm $(GEN_DIR)/server/persist.hydro.asm $(GEN_DIR)/server/reactor.hydro.asm $(GEN_DIR)/client/net_client.hydro.asm
$(GEN_DIR)/tests/test_correctness_pass.hydro.asm: $(GEN_DIR)/engine/world/collision.hydro.asm $(GEN_DIR)/net/proto.hydro.asm $(GEN_DIR)/server/world.hydro.asm $(GEN_DIR)/server/gameplay.hydro.asm $(GEN_DIR)/server/reactor.hydro.asm $(GEN_DIR)/render/sw_fb.hydro.asm $(GEN_DIR)/common/rs578_cache.hydro.asm $(GEN_DIR)/client/cache_assets.hydro.asm $(GEN_DIR)/client/input.hydro.asm $(GEN_DIR)/client/net_client.hydro.asm
$(GEN_DIR)/tests/test_world_full.hydro.asm: $(GEN_DIR)/common/types.hydro.asm $(GEN_DIR)/common/rpak.hydro.asm $(GEN_DIR)/common/vpak_loader.hydro.asm $(GEN_DIR)/engine/world/collision.hydro.asm $(GEN_DIR)/engine/world/pathfind.hydro.asm $(GEN_DIR)/server/world.hydro.asm $(GEN_DIR)/server/gameplay.hydro.asm $(GEN_DIR)/server/persist.hydro.asm $(GEN_DIR)/server/reactor.hydro.asm $(GEN_DIR)/client/net_client.hydro.asm
$(GEN_DIR)/tests/test_walk_pred.hydro.asm: $(GEN_DIR)/engine/world/collision.hydro.asm $(GEN_DIR)/engine/world/pathfind.hydro.asm $(GEN_DIR)/net/proto.hydro.asm $(GEN_DIR)/server/world.hydro.asm $(GEN_DIR)/server/gameplay.hydro.asm $(GEN_DIR)/server/reactor.hydro.asm $(GEN_DIR)/client/net_client.hydro.asm $(GEN_DIR)/client/walk_pred.hydro.asm
$(GEN_DIR)/tests/test_combat_full.hydro.asm: $(GEN_DIR)/engine/world/collision.hydro.asm $(GEN_DIR)/engine/world/pathfind.hydro.asm $(GEN_DIR)/engine/sim/combat.hydro.asm $(GEN_DIR)/engine/sim/prayer.hydro.asm $(GEN_DIR)/engine/sim/skilling.hydro.asm $(GEN_DIR)/net/proto.hydro.asm $(GEN_DIR)/server/world.hydro.asm $(GEN_DIR)/server/gameplay.hydro.asm $(GEN_DIR)/server/reactor.hydro.asm $(GEN_DIR)/client/net_client.hydro.asm $(GEN_DIR)/client/walk_pred.hydro.asm
$(GEN_DIR)/tests/test_skilling_full.hydro.asm: $(GEN_DIR)/engine/world/collision.hydro.asm $(GEN_DIR)/engine/sim/farming.hydro.asm $(GEN_DIR)/engine/sim/skilling.hydro.asm $(GEN_DIR)/net/proto.hydro.asm $(GEN_DIR)/server/world.hydro.asm $(GEN_DIR)/server/gameplay.hydro.asm $(GEN_DIR)/server/reactor.hydro.asm $(GEN_DIR)/render/sw_fb.hydro.asm $(GEN_DIR)/client/net_client.hydro.asm $(GEN_DIR)/client/ui_views.hydro.asm
$(GEN_DIR)/tests/test_live_chaos_driver.hydro.asm: $(GEN_DIR)/net/proto.hydro.asm $(GEN_DIR)/net/sync.hydro.asm $(GEN_DIR)/server/auth.hydro.asm $(GEN_DIR)/client/net_client.hydro.asm
$(GEN_DIR)/tests/test_vapor_client_render.hydro.asm: $(GEN_DIR)/net/proto.hydro.asm $(GEN_DIR)/net/sync.hydro.asm $(GEN_DIR)/client/net_client.hydro.asm $(GEN_DIR)/audio/mixer.hydro.asm $(GEN_DIR)/render/camera.hydro.asm $(GEN_DIR)/render/terrain.hydro.asm $(GEN_DIR)/render/raster3d.hydro.asm $(GEN_DIR)/render/sw_fb.hydro.asm $(GEN_DIR)/common/rpak.hydro.asm $(GEN_DIR)/common/rs578_cache.hydro.asm $(GEN_DIR)/client/cache_assets.hydro.asm
$(GEN_DIR)/tests/test_vapor_econ_world.hydro.asm: $(GEN_DIR)/engine/world/collision.hydro.asm $(GEN_DIR)/engine/world/pathfind.hydro.asm $(GEN_DIR)/server/world.hydro.asm $(GEN_DIR)/server/gameplay.hydro.asm $(GEN_DIR)/server/reactor.hydro.asm $(GEN_DIR)/server/persist.hydro.asm
$(GEN_DIR)/tests/test_vapor_net_persist.hydro.asm: $(GEN_DIR)/net/proto.hydro.asm $(GEN_DIR)/net/sync.hydro.asm $(GEN_DIR)/server/world.hydro.asm $(GEN_DIR)/server/gameplay.hydro.asm $(GEN_DIR)/server/reactor.hydro.asm $(GEN_DIR)/server/persist.hydro.asm $(GEN_DIR)/server/auth.hydro.asm $(GEN_DIR)/client/net_client.hydro.asm

# ---- Executables & Modules ----
SERVER_HYDRO  := common/types.hydro common/rpak.hydro common/vpak_loader.hydro common/content_loader.hydro engine/sim/xp.hydro engine/sim/container.hydro engine/sim/varp.hydro engine/sim/combat.hydro engine/sim/prayer.hydro engine/sim/farming.hydro engine/sim/pvp.hydro engine/sim/replay.hydro engine/sim/era2009.hydro engine/sim/skilling.hydro engine/econ/ge.hydro engine/npc/drops.hydro engine/npc/bosses.hydro engine/world/collision.hydro engine/world/pathfind.hydro net/proto.hydro net/sync.hydro server/world.hydro server/gameplay.hydro server/quest_vm.hydro server/region_vm.hydro server/persist.hydro server/auth.hydro server/spatial.hydro server/reactor.hydro server/main.hydro
TOOLKIT_HYDRO := common/types.hydro common/rpak.hydro toolkit/packer.hydro toolkit/main.hydro
CLIENT_HYDRO  := common/types.hydro common/rpak.hydro engine/sim/era2009.hydro engine/sim/skilling.hydro engine/world/collision.hydro engine/world/pathfind.hydro common/vpak_loader.hydro common/rs578_cache.hydro render/skel_anim.hydro audio/mixer.hydro audio/rs_synth.hydro audio/rs_midi.hydro render/sw_fb.hydro render/camera.hydro render/terrain.hydro render/raster3d.hydro client/cache_assets.hydro client/vpak_scene.hydro render/bf_render.hydro render/bf_mesh.hydro render/kit_mesh.hydro net/proto.hydro net/sync.hydro client/input.hydro client/net_client.hydro client/walk_pred.hydro client/audio_host.hydro client/audio_bank.hydro client/audio_worker.hydro client/hud_panel.hydro client/ui_views.hydro client/char_create.hydro client/login_screen.hydro client/examine.hydro client/vfx.hydro client/main.hydro

SERVER_GEN  := $(patsubst %.hydro,$(GEN_DIR)/%.hydro.asm,$(SERVER_HYDRO))
TOOLKIT_GEN := $(patsubst %.hydro,$(GEN_DIR)/%.hydro.asm,$(TOOLKIT_HYDRO))
CLIENT_GEN  := $(patsubst %.hydro,$(GEN_DIR)/%.hydro.asm,$(CLIENT_HYDRO))

server: $(BUILD_DIR)/voidscape-server
$(BUILD_DIR)/voidscape-server: server/spine.asm script/host.asm common/crash.asm net/nb_send.asm $(SERVER_GEN) | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) server/spine.asm -o $@ -m $@.map
	@chmod +x $@

toolkit: $(BUILD_DIR)/voidscape-toolkit
$(BUILD_DIR)/voidscape-toolkit: toolkit/spine.asm $(TOOLKIT_GEN) | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) toolkit/spine.asm -o $@ -m $@.map
	@chmod +x $@

client: $(BUILD_DIR)/voidscape-client
$(BUILD_DIR)/voidscape-client: client/spine.asm render/rhi.asm render/bf_shaders.asm render/raster_fast.asm render/shaders/world.asm script/host.asm $(CLIENT_GEN) | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) client/spine.asm -o $@ -m $@.map
	@chmod +x $@

# ---- Static Contract, Lint & Format Checks ----
check: $(SERVER_GEN) $(TOOLKIT_GEN) $(CLIENT_GEN) $(GEN_DIR)/engine/sim/era2009.hydro.asm $(GEN_DIR)/common/rs578_cache.hydro.asm $(GEN_DIR)/render/bf_render.hydro.asm $(GEN_DIR)/render/bf_mesh.hydro.asm $(GEN_DIR)/tests/test_multiplayer_m10.hydro.asm $(GEN_DIR)/tests/test_gameplay_m11.hydro.asm $(GEN_DIR)/tests/test_content_m12.hydro.asm $(GEN_DIR)/tests/test_client_m13.hydro.asm $(GEN_DIR)/tests/test_compliance_m14.hydro.asm $(GEN_DIR)/tests/test_playable_m15.hydro.asm $(GEN_DIR)/tests/test_render_m16.hydro.asm $(GEN_DIR)/tests/test_hardening_m17.hydro.asm $(GEN_DIR)/tests/test_gameplay_m18.hydro.asm $(GEN_DIR)/tests/test_rs578_m19.hydro.asm $(GEN_DIR)/tests/test_render_m20.hydro.asm $(GEN_DIR)/tests/test_ui_m21.hydro.asm $(GEN_DIR)/tests/test_vfx_m22.hydro.asm $(GEN_DIR)/tests/test_b1_sprites.hydro.asm $(GEN_DIR)/tests/test_lumbridge_p2.hydro.asm $(GEN_DIR)/tests/test_correctness_pass.hydro.asm $(GEN_DIR)/tests/test_walk_pred.hydro.asm $(GEN_DIR)/tests/test_combat_full.hydro.asm $(GEN_DIR)/tests/test_skilling_full.hydro.asm $(GEN_DIR)/tests/test_bifrost_core.hydro.asm $(GEN_DIR)/tests/test_bifrost_world.hydro.asm $(GEN_DIR)/tests/test_world_full.hydro.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts --lint --fmt --pin-safe $(SAPPHIRE_FLAGS) common/crash.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts --lint --fmt --pin-safe $(SAPPHIRE_FLAGS) net/nb_send.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts --lint --fmt --pin-safe $(SAPPHIRE_FLAGS) script/host.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts --lint --fmt --pin-safe $(SAPPHIRE_FLAGS) render/rhi.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts --lint --fmt --pin-safe $(SAPPHIRE_FLAGS) render/bf_shaders.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts --lint --fmt --pin-safe $(SAPPHIRE_FLAGS) render/raster_fast.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --lint --fmt $(SAPPHIRE_FLAGS) render/shaders/world.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts --lint --fmt $(SAPPHIRE_FLAGS) tests/test_common_m0.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts $(SAPPHIRE_FLAGS) tests/test_kahlua_m0.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts $(SAPPHIRE_FLAGS) tests/test_render_m1.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts $(SAPPHIRE_FLAGS) tests/test_shaders_m1.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts $(SAPPHIRE_FLAGS) tests/test_pathfind_m2.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts $(SAPPHIRE_FLAGS) tests/test_net_m2.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts $(SAPPHIRE_FLAGS) tests/test_loopback_m2.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts $(SAPPHIRE_FLAGS) tests/test_rpak_m3.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts --lint --fmt $(SAPPHIRE_FLAGS) tests/test_input_m4.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts $(SAPPHIRE_FLAGS) tests/test_sim_m5.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts $(SAPPHIRE_FLAGS) tests/test_combat_m6.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts $(SAPPHIRE_FLAGS) tests/test_econ_farm_m7.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts $(SAPPHIRE_FLAGS) tests/test_bosses_m7.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts $(SAPPHIRE_FLAGS) tests/test_audio_pvp_m8.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts $(SAPPHIRE_FLAGS) tests/test_soak_m9.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts $(SAPPHIRE_FLAGS) tests/test_multiplayer_m10.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts $(SAPPHIRE_FLAGS) tests/test_gameplay_m11.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts $(SAPPHIRE_FLAGS) tests/test_content_m12.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts $(SAPPHIRE_FLAGS) tests/test_client_m13.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts $(SAPPHIRE_FLAGS) tests/test_compliance_m14.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts $(SAPPHIRE_FLAGS) tests/test_playable_m15.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts $(SAPPHIRE_FLAGS) tests/test_render_m16.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts $(SAPPHIRE_FLAGS) tests/test_hardening_m17.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts $(SAPPHIRE_FLAGS) tests/test_gameplay_m18.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts $(SAPPHIRE_FLAGS) tests/test_rs578_m19.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts $(SAPPHIRE_FLAGS) tests/test_render_m20.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts $(SAPPHIRE_FLAGS) tests/test_ui_m21.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts $(SAPPHIRE_FLAGS) tests/test_vfx_m22.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts $(SAPPHIRE_FLAGS) tests/test_b1_sprites.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts $(SAPPHIRE_FLAGS) tests/test_lumbridge_p2.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts $(SAPPHIRE_FLAGS) tests/test_correctness_pass.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts $(SAPPHIRE_FLAGS) tests/test_walk_pred.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts $(SAPPHIRE_FLAGS) tests/test_combat_full.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts $(SAPPHIRE_FLAGS) tests/test_skilling_full.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts $(SAPPHIRE_FLAGS) tests/test_bifrost_core.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts $(SAPPHIRE_FLAGS) tests/test_bifrost_world.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS) --contracts $(SAPPHIRE_FLAGS) tests/test_world_full.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS_FULL) --contracts $(SAPPHIRE_FLAGS) server/spine.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS_FULL) --contracts $(SAPPHIRE_FLAGS) toolkit/spine.asm
	$(SAPPHIRE) check --target $(CHECK_TARGETS_FULL) --contracts $(SAPPHIRE_FLAGS) client/spine.asm

# ---- Milestone Test Binaries ----
$(BUILD_DIR)/test_common_m0: tests/test_common_m0.asm $(GEN_DIR)/common/types.hydro.asm $(GEN_DIR)/engine/sim/xp.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_common_m0.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_kahlua_m0: tests/test_kahlua_m0.asm script/host.asm $(GEN_DIR)/common/types.hydro.asm $(GEN_DIR)/engine/sim/xp.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_kahlua_m0.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_render_m1: tests/test_render_m1.asm $(GEN_DIR)/render/camera.hydro.asm $(GEN_DIR)/render/terrain.hydro.asm $(GEN_DIR)/render/raster3d.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_render_m1.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_shaders_m1: tests/test_shaders_m1.asm render/shaders/world.asm render/rhi.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_shaders_m1.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_pathfind_m2: tests/test_pathfind_m2.asm $(GEN_DIR)/engine/world/collision.hydro.asm $(GEN_DIR)/engine/world/pathfind.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_pathfind_m2.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_net_m2: tests/test_net_m2.asm $(GEN_DIR)/net/proto.hydro.asm $(GEN_DIR)/net/sync.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_net_m2.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_loopback_m2: tests/test_loopback_m2.asm $(SERVER_GEN) | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_loopback_m2.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_rpak_m3: tests/test_rpak_m3.asm $(GEN_DIR)/common/rpak.hydro.asm $(GEN_DIR)/toolkit/packer.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_rpak_m3.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_input_m4: tests/test_input_m4.asm $(GEN_DIR)/client/input.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_input_m4.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_sim_m5: tests/test_sim_m5.asm $(GEN_DIR)/engine/sim/container.hydro.asm $(GEN_DIR)/engine/sim/varp.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_sim_m5.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_combat_m6: tests/test_combat_m6.asm $(GEN_DIR)/engine/sim/combat.hydro.asm $(GEN_DIR)/engine/sim/prayer.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_combat_m6.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_econ_farm_m7: tests/test_econ_farm_m7.asm $(GEN_DIR)/engine/econ/ge.hydro.asm $(GEN_DIR)/engine/sim/farming.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_econ_farm_m7.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_bosses_m7: tests/test_bosses_m7.asm $(GEN_DIR)/engine/npc/drops.hydro.asm $(GEN_DIR)/engine/npc/bosses.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_bosses_m7.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_audio_pvp_m8: tests/test_audio_pvp_m8.asm $(GEN_DIR)/audio/mixer.hydro.asm $(GEN_DIR)/engine/sim/pvp.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_audio_pvp_m8.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_soak_m9: tests/test_soak_m9.asm $(GEN_DIR)/engine/sim/replay.hydro.asm $(GEN_DIR)/engine/world/collision.hydro.asm $(GEN_DIR)/engine/world/pathfind.hydro.asm $(GEN_DIR)/engine/sim/prayer.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_soak_m9.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_multiplayer_m10: tests/test_multiplayer_m10.asm $(GEN_DIR)/tests/test_multiplayer_m10.hydro.asm $(SERVER_GEN) $(GEN_DIR)/client/net_client.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_multiplayer_m10.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_gameplay_m11: tests/test_gameplay_m11.asm $(GEN_DIR)/tests/test_gameplay_m11.hydro.asm $(SERVER_GEN) $(GEN_DIR)/client/net_client.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_gameplay_m11.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_content_m12: tests/test_content_m12.asm $(GEN_DIR)/tests/test_content_m12.hydro.asm $(GEN_DIR)/common/rpak.hydro.asm $(GEN_DIR)/common/content_loader.hydro.asm $(GEN_DIR)/toolkit/packer.hydro.asm $(GEN_DIR)/server/quest_vm.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_content_m12.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_client_m13: tests/test_client_m13.asm $(GEN_DIR)/tests/test_client_m13.hydro.asm $(GEN_DIR)/audio/mixer.hydro.asm $(GEN_DIR)/client/audio_host.hydro.asm $(GEN_DIR)/render/kit_mesh.hydro.asm $(GEN_DIR)/client/hud_panel.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_client_m13.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_compliance_m14: tests/test_compliance_m14.asm $(GEN_DIR)/tests/test_compliance_m14.hydro.asm $(GEN_DIR)/engine/sim/era2009.hydro.asm common/crash.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_compliance_m14.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_playable_m15: tests/test_playable_m15.asm $(GEN_DIR)/tests/test_playable_m15.hydro.asm $(SERVER_GEN) $(GEN_DIR)/toolkit/packer.hydro.asm $(GEN_DIR)/render/sw_fb.hydro.asm $(GEN_DIR)/client/net_client.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_playable_m15.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_render_m16: tests/test_render_m16.asm $(GEN_DIR)/tests/test_render_m16.hydro.asm render/rhi.asm render/shaders/world.asm $(GEN_DIR)/render/kit_mesh.hydro.asm $(GEN_DIR)/render/terrain.hydro.asm $(GEN_DIR)/common/rpak.hydro.asm $(GEN_DIR)/toolkit/packer.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_render_m16.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_hardening_m17: tests/test_hardening_m17.asm $(GEN_DIR)/tests/test_hardening_m17.hydro.asm $(SERVER_GEN) $(GEN_DIR)/client/net_client.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_hardening_m17.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_gameplay_m18: tests/test_gameplay_m18.asm $(GEN_DIR)/tests/test_gameplay_m18.hydro.asm $(SERVER_GEN) $(GEN_DIR)/toolkit/packer.hydro.asm $(GEN_DIR)/client/net_client.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_gameplay_m18.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_rs578_m19: tests/test_rs578_m19.asm $(GEN_DIR)/tests/test_rs578_m19.hydro.asm $(GEN_DIR)/common/rs578_cache.hydro.asm $(GEN_DIR)/render/terrain.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_rs578_m19.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_render_m20: tests/test_render_m20.asm $(GEN_DIR)/tests/test_render_m20.hydro.asm $(GEN_DIR)/common/rs578_cache.hydro.asm $(GEN_DIR)/render/camera.hydro.asm $(GEN_DIR)/render/terrain.hydro.asm $(GEN_DIR)/render/raster3d.hydro.asm $(GEN_DIR)/render/sw_fb.hydro.asm $(GEN_DIR)/client/cache_assets.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_render_m20.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_ui_m21: tests/test_ui_m21.asm $(GEN_DIR)/tests/test_ui_m21.hydro.asm $(SERVER_GEN) $(GEN_DIR)/common/rs578_cache.hydro.asm $(GEN_DIR)/render/camera.hydro.asm $(GEN_DIR)/render/terrain.hydro.asm $(GEN_DIR)/render/raster3d.hydro.asm $(GEN_DIR)/render/sw_fb.hydro.asm $(GEN_DIR)/client/cache_assets.hydro.asm $(GEN_DIR)/client/net_client.hydro.asm $(GEN_DIR)/client/ui_views.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_ui_m21.asm -o $@
	@chmod +x $@

$(GEN_DIR)/tests/test_audio_578.hydro.asm: $(GEN_DIR)/common/vpak_loader.hydro.asm $(GEN_DIR)/audio/mixer.hydro.asm $(GEN_DIR)/audio/rs_synth.hydro.asm $(GEN_DIR)/audio/rs_midi.hydro.asm $(GEN_DIR)/client/audio_host.hydro.asm $(GEN_DIR)/client/audio_bank.hydro.asm
$(BUILD_DIR)/idx14-adpcm: tools/idx14_adpcm.asm $(GEN_DIR)/tools/idx14_adpcm.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tools/idx14_adpcm.asm -o $@
	@chmod +x $@
idx14-adpcm: $(BUILD_DIR)/idx14-adpcm

$(BUILD_DIR)/test_audio_578: tests/test_audio_578.asm $(GEN_DIR)/tests/test_audio_578.hydro.asm $(GEN_DIR)/render/camera.hydro.asm $(GEN_DIR)/engine/world/collision.hydro.asm $(GEN_DIR)/common/rpak.hydro.asm $(GEN_DIR)/common/vpak_loader.hydro.asm $(GEN_DIR)/audio/mixer.hydro.asm $(GEN_DIR)/audio/rs_synth.hydro.asm $(GEN_DIR)/audio/rs_midi.hydro.asm $(GEN_DIR)/client/audio_host.hydro.asm $(GEN_DIR)/client/audio_bank.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_audio_578.asm -o $@
	@chmod +x $@
test-audio-578: $(BUILD_DIR)/test_audio_578
	$(BUILD_DIR)/test_audio_578

$(BUILD_DIR)/test_vfx_m22: tests/test_vfx_m22.asm $(GEN_DIR)/tests/test_vfx_m22.hydro.asm $(GEN_DIR)/common/rs578_cache.hydro.asm $(GEN_DIR)/render/sw_fb.hydro.asm $(GEN_DIR)/render/camera.hydro.asm $(GEN_DIR)/render/terrain.hydro.asm $(GEN_DIR)/render/raster3d.hydro.asm $(GEN_DIR)/client/cache_assets.hydro.asm $(GEN_DIR)/client/vfx.hydro.asm $(GEN_DIR)/audio/mixer.hydro.asm $(GEN_DIR)/client/audio_host.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_vfx_m22.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_b1_sprites: tests/test_b1_sprites.asm $(GEN_DIR)/tests/test_b1_sprites.hydro.asm $(GEN_DIR)/common/rs578_cache.hydro.asm $(GEN_DIR)/render/terrain.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_b1_sprites.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_lumbridge_p2: tests/test_lumbridge_p2.asm $(GEN_DIR)/tests/test_lumbridge_p2.hydro.asm $(SERVER_GEN) $(GEN_DIR)/toolkit/packer.hydro.asm $(GEN_DIR)/client/net_client.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_lumbridge_p2.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_correctness_pass: tests/test_correctness_pass.asm $(GEN_DIR)/tests/test_correctness_pass.hydro.asm $(SERVER_GEN) $(GEN_DIR)/common/rs578_cache.hydro.asm $(GEN_DIR)/render/camera.hydro.asm $(GEN_DIR)/render/terrain.hydro.asm $(GEN_DIR)/render/raster3d.hydro.asm $(GEN_DIR)/render/sw_fb.hydro.asm $(GEN_DIR)/client/cache_assets.hydro.asm $(GEN_DIR)/client/input.hydro.asm $(GEN_DIR)/client/net_client.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_correctness_pass.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_walk_pred: tests/test_walk_pred.asm $(GEN_DIR)/tests/test_walk_pred.hydro.asm $(SERVER_GEN) $(GEN_DIR)/client/net_client.hydro.asm $(GEN_DIR)/client/walk_pred.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_walk_pred.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_combat_full: tests/test_combat_full.asm $(GEN_DIR)/tests/test_combat_full.hydro.asm $(SERVER_GEN) $(GEN_DIR)/client/net_client.hydro.asm $(GEN_DIR)/client/walk_pred.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_combat_full.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_skilling_full: tests/test_skilling_full.asm $(GEN_DIR)/tests/test_skilling_full.hydro.asm $(SERVER_GEN) $(GEN_DIR)/common/rs578_cache.hydro.asm $(GEN_DIR)/render/camera.hydro.asm $(GEN_DIR)/render/terrain.hydro.asm $(GEN_DIR)/render/raster3d.hydro.asm $(GEN_DIR)/render/sw_fb.hydro.asm $(GEN_DIR)/client/cache_assets.hydro.asm $(GEN_DIR)/client/net_client.hydro.asm $(GEN_DIR)/client/ui_views.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_skilling_full.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_bifrost_core: tests/test_bifrost_core.asm $(GEN_DIR)/tests/test_bifrost_core.hydro.asm render/bf_shaders.asm $(GEN_DIR)/render/camera.hydro.asm $(GEN_DIR)/render/bf_render.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_bifrost_core.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_bifrost_world: tests/test_bifrost_world.asm $(GEN_DIR)/tests/test_bifrost_world.hydro.asm render/bf_shaders.asm render/raster_fast.asm $(GEN_DIR)/render/camera.hydro.asm $(GEN_DIR)/render/terrain.hydro.asm $(GEN_DIR)/common/rs578_cache.hydro.asm $(GEN_DIR)/render/skel_anim.hydro.asm $(GEN_DIR)/render/sw_fb.hydro.asm $(GEN_DIR)/render/raster3d.hydro.asm $(GEN_DIR)/client/cache_assets.hydro.asm $(GEN_DIR)/client/vpak_scene.hydro.asm $(GEN_DIR)/render/bf_render.hydro.asm $(GEN_DIR)/render/bf_mesh.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_bifrost_world.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_world_full: tests/test_world_full.asm $(GEN_DIR)/tests/test_world_full.hydro.asm $(SERVER_GEN) $(GEN_DIR)/client/net_client.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_world_full.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_live_chaos_driver: tests/test_live_chaos_driver.asm $(GEN_DIR)/tests/test_live_chaos_driver.hydro.asm $(GEN_DIR)/net/proto.hydro.asm $(GEN_DIR)/net/sync.hydro.asm $(GEN_DIR)/server/auth.hydro.asm $(GEN_DIR)/client/net_client.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_live_chaos_driver.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_vapor_client_render: tests/test_vapor_client_render.asm $(GEN_DIR)/tests/test_vapor_client_render.hydro.asm $(GEN_DIR)/net/proto.hydro.asm $(GEN_DIR)/net/sync.hydro.asm $(GEN_DIR)/client/net_client.hydro.asm $(GEN_DIR)/audio/mixer.hydro.asm $(GEN_DIR)/render/camera.hydro.asm $(GEN_DIR)/render/terrain.hydro.asm $(GEN_DIR)/render/raster3d.hydro.asm $(GEN_DIR)/render/sw_fb.hydro.asm $(GEN_DIR)/common/rpak.hydro.asm $(GEN_DIR)/common/rs578_cache.hydro.asm $(GEN_DIR)/client/cache_assets.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_vapor_client_render.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_vapor_econ_world: tests/test_vapor_econ_world.asm $(GEN_DIR)/tests/test_vapor_econ_world.hydro.asm $(SERVER_GEN) | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_vapor_econ_world.asm -o $@
	@chmod +x $@

$(BUILD_DIR)/test_vapor_net_persist: tests/test_vapor_net_persist.asm $(GEN_DIR)/tests/test_vapor_net_persist.hydro.asm $(SERVER_GEN) $(GEN_DIR)/client/net_client.hydro.asm | $(BUILD_DIR)
	$(SAPPHIRE) build --target $(HOST_ABI) $(SIGN_FLAGS) $(SAPPHIRE_FLAGS) tests/test_vapor_net_persist.asm -o $@
	@chmod +x $@

test-m0: all $(BUILD_DIR)/test_common_m0 $(BUILD_DIR)/test_kahlua_m0
	$(BUILD_DIR)/test_common_m0
	$(BUILD_DIR)/test_kahlua_m0
	$(BUILD_DIR)/voidscape-toolkit --version
	$(BUILD_DIR)/voidscape-toolkit validate content/manifest.toml

test-m1: client $(BUILD_DIR)/test_render_m1 $(BUILD_DIR)/test_shaders_m1
	$(BUILD_DIR)/test_render_m1
	$(BUILD_DIR)/test_shaders_m1
	$(BUILD_DIR)/voidscape-client --version
	$(BUILD_DIR)/voidscape-client --headless-smoke

test-m2: server $(BUILD_DIR)/test_pathfind_m2 $(BUILD_DIR)/test_net_m2 $(BUILD_DIR)/test_loopback_m2
	$(BUILD_DIR)/test_pathfind_m2
	$(BUILD_DIR)/test_net_m2
	$(BUILD_DIR)/test_loopback_m2
	$(BUILD_DIR)/voidscape-server --smoke

test-m3: toolkit $(BUILD_DIR)/test_rpak_m3
	$(BUILD_DIR)/test_rpak_m3
	$(BUILD_DIR)/voidscape-toolkit watch-smoke content

test-m4: $(BUILD_DIR)/test_input_m4
	$(BUILD_DIR)/test_input_m4

test-m5: $(BUILD_DIR)/test_sim_m5
	$(BUILD_DIR)/test_sim_m5

test-m6: $(BUILD_DIR)/test_combat_m6
	$(BUILD_DIR)/test_combat_m6

test-m7: $(BUILD_DIR)/test_econ_farm_m7 $(BUILD_DIR)/test_bosses_m7
	$(BUILD_DIR)/test_econ_farm_m7
	$(BUILD_DIR)/test_bosses_m7

test-m8: $(BUILD_DIR)/test_audio_pvp_m8
	$(BUILD_DIR)/test_audio_pvp_m8

test-m9: client $(BUILD_DIR)/test_soak_m9
	$(BUILD_DIR)/test_soak_m9

test-m10: server client $(BUILD_DIR)/test_multiplayer_m10
	$(BUILD_DIR)/test_multiplayer_m10

test-m11: server client $(BUILD_DIR)/test_gameplay_m11
	$(BUILD_DIR)/test_gameplay_m11

test-m12: server toolkit $(BUILD_DIR)/test_content_m12
	$(BUILD_DIR)/test_content_m12

test-m13: client $(BUILD_DIR)/test_client_m13
	$(BUILD_DIR)/test_client_m13
	$(BUILD_DIR)/voidscape-client --selftest-audio-soak

test-m14: $(BUILD_DIR)/test_compliance_m14
	$(BUILD_DIR)/test_compliance_m14

test-m15: server client $(BUILD_DIR)/test_playable_m15
	$(BUILD_DIR)/test_playable_m15

test-m16: client toolkit $(BUILD_DIR)/test_render_m16
	$(BUILD_DIR)/test_render_m16

test-m17: server client $(BUILD_DIR)/test_hardening_m17
	$(BUILD_DIR)/test_hardening_m17

test-m18: server client toolkit $(BUILD_DIR)/test_gameplay_m18
	$(BUILD_DIR)/test_gameplay_m18

test-m19: $(BUILD_DIR)/test_rs578_m19
	$(BUILD_DIR)/test_rs578_m19

test-m20: client $(BUILD_DIR)/test_render_m20
	$(BUILD_DIR)/test_render_m20

test-m21: server client $(BUILD_DIR)/test_ui_m21
	$(BUILD_DIR)/test_ui_m21

test-m22: client $(BUILD_DIR)/test_vfx_m22
	$(BUILD_DIR)/test_vfx_m22

test-b1-sprites: $(BUILD_DIR)/test_b1_sprites
	$(BUILD_DIR)/test_b1_sprites

test-lumbridge-p2: server $(BUILD_DIR)/test_lumbridge_p2
	$(BUILD_DIR)/test_lumbridge_p2

test-correctness: server client $(BUILD_DIR)/test_correctness_pass
	$(BUILD_DIR)/test_correctness_pass

test-walk-pred: server client $(BUILD_DIR)/test_walk_pred
	$(BUILD_DIR)/test_walk_pred

test-combat-full: server client $(BUILD_DIR)/test_combat_full
	$(BUILD_DIR)/test_combat_full

test-skilling-full: server client $(BUILD_DIR)/test_skilling_full
	$(BUILD_DIR)/test_skilling_full

test-bifrost-core: $(BUILD_DIR)/test_bifrost_core
	$(BUILD_DIR)/test_bifrost_core

test-bifrost-world: $(BUILD_DIR)/test_bifrost_world
	$(BUILD_DIR)/test_bifrost_world

test-world-full: $(BUILD_DIR)/test_world_full
	$(BUILD_DIR)/test_world_full

test-live-chaos: server client $(BUILD_DIR)/test_live_chaos_driver
	python3 scripts/chaos_live_suite.py

test-vapor-client-render: $(BUILD_DIR)/test_vapor_client_render
	$(BUILD_DIR)/test_vapor_client_render

test-vapor-econ-world: $(BUILD_DIR)/test_vapor_econ_world
	$(BUILD_DIR)/test_vapor_econ_world

test-vapor-net-persist: $(BUILD_DIR)/test_vapor_net_persist
	$(BUILD_DIR)/test_vapor_net_persist

test-vapor-chaos: test-vapor-econ-world test-vapor-net-persist test-vapor-client-render test-live-chaos

verify-cross-arch: $(BUILD_DIR)/test_hardening_m17 $(BUILD_DIR)/test_soak_m9
	chmod +x scripts/verify_cross_arch.sh
	SAPPHIRE_ROOT=$(SAPPHIRE_ROOT) ./scripts/verify_cross_arch.sh

audit-release: $(SERVER_GEN) $(TOOLKIT_GEN) $(CLIENT_GEN) server/spine.asm client/spine.asm toolkit/spine.asm script/host.asm common/crash.asm net/nb_send.asm render/rhi.asm render/bf_shaders.asm render/raster_fast.asm render/shaders/world.asm
	@for tgt in sysv_x64 aapcs64 darwin_a64 darwin_x64 win64_a64; do \
		mkdir -p build/$$tgt; \
		sf=""; \
		if [ "$$tgt" = "darwin_a64" ] || [ "$$tgt" = "darwin_x64" ]; then sf="--sign-macho"; fi; \
		$(SAPPHIRE) build --target $$tgt $$sf $(SAPPHIRE_FLAGS) server/spine.asm -o build/$$tgt/voidscape-server -m build/$$tgt/voidscape-server.map || exit 1; \
		$(SAPPHIRE) build --target $$tgt $$sf $(SAPPHIRE_FLAGS) client/spine.asm -o build/$$tgt/voidscape-client -m build/$$tgt/voidscape-client.map || exit 1; \
		$(SAPPHIRE) build --target $$tgt $$sf $(SAPPHIRE_FLAGS) toolkit/spine.asm -o build/$$tgt/voidscape-toolkit -m build/$$tgt/voidscape-toolkit.map || exit 1; \
		if [ "$$tgt" != "win64_a64" ]; then chmod +x build/$$tgt/voidscape-server build/$$tgt/voidscape-client build/$$tgt/voidscape-toolkit; fi; \
		ls -lh build/$$tgt/voidscape-server build/$$tgt/voidscape-client build/$$tgt/voidscape-toolkit; \
	done

test: test-m0 test-m1 test-m2 test-m3 test-m4 test-m5 test-m6 test-m7 test-m8 test-m9 test-m10 test-m11 test-m12 test-m13 test-m14 test-m15 test-m16 test-m17 test-m18 test-m19 test-m20 test-m21 test-m22 test-b1-sprites test-lumbridge-p2 test-correctness test-walk-pred test-combat-full test-skilling-full test-bifrost-core test-bifrost-world test-world-full

clean:
	rm -rf build

# ---- Build 578 Content Conversion Pipeline ----
CACHE_DIR    ?= /tmp/opencode/rs578/cache
XTEAS_JSON   ?= /tmp/opencode/rs578/xteas.json
PRESET       ?= starter-3x3
PIPELINE_CFG ?= content/pipeline.toml
JOBS         ?= 4
DEFS_OUT_DIR ?= build/defs

.PHONY: cache-inventory assets export-defs

cache-inventory:
	python3 tools/convert_cache.py --inventory --config $(PIPELINE_CFG) --cache $(CACHE_DIR) --xteas $(XTEAS_JSON)

assets:
	python3 tools/convert_cache.py --config $(PIPELINE_CFG) --preset $(PRESET) --cache $(CACHE_DIR) --xteas $(XTEAS_JSON) --jobs $(JOBS)

export-defs:
	python3 tools/convert_cache.py --config $(PIPELINE_CFG) --preset $(PRESET) --cache $(CACHE_DIR) --xteas $(XTEAS_JSON) --export-defs $(DEFS_OUT_DIR)
