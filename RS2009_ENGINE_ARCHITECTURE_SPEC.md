# RS2009 Custom Engine, Rendering, Server & Toolkit Architecture Specification
### Built End-to-End in Sapphire Assembly · Hydro · Kahlua (Lua 5.5 + Dual-Arch JIT)

> **Companion Gameplay Spec:** `/Users/sky/Projects/rpg1/RUNESCAPE_2009_GAME_DESIGN_SPEC.md` (Canonical December 2009 RS2 HD / `600 ms` tick / `1–99` HP / `24` skills / `138` max combat / `T-01..T-18`).
> **Verified Toolchain Ground Truth:**
> - **Sapphire Assembly & `std/`:** `~/projects/sapphire` (dual-arch `x86_64` + `aarch64`, zero-libc, zero-linker ELF64/Mach-O/PE32+, portable GPU shaders, machine-checked `contract` proofs, `pin`-safety, Defogger).
> - **Hydro Systems Language:** `~/projects/sapphire/tools/hydro/` (Lua-aesthetic systems language lowering to byte-identical, contract-proven Sapphire `.asm`).
> - **Kahlua Scripting VM:** `sharkkhq/kahlua` (freestanding zero-libc Lua 5.5 VM + dual-arch `x86_64`/`aarch64` JIT written in Hydro & Sapphire assembly, caller-owned heap, uncatchable instruction fuel metering, zero-copy external strings, static typing).
> **Deliverables Specified:** Three platform-agnostic, zero-libc native executables sharing one core engine & asset pipeline:
> 1. **`rs2009-client`** — Arbitrary-resolution 3D/2D RS2 HD client (multi-backend GPU + SIMD CPU fallback, authentic 2009 input controls, HiDPI anchored HUD, Vorbis/WAV spatial audio).
> 2. **`rs2009-server`** — Authoritative `600 ms` deterministic world server (SoA fixed pools, `ClipFlagBits`/BFS/Dumb pathfinding, Noise_XX crypto, GPI/GNI sync, domain-isolated Kahlua JIT VMs, crash-safe WAL/KKV persistence).
> 3. **`rs2009-toolkit`** — Unified CLI + native WYSIWYG GUI Studio (`pack`, `validate`, `dev` live hot-reload, `bot-swarm`, 3D World/Region Editor, Quest/Varp Studio, Item/NPC/Combat Lab).

---

## Agent Quick-Reference: Architectural Laws

1. **Zero C/C++, Zero libc, Zero External Linker, Zero Hidden Allocations:** Every executable is assembled directly via `./hydro` + `./sapphire` using `std/{elf64,macho64,pe64}_exe.asm` and explicit `std/os/vm.asm` → `Arena` / `SlabPool` / `FreeList` / fixed Kahlua heap storage.
2. **Strict Three-Tier Language Split:**
   - **Sapphire `.asm`**: SIMD hot kernels, executable templates, OS syscalls/`dll_import`, lock-free primitives, portable `shader` lowering blocks, and Kahlua runtime/JIT hooks.
   - **Hydro `.hydro`**: Engine core, `600 ms` server simulation, combat/prayer/skilling/GE kernels, RHI host, UI layout solver, Noise_XX networking, `.rpak` compiler, and toolkit logic.
   - **Kahlua `.lua` (Lua 5.5 + typing)**: Quests, dialogues, boss phase state machines, skill recipes, minigames, triggers, cutscenes, and sandboxed client HUD widgets.
3. **Arbitrary Resolution First:** Support `640×480` through `8K+`, ultrawide (`21:9`, `32:9`), portrait/tiling WMs, and `1x–3x` HiDPI (`EV_RESIZE`) with pixel-exact `R32_UINT` picking, Hor+ vertical-FOV projection, and crisp `ttf`/`sdf`/9-slice anchored HUD — plus Classic `765×503` Fixed-Aspect mode.
4. **Authentic 2009 RuneScape Input Controls:** Exact left-click default action, right-click deterministic priority context menu (including higher-level `Attack` demotion below `Walk here`), 1-button mouse option, arrow-key + middle-mouse orbit camera, `F1–F5`/`F9–F11`/`Tab`/`Esc`, UTF-8 chat effects, and `4 px` drag-and-drop.
5. **Human-First, Git-Friendly Authoring:** Authors edit clean TOML (`content/**/*.toml`) + typed Kahlua Lua 5.5 (`*.lua`) + `.gltf`/`.kmat`/`.qoi`/`.ogg`; `rs2009-toolkit` validates 12 static linker passes, compiles zero-copy memory-mapped `.rpak` archives in `< 50 ms`, and hot-reloads live dev servers/clients in `< 200 ms`.
6. **Contract & Determinism Gates:** `0 violated, 0 unproven, 0 findings` under `sapphire check --contracts --lint --fmt --pin-safe`, byte-identical Hydro codegen across `x86_64` and `aarch64`, uncatchable Kahlua fuel + transactional rollback, WAL `kill -9` anti-duplication, and cross-arch `.rrec` replay identity.

---

## Master Table of Contents

- **Section 1: Workspace Architecture, Language Boundaries, Build Matrix, Memory Architecture & Verification Tooling**
  - `1.1` Repository Layout & `sapphire.toml` Package Manifest
  - `1.2` Three-Tier Language Boundary & FFI Contract Matrix
  - `1.3` Platform-Agnostic 6-Target Build Matrix (incl. `1.3.4` Cross-OS Adapter Matrix)
  - `1.4` Zero-`malloc` Deterministic Memory Architecture
  - `1.5` Static Contract Proofs, Linting & Defogger Workflow
- **Section 2: Rendering, GPU Render Graph, Arbitrary-Resolution Display & Audio Pipelines**
  - `2.1` Multi-Backend Render Hardware Interface (`render/rhi`: Single-Binary Runtime Dispatch + Bare-Metal `--gpu` Builds + SIMD CPU Fallback)
  - `2.2` Custom RS2 HD (2009) 3D Render Graph (7-Pass Per-Frame Pipeline, Portable Shaders, Skeletal `BonePose16` & 7-Part `PlayerMeshCache`)
  - `2.3` Arbitrary Resolution, Aspect Ratio & HiDPI Architecture
  - `2.4` Custom Platform-Agnostic Audio Pipeline (`audio/`: `std/os/audio.asm` + `SpscRing` + 32-Voice SIMD Mixer + Vorbis/WAV)
  - `2.5` Resource, Memory & Frame-Time Budgets
- **Section 3: Client Runtime, Input Control System & Arbitrary-Resolution UI Engine**
  - `3.1` Platform-Agnostic Client Main Loop & Tick-to-Frame Interpolation
  - `3.2` Exact 2009 RuneScape Input Control System (HiDPI Normalization, Rotated Minimap Unprojection, Picking, Context Menu, Camera, Chat, Drag-and-Drop)
  - `3.3` Arbitrary-Resolution Layout & UI Engine (`client/ui`: Fixed `548` vs Resizable `746`, `UiDrawCmd`, World Map `755`, Cutscene Camera & Sandboxed Kahlua UI)
- **Section 4: Server Simulation Engine (`server/tick`, `server/world`, `server/gameplay`, `server/store`)**
  - `4.1` Thread Ownership & Concurrency Architecture
  - `4.2` Authoritative 600ms Drift-Corrected Tick Engine (`server/tick`)
  - `4.3` Data-Oriented Entity Pools & Spatial Architecture (`server/world`: Generational Pools, `ClipFlagBits` & Zero-Alloc Pathfinding)
  - `4.4` Core Gameplay Engines: Hydro vs Kahlua Split & Deterministic Integer Arithmetic Policy
  - `4.5` Crash-Safe Durable Persistence (`server/store`: `econ.wal`, `players.kkv`, `world.kkv`, Async Group-Commit, Single-Session Lock)
- **Section 5: Kahlua Scripting Runtime, VM Partitioning, W^X JIT & Content Authoring**
  - `5.1` Exact Kahlua Embedding, Domain-Isolated VM Partitioning, W^X JIT Bridge & Zero-Reparse Callback Dispatch
  - `5.2` Fuel Metering, Sandboxing & Fault Isolation
  - `5.3` Complete Host Native API Surface (`native_id` Dispatch Table `100..899`)
  - `5.4` Lua 5.5 + Kahlua Typing Conventions for Content Authors (Quest, Boss AI, Skill Crafting, Client HUD Widget)
  - `5.5` Zero-Downtime Hot-Reload Architecture (Dev & Toolkit Mode)
- **Section 6: Networking, Wire Protocol, Security & Asset Streaming (`net/*`)**
  - `6.1` Platform-Agnostic Async Network Reactor (`net/reactor`)
  - `6.2` Transport Security, Authentication & Session Handoff (`net/crypto`: `Noise_XX`, Argon2id, Ed25519 Tickets & Multi-World Broker)
  - `6.3` Deterministic Binary Wire Protocol (`net/proto`: `C2S_*`, `S2C_*`, Bit-Packed GPI/GNI Sync, `8×8` Zone Batches)
  - `6.4` On-Demand Asset Streaming Protocol (`net/assets` — JS5-Equivalent)
  - `6.5` Anti-Cheat, Rate-Limiting & Deterministic Replay Logs (`.rrec`)
- **Section 7: Asset Pipeline, `.rpak` Compiler & Authoring Toolkit (`rs2009-toolkit`)**
  - `7.1` Verified Sapphire Stdlib Foundation
  - `7.2` Human-First, Git-Friendly Authoring Formats (`content/`)
  - `7.3` Custom Binary Pack Format (`.rpak`) & Asset Compiler
  - `7.4` Platform-Agnostic Authoring Toolkit (`rs2009-toolkit`: `pack`, `validate`, `dev`, `bot-swarm`, `diff` & Visual `studio`)
- **Section 8: Master Concurrency, Budgets, Non-Negotiable Invariants, Implementation Roadmap & Verification Matrix**
  - `8.1` Master Concurrency, Threading & Ownership Architecture + `std/atomic.asm` Memory-Ordering Contract
  - `8.2` Strict Performance, Memory & Binary Size Budgets
  - `8.3` Non-Negotiable Engineering & Security Invariants
  - `8.4` Phased Agent-Executable Implementation Roadmap (Milestones `M0` → `M9`)
  - `8.5` End-to-End Engine Verification Test Matrix (`E-01` through `E-22`) & Gameplay Traceability (`T-01`–`T-18`)
  - `8.6` Runtime Configuration (`server.toml`, `client.toml`), CLI Flags & Crash-Safe Observability

---

## Section 1: Workspace Architecture, Language Boundaries, Build Matrix, Memory Architecture & Verification Tooling

> **Scope:** Authoritative workspace layout, Sapphire/Hydro/Kahlua language boundaries and FFI contracts, 6-target platform-agnostic build matrix, zero-`malloc` deterministic memory architecture, and static verification + Defogger workflow for the December 2009 RuneScape (`rev 578`, `600 ms` server tick / `20 ms` client cycle) engine.
> **Toolchain Ground Truth:** Every `std/` module, CLI flag, ABI role, and Kahlua symbol in this document is verified against the real Sapphire repository (`/Users/sky/Projects/sapphire`) and Kahlua Lua 5.5 VM (`/private/var/folders/19/dl9q2dqs7mnb4x3dv50kcvbh0000gn/T/opencode/kahlua`).

---

### 1.1 Repository Layout & `sapphire.toml` Package Manifest

#### 1.1.1 Workspace Directory Tree

All filenames follow Sapphire's prefix-free module naming convention (the package namespace provides disambiguation, never `rs2009_` filename prefixes). Every library module emits **0 bytes on import** and exposes explicit named `region` blocks (`text`, `rodata`, `data`, `bss`, and on Win64 `iat`/`idt`/`rdata`).

```text
rs2009/
├── sapphire.toml                  # Project root & [packages] registry (auto-discovered upward)
├── Makefile                       # 6-target build, hydro compile, check/advise, test orchestration
├── vendor/
│   └── kahlua/                    # Kahlua Lua 5.5 VM + dual-arch JIT (submodule/vendor)
│       └── kahlua/                # lib.asm, rt.asm, core.asm, comp.asm, std.asm, vm.asm, vm_loop.asm, jit_{x64,a64,rt}.asm
├── common/                        # Shared ABI layouts, spines, allocators, crash handler, math, wire types
│   ├── types.hydro                # WorldTile, EntityHandle, PackedCoord, SkillId (layout=c / packed)
│   ├── mem.hydro                  # Multi-tier Arena/SlabPool/FreeList wrappers over std/
│   ├── spine_elf64.asm            # Linux ELF64 strict W^X spine (std/elf64_exe.asm)
│   ├── spine_macho64.asm          # macOS Mach-O 64 spine (std/macho64_exe.asm + darwin_x64 template)
│   ├── spine_pe64.asm             # Windows PE32+ spine (std/pe64_exe.asm + dll_import)
│   ├── win64_bridge.asm           # Phase A Win64 x64 ABI/shadow-space boundary trampolines
│   ├── crash.asm                  # Async-signal-safe crash dump & WAL flush handler (§8.6.3)
│   └── simd_math.asm              # NEON / AVX2 hot kernels (mat4, skeletal skinning, audio mix)
├── engine/                        # Authoritative 600 ms game simulation (integer-only Hydro) + OS shims
│   ├── os/                        # Thin cross-OS adapters (§1.3.4): storage_fs, win32_reactor, darwin_x64_*, macos_hidpi_input
│   ├── world.hydro                # WorldState root, 64x64 regions, 8x8 zones, dynamic instances
│   ├── tick.hydro                 # 5-phase 600 ms tick driver (Inbound -> NPCs -> PID Players -> Sync -> Flush)
│   ├── pid.hydro                  # Fisher-Yates PID shuffler (1..2047)
│   ├── path.hydro                 # 104x104 Smart BFS player pathfinder + NPC dumb step
│   ├── entity.hydro               # Player (2,048 max) & NPC (32,768 max) pools, queues, timers
│   ├── combat.hydro               # 2009 accuracy/max-hit kernel (HP 1..99), specs, Prayer/Curses
│   ├── skills.hydro               # 24-skill XP table, stat_random, gathering/artisan/support hooks
│   ├── economy.hydro              # Atomic containers (28 inv, 11 equip, 9-tab bank), GE, trade, shops
│   ├── drops.hydro                # 4-layer drop table resolver (Always, Main/RDT, Charms, Tertiary)
│   └── varp.hydro                 # Varps, Varbits, Varcs, multi-loc/multi-NPC morph tables
├── render/                        # RuneTek 5 HD/SD renderer host + multi-backend RHI + GPU shaders
│   ├── rhi/                       # RhiDevice, RhiVtable, vk_linux, dual-arch vk_win32/d3d12_win32, sw_rast.asm
│   ├── shaders/                   # Portable Sapphire shaders (abi.asm, anim_abi.asm, world_opaque.asm, emit_table.asm)
│   ├── scene.hydro                # 104x104 tile terrain, heightmaps, occluders, frustum culler
│   ├── model.hydro                # RS2 mesh/skeleton/Seq/SpotAnim animator & batcher
│   ├── anim.hydro                 # BonePose16 CPU slerp & world-space bone palette evaluator (§2.2.4)
│   ├── kit_baker.hydro            # 7-part player kit compositor & 128-slot PlayerMeshCache (§2.2.4)
│   ├── software_sd.asm            # SIMD-accelerated Software SD rasterizer fallback
│   └── audio.hydro                # 32-voice SIMD mixer + Vorbis/WAV/MIDI host (std/os/audio.asm)
├── net/                           # Noise_XX AEAD transport, broker, binary framing, GPI/GNI delta sync
│   ├── codec.hydro                # WireHeader, ByteBuf & BitWriter/BitReader packet codecs
│   ├── isaac.asm                  # Optional legacy RS2 cache/protocol interop stream cipher
│   ├── login.hydro                # Noise_XX handshake, Argon2id auth, Ed25519 SessionTicket, Welcome Screen (378)
│   ├── broker.hydro               # Multi-world session lock, PM/Clan Chat & global GE bridge
│   ├── gpi.hydro                  # Global Player Info (2,048 players) bit-delta encoder
│   ├── gni.hydro                  # Global NPC Info (32,768 NPCs) bit-delta encoder
│   └── transport.asm              # Non-blocking poll/epoll/kqueue/win32_reactor wrapper
├── script/                        # Kahlua Lua 5.5 host bridge & sandbox
│   ├── host.asm                   # Kahlua VM lifecycle, zero-reparse call_handler, JIT hooks (kahlua/lib.asm)
│   ├── bindings.hydro             # Integer-ID native registry (100..899: world, player, npc, inv, combat, queue, ui)
│   └── scheduler.hydro            # Fuel-metered per-tick script queue & explicit state continuations
├── server/                        # `rs2009-server` executable root
│   ├── main.hydro                 # Server bootstrap, server.toml, 600 ms monotonic loop, graceful shutdown
│   ├── persist.hydro              # Crash-safe econ.wal + players.kkv + world.kkv async persistence
│   └── exe.asm                    # Root assembly unit emitting spine + all server regions
├── client/                        # `rs2009-client` executable root
│   ├── main.hydro                 # High-FPS client loop, client.toml, Welcome Screen -> gameplay state
│   ├── input.hydro                # InputRouter, HiDPI normalization, picking, context menu, camera, drag-and-drop
│   ├── cutscene.hydro             # Cutscene camera spline & dynamic instance actor controller (§3.3.6)
│   ├── ui/                        # 14-tab panel, minimap orbs, chatbox, context menu, hit splats
│   │   ├── layout.hydro           # Fixed (548) / Resizable & Fullscreen (746) layout solver + UiDrawCmd
│   │   ├── widgets.hydro          # Retained widget tree + sandboxed Kahlua HUD callbacks
│   │   └── world_map.hydro        # Interface 755 zoomable QOI/LZ4 tile-pyramid renderer (§3.3.6)
│   ├── cache.hydro                # Streaming `.rpak` / `blobs.dat` client cache reader & LRU tile pager
│   └── exe.asm                    # Root assembly unit emitting GUI/GPU spine + all client regions
├── toolkit/                       # `rs2009-toolkit` offline compiler, validator, dev watcher & visual studio
│   ├── main.hydro                 # Subcommands: pack, validate, dev, bot-swarm, diff, studio
│   ├── toml_ext.hydro             # TOML v1.0 array/inline-table/float layer over std/toml.asm
│   ├── rpak.hydro                 # Deterministic `.rpak` & `.rpatch` archive builder (lz4/zstd/qoi/blake3)
│   ├── map_baker.hydro            # 64x64 region ClipFlagBits + heightmap + world-map pyramid baker
│   ├── studio/                    # WYSIWYG 3D World Editor, Quest/Varbit Studio & Combat/Drop Lab (§7.4.3)
│   └── exe.asm                    # Root assembly unit for CLI + native GUI Studio binary
├── content/                       # Kahlua Lua 5.5 gameplay scripts & declarative data
│   ├── quests/                    # Quest state machines & dialogue trees (e.g., temple_at_senntisten.lua)
│   ├── bosses/                    # Boss AI state machines (gwd.lua, corp.lua, jad.lua, td.lua)
│   ├── skills/                    # 24 skill interaction scripts (mining.lua, herblore.lua, summoning.lua)
│   ├── minigames/                 # Soul Wars, Castle Wars, Pest Control, Stealing Creation, FoG
│   └── ui/                        # Client HUD widget scripts & tooltips
├── tests/                         # Deterministic verification suites (T-01..T-18 + contract gates)
│   ├── contracts/                 # Multi-target `sapphire check --contracts` root manifests
│   ├── unit/                      # Hydro & Sapphire unit test binaries (combat, path, economy, gpi)
│   ├── scripts/                   # Kahlua Lua 5.5 fuel/GC/quest determinism tests
│   └── run_all.sh                 # `set -euo pipefail` CI harness
└── build/                         # Generated `.asm` (from `.hydro`), `.defogger`, `.map`, `.lst`, binaries
```

#### 1.1.2 `sapphire.toml` Manifest

Sapphire discovers `sapphire.toml` by walking upward from the invocation directory (`docs/abi-profiles.md` §2). The `std` package name is reserved and auto-resolved relative to `./sapphire` (or overridden with `--std /Users/sky/Projects/sapphire/std`). Up to 64 custom packages are supported.

```toml
# rs2009/sapphire.toml — Project package manifest
[packages]
common  = "common"
engine  = "engine"
render  = "render"
net     = "net"
script  = "script"
server  = "server"
client  = "client"
toolkit = "toolkit"
kahlua  = "vendor/kahlua/kahlua"
gen     = "build/gen"
```

- **Generated `.asm` separation:** `hydro compile engine/tick.hydro -o build/gen/engine/tick.asm` places all lowered Hydro artifacts under `build/gen/`, imported cleanly as `import "gen/engine/tick.asm" as tick` without polluting source trees.
- **Kahlua integration:** `import "kahlua/lib.asm" as klua` resolves directly to `vendor/kahlua/kahlua/lib.asm` (the canonical non-shim entry point; never import the legacy `kahlua_lib.asm` Ruby shim).

---

### 1.2 Three-Tier Language Boundary & FFI Contract Matrix

#### 1.2.1 Strict Tier Assignment Criteria

Every subsystem is assigned to exactly one language tier. Crossing tiers without an explicit contract is forbidden.

| Tier | Language | Allowed Responsibilities | Explicitly Forbidden |
|---|---|---|---|
| **Tier 1: Machine & Platform** | **Sapphire `.asm`** | Executable headers (`std/elf64_exe.asm`, `std/macho64_exe.asm`, `std/pe64_exe.asm`); OS syscalls, Mach-O chained fixups, Win64 `dll_import`; lock-free atomics & slabs (`std/atomic.asm`, `std/slab.asm`); SIMD hot kernels (`std/simd/`, matrix/skinning/SD rasterizer/audio mix); ISAAC cipher hot loop; GPU shader `emit` stubs (`std/gpu/`); Kahlua VM/JIT runtime bridge (`kahlua/lib.asm`, `jit_x64.asm`, `jit_a64.asm`); `pin` global declarations; Win64 ABI trampolines. | Gameplay rules, quest/boss logic, complex multi-file business state machines, UI layout trees. |
| **Tier 2: Systems & Simulation** | **Hydro `.hydro`** | 600 ms authoritative server tick engine, 64×64 spatial grid, Smart BFS pathfinder, 2009 combat math kernel, atomic economy/GE/containers, RS2 rev 578 packet codecs & GPI/GNI delta encoders, RuneTek 5 renderer host, `shader compute` kernels, UI layout engine, `.rpak` compiler & toolkit, Kahlua native binding router. | Dynamic heap allocation (`malloc`), raw uncontracted syscalls, target-divergent inline assembly outside `asm portable`, Lua-style gameplay content scripts. |
| **Tier 3: Content & Authoring** | **Kahlua `.lua` (Lua 5.5)** | Quests, NPC dialogues, cutscenes, boss AI phase state machines, 24-skill interaction handlers, minigame controllers, area/object triggers, random event handlers, client HUD widget scripts. | Direct memory access, OS I/O, unbounded loops (capped by uncatchable fuel), direct mutation of economy/container invariants (must call atomic Tier-2 native IDs). |

#### 1.2.2 FFI Contract Rules (Hydro <-> Sapphire <-> Kahlua)

1. **Sapphire-to-Hydro Interface Annotations (`// hydro:`):**
   Every Sapphire `.asm` routine callable from Hydro MUST place a `// hydro: function ...` signature comment directly above its `contract` block (matching `std/os/vm.asm`, `std/slab.asm`, and `std/ds/freelist.asm`). Hydro imports the `.asm` module and validates argument/return types against the annotation while `sapphire check --contracts` proves the machine-level contract.
2. **Calling Convention Boundaries (`extern "asm"` vs `extern "c"` / `export "c"`):**
   - `extern "asm"` resolves directly against an imported Sapphire module's `contract`, supports **0, 1, or 2 scalar/pointer returns** (`abi.ret0`, `abi.ret1`), and preserves Hydro's internal convention.
   - `export "c"` and `extern "c"` are restricted to **0 or 1 scalar/pointer return** (no 2-register tuple returns across C/OS/DLL boundaries) and assume full `abi.volatile` clobbers.
3. **Portable `<= 4 GP Arguments` Ceiling:**
   Although `sysv_x64` passes 6 GP args (`rdi, rsi, rdx, rcx, r8, r9`) and `aapcs64`/`darwin_a64` pass 8 GP args (`x0..x7`), **Win64 x64 (`win64_x64`) passes only 4 GP args in registers (`rcx, rdx, r8, r9`)** before spilling to the stack above its 32-byte shadow space.
   - **Hard Rule:** All cross-boundary functions (OS facades, Kahlua host callbacks, GPU/window hooks, and any `export "c"` / `extern "c"` routine) MUST take **`<= 4` GP scalar/pointer arguments**. Any routine needing more than 4 inputs accepts a caller-owned `*Params` struct pointer as `abi.arg0` or `abi.arg1`.
4. **Struct Layouts & Compile-Time Proofs:**
   - Default Hydro `struct Name` emits `struct Name, layout=c` in Sapphire `.asm` (natural alignment + tail padding).
   - Wire frames, `.rpak` headers, and binary save blocks MUST use `struct Name, packed` (`alignof == 1`, zero padding).
   - Every cross-tier struct MUST lock its ABI with `const assert(sizeof(T) == ...)` / `alignof(T)` / `offsetof(T, field)` in Hydro (lowered to Sapphire `assert`).
5. **Zero-Byte `alias` Exports:**
   Public façade modules expose symbols via `alias public_name = impl.internal_name` (0 bytes emitted, 0 branch veneers, transparently followed by `sapphire check --contracts`).
6. **`pin` Global Register Safety:**
   Root executable spines may reserve one image-wide runtime context pointer:
   ```asm
   pin rt @ sysv_x64:r15, aapcs64:x28, darwin_a64:x28
   ```
   Because `pin rt` removes `abi.s5` (`r15`) on `sysv_x64` and `x28` on AArch64, **all shared `common/`, `engine/`, `render/`, `net/`, `script/`, and `std/` modules MUST remain 100% pin-safe** (never touching `abi.s5`/`r15`/`x28`). Note: Hydro `pin` declarations are queued in Hydro's Phase 1b backlog (`docs/hydro-language.md` §12), and Hydro's Tier-1 allocator promotes only `abi.s0..abi.s4` (`tools/hydro/README.md`), so compiled Hydro modules are inherently pin-safe today while root spines own the `pin` declaration in Sapphire `.asm`.

#### 1.2.3 Idiomatic Cross-Tier FFI Example

**Tier 1 — Sapphire `.asm` (`script/host.asm`):**
```asm
import "kahlua/lib.asm" as klua

// hydro: function eval_script(vm: *u8, src: *const u8, len: usize, fuel: u64): (usize, i64)
contract eval_script
	inputs    abi.arg0, abi.arg1, abi.arg2, abi.arg3
	outputs   abi.ret0, abi.ret1
	clobbers  abi.volatile_gp, abi.lr, flags
	stack_max 128
	stack_net 0
end

// Zero-byte alias for direct init (3 GP args: vm_ptr, heap_ptr, heap_bytes)
alias init_vm = klua.kahlua_init
```

**Tier 2 — Hydro `.hydro` (`script/bindings.hydro`):**
```lua
import "script/host.asm" as host

export struct ScriptJob
	vm:   *u8
	src:  *const u8
	len:  usize
	fuel: u64
end

const assert(sizeof(ScriptJob) == 32)
const assert(alignof(ScriptJob) == 8)
const assert(offsetof(ScriptJob, fuel) == 24)

extern "asm" function eval_script(vm: *u8, src: *const u8, len: usize, fuel: u64): (usize, i64) = "host.eval_script"

export function run_quest_trigger(job: *const ScriptJob): i64
	local out_len, err = eval_script(job.vm, job.src, job.len, job.fuel)
	local _ = out_len
	return err
end
```

**Tier 3 — Kahlua `.lua` (`content/quests/temple_at_senntisten/script.lua`):**
```lua
global <const> *

type Player = userdata
local <const> VARBIT_SENNTISTEN_STAGE: integer = 7080
local <const> VARBIT_PRAYER_BOOK: integer      = 7081 -- 0 = Standard, 1 = Ancient Curses (Dec 3, 2009)

global function on_altar_pray(p: Player): boolean
	local stage: integer = player_get_varbit(p, VARBIT_SENNTISTEN_STAGE)
	if stage < 50 then
		player_msg(p, "You feel an ancient power slumbering beneath the altar.")
		return false
	end
	local cur_book: integer = player_get_varbit(p, VARBIT_PRAYER_BOOK)
	player_set_varbit(p, VARBIT_PRAYER_BOOK, cur_book == 0 and 1 or 0)
	return true
end
```

---

### 1.3 Platform-Agnostic 6-Target Build Matrix

#### 1.3.1 Canonical Target Matrix

Sapphire supports all six canonical ABI targets natively (`docs/abi-profiles.md` §1). File resolution automatically selects `<stem>_gpu<gpu>_abi<abi>.asm` -> `<stem>_gpu<gpu>.asm` -> `<stem>_abi<abi>.asm` -> `<stem>.asm`.

| Target (`--target`) | OS / Format | Arch | Data Model | Shadow Space | Executable Template | GPU / Presentation Backend |
|---|---|---|---|---|---|---|
| `sysv_x64` | Linux ELF64 | x86-64 | LP64 (`c_long=8`) | `0` | `std/elf64_exe.asm` (`wx3`, `start_main`) | `std/gpu/` (RDNA2/3, SPIR-V) + `std/os/wayland.asm` / `x11.asm` |
| `aapcs64` | Linux ELF64 | AArch64 | LP64 (`c_long=8`) | `0` | `std/elf64_exe.asm` (`wx3`, `start_main`) | `std/gpu/` (Adreno A7xx, SPIR-V) + `std/os/wayland.asm` / `x11.asm` |
| `darwin_a64` | macOS Mach-O 64 | ARM64 | LP64 (`c_long=8`) | `0` | `std/macho64_exe.asm` (`hdr_minimal_bss` / `hdr_metal_cocoa`) | Metal + AppKit + CoreGraphics (`got_metal_cocoa`, `fixups_metal_cocoa`) + `codesign -s -` |
| `darwin_x64` | macOS Mach-O 64 | x86-64 | LP64 (`c_long=8`) | `0` | `common/spine_macho64.asm` (`mo.CPU_TYPE_X86_64`, `mo.CPU_SUBTYPE_X86_64_ALL`) | Metal + AppKit (`std/os/macos_window.asm`) + `codesign -s -` |
| `win64_x64` | Windows PE32+ | x86-64 | LLP64 (`c_long=4`) | `32` | `std/pe64_exe.asm` (`headers_4sec`, `pdata_amd64`, `dll_import`) | `std/os/win32_window.asm` + SPIR-V/Vulkan/Software SD via `dll_import` |
| `win64_a64` | Windows PE32+ | ARM64 | LLP64 (`c_long=4`) | `0` | `std/pe64_exe.asm` (`headers_4sec`, `pdata_arm64_packed`, `dll_import`) | `std/gpu/backend_gpuadreno_a7xx_abiwin64_a64.asm` + `std/os/win32_window.asm` |

#### 1.3.2 Honest Hydro Target Bridging Strategy (Zero Hand-Waving)

**Current Reality (`docs/hydro-language.md` §1, §12 & `tools/hydro/README.md`):**
- `./hydro compile` currently supports `-t portable|aapcs64|sysv_x64|darwin_a64`.
- `win64_x64`, `win64_a64`, and `darwin_x64` are **Phase 4 (v1) milestones** in Hydro, while `./sapphire build` **already supports all 6 targets natively**.

To ship all 6 targets cleanly without waiting for Hydro v1 or duplicating game logic:

1. **`darwin_x64` (Zero-Delta Bridge — Works Day 1):**
   `darwin_x64` has the **exact same register ABI and LP64 data model as `sysv_x64`** (`rdi, rsi, rdx, rcx, r8, r9`, 0B shadow, 16B stack alignment).
   - Compile `.hydro` with `./hydro compile -t portable` (or `-t sysv_x64`).
   - Assemble the emitted `.asm` with `./sapphire build --target darwin_x64`.
   - OS syscalls (`0x2000000 | dar.SYS_*`) and Mach-O x64 headers (`mo.CPU_TYPE_X86_64`, `mo.CPU_SUBTYPE_X86_64_ALL`, 4 KiB page alignment) live entirely in Sapphire `.asm` (`std/os/vm.asm`, `std/os/net_darwin.asm`, `common/spine_macho64.asm`).
2. **`win64_a64` (Zero-Delta Bridge — Works Day 1):**
   `win64_a64` uses the **exact same AAPCS64 register mapping as `aapcs64`** (`x0..x7` args, `x0..x1` returns, `x19..x28` preserved, 0B shadow). Its two differences — reserved platform register `x18` (already excluded from Sapphire's `abi.volatile`) and LLP64 `c_long = 4` (never used in Hydro because Hydro uses fixed-width `u32`/`u64`/`usize`) — do not affect portable Hydro codegen.
   - Compile `.hydro` with `./hydro compile -t portable`.
   - Assemble with `./sapphire build --target win64_a64`.
   - All Win32 DLL calls (`KERNEL32.dll`, `WS2_32.dll`, `USER32.dll`) are isolated behind `std/os/*` Sapphire `.asm` facades using `dll_import` and `call [iat_*] using x8`.
3. **`win64_x64` (Two-Phase Concrete Plan):**
   Win64 x64 diverges from `sysv_x64` in GP argument registers (`rcx, rdx, r8, r9` vs `rdi, rsi, rdx, rcx`), callee-saved GP registers (`rdi, rsi` are preserved on Win64), callee-saved vector registers (`xmm6..xmm15`), and mandatory 32-byte caller shadow space (`abi.SHADOW_SIZE == 32`).
   - **Phase A (Immediate Day-1 Build via ABI Thunk Boundary):**
     All internal `.hydro` modules compile with `-t portable` and run under Sapphire's uniform internal x86-64 register convention inside the binary. Only the OS/DLL/WndProc entry and exit boundaries pass through `common/win64_bridge.asm` (handwritten Sapphire `.asm`, contract-proven under `--target win64_x64`). Each outbound thunk (`<= 4` GP args) executes a 6-instruction shuffle (`rdi->rcx, rsi->rdx, rdx->r8, rcx->r9`) inside `frame outargs abi.SHADOW_SIZE, align 16` before `call [iat_*]`; inbound Windows callbacks (`WndProc`, `WinMain`, thread procs) save `rdi, rsi, xmm6..xmm15` via `frame save` and shuffle `rcx..r9 -> rdi..rcx`.
   - **Phase B (Hydro v1 Native `win64_x64` Backend Milestone):**
     Extend `tools/hydro/emit.asm` with `-t win64_x64`: emit `outargs abi.SHADOW_SIZE` on every non-leaf `frame`, add `abi.fs0..fs9` (`xmm6..xmm15`) saves when `f32`/`f64` values are live across `invoke`, and enforce the 4-GP-arg register pool. Zero `.hydro` source files change; `common/win64_bridge.asm` is deleted.

#### 1.3.3 Zero-Linker Packaging for All 3 Executables

No `ld`, `lld`, `link.exe`, or C runtime (`crt0`/`libc`) is ever invoked. Each binary has a single root `exe.asm` that selects its executable container with `if_abi` and emits regions in strict W^X order:

| Binary | Linux (`elf64_exe.asm`) | macOS (`macho64_exe.asm`) | Windows (`pe64_exe.asm`) |
|---|---|---|---|
| **`rs2009-server`** (headless) | `wx3` (RX `.text` + RO `.rodata` + RW `.data`/`.bss` + NX `PT_GNU_STACK`) + `start_main` | `hdr_minimal_bss` (9 load cmds, `libSystem.B.dylib`, `S_ZEROFILL` `__bss`, 64B headerpad for `codesign -s -`) | `headers_4sec` (`IMAGE_SUBSYSTEM_WINDOWS_CUI`, `.text`/`.rdata`/`.data`/`.reloc`) + `dll_import` (`KERNEL32.dll`, `WS2_32.dll`) + `pdata_amd64` / `pdata_arm64_packed` |
| **`rs2009-client`** (GUI + GPU) | `wx3` + `start_main` + `std/gpu/swapchain.asm` (Wayland/X11) | `hdr_metal_cocoa` (14 load cmds: `libSystem`, `libobjc`, `Metal`, `AppKit`, `CoreGraphics`) + `got_metal_cocoa` + `fixups_metal_cocoa` | `headers_4sec` (`IMAGE_SUBSYSTEM_WINDOWS_GUI`) + `dll_import` (`KERNEL32.dll`, `USER32.dll`, `GDI32.dll`, `WS2_32.dll`, `WINMM.dll`) |
| **`rs2009-toolkit`** (CLI) | `wx3` + `start_main` | `hdr_minimal_bss` (9 load cmds) | `headers_4sec` (`IMAGE_SUBSYSTEM_WINDOWS_CUI`) + `dll_import` (`KERNEL32.dll`) |

#### 1.3.4 Cross-OS Adapter Matrix (Verified `std/` Coverage vs Thin `engine/os/` Shims)

Auditing `/Users/sky/Projects/sapphire/std/` directly reveals which modules work out-of-the-box across all 6 targets and which require thin, contract-proven `engine/os/*` shims in **M0/M1** so no platform gap is papered over:

| Subsystem | Out-of-the-Box Sapphire `std/` Coverage | Real Platform Gap Identified | Required Thin `engine/os/` Shim (M0/M1) |
|---|---|---|---|
| **VM / Memory** (`std/os/vm.asm`) | All 6 targets (`sysv_x64`, `aapcs64`, `darwin_a64`, `darwin_x64`, `win64_x64`, `win64_a64`). | None. | Direct use (`alloc_rw`, `free`, `protect`). |
| **Time / Window / Audio / Sync / Config** | `time.asm`, `window.asm`, `audio.asm`, `sync.asm`, `config_dir.asm` cover Linux, `darwin_a64`, Win64; `macos_window.asm` & `audio.asm` also cover `darwin_x64`. | `std/os/darwin.asm` (`time.asm` darwin clock) uses ARM64 `cntvct_el0` (`darwin_a64` only); `macos_window.asm` currently pumps key/close events in logical Cocoa points (`backingScaleFactor` not yet scaled to physical px). | `engine/os/darwin_x64_time.asm`: `mach_absolute_time` + `mach_timebase_info` for `darwin_x64`; `engine/os/macos_hidpi_input.asm`: queries `[ns_win backingScaleFactor]`, flips bottom-left `locationInWindow` to top-left physical pixels, and pushes `EV_POINTER_*` / `EV_RESIZE` up to `7680×4320`. |
| **Threading** (`std/os/thread.asm`) | Linux, `darwin_a64`, Win64 (`win32_proc.asm`: `spawn`, `join`). | `thread_darwin.asm` uses ARM64 syscall/stack setup (`darwin_a64` only). | `engine/os/darwin_x64_thread.asm`: x86-64 `bsdthread_create` / `pthread_create` trampoline for `darwin_x64`. |
| **Storage (`wal.asm`, `kkv.asm`)** | Linux (`sysv_x64`, `aapcs64`) only — both import `std/abi/linux.asm` and `std/os/linux_fs.asm` directly! | macOS (`darwin_*`) and Windows (`win64_*`) cannot import `std/storage/{wal,kkv}.asm` unmodified. | `engine/os/storage_fs.asm`: thin cross-OS adapter over `std/os/fs.asm` (`pread`, `pwrite`, `flush`/`fdatasync`, `file_size`, `ftruncate`, `rename`, plus Win32 `FlushFileBuffers` / `SetEndOfFile` / `MoveFileExA`) backing `Wal` (`32B`) and `Kkv` (`96B`) identically on macOS & Win64. |
| **Network Reactor** (`std/os/poll.asm`, `epoll_linux.asm`, `kqueue_darwin.asm`) | `poll.asm` covers all 5 primary targets (`MAX_SLOTS = 64` — sufficient for `rs2009-client`). `epoll_linux.asm` & `kqueue_darwin.asm` scale to `2,560+` FDs. | Win64 `poll.asm` caps at `MAX_SLOTS = 64` (`WSAPoll`); `kqueue_darwin.asm` & `net_darwin.asm` are `darwin_a64`-only. | `engine/os/win32_reactor.asm`: IOCP (`CreateIoCompletionPort` + `GetQueuedCompletionStatusEx` + overlapped `WSARecv`/`WSASend`) or batched `WSAPoll` over `2,560` `WSAPOLLFD`s for `rs2009-server` on Win64; `engine/os/darwin_x64_net.asm` for `darwin_x64` syscalls. |
| **Executable Header & GPU RHI** | `elf64_exe.asm` (Linux), `pe64_exe.asm` (Win64), `macho64_exe.asm` (`darwin_a64`), `std/gpu/backend_*` (`amd_rdna2/3`, `adreno_a7xx`, `apple_msl` on `darwin_a64`), `std/gfx/{vulkan,d3d12,dxgi}.asm` (dual-arch Layer 0). | `macho64_exe.asm` & `apple_msl` backend are `darwin_a64`-only; `std/gfx/{vk_rt,vk_win32,d3d12_win32}.asm` Layer 1/2 helpers currently guard on `if_arch aarch64`. | `common/spine_macho64.asm` + `engine/os/metal_x64.asm` for `darwin_x64`; `render/rhi/{vk_linux,vk_win32_x64,d3d12_win32_x64}.asm` portable dual-arch wrappers over `std/gfx/{vulkan,d3d12,dxgi}.asm` for universal single-binary Vulkan/D3D12 shipping (§2.1.1). |

---

### 1.4 Zero-`malloc` Deterministic Memory Architecture

The entire engine forbids `malloc`, `free`, `realloc`, and implicit runtime allocation. Every byte of dynamic memory is reserved up front at process boot through **`std/os/vm.asm`** (`alloc_rw`, `free`, `protect`, `remap`) and partitioned into four deterministic allocator tiers.

#### 1.4.1 Four-Tier Allocator Stack

1. **OS Page Reservation (`std/os/vm.asm`):**
   - `vm.alloc_rw(size: usize) -> *u8`: Page-aligned zeroed anonymous RW memory (`mmap` on Linux/Darwin, `VirtualAlloc(MEM_COMMIT|MEM_RESERVE, PAGE_READWRITE)` on Win64).
   - `vm.protect(ptr, size, vm.PROT_NONE)`: Places hardware guard pages around arenas and Kahlua heaps in debug/CI builds so any out-of-bounds write traps deterministically with `SIGSEGV`/`ACCESS_VIOLATION`.
2. **Linear Bump `Arena` (`std/arena.asm` + `std/types.asm`):**
   - `struct Arena { cur: u64, endp: u64, base: u64 }` (`24` bytes).
   - `arena.init(a, buf, size)`, `arena.alloc(a, size, align) -> (ptr, ok)` (power-of-two aligned, overflow-checked, never aborts), `arena.reset(a)` (O(1) rewind in 2 instructions), `arena.remaining(a)`.
   - Three lifetimes:
     - **Permanent Arena:** Boot-time static definitions (`ItemDef`, `NpcDef`, `ObjectDef`, `SeqDef`, `VarpDef`, collision tables). Never reset.
     - **Region/Scene Arena:** Active `104×104` client scene geometry or loaded `64×64` server map chunks. Reset on region rebuild/teleport.
     - **Scratch Arena (Per-Tick / Per-Frame):** Transient BFS path queues, GPI/GNI bit-pack buffers, packet assembly, render sort keys. Rewound via `arena.reset` at the end of every `600 ms` server tick or `20 ms` client frame.
3. **Lock-Free `SlabPool` (`std/slab.asm`):**
   - `struct SlabPool, layout=c` (`80` bytes, 8-byte aligned), ABA-safe 64-bit Treiber freelist `(aba_gen:32 << 32) | head_idx:32` with an external `u32[slot_count]` `next_table` outside user payload bytes (zero use-after-free freelist corruption).
   - **Cross-OS Rule:** ALWAYS allocate backing memory via `vm.alloc_rw(total_bytes)` where `total_bytes, err = slab.buffer_size(slot_size, slot_count)`, then initialize with **`slab.init_buffer(pool, buf, total_bytes, slot_size, slot_count, flags)`** (100% OS-free `region text`). Never call `slab.init_mmap` in cross-platform code (it resides in Linux-only `region linux`).
   - Used for fixed-capacity entities: Players (`2,048`), NPCs (`32,768`), Ground Items (`65,536`), Projectiles (`4,096`), Timers/Action Queue nodes (`131,072`), Network Packet slots (`16,384`).
4. **Coalescing `FreeList` (`std/ds/freelist.asm`):**
   - `struct FreeList, layout=c` (`32` bytes) + caller-backed `Extent[cap]` (`16` bytes each).
   - `freelist.init(fl, extents, cap)`, `freelist.alloc(fl, size, align, max_addr) -> (base, ok)`, `freelist.free(fl, base, size) -> bool` (auto-coalesces adjacent left/right extents).
   - Used for variable-size sub-allocations: client GPU vertex/index/texture atlas buffers, `.rpak` streaming cache blocks, and dynamic instanced `64×64` regions (POH / Fight Cave / GWD instances).
5. **Kahlua Fixed Contiguous GC Heap (`kahlua/lib.asm`):**
   - Caller reserves `KAHLUA_VM_SIZE = 256` bytes for the VM header plus a single contiguous `vm.alloc_rw` buffer passed to `kahlua_init(vm_ptr, heap_ptr, heap_bytes)`.
   - Static script source strings and `.rpak` dialogue text are wrapped zero-copy via `kahlua_new_ext_str(vm_ptr, ptr, len)` (0 GC heap bytes consumed).
   - Stop-the-world mark-sweep GC runs **only** in the post-flush slack window of the `600 ms` server tick (never mid-combat/mid-economy) and is bounded by hard heap capacity (returns `KAHLUA_ERR_OOM = 4` cleanly instead of growing unboundedly).

#### 1.4.2 Explicit Per-Executable Memory Budgets

All budgets are compile-time `const` values in `common/mem.hydro` and reserved once at startup:

| Subsystem / Pool | Allocator Tier | `rs2009-server` (`2,048` Player slots / `32,768` NPC slots) | `rs2009-client` (`104×104` HD Scene) | `rs2009-toolkit` (Offline Baker) |
|---|---|---|---|---|
| **Static Definitions & Collision Maps** | Permanent `Arena` | `128 MiB` (incl. `64 MiB` `u32[4096]` region clip slabs) | `64 MiB` | `256 MiB` |
| **Active World / Scene / Streaming Cache** | Region `Arena` + `FreeList` | `64 MiB` (dynamic `RebuildRegion` instances & spatial zones) | `192 MiB` (meshes, textures, 7-part kit cache, audio) | `256 MiB` (`.rpak` staging) |
| **Per-Tick / Per-Frame Scratch** | Scratch `Arena` (reset O(1)) | `32 MiB` (BFS, GPI/GNI, sync) | `16 MiB` (cull, draw lists, UI) | `64 MiB` (compression scratch) |
| **Player Entity Pool (`2,048 × 8.5 KiB`)** | `SlabPool` (`init_buffer`) | `17.3 MiB` | `4 MiB` (visible local players) | `0` |
| **NPC Entity Pool (`32,768 × 320 B`)** | `SlabPool` (`init_buffer`) | `10.5 MiB` | `2 MiB` (visible local NPCs) | `0` |
| **Items, Timers, Queues, Net Slabs** | `SlabPool` (`init_buffer`) | `48 MiB` (`GroundItem`, `TempLoc`, `IoMsg` packet slabs) | `16 MiB` (incl. `5.6 MiB` audio cache/rings) | `16 MiB` |
| **Kahlua Lua 5.5 VM Heap (Domain VMs)** | Contiguous GC Buffer | `48 MiB` (5 domain VMs: `16+8+12+8+4 MiB`, §5.1.4) + `8 MiB` `VM_STAGING` | `4 MiB` (`VM_CLIENT_UI`) + `4 MiB` ext-str/staging | `16 MiB` (validation scripts) |
| **Network Conn RX/TX Ring Slabs (`2,560`)** | `vm.alloc_rw` (demand-paged) | `819.2 MiB` virtual (`640 MiB` RSS @ `2,048` active players, §6.1.2) | `2 MiB` (2 sockets: game + asset) | `0` |
| **Total Reserved Virtual / Peak RSS** | **`std/os/vm.asm`** | **`~1.17 GiB` virtual / `<= 1.0 GiB` RSS (`<= 2.0 GiB` SLA, §8.2.3)** | **`~304 MiB` RAM (`<= 512 MiB` SLA, §8.2.3) + `128–198 MiB` VRAM** | **`~608 MiB` fixed ceiling** |

---

### 1.5 Static Contract Proofs, Linting & Defogger Workflow

#### 1.5.1 Deterministic Build & Verification Pipeline

Every commit and CI run executes the following exact 5-stage pipeline (exiting non-zero on any finding):

```bash
# Stage 1: Hydro type, layout, definite-init & const-assert check (no .asm needed)
./hydro check engine/tick.hydro
./hydro check server/main.hydro
./hydro check client/main.hydro
./hydro check toolkit/main.hydro

# Stage 2: Lower Hydro -> portable Sapphire .asm (byte-identical across x86-64 & AArch64 hosts)
./hydro compile engine/tick.hydro -t portable -o build/gen/engine/tick.asm

# Stage 3: Static contract proofs, style linter, canonical single-tab formatter & pin-safety
./sapphire check --target sysv_x64,aapcs64 --contracts --lint --fmt server/exe.asm
./sapphire check --target sysv_x64,aapcs64 --pin-safe common/simd_math.asm
./sapphire check --target darwin_a64,darwin_x64 --contracts server/exe.asm
./sapphire check --target win64_x64,win64_a64 --contracts server/exe.asm

# Stage 4: Optional auto-format check/fix (never rewrites instructions)
./sapphire advise --fmt --diff server/exe.asm
./sapphire advise --fmt --fix  server/exe.asm

# Stage 5: Zero-linker executable build with --prune + Defogger provenance sidecar
./sapphire build --target sysv_x64 --gpu amd_rdna3 --prune \
	--defogger build/rs2009-client.defogger \
	--map      build/rs2009-client.map \
	--list     build/rs2009-client.lst \
	-o         build/rs2009-client \
	client/exe.asm
```

- **`--prune` Dead-Routine Elimination:** Strips unreachable routines from imported `std/`, `kahlua/`, and `engine/` regions at assembly time (0 runtime cost), logging `gc: kept K/T imported routines, pruned P (S stmts)` into the `.map` file.
- **macOS Code Signing:** `darwin_a64` and `darwin_x64` Mach-O headers reserve a 64-byte headerpad (`std/macho64_exe.asm`), so `codesign -s - build/rs2009-client` appends `LC_CODE_SIGNATURE` without shifting `_start` or `__TEXT`.

#### 1.5.2 Defogger (`./defogger`) Debugging & Provenance Workflow

Every debug and CI build emits three synchronized artifacts alongside the binary: `--defogger <bin>.defogger` (v1 CPU + GPU shader provenance sidecar), `--map <bin>.map` (exact section/region addresses, active ABI profile, `pins:`, and `--prune` stats), and `--list <bin>.lst` (byte-exact address-to-source listing).

```bash
# Attach live or inspect offline with full source, symbol map, and GPU shader provenance
./defogger \
	--defogger build/rs2009-client.defogger \
	--map      build/rs2009-client.map \
	--list     build/rs2009-client.lst \
	--source-dir .

# Scripted headless CI regression check (live contract verifier + deterministic replay)
./defogger \
	-g build/rs2009-server.defogger \
	-m build/rs2009-server.map \
	-l build/rs2009-server.lst \
	-e "contract check"
```

Key Defogger capabilities integrated into the RS2009 engineering loop:
- **Live & Offline Contract Verification (`tools/defogger/contract/`):** Validates `stack_max`, `stack_net`, and callee-saved/pin invariants at runtime across native Linux `ptrace` or QEMU TCG.
- **Cross-Architecture Differential Slicing (`tools/defogger/diff/`):** Aligns `sysv_x64` vs `aapcs64` execution traces of `engine/tick.hydro` and `engine/combat.hydro` to prove bit-identical 600 ms simulation state across CPU architectures.
- **GPU Shader Provenance (`tools/defogger/provenance/`, `arch/gpu/`):** Maps compiled RDNA2/3 (`amd_rdna2`/`amd_rdna3`), Adreno A7xx (`adreno_a7xx`), and SPIR-V (`spirv10`) shader bytes back to the originating Hydro `shader compute` lines.

#### 1.5.3 CI Gate Matrix

| Gate | Command | Pass Criterion |
|---|---|---|
| **G1: Hydro Frontend** | `./hydro check <all .hydro>` | 0 type, layout, `const assert`, or definite-init errors |
| **G2: Cross-Host Determinism** | `sha256sum` of `build/gen/*.asm` from x86-64 vs AArch64 `./hydro` | Byte-identical `.asm` output |
| **G3: Static Contracts & Hygiene** | `./sapphire check --target <6 profiles> --contracts --lint --fmt` | `100% PROVEN`, 0 `[VIOLATED]`/`[UNPROVEN]`, 0 lint/fmt findings |
| **G4: Pin-Safety Audit** | `./sapphire check --target sysv_x64,aapcs64 --pin-safe <libs>` | 0 touches of `abi.s5`/`r15`/`x28` across all shared libraries |
| **G5: Guard-Page Memory & Kahlua Fuel** | `./tests/run_all.sh` (`PROT_NONE` guard pages + infinite-loop fuel tests) | 0 guard faults, 0 OOM leaks, `KAHLUA_ERR_FUEL` on runaway scripts |

---

## Section 2: Rendering, GPU Render Graph, Arbitrary-Resolution Display & Audio Pipelines

> **Scope:** Complete, implementation-ready graphics, GPU shader, display/HiDPI, and audio architecture for the December 2009 RS2 HD engine built on **Sapphire assembly**, **Hydro**, and **Kahlua**.
> **Verified Against Real Sapphire Stdlib:** Every module path, struct offset, constant, shader opcode, and contract below was verified directly against `/Users/sky/Projects/sapphire/std/{gpu,gfx,os,audio,simd,ds}/` and `examples/gpu/{m4_hw_tex_pbr,amd_hw_tex_pbr}.asm`.

---

### 2.1 Multi-Backend Render Hardware Interface (`render/rhi`)

#### 2.1.1 Ground-Truth Platform & Backend Selection Matrix

The engine's `render/rhi` layer wraps Sapphire's zero-cost static GPU backend selector (`import "std/gpu/backend.asm" as gpu`) and Layer 1/2 GFX runtimes behind a uniform caller-owned `RhiDevice` + `RhiVtable`. Zero runtime shader compiler is shipped on Linux/Windows; only Apple Metal compiles the assembly-lowered MSL text into an `id<MTLRenderPipelineState>` via `metal_gfx.pipe_create`, and Vulkan/D3D12 consume pre-emitted SPIR-V 1.0 / DXIL bytecode at pipeline creation.

| Target Profile (`--target` / `--abi`) | `--gpu` Target | Sapphire Modules Used | Native Presentation Path | Shader Lowering (`emit ... as`) |
| :--- | :--- | :--- | :--- | :--- |
| **macOS Apple Silicon** (`darwin_a64`) | `apple_msl` | `std/gpu/backend_gpuapple_msl_abidarwin_a64.asm`, `std/gpu/apple/{metal_rt,metal_gfx,msl}.asm`, `std/gpu/backend/apple_metal.asm` | `CAMetalLayer` / `std/os/macos_window.asm` (`MetalTex` `MTL_PF_BGRA8_UNORM`) | `emit <sh> as apple_msl` (deterministic NUL-terminated MSL 2.x/3.x/4.x) |
| **Linux x86-64 / AArch64 — AMD RDNA 2/3** (`sysv_x64`, `aapcs64`) | `amd_rdna2`, `amd_rdna3` | `std/gpu/backend_gpuamd_rdna{2,3}.asm`, `std/gpu/amd/{pm4,gfx,cmd_gfx,compute,rdna}.asm`, `std/gpu/drm/amdgpu_rt.asm`, `std/gpu/swapchain.asm` | Zero-copy Wayland `zwp_linux_dmabuf_v1` (`GpuSwapchain`, 3-slot Mailbox) + X11/SHM fallback | `emit <sh> as amd_rdna2` / `amd_rdna3` (native Wave32 GFX10.3/11 machine code) |
| **Linux AArch64 — Adreno A7xx** (`aapcs64`) | `adreno_a7xx` | `std/gpu/backend_gpuadreno_a7xx_abiaapcs64.asm`, `std/gpu/adreno/{pm4,gfx,compute,ir3}.asm`, `std/gpu/dxg/rt.asm` | Linux DRM/MSM or WSL2 `/dev/dxg` + `std/os/linux_window.asm` | `emit <sh> as adreno_a7xx` (native 64-bit `ir3` machine code) |
| **Linux x86-64 / AArch64 — Intel Xe** (`sysv_x64`, `aapcs64`) | `spirv10` / Intel Xe | `std/gpu/intel/{gfx,cmd,compute,eu,mi_regs,xe_regs}.asm`, `std/gpu/backend/intel_xe.asm` | DRM/Xe + `std/gpu/swapchain.asm` | `emit <sh> as spirv10` or native Xe `eu` |
| **Linux / Universal Vulkan** (`sysv_x64`, `aapcs64`) | `spirv10` | `std/gfx/vulkan.asm`, `std/gfx/vk_rt.asm`, `std/gpu/spirv.asm` | `VkSwapchainKHR` (Wayland/X11) | `emit <sh> as spirv10` (Khronos SPIR-V 1.0 binary) |
| **Windows ARM64 / x64 — D3D12** (`win64_a64`, `win64_x64`) | `spirv10` / DXBC | `std/gfx/d3d12.asm`, `std/gfx/dxgi.asm`, `std/gfx/d3d12_rt.asm`, `std/gfx/d3d12_win32.asm` | `IDXGISwapChain3` Flip-Discard (`D3d12Ctx`, 2 RTVs + `D32_FLOAT` DSV) | Pre-lowered DXBC/DXIL or Vulkan `vk_win32.asm` (`VkCtx`, `spirv10`) |
| **Windows ARM64 — Adreno A7xx** (`win64_a64`) | `adreno_a7xx` | `std/gpu/backend_gpuadreno_a7xx_abiwin64_a64.asm`, `std/gpu/backend/adreno_win32.asm`, `std/gpu/dxg/win32.asm` | Native Win32 BGRA8 (`color_swap = GPU_COLOR_BGRA8`) via `StretchDIBits` / DWM | `emit <sh> as adreno_a7xx` |
| **Universal CPU Software Rasterizer / Headless** (All 6 profiles) | `none` (CPU) | `std/simd/{f32,gemm,mem,cpu}.asm`, `std/gfx/blit.asm`, `std/gfx/math3d.asm`, `std/os/window.asm` | Direct `BlitSurface` (`0xAARRGGBB` premul) → `win.present()` (or headless `.ppm`/`.qoi` golden-frame dump) | Shared CPU Hydro/Sapphire scanline + SIMD `f32` vertex/fragment kernels |

> **Single Shippable Desktop Binary per OS vs Optional Bare-Metal `--gpu` Builds (Zero Ambiguity):**
> Because Sapphire's `import "std/gpu/backend.asm" as gpu` selects **one** bare-metal driverless backend at assembly time via `--gpu <target>`, `render/rhi` separates **universal desktop distribution** (`RhiDevice.vtable` runtime dispatch) from **optional bare-metal direct-submit builds**:
> 1. **Linux Universal Binary (`rs2009-client` for `sysv_x64` & `aapcs64`, built with `--gpu spirv10`):** Embeds `emit <sh> as spirv10` modules in `.rodata` and links **both** `RHI_BACKEND_VULKAN` (`render/rhi/vk_linux.asm` over `std/gfx/vulkan.asm` + dual-arch `vk_rt`, dynamically opening `libvulkan.so.1` via loader/ICD if present for AMD, NVIDIA, Intel, and Qualcomm GPUs) **and** `RHI_BACKEND_SW_SIMD` (`render/rhi/sw_rast.asm`). Optional bare-metal zero-Mesa/zero-Vulkan builds (`make client-amd-rdna2`, `make client-amd-rdna3`, `make client-adreno`) assemble with `--gpu amd_rdna2|amd_rdna3|adreno_a7xx` and statically bind `std/gpu/backend.asm` (`RhiDevice.vtable = 0`).
> 2. **Windows Universal Binary (`rs2009-client.exe` for `win64_x64` & `win64_a64`, built with `--gpu spirv10`):** Links **`RHI_BACKEND_D3D12`** (dual-arch `d3d12_win32` over `std/gfx/{d3d12,dxgi}.asm`) + **`RHI_BACKEND_VULKAN`** (dual-arch `vk_win32` + `spirv10` over `vulkan-1.dll`) + **`RHI_BACKEND_SW_SIMD`** in a single PE32+ executable (`--gpu adreno_a7xx` available as an optional direct WDDM `D3DKMT` build on `win64_a64`).
> 3. **macOS Universal Binary (`rs2009-client` for `darwin_a64` & `darwin_x64`, built with `--gpu apple_msl`):** Embeds `emit <sh> as apple_msl` text in `.rodata` and links **`RHI_BACKEND_APPLE_METAL`** (`std/gpu/apple/{metal_rt,metal_gfx}.asm` on `darwin_a64`, `engine/os/metal_x64.asm` on `darwin_x64`) + **`RHI_BACKEND_SW_SIMD`** in one Mach-O binary per architecture.
>
> **Runtime Backend Probe & Fallback Order at Startup:**
> 1. Check CLI / `client.toml` override (`--renderer=auto|metal|amd|adreno|vulkan|d3d12|sw|headless`).
> 2. Probe primary OS hardware backend (`metal_rt.init` on macOS; `vk_linux.init` — or static `gpu.dev_open` in bare-metal builds — on Linux; `d12w.init` then `vkw.init` on Windows).
> 3. On `GPU_ERR_NO_DEVICE` or `GPU_ERR_UNSUPPORTED` (or `--renderer=sw|headless` / CI golden-frame mode), seamlessly bind `RHI_BACKEND_SW_SIMD` using `std/simd/cpu.asm` capability detection (`asimd` on AArch64; `sse2` / `avx2` / `avx2+fma3` on x86-64).

---

#### 2.1.2 Unified RHI Struct Layouts (`render/rhi/types.asm`)

All RHI descriptors compose directly over `std/gpu/types.asm` (`GpuSlab` 48B, `GpuBuffer` 40B, `GpuArena` 48B, `GpuPool` 48B, `GpuShaderDesc` 56B, `GpuPipeline` 88B, `GpuDispatch` 96B, `GpuCmdBuf` 48B, `GpuFence` 24B, `GpuRenderPass` 128B, `GpuTexDesc` 32B, `GpuIndirectCmd` 20B) with zero hidden heap allocations and compile-time `assert` verification:

```asm
import "std/gpu/types.asm" as gt
import "std/gfx/blit.asm"  as blit

RHI_BACKEND_SW_SIMD      = 0
RHI_BACKEND_APPLE_METAL  = gt.GPU_BACKEND_APPLE_METAL   // 6
RHI_BACKEND_AMD_DRM      = gt.GPU_BACKEND_AMD_DRM       // 4
RHI_BACKEND_ADRENO_DXG   = gt.GPU_BACKEND_ADRENO_DXG    // 1
RHI_BACKEND_ADRENO_WIN32 = gt.GPU_BACKEND_ADRENO_WIN32  // 2
RHI_BACKEND_INTEL_DRM    = gt.GPU_BACKEND_INTEL_DRM     // 5
RHI_BACKEND_VULKAN       = 7
RHI_BACKEND_D3D12        = 8

RHI_FMT_RGBA8    = gt.GPU_COLOR_RGBA8    // 0
RHI_FMT_BGRA8    = gt.GPU_COLOR_BGRA8    // 1
RHI_FMT_RGBA16F  = gt.GPU_COLOR_RGBA16F  // 2 (HDR bloom target)
RHI_FMT_R32_UINT = 3                     // Pixel-exact 32-bit picking ID target (MTL_PF_R32_UINT = 53)
RHI_FMT_D32F     = 4                     // Z32_FLOAT depth / shadow map (MTL_PF_DEPTH32_FLOAT = 252)

// Caller-owned unified render target (64 bytes, 8-byte aligned)
struct RhiTarget, layout=c
    gpu_va:      u64    // +0  Linear GPU VA (AMD/Adreno) or backend handle ptr (MetalTex* / VkImage / ID3D12Resource*)
    cpu_va:      u64    // +8  Host-mapped pointer (if HOST_VISIBLE / SW fallback, else 0)
    width:       u32    // +16 Physical pixel width
    height:      u32    // +20 Physical pixel height
    pitch_bytes: u32    // +24 Row stride in bytes (256B-aligned on AMD/Adreno, width*bpp on SW)
    fmt:         u32    // +28 RHI_FMT_*
    slab_idx:    u32    // +32 Owning GpuSlab slot index
    flags:       u32    // +36 Usage bitmask (RT, DEPTH, SAMPLED, READBACK)
    aux_handle0: u64    // +40 Backend view (VkImageView / D3D12 CPU descriptor / MetalTex.mtl_tex)
    aux_handle1: u64    // +48 Backend aux (VkDeviceMemory / D3D12 DSV/SRV / DMA-BUF fd)
    _pad0:       u64    // +56
end
assert RhiTarget.SIZE == 64

// RHI Frame Context (triple-buffered ring, 0 per-frame mallocs)
RHI_MAX_FRAMES_IN_FLIGHT = 3

struct RhiFrameSlot, layout=c
    cmd:          gt.GpuCmdBuf  // +0..47   (48 B) Hardware PM4/CB recording state
    fence:        gt.GpuFence   // +48..71  (24 B) Monitored timeline fence
    upload_arena: gt.GpuArena   // +72..119 (48 B) Per-frame resettable uniform/dynamic-VB bump arena (8 MiB)
    in_flight:    u32           // +120     1 if submitted and pending fence wait
    slot_idx:     u32           // +124     0..2
end
assert RhiFrameSlot.SIZE == 128

// Unified RHI Device (caller-owned static/BSS struct, 480 bytes, 8-byte aligned)
struct RhiDevice, layout=c
    backend_id:   u32                   // +0   RHI_BACKEND_*
    caps_flags:   u32                   // +4   bit0=HDR16F, bit1=INDIRECT, bit2=DMABUF, bit3=MSAA4X, bit4=HW_PICK
    width_px:     u32                   // +8   Active swapchain physical width
    height_px:    u32                   // +12  Active swapchain physical height
    backing_q8:   u32                   // +16  Fixed-point Q8.8 HiDPI scale (256 = 1.0x, 512 = 2.0x)
    _pad0:        u32                   // +20  Explicit alignment pad before 8B frame_index
    frame_index:  u64                   // +24  Monotonic frame counter
    info:         gt.GpuDeviceInfo      // +32..79 (48 B)
    frames:       RhiFrameSlot[3]       // +80..463 (384 B)
    backend_ctx:  u64                   // +464 Pointer to backend state (GpuDevice* / D3d12Ctx* / VkCtx* / SwCtx*)
    vtable:       u64                   // +472 Pointer to immutable RhiOps vtable (0 when statically bound)
end
assert RhiDevice.SIZE == 480
assert RhiDevice.frame_index == 24
assert RhiDevice.frames == 80
assert RhiDevice.vtable == 472
```

---

#### 2.1.3 Assembly-Time Portable Shader Lowering & Shared Struct Verification

> **Important Implementation Ground Truth:**
> - **Implemented today (`src/shader.asm` + `std/gpu/shader_ir.asm`):** Portable GPU shaders are written in Sapphire `.asm` using `shader compute|vertex|fragment <name> ... end` and lowered at assembly time via `emit <name> as gpu.target` (supporting `adreno_a7xx`, `amd_rdna2`, `amd_rdna3`, `spirv10`, `apple_msl`, and `shader_ir`).
> - **Planned (`docs/hydro-shaders.md`):** Native `.hydro` `shader ... end` lowering is a future Hydro compiler phase. Until it lands, all RS2009 shaders live in `render/shaders/*.asm`, share exact `struct` definitions with Hydro/Sapphire host code, and are imported into Hydro via their emitted metadata constants (`<lbl>.SIZE`, `<lbl>.INSTRLEN`, `<lbl>.FULLREGS`, `<lbl>.CONSTVEC4S`, `<lbl>.BUF_CBASE`, `<lbl>.USER_CBASE`, `<lbl>.BRANCHSTACK`, `<lbl>.LOCAL_X/Y/Z`, `<lbl>.NUM_BUFS`).

##### Shared Uniform & Vertex ABI Invariants (Zero `std140` or SGPR-Collision Traps)
1. **4-Byte Scalar-Aligned Vectors & `u0..u15` PushConstant Rule:** Every struct bound to `uniform @ slot` or `buffer @ slot` contains only 32-bit fields (`u32`, `i32`, `f32`, and contiguous `f32` tuples), `sizeof(T) % 4 == 0`, and zero implicit padding. Because `std/gpu/spirv.asm` emits SPIR-V `PushConstant` blocks as `u32[16]` (`ID_T_U32_16`, `64` bytes), portable `vertex` and `fragment` shaders MUST restrict scalar `uniform` declarations to **`@ 0 .. @ 15`** (`16` slots max per stage); larger per-frame blocks (such as `FrameUniforms.light_vp` or `PointLight[16]`) are read via `buffer @ slot` (`load32`).
2. **AMD RDNA 2/3 Fragment Buffer Slot Rule (`buffer @ 1` when Textured):** On `amd_rdna2`/`amd_rdna3` (`std/gpu/amd/gfx.asm` + `rdna.asm`), fragment stage `s[0:1]` holds `fs_tex_table_gpu_va` (`sample2d`) and `s[4:5]` holds `fs_unif_gpu_va` (`uniform`). Therefore, any `shader fragment` that combines `texture` sampling with storage `buffer` loads MUST bind its storage buffer to **`@ 1`** (`s[2:3]`), never `@ 0` or `@ 2`.
3. **Adreno `in_col` Aliasing Rule:** On `adreno_a7xx`, vertex `in_col.xyzw` physically aliases `v0..v3`. Every portable RS2009 vertex shader MUST copy `in_col` to varying outputs `v8..v11` (or scratch `v12..v19`) **before** writing `v0..v3` (verified in `examples/gpu/m4_hw_tex_pbr.asm` and `examples/gpu/amd_hw_tex_pbr.asm`).
4. **Register Ceiling & MRT Format Discipline:** Shaders targeting all GPUs (including Adreno A7xx and `spirv.asm`) MUST stay within `v0..v31` (preferring `v0..v15` so Adreno stays in `FULLREGS=6` for maximum wave occupancy). Non-float fragment targets (such as Pass 5 `R32_UINT` picking) MUST declare `mrt 0, r32u` (`SH_OP_FS_OUT`) so `apple_msl`, `spirv10`, `amd_rdna2/3`, and `adreno_a7xx` emit integer `uint` MRT0 exports instead of `RGBA16F`.
5. **Static `GpuShaderDesc` Emission:** Use `std/gpu/types.asm`'s zero-runtime-cost `emit gt.shader_desc(...)` macro to populate pipeline descriptors directly from `emit <sh> as gpu.target` metadata symbols.

```asm
// render/shaders/emit_table.asm — Assembly-time multi-target lowering
region rodata_shaders, align=256
    sh_terrain_vs: emit terrain_vs as gpu.target
    sh_terrain_fs: emit terrain_fs as gpu.target
    sh_entity_vs:  emit entity_vs  as gpu.target
    sh_entity_fs:  emit entity_fs  as gpu.target
    sh_water_vs:   emit water_vs   as gpu.target
    sh_water_fs:   emit water_fs   as gpu.target
    sh_pick_vs:    emit pick_vs    as gpu.target
    sh_pick_fs:    emit pick_fs    as gpu.target
    sh_cull_cs:    emit cull_locs_cs as gpu.target
end

// Zero-cost compile-time descriptor bound to host RHI
region rodata_descs, align=8
    desc_cull_cs:
        emit gt.shader_desc(sh_cull_cs, sh_cull_cs.SIZE, sh_cull_cs.INSTRLEN,
                            sh_cull_cs.FULLREGS, sh_cull_cs.CONSTVEC4S,
                            sh_cull_cs.BUF_CBASE, sh_cull_cs.USER_CBASE,
                            sh_cull_cs.BRANCHSTACK, sh_cull_cs.LOCAL_X,
                            sh_cull_cs.LOCAL_Y, sh_cull_cs.LOCAL_Z, sh_cull_cs.NUM_BUFS)
end
```

---

#### 2.1.4 Universal SIMD CPU Software Rasterizer Fallback (`render/rhi/sw_rast.asm`)

Guarantees **100% platform-agnostic playability** (Standard Detail / SD mode, no-GPU servers, VMs) and **bit-deterministic headless golden-frame testing** in CI:

- **Vertex Transform & Clipping:** `std/gfx/math3d.asm` (`mat4_mul`, `mat4_perspective_rh_zo`, `mat4_look_at_rh`) + `std/simd/f32.asm` (`axpy_fma` / `dot_fma`) batch-transforms 4 vertices/iteration (NEON 128-bit / AVX2 256-bit) with homogeneous guard-band clipping (`[-w, +w]`, `z ∈ [0, w]`).
- **Tiled 16×16 Edge-Function Rasterizer:** Half-space fixed-point `i32` edge equations (`4` subpixel bits) with hierarchical 4×4 block rejection, early-Z against a contiguous `f32[W*H]` Z-buffer, and nearest/bilinear atlas sampling.
- **2D HUD & Presentation:** Writes directly into a `blit.BlitSurface` (`0xAARRGGBB` premultiplied), composites 2D UI via `std/gfx/blit.asm`, `std/gfx/sdf.asm`, and `std/gfx/ttf.asm`, and presents via `std/os/window.asm:present(win, surface, damage, WIN_PRESENT_OPAQUE)` (or encodes `.ppm` / `.qoi` via `std/gfx/ppm.asm` / `std/gfx/image.asm` when headless).

---

### 2.2 Custom RS2 HD (2009) 3D Render Graph (7-Pass Per-Frame Pipeline)

#### 2.2.1 Render Graph Execution DAG & Attachment Lifetimes

```text
  [CPU Frame Prep: Interpolate 600ms tick -> 20ms visual sub-frame, update 16-light cluster, upload UBOs]
         │
         ├──► (Optional Async Compute) cull_locs_cs ──[GPU_BARRIER_COMPUTE_TO_INDIRECT]──┐
         ▼                                                                                │
  ┌───────────────────────────────────────────────────────────────────────────────────────┼───┐
  │ PASS 1: Shadow Map Pass          │ Out: rt_shadow (D32F 1024²/2048²)                  │   │
  │   Directional sun ortho frustum  │ Clears D=1.0; draws opaque Locs + Entities         │   │
  └──────────────┬───────────────────┴────────────────────────────────────────────────────┼───┘
                 │ [Barrier: DepthWrite -> ShaderRead]                                    │
                 ▼                                                                        │
  ┌───────────────────────────────────────────────────────────────────────────────────────┼───┐
  │ PASS 2: Tile Terrain Pass        │ Out: rt_scene (RGBA16F or RGBA8) + rt_depth (D32F) │   │
  │   64x64 chunks, 12 tile shapes   │ Clears Color=sky_fog, Depth=1.0; roof/bridge mask  │   │
  └──────────────┬───────────────────┴────────────────────────────────────────────────────┼───┘
                 │ (Continues same render pass: GPU_PASS_NO_CLEAR_STATE)                  │
                 ▼                                                                        │
  ┌───────────────────────────────────────────────────────────────────────────────────────▼───┐
  │ PASS 3: Opaque World & Entities  │ Out: rt_scene + rt_depth (DepthTest+Write)             │
  │   Instanced Locs (Indirect) +    │ Reads: rt_shadow, tex_atlas, buf_point_lights (<=16)   │
  │   7-part Players + NPCs          │ Directional sun + PCF shadow + specular armor          │
  └──────────────┬───────────────────┴────────────────────────────────────────────────────────┘
                 │ [Barrier: ColorWrite -> ShaderRead (copy rt_scene/rt_depth for HD water)]
                 ▼
  ┌───────────────────────────────────────────────────────────────────────────────────────────┐
  │ PASS 4: RS2 HD Water & VFX Pass  │ Out: rt_scene (READ rt_depth, GPU_PASS_DEPTH_NO_WRITE) │
  │   Dual-normal ripple water +     │ GPU_PASS_BLEND_PREMUL (water/smoke/shadows) &          │
  │   Dual SpotAnims + Projectiles   │ GPU_PASS_BLEND_ADDITIVE (spells/hits) + distance fog   │
  └──────────────┬───────────────────┴────────────────────────────────────────────────────────┘
                 │
       ┌─────────┴────────────────────────────────────┐
       ▼                                              ▼
  ┌────────────────────────────────────────┐   ┌────────────────────────────────────────────┐
  │ PASS 5: 32-bit Entity Picking Pass     │   │ PASS 6: Offscreen Minimap Pass (256x256)   │
  │   Out: rt_pick (R32_UINT) + rt_pick_z  │   │   Out: rt_minimap (RGBA8)                  │
  │   On hover/click dirty or 4x4 scissor  │   │   Ortho chunk terrain/walls/water + dots   │
  │   around cursor (x, y) -> 1-px readback│   │   Cached per tile-change; dots every frame │
  └──────────────┬─────────────────────────┘   └─────────────────────┬──────────────────────┘
                 │                                                   │
                 └─────────────────────────┬─────────────────────────┘
                                           ▼
  ┌───────────────────────────────────────────────────────────────────────────────────────────┐
  │ PASS 7: Post-Process (HD Bloom/Tonemap) + Arbitrary-Resolution 2D HUD Pass                │
  │   Out: swapchain_backbuffer (BGRA8/RGBA8)                                                 │
  │   Optional Dual-Kawase bloom -> ACES/Reinhard tonemap -> 9-slice stone panels (548/746),  │
  │   minimap+compass+orbs, TTF/SDF text, Hit Splats, HP bars, overheads, right-click menu    │
  └───────────────────────────────────────────────────────────────────────────────────────────┘
```

---

#### 2.2.2 Canonical Shared Uniform & Vertex Structs (`render/shaders/abi.asm`)

All structs below obey the 4-byte scalar-aligned zero-padding rule and are shared verbatim between CPU Hydro/Sapphire code and GPU shaders:

```asm
// Frame camera & shadow matrices (128 bytes: view_proj bound to VS u0..u15; full struct in SSBO buf1 for shadow pass)
struct FrameUniforms, layout=c
    view_proj:   f32[16]    // +0   Column-major 4x4 VP matrix (right-handed, [0,1] Z; VS u0..u15)
    light_vp:    f32[16]    // +64  Directional sun ortho View-Proj for Pass 1 shadow lookup (read via SSBO)
end
assert FrameUniforms.SIZE == 128

// Scene lighting & atmosphere uniforms (64 bytes = 16 uniform slots u0..u15)
struct LightUniforms, layout=c
    sun_dir_x:   f32        // +0   Normalized sun direction (world space)
    sun_dir_y:   f32        // +4
    sun_dir_z:   f32        // +8
    ambient:     f32        // +12  Ambient floor (0.28 surface, 0.14 dungeon)
    sun_r:       f32        // +16  Sun diffuse color RGB
    sun_g:       f32        // +20
    sun_b:       f32        // +24
    fog_start:   f32        // +28  Fog start distance in tiles (e.g. 38.0)
    fog_r:       f32        // +32  Sky/fog color RGB
    fog_g:       f32        // +36
    fog_b:       f32        // +40
    fog_inv_rng: f32        // +44  1.0 / (fog_end - fog_start)
    cam_x:       f32        // +48  Camera world position (for specular + water Fresnel)
    cam_y:       f32        // +52
    cam_z:       f32        // +56
    time_sec:    f32        // +60  Monotonic visual clock (seconds) for water/VFX
end
assert LightUniforms.SIZE == 64

// Dynamic spherical point light (32 bytes = 8 dwords; max 16 active per cluster = 512 bytes)
// Note: CPU pre-multiplies col_r/g/b by flicker intensity before upload so FS skips 3 extra FMULs per light.
struct PointLight, layout=c
    pos_x:       f32        // +0   World X (tile units)
    pos_y:       f32        // +4   World Y (elevation)
    pos_z:       f32        // +8   World Z (tile units)
    inv_radius2: f32        // +12  1.0 / (radius * radius)
    col_r:       f32        // +16  Flicker-modulated HDR light R (torches, fires, spells, teleports)
    col_g:       f32        // +20  Flicker-modulated HDR light G
    col_b:       f32        // +24  Flicker-modulated HDR light B
    flicker:     f32        // +28  Raw flicker factor [0..1] retained for debug/VFX inspection
end
assert PointLight.SIZE == 32

// Terrain & Static World Vertex (32 bytes = 2x vec4; matches std/gfx/mesh.asm:VertexPNUV!)
//   in_pos = (px, py, pz, u_atlas)
//   in_col = (nx, ny, nz, v_atlas)  [or packed RGB+blend for untextured RS2 HSL tiles]
struct WorldVertex32, layout=c
    px: f32                 // +0
    py: f32                 // +4
    pz: f32                 // +8
    u:  f32                 // +12  Atlas U or packed HSL chroma
    nx: f32                 // +16
    ny: f32                 // +20
    nz: f32                 // +24
    v:  f32                 // +28  Atlas V or packed tile blend weight
end
assert WorldVertex32.SIZE == 32

// Per-instance record for Locs, GroundItems & Animated Entities (48 bytes = 12 dwords in buf0)
struct InstanceData, layout=c
    pos_x:       f32        // +0   World translation
    pos_y:       f32        // +4
    pos_z:       f32        // +8
    yaw_sin:     f32        // +12  Precomputed sin(yaw) for 0-trig Y-rotation in VS
    yaw_cos:     f32        // +16  Precomputed cos(yaw)
    scale:       f32        // +20  Uniform model scale (1.0 default)
    pick_id:     u32        // +24  Packed 32-bit picking ID: (kind:3 | index:17 | subId:12)
    tint_rgba:   u32        // +28  Packed RGBA8 recolor/flash/poison tint
    anim_frame0: u32        // +32  Byte offset into keyframe/bone buffer for frame A
    anim_frame1: u32        // +36  Byte offset for frame B
    anim_blend:  f32        // +40  Sub-tick interpolation alpha [0.0..1.0]
    plane_flags: u32        // +44  bits[1:0]=plane, bit2=roof, bit3=bridge, bit4=casts_shadow
end
assert InstanceData.SIZE == 48
```

---

#### 2.2.3 Pass-by-Pass Engineering Specification

##### Pass 1 — Shadow Map Pass (`render/passes/shadow.asm`)
- **Targets:** `rt_shadow` (`RHI_FMT_D32F`, `2048×2048` on HD High, `1024×1024` on HD Low, skipped when Shadows = `Off`).
- **Projection:** Tight orthographic frustum centered on the local player's snapped texel-grid world position (`texel_size = frustum_w / shadow_res` eliminates shadow swimming during walking). Covers `48×48` tiles around the player across all active height planes (`0–3` on High, ground plane only on Low).
- **Depth Bias:** Slope-scaled bias (`constant = 0.0012`, `slope = 1.5`) + front-face culling (`GPU_CULL_FRONT`) for closed meshes to eliminate shadow acne without Peter-Panning.
- **PCF Sampling (in Pass 2 & Pass 3):**
  - `Shadows = Low`: 2×2 bilinear hardware/manual PCF (`4` taps).
  - `Shadows = High`: 3×3 tent-weighted PCF (`9` taps) with distance fade starting at `36` tiles.

##### Pass 2 — Tile Terrain & Underlay/Overlay Pass (`render/passes/terrain.asm`)
- **Chunk Geometry:** Each `64×64` map region (`regionId = (rx << 8) | rz`) is subdivided into `4×4` sub-chunks of `16×16` tiles (`256` tiles/sub-chunk) baked once on region load into immutable `GpuPool` vertex/index buffers (`WorldVertex32`, `GPU_IDX_U16`).
- **RS2 Tile Shapes & Underlay/Overlay Blending:**
  - Supports all **12 canonical RS2 overlay shapes** (full square, diagonal split NW/NE/SW/SE, half-tile, quarter-corner, octagon-bevel, etc.) and `4` rotations (`0°/90°/180°/270°`).
  - **Underlay Smoothing (RS2 Ground Blending):** Each tile vertex averages the HSL color of its 4 adjacent underlay tiles (`3×3` kernel when `Ground Blending = On`; flat per-tile color when `Off`) and converts RS2 16-bit HSL (`H:6, S:3, L:7`) to linear RGB at chunk-bake time.
  - **Overlay Priority:** Overlay polygons (cobblestone roads, floorboards, carpets, water shorelines) render with crisp edges over the smoothed underlay without Z-fighting by splitting the tile mesh into disjoint underlay + overlay triangles (zero coplanar overlap).
- **Multi-Plane (`0–3`) Roof Culling & Bridge Visibility:**
  - Per-tile RS2 `renderFlags`: `0x1` = blocked/water, `0x2` = bridge (renders plane `p+1` as visual plane `p` when standing underneath), `0x4` = roof.
  - **Roof Removal Policy:** Controlled by Options (`interface 742`: `Always`, `Selective`, `Never`). In `Selective` mode, whenever the local player's tile OR camera-to-player ray intersects a tile with `renderFlags & 0x4`, all roof geometry on planes `> player.plane` sharing the same connected indoor room ID is masked out via a per-subchunk `u32 plane_mask` before draw submission (zero vertex buffer re-upload).

##### Pass 3 — Opaque World & Entity Pass (`render/passes/opaque.asm`)
- **GPU-Driven Static `Loc` Instancing:**
  - Identical static scenery (`Loc` trees, rocks, walls, fences, stalls) within the loaded `104×104` scene are grouped by `(modelId, materialId)` into `InstanceData[]` (`buf0`).
  - On RDNA 2/3, Metal, Vulkan, and D3D12, compute shader `cull_locs_cs` (`local=(64,1,1)`) frustum-culls each instance's bounding sphere against the 6 view-frustum planes and atomically increments `GpuIndirectCmd.instance_count` (`atomic_add32`), followed by `GPU_BARRIER_COMPUTE_TO_INDIRECT` and `cmd_draw_indirect` (proven pattern in `examples/gpu/amd_gpu_driven.asm` and `examples/gpu/m4_gpu_driven.asm`).
- **Modular 7-Part Player Kit + Equipment Mask Composer:**
  - When a player's `APPEARANCE` update block arrives, CPU builds a cached merged mesh (`PlayerMeshCache`, 128-entry LRU in `GpuPool`) applying canonical RS2 §8.2.3 masking rules:
    - `HEAD` (`FULL_HELM` hides kit `0:HEAD` + `1:JAW`; `MED_HELM`/`HAT` hides `0:HEAD` only; `OPEN_HEAD` keeps both).
    - `BODY` (`FULL_BODY`/`PLATEBODY` hides `2:TORSO` + `3:ARMS`; `SLEEVELESS_BODY` hides `2:TORSO` only).
    - `HANDS`/`LEGS`/`FEET` hide kits `4`/`5`/`6` respectively.
  - Recolors model triangle HSL faces using the player's `5` appearance palette indices (`HAIR, TORSO, LEGS, FEET, SKIN`) and item recolor tables.
- **Skeletal / Keyframe Animation (`Seq`):**
  - RS2 `SeqDefinition` frames run at `20ms` client cycles (`30` cycles = `1` `600ms` tick). Vertex shader blends `pos = lerp(frame0[vid], frame1[vid], inst.anim_blend)` and rotates by `(inst.yaw_sin, inst.yaw_cos)`.
- **Dynamic Lighting (`Lighting Detail: High` vs `Low`):**
  - **Low:** Directional sun + baked vertex ambient.
  - **High:** Directional sun + PCF shadow + Blinn-Phong/GGX metallic armor specular + loop over `0..num_active_lights` (`<= 16` nearest spherical `PointLight`s in `buf1`, selected per-frame on CPU from active torches, campfires, furnaces, spell impacts, and teleports, sorted by squared distance to camera focal tile).

###### Verified Portable RS2 Opaque World Vertex & Fragment Shaders (`render/shaders/world_opaque.asm`)
*Uses 100% real Sapphire `shader vertex`/`shader fragment` syntax verified against `examples/gpu/m4_hw_tex_pbr.asm` and `examples/gpu/amd_hw_tex_pbr.asm`:*

```asm
// Portable RS2 HD Opaque World Vertex Shader (Adreno A7xx / RDNA 2-3 / Apple Metal / SPIR-V 1.0)
// Vertex: WorldVertex32 -> in_pos=(px,py,pz,u), in_col=(nx,ny,nz,v)
// Uniforms u0..u15 = column-major ViewProj (FrameUniforms.view_proj)
shader vertex world_opaque_vs
    uniform m00 @ 0
    uniform m10 @ 1
    uniform m20 @ 2
    uniform m30 @ 3
    uniform m01 @ 4
    uniform m11 @ 5
    uniform m21 @ 6
    uniform m31 @ 7
    uniform m02 @ 8
    uniform m12 @ 9
    uniform m22 @ 10
    uniform m32 @ 11
    uniform m03 @ 12
    uniform m13 @ 13
    uniform m23 @ 14
    uniform m33 @ 15

    // CRITICAL: copy in_col BEFORE writing v0..v3 (Adreno A7xx aliases in_col to v0..v3!)
    v8  = in_col.x          // param0.x = nx
    v9  = in_col.y          // param0.y = ny
    v10 = in_col.z          // param0.z = nz
    v11 = in_pos.w          // param0.w = u
    v12 = in_col.w          // param1.x = v
    v13 = in_pos.x          // param1.y = world_x (for point lights + fog)
    v14 = in_pos.y          // param1.z = world_y
    v15 = in_pos.z          // param1.w = world_z

    v0  = in_pos.x
    v1  = in_pos.y
    v2  = in_pos.z

    // clip_pos (v4..v7) = ViewProj * vec4(px, py, pz, 1.0)
    v20 = m03
    v21 = m00
    v4  = fma(v21, v0, v20)
    v21 = m01
    v4  = fma(v21, v1, v4)
    v21 = m02
    v4  = fma(v21, v2, v4)

    v20 = m13
    v21 = m10
    v5  = fma(v21, v0, v20)
    v21 = m11
    v5  = fma(v21, v1, v5)
    v21 = m12
    v5  = fma(v21, v2, v5)

    v20 = m23
    v21 = m20
    v6  = fma(v21, v0, v20)
    v21 = m21
    v6  = fma(v21, v1, v6)
    v21 = m22
    v6  = fma(v21, v2, v6)

    v20 = m33
    v21 = m30
    v7  = fma(v21, v0, v20)
    v21 = m31
    v7  = fma(v21, v1, v7)
    v21 = m32
    v7  = fma(v21, v2, v7)
    end_shader
end

// Portable RS2 HD Opaque Fragment Shader (Directional Sun + Up to 16 Dynamic Point Lights + Fog)
// Note: `lights` binds to `@ 1` (`s[2:3]` on RDNA2/3 GFX) so `@ 0` (`s[0:1]`) stays reserved for `tex_atlas`!
shader fragment world_opaque_fs
    buffer  lights      @ 1     // PointLight[16] (512 bytes, 32B stride; Set 0 Binding 1 / RDNA s[2:3])
    texture tex_atlas   @ 0     // Bilinear RGBA8 RS2 texture atlas (Set 0 Binding 4 / RDNA s[0:1])
    uniform u_sun_x     @ 0
    uniform u_sun_y     @ 1
    uniform u_sun_z     @ 2
    uniform u_amb       @ 3
    uniform u_fog_r     @ 4
    uniform u_fog_g     @ 5
    uniform u_fog_b     @ 6
    uniform u_fog_start @ 7
    uniform u_fog_inv   @ 8
    uniform u_cam_x     @ 9
    uniform u_cam_y     @ 10
    uniform u_cam_z     @ 11
    uniform u_num_lgt   @ 12    // 0..16 active point lights

    // Barycentric interpolation (bary_last MUST be final bary op on Adreno!)
    v4  = bary(0)               // nx
    v5  = bary(1)               // ny
    v6  = bary(2)               // nz
    v7  = bary(3)               // u
    v8  = bary(4)               // v
    v9  = bary(5)               // world_x
    v10 = bary(6)               // world_y
    v11 = bary_last(7)          // world_z

    // Sample albedo texture -> v16..v19 (R, G, B, A)
    (v16, v17, v18, v19) = sample2d(tex_atlas, v7, v8)

    // Normalize N = (v4, v5, v6)
    v12 = fmul(v4, v4)
    v12 = fma(v5, v5, v12)
    v12 = fma(v6, v6, v12)
    v13 = 0.0001
    v12 = fadd(v12, v13)
    v12 = frsq(v12)
    v4  = fmul(v4, v12)
    v5  = fmul(v5, v12)
    v6  = fmul(v6, v12)

    // Sun NdotL + ambient -> accumulator (v20, v21, v22)
    v12 = u_sun_x
    v13 = fmul(v4, v12)
    v12 = u_sun_y
    v13 = fma(v5, v12, v13)
    v12 = u_sun_z
    v13 = fma(v6, v12, v13)
    v14 = 0.0
    v13 = fmax(v13, v14)
    v14 = u_amb
    v20 = fadd(v13, v14)        // light_r
    v21 = v20                   // light_g
    v22 = v20                   // light_b

    // Accumulate up to 16 dynamic spherical point lights from buf0 (32B stride)
    v23 = 0                     // byte offset
    v24 = u_num_lgt
    v24 = v24 << 5              // limit_bytes = num_lights * 32
    while u32 v23 < v24 do
        v25 = load32 lights[v23]        // light.pos_x
        v25 = fsub(v25, v9)
        v26 = v23 + 4
        v26 = load32 lights[v26]        // light.pos_y
        v26 = fsub(v26, v10)
        v27 = v23 + 8
        v27 = load32 lights[v27]        // light.pos_z
        v27 = fsub(v27, v11)

        v28 = fmul(v25, v25)
        v28 = fma(v26, v26, v28)
        v28 = fma(v27, v27, v28)        // dist2
        v29 = v23 + 12
        v29 = load32 lights[v29]        // inv_radius2
        v30 = fmul(v28, v29)
        v31 = 1.0
        v30 = fsub(v31, v30)            // atten = max(0, 1 - dist2/r^2)^2
        v31 = 0.0
        v30 = fmax(v30, v31)
        v30 = fmul(v30, v30)

        v28 = fadd(v28, 0.0001)
        v28 = frsq(v28)
        v25 = fmul(v25, v28)
        v26 = fmul(v26, v28)
        v27 = fmul(v27, v28)
        v29 = fmul(v4, v25)
        v29 = fma(v5, v26, v29)
        v29 = fma(v6, v27, v29)
        v29 = fmax(v29, v31)
        v30 = fmul(v30, v29)            // atten * NdotL

        v29 = v23 + 16
        v25 = load32 lights[v29]        // col_r
        v20 = fma(v25, v30, v20)
        v29 = v23 + 20
        v25 = load32 lights[v29]        // col_g
        v21 = fma(v25, v30, v21)
        v29 = v23 + 24
        v25 = load32 lights[v29]        // col_b
        v22 = fma(v25, v30, v22)

        v23 = v23 + 32
    end

    // Lit surface RGB = albedo * light
    v0 = fmul(v16, v20)
    v1 = fmul(v17, v21)
    v2 = fmul(v18, v22)

    // Distance fog attenuation (prevents draw-distance pop-in)
    v25 = u_cam_x
    v25 = fsub(v9, v25)
    v26 = u_cam_z
    v26 = fsub(v11, v26)
    v27 = fmul(v25, v25)
    v27 = fma(v26, v26, v27)
    v27 = fsqrt(v27)
    v28 = u_fog_start
    v27 = fsub(v27, v28)
    v28 = u_fog_inv
    v27 = fmul(v27, v28)
    v28 = 0.0
    v27 = fmax(v27, v28)
    v28 = 1.0
    v27 = fmin(v27, v28)                // fog_f in [0, 1]
    v28 = fsub(v28, v27)                // 1 - fog_f

    v29 = u_fog_r
    v0  = fmul(v0, v28)
    v0  = fma(v29, v27, v0)
    v29 = u_fog_g
    v1  = fmul(v1, v28)
    v1  = fma(v29, v27, v1)
    v29 = u_fog_b
    v2  = fmul(v2, v28)
    v2  = fma(v29, v27, v2)
    v3  = 1.0                           // MRT0 RGBA output in v0..v3
    end_shader
end
```

##### Pass 4 — RS2 HD Water & Transparency Pass (`render/passes/water_vfx.asm`)
- **Render State:** `GPU_PASS_NO_CLEAR_STATE | GPU_PASS_DEPTH_NO_WRITE | GPU_PASS_BLEND_PREMUL` (switches to `GPU_PASS_BLEND_ADDITIVE` for glowing spell particles / Vengeance / Ice Barrage crystals).
- **RS2 HD Water (`Water Detail: High`):**
  - Dual-scrolling normal map (`tex0` normal map sampled at `(uv * 1.0 + time * (+0.03, +0.02))` and `(uv * 1.7 + time * (-0.02, +0.035))`), blended and normalized.
  - **Depth Tint & Shore Foam:** Reads linear water depth (`seabed_y - surface_y` stored in water vertex `u` or sampled from `rt_depth` copy): shallow water (`depth < 0.35` tiles) blends translucent turquoise + animated white foam edge; deep water blends rich dark navy (`exp(-depth * 0.45)`).
  - **Fresnel Specular Reflection:** Schlick Fresnel `F = 0.02 + 0.98 * (1 - max(dot(N, V), 0))^5` blends sky color + sun specular highlight without `powf`/`expf` (4 multiplies).
- **RS2 SD Water (`Water Detail: Low`):** Single scrolling opaque water texture (`GPU_PASS_BLEND_PREMUL` disabled).
- **Transparency Sorting:** Dual concurrent `SpotAnim` GFX (Primary + Secondary slots per RS2 §8.3.2), projectiles, and particles are sorted back-to-front by camera-space `z` on CPU into a per-frame dynamic vertex buffer in `RhiFrameSlot.upload_arena`.

##### Pass 5 — Pixel-Exact 32-bit Entity Picking Pass (`render/passes/picking.asm`)
- **Purpose:** Eliminates 100% of raycast-vs-animated-mesh drift across **arbitrary resolutions, aspect ratios, and HiDPI scales** (`640×480` through `5120×1440`).
- **32-Bit Packed ID Encoding (`R32_UINT`):**
  ```text
  bit 31..29 (3 bits) : kind   (0=NONE/SKY, 1=TERRAIN_TILE, 2=NPC, 3=PLAYER, 4=LOC, 5=GROUND_ITEM, 6=PROJECTILE)
  bit 28..12 (17 bits): index  (0..131,071 — entity slot, loc pool index, or packed local tile (lx | (lz << 7) | (plane << 14)))
  bit 11..0  (12 bits): subId  (loc type / ground item pile slot / wall orientation)
  ```
- **Zero-Overhead Scissor Optimization:** Rather than rendering the full `3840×2160` framebuffer into `rt_pick` every frame, Pass 5 sets a hardware `GpuViewport` / scissor rect of **`8×8` pixels centered on the cursor `(cursor_x_px, cursor_y_px)`** (or full-res on demand for multi-entity right-click stack inspection), rendering only when the pointer moved, clicked, or on a `600ms` tick boundary.
- **Readback & Context Menu Assembly:** Reads the single `u32` at `(cursor_x_px, cursor_y_px)` (plus 4-neighbor sample for forgiving thin-model hover) via a 256-byte `HOST_VISIBLE` staging buffer. On right-click, merges the picked entity ID with any stacked entities on the same `WorldTile` and sorts actions in strict RS2 2009 priority order (§8.1.5): `Active Spell/Use` → `NPC > Player > Loc > GroundItem` (demoting `Attack` below `Walk here` if `targetCombatLvl > localCombatLvl`) → `Walk here` → `Secondary Ops` → `Examine` → `Cancel`.
- **CPU Software Mode Fallback:** Software rasterizer writes the exact same `u32` ID directly into a CPU `pick_id_at_cursor` scalar whenever the rasterized triangle covers `(cursor_x_px, cursor_y_px)` and passes the Z-test — **zero extra pass and zero raycast math required**.
- **Verified Portable `R32_UINT` Picking Fragment Shader (`mrt 0, r32u`):**
  ```asm
  shader fragment pick_fs
      mrt 0, r32u                 // Emits SH_OP_FS_OUT (SH_MRT_FMT_R32U -> uint MRT0 on Metal/SPIR-V/RDNA/Adreno)
      uniform u_pick_id @ 0       // Packed 32-bit ID: (kind:3 << 29) | (index:17 << 12) | subId:12
      v0 = u_pick_id              // Integer MRT0 output register v0
      end_shader
  end
  ```

##### Pass 6 — Offscreen Minimap Pass (`render/passes/minimap.asm`)
- **Target:** `rt_minimap` (`256×256` RGBA8 texture, updated incrementally only when the player crosses an `8×8` zone boundary or a door/loc changes state).
- **Static Layer:** Top-down orthographic projection of tile underlay/overlay colors, water animation tint, wall lines (white = solid wall, red = door/gate), and 2D map function icons (bank, altar, anvil, furnace, quest star, agility, slayer, dungeon).
- **Dynamic Composite (in Pass 7):** Sampled inside a circular SDF mask (`SdfDiscRing` / circular UV clip) rotated by `-camera_yaw` (`0..2047` → `[0, 2π)`), overlaid with crisp non-rotated `4×4` entity dots (White = local player center & other players, Yellow = NPCs, Green = Friends, Purple = Clan Chat members, Red = Ground Items, Flashing Red Flag = walk destination) and the rotating **Compass** dial.

##### Pass 7 — Post-Process & Arbitrary-Resolution 2D HUD Pass (`render/passes/hud.asm`)
1. **Optional HD Post-Process (when `rt_scene` is `RGBA16F`):**
   - Bright-pass threshold (`luma > 1.0`) → 2-level Dual-Kawase downsample/upsample bloom compute pass (`local=(8,8,1)`, proven in `examples/gpu/vfxlab_engine.asm`) → filmic tonemap + sRGB encode to swapchain backbuffer.
2. **2D HUD Layer (Unified GPU Quad Batch + CPU `blit`/`sdf`/`ttf` Atlas):**
   - **9-Slice Stone Panels:** Pre-baked RS2 2009 stone textures (`interface 548` Fixed / `746` Resizable) rendered with integer-snapped corner slices and tiled edges so borders never blur at any scale.
   - **Crisp Scalable Text (`std/gfx/ttf.asm`):** Uses `TtfFont` (`88B`, `TTF_WORKSPACE_SZ = 1,081,344` bytes caller-owned, 512-slot `TtfCacheEntry` with 4× vertical supersampled analytic scanline AA) rasterized at exact physical pixel size `round(pt_size * ui_scale)` and uploaded to a dynamic `R8` glyph atlas page (or blitted directly via `blit.BlitMaskView` in SW mode).
   - **AA Vector UI Primitives (`std/gfx/sdf.asm`):** Pure-integer 16× subpixel SDF primitives (`SdfDiscRing` 24B for Minimap Data Orbs `747/748/749/750` & Compass bezel, `SdfRoundRectBezel` 56B for stone buttons & tooltips, `SdfRoundRectShadow` 36B for right-click context menu drop shadows) pre-rendered into UI cache tiles on `ui_scale` change.
   - **World-Space Projected Overlays:** Entity head positions `(wx, wy + model_h, wz)` projected via `FrameUniforms.view_proj` → integer-snapped screen pixels:
     - **Hit Splats (max 2/tick):** Red (`damage > 0`), Blue (`0` miss/block), Green (poison), Yellow (disease).
     - **HP Bar:** `30 × ui_scale` px wide green-over-red bar (`300` cycles / `6.0s` persistence).
     - **Overhead Icons:** Prayer/Curse (`0..5, 12..16`) + PK/BH Skulls (`0..6`).
     - **Overhead Chat Effects:** `yellow/red/green/cyan/purple/white`, `flash1..3`, `glow1..3`, `wave`, `wave2`, `scroll`, `slide`, `shake` (150 cycles / `3.0s`, disabled if `Chat Effects: Off`).

---

#### 2.2.4 Skeletal & Morph Animation Format + 7-Part Player Kit Baking Cache

To render up to `255` visible players and `255` visible NPCs within the `< 4.5 ms` GPU / `< 16.0 ms` SW frame budgets, all skeletal animations (`Seq`) and 7-part modular player appearances are baked into compact, GPU-ready binary layouts inside `.rpak` (`RPAK_TYPE_ANIM_DEFS = 17`):

##### 1. `.rpak` Rig & Keyframe Binary Structs (`render/shaders/anim_abi.asm`, mirrored in `render/anim.hydro`)
```asm
RIG_MAX_BONES = 64

struct RigDefHdr, layout=c
    rig_id:      u32        // +0  dense rig ID
    bone_count:  u16        // +4  <= 64
    flags:       u16        // +6  bit0=has_morph_targets
    parents_off: u32        // +8  offset to i8[bone_count] parent index (-1 = root)
    pivots_off:  u32        // +12 offset to f32[bone_count * 3] bone pivot XYZ
end
assert RigDefHdr.SIZE == 16

// Quantized per-bone keyframe transform (16 bytes: 64 bones = 1 KiB per keyframe!)
struct BonePose16, layout=c
    qx: i16                 // +0  normalized quaternion X * 32767
    qy: i16                 // +2  normalized quaternion Y * 32767
    qz: i16                 // +4  normalized quaternion Z * 32767
    qw: i16                 // +6  normalized quaternion W * 32767
    tx: i16                 // +8  local translation X (1/512 tile units)
    ty: i16                 // +10 local translation Y
    tz: i16                 // +12 local translation Z
    sx: u16                 // +14 uniform scale (Q8.8, 256 = 1.0x)
end
assert BonePose16.SIZE == 16

struct SeqDefHdr, layout=c
    seq_id:      u32        // +0
    rig_id:      u32        // +4
    frame_count: u16        // +8
    loop_offset: u16        // +10 frames to rewind on loop (0xFFFF = one-shot)
    priority:    u8         // +12 0..15 (RS2 Seq priority override rule)
    left_hand:   i8         // +13 forced offhand override (-1 = keep)
    right_hand:  i8         // +14 forced mainhand override (-1 = keep)
    _pad0:       u8         // +15
    // Followed by:
    //   frame_cycles: u16[frame_count]     (duration in 20 ms client cycles)
    //   poses:        BonePose16[frame_count * rig.bone_count]
end
assert SeqDefHdr.SIZE == 16
```

##### 2. Bone Palette CPU Slerp & GPU Upload
- **Per-Frame Evaluation (`render/model.hydro`):** For each visible animated entity, CPU slerps `BonePose16[frame0]` and `BonePose16[frame1]` by `seq_blend_alpha` in `std/simd/f32.asm`, walks `parents[0..bone_count-1]` to compose world-space `mat4x3` (`48 B`/bone), and writes the resulting bone palette into `RhiFrameSlot.upload_arena` (`upload_offset = InstanceData.anim_frame0`).
- **GPU Skinning (or SW SIMD Skinning):** Vertex shader reads up to 4 bone weights (`JOINTS_0` / `WEIGHTS_0`) from `buf1` at `anim_frame0` and transforms position/normal in 4 FMA ops per bone (`<= 255 × 48 B × 32 avg bones = ~390 KiB/frame`, easily inside the `8 MiB` per-frame `upload_arena`).

##### 3. 7-Part Player Kit Compositing & `PlayerMeshCache` (128-Slot LRU)
- **Appearance Key (`u64` hash):** Computed from `(gender, kit_ids[7], equip_item_ids[11], recolor_palette[5])` (`APPEARANCE` update block in GPI §6.3.4).
- **Compositor (`render/kit_baker.hydro`):** On cache miss, merges the active subset of the 7 body kits (`0=HEAD, 1=JAW, 2=TORSO, 3=ARMS, 4=HANDS, 5=LEGS, 6=FEET`) and 11 worn equipment meshes according to `WearMask` (`hide_hair`, `hide_beard`, `hide_arms`, `metallic_torso`), applies HSL-to-linear-RGB recoloring, and uploads a single merged VB/IB slice into `GpuPool` (`<= 24 MiB` scene geometry budget).
- **128-Slot LRU Cache:** Keyed by `appearance_hash: u64` in a 256-slot open-addressed table. Duplicate outfits (e.g., 80 players in identical Rune/Void gear at Soul Wars or Grand Exchange) share **one** `PlayerMeshCache` entry (`0` duplicate mesh uploads). Evicted entries return their VB/IB `FreeList` extents immediately after the 3-frame `RhiFrameSlot` fence retires.

---

### 2.3 Arbitrary Resolution, Aspect Ratio & HiDPI Architecture

#### 2.3.1 `EV_RESIZE` Event Contract & Debounced Reallocation

`std/abi/window.asm` delivers canonical resize events:
- `InputEvent.kind == EV_RESIZE (5)`: `a = width_px (i32)`, `b = height_px (i32)`, `c = backing_scale (i32; 0 = unknown/1x, else integer or Q8.8 scale)`, `d = 0`.
- **Supported Range:** Clamped safely to `[640×480 .. 7680×4320]`, explicitly verified for `765×503` (Fixed), `1920×1080` (`16:9`), `2560×1440` (`16:9`), `3840×2160` (`4K`), `3440×1440` (`21:9` Ultrawide), `5120×1440` (`32:9` Super-Ultrawide), and narrow/portrait tiling-WM panes (e.g. `960×1080`).

##### Zero-Leak Swapchain & Offscreen Target Reallocation Protocol
1. **Coalesce / Debounce:** During interactive window-drag resize, drain all pending `EV_RESIZE` events from `WinEventQueue` and keep only the latest `(new_w, new_h, new_scale)`. If `new_w == 0 || new_h == 0` (minimized), pause 3D rendering and skip reallocation.
2. **Fence Drain (Zero Race Conditions):** Wait on **all** in-flight `RhiFrameSlot[0..2].fence` tickets (`gpu.wait_fence` / `vkDeviceWaitIdle` / D3D12 `WaitForSingleObject` / Metal `waitUntilCompleted`) before freeing any target.
3. **Backend Rebind:**
   - **Linux AMD/Intel (`std/gpu/swapchain.asm`):** Call `sw.drain(sw, dev)` then `sw.rebind(sw, dev, win, new_w, new_h, chrome_h)`. Framebuffer BOs are pre-allocated up to `max_fb_bytes` (or reallocated if `new_w * new_h * 4 > max_fb_bytes`), re-exporting PRIME DMA-BUF FDs cleanly with zero leaked FDs.
   - **Apple Metal (`std/gpu/apple/metal_gfx.asm`):** Update `CAMetalLayer.drawableSize`, release old `rt_scene`/`rt_depth`/`rt_pick` `MetalTex` handles, allocate new `MetalTex` via `mgfx.tex_alloc`.
   - **Windows D3D12 (`std/gfx/d3d12_win32.asm`):** Release `rtv0`/`rtv1`/`depth_tex`, call `IDXGISwapChain3::ResizeBuffers`, recreate RTVs & `D32_FLOAT` DSV via `d12rt.create_depth_texture`.
   - **Vulkan (`std/gfx/vk_win32.asm` / Linux):** Destroy framebuffers/views/old swapchain, recreate with `oldSwapchain` handoff.
   - **CPU Software Mode:** Reallocate/resize `BlitSurface` backing buffer from arena (`stride_px = align_up(new_w, 16)` for SIMD row alignment).
4. **Reset Glyph/SDF Cache on Scale Change:** Only flush `TtfFont` glyph cache and SDF UI cache if `new_ui_scale != old_ui_scale` (preserving cache across pure window resizes!).

---

#### 2.3.2 Aspect-Correct Vertical-FOV Camera Math (`std/gfx/math3d.asm`)

Using `std/gfx/math3d.asm` (column-major 4×4 `Mat4`, right-handed coordinates, `[0, 1]` clip-space depth matching D3D12, Metal, AMD GFX10.3, Adreno, and Vulkan):

- **Vertical-FOV Lock (Hor+ Scaling):** Fix vertical FOV at **`vfov = 45.0°` (`0.785398 rad`)** (authentic RS2 HD perspective) so ultrawide monitors (`21:9`, `32:9`) expand horizontal visibility naturally without vertical cropping or distortion:
  $$\text{aspect} = \frac{\text{viewport\_w}}{\text{viewport\_h}}, \qquad \text{hfov} = 2 \cdot \arctan\!\left(\tan\!\left(\frac{\text{vfov}}{2}\right) \cdot \text{aspect}\right)$$
  - Compute projection via `m3d.mat4_perspective_rh_zo(&proj, vfov, aspect, near=0.25, far=128.0)` (or `m3d.mat4_perspective_vk_rh_zo` on Vulkan where NDC Y is inverted).
  - Compute view matrix via `m3d.mat4_look_at_rh(&view, &cam_eye, &cam_target, &up_y)` where `cam_eye` orbits `cam_target` (player + smooth interpolation) by `yaw ∈ [0, 2047]` and `pitch ∈ [128, 383]` (RS2 canonical pitch limits).
  - **Cutscene Camera Overrides (§7.1):** Smoothly spline-interpolate `cam_eye`/`cam_target` for `CAM_MOVETO` / `CAM_LOOKAT` and snap back on `CAM_RESET`.

---

#### 2.3.3 HiDPI UI Scaling & Fixed (`548`) vs Resizable/Fullscreen (`746`) Modes

```text
ui_scale = clamp(backing_scale * user_ui_scale, 0.75, 3.0)
snap_px(v) = floor(v * ui_scale + 0.5)    // crisp integer pixel alignment (zero subpixel shimmer)
```

| Display Mode | Root ID | 3D Scene Viewport | HUD Layout & Scaling Behavior |
| :--- | :--- | :--- | :--- |
| **Fixed-Aspect** | `548` | Logical `512×334` inside `765×503` classic frame | Integer-scaled (`1×`, `2×`, `3×` nearest/crisp) or aspect-preserving bilinear letterboxed/pillarboxed inside arbitrary window (`(win_w, win_h)`). Cursor coords inverse-mapped to `[0..765) × [0..503)` before picking/UI hit-test. |
| **Resizable** | `746` | Full-bleed `win_w × win_h` physical pixels | 9-anchor responsive layout scaled by `ui_scale`: **Top-Right** = Minimap + Compass + 4 Data Orbs + Logout `X` + Advisor `?`; **Bottom-Left** = Translucent collapsible Chatbox (`752`/`751`); **Bottom-Right** = 1-row (`win_w / ui_scale >= 1024`) or 2-row (`< 1024`) 14-tab Stone Panel; **Center** = Modal interfaces (Bank, GE, Trade, World Map `755`). |
| **Fullscreen** | `746` | Native display physical resolution (borderless or exclusive) | Identical 9-anchor HUD to Resizable; optional 2×/4× MSAA or 1.0×–2.0× internal render-scale slider. |

---

### 2.4 Custom Platform-Agnostic Audio Pipeline (`audio/`)

Zero external audio libraries (`ALSA`/CoreAudio/`winmm` handled directly by `std/os/audio.asm`; WAV/Ogg/Vorbis decoded directly by `std/audio/{wav,ogg,vorbis}.asm`).

#### 2.4.1 Real-Time Threading & Lock-Free Ring Topology

```text
  [Game / Main Thread (60Hz / 600ms tick)]               [Audio Mixer Thread / Callback]
    ├─ Decode SFX/Music (std/audio/{wav,ogg,vorbis})       │
    ├─ Push AudioCmd (32B) ──► SpscRing (cmd_q, 256) ─────►├─ Apply cmds (spawn/stop/vol/x-fade)
    │    (std/ds/spsc.asm, 192B cache-line separated)      ├─ Mix 32 voices (Hydro + std/simd/f32)
    └─ Update listener (player_x, player_z, cam_yaw)       ├─ Stereo pan + 3-bus master gain + limiter
                                                           └─► std/os/audio.asm:write_frames()
                                                                 (48,000 Hz, 2ch, FMT_PCM_F32, 512f blocks)
```

- **Output Configuration (`std/os/audio.asm:AudioConfig`, 40B):**
  - `sample_rate = 48000`, `channels = 2` (or `1` when Mono toggled in `interface 743`), `format = audio.FMT_PCM_F32` (automatic `f32 -> i16` conversion via `wav.mix_pcm_i16` fallback if OS device requires `FMT_PCM_I16`), `buffer_frames = 512` (`10.67 ms` mix quantum), `ring_bytes = 32768` (`~42 ms` jitter buffer).
- **Decoders (100% Freestanding, Caller-Owned Memory):**
  - **SFX (`std/audio/wav.asm`):** `wav.parse(src, len, &WavInfo)` validates RIFF/WAVE PCM (`WAV_FMT_PCM = 1` / `WAV_FMT_IEEE_FLOAT = 3`) in-place with zero copies; short SFX (`<= 64 KiB`) stay decoded in a `4 MiB` SFX PCM cache.
  - **Music & Ambient Beds (`std/audio/ogg.asm` + `std/audio/vorbis.asm`):** Streams Ogg Vorbis pages incrementally using a single caller-owned `768 KiB` scratch buffer (`vorbis.SCRATCH_BYTES = 786432`) per active music decoder (2 decoders = `1.5 MiB` total for seamless A/B crossfading across ~600+ region tracks).

#### 2.4.2 32-Voice SIMD Software Mixer & RS2 Spatial Attenuation

```asm
AUDIO_MAX_VOICES = 32
AUDIO_BUS_MUSIC  = 0    // Slider 0 in interface 743 (0..255)
AUDIO_BUS_SFX    = 1    // Slider 1 in interface 743 (0..255)
AUDIO_BUS_AREA   = 2    // Slider 2 in interface 743 (0..255)

// Active mixer voice state (64 bytes, cache-line aligned, zero implicit padding)
struct AudioVoice, layout=c
    pcm_ptr:      u64   // +0  Pointer to f32/i16 sample buffer (or ring for streaming Vorbis)
    sample_count: u32   // +8  Total frames in source
    _pad_align:   u32   // +12 Explicit 8-byte alignment pad before cursor_q16
    cursor_q16:   u64   // +16 Fixed-point 48.16 playback cursor (supports pitch/rate resampling)
    step_q16:     u32   // +24 Resample step ((src_rate << 16) / 48000)
    bus:          u8    // +28 AUDIO_BUS_{MUSIC,SFX,AREA}
    flags:        u8    // +29 bit0=ACTIVE, bit1=LOOP, bit2=SPATIAL, bit3=STEREO_SRC, bit4=F16_I16
    priority:     u8    // +30 0..255 (voice stealing evicts lowest priority / quietest)
    repeat_left:  u8    // +31 RS2 SoundEffect.repeatCount
    delay_frames: u32   // +32 Sample-accurate start delay (delayCycles * 960 frames @ 48kHz)
    gain_l:       f32   // +36 Smoothed left-channel linear gain
    gain_r:       f32   // +40 Smoothed right-channel linear gain
    target_l:     f32   // +44 Target left gain (1-pole ramp over 512f avoids clicks)
    target_r:     f32   // +48 Target right gain
    world_x:      i16   // +52 Spatial origin tile X (for AreaSound / Ambient)
    world_z:      i16   // +54 Spatial origin tile Z
    radius:       u16   // +56 Attenuation radius in tiles (1..15)
    base_vol:     u16   // +58 Base volume (0..255)
    _pad0:        u32   // +60
end
assert AudioVoice.SIZE == 64
assert AudioVoice.cursor_q16 == 16
assert AudioVoice.delay_frames == 32
assert AudioVoice._pad0 == 60
```

- **Canonical RS2 2009 Spatial Attenuation & Stereo Panning (§8.3.4):**
  - Distance: `dist = max(|world_x - player_x|, |world_z - player_z|)` (Chebyshev tile distance).
  - Attenuation: `effectiveVol = max(0.0, (base_vol / 255.0) * (1.0 - dist / (radius + 1.0)))`.
  - Camera-Relative Stereo Pan: Project `(world_x - player_x, world_z - player_z)` onto camera right vector `(cos(yaw), -sin(yaw))` → `pan = clamp(dot / max(radius, 4.0), -1.0, 1.0)`; equal-power pan `gain_l = effectiveVol * sqrt(0.5 * (1 - pan))`, `gain_r = effectiveVol * sqrt(0.5 * (1 + pan))` (collapsed to `0.7071 * effectiveVol` when Mono is enabled).
- **SIMD Inner Loop (`std/simd/f32.asm`):** Each active voice accumulates into scratch `mix_l[512]` / `mix_r[512]` via `simd_f32.axpy_fma(mix_l, voice_buf, 512, gain_l)` and `simd_f32.axpy_fma(mix_r, voice_buf, 512, gain_r)`. Master bus applies soft-clip tanh limiter (`x / (1 + |x| * 0.25)`) before interleaving to `AudioStream`.
- **Music Crossfader & Optional Wavetable/MIDI Synth:**
  - Region transitions trigger a **`2.0 s` (`96,000` frames)** equal-power crossfade between Deck A and Deck B.
  - Optional `audio/synth_midi.asm` (~12 KiB code + compact `2 MiB` RS2 SoundFont wavetable bank) renders authentic classic RS2 `.mid`/jag-midi tracks directly into a mixer voice slot, seamlessly interchangeable with `.ogg` Vorbis remasters.

---

### 2.5 Resource, Memory & Frame-Time Budgets

| Resource / Metric | GPU HD Target (`1080p` @ 60–144 FPS) | GPU HD Target (`4K` @ 60 FPS) | CPU SW Fallback (`720p` @ 30–60 FPS) |
| :--- | :--- | :--- | :--- |
| **Scene Color + Depth Targets** | `1920×1080` (`RGBA16F` 16.6 MiB + `D32F` 8.3 MiB) | `3840×2160` (`RGBA16F` 66.4 MiB + `D32F` 33.2 MiB) | `1280×720` (`ARGB8888` 3.7 MiB + `Z32F` 3.7 MiB) |
| **Shadow Map (`rt_shadow`)** | `2048×2048 D32F` (`16.0 MiB`) | `2048×2048 D32F` (`16.0 MiB`) | Disabled / Baked vertex shadows (`0 MiB`) |
| **Picking (`rt_pick`) + Minimap** | `8×8` scissor (`< 1 KiB`) + `256²` (`256 KiB`) | `8×8` scissor (`< 1 KiB`) + `256²` (`256 KiB`) | Inline scalar ID (`0 B`) + `256²` (`256 KiB`) |
| **Loaded Scene Geometry (`104×104` tiles)** | `<= 24 MiB` (`GpuPool`: terrain + Locs + 128 cached players) | `<= 24 MiB` | `<= 16 MiB` (CPU arena) |
| **Texture Atlases + UI + TTF Cache** | `<= 32 MiB` VRAM + `1.06 MiB` `TtfFont` workspace | `<= 32 MiB` VRAM + `1.06 MiB` | `<= 16 MiB` RAM + `1.06 MiB` |
| **Per-Frame Upload Arena (×3 slots)** | `3 × 8 MiB = 24 MiB` (reset each frame, 0 mallocs) | `3 × 8 MiB = 24 MiB` | `4 MiB` scratch |
| **Audio Subsystem RAM** | `4 MiB` SFX cache + `1.5 MiB` (2× Vorbis scratch) + `32 KiB` ring | Same (`~5.6 MiB`) | Same (`~5.6 MiB`) |
| **Draw Calls / Triangles per Frame** | `<= 350` draws / `<= 450k` tris (instanced Locs) | `<= 350` draws / `<= 450k` tris | `<= 180` draws / `<= 65k` tris (LOD0/1) |
| **GPU / CPU Frame Budget** | `< 4.5 ms` GPU / `< 2.5 ms` CPU | `< 11.0 ms` GPU / `< 2.5 ms` CPU | `< 16.0 ms` CPU (NEON/AVX2 SIMD) |
| **Total VRAM / RAM Footprint** | **`~128 MiB` VRAM** | **`~198 MiB` VRAM** | **`~48 MiB` RAM** |

---

## Section 3: Client Runtime, Input Control System & Arbitrary-Resolution UI Engine

> **Scope:** Authoritative client runtime architecture for the December 2009 RuneScape HD (RuneTek 5) client built on **Sapphire Assembly** (`std/abi/window.asm`, `std/os/window.asm`, `std/os/xkb.asm`, `std/os/time.asm`, `std/unicode.asm`, `std/gfx/blit.asm`, `std/gfx/sdf.asm`, `std/gfx/ttf.asm`, `std/gfx/boxdraw.asm`), **Hydro**, and **Kahlua**.
> **Design Invariants:**
> 1. **100% Authoritative Server, Zero Perceived Client Lag:** The client renders at `60–240+ FPS` over the authoritative `600 ms` server tick clock using deterministic interpolation and immediate visual click feedback, while emitting **intent packets only**.
> 2. **Zero-Boilerplate Cross-Platform Windowing:** Single client loop over `std/os/window.asm` across Linux (`Wayland`/`X11`), macOS (`Cocoa`), and Windows (`Win32`/`DWM CSD`).
> 3. **Authentic December 2009 UX + Modern Display Scaling:** Pixel-faithful Fixed Mode (`interface 548`, `765×503`) alongside full-bleed arbitrary-resolution Resizable/Fullscreen Mode (`interface 746`) supporting `4:3`, `16:9`, `21:9`, `32:9` ultrawide, and portrait (`9:16`) at `1×..3×` HiDPI scales.

---

### 3.1 Platform-Agnostic Client Main Loop & Tick-to-Frame Interpolation

#### 3.1.1 Unified Window Lifecycle (`std/abi/window.asm` & `std/os/window.asm`)

All desktop platforms share the caller-owned ABI structs defined in `std/abi/window.asm` (0 bytes emitted on import; every public API accepts `<= 4` GP arguments for portable `win64_x64` / `win64_a64` / `sysv_x64` / `aapcs64` / `darwin_x64` / `darwin_a64` compatibility):

| Sapphire Struct | Size (B) | Alignment | Ownership & Role |
| :--- | :---: | :---: | :--- |
| `wabi.WinConfig` | `48` | `8` | Caller-initialized creation config (`size=48`, `flags`, `width`, `height`, `title_utf8_z`, `app_id_utf8_z`, `platform_ctx`, `backdrop`, `titlebar_h`). |
| `wabi.Window` | `48` | `8` | Unified handle holding `backend_storage` (`>= WIN_BACKEND_BYTES`, `16B`-aligned), `queue_ptr`, `client_w`, `client_h`, `state` (`WIN_STATE_*`), `backend_id` (`1=Wayland, 2=X11, 3=Win32, 4=macOS`), `blur_active`, `cfg_flags`. |
| `wabi.WinEventQueue` | `2064` | `4` | Lock-free SPSC 64-slot (`WIN_EVQ_CAP=64`, `WIN_EVQ_MASK=63`) ring buffer of 32-byte `InputEvent`s with saturating `drop_count`. |
| `wabi.InputEvent` | `32` | `8` | Canonical event: `kind: u32`, `flags: u32`, `a..d: i32`, `time_ms: u64`. |
| `wabi.Surface` | `32` | `8` | Software presenter surface (`pixels: *u32`, `width`, `height`, `stride_bytes`, `byte_len`, premultiplied `0xAARRGGBB` little-endian `B,G,R,A`). |
| `wabi.DamageRect` | `16` | `4` | Optional dirty sub-rect (`x, y, w, h`) passed to `win.present`. |

##### Critical Creation Flags & Platform Adapters
```hydro
const RS2_WIN_FLAGS: u32 =
    wabi.WIN_CFG_NO_ESC_QUIT     // REQUIRED: Esc closes RS2 modals / toggles inventory, NEVER quits app!
  | wabi.WIN_CFG_DARK_MODE       // Request dark native chrome / titlebar
  | wabi.WIN_CFG_ALLOW_LEGACY    // Required on Linux interim adapter (std/os/linux_window.asm)
```
- **Linux (`sysv_x64` / `aapcs64`):** `platform_ctx = envp`. `win.open` initializes `LinuxWinAdapter` (`Wayland` primary, `X11` fallback). `win.poll_fd(win)` returns the compositor socket `fd >= 0` for `epoll`/`poll` multiplexing alongside the game TCP socket. `win.pump(win)` calls `lwin.poll(0)` (non-blocking), translates Wayland/X11 events (remapping Linux button bitmasks `1=L, 2=R, 4=M` -> `wabi` `1=L, 2=M, 3=R` and normalizing 24.8 fixed-point scroll deltas into signed detent steps), and checks compositor resize up to `7680×4320`.
- **Windows (`win64_x64` / `win64_a64`):** Startup calls `SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2)` (`-4`). `platform_ctx = &win32_csd_procs`. `win.open` populates `Win32CsdState` and invokes `wcsd.enable_dwm` for CSD/dark-mode/backdrop blur. `win.poll_fd` returns `WIN_EUNSUPPORTED` (`-2`); event pumping runs via non-blocking `win.pump(win)` -> `wcsd.pump`.
- **macOS (`darwin_x64` / `darwin_a64`):** `platform_ctx = &darwin_procs`. `win.open` invokes `mac.open` on `MacWindowState` (`WIN_BACKEND_MACOS=4`) with `engine/os/macos_hidpi_input.asm` querying `[ns_win backingScaleFactor]` (`1.0` or `2.0` Retina) and setting `CAMetalLayer.contentsScale`.

##### Canonical HiDPI Physical-Pixel Coordinate Normalization Contract
To guarantee **100% zero-drift alignment** between 3D `R32_UINT` GPU picking (`rt_pick`), `UiNode.rect` hit-testing, and swapchain rendering across all four desktop windowing systems, **every coordinate inside `InputEvent` (`EV_POINTER_MOTION`, `EV_POINTER_BUTTON`, `EV_RESIZE`) is normalized to top-left Physical Framebuffer Pixels `[0..width_px) × [0..height_px)` at the OS window adapter boundary**:
1. **macOS Retina (`AppKit` / `Cocoa`):** AppKit reports `[NSEvent locationInWindow]` in bottom-left **logical points**. `macos_hidpi_input.asm` converts on push: `scale = [ns_win backingScaleFactor]`, `x_px = round(pt.x * scale)`, `y_px = round((view_h_pts - pt.y) * scale)`, `width_px = round(view_w_pts * scale)`, `height_px = round(view_h_pts * scale)`, `backing_q8 = round(scale * 256.0)`.
2. **Linux Wayland (`wp_fractional_scale_v1` / `wl_output.scale`):** Wayland delivers `wl_pointer` `surface_x`/`surface_y` in surface-local logical `24.8` fixed-point; when `wp_viewport` sizes the swapchain to physical pixels (`backing_q8`, e.g., `384` = `1.5×`, `512` = `2.0×`), the adapter scales `(coord_24_8 * backing_q8 + 32768) >> 16 -> x_px, y_px`.
3. **Linux X11:** X11 `MotionNotify`/`ButtonPress` and `ConfigureNotify` are natively 1:1 physical pixels (`x_px, y_px` used verbatim); `Xft.dpi / 96.0` populates `backing_q8` solely for `ui_scale` sizing (never multiplying pointer `x_px, y_px` a second time).
4. **Windows (`PER_MONITOR_AWARE_V2`):** `GetClientRect` and `WM_MOUSEMOVE`/`WM_*BUTTON*` `lParam` coordinates are natively 1:1 physical pixels; `GetDpiForWindow(hwnd)` populates `backing_q8 = (dpi * 256) / 96` (`WM_DPICHANGED` emits `EV_RESIZE` with updated `backing_q8`).
5. **Fixed-Aspect (`548`) Letterbox/Pillarbox Mapping:** When `interface 548` is centered at physical origin `(x0, y0)` with scale `k` (§3.3.3 Mode A), `UiNode.rect`s and the 3D `GpuViewport` `[x0 + round(4*k), y0 + round(4*k), round(512*k), round(334*k))` are stored directly in physical pixels — so `rt_pick` scissor readback and widget hit-testing still use `(mouse_x, mouse_y)` directly with zero coordinate-space mismatch. Clicks in the outer black bars (`x < x0 || x >= x0 + round(765*k) || y < y0 || y >= y0 + round(503*k)`) close any open context menu and emit no world intent.

##### Software (SD) vs GPU (HD) Presentation Path
- **Software (SD) Mode:** Renders 3D scene + 2D UI draw list directly into a caller-owned premultiplied `0xAARRGGBB` `wabi.Surface` (validated via `win.surface_validate`, tight stride `width * 4` on Linux) and presents with `win.present(&win, &surface, damage_or_null, wabi.WIN_PRESENT_OPAQUE)`.
- **OpenGL/Vulkan/Metal (HD) Mode:** Uses the native handle inside `Window.backend_storage` (`wl_surface` / `X11 Window` / `HWND` / `NSView`) for GPU swapchain presentation while keeping `win.pump`, `win.next_event`, `win.check_resize`, `win.op(WIN_OP_SET_CURSOR, shape)`, and `win.close` 100% identical.

---

#### 3.1.2 Monotonic Clock & Decoupled Tick-to-Frame Main Loop

Timing is sourced exclusively from `std/os/time.asm` (`clock_monotonic_ns() -> u64`):
- Linux: `SYS_CLOCK_GETTIME(CLOCK_MONOTONIC)`
- macOS: `isb` + `cntvct_el0 / cntfrq_el0`
- Windows: overflow-safe `QueryPerformanceCounter / QueryPerformanceFrequency`

```hydro
const TICK_NS: u64         = 600_000_000    // Authoritative 600 ms RS2 server tick
const CLIENT_CYCLE_NS: u64 =  20_000_000    // Canonical 20 ms RS2 animation/projectile cycle (30 cycles = 1 tick)

struct ClientClock
    last_frame_ns:      u64     // +0   Previous frame monotonic timestamp
    frame_dt_ns:        u64     // +8   Clamped [100_000, 100_000_000] (0.1 ms .. 100 ms)
    server_tick_seq:    u64     // +16  Last received authoritative tick index
    last_tick_rx_ns:    u64     // +24  Local monotonic time when server_tick_seq arrived
    est_tick_origin_ns: u64     // +32  Smoothed tick start time (EMA alpha = 0.125)
    jitter_buffer_ns:   u64     // +40  Adaptive 15..45 ms playout offset to absorb RTT variance
    cycle_accum_ns:     u64     // +48  Residual ns for 20 ms client-cycle counter
    client_cycle:       u64     // +56  Monotonic 50 Hz cycle index (for Seq, SpotAnim, Projectile, HitSplat)
    frame_dt_s:         f32     // +64  frame_dt_ns * 1e-9
    tick_alpha:         f32     // +68  clamp((now_ns - est_tick_origin_ns) / 600_000_000.0, 0.0, 1.0)
    fps_cap:            u32     // +72  0 = uncapped/VSync, else 60..240+
    _pad0:              u32     // +76  Explicit 8-byte tail alignment
end
const assert(sizeof(ClientClock) == 80)
const assert(alignof(ClientClock) == 8)
```

##### Main Loop Execution Order (Every Frame)
```
1. now_ns = time.clock_monotonic_ns()
   frame_dt_ns = clamp(now_ns - clock.last_frame_ns, 100_000, 100_000_000)
   clock.last_frame_ns = now_ns

2. WINDOW & INPUT PUMP:
   win.pump(&win)
   if win.check_resize(&win, 7680, 4320) == 1 -> handle_resize(win.client_w, win.client_h)
   while win.next_event(&win, &ev) == 1:
       input_router_dispatch(&router, &ev, now_ns)
   if (win.state(&win) & WIN_STATE_CLOSE_REQUESTED) != 0 -> graceful_shutdown()

3. NETWORK DRAIN (Non-Blocking):
   net_poll_rx(&net)
   while net_pop_tick_frame(&net, &tick_pkt):
       apply_authoritative_tick(&world, &tick_pkt)
       // Shift entity prev -> curr snapshots; update PLL:
       err_ns = (i64)(now_ns - (clock.est_tick_origin_ns + TICK_NS))
       clock.est_tick_origin_ns += clamp(err_ns >> 3, -40_000_000, +40_000_000)
       if |err_ns| > 250_000_000: clock.est_tick_origin_ns = now_ns  // hard resync on lag spike
       clock.server_tick_seq = tick_pkt.tick_id

4. INTERPOLATION CLOCK UPDATE:
   clock.tick_alpha = clamp((f32)(now_ns - clock.est_tick_origin_ns) / 600_000_000.0, 0.0, 1.0)
   clock.cycle_accum_ns += frame_dt_ns
   while clock.cycle_accum_ns >= CLIENT_CYCLE_NS:
       clock.cycle_accum_ns -= CLIENT_CYCLE_NS
       clock.client_cycle += 1
       step_client_cycles_50hz(&world, &ui)   // Seq frames, SpotAnims, ClickCross, Chat fades

5. CONTINUOUS PER-FRAME SIMULATION:
   camera_update(&cam, &input, &world, frame_dt_s)
   interpolate_all_entities(&world, clock.tick_alpha, frame_dt_s)
   interpolate_projectiles(&world, clock.client_cycle, clock.cycle_accum_ns)
   ui_layout_if_dirty(&ui, win.client_w, win.client_h, backing_scale)
   kahlua_ui_tick(&ui_vm, &readonly_state, frame_dt_s)   // Fuel-capped <= 100k ops
   hover_hit_test(&router, &ui, &pick_buf, &world)       // Updates hover text & cursor shape

6. RENDER & PRESENT:
   render_3d_scene(&renderer, &world, &cam, &ui.viewport_rect) // Also writes R32_UINT pick buffer
   ui_build_draw_list(&ui, &draw_list)
   render_2d_ui(&renderer, &draw_list)
   present_frame(&win, &renderer)

7. NETWORK FLUSH:
   net_flush_tx(&net)   // Sends queued intent packets immediately (TCP_NODELAY)
```

---

#### 3.1.3 Tick-to-Frame Interpolation Equations

Each world entity (`Player` or `NPC`) stores a double-buffered tick snapshot (`prev_tile`, `mid_tile`, `curr_tile`, `step_count` in `{0, 1, 2}`, `target_yaw: u16`).

```hydro
struct SpotAnimSlot
    gfx_id:    i32      // +0  -1 = inactive
    height:    u16      // +4  vertical offset in fine units
    frame_cyc: u16      // +6  packed frame / remaining 20 ms cycles
end
const assert(sizeof(SpotAnimSlot) == 8)

struct InterpEntity
    // Authoritative tile path for the current 600 ms tick
    prev_x:          i32            // +0   World tile X at tick N-1
    prev_y:          i32            // +4   World tile Y at tick N-1
    mid_x:           i32            // +8   Intermediate tile X (valid when step_count == 2, i.e., Running)
    mid_y:           i32            // +12  Intermediate tile Y
    curr_x:          i32            // +16  Authoritative tile X at tick N
    curr_y:          i32            // +20  Authoritative tile Y at tick N
    plane:           u8             // +24  Height plane 0..3
    step_count:      u8             // +25  0=idle/teleport, 1=walk (1 tile/tick), 2=run (2 tiles/tick), 3=ForceMovement
    _pad0:           u16            // +26
    // Render-space interpolated state (1 tile = 128 RS2 fine units = 1.0 world meter)
    render_x:        f32            // +28
    render_z:        f32            // +32
    render_y:        f32            // +36  Sampled bilinear terrain height at (render_x, render_z, plane)
    yaw_rs2:         f32            // +40  Current visual yaw in [0.0, 2048.0) (0=South, 512=West, 1024=North, 1536=East)
    target_yaw_rs2:  u16            // +44  Authoritative facing yaw (0..2047)
    turn_rate_cyc:   u16            // +46  Turn speed in RS2 units per 20 ms cycle (default 32; 64 for combat snap)
    // ForcedMovement (ExactMove) override
    fm_start_cycle:  u64            // +48
    fm_end_cycle:    u64            // +56
    fm_start_x:      f32            // +64
    fm_start_z:      f32            // +68
    fm_end_x:        f32            // +72
    fm_end_z:        f32            // +76
    // Animation & GFX layering
    bas_id:          u16            // +80  Base Animation Set (idle/walk/run/turn90/turn180 from weapon)
    seq_priority:    u8             // +82  0..15 (override iff B.id == -1 || A.done || B.priority >= A.priority)
    _pad1:           u8             // +83
    seq_id:          i32            // +84  Active Action Seq (-1 = none)
    seq_frame:       u16            // +88
    seq_cycle_rem:   u16            // +90  Remaining 20 ms cycles in current Seq keyframe
    seq_blend_alpha: f32            // +92  Sub-keyframe skeletal slerp alpha in [0, 1]
    spot_primary:    SpotAnimSlot   // +96..103  (8 B)
    spot_secondary:  SpotAnimSlot   // +104..111 (8 B — RS2 HD rev 550+ dual concurrent SpotAnims)
end
const assert(sizeof(InterpEntity) == 112)
const assert(alignof(InterpEntity) == 8)
```

##### 1. Walk (1-Tile) & Run (2-Tile) Path Interpolation
Let $\alpha = \text{clamp}(\text{tick\_alpha}, 0, 1)$:
- **Idle / Teleport (`step_count == 0`):** $(x, z) = (\text{curr\_x}, \text{curr\_y})$ immediately (no lerp across teleport).
- **Walk (`step_count == 1`):** Linear tile interpolation:
  $$P(\alpha) = (1 - \alpha)\,P_{\text{prev}} + \alpha\,P_{\text{curr}}$$
- **Run (`step_count == 2`):** Two-segment piecewise-linear path through `mid_tile` (preserves exact L-shaped cornering when turning mid-tick without cutting diagonally through walls):
  $$P(\alpha) = \begin{cases} (1 - 2\alpha)\,P_{\text{prev}} + (2\alpha)\,P_{\text{mid}} & \text{if } \alpha < 0.5 \\ (2 - 2\alpha)\,P_{\text{mid}} + (2\alpha - 1)\,P_{\text{curr}} & \text{if } \alpha \ge 0.5 \end{cases}$$
  *(Optional cubic Catmull-Rom corner smoothing with tension $\tau = 0.25$ is applied ONLY if the corner tile is unclipped, keeping visual footprints strictly inside walkable tiles.)*
- **ForcedMovement (`step_count == 3`):** Driven by 20 ms client cycles `[fm_start_cycle, fm_end_cycle]`:
  $$u = \text{clamp}\left(\frac{\text{cycle\_f} - \text{fm\_start\_cycle}}{\max(1, \text{fm\_end\_cycle} - \text{fm\_start\_cycle})}, 0, 1\right), \quad P(u) = \text{lerp}(P_{\text{fm\_start}}, P_{\text{fm\_end}}, u)$$

##### 2. Shortest-Arc Yaw Rotation Slerp (`0..2047` RS2 Angle Space)
```
delta = ((i32)(target_yaw_rs2) - (i32)(yaw_rs2) + 1024) & 2047 - 1024   // signed in [-1024, +1023]
max_step = (f32)(turn_rate_cyc) * (frame_dt_s / 0.020)
if |delta| <= max_step:
    yaw_rs2 = (f32)target_yaw_rs2
else:
    yaw_rs2 = fmod_pos(yaw_rs2 + sign(delta) * max_step, 2048.0)
```

##### 3. Animation Phase Blending
At `60–240+ FPS`, skeletal keyframes (`frameLengths[]` in `20 ms` cycles) are continuously blended:
$$\beta = 1.0 - \frac{\text{seq\_cycle\_rem} - (\text{cycle\_accum\_ns} / 20\,000\,000.0)}{\max(1, \text{frameLength}[\text{seq\_frame}])}$$
Bone rotations are slerped between `seq_frame` and `seq_frame + 1` by $\beta \in [0, 1]$, yielding silky `144+ Hz` animation from authentic 2009 keyframe data.

##### 4. Projectile Parabolic Arc Interpolation
Given `startCycle`, `endCycle`, `startPos`, live `targetPos` (tracks moving target entity's `render_x, render_z`), `startHeight`, `endHeight`, `slope`:
$$t = \text{clamp}\left(\frac{\text{cycle\_f} - \text{startCycle}}{\max(1, \text{endCycle} - \text{startCycle})}, 0, 1\right)$$
$$x(t) = \text{lerp}(x_0, x_1, t), \quad z(t) = \text{lerp}(z_0, z_1, t)$$
$$y(t) = \text{lerp}(y_0, y_1, t) + 4 \cdot h_{\text{arc}} \cdot t(1 - t), \quad h_{\text{arc}} = \tan(\text{slope}) \cdot \frac{\|P_1 - P_0\|}{4}$$
Projectile pitch & yaw align to the analytic derivative $(x'(t), y'(t), z'(t))$ each frame.

##### 5. Zero-Perceived-Lag Click Feedback (Optimistic Visuals Only)
Immediately upon mouse click (0 ms after `EV_POINTER_BUTTON` release/press, before server RTT):
1. **Cursor Click Cross:** Spawn a 4-frame (`80 ms` per frame = `320 ms` total) animated cross at `(click_x, click_y)`:
   - **Yellow Cross:** `WALK` action (ground tile or minimap walk).
   - **Red Cross:** Entity/Object/GroundItem/UI interaction (`OP_NPC`, `OP_LOC`, `OP_OBJ`, `OP_PLAYER`, `USE_ITEM_ON_*`).
2. **Minimap Destination Flag:** Immediately place the red flag sprite at the clicked destination tile on the minimap; the server's next tick either confirms the path or overrides/clears the flag if unreachable.
3. **Intent Packet Dispatch:** Flush the intent packet immediately over TCP (`TCP_NODELAY`) so it lands in the next 600 ms server tick window without waiting for frame end.

---

### 3.2 Exact 2009 RuneScape Input Control System

#### 3.2.1 Event Translation Layer (`InputEvent` + `std/os/xkb.asm` + `std/unicode.asm`)

Sapphire delivers platform-normalized 32-byte `wabi.InputEvent` records:

| `InputEvent.kind` | Payload Fields (`a, b, c, d, flags`) | RS2 Client Consumer |
| :--- | :--- | :--- |
| `EV_KEY` (`1`) | `a=evdev_key`, `b=MOD_*`, `c=unicode_or_0`, `flags=EVF_PRESS\|RELEASE\|REPEAT` | Hotkeys (`F1–F5`, `F9–F11`, `Esc`, `Tab`, `Enter`), Arrow camera keys, Chat editing (`Backspace`, `Delete`, `Left/Right`, `Home/End`), `Ctrl` modifier state. On Linux Wayland/X11 when `c == 0` and text input is focused, translate via `xkb.lookup_group(&km, a, b, grp)` -> `xkb.keysym_to_unicode(sym)`. |
| `EV_POINTER_MOTION` (`2`) | `a=x_px`, `b=y_px`, `d=MOD_*` | Hover hit-test, middle-mouse camera orbit delta, drag-and-drop threshold/ghost motion, context menu row highlight, Bank PIN hover-hide. |
| `EV_POINTER_BUTTON` (`3`) | `a=x_px`, `b=y_px`, `c=btn (1=L, 2=M, 3=R)`, `d=MOD_*`, `flags=EVF_PRESS\|RELEASE` | Left-click primary op / 1-button menu / drag start, Middle-mouse camera orbit capture, Right-click context menu open. |
| `EV_POINTER_AXIS` (`4`) | `a=dy_steps`, `b=dx_steps`, `d=MOD_*` | UI scrollable container scroll (if pointer over scrollable widget: Chatbox, Bank, Quest List, Friends, Music) else Camera zoom (`dy_steps`). |
| `EV_RESIZE` (`5`) | `a=width_px`, `b=height_px`, `c=backing_scale` | Mark UI layout dirty, resize 3D swapchain & `R32_UINT` pick buffer, recompute DPI scale. |
| `EV_FOCUS` (`6`) | `flags=1 (focused) \| 0 (unfocused)` | On unfocus: release all held movement/camera keys, cancel middle-mouse drag, clear stuck modifier flags. |
| `EV_TEXT` (`10`) | `a=unicode_scalar`, `b=MOD_*` | Authoritative committed IME / keyboard text input; encoded via `unicode.utf8_encode_bounded` into active text field (Chat, Login, Bank Search, GE Search, Notes, Private Message). |

#### 3.2.2 `InputRouter`, `ContextMenuEntry` & `CameraState` (Hydro Structs)

```hydro
enum PointerMode: u8
    NORMAL          = 0
    CAMERA_ORBIT    = 1     // Middle-mouse held
    DRAG_PENDING    = 2     // LMB down on draggable slot, dist < 4px * scale
    DRAG_ACTIVE     = 3     // LMB dragging item ghost
    USE_TARGET      = 4     // "Use <Item> ->" or "Cast <Spell> ->" active
    CONTEXT_MENU    = 5     // Right-click (or 1-button) menu open
    SCROLL_THUMB    = 6     // Dragging a UI scrollbar thumb
end

enum MenuActionKind: u8
    NONE            = 0
    WALK_HERE       = 1
    OP_NPC          = 2     // op_index 1..5
    OP_LOC          = 3     // op_index 1..5
    OP_OBJ          = 4     // Ground item op_index 1..5
    OP_PLAYER       = 5     // op_index 1..8 (Attack, Follow, Trade, Req Assist, ...)
    IF_BUTTON       = 6     // Widget action (op_index 1..10)
    USE_ITEM_ON_NPC = 7
    USE_ITEM_ON_LOC = 8
    USE_ITEM_ON_OBJ = 9
    USE_ITEM_ON_PLR = 10
    USE_ITEM_ON_IF  = 11
    SPELL_ON_TARGET = 12
    EXAMINE_NPC     = 13
    EXAMINE_LOC     = 14
    EXAMINE_OBJ     = 15
    CANCEL          = 16
end

struct ContextMenuEntry
    kind:           MenuActionKind  // +0
    priority_tier:  u8              // +1   0=Use/Spell, 1=Primary, 2=Walk, 3=Secondary, 4=Examine, 5=Cancel
    op_index:       u8              // +2   1-based RS2 op slot
    _pad0:          u8              // +3
    target_id:      u32             // +4   entity_index / loc_id / item_id / (if_id << 16 | comp_id)
    param0:         i32             // +8   tile_x or slot_index
    param1:         i32             // +12  tile_y or item_id
    action_utf8:    [32]u8          // +16  e.g. "Attack", "Talk-to", "Walk here"
    target_utf8:    [64]u8          // +48  e.g. "<col=00ff00>Goblin (level-2)</col>"
    action_len:     u8              // +112
    target_len:     u8              // +113
    _pad1:          u16             // +114
end
const assert(sizeof(ContextMenuEntry) == 116)
const assert(alignof(ContextMenuEntry) == 4)

struct DragState
    src_interface:  u16             // +0   149 (Inventory) or 762 (Bank)
    src_component:  u16             // +2
    src_slot:       u16             // +4
    src_item_id:    u16             // +6
    src_amount:     u32             // +8
    start_x:        i32             // +12
    start_y:        i32             // +16
    curr_x:         i32             // +20
    curr_y:         i32             // +24
    threshold_px:   i32             // +28  round(4.0 * s_eff)
    active:         bool            // +32
    bank_insert:    bool            // +33  false = SWAP, true = INSERT (Bank mode)
    _pad0:          u16             // +34  Explicit 4-byte tail alignment
end
const assert(sizeof(DragState) == 36)
const assert(alignof(DragState) == 4)

struct InputRouter
    mode:               PointerMode             // +0
    one_button_mouse:   bool                    // +1   Options (261): true -> LMB opens context menu when entries > 1
    ctrl_run_qol:       bool                    // +2   Optional QoL (default false for pure 2009): Ctrl+click toggles run
    _pad0:              u8                      // +3
    mouse_x:            i32                     // +4   Physical pixel X [0..client_w)
    mouse_y:            i32                     // +8   Physical pixel Y [0..client_h)
    mods:               u32                     // +12  Active wabi.MOD_* mask
    held_keys:          [4]u64                  // +16..47  256-bit evdev key held bitmap (8B aligned)
    focused_widget_id:  u32                     // +48  0 = default chatbox input; else modal text field ID
    hovered_widget_id:  u32                     // +52
    // Active Use / Spell targeting cursor
    use_active:         bool                    // +56
    use_is_spell:       bool                    // +57
    _pad1:              u16                     // +58
    use_src_interface:  u16                     // +60
    use_src_component:  u16                     // +62
    use_src_slot:       u16                     // +64
    use_item_or_spell:  u16                     // +66
    use_label_utf8:     [48]u8                  // +68..115
    // Deterministic Context Menu (max 64 entries)
    menu_open:          bool                    // +116
    _pad2:              u8                      // +117
    menu_count:         u16                     // +118
    menu_hover_idx:     i16                     // +120
    _pad3:              u16                     // +122
    menu_x:             i32                     // +124
    menu_y:             i32                     // +128
    menu_w:             i32                     // +132
    menu_h:             i32                     // +136
    menu_entries:       [64]ContextMenuEntry    // +140..7563 (7,424 B)
    // Drag-and-drop state
    drag:               DragState               // +7564..7599 (36 B)
    // Last PM sender for Tab quick-reply
    last_pm_sender:     [16]u8                  // +7600..7615
    last_pm_len:        u8                      // +7616
    // Click cross feedback
    cross_kind:         u8                      // +7617  0=none, 1=yellow (walk), 2=red (interact)
    cross_frame:        u8                      // +7618  0..3
    cross_cycle_timer:  u8                      // +7619
    cross_x:            i32                     // +7620
    cross_y:            i32                     // +7624
    _pad4:              u32                     // +7628  Explicit 8-byte tail alignment (for [4]u64 held_keys)
end
const assert(sizeof(InputRouter) == 7632)
const assert(alignof(InputRouter) == 8)

struct CameraState
    // Orbital angles around player pivot
    yaw_deg:            f32         // +0   [0, 360), 0 = looking North, +CW (90=East, 180=South, 270=West)
    pitch_deg:          f32         // +4   Clamped [12.0, 65.0] (RS2 pitch 128..383)
    distance:           f32         // +8   Classic locked = 600.0 fine units; smooth zoom = [280.0, 1200.0]
    target_distance:    f32         // +12  Smoothed wheel zoom target
    smooth_zoom:        bool        // +16  Configurable: false = classic 2009 locked, true = wheel zoom
    orbit_dragging:     bool        // +17
    _pad0:              u16         // +18
    orbit_last_x:       i32         // +20
    orbit_last_y:       i32         // +24
    orbit_sens_yaw:     f32         // +28  Default 0.35 deg/dp (DPI-normalized)
    orbit_sens_pitch:   f32         // +32  Default 0.28 deg/dp (DPI-normalized)
    arrow_yaw_deg_s:    f32         // +36  Exact RS2: 2.4 deg/frame @ 50 Hz = 120.0 deg/s
    arrow_pitch_deg_s:  f32         // +40  Exact RS2: 1.5 deg/frame @ 50 Hz = 75.0 deg/s
    min_ground_clear:   f32         // +44  Minimum height above terrain (default 140.0 fine units)
    // Computed camera world transform
    pivot_x:            f32         // +48
    pivot_y:            f32         // +52
    pivot_z:            f32         // +56
    eye_x:              f32         // +60
    eye_y:              f32         // +64
    eye_z:              f32         // +68
end
const assert(sizeof(CameraState) == 72)
const assert(alignof(CameraState) == 4)
```

---

#### 3.2.3 Mouse Picking Pipeline & Deterministic 2009 Context Menu

Every frame (and synchronously before processing `EV_POINTER_BUTTON`), the hover pipeline executes in strict front-to-back order:

```
1. OPEN CONTEXT MENU HIT-TEST (if router.menu_open):
   - If (mouse_x, mouse_y) inside menu rect: highlight row i, STOP.
   - If pointer leaves menu rect by > 16px * ui_scale: close menu.

2. UI WIDGET TREE HIT-TEST (reverse paint order, clipped to parent scissor):
   - First visible interactive UiNode containing (mouse_x, mouse_y) consumes hover.
   - Populates ContextMenuEntry[] from widget's bound ops (e.g., Inventory item ops, Bank Withdraw 1/5/10/X/All/All-but-1, Orb ops, Chat filter ops).
   - If hit -> STOP.

3. MINIMAP DISC HIT-TEST (Exact Arbitrary-Scale & Rotated-Yaw Unprojection):
   - Let (mm_cx, mm_cy) be the physical pixel center of MINIMAP_DISC, mm_radius_px = round(76.0 * scale_eff)
     (where scale_eff = s_eff in Resizable 746, or k in Fixed 548), and mm_px_per_tile = 4.0 * scale_eff.
   - Check (mouse_x - mm_cx)^2 + (mouse_y - mm_cy)^2 <= mm_radius_px^2 (excluding masked compass/orb cutouts).
   - If hit, convert Y-down physical pixels to right/up tile offsets (u, v) and unrotate by clockwise
     camera heading psi = cam.yaw_deg * (pi / 180.0) (0=North, 90=East, 180=South, 270=West):
       u =  (f32)(mouse_x - mm_cx) / mm_px_per_tile     // +Right on screen
       v =  (f32)(mm_cy - mouse_y) / mm_px_per_tile     // +Up on screen (negates Y-down!)
       world_dx =  u * cos(psi) + v * sin(psi)          // +East in RS2 world tiles
       world_dy = -u * sin(psi) + v * cos(psi)          // +North in RS2 world tiles
       target_tile = (player.curr_x + floor(world_dx + 0.5), player.curr_y + floor(world_dy + 0.5))
     (Sanity check: psi=0 & click Up(u=0,v=+10) -> (+0,+10) North; psi=90 & click Up(u=0,v=+10) -> (+10,0) East!)
   - Clamp target_tile to the loaded 104x104 scene [scene_base_x .. scene_base_x+103] and emit WALK_HERE.
   - STOP.

4. 3D R32_UINT PICK BUFFER SAMPLE (within 3D viewport rect):
   - Sample 3×3 neighborhood centered at (mouse_x - vp.x, mouse_y - vp.y) in the R32_UINT pick target (canonical Pass 5 §2.2.3 packing: bits 31..29 = kind [0=NONE, 1=TERRAIN_TILE, 2=NPC, 3=PLAYER, 4=LOC, 5=GROUND_ITEM, 6=PROJECTILE], bits 28..12 = index, bits 11..0 = subId).
   - Collect all unique entities intersecting the cursor ray / pick neighborhood.

5. GROUND TILE RAY-INTERSECT:
   - Cast camera ray through (mouse_x, mouse_y) against heightfield tiles -> nearest hit `(tile_x, tile_y, plane)`.
   - If tile is within loaded scene, emit `WALK_HERE` entry.
```

##### Deterministic 2009 Context Menu Priority Sort
Entries are stably sorted by `(priority_tier, entity_type_order, depth_order)`:
1. **`priority_tier = 0` — Active Spell / `Use <Item> -> <Target>`:** When `router.use_active == true`, every valid hovered target gets `"Use <Item> -> <Target>"` or `"Cast <Spell> -> <Target>"` at tier `0`.
2. **`priority_tier = 1` — Primary World Actions (`NPC > Player > Loc/Object > GroundItem`):**
   - **2009 Combat Attack Demotion Rule:** For an attackable NPC or Player where `target.combat_level > local_player.combat_level`, `Attack` is demoted to **`priority_tier = 3`** (strictly **below `Walk here`**), preventing accidental left-click attacks on higher-level foes.
   - **Combat-Level Color Tag (`delta = target_lvl - local_lvl`):**
     - `delta <= -10`: `<col=00ff00>` (Bright Green)
     - `-9 <= delta <= -1`: `<col=80ff00>` (Yellow-Green)
     - `delta == 0`: `<col=ffff00>` (Yellow)
     - `+1 <= delta <= +9`: `<col=ff8000>` (Orange)
     - `delta >= +10`: `<col=ff0000>` (Red)
3. **`priority_tier = 2` — `Walk here`:** Always present on walkable terrain.
4. **`priority_tier = 3` — Secondary / Tertiary Options:** Demoted `Attack`, `Follow`, `Trade with`, `Req Assist`, `Pickpocket`, secondary Loc/NPC ops.
5. **`priority_tier = 4` — `Examine`:** Emitted for every hovered NPC, Loc, and GroundItem.
6. **`priority_tier = 5` — `Cancel`:** Always pinned at the bottom (`menu_entries[menu_count - 1]`).

##### Top-Left Hover Action String & Click Dispatch
- **Top-Left Overlay:** Renders `menu_entries[0].action_utf8 + " " + menu_entries[0].target_utf8` with 1px black drop shadow; if `menu_count > 2` (i.e., more than 1 non-Cancel option), appends `" / " + (menu_count - 2) + " more options"` in white.
- **Left-Click (`c == 1`, `EVF_PRESS`):**
  - If `one_button_mouse == true` and `menu_count > 2` (and not dragging): open Context Menu at `(mouse_x, mouse_y)`.
  - Otherwise execute `menu_entries[0]`, spawn yellow (walk) or red (interact) click cross, and emit the corresponding intent packet.
- **Right-Click (`c == 3`, `EVF_PRESS`):** Always opens Context Menu with deterministic **Viewport & Canvas Clamping** so it never clips off-screen at `640×480`, portrait, or Fixed letterbox/pillarbox modes:
  - Let active canvas bounds be `[bx0, by0, bx1, by1)` (`[0, 0, client_w, client_h)` in Resizable `746`; `[x0, y0, x0 + round(765*k), y0 + round(503*k))` in Fixed `548`), `pad = round(4.0 * scale_eff)`, `hdr_h = round(19.0 * scale_eff)`, `row_h = round(15.0 * scale_eff)`.
  - `menu_w = clamp(max_entry_text_px + 2 * pad, round(110.0 * scale_eff), (bx1 - bx0) - 2 * pad)`.
  - `menu_h = min(hdr_h + menu_count * row_h + pad, (by1 - by0) - 2 * pad)` (if `hdr_h + menu_count * row_h + pad > menu_h`, wheel scroll steps `menu_scroll_row` inside the open menu).
  - `menu_x = clamp(mouse_x - menu_w / 2, bx0 + pad, max(bx0 + pad, bx1 - menu_w - pad))`.
  - `menu_y = clamp(mouse_y - round(10.0 * scale_eff), by0 + pad, max(by0 + pad, by1 - menu_h - pad))`.

---

#### 3.2.4 Camera Controller State Machine

1. **Arrow Keys (Continuous per frame):**
   - `KEY_LEFT` (`105`) / `KEY_RIGHT` (`106`): `yaw_deg = fmod_pos(yaw_deg ± arrow_yaw_deg_s * dt, 360.0)` (`2.4° / 20ms cycle` = `120°/s`).
   - `KEY_UP` (`103`) / `KEY_DOWN` (`108`): `pitch_deg = clamp(pitch_deg ± arrow_pitch_deg_s * dt, 12.0, 65.0)`.
   - Disabled only when an active text input holds focus AND uses arrows for caret movement (in RS2, chatbox does not consume Left/Right unless Shift/text-box modal is focused; standard chatbox leaves arrows free for camera!).
2. **Middle-Mouse Drag Orbit (`c == 2`):**
   - `EVF_PRESS`: `orbit_dragging = true`, `mode = CAMERA_ORBIT`, record `(orbit_last_x, orbit_last_y)`.
   - `EV_POINTER_MOTION`: `dx = (x - orbit_last_x) / backing_scale`, `dy = (y - orbit_last_y) / backing_scale`; `yaw_deg = fmod_pos(yaw_deg + dx * orbit_sens_yaw, 360.0)`; `pitch_deg = clamp(pitch_deg + dy * orbit_sens_pitch, 12.0, 65.0)`.
   - `EVF_RELEASE` or `EV_FOCUS(0)`: `orbit_dragging = false`, `mode = NORMAL`.
3. **Mouse Wheel Zoom (`EV_POINTER_AXIS`):**
   - If `smooth_zoom == true` and pointer is over 3D viewport: `target_distance = clamp(target_distance + a * 64.0, 280.0, 1200.0)`; exponential smoothing `distance += (target_distance - distance) * (1 - exp(-14.0 * dt))`.
   - If `smooth_zoom == false`: `distance = 600.0` (canonical 2009 fixed zoom).
4. **Terrain Height Avoidance:**
   - Compute orbital eye `(eye_x, eye_y, eye_z)` from `(pivot, yaw_deg, pitch_deg, distance)`.
   - Sample ground height `h_cam = sample_terrain_height(eye_x, eye_z, player.plane)`.
   - Enforce `eye_y = max(eye_y, h_cam + min_ground_clear)` so the camera never clips underground on hills/bridges.
5. **Compass Snap-to-North:**
   - Left-click Compass widget -> `yaw_deg = 0.0` immediately (snaps North up).

---

#### 3.2.5 Keyboard, Hotkeys, UTF-8 Chat & 2009 Chat Effect Parser

##### Canonical December 2009 Keybindings (Post-8 July 2009)
| Key (Linux evdev) | Action |
| :--- | :--- |
| `F1` (`59`) | Open/focus **Inventory** (`149`) |
| `F2` (`60`) | Open/focus **Worn Equipment** (`387`) |
| `F3` (`61`) | Open/focus **Prayer / Curses** (`271`) |
| `F4` (`62`) | Open/focus **Magic Spellbook** (`192`/`193`/`430`) |
| `F5` (`63`) | Open/focus **Combat Options** (`884`) |
| `F9` (`67`) | **Quick Chat** auto-response to last Quick Chat message |
| `F10` (`68`) | Open **Quick Chat** hierarchical menu |
| `F11` (`87`) | Repeat last **Quick Chat** phrase |
| `Esc` (`1`) | Cancel `USE_TARGET` -> else close open Context Menu -> else close open Modal Interface (Bank/GE/Trade/WorldMap/etc.) -> else toggle Inventory (`149`). *(Requires `WIN_CFG_NO_ESC_QUIT`.)* |
| `Tab` (`15`) | Quick-reply PM to `router.last_pm_sender` (opens PM input prompt in chatbox). |
| `Enter` (`28` / `96`) | If chat input non-empty: parse effects & emit `CHAT` packet (`/` prefix routes to Clan Chat); if empty: open Quick Chat menu. |
| `Ctrl` (`29`/`97`) + Click | Optional QoL (`ctrl_run_qol`, default `false`): sends single-walk run-toggle flag with `WALK` packet. |

##### UTF-8 Text Editing (`std/unicode.asm`)
- Committed scalars arrive via `EV_TEXT` (`a = unicode_scalar`) or XKB fallback.
- Reject control chars (`cp < 0x20` or `0x7F..0x9F`).
- Append via `unicode.utf8_encode_bounded(cp, &buf[len], cap - len)` respecting byte & character caps (`80` chars public/clan chat, `255` chars PM, `50` chars Notes, `12` chars username/clan name).
- Backspace deletes one full UTF-8 scalar (scanning backward past continuation bytes `0x80..0xBF`).
- Caret advance uses `unicode.display_width(cp)` + `ttf.asm` glyph metrics.

##### 2009 Overhead Chat Color & Animation Prefix Parser
Strict case-insensitive grammar: `[color_code:][anim_code:]Message` (color MUST precede animation; no whitespace before colon; max 1 color + 1 animation; stripped before chatbox logging; rendered **only** in overhead text when `Chat Effects == On`):

| Prefix | Code | Overhead Visual Behavior |
| :--- | :---: | :--- |
| `yellow:` (default), `red:`, `green:`, `cyan:`, `purple:`, `white:` | `0..5` | Solid RGB color (`#FFFF00`, `#FF0000`, `#00FF00`, `#00FFFF`, `#FF00FF`, `#FFFFFF`). |
| `flash1:`, `flash2:`, `flash3:` | `6..8` | Rapid alternating 2-color flash (8 toggles over 150 cycles: red↔yellow, cyan↔blue, dark-green↔pale-green). |
| `glow1:`, `glow2:`, `glow3:` | `9..11` | Smooth multi-stop HSV/RGB cycle over 150 cycles. |
| `wave:` | `1` | Per-glyph vertical sine offset: $\Delta y_i = \lfloor 5 \sin(0.3 \cdot c + 0.5 \cdot i) \rfloor$. |
| `wave2:` | `2` | Per-glyph diagonal sine offset: $\Delta x_i, \Delta y_i = \lfloor 4 \sin(0.3 \cdot c + 0.5 \cdot i) \rfloor$. |
| `shake:` | `3` | High-frequency damped vibration settling after first 60 cycles. |
| `scroll:` | `4` | Right-to-left horizontal marquee across overhead clip width. |
| `slide:` | `5` | Drops in from top (cycles `0..15`), holds (`16..134`), exits bottom (`135..150`). |

---

#### 3.2.6 Drag-and-Drop & `Use -> Target` State Machines

```
[NORMAL]
  |-- LMB Press on Inventory(149) or Bank(762) occupied slot --> [DRAG_PENDING] (record start_x, start_y)
  |-- Select "Use" on Item or "Cast" on Spell -----------------> [USE_TARGET] (highlight slot, change cursor)

[DRAG_PENDING]
  |-- LMB Release (dist < threshold_px) -----------------------> Execute slot Primary Left-Click Op -> [NORMAL]
  |-- Pointer Motion (hypot(dx, dy) >= round(4 * scale)) ------> [DRAG_ACTIVE] (draw 60% alpha item ghost)

[DRAG_ACTIVE]
  |-- LMB Release on valid destination slot in same container:
  |     * Inventory(149): emit IF_MOVE_SUB(149, src_slot, dst_slot, mode=SWAP)
  |     * Bank(762) item slot: emit IF_MOVE_SUB(762, src_slot, dst_slot, mode = bank_insert ? INSERT : SWAP)
  |     * Bank(762) tab header (0..8 or '+' new tab): emit BANK_MOVE_TO_TAB(src_slot, dst_tab)
  |-- LMB Release outside valid target / Esc / RMB ------------> Cancel drag -> [NORMAL]

[USE_TARGET]
  |-- LMB Click on valid Target (NPC/Loc/Obj/Player/InvSlot) --> Emit USE_ITEM_ON_* / SPELL_ON_TARGET -> [NORMAL]
  |-- Esc / Click empty space / Right-click "Cancel" ----------> Clear use_active -> [NORMAL]

[MANDATORY GLOBAL ABORT TRANSITIONS — Evaluated on Every Event & Server Packet]
  |-- EV_FOCUS(flags == 0) (Window / Alt-Tab focus loss) ------> Abort DRAG_PENDING/DRAG_ACTIVE & SCROLL_THUMB,
  |                                                              release CAMERA_ORBIT, zero held_keys[0..3] & mods!
  |-- EV_RESIZE (Window or DPI scale changed) -----------------> Close CONTEXT_MENU, abort SCROLL_THUMB, recompute
  |                                                              drag.threshold_px = round(4.0 * scale_eff).
  |-- S2C_INTERFACE_OPEN / S2C_INTERFACE_CLOSE / STRONG lock --> If modal changes or drag.src_interface / use_src_interface
  |   (e.g., incoming hit closes Bank, Trade closes, teleport)   hides, immediately abort DRAG_*, USE_TARGET, & CONTEXT_MENU!
  |-- S2C_CONTAINER_FULL / S2C_CONTAINER_DELTA ----------------> If container[drag.src_slot].item_id != drag.src_item_id,
                                                                 immediately abort DRAG_* / USE_TARGET (prevents stale swap!).
```

---

### 3.3 Arbitrary-Resolution Layout & UI Engine (`client/ui`)

#### 3.3.1 Hybrid Retained Widget Tree + Immediate Draw List Architecture

The UI engine separates **layout & state retention** (dirty-flagged widget tree in Hydro) from **stateless rendering** (flat per-frame `UiDrawCmd` buffer consumed identically by the Software SD compositor and GPU HD overlay pass):

- **Software (SD) Backend:** Executes `UiDrawCmd` directly onto `blit.BlitSurface` using:
  - `std/gfx/blit.asm`: Premultiplied `0xAARRGGBB` `blend_over`, `BlitCopyOp`, `BlitScaleOp`, `BlitRoundOp`, `BlitMaskView`.
  - `std/gfx/sdf.asm`: 16× subpixel AA `SdfDiscRing` (Data Orbs, Minimap rim), `SdfRoundRectBezel` (stone panels, tooltips, buttons), `SdfRoundRectShadow` (modals, context menu), `SdfSeg16` (HP bars, connectors).
  - `std/gfx/ttf.asm`: `TtfFont` + 512-slot `TtfCacheEntry` (`TTF_WORKSPACE_SZ = 1,081,344 B`) for arbitrary-DPI crisp fonts (`cmap` fmt 4 & 12, 4× vertical SSAA).
  - `std/gfx/boxdraw.asm`: Procedural `render_mask` for debug/console overlays & crisp hairline frames.
- **GPU (HD) Backend:** Batches `UiDrawCmd` into instanced textured/SDF quads + dynamic glyph atlas (populated from `ttf.asm` alpha masks) with single-pass scissor clipping.

#### 3.3.2 Core Hydro UI Structs (`AnchorRule`, `UiNode`, `UiDrawCmd`)

```hydro
enum AnchorPoint: u8
    TOP_LEFT      = 0
    TOP_CENTER    = 1
    TOP_RIGHT     = 2
    CENTER_LEFT   = 3
    CENTER        = 4
    CENTER_RIGHT  = 5
    BOTTOM_LEFT   = 6
    BOTTOM_CENTER = 7
    BOTTOM_RIGHT  = 8
    FILL          = 9      // Stretches between left/top and right/bottom insets
end

enum UiWidgetKind: u8
    CONTAINER     = 0
    VIEWPORT_3D   = 1
    SPRITE        = 2
    NINE_SLICE    = 3
    SDF_BEZEL     = 4
    SDF_ORB       = 5
    TEXT_LABEL    = 6
    TEXT_INPUT    = 7
    ITEM_GRID     = 8      // Inventory 4x7, Bank 8xN, Trade, Price Checker
    SCROLL_VIEW   = 9
    MINIMAP_DISC  = 10
    MODEL_PREVIEW = 11     // Dialogue chathead / Equipment preview
    CUSTOM_KAHLUA = 12     // Declarative Kahlua-driven panel
end

struct AnchorRule
    anchor:       AnchorPoint  // +0
    size_mode_x:  u8           // +1   0=fixed_dp, 1=percent_parent, 2=fill_inset, 3=aspect_fit
    size_mode_y:  u8           // +2   0=fixed_dp, 1=percent_parent, 2=fill_inset, 3=aspect_fit
    safe_area:    u8           // +3   1 = apply viewport safe-area padding (notches / ultrawide)
    inset_x:      f32          // +4   dp offset from anchor X (or left inset for FILL)
    inset_y:      f32          // +8   dp offset from anchor Y (or top inset for FILL)
    inset_r:      f32          // +12  right inset (used when FILL or size_mode_x == 2)
    inset_b:      f32          // +16  bottom inset (used when FILL or size_mode_y == 2)
    pref_w:       f32          // +20  preferred width in dp (or fraction 0..1 if percent_parent)
    pref_h:       f32          // +24  preferred height in dp
    min_w:        f32          // +28
    min_h:        f32          // +32
    max_w:        f32          // +36  (0 = unbounded)
    max_h:        f32          // +40  (0 = unbounded)
end
const assert(sizeof(AnchorRule) == 44)
const assert(alignof(AnchorRule) == 4)

struct LayoutRect
    x: i32                     // +0
    y: i32                     // +4
    w: i32                     // +8
    h: i32                     // +12
end
const assert(sizeof(LayoutRect) == 16)

struct UiNode
    id:             u32            // +0   (interface_id << 16) | component_id
    kind:           UiWidgetKind   // +4
    _pad0:          u8             // +5   Explicit pad before flags
    flags:          u16            // +6   VISIBLE | INTERACTIVE | CLIP_CHILDREN | DRAGGABLE | SCROLLABLE | DIRTY
    z_order:        i16            // +8
    _pad1:          u16            // +10  Explicit pad before parent_idx
    parent_idx:     i32            // +12  -1 for root
    first_child:    i32            // +16
    next_sibling:   i32            // +20
    rule:           AnchorRule     // +24..67  (44 B)
    rect:           LayoutRect     // +68..83  (16 B — solved physical pixel rect)
    clip_rect:      LayoutRect     // +84..99  (16 B — intersected ancestor scissor rect)
    scroll_y:       i32            // +100
    scroll_max_y:   i32            // +104
    // Visual & RS2 binding payload
    sprite_id:      i32            // +108
    color_argb:     u32            // +112
    font_id:        u8             // +116
    text_align:     u8             // +117  0=L, 1=C, 2=R
    alpha_u8:       u8             // +118  255 = opaque, <255 = translucent HUD
    _pad2:          u8             // +119  Explicit pad before op_mask
    op_mask:        u16            // +120  Bitmask of enabled RS2 right-click ops (1..10)
    kahlua_hook_id: u16            // +122  0 = none; else registered Kahlua layout/anim callback
    data_offset:    u32            // +124  Offset into per-tree string / item-grid arena
end
const assert(sizeof(UiNode) == 128)
const assert(alignof(UiNode) == 4)

// Stateless immediate-mode UI draw command (48 bytes, consumed identically by GPU Pass 7 & SW Blit)
enum UiDrawOp: u8
    SOLID_RECT   = 0
    SPRITE_QUAD  = 1
    NINE_SLICE   = 2
    SDF_BEZEL    = 3
    SDF_DISC_ORB = 4
    GLYPH_RUN    = 5
    MINIMAP_ROT  = 6
end

struct UiDrawCmd
    op:          UiDrawOp      // +0
    blend_mode:  u8            // +1   0=premul_over, 1=opaque, 2=additive
    slice_inset: u8            // +2   corner slice px (for NINE_SLICE) or SDF radius_px
    font_id:     u8            // +3
    dst_rect:    LayoutRect    // +4..19   (16 B — physical pixel destination rect)
    clip_rect:   LayoutRect    // +20..35  (16 B — physical pixel hardware/SW scissor rect)
    color_argb:  u32           // +36      premultiplied 0xAARRGGBB tint / fill
    atlas_or_id: u32           // +40      packed UV rect index, sprite_id, or string arena offset
    aux_param:   u32           // +44      orb fill Q8.8 / yaw_rs2 / glyph byte length
end
const assert(sizeof(UiDrawCmd) == 48)
const assert(alignof(UiDrawCmd) == 4)
```

#### 3.3.3 Responsive Layout Solver Equations (Any Aspect Ratio: `4:3` .. `32:9` & Portrait)

Let $(W, H)$ be the physical client surface dimensions (`win.client_w`, `win.client_h`), $s = \text{backing\_scale} \times \text{user\_ui\_scale}$ be the effective pixel scale (`user_ui_scale` $\in [0.75, 2.0]$), and $(P_x, P_y)$ be the safe-area margin.

##### Mode A — Fixed-Aspect Classic Mode (`interface 548`)
Canonical virtual canvas is $W_v = 765,\; H_v = 503$ (3D viewport sub-rect $[4, 4, 516, 338)$ = `512×334`):
- **Integer-Scale Mode (optional crisp pixel setting):**
  $$k = \max\left(1, \min\left(\left\lfloor \frac{W}{765} \right\rfloor, \left\lfloor \frac{H}{503} \right\rfloor\right)\right)$$
- **Fit-Aspect Mode (default):**
  $$k = \min\left(\frac{W}{765.0}, \frac{H}{503.0}\right)$$
- Centered virtual canvas origin:
  $$x_0 = \left\lfloor \frac{W - 765 k}{2} \right\rfloor, \quad y_0 = \left\lfloor \frac{H - 503 k}{2} \right\rfloor$$
  All `548` child widgets transform via $(x_{\text{px}}, y_{\text{px}}) = (x_0 + x_v k,\; y_0 + y_v k)$ with black pillarbox/letterbox outside $[x_0, x_0 + 765k) \times [y_0, y_0 + 503k)$.

##### Mode B — Arbitrary-Resolution RS2 HD Mode (`interface 746`)
1. **Full-Bleed 3D Viewport:** `VIEWPORT_3D` fills $[0, 0, W, H)$ at native resolution.
2. **Effective Scale Clamping (prevents HUD overlap on narrow/portrait screens):**
   $$s_{\text{eff}} = \min\left(s,\; \frac{W}{765.0},\; \frac{H}{503.0}\right)$$
   On ultrawide (`21:9`, `32:9`), optional `hud_max_span_dp` clamps outer HUD margins symmetrically so Minimap and Chatbox remain within comfortable eye travel.
3. **Per-Node Anchor & Inset Solver (Top-Down Single Pass):**
   Given parent rect $(P_x, P_y, P_w, P_h)$:
   - Width:
     $$w = \begin{cases} \text{round}(\text{pref\_w} \cdot s_{\text{eff}}) & \text{fixed\_dp} \\ \text{round}(P_w \cdot \text{pref\_w}) & \text{percent\_parent} \\ P_w - \text{round}((\text{inset\_x} + \text{inset\_r}) \cdot s_{\text{eff}}) & \text{fill\_inset} \end{cases}$$
     Clamped to $[\text{min\_w} \cdot s_{\text{eff}},\; \text{max\_w} \cdot s_{\text{eff}}]$ (and analogously for $h$).
   - Position $(x, y)$:
     - `TOP_LEFT`: $x = P_x + \text{inset\_x} \cdot s_{\text{eff}},\quad y = P_y + \text{inset\_y} \cdot s_{\text{eff}}$
     - `TOP_RIGHT`: $x = P_x + P_w - w - \text{inset\_x} \cdot s_{\text{eff}},\quad y = P_y + \text{inset\_y} \cdot s_{\text{eff}}$
     - `BOTTOM_LEFT`: $x = P_x + \text{inset\_x} \cdot s_{\text{eff}},\quad y = P_y + P_h - h - \text{inset\_y} \cdot s_{\text{eff}}$
     - `BOTTOM_RIGHT`: $x = P_x + P_w - w - \text{inset\_x} \cdot s_{\text{eff}},\quad y = P_y + P_h - h - \text{inset\_y} \cdot s_{\text{eff}}$
     - `CENTER`: $x = P_x + \lfloor(P_w - w)/2\rfloor + \text{inset\_x} \cdot s_{\text{eff}},\quad y = P_y + \lfloor(P_h - h)/2\rfloor + \text{inset\_y} \cdot s_{\text{eff}}$
4. **Responsive Breakpoints (`746` HUD Adaptation):**
   - **Stone Tab Dock (`14` tabs, each `33×36 dp`):**
     - If $W / s_{\text{eff}} \ge 1020\text{ dp}$: **1-Row Dock** (`14 × 33 = 462 dp` wide) anchored `BOTTOM_RIGHT`, with open side panel (`204×275 dp`) floating cleanly above it.
     - If $W / s_{\text{eff}} < 1020\text{ dp}$ (classic `4:3`, small window, or portrait `9:16`): automatically switches to **2-Row Dock** (`7` top + `7` bottom = `231 dp` wide) so it never collides with the Chatbox (`519 dp` wide).
   - **Collapsible Chatbox (`752`):**
     - Anchored `BOTTOM_LEFT` (`519×165 dp` expanded; `519×23 dp` filter-bar-only when collapsed via clicking active `All` tab).
     - On narrow portrait screens ($W / s_{\text{eff}} < 760\text{ dp}$): Chatbox width fluidly shrinks to `W / s_eff - 240 dp` (or collapses automatically when a modal opens).
   - **Non-Overlapping Modal Centering:**
     - Modals (Bank `762`, GE `105`, Trade `335`/`334`, Skill Guide `499`, Equipment Stats `667`, World Map `755`) compute the **free playfield box** $[x_{\min}, y_{\min}, x_{\max}, y_{\max})$ excluding the Minimap cluster, active Stone Panel, and expanded Chatbox, and center inside that free box (clamping to safe viewport bounds if the window is tiny).

---

#### 3.3.4 Complete December 2009 RS2 HD Interface & Widget Specifications

Every interface below maps directly to its canonical 2009 ID from `RUNESCAPE_2009_GAME_DESIGN_SPEC.md` §8.1 & §5:

| Interface | ID(s) | Anchor (`746`) | Exact Widget & Behavioral Specification |
| :--- | :---: | :---: | :--- |
| **Login Screen** | `744` | `CENTER` over 3D flyover | Username/Password `TEXT_INPUT`s, World Select modal, pre-login Graphics (`742`) & Audio (`743`) toggles, animated 3D camera flyover. **No Lobby.** |
| **Welcome Screen** | `378` | `CENTER` | Displayed immediately post-login (skipped in dangerous PvP/Wilderness or new character). Shows last login time/IP, Message Centre unread count, Membership days, Recovery/Email status, MOTW banner, **"Click Here to Play"** (`comp 45`). |
| **Minimap + 4 Data Orbs** | `746` cluster + `748, 749, 750, 747` (`880`) + `182` | `TOP_RIGHT` | Rotatable `MINIMAP_DISC` (`152×152 dp`) + Compass (LMB snap North) + World Map globe (`755`) + Advisor `?` (Roddeck) + Logout `X` (`182`). Four `SDF_ORB`s: **HP (`748`)** (red fill; green=poison, yellow=disease; display-only in 2009), **Prayer (`749`)** (cyan fill + glow when active; LMB=Quick-Prayers, RMB=`Select quick-prayers`), **Run (`750`)** (yellow/orange `0–100`; LMB=toggle Run, RMB=`Rest`), **Summoning (`747`)** (teal `0–60`; LMB=configured default op, RMB=`Follower details 662`, `Cast special`, `Attack`, `Call`, `Dismiss`, `Take BoB`, `Renew`, `Select left-click 880`). |
| **14-Tab Stone Control Panel** | `884, 320, 190/259, 149, 387, 271, 192/193/430, 891/662, 550, 551, 589/590, 261/742/743, 464, 187, 34` | `BOTTOM_RIGHT` | 1-row (`>=1020dp`) or 2-row (`<1020dp`) stone dock + `204×275 dp` content panel: **Combat `884`** (`F5`: styles, Auto-Retaliate, Special Attack bar `0–100%`), **Stats `320`** (24 skills Attack..Summoning, hover XP tooltip, click -> Skill Guide `499`), **Quests/Diaries `190`/`259`** (color-coded status, 7 diaries Easy/Med/Hard), **Inventory `149`** (`F1`: 4×7 `ITEM_GRID`, drag reorder), **Equipment `387`** (`F2`: 11 slots + buttons for Stats `667`, Kept on Death `102`, Price Checker `206`), **Prayer/Curses `271`** (`F3`: 27 Standard or 20 Ancient Curses + Quick-Prayer checkbox mode), **Magic `192`/`193`/`430`** (`F4`: 3 Sort modes [Level/Combat/Teleport], 4 Filters [Combat/Teleport/Skill/Misc], Defensive Casting toggle, Staffless Autocast LMB/RMB rules), **Objectives/Summoning `891`/`662`** (1 skill/quest goal bar; Summoning details on demand), **Friends `550`** (`200` P2P / `100` F2P), **Ignore `551`** (`100`), **Clan Chat `589`/`590`** (ranks, LootShare toggle, Clan Setup), **Options `261`** (Graphics `742`, Audio `743`, 1/2-button mouse, Chat Effects, Split PM, Accept Aid, House Options), **Emotes `464`** (incl. Skillcape & Air Guitar @ 500 tracks), **Music `187`** (~600+ tracks, Auto/Manual/Loop, unlocked count), **Notes `34`** (30 notes × 50 chars, 4 colors). |
| **Chatbox & Filter Bar** | `752` + `751` | `BOTTOM_LEFT` | `SCROLL_VIEW` scrollback + UTF-8 `TEXT_INPUT` + 8 filter buttons (`All`, `Game [On/Filter]`, `Public [On/Friends/Off/Hide]`, `Private [On/Friends/Off]`, `Clan`, `Trade`, `Assist`, `Report Abuse` pinned right). Translucent backdrop in `746`; collapsible via active `All` tab. Split PM overlay floats `8 dp` above chatbox when enabled. |
| **Bank & Bank PIN** | `762` (+ `763` inv) & `13` | `CENTER` (free playfield) | **Bank (`762`):** 9 tab headers (`Tab 0 ∞` + `Tabs 1..8` + `+` create tab; drag item to `+` creates tab; RMB `Collapse tab`; **no placeholders**), 8-column `SCROLL_VIEW` `ITEM_GRID`, live case-insensitive substring Search bar, `Swap`/`Insert` toggle, `Item`/`Note` toggle, 3 Deposit-All buttons (Inventory, Worn, BoB), Equipment Stats toggle, slot counter (`used / 68` F2P or `468` P2P). **Bank PIN (`13`):** 10-button keypad whose digits `0..9` shuffle to random slots after every digit click; hovered button hides its digit label. |
| **Grand Exchange** | `105` (+ `107` inv) | `CENTER` | 6 offer slots (`2` F2P, `6` P2P) showing progress bar (amber=active, green=complete, red=aborted); Buy/Sell setup view with live item search autocomplete, `-5%` / `Guide` / `+5%` price buttons, `+1/+10/+100/+1k/All` qty buttons, 2 collection slots. |
| **Trade (2-Screen)** | `335` (S1), `334` (S2), `336` (inv) | `CENTER` | **Screen 1 (`335`):** Dual 28-slot `ITEM_GRID`s, live GE Market Value & Trade Limit delta, `Accept`/`Decline`. Removing/reducing any stack triggers **flashing red `!`** markers on both windows and locks `Accept` for `5 ticks` (`3.0 s`). **Screen 2 (`334`):** Text-only item list confirmation. |
| **Make-X & Dialogues** | `905`/`916`, `241..244`, `228..236` | Inside `752` Chatbox | **Make-X:** Up to 10 item icons with `Make 1 / 5 / 10 / X / All` buttons (`Enter` numeric prompt for `X`). **Dialogues:** Animated 3D `MODEL_PREVIEW` chathead (`NPC`/`Player`), 1–4 text lines + `"Click here to continue"` (`Space` shortcut), or 2–5 clickable option rows (`1–5` number key shortcuts). |
| **Equipment Stats / Death / Price Checker** | `667`, `102`, `206` | `CENTER` | **Equipment Stats (`667`):** 11 worn slots + Attack/Defence/Other bonus table + Weight (kg). **Items Kept on Death (`102`):** Skull & Protect Item preview splitting Kept vs Risked items + total risk value. **Price Checker (`206`):** 28-slot `ITEM_GRID` summing live GE mid-prices. |
| **World Map** | `755` | `FILL` (inset `16 dp`) | Smoothly zoomable/pannable tile-pyramid map (`37.5%`, `50%`, `75%`, `100%`, `200%`), pulsing `"You are here"` marker, legend filters, location search, instant close via `Esc` or `X`. |
| **Skill Guides** | `499` | `CENTER` | Left category tabs + scrollable right list of `(level_req, item_icon, description)` rows for any of the 24 skills clicked in `320`. |

---

#### 3.3.5 Client-Side Kahlua UI Scripting (Sandboxed & Zero-Cheat Surface)

Kahlua scripts in `client/ui/scripts/*.lua` declare custom widget layouts, theme animations, tooltip formatters, and panel transitions while maintaining a **provably zero-cheat security boundary**:

1. **Strict Per-Frame Fuel Budget:** Each `kahlua_ui_tick` executes with a hard VM instruction counter limit (`100_000` ops/frame; `10_000` ops per widget event callback). Exceeding fuel aborts the callback cleanly and logs a diagnostic without stalling the frame.
2. **Capabilities Whitelist (No I/O, No Raw Memory, No Network):**
   - **Exposed (`native_id` `800..808` in §5.3.2):** Pure math/string helpers, `ui_get_varp`, `ui_get_varbit`, `ui_get_stat`, `ui_set_text`, `ui_set_color`, `ui_set_anchor`, `ui_set_visible`, `ui_animate`, and `ui_emit_intent(opcode, arg0, arg1)` (whitelisted UI button intents only — cannot synthesize arbitrary world clicks or mouse coordinates!).
   - **Denied:** Zero filesystem, zero socket/HTTP, zero OS syscalls, zero access to 3D entity world coordinates beyond what the HUD already displays (e.g., minimap/orb values).
3. **Immutable Read-Only State Proxy:** Kahlua reads client UI state (HP, Prayer, Run, Summoning, Skill levels, Inventory slots, Chat lines, Bank tab counts) through `ui_get_*` natives and a frozen read-only userdata proxy. Any attempted write raises a sandbox error.
4. **Validated Intent Emission:** Every `ui_emit_intent` call passes through the Hydro `InputRouter` validator, which verifies that the source `interface_id` is currently open and active before serializing the canonical client-to-server intent packet (`IF_BUTTON`, `INPUT_VALUE`, etc.).

---

#### 3.3.6 World Map (`interface 755`) Tile Pyramid & Cutscene Camera Runtime

1. **World Map (`interface 755`) Tile Pyramid Renderer (`client/ui/world_map.hydro`):**
   - **Pre-Baked Tile Pyramid (`.rpak` `RPAK_TYPE_TEX_ATLAS`):** `rs2009-toolkit pack` renders the entire `6400×6400` overworld (plane `0` surface + dungeon insets) into a `256×256` px QOI/LZ4 tile pyramid across 3 mip levels (`LOD0 = 4 px/tile` `200%`, `LOD1 = 2 px/tile` `100%`, `LOD2 = 1 px/tile` `50%/37.5%`).
   - **Viewport & Zoom/Pan:** Renders only visible `256×256` tiles intersecting `interface 755`'s `FILL` rect (arbitrary resolution, `0` full-world texture allocation; `<= 64` active tiles cached in a `16 MiB` LRU). Supports discrete RS2 zoom steps (`37.5%`, `50%`, `75%`, `100%`, `200%`) plus smooth mouse-wheel zoom/drag pan, pulsing `"You are here"` marker at `(player.x, player.y)`, clickable legend filters, and substring location search.
2. **Cutscene Camera Spline & Instanced Actor Runtime (`client/cutscene.hydro`):**
   - Driven by server-emitted `S2C_CAM_MOVETO` / `S2C_CAM_LOOKAT` / `S2C_CAM_SHAKE` / `S2C_CAM_RESET` packets (inside `S2C_INTERFACE_OPEN` / `VM_QUEST` cutscenes, companion spec §7.1.3).
   - **Cubic Hermite / Linear Speed Spline:** Smoothly interpolates `cam_eye` and `cam_target` in `20 ms` client cycles (`speed_const + accel * t`), overriding orbital `CameraState` while `cutscene_active == true`.
   - **Instanced Cutscene Actors:** Cutscenes execute inside a `RebuildRegion` dynamic instance (`x >= 6400`) where `T_SIM` spawns script-controlled `NPC` stand-ins and restores normal camera control on `S2C_CAM_RESET` or `Esc` skip (when skippable).

---

## Section 4: Server Simulation Engine (`server/tick`, `server/world`, `server/gameplay`, `server/store`)

**Target Era Freeze:** RuneScape 2 HD — December 2009 (Rev `550–578`, canonical `578`).  
**Implementation Stack:** **Hydro** (deterministic hot-path simulation, zero-GC) + **Sapphire `std/*`** (verified freestanding asm primitives) + **Kahlua** (bounded-GC content scripting).

---

### 4.1 Thread Ownership & Concurrency Architecture

All gameplay mutations are **strictly single-threaded** inside the Simulation Thread (`T0_SIM`). Network Reactor I/O workers (`T1..TN_NET`), Auth/Broker services (`T_SVC`), and Durable Persistence (`T_WAL`) communicate exclusively via lock-free, cache-line-isolated `std/ds/spsc.asm` (`SpscRing`, `192 B` header, 64-byte aligned) and `std/ds/seqlock.asm` (`Seqlock`, `64 B` header) telemetry blocks. No mutexes are ever acquired on the 600 ms simulation hot path.

```text
+-----------------------------+        SpscRing (inbound)        +------------------------------------------+
|  Net Reactor (T1..TN_NET)   |  =============================>  |  Simulation Thread (T0_SIM) — 600ms Tick |
|  - epoll/kqueue/win32_react |    IoMsg (24B, cap=16384/wkr)    |  - Sole mutator of World, Pools, Zones,  |
|  - Noise_XX / Frame         |                                  |    Collision, Containers, GE, Combat     |
|  - Per-socket rate cap      |  <=============================  |  - Drives Kahlua VM (bounded GC slack)   |
|    (<=16 pkts/player/tick)  |        SpscRing (outbound)       |  - Writes Seqlock<TickTelemetry>         |
+-----------------------------+    IoMsg (24B, cap=16384/wkr)    +------------------------------------------+
        |                                                            |                     ^
        v (SPSC AuthReq / AuthResp)       SpscRing (persist_req)     |                     | SpscRing (persist_ack)
+-----------------------------+           PersistJob (64B, cap=4096) v                     | PersistAck (32B, cap=4096)
|  Auth & Broker (T_SVC)      |                                  +------------------------------------------+
|  - std/crypto/argon2.asm    |                                  |  Persistence Worker (T_WAL)              |
|  - std/crypto/ed25519.asm   |                                  |  - Owns wal/kkv (std/storage or          |
|  - Multi-world session lock |                                  |    engine/os/storage_fs.asm on Mac/Win)  |
+-----------------------------+                                  |  - Runs fdatasync + periodic compact()   |
                                                                 +------------------------------------------+
```

#### Thread & Synchronization Primitives (Verified Sapphire `std`)
- **Thread lifecycle:** `std/os/thread.asm` (`spawn`, `join`).
- **Worker sleep/wake:** `std/os/sync.asm` (`futex_wait` / `futex_wake` on Linux/Darwin; `wait_on_address` / `wake_address_one` on Win64) wakes `T_PERSIST` immediately on high-priority WAL commits (Trade, GE fill, Death, Logout) while idling at 0% CPU between 30s checkpoints.
- **Metrics publication:** `T_SIM` publishes `TickTelemetry` via `std/ds/seqlock.asm` (`write_begin` → store fields → `write_end`) so admin/monitoring threads read consistent tick load without locking `T_SIM`.

---

### 4.2 Authoritative 600ms Drift-Corrected Tick Engine (`server/tick`)

#### 4.2.1 Monotonic Clock & Drift Compensation
Driven by `std/os/time.asm` (`clock_monotonic_ns(): u64` — `CLOCK_MONOTONIC` on Linux, `cntvct_el0/cntfrq_el0` on Darwin AArch64, `QPC/QPF` on Win64).

- **Nominal Period:** `TICK_NS = 600_000_000` (`600 ms`, `1.6667 Hz`).
- **Drift-Corrected Deadline Schedule:** Maintain `next_tick_ns: u64`. After executing tick `N`, advance `next_tick_ns += TICK_NS` (NOT `now + TICK_NS`) so sub-millisecond sleep jitter never accumulates phase drift.
- **Overrun Policy (Never Double-Tick Silently):** If `now >= next_tick_ns` after tick execution:
  1. Increment `telemetry.overrun_count` and record `overrun_ns = now - next_tick_ns` + per-phase nanosecond breakdown (`phase_ns[5]`).
  2. Emit structured warning log (`TICK_OVERRUN`, `world_cycle`, `elapsed_ms`, `phase_ns`).
  3. **Clamp deadline** to `next_tick_ns = now + TICK_NS` if `overrun_ns >= TICK_NS` (skip catch-up burst; never execute two ticks back-to-back without sleep, preserving 600ms client interpolation cadence and preventing tick-storm cascades).
- **Hybrid Sleep:** Sleep coarse remainder `(next_tick_ns - now) - 500_000 ns` via OS nanosleep, then spin-wait the final `<= 0.5 ms` using `std/atomic.asm` `spin_hint` for sub-50µs tick start precision.

```hydro
struct TickTelemetry            // 96 bytes (protected by std/ds/seqlock.asm Seqlock)
    world_cycle:     u64        // +0  monotonic tick counter (starts at 1)
    tick_start_ns:   u64        // +8
    tick_elapsed_ns: u64        // +16
    phase_ns:        [5]u64     // +24..63 [0]=Ingress/Global, [1]=NPC, [2]=Player, [3]=Sync, [4]=Flush/GC
    overrun_count:   u64        // +64
    active_players:  u32        // +72
    active_npcs:     u32        // +76
    kahlua_gc_us:    u32        // +80
    dirty_zones:     u32        // +84
    _pad:            u64        // +88
end
const assert(sizeof(TickTelemetry) == 96)
const assert(alignof(TickTelemetry) == 8)
```

#### 4.2.2 Exact 5-Phase Deterministic Tick Pipeline (`RUNESCAPE_2009_GAME_DESIGN_SPEC.md §1.2.2`)

Every tick executes these 5 phases in strict serial order on `T_SIM`:

| Phase | Sub-Stage | Exact Execution & Invariants |
|---|---|---|
| **Phase 1: Ingress & World Clocks** | 1a. Login Admit | Pop up to `50` authenticated logins from `login_in_ring`; assign lowest free `player_idx ∈ 1..2047` via `std/ds/bitset.asm` (`alloc_first_zero`); insert into spatial `Zone`; run `on_login` Kahlua hook; enqueue initial `RebuildNormal`/`RebuildRegion` + `GPI` init. |
| | 1b. Inbound SPSC Drain | Drain `net_in_ring` (`SpscRing` of `CmdFrame`) into per-player bounded staging buffers (hard cap `10` packets/player/tick, dropped excess logged). Dispatch in current PID order. Movement clicks overwrite route queue and purge `WEAK` scripts; interface/entity clicks validate open interface & slot ownership before enqueueing. |
| | 1c. Global World Timers | Advance global wheels: (1) **Farming global growth ticks** (5/10/20/40/80/160/320-min real-time clock checks), (2) **Grand Exchange match pass** (re-activate unpaused 4h-limit buy offers, process newly submitted offers, run 24h VWAP guide-price update), (3) **Ground Item wheel** (`100`-tick private→public transition, `200`-tick despawn), (4) **Temp Loc & Respawn wheel** (mining rocks, trees, doors `500`-tick auto-close, jammed door `100`-tick unlock), (5) **D&D / Dynamic Instance GC** (reclaim empty `x >= 6400` instances). |
| **Phase 2: NPC Tick** | *Ascending `npc_idx` (`0..32767`)* | Iterate set bits of `npc_active_bitset` via `bitset.find_next_set`:<br>2a. **Respawn/Delay:** If `RESPAWN_WAIT`, decrement `respawn_ticks` → reset HP/stats/`damageMap` at `spawn_tile` on `0`. If `delay > 0`, decrement.<br>2b. **NPC Soft Timer:** Max **1** soft timer slot per NPC (e.g., poison OR fishing spot move); fire at `0`.<br>2c. **NPC Queue:** Single-tier script queue.<br>2d. **7-State AI & Combat:** `IDLE/WANDER` (`1/8` wander roll) → `AGGRO_SCAN` (`PASSIVE`/`LEVEL_CHECK` w/ 1000-tick tolerance/`ALWAYS`/`FACTION_GWD`) → `APPROACH` → `COMBAT` (decrement `attack_cd`, roll hit, push `STRONG` damage onto target) → `RETREAT/LEASH` → `DYING` (`4–7` ticks, resolve 4-layer Drop Table + Damage Ownership on final tick) → `RESPAWN_WAIT`.<br>2e. **NPC Movement:** RS2 Dumb Pathfinding (`1` tile/tick, E/W before N/S, `NPC` clip flag `0x80000`, random cardinal step-off if target underneath), update `Zone` list + facing.<br>2f. **NPC Regen:** `+1` HP/stat every `100` ticks (60s). |
| **Phase 3: Shuffled-PID Player Tick** | *Fisher-Yates PID order* | If `world_cycle >= next_pid_shuffle_cycle`, shuffle `pid_order[0..active_count]` using Fisher-Yates with `std/algo.asm` `splitmix64(&world.rng_state)` and set `next_pid_shuffle_cycle = world_cycle + 100 + (splitmix64 % 51)` (`100–150` ticks). For each `pid` in `pid_order`:<br>3a. **Logout / Disconnect:** Block manual logout if `combat_timer > 0 || delay > 0 || modal_open`. Enforce `17`-tick (10s) combat timer, `100`-tick (60s) X-log timer, `500`-tick (5m) idle timer.<br>3b. **Delay Decrement:** If `delay > 0`, decrement; on `0` invoke queued continuation handler `(handler_id, step)`.<br>3c. **Action Queue (`STRONG`/`NORMAL`/`WEAK`/`SOFT`):** Run **before** player timers (§1.6.1). If any `STRONG` exists, close modals and purge all `WEAK`. Execute eligible FIFO entries (`execute_cycle <= world_cycle`).<br>3d. **Player Timers:** Tick **Soft Timers** (prayer drain, HP/stat regen, vengeance, freeze/TB immunity — never blocked) then **Normal Timers** (poison `30`-tick, antifire/antipoison `15`-tick, cannon — halt at `0` if modal or delayed). Migrate `pending_timers` → `active_timers` **after** pass (enables canonical 1-tick prayer flicking).<br>3e. **Interaction, Movement & Run Energy:** Evaluate target reach; if out of reach, dequeue `1` (walk) or `2` (run) steps, validate collision per step, apply June 2009 Agility-scaled run drain or Stand/Rest/Musician regen + parallel HP regen clocks, re-evaluate interaction on arrival (same-tick arrival interaction).<br>3f. **Combat, Prayer/Curses, Summoning, Skilling & Area Triggers:** Execute attack cycle (Melee/Ranged/Magic/Spec), Turmoil/Leech ramp, familiar combat/passive, skilling cycle, and Area Queue (multiway, Wilderness level, music, random-event suppression).<br>3g. **Scene & HUD Sync:** Flag `REBUILD_NORMAL`/`REBUILD_REGION` if `lx < 16 || lx >= 88 || ly < 16 || ly >= 88`; emit run energy/weight varp deltas. |
| **Phase 4: Zone & Entity Sync Snapshot** | *Per active player into Tick Scratch Arena* | 4a. **Zone Updates:** For each dirty `8×8` zone in player's `104×104` scene, pack `ObjAdd`/`ObjDel`/`ObjCount`/`LocAddChange`/`LocDel`/`MapProjAnim`/`MapAnim`/`SoundArea`.<br>4b. **GPI (`PlayerInfo`):** Bit-packed rev `550–578` delta for `15`-tile viewport (max `255` local players, add cap `32`/tick, `<= 5,000 B` `VAR_SHORT` budget) + byte-aligned update masks (`APPEARANCE`, `ANIMATION`, `GRAPHICS`, `HIT_1/2`, `FACE_ENTITY/TILE`, `CHAT`, `FORCE_MOVEMENT`, `MOVEMENT_TYPE`).<br>4c. **GNI (`NpcInfo`):** Bit-packed delta for `15`-tile viewport (max `255` local NPCs) + masks. |
| **Phase 5: Outbound Flush, Reset & Slack GC** | *Finalize & Reclaim* | 5a. Push `OutFrameRef` descriptors to `net_out_ring` (`SpscRing`), wake `T_NET`.<br>5b. Clear transient entity update masks, hit splat buffers, `moved_this_tick`, and dirty zone event lists.<br>5c. Finalize clean logouts: enqueue `PERSIST_LOGOUT` job to `T_PERSIST`, release `player_idx` bit.<br>5d. Enqueue periodic `30s` (`50`-tick staggered) dirty player snapshots to `T_PERSIST`.<br>5e. Advance `world_cycle += 1`, reset per-tick scratch arena offset to `0`.<br>5f. **Domain-Partitioned Kahlua Slack GC (§5.1.4):** If remaining slack `next_tick_ns - now > 50_000_000` (50 ms), unpause and sweep at most **1** domain VM (`core.gc_collect`) whose `gc_used >= gc_threshold` (`<= 1.5 ms` pause). |

---

### 4.3 Data-Oriented Entity Pools & Spatial Architecture (`server/world`)

#### 4.3.1 Fixed-Capacity Generational Pools (`std/os/vm.asm` + `std/slab.asm`)

All world entity storage is allocated once at boot via `std/os/vm.asm` (`alloc_rw`) and indexed by `u32` **Generational Handles** (`(gen: u16 << 16) | idx: u16`), eliminating dangling pointers across scripts, projectiles, and delayed hits. Backing slabs for variable-lifetime aux objects (timers, queued scripts, ground item nodes, GE offers) use `std/slab.asm` (`SlabPool`, `80 B` header, ABA-safe Treiber freelist with out-of-band `u32[slot_count]` `next_table`).

```hydro
struct EntityHandle             // 4 bytes — zero-cost value handle
    idx: u16                    // +0  pool slot index (Players: 1..2047; NPCs: 0..32767)
    gen: u16                    // +2  incremented on every free(); 0 = null handle
end
const assert(sizeof(EntityHandle) == 4)

struct PackedCoord              // 4 bytes — matches Spec §1.3.1
    bits: u32                   // (plane:2 << 28) | (x:14 << 14) | y:14
end
const assert(sizeof(PackedCoord) == 4)
```

##### Static Memory Budget (Boot-Allocated via `vm.alloc_rw`)

| Pool / Subsystem | Capacity | Record / Layout | Footprint | Allocator / Backing |
|---|---:|---|---:|---|
| **Players (SoA Hot + Cold)** | `2,048` (`1..2047`) | Hot `256 B` (coord, masks, combat, queues, zone link) + Cold `8,192 B` (skills, 28 inv, 14 equip, 496 bank, varps, timers, local lists) | **`17.3 MiB`** | `vm.alloc_rw` + `Bitset(2048)` |
| **NPCs (SoA Hot + Cold)** | `32,768` (`0..32767`) | Hot `128 B` (coord, def_id, state, hp, target, cd, zone link) + Cold `192 B` (damageMap[8], spawn, soft timer, masks) | **`10.5 MiB`** | `vm.alloc_rw` + `Bitset(32768)` |
| **Ground Items** | `65,536` | `48 B` (`item_id`, `amount`, `coord`, `owner_pid`, `state`, `ticks_left`, zone/wheel intrusive links, `gen`) | **`3.1 MiB`** | `SlabPool` over `vm.alloc_rw` |
| **Temp Locs & Projectiles** | `32,768` | `48 B` (`kind`, `id`, `coord`, `target`, `rot_shape`, `expire_cycle`, intrusive links, `gen`) | **`1.6 MiB`** | `SlabPool` over `vm.alloc_rw` |
| **Collision Grid (Active Regions)** | `1,024` regions × `4` planes | Flat `u32[4096]` (`16 KiB`) per `(region_id, plane)` allocated on demand from fixed pool | **`64.0 MiB`** | `SlabPool(16384, 4096)` |
| **Spatial Regions & Zones** | `1,024` regions (`65,536` zones) | `Zone` = `64 B` (intrusive list heads for players/NPCs/objs/locs + dirty flags) | **`4.2 MiB`** | `HashMap` (`std/ds/hashmap.asm`) + `SlabPool` |
| **Per-Tick Scratch Arena** | `1` (reset every tick) | GPI/GNI bit-packed packets, Zone deltas, BFS pathfinder scratch (`4096` ring + `128×128` grid) | **`32.0 MiB`** | `vm.alloc_rw` linear bump arena |
| **Outbound Packet Slab** | `16,384` frames | `512 B` + `4,096 B` tiered slabs for `T_SIM → T_NET` zero-copy handoff | **`36.0 MiB`** | `SlabPool` (`std/slab.asm`, lock-free) |
| **Total Fixed Server RAM** | — | Deterministic, zero fragmentation, zero OS page faults after warm-up | **`~168.7 MiB`** | — |

#### 4.3.2 Spatial Partitioning: Regions, Zones & Dynamic Instances

- **Region Table:** `std/ds/hashmap.asm` (`HashMap`, `32 B` header + `HmEntry` `24 B` slots, `cap_pow2 = 2048` → `48 KiB` table) mapping `key = ((region_x << 8) | region_y) as u64` → `*Region`.
- **`8×8` Zone Intrusive Linked Lists:** Each `Region` owns `4 × 8 × 8 = 256` `Zone` structs (one per `(plane, zx, zy)`). Entities store `zone_prev: u16, zone_next: u16` directly in their hot SoA slot:
  - **Enter / Leave / Move across Zone boundary:** Strict **O(1)** pointerless index relink (`0` allocations).
  - **Viewport Scan (`31×31` tiles = `±15`):** Touches at most `5 × 5 = 25` `Zone` heads on the player's `plane`, filtering by `|dx| <= 15 && |dy| <= 15`.
- **Dynamic Instance Allocator (`RebuildRegion`, `x >= 6400`):**
  - Static map occupies `x ∈ [0, 6399]` (`region_x ∈ [0, 99]`).
  - Dynamic space `x ∈ [6400, 16383]` (`region_x ∈ [100, 255]`, `y ∈ [0, 16383]`) is partitioned into `192 × 192` tile (`3 × 3` region) super-slots (`128 × 128` usable instance + `64`-tile empty buffer on E/N borders so a `104×104` client scene can never bleed into a neighbor).
  - Tracked by a `std/ds/bitset.asm` `Bitset` (`alloc_first_zero` on create, `clear` on destroy).
  - When building a `RebuildRegion` palette (`4 × 13 × 13` 26-bit entries: `(srcPlane<<24)|(srcZoneX<<14)|(srcZoneY<<3)|(rot<<1)`), the engine copies source `Loc`s, applies the canonical 90° CW rotation transform `(rot=1: (ly, 7-lx-(sx-1)), objRot=(objRot+rot)&3)`, and bakes rotated `ClipFlagBits` into the instance's `u32[4096]` collision slabs.

#### 4.3.3 Collision Grid & Zero-Allocation Pathfinding Engine

```hydro
struct CollisionPlane           // 16,384 bytes (16 KiB) per (region_id, plane)
    flags: [4096]u32            // index = ((x & 63) << 6) | (y & 63); matches Spec §1.3.4 verbatim
end
const assert(sizeof(CollisionPlane) == 16384)

struct BfsScratch               // Lives in T_SIM fixed workspace (67,616 B = ~66.0 KiB, zero per-call alloc)
    queue_x:   [4096]u16        // +0      8,192 B (8 KiB circular FIFO, mask 0xFFF)
    queue_y:   [4096]u16        // +8192   8,192 B (8 KiB)
    dirs:      [16384]u8        // +16384  16,384 B (16 KiB: 128x128 parent direction code 1..8)
    dist:      [16384]u16       // +32768  32,768 B (32 KiB: 128x128 BFS step cost)
    visited:   Bitset           // +65536  32 B std/ds/bitset.asm header (bit_count = 16384)
    vis_words: [256]u64         // +65568  2,048 B (2 KiB backing words: 128*128 / 64 = 256 u64 words)
end
const assert(sizeof(BfsScratch) == 67616)
const assert(alignof(BfsScratch) == 8)
```

1. **Smart BFS Pathfinder (Players & Smart NPCs):**
   - Window: `128 × 128` centered on `(src_x - 64, src_y - 64)`.
   - Reset: `bitset.clear_all(&bfs.visited)` zeroes `256` `u64` words (`2 KiB` — 64 AVX2 256-bit stores or 128 NEON 128-bit stores, `< 150 ns`). `dirs`/`dist` are only read for bits set in `visited`, eliminating `48 KiB` of per-call `memset`!
   - **Canonical 8-Direction Expansion Order:** `W (-1,0)`, `E (+1,0)`, `S (0,-1)`, `N (0,+1)`, `SW (-1,-1)`, `SE (+1,-1)`, `NW (-1,+1)`, `NE (+1,+1)`. Cardinals checked against `WALK_BLOCKED = 0x240100` (`GROUND | GROUND_DECOR | LOC`) + opposing wall bit; diagonals enforce the 3-tile check (dest + both orthogonal intermediates).
   - **Unreachable Fallback:** Scans `21 × 21` (`±10`) around `(dst_x, dst_y)` over visited bits minimizing `(chebyshev, dist_sq, bfs_cost)`.
   - **25-Checkpoint Turn Limit:** Walks parent `dirs` backward to `src`, emitting only direction-change checkpoints capped at `25` turns, then interpolates 1-tile steps into the player's `StepQueue` (`u32[64]` ring).
2. **RS2 NPC Dumb Pathfinding:**
   - Pure O(1) greedy step: compute `dx = sign(px - cx), dy = sign(py - cy)` against clamped closest tile `(cx, cy)` of `S × S` SW-anchored footprint. Try `(dx, dy)` first, then **always** `(dx, 0)` (East/West) before `(0, dy)` (North/South). Checks `WALK_BLOCKED | NPC (0x80000)` across all newly entered perimeter tiles. Produces authentic RS2 safespotting.
3. **Dual Line-of-Sight (Projectile Bresenham/DDA):**
   - Traces from attacker's closest tile to target's closest tile stepping in fixed-point (`16.16`), testing **Tier 2 Projectile flags** (`LOC_PROJ = 0x20000` and `WALL_*_PROJ = WALL_* << 9`) on crossed tile boundaries. Passes freely over `GROUND` (water/lava) and low fences (`blocksProjectile == false`).

---

### 4.4 Core Gameplay Engines: Hydro vs Kahlua Split

#### 4.4.1 Architectural Boundary

| Layer | Language | Responsibilities | Hard Rules |
|---|---|---|---|
| **Hot-Path Kernel** | **Hydro** | Combat math (`§2.3`), Special attacks (`§2.6`), Prayer/Curse fractional drain (`§3.1`), `stat_random` & XP (`§4.1`), Action queues & timer wheels (`§1.6`), Atomic `ContainerTransaction` ledger, GE matching engine (`std/ds/heap.asm`), 4-layer Drop Table resolver (`§6.2`), Collision/BFS/LOS, GPI/GNI encoding. | Zero GC, deterministic integer/fixed-point arithmetic, direct SoA access, never blocks. |
| **Content & Scripts** | **Kahlua** | Quest state machines, NPC dialogues, Boss custom phase scripts (GWD, Corporeal Beast, Tormented Demons, Jad), Skill recipes & Make-X flows, Minigame rule loops (Pest Control, Castle Wars, Barrows, Duel Arena), Achievement Diary hooks, D&Ds, Cutscenes. | Calls Hydro via typed C-ABI host bindings (`p_delay`, `queue_push`, `tx_begin/commit`, `spawn_npc`). Never mutates raw container slots directly. |

#### 4.4.2 Hydro Hot-Path Kernels

1. **Combat Math Kernel (`engine/combat.hydro`):**
   - Pure integer math matching `§2.3` verbatim (no floating-point non-determinism):
     - **Hit Chance:** `if A > D: hit = (rand_u64 % (2*(A+1))) >= (D+2)` else `hit = (rand_u64 % (2*(D+1))) < A`. Zero floating-point rounding drift!
     - **Melee / Ranged / Magic:** Exact `EffStr`/`EffAtk`/`EffDef`, **Turmoil** unified integer boost (`+15% Atk / +23% Str / +15% Def` + engaged target bonus capped at `+14 / +9 / +14`), **70/30 Magic Defence** for players vs `(NpcMagicLevel + 9)` for NPCs, **Dragon Claws** 4-tier cascading roll (`[M/2..M-1]`, `[3M/8..7M/8]`, `[M/4..3M/4]`, `[M/4..5M/4]`, fallback `1-1-0-0`/`0-0-0-0`), **Barrows 4-piece procs** (Dharok, Verac bypass, Guthan, Torag, Karil, Ahrim), **2009 Enchanted Bolts** (Ruby cap `100`, Diamond `+15%` ignore def, Dragonstone antifire negation, Onyx `+20%` + `25%` heal), **Protection Prayers / Deflect Curses** (`100%` PvM / `40%` PvP + `50%` chance `10%` reflect), **Divine/Elysian Spirit Shields**, **Vengeance** (`75%` reflect, `50`-tick CD).
2. **Prayer & Ancient Curses Drain Engine (`engine/combat.hydro`):**
   - Per-player `active_prayer_mask: u32`, `drain_counter: u32`, `prayer_points: u16`.
   - Soft Timer ticks every 600ms: `drain_res = 60 + 2 * prayer_bonus`; `drain_counter += sum(drain_effect)`; `while drain_counter >= drain_res { drain_counter -= drain_res; prayer_points -= 1; }`.
   - Mutual-exclusion bitmasks validated in O(1) bitwise AND on toggle; separate Standard vs Ancient Quick-Prayer preset masks.
3. **`stat_random` Gathering & XP Engine (`engine/skills.hydro`):**
   - XP stored as `i32` tenths (`0..2_000_000_000` = `200.0M` XP) across 24 skills (`SkillId 0..23`). Precomputed `u32[100]` XP table for O(1) level-up check.
   - Integer `stat_random(L_eff, low, high)`: `thresh = ((low * (99 - L_eff) + high * (L_eff - 1)) * 2 + 98) / 196`; succeeds iff `(splitmix64() & 0xFF) <= thresh`.
4. **Action Queue & Timer Wheel (`engine/entity.hydro`):**
   - Per-player `ActionQueue` backed by `SlabPool` of `QueuedScript` (`32 B`: `priority: u8`, `logout_policy: u8`, `execute_cycle: u64`, `kahlua_fn_ref: u32`, `arg0..1: u32`, `next: u32`).
   - `TimerWheel` for global timers (`256`-slot hashed wheel, O(1) insert/expire) + per-player `active_timers` & `pending_timers` lists (migrated post-pass so timers never fire on registration tick).
5. **Atomic `ContainerTransaction` Ledger & Grand Exchange Orderbook (`engine/economy.hydro`):**
   - **Two-Phase Commit (`ContainerTransaction`):**
     - Supports up to `8` participating containers (e.g., `PlayerA.inv`, `PlayerB.inv`, `TradeEscrow`, `GeSlot`, `Bank`, `LoanEscrow`).
     - **Phase 1 (Validate):** Acquire logical container locks in ascending `player_id` order (`min(A,B)` → `max(A,B)`). Stage all ops (`REMOVE`, `ADD`, `SET_LEND`) into a scratch journal. Assert: (a) every removal exists with exact `item_id` & `amount`, (b) free slot capacity holds, (c) no stack exceeds `INT32_MAX` (`2,147,483,647`), (d) **Zero-Sum Conservation** (`sum(removed[id]) == sum(added[id])` for non-faucet/non-sink ops), (e) 2009 15-min Trade Limit (`getTradeLimit15Min(qp, is_member)`) if `ENABLE_2009_TRADE_LIMIT`.
     - **Phase 2 (Commit or Rollback):** On any check failure, discard scratch journal (`0` mutations). On pass, apply journal atomically in memory, assign monotonic `tx_id: u64`, and push a WAL commit record to `T_PERSIST`.
   - **Grand Exchange Orderbook (`std/ds/heap.asm`):**
     - Each tradeable `item_id` maps to a `GeOrderBook` containing **two `MinHeap`s** (`std/ds/heap.asm`, `24 B` header + `HeapItem { key: u64, value: u64 }`):
       - **Asks (`MinHeap`):** `key = ((limit_price as u64) << 32) | (priority_seq & 0xFFFF_FFFF)` — lowest ask price first, FIFO on tie.
       - **Bids (`MaxHeap` via key inversion):** `key = ((0xFFFF_FFFF_u64 - (limit_price as u64)) << 32) | (priority_seq & 0xFFFF_FFFF)` — highest bid price first, FIFO on tie.
       - `value = offer_pool_idx as u64`.
     - Enforces canonical Dec 2009 **`±5%` guide price band** (`[max(1, floor(guide*0.95)), ceil(guide*1.05)]`), resting-maker execution price (`exec_price = maker.limit_price`) with instant buyer surplus refund, `4`-hour (`24,000`-tick) rolling buy limits, `OUT_OF_RNG` flagging on 24h VWAP update, and **CoinShare** (`guide_price` system sell listing + immediate `floor(guide_price * 0.95) / |E|` private coin splits).
6. **4-Layer Drop Table Resolver (`server/gameplay/drops.hydro`):**
   - Evaluates sequentially on `DYING` final tick: (1) **Always** drops, (2) **Main Table** (weighted integer roll `/128`, `/127`, `/512` → item or sub-table pointer to **RDT** `128`, **Gem Drop Table** `128→65` w/ Ring of Wealth & Legends' Quest gate, **Mega-Rare** `128→15` w/ RoW), (3) **Independent Summoning Charm** roll, (4) **Tertiary** rolls (Easy/Med/Hard Clue Scroll skipped if player owns any clue; Champion Scroll `1/5000`; Boss Heads).

#### 4.4.3 Deterministic Simulation Arithmetic Policy (`x86_64` ≡ `aarch64`)

To guarantee bit-identical `.rrec` replay hashes across `sysv_x64`, `aapcs64`, `darwin_a64`, `darwin_x64`, `win64_x64`, and `win64_a64` (Invariant 5, §8.3):
1. **Zero `f32`/`f64` or Host `libm` Inside `engine/` & `server/` Simulation:** Authoritative `600 ms` tick logic (`combat`, `skills`, `prayer`, `economy`, `path`, `drops`, `world`) MUST use **100% integer / fixed-point arithmetic** (`i32`, `u32`, `i64`, `u64`). Floating-point types (`f32`/`f64`) are restricted strictly to `render/`, `client/` visual interpolation, and `audio/`.
2. **Exact Integer Division & Shift Rules:** All percentages, prayer boosts, GE `±5%` price bands, and XP tenths (`xp_x10`) use explicit integer multiplication + truncating division (`(val * num) / den`) or fixed-point Q16.16 tables.
3. **Canonical Iteration Order:** `T0_SIM` iterates NPCs in ascending `npc_idx` (`0..32767`), Players in Fisher-Yates `pid_order`, and never iterates `HashMap` buckets in hash-seed order for gameplay side effects.
4. **Kahlua Script Determinism:** Server Kahlua domains (`VM_QUEST`, `VM_BOSS_AI`, `VM_SKILLS`, `VM_MINIGAME`, `VM_WORLD_EVT`) use Kahlua `integer` (`i64`) arithmetic and `world_rand_int(lo, hi)` (backed by `splitmix64` seeded from `RrecHeader.rng_seed`). Transcendental `math.sin`/`math.cos` calls are forbidden inside authoritative server gameplay scripts.

---

### 4.5 Crash-Safe Durable Persistence (`server/store`)

Built on `std/storage/wal.asm` (`Wal`, `32 B` handle; `WalRecHdr`, `16 B` header with `WAL_MAGIC = 0x314C4157` and `CRC32C` over `[flags || payload_len || payload]`) and `std/storage/kkv.asm` (`Kkv`, `96 B` handle; `KkvRecSubHdr`, `16 B`; `HashMap` in-memory index + optional `4 KiB` LZ4 scratch).
> **Cross-OS Ground Truth (§1.3.4):** Because Sapphire's `std/storage/wal.asm` and `std/storage/kkv.asm` currently import `std/os/linux_fs.asm` directly (Linux-only), macOS (`darwin_a64`, `darwin_x64`) and Windows (`win64_x64`, `win64_a64`) builds route through the thin `engine/os/storage_fs.asm` adapter over `std/os/fs.asm` (`pread`, `pwrite`, `flush`/`fdatasync`, `file_size`, `ftruncate`, `rename`, and Win32 `FlushFileBuffers` / `SetEndOfFile` / `MoveFileExA`), preserving the exact `Wal` (`32 B`) and `Kkv` (`96 B`) on-disk format and contracts.

#### 4.5.1 Anti-Duplication WAL (`econ.wal` via `std/storage/wal.asm`)

Every multi-player or high-value economy mutation (Trade, GE Submit/Match/Collect/Abort, Item Lending/Revocation, CoinShare, Clan Bank/Rank, Player Death drop) is emitted as a **single atomic WAL record** (`wal.append` + `wal.sync` (`fdatasync`)). Even under `kill -9` mid-tick, a Trade or GE fill either exists in full with valid `CRC32C` (replayed idempotently on restart via monotonic `tx_id`) or is truncated cleanly by `wal.recover` (both players revert to pre-tx state — **zero item duplication or deletion possible**).

```hydro
// WAL Record Flags (stored in WalRecHdr.flags, covered by CRC32C)
const WAL_TX_TRADE:      u32 = 0x0001
const WAL_TX_GE_SUBMIT:  u32 = 0x0002
const WAL_TX_GE_MATCH:   u32 = 0x0003
const WAL_TX_GE_COLLECT: u32 = 0x0004
const WAL_TX_LEND_MUT:   u32 = 0x0005
const WAL_TX_DEATH_DROP: u32 = 0x0006
const WAL_TX_CHECKPOINT: u32 = 0x00FF   // Marks KKV durability watermark

// On-Disk WAL Payload Layout (follows 16-byte WalRecHdr)
struct WalTxHeader              // 32 bytes (little-endian, 8-byte aligned)
    tx_id:        u64           // +0   strictly monotonic global transaction ID
    world_cycle:  u64           // +8   tick number when committed in T_SIM
    account_a:    u64           // +16  primary account_id (min(A, B) for 2-party tx)
    account_b:    u64           // +24  secondary account_id (0 for single-party tx)
end
const assert(sizeof(WalTxHeader) == 32)
const assert(alignof(WalTxHeader) == 8)

// Followed by:
//   num_deltas: u16, flags: u16, reserved: u32 (8-byte subheader)
//   deltas[num_deltas]: WalContainerDelta (24 bytes each)
struct WalContainerDelta        // 24 bytes (8-byte aligned, zero implicit padding)
    account_id:   u64           // +0
    container_id: u16           // +8   (0=Inv, 1=Equip, 2=Bank, 3=GeSlot0..5, 4=LoanEscrow, 5=Ground)
    slot:         u16           // +10
    item_id:      u32           // +12
    amount_delta: i32           // +16  signed delta (+add / -remove)
    new_amount:   u32           // +20  post-state assertion for idempotent replay
end
const assert(sizeof(WalContainerDelta) == 24)
const assert(alignof(WalContainerDelta) == 8)
```

#### 4.5.2 Binary Profile & World-State Store (`players.kkv` & `world.kkv` via `std/storage/kkv.asm`)

- **Key Space:**
  - `players.kkv`: `key = account_id: u64` → LZ4-compressed `PlayerProfileBlob` (`KKV_REC_PUT_LZ4`, `4 KiB` `lz4_scratch` configured via `kkv.set_lz4_scratch`).
  - `world.kkv`: `key = (domain: u8 << 56) | id: u56` — stores GE active offers (`domain=1`), GE 24h market stats (`domain=2`), Active Loans (`domain=3`), Clan Chat configs (`domain=4`), and `WAL_WATERMARK_TX_ID` (`domain=0, id=0`).
- **Schema Version & End-to-End Integrity:** Every `PlayerProfileBlob` begins with a `32`-byte header (`magic = "RS09"`, `schema_ver: u16`, `flags: u16`, `last_applied_tx_id: u64`, `saved_cycle: u64`, `payload_len: u32`, `payload_crc32c: u32` via `std/hash/crc32c.asm`), providing double verification (outer WAL `CRC32C` + inner schema `CRC32C`) and forward-compatible schema migration on load.
- **Compaction:** When `wal.write_off > 2 * live_estimated_bytes` (or every 6 hours during off-peak), `T_PERSIST` calls `kkv.compact(&db, "players.kkv.tmp", "players.kkv")` which streams live records to a temp file, `fdatasync`s, and atomically `rename`s over the live file.

#### 4.5.3 Non-Blocking Async Persistence Pipeline

`T_SIM` **never** performs disk I/O:
1. **Staggered Periodic Saves (Every 30s / 50 Ticks):** Each tick, `T_SIM` sweeps `1/50`th of active dirty players (`<= 41` players/tick), serializes each player's `PlayerProfileBlob` into a pre-allocated `16 KiB` slot from `persist_slab` (`SlabPool`), and pushes a `PersistJob` (`64 B`: `job_kind`, `account_id`, `tx_id`, `blob_ptr`, `blob_len`) into `persist_req_ring` (`SpscRing`, cap `4096`).
2. **Immediate High-Priority Commits:** Trades, GE matches/submissions, Item Lending, Deaths, and Logouts enqueue `PersistJob` immediately on the commit tick and call `sync.futex_wake` on `T_PERSIST`.
3. **Worker Execution (`T_PERSIST`):** Pops jobs in batches (up to `64` jobs or until empty), appends all `WAL_TX_*` records via `wal.append`, executes **one group-commit `wal.sync` (`fdatasync`)** per batch, writes `kkv.put` for player blobs, returns `blob_ptr` to `persist_slab`, and pushes `PersistAck` to `persist_ack_ring`.
4. **Crash Recovery Sequence on Boot:**
   1. Open `players.kkv` and `world.kkv` via `kkv.open` (invokes `wal.recover` internally, truncating any torn tail and rebuilding the `HashMap` index).
   2. Read `WAL_WATERMARK_TX_ID` from `world.kkv`.
   3. Open `econ.wal` via `wal.open` + `wal.recover`.
   4. Scan `econ.wal` via `wal.read_at`: for every record with `tx_id > WAL_WATERMARK_TX_ID`, apply `WalContainerDelta`s idempotently to affected `PlayerProfileBlob`s (skipping any player whose `last_applied_tx_id >= tx_id`) and GE/Loan tables, flush updated blobs to `kkv`, advance `WAL_WATERMARK_TX_ID`, and `kkv.sync`.

#### 4.5.4 Multi-World Single-Session Lock & Login/Logout Handoff

Prevents simultaneous dual-world login duplication (`RUNESCAPE_2009_GAME_DESIGN_SPEC.md §8.4.4`):

```text
  Client Login (World W)
        │
        ▼
  [T_PERSIST] Acquire distributed lock:
              account_lock:{account_id} = { world_id: W, session_id, lease_until: now + 30s }
              (atomic CAS / NX; if held by W' != W && lease valid -> REJECT code 5 ALREADY_LOGGED_IN)
        │ (Lock acquired)
        ▼
  [T_PERSIST] kkv.get(players.kkv, account_id) -> verify schema_ver & CRC32C -> push LoginReady to T_SIM
        │
        ▼
  [T_SIM]     Admit player in Phase 1a (player_idx 1..2047). T_PERSIST renews lease every 10s.
        │
        ▼ (Logout / X-Log timeout / Idle timeout in Phase 3a -> 5c)
  [T_SIM]     Remove player from Zone/World, serialize final PlayerProfileBlob, enqueue PERSIST_LOGOUT
        │     (Player slot freed in T_SIM, but account remains LOCKED until durable commit!)
        ▼
  [T_PERSIST] wal.sync(econ.wal) -> kkv.put(players.kkv, account_id, final_blob) -> kkv.sync(players.kkv)
        │
        ▼ (ONLY AFTER fdatasync SUCCEEDS)
  [T_PERSIST] Release account_lock:{account_id} (CAS matching session_id) -> world-hop now safe!
```

**Crash Lease Safety:** If World `W` dies hard (`kill -9`), its `30s` lock lease expires only after `T_PERSIST` fails to renew; cluster coordinator fences `W` before allowing another world to mount `W`'s WAL/KKV shard or take over `account_id`, ensuring no stale writer can ever overwrite newer state.

---

## Section 5: Kahlua Scripting Runtime, VM Partitioning, W^X JIT & Content Authoring

> **Verified Against Real Kahlua Sources:** Every symbol, struct offset, `KVal` tag, error code, native dispatch ABI, JIT callback contract, and Lua 5.5 / typing construct in this section is verified directly against `kahlua/lib.asm`, `kahlua/jit_rt.asm`, `kahlua/vm_loop.asm`, `src/core.hydro`, `src/vm.hydro`, `src/std.hydro`, `src/comp.hydro`, `tests/host_test.asm`, and `tests/cases/typing_*.lua`.

---

### 5.1 Exact Kahlua Embedding & VM Partitioning Architecture

Kahlua is a freestanding, zero-libc **Lua 5.5** register VM written in **Hydro** and dual-arch **Sapphire** assembly (`x86_64` + `aarch64`). Because Kahlua owns zero OS resources—the host supplies every VM state buffer, contiguous heap slice, native dispatcher, and W^X JIT code allocator—the RS2009 engine embeds Kahlua deterministically inside both the authoritative `600 ms` game server and the sandboxed `20 ms` client UI runtime.

#### 5.1.1 Sapphire Import & Emit Wiring

```asm
// script/host.asm
import "kahlua/lib.asm" as klua
import "std/os/vm.asm"  as osvmm

// Constants exported by kahlua/lib.asm:
//   klua.KAHLUA_VM_SIZE = 256
//   klua.KAHLUA_ERR_OK   = 0
//   klua.KAHLUA_ERR_COMP = 1
//   klua.KAHLUA_ERR_RT   = 2
//   klua.KAHLUA_ERR_FUEL = 3
//   klua.KAHLUA_ERR_OOM  = 4

region rodata
    emit klua.rodata
end

region text
    emit klua.text
end
```

#### 5.1.2 Public C/ABI Embedding Surface (`kahlua/lib.asm` Zero-Byte Aliases)

| Public Symbol | Internal Target | Exact Signature (`sysv_x64` / `aapcs64`) | Semantics |
| :--- | :--- | :--- | :--- |
| `klua.kahlua_init` | `vm.kahlua_vm_init` | `(vm: *VmState, heap_ptr: *u8, heap_bytes: u64) -> i32` | Initializes 256-byte `VmState`, coalescing free-list + small-bins allocator inside `[heap_ptr, heap_ptr+heap_bytes)`, and opens Kahlua stdlib (`1..99`). Returns `0` on success. |
| `klua.kahlua_eval` | `vm_loop.kahlua_vm_eval` | `(vm: *VmState, src_ptr: *const u8, src_len: u64, fuel: u64, out_buf: *u8, out_cap: u64) -> (out_len: u64, err: i32)` | Single-pass compiles, typechecks, and executes a Lua 5.5 source chunk under `fuel` budget (used **once** per module at boot/hot-reload; wrapped behind 2-arg `eval_script(vm, job_ptr)` in `script/host.asm` to satisfy the `<= 4` GP arg Win64 rule). |
| `klua.kahlua_register_native` | `vm.kahlua_vm_register_native` | `(vm: *VmState, name_ptr: *const u8, name_len: u64, native_id: u32) -> i32` | Binds global `_ENV[name] = KVal{KVAL_NATIVE, native_id, 0}`. IDs `>= 100` fast-path to `host_dispatch_fn`. |
| `klua.kahlua_set_host_dispatch` | `vm.kahlua_vm_set_host_dispatch` | `(vm: *VmState, dispatch_fn: u64)` | Stores host native trampoline at `vm.host_dispatch_fn` (`+128`). |
| `klua.kahlua_set_jit_hooks` | `vm.kahlua_vm_set_jit_hooks` | `(vm: *VmState, alloc_rw_fn: u64, seal_exec_fn: u64, free_fn: u64)` | Installs dual-arch W^X JIT allocator/sealer/free hooks at `vm + 208/216/224`. |
| `klua.kahlua_new_ext_str` | `vm.kahlua_vm_new_ext_str` | `(vm: *VmState, ptr: *const u8, len: u64) -> *u8` | Allocates 32-byte `KStr` header (`gc.flags = STR_FLAG_EXT = 1`) wrapping read-only `.rpak` / `.rodata` bytes with zero copy. |
| `klua.kahlua_set_global_str` | `vm.kahlua_vm_set_global_str` | `(vm: *VmState, name_ptr: *const u8, name_len: u64, kstr_ptr: *u8) -> i32` | Roots `kstr_ptr` and binds `_ENV[name] = kstr_ptr`. |

> **Ground-Truth Bytecode vs Source Note (`kahlua/lib.asm`):** `kahlua/lib.asm` intentionally exposes single-pass source compilation (`comp.kahlua_compile` inside `kahlua_eval`) rather than a binary bytecode deserializer. Accordingly, `.rpak` (`RPAK_TYPE_KAHLUA_SRC = 11`, §7.3.1) stores offline-validated, symbol-linked, minified Lua 5.5 source modules that each domain VM evaluates **once** at boot (`~2–5 ms` total) to populate resident `KClosure`/`KProto` handlers, which are then invoked **zero-reparse** on every tick via `kahlua_call_handler` (§5.1.6).

#### 5.1.3 Verified `KVal` & `VmState` Binary Layout (`src/core.hydro`)

Every host native and GC scheduler interacts with Kahlua strictly through these verified `layout=c` offsets:

```
KVal (16 bytes, const assert sizeof == 16):
  +0  tag:  u32   // 0=NIL, 1=BOOL, 2=INT, 3=FLOAT, 4=STR, 5=TABLE, 6=CLOSURE, 7=NATIVE, 8=HANDLE, 0xFFFFFFFF=TOMB
  +4  aux:  u32   // BOOL: 0/1 | NATIVE: native_id | HANDLE: handle_kind (high 16) + flags (low 16)
  +8  data: u64   // INT: i64 | FLOAT: IEEE-754 f64 bits | STR/TABLE/CLOSURE: GC ptr | HANDLE: packed generational handle

VmState (256 bytes, const assert sizeof == 256):
  +0   heap_base: *u8          +8   heap_size: u64        +16  free_list: *BlockHdr   +24  gc_all: *GCHdr
  +32  gc_used: u64            +40  gc_threshold: u64     +48  gc_paused: u32         +52  err_kind: u32
  +56  stack: *KVal            +64  frames: *CallFrame    +72  gc_roots: *u64         +80  env: *KTable
  +88  open_upvals: *KUpval    +96  out_buf: *u8          +104 out_cap: u64           +112 out_len: u64
  +120 fuel: u64               +128 host_dispatch_fn: u64 +136 stack_top: u32         +140 frame_count: u32
  +144 gc_root_top: u32        +148 last_nret: u32        +152 err_val: KVal (16 B)   +168 gc_count: u64
  +176 comp_proto_root:*KProto +184 gc_gray: *GCHdr       +192 stack_cap: u32         +196 frame_cap: u32
  +200 gc_root_cap: u32        +204 pad2_hi: u32          +208 jit_alloc_fn: u64      +216 jit_seal_fn: u64
  +224 jit_free_fn: u64        +232 small_bins: *u64
```

#### 5.1.4 Domain-Isolated VM Partitioning & Tick-Slack GC Scheduling

Rather than running all 2009 RuneScape content in one monolithic Lua heap (where a single mark-sweep pass over thousands of quest/boss/minigame tables could spike latency), the engine partitions scripts across **isolated domain VMs**, each backed by a contiguous `osvmm` virtual memory slab:

| VM Domain | Process | Count | Heap Size | JIT Arena | Hosted Systems | Max GC Pause Budget |
| :--- | :--- | :---: | :---: | :---: | :--- | :---: |
| **`VM_QUEST`** | Server | 1 | `16 MiB` | `1 MiB` | 160 Quests, 7 Achievement Diaries, Dialogue continuations, Cutscenes, *Unstable Foundations* | `<= 1.5 ms` |
| **`VM_BOSS_AI`** | Server | 1 | `8 MiB` | `1 MiB` | GWD (×4), Corporeal Beast, Tormented Demons, Fight Cave/Jad, DKs, KQ, Barrows, KBD, Chaos Ele, Mole, Bork, Revenants | `<= 1.0 ms` |
| **`VM_SKILLS`** | Server | 1 | `12 MiB` | `1 MiB` | 24 Skills interactions, Crafting/Herblore/Smithing/Fletching recipes, Farming patches, Hunter traps, Summoning scrolls, Random Events | `<= 1.2 ms` |
| **`VM_MINIGAME`** | Server | 1 | `8 MiB` | `512 KiB` | Soul Wars, Castle Wars, Pest Control, Barbarian Assault, Stealing Creation, Mobilising Armies, FoG, Duel Arena, Clan Wars, D&Ds | `<= 1.0 ms` |
| **`VM_WORLD_EVT`** | Server | 1 | `4 MiB` | `512 KiB` | Transportation networks (gliders, fairy rings, spirit trees, ships), shops, GE/Assist hooks, Treasure Trails | `<= 0.6 ms` |
| **`VM_STAGING`** | Server (Dev) | 1 | `8 MiB` | `0` (interp) | Off-tick compilation, typecheck, and smoke-validation for zero-downtime hot-reload (Section 5.5) | Off-tick |
| **`VM_CLIENT_UI`** | Client | 1 | `4 MiB` | `512 KiB` | CS2-equivalent HUD widgets, Quest Tab colorizer, Skill Guide, Minimap/Orb tooltips, Bank/GE UI layout, client-only effects | `<= 0.5 ms` |

**Deterministic Tick-Slack GC Discipline (`< 2 ms` ceiling):**
1. **Pause During Critical Logic:** At the start of each `600 ms` server tick's logic phase (Inbound -> NPCs -> Shuffled-PID Players), the engine sets `vm.gc_paused = 1` (`[vm + 48] = 1`) on all 5 server VMs, unless `vm.gc_used >= (vm.heap_size * 7) / 8` (emergency safety valve prevents `KAHLUA_ERR_OOM`).
2. **Slack-Time Round-Robin Sweep:** After `Sync -> Flush` completes (typically `< 40 ms` into the `600 ms` tick), the engine inspects `[vm + 32]` (`gc_used`) vs `[vm + 40]` (`gc_threshold`) across the 5 domain VMs. At most **one** domain VM per tick whose `gc_used >= gc_threshold` has `vm.gc_paused = 0` restored and `core.gc_collect(vm)` invoked. Because each domain heap is `4–16 MiB` and holds only its own domain tables/closures, each stop-the-world mark-sweep completes in **`0.4–1.5 ms`**, strictly inside tick slack time with zero jitter on packet flush or `600 ms` cadence.
3. **Client Frame Discipline:** On the client (`20 ms` / `50 Hz` frame), `VM_CLIENT_UI` runs GC only between frame present and next input poll when `gc_used >= gc_threshold` (`2 MiB` threshold inside `4 MiB` heap -> `< 0.5 ms` pause).

---

#### 5.1.5 Cross-OS Dual-Arch JIT (`jit_x64` / `jit_a64`) W^X Bridge

Kahlua's `vm_loop.asm` performs **Tier 1 OSR compilation** on hot loops (`KProto.hot_count` at offset `+84`, with a 3-strike OSR deopt blacklist in its upper 16 bits; `MAX_JIT_CODE_LEN = 512` bytecode ops, `JIT_BUF_CAP = 16384` scratch bytes). When `vm.jit_alloc_fn != 0` and `vm.jit_seal_fn != 0`, Kahlua emits native `x86_64` (`jit_x64`) or `aarch64` (`jit_a64`) machine code into a scratch buffer, then calls the host via `kahlua/jit_rt.asm`:

```
jit_alloc_cb(arg0 = size: u64)                     -> ret0 = rw_ptr: *u8   (0 on fail)
jit_seal_cb (arg0 = rw_ptr: *u8, arg1 = size: u64) -> ret0 = rx_ptr: *u8   (0 on fail)
jit_free_cb (arg0 = rx_ptr: *u8, arg1 = size: u64) -> void
jit_entry_cb(vm, base_ptr, fuel, fr, entry_pc)     -> (ret0 = status: i64, ret1 = rem_fuel: u64)
```

To avoid `mmap`/`VirtualAlloc` syscall overhead on every hot prototype and guarantee strict **W^X** (never simultaneously writable and executable except where macOS `MAP_JIT` hardware-enforces per-thread APRR toggling), the engine allocates a **per-VM 4 KiB-page JIT Code Pool** and wires OS-specific hooks through `klua.kahlua_set_jit_hooks`:

| OS / Arch | `jit_alloc_rw(size)` | `jit_seal_rx(rw_ptr, size)` | I-Cache & Memory Barrier | `jit_free(rx_ptr, size)` |
| :--- | :--- | :--- | :--- | :--- |
| **Linux `x86_64`** | `mmap(NULL, align4k(size), PROT_READ\|PROT_WRITE, MAP_PRIVATE\|MAP_ANONYMOUS, -1, 0)` | `mprotect(rw_ptr, align4k(size), PROT_READ\|PROT_EXEC)` | Hardware-coherent on `x86_64` (no flush needed). | `munmap(rx_ptr, align4k(size))` |
| **Linux `aarch64`** | `mmap(NULL, align4k(size), PROT_READ\|PROT_WRITE, MAP_PRIVATE\|MAP_ANONYMOUS, -1, 0)` | `mprotect(rw_ptr, align4k(size), PROT_READ\|PROT_EXEC)` | Per-64B-line `dc cvau, x0` -> `dsb ish` -> `ic ivau, x0` -> `dsb ish` -> `isb`. | `munmap(rx_ptr, align4k(size))` |
| **macOS `darwin_a64`** | Sub-allocate 16B-aligned slice from VM's pre-mapped `MAP_JIT` arena (`PROT_READ\|PROT_WRITE\|PROT_EXEC \| MAP_JIT`), then call `pthread_jit_write_protect_np(0)` (thread RW, non-X). | Call `pthread_jit_write_protect_np(1)` (thread RX, non-W), then `sys_icache_invalidate(rw_ptr, size)`. | `sys_icache_invalidate` (executes `dc cvau` + `ic ivau` + `isb`). | Mark slice free in arena bitmap; bulk `munmap` on VM teardown/reload. |
| **Windows `x86_64` / `aarch64`** | `VirtualAlloc(NULL, align4k(size), MEM_COMMIT\|MEM_RESERVE, PAGE_READWRITE)` | `VirtualProtect(rw_ptr, align4k(size), PAGE_EXECUTE_READ, &old_prot)` | `FlushInstructionCache(GetCurrentProcess(), rw_ptr, size)` (mandatory on `aarch64`, safe no-op on `x86_64`). | `VirtualFree(rx_ptr, 0, MEM_RELEASE)` |

```asm
// Sapphire dual-arch macOS darwin_a64 W^X seal hook (matches kahlua/jit_rt.asm jit_seal_cb)
// Inputs: abi.arg0 = rw_ptr, abi.arg1 = size -> Outputs: abi.ret0 = rx_ptr
jit_seal_darwin_a64:
    do
        let ptr @ abi.s0, sz @ abi.s1
        frame save abi.lr, abi.s0, abi.s1, align 16
            ptr := abi.arg0
            sz  := abi.arg1
            abi.arg0 := 1
            invoke darwin.pthread_jit_write_protect_np   // Toggle thread APRR to RX
            abi.arg0 := ptr
            abi.arg1 := sz
            invoke darwin.sys_icache_invalidate          // Coherent icache flush
            abi.ret0 := ptr
        end
        ret
    end
```

---

#### 5.1.6 Zero-Reparse Per-Tick Callback Dispatch (`kahlua_call_handler`)

Calling `klua.kahlua_eval` on every `600 ms` tick would re-lex and re-compile Lua source on every invocation and discard `KProto.hot_count` / `KProto.jit_code`. Instead, `script/host.asm` (paired with a 35-line `kahlua_vm_call_closure` export in `vendor/kahlua/src/vm.hydro` + `kahlua/lib.asm`) drives per-tick and per-interaction callbacks with **zero parsing, zero string hashing, and `<= 4` GP arguments**:

1. **Boot-Time Handler Table Registration:** During module load (`kahlua_eval` run once per `.rpak` script bundle), each exported handler registers its `KClosure` into a GC-rooted `_ENV.__handlers` array table at its dense `u32` `handler_id` (`id_lock.toml`, e.g., `H_DREZEL_DLG = 7101`).
2. **O(1) Per-Tick Invocation (`script/host.asm:call_handler(vm, ctx)` — 2 GP args):**
   ```hydro
   struct KahluaCallCtx
       handler_id: u32         // +0   dense index in _ENV.__handlers
       nargs:      u32         // +4   0..4 KVal arguments
       fuel:       u64         // +8   per-call instruction budget (§5.2.1)
       args_ptr:   *const KVal // +16  caller stack array of [4]KVal (KVAL_HANDLE, KVAL_INT, KVAL_TABLE)
       ret_val:    KVal        // +24..39 (16 B output slot0)
       out_buf:    *u8         // +40  optional diagnostic buffer
       out_cap:    u32         // +48
       err_code:   i32         // +52  KAHLUA_ERR_* (0 = OK)
   end
   const assert(sizeof(KahluaCallCtx) == 56)
   const assert(alignof(KahluaCallCtx) == 8)
   ```
   - Looks up `fn_val = __handlers.arr[handler_id - 1]` (`KVAL_CLOSURE`) in **O(1)** and writes it to `vm.stack[0]`.
   - Copies `args_ptr[0..nargs-1]` into `vm.stack[1..nargs]`, sets `vm.stack_top = 1 + nargs`, `vm.frame_count = 0`, `vm.fuel = ctx.fuel`, `vm.err_kind = 0`.
   - Invokes `vm.vm_do_call(vm, 0, nargs, 1, 0, 0)` → `vm_loop.vm_run_fast(vm, 0)` → `vm.vm_eval_finish(vm, rc)`, copying `vm.stack[0]` into `ctx.ret_val`.
   - **JIT Preservation:** Because the `KClosure` and its `KProto` remain live across ticks, `cp.hot_count` reaches `4` on the 4th call (`vm_loop.asm:1502`), compiling native `x86_64`/`aarch64` machine code via `vm_jit_compile` and entering `.enter_jit` directly on every subsequent tick!

---

### 5.2 Fuel Metering, Sandboxing & Fault Isolation

#### 5.2.1 Exact Instruction Fuel Budgets

Kahlua decrements `vm.fuel` (`[vm + 120]`) on every bytecode dispatch and JIT back-edge. Fuel exhaustion (`KAHLUA_ERR_FUEL = 3`) is **uncatchable**—even `pcall(function() while true do end end)` unwinds immediately to the host (verified in `tests/host_test.asm` Test 8c).

| Gameplay Hook Category | Target VM | Fuel Budget (Ops) | Approx. Wall Time (Interp / JIT) | Rationale |
| :--- | :--- | :---: | :---: | :--- |
| **Dialogue / Cutscene Step** | `VM_QUEST` | `25,000` | `~0.15 ms` / `~0.02 ms` | Evaluates quest varbits, formats NPC/player text, queues modal widget |
| **Quest / Loc / Item Interaction** | `VM_QUEST` / `VM_SKILLS` | `40,000` | `~0.25 ms` / `~0.03 ms` | Multi-step requirement checks + atomic `ContainerTransaction` |
| **Boss AI Tick (Per Active Boss)** | `VM_BOSS_AI` | `30,000` | `~0.18 ms` / `~0.02 ms` | Phase transition, prayer-switch math, AoE tile targeting, projectile spawn |
| **Skill Action / Recipe Tick** | `VM_SKILLS` | `15,000` | `~0.09 ms` / `~0.01 ms` | Success roll, item consume/produce, XP award, pet/random-event check |
| **Minigame Global Tick (Per Room)** | `VM_MINIGAME` | `100,000` | `~0.60 ms` / `~0.08 ms` | Team score aggregation, Soul Wars Avatar/Obelisk control, timer sync |
| **Client UI Frame / Widget Event** | `VM_CLIENT_UI` | `20,000` | `~0.12 ms` / `~0.01 ms` | Bounded strictly within `20 ms` (`50 Hz`) render frame |
| **Module Load / Hot-Reload Init** | `VM_STAGING` | `2,000,000` | `~10 ms` (off-tick) | Compiles & registers chunk tables, runs smoke assertions |

#### 5.2.2 Uncatchable Fault Recovery & Transaction Rollback

Every server script invocation runs inside a host **Script Guard Frame**:

```
ScriptGuard.invoke(vm, chunk_or_fn, fuel_budget, ctx):
  1. Open implicit/explicit ContainerTransaction scope (txn_id = ctx.active_txn = 0).
  2. Call kahlua_eval / vm_call(vm, ..., fuel_budget, diag_buf, 1024).
  3. Inspect err_code:
     - KAHLUA_ERR_OK (0):
         If ctx.active_txn != 0 -> auto-commit or assert script committed; return OK.
     - KAHLUA_ERR_FUEL (3) | KAHLUA_ERR_RT (2) | KAHLUA_ERR_OOM (4) | KAHLUA_ERR_COMP (1):
         a) ROLLBACK: If ctx.active_txn != 0 -> inv.txn_abort(ctx.active_txn) (zero item duplication!).
         b) SAFE STATE: Clear player.active_dialogue / cancel suspended queue entry;
            if Boss AI faulted, fall back to safe idle/melee-default state for this tick.
         c) DIAGNOSTIC: Emit structured log {world_cycle, vm_domain, err_code, script_id,
            actor_handle, diag_buf[0..out_len], vm.frame_count} to server telemetry ring.
         d) ISOLATE: Reset vm.stack_top = 0, vm.frame_count = 0, vm.open_upvals = nil;
            NEVER stall the 600 ms tick or crash the server!
```

#### 5.2.3 Sandbox Restrictions & Zero-Copy `.rpak` External Strings

- **Strict Sandbox:** Kahlua has zero `io`, `os`, `package`, `debug`, or raw pointer APIs. Scripts cannot inspect memory, open files, spawn threads, or bypass `global <const> *` guards.
- **Zero-Copy `.rpak` Strings (`kahlua_new_ext_str`):** Static string pools inside memory-mapped `.rpak` archives (18,000+ item names & examine texts, 160 quest journal paragraphs, NPC dialogue lines, and interface labels) are exposed via `klua.kahlua_new_ext_str(vm, rpak_str_ptr, rpak_str_len)`. Kahlua allocates only a 32-byte `KStr` header (`STR_FLAG_EXT = 1`), hashes with FNV-1a, and supports full `==` equality and table-key lookup against heap strings (`tests/host_test.asm` Test 7) without copying megabytes of immutable text into GC heaps.

---

### 5.3 Complete Host Native API Surface (`native_id` Dispatch Table)

#### 5.3.1 Opaque Generational `KVal` Handles & Dispatch ABI

Scripts **never** receive raw pointers. All engine entities cross the FFI boundary as `KVAL_HANDLE` (`tag = 8`) or packed `KVAL_INT` (`tag = 2`):

```
KVal (KVAL_HANDLE, tag = 8):
  aux  = (handle_kind: u16 << 16) | (flags: u16)
  data = (generation: u32 << 32)  | (slot_index: u32)

Handle Kinds (aux >> 16):
  1 = H_PLAYER    (validates player_pool[slot].gen == generation && online)
  2 = H_NPC       (validates npc_pool[slot].gen == generation && alive)
  3 = H_LOC       (packed region_id + loc_id + loc_type + rot)
  4 = H_TXN       (active ContainerTransaction; invalidated immediately on commit/abort)
  5 = H_INSTANCE  (dynamic region allocation handle)
  6 = H_MINIGAME  (minigame session handle)

Tile Packing (KVAL_INT, tag = 2 — RuneScape canonical 30-bit packed coord):
  tile_packed = ((plane & 3) << 28) | ((x & 0x3FFF) << 14) | (y & 0x3FFF)
```

**Host Dispatch ABI (`src/std.hydro:2223`, `tests/host_test.asm:549`):**
- Built-in stdlib uses `native_id` `1..99`. Host APIs use `native_id >= 100`.
- Entry: `arg0 = vm (*VmState)`, `arg1 = native_id (u32)`, `arg2 = nargs (u32)`.
- Arguments reside at `vm.stack[base .. base + nargs - 1]` where `base = vm.stack_top - nargs` (`vm.stack = [vm + 56]`, `vm.stack_top = [vm + 136]`).
- Host validates `KVal.tag`, `aux >> 16`, and entity generation on every call. On invalid/stale handle, host returns `-1` (raises Lua runtime error) or `nil` for query functions.
- Host writes `nret` return values into `vm.stack[base .. base + nret - 1]` and returns `nret` in `ret0`. If the host native triggers Kahlua heap allocation (`kahlua_new_ext_str`), it reloads `[vm + 56]` before writing return slots.

#### 5.3.2 Master `native_id` Dispatch Table (`100..999`)

##### Module `world` (`100..199`) — Spatial, Clipping, Spawns & Audio/VFX
| `native_id` | Lua Binding | Signature | Behavior |
| :---: | :--- | :--- | :--- |
| `100` | `world_cycle` | `() -> integer` | Current authoritative `worldCycle` (`600 ms` tick counter). |
| `101` | `world_tile` | `(x: integer, y: integer, plane: integer) -> integer` | Packs `(x, y, plane)` into canonical 30-bit `tile_packed`. |
| `102` | `world_tile_xyz` | `(tile: integer) -> (integer, integer, integer)` | Unpacks `tile_packed` into `(x, y, plane)`. |
| `103` | `world_clip_flags` | `(tile: integer) -> integer` | Returns 32-bit `ClipFlags` bitmask for tile. |
| `104` | `world_has_los` | `(from_tile: integer, to_tile: integer) -> boolean` | Projectile line-of-sight raycast (respects low walls vs solid walls). |
| `105` | `world_spawn_loc` | `(loc_id: integer, tile: integer, loc_type: integer, rot: integer, ticks: integer) -> userdata` | Spawns temporary loc for `ticks` (`0` = permanent until despawn); updates collision map. |
| `106` | `world_despawn_loc` | `(loc: userdata) -> boolean` | Removes temporary loc and restores base collision flags. |
| `107` | `world_spawn_ground_item` | `(item_id: integer, qty: integer, tile: integer, owner: userdata?, ticks: integer) -> boolean` | Spawns ground item (private to `owner` for 100 ticks, then public for 200 ticks). |
| `108` | `world_gfx` | `(tile: integer, gfx_id: integer, height: integer, delay: integer)` | Broadcasts tile `SpotAnim` to players in 15-tile view range. |
| `109` | `world_projectile` | `(from_tile: integer, target: userdata\|integer, gfx_id: integer, start_h: integer, end_h: integer, delay: integer, speed: integer, slope: integer)` | Enqueues projectile packet from `from_tile` to entity handle or destination `tile_packed`. |
| `110` | `world_sound_area` | `(tile: integer, sound_id: integer, radius: integer, delay: integer)` | Broadcasts area sound effect (`AREA_SOUND`). |
| `111` | `world_rand_int` | `(lo: integer, hi: integer) -> integer` | Deterministic tick-seeded PRNG integer in `[lo, hi]`. |
| `112` | `world_rpak_str` | `(table_id: integer, entry_id: integer) -> string` | Returns zero-copy `kahlua_new_ext_str` from `.rpak` string table. |

##### Module `player` (`200..299`) — Stats, Position, Varps/Varbits & Feedback
| `native_id` | Lua Binding | Signature | Behavior |
| :---: | :--- | :--- | :--- |
| `200` | `player_stat` | `(p: userdata, skill_id: integer) -> (integer, integer)` | Returns `(current_boosted_level, base_level)` (`1..99` scale). |
| `201` | `player_add_xp` | `(p: userdata, skill_id: integer, xp_x10: integer) -> boolean` | Awards fixed-point tenths-of-XP (e.g., `675` = `67.5 XP`); fires level-up modal if crossed. |
| `202` | `player_hp` | `(p: userdata) -> (integer, integer)` | Returns `(cur_hp, max_hp)` (canonical 2009 `1–99` scale). |
| `203` | `player_prayer` | `(p: userdata) -> (integer, integer)` | Returns `(cur_prayer_x10, max_prayer_x10)` and active prayer bitmask via `player_prayer_active`. |
| `204` | `player_prayer_active` | `(p: userdata, prayer_id: integer) -> boolean` | Checks standard Prayer (`0..28`) or Ancient Curse (`29..48`, Dec 2009). |
| `205` | `player_energy` | `(p: userdata, delta: integer?) -> integer` | Reads or adjusts run energy (`0..10000` hundredths). |
| `206` | `player_pos` | `(p: userdata) -> integer` | Returns player's current `tile_packed`. |
| `207` | `player_tele` | `(p: userdata, tile: integer, anim_id: integer?, gfx_id: integer?) -> boolean` | Teleports player atomically; clears walk queue & active combat. |
| `208` | `player_anim` | `(p: userdata, anim_id: integer, delay: integer?)` | Sets player animation mask for current sync tick (`-1` resets). |
| `209` | `player_gfx` | `(p: userdata, gfx_id: integer, height: integer, delay: integer)` | Sets player `SpotAnim` mask. |
| `210` | `player_msg` | `(p: userdata, msg: string)` | Sends `MESSAGE_GAME` chatbox line. |
| `211` | `player_get_varp` | `(p: userdata, varp_id: integer) -> integer` | Reads signed 32-bit `player.varps[varp_id]`. |
| `212` | `player_set_varp` | `(p: userdata, varp_id: integer, val: integer)` | Writes `varp` and marks dirty for `VARP_SMALL`/`VARP_LARGE` sync. |
| `213` | `player_get_varbit` | `(p: userdata, varbit_id: integer) -> integer` | Extracts `(varp[base] >>> lsb) & mask`. |
| `214` | `player_set_varbit` | `(p: userdata, varbit_id: integer, val: integer)` | Updates bit-slice in backing `Varp` and marks dirty for client multi-loc/NPC morph sync. |
| `215` | `player_set_skull` | `(p: userdata, skull_icon: integer, ticks: integer)` | Applies PK/Abyss/Bounty skull icon and timer. |
| `216` | `player_qp` | `(p: userdata) -> integer` | Returns total Quest Points (`varp[101]`, max `295` in Dec 2009). |

##### Module `npc` (`300..399`) — Boss & Monster Control
| `native_id` | Lua Binding | Signature | Behavior |
| :---: | :--- | :--- | :--- |
| `300` | `npc_spawn` | `(npc_id: integer, tile: integer, instance: userdata?) -> userdata` | Spawns NPC in overworld or dynamic instance; returns `H_NPC`. |
| `301` | `npc_despawn` | `(n: userdata) -> boolean` | Marks NPC for removal at end of tick. |
| `302` | `npc_pos` | `(n: userdata) -> integer` | Returns NPC SW anchor `tile_packed`. |
| `303` | `npc_hp` | `(n: userdata) -> (integer, integer)` | Returns `(cur_hp, max_hp)`. |
| `304` | `npc_heal` | `(n: userdata, amount: integer) -> integer` | Heals NPC clamped to `max_hp`; returns new HP. |
| `305` | `npc_anim` | `(n: userdata, anim_id: integer)` | Sets NPC animation mask. |
| `306` | `npc_gfx` | `(n: userdata, gfx_id: integer, height: integer, delay: integer)` | Sets NPC `SpotAnim` mask. |
| `307` | `npc_force_chat` | `(n: userdata, text: string)` | Sets NPC overhead `FORCE_CHAT` mask. |
| `308` | `npc_transform` | `(n: userdata, new_npc_id: integer)` | Morphs NPC definition (e.g., Tormented Demon overhead prayer icon, KQ phase 2). |
| `309` | `npc_face` | `(n: userdata, target: userdata\|integer)` | Faces target handle or `tile_packed`. |
| `310` | `npc_walk_to` | `(n: userdata, tile: integer) -> boolean` | Enqueues single-step NPC pathfinding step toward `tile`. |
| `311` | `npc_get_target` | `(n: userdata) -> userdata?` | Returns current combat target `H_PLAYER` or `nil`. |
| `312` | `npc_find_players` | `(tile: integer, radius: integer, out_tbl: table) -> integer` | Populates caller-preallocated `table.create` with nearby `H_PLAYER` handles; returns count. |

##### Module `inv` (`400..499`) — Atomic `ContainerTransaction` Inventory/Bank/Equip
| `native_id` | Lua Binding | Signature | Behavior |
| :---: | :--- | :--- | :--- |
| `400` | `inv_txn_begin` | `(p: userdata) -> userdata` | Opens atomic `ContainerTransaction` (`H_TXN`) on player's containers (`INV=93`, `EQUIP=94`, `BANK=95`). |
| `401` | `inv_txn_commit` | `(txn: userdata) -> boolean` | Validates invariants (no negative counts, overflow, slot bounds), commits atomically, syncs dirty slots. |
| `402` | `inv_txn_abort` | `(txn: userdata)` | Discards all staged mutations; invalidates `H_TXN`. |
| `403` | `inv_has` | `(p: userdata, container: integer, item_id: integer, qty: integer) -> boolean` | Read-only check whether container holds `>= qty` of `item_id`. |
| `404` | `inv_free_slots` | `(p: userdata, container: integer) -> integer` | Returns free slot count (`0..28` for inventory). |
| `405` | `inv_add` | `(txn: userdata, container: integer, item_id: integer, qty: integer) -> boolean` | Stages item addition inside `txn`; returns `false` if full/overflow. |
| `406` | `inv_remove` | `(txn: userdata, container: integer, item_id: integer, qty: integer) -> boolean` | Stages item removal inside `txn`; returns `false` if insufficient. |
| `407` | `inv_equipped` | `(p: userdata, equip_slot: integer) -> (integer, integer)` | Returns `(item_id, qty)` in equipment slot (`-1, 0` if empty). |

##### Module `combat` (`500..599`) — Canonical 2009 Combat Math & Status
| `native_id` | Lua Binding | Signature | Behavior |
| :---: | :--- | :--- | :--- |
| `500` | `combat_roll_hit` | `(attacker: userdata, defender: userdata, style: integer, max_hit: integer, acc_bonus: integer) -> (boolean, integer)` | Evaluates canonical 2009 accuracy vs defence roll; returns `(landed, raw_dmg)`. |
| `501` | `combat_apply_damage` | `(source: userdata, target: userdata, dmg: integer, hit_type: integer, delay_ticks: integer)` | Enqueues hitsplat (`0=MELEE, 1=RANGED, 2=MAGIC, 3=POISON, 4=DISEASE, 5=CANNON`) for `worldCycle + delay_ticks`. |
| `502` | `combat_apply_poison` | `(target: userdata, start_dmg: integer) -> boolean` | Applies poison (respects Antipoison/Superantipoison immunity timers). |
| `503` | `combat_freeze` | `(target: userdata, ticks: integer, immune_ticks: integer) -> boolean` | Applies bind/Ice Barrage freeze if target's freeze-immunity timer is `0`. |
| `504` | `combat_drain_prayer` | `(p: userdata, amount: integer) -> integer` | Drains prayer points clamped at `0`; returns new prayer points. |

##### Module `queue` (`600..699`) — RuneScript-Style Suspendable Queues & Dialogues
Kahlua is a stack-free-to-host bytecode VM without native Lua coroutines (`coroutine.*` is omitted by design to keep GC/stack bounds deterministic). Therefore, **RuneScript-style suspendable dialogues, `p_delay`, and cutscenes** are implemented via **explicit continuation tables** stored in `VM_QUEST`'s active-queue registry keyed by `(player_slot, player_gen)`:

- A script calls `queue_delay(p, ticks, next_step_id)` or `queue_dialogue_npc(p, npc_id, expr, text, next_step_id)` or `queue_dialogue_options(p, title, opts_tbl, next_step_id)` and immediately returns `true`.
- The engine pauses the player's `NORMAL` queue (`Player.activeDialogue`) until either `ticks` elapse or the client sends `RESUME_PAUSEBUTTON` / `RESUME_COUNTDIALOG` / `RESUME_NAMEDIALOG` / `RESUME_OBJDIALOG`.
- On resume, the engine invokes `on_resume(p, state_tbl, resume_val)` in `VM_QUEST`. Movement, combat, or a `STRONG` script cancels the dialogue and deletes `state_tbl`.

| `native_id` | Lua Binding | Signature | Behavior |
| :---: | :--- | :--- | :--- |
| `600` | `queue_delay` | `(p: userdata, ticks: integer, handler_id: integer, step: integer)` | Suspends player's `NORMAL` queue for `ticks`, then invokes `handler_id(p, step, 0)`. |
| `601` | `queue_dialogue_npc` | `(p: userdata, npc_id: integer, expr_anim: integer, lines: table, handler_id: integer, next_step: integer)` | Opens NPC chathead modal (`241–244`); resumes on `RESUME_PAUSEBUTTON`. |
| `602` | `queue_dialogue_player` | `(p: userdata, expr_anim: integer, lines: table, handler_id: integer, next_step: integer)` | Opens Player chathead modal (`64–67`); resumes on `RESUME_PAUSEBUTTON`. |
| `603` | `queue_dialogue_options` | `(p: userdata, title: string, options: table, handler_id: integer, next_step: integer)` | Opens 2–5 option modal (`228/230/232/234`); resumes with `choice_idx (1..5)`. |
| `604` | `queue_dialogue_item` | `(p: userdata, item_id: integer, text: string, handler_id: integer, next_step: integer)` | Opens item-box modal (`519`); resumes on `RESUME_PAUSEBUTTON`. |
| `605` | `queue_close_modal` | `(p: userdata)` | Closes active modal interface and clears `Player.activeDialogue`. |

##### Modules `instance` (`700..749`), `minigame` (`750..799`), and Client `ui` (`800..899`)
| `native_id` | Lua Binding | Signature | Behavior |
| :---: | :--- | :--- | :--- |
| `700` | `instance_create` | `(template_chunk_x: integer, template_chunk_y: integer, width_chunks: integer, height_chunks: integer) -> userdata` | Allocates dynamic region (`H_INSTANCE`) for Fight Cave, Quest Cutscenes, or POH. |
| `701` | `instance_destroy` | `(inst: userdata)` | Evicts actors to safe fallback tile, despawns instanced NPCs/locs, frees dynamic chunks. |
| `702` | `instance_tile` | `(inst: userdata, local_x: integer, local_y: integer, plane: integer) -> integer` | Translates instance-local coords to world `tile_packed`. |
| `750` | `mg_set_team` | `(mg: userdata, p: userdata, team_id: integer)` | Assigns player team (e.g., Soul Wars Red/Blue, Castle Wars Sara/Zam) + cape lock. |
| `751` | `mg_add_score` | `(mg: userdata, team_id: integer, delta: integer) -> integer` | Atomically updates team score and broadcasts HUD overlay varc. |
| `752` | `mg_award_zeal` | `(p: userdata, amount: integer)` | Awards Soul Wars Zeal / Pest Control Commendation / BA Honour points. |
| `753` | `mg_set_timer` | `(mg: userdata, ticks_remaining: integer)` | Updates minigame countdown timer synced to all participants. |
| `800` | `ui_get_varp` | `(varp_id: integer) -> integer` | *(Client VM only)* Read-only query of client-synced `Varp`. |
| `801` | `ui_get_varbit` | `(varbit_id: integer) -> integer` | *(Client VM only)* Read-only query of client-synced `Varbit`. |
| `802` | `ui_get_stat` | `(skill_id: integer) -> (integer, integer, integer)` | *(Client VM only)* Returns `(cur_lvl, base_lvl, xp)`. |
| `803` | `ui_set_text` | `(widget_id: integer, child_id: integer, text: string)` | *(Client VM only)* Mutates widget text in retained UI tree. |
| `804` | `ui_set_color` | `(widget_id: integer, child_id: integer, rgb24: integer)` | *(Client VM only)* Sets 24-bit RGB text/fill color (e.g., Quest Tab Red/Yellow/Green). |
| `805` | `ui_emit_intent` | `(opcode: integer, arg0: integer, arg1: integer)` | *(Client VM only)* Emits typed client->server packet intent (e.g., `IF_BUTTON`). |
| `806` | `ui_set_anchor` | `(widget_id: integer, child_id: integer, anchor_kind: integer, inset_x: integer, inset_y: integer)` | *(Client VM only)* Updates `AnchorRule` attachment and dp insets, marking node dirty. |
| `807` | `ui_set_visible` | `(widget_id: integer, child_id: integer, visible: boolean)` | *(Client VM only)* Toggles `UiNode` `VISIBLE` flag. |
| `808` | `ui_animate` | `(widget_id: integer, child_id: integer, prop_id: integer, target_val: integer, duration_ms: integer)` | *(Client VM only)* Starts bounded client-side HUD tween (alpha/offset/fill). |

---

### 5.4 Lua 5.5 + Kahlua Typing Conventions for Content Authors

All content scripts target **Lua 5.5** with Kahlua's verified compile-time type checker (`src/comp.hydro`):
- **Allowed primitive type atoms:** `nil`, `boolean`, `integer`, `float`, `number`, `string`, `table`, `function`, `userdata`, `any`.
- **Type aliases, unions & optional sugar:** `type Handle = userdata`, `type MaybeInt = integer?`, `type Target = userdata | integer`.
- **Mandatory file header:** `global <const> *` prevents accidental undeclared global writes at compile time (`KAHLUA_ERR_COMP`), while explicit `global` declarations bind module entry points.
- **Pre-sized tables:** Always use Lua 5.5 `table.create(nseq, nrec)` for hot tables to eliminate rehash churn.
- **Read-only `for` variables:** Numeric `for i: integer = 1, n` and first generic-`for` control variable are `<const>`.

#### 5.4.1 Quest + Suspendable Dialogue + Multi-Loc Varp Script

```lua
-- content/quests/priest_in_peril_gate.lua (Domain: VM_QUEST)
global <const> *

type Player = userdata
type HandlerId = integer

local <const> VARBIT_PIP_STAGE: integer = 302   -- Backing Varp morphs Temple Gate Multi-Loc!
local <const> NPC_DREZEL: integer       = 1049
local <const> ITEM_BLESSED_WATER: integer = 2954
local <const> ITEM_BUCKET: integer        = 1925
local <const> INV_BACKPACK: integer       = 93
local <const> EXPR_CALM: integer          = 588
local <const> EXPR_HAPPY: integer         = 589
local <const> H_DREZEL_DLG: HandlerId     = 7101

global function drezel_dialogue_step(p: Player, step: integer, choice: integer): boolean
    local stage: integer = player_get_varbit(p, VARBIT_PIP_STAGE)

    if step == 0 then
        if stage == 3 then
            local lines: table = table.create(2, 0)
            lines[1] = "Have you brought the blessed water to cleanse"
            lines[2] = "the River Salve and unlock the Morytania gate?"
            queue_dialogue_npc(p, NPC_DREZEL, EXPR_CALM, lines, H_DREZEL_DLG, 1)
            return true
        end
        player_msg(p, "Drezel nods in silent gratitude.")
        return true
    elseif step == 1 then
        local opts: table = table.create(2, 0)
        opts[1] = "Yes, here is the blessed water."
        opts[2] = "Not yet, I will return soon."
        queue_dialogue_options(p, "Select an Option", opts, H_DREZEL_DLG, 2)
        return true
    elseif step == 2 and choice == 1 then
        if not inv_has(p, INV_BACKPACK, ITEM_BLESSED_WATER, 1) then
            local lines: table = table.create(1, 0)
            lines[1] = "You do not seem to have the blessed water with you."
            queue_dialogue_npc(p, NPC_DREZEL, EXPR_CALM, lines, H_DREZEL_DLG, 99)
            return true
        end
        -- Atomic item swap + Varbit advance (automatically morphs Temple Gate Multi-Loc!)
        local txn: userdata = inv_txn_begin(p)
        if inv_remove(txn, INV_BACKPACK, ITEM_BLESSED_WATER, 1)
           and inv_add(txn, INV_BACKPACK, ITEM_BUCKET, 1)
           and inv_txn_commit(txn) then
            player_set_varbit(p, VARBIT_PIP_STAGE, 4)
            player_add_xp(p, 5, 14060) -- 1,406.0 Prayer XP
            local lines: table = table.create(2, 0)
            lines[1] = "The Salve is blessed! The barrier to Morytania"
            lines[2] = "now stands open to you, adventurer."
            queue_dialogue_npc(p, NPC_DREZEL, EXPR_HAPPY, lines, H_DREZEL_DLG, 99)
            return true
        end
        inv_txn_abort(txn)
        return false
    end

    queue_close_modal(p)
    return true
end
```

#### 5.4.2 Boss Encounter State Machine (TzTok-Jad Wave 63 Telegraph & Healers)

```lua
-- content/bosses/tztok_jad.lua (Domain: VM_BOSS_AI)
global <const> *

type Npc = userdata
type Player = userdata

local <const> ANIM_JAD_RANGE: integer = 9276
local <const> ANIM_JAD_MAGE: integer  = 9278
local <const> ANIM_JAD_MELEE: integer = 9277
local <const> GFX_JAD_BOULDER: integer = 451
local <const> GFX_JAD_FIRE: integer    = 1627
local <const> NPC_YT_HURKOT: integer   = 2746
local <const> PRAY_PROT_MAGE: integer  = 16
local <const> PRAY_PROT_RANGE: integer = 17
local <const> PRAY_PROT_MELEE: integer = 18

-- Per-encounter state table (allocated once via table.create on Wave 63 spawn)
global function jad_new_state(): table
    local st: table = table.create(0, 6)
    st.cooldown = 0
    st.pending_style = 0      -- 0=none, 1=melee, 2=ranged, 3=magic
    st.impact_tick = 0
    st.healers_spawned = false
    st.was_full_hp = true
    return st
end

global function jad_tick(jad: Npc, inst: userdata, st: table): boolean
    local now: integer = world_cycle()
    local cur_hp: integer, max_hp: integer = npc_hp(jad)
    if cur_hp <= 0 then return false end

    -- Canonical 2009 Respawn Edge Case: healed back to 250 HP re-arms healer spawn
    if cur_hp >= max_hp then
        st.was_full_hp = true
    elseif cur_hp <= 125 and (not st.healers_spawned or st.was_full_hp) then
        st.healers_spawned = true
        st.was_full_hp = false
        for i: integer = 1, 4 do
            local ht: integer = instance_tile(inst, 24 + i * 4, 28, 0)
            npc_spawn(NPC_YT_HURKOT, ht, inst)
        end
    end

    local target: Player? = npc_get_target(jad)
    if target == nil then return true end

    -- Resolve telegraphed attack 3 ticks (1.8 s) after animation start (Jad prayer check!)
    if st.pending_style ~= 0 and now >= st.impact_tick then
        local style: integer = st.pending_style
        st.pending_style = 0
        local blocked: boolean = false
        if style == 2 then
            blocked = player_prayer_active(target, PRAY_PROT_RANGE)
        elseif style == 3 then
            blocked = player_prayer_active(target, PRAY_PROT_MAGE)
        else
            blocked = player_prayer_active(target, PRAY_PROT_MELEE)
        end
        if blocked then
            combat_apply_damage(jad, target, 0, style - 1, 0)
        else
            local max_h: integer = 97
            if style == 3 then max_h = 95 end
            local hit: boolean, dmg: integer = combat_roll_hit(jad, target, style - 1, max_h, 0)
            combat_apply_damage(jad, target, hit and dmg or 0, style - 1, 0)
        end
    end

    -- Initiate next telegraphed attack on 8-tick cadence
    if now >= st.cooldown and st.pending_style == 0 then
        local roll: integer = world_rand_int(2, 3) -- 2=Ranged, 3=Magic (melee if adjacent)
        st.pending_style = roll
        st.impact_tick = now + 3
        st.cooldown = now + 8
        if roll == 2 then
            npc_anim(jad, ANIM_JAD_RANGE)
            world_gfx(player_pos(target), GFX_JAD_BOULDER, 0, 90)
        else
            npc_anim(jad, ANIM_JAD_MAGE)
            world_projectile(npc_pos(jad), target, GFX_JAD_FIRE, 96, 36, 40, 64, 16)
        end
    end
    return true
end
```

#### 5.4.3 Skill Interaction / Crafting Script (Gem Cutting)

```lua
-- content/skills/crafting_gems.lua (Domain: VM_SKILLS)
global <const> *

type Player = userdata

local <const> SKILL_CRAFTING: integer = 12
local <const> INV_BACKPACK: integer   = 93
local <const> ITEM_CHISEL: integer    = 1755

local <const> GEM_UNCUT_SAPPHIRE: integer = 1623
local <const> GEM_CUT_SAPPHIRE: integer   = 1607
local <const> ANIM_CUT_SAPPHIRE: integer  = 888

global function craft_cut_gem(p: Player, uncut_id: integer): boolean
    if uncut_id ~= GEM_UNCUT_SAPPHIRE then return false end
    local cur_lvl: integer, _base: integer = player_stat(p, SKILL_CRAFTING)
    if cur_lvl < 20 then
        player_msg(p, "You need a Crafting level of 20 to cut a sapphire.")
        return false
    end
    if not inv_has(p, INV_BACKPACK, ITEM_CHISEL, 1)
       or not inv_has(p, INV_BACKPACK, GEM_UNCUT_SAPPHIRE, 1) then
        return false
    end

    local txn: userdata = inv_txn_begin(p)
    if inv_remove(txn, INV_BACKPACK, GEM_UNCUT_SAPPHIRE, 1)
       and inv_add(txn, INV_BACKPACK, GEM_CUT_SAPPHIRE, 1)
       and inv_txn_commit(txn) then
        player_anim(p, ANIM_CUT_SAPPHIRE, 0)
        player_add_xp(p, SKILL_CRAFTING, 500) -- 50.0 Crafting XP
        player_msg(p, "You cut the sapphire.")
        return true
    end
    inv_txn_abort(txn)
    return false
end
```

#### 5.4.4 Client HUD Widget Script (Quest Tab Colorizer)

```lua
-- client/ui/quest_tab.lua (Domain: VM_CLIENT_UI)
global <const> *

local <const> WIDGET_QUEST_TAB: integer = 190
local <const> COLOR_NOT_STARTED: integer = 0xFF0000 -- Red
local <const> COLOR_IN_PROGRESS: integer = 0xFFFF00 -- Yellow
local <const> COLOR_COMPLETE: integer    = 0x00FF00 -- Green

global function ui_refresh_quest_entry(child_id: integer, varbit_id: integer, complete_val: integer): boolean
    local stage: integer = ui_get_varbit(varbit_id)
    local rgb: integer = COLOR_NOT_STARTED
    if stage >= complete_val then
        rgb = COLOR_COMPLETE
    elseif stage > 0 then
        rgb = COLOR_IN_PROGRESS
    end
    ui_set_color(WIDGET_QUEST_TAB, child_id, rgb)
    return true
end
```

---

### 5.5 Zero-Downtime Hot-Reload Architecture (Dev & Toolkit Mode)

Content authors and the **RS2009 Authoring Toolkit** iterate on quests, bosses, skills, and HUD widgets against a live server without dropping player connections or corrupting state.

#### 5.5.1 Five-Stage Atomic Swap Pipeline

```
[1. File Watcher]       inotify / kqueue / ReadDirectoryChangesW detects .lua change
         │              (debounced 50 ms on background I/O thread; never blocks tick)
         ▼
[2. Staging Compile]    VM_STAGING runs kahlua_eval(staging_vm, new_src, len, 2_000_000, diag, 4096)
         │              - Enforces Lua 5.5 syntax, `global <const> *`, and Kahlua static types
         │              - Rejects on KAHLUA_ERR_COMP / RT / FUEL / OOM -> streams exact line error to Toolkit
         ▼
[3. Contract & Smoke]   Staging validator verifies:
         │              - All exported handler names match domain manifest
         │              - All referenced native_ids exist in target domain's allowlist
         │              - Optional `-- @smoke` dry-run assertions pass under mock handles
         ▼
[4. Tick-Boundary Swap] At `world_cycle + 1` (between Flush of tick T and Inbound of tick T+1):
         │              - Target domain VM evaluates the verified source into a fresh module table
         │              - Swaps `domain_dispatch[module_id] = new_module_table` atomically
         │              - Calls `jit_free_fn` on superseded KProto JIT buffers after GC sweep
         ▼
[5. State Preservation] Live Player `Varps`, `Varbits`, `Container` items, active sessions,
                        and Boss `st` state tables remain untouched in engine memory!
```

#### 5.5.2 Hot-Reload Safety Invariants
1. **Zero Persistent State Inside Script Globals:** All durable player state lives in engine-owned `Varps`/`Varbits`/Containers; transient boss/minigame state lives in explicitly versioned tables (`st.schema_ver`) migrated on first tick if needed.
2. **Rollback on Failure:** If stage 2 or 3 fails, the live domain VM is never touched; the existing resident `KClosure`/`KProto` handlers in `_ENV.__handlers` continue executing seamlessly on `world_cycle + 1`.
3. **Active Dialogue Continuity:** In-flight `Player.activeDialogue` continuations store `(handler_id, step)` integers rather than closure pointers, so reloading a quest dialogue script updates `__handlers[handler_id]` and takes effect on the very next player click without invalidating the open modal.

---

## Section 6: Networking, Wire Protocol, Security & Asset Streaming (`net/*`)

> **Scope:** Authoritative 600ms-tick networking reactor, Noise_XX cryptographic transport, Argon2id/Ed25519 authentication & multi-world broker handoff, deterministic packed binary wire protocol with bit-packed GPI/GNI entity sync, BLAKE3/LZ4 on-demand asset streaming, server-side anti-cheat invariants, and deterministic `.rrec` replay logging.
> **Zero-C Guarantee:** Built 100% on Sapphire `std/*` assembly modules (`std/os/net.asm`, `std/os/poll.asm`, `std/os/epoll_linux.asm`, `std/os/kqueue_darwin.asm`, `std/ds/spsc.asm`, `std/ds/bytebuf.asm`, `std/enc/bitstream.asm`, `std/crypto/{noise,chacha20_poly1305,argon2,ed25519,blake3,random,rsa,isaac,xtea}.asm`, `std/compress/{lz4,zstd}.asm`, `std/os/{fs,config_dir}.asm`) with Hydro typed glue. Zero libc, zero OpenSSL, zero hidden heap allocations.

---

### 6.1 Platform-Agnostic Async Network Reactor (`net/reactor`)

#### 6.1.1 OS Event-Loop Backend Selection

The reactor separates **client-side** (2 sockets: game + asset stream) from **server-side** (`2,560` concurrent sockets) while keeping identical state-machine and framing code:

| Role / Target | Sapphire Backend | Max FDs / Poller | Timer / Tick Source | Notes |
|---|---|---|---|---|
| **Server (Linux x86-64 / AArch64)** | `std/os/epoll_linux.asm` (`SYS_EPOLL_CREATE1`, `SYS_EPOLL_CTL`, `SYS_EPOLL_PWAIT`) | `2,560+` (unbounded kernel table, `WAIT_BATCH_MAX = 64` per drain loop) | `epoll_linux.timerfd_create` + `timerfd_settime_ns(tfd, 600_000_000, 600_000_000)` + `clock_monotonic_ns()` | `EvResult` is 16B aligned (`events: u32, _pad: u32, data: u64`); `data` carries packed `(gen << 32) | slot_idx`. |
| **Server (macOS `darwin_a64` / `darwin_x64`)** | `std/os/kqueue_darwin.asm` (`darwin_a64`) / `engine/os/darwin_x64_net.asm` (`darwin_x64`) | `2,560+` (`EVFILT_READ` / `EVFILT_WRITE`) | `kqueue_darwin.add_timer_ms(kq, 1, 600, udata)` | `Kevent.udata` carries `(gen << 32) | slot_idx`. |
| **Server (Windows `win64_x64` / `win64_a64`)** | `engine/os/win32_reactor.asm` (IOCP / batched `WSAPoll`, §1.3.4) | `2,560+` (bypasses `poll.asm` `MAX_SLOTS=64` cap) | `CreateWaitableTimerEx` / `GetQueuedCompletionStatusEx` | Exposes identical `Poller` / `PollEvent` 16B contract. |
| **Client (Linux / macOS / Win64)** | `std/os/poll.asm` (`Poller`, `PollEvent` 16B, `open/add/modify/remove/wait/close`) | `MAX_SLOTS = 64` (client uses only 2 FDs: game + asset) | Client frame loop (`timeout_ms = 0` non-blocking poll each frame) | Uniform 4-arg API across `sysv_x64`, `aapcs64`, `darwin_a64`, `win64_x64`, `win64_a64`. |
| **Socket Syscalls (All)** | `std/os/net.asm` (`tcp_listen`, `tcp_accept`, `tcp_connect`, `send_all`, `recv_some`, `shutdown`, `close`, `set_nonblock`) | N/A | N/A | Listening sockets set `SO_REUSEADDR`, accepted sockets set `O_NONBLOCK` + `TCP_NODELAY`. |

#### 6.1.2 Static Connection Slab & Fixed Ring Buffers

All connection memory is allocated **once at boot** into a single page-aligned static arena (`mmap` / `VirtualAlloc`). Zero per-connection `malloc`/`free` at runtime.

- **Slab Capacity:**
  - `GAME_CONN_CAP = 2048` (index `0` reserved/unused so valid `playerIndex` is `1..2047`, matching 11-bit GPI indices).
  - `ASSET_CONN_CAP = 512` (dedicated on-demand JS5-equivalent asset streaming slots).
  - Total slab slots: **`2,560` connections**.
- **Per-Connection Buffer Sizes:**
  - **RX Ring Buffer:** `65,536 bytes` (`64 KiB`, mask `0xFFFF`) — holds incoming TCP stream prior to Noise AEAD decryption and frame reassembly.
  - **TX Ring Buffer:** `262,144 bytes` (`256 KiB`, mask `0x3FFFF`) — absorbs crowded-hub spikes (Grand Exchange GPI + `REBUILD_NORMAL` + bank container sync) without stalling the 600ms tick thread.
- **Total Static Buffer Footprint:**
  - `2,560 × (64 KiB + 256 KiB) = 819.2 MiB` virtual reservation (only resident for active connections via OS demand paging; `2,048` active game players = `640 MiB` RSS).

```hydro
// net/reactor/conn.hydro — Fixed-size connection descriptor (512 bytes, 64B cache-aligned)
const GAME_CONN_CAP:  u32 = 2048
const ASSET_CONN_CAP: u32 = 512
const RX_RING_SIZE:   u32 = 65536    // 64 KiB (power of 2)
const TX_RING_SIZE:   u32 = 262144   // 256 KiB (power of 2)

enum ConnKind: u8
    Game   = 0
    Asset  = 1
    Broker = 2
end

enum ConnState: u8
    Free           = 0
    NoiseHandshake = 1  // Noise_XX 3-message exchange in progress
    AuthPending    = 2  // Waiting for Argon2id / Ed25519 ticket verification
    Active         = 3  // Logged into 600ms world tick
    Draining       = 4  // Final logout/kick packet flushing before close
end

struct RingCursor
    buf:  *u8           // +0  pointer into static RX/TX slab
    head: u32           // +8  read offset (mod cap)
    tail: u32           // +12 write offset (mod cap)
    mask: u32           // +16 cap - 1
    used: u32           // +20 bytes currently buffered
end
const assert(sizeof(RingCursor) == 24)
const assert(alignof(RingCursor) == 8)

struct ConnSlot
    fd:              i64            // +0   OS socket descriptor (-1 if Free)
    gen:             u32            // +8   monotonic generation counter (ABA guard)
    slot_idx:        u16            // +12  0..2559
    player_idx:      u16            // +14  1..2047 (0 if unauthenticated / asset)
    kind:            ConnKind       // +16  ConnKind
    state:           ConnState      // +17  ConnState
    poll_flags:      u8             // +18  POLL_READ | POLL_WRITE
    slow_ticks:      u8             // +19  consecutive ticks TX ring > 75% full
    _pad0:           u32            // +20  Explicit 8-byte alignment pad before last_rx_ms
    last_rx_ms:      u64            // +24  monotonic ms of last valid AEAD frame
    peer_ip_v4:      u32            // +32  network-order IPv4 (for rate-limiting)
    pkts_this_tick:  u16            // +36  per-tick inbound packet counter
    bytes_this_tick: u16            // +38  per-tick inbound decrypted bytes
    rx:              RingCursor     // +40..63   (24 B)
    tx:              RingCursor     // +64..87   (24 B)
    noise_tx:        NoiseCipher    // +88..135  (48 B, std/crypto/noise.asm)
    noise_rx:        NoiseCipher    // +136..183 (48 B, std/crypto/noise.asm)
    handshake_ptr:   *NoiseState    // +184..191 (8 B — pointer into 256-slot handshake pool; nil once split)
    _pad1:           [320]u8        // +192..511 (320 B — pads exact 512B = 8 cache lines)
end
const assert(sizeof(ConnSlot) == 512)
const assert(alignof(ConnSlot) == 8)
```

> **Handshake Pool Optimization:** `NoiseState` (`std/crypto/noise.asm`) is `328 bytes` and only needed during the 3-message `Noise_XX` handshake. Once `noise.split(st, &slot.noise_tx, &slot.noise_rx)` succeeds, the `NoiseState` is scrubbed (zeroed) and returned to a fixed `256`-entry handshake pool, keeping steady-state per-connection crypto state to just `96 bytes` (`NoiseCipher × 2`).

#### 6.1.3 Threading Model & Lock-Free SPSC Bridges (`std/ds/spsc.asm`)

The server uses a **strict thread separation** so network I/O, AEAD crypto, and Argon2id password hashing **never stall the 600ms deterministic game tick**:

```
  [TCP Sockets]
        │
        ▼ (epoll / kqueue / win32_reactor)
┌──────────────────────────────┐     SpscRing (inbound_q)      ┌──────────────────────────────────┐
│  Net Reactor (T1..TN_NET)    │ ────────────────────────────► │  World Tick Thread (T0_SIM,600ms)│
│  - Non-blocking recv/send    │    (192B cache-aligned hdr,   │  - Drains inbound_q (Phase 1b)   │
│  - Noise_XX handshake        │     cap = 16,384 msgs)        │  - Runs deterministic game logic │
│  - ChaCha20-Poly1305 AEAD    │                               │  - Serializes GPI/GNI & Zones    │
│  - Frame length/CRC check    │ ◄──────────────────────────── │  - Pushes outbound blobs (Ph 5a) │
└──────────────────────────────┘     SpscRing (outbound_q)     └──────────────────────────────────┘
        │                                                                      │
        ▼ (SPSC AuthReq / AuthResp)                                            ▼ (SPSC SaveReq)
┌──────────────────────────────┐                               ┌──────────────────────────────────┐
│  Auth & Broker (T_SVC)       │                               │  Persistence Worker (T_WAL)      │
│  - std/crypto/argon2.asm     │                               │  - Atomic WAL/KKV commits        │
│  - std/crypto/ed25519.asm    │                               │  - Multi-world PM/Clan/GE bridge │
└──────────────────────────────┘                               └──────────────────────────────────┘
```

- **SPSC Queue Layout (`std/ds/spsc.asm`):** Each I/O thread owns a dedicated pair of `SpscRing` headers (`192 bytes`, 64-byte cache-line separated `head`, `tail`, and immutable metadata `buf/elem_size/mask/cap`, power-of-two capacity `16,384`).
- **Zero-Copy Message Descriptor (`IoMsg`, `24 bytes`):** Instead of copying variable-length payloads through `spsc.push` (which copies bytewise), the `SpscRing` carries fixed `24-byte` descriptors pointing into a lock-free pre-allocated `SlabPool` of `2 KiB` (inbound) / `8 KiB` (outbound) packet buffers:
  ```hydro
  struct IoMsg
      conn_gen_slot: u64    // +0   (gen << 32) | slot_idx
      buf_ptr:       *u8    // +8   pointer into fixed packet slab
      len:           u32    // +16  decrypted payload length (or encoded batch length)
      opcode:        u16    // +20  parsed wire opcode (inbound) or 0xFFFF (pre-framed batch)
      flags:         u16    // +22  IO_FLAG_DISCONNECT | IO_FLAG_FLUSH | IO_FLAG_URGENT
  end
  const assert(sizeof(IoMsg) == 24)
  const assert(alignof(IoMsg) == 8)
  ```

#### 6.1.4 Backpressure, Slow-Consumer Eviction & Keepalive

| Policy | Threshold | Action |
|---|---|---|
| **TX Backpressure High-Water** | `tx.used > 196,608` (`75%` of `256 KiB`) | Increment `slot.slow_ticks`; coalesce non-critical cosmetic packets (`S2C_TILE_GFX`, `S2C_SPATIAL_SFX`) for that connection. |
| **TX Overflow / Slow Consumer Eviction** | `tx.used + frame_len > TX_RING_SIZE` OR `slow_ticks >= 10` (`6.0s`) | Immediately mark `ConnState::Draining`, push `IO_FLAG_DISCONNECT` to tick thread, close socket. Prevents one stalled TCP peer from exhausting outbound slabs. |
| **RX Frame Flood Protection** | `rx.used >= RX_RING_SIZE` without a valid decrypted frame | Immediate disconnect + IP temporary rate-limit strike. |
| **Idle / Keepalive Timeout** | `now_ms - slot.last_rx_ms > 30_000` (`30s`, 50 ticks) | Disconnect socket; world tick initiates standard 10s combat-logout timer (`combatTimer` rules apply before despawning player). |
| **Handshake Timeout** | `state == NoiseHandshake` for `> 5,000 ms` | Reclaim `NoiseState` slot and close FD (prevents slowloris connection exhaustion). |

---

### 6.2 Transport Security, Authentication & Session Handoff (`net/crypto`)

#### 6.2.1 Primary Modern Transport: `Noise_XX_25519_ChaChaPoly_SHA256`

All client-to-world, client-to-asset, and world-to-broker TCP connections are wrapped in **`Noise_XX_25519_ChaChaPoly_SHA256`** implemented directly by `std/crypto/noise.asm` (dependencies: `x25519.asm`, `chacha20_poly1305.asm`, `sha256.asm`, `random.asm`).

- **Properties:** Mutual authentication, ephemeral forward secrecy (per-connection X25519 keys from `std/crypto/random.fill_bytes`), RFC 8439 ChaCha20-Poly1305 16-byte AEAD authentication tags, strict 64-bit monotonic nonce replay protection, and zero TLS/X.509/OpenSSL attack surface.
- **Prologue Binding:** `NoiseConfig.prologue` is set to the 12-byte ASCII constant `"RS2009_v0578"` (protocol version + revision), cryptographically binding both peers to the exact wire revision during `noise.init(st, cfg)`.
- **3-Message Handshake (`NOISE_PAT_XX = 1`):**
  1. `C -> S` (`-> e`): Client sends 32-byte ephemeral public key `e_pub` (framed with 2-byte LE length prefix).
  2. `S -> C` (`<- e, ee, s, es`): Server responds with ephemeral `e_pub`, encrypted static public key `s_pub` (client verifies `s_pub` against pinned World Server public key), and optional server status payload (`world_id`, `player_count`, `tick_rate_ms`).
  3. `C -> S` (`-> s, se`): Client sends encrypted ephemeral-session static key `s_pub` and the **Login / Session Ticket payload** inside the final handshake message (0-RTT auth piggybacking!).
- **Transport Split & Rekeying:**
  - Both sides call `noise.split(st, &tx_cipher, &rx_cipher)`.
  - Every post-handshake TCP frame uses:
    ```
    [ ct_len: u16 (LE) ] [ ciphertext (pt_len bytes) ] [ poly1305_tag (16 bytes) ]
    ```
    where `ct_len = pt_len + 16` (`ct_len <= 16,384` bytes max per AEAD frame; `ad_len = 0`).
  - Automatic forward-secrecy rekey via `noise.cipher_rekey(&cs)` every `1,048,576` frames (`2^20`) or `1 hour` of session uptime.
- **Fast Reconnect (`Noise_IK_25519_ChaChaPoly_SHA256`, `NOISE_PAT_IK = 2`):** Because the client already knows the pinned server static key `rs_pub`, world-hops and asset-stream connections can use 1-RTT `Noise_IK` (`-> e, es, s, ss` / `<- e, ee, se`) directly via the same `std/crypto/noise.asm` module.

#### 6.2.2 Account Authentication, Password Hashing & Signed Session Tickets

1. **Password Storage & Verification (`std/crypto/argon2.asm`):**
   - Algorithm: **`ARGON2_ID (2)`**, `ARGON2_VERSION = 0x13`.
   - Parameters in `Argon2Params` (80B): `m_cost = 65536` (`64 MiB` caller-owned work buffer per auth worker thread), `t_cost = 3`, `lanes = 1`, `salt_len = 16` (CSPRNG via `random.fill_bytes`), `out_len = 32`.
   - Runs strictly on the dedicated **Auth Worker Pool** (never on I/O or World Tick threads). Constant-time 32-byte tag comparison prevents timing side-channels.
2. **Signed Session Tickets (`std/crypto/ed25519.asm`):**
   - Upon successful login (or world-hop request), the Auth/Broker service signs a `96-byte` packed `SessionTicket` using its Ed25519 private seed (`ed25519.sign`) so World Servers can verify sessions statelessly via `ed25519.verify` (`PUBKEY_SIZE = 32`, `SIG_SIZE = 64`) without re-running Argon2id:
   ```hydro
   struct SessionTicket, packed
       account_id:    u64       // +0   immutable DB account ID
       issued_at_s:   u64       // +8   Unix timestamp (seconds)
       expires_at_s:  u64       // +16  issued_at_s + 60 (short-lived handoff window)
       target_world:  u16       // +24  authorized world ID (0 = any)
       rights:        u8        // +26  0=Player, 1=PMod, 2=JMod
       flags:         u8        // +27  bit0=P2P, bit1=QuickChatOnly, bit2=Muted
       nonce:         [4]u8     // +28  replay nonce (tracked in world's 60s bloom/ring)
       signature:     [64]u8    // +32  Ed25519 signature over bytes [0..32)
   end
   const assert(sizeof(SessionTicket) == 96)
   const assert(alignof(SessionTicket) == 1)
   ```
3. **Optional RS2 Legacy Compatibility Layer (`rsa.asm` + `isaac.asm` + `xtea.asm`):**
   - Retained **solely** for offline cache tooling, 2009 map-archive decryption, and optional legacy RS2 550–578 protocol test harnesses:
     - `std/crypto/xtea.asm` (`decrypt_be`, `DEFAULT_ROUNDS = 32`, `KEY_SIZE = 16`): decrypts legacy `64×64` map landscape archives (`lX_Y`) when importing/verifying 2009 cache data.
     - `std/crypto/rsa.asm` (`modexp`, `ModexpParams` 56B, 512..4096-bit constant-time Montgomery ladder) & `std/crypto/isaac.asm` (`IsaacState` 2064B, `init`, `next_u32`): available behind a compile-time `LEGACY_RS2_LOGIN` flag for tooling interop, **disabled on production Noise_XX game ports**.

#### 6.2.3 Multi-World Broker Protocol (`net/broker`)

All World Servers (`W_1..W_N`) maintain a persistent `Noise_IK` TCP link to the **Central Social & Economy Broker** (also written in Hydro/Sapphire).

| Subsystem | Protocol Flow & Invariants |
|---|---|
| **World-Hop & Single-Session Lock** | 1. Client sends `C2S_WORLD_HOP(target_world)` to `W1`.<br>2. `W1` validates `combatTimer == 0`, flushes character save + awaits durable DB `fdatasync`, and sends `BRK_HANDOFF_PREP(account_id, target_world)` to Broker.<br>3. Broker atomically transfers `account_lock:{account_id}` from `W1` to `W2` (with 15s claim TTL) and returns a signed `SessionTicket(target_world=W2)`.<br>4. `W1` sends `S2C_WORLD_HOP_REDIRECT(ip, port, ticket)` and closes cleanly; client connects to `W2` via 1-RTT `Noise_IK` with `ticket`. Concurrent logins without lock transfer return `ResponseCode.ALREADY_LOGGED_IN (5)`. |
| **Friends / Ignore & Cross-World PMs** | Broker holds an in-memory presence map `account_id -> { world_id, private_filter, display_name }`. On login/logout/filter-change, Broker fans out `S2C_FRIEND_STATUS` only to worlds hosting watchers who satisfy the target's `Private` filter (`On` / `Friends` / `Off`) and are not on the target's Ignore List (`100` cap; Friends cap `200 P2P / 100 F2P`). Cross-world PMs route `W1 -> Broker -> W2` with a monotonic `pm_seq: u64` anti-duplicate ID. |
| **Clan Chat (2009 Friends-List-Backed)** | Broker is authoritative for active `ClanChannelState` (max `100` members/channel, ranks `-1..7` derived from Owner's Friends List, Owner's Ignore List = permanent ban, 1-hour kick-ban table, `whoCanEnter/Talk/Kick/ShareLoot` gates). LootShare toggle relays `200`-tick (`2-min`) activation state; CoinShare triggers an atomic Broker GE system `SELL` listing and returns the exact `floor(floor(geMidPrice * 0.95) / eligibleCount)` coin split to the world server. |
| **Grand Exchange Orderbook Bridge** | Centralized matching engine lives on the Broker (ensuring a single global 2009 economy across all worlds). World server deducts coins/items into local escrow transactionally *before* sending `BRK_GE_SUBMIT(tx_id, offer)`. Broker matches price-time priority within `±5%` guide price band, updates 4-hour buy limits, and pushes `BRK_GE_FILL(tx_id, fill_qty, unit_price)` back to the player's current world (or persists to their offline GE collection box if logged out). |

---

### 6.3 Deterministic Binary Wire Protocol (`net/proto`)

#### 6.3.1 Inner Frame Format (Inside Noise AEAD Payload)

Every decrypted Noise AEAD payload contains one or more packed inner packets (server coalesces an entire tick's packets for a player into a single Noise AEAD frame to minimize encryption & syscall overhead):

```hydro
// Inner packet header (4 bytes, little-endian, packed)
struct WireHeader, packed
    length: u16     // +0  payload byte length AFTER this 4-byte header (0..16364)
    opcode: u16     // +2  C2S_* (0x0001..0x00FF) or S2C_* (0x0100..0x02FF)
end
const assert(sizeof(WireHeader) == 4)
const assert(alignof(WireHeader) == 1)
```

- All multi-byte integers are **little-endian** (native on both x86-64 and AArch64; zero byte-swap overhead).
- Strings are length-prefixed (`u8` or `u16` byte count + UTF-8/ASCII bytes, never unbounded C-strings) with strict server-side character whitelist (`0x20..0x7E`).
- Serialization uses `std/ds/bytebuf.asm` (`ByteBuf`, 32B) for byte-aligned payloads and `std/enc/bitstream.asm` (`BitWriter`/`BitReader`, 40B) for bit-packed GPI/GNI headers.

#### 6.3.2 Client -> Server Intent Opcode Registry (`C2S_*`)

Clients transmit **intent only** — never coordinates of damage, item IDs as truth, or state mutations.

| Opcode | Name | Packed Payload Struct (`struct, packed`) | Size (B) | Validation / Cap |
|---|---|---|---|---|
| `0x0001` | `C2S_KEEPALIVE` | *(empty)* | 0 | Resets 30s idle timer; max 2/tick |
| `0x0002` | `C2S_WALK_REQ` | `dest_x: u16, dest_y: u16, flags: u8` (`bit0=ctrl_run`) | 5 | Target within `±64` tiles; server runs Smart BFS |
| `0x0003` | `C2S_OP_NPC` | `npc_idx: u16, op: u8, flags: u8` (`op` in `1..5`, `6=examine`) | 4 | NPC active & within 15-tile viewport |
| `0x0004` | `C2S_OP_LOC` | `loc_id: u16, tile_x: u16, tile_y: u16, op: u8, flags: u8` | 8 | Loc exists at `(x,y,plane)` in zone clip map |
| `0x0005` | `C2S_OP_OBJ` | `item_id: u16, tile_x: u16, tile_y: u16, op: u8, flags: u8` | 8 | GroundItem active & visible to player |
| `0x0006` | `C2S_OP_PLAYER` | `player_idx: u16, op: u8, flags: u8` (`1..8`: Attack/Follow/Trade/Assist) | 4 | Target online & within 15-tile viewport |
| `0x0007` | `C2S_ITEM_ON_ITEM` | `src_if: u32, src_slot: u16, src_item: u16, dst_if: u32, dst_slot: u16, dst_item: u16` | 16 | Both interfaces open; server verifies slot contents |
| `0x0008` | `C2S_ITEM_ON_LOC` | `src_if: u32, src_slot: u16, src_item: u16, loc_id: u16, tile_x: u16, tile_y: u16` | 14 | Slot valid + loc exists at `(x,y,plane)` |
| `0x0009` | `C2S_ITEM_ON_NPC` | `src_if: u32, src_slot: u16, src_item: u16, npc_idx: u16` | 10 | Slot valid + NPC active in viewport |
| `0x000A` | `C2S_SPELL_ON_TARGET` | `spell_if: u32, target_kind: u8, target_idx: u16, tile_x: u16, tile_y: u16` | 11 | Spellbook matches, runes/level valid, LOS check |
| `0x000B` | `C2S_IF_BUTTON` | `if_hash: u32, slot: u16, item_id: u16, op: u8` | 9 | Covers Equip/Unequip, Bank/Shop/Trade/GE buttons, Prayers/Curses, Quick-Prayers, Attack Style, Spec Toggle |
| `0x000C` | `C2S_DIALOGUE_CONT` | `if_hash: u32, option_idx: u16` | 6 | Matches server's active modal dialogue state |
| `0x000D` | `C2S_INPUT_VALUE` | `input_kind: u8` (`0=int, 1=str, 2=item_search`), `val_i32: i32`, `str_len: u8`, `str: u8[str_len]` | 6+N | Max `str_len = 80`; active prompt required |
| `0x000E` | `C2S_GE_ACTION` | `action: u8` (`0=buy, 1=sell, 2=abort, 3=collect`), `slot: u8`, `item_id: u16`, `qty: u32`, `price: u32` | 12 | GE interface open; `qty > 0`, `price` in `±5%` band |
| `0x000F` | `C2S_CHAT_PUBLIC` | `color: u8, effect: u8, len: u8, text: u8[len]` | 3+N | `len <= 80`; not muted; rate-limited (1/tick) |
| `0x0010` | `C2S_CHAT_PM` | `target_len: u8, target: u8[12], msg_len: u8, text: u8[msg_len]` | 14+N | `msg_len <= 80`; routed via Broker |
| `0x0011` | `C2S_CHAT_CLAN` | `action: u8` (`0=join, 1=leave, 2=msg, 3=kick, 4=lootshare`), `len: u8, data: u8[len]` | 2+N | Verified against Broker `ClanChannelState` |
| `0x0012` | `C2S_QUICK_CHAT` | `channel: u8` (`0=pub, 1=pm, 2=clan`), `phrase_id: u16, target_len: u8, target: u8[12]` | 16 | Server substitutes authoritative dynamic vars |
| `0x0013` | `C2S_SOCIAL_MOD` | `op: u8` (`0=add_f, 1=del_f, 2=add_i, 3=del_i, 4=rank, 5=filters`), `val: u8`, `name: u8[12]` | 14 | Enforces 200/100 Friend & 100 Ignore caps |
| `0x0014` | `C2S_CLIENT_SETTINGS` | `display_mode: u8` (`0=fixed, 1=resizable, 2=full`), `width: u16, height: u16, flags: u8` | 6 | Updates server interface root (`548` vs `746`) |
| `0x0015` | `C2S_REPORT_ABUSE` | `target: u8[12], rule_id: u8, mute_req: u8` | 14 | 60s cooldown; snapshots 60s chat ring buffer |
| `0x0016` | `C2S_WORLD_HOP` | `target_world: u16` | 2 | Requires `combatTimer == 0` |

#### 6.3.3 Server -> Client State Opcode Registry (`S2C_*`)

| Opcode | Name | Payload Layout | Notes |
|---|---|---|---|
| `0x0100` | `S2C_GPI_SYNC` | Bit-packed header (`std/enc/bitstream.asm`) + byte-aligned update blocks | Max `255` local players, `15`-tile Chebyshev radius (§6.3.4) |
| `0x0101` | `S2C_GNI_SYNC` | Bit-packed header (`std/enc/bitstream.asm`) + byte-aligned update blocks | Max `255` local NPCs, `15`-tile Chebyshev radius (§6.3.5) |
| `0x0102` | `S2C_ZONE_BATCH` | `base_chunk_x: u8, base_chunk_y: u8, plane: u8, count: u8, ops[count]` | Batched `8×8` zone deltas (§6.3.6) |
| `0x0103` | `S2C_REBUILD_NORMAL` | `chunk_x: u16, chunk_y: u16, plane: u8, force: u8, region_cnt: u8, regions[region_cnt]` | `104×104` scene (`13×13` chunks); triggers at `localX/Y < 16 \|\| >= 88` |
| `0x0104` | `S2C_REBUILD_REGION` | `chunk_x: u16, chunk_y: u16, plane: u8, palette_bits: u8[...]` | Bit-packed `13×13×4` dynamic instance chunk palette (POH, Fight Caves, Pest Control) |
| `0x0105` | `S2C_VARP_SMALL` | `varp_id: u16, val: i8` | 3 bytes; fast state toggle |
| `0x0106` | `S2C_VARP_LARGE` | `varp_id: u16, val: i32` | 6 bytes; full 32-bit varp |
| `0x0107` | `S2C_VARBIT_DELTA` | `count: u8, { varbit_id: u16, val: u32 }[count]` | Batched varbit updates per tick |
| `0x0108` | `S2C_SKILL_UPDATE` | `skill_id: u8, level: u8, xp: u32` | 6 bytes; `skill_id` in `0..23` (24 skills) |
| `0x0109` | `S2C_CONTAINER_FULL` | `container_id: u16, count: u16, { item_id: u16, qty: u32 }[count]` | Inventory (`93`), Equipment (`94`), Bank (`95`), Trade (`90`) |
| `0x010A` | `S2C_CONTAINER_DELTA` | `container_id: u16, count: u8, { slot: u16, item_id: u16, qty: u32 }[count]` | Delta-only slot mutations |
| `0x010B` | `S2C_ORBS_UPDATE` | `hp: u8, pray: u8, run_energy: u8, summ_pts: u8, spec_pct: u8, flags: u8, weight_kg: i16` | 8 bytes; drives all 4 minimap data orbs + weight |
| `0x010C` | `S2C_GE_OFFER_UPDATE` | `slot: u8, state: u8, item_id: u16, price: u32, total_qty: u32, filled_qty: u32, spent_gp: u32` | 20 bytes; real-time GE offer progress |
| `0x010D` | `S2C_CHAT_MSG` | `msg_type: u8, flags: u8, sender_len: u8, sender[...], text_len: u16, text[...]` | Game/Public/PM/Clan/Trade/Assist/QuickChat |
| `0x010E` | `S2C_MUSIC_TRACK` | `track_id: u16, flags: u8` (`bit0=jingle, bit1=newly_unlocked`) | Region track cross-fade + Air Guitar unlock trigger |
| `0x010F` | `S2C_INTERFACE_OPEN` | `parent_if: u16, child_slot: u16, child_if: u16, walkable: u8` | Opens root (`378` Welcome, `548`/`746`), modal, or tab UI |
| `0x0110` | `S2C_INTERFACE_CLOSE` | `parent_if: u16, child_slot: u16` | Closes modal/overlay interface |
| `0x0111` | `S2C_FRIEND_STATUS` | `name: u8[12], world_id: u16, clan_rank: i8, flags: u8` | Online/offline presence + world number |
| `0x0112` | `S2C_CLAN_STATE` | `owner: u8[12], channel: u8[12], kick_rank: i8, lootshare: u8, count: u8, members[...]` | Full or delta Clan Chat member list |
| `0x0113` | `S2C_WORLD_HOP_REDIRECT` | `ip_v4: u32, port: u16, ticket: SessionTicket (96B)` | 102 bytes; atomic world handoff |

#### 6.3.4 Bit-Packed GPI (`S2C_GPI_SYNC`) Wire Layout

Serialized with `std/enc/bitstream.asm` (`BitWriter`, MSB-first via `write_msb` + `flush_msb`) followed by byte-aligned update mask blocks via `ByteBuf`.

**Phase A — Bit-Packed Movement & Membership Stream (`write_msb`):**

| Section | Bit Pattern (MSB-first) | Semantics |
|---|---|---|
| **1. Local Player (Self)** | `0` (1 bit) | No movement, no update mask |
| | `1` + `00` (3 bits) | Standing still, update mask required (flagged for Phase B) |
| | `1` + `01` + `dir:3` + `mask:1` (7 bits) | Walk 1 tile (`dir` `0..7`: NW, N, NE, W, E, SW, S, SE) |
| | `1` + `10` + `dir1:3` + `dir2:3` + `mask:1` (10 bits) | Run 2 tiles (`dir1`, `dir2`) |
| | `1` + `11` + `local_x:7` + `local_y:7` + `plane:2` + `discard_queue:1` + `mask:1` (21 bits) | Teleport / plane transition inside `104×104` scene |
| **2. Existing Local Players** | `local_count:8` (8 bits, `0..255`) | Number of currently tracked local players |
| *(for each tracked player)* | `0` (1 bit) | No movement, no update mask |
| | `1` + `00` (3 bits) | Standing still, update mask required |
| | `1` + `01` + `dir:3` + `mask:1` (7 bits) | Walk 1 tile |
| | `1` + `10` + `dir1:3` + `dir2:3` + `mask:1` (10 bits) | Run 2 tiles |
| | `1` + `11` (3 bits) | **Remove** from `localPlayers[]` (disconnected, hidden, teleported, or Chebyshev dist `> 15`) |
| **3. External Player Additions** | *(repeated up to `min(255 - local_count, 32)` per tick)* | Per-tick add cap `32` prevents Grand Exchange buffer spikes |
| | `player_idx:11` (`1..2047`) + `dx:5` (`-15..+15`) + `dy:5` (`-15..+15`) + `face_dir:3` + `mask:1` (25 bits) | Add player at `(self.x + dx, self.y + dy)`; `mask` is forced `1` with `APPEARANCE` bit set if client lacks current appearance hash |
| **Sentinel** | `0x7FF` (11 bits: `2047`) | Terminates addition loop; call `bitstream.flush_msb(&bw)` to byte-align |

**Phase B — Byte-Aligned Player Update Mask Blocks (Deterministic Order):**

For every player queued in Phase A with `mask == 1`, emit a 1-byte mask (or 2-byte LE mask if bit `0x80` extended flag is set), then active fields in exact bit order:

| Bit | Mask Name | Packed Payload | Bytes |
|---|---|---|---|
| `0x0001` | `ANIMATION` | `anim_id: u16, delay: u8` (`0xFFFF` = reset) | 3 |
| `0x0002` | `GRAPHICS` | `gfx_id: u16, height: u16, delay: u16, rotation: u8` | 7 |
| `0x0004` | `HIT_1` | `damage: u16, splat_type: u8, hp_ratio: u8` (`0..255` bar fill) | 4 |
| `0x0008` | `HIT_2` | `damage: u16, splat_type: u8` | 3 |
| `0x0010` | `FACE_ENTITY` | `target_idx: u16` (`0..32767` NPC, `32768+idx` Player, `65535` clear) | 2 |
| `0x0020` | `FACE_TILE` | `tile_x: u16, tile_y: u16` | 4 |
| `0x0040` | `CHAT` | `color: u8, effect: u8, rights: u8, len: u8, text: u8[len]` | 4+N |
| `0x0080` | *(EXTENDED)* | High byte follows (`0x0100..0x8000`) | — |
| `0x0100` | `FORCED_CHAT` | `len: u8, text: u8[len]` | 1+N |
| `0x0200` | `APPEARANCE` | `hash: u32, block_len: u8, gender/icons/equip[12]/colors[5]/bas/name/combat_lvl` | ~48–68 |
| `0x0400` | `FORCE_MOVEMENT` | `sx: u8, sy: u8, ex: u8, ey: u8, start_cyc: u16, end_cyc: u16, dir: u8` | 9 |
| `0x0800` | `MOVEMENT_TYPE` | `move_mode: u8` (`0=crawl, 1=walk, 2=run, 3=tele`) | 1 |

#### 6.3.5 Bit-Packed GNI (`S2C_GNI_SYNC`) Wire Layout

Identical two-phase `BitWriter` + `ByteBuf` architecture, tuned for NPCs (`15`-tile radius, `255` local NPC cap, `32`/tick addition cap):

- **Existing Local NPCs:** `local_npc_count:8`, then per NPC: `0` (no change), `1+00` (mask only), `1+01+dir:3+mask:1` (walk), `1+10+dir1:3+dir2:3+mask:1` (run), `1+11` (remove).
- **External NPC Additions:** `npc_idx:15` (`0..32766`) + `npc_type_id:14` + `dx:5` + `dy:5` + `face_dir:3` + `mask:1` (43 bits); sentinel `0x7FFF` (`32767`), then `flush_msb`.
- **NPC Update Masks (1-byte bitmask):** `0x01 ANIMATION` (3B), `0x02 GRAPHICS` (7B), `0x04 HIT_1` (4B), `0x08 HIT_2` (3B), `0x10 FACE_ENTITY` (2B), `0x20 FACE_TILE` (4B), `0x40 FORCED_CHAT` (1+NB), `0x80 TRANSFORM_ID` (`new_npc_id: u16`, 2B).

#### 6.3.6 Batched `8×8` Zone Delta Packet (`S2C_ZONE_BATCH`)

Instead of sending individual packets for every dropped item, opened door, or fired arrow, the server groups all spatial deltas per `8×8` chunk (`zone_x = x >> 3`, `zone_y = y >> 3`, `plane`) and emits one `S2C_ZONE_BATCH` per dirty visible zone:

```hydro
// Each op packs local chunk offset into 1 byte: loc_off = ((x & 7) << 4) | (y & 7)
enum ZoneOpKind: u8
    ObjAdd     = 0  // loc_off: u8, item_id: u16, qty: u32                     (8B)
    ObjRemove  = 1  // loc_off: u8, item_id: u16                                (4B)
    ObjCount   = 2  // loc_off: u8, item_id: u16, old_qty: u32, new_qty: u32    (12B)
    LocSpawn   = 3  // loc_off: u8, loc_id: u16, type_rot: u8                   (5B)
    LocDespawn = 4  // loc_off: u8, type_rot: u8                                (3B)
    LocAnim    = 5  // loc_off: u8, type_rot: u8, anim_id: u16                  (5B)
    Projectile = 6  // loc_off: u8, dx: i8, dy: i8, target_idx: i16, gfx: u16,
                    // start_h: u8, end_h: u8, delay: u16, speed: u16, slope: u8 (15B)
    TileGfx    = 7  // loc_off: u8, gfx_id: u16, height: u8, delay: u16         (7B)
    SpatialSfx = 8  // loc_off: u8, sfx_id: u16, radius_loops: u8, delay: u8    (6B)
end
```

#### 6.3.7 Bandwidth Budget (Per Player / 600ms Tick & World Aggregate)

| Scenario | Inbound (`C2S`) | Outbound (`S2C`) | Bitrate / Player | 2,000-Player World Aggregate |
|---|---|---|---|---|
| **Idle / Solo Skilling** | `4–12 B/tick` | `48–180 B/tick` (GPI self + 2–5 NPCs + 1–2 Zone ops + 20B AEAD/hdr) | `~1.8 Kbps` | `3.6 Mbps` |
| **Active Combat / Bossing (8–15 entities)** | `12–24 B/tick` | `320–680 B/tick` (GPI/GNI hits/anims + projectiles + orbs + skills) | `~6.8 Kbps` | `13.6 Mbps` |
| **Crowded Hub (Grand Exchange, 255 local)** | `12–32 B/tick` | `1,600–3,800 B/tick` (255 players moving/chatting, capped at 32 adds/tick; hard cap `<= 5,000 B` for GPI) | `~36.0 Kbps` | `72.0 Mbps` |
| **Scene Rebuild Burst (`REBUILD_NORMAL`)** | `5 B` | `+120 B` (`REBUILD_NORMAL`) + `400–1,200 B` (initial zone locs/items) | One-off burst | Absorbed effortlessly by `256 KiB` TX ring |

---

### 6.4 On-Demand Asset Streaming Protocol (`net/assets` — JS5-Equivalent)

Assets (models, `64×64` map terrain/loc blocks, textures, animations, sound/music banks, interface layouts) are served over a dedicated **`Noise_IK`** TCP connection (port `43595`, `512`-slot reactor slab) using content-addressed chunks:

1. **Content-Addressed Manifest (`BLAKE3`):**
   - At boot, the client downloads `manifest.b3` (signed with the studio's Ed25519 public key via `std/crypto/ed25519.verify`).
   - Each asset archive `(group_id: u8, archive_id: u32)` maps to a `32-byte` `BLAKE3` digest (`std/crypto/blake3.asm`, `Blake3Ctx` 1872B) + compressed/uncompressed byte lengths + codec tag (`0=Raw, 1=LZ4, 2=Zstd`).
   - **LZ4** (`std/compress/lz4.asm`, `LZ4_SCRATCH_BYTES = 4096`) is used for hot runtime chunks (map regions, models, textures) for `>1.5 GB/s` zero-stutter decompression on the client. **Zstd** (`std/compress/zstd.asm`, `ZSTD_DECOMPRESS_SCRATCH_SZ = 147456`) is used for cold bulk archives (music banks, dialogue tables) to cut initial download size by ~35%.
2. **Dual-Priority Request Queue:**
   ```hydro
   struct AssetReq, packed
       priority:   u8   // +0  0 = Urgent (active 104x104 scene, visible models/UI), 1 = Prefetch (adjacent regions, music)
       group_id:   u8   // +1  0=Maps, 1=Models, 2=Textures, 3=Anims, 4=Interfaces, 5=Audio, 6=Configs
       archive_id: u32  // +2  archive index within group
   end
   const assert(sizeof(AssetReq) == 6)
   const assert(alignof(AssetReq) == 1)
   ```
   - **Wire `group_id` ↔ `.rpak` `RPAK_TYPE_*` (§7.3.1) Mapping:**
     - `0 (Maps)` → `REGION_CLIP (7)`, `REGION_TERRAIN (8)`, `REGION_LOCS (9)`
     - `1 (Models)` → `GPU_MESH (12)`, `KMAT_LIB (13)`
     - `2 (Textures)` → `TEX_ATLAS (14)`
     - `3 (Anims)` → `ANIM_DEFS (17)`
     - `4 (Interfaces)` → `FONT_ATLAS (16)`, `INTERFACE_DEFS (18)`
     - `5 (Audio)` → `AUDIO (15)`
     - `6 (Configs)` → `STRING_TABLE (1)`, `SYMBOL_MAP (2)`, `ITEM_DEFS (3)`, `NPC_DEFS (4)`, `LOC_DEFS (5)`, `DROP_TABLES (6)`, `QUEST_DEFS (10)`, `KAHLUA_SRC (11)`
   - Server maintains two fixed ring queues per asset connection (`urgent_q[64]`, `prefetch_q[128]`), always draining `urgent_q` completely before transmitting a single `512-byte` block from `prefetch_q`.
   - Large archives are interleaved in `512-byte` response blocks (`AssetChunkHdr`: `group_id: u8, archive_id: u32, offset: u32, chunk_len: u16, flags: u8`) so an urgent map chunk preempts an in-flight music track within `< 1ms`.
3. **Local Client Content-Addressed Disk Cache (`std/os/fs.asm` + `std/os/config_dir.asm`):**
   - Cache directory resolved portably via `config_dir.ensure("rs2009", envp, path_buf, cap)`:
     - Linux: `$XDG_CONFIG_HOME/rs2009/cache/` (fallback `$HOME/.config/rs2009/cache/`)
     - macOS: `$HOME/Library/Application Support/rs2009/cache/`
     - Windows: `%APPDATA%\rs2009\cache\`
   - Stored as a flat append-only packfile `blobs.dat` + memory-mapped hash index `blobs.idx` keyed by `BLAKE3[0..16]`, written with `fs.pwrite` + `fs.fdatasync`.
   - On startup, the client checks `blobs.idx` against the signed `manifest.b3`: returning players hit `100%` cache and reach the Welcome Screen (`378`) with **zero asset downloads**; patches download only changed archives.

---

### 6.5 Anti-Cheat, Rate-Limiting & Deterministic Replay Logs

#### 6.5.1 Strict Server-Side Validation & Rate-Limiting

Every `C2S_*` packet executes through a mandatory validation gate in the World Tick thread before invoking gameplay scripts:

1. **Per-Tick & Per-IP Rate Limits:**
   - Max `16` decoded packets/tick (`26.6/sec`) and `2,048` decrypted bytes/tick per connection; excess packets are dropped and increment a strike counter (`>= 5` strikes in 60s = kick + 5-min IP cooldown).
   - Max `1` `C2S_CHAT_PUBLIC` / `C2S_CHAT_PM` / `C2S_CHAT_CLAN` per tick; max `4` `C2S_WALK_REQ` per tick (last-wins coalescing).
   - Login/Handshake token bucket per IPv4 (`5` handshakes/10s burst) enforced at the I/O reactor before allocating a `NoiseState` or queuing an Argon2id job.
2. **State Machine & Interface Legality:**
   - Reject all world interaction packets (`C2S_OP_*`, `C2S_WALK_REQ`) while `player.lock_ticks > 0` (teleport, agility `ForceMovement`, death animation, cutscene).
   - For `C2S_IF_BUTTON` / `C2S_ITEM_ON_*` / `C2S_GE_ACTION`: assert `InterfaceManager.is_open(player, if_hash >> 16)` and verify `slot < container.cap` and `container[slot].id == packet.item_id && container[slot].qty > 0`.
3. **Spatial, Distance & Dual-LOS Checks:**
   - Interaction reach validated against authoritative `(player.x, player.y, plane)` and target's `size × size` footprint (accounting for wall-reach exceptions like bank booths/stalls).
   - Projectile/Magic attacks run server-side Bresenham raycast against `ClipFlags.PROJECTILE` (passes low fences/water, blocked by walls/pillars); melee runs `ClipFlags.MOVEMENT` adjacency check.
4. **Integer Overflow & Conservation Invariants:**
   - All stack quantities, GE prices, and trade values are checked with 64-bit intermediate arithmetic against `INT32_MAX (2,147,483,647)` inside `ContainerTransaction` before committing.

#### 6.5.2 Binary `.rrec` Deterministic Replay Format (Regression & Defogger Debugging)

To guarantee **zero-flake regression testing** (e.g., reproducing exact 600ms PID combat tiebreaks, GPI 255-entity cap edge cases, or trade anti-dupe invariants) and time-travel debugging in **Defogger**, the World Server supports a low-overhead binary `.rrec` flight recorder:

```hydro
// .rrec file header (64 bytes, packed, with 8-byte aligned u64 fields)
struct RrecHeader, packed
    magic:          [4]u8   // +0   "RREC"
    version:        u16     // +4   1
    proto_rev:      u16     // +6   578
    world_id:       u16     // +8
    flags:          u16     // +10  bit0=lz4_body, bit1=state_hashes_included
    _reserved:      u32     // +12  0 (aligns start_tick & rng_seed to 8-byte boundaries!)
    start_tick:     u64     // +16  initial monotonic 600ms tick
    rng_seed:       [4]u64  // +24..55 256-bit initial world PRNG seed (exact combat/drop determinism)
    manifest_b3:    [8]u8   // +56..63 first 8 bytes of BLAKE3 root of game definitions/cache
end
const assert(sizeof(RrecHeader) == 64)
const assert(offsetof(RrecHeader, start_tick) == 16)

// Per-tick record (20 bytes, written at end of Phase 1b before Phase 2 NPC/Player execution)
struct RrecTickHdr, packed
    tick:           u64     // +0   monotonic tick number
    event_count:    u32     // +8   number of RrecEvent entries this tick
    state_hash_lo:  u64     // +12  optional BLAKE3[0..8] of post-tick world state (0 if disabled)
end
const assert(sizeof(RrecTickHdr) == 20)

struct RrecEvent, packed
    player_idx:     u16     // +0   0 = world/broker event (login/logout/GE fill), 1..2047 = C2S intent
    opcode:         u16     // +2   C2S_* opcode or BRK_* synthetic opcode
    payload_len:    u16     // +4   followed immediately by payload[payload_len] bytes
end
const assert(sizeof(RrecEvent) == 6)
```

- **Zero-Flake Replay Harness:** A headless `rs2009-replay` binary initializes the World Tick engine with `RrecHeader.rng_seed`, feeds `RrecEvent`s directly into the tick thread's `inbound_q` (bypassing TCP/Noise entirely), and runs at **>50,000 ticks/sec** (simulating 8+ hours of live gameplay in <1 second).
- **Determinism Assertion:** If `flags & 2` is set, the replay engine computes the post-tick `BLAKE3` hash of entity positions, HP, containers, and RNG state and compares it against `RrecTickHdr.state_hash_lo`. Any single-bit divergence halts immediately at the exact offending tick and opcode, emitting a Defogger-compatible trace snapshot.

---

## Section 7: Asset Pipeline, `.rpak` Compiler & Authoring Toolkit (`rs2009-toolkit`)

> **Scope:** End-to-end content authoring formats (`content/`), zero-copy binary pack format (`.rpak`), deterministic asset compiler, static content linker, live hot-reload orchestrator, and native visual Studio built on the same **Sapphire assembly + Hydro + Kahlua (Lua 5.5)** stack across Linux, macOS, and Windows.
> **Design Invariant:** Authors edit **only** human-readable, Git-diffable files (`TOML`, `Lua 5.5`, `.gltf`/`.glb`, `.kmat`, `.png`/`.qoi`, `.ogg`/`.wav`) using **symbolic string IDs** (e.g., `"item:abyssal_whip"`, `"quest:temple_at_senntisten"`). Authors **never** hand-edit raw numeric IDs, binary caches, or collision bitmasks; `rs2009-toolkit` compiles, links, validates, and bakes everything into a memory-mappable `.rpak` archive.

---

### 7.1 Verified Sapphire Stdlib Foundation

Every subsystem in the asset pipeline and `rs2009-toolkit` binds directly to verified freestanding Sapphire stdlib modules (zero libc, zero hidden mutable globals, 0 bytes emitted on `import`):

| Sapphire Module | Verified Structs / Constants | Key Contracts Used by Pipeline & Runtime | Arch / Platform Notes |
|---|---|---|---|
| `std/toml.asm` | `TomlParser` (32B), `TomlEvent` (56B); `TOML_EOF=0`, `TOML_TABLE=1`, `TOML_KV_STR=2`, `TOML_KV_INT=3`, `TOML_KV_BOOL=4`, `TOML_ERR=-1` | `init`, `next`, `unescape` (`\"`, `\\`, `\n`, `\r`, `\t`) | Dual-arch (`aarch64`, `x86-64`). Fast-path pull parser; extended by `toml_ext.hydro` for TOML v1.0 arrays `[...]`, `[[array_of_tables]]`, inline tables `{...}`, and floats (`std/parse.asm`). |
| `std/json.asm` | `JsonToken` (24B), `JsonDoc` (32B), `JsonWriter` (32B); `JSON_MAX_DEPTH=64` | `validate`, `parse`, `object_begin/key/step`, `array_begin/step`, `read_u32`, `read_i64`, `unescape_span` | Layer 0 structs dual-arch; Layer 1 AArch64 (`if_arch aarch64`). On `x86-64`, `rs2009-toolkit` compiles portable Hydro mirror using identical `JsonToken`/`JsonDoc` layouts. |
| `std/gfx/material.asm` | `KmatHeader` (16B, `magic="KMAT"`, `ver=1`), `MaterialPbr` (64B = `4×vec4` std140/UBO aligned); `MAT_FLAG_*`, `MAT_TEX_NONE=0xffffffff` | `init_default`, `init_gltf_default`, `validate` (NaN/Inf & range check), `pack_kmat`, `parse_kmat`, `parse_text`, `shade_lit` | Layer 0 dual-arch; Layer 1 AArch64 (`requires=asimd`) + Hydro x86-64 fallback with bit-exact 64B `MaterialPbr` layout. |
| `std/gfx/gltf.asm` | `GltfAsset` (8,368B caller-owned, zero heap), `GltfVertex` (48B), `AdrenoVertex` (32B), `GltfNode` (128B), `GltfPrimitive` (32B); `GLB_MAGIC=0x46546c67` | `parse_glb`, `parse_json`, `validate`, `node_local_matrix`, `node_world_matrix`, `extract_primitive`, `bake_adreno_vertices` | Layer 0 dual-arch; Layer 1 AArch64 (`requires=asimd`) + Hydro x86-64 fallback. Caps: 32 views, 64 accessors, 16 materials, 16 meshes, 32 prims, 32 nodes per asset. |
| `std/gfx/qoi.asm` | `QoiInfo` (12B), `MAGIC_BE=0x716f6966` (`"qoif"`), `MAX_DIM=16384` | `max_encoded_size`, `encode_rgba8`, `decode_header`, `decode_rgba8` | Dual-arch, zero heap, pin-safe (`abi.s5`). Used for textures, icons, and lossless terrain maps. |
| `std/gfx/png.asm` | `PngInfo` (12B), `PngScratch` (16B, caller-owned), `PNG_MAX_DIM=4096` | `decode`, `encode` (RFC 2083, depends only on `std/compress/deflate.asm`) | Dual-arch, zero heap. Source authoring ingestion for `.png` textures & UI sprites. |
| `std/compress/lz4.asm` | `LZ4_SCRATCH_BYTES=4096` (1024×`u32` hash table) | `compress_bound`, `compress`, `decompress` | Dual-arch. Default hot-path compression for `.rpak` chunks (`< 1 ms` decode). |
| `std/compress/zstd.asm` | `ZSTD_MAGIC=0xFD2FB528`, `ZSTD_DECOMPRESS_SCRATCH_SZ=147456` (144 KiB), `ZSTD_COMPRESS_SCRATCH_SZ=163840` (160 KiB) | `compress_bound`, `content_size`, `compress`, `decompress` (full RFC 8878 + XXH64 checksum) | Dual-arch. Used for `--compress zstd` release builds & `.rpatch` delta archives. |
| `std/hash/crc32c.asm` | Castagnoli polynomial `0x82F63B78` | `update(crc, src, len)`, `hash(src, len)` | Dual-arch. Per-chunk `.rpak` integrity verification. |
| `std/crypto/blake3.asm` | `Blake3Ctx` (1,872B), `DIGEST_SIZE=32`, `CHUNK_SIZE=1024` | `init`, `update`, `finish`, `hash` (full Merkle tree + XOF) | Dual-arch. Content-addressed incremental build cache, `.rpak` root hash, and delta patch proofs. |
| `std/ds/interner.asm` | `StringInterner` (56B), `InternEntry` (24B: `hash:u64`, `offset:u64`, `len:u64`) | `init`, `lookup`, `put`, `get`, `count`, `bytes_used` | Dual-arch. Arena-packed NUL-terminated strings; serialized directly into `.rpak` for 0-copy Kahlua `kahlua_new_ext_str`. |
| `std/os/fs.asm` & `std/os/vm.asm` | `DirWalker` (48B), `DirWalkEntry` (24B), `PROT_READ=1`, `PROT_WRITE=2` | `mmap_file_ro` (Linux/Darwin), `dir_walk_*` (Linux/Darwin), `find_first/next/close` (Win64), `pread`/`pwrite`/`rename`, `vm.alloc_rw`/`free`/`protect` | Cross-OS (`sysv_x64`, `aapcs64`, `darwin_a64`, `win64_x64`, `win64_a64`). Thin `pak_mmap_ro` shim maps Win64 via `CreateFileMappingA`/`MapViewOfFile` (with `vm.alloc_rw`+`fs.read`+`vm.protect(PROT_READ)` fallback). |
| `std/os/config_dir.asm` | — | `resolve(app_name, envp, dst, cap)`, `ensure(...)` | Resolves `$XDG_CONFIG_HOME/rs2009` / `~/.config/rs2009` (Linux), `~/Library/Application Support/rs2009` (macOS), `%APPDATA%\rs2009` (Win64). |

---

### 7.2 Human-First, Git-Friendly Authoring Formats (`content/`)

#### 7.2.1 Canonical Repository Layout

```text
content/
├── id_lock.toml                     # Auto-maintained deterministic symbol -> u32 ID lockfile (committed to Git)
├── templates/                       # Inheritable TOML base definitions (abstract; emit no runtime IDs)
│   ├── items.toml                   # melee_weapon, ranged_weapon, platebody, potion_4dose, food, rune, ...
│   └── npcs.toml                    # humanoid_melee, dragon_base, gwd_boss, slayer_mob, shopkeeper, ...
├── items/                           # One file per family or category (e.g., weapons_melee.toml, armour_barrows.toml)
├── npcs/                            # NPC definitions grouped by region/dungeon/boss
├── drops/                           # Composable 4-layer drop tables + shared RDT/Gem/Mega-Rare/Charm tables
├── world/
│   ├── locs.toml                    # Static interactive/scenery Loc definitions (models, clipType, options, morphs)
│   ├── underlays.toml               # Terrain ground colour/texture palette (u8 ID -> RGB + blend flags)
│   ├── overlays.toml                # Roads, water, lava, floor tiles (u8 ID -> material + clip flags)
│   └── regions/
│       └── r_<rx>_<ry>/             # 64×64 MapSquare (regionId = (rx << 8) | ry), e.g. r_50_50 (Lumbridge)
│           ├── region.toml          # Metadata, music track, ambient light, weather, zone polygons
│           ├── terrain_p0.qoi       # Lossless 64×64 RGBA8 QOI per active plane (p0..p3)
│           ├── locs.toml            # Placed static Loc instances (sorted by (plane, lx, ly, slot) for clean diffs)
│           └── spawns.toml          # Placed NPC spawns & static ground item spawns
├── quests/
│   └── <quest_id>/                  # e.g., content/quests/temple_at_senntisten/
│       ├── quest.toml               # Prereqs, varp/varbits, journal text, rewards, landmark unlocks
│       └── script.lua               # Kahlua Lua 5.5 dialogue, stage transitions, cutscenes, NPC/Loc hooks
├── skills/                          # mining.toml, herblore.toml, farming_patches.toml, slayer_masters.toml, ...
├── shops/                           # Dec 2009 personalised split-stock shops
├── magic/                           # standard.toml, ancient.toml, lunar.toml (Dec 2009 rosters)
├── prayers/                         # standard_prayers.toml (27), ancient_curses.toml (20)
├── summoning/                       # pouches.toml, scrolls.toml, familiars.toml
├── diaries/                         # 7 Dec 2009 regions (Easy/Medium/Hard only)
├── minigames/                       # soul_wars/, castle_wars/, stealing_creation/, pest_control/, ...
├── varbits.toml                     # Global Varp/Varbit bit-slice registry (checked for zero overlap)
└── assets/
    ├── models/                      # .gltf / .glb (parsed by std/gfx/gltf.asm)
    ├── materials/                   # .kmat text PBR/RS2-HD materials (parsed by std/gfx/material.asm)
    ├── textures/                    # .png (std/gfx/png.asm) or .qoi (std/gfx/qoi.asm)
    ├── fonts/                       # .ttf bitmap/SDF atlas sources
    └── audio/                       # .ogg / .wav SFX & MIDI/OGG music tracks
```

#### 7.2.2 TOML Dialect & `std/toml.asm` Integration

`std/toml.asm` provides the zero-allocation streaming pull-parser for flat `[table]` headers and `string`/`i64`/`bool` key-values. `rs2009-toolkit` layers a 350-LOC Hydro extension (`src/toolkit/toml_ext.hydro`) on top of `std/toml.asm` that adds TOML v1.0 `[[array_of_tables]]`, homogeneous inline arrays `[...]`, inline tables `{ k = v }`, and `f64` floats (via `std/parse.asm`), while preserving `std/toml.asm`'s exact line-number diagnostics and zero-copy string spans into the source buffer.

#### 7.2.3 Items (`content/templates/items.toml` & `content/items/*.toml`)

Items support single or chained template inheritance via `extends = "<template_id>"`. Child keys override parent keys; nested tables (`[bonuses]`, `[wear_mask]`, `[handlers]`) merge field-by-field. Noted (`noted_id`) and lent (`lent_id`) variants are **auto-synthesized** at pack time when `noteable = true` or `lendable = true` — zero manual duplicate entries.

```toml
# content/templates/items.toml
[template.melee_weapon]
stackable        = false
noteable         = true
tradeable        = true
members          = true
destroyable      = false
equip_slot       = "weapon"
two_handed       = false
attack_speed     = 4                    # ticks (2.4s)
attack_range     = 1
combat_styles    = ["accurate_slash", "aggressive_slash", "controlled_slash", "defensive_slash"]
[template.melee_weapon.wear_mask]
hide_hair        = false
hide_beard       = false
hide_arms        = false
metallic_torso   = false

# content/items/weapons_melee.toml
[item.abyssal_whip]
extends          = "melee_weapon"
name             = "Abyssal whip"
examine          = "A weapon from the abyss."
base_value       = 120001               # highAlch = floor(0.6 * base) = 72000, lowAlch = 48000
weight_kg        = 0.453
lendable         = true
ge_buy_limit_4h  = 10
ge_limit_group   = "weapons:high_tier"
coinshare        = true
attack_speed     = 4
combat_styles    = ["accurate_slash", "controlled_slash", "defensive_slash"]
model_ground     = "assets/models/items/abyssal_whip_drop.glb"
model_worn_male  = "assets/models/equip/abyssal_whip_m.glb"
model_worn_fem   = "assets/models/equip/abyssal_whip_f.glb"
material         = "assets/materials/abyssal_spine.kmat"
icon             = "assets/textures/icons/abyssal_whip.png"
special_cost     = 50                   # 0..100%

[item.abyssal_whip.bonuses]             # Exact 15-field Dec 2009 ItemBonuses
attack_slash     = 82
melee_strength   = 82                   # Unspecified bonuses default to 0

[item.abyssal_whip.requirements]
attack           = 70

[item.abyssal_whip.handlers]            # Bound to validated Kahlua module handlers (id_lock.toml handler_id)
on_spec          = "scripts/combat/specs/abyssal_whip.lua#energy_drain"
on_equip         = "scripts/items/common_equip.lua#default_equip"
on_operate       = ""                   # Empty = no operate option

# Example degradable Barrows item (auto-links 100/75/50/25/0 states)
[item.dharoks_platebody]
extends          = "platebody_heavy"
name             = "Dharok's platebody"
base_value       = 280000
weight_kg        = 9.979
wear_mask        = { hide_arms = true, metallic_torso = true }
[item.dharoks_platebody.degrade]
mode             = "combat_ticks"       # 15 hours = 90,000 ticks
max_charges      = 90000
stages           = [100, 75, 50, 25, 0] # Auto-generates _100.._0 variants
repair_cost_gp   = 90000                # Bob / POH armour stand base cost
```

#### 7.2.4 NPCs & 4-Layer Composable Drop Tables (`content/npcs/*.toml`, `content/drops/*.toml`)

Matches Section 6.1 (`NpcDefinition`) and Section 6.2 (4-layer Drop Table Engine: `always`, `main`, `charms`, `tertiary`, plus `rdt_access` with Ring of Wealth resolution).

```toml
# content/npcs/slayer_tower.toml
[npc.abyssal_demon]
extends            = "slayer_mob"
name               = "Abyssal demon"
examine            = "A denizen of the Abyss."
combat_level       = 124
size               = 1                  # SW-anchor footprint (1..5)
max_hp             = 150                # Canonical Dec 2009 pre-Constitution HP scale (150 HP in 2009, vs 1500 LP in Mar 2010)
attack_speed       = 4
max_hit            = 8
attack_type        = "SLASH"
respawn_ticks      = 25
wander_radius      = 4
aggression_radius  = 0
aggression_mode    = "PASSIVE"
slayer_level       = 85
slayer_xp          = 150.0
xp_bonus_mult      = 1.0
attributes         = ["DEMON"]
drop_table         = "drop:abyssal_demon"
charm_table        = "charm:abyssal_demon"
model              = "assets/models/npcs/abyssal_demon.glb"
script             = "scripts/npcs/abyssal_demon.lua" # Random teleport-on-hit hook

[npc.abyssal_demon.stats]
attack = 97, strength = 67, defence = 135, magic = 1, ranged = 1
[npc.abyssal_demon.defensive_bonuses]
stab = 20, slash = 20, crush = 20, magic = 0, ranged = 20
```

```toml
# content/drops/abyssal_demon.toml
[drop.abyssal_demon]
rdt_access         = true               # Links shared content/drops/shared_rdt_2009.toml
rdt_weight         = 2                  # Weight inside main pool (out of total_weight)

[[drop.abyssal_demon.always]]
item = "item:ashes", min = 1, max = 1

[[drop.abyssal_demon.main]]
item = "item:abyssal_whip", min = 1, max = 1, weight = 1, broadcast = "lootshare_unique"
[[drop.abyssal_demon.main]]
item = "item:rune_chainbody", min = 1, max = 1, weight = 1
[[drop.abyssal_demon.main]]
item = "item:pure_essence_noted", min = 60, max = 60, weight = 5
[[drop.abyssal_demon.main]]
item = "item:coins", min = 132, max = 460, weight = 35
[[drop.abyssal_demon.main]]
ref  = "drop:herb_table_high", weight = 19          # Composable sub-table inclusion!

# Independent Layer 3: Summoning Charms (weights sum to 10000 = 100.00%)
[charm.abyssal_demon]
rolls = 1
entries = [
  { item = "item:gold_charm",    weight = 900  },
  { item = "item:green_charm",   weight = 500  },
  { item = "item:crimson_charm", weight = 3200 },
  { item = "item:blue_charm",    weight = 100  },
  { item = "none",               weight = 5300 },
]

# Independent Layer 4: Tertiary rolls (each rolled independently)
[[drop.abyssal_demon.tertiary]]
item = "item:clue_scroll_hard", chance_num = 1, chance_den = 128, unique_owned = true
[[drop.abyssal_demon.tertiary]]
item = "item:abyssal_head",     chance_num = 1, chance_den = 6000
```

#### 7.2.5 World & Regions (`content/world/regions/r_<rx>_<ry>/`)

Each `64 × 64` MapSquare (`regionId = (rx << 8) | ry`) is stored as a clean directory combining human-diffable TOML for discrete objects/spawns/zones with lossless **QOI** (`std/gfx/qoi.asm`) for dense per-tile terrain grids:

- **Terrain Grid (`terrain_p0.qoi` .. `terrain_p3.qoi`)**: A `64 × 64` RGBA8 QOI image per active plane (typically `1.5–4 KiB` on disk, lossless, decodes in `< 40 µs` via `std/gfx/qoi.asm`). Each pixel `(lx, ly)` encodes:
  - `R`: `height_u8` (signed delta or quantized height × 8 units; smooth height interpolation baked at pack time)
  - `G`: `underlay_id` (`u8`, index into `content/world/underlays.toml`)
  - `B`: `overlay_id` (`u8`, index into `content/world/overlays.toml`, `0 = none`)
  - `A`: `(overlay_shape_4bit << 4) | (overlay_rot_2bit << 2) | terrain_flags_2bit` (bit 0 = `GROUND` unwalkable water/lava, bit 1 = `BRIDGE` plane-1 promotion flag)
- **`region.toml`**: Metadata, default music track, ambient lighting preset, and polygonal zone rules:

```toml
# content/world/regions/r_50_50/region.toml (Lumbridge)
[region]
rx          = 50
ry          = 50
name        = "Lumbridge"
music_track = "music:harmony"
environment = "env:overworld_day"
planes      = [0, 1, 2]

[[zone]]
name     = "lumbridge_castle_bank"
flags    = ["SAFEZONE", "BANK", "NO_RANDOM_EVENT"]
plane    = 2
polygon  = [[3207, 3215], [3211, 3215], [3211, 3222], [3207, 3222]]

[[zone]]
name     = "lumbridge_swamp_multi"
flags    = ["MULTIWAY"]
plane    = 0
polygon  = [[3160, 3160], [3240, 3160], [3240, 3200], [3160, 3200]]
```

- **`locs.toml` & `spawns.toml`**: One-line-per-entry inline tables sorted by `(plane, lx, ly, slot)` so Git diffs show exact single-line additions/moves:

```toml
# content/world/regions/r_50_50/locs.toml
locs = [
  { loc = "loc:bank_booth_lumbridge", lx = 8,  ly = 18, plane = 2, type = 10, rot = 3 },
  { loc = "loc:oak_tree_large",       lx = 19, ly = 34, plane = 0, type = 10, rot = 0 },
  { loc = "loc:castle_door_closed",   lx = 22, ly = 18, plane = 0, type = 0,  rot = 2 },
]

# content/world/regions/r_50_50/spawns.toml
npcs = [
  { npc = "npc:hans",          lx = 21, ly = 19, plane = 0, dir = "S" },
  { npc = "npc:lumbridge_guide", lx = 38, ly = 21, plane = 0, dir = "W" },
]
ground_items = [
  { item = "item:bronze_dagger", amount = 1, lx = 13, ly = 16, plane = 1, respawn_ticks = 50 },
]
```

#### 7.2.6 Quests & Dialogues (`content/quests/<id>/`)

Each quest is a self-contained folder with declarative metadata (`quest.toml`) and a sandboxed Kahlua Lua 5.5 script (`script.lua`):

```toml
# content/quests/temple_at_senntisten/quest.toml
[quest]
id               = "quest:temple_at_senntisten"
name             = "The Temple at Senntisten"
difficulty       = "MASTER"
members          = true
quest_points     = 2
varbit           = "varbit:quest_temple_at_senntisten"  # Allocates 6-bit slice (0..63) in varbits.toml
start_stage      = 0
complete_stage   = 50
unlocks          = ["prayer_book:ancient_curses"]

[quest.prereqs]
quests           = ["quest:desert_treasure", "quest:devious_minds", "quest:curse_of_arrav"]
skills           = { prayer = 50 }
kudos            = 125

[quest.rewards]
xp               = { prayer = 20000 }
items            = [{ item = "item:xp_lamp_10k", amount = 3 }]

[quest.journal]
0  = "I can start this quest by speaking to Curator Haig Halen in Varrock Museum."
10 = "Haig Halen asked me to assist Ali the Wise at the Digsite excavation."
50 = "<str>I have restored the Temple at Senntisten and unlocked the Ancient Curses!</str>"
```

```lua
-- content/quests/temple_at_senntisten/script.lua (Kahlua Lua 5.5 + Static Typing, Domain: VM_QUEST)
-- Note: `rs2009-toolkit pack` prepends the auto-generated `id_lock.toml` `local <const>` ID prelude
-- (SYM_NPC_CURATOR_HAIG, SYM_VARBIT_SENNTISTEN, SYM_VARBIT_PRAYER_BOOK, H_SENNTISTEN_DLG, EXPR_HAPPY, EXPR_CURIOUS)
-- before single-pass compile/typecheck — zero `require` or coroutine yields!
global <const> *

type Player = userdata

global function senntisten_haig_dlg(p: Player, step: integer, choice: integer): boolean
    local stage: integer = player_get_varbit(p, SYM_VARBIT_SENNTISTEN)
    if step == 0 then
        if stage == 0 then
            local lines: table = table.create(2, 0)
            lines[1] = "Ah, an experienced adventurer!"
            lines[2] = "Have you heard of our latest Digsite discovery?"
            queue_dialogue_npc(p, SYM_NPC_CURATOR_HAIG, EXPR_HAPPY, lines, H_SENNTISTEN_DLG, 1)
            return true
        end
        return false
    elseif step == 1 then
        local opts: table = table.create(2, 0)
        opts[1] = "Tell me more."
        opts[2] = "Not right now."
        queue_dialogue_options(p, "Select an Option", opts, H_SENNTISTEN_DLG, 2)
        return true
    elseif step == 2 and choice == 1 then
        player_set_varbit(p, SYM_VARBIT_SENNTISTEN, 10)
        local lines: table = table.create(1, 0)
        lines[1] = "I'll head to the Digsite immediately."
        queue_dialogue_player(p, EXPR_CURIOUS, lines, H_SENNTISTEN_DLG, 99)
        return true
    end
    queue_close_modal(p)
    return true
end

global function senntisten_zaros_altar_pray(p: Player): boolean
    if player_get_varbit(p, SYM_VARBIT_SENNTISTEN) < 50 then
        player_msg(p, "You feel an ancient power slumbering beneath the altar.")
        return false
    end
    local cur_book: integer = player_get_varbit(p, SYM_VARBIT_PRAYER_BOOK)
    player_set_varbit(p, SYM_VARBIT_PRAYER_BOOK, cur_book == 0 and 1 or 0)
    return true
end
```

#### 7.2.7 Declarative Registries: Skills, Recipes, Shops, Spells, Prayers, Familiars, Diaries & Minigames

All remaining game data follows the identical declarative TOML + optional Kahlua hook pattern:

```toml
# content/shops/varrock_general.toml (Dec 2009 Personalised Split-Stock)
[shop.varrock_general_store]
name              = "Varrock General Store"
currency          = "item:coins"
general_store     = true                # Accepts player-sold items into shared player stock
buy_multiplier    = 1.0
sell_multiplier   = 0.4
main_stock = [                          # Per-player personal stock (Sep 2009 update)
  { item = "item:pot",        cap = 5,  restock_ticks = 100 },
  { item = "item:tinderbox",  cap = 2,  restock_ticks = 100 },
  { item = "item:chisel",     cap = 2,  restock_ticks = 100 },
]

# content/prayers/ancient_curses.toml (Dec 3, 2009 Launch Spec)
[curse.turmoil]
name              = "Turmoil"
level             = 95
drain_effect      = 18                  # Exact RS2 drain rate
varbit_active     = "varbit:curse_turmoil_active"
excludes          = ["curse:sap_*", "curse:leech_*"]
icon              = "assets/textures/prayers/turmoil.png"
script            = "scripts/prayers/turmoil.lua#compute_target_boost"

# content/summoning/familiars.toml
[familiar.pack_yak]
name              = "Pack yak"
pouch_item        = "item:pack_yak_pouch"
scroll_item       = "item:winter_storage_scroll"
npc               = "npc:pack_yak"
level             = 96
duration_minutes  = 58
bob_slots         = 30                  # Beast of Burden container capacity
summon_cost       = 10                  # Summoning points
scroll_spec_cost  = 12
scroll_script     = "scripts/summoning/winter_storage.lua#bank_item"
```

#### 7.2.8 3D Models, Materials, Textures & Audio (`content/assets/`)

- **3D Models (`.gltf` / `.glb`)**: Authored in Blender or RS2 mesh exporters; parsed by `std/gfx/gltf.asm` into `GltfAsset` (8,368B, zero heap). Supports hierarchical node TRS/matrices, `POSITION`/`NORMAL`/`TEXCOORD_0`/`COLOR_0`, and optional `JOINTS_0`/`WEIGHTS_0` skinning extensions extracted by the packer for skeletal animation.
- **Materials (`.kmat`)**: Human-readable text `.kmat` files parsed by `std/gfx/material.asm` (`mat.parse_text`) and validated for NaN/Inf/range coherence (`mat.validate`) into 64-byte GPU-aligned `MaterialPbr` records. RS2-HD retro flat-shaded / vertex-coloured assets set `metallic = 0.0`, `roughness = 0.85`, `base_color_tex = none` (or `unlit = true` for emissive runes/lava/portals).
- **Textures (`.png`, `.qoi`)**: Ingested via `std/gfx/png.asm` (`decode` with caller-owned `PngScratch`) or `std/gfx/qoi.asm` (`decode_rgba8`), packed into power-of-two texture atlases (`QOI` or `LZ4`-compressed RGBA8/BC7-optional mip chains).
- **Fonts & Audio**: `.ttf` fonts baked into SDF/bitmap glyph atlases at pack time; `.wav`/`.ogg` SFX and music tracks copied/transcoded into aligned `.rpak` audio chunks.

---

### 7.3 Custom Binary Pack Format (`.rpak`) & Asset Compiler

#### 7.3.1 Binary Container Layout

`.rpak` is a **little-endian, 64-byte-chunk-aligned, read-only memory-mappable archive** shared between server and client (with optional `--profile server` stripping GPU meshes/textures/audio for tiny headless server packs).

```text
Offset 0x0000 ┌────────────────────────────────────────────────────────┐
              │ RpakHeader (64 bytes, 64-byte aligned)                 │
Offset 0x0040 ├────────────────────────────────────────────────────────┤
              │ RpakTocEntry[chunk_count] (48 bytes × N, sorted by id) │
              │ ... padded to 64-byte boundary ...                     │
              ├────────────────────────────────────────────────────────┤
              │ String Table Chunk (pre-baked StringInterner layout!)  │
              │ [buckets: u32[B]] [entries: InternEntry[S]] [arena...] │
              ├────────────────────────────────────────────────────────┤
              │ Chunk 0 (64-byte aligned, raw / LZ4 / ZSTD / QOI)      │
              │ Chunk 1 (64-byte aligned)                              │
              │ ...                                                    │
              │ Chunk N-1                                              │
              └────────────────────────────────────────────────────────┘
```

##### Exact Byte-Packed Structs (Sapphire `layout=c` verified sizes)

```sapphire
RPAK_MAGIC   = 0x4B415052          // "RPAK" little-endian
RPAK_VERSION = 1

// Compression codec enum
RPAK_COMP_NONE = 0                 // Directly memory-mapped zero-copy (tables, strings, ClipFlags, GPU VBOs)
RPAK_COMP_LZ4  = 1                 // std/compress/lz4.asm
RPAK_COMP_ZSTD = 2                 // std/compress/zstd.asm
RPAK_COMP_QOI  = 3                 // std/gfx/qoi.asm

// Chunk type enum
RPAK_TYPE_STRING_TABLE   = 1       // Pre-baked std/ds/interner.asm buckets + entries + NUL arena
RPAK_TYPE_SYMBOL_MAP     = 2       // Dense u32 ID -> interned string_id table
RPAK_TYPE_ITEM_DEFS      = 3       // Fixed-stride ItemDefBinary[]
RPAK_TYPE_NPC_DEFS       = 4       // Fixed-stride NpcDefBinary[]
RPAK_TYPE_LOC_DEFS       = 5       // Fixed-stride LocDefBinary[]
RPAK_TYPE_DROP_TABLES    = 6       // Flattened 4-layer DropTableBinary[] + entry pool
RPAK_TYPE_REGION_CLIP    = 7       // Pre-baked u32[4096] ClipFlagBits per (regionId, plane)
RPAK_TYPE_REGION_TERRAIN = 8       // Baked terrain heights/underlays/overlays/zones
RPAK_TYPE_REGION_LOCS    = 9       // Placed static Locs + NPC spawns per region
RPAK_TYPE_QUEST_DEFS     = 10      // Quest, Varbit, Diary, Shop, Spell, Prayer, Familiar tables
RPAK_TYPE_KAHLUA_SRC     = 11      // Validated, symbol-linked, minified Kahlua Lua 5.5 domain source bundles
RPAK_TYPE_GPU_MESH       = 12      // Pre-optimized vertex/index buffers + AABB + LODs
RPAK_TYPE_KMAT_LIB       = 13      // Binary KmatHeader (16B) + N × MaterialPbr (64B)
RPAK_TYPE_TEX_ATLAS      = 14      // QOI / LZ4 RGBA8 texture atlas + UV rect table
RPAK_TYPE_AUDIO          = 15      // OGG/PCM SFX & music bank
RPAK_TYPE_FONT_ATLAS     = 16      // Baked glyph atlas + kerning metrics
RPAK_TYPE_ANIM_DEFS      = 17      // Baked RigDefHdr + SeqDefHdr + BonePose16[] (§2.2.4)
RPAK_TYPE_INTERFACE_DEFS = 18      // Baked UI widget trees & 9-slice interface layouts

struct RpakHeader, layout=c
    magic:               u32       // +0   0x4B415052 ("RPAK")
    version:             u16       // +4   RPAK_VERSION (1)
    flags:               u16       // +6   bit0=server_only, bit1=client_hd, bit2=has_debug_syms
    chunk_count:         u32       // +8   number of RpakTocEntry records
    header_crc32c:       u32       // +12  CRC32C of bytes [0..11] + [16..63]
    toc_offset:          u64       // +16  byte offset to RpakTocEntry[0] (always 64)
    string_table_offset: u64       // +24  byte offset to uncompressed StringInterner chunk
    blake3_root:         u8[32]    // +32  BLAKE3 Merkle root over all TOC entries + chunk hashes
end
assert RpakHeader.SIZE == 64
assert RpakHeader.toc_offset == 16
assert RpakHeader.blake3_root == 32

struct RpakTocEntry, layout=c
    chunk_id_hash:     u64         // +0   64-bit FNV-1a / BLAKE3-truncated key (TOC sorted ascending for O(log N) bsearch)
    file_offset:       u64         // +8   64-byte aligned byte offset from start of .rpak
    stored_size:       u32         // +16  bytes stored in file
    uncompressed_size: u32         // +20  bytes after decompression (== stored_size if RPAK_COMP_NONE)
    crc32c:            u32         // +24  std/hash/crc32c.asm over stored bytes
    chunk_type:        u16         // +28  RPAK_TYPE_*
    compression:       u8          // +30  RPAK_COMP_*
    flags:             u8          // +31  bit0=zero_copy_mmap, bit1=hot_reloadable, bit2=client_only
    resource_id:       u32         // +32  dense u32 ID (e.g. (regionId << 2) | plane for REGION_CLIP)
    reserved:          u32         // +36  0
    blake3_prefix8:    u64         // +40  first 8 bytes of chunk BLAKE3 digest (fast delta diffing)
end
assert RpakTocEntry.SIZE == 48
assert RpakTocEntry.chunk_type == 28
assert RpakTocEntry.blake3_prefix8 == 40
```

#### 7.3.2 Zero-Copy Runtime Loading & Kahlua External Strings

1. **Memory Mapping (`pak_open`)**:
   - Linux & macOS call `std/os/fs.asm`'s `mmap_file_ro(path) -> (base_ptr, len)`.
   - Windows (`win64_x64`/`win64_a64`) calls `CreateFileMappingA` + `MapViewOfFile(FILE_MAP_READ)` via `pak_mmap_ro` (with fallback to `vm.alloc_rw` + `fs.read` + `vm.protect(PROT_READ)`).
   - `pak_open` validates `magic == "RPAK"`, `version == 1`, `header_crc32c`, and optionally verifies `blake3_root` (`std/crypto/blake3.asm`). Startup time is **`< 1 ms`** regardless of archive size (`50–400 MiB`).
2. **Zero-Copy Static Tables**:
   - All `RPAK_COMP_NONE` chunks (`ITEM_DEFS`, `NPC_DEFS`, `LOC_DEFS`, `DROP_TABLES`, `REGION_CLIP`, `QUEST_DEFS`, `KMAT_LIB`) are 64-byte aligned inside the mmap region. Server and client cast `base_ptr + entry.file_offset` directly to read-only typed slices — **0 `malloc`, 0 `memcpy`, 0 deserialization**.
3. **Zero-Copy Kahlua String Registration**:
   - `RPAK_TYPE_STRING_TABLE` is stored uncompressed in the exact binary layout of `std/ds/interner.asm` (`buckets: u32[B]`, `entries: InternEntry[S]`, `arena: u8[A]` with trailing NUL bytes).
   - On VM initialization, the runtime initializes a read-only `StringInterner` header pointing directly into the mapped `.rpak` pages, and exposes interned strings to Kahlua Lua 5.5 via **`kahlua_new_ext_str(vm, ptr, len)`** (external immutable string backed by mmap pages) — **`0` heap allocations and `0` byte copies** for every item name, examine text, dialogue line, and symbolic key!
4. **On-Demand Decompression**:
   - Compressed chunks (`LZ4`/`ZSTD`/`QOI`) verify `crc32c` on load and decompress into caller-owned thread-local scratch arenas (`LZ4_SCRATCH_BYTES = 4 KiB` or `ZSTD_DECOMPRESS_SCRATCH_SZ = 144 KiB`), then upload straight to GPU VRAM or audio buffers.

#### 7.3.3 Compile-Time Pre-Baked Outputs Inside `.rpak`

1. **Deterministic Symbolic-to-Dense `u32` ID Resolution (`id_lock.toml`)**:
   - Every symbol (`"item:abyssal_whip"`, `"npc:abyssal_demon"`, `"loc:bank_booth_lumbridge"`, `"quest:temple_at_senntisten"`, `"varbit:curses_unlocked"`) is assigned a dense monotonic `u32` ID per namespace (`0..N-1`) and persisted in `content/id_lock.toml`.
   - Save files store `u32` IDs; `id_lock.toml` guarantees that adding/renaming/reordering TOML files **never** shifts existing `u32` IDs (deleted symbols are tombstoned, never recycled).
   - Inside `.rpak`, all cross-references (item→script, NPC→drop table, drop entry→item, quest→varbit) are resolved to raw `u32` array indices for `O(1)` runtime lookup.
2. **Pre-Baked `u32[4096]` `ClipFlagBits` per `(region, plane)`**:
   - Derived at pack time from `terrain_p<plane>.qoi` (`GROUND` bit `21`, `BRIDGE` plane-shift promotion) + every placed static `Loc` in `locs.toml` (applying exact Section 1.3.4 32-bit bitmasks: Tier 1 walk walls/locs, symmetric adjacent-tile wall flags, Tier 2 projectile/LoS `<< 9`, Tier 3 route blockers `<< 22`, `GROUND_DECOR` bit `18`, and `ROOF` bit `31`).
   - Result: `4096 × 4 = 16,384 bytes` per active `(region, plane)` — directly mmap'd by the server's Smart BFS pathfinder; server startup performs **zero** collision baking. Dynamic doors/trees clone a copy-on-write 16 KiB overlay page only when mutated.
3. **Pre-Optimized GPU Meshes & Material Libraries**:
   - `.gltf`/`.glb` meshes are parsed via `std/gfx/gltf.asm`, vertex-cache optimized (Forsyth/TomF post-transform cache ordering), quantized into packed GPU vertex buffers (position `f32×3`, oct-encoded normal `i16×2`, UV `u16n×2`, vertex color `u8n×4`, optional skinning `u8×4`/`u8n×4`), paired with AABB bounds and binary `.kmat` (`KmatHeader` + `MaterialPbr[]`).
4. **Pre-Validated, Symbol-Linked & Minified Kahlua Lua 5.5 Bundles (`RPAK_TYPE_KAHLUA_SRC`)**:
   - Because `kahlua/lib.asm` compiles Lua 5.5 source in a single fast pass (`comp.kahlua_compile`) without requiring a binary bytecode deserializer, `rs2009-toolkit pack` compiles and typechecks every `.lua` file offline against an embedded Kahlua VM (`V-08`), resolves symbolic `id_lock.toml` constants into `local <const>` integers, strips comments/redundant whitespace, and packs one bundle per VM domain (`VM_QUEST`, `VM_BOSS_AI`, `VM_SKILLS`, `VM_MINIGAME`, `VM_WORLD_EVT`, `VM_CLIENT_UI`) plus `__handlers[handler_id]` registration tables. Server/client boot calls `klua.kahlua_eval` **once** per domain (`< 5 ms` total) and thereafter invokes compiled/JIT-eligible `KClosure`s via zero-reparse `kahlua_call_handler` (§5.1.6).
5. **Static `BLAKE3` Delta Patches (`.rpatch`)**:
   - `rs2009-toolkit diff old.rpak new.rpak -o patch.rpatch` compares `RpakTocEntry.blake3_prefix8` (and full 32-byte BLAKE3 digest on match) across both TOCs, emitting only changed/added chunks + the new `RpakHeader` and TOC, compressed with `std/compress/zstd.asm`. Clients apply `.rpatch` atomically and verify the resulting `blake3_root` before swapping files.

---

### 7.4 Platform-Agnostic Authoring Toolkit (`rs2009-toolkit`)

`rs2009-toolkit` is a **single zero-dependency native executable** compiled from the same Hydro + Sapphire codebase for Linux (`x86-64`, `aarch64`), macOS (`arm64`), and Windows (`x86-64`, `arm64`). User preferences, studio window layouts, and incremental build caches live in `std/os/config_dir.asm` (`ensure("rs2009-toolkit", ...)`).

#### 7.4.1 CLI Suite

| Command | Purpose & Performance Target | Key Internals |
|---|---|---|
| `rs2009-toolkit pack [--incremental] [--compress lz4\|zstd] [--profile all\|server\|client] [-o out.rpak]` | Compiles `content/` → `.rpak`. **Target: `< 50 ms` incremental rebuild** on single-file edit (`< 2.5 s` full world rebuild). | Walks `content/` via `DirWalker` / `find_first`, computes `BLAKE3` per source file against cached dependency DAG in `config_dir/cache.idx`, recompiles only dirty chunks, and rewrites `.rpak` atomically via temp-file + `fs.rename`. |
| `rs2009-toolkit validate [--strict] [--json]` | Exhaustive static linker & content verifier (12 passes below). Fails CI with file:line diagnostics and non-zero exit code on any error. | Runs full symbol resolution, graph reachability, bit-overlap, Kahlua static/fuel smoke tests, and era-boundary checks without emitting GPU assets. |
| `rs2009-toolkit dev [--world r_50_50] [--no-client]` | Unified file watcher + live dev server + live dev client hot-reload orchestrator. **Target: `< 200 ms` edit-to-live-game**. | Watches `content/` and `shaders/` (Linux `inotify`, macOS `kqueue`/`FSEvents`, Windows `ReadDirectoryChangesW`), triggers incremental pack of dirty chunks, sends `HOT_RELOAD_CHUNK` IPC frames to local dev server & client (swapping TOML tables, Kahlua closures, `.gltf`/`.kmat`/textures, or shaders in-place without disconnecting the player!). |
| `rs2009-toolkit bot-swarm --bots 500 --scenario t01..t18 [--host 127.0.0.1:43594]` | Headless protocol stress & gameplay verification runner. | Spawns lightweight headless clients speaking the exact binary protocol; executes Game Design Spec verification matrix `T-01`–`T-18` (combat formulas, PID shuffle, GE matching, anti-duplication, 2,047-player tick-budget soak test `< 600 ms`). |
| `rs2009-toolkit diff <old.rpak> <new.rpak> -o <out.rpatch>` | Generates `BLAKE3`-verified Zstd delta patches for client auto-updater. | TOC hash diff + `std/compress/zstd.asm` framing. |
| `rs2009-toolkit studio [--region r_50_50]` | Launches native hardware-accelerated Visual Studio Mode (see §7.4.3). | Built directly on engine `render/` + `client/ui` — 100% WYSIWYG parity with the live game. |

#### 7.4.2 Exhaustive Static Linker (`rs2009-toolkit validate`) — 12 Validation Passes

Every `pack` (unless `--no-validate`) and `validate` run executes all 12 deterministic passes:

1. **V-01 Syntax & Schema**: Strict TOML (`std/toml.asm` + `toml_ext`), `.kmat` (`mat.validate` rejects NaN/Inf/out-of-range), `.gltf`/`.glb` (`gltf.validate`), `.png`/`.qoi` header bounds.
2. **V-02 Template Inheritance DAG**: Detects missing `extends` targets, circular inheritance chains, and unknown fields (typo protection).
3. **V-03 Symbolic Reference Linker**: Verifies 100% of cross-references (`item:*`, `npc:*`, `loc:*`, `drop:*`, `charm:*`, `quest:*`, `varbit:*`, `music:*`, `assets/*`, `scripts/*.lua#fn`) resolve with zero dangling IDs.
4. **V-04 Varp / Varbit Overlap & Bounds**: Verifies every `varbit` fits within its 32-bit `varp` (`0 <= lsb <= msb <= 31`), no two varbits overlap bits in the same `varp`, and every quest `complete_stage` fits within `(1 << (msb - lsb + 1)) - 1`.
5. **V-05 Drop Table Math & Probability**: Verifies all `weight > 0`, no cyclic `ref` sub-table inclusions, `charm` table weights sum to exact `10000`, `min <= max`, `chance_num <= chance_den`, and `coinshare = true` items are `tradeable = true`.
6. **V-06 Quest Graph Reachability**: Static analysis of `quest.toml` + `script.lua` `set_varbit` calls; flags unreachable journal stages, missing `complete_stage` transition, or cyclic quest prerequisites.
7. **V-07 Item & Economy Invariants**: Enforces Dec 2009 invariants (`base_value >= 0`, `ge_buy_limit_4h == 0` if `!tradeable`, `two_handed` only on `equip_slot == "weapon"`, `lendable` implies `!stackable && tradeable`, no duplicate `id_lock.toml` assignments).
8. **V-08 Kahlua Static, Typing & Fuel Smoke Check**: Compiles every `.lua` file in an isolated Kahlua 5.5 `VM_STAGING` instance, enforces `global <const> *`, static type annotations, absence of `coroutine.*`/`require`/transcendental float math in server domains (§4.4.3), checks all referenced `native_id`s (`100..899`) and exported `#fn` `handler_id` bindings, and executes deterministic dry-run smoke hooks under production fuel budgets (§5.2.1).
9. **V-09 World & Tile Collision Anomalies**: Detects NPC spawns placed on `WALK_BLOCKED` tiles, multi-tile NPCs (`size > 1`) whose SW-anchored footprint clips into walls/water, out-of-bounds `(lx, ly)` (`0..63`), or overlapping identical-slot `Loc`s.
10. **V-10 Zone Polygon Geometry**: Validates all `region.toml` zone polygons are non-self-intersecting, have `>= 3` vertices, and stay within region bounds; warns on conflicting `SAFEZONE` + `PVP_HOTZONE` overlaps.
11. **V-11 Asset Budgets & GPU Limits**: Enforces `GltfAsset` caps (`<= 32` nodes, `<= 16` materials), `PNG_MAX_DIM <= 4096`, non-degenerate triangles, and valid UV ranges.
12. **V-12 December 2009 Era-Boundary Guard**: Rejects prohibited post-2009 skill names (`dungeoneering`, etc.), `equip_slot` values (`aura`, `pocket`), or diary tiers (`ELITE`).

#### 7.4.3 Visual Studio Mode (`rs2009-toolkit studio`)

Built directly on the engine's own `render/` pipeline and `client/ui` retained widget toolkit (zero Electron, zero Qt, zero third-party GUI frameworks). Edits write directly back to canonical formatted TOML / QOI files in `content/` and trigger `< 200 ms` hot-reload.

1. **3D World & Region Editor**:
   - **Arbitrary-Resolution WYSIWYG Viewport**: Full RS2-HD renderer with free-fly camera, lighting/time-of-day preview, and live FPS/draw-call overlay.
   - **Terrain Sculpt & Paint Brushes**: Raise/lower/smooth/flatten height (`terrain_p*.qoi` R channel), paint `underlay_id` / `overlay_id` / shapes (G/B/A channels), with stroke undo/redo stack.
   - **Multi-Plane (`0–3`) Slicer**: Instant plane isolation + ghosted upper/lower plane wireframe for multi-story buildings (e.g., Lumbridge Castle, Slayer Tower).
   - **`Loc` & `NPC` Drag-and-Drop**: Drag from searchable asset palette onto tiles, `R` to rotate (`0..3`), automatic live recomputation and 3D wireframe overlay of **`ClipFlagBits`** (red = `LOC`/`GROUND`, orange = `WALL_*`, cyan = `*_PROJ`, yellow = `*_ROUTE_BLOCKER`, purple = `NPC` footprint).
   - **Zone Polygon Editor**: Click-to-place polygon vertices on the terrain grid for `MULTIWAY`, `SAFEZONE`, `BANK`, `PVP_HOTZONE`, and `NO_RANDOM_EVENT` zones.
   - **"Play From Here" Button (`F5`)**: Spawns a live local dev server + client player at the exact viewport cursor `(x, y, plane)` in `< 300 ms` for instant gameplay testing.
2. **Quest, Varp & Dialogue Studio**:
   - **Visual Stage Graph**: Node-and-edge view of `quest.toml` stages, journal entries, and `script.lua` transitions (highlighting unreachable nodes from pass `V-06`).
   - **Live Varbit Inspector & Toggler**: Connected to the live dev server; inspect/flip any player `Varp`/`Varbit` in real time to verify `Multi-Loc`/`Multi-NPC` morphs and quest unlocks.
   - **Dialogue & Cutscene Previewer**: Preview NPC chathead animations (`HAPPY`, `ANGRY`, `CURIOUS`) and author 3D camera spline keyframes (`CutsceneCam`) directly in the viewport.
3. **Item / NPC / Model / Combat Lab**:
   - **Live 3D Equipment-Masking & Animation Previewer**: Equip any combination of items onto male/female player rigs to verify `wear_mask` (`hide_hair`, `hide_beard`, `hide_arms`) and inspect `.gltf` + `.kmat` shading and skeletal animations.
   - **DPS & Drop-Table Monte Carlo Simulator**: Runs the **actual server combat kernel & 4-layer drop engine** headlessly in-process — simulates **100,000 kills in `< 15 ms`**, plotting exact DPS, max hit, accuracy %, expected GP/kill, charm rates, and 95%/99% dry-streak quantiles for instant balance verification.

---

## Section 8: Master Concurrency, Budgets, Non-Negotiable Invariants, Implementation Roadmap & Verification Matrix

This section defines the execution topology, hardware/performance ceilings, static and runtime verification invariants, phased agent-executable implementation plan (**M0–M9**), and end-to-end engine verification matrix (**E-01–E-22**) bridging directly to the gameplay compliance matrix (**T-01–T-18**) in `RUNESCAPE_2009_GAME_DESIGN_SPEC.md` (§8.6).

Every module reference, concurrency primitive, contract gate, and debugger guardrail below is grounded in Sapphire's verified standard library (`std/atomic.asm`, `std/ds/seqlock.asm`, `std/ds/spsc.asm`, `std/storage/wal.asm`, `std/storage/kkv.asm`, `std/os/window.asm`, `std/os/audio.asm`, `std/os/poll.asm`, `std/os/thread.asm`, `std/crypto/noise.asm`, `std/crypto/argon2.asm`, `std/gpu/*`), Hydro, Kahlua, and Defogger (`./defogger`).

---

### 8.1 Master Concurrency, Threading & Ownership Architecture

Both client and server enforce **single-writer ownership** over every mutable data domain. Cross-thread communication uses **only** cache-line-isolated, lock-free primitives (`std/ds/spsc.asm` and `std/ds/seqlock.asm`) backed by `std/atomic.asm`. Zero OS mutexes (`futex` / `pthread_mutex` / `SRWLOCK`) are permitted on any hot gameplay, render, or audio path.

#### 8.1.1 Client Thread Topology (4 Threads Maximum)

All threads are spawned via `std/os/thread.asm` (`spawn` / `join`) with caller-owned stacks and state structs (zero hidden globals).

```text
  [T2: Async Asset / Net I/O]           [T0: Main / Window / Input / Sim / UI]           [T1: Render / GPU Submit]
  std/os/poll.asm + noise.asm           std/os/window.asm + Kahlua UI/Client             std/gpu/backend/* + swapchain.asm
  .rpak mmap + std/compress/lz4.asm     600ms Tick Interp + Picking Readback             (or SIMD Software Rasterizer)
        │           ▲                         │           │           │                        ▲           │
        │ SPSC_Rx   │ SPSC_Tx                 │ SPSC_Cmd  │ Seqlock   │ SPSC_Audio             │           │ SPSC_Pick
        ▼           │                         │ (Assets)  │ Snapshot  │ (PCM/Events)           │           │ (Hover ID)
  ┌───────────────────────────┐               ▼           │ (2× Buf)  ▼                        │           ▼
  │ NetMsg / AssetBlob Rings  │         [T2 Asset Q]      └──────────►├────────────────────────┘     [T0 Hover State]
  └───────────────────────────┘                                       ▼
                                                            [T3: Real-Time Audio Mixer]
                                                            std/os/audio.asm (ALSA / CoreAudio / WinMM)
```

| Thread | Name & Responsibility | Owned Mutable State | Primitives & Modules | Blocking / Lock Policy |
| :--- | :--- | :--- | :--- | :--- |
| **`T0`** | **Main / Window / Input / Sim Interpolation / UI Layout** | OS window handle (`std/os/window.asm`), input event queue, camera state, 600ms client-side entity interpolation state, Kahlua UI VM, 14-tab HUD layout tree, context-menu state | `std/os/window.asm`, `std/ds/spsc.asm`, `std/ds/seqlock.asm` | Never waits on GPU fences or disk I/O. Publishes immutable `RenderFrameSnapshot[frame_idx & 1]` via `Seqlock` (`write_begin` → populate → `write_end`). |
| **`T1`** | **Render / GPU Command Recording & Swapchain Submission** | GPU device/queues (`std/gpu/backend/{amd_drm,apple_metal,adreno_dxg,adreno_win32,intel_xe}.asm`), `std/gpu/swapchain.asm`, command pools, descriptor rings, picking FBO readback ring, OR SIMD software rasterizer tile buffers | `std/gpu/*`, `std/ds/seqlock.asm`, `std/ds/spsc.asm` | Reads latest `RenderFrameSnapshot` via `Seqlock` (`read_begin` → copy/extract → `read_retry`). Drains uploaded GPU asset descriptors from `T2` via `SpscRing`. Pushes resolved hover/click entity IDs back to `T0` via `SpscRing`. |
| **`T2`** | **Async Asset / Network I/O & `.rpak` Decompression** | Network socket + Noise_XX transport state (`std/crypto/noise.asm`), `std/os/poll.asm` poller, `.rpak` file handles, LZ4 decompression scratch (`std/compress/lz4.asm`), hot-reload file watcher | `std/os/poll.asm`, `std/crypto/noise.asm`, `std/compress/lz4.asm`, `std/ds/spsc.asm` | Blocks solely in `poll.wait()` (or file-watch wait). Pushes decrypted server packets to `T0` and decompressed mesh/texture/audio payloads to `T0`/`T1`/`T3` via dedicated `SpscRing`s. |
| **`T3_AUDIO`** | **Real-Time Audio Mixer** | 32-voice synth/MIDI/SFX mixer state (`AUDIO_MAX_VOICES = 32`), 3D spatial attenuation gains, music crossfade state, `std/os/audio.asm` PCM ring (`48 kHz`, stereo, `FMT_PCM_I16` / `FMT_PCM_F32`) | `std/os/audio.asm`, `std/ds/spsc.asm` | **Hard real-time constraint**: zero heap allocations, zero disk I/O, zero locks inside mix loop. Consumes `AudioCmd` events (note-on, track switch, SFX trigger, volume) from `T0_MAIN` via `SpscRing`. |

#### 8.1.2 Server Thread Topology (Deterministic Single-Writer Core)

```text
  [T1..TN_NET: Net Reactor Workers] ──SPSC_In──► ┌──────────────────────────────────────┐ ──SPSC_Wal──► [T_WAL: WAL/KKV Writer]
  poll/epoll/kqueue/win32_reactor   ◄──SPSC_Out─ │ T0_SIM: Authoritative 600ms Tick     │ ◄──SPSC_Ack── std/storage/{wal,kkv}.asm
  (1 worker per 500–1000 conns)                  │ (Owns 100% of World/Player/NPC/GE)   │               (or engine/os/storage_fs)
                                                 │ Zero mutexes in gameplay / Kahlua!   │
  [T_SVC: Auth & World Broker]  ──SPSC_Auth────► └──────────────────────────────────────┘ ◄──SPSC_XWorld─ [Cross-World Broker]
  std/crypto/argon2.asm (offloaded!)                                                                      (Session Locks / GE / PM)
```

| Thread | Name & Responsibility | Owned Mutable State | Primitives & Modules | Blocking / Isolation Guarantee |
| :--- | :--- | :--- | :--- | :--- |
| **`T0_SIM`** | **Single Authoritative `600 ms` Tick Simulation Thread** | All world tiles/collision maps, `2,048` player slots (`1..2047`), `32,768` NPC slots, ground items, dynamic objects, 5 domain Kahlua VMs, combat/prayer/skill/quest/farming/GE state, deterministic PRNG | Pure single-threaded Hydro + Sapphire + Kahlua; communicates only via `SpscRing`s | **Zero mutexes, zero blocking syscalls, zero disk I/O, zero Argon2.** Executes the strict 5-phase §4.2.2 tick pipeline: `1. Login/Inbound/Timers → 2. NPCs (asc idx) → 3. Players (shuffled PID: Queues → Timers → Move → Combat) → 4. Zone/GPI/GNI Sync → 5. Flush & Mask Reset`. |
| **`T1..TN_NET`** | **Network Reactor I/O Workers** (`N = clamp(cores/2, 1, 8)`) | Non-blocking TCP sockets (`2,560` total conn slabs), `epoll`/`kqueue`/`win32_reactor`, per-connection Noise_XX AEAD cipher states (`std/crypto/noise.asm`), framing buffers | `std/os/epoll_linux.asm`, `kqueue_darwin.asm`, `engine/os/win32_reactor.asm`, `std/crypto/noise.asm`, `std/ds/spsc.asm` | Decrypts, validates framing/rate-limits, and enqueues decoded `IoMsg` (`24B`) intents into `SpscRing[worker_id].in` (`cap=16384`). Drains serialized GPI/GNI/UI outbound frames from `SpscRing[worker_id].out`, encrypts, and flushes to sockets. |
| **`T_WAL`** | **Async WAL/KKV Persistence & Snapshot Writer** | `std/storage/wal.asm` (`Wal`, `WAL1` CRC32C append log), `std/storage/kkv.asm` (`Kkv` log-structured KV store + LZ4 scratch), periodic world/GE snapshots | `std/storage/wal.asm`, `std/storage/kkv.asm`, `std/ds/spsc.asm` | Exclusively performs `pwrite`/`fsync` group commits. Commits trade/GE/logout deltas in strict `tx_seq` order and returns durable `commit_lsn` acks to `T0` via `SpscRing`. |
| **`T_SVC`** | **World Services / Login Auth / Cross-World Broker** | `std/crypto/argon2.asm` password verification scratch, cross-world session lease table, global GE orderbook relay, cross-world PM/Clan Chat broker | `std/crypto/argon2.asm`, `std/crypto/noise.asm`, `std/ds/spsc.asm` | Offloads expensive Argon2id login KDF (`~40–120 ms` CPU) completely off `T0` so login bursts never cause tick jitter. Enforces single-world session lease locks before admitting a player to `T0`. |

#### 8.1.3 Memory-Ordering Contract (`std/atomic.asm`, `Seqlock`, `SpscRing`)

All cross-thread synchronization MUST compile identically in semantics on **x86-64 (TSO)** and **AArch64 (weakly ordered ARMv8.0+)** using `std/atomic.asm` (0-stack leaf routines):

| Primitive (`std/atomic.asm`) | x86-64 Emission | AArch64 Emission | Mandatory Usage Rule |
| :--- | :--- | :--- | :--- |
| `load_acquire_u32 / u64` | `mov eax/rax, [rdi]` | `ldar w0/x0, [x0]` | Reading consumer `head` / producer `tail`, `Seqlock.seq`, or published readiness flags. |
| `store_release_u32 / u64` | `mov [rdi], esi/rsi` | `stlr w1/x1, [x0]` | Publishing updated `head` / `tail`, closing `Seqlock` write, or releasing ownership of a buffer slot. |
| `compare_exchange_u32 / u64` | `lock cmpxchg [rdi], edx/rdx` | `ldaxr` / `stlxr` / `clrex` loop | Cross-world session lease acquisition or lock-free pool slot transitions (never on hot SPSC/Seqlock paths). |
| `fetch_add / fetch_sub_u32 / u64` | `lock xadd [rdi], eax/rax` | `ldaxr` / `add\|sub` / `stlxr` loop | Monotonic telemetry counters and `tx_seq` / `epoch` allocation. |
| `fence_acquire` | *(TSO no-op)* | `dmb ishld` | Issued inside `Seqlock.read_retry` **before** reloading `seq` so payload loads cannot sink past the sequence check on ARM64. |
| `fence_release` | *(TSO no-op)* | `dmb ish` | Issued inside `Seqlock.write_begin` **after** storing odd `seq` so payload stores cannot hoist before the odd marker on ARM64. |
| `fence_seq_cst` | `mfence` | `dmb ish` | Shutdown barriers and crash-dump quiesce points only. |
| `spin_hint` | `pause` | `yield` | Bounded spin loops in `Seqlock.read_begin` when observing an odd sequence number. |

**Cache-Line & Struct Layout Rules:**
1. **`SpscRing` (`std/ds/spsc.asm`, `SIZE == 192`):** Consumer `head` at `+0` (line 0), producer `tail` at `+64` (line 1), immutable metadata (`buf`, `elem_size`, `mask`, `cap`) at `+128` (line 2). Capacity MUST be power-of-two (`2 <= cap <= 0x80000000`). Producers NEVER write `head`; consumers NEVER write `tail`.
2. **`Seqlock` (`std/ds/seqlock.asm`, `SIZE == 64`):** Monotonic `seq` isolated on its own 64-byte cache line. Payload reads under a `Seqlock` MUST treat all fields as plain POD copies (no pointer chasing into mutable structures that could be freed mid-read); `RenderFrameSnapshot` is therefore flat, double-buffered, and arena-backed.
3. **No Relaxed Publishing:** Raw non-atomic loads/stores are strictly forbidden for any cross-thread flag or index.

---

### 8.2 Strict Performance, Memory & Binary Size Budgets

Every milestone gate enforces concrete numeric SLAs. Regressions exceeding these ceilings fail CI.

#### 8.2.1 Server Simulation & Persistence SLAs (`2,000` Active Players + `15,000` Active NPCs)

| Metric | p50 Budget | p99 Budget | Hard Ceiling | Measurement Condition |
| :--- | ---: | ---: | ---: | :--- |
| **Total `600 ms` Tick Time (`T0`)** | **`< 35 ms`** | **`< 100 ms`** | **`< 600 ms`** | `2,000` active bots (combat, pathing, skilling, GE) + `15,000` active NPCs on 1 core |
| ├─ Phase 1: Inbound Drain, Login & World Timers | `< 3 ms` | `< 8 ms` | `< 30 ms` | Draining `SpscRing`s from `T1..TN` + `T_SVC` |
| ├─ Phase 2: NPC Processing (`15,000` NPCs) | `< 8 ms` | `< 22 ms` | `< 100 ms` | Dumb-pathing, aggro checks, combat, respawn timers |
| ├─ Phase 3: Player Processing (`2,000` Players, PID order) | `< 14 ms` | `< 40 ms` | `< 250 ms` | BFS pathing, queues, combat, Kahlua handlers, skills |
| ├─ Phase 4: Zone Updates + GPI/GNI Sync Encoding | `< 8 ms` | `< 24 ms` | `< 180 ms` | `255`-player viewport cap, Chebyshev `≤ 15`, delta bitpacking |
| └─ Phase 5: Outbound SPSC Enqueue & Mask Reset | `< 2 ms` | `< 6 ms` | `< 40 ms` | Enqueueing frames to `T1..TN` + clearing update masks |
| **Kahlua Domain Slack GC Pause** | **`< 0.5 ms`** | **`< 1.5 ms`** | **`< 5.0 ms`** | Domain-partitioned post-flush sweep (`<= 1` domain VM/tick on `T0`, §5.1.4; `< 0.5 ms` on client `T0`) |
| **WAL/KKV Group Commit (`T_WAL`)** | `< 4 ms` | `< 15 ms` | `< 100 ms` | Batched per-tick `pwrite` + `fdatasync` on NVMe |
| **Login Argon2id Auth (`T_SVC`)** | `< 80 ms` | `< 250 ms` | `< 500 ms` | Offloaded to `T_SVC`; **`0.0 ms`** stall on `T0` |

#### 8.2.2 Client Rendering, Input, Audio & Authoring SLAs

| Metric | Target SLA | Hard Ceiling | Condition |
| :--- | ---: | ---: | :--- |
| **Client Frame Time — `1440p` @ `120 FPS`** | **`< 8.3 ms`** (p99) | `10.0 ms` | Native GPU backend (`amd_drm`, `apple_metal`, `adreno_dxg`, `intel_xe`), 2009 HD scene (`104×104` tiles, 255 players) |
| **Client Frame Time — `4K` (`3840×2160`) @ `60 FPS`** | **`< 16.6 ms`** (p99) | `20.0 ms` | Native GPU backend with HiDPI `2x` stone HUD scaling |
| **Client Frame Time — SIMD Software Fallback (`720p`)** | **`< 16.6 ms`** (p95) | `33.3 ms` | Pure CPU AVX2 / NEON tiled software rasterizer (`60 FPS` target, `30 FPS` floor) |
| **Input-to-Pick-Highlight Latency** | **`< 8.3 ms`** | `16.6 ms` | Cursor move → ID-buffer readback → top-left hover action text update |
| **Audio Mixer Callback Jitter (`T3_AUDIO`)** | **`< 1.0 ms`** | `2.5 ms` | `48 kHz` stereo, 32 voices (`AUDIO_MAX_VOICES = 32`), `0` buffer underruns over 1-hour soak |
| **Incremental `.rpak` Hot-Reload Latency** | **`< 200 ms`** | `500 ms` | Edit TOML/script/mesh/sprite → `rs2009-toolkit pack --incremental` → live reload in running client/server |

#### 8.2.3 Memory, VRAM & Binary Footprint Ceilings

| Artifact / Runtime | Target Budget | Hard Ceiling | Notes |
| :--- | ---: | ---: | :--- |
| **Client System RAM** | `≤ 512 MiB` | `768 MiB` | `~304 MiB` reserved engine/scene/Kahlua (§1.4.2) + mmap'd `.rpak` pages + optional `48 MiB` SW fallback |
| **Client GPU VRAM** | `≤ 512 MiB` | `1,024 MiB` | `~128 MiB` (`1080p`) / `~198 MiB` (`4K`) (§2.5): terrain/model VB/IB, texture atlas, shadow map, swapchain + picking ID target |
| **Server System RAM (`2,047` players / `32,768` NPC pool)** | `≤ 2.0 GiB` | `4.0 GiB` | `~356 MiB` engine/pools/defs/Kahlua (§1.4.2, §4.3.1) + `819.2 MiB` demand-paged RX/TX conn slabs (`640 MiB` RSS @ `2,048` conns, §6.1.2) |
| **Binary: `rs2009-client`** | `≤ 4.0 MiB` | `8.0 MiB` | Pure Sapphire + Hydro executable (zero libc, zero CRT, zero external shared UI/engine libs) |
| **Binary: `rs2009-server`** | `≤ 3.0 MiB` | `6.0 MiB` | Pure Sapphire + Hydro executable (includes Kahlua VM + dual-arch JIT + Noise + WAL/KKV) |
| **Binary: `rs2009-toolkit`** | `≤ 4.0 MiB` | `8.0 MiB` | Compiler, `.rpak` packer, TOML validator, headless replay runner, and `studio` visual editor |

---

### 8.3 Non-Negotiable Engineering & Security Invariants

These 6 invariants are **hard CI merge blockers**. No PR or milestone may bypass them.

#### Invariant 1: Static Contract Proof & Guidance Gate (`0 violated, 0 unproven, 0 findings`)
Every Sapphire assembly root (`client`, `server`, `toolkit`, and every reusable engine module) MUST pass Sapphire's read-only verification gate across **both** primary CPU architectures (`sysv_x64` and `aapcs64`, plus all 6 release targets before tagging):

```bash
./sapphire check --target sysv_x64 --contracts --lint --fmt <entry.asm>
./sapphire check --target aapcs64  --contracts --lint --fmt <entry.asm>
# Reusable engine/std modules MUST additionally pass pin-safety (no clobber of r15 / x28):
./sapphire check --target sysv_x64 --contracts --lint --fmt --pin-safe <lib.asm>
./sapphire check --target aapcs64  --contracts --lint --fmt --pin-safe <lib.asm>
```

* **Required Output:** `# check summary: N proven, 0 violated, 0 unproven, 0 findings` and exit code `0`.
* **Soundness Rules (per `docs/assembly-guidance.md`):**
  * Register states (`defined`, `preserved`, `unspecified`, `undefined`) are verified interprocedurally at every direct callsite.
  * Every indirect callback callsite MUST carry `// advise:contract [mod.]cb_name`, every callback struct field MUST carry `// advise:callback [mod.]cb_name`, every static vtable MUST carry `// advise:vtable [mod.]StructName`, and every closed jump table MUST reside in a non-writable region annotated with `// advise:jumptable [mod.]table_label`.
  * Routine formatting and safe rewrites use `sapphire advise --fix` (Tier-0 single-tab formatter with 0-byte semantic invariance + Tier-1 safe autofixes). Suppressions (`// advise:ignore RULE`) require a brief inline rationale comment.

#### Invariant 2: Hydro Cross-Host Byte-Identity, Integer-Only Sim Lint & Compile-Time ABI Locks
1. **Cross-Host Byte-Identity:** Compiling any Hydro source file (`*.hydro`) with the x86-64 host Hydro binary (`hydro_x64`) and the AArch64 host Hydro binary (`hydro_a64`) for the same `--target` MUST produce **byte-identical `.asm` output** (`sha256(out_x64) == sha256(out_a64)`).
2. **Deterministic Integer-Only Server Simulation (§4.4.3):** `engine/*.hydro` and `server/*.hydro` MUST contain **zero** `f32`/`f64` operations so cross-arch simulation cannot drift.
3. **Compile-Time Layout Locks:** Every ABI boundary struct (OS window/audio/poll structs, GPU uniform/storage buffers, `.rpak` file/chunk headers, `WalRecHdr`/`KkvRecSubHdr`, `RenderFrameSnapshot`, and every network packet header) MUST have explicit `const assert(sizeof(T) == N)` / `assert T.field == OFFSET` checks verified at compile/assemble time.

#### Invariant 3: Kahlua Uncatchable Fuel + Atomic Transaction Rollback
1. **Uncatchable Fuel Limit:** Every Kahlua gameplay/UI handler invocation (`kahlua_call_handler`, §5.1.6) executes with a strict, decrementing instruction/call fuel budget (§5.2.1, e.g., `15,000..100,000` ops per server hook, `20,000` ops per UI widget callback). Fuel exhaustion raises an **uncatchable VM trap** (`KAHLUA_ERR_FUEL`) that bypasses `pcall`, immediately unwinds the script frame, logs a diagnostic, and preserves `T0`'s `600 ms` tick SLA.
2. **Atomic Container & Economy Transactions:** Any mutation touching player inventory, equipment, bank, trade screen, Grand Exchange offers, or shop stock MUST execute against a transactional delta log (`ContainerTransaction`). If **any** step fails (insufficient space, `INT32_MAX` coin/stack overflow, missing item, or `KAHLUA_ERR_FUEL`), the entire `ContainerTransaction` rolls back with **zero** partial state mutation before returning to `T0`.

#### Invariant 4: WAL `kill -9` Anti-Duplication & Single-Session Lease
1. **Crash-Safe Durability:** All state-transfer commits (trade completion, GE match/cancel, player logout, drop/pickup of high-value items) write a single atomic `WalRecHdr` (`WAL_MAGIC = 0x314C4157`, CRC32C over `[flags || payload_len || payload]`) to `std/storage/wal.asm` / `std/storage/kkv.asm`. On recovery after `SIGKILL` (`kill -9`) or power loss, `wal.open` replays only complete CRC32C-validated records and truncates any torn tail (`truncated_tail`), guaranteeing **all-or-nothing** commit semantics.
2. **Cross-World Session Lease:** A player account cannot be loaded on World B until World A's final logout WAL record has `fdatasync`-committed and released the account's atomic session lease on `T_SVC`. Concurrent login attempts receive `ALREADY_LOGGED_IN` (`T-07`).

#### Invariant 5: Deterministic Headless Server Replay (`x86_64` ≡ `aarch64`)
Running `rs2009-server --headless --seed <S> --replay <session.rrec> --hash-out <hashes.txt>` on `sysv_x64` and `aapcs64` MUST produce **byte-identical per-tick BLAKE3/SHA-256 state hashes** for every tick `t = 0..N`:
* Gameplay logic uses **integer / fixed-point arithmetic only** (zero IEEE-754 non-associative float drift in combat, XP, GE, or pathfinding).
* All entity iteration orders are canonical: NPCs in ascending index order; Players in deterministic PRNG-shuffled PID order seeded solely from the tick seed; hash maps are never iterated in raw bucket order for gameplay side effects.
* Every external input (network intent, login/logout, timer, GE broker message) is recorded into `.rrec` with its exact `(tick, seq)` stamp.

#### Invariant 6: Defogger (`./defogger`) Time-Travel & Live GPU Safety Guardrails
1. **Authoritative Provenance:** Debug/CI builds pass `-g` / `--defogger --remap-path` to `./sapphire` to emit post-layout, post-prune `.defogger` v1 sidecars (`src/debug_info.asm` → `tools/defogger/provenance/sidecar.asm`), mapping both CPU instructions and shader IR → native GPU ISA without fragile listing parsing.
2. **Inspection Policies & Honesty (per `docs/defogger/architecture.md`):**
   * Default CI traces run in `offline` policy over immutable `KTR v1` (`session.ktr` + rebuildable `session.kidx`).
   * **No silent mutation:** Defogger never injects helpers, mutates registers/memory, submits PM4/GPU packets, reprograms perf counters, or resets devices without an explicit policy and recorded mutation ledger.
   * **Unknown is first-class:** Missing/unobserved/lost trace intervals are reported explicitly, never fabricated as zero.
3. **Live GPU Safety Guardrails:**
   * Default CI suites (`make check`, `make check-full`, `make test-engine`) **NEVER** touch live GPU hardware or require a display server; shader lowering is verified offline against `spirv-val`, binary disassemblers, and SIMD software rasterizer golden frames.
   * Live GPU capture/replay tests are strictly opt-in via **`DEFOGGER_GPU_LIVE=1`** with serialized execution and fail-closed guards (aborting safely if device permissions or hardware isolation are absent).
4. **Load-Sensitive Quiet-Tail Scheduling:** Mirroring Sapphire's `tools/run_suites.py`, latency-sensitive benchmarks (`2,000`-bot tick SLA, `< 8.3 ms` rasterizer benchmark, and QEMU `icount` record/replay suites) run in a **2-worker quiet tail** after the main parallel test wave so 16-way CPU contention never causes spurious timing flakes.

---

### 8.4 Phased Agent-Executable Implementation Roadmap (Milestones M0 → M9)

Milestones are organized as a strict dependency DAG so autonomous coding agents can execute independent work packages in parallel within each wave while gating every transition on automated exit checks.

```text
  M0 (Bootstrap & CI Gates)
   ├──► M1 (RHI + SW Raster + Terrain) ──────► M3 (.rpak + TOML + Hot-Reload) ──► M4 (2009 Input + Picking + 14-Tab HUD)
   └──► M2 (600ms Tick + Pathing + Noise + GPI/GNI) ─────────────────────────────► M5 (Kahlua Runtime/JIT + Quests + WAL/KKV)
                                                                                     │
        M9 (2k-Bot Soak + Cross-Arch Proof + 6-Target Release) ◄── M8 (Diaries/Minigames/PvP/Audio/Studio) ◄── M7 (24 Skills/GE/Bosses) ◄── M6 (Combat/Prayer/Magic/Summon/Death)
```

#### Milestone M0: Workspace Bootstrap, 6-Target Headers, Cross-OS Shims, Config/Crash & CI Contract Gates
* **Dependencies:** None.
* **Owned Modules:** `sapphire.toml`, `Makefile`, `common/{types,mem}.hydro`, `common/{spine_elf64,spine_macho64,spine_pe64,win64_bridge,crash}.asm`, `engine/os/{darwin_x64_time,darwin_x64_thread,macos_hidpi_input}.asm` (§1.3.4), `client/exe.asm`, `server/exe.asm`, `toolkit/exe.asm`, `tests/run_all.sh`.
* **Deliverables:**
  * Monorepo layout compiling `rs2009-client`, `rs2009-server`, and `rs2009-toolkit` across all 6 Sapphire target profiles (`sysv_x64`, `aapcs64`, `darwin_x64`, `darwin_a64`, `win64_x64`, `win64_a64`) with zero libc/CRT.
  * Empty native desktop window (`std/os/window.asm` + HiDPI physical-pixel normalization §3.1.1) opening/closing cleanly on Linux/macOS/Windows; `server.toml`/`client.toml` config loader + async-signal-safe `common/crash.asm` handler (§8.6); Kahlua interpreter executing `"hello_rs2009"` smoke script.
  * Automated CI runner enforcing `sapphire check --contracts --lint --fmt`, Hydro cross-host byte-identity, and `engine/`/`server/` zero-float lint (§4.4.3).
* **Exit-Gate Verification Commands:**
  ```bash
  make build-all-6-targets
  make check-contracts            # Expect: 0 violated, 0 unproven, 0 findings on sysv_x64 & aapcs64
  make check-hydro-identity       # Expect: sha256(hydro_x64) == sha256(hydro_a64) + 0 float ops in engine/server
  ./build/rs2009-toolkit smoke-kahlua --expect "hello_rs2009"
  ```
* **Mapped Tests:** `E-01`, `E-02`, `E-19`, `E-21`.

#### Milestone M1: Single-Binary RHI, SIMD Software Fallback, Skeletal/Kit Cache & Tile Terrain Renderer
* **Dependencies:** `M0`.
* **Owned Modules:** `render/rhi/{types,vk_linux,vk_win32_x64,d3d12_win32_x64,sw_rast}.asm`, `render/{scene,model,anim,kit_baker}.hydro`, `render/shaders/{abi,anim_abi,world_opaque,emit_table}.asm`, `render/software_sd.asm`.
* **Deliverables:**
  * `T0 ↔ T1` double-buffered `RenderFrameSnapshot` over `std/ds/seqlock.asm`.
  * Single-binary runtime-dispatched `RhiDevice` (`§2.1.1`: Linux `vk_linux + SW_SIMD`, Windows `d3d12_win32 + vk_win32 + SW_SIMD`, macOS `apple_msl + SW_SIMD`, plus optional `--gpu amd_rdna2/3` & `adreno_a7xx` bare-metal builds).
  * Arbitrary-resolution swapchain resize (`640×480` to `7680×4320`, ultrawide `3440×1440`/`5120×1440`, portrait, `1×..3×` HiDPI) with zero letterboxing/distortion in Resizable `746`.
  * 2009 tile terrain renderer (`104×104` active scene, 12 tile shapes, underlay/overlay blending, HD water, shadows, `buffer lights @ 1` dynamic point lights) + `BonePose16` skeletal slerp & 128-slot `PlayerMeshCache` (§2.2.4).
* **Exit-Gate Verification Commands:**
  ```bash
  make check-shaders              # Lower shader_ir -> rdna2/rdna3/a7xx/msl/spirv + spirv-val
  ./build/rs2009-client --headless-golden --res 640x480,1920x1080,3440x1440,3840x2160@2x --renderer sw
  make check-contracts
  ```
* **Mapped Tests:** `E-03`, `E-04`, `E-05`, `E-22`.

#### Milestone M2: `600 ms` Tick Server, Collision/Pathfinding, Noise_XX Net Reactor & GPI/GNI Sync
* **Dependencies:** `M0` (parallelizable with `M1`).
* **Owned Modules:** `engine/{world,tick,pid,path,entity}.hydro`, `net/{codec,login,broker,gpi,gni}.hydro`, `net/{isaac,transport}.asm`, `engine/os/{win32_reactor,darwin_x64_net}.asm`.
* **Deliverables:**
  * Single-threaded `T0_SIM` `600 ms` integer-only tick loop (§4.2.2, §4.4.3) + `T1..TN_NET` `epoll`/`kqueue`/`win32_reactor` + `std/crypto/noise.asm` `Noise_XX` workers bridged via `std/ds/spsc.asm`.
  * Full 2009 tile collision flags (`WALK_BLOCKED` vs `LOC_PROJ` for safespot/ranged LOS), player Smart BFS (`BfsScratch` 67,616B), and NPC dumb-pathing (E/W before N/S priority).
  * GPI/GNI delta bitpacking with `255`-player viewport cap, Chebyshev distance `≤ 15`, and `REBUILD_NORMAL` at `localX/Y < 16` or `>= 88`.
  * Live multiplayer milestone: multiple clients connect over `Noise_XX` and walk around Lumbridge/Varrock together with smooth 600ms interpolation.
* **Exit-Gate Verification Commands:**
  ```bash
  ./build/rs2009-server --selftest-tick-order --selftest-pathing --selftest-gpi
  ./scripts/test_noise_fuzz.sh --iters 10000
  ./scripts/test_multiplayer_walk.sh --clients 16 --ticks 200
  ```
* **Mapped Tests:** `E-09`, `E-10`, `E-21`, `T-05`, `T-09`, `T-11`.

#### Milestone M3: `.rpak` Asset Pipeline, TOML Content Compiler, Hot-Reload Dev Harness & First Regions
* **Dependencies:** `M1`, `M2`.
* **Owned Modules:** `toolkit/{main,toml_ext,rpak,map_baker}.hydro`, `client/cache.hydro`, `content/{id_lock.toml,items,npcs,world/regions/r_50_50,world/regions/r_50_53}/*.toml`.
* **Deliverables:**
  * Content-addressed `.rpak` archive format (`RpakHeader` 64B, `RpakTocEntry` 48B, LZ4/Zstd/QOI chunks, CRC32C + BLAKE3 integrity, cross-OS `pak_mmap_ro` on `T2`).
  * Declarative TOML compiler + 12-pass static linker (`V-01..V-12`, §7.4.2) validating schemas, `id_lock.toml` symbols, and baking `ClipFlagBits` + World Map `755` QOI/LZ4 tile pyramids.
  * Incremental hot-reload dev harness (`< 200 ms` edit → repack → live push to running client & server).
  * First playable regions baked & streamed: Lumbridge, Draynor, Al Kharid, and Varrock.
* **Exit-Gate Verification Commands:**
  ```bash
  ./build/rs2009-toolkit validate --strict
  ./build/rs2009-toolkit pack --profile all -o build/game.rpak
  ./scripts/test_hot_reload.sh --max-latency-ms 200
  ```
* **Mapped Tests:** `E-13`, `E-22`.

#### Milestone M4: Authentic 2009 Input Controls, 3D Picking, World Map `755`, Cutscenes & 14-Tab Stone HUD
* **Dependencies:** `M1`, `M3`.
* **Owned Modules:** `client/input.hydro`, `client/ui/{layout,widgets,world_map}.hydro`, `client/cutscene.hydro`, `content/ui/*.lua`.
* **Deliverables:**
  * Pixel-exact 3D `R32_UINT` (`mrt 0, r32u`) picking pass with `8×8` cursor scissor readback to `T0`.
  * Authentic 2009 controls: left-click primary op, right-click prioritized context menu (higher-level `Attack` demotion, viewport/canvas clamping §3.2.3), exact rotated minimap click-to-walk unprojection (`0..360°` yaw × arbitrary `ui_scale`), middle-mouse/arrow-key camera orbit, and deterministic drag-and-drop abort on `EV_FOCUS(0)`/modal/slot change (§3.2.6).
  * Arbitrary-resolution 14-tab 2009 Stone HUD (`UiDrawCmd` 48B, Fixed `548` `765×503` + Resizable/Fullscreen `746` HiDPI), World Map `755` zoomable tile pyramid, Cutscene spline camera (§3.3.6), and sandboxed Kahlua UI widgets (`native_id` `800..808`).
  * 2009 UI & Social invariants: 30-note / 50-char Notes cap, F2P 100 / P2P 200 Friends cap, Clan rank kick checks, Spellbook filters without staff requirement for autocast.
* **Exit-Gate Verification Commands:**
  ```bash
  ./build/rs2009-client --selftest-picking --selftest-context-menu --selftest-minimap-unproject
  ./build/rs2009-client --headless-golden --scene lumbridge_hud --res 640x480,1920x1080,3440x1440,3840x2160@2x
  ./build/rs2009-server --selftest-ui-social
  ```
* **Mapped Tests:** `E-06`, `E-07`, `E-21`, `E-22`, `T-12`.

#### Milestone M5: Kahlua Domain VMs, Zero-Reparse Dispatch, Dual-Arch JIT (`W^X`), Quests & Cross-OS WAL/KKV
* **Dependencies:** `M2`, `M3`.
* **Owned Modules:** `vendor/kahlua/kahlua/{lib,jit_x64,jit_a64,jit_rt}.asm`, `script/{host.asm,bindings.hydro,scheduler.hydro}`, `engine/varp.hydro`, `server/persist.hydro`, `engine/os/storage_fs.asm`.
* **Deliverables:**
  * 5 domain-isolated server Kahlua VMs (§5.1.4) + zero-reparse `kahlua_call_handler` (§5.1.6), post-flush slack-window GC (`< 1.5 ms` p99), uncatchable fuel trap (`KAHLUA_ERR_FUEL`), zero-copy `kahlua_new_ext_str` `.rpak` strings, and dual-arch JIT (`x86_64` + `aarch64`) enforcing strict `W^X`.
  * Atomic `ContainerTransaction` engine (inventory, equipment, bank, trade, GE) with full rollback on error/overflow/fuel-kill.
  * `T_WAL` (`std/storage/{wal,kkv}.asm` on Linux + `engine/os/storage_fs.asm` on macOS/Win64) crash-safe persistence + `T_SVC` (`std/crypto/argon2.asm` + `ed25519.asm` `SessionTicket`) offloaded login auth + single-world session leases.
  * Varp/Varbit bitfield engine, continuation-based NPC dialogue (`queue_*` `600..605`), and first 10 core quests (Cook's Assistant, Dragon Slayer, Priest in Peril, Animal Magnetism, Royal Trouble, The Temple at Senntisten).
* **Exit-Gate Verification Commands:**
  ```bash
  ./build/rs2009-toolkit test-kahlua-jit --parity --wx-audit --fuel-kill --zero-reparse
  ./scripts/test_wal_kill9_fuzz.sh --kills 200 --verify-no-dupe
  ./build/rs2009-server --selftest-tx-rollback --selftest-session-lease
  ```
* **Mapped Tests:** `E-08`, `E-11`, `E-12`, `E-14`, `E-21`, `T-01`, `T-07`.

#### Milestone M6: Full 2009 Combat Kernel, Prayer/Ancient Curses, 3 Magic Spellbooks, Summoning & Death/Gravestones
* **Dependencies:** `M5`.
* **Owned Modules:** `engine/combat.hydro`, `content/{magic,prayers,summoning}/*.toml`, `content/skills/summoning.lua`.
* **Deliverables:**
  * Exact 2009 combat level (`126` F2P / `138` P2P w/ Summoning), integer accuracy/hit-chance (`A > D` vs `A <= D`), max hit, Obsidian/Berserker Necklace, Ring of Recoil, Ava's Accumulator (`metallic_torso`), Dwarf Multicannon (`8` ticks/rev, `2,500`-tick decay).
  * All special attacks including Dragon Claws 4-tier 4-hit spec, AGS, Korasi-exclusion (Dec 2009 cutoff), Dharok/Barrows set effects.
  * Standard Prayers + Ancient Curses (Turmoil drain/boost caps, Soul Split `20%` heal + mutual exclusion with overheads).
  * All 3 Magic Spellbooks (Modern, Ancient Magicks, Lunar), 2009 Summoning (Pouches, Scrolls, BoB Pack Yak/War Tortoise), and Death/Gravestone rules (POH safe, Instanced loss, Static PvM `3–6 min` Gravestone including BoB).
* **Exit-Gate Verification Commands:**
  ```bash
  ./build/rs2009-server --headless-suite T-02,T-03,T-04,T-10,T-13,T-14,T-15
  make check-contracts
  ```
* **Mapped Tests:** `T-02`, `T-03`, `T-04`, `T-10`, `T-13`, `T-14`, `T-15`.

#### Milestone M7: All 24 Skills, Economy/GE (`±5%`), Trade/Lending/Shops & 2009 Bosses/Drop Tables
* **Dependencies:** `M6`.
* **Owned Modules:** `engine/{skills,economy,drops}.hydro`, `content/{skills,shops,drops,npcs}/*.toml`, `content/{skills,bosses}/*.lua`.
* **Deliverables:**
  * All 24 Dec-2009 skills (Attack through Summoning; zero Dungeoneering/2010+ content): authentic XP table (`L99 = 13,034,431`, cap `200,000,000.0`), Farming global growth windows (5 Herb/Tree/Fruit, 4 Hops/Bush, 1 Spirit Tree, Trollheim 0% disease), 2009 Potions/Brews/Spicy Stews (flat 50% Iron smelting, no Herblore Overloads/Super Combat — Dec 2009 era check), Skill Guilds (Mining Guild +0 boost, Warriors' Guild base 130 & Rune Defender cap).
  * Grand Exchange with `±5%` guide-price band, resting-price matching & refund box, CoinShare, Trade, 24h Item Lending, Personalised Split-Stock Shops, and Miscellania daily coffer tick.
  * 2009 Bosses & 4-Layer Drop Tables: GWD (Bandos, Armadyl, Zamorak, Saradomin), Corporeal Beast, Tormented Demons, Dagannoth Kings, KBD, Kalphite Queen, TzTok-Jad, Barrows, and Normal-world Revenants.
* **Exit-Gate Verification Commands:**
  ```bash
  ./build/rs2009-server --headless-suite T-01,T-06,T-07,T-08,T-16,T-18
  ./scripts/test_ge_fuzz.sh --orders 100000 --verify-conservation
  ```
* **Mapped Tests:** `T-06`, `T-07`, `T-08`, `T-16`, `T-18`.

#### Milestone M8: 7 Diaries, Minigames, PvP/BH Worlds, D&Ds, Audio Mixer & `rs2009-toolkit studio`
* **Dependencies:** `M4`, `M7`.
* **Owned Modules:** `render/audio.hydro`, `toolkit/studio/*.hydro`, `content/{diaries,minigames}/*.toml`, `content/minigames/*.lua`.
* **Deliverables:**
  * All 7 Dec-2009 Achievement Diaries (Karamja, Varrock, Lumbridge, Falador, Fremennik, Seers', Ardougne — Cloak 3 lever immunity).
  * Core Minigames (Pest Control, Castle Wars, Duel Arena, Barbarian Assault, Fight Caves, Soul Wars, Stealing Creation, Mobilising Armies, FoG, Clan Wars) & D&Ds (Shooting Stars, Evil Trees, Penguin Hide & Seek, Tears of Guthix, Circus).
  * PvP & Bounty Hunter worlds (EP, hotzones, Brawling Gloves `1.5×`/`4.0×` XP & High Alch rules, Wilderness Ditch 3-tick `ForceMovement`, Teleblock lever checks).
  * `T3_AUDIO` lock-free 32-voice SIMD Audio Mixer (`std/os/audio.asm` + `vorbis.asm` + `wav.asm`) + 600+ Music Track unlock table (Air Guitar emote at 500th track).
  * `rs2009-toolkit studio`: native Sapphire/Hydro WYSIWYG 3D World Editor, Quest/Varbit Studio, and 100k-kill Monte Carlo Combat/Drop Lab with `< 200 ms` live hot-reload.
* **Exit-Gate Verification Commands:**
  ```bash
  ./build/rs2009-server --headless-suite T-01..T-18   # Full 18/18 gameplay compliance matrix
  ./build/rs2009-client --selftest-audio-soak --seconds 60 --expect-underruns 0
  ./build/rs2009-toolkit studio --headless-roundtrip content/world/regions/r_50_50
  ```
* **Mapped Tests:** `E-15`, `T-17`, full `T-01..T-18`.

#### Milestone M9: `2,000`-Bot Soak Test, Cross-Arch Determinism Proof & 6-Target Release Packaging
* **Dependencies:** `M8`.
* **Owned Modules:** `tests/run_all.sh`, `toolkit/main.hydro` (`bot-swarm`), `release/{package_6target,sbom_hashes}.sh`.
* **Deliverables:**
  * 24-hour soak test with `2,000` concurrent bots + `15,000` active NPCs verifying `T0_SIM` tick SLA (`p50 < 35 ms`, `p99 < 100 ms`), zero memory growth, zero WAL corruption, and Kahlua slack GC pause `< 1.5 ms`.
  * Cross-architecture deterministic replay proof: identical 10,000-tick `.rrec` stream produces byte-identical per-tick BLAKE3 hashes on `x86_64` and `aarch64`.
  * Defogger `.defogger` sidecar verification + offline differential trace check across `x86_64` and `aarch64`.
  * Reproducible 6-target release bundles (`linux-x64`, `linux-a64`, `macos-x64`, `macos-a64`, `win64-x64`, `win64-a64`) verified against binary size budgets and zero-libc audit (`ldd` / `otool -L` / PE import table).
* **Exit-Gate Verification Commands:**
  ```bash
  make check-engine-full          # Runs E-01..E-22 + T-01..T-18 (with 2-worker quiet tail for timing/soak)
  ./scripts/test_replay_cross_arch.sh --ticks 10000 --rrec tests/fixtures/soak_10k.rrec
  ./scripts/release_verify_6targets.sh
  ```
* **Mapped Tests:** `E-16`, `E-17`, `E-18`, `E-19`, `E-20`, `E-21`, `E-22` (and full re-verification of `E-01..E-22` + `T-01..T-18`).

---

### 8.5 End-to-End Engine Verification Test Matrix (`E-01` through `E-22`)

`E-01` through `E-22` verify the **engine, compiler, rendering, networking, storage, audio, scripting, cross-OS shims, and determinism layers**, complementing gameplay compliance tests **`T-01` through `T-18`** in `RUNESCAPE_2009_GAME_DESIGN_SPEC.md` (§8.6). Together, **40 automated gates** (`E-01..E-22` + `T-01..T-18`) define complete compliance.

| Test ID | Domain | Verification Case / Harness | Deterministic Pass Criterion | Tier / Scheduling |
| :--- | :--- | :--- | :--- | :--- |
| **E-01** | **Static Contract Proof** | Run `sapphire check --contracts --lint --fmt` on `client`, `server`, `toolkit` for `sysv_x64` & `aapcs64` (plus `--pin-safe` on engine libs). | `# check summary: N proven, 0 violated, 0 unproven, 0 findings` and exit `0` on both architectures. | Per-change (`make check`) |
| **E-02** | **Hydro Byte-Identity & ABI Locks** | Compile all `*.hydro` modules with both `hydro_x64` and `hydro_a64`; verify zero float ops in `engine/`/`server/` (§4.4.3) and all `const assert(sizeof/offsetof)` checks. | `sha256(asm_from_x64) == sha256(asm_from_a64)` for 100% of modules; `0` float ops in sim; `0` `assert` failures. | Per-change (`make check`) |
| **E-03** | **Shader IR Lowering & `spirv-val`** | Lower all engine shaders (`terrain`, `world_opaque`, `water`, `pick_fs` w/ `mrt 0, r32u`, `cull_locs_cs`) to `amd_rdna2`, `amd_rdna3`, `adreno_a7xx`, `apple_msl`, and `spirv10`. | `0` lowering errors; `u0..u15` & `@ 1` buffer rules respected; `spirv-val` exits `0` on every SPIR-V binary. | Per-change (`make check`) |
| **E-04** | **Arbitrary-Resolution Golden Frames** | Render canonical Lumbridge+HUD scene at `640×480`, `1920×1080`, `3440×1440`, and `3840×2160@2x` via SIMD software rasterizer. | Exact pixel hash (or `PSNR >= 48 dB` on GPU backends) against golden PNGs; zero clipped/overlapping HUD widgets; frame time `< 16.6 ms` at `720p` SW. | Milestone / Quiet tail |
| **E-05** | **RHI vs SW Rasterizer Parity** | Compare rendered color + depth + picking targets of SIMD software rasterizer against hardware GPU backend (`DEFOGGER_GPU_LIVE=1` opt-in). | `<= 1` LSB channel variance on unlit UI/picking; `PSNR >= 44 dB` on lit 3D terrain/entities; serialized & fail-closed if no GPU. | Opt-in Live GPU |
| **E-06** | **3D Picking Buffer Accuracy** | Rasterize overlapping scenery, NPCs, players, ground items, and terrain tiles; sample 1,000 scripted cursor coordinates across all 4 test resolutions. | `100.0%` exact `(kind, index, subId)` match against analytic ray-triangle oracle. | Per-change (`make check`) |
| **E-07** | **2009 Input, Minimap & Menu Edge Cases** | Test rotated minimap click-to-walk unprojection (`0°/90°/180°/270°` yaw × `0.75×..3.0×` scale), right-click menu priority & viewport clamping, and drag-and-drop abort on `EV_FOCUS(0)`/modal/slot mutation. | `100%` exact world-tile unprojection; zero off-screen menu clipping; immediate drag/menu abort on focus loss or container change. | Per-change (`make check`) |
| **E-08** | **Kahlua Zero-Reparse, JIT Parity & `W^X`** | Execute 500-script corpus via `kahlua_call_handler` (§5.1.6) on interpreter, `x86_64` JIT, and `aarch64` JIT under page-prot audit. | `0` re-parses after init; identical return values & state hashes across interpreter + both JITs; `0` simultaneously `RWX` pages (outside thread-APRR `MAP_JIT`). | Per-change (`make check`) |
| **E-09** | **Noise_XX Handshake & AEAD Fuzz** | Fuzz `std/crypto/noise.asm` handshake, key rotation, truncated/corrupted/replayed frames (`10,000` iterations). | Valid sessions succeed 100%; every tampered/replayed frame rejected cleanly with `0` crashes, `0` leaks, and bounded CPU cost. | Per-change (`make check`) |
| **E-10** | **GPI/GNI Viewport & Scene Rebuild** | Spawn `300` players within 10 tiles + `500` NPCs; walk player across `localX = 15` and `localY = 88` boundaries. | Client receives `<= 255` players, `0` entities beyond Chebyshev `15`, and immediate `REBUILD_NORMAL` packet with exact chunk origin (`T-11`). | Per-change (`make check`) |
| **E-11** | **Kahlua Uncatchable Fuel-Kill** | Execute hostile infinite-loop & deep-recursion Lua scripts wrapped in nested `pcall` on `T0_SIM`. | Script terminated immediately at `fuel == 0` with `KAHLUA_ERR_FUEL`; `pcall` cannot catch it; `T0_SIM` tick completes `< 5 ms`; zero state corruption. | Per-change (`make check`) |
| **E-12** | **Atomic Transaction Rollback** | Inject mid-transaction failures (`INT32_MAX` overflow, full inventory, `KAHLUA_ERR_FUEL`) during trade, bank withdraw, and GE offer creation. | `ContainerTransaction` rolls back 100% of mutations; total item & GP conservation across all actors remains exact. | Per-change (`make check`) |
| **E-13** | **`.rpak` Incremental Hot-Reload** | Modify 1 TOML item stat, 1 Kahlua skill script, and 1 terrain tile while client & server are running; invoke `rs2009-toolkit pack --incremental`. | Live client & server apply updated assets with `0` disconnect and end-to-end latency **`< 200 ms`**. | Milestone (`check-full`) |
| **E-14** | **WAL/KKV `kill -9` Anti-Dupe Fuzz** | Run `200` randomized `SIGKILL` (`kill -9`) cycles during active player trades, GE matches, and logouts; restart server and audit total economy supply. | `wal.open` truncates torn tails cleanly; `0` duplicated items/coins; `0` lost committed items; every partial trade is either 100% committed or 100% absent. | Milestone (`check-full`) |
| **E-15** | **Real-Time Audio Mixer Jitter & Underruns** | Run `T3_AUDIO` (`std/os/audio.asm` in `CTX_RING_ONLY` headless mode) for 60s mixing 32 concurrent voices (`AUDIO_MAX_VOICES = 32`) + Vorbis/MIDI track crossfades at `48 kHz` stereo. | `0` ring underruns, callback p99 jitter `< 1.0 ms`, `0` heap allocations/syscalls inside mix loop. | Quiet tail (`check-full`) |
| **E-16** | **`2,000`-Bot + `15,000`-NPC Tick Benchmark** | Run live `rs2009-server` with `2,000` active bots (combat/pathing/GE/skilling) + `15,000` NPCs + `T_SVC` login bursts for `1,000` ticks (`10 min`). | `T0_SIM` tick **`p50 < 35 ms`**, **`p99 < 100 ms`**, max `< 600 ms`; Kahlua slack GC **`p99 < 1.5 ms`**; RSS **`<= 2.0 GiB`**. | Quiet tail (`check-full`) |
| **E-17** | **Cross-Arch Deterministic Replay Proof** | Replay identical `10,000`-tick `.rrec` intent log + seed on `sysv_x64` (`x86_64`) and `aapcs64` (`aarch64`, native or `qemu-aarch64`). | `10,000 / 10,000` per-tick BLAKE3 state hashes are **byte-for-byte identical** across architectures. | Milestone (`check-full`) |
| **E-18** | **Defogger Sidecar & Offline Diff Audit** | Build binaries with `-g --defogger --remap-path`; record `KTR v1` trace on `x86_64` and `aarch64`; run `./defogger diff` in `offline` policy. | `.defogger` sidecars validate against binary hashes; `0` unexpected semantic divergences; `0` target mutations. | Milestone (`check-full`) |
| **E-19** | **6-Target Binary Footprint & Zero-Libc Audit** | Build release binaries for all 6 targets (`linux`/`darwin`/`win64` × `x64`/`a64`); inspect sizes and dynamic import tables. | `client <= 4 MiB`, `server <= 3 MiB`, `toolkit <= 4 MiB`; zero `libc` / `MSVCRT` / C-runtime startup dependencies. | Release gate |
| **E-20** | **Full Gameplay Compliance Suite (`T-01..T-18`)** | Execute headless `rs2009-server --headless-suite T-01..T-18` covering every invariant from `RUNESCAPE_2009_GAME_DESIGN_SPEC.md` §8.6. | **18 / 18** tests pass deterministically on both `sysv_x64` and `aapcs64` with zero skipped assertions. | Per-change (subset) / Full on M6–M9 |
| **E-21** | **Cross-OS Shims, HiDPI & Crash-Dump Gate** | Verify `engine/os/storage_fs.asm` (`Wal`/`Kkv` binary parity across Linux/macOS/Win64), `win32_reactor` `2,560`-FD poll harness, HiDPI adapter scaling (`1×..3×`), and `common/crash.asm` signal trace symbolization via `./defogger`. | Byte-identical `.wal`/`.kkv` files across all 3 OS families; `0` FD drops at `2,560` sockets; valid async-signal-safe crash dump symbolized cleanly. | Per-change / Cross-OS CI |
| **E-22** | **`PlayerMeshCache`, `BonePose16` & World Map `755`** | Render `255` clothed animated players across `10,000` appearance swaps (`kit_baker.hydro` + `anim.hydro`) and pan/zoom World Map `755` across `37.5%..200%`. | Duplicate outfits share 1 `PlayerMeshCache` slot (`<= 128` active); `0` `FreeList` leaks after fence retirement; World Map stays `<= 16 MiB` RAM. | Per-change (`make check`) |

---

#### 8.5.1 Traceability Bridge: Engine Matrix (`E-01..E-22`) ↔ Gameplay Matrix (`T-01..T-18`)

| Gameplay Compliance Tests (`RUNESCAPE_2009_GAME_DESIGN_SPEC.md` §8.6) | Primary Engine Dependencies Verified By | First Milestone Passing |
| :--- | :--- | :--- |
| **`T-05`** (Tick Order/PID), **`T-09`** (Pathing/Safespots), **`T-11`** (GPI/GNI/Rebuild) | `E-01`, `E-02`, `E-09`, `E-10`, `E-17`, `E-21` | **M2** |
| **`T-12`** (2009 UI/Notes/Friends/Clan/Spellbook Filters) | `E-04`, `E-06`, `E-07`, `E-15`, `E-21`, `E-22` | **M4** (Audio track 500th emote in **M8**) |
| **`T-01`** (XP Table), **`T-07`** (Anti-Dupe/Session Lock) | `E-08`, `E-11`, `E-12`, `E-14`, `E-21` | **M5** (Full GE cancel+match in **M7**) |
| **`T-02`**, **`T-03`**, **`T-04`**, **`T-10`**, **`T-13`**, **`T-14`**, **`T-15`** (Combat, Claws, Curses, Cannon, Death/BoB, Ava's/Recoil/Obsidian) | `E-08`, `E-11`, `E-12`, `E-17`, `E-22` | **M6** |
| **`T-06`** (GE ±5%), **`T-08`** (Farming), **`T-16`** (Potions/Stews/Iron), **`T-18`** (Patches/Guilds) | `E-12`, `E-14`, `E-16`, `E-17` | **M7** |
| **`T-17`** (Revenants, Ditch/Levers, Brawlers) + Full **18/18** Regression | `E-13`, `E-15`, `E-16`, `E-17`, `E-18`, `E-19`, `E-20`, `E-21`, `E-22` | **M8** → **M9** |

---

### 8.6 Runtime Configuration (`server.toml`, `client.toml`), CLI Flags & Crash-Safe Observability

All three executables share a zero-allocation `std/cli.asm` flag parser + `std/toml.asm` config loader (`std/os/config_dir.asm` for user defaults).

#### 8.6.1 `rs2009-server` Configuration & CLI Flags

- **CLI Flags:** `--config <server.toml>`, `--world-id <1..255>`, `--port <43594>`, `--asset-port <43595>`, `--rpak <game.rpak>`, `--data-dir <path>`, `--headless`, `--seed <hex64>`, `--replay <session.rrec>`, `--record <out.rrec>`, `--hash-out <hashes.txt>`, `--headless-suite <T-01..T-18>`, `--log-format <jsonl|bin>`.
- **`server.toml` Schema:**
  ```toml
  [world]
  id = 1
  members = true
  pvp_world = false
  bounty_hunter = false
  enable_2009_trade_limit = true
  xp_rate = 1

  [network]
  bind_addr = "0.0.0.0"
  game_port = 43594
  asset_port = 43595
  reactor_threads = 2          # clamp(cores/2, 1, 8)
  broker_addr = "127.0.0.1:43599"

  [storage]
  data_dir = "./data"
  checkpoint_ticks = 50        # 30s staggered player save
  compact_ratio_x10 = 20       # 2.0x live size triggers kkv.compact
  ```

#### 8.6.2 `rs2009-client` Configuration & CLI Flags

- **CLI Flags:** `--config <client.toml>`, `--host <ip:port>`, `--asset-host <ip:port>`, `--world <id>`, `--renderer <auto|metal|amd|adreno|vulkan|d3d12|sw|headless>`, `--res <WxH[@scale]>`, `--mode <fixed|resizable|fullscreen>`, `--headless-golden`, `--selftest-<subsystem>`.
- **`client.toml` Schema:** Stored in `config_dir.ensure("rs2009", ...)`:
  ```toml
  [display]
  mode = "resizable"           # fixed (548) | resizable (746) | fullscreen (746)
  width = 1280
  height = 720
  ui_scale = 1.0               # 0.75..2.0 user multiplier over OS backing_scale
  renderer = "auto"
  shadows = "high"             # off | low | high
  water = "high"               # low | high
  roofs = "selective"          # always | selective | never
  fps_cap = 0                  # 0 = VSync / uncapped

  [controls]
  one_button_mouse = false
  smooth_zoom = false          # false = canonical 2009 locked 600.0 zoom
  ctrl_run_qol = false

  [audio]
  music_vol = 200              # 0..255
  sfx_vol = 220
  area_vol = 180
  mono = false
  ```

#### 8.6.3 Structured Telemetry & Crash-Safe Signal/Panic Handler

1. **Structured Telemetry Ring (JSONL + Binary):** `T0_SIM` publishes `TickTelemetry` (`96 B`, `std/ds/seqlock.asm`) and structured events (`TICK_OVERRUN`, `KAHLUA_ERR_FUEL`, `WAL_COMPACT`, `RATE_LIMIT_STRIKE`, `TXN_ROLLBACK`) into a lock-free `SpscRing` drained by a low-priority logger to `stdout` / rotating log file (`--log-format jsonl`).
2. **Crash-Safe Signal / Exception Handler (`common/crash.asm`):**
   - Registers `sigaction` (`SIGSEGV`, `SIGILL`, `SIGBUS`, `SIGABRT`, `SIGFPE`) on Linux/macOS (`SA_SIGINFO` + alternate signal stack via `sigaltstack`) and `SetUnhandledExceptionFilter` on Win64.
   - Using **only async-signal-safe syscalls** (`write` / `fsync` on pre-opened crash FD — zero `malloc`, zero `printf`), writes a compact crash record containing: faulting `RIP`/`PC`, `SP`/`FP`, `world_cycle`, active `player_idx`/`npc_idx`, `VmState.err_kind`, and raw stack-frame return addresses (`<= 32` frames) compatible with offline symbolization via `./defogger --defogger <bin>.defogger --map <bin>.map`.
   - On `rs2009-server`, attempts a best-effort `wal.sync` on `econ.wal` before terminating so no buffered economy transaction is lost.

---
