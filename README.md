# Voidscape

An end-to-end 2009-era RuneScape (RS2 HD) custom game engine, arbitrary-resolution 3D/2D client, authoritative `600 ms` tick server, and platform-agnostic authoring toolkit — built from scratch in **Sapphire Assembly**, **Hydro**, and **Kahlua** (freestanding Lua 5.5 + dual-arch `W^X` JIT), with zero libc and zero external linker.

## Quick Start (`darwin_a64` / `sysv_x64` / `aapcs64`)

```bash
make all       # Build voidscape-server, voidscape-client, voidscape-toolkit
make check     # Hydro typecheck + Sapphire static contract proofs (5-ABI on all 3 binaries)
make test      # Build & execute all Milestone M0-M9 live native test suites (18 gates)
```

### Run the Binaries

```bash
# Arbitrary-resolution 3D desktop client (Lumbridge terrain, orbital camera, R32_UINT picking, 2009 HUD & context menu)
./build/sysv_x64/voidscape-client                                      # offline interactive
./build/sysv_x64/voidscape-client --connect 127.0.0.1:43594            # live Noise_XX multiplayer
./build/sysv_x64/voidscape-client --headless-smoke                     # 640x480, 1920x1080, 3440x1440
./build/sysv_x64/voidscape-client --selftest-audio-soak                # 65,536-frame 48 kHz CTX_RING_ONLY soak

# Authoritative 600ms tick server (multi-client Noise_XX reactor, Smart BFS, GPI/GNI sync, live combat/GE/Kahlua/KKV)
./build/sysv_x64/voidscape-server --smoke
./build/sysv_x64/voidscape-server --listen 43594 --rpak voidscape.rpak

# Platform-agnostic authoring toolkit (TOML v1.0, .rpak LZ4/CRC32C/BLAKE3, hot-reload watcher)
./build/sysv_x64/voidscape-toolkit validate content/manifest.toml
./build/sysv_x64/voidscape-toolkit pack voidscape.rpak
./build/sysv_x64/voidscape-toolkit inspect voidscape.rpak
./build/sysv_x64/voidscape-toolkit watch-smoke content
```

## Architecture & Specifications

- [`RUNESCAPE_2009_GAME_DESIGN_SPEC.md`](RUNESCAPE_2009_GAME_DESIGN_SPEC.md) — Canonical December 2009 RS2 HD gameplay design specification (`600 ms` tick, `1–99` Hitpoints, `24` skills, `138` max combat, Ancient Curses, Summoning, GE, 7 Diaries, bosses, minigames, verification matrix `T-01..T-18`).
- [`RS2009_ENGINE_ARCHITECTURE_SPEC.md`](RS2009_ENGINE_ARCHITECTURE_SPEC.md) — Custom engine, rendering, networking, Kahlua runtime, `.rpak` asset pipeline, authoring toolkit, and `M0`–`M9` build roadmap (`E-01..E-22`).

## Milestones Shipped (`m0` – `m14`)

