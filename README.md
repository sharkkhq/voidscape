# Voidscape

An end-to-end 2009-era RuneScape (RS2 HD) game engine, arbitrary-resolution 3D/2D client, authoritative 600ms tick server, and platform-agnostic authoring toolkit — built from scratch in **Sapphire Assembly**, **Hydro**, and **Kahlua** (freestanding Lua 5.5 + dual-arch JIT).

## Architecture & Specifications

- [`RUNESCAPE_2009_GAME_DESIGN_SPEC.md`](RUNESCAPE_2009_GAME_DESIGN_SPEC.md) — Canonical December 2009 RS2 HD gameplay design specification (`600 ms` tick, `1–99` Hitpoints, `24` skills, `138` max combat, Ancient Curses, Summoning, GE, 7 Diaries, bosses, minigames, verification matrix `T-01..T-18`).
- [`RS2009_ENGINE_ARCHITECTURE_SPEC.md`](RS2009_ENGINE_ARCHITECTURE_SPEC.md) — Custom engine, rendering, networking, Kahlua runtime, `.rpak` asset pipeline, authoring toolkit, and `M0`–`M9` build roadmap (`E-01..E-22`).

## Core Stack

- **Sapphire (`sharkkhq/sapphire`)** — Portable dual-arch (`x86_64` + `aarch64`) zero-libc assembly, 6-ABI `std/`, portable GPU shaders, machine-checked contracts, zero-linker executables (`std/host_exe.asm`).
- **Hydro** — Readable systems language compiling to byte-identical, contract-proven Sapphire `.asm`.
- **Kahlua (`sharkkhq/kahlua`)** — Freestanding Lua 5.5 VM + dual-arch `W^X` JIT with uncatchable instruction fuel metering, zero-copy external strings, and static typing for quests, boss AI, skills, minigames, and sandboxed UI widgets.

## Executables

- `voidscape-client` — Platform-agnostic arbitrary-resolution 3D/2D client (`Metal` / `Vulkan` / `D3D12` / `AMD RDNA` / `Adreno` + SIMD CPU fallback).
- `voidscape-server` — Deterministic single-threaded `600 ms` world server with `Noise_XX` networking, GPI/GNI sync, domain-isolated Kahlua JIT VMs, and crash-safe `WAL`/`KKV` storage.
- `voidscape-toolkit` — CLI + native WYSIWYG Studio for TOML/Lua content validation, `.rpak` compilation, live `< 200 ms` hot-reload, and headless bot verification.
