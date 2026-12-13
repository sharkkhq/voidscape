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
./build/$(uname -s | tr A-Z a-z)_$(uname -m)/voidscape-client          # or build/darwin_a64/voidscape-client
./build/darwin_a64/voidscape-client --headless-smoke                   # 640x480, 1920x1080, 3440x1440

# Authoritative 600ms tick server (Noise_XX crypto, Smart BFS, GPI/GNI sync, cross-OS WAL)
./build/darwin_a64/voidscape-server --smoke
./build/darwin_a64/voidscape-server --listen 43594

# Platform-agnostic authoring toolkit (TOML v1.0, .rpak LZ4/CRC32C/BLAKE3, hot-reload watcher)
./build/darwin_a64/voidscape-toolkit validate content/manifest.toml
./build/darwin_a64/voidscape-toolkit pack voidscape.rpak
./build/darwin_a64/voidscape-toolkit inspect voidscape.rpak
./build/darwin_a64/voidscape-toolkit watch-smoke content
```

## Architecture & Specifications

- [`RUNESCAPE_2009_GAME_DESIGN_SPEC.md`](RUNESCAPE_2009_GAME_DESIGN_SPEC.md) — Canonical December 2009 RS2 HD gameplay design specification (`600 ms` tick, `1–99` Hitpoints, `24` skills, `138` max combat, Ancient Curses, Summoning, GE, 7 Diaries, bosses, minigames, verification matrix `T-01..T-18`).
- [`RS2009_ENGINE_ARCHITECTURE_SPEC.md`](RS2009_ENGINE_ARCHITECTURE_SPEC.md) — Custom engine, rendering, networking, Kahlua runtime, `.rpak` asset pipeline, authoring toolkit, and `M0`–`M9` build roadmap (`E-01..E-22`).

## Milestones Shipped (`m0` – `m9`)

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
| **`m9`** | Deterministic `.rrec` Replay, `2K`-Player/`15K`-NPC Soak & Live Menu | `engine/sim/replay.hydro`, `client/main.hydro`, `test_soak_m9` (`~1–2 ms / tick` vs `600 ms` budget) |