| Tag | Milestone | Key Modules & Live Verification |
| :--- | :--- | :--- |
| **`m0`** | Workspace, Core RS2 Math & Kahlua `W^X` JIT | `common/types.hydro`, `engine/sim/xp.hydro`, `script/host.asm`, `test_common_m0`, `test_kahlua_m0` |
| **`m1`** | 3D Camera, 64×64 RS2 Terrain, `R32_UINT` Picking & GPU Shaders | `render/{camera,terrain,raster3d,sw_fb}.hydro`, `render/{rhi.asm,shaders/world.asm}` (`apple_msl`, `spirv10`, `amd_rdna2`, `adreno_a7xx`), `test_render_m1`, `test_shaders_m1` |
| **`m2`** | `600 ms` Server, Collision/BFS/Safespot & `Noise_XX` TCP Sync | `engine/world/{collision,pathfind}.hydro`, `net/{proto,sync}.hydro`, `server/{world,main}.hydro`, `test_pathfind_m2`, `test_net_m2`, `test_loopback_m2` |
| **`m3`** | `.rpak` Archive Compiler, Starter 2009 Content & File Watcher | `common/rpak.hydro`, `toolkit/packer.hydro`, `content/{manifest,items,npcs,quests}`, `test_rpak_m3` |
| **`m4`** | Authentic 2009 Input Router, Context Menu & Rotated Minimap | `client/input.hydro`, `test_input_m4` |
| **`m5`** | Atomic `ContainerTx` (Inv/Equip/Bank) & 2048-Varp/Varbit Engine | `engine/sim/{container,varp}.hydro`, `test_sim_m5` |
| **`m6`** | 2009 Combat Kernel (Claws/Turmoil/Brew/Recoil) & Prayer/Curses | `engine/sim/{combat,prayer}.hydro`, `test_combat_m6` |
| **`m7`** | GE `±5%` Matcher, Farming Clocks, Drop Tables & 2009 Bosses | `engine/econ/ge.hydro`, `engine/sim/farming.hydro`, `engine/npc/{drops,bosses}.hydro`, `test_econ_farm_m7`, `test_bosses_m7` |
| **`m8`** | 32-Voice Spatial Q15/Q16 Audio Mixer & 2009 PvP/BH/Gravestones | `audio/mixer.hydro`, `engine/sim/pvp.hydro`, `test_audio_pvp_m8` |
| **`m9`** | Deterministic `.rrec` Replay, `2K`-Player/`15K`-NPC Soak & Live Menu | `engine/sim/replay.hydro`, `client/main.hydro`, `test_soak_m9` (`~0.7 ms / tick` vs `600 ms` budget) |
| **`m10`** | Live Multi-Client `Noise_XX` Reactor & Client `600 ms` Interpolation | `server/reactor.hydro`, `client/net_client.hydro`, masked GPI/GNI sync, `test_multiplayer_m10` |
| **`m11`** | Live Gameplay Integration, Kahlua Quests & WAL/KKV Persistence | `server/{gameplay,quest_vm,persist}.hydro`, `C2S_ATTACK/PRAYER/EQUIP/BANK/GE`, `test_gameplay_m11` |
| **`m12`** | Runtime `.rpak` Loader, Reconciled Manifest & Fail-Closed Hot-Reload | `common/content_loader.hydro`, `--rpak` server flag, `content/manifest.toml`, `test_content_m12` |
| **`m13`** | Audio Host (`E-15`), `BonePose16`/`PlayerMeshCache` (`E-22`) & 14-Tab HUD (`T-12`) | `client/{audio_host,hud_panel}.hydro`, `render/kit_mesh.hydro`, World Map `755`, `test_client_m13` |
| **`m14`** | Full Dec 2009 Compliance (`T-13..T-18`), `common/crash.asm` & 5-Target Audit | `engine/sim/era2009.hydro`, `common/crash.asm`, `content/{magic,summoning,diaries}`, `test_compliance_m14`, `make audit-release` |
| **`m15`** | Playable Interactive Game Loop, 5×7 HUD Text & Live KKV Persistence | `render/sw_fb.hydro` (5×7 bitmap font), `--save-db`/`--account`, single-world session lease, interactive 14-tab HUD & hitsplats, `test_playable_m15` |
| **`m16`** | RHI Command Ring, Skeletal 3D Models & 4-Region World Streaming | `render/rhi.asm` (shader blobs + 256-slot `RhiCmdRing`), articulated `BonePose16` actors/weapons, Lumbridge/Draynor/Al Kharid/Varrock streaming, `test_render_m16` |
| **`m17`** | Production Hardening: Crypto Auth, `nb_send` `tx_buf`, 2K/15K Spatial Grid & Cross-Arch Parity | `server/{auth,spatial}.hydro` (Argon2id + Ed25519), `net/nb_send.asm`, `POLL_WRITE` backpressure, WAL fuzz, `test_hardening_m17`, `make verify-cross-arch` |
| **`m18`** | Live 2009 Skilling/Spells, 9-Chunk `.rpak` Pipeline & Final 5-Target Release | `engine/sim/skilling.hydro` (WC/Mine/Fish/Cook/FM/Smelt/Slayer/Ice Barrage/Vengeance), 9-chunk `.rpak`, `test_gameplay_m18`, `0.18.0 (m18)` |
| **`m19`** | Clean-Room RS2 Build 578 JS5 Cache Loader (`--cache`) | `common/rs578_cache.hydro` (gzip/bzip2 JS5, protocol-6 ref tables, 143 underlays/195 overlays, 4 real 2009 maps, `NEW23`/`OLD18` 3D models), `test_rs578_m19` |
| **`m20`** | Build 578 3D Mesh Rasterizer, Split-Quad Terrain & 3D Item Icons | `render/raster3d.hydro` (`render_rs578_model`, `render_rs578_icon`, `render_terrain_visible_pal`), `client/cache_assets.hydro`, 6-part Goblin, Cook 952t, Tree `1570`, `test_render_m20` |
| **`m21`** | Complete 14-Tab RS2 HD HUD, Modals, Live Cook & Build 578 World Map `755` | `client/ui_views.hydro` (all 14 tabs incl. 24 skills & Magic, Bank/GE/Dialogue modals), live Cook (`278`), Bank Booth (`1270`), Range (`12616`), `--token`, `test_ui_m21` |
| **`m22`** | Live 3D VFX (Projectiles, Ice Barrage Cube, Overhead Prayers) & Live Audio | `client/vfx.hydro`, live `client/audio_host.hydro` region music & SFX, `test_vfx_m22`, `voidscape-client 0.22.0 (m22)`, 5-target release audit |
