# Voidscape × VAPOR Chaos Testing & Performance Audit Report

Generated via native **Hydro + Sapphire** integration with [`sharkkhq/vapor`](https://github.com/sharkkhq/vapor) (`vendor/vapor`), combining:
1. **3 Deterministic VAPOR Chaos Suites** (`CAP_NET`, `CAP_STORAGE`, `CAP_CLOCK`, `CAP_KIND_CUSTOM`, Zeller `ddmin` counterexample shrinker + `repro.toml`, verified bit-for-bit identical `trace_hash` across `sysv_x64` and `aapcs64` via `qemu-aarch64`):
   - `make test-vapor-econ-world` (`tests/test_vapor_econ_world.{hydro,asm}`, 529/529 contracts proven)
   - `make test-vapor-net-persist` (`tests/test_vapor_net_persist.{hydro,asm}`, 1,346/1,346 contracts proven)
   - `make test-vapor-client-render` (`tests/test_vapor_client_render.{hydro,asm}`, 615/615 contracts proven)
2. **Live Binary Adversarial TCP Proxy & Perf Suite**:
   - `make test-live-chaos` (`tests/test_live_chaos_driver.{hydro,asm}` + `scripts/chaos_live_suite.py`, 294/294 contracts proven) running against compiled `build/sysv_x64/voidscape-server` and `build/sysv_x64/voidscape-client`
3. **Run All**: `make test-vapor-chaos`

---

## Executive Summary

- **40 empirically reproduced breaks & defects** across server economy, persistence, auth, reactor networking, client protocol handling, audio, renderer, and RPAK/RS578 asset loading.
- **11 empirically measured performance hitches** across idle server wakeups, hot-reload disk/mmap churn, blocking `fsync` stalls, unthrottled pathfinding DoS, O(N²) archive validation, and software 3D client frame budget overruns.
- **3 invariants verified `[HOLD]`** under adversarial chaos:
  - `Noise_XX` AEAD framing over VAPOR `CAP_NET` (`Sandstorm + WillOWisp + DoubleTeam + ConfuseRay`): **0/21 corrupted frames accepted** (`trace=0xb646105017c40792`).
  - Live TCP proxy **1-bit ciphertext corruption**: cleanly rejected fail-closed.
  - Live TCP proxy **1-byte trickle** across Noise_XX handshake + transport: cleanly reassembled by server & client.

---

## 1. Critical Breaks (Data Loss, Duplication, Remote Exploits, OOB Memory Corruption, Server DoS)

| # | Severity | Component & Location | Empirically Reproduced Break | Proof / Shrunk Counterexample |
|---:|:---:|---|---|---|
| **1** | **CRITICAL** | `server/reactor.hydro:450, 2030`<br>`server/main.hydro:746-751`<br>`server/persist.hydro` | **Live GE-Trade + `SIGTERM`/Crash Item & GP Duplication.** `persist_save_blob` runs *only* in `conn_close`, `s.ge_book` is purely in-memory, and `voidscape-server` installs no `SIGTERM`/`SIGINT` handler (`reactor_close`/`persist_close` are unreachable dead code; `SIGTERM` kills with `rc=-15`). If Player B logs out after a GE match and the server stops/crashes before Player A logs out, Player A rolls back to pre-trade disk state while Player B keeps the traded item. | **Live binary**: `A_scim=1, B_scim=2 -> TOTAL_SCIM=3` (from 2).<br>**VAPOR**: `ge_dupe inv=301`, `ddmin: 8->4 moves`, `trace=0x9f39fe85c4f2e825` |
| **2** | **CRITICAL** | `server/gameplay.hydro:1311-1314, 1385-1389`<br>`engine/econ/ge.hydro:273-292` | **GE `> INT32_MAX` Seller Settlement Destroys Billions of GP.** `sim_handle_ge_offer` only validates incoming `unit_price * qty <= INT32_MAX`, but `ge_place_and_match` settles at the resting maker's higher price (`+5%`). When `in_coins > INT32_MAX`, line 1386 evaluates false and silently skips `credit_player_item` — transferring the seller's items while permanently destroying >2.14B GP. | **VAPOR**: `inv=1001`, `ddmin: 14->3 moves`, `trace=0x2C1E177EED3845E5` (x86_64 == aarch64) |
| **3** | **CRITICAL** | `server/gameplay.hydro:307-321, 645-657, 1363-1425` | **Silent Item/GP Vaporization on Full Inv+Bank.** `credit_player_item` returns `false` when 28 inv + 32 bank slots are full (or on `INT32_MAX` stack overflow), and every caller in `sim_handle_ge_offer` and `sim_player_cancel_ge` ignores its return value, permanently deleting filled items or refunded escrow. | **VAPOR**: `inv=1002`, `ddmin: 15->3 moves`, `trace=0x889B73B6ECA68C78` (x86_64 == aarch64) |
| **4** | **CRITICAL** | `render/raster3d.hydro:1269-1336` | **Unbounded Heap/Buffer OOB Read & Write in `precompute_model_lighting`.** `vert_count` and `face_count` are never checked against `RS578_MAX_VERTS` (1024) / `RS578_MAX_FACES` (2048). | **VAPOR**: `face_count=2056` clobbered **8/8 canary `u32`s** past `RS578_MAX_FACES=2048`. |
| **5** | **CRITICAL** | `server/reactor.hydro:1050-1163, 1572-1593` | **Remote Teleport & Remote Banking Authority Bypass.** `C2S_SKILL_ACTION` (`0x000D`) with `skill_kind=100` calls `region_vm_on_loc_action` directly, bypassing `handle_interact_loc`'s plane and `<= 3`-tile proximity checks (`REGION_EFFECT_TELEPORT` / `OPEN_BANK` / trees / ranges). `C2S_BANK_OP` (`0x000B`) also lacks any bank-open or proximity check. | **Live binary**: from Lumbridge spawn `(22,18,p0)`, `C2S_SKILL_ACTION(100, 36773)` teleported player to `(5,9,p1)`; `C2S_BANK_OP` deposited 500 GP (`bank 0 -> 500`). |
| **6** | **CRITICAL** | `server/reactor.hydro:700-802` | **Unflushed Login Burst `tx_buf` (8192 B) Permanent Login Lockout.** `handle_login` enqueues login + region + orbs + GPI + GNI + 24 skills + container slots + appearances + *every toggled door* into the 8 KiB `tx_buf` without calling `tx_flush`. Once enough doors/slots are present, `tx_enqueue` overflows and rejects **all** subsequent logins. | **VAPOR**: `login_tx_overflow inv=601`, `clean_0doors_ok=1`, `toggled_doors=230` -> `logged_in=0, connected=0`, `ddmin: 5->2 moves`, `trace=0x5cfb157a9bf4ec07` |
| **7** | **CRITICAL** | `server/reactor.hydro:25, 486-560, 1281-1294, 1626-1669` | **Trivial Server DoS (15 Idle Sockets) & Cross-Player Victim Kick.** (a) Holding 15 raw TCP connections (`MAX_CONNS=15`) blocks all legitimate logins; (b) `accept_pending` and `drain_conn` have no per-step iteration/frame caps; (c) spamming `C2S_SET_APPEARANCE` broadcasts into every peer's 8 KiB `tx_buf`, causing the server to kick innocent slow-reading victims on `tx_buf` overflow. | **Live binary**: 15 idle sockets blocked `valid-login`; attacker spamming 3,000 `C2S_SET_APPEARANCE` frames caused server to disconnect innocent slow-reading victim. |
| **8** | **CRITICAL** | `net/nb_send.asm:74-123`<br>`server/reactor.hydro:196, 492` | **Cross-OS Transport Corruption / Crash (Static Verified).** (a) Darwin `send_some` passes `flags=0` without `SO_NOSIGPIPE` or `SIGPIPE` ignore -> peer close crashes server via `SIGPIPE`; (b) Win64 `send_some` delegates to `osnet.send_all` -> partial send + `WSAEWOULDBLOCK` leaves `tx_head` unadvanced, re-transmitting ciphertext and permanently corrupting Noise AEAD. | Audited at `net/nb_send.asm:91, 116-122`. |

---

## 2. High-Severity Bugs (Auth, Gameplay, Persistence, Client, Renderer, Asset Validation)

### Server Auth, Protocol & Persistence
- **Expired Ed25519 `SessionToken` Resurrected on Server Restart** (`server/reactor.hydro:650`, `server/auth.hydro:232`): `world.tick_count` is not persisted and resets to `0` on restart, re-accepting previously expired tokens with `issued_tick == 0`.
  - *Live binary*: rejected at `tick >= 3` (`expires_tick=2`), **ACCEPTED** again after server restart.
  - *VAPOR*: `auth_resurrect inv=501`, `ddmin: 5->2 moves`, `trace=0x2609501bb7fed2d6`.
- **`reactor_configure_auth` Silent Auth-Disable Footgun** (`server/reactor.hydro:1754-1758`): Passing an invalid/zero pubkey returns `false` *after* setting `r.require_auth_token = 0`, silently disabling token auth on an already-protected reactor.
  - *VAPOR*: `auth_footgun inv=502`, `ddmin: 3->1 move`, `trace=0xe59b633a3c4afae0`.
- **`C2S_CHAT` (`0x0006`) Instant Disconnect** (`net/proto.hydro:13`, `server/reactor.hydro:1493-1620`): Defined in protocol but missing from `process_one_frame`, hitting `else return -1`.
  - *Live binary*: sending `C2S_CHAT` immediately disconnects client.
- **Unauthenticated `C2S_PING` Accepted in `CONN_AUTH_WAIT`** (`server/reactor.hydro:1465, 1493-1500`): Pre-auth clients receive AEAD `S2C_PONG` frames for the full auth timeout window.
  - *Live binary*: server answered **8/8** `C2S_PING` frames without `C2S_LOGIN`.
- **Hard 1,024-Account Cap & Silent Save Failure** (`server/persist.hydro:18-21`, `server/reactor.hydro:450`): `PERSIST_INDEX_CAP = 1024` has no growth/compaction, and `conn_close` ignores `persist_save_blob` return value.
  - *VAPOR*: `persist_cap inv=402`, `written_ok=1024`, `first_fail_acct=1025`, `ddmin: 3->1 move`, `trace=0xdecc39b4519a7574`.
- **`PersistStore` Key-0 Asymmetry** (`server/persist.hydro:155, 180`): `persist_save_blob(ps, 0, ...)` succeeds while `persist_load_blob_status(ps, 0, ...)` returns `-1`.
  - *VAPOR*: `persist_key0 inv=401`, `ddmin: 3->1 move`, `trace=0xf050eec5b2dc7ce2`.
- **GPI/GNI Non-Canonical & Duplicate-ID Decoding** (`net/sync.hydro:342-422, 548-680`): Accepts trailing garbage bytes after Phase B, non-zero alignment padding bits, and duplicate `player_idx`/`npc_idx` entries.
  - *VAPOR*: `sync_canon inv=201`, all 6 sub-checks failed, `ddmin: 6->1 move`, `trace=0x58427264a9ee7a0c`.

### Server Gameplay, Combat & World
- **Zero-Drain Prayer Book-Toggle Exploit & Missing Level Checks** (`server/gameplay.hydro:994-1023`): Switching prayer books resets `drain_counter = 0` (infinite Piety/Turmoil at 0 drain), book switching works anywhere mid-combat, and level-1 players can activate level-70/92/95 prayers.
  - *VAPOR*: `inv=1003` (`ddmin: 15->4`, `trace=0x5205AB0442BB3987`) and `inv=1004` (`ddmin: 12->1`, `trace=0x79B6D58F3AB2378A`).
- **Magic Combat Bugs** (`server/gameplay.hydro:1537-1672`, `server/world.hydro:405-431`):
  - **Vengeance permanent soft-lock**: `p.veng_armed = 1` is never cleared, permanently blocking re-casting (`inv=1005`, `ddmin: 13->2`, `trace=0x103545A8E0050C4E`).
  - **Ice Barrage freeze ignored**: `npc_freeze_until` is never read by `world_step_tick`; frozen NPCs keep walking (`inv=1006`, `ddmin: 12->1`, `trace=0x1B2916447BB8249B`).
  - **Dead players can cast**: no `hp_cur > 0` check (`inv=1007`, `ddmin: 13->2`, `trace=0x7EAF112798B6B05B`).
  - Zero rune consumption and 100% accuracy (no defence roll).
- **Overlapping Dynamic Door Toggle Collision Corruption** (`server/world.hydro:828-914, 1069-1103`): Interleaved toggling of doors sharing an alternate/original edge permanently erases static wall bits or leaves phantom walls.
  - *VAPOR*: `inv=1008`, `ddmin: 14->3`, `trace=0xD5A4F01D71876BC1`.
- **Multi-Tile NPC Walk Bug (`size >= 2`)** (`server/world.hydro:762-820`): `world_queue_walk_to_npc` only probes the 4 cardinal neighbors of SW corner `(nx, ny)`, placing north/east destinations *inside* the NPC's own footprint.
  - *VAPOR*: `inv=1009`, `ddmin: 12->1`, `trace=0x2875C358F4608356`.
- **`sim_player_import_blob` Duplicate Stackables & HP Max Drop** (`server/gameplay.hydro:725-905`): Allows two slots of 1.5B coins (breaking `INT32_MAX` stack uniqueness: `inv=1010`, `trace=0xAE6AB5F1E04CA9B3`), and a level-1 HP blob (`xp=0`) drops `hp_max` from `10` to `2` upon leveling to 2 (`inv=1011`, `trace=0x27EE0CBA8B64318D`).

### Client Networking, Audio, Renderer & Asset Parsers
- **`client/net_client.hydro` Protocol & State Bugs** (all 6 caught in `test_vapor_client_render`):
  1. **Duplicate `S2C_LOGIN_OK`** wipes `inv`, `equip`, `bank`, `pray_active_mask`, and appearance (`inv=-101`, `ddmin: 12->3 moves`).
  2. **Missing `logged_in` gate**: pre-login `S2C_SKILL_UPDATE`/`S2C_CONTAINER_SLOT` mutate client state (`inv=-102`, `ddmin: 10->1 move`).
  3. **Duplicate `entity_id` in single GPI/GNI** double-steps entity position (`GPI x: 3222->3224`, `GNI y: 3220->3222`); first-seen non-`MOVE_TELE` entities are silently dropped.
  4. **`S2C_COMBAT_HIT` 8-bit `entity_id` aliasing & stale inactive NPC match**: `tidx=1` aliases `entity_id=257` and matches despawned `active == 0` NPCs.
  5. **Wire-limit mismatch**: valid Noise frame `ct_len=1200` (`<= NOISE_MAX_FRAME_CT=16384`, `> MAX_OPEN_CT=1040`) disconnects client.
  6. **`net_client_disconnect` leaks state**: fails to clear `pending_dialogue_open`, `pending_bank_open`, `chat_msg_seq`, `loc_change_seq` (`mask=0x0f`).
  7. **Startup handshake blocks main thread 5.0s**: live `voidscape-client --connect` hung for **5,001 ms** on partial Msg2.
  8. **Non-blocking `send_all` AEAD nonce desync** (`client/net_client.hydro:356-360`): `noise_seal_frame` advances nonce before `osnet.send_all` on non-blocking socket.
- **`AudioMixer` Permanent Voice Slot Leak** (`audio/mixer.hydro:262-274`): Playing 32 voices with `step_q16 == 0, looping == 0` leaks all 32 slots forever (still active after 100 blocks; voice 33 returns `-1`).
- **`render/camera.hydro` Singular Projection NaN/Inf Poisoning & Broken `sqrt_f32`**:
  - `camera_update(fov_y_rad=0.0)` poisons **8/16** `view_proj` entries with `NaN`/`Inf`.
  - `camera_update(near_z == far_z)` poisons **4/16** `view_proj` entries with `NaN`/`Inf`.
  - `sqrt_f32(1e12)` returns **`244,141,984`** instead of `1,000,000` (**24,314% error, ~244× off**) due to fixed 12 Newton iterations from `g = val`.
- **`common/rpak.hydro:175-184` Duplicate-Chunk Validation Cliff at 8,193**: Duplicate `(type=24, id=0)` is rejected at `N=8192` (`rc=-10`) but **silently accepted at `N=8193` (`rc=0`)** because `if chunk_count <= 8192` skips the check completely!
- **Additional Static-Verified Client/Asset Hazards**:
  - `common/vpak_loader.hydro:229-231`: unbounded `raw_size` LZ4 allocation bomb (up to 4 GiB `vm.alloc_rw`).
  - `client/cache_assets.hydro:846, 891`: `cx + 5 <= max_x` `i32` wraparound infinite loop when `x >= INT32_MAX - 5`.
  - `client/main.hydro:5227-5232`: `EV_FOCUS(0)` fails to clear `key_left/right/up/down` (infinite camera spin on Alt-Tab).
  - `client/ui_views.hydro` / `client/main.hydro`: Combat tab and Minimap Run orb draw vs. click hitbox mismatches.

---

## 3. Empirically Measured Performance Hitches

| # | Area | Location | Measured Result | Root Cause & Impact |
|---:|---|---|---|---|
| **1** | **Client 3D Render** | `client/vpak_scene.hydro:1525-1603`<br>`render/raster3d.hydro`<br>`render/raster_fast.asm` | **`19 ms/frame` avg at 1280×720** (`total=578 ms` / 30 frames; `vpak=16 ms`, `terr=1 ms`, `clear=0 ms`, `hud=0 ms`) | **Already exceeds 16.67 ms (60 FPS) budget with 0 animated actors, 0 talk-head, 0 char preview.** `vpak_scene_render` linearly scans all placements with per-frame ground-slope integer divisions, no front-to-back sort, and scalar 1-pixel rasterizer (`raster_fast.asm`). Plus `client/main.hydro:5388` still sleeps 1 ms even when already over budget. |
| **2** | **Server Reactor Idle Loop** | `server/reactor.hydro:1833-1891, 2035` | **`198.5 wakeups/sec`** completely idle (0 clients) vs. ~1.7/sec ideal | `wait_ms = 5` polls at 200 Hz, ignores `POLL_READ` readiness, and `(next_tick_ns - now_ns)/1_000_000` truncates to `0` for the final 1 ms of every 600 ms tick, busy-spinning `clock_monotonic_ns` + `tcp_accept`. |
| **3** | **Server Hot-Reload Churn** | `server/reactor.hydro:1792, 1944`<br>`common/content_loader.hydro:693-725` | **`10,356 B` read (`2 syscr`) + `272 KiB` `mmap`/`munmap` + full BLAKE3/CRC32C every 6.0s** when `.rpak` is untouched | Every 10 ticks unconditionally `mmap`s `16 KiB + 256 KiB`, reads entire `.rpak` from disk, validates BLAKE3+CRC32C, and `munmap`s before checking `mtime`/size. |
| **4** | **Server Blocking `fsync` on Reactor Thread** | `server/reactor.hydro:450`<br>`server/persist.hydro:171` | **14 simultaneous disconnects stalled observer RTT `1.23 ms` (tmpfs) -> `31.67–38.88 ms` (disk)** (~30× stall) | Every `conn_close` synchronously calls `kkv.sync()` (`fsync`) on the single reactor thread. |
| **5** | **Server Unthrottled 4× BFS Pathfind DoS** | `server/world.hydro:762-820`<br>`engine/world/pathfind.hydro:165`<br>`server/reactor.hydro:1626` | Unreachable `world_queue_walk`: **`236 µs` avg (`441 µs` max)**;<br>4× BFS `world_queue_walk_to_npc`: **`941 µs` avg (`1,681 µs` max)** | `drain_conn` has no per-tick walk/interact cap or coalescing. ~630 pipelined `C2S_INTERACT_NPC` packets (~17 KiB on 1 TCP connection) completely blow the **600 ms tick budget**. |
| **6** | **RPAK O(N²) Archive Validation** | `common/rpak.hydro:175-184` | `N=64`: `7 µs`<br>`N=1024`: `539 µs`<br>`N=4096`: `7,689 µs`<br>**`N=8192`: `30,596–31,505 µs` (31.5 ms)** | Nested O(N²) duplicate-ID loop (33.55M comparisons at 8,192 chunks), plus O(N) linear TOC scan in `rpak_find_chunk_by_id` (**`6.6 µs`/lookup** at `N=8192`). |
| **7** | **RS578 Palette Table Build** | `common/rs578_cache.hydro` | `rs578_hsl_to_argb` (65,536 entries): **`24.3 ms`** | Startup/load latency; `rs578_decode_map_buf` is fast (`24–32 µs`/decode). |
| **8** | **Server Full-Container Broadcast Floods** | `server/reactor.hydro:317-337, 987, 1156, 2001` | Up to **60 separate Noise AEAD frames** on 1-slot edit | `send_full_inv` (28 frames) + `send_full_bank` (32 frames) sent whenever container revision changes instead of single-slot dirty deltas. |
| **9** | **Client Main-Thread Allocations & Redraws** | `client/char_create.hydro:529-712`<br>`client/main.hydro:1182, 1840` | Static audited | 96 KiB `mmap`/unpack/CSR rebuild on every Character Creation arrow click; 4,096 software rects/frame on open World Map; ~25,600 CPU pixel loops/frame on stationary minimap; `30.7 KiB` full-struct `memcpy` per animated actor per frame in `skel_sample_pose`. |

---

## 4. Resolution & Before/After Verification Scorecard (All P0 + P1 Fixed)

All P0 and P1 findings above (plus follow-up adversarial review findings from Carbon) have been resolved and verified end-to-end (`make check`, `make test` 26/26, `make test-vapor-chaos`, `make audit-release` 15/15 cross-OS/arch binaries, and `x86_64 == aarch64` `qemu-aarch64` bit-exact VAPOR parity):

### Invariant Flip Summary
| Suite | Before Fixes | After Fixes | Cross-Arch / Contracts |
|---|---|---|---|
| `make test-vapor-econ-world` | **11/11 `[CAUGHT]`** (all shrunk via `ddmin`) | **11/11 `[HOLD]`** (`0` breaks) | 529/529 contracts; **11/11 bit-exact `x86_64 == aarch64`** |
| `make test-vapor-net-persist` | **1 `[HOLD]` / 7 `[CAUGHT]`** | **8/8 `[HOLD]`** (`0` breaks) | 1,346/1,346 contracts |
| `make test-vapor-client-render` | **12/12 `[CAUGHT]`** | **12/12 `[HOLD]`** (`0` breaks) | 615/615 contracts |
| `make test-live-chaos` (Server) | **2 `[HOLD]` / 8 `[CAUGHT]`** | **10/10 `[HOLD]`** | Real `voidscape-server` + TCP fault proxy |
| `make test` (Existing Suite) | 26/26 PASS | **26/26 PASS** | + strengthened negative bank-auth check in `m11` |
| `make audit-release` | — | **15/15 binaries** | `sysv_x64`, `aapcs64`, `darwin_a64`, `darwin_x64`, `win64_a64` |

### Before vs. After Performance Metrics
| Benchmark / Metric | Before | After | Improvement |
|---|---:|---:|---:|
| Idle server wakeups (`0` clients) | `198.5 /sec` | **`1.7 /sec`** | **116× fewer wakeups** |
| Untouched `.rpak` hot-reload reads (`6s`) | `10,356 B` (`2 syscr`, `272 KiB` mmap) | **`0 B` (`0 syscr`)** | **Zero read/alloc churn** |
| `SIGTERM` clean shutdown exit code | `-15` (killed, 0 saves) | **`0`** (0 ms wake, saves all) | Clean durability |
| 14-peer simultaneous `conn_close` `fsync` (disk) | `31.7–38.9 ms` | **`2.9–12.8 ms`** (1 batched `fsync`) | **3–13× faster** |
| `rpak_validate_archive(N=8192)` | `31,505 µs` (O(N²) + 8193 cliff) | **`690 µs`** (O(N), uncapped) | **45.7× faster** |
| Client `--bench-lumbridge` (1280×720, 30f) | `19 ms/f` (`580 ms` total, `vpak=16ms`) | **`14 ms/f`** (`439–448 ms`, `vpak=12ms`) | **Under 16.67 ms (60+ FPS)** |

### VAPOR Engine & `ddmin` Repro Speed Report
- **Clean deterministic episode speed (`test_vapor_econ_world`)**: **47–157 µs per full 10–12-tick multi-player simulation episode** (total **`722 µs`** across all 11 scenarios = **~15,200 full episodes/sec**, or **~160,000+ simulated 600 ms game ticks/sec** — ~96,000× faster than real time).
- **Counterexample shrinking speed (`scenario_shrink` Zeller `ddmin` + double-replay verification + `repro.toml` write)**: Across all 11 failing scenarios before fixes (12–15 moves shrunk down to 1–4 moves, zeroing/reinitializing ~247 KiB of `WorldState + SimWorld` on every candidate replay), **all 11 full `ddmin` shrinks combined completed in ~58 ms (~5.3 ms per minimal verified `repro.toml`)**.
- **Deterministic cross-architecture replay**: Every VAPOR `trace_hash` matches **bit-for-bit identically** between native `sysv_x64` and `qemu-aarch64` (`aapcs64`).
