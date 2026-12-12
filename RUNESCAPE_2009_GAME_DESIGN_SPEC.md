# RuneScape 2009 (RS2 HD) — End-to-End Agent-Optimized Game Design Specification

> **Document Purpose:** Complete, deterministic, implementation-ready game design specification modeling **all core and secondary mechanics of December 2009 RuneScape (RS2 HD / RuneTek 5, Revision 550–578, Freeze Date: 22 December 2009)**.
> **Target Audience:** Autonomous AI coding agents and game systems engineers implementing an end-to-end 2009-era RuneScape server, simulation engine, and client.
> **Design Philosophy:** Zero ambiguity, exact mathematical formulas, integer/tick-exact timing (`600 ms` server tick), explicit state machines, canonical TypeScript data schemas, anti-duplication invariants, and concrete verification test cases.

---

## Agent Quick-Reference: Non-Negotiable Era Invariants (December 2009 Freeze)

Before implementing any subsystem, every coding agent MUST enforce these global invariants:

1. **Fixed Deterministic Tick Loop:** `1 tick = 600 ms` (`100 ticks/min`). All gameplay logic executes single-threaded in canonical tick order (Inbound -> NPCs -> Shuffled-PID Players -> Sync -> Flush).
2. **Pre-Constitution Health Scale (`1–99`):** Hitpoints range from `10` to `99` (NOT `100–990` Life Points ×10, which launched 3 March 2010). Prayer Points (`1–99`) and Summoning Points (`1–99`) also use the `1–99` integer scale (with internal fractional drain counters).
3. **24-Skill Roster & Level `99` Cap:** Attack, Strength, Defence, Ranged, Prayer, Magic, Runecrafting, Construction, Hitpoints, Agility, Herblore, Thieving, Crafting, Fletching, Slayer, Hunter, Mining, Smithing, Fishing, Cooking, Firemaking, Woodcutting, Farming, Summoning. Max Total Level = `2,376`. Max XP per skill = `200,000,000` (stored as tenths internally). **NO Dungeoneering** (April 2010).
4. **Combat Level Max `138` (with Summoning):** `Combat = floor(base + max(melee, ranged, magic))` where `base = 0.25 * (Def + HP + floor(Pray/2) + floor(Summ/2))`. Displayed as `X + Y` in PvP/Wilderness/F2P.
5. **Containers & Physical Economy:** `28`-slot Inventory, `11`-slot Equipment (no Aura/Pocket), Bank with `9` tabs and NO placeholders, Coins occupy inventory/bank slots (**NO Money Pouch**), Tools must be worn or carried (**NO Toolbelt**).
6. **Canonical Late-2009 Systems INCLUDED:** RuneTek 5 OpenGL (HD) & Software (SD), Welcome Screen (`378`, **NO Lobby**), June 2009 Run Energy / Rest / Musicians, Feb 2009 non-hostile Random Events, Sep 2009 Dragon Pickaxe / Living Rock Caverns / Choking Ivy / Rocktails / Magic Autocast & `+10%` Damage Staves / Personalised Split-Stock Shops, Oct 2009 High-Level Herblore (Extremes, Overloads, Super Antifire, Recover Special) & Ardougne Diary, Nov 2009 Elemental Surge Spells, Dec 3, 2009 Ancient Curses (*The Temple at Senntisten*), Dec 8, 2009 Kuradal's Dungeon, Dec 15, 2009 *Blood Runs Deep*, Summoning, Grand Exchange (`±5%` guide band + 4h buy limits), Item Lending, Assist, LootShare/CoinShare, PvP Worlds & Bounty Hunter Worlds (EP/Hotzones), 7 Achievement Diaries (Easy/Medium/Hard only), Soul Wars, Mobilising Armies, Stealing Creation, Fist of Guthix.
7. **Post-2009 Systems STRICTLY EXCLUDED:** Constitution ×10, Dungeoneering & Chaotics, Lobby (Mar 2010), DirectX renderer (May 2010), Elite Diaries & Elite Clues/Celtic Knots (2010), Dragon Defender (Dec 2010), Staff of Light & Korasi's Sword (2010), Nomad's Requiem (Jan 2010), Nex (2011), Toolbelt & Money Pouch (2011), Clan Citadels (2011), Lodestones (2012), Bonfires/Runespan/EoC/Action Bar (2012), NIS (2013), Venom/OSRS Rooftops (2014+).

---

## Master Table of Contents

- **Section 1: Core Engine, World Architecture, Tick Loop, Movement, Pathfinding, Run Energy, Queues & Entity Lifecycle**
  - `1.1` Canonical Era Definition & Feature Boundary Matrix
  - `1.2` Server Game Loop (600ms Tick) & PID Ordering
  - `1.3` World Coordinate, Spatial Architecture, Dynamic Regions & 32-bit Tile Collision Bitmasks
  - `1.4` Movement, Smart BFS Pathfinding, NPC Dumb Pathfinding, Following & Traversals
  - `1.5` Run Energy, Weight & June 2009 Rest/Musician System
  - `1.6` Action Queues (RuneScript Priorities), Timers, Stalls & Logout Timers
  - `1.7` Random Events (Post-25 Feb 2009 System)
- **Section 2: Combat System, Mathematical Formulas, Equipment Bonuses, Special Attacks, Status Effects, Death & 2009 PvP/BH Systems**
  - `2.1` Combat Level Formula (2009 Era, Max 138) & `X+Y` Display Rules
  - `2.2` Combat Triangle, Attack Styles & XP Formulas
  - `2.3` Exact Accuracy & Max Hit Formulas (Melee, Ranged, Magic, Sets, Bolts, Spirit Shields)
  - `2.4` Attack Speeds, Ranges, Projectile Delays, Food/Potion Delays & Life-Saving Jewellery
  - `2.5` Targeting, Single-Way vs Multi-Way Combat & NPC Aggression/Tolerance
  - `2.6` Special Attack System (incl. Dragon Claws 4-Hit Algorithm & Iconic 2009 Specs)
  - `2.7` Status Effects (Poison/Disease, Dragonfire/Super Antifire, Freezes, Teleblock, Stat Drain/Overloads)
  - `2.8` Death, Skulling, 2009 Gravestones & PvP / Bounty Hunter Worlds (Brackets, EP, Hotzones, Drops, Brawling Gloves)
  - `2.9` Dwarf Multicannon, God Books, Ava's Devices, Ring of Recoil & Passive Gear (Obsidian/Berserker, Regen Bracelet, Fremennik/BA, Charos, Amulet of Nature)
- **Section 3: Prayer, Ancient Curses, Magic Spellbooks & Summoning**
  - `3.1` Prayer System Core (Drain Engine, Quick-Prayers, Altars, Potions, Bones/Gilded Altar/Ectofuntus)
  - `3.2` Standard Prayer Book (All 27 Prayers, Levels 1–70)
  - `3.3` Ancient Curses (Dec 3, 2009 Launch Spec — All 20 Curses, Levels 50–95: Turmoil, Soul Split, Deflects, Sap/Leech)
  - `3.4` Magic System & Spellbooks (Standard incl. Surges, Ancient incl. Miasmics, Lunar 2009 39-Spell Roster)
  - `3.5` Summoning System (Charms, Shards, Pouches, Scrolls, Points, Spirit Helmets, BoBs, Healers, Titans)
  - `3.6` Pets System (Cats, Hellcats, Spicy Stews & 2008–2009 Summoning Pets)
- **Section 4: Skill Progression Core & All Non-Combat Skills (24-Skill Roster)**
  - `4.1` Universal Skill Progression System (Exact XP Formula, Boosts, Skillcapes, `stat_random`)
  - `4.2` Gathering Skills (Mining + LRC, Woodcutting + Ivy, Fishing + Rocktails, Hunter + Puro-Puro)
  - `4.3` Artisan Skills (Smithing, Crafting, Fletching, Cooking, Firemaking + Beacons, Herblore + Brews/Restores/Oct 2009 Overloads, Runecrafting + ZMI/Abyss, Construction/POH, Barbarian Training)
  - `4.4` Support Skills (Agility + Advanced Courses, Thieving + Pyramid Plunder/Sorceress's Garden, Slayer + Kuradal, Farming Clocks & Complete Dec 2009 Patch Inventory, Managing Miscellania)
- **Section 5: Items, Containers, Banking, Grand Exchange, Trade, Lending, Shops & Economy Architecture**
  - `5.1` Item Definition Schema, Stack Guards, Degradation/Charges & Ground Item Lifecycle
  - `5.2` Container Systems (28-Slot Inventory, 11-Slot Equipment, Dec 2009 Bank Tabs & PIN)
  - `5.3` Grand Exchange Engine (`±5%` Guide Price Band, Price-Time Matching, 4h Buy Limits, VWAP Update)
  - `5.4` Player-to-Player Trade, 2009 Free Trade Limit (w/ Config Flag), Item Lending & Assist System
  - `5.5` LootShare, CoinShare, 2009 Personalised Split-Stock NPC Shops & Collection Box
  - `5.6` Anti-Duplication & Atomic Economy Invariants
- **Section 6: NPC Architecture, AI, Drop Table Engine, Charm Drops & 2009 Boss Encounter State Machines**
  - `6.1` NPC Entity Schema, 7-State AI Machine, Multi-Tile SW-Anchor Geometry & Damage Ownership
  - `6.2` 4-Layer Drop Table Engine (Always, Main, 2009 RDT/Gem/Mega-Rare + RoW, Charms, Tertiary)
  - `6.3` Major 2009 Boss State Machines & Wilderness Revenants (GWD ×4, Corporeal Beast, Tormented Demons, Fight Cave/Jad, DKs, KQ, Barrows, KBD, Chaos Elemental, Giant Mole, Bork, Slayer Monsters, Roaming Wilderness Revenants)
- **Section 7: Quest Engine, Achievement Diaries, 2009 Minigames, D&Ds, Treasure Trails, World Regions & Transportation**
  - `7.1` Quest & World-State Engine (`Varps`, `Varbits`, `Varcs`, Multi-Loc/Multi-NPC Morphs, Dialogues, Cutscenes, Landmark Unlocks, *Unstable Foundations* Onboarding)
  - `7.2` Achievement Diaries (7 Regions in Dec 2009, Easy/Medium/Hard Only)
  - `7.3` Major & Secondary 2009 Minigames (Soul Wars, Castle Wars, Pest Control, BA, Stealing Creation, Mobilising Armies, FoG, Duel Arena + 13 Secondary)
  - `7.4` Treasure Trails (L1–L3 Only) & Distractions and Diversions (2008–2009 Roster)
  - `7.5` World Map Regions, Transportation Network, Chaos Tunnels, 2009 Skill Guilds & Wilderness Ditch/Levers
- **Section 8: Client/UI/UX, Social Systems, Audio/Visual Presentation, Networking/Sync Architecture, Canonical Data Schemas & Agent Verification Matrix**
  - `8.1` RS2 HD Client & Interface Layout (Welcome Screen, RuneTek 5, Minimap Orbs, 14-Tab Panel, Chatbox, Context Menu, Hit Splats)
  - `8.2` Social & Community Systems (Friends/Ignore, Friends-List-Backed Clan Chat, Appearance Masking, Report Abuse)
  - `8.3` Audio & Animation Layering (`Seq`, `SpotAnim`, `ForceMovement`, SFX, Music Tracks)
  - `8.4` Technical Architecture & Networking Blueprint (Authoritative Server, GPI/GNI Delta Sync, `104×104` Scene Streaming, Persistence)
  - `8.5` Canonical Data Schemas (Strict TypeScript Interfaces — Complete End-to-End Wiring)
  - `8.6` Agent Implementation & Verification Test Matrix (`T-01` through `T-18`)

---

## Cross-System Dependency DAG (Recommended Agent Build Order)

```text
Layer 0 [Foundations]    : WorldTile, 32-bit ClipFlags, 600ms Tick Loop, PID Shuffler, Varps/Varbits
         │
Layer 1 [Spatial & Sync] : 64x64 Regions, 8x8 Zones, Dynamic Regions, Smart BFS + NPC Dumb Pathfinding, GPI/GNI Sync
         │
Layer 2 [Entities & Core]: PlayerEntity, NpcEntity, Action Queues (WEAK/NORMAL/STRONG/SOFT), Timers, Run Energy/Rest
         │
Layer 3 [Items & Prog.]  : ItemDef, Atomic Containers (Inv/Equip/Bank/BoB), Ground Items, 24-Skill XP Engine & stat_random
         │
Layer 4 [Combat Systems] : Combat Math Kernel, Styles, Attack Speeds, Status Effects, Special Attacks, Death/Gravestones
         │
Layer 5 [Support Magic]  : Prayer & Ancient Curses Drain Engine, 3 Magic Spellbooks, Summoning Familiars & Scrolls
         │
Layer 6 [Economy & AI]   : GE Order Matching Engine, Trade/Lending/Assist, Split-Stock Shops, NPC AI & 4-Layer Drop Tables
         │
Layer 7 [Content Layers] : 24 Skills Content, 2009 Boss State Machines, Quest Engine, 7 Diaries, Minigames, D&Ds, PvP/BH Worlds
         │
Layer 8 [Client & Social]: RuneTek 5 UI/Orbs/14-Tab HUD, Clan Chat (LootShare/CoinShare), Audio/Anim Masks, Verification Suite
```

---

## Section 1: Core Engine, World Architecture, Tick Loop, Movement, Pathfinding, Run Energy, Queues & Entity Lifecycle

**Canonical Target:** RuneScape 2 (RS2 HD) — **December 2009 Snapshot** (Build/Revision **550–578**; canonical freeze: **rev 578, 22 December 2009**).

---

### 1.1 Canonical Era Definition & Feature Boundary Matrix

The engine strictly models **December 2009 RS2 HD**. All formulas, packet semantics, stat scales, and systems MUST obey this temporal boundary.

| System / Mechanic | Status | Canonical Dec 2009 Specification | Excluded Post-2009 Feature (DO NOT IMPLEMENT) |
|---|---|---|---|
| **Tick Rate** | **IN** | Fixed `600 ms` (`1.6667 Hz`) server cycle; `20 ms` (`50 Hz`) client rendering cycle. | Any sub-tick / variable tick rate. |
| **Client Engine** | **IN** | RS2 HD / RuneTek 5 (OpenGL HD & Software SD; Fixed/Resizable/Fullscreen modes, rev 550–578; DirectX added May 2010 — excluded). | NXT, HTML5, RuneTek 6+. |
| **Health Scale** | **IN** | **Hitpoints (1–99)**, integer damage rolls (`0..maxHit`). Natural regen `1 HP / 60s` (`100` ticks). | **Constitution / Life Points ×10** (released 3 March 2010, rev 593). |
| **Skills Cap & Roster** | **IN** | 24 skills (Attack through Summoning), max level `99` (`13,034,431` XP), max total `2,376`. | **Dungeoneering** (April 2010), Divination, Invention, Archaeology, Necromancy, 120 skill caps. |
| **Run Energy & Rest** | **IN** | **9 June 2009 Run Energy Upgrade**: Agility-scaled drain & passive regen, **Rest** mode anywhere, **Musicians** (boosted energy + HP regen), doubled potion/food restores, Agility disabled on F2P worlds. | Post-2010 Rest animations/microtransactions; OSRS Stamina potions (2014). |
| **Random Events** | **IN** | **25 Feb 2009 Overhaul**: non-hostile, universal accrual across all activities, **Random Event Gift Box** reward selector, dismissible/optional interaction, retired hostile randoms (Evil Chicken, River Troll, Tree Spirit, Swarm, Shade, Zombie, Rock Golem, Ent, Whirlpool, Broken Tools). | Complete removal of random events (Oct 2012); pre-2009 hostile randoms & breaking axes/pickaxes. |
| **Inventory & Currency** | **IN** | 28-slot inventory; coins occupy an inventory/bank slot; tools (axe, pickaxe, tinderbox, spade, etc.) must be equipped or in inventory. | **Money Pouch** (Dec 2011), **Toolbelt** (Nov 2011). |
| **Teleportation** | **IN** | Spellbooks (Standard, Ancient, Lunar), Home Teleport (30-min cooldown, Lumbridge only), jewellery, tablets, fairy rings, spirit trees, gnome gliders, charter ships, canoes. | **Lodestone Network** (Feb 2012). |
| **Combat System** | **IN** | Classic RS2 tick-based combat, Special Attack bar (`0–100%`), Summoning familiars, Ancient Curses (released 3 Dec 2009 via *The Temple at Senntisten*). | **Evolution of Combat (EoC)** (Nov 2012), abilities, adrenaline, action bars. |
| **Economy / Trade / PvP** | **IN** | Grand Exchange (Nov 2007), Price-checker (Feb 2009), Lending system (July 2008), PvP Worlds & Bounty Hunter Worlds (no free-trade Wilderness PKing in Dec 2009; configurable server flag if free-trade override desired). | Free Trade & Wilderness return (Feb 2011). |
| **Entity Capacity** | **IN** | Max `2,048` players (`index 1..2047`, `0` reserved null), max `32,768` NPCs (`index 0..32767`). | Expanded indices. |

---

### 1.2 Server Game Loop (600ms Tick)

The world state advances atomically on a fixed **`600 ms`** (`600,000,000 ns`) heartbeat (`worldCycle: uint64`). All gameplay state mutations are strictly deterministic and single-threaded within the tick logic phase; network I/O and packet serialization may be offloaded to worker threads outside the logic critical section.

#### 1.2.1 Tick Timing & Drift Correction
```pseudo
CONST TICK_NS = 600_000_000

loop:
    t_start = monotonic_now_ns()
    world.cycle += 1
    execute_world_tick(world.cycle)
    elapsed = monotonic_now_ns() - t_start
    if elapsed < TICK_NS:
        sleep_ns(TICK_NS - elapsed)
    else:
        log_warn("Tick overrun", cycle=world.cycle, elapsed_ms=elapsed/1e6)
```

#### 1.2.2 Exact Per-Tick Execution Pipeline (Canonical Order)

Order of execution within `execute_world_tick(cycle)` is load-bearing for combat PID, prayer flicking, tick manipulation, and queue/timer interaction:

| Phase | Sub-stage | Execution Semantics & Ordering Rules |
|---|---|---|
| **1. World Pre-Tick & Network Ingress** | 1a. Login Queue Drain | Admit pending authenticated sessions (capped per tick, e.g. `<= 50/tick`), assign lowest free `playerIndex` (`1..2047`), place in spatial zone, fire `on_login` scripts, send initial `RebuildNormal` / `RebuildRegion` + `PlayerInfo` init. |
| | 1b. Inbound Packet Decode | For each active player (in PID order), drain decoded inbound packets received since previous tick (capped per-tick per-opcode, e.g., max `10` packets/tick to prevent flooding). Movement clicks overwrite current route queue; interface/entity clicks enqueue interaction targets or trigger immediate scripts. |
| | 1c. World Timers & Region Maintenance | Tick global world scripts, weather/farming real-time clock checks, ground item lifecycle timers (private→public transition, despawn), temporary world object (Loc) respawn/despawn timers, dynamic instance GC. |
| **2. NPC Processing** | *Iterated in ascending `npcIndex` (`0..32767`)* | For each active NPC: |
| | 2a. Delay / Respawn Check | If dead/respawning, decrement `respawnTimer`; respawn at `spawnTile` on `0`. If `delay > 0`, decrement `delay`; if resumed from delay, continue paused script. |
| | 2b. NPC Soft Timers | Decrement active soft timer (NPCs have max **1** timer slot, e.g., poison OR fishing spot move). Execute on `0`. |
| | 2c. NPC Queue | Process NPC script queue (single priority tier). |
| | 2d. NPC AI & Combat | Evaluate aggro scan (if aggressive & not in combat), retreat/leash (`maxRange` / `wanderRange`), combat target validation, attack timer decrement, hit roll & strong-queue damage onto target. |
| | 2e. NPC Movement | Process path queue (1 tile/tick; NPCs do not run unless explicitly scripted with `moveSpeed = 2`), update tile occupancy/zone membership, compute facing direction. |
| | 2f. NPC Stat Regen | Engine-driven periodic stat restore (1 point every `100` ticks / 60s for boosted/drained stats and HP). |
| **3. Player Processing** | *Iterated in shuffled **PID** order (see §1.2.3)* | For each active player: |
| | 3a. Logout / Disconnect Check | Process pending logout requests (blocked if `combatTimer > 0` or `delay > 0` or modal lock); enforce 60s (`100` ticks) X-log timeout and 5-min (`500` ticks) idle timeout. |
| | 3b. Delay Decrement | If `delay > 0`, decrement `delay`. If `delay` reaches `0`, resume suspended script (does not process other queue items until next pass). |
| | 3c. Player Queue Processing | Execute `STRONG` / `NORMAL` / `WEAK` / `SOFT` queued scripts (see §1.6.1). Note: **Player queues run BEFORE player timers**. |
| | 3d. Player Timers | Tick down **Soft Timers** (always execute at `0`: prayer drain, stat/HP regen, vengeance, freeze/TB immunity) and **Normal Timers** (halt at `0` if modal interface open or delayed: poison, antifire, cannon, farming). Newly registered timers migrate from `pendingTimers` to `activeTimers` *after* this step (never fire on registration tick). |
| | 3e. Interaction & Movement | Evaluate active entity/object/ground-item interaction (`opNpc`, `opLoc`, `opPlayer`, `opObj`). If in reach, execute interaction; else step along movement queue (`1` tile walk or `2` tiles run), deduct run energy or apply passive/rest/musician regen, re-evaluate interaction upon arrival (allowing same-tick interaction when reaching target). |
| | 3f. Combat & Area Triggers | Process player combat attack cycle if target engaged, then process **Area Queue** (multiway combat flag, wilderness level, music unlock, safe-zone check, random event suppression). |
| | 3g. Client Activity & Energy Sync | Update run energy varp/packet if integer `%` changed, check weight delta, update map rebuild flag if player crossed into outer 2-zone boundary of `104×104` build area. |
| **4. Entity Synchronization** | 4a. Zone Updates | Build per-zone delta packets (`ObjAdd`, `ObjDel`, `ObjCount`, `LocAddChange`, `LocDel`, `MapProjAnim`, `MapAnim`, `SoundArea`) for all dirty `8×8` zones within each player's `104×104` viewport. |
| | 4b. GPI (Global Player Info) | Serialize `PlayerInfo` (`GPI` bit-packed packet for rev 550–578): active players in `15`-tile radius (max `255` local players), inactive player position deltas (18-bit/30-bit hashes), and update mask blocks (animation, graphic, hit1, hit2, face entity, face tile, chat, appearance, exact move, move speed). |
| | 4c. GNI (Global NPC Info) | Serialize `NpcInfo` packet: local NPCs within `15`-tile radius (max `255` local NPCs), movement deltas, spawn/despawn, and update mask blocks. |
| **5. Outbound Flush & Reset** | 5a. Network Flush | Flush all queued outbound packets to TCP sockets. |
| | 5b. Transient Flag Reset | Clear all entity update mask bitflags, teleport flags, hit splat buffers, `movedThisTick` flags, and dirty zone event lists. |
| | 5c. Logout Finalization | Remove finalized logged-out players from world, save player profile asynchronously to DB, release `playerIndex`. |

#### 1.2.3 Player Identification (PID) Ordering
- Each player has a slot index `1..2047`.
- Processing order determines tie-breaking when two players act on the same tick (e.g., PvP hits, picking up the same ground item, staking).
- **PID Shuffling:** Every `100–150` ticks (randomized interval, `60–90s`), permute the active player processing order (Fisher-Yates shuffle) to prevent permanent slot-index advantage.

---

### 1.3 World Coordinate & Spatial Architecture

#### 1.3.1 Coordinate Hierarchy
The world is a discrete 3D grid with origin `(0, 0, 0)` at the far south-west.

| Unit | Dimensions (Tiles) | Bit Shift | Formula / Bounds |
|---|---|---|---|
| **Tile (`Coord`)** | `1 × 1` | `0` | `x ∈ [0, 16383]` (14-bit), `y ∈ [0, 16383]` (14-bit), `plane ∈ [0, 3]` (2-bit). Packed 30-bit int: `(plane << 28) | (x << 14) | y`. |
| **Zone (`Chunk`)** | `8 × 8` | `>> 3` | `zoneX = x >> 3`, `zoneY = y >> 3`. Fundamental unit for ground items, dynamic objects, instancing, and scene updates. |
| **Map Region (`MapSquare`)** | `64 × 64` (`8 × 8` zones) | `>> 6` | `regionX = x >> 6`, `regionY = y >> 6`. **`regionId = (regionX << 8) | regionY`**. Cache map files `m<regionX>_<regionY>` (terrain) and `l<regionX>_<regionY>` (objects). |
| **Client Build Area (`Scene`)** | `104 × 104` (`13 × 13` zones) | — | Centered on player's `baseZone`. Local coords `lx, ly ∈ [0, 103]`. Triggers `RebuildNormal` / `RebuildRegion` when player enters outer `16`-tile border (`lx < 16 || lx >= 88 || ly < 16 || ly >= 88`). |
| **Entity Viewport** | `31 × 31` (`±15` tiles) | — | Max Chebyshev distance `15` tiles for local player/NPC visibility (`|dx| <= 15 && |dy| <= 15`, same `plane`). |

#### 1.3.2 Plane & Bridge Semantics (`plane ∈ {0, 1, 2, 3}`)
- `plane 0`: Ground level (and underground dungeons, which are placed at `y >= 6400` on `plane 0`).
- `plane 1..3`: Upper floors of multi-story buildings.
- **Render Flag `0x2` (Bridge Tile):** If tile `(x, y, 1)` has terrain render flag `0x2` set, objects and collision on `plane 1` are shifted down by 1 plane (`plane - 1`) for physical traversal (e.g., Lumbridge/Falador bridges, Draynor Manor).
- **Render Flag `0x1` (Blocked Terrain):** Unwalkable terrain (water, lava, cliff edges) sets `CollisionFlag.Ground (0x200000)`.

#### 1.3.3 Dynamic / Instanced Regions (`RebuildRegion`)
Used for Player-Owned Houses (POH), quest instances, minigame arenas, and random event realms.

- **Address Space:** Static world occupies `x < 6400`. Dynamic instances are allocated in `x >= 6400` (e.g., `regionX >= 100`), divided into `128 × 128` tile (`16 × 16` zone) slots separated by `64`-tile empty padding so a player's `104 × 104` build area never overlaps an adjacent instance.
- **Chunk Palette Entry (26-bit packed integer):** Each of the `4 × 13 × 13` (`676`) zones in the client's `104 × 104` build area is either empty (`-1`, 1-bit `0`) or populated (`1`-bit `1` followed by 26-bit payload):
  ```
  bit 25..24 : srcPlane    (2 bits: 0..3)
  bit 23..14 : srcZoneX    (10 bits: source x >> 3)
  bit 13..3  : srcZoneY    (11 bits: source y >> 3)
  bit  2..1  : rotation    (2 bits: 0 = 0°, 1 = 90° CW, 2 = 180°, 3 = 270° CW)
  bit  0     : unused / 0  (1 bit)
  ```
  `paletteHash = (srcPlane << 24) | (srcZoneX << 14) | (srcZoneY << 3) | (rotation << 1)`
- **Zone Rotation Transform** for local tile `(lx, ly) ∈ [0..7] × [0..7]` and object of size `(sizeX, sizeY)` with orientation `objRot ∈ [0..3]`:
  - `rot = 0`: `(lx, ly)`
  - `rot = 1 (90° CW)`: `(ly, 7 - lx - (sizeX - 1))`
  - `rot = 2 (180°)`: `(7 - lx - (sizeX - 1), 7 - ly - (sizeY - 1))`
  - `rot = 3 (270° CW)`: `(7 - ly - (sizeY - 1), lx)`
  - New object orientation: `(objRot + rotation) & 0x3`. Collision flags MUST be rebuilt for rotated tiles using the transformed object coordinates and orientations.

#### 1.3.4 Tile Collision Bitmasks (32-bit `uint32` per Tile)

Each tile stores a 32-bit collision bitmask. Walls sit on tile boundaries, so placing/removing a wall mutates **both** adjacent tiles (e.g., `WallNorth` on `(x, y)` AND `WallSouth` on `(x, y + 1)`).

| Bit | Hex Value | Constant Name | Tier / Semantics |
|---|---|---|---|
| `0` | `0x00000001` | `WALL_NORTH_WEST` | **Tier 1 (Walk):** Diagonal corner post/wall on NW edge. |
| `1` | `0x00000002` | `WALL_NORTH` | **Tier 1 (Walk):** Cardinal wall on North edge. |
| `2` | `0x00000004` | `WALL_NORTH_EAST` | **Tier 1 (Walk):** Diagonal corner post/wall on NE edge. |
| `3` | `0x00000008` | `WALL_EAST` | **Tier 1 (Walk):** Cardinal wall on East edge. |
| `4` | `0x00000010` | `WALL_SOUTH_EAST` | **Tier 1 (Walk):** Diagonal corner post/wall on SE edge. |
| `5` | `0x00000020` | `WALL_SOUTH` | **Tier 1 (Walk):** Cardinal wall on South edge. |
| `6` | `0x00000040` | `WALL_SOUTH_WEST` | **Tier 1 (Walk):** Diagonal corner post/wall on SW edge. |
| `7` | `0x00000080` | `WALL_WEST` | **Tier 1 (Walk):** Cardinal wall on West edge. |
| `8` | `0x00000100` | `LOC` | **Tier 1 (Walk):** Solid interactive/scenery object (`clipType >= 1`). |
| `9` | `0x00000200` | `WALL_NW_PROJ` | **Tier 2 (Projectile/LoS):** `WALL_NORTH_WEST << 9`. |
| `10` | `0x00000400` | `WALL_N_PROJ` | **Tier 2 (Projectile/LoS):** `WALL_NORTH << 9`. |
| `11` | `0x00000800` | `WALL_NE_PROJ` | **Tier 2 (Projectile/LoS):** `WALL_NORTH_EAST << 9`. |
| `12` | `0x00001000` | `WALL_E_PROJ` | **Tier 2 (Projectile/LoS):** `WALL_EAST << 9`. |
| `13` | `0x00002000` | `WALL_SE_PROJ` | **Tier 2 (Projectile/LoS):** `WALL_SOUTH_EAST << 9`. |
| `14` | `0x00004000` | `WALL_S_PROJ` | **Tier 2 (Projectile/LoS):** `WALL_SOUTH << 9`. |
| `15` | `0x00008000` | `WALL_SW_PROJ` | **Tier 2 (Projectile/LoS):** `WALL_SOUTH_WEST << 9`. |
| `16` | `0x00010000` | `WALL_W_PROJ` | **Tier 2 (Projectile/LoS):** `WALL_WEST << 9`. |
| `17` | `0x00020000` | `LOC_PROJ` | **Tier 2 (Projectile/LoS):** Solid object blocks projectiles (`blocksProjectile = true`). |
| `18` | `0x00040000` | `GROUND_DECOR` | **Floor:** Ground decoration with `interactType == 1 && clipType == 1`. |
| `19` | `0x00080000` | `NPC` | **Entity:** Tile occupied by a blocking NPC (checked by NPC movement, ignored by players). |
| `20` | `0x00100000` | `PLAYER` | **Entity:** Tile occupied by a blocking entity (e.g., Pest Control Brawler). |
| `21` | `0x00200000` | `GROUND` | **Floor:** Unwalkable terrain (water, lava, void; terrain flag `0x1`). |
| `22..29` | `0x00400000..0x20000000` | `WALL_*_ROUTE_BLOCKER` | **Tier 3 (Route Blocker, rev 550+):** `WALL_* << 22`. Allows pathing *up to* bank booths/counters while blocking walk. |
| `30` | `0x40000000` | `LOC_ROUTE_BLOCKER` | **Tier 3 (Route Blocker, rev 550+):** `LOC << 22`. |
| `31` | `0x80000000` | `ROOF` | **Special:** Indoor roof flag (optional NPC indoor leash). |

##### Composite Traversal Masks (Standard Walk Check into Target Tile)
Let `WALK_BLOCKED = GROUND | GROUND_DECOR | LOC = 0x240100`.
To step **from `(x, y)` to `(x + dx, y + dy)`** (for a `1 × 1` entity):
- **West (`dx=-1, dy=0`):** `(flags[x-1, y] & (WALK_BLOCKED | WALL_EAST)) == 0` → mask `0x240108`
- **East (`dx=+1, dy=0`):** `(flags[x+1, y] & (WALK_BLOCKED | WALL_WEST)) == 0` → mask `0x240180`
- **South (`dx=0, dy=-1`):** `(flags[x, y-1] & (WALK_BLOCKED | WALL_NORTH)) == 0` → mask `0x240102`
- **North (`dx=0, dy=+1`):** `(flags[x, y+1] & (WALK_BLOCKED | WALL_SOUTH)) == 0` → mask `0x240120`
- **Diagonal (`dx, dy ∈ {-1, +1}`):** **3-tile check** — destination `(x+dx, y+dy)` AND both orthogonal intermediate tiles `(x+dx, y)` and `(x, y+dy)` must be unblocked:
  - **SW (`-1, -1`):**
    - `flags[x-1, y-1] & (WALK_BLOCKED | WALL_NORTH | WALL_EAST | WALL_NORTH_EAST) == 0` (`0x24010E`)
    - `flags[x-1, y]   & (WALK_BLOCKED | WALL_EAST) == 0` (`0x240108`)
    - `flags[x, y-1]   & (WALK_BLOCKED | WALL_NORTH) == 0` (`0x240102`)
  - **SE (`+1, -1`):** `flags[x+1, y-1] & 0x240183 == 0` AND East clear AND South clear.
  - **NW (`-1, +1`):** `flags[x-1, y+1] & 0x240138 == 0` AND West clear AND North clear.
  - **NE (`+1, +1`):** `flags[x+1, y+1] & 0x2401E0 == 0` AND East clear AND North clear.
- **Large Entities (`size × size`, anchored at SW tile `(x, y)`):** Every newly entered perimeter tile (and corner tile for diagonals) must pass the corresponding directional mask, plus `NPC` (`0x80000`) for NPC-to-NPC collision.

---

### 1.4 Movement & Pathfinding

#### 1.4.1 Walk vs Run Stepping
- **Walk (`moveSpeed = 1`):** Dequeues `1` tile per tick.
- **Run (`moveSpeed = 2`):** Dequeues up to `2` tiles per tick (`step1`, then `step2`) if `runEnabled && runEnergy >= 1.0` (or `CTRL+click` temporary run toggle).
  - If only `1` step remains in queue, entity moves `1` tile (`walk` visual, still costs 1-tick run drain per §1.5.2).
  - **Intermediate Tile Check:** The server validates collision for `step1` and `step2` independently. Entity logically occupies `step1` transiently (does NOT trigger traps/aggro on `step1` unless explicitly checked, EXCEPT agility/damage floor triggers that inspect traversed tiles), and ends the tick on `step2`.
  - **Interaction Trigger:** If entity arrives adjacent to/in range of its interaction target on `step1` OR `step2`, movement halts and the interaction fires on the **same tick**.

#### 1.4.2 Smart BFS Pathfinding (Player & Smart NPCs)
Used for all player movement clicks (`MoveGameClick`, `MoveMinimapClick`, entity/object clicks) and select smart NPCs (e.g., certain quest/boss NPCs).

- **Search Window:** `128 × 128` tile grid centered on `src = (srcX, srcY)` (`baseX = srcX - 64`, `baseY = srcY - 64`).
- **Queue Buffer:** Circular FIFO array of `4,096` entries (`bufferX[4096]`, `bufferY[4096]`), `directions[128][128]`, `distances[128][128]`.
- **Canonical 8-Direction Expansion Order (EXACT):**
  1. **West** `(-1, 0)`
  2. **East** `(+1, 0)`
  3. **South** `(0, -1)`
  4. **North** `(0, +1)`
  5. **South-West** `(-1, -1)`
  6. **South-East** `(+1, -1)`
  7. **North-West** `(-1, +1)`
  8. **North-East** `(+1, +1)`
  *Because cardinals are expanded before diagonals, BFS naturally produces L-shaped paths with cardinal segments first, then diagonal segments.*
- **Fallback (Unreachable Target):** If the exact destination (or target bounding-box perimeter) is unreachable, scan a `21 × 21` (`±10` tile) box around `(destX, destY)` for the visited tile minimizing `(chebyshevDist, euclideanDistSq, bfsCost)`.
- **25-Checkpoint Turn Limit:** When reconstructing the path back to `src`, only **turn/checkpoint tiles** (where `(dx, dy)` changes) are stored, capped at **`25` checkpoints** (the 25th checkpoint becomes the truncated destination). The server interpolates straight/diagonal 1-tile steps between consecutive checkpoints into the entity's step queue.
- **Object/Wall Interaction Reachability (`surround` / `accessBitmask`):**
  - Standard solid object `(objX, objY, sizeX, sizeY)`: reachable from any **cardinal** adjacent tile (never diagonal) whose shared edge is not blocked by a wall or object `accessBitmask` (4-bit mask: bit 0 = North blocked, bit 1 = East blocked, bit 2 = South blocked, bit 3 = West blocked).
  - Wall/Decoration (`shape ∈ {0..3, 9}`): reachable from the tile on either side of the wall or the wall's own tile depending on `shape` and `rotation`.

#### 1.4.3 Server-Side NPC "Dumb" Pathfinding (Safespotting Geometry)
Standard combat NPCs do **NOT** run BFS. Each tick they execute a greedy 1-step check toward target `(tx, ty)`:

```pseudo
func npc_dumb_step(npc, target):
    dx = sign(target.x - npc.x)   // -1, 0, +1
    dy = sign(target.y - npc.y)   // -1, 0, +1
    // 1. Try diagonal if both dx != 0 and dy != 0
    if dx != 0 and dy != 0:
        if can_step(npc, dx, dy): return step(dx, dy)
        // 2. Fallback: ALWAYS try East/West (horizontal) BEFORE North/South (vertical)!
        if can_step(npc, dx, 0):  return step(dx, 0)
        if can_step(npc, 0, dy):  return step(0, dy)
        return NO_MOVE  // Safespotted!
    // 3. Pure cardinal
    if dx != 0 and can_step(npc, dx, 0): return step(dx, 0)
    if dy != 0 and can_step(npc, 0, dy): return step(0, dy)
    return NO_MOVE
```
- **Safespotting Consequence:** Because horizontal (`dx`) is prioritized over vertical (`dy`) and the NPC never steps *away* from the target to route around an obstacle, placing a solid tile directly East/West or North/South of the NPC's SW anchor traps it indefinitely.
- **Collision with Other NPCs:** NPCs check `CollisionFlag.NPC (0x80000)` on destination tiles, so NPCs block each other (except on tiles where they are already overlapping).

#### 1.4.4 Entity-Following, Combat Pathing & Under-Entity Stepping
| Mode | Pathing Rule |
|---|---|
| **Follow (`opPlayer` Follow)** | Targets the leader's **previous tick's trailing tile** (`leader.lastTile`), NOT the leader's current tile. If two players follow each other, they continuously orbit ("dancing"). |
| **Melee Combat Pathing** | Targets the nearest **cardinal** adjacent tile to the target's bounding box. Diagonal adjacency is **invalid** for 1-tile melee attacks (halberds/2-tile weapons allow 2-tile cardinal & diagonal with LoS). |
| **Under-Entity Stepping (Same Tile)** | If an attacker stands on the exact same tile as their target (`dx == 0 && dy == 0`):<br>• **Player attacking NPC/Player:** Cannot attack while underneath; steps to an unblocked cardinal tile in priority order **West → East → South → North** (1-tick delay if frozen/unable to move).<br>• **NPC attacking Player:** Steps to a random unblocked cardinal tile (`W/E/S/N`) on its tick. |
| **Ranged / Magic Pathing** | If `chebyshevDist <= weaponRange` AND Bresenham Line-of-Sight (`Tier 2 Projectile` flags clear) passes, entity stops moving and attacks immediately. Otherwise, pathfinds toward target until both conditions hold. |

#### 1.4.5 Doors, Gates, Stairs, Ladders, Shortcuts & Teleports
- **Doors / Gates:** Toggle `Loc` ID between closed and open state (updating `CollisionFlag` on both sides of the boundary). Auto-close timer: `500` ticks (`5` minutes). Anti-spam lock: if toggled `> 5` times within `10` ticks by players, door jams open for `100` ticks.
- **Stairs / Ladders:** Instant `plane ± 1` coordinate transition (`p_delay(1)` + climb animation `828` for ladders; immediate `0`–`1` tick for stairs).
- **Agility Shortcuts:** Apply `p_delay(duration)`, lock input, emit `ExactMove` update mask (start tile, end tile, start/end client cycles, facing direction), play traversal animation, update logical tile upon completion.
- **Teleports:**
  - **Standard / Ancient / Lunar Spells:** Clear movement queue & weak queues, close modal interfaces, apply `p_delay(3..4)` ticks, play cast anim + spotanim, relocate `(x, y, plane)` at end of delay, play arrival anim (`-1` reset), clear active combat/projectiles (or nullify incoming damage if non-delayed).
  - **Jewellery / Tablets:** `p_delay(3)` ticks; tablets consume 1 item on cast tick.
  - **Instant Teleports** (e.g., Ectophial/Ectofuntus, levers, portals): `p_delay(1..2)` ticks; Wilderness levers enforce a `3`-tick stall before relocating.

---

### 1.5 Run Energy, Weight & June 2009 Rest/Musician System

Canonical model: **9 June 2009 Run Energy Upgrade** (`Update:Run_energy_upgrade`).

#### 1.5.1 State Representation & Weight Clamping
- **Internal Storage:** Floating-point or fixed-point integer `runEnergy ∈ [0, 10000]` representing `0.00%` to `100.00%`. Client HUD displays `floor(runEnergy / 100)` (`0..100`).
- **Carried Weight (`W`):** Sum of equipped item weights + inventory item weights (in `kg`). Weight-reducing gear (Boots of Lightness `-4.5 kg`, Spottier Cape `-4.5 kg`, Spotted Cape `-2.2 kg`, Penance Gloves `-4.5 kg`, Agile Top `-12 kg` / Legs `-10 kg`) can push raw weight negative.
- **Effective Weight Clamping:**
  $$W_{\text{eff}} = \text{clamp}(W,\ 0,\ 64)$$
  - Any $W \le 0\text{ kg}$ drains identically to $0\text{ kg}$.
  - Any $W \ge 64\text{ kg}$ drains identically to $64\text{ kg}$.
- **F2P World Rule (9 June 2009):** On Free-to-Play worlds, **Agility bonuses do NOT apply**; set effective Agility $A_{\text{eff}} = 1$ for both drain and restoration calculations. On Members worlds, $A_{\text{eff}} = \text{clamp}(\text{currentAgilityLevel},\ 1,\ 99)$ (boosted/drained Agility applies).

#### 1.5.2 Run Energy Drain Formula (Per Running Tick)
When the player moves while `runEnabled == true` (consuming 1 or 2 tiles on that tick), energy drains once per tick (and does **not** regenerate on a tick where running occurred).

- **Pre-June 2009 Baseline (for reference):**
  $$\Delta E_{\text{pre}} = 0.67 + \frac{0.67 \times W_{\text{eff}}}{64} \quad (\% \text{ per tick, i.e., } 0.67\% \text{ at } 0\text{kg to } 1.34\% \text{ at } 64\text{kg})$$
- **Canonical June 2009 Drain Formula (Agility-Scaled):**
  The 9 June 2009 update reduced base drain and introduced Agility scaling so higher Agility increases distance run per energy point:
  $$\Delta E_{\text{drain}} = \left(0.60 + \frac{0.67 \times W_{\text{eff}}}{64}\right) \times \left(1 - \frac{A_{\text{eff}}}{300}\right) \quad (\% \text{ per tick})$$
  *In internal `0..10000` units:*
  $$\text{drainUnits} = \left\lfloor \left(60 + \frac{67 \times W_{\text{eff}}}{64}\right) \times \left(1 - \frac{A_{\text{eff}}}{300}\right) \right\rfloor$$
  - At `0 kg, 1 Agility`: `~0.60%/tick` (~167 ticks / ~100s continuous run).
  - At `64 kg, 1 Agility`: `~1.27%/tick` (~79 ticks / ~47s continuous run).
  - At `0 kg, 99 Agility`: `~0.40%/tick` (~250 ticks / ~150s continuous run).
  - At `64 kg, 99 Agility`: `~0.85%/tick` (~118 ticks / ~71s continuous run).
- **Auto-Disable:** When `runEnergy` drops to `0`, `runEnabled` is automatically toggled to `false`. Player must reach `>= 1%` (`100` units) to re-enable running.
- **Freeze Conditions:** Energy neither drains nor regenerates while riding magic carpets, in certain cutscenes, or during forced `ExactMove` agility obstacles.

#### 1.5.3 Run Energy Restoration Formulas (Passive, Rest & Musician)
Restoration ticks every `600 ms` whenever the player is **not running** (standing, walking, or resting) and logged in.

| State | Activation / Conditions | Formula (`% / sec`) | Formula (`% / tick`, `0.6s`) | `0 → 100%` Time (`1` Agil → `99` Agil) |
|---|---|---|---|---|
| **Normal (Stand / Walk)** | Default when not running | $0.45 + 0.0085 \times A_{\text{eff}}$ | $0.27 + 0.0051 \times A_{\text{eff}}$ | `~218s` (1 Agil) → `~77s` (99 Agil) |
| **Resting (Anywhere)** | Right-click Run orb → `Rest` (plays sit anim `5713`/`11786`; cancels immediately on move, combat hit, or interface action) | $2.85 + 0.038 \times A_{\text{eff}}$ | $1.71 + 0.0228 \times A_{\text{eff}}$ | `~35s` (1 Agil) → `~15s` (99 Agil) |
| **Listening to Musician** | `Listen-to` Musician NPC OR `Rest` within `3` tiles (Chebyshev `<= 3`) of a Musician NPC (incl. Pollnivneach Snake Charmer) | $3.95 + 0.027 \times A_{\text{eff}}$ | $2.37 + 0.0162 \times A_{\text{eff}}$ | `~25s` (1 Agil) → `~15s` (99 Agil) |

#### 1.5.4 Hitpoints Regeneration During Rest & Musicians (Pre-Constitution 1–99 Scale)
- **Base HP Regen Timer:** `1 HP` every `100` ticks (`60 seconds`).
- **Resting Bonus:** Runs a **parallel heal clock** adding `+1 HP / 60s` → effective **`2 HP / 60s`** (`1 HP / 30s`, 2× normal).
- **Musician Bonus:** Parallel heal clock adding `+2 HP / 60s` → effective **`3 HP / 60s`** (`1 HP / 20s`, 3× normal).
- **Stacking with Rapid Heal / Regeneration Bracelet:** Rapid Heal halves the base clock (`2 HP / 60s`); Regen Bracelet doubles base regen (`+1 HP / 60s`). Musician/Rest bonus clocks run independently alongside them (confirmed June 2009 behavior: Musician + Rapid Heal + Regen Bracelet yields `3 HP / 30s`).
- **Combat Restriction:** Resting cannot be initiated while in combat (`combatTimer > 0`); taking damage immediately stands the player up (`stand` anim `5748`) and cancels resting.

#### 1.5.5 Energy-Restoring Items & Abilities (Post-June 9, 2009 Values)

| Item / Source | Run Energy Restored | Notes / Cooldown / Requirements |
|---|---|---|
| **Energy Potion (dose)** | `+20%` | Doubled from 10% on 9 June 2009. |
| **Super Energy Potion (dose)** | `+40%` | Doubled from 20% on 9 June 2009. |
| **Purple Sweets** | `+20%` | Also heals `1–3` HP. |
| **Summer Pie (bite)** | `+20%` | Also heals `11` HP and grants `+5` Agility boost (2 bites/pie). |
| **Strange Fruit** | `+60%` | Also cures poison. |
| **White Tree Fruit** | `+16%` | Also heals `3` HP. |
| **Sq'irk Juice** | `+10% / +20% / +30% / +40%` | Winter / Spring / Autumn / Summer respectively. |
| **Goutweed Tuber / Mint Cake** | `+100%` | Full restore. |
| **Explorer's Ring 1 / 2 / 3** | `+50%` | `1 / 2 / 3` charges per day (resets `00:00 UTC`). Lumbridge/Draynor Diary. |
| **Spirit Terrorbird (*Tireless Run* scroll)** | `+(floor(Agility / 2))%` (min `1%`) | Level 52 Summoning; costs `8` familiar special move points; also grants `+2` Agility boost. |
| **Oo'glog Salt Water Spring** | `+100%` + Infinite Run | Prevents all run energy drain for `12–25` min (scaled by Agility). |

---

### 1.6 Action Queues, Timers, Interrupts & Stalls

The scripting engine follows **RuneScript** queue, timer, and delay semantics.

#### 1.6.1 Player Action Queue Priorities
Each player owns a **single FIFO queue** holding scripts tagged with one of 4 priorities:

| Priority | Modal Interface Behavior | Interruption / Clearing Rules | Typical Uses |
|---|---|---|---|
| **`WEAK`** | Skipped if modal open; cleared if modal opened/closed. | **Purged immediately** upon: any player movement click, entity/item interaction, equipping/unequipping, dragging inventory items, opening/closing an interface, OR presence of **any `STRONG` script** in the queue (even if the `STRONG` script's delay has not yet elapsed). | Skilling loops (fletching, herblore, smithing, cooking), Home Teleport channel. |
| **`NORMAL`** | **Paused/skipped** while a modal interface is open; resumes on next tick after modal closes. | Not cleared by movement or strong scripts. Blocked by `p_delay`. | Dialogue continuations, recoil damage, quest state transitions. |
| **`STRONG`** | **Forcibly closes** any open modal interface prior to execution. | Prior to queue pass, presence of any `STRONG` script **purges all `WEAK` scripts** and closes modals. Blocked by `p_delay`. | Incoming combat damage, poison hits, death sequence, forced teleports, bone bury second half. |
| **`SOFT`** | **Forcibly closes** modal interface prior to execution. | **Uninterruptible.** Executes even if `p_delay > 0`. Cannot be paused or cleared. | Window/display mode change, critical engine state sync. |

##### Exact Queue Processing Algorithm (Per Tick)
```pseudo
func process_player_queue(p):
    if p.queue.any(s => s.type == STRONG):
        close_modal_interfaces(p)
        p.queue.remove_all(s => s.type == WEAK)

    loop:
        executed = 0
        for s in p.queue (in FIFO order):
            if s.executeCycle > world.cycle: continue
            if s.type == STRONG or s.type == SOFT:
                close_modal_interfaces(p)
            can_run = (s.type == SOFT) or (p.delay == 0 and not p.has_modal_open())
            if can_run:
                p.queue.remove(s)
                s.run(p)
                executed += 1
                if p.delay > 0:
                    // Remaining non-SOFT scripts skip until delay expires
                    continue
        if executed == 0: break
```
- **Next-Tick Rule:** A script enqueued during tick `T` with delay `0` sets `executeCycle = T + 1` (earliest execution is the following tick), though a newly enqueued `STRONG` script still triggers modal closure and `WEAK` purge on tick `T`.
- **Long Queue (`longqueue`):** Variant of `NORMAL` with a logout policy: `ACCELERATE` (ignores remaining delay and runs immediately on logout) or `DISCARD` (dropped on logout).

#### 1.6.2 Timers (Soft vs Normal)
- **Player Timers:** Unlimited slots. Newly added timers enter `pendingTimers` and migrate to `activeTimers` *after* the tick's timer pass (so a timer **never fires on the tick it is created** — this is the exact engine rule enabling 1-tick prayer flicking).
  - **Soft Timers:** Always tick down and execute at `0` regardless of modal interfaces or `p_delay`. Lack write access to player inventory/modal UI. Used for: prayer drain, stat/HP regen, freeze/teleblock immunity, vengeance cooldown, hunter traps.
  - **Normal Timers:** Tick down continuously, but **halt at `0`** if `p.has_modal_open() || p.delay > 0`, retrying each tick until clear, then resetting to period. Used for: poison, disease, antifire (`15`-tick cycle), antipoison (`15`-tick cycle), dwarf multicannon, farming patches.
- **NPC Timers:** Max **`1` Soft Timer** per NPC (no Normal Timers). Therefore an NPC with a periodic behavior timer (e.g., fishing spot relocation) cannot simultaneously run a poison timer.

#### 1.6.3 Delays (Stalls & Locks)
| Delay Type | Command | Mechanics & Impact |
|---|---|---|
| **Arrive Delay** | `p_arrivedelay` / `npc_arrivedelay` | If the entity moved on tick `T` or `T - 1`, sets `delay = 1` tick; otherwise `0`. Synchronizes skilling animations (e.g., mining rock) with arrival. |
| **Normal Delay** | `p_delay(n)` / `npc_delay(n)` | Pauses the calling script for `n` ticks. Blocks: `WEAK`/`NORMAL`/`STRONG` queues, Normal Timers (at `0`), entity interactions, movement clicks, and logout. Does **not** block `SOFT` queues, Soft Timers, or already-queued movement steps. Used for: teleports (`3–4` ticks), agility obstacles, cutscenes, and death. |
| **Death Lock** | `p_delay(7)` (canonical) | On `HP == 0`: clear queues/combat/timers, set `isDead = true`, apply `7`-tick (`4.2s`) lock, play death anim (`836`), drop items/gravestone at tick `5`, respawn at respawn hub (Lumbridge/Falador/Camelot/Edgeville) with full HP/Prayer/Run/Stats at tick `7`, clear `isDead`. |

#### 1.6.4 Combat Logout, Idle Logout & X-Log Timers
| Timer | Duration | Exact Trigger & Reset Rules |
|---|---|---|
| **Combat Logout Timer** | **`10 seconds` (`17 ticks`)** | Set to `17` ticks whenever player deals damage, receives damage, or is targeted by an attack. Clicking Logout while `combatTimer > 0` sends `"You can't log out until 10 seconds after the end of combat."` and denies logout. |
| **Idle Logout Timer** | **`5 minutes` (`500 ticks`)** | Incremented every tick without inbound user interaction (`MouseClick`, `KeyPress`, `MoveClick`, `IfButton`, `Chat`). Reset to `0` on any valid input packet. At `500` ticks, server forces clean logout (deferred until `combatTimer == 0` if in combat). |
| **X-Log (Forced Disconnect)** | **`60 seconds` (`100 ticks`)** | When TCP socket closes unexpectedly (`EOF` / timeout) while `combatTimer > 0`, the player avatar remains live in-world and auto-retaliates if enabled. After `100` ticks (`60s`) from disconnect (or immediately once `combatTimer == 0`), the server forcibly logs out and despawns the avatar. |

---

### 1.7 Random Events (Post-25 Feb 2009 System)

Canonical model: **25 February 2009 Random Event Overhaul** (`Update:Random_Event_Update_and_More`). All hostile/lethal random events and tool-breaking events are **REMOVED**.

#### 1.7.1 Trigger Accrual Mechanics
- Every player maintains a hidden `randomEventPoints` counter and `nextRandomThreshold` (randomized interval, approximately `60–120` minutes of active gameplay).
- **Universal Accrual:** Any XP gain, skill action, combat kill, or movement accrues points uniformly (events are **no longer tied to specific skills**, e.g., any activity can trigger Beekeeper, Cap'n Arnav, Drill Demon, Evil Bob, Freaky Forester, Frog, Genie, Gravedigger, Leo, Maze, Mime, Molly, Pillory, Pinball, Prison Pete, Quiz Master, Sandwich Lady, Surprise Exam, Rick Turpentine, Mysterious Old Man, Jekyll & Hyde, Security Guard, Strange Plant).
- **Safe-Zone Suppression:** When `randomEventPoints >= nextRandomThreshold`, spawn is **suppressed (held pending)** if the player is in:
  - Banks, Grand Exchange, Wilderness / PvP Hotzones, Minigames (Pest Control, Castle Wars, Duel Arena, Fight Caves, Barrows, Soul Wars, Stealing Creation, etc.), Boss rooms (GWD, KQ, KBD, Corporeal Beast, Dagannoth Kings), POH, Quest instances, or actively in combat (`combatTimer > 0`).
  - Once the player enters a valid overworld/skilling tile outside combat, the event spawns on the next eligible tick.

#### 1.7.2 Interaction, Optional Participation & Dismissal
- **Spawn:** Random event NPC spawns adjacent to the player (`1`-tile cardinal), locked exclusively to `ownerPlayerIndex` (other players see the NPC but cannot interact).
- **Dialogue / Prompt:** NPC calls out the player's name every `~15` ticks (up to `~100` ticks / `60s` persistence window).
- **Dismissal / Optionality:**
  - Right-click **`Dismiss`** (or ignoring the NPC until the `60s` timer expires) despawns the NPC cleanly with a puff-of-smoke spotanim (`188`), **no penalty**, and resets `randomEventPoints = 0` with a new `nextRandomThreshold`.
  - Entering a suppressed zone (e.g., bank, teleporting to instance/Wilderness) immediately despawns the following NPC without penalty.
- **Participation:** Talking to the NPC teleports the player into the event's dynamic instance (saving `returnCoord`) or opens the event's modal puzzle/dialogue. In the **Maze** random event, run energy is set to infinite for the duration (added 25 Feb 2009).

#### 1.7.3 Rewards (Random Event Gift Box)
- **Completion:** Teleports player back to `returnCoord` and awards a **Random Event Gift Box** (except Genie → direct **XP Lamp** granting `10 × skillLevel` XP; Surprise Exam → **Book of Knowledge** granting `15 × skillLevel` XP; Maze → direct resource chest scaled by `%` remaining).
- **Gift Box Interface:** Player chooses 1 of several randomized reward categories (scaled by player's total level and historical pass streak):
  - **XP Lamp** (`10 × level` XP in chosen skill)
  - **Costume Piece** (event-specific set: Camo, Mime, Lederhosen, Zombie, Frog Prince/Princess, Beekeeper; replaced by emotes/other rewards once set is owned)
  - **Coins / Gems / Runes / Herbs / Ore / Essence / Seeds / Charcoal / Kebabs**
- **Failure:** Player is returned to `returnCoord` (or a nearby safe town square for legacy events) with no item loss and no lethal damage.

---

## Section 2: Combat System, Mathematical Formulas, Equipment Bonuses, Special Attacks, Status Effects, Death & 2009 PvP/BH Systems

**Canonical Snapshot:** December 2009 (RS2 HD, Client/Server Revisions ~550–578)  
**Tick Rate:** `600 ms` per game tick (`100 ticks/min`).  
**HP Scale:** Classic Hitpoints `1–99` (NOT 2010 Constitution ×10).  
**Included Late-2009 Systems:** Ranged Strength bonus (2009), Autocast update & +10% Magic Damage staves (2 Sep 2009), Living Rock Caverns / Rocktail (17 Sep 2009), High-Level Herblore / Overloads / Super Antifire / Recover Special (7 Oct 2009), Ancient Curses / Temple at Senntisten (3 Dec 2009), PvP Worlds (15 Oct 2008), Bounty Hunter Worlds +1 worlds (6 May / 17 Jul 2009).  
**Strictly Excluded (2010+):** Constitution ×10, Staff of Light, Korasi's Sword, Chaotics, Dragon Defender, Rigour/Augury, Polypore/Storm of Armadyl, Royal Dwarven Gravestone (2011), Feb 2011 Gravestone timer doubling, EoC.

---

### 2.1 Combat Level Formula (2009 Era, Max 138)

#### Exact Calculation
Let `Atk`, `Str`, `Def`, `HP`, `Pray`, `Rng`, `Mag`, `Summ` be the player's **base (unboosted)** skill levels (`1..99`).

```text
BaseNoSumm   = 0.25 * (Def + HP + floor(Pray / 2))
BaseWithSumm = 0.25 * (Def + HP + floor(Pray / 2) + floor(Summ / 2))

MeleeOff     = 0.325 * (Atk + Str)
RangedOff    = 0.325 * floor(1.5 * Rng)        // equivalent to floor(Rng / 2) + Rng
MagicOff     = 0.325 * floor(1.5 * Mag)
MaxOff       = max(MeleeOff, RangedOff, MagicOff)

CombatNoSumm = floor(BaseNoSumm + MaxOff)      // Range: 3..126
CombatFull   = floor(BaseWithSumm + MaxOff)    // Range: 3..138
SummDelta    = CombatFull - CombatNoSumm       // Range: 0..12 (approx floor(Summ / 8), +1 on fractional carry)
```

#### Verification Edge Cases
- **All 99s:** `BaseWithSumm = 0.25 * (99 + 99 + 49 + 49) = 74.0`; `MaxOff = 0.325 * 198 = 64.35`; `CombatFull = floor(138.35) = 138`. `CombatNoSumm = floor(61.75 + 64.35) = 126`. `SummDelta = 12`.
- **99 All except 96 Summoning & 98 Prayer:** `floor(96/2)=48`, `floor(98/2)=49` -> `BaseWithSumm = 73.75`; `73.75 + 64.35 = 138.10 -> 138`.
- **Maxed Pure (99 Rng/Mag, 1 Def, 99 HP, 1 Pray, 1 Summ):** `BaseNoSumm = 25.0`; `MaxOff = 0.325 * 148 = 48.1`; `CombatNoSumm = 73`.

#### Display & Bracket Rules (`X+Y` Format)
| Zone / World Type | Displayed Format | Effective Combat Level Used for PvP Range |
| :--- | :--- | :--- |
| Normal P2P (Non-PvP) | `CombatFull` (e.g., `138`) | N/A |
| F2P World (Any Zone) | `CombatNoSumm` (e.g., `126`) | `CombatNoSumm` (Summoning ignored on F2P) |
| P2P Wilderness / PvP World / BH World (No Familiar Summoned & No Pouches in Inventory) | `X+Y` (e.g., `126+12`) | `CombatNoSumm` (`X`) |
| P2P Wilderness / PvP World / BH World (Familiar Active OR Summoning Pouches/Scrolls Carried) | `CombatFull` (e.g., `138`) | `CombatFull` (`X+Y`) |

**Colour Coding Relative to Viewer's Effective Combat Level (`diff = TargetCL - ViewerCL`):**
- `diff <= -10`: Bright Green (`#00FF00`) | `-9..-7`: Green | `-6..-4`: Yellow-Green | `-3..-1`: Light Yellow-Green
- `diff == 0`: Yellow (`#FFFF00`)
- `diff == +1..+3`: Light Orange | `+4..+6`: Orange | `+7..+9`: Dark Orange | `diff >= +10`: Red (`#FF0000`)
- PvP/BH Worlds only: Targets outside attackable bracket render **White (`#FFFFFF`)**.

---

### 2.2 Combat Triangle, Attack Styles & XP Formulas

#### Combat Triangle & Equipment Resistance
- **Melee > Ranged > Magic > Melee**: Enforced via equipment stat curves (plate armour gives high Melee/Ranged defence and heavy negative Magic attack/defence; dragonhide gives high Magic defence and Ranged attack; robes give high Magic attack/defence and near-zero Melee/Ranged defence).
- **Zero hard-coded rock-paper-scissors damage multiplier** in RS2 2009; advantage emerges entirely from Attack/Defence rolls and Magic Defence weighting (`0.7 * Magic + 0.3 * Defence`).

#### Attack Styles & Hidden Stance Bonuses
Hidden bonuses are added directly to Effective Levels **after** prayer multipliers and **before** Void/special multipliers.

| Combat Class | Style Option | Hidden Stance Bonus | Speed Mod | Range Mod | XP Distribution per 1 Damage Dealt |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Melee** | Accurate | `+3 Attack` | `0` | `0` | `4.0 Attack`, `1.333 Hitpoints` |
| **Melee** | Aggressive | `+3 Strength` | `0` | `0` | `4.0 Strength`, `1.333 Hitpoints` |
| **Melee** | Defensive | `+3 Defence` | `0` | `0` | `4.0 Defence`, `1.333 Hitpoints` |
| **Melee** | Controlled | `+1 Atk, +1 Str, +1 Def` | `0` | `0` | `1.333 Atk`, `1.333 Str`, `1.333 Def`, `1.333 HP` |
| **Ranged** | Accurate | `+3 Ranged` | `0` | `0` | `4.0 Ranged`, `1.333 Hitpoints` |
| **Ranged** | Rapid | `+0` | `-1 tick` | `0` | `4.0 Ranged`, `1.333 Hitpoints` |
| **Ranged** | Longrange | `+3 Defence` | `0` | `+2 tiles` (max 10) | `2.0 Ranged`, `2.0 Defence`, `1.333 Hitpoints` |
| **Magic** | Standard / Autocast | `+0 Magic` (no stance accuracy bonus for Magic in 2009 RS2) | `0` | `0` | `BaseSpellXP + 2.0 * dmg` Magic, `1.333 * dmg` HP |
| **Magic** | Defensive Autocast | `+3 Defence` (shared) | `0` | `0` | `BaseSpellXP + 1.333 * dmg` Magic, `1.0 * dmg` Def, `1.333 * dmg` HP |
| **Magic** | Splash (0 hit / miss) | — | — | — | `BaseSpellXP` Magic only (`0` HP / `0` Def) |

*Note on Exact Integer/Decimal XP:* RS2 stores XP in tenths (`0.1 XP` units). `1.333` is implemented as `4/3` accumulated or `floor(dmg * 4 / 3)` (specifically `dmg * 1.33` rounded to `0.1` per hit).

---

### 2.3 Exact Accuracy & Max Hit Formulas (Melee, Ranged, Magic)

#### 2.3.1 Hit Chance & Damage Resolution (Universal RS2 Kernel)
For any attack producing integer `AttackRoll (A)` and `DefenceRoll (D)`:

```text
if A > D:
    HitChance = 1.0 - (D + 2) / (2 * (A + 1))
else:
    HitChance = A / (2 * (D + 1))
```

**Resolution Pipeline:**
1. Roll `u ~ UniformReal[0, 1)`.
2. If `u >= HitChance`: **MISS** -> render **Blue `0` hitsplat**. On-hit effects do NOT trigger.
3. If `u < HitChance`: **HIT** -> roll `damage ~ UniformInt[0, MaxHit]` (inclusive).
   - If `damage == 0`: render **Blue `0` hitsplat** (indistinguishable visually from a miss in 2009 RS2, though on-hit checks such as poison roll or Karil/Ahrim/Torag proc can evaluate if `hit == true`).
   - If `damage > 0`: render **Red `<damage>` hitsplat** (or Green for Poison, Yellow/Orange for Disease).
   - Apply Damage Reduction (Protection Prayers/Deflects, Elysian Spirit Shield, Divine Spirit Shield, Phoenix Necklace, etc.) — see §2.3.5.

---

#### 2.3.2 Melee Formulas

##### Effective Levels
```text
EffStr = floor( (floor(CurrentStr * PrayerStrMult) + StanceStr + 8) * VoidMeleeMult )
EffAtk = floor( (floor(CurrentAtk * PrayerAtkMult) + StanceAtk + 8) * VoidMeleeMult )
EffDef = floor(  floor(CurrentDef * PrayerDefMult) + StanceDef + 8 )
```
- `StanceStr`: `+3` Aggressive, `+1` Controlled, `0` otherwise.
- `StanceAtk`: `+3` Accurate, `+1` Controlled, `0` otherwise.
- `StanceDef`: `+3` Defensive, `+1` Controlled, `0` otherwise.
- `VoidMeleeMult`: `1.10` if full Void Knight Melee equipped, else `1.0`.
- **Turmoil (Dec 2009 Curse — Canonical Unified Integer Formula):** Replaces `floor(CurrentStat * PrayerMult)` with base percentage boost + dynamic target-level bonus (active once engaged with a combat target; `TargetBonus = 0` before engagement):
  - `TurmAtkLevel = CurrentAtk + floor(CurrentAtk * 0.15) + (Engaged ? min(14, floor(TargetBaseAtk * 0.15)) : 0)`
  - `TurmStrLevel = CurrentStr + floor(CurrentStr * 0.23) + (Engaged ? min(9,  floor(TargetBaseStr * 0.10)) : 0)`
  - `TurmDefLevel = CurrentDef + floor(CurrentDef * 0.15) + (Engaged ? min(14, floor(TargetBaseDef * 0.15)) : 0)`
  - *(At `99` unboosted stats vs a `99+` target: `TurmAtkLevel = 99 + 14 + 14 = 127` [`~+28.3%`, HUD tooltip `+29%`], `TurmStrLevel = 99 + 22 + 9 = 130` [`~+31.3%`, HUD tooltip `+32%`], `TurmDefLevel = 99 + 14 + 14 = 127` [`~+28.3%`, HUD tooltip `+29%`]. Simultaneously drains target's effective Attack & Defence by `15%` and Strength by `10%` while engaged.)*

##### Melee Max Hit
```text
BaseMaxHit = floor(0.5 + EffStr * (EquipStrBonus + 64) / 640)
```
Then apply post-base multiplicative modifiers in exact stacking order (each step `floor`'d):
1. **Slayer / Undead Gear** (do NOT stack; highest applies):
   - Black Mask / Slayer Helmet (on Slayer task, Melee only in 2009): `* 7 / 6` (`+16.67%`)
   - Salve Amulet (vs Undead): `* 1.15` (`+15%`)
   - Salve Amulet (e) (vs Undead): `* 1.20` (`+20%`)
2. **Dharok's Wretched Strength** (Full Dharok's set):
   - `MaxHit = floor(MaxHit * (1 + (MaxHP - CurrentHP) / 100 * MaxHP / 100))`
   - *(At 99 Max HP, 1 Current HP: `1 + 0.98 * 0.99 = 1.9702x`)*
3. **Obsidian / Berserker Necklace** (Tzhaar melee weapons + Berserker necklace): `* 1.20`
4. **Keris** (vs Kalphites/Scarabites): `+33.3%` (`* 4/3`), plus `1/51` chance on hit for `3x` damage (puncture).
5. **Special Attack Damage Multiplier** (e.g., AGS `* 1.375`, DDS `* 1.15`, VLS `* 1.20`, etc.).

##### Melee Attack Roll & Defence Roll
```text
AttackRoll  = EffAtk * (EquipStyleAtkBonus + 64)
// Apply post-roll accuracy modifiers (floored):
//   Black Mask / Slayer Helm (Melee on task): * 7 / 6
//   Salve Amulet / (e) (vs Undead): * 1.15 / * 1.20
//   Special Attack Accuracy Multiplier (e.g., AGS * 2.0, Whip * 1.25, VLS rolls vs 0.25 * TargetDefRoll)

DefenceRoll (Player) = EffDef * (TargetEquipStyleDefBonus + 64)
DefenceRoll (NPC)    = (NpcDefLevel + 9) * (NpcStyleDefBonus + 64)
```
*(Style = Stab, Slash, or Crush matching the attacker's selected weapon attack type.)*

---

#### 2.3.3 Ranged Formulas (2009 Ranged Strength System)
In 2009, Ranged Strength was exposed as an explicit equipment stat (primarily from ammunition, or weapon itself for Crystal Bow, Knives, Darts, Throwing Axes, Javelins, Chinchompas, Hand Cannon).

##### Effective Ranged Level
```text
EffRngStr = floor( (floor(CurrentRng * PrayerRngStrMult) + StanceRng + 8) * VoidRngMult )
EffRngAtk = floor( (floor(CurrentRng * PrayerRngAtkMult) + StanceRng + 8) * VoidRngMult )
```
- `StanceRng`: `+3` Accurate, `0` Rapid / Longrange.
- `VoidRngMult`: `1.10` for Void Knight Ranged (full set + Ranger Helm). *(Note: in 2009 RS2, Void Ranged gave +10% accuracy and +10% damage, applied to effective level.)*
- Prayers (2009): Sharp Eye (`1.05`), Hawk Eye (`1.10`), Eagle Eye (`1.15`). *(Rigour was 2010 Dungeoneering — excluded!)* Ancient Curses: Leech Ranged (`1.05` ramping to `1.10` Atk/Str).

##### Ranged Max Hit
```text
MaxHit = floor(0.5 + EffRngStr * (EquipRangedStr + 64) / 640)
```
- **Black Mask / Slayer Helm / Salve Amulet:** In 2009, **NEITHER** Black Mask/Slayer Helm **NOR** Salve Amulet boosted Ranged or Magic! (Full Slayer Helmet with Focus Sight & Hexcrest was added in **March 2010** — strictly excluded!).
- Apply Special Attack multiplier (e.g., Dark Bow `* 1.30` / `* 1.50` Dragon Arrows, Morrigan's Throwing Axe `* 1.20`) or Enchanted Bolt multiplier.

##### Ranged Attack Roll & Defence Roll
```text
AttackRoll           = EffRngAtk * (EquipRangedAtkBonus + 64) * SpecAccMult
DefenceRoll (Player) = EffDef * (TargetEquipRangedDefBonus + 64)
DefenceRoll (NPC)    = (NpcDefLevel + 9) * (NpcRangedDefBonus + 64)
```

---

#### 2.3.4 Magic Formulas (Post–2 Sep 2009 Autocast & Magic Damage Update)

##### Effective Magic Level & Accuracy
```text
EffMagAtk = floor( (floor(CurrentMag * PrayerMagAtkMult) + 8) * VoidMagMult )
AttackRoll = EffMagAtk * (EquipMagicAtkBonus + 64)
```
- `VoidMagMult`: `1.30` (+30% Magic accuracy in 2009 RS2; +0% damage).
- Prayers (2009): Mystic Will (`1.05`), Mystic Lore (`1.10`), Mystic Might (`1.15`). *(Augury was 2010 — excluded!)* Ancient Curses: Leech Magic (`1.05` -> `1.10`).

##### Magic Defence Roll (Asymmetric `70/30` Rule!)
```text
// Player Defender:
EffDefComp = floor(CurrentDef * PrayerDefMult) + StanceDef
EffMagComp = floor(CurrentMag * PrayerMagDefMult) // Mystic Will/Lore/Might/Leech Magic boost Magic Def
EffMagDef  = floor(0.3 * EffDefComp) + floor(0.7 * EffMagComp) + 8
DefenceRoll (Player) = EffMagDef * (TargetEquipMagicDefBonus + 64)

// NPC Defender:
DefenceRoll (NPC) = (NpcMagicLevel + 9) * (NpcMagicDefBonus + 64)
```
*Critical Detail:* For NPCs, Magic Defence rolls off the NPC's **Magic level** (not Defence level). For Players, it is weighted **70% Magic + 30% Defence**.

##### Magic Max Hit (2009)
Magic base max hit is determined by the **spell** (not Magic level, except Magic Dart):
```text
MaxHit = floor(BaseSpellMax * (1 + MagicDamageBonus))
```
- **2009 Magic Damage Bonus Items (Added 2 Sep 2009):**
  - `+10%` (`0.10`): Ahrim's staff, Ancient staff, Master wand, Void Knight mace, Zuriel's staff, Corrupt Zuriel's staff.
  - *(No necklaces/off-hands gave Magic Damage % in Dec 2009; Staff of Light +15% and Arcane Stream +15% were 2010.)*
- **Special Spell Base Max Hits (2009):**
  - **Strike / Bolt / Blast / Wave:** Wind/Water/Earth/Fire Strike (`2/4/6/8`), Bolt (`9/10/11/12`; `+3` with **Chaos Gauntlets** -> `12/13/14/15`), Blast (`13/14/15/16`), Wave (`17/18/19/20`).
  - **Iban Blast:** `25`
  - **Slayer Dart (Magic Dart):** `10 + floor(CurrentMagic / 10)` (max `19` at 99, `20` if boosted to 100+).
  - **God Spells (Saradomin Strike, Claws of Guthix, Flames of Zamorak):** `20` base; `30` when **Charge** (lvl 80, lasts 7 min) is active with matching God Cape + Staff.
  - **Ancient Magicks:** Smoke/Shadow/Blood/Ice Rush (`13/14/15/16`), Burst (`17/18/21/22`), Blitz (`23/24/25/26`), Barrage (`27/28/29/30`).
  - **Miasmic Spells (Zuriel's Staff required):** Rush (`18`), Burst (`24`), Blitz (`28`), Barrage (`35`). Halves target's Melee/Ranged attack speed for `12s / 24s / 36s / 48s` (`20/40/60/80 ticks`).
  - **Crumble Undead:** `15` (Undead only). **Salve / Black Mask do NOT affect Magic in 2009.**

---

#### 2.3.5 Special Equipment Sets, Enchanted Bolts & Damage Mitigation

##### Barrows Set Effects (Requires all 4 pieces equipped; 25% proc chance on hit unless noted)
| Set | Effect | Exact Formula / Rule |
| :--- | :--- | :--- |
| **Dharok** | Wretched Strength | Always active: `MaxHit * (1 + (MaxHP - CurHP)/100 * MaxHP/100)` |
| **Verac** | Defiler | `25%` chance on attack to **bypass Accuracy Roll, Defence, and Protection Prayers/Deflects**, dealing `UniformInt[0, MaxHit] + 1` (minimum hit 1, ignores Pray Melee). |
| **Guthan** | Infestation | `25%` chance on successful hit to heal player for `100%` of damage dealt (cannot exceed MaxHP). |
| **Torag** | Corruption | `25%` chance on successful hit to drain target's Run Energy by `20%` (PvP only). |
| **Karil** | Tainted Shot | `25%` chance on successful hit to lower target's Agility by `20%` (PvP only). |
| **Ahrim** | Blighted Aura | `25%` chance on successful spell hit to lower target's Strength by `5` levels. |

##### Enchanted Bolts (2009 Canonical Proc Rates & Effects)
*(Note: Proc rates are baseline; Kandarin Diary did not exist in 2009.)*
| Bolt | Proc Chance | Effect |
| :--- | :--- | :--- |
| **Opal (e)** | `5%` | Lucky Lightning: `+floor(CurrentRng / 10)` bonus damage (ignores Defence). |
| **Jade (e)** | `6%` | Earth's Fury: Chance to knock target down (stun 3s); higher Agility resists. |
| **Pearl (e)** | `6%` | Sea Curse: `+floor(CurrentRng / 20)` (`+floor(CurrentRng / 15)` vs fiery/water-weak). |
| **Topaz (e)** | `4%` | Down to Earth: Lowers target's Magic level by `1` (PvP only). |
| **Sapphire (e)** | `5%` | Clear Mind: Drains target Prayer by `floor(CurrentRng / 20)` and restores `50%` of drained amount to attacker (PvP only). |
| **Emerald (e)** | `55%` (PvM) / `54%` (PvP) | Magical Poison: Inflicts poison starting at `5` damage. |
| **Ruby (e)** | `6%` (PvM) / `11%` (PvP) | Blood Forfeit: Attacker loses `floor(CurHP * 0.10)` HP; target takes `floor(TargetCurHP * 0.20)` damage, **capped at `100`**. Fails if attacker HP < 10% of max. |
| **Diamond (e)** | `10%` (PvM) / `5%` (PvP) | Armour Piercing: Ignores target's Ranged Defence (guaranteed accuracy pass) and boosts Max Hit by `+15%` (`* 1.15`). |
| **Dragonstone (e)** | `6%` | Dragon's Breath: Deals bonus dragonfire damage `+floor(CurrentRng * 0.20)` (`+19` at 99 Rng). **Completely negated** by Anti-dragon shield, DFS, Antifire, or Super Antifire. |
| **Onyx (e)** | `11%` (PvM) / `10%` (PvP) | Life Leech: Boosts damage by `+20%` (`* 1.20`) and heals attacker for `25%` of damage dealt. Does not proc on Undead. |

##### Damage Reduction & Spirit Shields (Sept 2008 Summer's End)
- **Protection Prayers (40/37/43) & Deflect Curses (65/68/71):**
  - **PvM:** `100%` damage reduction against standard attacks of matching style (bosses may pierce partially).
  - **PvP:** `40%` damage reduction (`damage = floor(damage * 0.60)`).
  - **Deflect Curses (Dec 2009):** On incoming attack of matching style, `50%` chance to reflect `10%` of the **pre-reduction** rolled damage back to the attacker (minimum 1 if rolled damage >= 10, rounded down).
- **Divine Spirit Shield:** Reduces ALL incoming damage by `30%`, draining Prayer points equal to `50%` of the prevented damage (`floor(damage * 0.30 * 0.50)` = `15%` of raw hit). If Prayer points insufficient, full damage is taken.
- **Elysian Spirit Shield:** `70%` chance to reduce incoming damage by `25%` (`floor(damage * 0.75)`), no Prayer drain.
- **Vengeance (94 Magic, Lunar):** `30s` (`50 ticks`) cooldown. Reflects `75%` of the next non-zero hit received (`floor(damage * 0.75)`) as typeless damage to the attacker and shouts `"Taste Vengeance!"`.

---

### 2.4 Attack Speeds, Ranges, Delays & Combat Flow

#### Weapon Attack Speed Table (Ticks, `1 tick = 0.6s`)
| Speed (Ticks) | Seconds | Representative 2009 Weapons (Base / Non-Rapid) |
| :--- | :--- | :--- |
| **2** | `1.2s` | Darts (Rapid), Throwing Knives (Rapid) |
| **3** | `1.8s` | Darts (Acc/LR), Knives (Acc/LR), Shortbows (Rapid), Karil's Crossbow (Rapid), Chinchompas (Rapid), Morrigan's Throwing Axes (Rapid) |
| **4** | `2.4s` | Abyssal Whip, Dragon Scimitar, Dragon Dagger, Dragon Claws, Saradomin Sword, Zamorakian Spear, Shortbows (Acc/LR), Crystal Bow (Rapid), Throwing Axes (Rapid), Javelins (Rapid) |
| **5** | `3.0s` | Longswords (Vesta's, Dragon), Vesta's Spear, Maces, Swords, Crossbows (Rune Crossbow on Rapid = 5, Acc/LR = 6), Hand Cannon (Rapid = 5, Acc/LR = 6), Standard/Ancient Magic Spells (all spells = 5 ticks), Salamanders (Rapid = 4, Acc = 5), Morrigan's Javelins (Acc = 6, Rapid = 5) |
| **6** | `3.6s` | Godswords (AGS/BGS/SGS/ZGS), Battleaxes, Warhammers (Statius's), Longbows (Rapid = 5, Acc = 6), Crossbows (Acc/LR), Comp Bows |
| **7** | `4.2s` | 2H Swords (Rune/Dragon), Dharok's Greataxe, Halberds, Granite Maul (7 ticks normal; instant special), TzHaar-Ket-Om |
| **8–9** | `4.8–5.4s` | Dark Bow (`8` ticks Rapid, `9` ticks Accurate/Longrange) |

#### Attack Ranges (Chebyshev Distance in Tiles)
| Weapon / Style | Normal / Rapid Range | Longrange |
| :--- | :--- | :--- |
| Standard Melee | `1` tile (cardinal only for 1-tile targets; diagonal blocked!) | N/A |
| Halberds | `2` tiles (can attack over 1-tile low obstacles/diagonally) | N/A |
| Throwing Knives / Darts / Axes / Salamanders | `4` (Knives/Axes), `3` (Darts), `1` (Salamanders) | `+2` tiles |
| Shortbows / Crossbows / Javelins / Hand Cannon | `7` tiles (`5` for Javelins) | `9` tiles (`7` for Javelins) |
| Karil's Crossbow | `8` tiles | `10` tiles |
| Longbows / Crystal Bow / Dark Bow / Magic Spells | `10` tiles (Magic always `10`, no Longrange) | `10` tiles (hard cap) |

#### Projectile Travel & Hit Application Tick Delays
Let `d = max(|x1 - x2|, |y1 - y2|)` (Chebyshev tile distance at launch tick `t0`):
- **Melee:** Hit resolves at `t0` (damage splat applies on `t0`, or `t0 + 1` for certain 2nd hits like Dragon Claws hits 3–4).
- **Ranged (Bows / Crossbows / Thrown):** Hit applies at `t0 + 1 + floor((3 + d) / 6)` ticks (`1` tick at `d=1..2`, `2` ticks at `d=3..8`, `3` ticks at `d=9..10`).
  - **Dark Bow:** 1st arrow uses standard delay; 2nd arrow arrives `+1` tick later.
- **Magic:** Hit applies at `t0 + 1 + floor((1 + d) / 3)` ticks (`1` tick at `d=1`, `2` ticks at `d=2..4`, `3` ticks at `d=5..7`, `4` ticks at `d=8..10`).
- **Damage Calculation Tick:** In 2009 RS2, **damage & prayer check are evaluated at `t0` (attack initiation / projectile launch)** for players, NOT on projectile impact! (Exception: certain boss projectiles check prayers on impact, e.g., TzTok-Jad checks at end of animation before projectile hits.)

#### Eating Food, Drinking Potions & Combat Delays
| Consumable | Action Cooldown (Eat Delay) | Attack Timer Penalty (Added to `nextAttackTick`) | Special Rules |
| :--- | :--- | :--- | :--- |
| **Standard Food** (Lobster `12`, Monkfish `16`, Shark `20`, Manta Ray `22`, Rocktail `23`) | `3 ticks` (`1.8s`) | `+3 ticks` | Rocktail (Sep 2009) overheals up to `MaxHP + 10`. |
| **Karambwan** (`18` HP) | `3 ticks` (separate timer!) | `+2 ticks` | **Combo Eat:** Can be eaten on the **same tick** immediately after Standard Food (`Food -> Karambwan`), and followed by a Potion (`Food -> Potion -> Karambwan` = `20 + 16 + 18 = 54 HP` in 1 tick!). |
| **Potions** (Saradomin Brew, Super Restore, Prayer, Combat Potion, Super Atk/Str/Def, Antifire — **NO Super Combat Potion** [OSRS Aug 2014 exclusion!]) | `3 ticks` (separate potion timer) | **`+0 ticks` (NO attack delay!)** | Saradomin Brew heals `floor(0.15 * BaseHP) + 2` (overheals up to `BaseHP + floor(0.15 * BaseHP) + 2`, max `115` at `99`), boosts Def by `floor(0.20 * BaseDef) + 2` (max `120` at `99`), and drains **current** Atk/Str/Rng/Mag by `floor(0.10 * CurrentStat) + 2` (clamped to min `1`). |
| **Pies / Pizza (2-bite)** | `1–2 ticks` | `+1` to `+2 ticks` | Can combo with Karambwan. |

#### Life-Saving Jewellery
- **Phoenix Necklace:** When a hit reduces player HP to `0 < CurHP < floor(0.20 * MaxHP)`, destroys necklace, heals `floor(0.30 * MaxHP)` HP, and grants brief invulnerability to queued damage on the same tick. Does NOT trigger if hit reduces HP directly to `0` (lethal hit).
- **Ring of Life:** When a hit reduces player HP to `0 < CurHP <= floor(0.10 * MaxHP)`, destroys ring and teleports player to respawn point (Edgeville in BH Worlds; Lumbridge/Falador/Camelot/Edgeville in normal worlds). Blocked by Teleblock, >30 Wilderness, or lethal hit to `0`.

---

### 2.5 Targeting, Multi-Way vs Single-Way Combat & Aggression

#### Single-Way Combat Rules
- Each entity maintains `lastAttacker`, `lastAttackedTick`, and `inCombatTimer`.
- While `currentTick - lastAttackedTick < PJ_TIMER` (standard **8 ticks / 4.8s** in PvM; **16 ticks / 9.6s** or until combat breaks in 2009 PvP/BH Worlds), a third party attempting to attack receives `"Someone else is already fighting your opponent."` or `"I'm already under attack."`.
- **Exception (2009 BH Worlds):** Your assigned **Bounty Hunter Target** can interrupt and attack you in Single-Way combat even if you are fighting an NPC or another rogue player!
- **Retaliation Priority:** If Player A attacks Player B and Player B does not retaliate (e.g., eating/running), a third party C can PJ Player A once A's attack cycle finishes without receiving a hit back from B.

#### Multi-Way Combat Rules
- Indicated by the **crossed swords icon** in the HUD.
- Unlimited entities may attack a single target simultaneously.
- AoE attacks (Ice/Blood/Smoke/Shadow Burst & Barrage `3×3` up to **9 targets**, Chinchompas `3×3` up to **9 targets**, Dragon 2H spec `3×3` up to **14 targets**, Vesta's Spear spec adjacent 8 tiles, Dwarf Multicannon) hit multiple targets only in Multi-Way zones.

#### NPC Aggression & Tolerance
- **Aggression Radius:** Typically `npcAttackRange + 1` to `2 * npcSize + 2` tiles (default aggro range `4–6` tiles).
- **Combat Level Rule:** Standard aggressive NPCs ignore players whose `EffectiveCombatLevel > 2 * NpcCombatLevel + 1`.
- **Always-Aggressive Exceptions (Ignore Combat Level):** God Wars Dungeon NPCs (unless wearing matching god item), Wilderness monsters, Dark Beasts, Tormented Demons, TzHaar Fight Cave/Pits, Bosses, Revenants, Dagannoth Kings.
- **10-Minute Tolerance Timer (`1,000 ticks`):**
  - Each player has a `toleranceOrigin` (tile) and `toleranceTick`.
  - After `1,000 ticks` (`10 minutes`) inside the same `21×21` tile tolerance zone (two `10`-tile radius regions), normal aggressive NPCs become passive.
  - **Reset Condition:** Moving `>= 11` tiles away from `toleranceOrigin` (crossing two zone boundaries / `21+` tiles in some multi-zone setups) resets `toleranceTick = 0` and restores aggression. *(Bosses, GWD, Wilderness, Dark Beasts ignore tolerance.)*

---

### 2.6 Special Attack System

#### Energy Mechanics
- **Pool:** `0%` to `100%` (stored as integer `0..1000` in server, displayed in `10%` increments).
- **Passive Regeneration:** `+10%` every `50 ticks` (`30 seconds`), both in and out of combat. Persists across logout (timer resets on login).
- **Recover Special Potion (7 Oct 2009, 84 Herblore, Untradeable):** Restores `+25%` special energy immediately. **`30s` (`50 ticks`) cooldown** between doses. **Disabled in PvP Worlds, Bounty Hunter Worlds, and Duel Arena.**
- *(Ring of Vigour was 2010 Dungeoneering — strictly excluded!)*

#### Dragon Claws (`Slice and Dice`) Exact 4-Hit Algorithm
Cost: `50%` | Speed: `4 ticks` | Rolls against **Slash Defence** | Hit timing: Hits 1 & 2 display on `t0`, Hits 3 & 4 display on `t0 + 1`.
Let `M = NormalMeleeMaxHit` and `p = HitChance(AttackRoll, SlashDefenceRoll)`.

1. **Roll 1 (Accuracy check with `p`):**
   - **If HIT:**
     - `h1 = UniformInt[floor(M / 2), M - 1]`
     - `h2 = floor(h1 / 2)`
     - `h3 = floor(h2 / 2)`
     - `h4 = h3 + 1` *(total range: `[M, 2M - 1]`)*
     - **STOP.**
2. **Roll 2 (only if Roll 1 missed, check with `p`):**
   - **If HIT:**
     - `h1 = 0`
     - `h2 = UniformInt[floor(3 * M / 8), floor(7 * M / 8)]`
     - `h3 = floor(h2 / 2)`
     - `h4 = h3 + 1` *(total range: `[0.75M, 1.75M]`)*
     - **STOP.**
3. **Roll 3 (only if Rolls 1–2 missed, check with `p`):**
   - **If HIT:**
     - `h1 = 0`, `h2 = 0`
     - `h3 = UniformInt[floor(M / 4), floor(3 * M / 4)]`
     - `h4 = h3 + 1` *(total range: `[0.5M, 1.5M]`)*
     - **STOP.**
4. **Roll 4 (only if Rolls 1–3 missed, check with `p`):**
   - **If HIT:**
     - `h1 = 0`, `h2 = 0`, `h3 = 0`
     - `h4 = UniformInt[floor(M / 4), floor(5 * M / 4)]` *(total range: `[0.25M, 1.25M]`)*
     - **STOP.**
5. **All 4 Missed:**
   - `50%` (or ~`2/3` in RS2) chance: `h1=0, h2=0, h3=1, h4=1` (or `1-1-0-0`, total `2` damage).
   - Remaining chance: `0-0-0-0`.

#### Complete 2009 Iconic Special Attack Table
| Weapon | Spec Name | Cost | Acc Mod | Max Hit Mod | Exact Mechanics |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Armadyl Godsword** | The Judgement | `50%` | `2.0x` | `1.375x` (`1.10 * 1.25`) | Single massive slash hit. |
| **Bandos Godsword** | Warstrike | `100%` | `2.0x` | `1.21x` (`1.10 * 1.10`) | Drains target stats by `damage` in order: `Def -> Str -> Pray -> Atk -> Mag -> Rng`. |
| **Saradomin Godsword** | Healing Blade | `50%` | `2.0x` | `1.10x` | Heals `max(10, floor(dmg * 0.50))` HP and restores `max(5, floor(dmg * 0.25))` Prayer on hit (`dmg >= 1`). |
| **Zamorak Godsword** | Ice Cleave | `60%` | `2.0x` | `1.10x` | On successful hit, freezes target for `20s` (`33 ticks`). |
| **Dragon Claws** | Slice and Dice | `50%` | `1.0x` (×4 tries) | See §2.6 above | 4-hit cascading roll against Slash Defence. |
| **Dragon Dagger** | Puncture | `25%` | `1.15x` | `1.15x` | 2 independent slash hits on same tick. |
| **Abyssal Whip** | Energy Drain | `50%` | `1.25x` | `1.0x` | Transfers `10%` of target's Run Energy to attacker (PvP only). |
| **Dark Bow** | Descent of Darkness / Dragons | `65%` | `1.0x` | `1.30x` (non-Dragon) / `1.50x` (Dragon arrows) | Fires 2 arrows. Min hit per arrow: `5` (non-Dragon) / `8` (Dragon arrows). Max hit capped at `48` per arrow (`96` total). |
| **Granite Maul** | Quick Smash | `50%` | `1.0x` | `1.0x` | **Instant tick (`0` delay):** Executes immediately on activation tick independent of combat timer; can stack 2 specs + 1 normal hit in a single tick. |
| **Saradomin Sword** | Saradomin's Lightning | `100%` | `1.0x` | `1.10x` + Magic | Rolls 1 melee hit (`1.10x`) + 1 magic hit (`UniformInt[5, 16]` or `0..16` against Magic Def) if melee hits. |
| **Dragon Mace** | Shatter | `25%` | `1.25x` | `1.50x` | Single crush hit. |
| **Dragon Longsword** | Cleave | `25%` | `1.0x` | `1.25x` | Single slash hit. |
| **Dragon Halberd** | Sweep | `30%` | `1.0x` | `1.10x` | Cleaves 3 tiles in front; hits `>= 2×2` targets **twice** (2nd hit `0.75x` accuracy). |
| **Dragon Battleaxe** | Rampage | `100%` | N/A | N/A | Self-buff: Drains Atk/Def/Rng/Mag by `10%`, boosts Str by `10 + floor(totalLevelsDrained / 4)` (max `+20` at 99s). Shouts `"Raarrrrrgggggghhhhhhh!"`. |
| **Dragon Scimitar** | Sever | `55%` | `1.25x` | `1.0x` | On hit, disables target's Overhead Protection Prayers / Deflect Curses for `5s` (`8 ticks`). |
| **Vesta's Longsword** | Feint | `25%` | vs `0.25x` Target Def | `1.20x` (min `0.20 * MaxHit`) | Rolls against **25% of target's Slash Defence**. Deals `[20%, 120%]` of normal max hit! |
| **Vesta's Spear** | Spear Wall | `50%` | `1.0x` | `1.0x` | Hits up to 16 adjacent targets; grants **100% Melee immunity for `5s` (`8 ticks`)** (disables overhead protection prayers during effect). |
| **Statius's Warhammer** | Smash | `35%` | `1.0x` | `1.25x` (min `0.25 * MaxHit`) | Deals `[25%, 125%]` of normal max hit; on hit, lowers target's Defence by `30%`. |
| **Morrigan's Javelins** | Phantom Strike | `50%` | `1.0x` | `1.0x` + DoT | Deals normal hit `H`, then inflicts bleed of `5` damage every `3 ticks` (`1.8s`) until total bleed equals `H` (effectively `2x` damage; stacks with poison). |
| **Morrigan's Throwing Axes** | Hamstring | `50%` | `1.0x` | `1.20x` (min `0.20 * MaxHit`) | Deals `[20%, 120%]` max hit; target's Run Energy drains `4x` faster for `60s` (`100 ticks`). |
| **Zuriel's Staff** | *(None — Miasmic Spells)* | N/A | N/A | `+10% Magic Dmg` | Unlocks Miasmic spells on Ancient Magicks (halves target melee/ranged speed). |
| **Ancient Mace** | Favour of the War God | `100%` | `1.0x` | `1.0x` | Ignores Protect/Deflect Melee; drains target Prayer by `damage` and restores attacker's Prayer by `damage` (can boost Prayer **above base level**). |
| **Excalibur** | Sanctuary | `100%` | N/A | N/A | Boosts Defence by `+8`. Shouts `"For Camelot!"`. |
| **Enhanced Excalibur** | Sanctuary (Upgraded, Feb 2009 Seers' Hard) | `100%` | N/A | N/A | Boosts Defence by `+15%` (`floor(BaseDef * 0.15)`) AND heals **`4 HP` every `4 ticks` × 5** (`20 HP` total over `12s`). |

*(Corrupt Ancient Warriors' equipment & Corrupt Dragon equipment have **NO special attacks**.)*

---

### 2.7 Status Effects & Special Damage

#### Poison & Disease
- **Cycle:** Ticks every **`30 ticks` (`18 seconds`)**.
- **Decay Rule:** Deals current `poisonDamage` for **5 consecutive hits**, then decrements `poisonDamage -= 1`. Cures automatically when `poisonDamage` reaches `0`.
- **Weapon Tiers (Starting Damage):**
  - Melee `(p)`: `4` | `(p+)`: `5` | `(p++)`: `6` (25% proc chance on non-zero hit)
  - Ranged `(p)`: `2` | `(p+)`: `3` | `(p++)`: `4` (12.5% proc chance on non-zero hit)
  - Smoke Spells: Rush `2`, Burst `2`, Blitz `4`, Barrage `4`.
- **Weapon Poison Application Rules:**
  - `Weapon poison (p)` (60 Herblore), `Weapon poison+ (p+)` (73 Herblore), `Weapon poison++ (p++)` (82 Herblore), or **Karambwan paste** (30 Herblore, equivalent to `p`) can be applied directly to poisonable melee weapons (**Daggers**, **Spears**, **Hastae** — including Dragon Dagger/Spear/Hasta) or Ranged ammunition (`1` vial poisons **`5`** Arrows, Bolts, Darts, Knives, or Javelins; **Crystal Bow / Broad / Onyx / Enchanted Bolts cannot be poisoned**).
  - Re-poisoning an already-poisoned item with a higher tier requires cleaning it first with a **Cleaning Cloth** (Karamja Silk + Karamja Rum).
- **Antipoison Immunity Timers:**
  - Regular Antipoison: Cures + `90s` (`150 ticks`) immunity.
  - Superantipoison: Cures + `6 min` (`600 ticks`) immunity.
  - Antipoison+: Cures + `9 min` (`900 ticks`) immunity.
  - Antipoison++: Cures + `12 min` (`1,200 ticks`) immunity.
- **Disease:** Ticks every `30 ticks` (`18s`), drains a random non-HP/non-Prayer skill by `1–6` levels (yellow hitsplat). Cured by Relicym's Balm / Sanfew Serum / Inoculation Brace.

#### Dragonfire Mitigation Matrix (Including Oct 2009 Super Antifire)
Standard dragonfire base max hit: `50` (normal dragons), `65` (King Black Dragon), `70` (Mithril Dragon).
| Protection Stack | Effective Max Dragonfire Hit | Notes |
| :--- | :--- | :--- |
| **None** | `50–70` | Lethal to unprepared players. |
| **Anti-Dragon Shield OR Dragonfire Shield (DFS)** | `5–10` (`10` vs KBD/Metal) | Blocks ~80–90%. |
| **Antifire Potion (6 min)** | `~15–20` | Alone does NOT give full immunity. |
| **Protect from Magic / Deflect Magic** | `~20–30` (Metal/KBD); reduces chromatic fire | Stacks with Shield or Antifire against chromatic dragons (`0` max hit for Shield+Pray vs standard chromatics; Metal dragons require Shield+Antifire). |
| **Shield (Anti-D / DFS) + Antifire Potion** | **`0` (100% Immune)** | Complete immunity vs all metallic/chromatic dragons; reduces KBD special breaths to `10`. |
| **Super Antifire Potion (Oct 7, 2009, 85 Herb, 6 min)** | **`0` (100% Immune WITHOUT Shield!)** | Complete dragonfire immunity for `6 min` (`600 ticks`), freeing off-hand / enabling 2H weapons. |

#### Freeze / Bind / Snare / Entangle & Immunity
- **Standard Spellbook:** Bind `5s` (`8 ticks`), Snare `10s` (`16 ticks`), Entangle `15s` (`25 ticks`). Halved to **`2.5s / 5s / 7.5s` (`4 / 8 / 12 ticks`)** if the target has **Protect from Magic** or **Deflect Magic** active on the cast tick.
- **Ancient Magicks:** Ice Rush `5s` (`8 ticks`), Ice Burst `10s` (`16 ticks`), Ice Blitz `15s` (`25 ticks`), Ice Barrage `20s` (`33 ticks`). *(NOT halved by Protect/Deflect Magic!)*
- **Post-Thaw Immunity:** Upon thaw, target gains **`5 ticks` (`3.0 seconds`)** of complete freeze immunity (cannot be re-frozen during this window; damage still applies).
- **Distance Break:** If caster moves `>= 11` tiles away from frozen target, the freeze breaks immediately.

#### Teleblock (85 Magic, Standard Spellbook)
- **Duration:** `5 minutes` (`500 ticks`) base; **`2.5 minutes` (`250 ticks`)** if target has Protect from Magic / Deflect Magic active when cast lands.
- **Effect:** Blocks all spell, tablet, jewellery, Fairy Ring (patched Jul 2009), and Wilderness lever teleports (including Ring of Life). Cleared immediately upon player death, clean logout (once `combatTimer == 0`), or exiting the Wilderness / PvP danger zone.

#### Stun, Stat Drain & Restoration
- **Natural Stat Normalization:** Every **`100 ticks` (`60 seconds`)**, boosted stats decrement by `1` and drained stats increment by `1` toward base level.
  - **Rapid Restore Prayer:** Doubles drained-stat recovery (`50 ticks` / `30s`).
  - **Berserker Curse (59 Prayer, Dec 2009):** Extends boosted-stat duration by `+15%` (`115 ticks` / `69s` per decay).
  - **Rapid Heal Prayer:** Doubles natural HP regeneration (`1 HP` per `30s` instead of `60s`).
- **Restore / Super Restore:**
  - Regular Restore: Restores Atk, Str, Def, Rng, Mag by `10 + floor(0.30 * Base)`.
  - Super Restore: Restores ALL combat/non-combat stats (except HP) by `8 + floor(0.25 * Base)`, plus restores Prayer by `8 + floor(0.25 * BasePrayer)`.
- **Overload (7 Oct 2009, 96 Herblore, Untradeable, PvM Only):**
  - Deals `10` damage × 5 ticks (`50` total HP) on drink (cannot drink if `CurHP <= 50`).
  - Boosts Atk/Str/Def by `5 + floor(0.22 * Base)` (`+26` at 99 -> `125`), Rng by `4 + floor(0.1923 * Base)` (`+23` -> `122`), Mag by `+7` (`106`).
  - Re-applies boost every `15s` (`25 ticks`) for `5 minutes` (`500 ticks`), negating Sara Brew drains. Restores `50 HP` on expiry.

---

### 2.8 Death, Skulling, Gravestones & 2009 PvP / Bounty Hunter Worlds

#### 2.8.1 Standard PvM Death & Skulling
- **Item Protection Value:** Determined strictly by **High Alchemy Value** (in 2009; GE-value protection was a later update).
- **Default Items Kept on Death:**
  - Unskulled: **3** highest-value items (`+1` with Protect Item prayer/curse = **4**).
  - Skulled: **0** items (`+1` with Protect Item = **1**).
- **Skulling:** Attacking another player who has not attacked you within the last `20 minutes` applies a Skull for **`20 minutes` (`2,000 ticks`)**. *(In PvP Worlds & BH Worlds post–15 Jul 2009, all players are permanently skulled upon login.)*
- **Untradeables:** Kept or dropped under gravestone in PvM (depending on item; e.g., Fire Cape, Torso, Void, Defender kept on PvM death or retrievable from gravestone; in PvP, converted to coins or lost unless protected).
- **Items Never Kept:** Summoning pouches/familiar inventory (any items stored in an active Beast of Burden drop to the ground beneath the familiar on player death — or under the gravestone in static PvM), pets (lost if following in dangerous PvM/PvP).

##### Safe vs Dangerous Death Matrix (December 2009)
| Zone / Activity | Death Type | Item & Familiar Rules |
|---|---|---|
| **POH (Combat Ring / Dungeon), Fight Cave, Fight Pits, Castle Wars, Soul Wars, Pest Control, Stealing Creation, Barbarian Assault, Fist of Guthix, Duel Arena, Mobilising Armies, Clan Wars (Safe)** | **Safe** | `0` items lost, `0` gravestone spawned; stats/poison/TB cleared; BoB items retained. |
| **Overworld PvM, Barrows, GWD, DKs, KQ, KBD, Giant Mole, Tormented Demons, Corporeal Beast** | **Dangerous (Static + Gravestone)** | Keep `3` (`+1` Protect Item, `0` if skulled) by High Alch value; remaining items + BoB contents placed under **Gravestone** (`3–6 min` base, blessable to `60 min`). |
| **Instanced Quest Bosses & Solo Instances** (e.g., *Bork*, *Phoenix Lair*, *While Guthix Sleeps* / *Temple at Senntisten* instances) | **Dangerous (No Gravestone)** | Keep `3` (`+1` Protect Item); **ALL dropped items are permanently lost** when the instance closes upon death! |
| **PvP Worlds / Bounty Hunter Worlds** | **Dangerous (PvP)** | Permanent Skull (`0` kept, or `+1` on `+1` BH worlds); no gravestone; system-rolled EP loot pile spawns for killer. |

#### 2.8.2 Gravestones (Canonical 2009 Timers — Pre-Feb 2011 Doubling)
Spawned on PvM death (outside Wilderness, PvP/BH Worlds, Corporeal Beast, and safe minigames) if `>= 1` item is dropped. Bound to the **specific world** where death occurred. Timer continues counting down while logged out.

| Gravestone | Cost | 2009 Base Duration | Prerequisite / NPC |
| :--- | :--- | :--- | :--- |
| **Memorial Plaque** | Free (Default) | `3 min` (`300 ticks`) | Father Aereck (Lumbridge) |
| **Flag** | `50 gp` | `3 min` | Father Aereck (Restless Ghost) |
| **Small Gravestone** | `500 gp` | `3 min` | Father Aereck (Restless Ghost) |
| **Ornate Gravestone** | `5,000 gp` | `4 min` (`400 ticks`) | Father Aereck (Restless Ghost) |
| **Font of Life / Stele** | `50,000 gp` | `5 min` (`500 ticks`) | Blasidar (Keldagrim; Giant Dwarf) |
| **God Symbols** (Sara/Zam/Guthix/Bandos/Armadyl/Ancient) | `50,000 gp` | `5 min` | Blasidar (Giant Dwarf + God Quest) |
| **Angel of Death** | `500,000 gp` | `6 min` (`600 ticks`) | Blasidar (Giant Dwarf) — **Max 2009 Gravestone** |

*(Note: Royal Dwarven Gravestone was released Feb 2011 and is excluded.)*

**Gravestone State Transitions:**
- `Active` -> (`60s` remaining) -> `Broken` -> (`30s` remaining) -> `Collapsing` -> (`0s`) -> **Collapse** (items become publicly visible for `60s`, then despawn).
- **Repair:** Any player can repair a gravestone to reset its timer up to `5 minutes` (repeatable).
- **Bless:** Another player with **`70+ Prayer`** can bless a gravestone (cannot bless own grave), extending its timer to **`60 minutes`** from blessing.
- **Demolish:** Owner may demolish their own grave to immediately reveal/pick up items.
- **Double Death:** Dying a second time removes the first gravestone visual, though items from grave #1 remain protected for its original remaining timer.

---

#### 2.8.3 2009 PvP Worlds (Oct 2008) & Bounty Hunter Worlds (May 2009)

##### Entry & Death Rules (Post–July 2009)
- **Minimum Requirement:** Combat Level `>= 20` (excluding Summoning). No lent/borrowed items allowed.
- **Login/Teleport Immunity:** `~5 seconds` (`8 ticks`) immunity on login/teleport (throttled if spammed).
- **Permanent Skull & Protect Item (Post–15 Jul 2009):**
  - **Standard PvP & BH Worlds:** All players are permanently skulled; **Protect Item prayer/curse is DISABLED** (0 items kept on death).
  - **`+1 Item` BH Worlds (Added 17 Jul 2009):** Players automatically keep their **1 highest High-Alch value item** on death (without needing Protect Item). Risk minimum (`25k` F2P / `75k` P2P) must be met **excluding** the protected +1 item.

##### Combat Level Bracket Formula
- **PvP Worlds (Global Map):**
  ```text
  RangeDelta = floor(0.10 * EffectiveCombatLevel + 5 + WildernessLevel)
  Attackable = [EffectiveCombatLevel - RangeDelta, EffectiveCombatLevel + RangeDelta]
  ```
  - Example: Level `100` in Lumbridge (`WildernessLevel = 0`) -> `RangeDelta = 15` -> attacks `85..115`.
  - Asymmetric retaliation: If A can attack B (`B in A.Attackable`) even when `A not in B.Attackable`, B is permitted to retaliate against A.
- **Bounty Hunter Worlds (Wilderness Only; Edgeville + GE + Monastery safe):**
  - Uses classic Wilderness level bracket: `Attackable = [CL - WildyLevel, CL + WildyLevel]`.

##### Safezones & 10-Second Grace Countdown
- Safezones (Banks, GE, Respawn hubs, Skill Guilds, Edgeville in BH) display a **Safezone icon**.
- **10-Second Countdown Timer (`17 ticks`):** Running into a safezone while in combat starts a `10s` countdown. During this countdown, **only the player(s) who triggered combat** may continue attacking you inside the safezone. Stepping back out and re-entering while in combat resets the timer to `10s`.

##### Bounty Hunter Target System (BH Worlds)
- **Target Bar:** 8-segment bullseye HUD (`7.5 minutes` per segment = `60 minutes` max).
- **Assignment:** After `30 minutes` in a dangerous zone (or `60 minutes` for wider search matching `>= 50%` bar players), two suitable players are mutually assigned as **Targets** (flashing yellow arrow + name).
- **Cooldown:** `30 minutes` after killing a target before eligible for a new one; `10 minutes` if target logs out.
- **Target Privileges:** Can PJ/interrupt a target in Single-Way combat. Killing a target grants `+1` hour equivalent Hotzone EP bonus to the drop roll, `3x` chance to roll actual items from the target's risked gear, and `1–5` Ancient Artefacts.

##### Earning Potential (EP), Hotzones & Drop Potential (DP) Loot System
Because Free Trade was restricted in 2009, PvP/BH kills did **NOT** drop the victim's exact inventory; instead, the server generated randomized loot from the **PvP Drop Table** scaled by the killer's **EP** and the victim's **risked wealth**.

| Parameter | F2P Worlds | P2P Worlds |
| :--- | :--- | :--- |
| **Minimum Risk to Gain EP** | `25,000 gp` | `75,000 gp` (excluding +1 item on +1 worlds) |
| **EP Gain Rate — Hotzone** (Varrock, Falador, Ardougne, Wilderness, etc.) | `+25%` per `30 min` (min `+15%` if intermittent) | `+25%` per `30 min` (cap `100%`) |
| **EP Gain Rate — Non-Hotzone (Coolzone)** | `+10%` per `30 min` (hard cap **`40%`**) | `+10%` per `30 min` (hard cap **`40%`**) |
| **Anti-Abuse (Oct 2009)** | Fun weapons & Wind Strike grant `0` EP; repeated mutual kills ("26k/76k tricking") apply severe DP penalty. | Same; victim must also carry `>= 75k` for top-tier drops. |

##### Exclusive 2009 PvP / BH Loot Drops
1. **Ancient Artefacts** (Sold to Mandrith in Edgeville or Nastroth in Lumbridge for fixed GP):
   - *F2P & P2P:* Broken statue headdress (`5k`), Third age carafe (`10k`), Bronzed dragon claw (`20k`), Ancient psaltery bridge (`30k`), Saradomin amphora (`40k`), Bandos scrimshaw (`50k`).
   - *P2P Only:* Saradomin carving (`75k`), Zamorak medallion (`100k`), Armadyl totem (`150k`), Guthixian brazier (`200k`), Ruby chalice (`250k`), Bandos statuette (`300k`), Saradomin statuette (`400k`), Zamorak statuette (`500k`), Armadyl statuette (`750k`), Seren statuette (`1,000k`), **Ancient statuette (`5,000,000 gp`)**.
2. **Ancient Warriors' Equipment (P2P):**
   - Sets: **Vesta's** (Offensive Melee: Chainbody, Plateskirt, Longsword, Spear), **Statius's** (Defensive Melee: Full Helm, Platebody, Platelegs, Warhammer), **Morrigan's** (Ranged: Coif, Leather Body, Chaps, Javelins, Throwing Axes), **Zuriel's** (Magic: Hood, Robe Top, Robe Bottom, Staff).
   - **Normal (Lvl 78 req):** Lasts **`60 minutes` of combat**, has Special Attacks / Miasmic spells.
   - **Corrupt (Lvl 20 req):** Identical stats, lasts **`15 minutes` of wear** (even out of combat), **NO special attacks**.
3. **Corrupt Dragon Equipment (F2P & P2P):** Identical stats to Dragon (Chain, Med, Legs/Skirt, Sq, Dagger, Scimitar, Mace, Longsword, Battleaxe, Spear), lasts **`30 minutes` of wear**, **NO special attacks**.
4. **Brawling Gloves (P2P, 13 Skills — Released 15 Oct 2008):**
   - **Sources & Tradeability:** Untradeable (`0` combat stats, `0 kg` weight) rare drops from **Revenants** (normal worlds), **Chaos Elemental**, and high-EP PvP/BH kills. **High Level Alchemy** yields a flat **`30,000 gp`** regardless of remaining charges (canonical `1`-charge alch meta).
   - **Strict 2009 World & Wilderness Multiplier Matrix:** In December 2009 (prior to the Feb 2011 PvP World removal), Brawling Gloves grant bonus XP **ONLY on PvP Worlds and Bounty Hunter Worlds** (`1.0x` / `0` charges consumed on normal worlds):
     - **PvP / BH World — Outside Wilderness** (including Safezones, Hotzones, and POH on PvP Worlds): **`1.5x` XP (`+50%`)**. *(E.g., Dragon Bones on a PvP-world POH Gilded Altar + 2 lit burners = `252 × 1.5 = 378.0 XP`/bone; did NOT work at Ectofuntus until June 2010.)*
     - **PvP / BH World — Inside Dangerous Wilderness** (excluding safe enclaves like Mage Arena Bank): **`4.0x` XP (`+300%`)**.
   - **Exact 13-Glove Roster, Initial Charge Caps (at Level 99) & Depletion Rules:**
     - **Non-Combat Gloves (`1` charge consumed per XP-granting skill action; disintegrates to dust at `0`):**
       - `Brawling gloves (Agility)`: **`439`** charges (equipping only on final course lap obstacle consumes `1`–`2` charges for full `1.5x`/`4.0x` lap bonus; Wilderness Course unlocked on BH worlds 13 Oct 2009).
       - `Brawling gloves (Cooking)`: **`1,202`** charges (`1` per cooked item or fermented wine).
       - `Brawling gloves (Firemaking)`: **`1,277`** charges (`1` per lit log or pyre ship).
       - `Brawling gloves (Fishing)`: **`442`** charges (`1` per fish caught).
       - `Brawling gloves (Hunter)`: **`336`** charges (`1` per caught creature / checked trap).
       - `Brawling gloves (Mining)`: **`700`** charges (`1` per ore mined).
       - `Brawling gloves (Prayer)`: **`1,274`** charges (`1` per buried or altar-offered bone).
       - `Brawling gloves (Smithing)`: **`434`** charges (`1` per smelted bar or anvil-smithed item).
       - `Brawling gloves (Thieving)`: **`715`** charges (`1` per successful pickpocket, stall, or Pyramid Plunder urn/chest).
       - `Brawling gloves (Woodcutting)`: **`925`** charges (`1` per chopped log or Choking Ivy chop).
       - *(Note: Combining Stealing Creation `2x` tools with Brawling Gloves consumes `2` glove charges per action, finishing the gloves `2x` faster for the same total bonus XP.)*
     - **Combat Gloves (deplete by XP gained across boosted skills, disintegrating at `0`):**
       - `Brawling gloves (Melee)` (boosts `Attack`, `Strength`, `Defence`, `Hitpoints`): **`3,188`** charges (`1` charge per `100` base XP per boosted skill per kill, min `1`/kill).
       - `Brawling gloves (Ranged)` (boosts `Ranged`, `Defence`, `Hitpoints`): **`797`** charges (`1` charge per `100` base XP per boosted skill per kill, min `1`/kill).
       - `Brawling gloves (Magic)` (boosts `Magic`, `Defence`, `Hitpoints` in combat; also `1` charge per non-combat XP spell cast): **`797`** charges.

---

### 2.9 Dwarf Multicannon, God Books, Ava's Devices, Ring of Recoil & Passive Gear

#### 2.9.1 Dwarf Multicannon (Quest: *Dwarf Cannon*)
- **Components & Cost:** `4` pieces (`Cannon base`, `Cannon stand`, `Cannon barrels`, `Cannon furnace`) purchased from **Nulodion** (south of Ice Mountain) for **`750,000 gp`** (set) or `200,625 gp` per piece.
- **Ammunition:** **Cannonballs** (`35` Smithing, `1` Steel bar + Ammo mould → `4` Cannonballs, `25.6` XP, `9` ticks/bar).
- **Capacity & Rotation:**
  - Holds up to **`30` Cannonballs** at once (reloadable by clicking cannon).
  - Rotates **clockwise** through **`8` directions** (`N -> NE -> E -> SE -> S -> SW -> W -> NW`), advancing `1` direction per **`600 ms` tick** (`8` ticks = `4.8s` per full revolution).
- **Combat & Accuracy:**
  - **Max Hit:** **`30`** (1–99 scale; does **not** scale with Ranged level or Ranged Strength).
  - **Accuracy:** Uses the owner's **highest equipped Attack bonus** (Melee Stab/Slash/Crush OR Ranged Attack) vs the target NPC's corresponding Defence roll.
  - **XP Awarded:** **`2.0 × damageDealt` Ranged XP** (`0` Hitpoints XP; `0` XP on `0` hits).
  - **Line-of-Sight & Single/Multi Rules:** Checks `ClipFlag.OBJECT_PROJECTILE` LoS within `~15` tiles. In **Multi-Way** combat, fires at any valid NPC in the current facing sector. In **Single-Way** combat, fires **only** if the owner is not in combat OR **only** at the NPC currently engaged with the owner.
  - **Double-Hit Tiles:** Large NPCs (`>= 2×2`) positioned on specific diagonal/edge tiles relative to the cannon's SW anchor intersect two adjacent firing cones and can be hit **twice per 8-tick rotation**.
- **25-Minute Decay & Reclaim:**
  - Decays **`25 minutes` (`2,500` ticks)** after placement (warning at `20 minutes` / `2,000` ticks). Clicking `Repair` or picking up and re-placing resets the timer.
  - If decayed (or lost on logout/disconnect), the owner can **reclaim all 4 parts for free** from **Nulodion**.
- **Prohibited Zones:** Cannot be set up in **Kuradal's Dungeon**, **Chaos Tunnels**, **God Wars Dungeon**, **Corporeal Beast Lair**, **King Black Dragon Lair**, **Tormented Demons Cavern**, **Barrows**, **Fight Cave/Pits**, **Fremennik Slayer Dungeon**, **Slayer Tower**, **Entrana**, **POH**, **Grand Exchange**, or **Minigames**.

#### 2.9.2 God Books (*Horror from the Deep*)
Obtained as **Damaged Books** from **Jossik** (Lighthouse) after *Horror from the Deep*. Filling a Damaged Book with its `4` matching **God Pages** (from Level 1–3 Treasure Trails) creates a completed untradeable `SHIELD`-slot book (reclaimable for free from Jossik if lost once completed; cannot be alched):
| God Book | Alignment | Attack Bonuses | Defence Bonuses | Prayer Bonus | Special Action |
|---|---|---|---|---:|---|
| **Holy Book** | Saradomin | `+0` | `+8` all (Stab/Slash/Crush/Mag/Rng) | `+5` | Preach; Bless Holy/Unholy Symbols (`50` Prayer, costs `6` Prayer pts) |
| **Unholy Book** | Zamorak | `+8` all (Stab/Slash/Crush/Mag/Rng) | `+0` | `+5` | Preach; Bless Holy/Unholy Symbols |
| **Book of Balance** | Guthix | `+4` all | `+4` all | `+5` | Preach; Bless Holy/Unholy Symbols |

*(Note: Armadyl [Book of Law], Bandos [Book of War], and Zaros [Book of Darkness] God Books were released in 2011/2014 and are strictly excluded.)*

#### 2.9.3 Ava's Attractor & Ava's Accumulator (*Animal Magnetism*, Dec 2006)
Untradeable `CAPE`-slot magnetic devices obtained from **Ava** in Draynor Manor (`4.5 kg`). *(Strict Era Exclusions: Ava's Alerter [Dec 2010], Ava's Assembler [OSRS 2018], and Ranging Skillcape passive ammo saving [OSRS 2015] did NOT exist in Dec 2009.)*

| Device | Ranged Req | Replacement / Upgrade Cost (Ava) | Bonuses | Auto-Saved (to Quiver/Weapon) | Dropped on Target Tile | Broken on Impact | Avg Shots / Ammo |
|---|---:|---|---|---:|---:|---:|---:|
| **Ava's Attractor** | `30` | `999 gp` (or `75` Iron Arrows + `999 gp`) | `+2` Rng Atk, `+2` Mag Def | **`60%`** (`75%` of unbroken) | **`20%`** | **`20%`** | `2.50` |
| **Ava's Accumulator** | `50` | Attractor (or `999 gp`) + **`75` Steel Arrows** | `+4` Rng Atk, `+1` Slash Def, `+4` Mag Def | **`72%`** (`90%` of unbroken) | **`8%`** | **`20%`** | `3.57` |

- **Eligible vs Excluded Ammunition:**
  - **Supported:** Standard & Poisoned Arrows, Crossbow Bolts (including Broad & Enchanted gem bolts, plus Steel Bolts added 13 Oct 2009; **excludes** Bone Bolts, Silver Bolts, and Karil's Bolt Racks), Darts, Throwing Knives, Throwing Axes, Javelins, and Obsidian Rings (`Toktz-xil-ul`).
  - **Never Retrieved (100% Consumed on Shot):** Chinchompas, Salamander Tar, Hand Cannon Shots, Karil's Bolt Racks, Crystal Bow charges.
- **Obstacle / Reachability Block:** If no walkable path / unobstructed line exists to retrieve ammo (e.g., shooting across a solid table, wall, or fence), auto-retrieval is suppressed for that shot (`80%` drops on target's tile, `20%` breaks).
- **Metallic Torso Interference Check (`ItemDef.metallicTorsoInterference`):**
  - Equipping a magnetic-interfering `BODY`-slot item **completely disables** both ammo retrieval and periodic junk generation (`"Your armour interferes with Ava's device."`):
    - **Interferes (`true`):** All Bronze–Dragon/Corrupt/Barrows/Bandos/Statius/Vesta platebodies & chainbodies, Granite Body, Rock-shell Plate, **Fighter Torso**, Proselyte/Initiate Hauberks, **Ahrim's Robetop**, Varrock Armour 1–3.
    - **Does NOT Interfere (`false`):** Leather, Hardleather, Studded Body, Snakeskin, Green–Black/Blessed Dragonhide, **Spined Body**, **Karil's Leathertop**, **Morrigan's Leather Body**, **Void Knight Top**, Armadyl Chestplate, Frog-leather, Mystic/Infinity/Zuriel's/Splitbark/Skeletal tops.
- **Periodic Magnetic Junk Generation:** Every **`300–350 ticks` (`3.0–3.5 minutes`)** while worn without torso interference, generates `1` random item directly into the ammo slot (if matching) or inventory (or at player's feet if full):
  - *Attractor:* Iron arrow (dominant weight), iron dart, iron knife, iron ore, iron med/full helm, toy mouse.
  - *Accumulator:* **Steel arrow** (`~90%+`), steel bolts (Oct 2009), steel dart, steel knife, steel med helm, iron ore, iron nails, toy mouse.
- **Minigame Cape Integration:** Using an Accumulator on **Lanthus** (Castle Wars lobby) or **Nomad** (Soul Wars lobby) permanently unlocks its `72%` ammo-saving passive while wearing the mandatory team cape inside those minigames.

#### 2.9.4 Ring of Recoil (Lvl-1 Enchant Sapphire Ring)
- **Properties:** P2P Only, `RING` slot, `+0` combat bonuses, tradeable when unequipped.
- **Exact Recoil Damage Formula (1–99 Hitpoints Scale):**
  Whenever the wearer takes a direct combat hit with `damageDealt >= 1` from an attackable Player or NPC:
  ```text
  rawRecoil    = floor(damageDealt * 0.10) + 1
  recoilDamage = min(player.recoilChargesRemaining, rawRecoil)
  ```
  - Examples: `1–9` dmg → **`1`** recoil; `10–19` dmg → **`2`** recoil; `20–29` dmg → **`3`** recoil; `40` dmg → **`5`** recoil.
  - Hits of `0` (misses, splashes, or prayer-blocked `0`s), poison, disease, Overload self-damage, and environmental damage deal **`0` recoil** and consume **`0` charges**.
- **Player-Bound `40`-Damage Charge Counter (`varp`-backed):**
  - `recoilChargesRemaining` (`1..40`, initialized to `40`) is stored **on the `PlayerEntity`**, NOT per ring item!
  - Decrements by `recoilDamage` on each proc. When `recoilChargesRemaining == 0`, the currently equipped Ring of Recoil **shatters** (deleted from `RING` slot with `"Your Ring of Recoil has shattered."`) and `recoilChargesRemaining` resets to **`40`**.
  - Swapping to a fresh Ring of Recoil from inventory/bank when `recoilChargesRemaining == 1` will shatter the fresh ring on the next `1` recoil damage.
- **PvM / PvP & XP Interaction:** Awards **`0` combat XP** (canonical skiller boss-kill mechanic). Stacks simultaneously on the same tick with **Vengeance** (`floor(dmg * 0.75)`) and **Deflect Curses** (`floor(preMitigationDmg * 0.10)`). Pure recoil kills with zero player attack rolls/splashes do not award loot ownership on standard monsters unless the player also tags the NPC (e.g., via a `0`-damage spell splash).

#### 2.9.5 Obsidian Equipment & Berserker Necklace (*24 Carat Update*, Apr 2007)
- **Berserker Necklace (`id: 11128`):** Crafted via `Lvl-6 Enchant` (`87` Magic) on an Onyx Necklace.
  - **Stats (`NECK` slot, `0` level req):** Stab/Slash/Crush Atk **`-10`**, Magic/Ranged Atk `+0`, All Defences (Stab/Slash/Crush/Magic/Ranged) **`-20`**, Melee Strength **`+7`**, Prayer `+0`.
  - **Passive `+20%` Damage Set Bonus:** Multiplying Melee `MaxHit` by **`1.20x`** (`floor(MaxHit * 1.20)`, see §2.3.2 step 3) when wielding any of the **4 TzHaar Obsidian Melee Weapons**:
    1. **`Toktz-xil-ak`** (Obsidian Sword — `60` Atk, 1H, `4`-tick): `+47` Stab, `+38` Slash, **`+49` Melee Str**.
    2. **`Tzhaar-ket-om`** (Obsidian Maul — `60` Str [**`1` Atk req!**], 2H, `7`-tick): `+80` Crush, **`+85` Melee Str** (canonical Obby Mauler pure KO weapon).
    3. **`Tzhaar-ket-em`** (Obsidian Mace — `60` Atk, 1H, `5`-tick): `+48` Crush, `+52` Melee Str.
    4. **`Toktz-xil-ek`** (Obsidian Knife/Dagger — `60` Atk, 1H, `4`-tick): `+30` Stab, `+25` Slash, `+27` Melee Str.
  - **Non-Boosted TzHaar Gear:** **Toktz-ket-xil** (Obsidian Shield, `60` Def, `+5` Melee Str, high Ranged/Melee Def) and **Toktz-xil-ul** (Obsidian Throwing Rings, `60` Ranged, `4`-tick Rapid, `+49` Ranged Str) do **not** receive the `+20%` Berserker Necklace bonus. *(Obsidian Plate Armour was OSRS 2017 — strictly excluded!)*

#### 2.9.6 Other Notable 2009 Passive & Milestone Equipment
| Item / Set | Slot & Reqs | Acquisition | Bonuses & Exact 2009 Passive Mechanics |
|---|---|---|---|
| **Regen Bracelet** | `HANDS` (`0` reqs!) | `Lvl-6 Enchant` Onyx Bracelet (`87` Mag) or Corporeal Beast | Buffed 29 Sep 2008: `+8` Stab/Slash/Crush Atk, `+3` Mag Atk, `+7` Rng Atk; `+6` Melee/Rng Def, `+3` Mag Def; **`+7` Melee Str** (BiS `1`-Def pure gloves). **Passive:** Doubles natural HP regen (`2 HP / 60s`); stacks with **Rapid Heal** (`2 HP / 30s` = **`4 HP/min`**). |
| **Fighter Torso** | `BODY` (`40` Def) | Barbarian Assault (`375` pts × 4 roles + 1 Queen kill) | `-40` Mag Atk; `+62` Stab, `+85` Slash, `+62` Crush, `-10` Mag, `+67` Rng Def; **`+4` Melee Str** (ties Bandos Chestplate). Untradeable; interferes with Ava's devices. |
| **Rock-shell Armour** | 5-pc (`40` Def, *Fremennik Trials*) | Crafted from Rock-shell chunks (Waterbirth) | Melee power armour equivalent to Rune Plate: Helm, Plate (`+82/+80/+72` Mel Def), Legs, Gloves, Boots. |
| **Spined Armour** | 5-pc (`40` Def, `40` Rng, *Fremennik Trials*) | Crafted from Dagannoth hides + spines | Ranged armour equivalent to Green D'hide (+ helm/gloves/boots): Helm (`+6` Rng), Body (`+15` Rng), Chaps (`+8` Rng), Gloves, Boots. |
| **Skeletal Armour** | 5-pc (`40` Def, `40` Mag, *Fremennik Trials*) | Crafted from Dagannoth hides + skulls/ribs | Magic armour (`+19` total Mag Atk): Helm (`+3`), Top (`+8`), Bottoms (`+5`), Gloves (`+2`), Boots (`+1`). |
| **Amulet of Nature** | `NECK` (`0` reqs; max `1` owned) | Emerald Amulet + Magic String + `Lvl-2 Enchant` | Untradeable. `Use` on any **1 Farming patch** to bind it. Sends instant chat alert + chime (`"A low hum resonates from the Amulet of Nature..."`) whenever the bound patch becomes **diseased**, **dies**, or **completes growth**; `Rub` inspects live status remotely. |
| **Ring of Charos `(a)` / `(a)(i)`** | `RING` (*Creature of Fenkenstrain* + *Garden of Tranquillity*) | Wise Old Man enchant; `(a)(i)` imbued 8 Jul 2009 at Mobilising Armies (`106,000` credits) | Unlocks `[Charm]` dialogue persuasion: **`50%` off Charter Ships**, **`100 gp` Magic Carpets** (`50%` off), free Shantay Pass, free Port Phasmatys gate (`0` Ecto-tokens), `1,250 gp` Blast Furnace fee (`50%` off), Werewolf Agility Course entry. `(a)(i)` adds minor all-style combat stats. |

---

## Section 3: Prayer, Ancient Curses, Magic Spellbooks & Summoning (Canonical Snapshot: December 2009)

> **Era Boundary**: RS2 HD (Dec 2009, ~rev 550–578). Hitpoints, Prayer Points, and Summoning Points all operate on the **1–99 integer scale** (Constitution 10x LP was March 2010; 10x Prayer Points was Sep 2011; 10x Summoning Points was Aug 2018).
> **Included**: 27 Standard Prayers (1–70, incl. Protect from Summoning, Chivalry, Piety), 20 Ancient Curses (released 3 Dec 2009 with *The Temple at Senntisten*), Standard Spellbook (incl. 2 Sep 2009 Autocast overhaul & 17 Nov 2009 Surge spells), Ancient Magicks (16 core + 4 Miasmic spells + 8 teleports), Lunar Spellbook (39 spells through Sep 2007), Summoning (Jan 2008 – Dec 2009).
> **Strictly Excluded**: Rigour/Augury/Rapid Renewal (2010 Dungeoneering), Prayer Renewal (2011), Frost Dragon Bones (2010), Demonic Ashes (2011), Storm of Armadyl / Polypore Staff (2011), Livid Farm Lunar spells & Tune Bane Ore (2011), Spin Flax (2018), Meerkats (2010), Ghast familiar (2011), Dungeoneering/Nihil/Pack Mammoth familiars.

---

### 3.1 Prayer System Core

#### 3.1.1 State & Tick-Based Drain Engine
- **Tick Length**: `0.6s` (600 ms).
- **Prayer Points**: Integer `0..maxPrayer` (normally `1..99`; altars may temporarily boost above base level).
- **Internal Drain Counter**: Integer `drainCounter` (initialized to `0`, persists across ticks while prayers are active; resets to `0` on full drain or recharge).
- **Drain Resistance**:
  ```text
  drainResistance = 60 + 2 * prayerBonus
  ```
  - Every `+1` Prayer Bonus increases prayer duration by `+3.333%` (`1/30`). At `+30` Prayer Bonus, duration is `2.0x` base.
  - Prayer Bonus does **not** reduce environmental/NPC prayer drain (e.g., Barrows crypts, Spirit Tz-Kih, Smite, Soul Split).
- **Per-Tick Drain Resolution** (runs every 0.6s game tick if `activePrayers.length > 0`):
  ```text
  totalDrainEffect = sum(p.drainEffect for p in activePrayers)
  drainCounter += totalDrainEffect
  while drainCounter >= drainResistance:
      drainCounter -= drainResistance
      prayerPoints = max(0, prayerPoints - 1)
      if prayerPoints == 0:
          deactivateAllPrayers()
          drainCounter = 0
          break
  ```
- **Seconds per Prayer Point**:
  ```text
  secondsPerPoint = 0.6 * (60 + 2 * prayerBonus) / totalDrainEffect
                  = (36 / totalDrainEffect) * (1 + prayerBonus / 30)
  ```
- **1-Tick Prayer Flicking**: Turning a prayer ON and OFF within the same tick avoids incrementing `drainCounter` on the drain phase while still applying combat/protection checks during that tick's combat resolution.

#### 3.1.2 Quick-Prayers (Released 25 Mar 2009)
- Located on the **Prayer Orb** adjacent to the minimap.
- **Left-click**: Toggles all selected quick-prayers ON (if none active) or turns **all** active prayers OFF (if any prayer is currently active).
- **Right-click → "Select quick prayers" / "Select quick curses"**: Opens preset selector respecting mutual exclusion rules.
- **Book Persistence**: Standard Quick-Prayers and Ancient Quick-Curses are stored in separate bitmasks; switching prayer books preserves both presets.

#### 3.1.3 Altar Recharging & Special Altars
- **Standard Altar**: Restores `prayerPoints = max(prayerPoints, basePrayerLevel)` (never lowers boosted points).
- **Bonus Altars**:
  | Altar | Location | Recharge Formula |
  | :--- | :--- | :--- |
  | **Monk Altar** | Edgeville Monastery (2nd floor, req. 31 Prayer) | `basePrayerLevel + 2` |
  | **Nature Grotto Altar** | Filliman Tarlock's Camp, Mort Myre (after *Nature Spirit*) | `basePrayerLevel + 2` |
  | **Elidinis Statuette** | Nardah (after *Spirits of the Elid*) | `basePrayerLevel + 2` (+ restores HP & cures poison) |
  | **Seers' Village Altar** | Seers' Village Church (Hard Seers' Diary) | `basePrayerLevel + 2` |
  | **Altar of Zaros** | Senntisten Temple beneath Digsite (*The Temple at Senntisten*) | `floor(basePrayerLevel * 1.15)` (+ book switch) |
- **Other Recharge Sources**:
  - **Falador Shield 1/2/3**: Once/day restores 25% / 50% / 100% of `basePrayerLevel`.
  - **Saradomin Godsword Spec** (50% spec): Restores `floor(damage * 0.25)` Prayer Points (min 5 on hit ≥ 1) and `floor(damage * 0.50)` HP (min 10).
  - **Ancient Mace Spec** (100% spec): Restores Prayer Points equal to damage dealt (can boost over base level); drains PvP target's Prayer by same amount.

#### 3.1.4 Prayer-Restoring Potions (1–99 Scale)
All restoration formulas are capped at `basePrayerLevel`. Carrying a **Holy Wrench** (from *Rum Deal*) adds `+2%` scaling (`+1` to `+2` extra points per dose).

| Potion | Base Restore Formula (per dose) | With Holy Wrench | Additional Effects |
| :--- | :--- | :--- | :--- |
| **Prayer Potion** | `floor(7 + basePrayer * 0.25)` | `floor(7 + basePrayer * 0.27)` | None |
| **Super Restore** | `floor(8 + basePrayer * 0.25)` | `floor(8 + basePrayer * 0.27)` | Restores all drained combat/non-combat stats (`floor(8 + lvl * 0.25)`) & Summoning points |
| **Sanfew Serum** | `floor(9 + basePrayer * 0.25)` | `floor(9 + basePrayer * 0.27)` | Super Restore + cures poison/disease + 6m poison immunity |
| **Zamorak Brew** | `floor(basePrayer * 0.10)` | `floor(basePrayer * 0.12)` | `+floor(0.20*BaseAtk)+2` Atk, `+floor(0.12*BaseStr)+2` Str, `-floor(0.10*CurDef)-2` Def, non-lethal self-damage `floor(CurHP * 0.10) + 2` (min `1` HP left) |
| **Jangerberries** | `+1` Prayer Point | `+1` | +2 Atk, +2 Str, -1 Def, +2 HP |

#### 3.1.5 Bone Offering: Burying, POH Gilded Altar & Ectofuntus
- **Burying Bones**: 1.0x Base XP, 2-tick action delay (1.2s).
- **POH Chapel Altars**: Use bones on altar (supports Offer-X as of 2009; manual clicking ~2 ticks/bone, auto Offer-X ~3 ticks/bone).
  - **Incense Burners**: Light with `1 Clean Marrentill` + `Tinderbox`. Each lit burner adds `+0.5x` (`+50%`) base XP (max 2 burners = `+1.0x`). Burn duration: **2 min 10 sec (217 ticks)**. Candles/torches give `0%` bonus.
  - **Altar Multipliers** (No Burner / 1 Lit / 2 Lit): Oak (45 Con): `1.0x / 1.5x / 2.0x` | Teak (50): `1.1x / 1.6x / 2.1x` | Cloth (56): `1.25x / 1.75x / 2.25x` | Mahogany (60): `1.5x / 2.0x / 2.5x` | Limestone (64): `1.75x / 2.25x / 2.75x` | Marble (70): `2.0x / 2.5x / 3.0x` | **Gilded Altar (75 Con)**: `2.5x / 3.0x / 3.5x`.
- **Ectofuntus** (Port Phasmatys): Grind bone into bonemeal (top floor) + collect bucket of slime (basement) + worship Ectofuntus → **4.0x Base XP** + 5 Ecto-tokens per offering.

##### 2009 Bone XP Table (Excludes 2010 Frost Dragon Bones & 2011 Demonic Ashes)
| Bone Type | Bury (1.0x) | Gilded Altar + 2 Burners (3.5x) | Ectofuntus (4.0x) |
| :--- | :---: | :---: | :---: |
| Bones / Wolf / Burnt | 4.5 | 15.75 | 18.0 |
| Monkey / Zombie Monkey | 5.0 | 17.5 | 20.0 |
| Bat Bones | 5.3 | 18.55 | 21.2 |
| Big / Jogre Bones | 15.0 | 52.5 | 60.0 |
| Large Monkey Bones | 18.0 | 63.0 | 72.0 |
| Zogre Bones | 22.5 | 78.75 | 90.0 |
| Shaikahan Bones | 25.0 | 87.5 | 100.0 |
| Babydragon Bones | 30.0 | 105.0 | 120.0 |
| Wyvern Bones | 50.0 | 175.0 | 200.0 |
| **Dragon Bones** | 72.0 | 252.0 | 288.0 |
| Fayrg Bones | 84.0 | 294.0 | 336.0 |
| Raurg Bones | 96.0 | 336.0 | 384.0 |
| **Dagannoth Bones** | 125.0 | 437.5 | 500.0 |
| **Ourg Bones** | 140.0 | 490.0 | 560.0 |

---

### 3.2 Standard Prayer Book (Levels 1–70 — All 27 Prayers)

#### 3.2.1 Mutual Exclusion Bitmask Groups
When activating a prayer, automatically deactivate any active prayer sharing an exclusion bit:
- **Bit 0 (`DEF`)**: Defence boost (`Thick Skin`, `Rock Skin`, `Steel Skin`, `Chivalry`, `Piety`)
- **Bit 1 (`STR`)**: Melee Strength boost (`Burst of Strength`, `Superhuman Strength`, `Ultimate Strength`, `Chivalry`, `Piety`)
- **Bit 2 (`ATK`)**: Melee Attack boost (`Clarity of Thought`, `Improved Reflexes`, `Incredible Reflexes`, `Chivalry`, `Piety`)
- **Bit 3 (`RNG`)**: Ranged boost (`Sharp Eye`, `Hawk Eye`, `Eagle Eye`, `Chivalry`, `Piety`)
- **Bit 4 (`MAG`)**: Magic boost (`Mystic Will`, `Mystic Lore`, `Mystic Might`, `Chivalry`, `Piety`)
- **Bit 5 (`OVR_CMB`)**: Combat Overhead (`Protect from Magic`, `Protect from Missiles`, `Protect from Melee`, `Retribution`, `Redemption`, `Smite`)
- **Bit 6 (`OVR_SUM`)**: Summoning Overhead (`Protect from Summoning`, `Retribution`, `Redemption`, `Smite`) — *allows `Protect from Summoning` + one combat Protect prayer simultaneously, but excludes Retribution/Redemption/Smite*.
- **Bit `0x00` (`NONE`)**: Stacks freely with all prayers (`Rapid Restore`, `Rapid Heal`, `Protect Item`).

> *Note*: In RS2, Ranged prayers (`Sharp/Hawk/Eagle Eye`) and Magic prayers (`Mystic Will/Lore/Might`) also exclude Attack/Strength prayers (i.e., only one offensive style tree may be active at a time), though Defence (`Steel Skin`) stacks with Ranged or Magic prayers. Chivalry/Piety occupy `DEF | STR | ATK | RNG | MAG` (`0x1F`).

#### 3.2.2 Complete Standard Prayer Table (27 Prayers)
| # | Prayer | Lvl | P2P | Drain Effect | Sec/Pt (+0) | Overhead | Exclusion Mask | Exact Effect |
| :-: | :--- | :-: | :-: | :-: | :-: | :-: | :---: | :--- |
| 1 | Thick Skin | 1 | No | 3 | 12.0s | No | `DEF` | `+5%` Defence |
| 2 | Burst of Strength | 4 | No | 3 | 12.0s | No | `STR \| RNG \| MAG` | `+5%` Strength |
| 3 | Clarity of Thought | 7 | No | 3 | 12.0s | No | `ATK \| RNG \| MAG` | `+5%` Attack |
| 4 | Sharp Eye | 8 | No | 3 | 12.0s | No | `ATK \| STR \| RNG \| MAG` | `+5%` Ranged (accuracy & damage) |
| 5 | Mystic Will | 9 | No | 3 | 12.0s | No | `ATK \| STR \| RNG \| MAG` | `+5%` Magic (accuracy & magic def) |
| 6 | Rock Skin | 10 | No | 6 | 6.0s | No | `DEF` | `+10%` Defence |
| 7 | Superhuman Strength | 13 | No | 6 | 6.0s | No | `STR \| RNG \| MAG` | `+10%` Strength |
| 8 | Improved Reflexes | 16 | No | 6 | 6.0s | No | `ATK \| RNG \| MAG` | `+10%` Attack |
| 9 | Rapid Restore | 19 | No | 1 | 36.0s | No | `NONE` | `2x` stat regeneration rate (all skills except HP, Prayer, Summoning; 1 pt/30s vs 1 pt/60s) |
| 10 | Rapid Heal | 22 | No | 2 | 18.0s | No | `NONE` | `2x` Hitpoints regeneration rate (1 HP/30s vs 1 HP/60s) |
| 11 | Protect Item | 25 | No | 2 | 18.0s | No | `NONE` | Keep `+1` extra most-valuable item on death (not active if Red-Skulled/High-Risk) |
| 12 | Hawk Eye | 26 | No | 6 | 6.0s | No | `ATK \| STR \| RNG \| MAG` | `+10%` Ranged |
| 13 | Mystic Lore | 27 | No | 6 | 6.0s | No | `ATK \| STR \| RNG \| MAG` | `+10%` Magic |
| 14 | Steel Skin | 28 | No | 12 | 3.0s | No | `DEF` | `+15%` Defence |
| 15 | Ultimate Strength | 31 | No | 12 | 3.0s | No | `STR \| RNG \| MAG` | `+15%` Strength |
| 16 | Incredible Reflexes | 34 | No | 12 | 3.0s | No | `ATK \| RNG \| MAG` | `+15%` Attack |
| 17 | Protect from Summoning | 35 | Yes | 12 | 3.0s | Yes | `OVR_SUM` | Blocks 100% PvM / 40% PvP familiar & scroll damage; stacks with 1 combat Protect |
| 18 | Protect from Magic | 37 | No | 12 | 3.0s | Yes | `OVR_CMB` | Blocks 100% PvM / 40% PvP Magic damage; halves Bind/Snare/Entangle & Teleblock duration |
| 19 | Protect from Missiles | 40 | No | 12 | 3.0s | Yes | `OVR_CMB` | Blocks 100% PvM / 40% PvP Ranged damage |
| 20 | Protect from Melee | 43 | No | 12 | 3.0s | Yes | `OVR_CMB` | Blocks 100% PvM / 40% PvP Melee damage |
| 21 | Eagle Eye | 44 | No | 12 | 3.0s | No | `ATK \| STR \| RNG \| MAG` | `+15%` Ranged |
| 22 | Mystic Might | 45 | No | 12 | 3.0s | No | `ATK \| STR \| RNG \| MAG` | `+15%` Magic |
| 23 | Retribution | 46 | Yes | 3 | 12.0s | Yes | `OVR_CMB \| OVR_SUM` | On death: 3x3 AoE typeless hit up to `floor(basePrayer * 0.25)` (max 24 at 99) |
| 24 | Redemption | 49 | Yes | 6 | 6.0s | Yes | `OVR_CMB \| OVR_SUM` | Triggers when `0 < HP <= floor(maxHP * 0.10)`: drains all Prayer, heals `floor(basePrayer * 0.25)` |
| 25 | Smite | 52 | Yes | 20 | 1.8s | Yes | `OVR_CMB \| OVR_SUM` | Drains opponent's Prayer by `floor(damageDealt * 0.25)` in PvP |
| 26 | Chivalry | 60 | Yes | 20 | 1.8s | No | `DEF \| STR \| ATK \| RNG \| MAG` | `+15%` Atk, `+18%` Str, `+20%` Def (req. *King's Ransom* + Knight Waves + 65 Def) |
| 27 | Piety | 70 | Yes | 24 | 1.5s | No | `DEF \| STR \| ATK \| RNG \| MAG` | `+20%` Atk, `+23%` Str, `+25%` Def (req. *King's Ransom* + Knight Waves + 70 Def) |

#### 3.2.3 Detailed Standard Prayer Mechanics
- **Protection Prayers**:
  - **PvM**: Negates `100%` of matching-style damage from standard NPCs. Exceptions that hit through prayer: Verac the Defiled (25% proc ignores prayer/armour), Kalphite Queen (100% accuracy on non-matching style, partial pierce), Tormented Demons (style-switching), Corporeal Beast (magic attacks partially pierce), Chaos Elemental, Dragonfire (requires Anti-dragon shield/Antifire).
  - **PvP**: `reducedDamage = floor(normalDamage * 0.60)` (40% reduction).
  - **Magic Binds & Teleblock**: `Protect from Magic` halves `Bind` (5s→2.5s), `Snare` (10s→5s), `Entangle` (15s→7.5s), and `Teleblock` (300s→150s) **only if active on the tick the spell is cast/lands**. Does **not** reduce Ancient Magicks Ice freeze durations.
- **Redemption**: Checks immediately after any non-lethal damage reduces player HP to `<= floor(maxHP * 0.10)`. Consumes all remaining Prayer Points (sets to 0, deactivates all prayers), heals `floor(basePrayerLevel * 0.25)` HP (max 24 at 99 Prayer). Does **not** trigger if the hit kills the player (`HP <= 0`).
- **Retribution**: Triggers on player death (`HP == 0`). Deals uniform random `0..floor(basePrayerLevel * 0.25)` damage to all hostile entities in a **3x3** area centered on the dying player (single target only in single-way combat; never damages players outside PvP zones).

---

### 3.3 Ancient Curses (December 2009 Launch Spec)

#### 3.3.1 Unlock & Switching
- **Release Date**: 3 December 2009 (*The Temple at Senntisten*).
- **Requirements**: Completion of *The Temple at Senntisten* (requires *Desert Treasure*, *The Curse of Arrav*, *Devious Minds*, 125 Museum Kudos, 50 Prayer) + reading the **Ancient Hymnal**.
- **Switching**: Pray at the **Altar of Zaros** in Senntisten Temple (beneath Digsite) to switch to Ancient Curses (also grants `+15%` Prayer Point boost). Praying at any standard altar offers a prompt to revert to Standard Prayers (prompt can be toggled off at the Altar of Zaros).
- **Restricted Zones**: Disabled inside Warriors' Guild and Barbarian Assault.

#### 3.3.2 Exclusion Bitmask Groups
- **Bit 0 (`SAP`)**: All 4 Sap curses (`Sap Warrior`, `Sap Ranger`, `Sap Mage`, `Sap Spirit`) — *multiple Sap curses CAN stack with each other, but exclude all Leech curses and Turmoil*.
- **Bit 1 (`LEECH`)**: All 7 Leech curses (`Leech Attack`..`Leech Special Attack`) — *multiple Leech curses CAN stack with each other, but exclude all Sap curses and Turmoil*.
- **Bit 2 (`TURM`)**: `Turmoil` — *excludes all Sap and Leech curses; stacks with Deflects, Wrath, Soul Split, Protect Item, Berserker*.
- **Bit 3 (`OVR_CMB`)**: `Deflect Magic`, `Deflect Missiles`, `Deflect Melee`, `Wrath`, `Soul Split`.
- **Bit 4 (`OVR_SUM`)**: `Deflect Summoning`, `Wrath`, `Soul Split` — *allows `Deflect Summoning` + one combat Deflect simultaneously*.
- **Bit `0x00` (`NONE`)**: `Protect Item`, `Berserker` — *stack with everything*.

#### 3.3.3 Complete Ancient Curses Table (All 20 Curses)
| # | Curse | Lvl | Drain Effect | Sec/Pt (+0) | Overhead | Exclusion Rule | Exact Dec 2009 Effect |
| :-: | :--- | :-: | :-: | :-: | :-: | :--- | :--- |
| 1 | Protect Item | 50 | 2 | 18.0s | No | `NONE` | Keep `+1` extra item on death (unique activation animation) |
| 2 | Sap Warrior | 50 | 15 | 2.4s | No | Excludes `LEECH`, `TURM` | Drains target Atk, Str, Def by `10%`, ramping to `20%` |
| 3 | Sap Ranger | 52 | 15 | 2.4s | No | Excludes `LEECH`, `TURM` | Drains target Ranged, Def by `10%`, ramping to `20%` |
| 4 | Sap Mage | 54 | 15 | 2.4s | No | Excludes `LEECH`, `TURM` | Drains target Magic, Def by `10%`, ramping to `20%` |
| 5 | Sap Spirit | 56 | 15 | 2.4s | No | Excludes `LEECH`, `TURM` | Periodically drains `10%` of opponent's Special Attack energy (PvP) |
| 6 | Berserker | 59 | 2 | 18.0s | No | `NONE` | Boosted combat stats last `+15%` longer (`69s` / 115 ticks per decay vs `60s` / 100 ticks) |
| 7 | Deflect Summoning | 62 | 12 | 3.0s | Yes | `OVR_SUM` | Blocks 100% PvM / 40% PvP familiar damage + deflect proc (`10%` unblocked dmg) |
| 8 | Deflect Magic | 65 | 12 | 3.0s | Yes | `OVR_CMB` | Blocks 100% PvM / 40% PvP Magic damage + deflect proc (`10%` unblocked dmg); halves standard binds/TB |
| 9 | Deflect Missiles | 68 | 12 | 3.0s | Yes | `OVR_CMB` | Blocks 100% PvM / 40% PvP Ranged damage + deflect proc (`10%` unblocked dmg) |
| 10 | Deflect Melee | 71 | 12 | 3.0s | Yes | `OVR_CMB` | Blocks 100% PvM / 40% PvP Melee damage + deflect proc (`10%` unblocked dmg) |
| 11 | Leech Attack | 74 | 10 | 3.6s | No | Excludes `SAP`, `TURM` | Boosts self Atk `+5% → +10%`; drains target Atk `-10% → -25%` |
| 12 | Leech Ranged | 76 | 10 | 3.6s | No | Excludes `SAP`, `TURM` | Boosts self Ranged `+5% → +10%`; drains target Ranged `-10% → -25%` |
| 13 | Leech Magic | 78 | 10 | 3.6s | No | Excludes `SAP`, `TURM` | Boosts self Magic `+5% → +10%`; drains target Magic `-10% → -25%` |
| 14 | Leech Defence | 80 | 10 | 3.6s | No | Excludes `SAP`, `TURM` | Boosts self Def `+5% → +10%`; drains target Def `-10% → -25%` |
| 15 | Leech Strength | 82 | 10 | 3.6s | No | Excludes `SAP`, `TURM` | Boosts self Str `+5% → +10%`; drains target Str `-10% → -25%` |
| 16 | Leech Energy | 84 | 10 | 3.6s | No | Excludes `SAP`, `TURM` | Periodically steals `10%` Run Energy from opponent and restores to caster |
| 17 | Leech Special Attack | 86 | 10 | 3.6s | No | Excludes `SAP`, `TURM` | Periodically steals `10%` Special Attack energy from opponent and restores to caster |
| 18 | Wrath | 89 | 3 | 12.0s | Yes | `OVR_CMB \| OVR_SUM` | On death: **5x5** AoE typeless hit up to `floor(basePrayer * 0.25)` (max 24 at 99) |
| 19 | Soul Split | 92 | 18 | 2.0s | Yes | `OVR_CMB \| OVR_SUM` | Heals `floor(dmg * 0.20)` HP; drains PvP target Prayer by `floor(dmg * 0.20)` |
| 20 | Turmoil | 95 | 18 | 2.0s | No | Excludes `SAP`, `LEECH` | `+15%` Atk/Def, `+23%` Str + steals `15%` enemy Atk/Def (cap +14) & `10%` enemy Str (cap +9) |

#### 3.3.4 Exact Ancient Curses Mechanics
- **Sap & Leech Ramp Mechanics**:
  - **Activation**: Immediately applies base modifier (`-10%` enemy for Sap; `+5%` self / `-10%` enemy for Leech) as an invisible combat multiplier.
  - **Periodic Projectile**: Every ~6–8 combat ticks while attacking a target, fires a curse projectile that increments the ramp step (`+1%` self boost up to `+10%`, `-1%` to `-2%` enemy drain up to `-20%` Sap / `-25%` Leech).
  - **Deactivation / Target Death**: Base `-10%` / `+5%` immediately reverts; accumulated ramp stacks reset when switching targets or on target death. Multiple Sap curses do **not** stack Defence drains.
- **Deflect Curses**:
  - Damage reduction identical to Standard Protection prayers (`100%` PvM, `40%` PvP).
  - **Deflect Proc**: On receiving a blocked hit of matching style, rolls deflect proc (~60% chance). If successful, plays deflect animation (fixed post-launch to not interrupt movement) and deals `floor(unblockedDamage * 0.10)` typeless recoil damage back to attacker (minimum 1 if `unblockedDamage >= 10`, awards `0` combat XP; fails against enemies immune to non-specific weapons like Vyrewatch).
- **Wrath**:
  - Triggers on death (`HP == 0`). Area is **5x5** tiles centered on the dying player (larger than Retribution's 3x3). Max hit on 1–99 scale: `floor(basePrayerLevel * 0.25)` (up to `24` at 99 Prayer). Multi-target only in multi-way combat; PvP-zone restricted against players.
- **Soul Split**:
  - **Heal**: `heal = floor(damageDealt * 0.20)` (e.g., 25 damage → +5 HP). Fires a white soul projectile from target to caster; heal applies on projectile arrival (~2–3 ticks after hit splat).
  - **PvP Prayer Drain**: `prayerDrain = floor(damageDealt * 0.20)` (1 Prayer Point per 5 damage dealt). Unaffected by opponent's protection/deflect prayers.
  - **Stacking**: Stacks additively with Blood spells (25% + 20% = 45% effective heal). Does **not** trigger from Dwarf Multicannon, familiars, or recoil damage.
- **Turmoil (Exact Dec 2009 Formula)**:
  - **Base Boost (Always Active)**: `+15%` Attack, `+23%` Strength, `+15%` Defence.
  - **Dynamic Enemy-Scaled Bonus (Active Once Engaged with a Target)**:
    ```text
    bonusAtkLevels = min(14, floor(targetBaseAttack * 0.15))
    bonusDefLevels = min(14, floor(targetBaseDefence * 0.15))
    bonusStrLevels = min(9,  floor(targetBaseStrength * 0.10))
    ```
    - Effective percentages against a maxed level 99 opponent: **`+30%` Attack**, **`+32%` Strength** (`+23%` + 9 lvls), **`+29%` Defence** (`+15%` + 14 lvls; note: launch-day +31% Def bug was patched).
    - Simultaneously drains target's effective Attack & Defence by `15%` and Strength by `10%` while engaged.
    - Against targets with 0/low combat stats, only the base `+15% / +23% / +15%` applies.

---

### 3.4 Magic System & Spellbooks (December 2009)

#### 3.4.1 Core Magic Mechanics
- **Cast Speed**:
  - Standard, Ancient, and God combat spells: **5 ticks (3.0s)** per cast (both manual and autocast; **no** 1-tick autocast delay penalty in RS2 once locked on).
  - Utility spells: Low Alchemy `3 ticks (1.8s)`, High Alchemy `5 ticks (3.0s)`, Superheat Item `3 ticks (1.8s)`, Enchant Jewellery `3 ticks (1.8s)`.
- **Rune Consumption & Substitutions**:
  - **Elemental Staves**: Provide infinite Air, Water, Earth, or Fire runes.
  - **Combination Staves (2009)**: `Lava battlestaff` / `Mystic lava staff` (Fire + Earth), `Mud battlestaff` / `Mystic mud staff` (Water + Earth), `Steam battlestaff` / `Mystic steam staff` (Water + Fire).
  - **Combination Runes**: `Mist` (Air+Water), `Dust` (Air+Earth), `Mud` (Water+Earth), `Smoke` (Air+Fire), `Steam` (Water+Fire), `Lava` (Earth+Fire). Consumed **before** single elemental runes when a spell requires both elements.
  - **Tome of Fire / Tome of Frost**: *Note*: Neither existed in Dec 2009 (Tome of Frost was 2010 Dungeoneering; Tome of Fire was OSRS 2016).
- **2 September 2009 Autocast Overhaul**:
  - Staves are **no longer required** to autocast combat spells. Players right-click any combat spell in the Standard or Ancient spellbook and select **"Autocast"** (left-click remains single-cast).
  - Cannot autocast spells above unboosted Magic level (level boosts do not unlock autocast).
  - **+10% Magic Damage Bonus Staves** (introduced 2 Sep 2009 to preserve staff value): `Ancient staff`, `Ahrim's staff`, `Master wand`, `Void Knight mace`, `Zuriel's staff` (and corrupt version).
  - *(Note: Staff of Light +15% was released Feb 2010 — EXCLUDED; Chaotic Staff +20% was Apr 2010 — EXCLUDED.)*
- **Magic Experience Formulas**:
  - **Standard Combat Cast**: `magicXP = spell.baseXP + (2 * damageDealt)`, `hpXP = 1.33 * damageDealt`. On splash (0 damage), only `spell.baseXP` is awarded.
  - **Defensive Combat Cast**: `magicXP = spell.baseXP + (1.33 * damageDealt)`, `defenceXP = 1.0 * damageDealt`, `hpXP = 1.33 * damageDealt`.
  - **Non-Combat / Utility / Teleport / Curse**: Flat `spell.baseXP` on cast (curses award full XP even on splash).
- **Spellbook Switching**:
  - **Standard ↔ Ancient Magicks**: Pray at the **Altar of Azzanadra** inside Jaldraocht Pyramid (Kharidian Desert, req. *Desert Treasure*). **Drains Prayer Points to 0** (can still switch at 0 Prayer).
  - **Standard/Ancient ↔ Lunar**: Pray at the **Astral Altar** on southeastern Lunar Isle (req. *Lunar Diplomacy*). **Zero Prayer drain**.
  - **Temporary**: Lunar `Spellbook Swap` (Lvl 96) allows 1 cast from Standard or Ancient book within 2 minutes (200 ticks), then automatically reverts to Lunar.

---

#### 3.4.2 Standard Spellbook (December 2009)

##### A. Elemental Combat Spells (Strikes, Bolts, Blasts, Waves, Surges)
*Chaos Gauntlets (from Family Crest) add `+3` max hit to all 4 Bolt spells.*
*Surge spells were released **17 November 2009** and are canonical to Dec 2009.*

| Spell | Lvl | P2P | Runes | Base XP | Base Max Hit |
| :--- | :-: | :-: | :--- | :-: | :-: |
| Wind Strike | 1 | No | 1 Air, 1 Mind | 5.5 | 2 |
| Water Strike | 5 | No | 1 Water, 1 Air, 1 Mind | 7.5 | 4 |
| Earth Strike | 9 | No | 2 Earth, 1 Air, 1 Mind | 9.5 | 6 |
| Fire Strike | 13 | No | 3 Fire, 2 Air, 1 Mind | 11.5 | 8 |
| Wind Bolt | 17 | No | 2 Air, 1 Chaos | 13.5 | 9 *(12 w/ Gauntlets)* |
| Water Bolt | 23 | No | 2 Water, 2 Air, 1 Chaos | 16.5 | 10 *(13)* |
| Earth Bolt | 29 | No | 3 Earth, 2 Air, 1 Chaos | 19.5 | 11 *(14)* |
| Fire Bolt | 35 | No | 4 Fire, 3 Air, 1 Chaos | 22.5 | 12 *(15)* |
| Wind Blast | 41 | No | 3 Air, 1 Death | 25.5 | 13 |
| Water Blast | 47 | No | 3 Water, 3 Air, 1 Death | 28.5 | 14 |
| Earth Blast | 53 | No | 4 Earth, 3 Air, 1 Death | 31.5 | 15 |
| Fire Blast | 59 | No | 5 Fire, 4 Air, 1 Death | 34.5 | 16 |
| Wind Wave | 62 | Yes | 5 Air, 1 Blood | 36.0 | 17 |
| Water Wave | 65 | Yes | 7 Water, 5 Air, 1 Blood | 37.5 | 18 |
| Earth Wave | 70 | Yes | 7 Earth, 5 Air, 1 Blood | 40.0 | 19 |
| Fire Wave | 75 | Yes | 7 Fire, 5 Air, 1 Blood | 42.5 | 20 |
| **Wind Surge** | 81 | Yes | 7 Air, 1 Death, 1 Blood | 75.0 | 22 |
| **Water Surge** | 85 | Yes | 10 Water, 7 Air, 1 Death, 1 Blood | 80.0 | 24 |
| **Earth Surge** | 90 | Yes | 10 Earth, 7 Air, 1 Death, 1 Blood | 85.0 | 26 |
| **Fire Surge** | 95 | Yes | 10 Fire, 7 Air, 1 Death, 1 Blood | 90.0 | 28 |

##### B. Special Combat Spells
| Spell | Lvl | P2P | Runes & Gear Req. | Base XP | Max Hit & Effect |
| :--- | :-: | :-: | :--- | :-: | :--- |
| Crumble Undead | 39 | No | 2 Earth, 2 Air, 1 Chaos | 24.5 | Max 15; only targets Undead (Skeletons, Zombies, Ghosts, Shades) |
| Iban Blast | 50 | Yes | 5 Fire, 1 Death + Iban's Staff | 30.0 | Max 25; consumes 1 staff charge (120 max charges, recharge at Underground Pass) |
| Magic Dart | 50 | Yes | 4 Mind, 1 Death + Slayer's Staff (55 Slayer) | 30.0 | Max `floor(MagicLvl / 10) + 10` (max 19 at 99); bypasses certain monster immunities |
| Saradomin Strike | 60 | Yes | 2 Fire, 4 Air, 2 Blood + Saradomin Staff | 35.0 | Max 20 (30 w/ Charge); drains 1 Prayer Point per hit |
| Claws of Guthix | 60 | Yes | 1 Fire, 4 Air, 2 Blood + Guthix Staff / Void Mace | 35.0 | Max 20 (30 w/ Charge); lowers target Defence by 5% (non-stacking) |
| Flames of Zamorak | 60 | Yes | 4 Fire, 1 Air, 2 Blood + Zamorak Staff | 35.0 | Max 20 (30 w/ Charge); lowers target Magic by 5% (non-stacking) |
| Charge | 80 | Yes | 3 Fire, 3 Blood, 3 Air + matching God Cape & Staff | 180.0 | Buffs God Spells max hit `20 → 30` for **7 minutes (700 ticks)**; 1 min cooldown |

##### C. Binding & Curse Spells
| Spell | Lvl | P2P | Runes | Base XP | Exact Effect |
| :--- | :-: | :-: | :--- | :-: | :--- |
| Confuse | 3 | No | 3 Water, 2 Earth, 1 Body | 13.0 | Reduces target Attack by `5%` (non-stacking) |
| Weaken | 11 | No | 3 Water, 2 Earth, 1 Body | 21.0 | Reduces target Strength by `5%` (non-stacking) |
| Curse | 19 | No | 2 Water, 3 Earth, 1 Body | 29.0 | Reduces target Defence by `5%` (non-stacking) |
| Bind | 20 | No | 3 Earth, 3 Water, 2 Nature | 30.0 | Max 3 dmg; roots target for **5s (8 ticks)** (`2.5s` w/ Protect/Deflect Magic) + 5-tick post-root immunity |
| Snare | 50 | Yes | 4 Earth, 4 Water, 3 Nature | 60.0 | Max 2 dmg; roots target for **10s (16 ticks)** (`5s` w/ Protect/Deflect Magic) + 5-tick immunity |
| Vulnerability | 66 | Yes | 5 Earth, 5 Water, 1 Soul | 76.0 | Reduces target Defence by `10%` (non-stacking) |
| Enfeeble | 73 | Yes | 8 Earth, 8 Water, 1 Soul | 83.0 | Reduces target Strength by `10%` (non-stacking) |
| Entangle | 79 | Yes | 5 Earth, 5 Water, 4 Nature | 89.0 | Max 4 dmg; roots target for **15s (25 ticks)** (`7.5s` w/ Protect/Deflect Magic) + 5-tick immunity |
| Stun | 80 | Yes | 12 Earth, 12 Water, 1 Soul | 90.0 | Reduces target Attack by `10%` (non-stacking) |
| **Teleblock** | 85 | Yes | 1 Law, 1 Chaos, 1 Death | 80.0 | Prevents target teleporting for **5m (500 ticks)** (`2m30s` / 250 ticks if Protect/Deflect Magic active on cast); PvP only |

##### D. Standard Teleports & POH Teleport Tablets
*Standard teleports cannot be cast above Level 20 Wilderness. Teleport Tablets are crafted at a POH Study Lectern using `1 Soft Clay` + spell's exact runes (grants full spell XP; requires matching Construction lectern tier: Oak 40, Eagle/Demon 47, Teak Eagle/Demon 57, Mahogany Eagle/Demon 67).*

| Spell | Lvl | P2P | Runes | XP | Tablet? | Destination / Notes |
| :--- | :-: | :-: | :--- | :-: | :-: | :--- |
| Lumbridge Home Teleport | 0 | No | None | 0 | No | Lumbridge courtyard; 30m (3,000-tick) cooldown; interrupted by combat |
| Varrock Teleport | 25 | No | 1 Fire, 3 Air, 1 Law | 35 | Yes | Varrock Square (or GE w/ Varrock Armour) |
| Lumbridge Teleport | 31 | No | 1 Earth, 3 Air, 1 Law | 41 | Yes | Lumbridge Castle courtyard |
| Falador Teleport | 37 | No | 1 Water, 3 Air, 1 Law | 48 | Yes | Falador Square |
| Teleport to House | 40 | Yes | 1 Law, 1 Air, 1 Earth | 30 | Yes | Player's POH portal (30 Con) |
| Camelot Teleport | 45 | Yes | 5 Air, 1 Law | 55.5 | Yes | Outside Camelot Castle (or Seers' w/ Seers' Diary) |
| Ardougne Teleport | 51 | Yes | 2 Water, 2 Law | 61 | Yes | East Ardougne market (*Plague City*) |
| Watchtower Teleport | 58 | Yes | 2 Earth, 2 Law | 68 | Yes | Yanille Watchtower (*Watchtower*) |
| Trollheim Teleport | 61 | Yes | 2 Fire, 2 Law | 68 | No | Top of Trollheim mountain (*Eadgar's Ruse*) |
| Teleport to Ape Atoll | 64 | Yes | 2 Fire, 2 Water, 2 Law, 1 Banana | 74 | No | Marim Temple (*Recipe for Disaster: Awowogei*) |
| Teleother Lumbridge | 74 | Yes | 1 Soul, 1 Law, 1 Earth | 84 | No | Offers teleport to target player (req. Accept Aid) |
| Teleother Falador | 82 | Yes | 1 Soul, 1 Law, 1 Water | 92 | No | Offers teleport to target player (req. Accept Aid) |
| Teleother Camelot | 90 | Yes | 2 Soul, 1 Law | 100 | No | Offers teleport to target player (req. Accept Aid) |

##### E. Standard Utility & Skilling Spells
| Spell | Lvl | P2P | Runes | XP | Exact Mechanics |
| :--- | :-: | :-: | :--- | :-: | :--- |
| Bones to Bananas | 15 | No | 2 Earth, 2 Water, 1 Nature | 25 | Converts all regular/big/bat/burnt/wolf bones in inventory to Bananas (+2 HP); POH tablet craftable |
| Low Level Alchemy | 21 | No | 3 Fire, 1 Nature | 31 | Converts item to `floor(baseValue * 0.40)` coins; 3-tick delay |
| Telekinetic Grab | 33 | No | 1 Air, 1 Law | 43 | Loots ground item up to 10 tiles away across obstacles |
| Superheat Item | 43 | No | 4 Fire, 1 Nature | 53 | Smelts 1 bar from inventory ores without furnace (100% Iron success; awards full Smithing XP + Goldsmith Gauntlets bonus); 3-tick delay |
| High Level Alchemy | 55 | No | 5 Fire, 1 Nature | 65 | Converts item to `floor(baseValue * 0.60)` coins; 5-tick delay |
| Charge Water Orb | 56 | Yes | 30 Water, 3 Cosmic | 66 | Charges 1 Unpowered Orb at Water Obelisk (Taverley Dungeon) |
| Bones to Peaches | 60 | Yes | 4 Earth, 4 Water, 2 Nature | 35.5 | Unlock via Mage Training Arena; converts bones to Peaches (+8 HP); POH tablet craftable |
| Charge Earth Orb | 60 | Yes | 30 Earth, 3 Cosmic | 70 | Charges 1 Unpowered Orb at Earth Obelisk (Edgeville Wilderness) |
| Charge Fire Orb | 63 | Yes | 30 Fire, 3 Cosmic | 73 | Charges 1 Unpowered Orb at Fire Obelisk (Taverley Dungeon) |
| Charge Air Orb | 66 | Yes | 30 Air, 3 Cosmic | 76 | Charges 1 Unpowered Orb at Air Obelisk (Edgeville Wilderness) |
| **Enchant Jewellery (Lvl 1–6)** | 7 / 27 / 49 / 57 / 68 / 87 | No/Yes | 1 Cosmic + Elemental (`1W` / `3A` / `5F` / `10E` / `15W+15E` / `20E+20F`) | 17.5 / 37 / 59 / 67 / 78 / 97 | Enchants Sapphire / Emerald / Ruby / Diamond / Dragonstone / Onyx jewellery; Lvl 1–6 POH tablets craftable |
| **Enchant Crossbow Bolt** | 4–87 | Yes | 1 Cosmic + tier-specific elemental/catalytic runes | 9–97 | Enchants 10 gem-tipped bolts per cast (Opal 4, Sapphire 7, Jade 14, Pearl 24, Emerald 27, Red Topaz 29, Ruby 49, Diamond 57, Dragonstone 68, Onyx 87) |

---

#### 3.4.3 Ancient Magicks (December 2009)
Unlocked via *Desert Treasure* (50 Magic).
- **AoE Geometry (Burst & Barrage)**: Hits primary target + up to **8 additional targets** (9 total) whose tiles intersect a **3x3** square centered on the primary target's **southwestern-most origin tile** (multi-way combat only). Each target rolls accuracy and damage independently; XP sums `2 * damage` across all hits.
- **Miasmic Spells** (Released 15 Oct 2008): Require equipping **Zuriel's Staff** (or corrupt version, which also grants `+10%` magic damage). Halve opponent's Melee and Ranged attack speeds (doubles tick interval) in PvP only.

##### A. Ancient Combat Spells (16 Core + 4 Miasmic)
| Spell | Lvl | Target | Runes | Base XP | Base Max Hit | Special Effect |
| :--- | :-: | :---: | :--- | :-: | :-: | :--- |
| Smoke Rush | 50 | Single | 2 Death, 2 Chaos, 1 Fire, 1 Air | 30 | 13 | Poisons target (starts at 2 dmg) |
| Shadow Rush | 52 | Single | 1 Soul, 2 Death, 2 Chaos, 1 Air | 31 | 14 | Lowers target Attack by 10% |
| Blood Rush | 56 | Single | 1 Blood, 2 Death, 2 Chaos | 33 | 15 | Heals caster `floor(dmg * 0.25)` |
| Ice Rush | 58 | Single | 2 Death, 2 Chaos, 2 Water | 34 | 16 | Freezes target **5s (8 ticks)** + 5-tick immunity |
| *Miasmic Rush* | 61 | Single | 1 Soul, 2 Chaos, 1 Earth (+Zuriel's) | 36 | 18 *(19)* | Halves PvP Melee/Ranged speed **12s (20 ticks)** |
| Smoke Burst | 62 | 3x3 (9) | 2 Death, 4 Chaos, 2 Fire, 2 Air | 36 | 17 | AoE poison (starts at 2 dmg) |
| Shadow Burst | 64 | 3x3 (9) | 2 Soul, 2 Death, 4 Chaos, 1 Air | 37 | 18 | AoE lowers Attack by 10% |
| Blood Burst | 68 | 3x3 (9) | 2 Blood, 2 Death, 4 Chaos | 39 | 21 | AoE heals `floor(totalDmg * 0.25)` |
| Ice Burst | 70 | 3x3 (9) | 2 Death, 4 Chaos, 4 Water | 40 | 22 | AoE freezes **10s (16 ticks)** + 5-tick immunity |
| *Miasmic Burst* | 73 | 3x3 (9) | 2 Soul, 4 Chaos, 2 Earth (+Zuriel's) | 42 | 24 *(26)* | AoE halves PvP Melee/Ranged speed **24s (40 ticks)** |
| Smoke Blitz | 74 | Single | 2 Blood, 2 Death, 2 Fire, 2 Air | 42 | 23 | Poisons target (starts at 4 dmg) |
| Shadow Blitz | 76 | Single | 2 Soul, 2 Blood, 2 Death, 2 Air | 43 | 24 | Lowers target Attack by 15% |
| Blood Blitz | 80 | Single | 4 Blood, 2 Death | 45 | 25 | Heals caster `floor(dmg * 0.25)` |
| Ice Blitz | 82 | Single | 2 Blood, 2 Death, 3 Water | 46 | 26 | Freezes target **15s (25 ticks)** + 5-tick immunity |
| *Miasmic Blitz* | 85 | Single | 3 Soul, 2 Blood, 1 Earth (+Zuriel's) | 48 | 28 *(30)* | Halves PvP Melee/Ranged speed **36s (60 ticks)** |
| Smoke Barrage | 86 | 3x3 (9) | 2 Blood, 4 Death, 4 Fire, 4 Air | 48 | 27 | AoE poison (starts at 4 dmg) |
| Shadow Barrage | 88 | 3x3 (9) | 3 Soul, 2 Blood, 4 Death, 4 Air | 48 | 28 | AoE lowers Attack by 15% |
| Blood Barrage | 92 | 3x3 (9) | 1 Soul, 4 Blood, 4 Death | 51 | 29 | AoE heals `floor(totalDmg * 0.25)` |
| Ice Barrage | 94 | 3x3 (9) | 2 Blood, 4 Death, 6 Water | 52 | 30 | AoE freezes **20s (33 ticks)** + 5-tick immunity |
| *Miasmic Barrage* | 97 | 3x3 (9) | 4 Soul, 4 Blood, 4 Earth (+Zuriel's) | 54 | 32 *(35)* | AoE halves PvP Melee/Ranged speed **48s (80 ticks)** |

##### B. Ancient Teleports (8 + Home)
| Spell | Lvl | Runes | XP | Destination |
| :--- | :-: | :--- | :-: | :--- |
| Edgeville Home Teleport | 0 | None | 0 | Edgeville (30m cooldown; Lumbridge on F2P) |
| Paddewwa Teleport | 54 | 2 Law, 1 Fire, 1 Air | 64 | Edgeville Dungeon (safe) |
| Senntisten Teleport | 60 | 2 Law, 1 Soul | 70 | Digsite / Senntisten Temple |
| Kharyrll Teleport | 66 | 2 Law, 1 Blood | 76 | Canifis (also buildable as POH Portal) |
| Lassar Teleport | 72 | 2 Law, 4 Water | 82 | Ice Mountain summit |
| Dareeyak Teleport | 78 | 2 Law, 3 Fire, 2 Air | 88 | Ruins west of Wilderness Bandit Camp (~Lvl 23 Wild) |
| Carrallangar Teleport | 84 | 2 Law, 2 Soul | 94 | Graveyard of Shadows (~Lvl 19 Wild) |
| Annakarl Teleport | 90 | 2 Law, 2 Blood | 100 | Demonic Ruins (~Lvl 46 Wild) |
| Ghorrock Teleport | 96 | 2 Law, 8 Water | 106 | Ice Plateau (~Lvl 45 Wild) |

---

#### 3.4.4 Lunar Spellbook (December 2009 Roster — 39 Spells Only)
Unlocked via *Lunar Diplomacy* (65 Magic). Spells marked `†` require *Dream Mentor*.
**Strictly Excluded**: All 8 Livid Farm spells (Apr 2011: South Falador, Repair Rune Pouch, North Ardougne, Remote Farm, Spiritualise Food, Make Leather, Disruption Shield, Vengeance Group, Borrowed Power, Trollheim/Group Trollheim), Tune Bane Ore (Sep 2011), Spin Flax (2018).

| Spell | Lvl | Runes | XP | Exact Mechanics |
| :--- | :-: | :--- | :-: | :--- |
| Lunar Home Teleport | 0 | None | 0 | Lunar Isle (30m cooldown; Lumbridge on F2P) |
| Bake Pie | 65 | 1 Astral, 5 Fire, 4 Water | 60 | Auto-bakes all raw pies in inventory (0% burn; consumes 1 set runes/pie; grants Cooking XP) |
| Cure Plant | 66 | 1 Astral, 8 Earth | 60 | Cures diseased Farming patch (cannot revive dead) |
| Monster Examine `†` | 66 | 1 Astral, 1 Cosmic, 1 Mind | 61 | Displays NPC combat lvl, HP, max hit, Slayer status, styles |
| NPC Contact | 67 | 1 Astral, 1 Cosmic, 2 Air | 63 | Remote dialogue with Slayer Masters, Dark Mage (pouch repair), Bert, Advisor Ghrim, etc. |
| Cure Other | 68 | 1 Astral, 10 Earth | 65 | Cures target player's poison (req. Accept Aid; no immunity) |
| Humidify `†` | 68 | 1 Astral, 1 Fire, 3 Water | 65 | Fills all empty vials/jugs/buckets/waterskins & wets clay in inventory |
| Moonclan Teleport | 69 | 2 Astral, 1 Law, 2 Earth | 66 | Lunar Isle bank |
| Tele Group Moonclan | 70 | 2 Astral, 1 Law, 4 Earth | 67 | 3x3 AoE teleport to Lunar Isle (Accept Aid) |
| Cure Me | 71 | 2 Astral, 2 Cosmic | 69 | Cures caster's poison (no immunity) |
| Ourania Teleport | 71 | 2 Astral, 1 Law, 6 Earth | 69 | Outside Ourania (ZMI) Cave (unlock via Baba Yaga) |
| Hunter Kit `†` | 71 | 2 Astral, 2 Earth | 70 | Creates Hunter Kit (noose, net, snares, teasing stick, torch, box trap) |
| Waterbirth Teleport | 72 | 2 Astral, 1 Law, 1 Water | 71 | Waterbirth Island dock |
| Tele Group Waterbirth | 73 | 2 Astral, 1 Law, 5 Water | 72 | 3x3 AoE teleport to Waterbirth Island (Accept Aid) |
| Cure Group | 74 | 2 Astral, 2 Cosmic | 74 | 3x3 AoE poison cure (Accept Aid) |
| Barbarian Teleport | 75 | 2 Astral, 2 Law, 3 Fire | 76 | Barbarian Outpost |
| Stat Spy `†` | 75 | 2 Astral, 2 Cosmic, 5 Body | 76 | Reveals target player's skill levels, current HP & Prayer (ignores Accept Aid) |
| Tele Group Barbarian | 76 | 2 Astral, 2 Law, 6 Fire | 77 | 3x3 AoE teleport to Barbarian Outpost (Accept Aid) |
| Superglass Make | 77 | 2 Astral, 6 Fire, 10 Air | 78 | Converts all sand + seaweed/soda ash in inventory to Molten Glass (~1.3x yield; 10 Crafting XP/glass) |
| Khazard Teleport | 78 | 2 Astral, 2 Law, 4 Water | 80 | Port Khazard |
| Tele Group Khazard | 79 | 2 Astral, 2 Law, 8 Water | 81 | 3x3 AoE teleport to Port Khazard (Accept Aid) |
| Dream `†` | 79 | 2 Astral, 1 Cosmic, 5 Body | 82 | **5x** HP regen (`5 HP/min`, updated with Rest 2009); breaks on any action except chat |
| String Jewellery | 80 | 2 Astral, 10 Earth, 5 Water | 87 | Auto-strings all unstrung gold amulets in inventory (1 rune set/amulet, +4 Crafting XP each) |
| Stat Restore Pot Share | 81 | 2 Astral, 10 Earth, 10 Water | 84 | Shares 1 dose of Restore/Super Restore/Prayer/Antifire/Antipoison to 3x3 allies (Accept Aid) |
| Magic Imbue | 82 | 2 Astral, 7 Fire, 7 Water | 86 | Enables combination runecrafting without talisman for **12.6s (21 ticks)**; 21-tick cooldown |
| Fertile Soil | 83 | 3 Astral, 2 Nature, 15 Earth | 87 | Applies Supercompost to a Farming patch |
| Boost Potion Share | 84 | 3 Astral, 12 Earth, 10 Water | 88 | Shares 1 dose of combat stat boost potion to 3x3 allies (excludes Brews/Overloads; Accept Aid) |
| Fishing Guild Teleport | 85 | 3 Astral, 3 Law, 10 Water | 89 | Outside Fishing Guild entrance |
| Tele Group Fishing Guild | 86 | 3 Astral, 3 Law, 14 Water | 90 | 3x3 AoE teleport to Fishing Guild (Accept Aid) |
| Plank Make `†` | 86 | 2 Astral, 1 Nature, 15 Earth | 90 | Converts 1 log to plank at **70% Sawmill coin cost** (Regular 70, Oak 175, Teak 350, Mahogany 1,050 gp) |
| Catherby Teleport | 87 | 3 Astral, 3 Law, 10 Water | 92 | Near Catherby bank |
| Tele Group Catherby | 88 | 3 Astral, 3 Law, 12 Water | 93 | 3x3 AoE teleport to Catherby (Accept Aid) |
| Ice Plateau Teleport | 89 | 3 Astral, 3 Law, 8 Water | 96 | Ice Plateau (Lvl 53 Wilderness; no warning) |
| Tele Group Ice Plateau | 90 | 3 Astral, 3 Law, 16 Water | 99 | 3x3 AoE teleport to Lvl 53 Wild (warns targets; Accept Aid) |
| Energy Transfer | 91 | 3 Astral, 2 Law, 1 Nature | 100 | Transfers 100% Spec + Run energy to target player (multi-way only; req. 100% Spec; damages caster 10 HP) |
| Heal Other | 92 | 3 Astral, 3 Law, 1 Blood | 101 | Transfers up to `75%` of caster's current HP to target player (Accept Aid) |
| Vengeance Other | 93 | 3 Astral, 2 Death, 10 Earth | 108 | Applies Vengeance buff to target player (30s / 50-tick cooldown; Accept Aid) |
| **Vengeance** | 94 | 4 Astral, 2 Death, 10 Earth | 112 | Next non-zero hit received recoils **`floor(damage * 0.75)`** typeless damage ("Taste vengeance!"); **30s (50-tick) cooldown**; cleared on logout |
| Heal Group | 95 | 4 Astral, 6 Law, 3 Blood | 124 | Caster takes up to `75%` current HP damage, split equally as healing to all 3x3 allies (Accept Aid) |
| Spellbook Swap `†` | 96 | 3 Astral, 2 Cosmic, 1 Law | 130 | Switches to Standard or Ancient book for **1 spell** (reverts after cast or 2m / 200 ticks) |

---

### 3.5 Summoning System (Complete 2009 Mechanics)

#### 3.5.1 Creation Loop & Economy
- **Quest Unlock**: *Wolf Whistle* (Taverley, Pikkupstix).
- **Pouch Infusion** (at any large Summoning Obelisk — Taverley, Gu'Tanoth, Piscatoris, Well of Voyage, Brimhaven):
  - Inputs: `1 Blank Pouch` (1 gp) + `1 Charm` (`Gold`, `Green`, `Crimson`, `Blue`; untradeable monster drops) + `N Spirit Shards` (`25 gp` each from shops) + `1 Tertiary/Secondary Ingredient`.
  - **High Alchemy Formula**: `highAlchValue = (spiritShards * 15) + 254` gp.
- **Scroll Creation**: Transform `1 Summoning Pouch` → **`10 Summoning Scrolls`** at an Obelisk (awards small Summoning XP: `0.1` to `5.0` XP).
- **Bogrog's Shard Swap** (Gu'Tanoth, released 7 May 2008):
  - Exchanges unnoted or noted pouches for **`ceil(spiritShards * 0.70)`** Spirit Shards (scrolls return `~30%`).
  - **Sliding Level Requirement**:
    | Pouch Level | Required Summoning Level |
    | :---: | :---: |
    | 1–10 | `21` (flat minimum) |
    | 11–20 | `pouchLvl + 10` |
    | 21–30 | `pouchLvl + 9` |
    | 31–40 | `pouchLvl + 8` |
    | 41–50 | `pouchLvl + 7` |
    | 51–60 | `pouchLvl + 6` |
    | 61–70 | `pouchLvl + 5` |
    | 71–80 | `pouchLvl + 4` |
    | 81–90 | `pouchLvl + 3` |
    | 91–98 | `pouchLvl + 1` |
    | 99 | `99` (`+0`) |

#### 3.5.2 Runtime Mechanics (1–99 Point Scale)
- **Summoning Points** (`0..baseSummoningLevel`):
  - **Initial Summon Cost**: Fixed `1..10` points per familiar (roughly `floor(familiarLvl / 10) + 1`, with exceptions like Minotaurs = 9, Compost Mound = 6). Must have `currentPoints >= summonCost` to summon or renew.
  - **Continuous Drain**: Over a familiar's full duration, drains a total of `familiarLevel` Summoning Points (including the initial cost), floored at `0`. Reaching `0` points does **not** dismiss the familiar, but disables right-click familiar abilities (e.g., Unicorn Cure) until recharged.
  - **Recharge**: Large or Small Obelisk (full restore), **Summoning Potion** (`floor(7 + baseSumm * 0.25)` pts + **`+15` Special Move pts**), **Super Restore** (`floor(8 + baseSumm * 0.25)` pts, no spec restore), Death.
- **Familiar Timer**:
  - Fixed duration in minutes (`4m` to `151m` depending on familiar). Warnings at `1 minute` and `30 seconds` remaining.
  - **Renew Familiar**: Available when **`<= 2.5 minutes`** (250 ticks) remain; consumes 1 matching pouch and `summonCost` Summoning Points to reset timer to 100% without dropping BoB items.
  - **Expiry / Dismissal / Death**: All items stored in a Beast of Burden drop to the ground beneath the familiar.
- **Special Move Bar (`0..60` Points)**:
  - Recharges **`+15` points every `30 seconds` (50 ticks)** → `1,800` pts/hour (`2 min` for full 0→60). Persists across familiar dismissal/summon.
  - Consumes 1 matching scroll (from inventory or charged headgear) + spell point cost (`3..20` pts).
  - *(Note: Spirit Cape `-20%` spec cost was 2010 Dungeoneering — EXCLUDED.)*
- **Interface & Controls**:
  - **Call Follower**: Teleports familiar adjacent to player; in multi-way combat also directs familiar to attack player's current target.
  - **Attack**: Orders familiar to attack target NPC/player.
  - **Take BoB / Give BoB**: Bulk-transfers items between Beast of Burden and player inventory.
  - **Dismiss Now**: Immediately dismisses without confirmation prompt.
  - **Understanding Familiar Dialogue**: Requires `baseSummoningLevel >= familiarLevel + 10` (boosts do not count; Abyssal familiars always speak gibberish).
- **Multi-Way vs Single-Way Combat Rules (2009)**:
  - Familiars are independent combat entities and can **only attack or execute combat special moves in multi-way combat zones**.
  - In **single-way combat zones**, familiars cannot attack enemies or use offensive scrolls, **but** passive healing (Bunyip), BoB storage (Pack Yak/Tortoise/Terrorbird), non-combat scrolls (Winter Storage, Healing Aura, Tireless Run, Magic Focus), and passive skill boosts remain fully functional.
  - Familiar combat damage awards player XP in the familiar's assigned combat style (Attack, Strength, Defence, Shared, Ranged, or Magic) + Hitpoints XP, and counts toward Slayer kills and LootShare.

#### 3.5.3 Enchanted Headgear (Spirit Helmets — Released 31 Mar 2008)
Pikkupstix in Taverley enchants eligible headgear (`(e)`) to hold **combat** Summoning scrolls (`(charged)`). Non-combat scrolls (e.g., Healing Aura, Winter Storage) cannot be stored. Only **one** helmet can be charged at a time; enchanted/charged helms are untradeable. When the player takes damage in multi-way combat, charged headgear has a chance to auto-cast the stored scroll (consuming 1 scroll & spec points).

| Headgear | Summoning Lvl | Scroll Capacity |
| :--- | :-: | :-: |
| Antlers | 10 | 40 |
| Adamant full helm / Slayer helmet / Snakeskin bandana | 20 | 50 |
| Splitbark helm | 30 | 50 |
| Rune full helm | 30 | 60 |
| Lizard skull | 30 | 65 |
| Warrior / Berserker / Archer / Farseer helm | 35 | 70 |
| Helm of Neitiznot | 45 | 90 |
| Dragon med/full helm | 50 | 110 |
| Feather headdress | 50 | 150 |
| Lunar helm | 55 | 110 |
| Armadyl helmet | 60 | 120 |

---

#### 3.5.4 Key Familiar Archetypes & Complete 2009 Tables

##### A. Beasts of Burden (BoB) & Essence Carriers
| Familiar | Lvl | Charm | Shards | Secondary | Pouch XP | Timer | Summ Cost | Slots | Special Move (Spec Cost) & Effect |
| :--- | :-: | :---: | :-: | :--- | :-: | :-: | :-: | :-: | :--- |
| Thorny Snail | 13 | Gold | 9 | Raw thin snail | 12.6 | 16m | 2 | **3** | Slime Spray (6): Ranged attack (max 8) |
| Spirit Kalphite | 25 | Blue | 51 | Potato cactus | 220.0 | 22m | 3 | **6** | Sandstorm (6): AoE sand attack |
| Bull Ant | 40 | Gold | 11 | Marigolds | 52.8 | 30m | 5 | **9** | Unburden (12): Restores `floor(Agility/2)%` Run Energy |
| **Spirit Terrorbird** | 52 | Gold | 12 | Raw bird meat | 68.4 | 36m | 6 | **12** | **Tireless Run (8)**: Restores `floor(Agility/2)%` Run Energy + `+2` Agility |
| Abyssal Parasite | 54 | Green | 106 | Abyssal charm | 94.8 | 30m | 6 | **7*** | Abyssal Drain (6): Magic attack + drains enemy Prayer (*essence only) |
| Abyssal Lurker | 62 | Green | 119 | Abyssal charm | 109.6 | 41m | 7 | **7*** | Abyssal Stealth (20): `+4` Agility & Thieving (*essence only) |
| **War Tortoise** | 67 | Gold | 1 | Tortoise shell | 58.6 | 43m | 7 | **18** | **Testudo (20)**: `+9` Defence boost |
| Abyssal Titan | 93 | Green | 112 | Abyssal charm | 163.2 | 32m | 10 | **7*** | Essence Shipment (6): Banks all essence in player + titan (*essence only) |
| **Pack Yak** | 96 | Crimson | 211 | Yak-hide | 422.4 | 58m | 10 | **30** | **Winter Storage (12)**: Teleports 1 inventory item directly to bank |

##### B. Healers & Sustain Familiars
| Familiar | Lvl | Charm | Shards | Secondary | Pouch XP | Timer | Summ Cost | Passive & Special Move (Spec Cost) |
| :--- | :-: | :---: | :-: | :--- | :-: | :-: | :-: | :--- |
| Void Spinner | 34 | Blue | 74 | Spinner charm | 59.6 | 27m | 4 | Passive: Heals **1 HP every 15s (25 ticks)**; Call to Arms (3): Teleports to Pest Control |
| **Bunyip** | 68 | Green | 110 | Raw shark | 119.2 | 44m | 7 | Passive: Heals **2 HP every 15s (25 ticks)**; **Swallow Whole (3)**: Eat raw fish (req. Cooking lvl) directly; use raw fish on bunyip → Water runes |
| **Unicorn Stallion** | 88 | Green | 140 | Unicorn horn | 154.4 | 54m | 9 | Right-click **Cure** (drains 2 Summ pts): Cures poison & disease; **Healing Aura (20)**: Heals **`floor(maxHP * 0.15)`** HP (max 14 at 99 HP) |

##### C. Combat Familiars & Titans (2009)
| Familiar | Lvl | Charm | Shards | Secondary | Pouch XP | Timer | Summ Cost | Cmb / XP Style | Passive Boost & Special Move (Spec Cost) |
| :--- | :-: | :---: | :-: | :--- | :-: | :-: | :-: | :---: | :--- |
| Spirit Wolf | 1 | Gold | 7 | Wolf bones | 4.8 | 6m | 1 | 26 Atk | Howl (3): Fears small NPCs away |
| Dreadfowl | 4 | Gold | 8 | Raw chicken | 9.3 | 4m | 1 | 26 Mag | +1 Farming; Dreadfowl Strike (3): Magic hit (max 3) |
| Spirit Spider | 10 | Gold | 8 | Spider carcass | 12.6 | 15m | 2 | 25 Shared | Egg Spawn (6): Spawns 0–6 Red Spider Eggs on ground |
| Bronze–Rune Minotaurs | 36/46/56/66/76/86 | Blue | 102–152 *(1 Rune)* | Matching Metal Bar | 316.8–756.8 | 30m–151m | 9 | 50–154 Def | Bull Rush (6): High-damage melee hit + brief stun |
| Phoenix | 72 | Crimson | 165 | Phoenix quill | 301.0 | 30m | 8 | 124 Mag | Rise from the Ashes (12): Multi-target fire attack |
| Fire / Ice / Moss Titan | 79 | Blue | 198 / 198 / 202 | Fire / Air+Water / Earth talisman | 695.2 | 62 / 64 / 58m | 9 | 139 Mag/Atk/Str | **Titan's Constitution (20)**: Heals **8 HP** + `+12.5%` Defence boost |
| **Lava Titan** | 83 | Blue | 219 | Obsidian charm | 730.4 | 61m | 9 | 148 Str | Invisible `+10` Mining & Firemaking; Teleport to Lava Maze; Ebon Thunder (4): Melee hit + brief stun |
| **Swamp Titan** | 85 | Crimson | 150 | Swamp lizard | 373.6 | 56m | 9 | 152 Atk | Swamp Plague (6): AoE melee/poison attack |
| **Geyser Titan** | 89 | Blue | 222 | Water talisman | 783.2 | 69m | 10 | 200 Rng | `+1 + 3%` Ranged; recharges Glory/Ring of Wealth; **Boil (6)**: High-damage Ranged hit (extra dmg vs armoured foes) |
| **Wolpertinger** | 92 | Crimson | 203 | Raw rabbit + Wolf bones | 404.8 | 62m | 10 | 210 Mag | Invisible `+5` Hunter & `+5%` Magic Def; 2x bush harvest; **Magic Focus (20)**: Visible **`+7` Magic boost** |
| **Iron Titan** | 95 | Crimson | 198 | Iron platebody | 417.6 | 60m | 10 | 220 Def | Invisible `+10%` Melee Def; **Iron Within (12)**: Next attack hits **3 times** (melee) |
| **Steel Titan** | 99 | Crimson | 178 | Steel platebody | 435.2 | 64m | 10 | 230 Rng | Invisible `+15%` Melee Def; **Steel of Legends (18)**: Next attack hits **4 times** (Ranged at distance or Melee adjacent, up to 24 dmg per hit) |

##### D. Notable Skilling & Utility Familiars (2009)
| Familiar | Lvl | Charm | Shards | Secondary | Pouch XP | Timer | Boost / Utility |
| :--- | :-: | :---: | :-: | :--- | :-: | :-: | :--- |
| Granite Crab | 16 | Gold | 7 | Iron ore | 21.6 | 18m | Invisible `+1` Fishing; forages cod/pike/oyster/seaweed |
| Beaver | 33 | Green | 72 | Willow logs | 57.6 | 27m | Invisible `+2` Woodcutting; forages logs/planks |
| Macaw | 41 | Green | 78 | Clean guam | 72.4 | 31m | Improves herb drop tier; Herbcall (12): spawns random herb |
| Magpie | 47 | Green | 88 | Gold ring | 83.2 | 34m | `+2` Thieving (via scroll); forages gems & rings |
| Ibis | 56 | Green | 109 | Harpoon | 98.8 | 38m | Invisible `+3` Fishing; acts as harpoon; forages tuna/swordfish |
| Spirit Graahk / Kyatt / Larupia | 57 | Blue | 154 / 153 / 155 | Matching Fur | 501.6 | 49m | Invisible `+5` Hunter; direct Hunter-area teleports (Graahk = Nature Altar RC meta) |
| Fruit Bat | 69 | Green | 130 | Banana | 121.2 | 45m | Fruitfall (6): drops 0–8 fruit (incl. Papaya); light source enhancer |
| Obsidian Golem | 73 | Blue | 195 | Obsidian charm | 642.4 | 55m | Invisible `+7` Mining |
| Granite Lobster | 74 | Crimson | 166 | Granite (500g) | 325.6 | 47m | Invisible `+4` Fishing; acts as harpoon; forages swordfish/shark |
| Giant Ent | 78 | Green | 124 | Willow branch | 136.8 | 49m | Boosts fruit tree, bush, cactus, belladonna harvest yields |

---

### 3.6 Pets System (Cats & 2008–2009 Summoning Pets)

Unlike Summoning familiars, **Pets** do not have combat stats, Special Move bars, or timers, and cannot exist simultaneously with an active Summoning familiar.

#### 3.6.1 Cats (*Gertrude's Cat*, *Icthlarin's Little Helper*, *Ratcatchers*)
- **Lifecycle State Machine:**
  `Kitten` (`0..180 min` active following) → `Cat` (`100%` grown; hunts rats) → `Overgrown Cat` (after `~120–180 min` active as Adult; too fat to hunt rats) → `Wily Cat` (via **Felkrash** in Port Sarim after *Ratcatchers*; fastest rat-catcher, never becomes Overgrown while active, decays to `Lazy Cat` if neglected in bank/POH).
- **Kitten Care:** Must be fed (Milk / Raw or Cooked Fish) and stroked (`Ball of Wool` or right-click `Interact → Stroke`) every `~15–20 minutes` of active following; neglecting hunger or attention causes the Kitten to run away permanently.
- **West Ardougne Death Rune Trade:** Adult or Overgrown Cats can be traded to West Ardougne citizens for **`100` Death Runes** (**`200` Death Runes** with **Ardougne Cloak 1+**).
- **Hellcats & Spicy Stews (*Evil Dave's RFD Subquest*):** Sending a Cat/Wily Cat into Evil Dave's basement to catch Hell-rats converts it into a **Hellcat** (red/black coat) and collects **Red, Yellow, Orange, and Brown Spices** (4 doses/shaker) used for Spicy Stews (`[-6, +6]` visible skill boosts).

#### 3.6.2 Summoning Pets (Jan 2008 – Dec 2009 Roster)
- **Roster:** Dogs (Terrier, Greyhound, Labrador, Dalmatian, Sheepdog, Bulldog — `4` Summ), Gecko (`10`), Penguin (`30`), Giant Crab (`40`), Raven (`50`), Squirrel (`60`), **God Birds** (Saradomin Owl, Guthix Raptor, Zamorak Hawk — `70`, hatched from Bird's Eggs in Yanille/Taverley incubators), **Phoenix Eggling** (`72`, *In Pyre Need* Jan 2009), Raccoon (`80`), Vulture (`85`), Chameleon (`90`), Monkey (`95`), **Baby Dragons** (Green, Blue, Red, Black — `99` Summ), plus **5 Soul Wars Slayer Pets** (Feb 2009: Creeping Hand `1`, Minitrice `25`, Baby Basilisk `40`, Baby Kurask `70`, Abyssal Minion `85` — *TzRek-Jad excluded*).
- **Growth % & Hunger %:**
  - Active following pet tracks `growthPct` (`0..100%`) and `hungerPct` (`0..100%`) in the Follower Details (`662`) interface.
  - `growthPct` increases by `1%` every `2–4` minutes (species-dependent; e.g., Dogs `14%/hr`, Monkeys `15%/hr`) until `100%` (**Adult** stage). Juvenile pets gain `hungerPct` at `+5%` every `2` minutes; once at `100%` Adult stage, growth halts and `hungerPct` accrues at half the juvenile rate (`+2.5%` every `2` minutes).
  - If `hungerPct` reaches `100%`, the pet **runs away permanently**. Feeding the species' preferred food (raw meat, fish, fruit, runes/ores for some) resets `hungerPct = 0%`.
- **Storage & Death:** Picked up into `1` inventory slot (`Interact → Pick-up`) or stored safely in a **POH Menagerie** (`37` Construction Pet House). Lost permanently if following on a dangerous PvM/PvP death (unless stored in POH Menagerie).

---

## Section 4: Skill Progression Core & Non-Combat Skills Specification (December 2009 RS2 HD, rev ~550–578)

> **Canonical Era Boundary**: December 2009 (RS2 HD, 24-skill roster, 99 Hitpoints pre-Constitution/LP x10 scaling).
> **Included 2009 Content**: Living Rock Caverns (Sep 2009), Dragon Pickaxe (Sep 2009), Choking Ivy (Sep 2009), Cavefish & Rocktail (Sep 2009), High-Level Herblore / Extremes / Overloads (Oct 2009), Advanced Gnome & Barbarian Agility Courses + Agile Gear (Jun 2009), Kuradal & Kuradal's Dungeon + Ferocious Ring (Dec 8, 2009), All Fired Up Beacons & Inferno Adze (Aug 2008), Great Orb Project (Aug 2008), Smoking Kills Slayer Points (Jun 2008).
> **Strictly Excluded (2010+)**: Dungeoneering (Apr 2010), Kingly/Zombie Implings (Feb 2010), LP x10 Constitution rework (Mar 2010), Herblore Habitat / Jadinko Lair (Nov 2010), Toolbelt (2011), Artisan's Workshop (2011), Urns (2011), Bonfires (2012), Runespan (2012), Slayer Co-op (2012), Rooftop Agility / OSRS-exclusive content.

---

### 4.1 Universal Skill Progression System

#### 4.1.1 Roster & Core Limits
- **Total Skills**: 24 (8 Combat: Attack, Strength, Defence, Ranged, Prayer, Magic, Hitpoints, Summoning; 16 Non-Combat: Mining, Woodcutting, Fishing, Hunter, Smithing, Crafting, Fletching, Cooking, Firemaking, Herblore, Runecrafting, Construction, Agility, Thieving, Slayer, Farming).
- **Level Cap**: `1..99` (Hitpoints starts at Level `10`, `1,154` XP; all other skills start at Level `1`, `0` XP).
- **Max Total Level**: `24 * 99 = 2,376`.
- **XP Cap**: `200,000,000.0` XP per skill (stored internally as `int32` tenths of an XP: max `2,000,000,000` units = `200M` XP, allowing `0.1` XP precision).

#### 4.1.2 Exact XP-to-Level Formula
```text
xp(L) = floor( 1/4 * sum_{i=1}^{L-1} floor( i + 300 * 2^(i / 7) ) )
```
- **Inverse Lookup**: `level(xp)` is the largest integer `L in [1, 99]` such that `xp >= xp(L)`.
- **Key Checkpoints**:

| Level | Cumulative XP | Delta to Next | Level | Cumulative XP | Delta to Next |
|---:|---:|---:|---:|---:|---:|
| 1 | 0 | 83 | 60 | 273,742 | 28,546 |
| 10 | 1,154 | 204 | 70 | 737,627 | 76,928 |
| 20 | 4,470 | 554 | 75 | 1,210,421 | 126,242 |
| 30 | 13,363 | 1,470 | 80 | 1,986,068 | 207,143 |
| 40 | 37,224 | 3,947 | 85 | 3,258,594 | 339,865 |
| 50 | 101,333 | 10,612 | 90 | 5,346,332 | 557,633 |
| 55 | 166,636 | 17,404 | 92 | 6,517,253 | 679,762 |
| 58 | 224,466 | 23,420 | 99 | 13,034,431 | — (Cap 200M) |

- Note: Level 92 (`6,517,253` XP) is mathematically `50.0%` of Level 99 (`13,034,431` XP). XP doubles approximately every `7` levels.

#### 4.1.3 Stat Boosts, Drains & Decay Rules
- **Stat Tuple**: Every skill stores `(base_level, current_level)`.
- **Visible Boosts** (potions, pies, stews, Skillcape emote): Modify `current_level` directly. Satisfy level requirements for crafting/gathering/shortcuts/quests unless explicitly flagged `unboostable` (e.g., entering Guilds except where noted, equipping gear, Fairy Ring/Slayer Master unlocks).
- **Invisible Boosts** (Summoning familiars like Granite Lobster `+4` Fishing, Beaver `+2` Woodcutting, Lava Titan `+10` Mining; Guild bonuses; Clan/assist): Added directly to effective level `L_eff` inside gathering/success rolls ONLY. Never unlock higher-tier nodes or satisfy quest/craft level gates.
- **Effective Level**: `L_eff = clamp(current_level + invisible_boost, 1, 255)` (in gathering interpolation, `L_eff` may exceed `99` and continues extrapolating linearly until clamped to `[0, 1]`).
- **Decay / Regeneration Clock**: Every **100 ticks (60 seconds)** on the player's personal stat timer:
  - If `current_level > base_level`: `current_level -= 1` (except Hitpoints/Prayer, which do not decay naturally; Overloads override decay by refreshing every 25 ticks).
  - If `current_level < base_level`: `current_level += 1` (doubled to every 50 ticks / 30s with Rapid Restore prayer).
  - **Logging out** pauses the stat decay timer; **logging in** resets the 100-tick countdown in RS2 (enabling 1-minute boost preservation via relogging, though patched later in OSRS).

##### Canonical 2009 Non-Combat Skill Boost Table
| Source | Skill(s) Boosted | Exact Modifier | Visibility / Stacking Notes |
|---|---|---|---|
| **Crystal Saw** (*The Eyes of Glouphrie*) | Construction | **`+3`** (items requiring a Saw only) | **Invisible**; stacks with POH Cup of Tea (`+3` + `+3` = `+6`, or `+8` total with Gilded Tea!). |
| **POH Cup of Tea** (Kitchen) | Construction | `+1` (Clay), `+2` (Porcelain), `+3` (Gilded Teacup w/ Teapot) | Visible; stacks with Crystal Saw. |
| **Dwarven Stout / (m)** | Mining, Smithing | `+1` / `+2` (Mature) | Visible (`-2` Atk/Str/Def). |
| **Greenman's Ale / (m)** | Herblore | `+1` / `+2` (Mature) | Visible (`-2` Atk/Str/Def). |
| **Chef's Delight / (m)** | Cooking | `+1 + floor(0.05 * L)` / `+2 + floor(0.05 * L)` (`+5` / `+6` at 99) | Visible. |
| **Garden Pie** | Farming | `+3` (2 bites) | Visible. |
| **Fish Pie / Admiral Pie** | Fishing | `+3` / **`+5`** (2 bites) | Visible. |
| **Wild Pie** | Slayer, Ranged | **`+5` Slayer**, `+4` Ranged (2 bites, `11` HP/bite) | Visible (allows killing higher-level Slayer monsters). |
| **Summer Pie** | Agility | **`+5`** (2 bites, `11` HP + `10%` Run/bite) | Visible. |
| **Evil Dave Spicy Stew** | Any (by Spice color) | `[-2,+2]` (1 dose), `[-4,+4]` (2 doses), **`[-6,+6]`** (3 doses) | Visible; `1/13` uniform roll on `[-6..+6]` for 3 doses. |

#### 4.1.4 Skillcapes (Capes of Accomplishment)
- **Requirement**: `base_level == 99` in the skill.
- **Cost**: `99,000` gp from the respective Skill Master (includes matching Skill Hood).
- **Untrimmed vs Trimmed**: First 99 cape is **Untrimmed** (`+9` all Defences, `0` Prayer). Upon achieving a **second 99**, all existing and future Skillcapes automatically convert to **Trimmed** (`+9` all Defences, `+4` Prayer).
- **Active Boost**: Right-click `Operate` (when worn) grants a visible `+1` boost (`99 -> 100`) to that skill (refreshes to `100`, does not stack past `100`), plus plays the unique Skillcape emote. No passive perks existed in 2009 (Skillcape perks were added in 2015).

#### 4.1.5 Universal RS2 Gathering & Skilling Roll Formula (`stat_random`)
All probabilistic gathering, cooking, thieving, and agility checks use RS2's integer-interpolated `stat_random(level, low, high)` against a uniform `0..255` roll (`random(256)`):

```text
interp(L, low, high) = floor( (low * (99 - L)) / 98 + (high * (L - 1)) / 98 + 0.5 )
P_success(L)         = clamp( (1 + interp(L, low, high)) / 256, 0.0, 1.0 )
```
- **Integer Evaluation**: Roll `r = rand_int(0, 255)`. Action succeeds iff `r <= interp(L_eff, low, high)`.
- **Cascading Rolls** (multi-output nodes, e.g., Barbarian Fishing, Big Net, Gem Rocks): Evaluate highest-tier item's `stat_random` first; on failure, cascade down to the next tier in descending level order.
- **Tick Cycle Engine**: Server runs at **0.6s per game tick (100 ticks/min)**. All skilling loops execute an action check every `N` ticks (`N` = tool/method cycle) and cancel immediately on movement, damage interrupt (where applicable), inventory full, or node depletion.
- **Make-X Interface**: Standard artisan chatbox selection offers `Make 1`, `Make 5`, `Make 10`, `Make X` (custom numeric prompt), and `Make All` (processes until materials exhausted or interrupted).

---

### 4.2 Gathering Skills

#### 4.2.1 Mining
##### Pickaxe Tiers & Cycle Mechanics
- Pickaxes do **not** modify `low`/`high` rock probability (except Dragon Pickaxe / Inferno Adze subtle speed advantage); they govern **roll cycle ticks** (`T_roll`).
- Equipping requires Attack level; using from inventory requires only Mining level.

| Pickaxe | Mining Lvl | Attack Lvl | Roll Cycle (Ticks) | Notes |
|---|---:|---:|---:|---|
| Bronze | 1 | 1 | 8 (4.8s) | Base |
| Iron | 1 | 1 | 7 (4.2s) | |
| Steel | 6 | 5 | 6 (3.6s) | |
| Mithril | 21 | 20 | 5 (3.0s) | |
| Adamant | 31 | 30 | 4 (2.4s) | |
| Rune | 41 | 40 | 3 (1.8s) | |
| Inferno Adze | 41 | 40 | 3 (1.8s) | Functions as Rune Pickaxe + Dragon Hatchet (All Fired Up 2008, req 92 FM / 61 WC / 41 Mining) |
| Dragon Pickaxe | 61 | 60 | 3 (1/6 chance of 2 -> avg 2.83t) | Released Sep 9, 2009 (Chaos Dwarf Battlefield drop). Spec (100%): `+3` Mining boost. |

##### Ore Tiers, Depletion & Respawn Timers
- **Standard Rocks**: Yield 1 ore per depletion (`100%` deplete on success).
- **Respawn Scaling (2009 RS2)**: Base respawn `T_base` scales inversely with world population `P in [0, 2000]`:
  `T_respawn = floor( T_base * (1 - P / 4000) )` (i.e., up to **50% faster** on a full 2,000-player world).

| Ore / Node | Mining Lvl | XP | Base Respawn (Ticks) | Low / High (Approx) | Notes |
|---|---:|---:|---:|---:|---|
| Rune / Pure Essence | 1 / 30 | 5 | Never depletes | Guaranteed / 3t | Pure Essence requires 30 Mining + Members |
| Clay / Copper / Tin | 1 | 5 / 17.5 / 17.5 | 2 / 7 / 7 | 128 / 255 | |
| Blurite | 10 | 17.5 | 40 | 64 / 200 | Knight's Sword |
| Limestone | 10 | 26.5 | 15 | 64 / 200 | |
| Iron | 15 | 35 | 15 (9s base; 4.5s @ 2k) | 96 / 255 | Powermining standard |
| Silver | 20 | 40 | 100 (60s) | 48 / 200 | |
| Coal | 30 | 50 | 50 (30s) | 32 / 140 | |
| Sandstone (1/2/5/10kg) | 35 | 30/40/50/60 | 15 | 48 / 180 | Quarry (desert heat) |
| Gem Rocks (Shilo) | 40 | 65 | 100 (60s) | 28 / 70 | Opal->Dragonstone; Glory drastically raises success |
| Gold | 40 | 65 | 100 (60s) | 24 / 100 | |
| Granite (500g/2kg/5kg) | 45 | 50/60/75 | 15 | 36 / 140 | Quarry; 3rd rock nerfed Sep 2009 |
| Mithril | 55 | 80 | 200 (120s) | 16 / 68 | |
| Adamantite | 70 | 95 | 400 (240s) | 8 / 38 | |
| **Concentrated Coal** (LRC) | 77 | 50 | ~100–200t collapse | Multi-ore vein | Sep 17, 2009; yields 1 coal/roll until vein collapses |
| **Concentrated Gold** (LRC) | 80 | 65 | ~100–200t collapse | Multi-ore vein | Sep 17, 2009; yields 1 gold/roll until vein collapses |
| Runite | 85 | 125 | 1,200 (12m base; 6m @ 2k) | 4 / 18 | 17/256 @ 85 -> 19/256 @ 99 |

##### Random Gems & Bonuses
- **Base Gem Roll**: `1/256` per mined ore (excluding Essence, Clay, Limestone).
- **Charged Amulet of Glory**: Increases gem rate to `1/86` (`~3x`).
- **Gem Table**: Uncut Sapphire (`64/128`), Emerald (`32/128`), Ruby (`16/128`), Diamond (`16/128` -> actually `64:32:16:16` or `50% / 25% / 12.5% / 12.5%` / `4/128` Diamond depending on table; exact RS2 random mining gem weights: Sapphire `50%`, Emerald `25%`, Ruby `18.75%`, Diamond `6.25%`).
- **Varrock Armour (Diary)**: 10% chance to mine 2 ores simultaneously (Armour 1: up to Coal; Armour 2: up to Mithril; Armour 3: up to Adamantite; does NOT work on Runite or LRC in 2009).

---

#### 4.2.2 Woodcutting
##### Hatchet Tiers
- Roll cycle is **4 ticks (2.4s)** for all hatchets; hatchet tier directly increases the `low`/`high` success parameters (unlike Mining).

| Hatchet | WC Lvl | Attack Lvl | Relative Speed Tier | Notes |
|---|---:|---:|---:|---|
| Bronze | 1 | 1 | 1.00x | Base `low`/`high` |
| Iron | 1 | 1 | 1.50x | |
| Steel | 6 | 5 | 2.00x | |
| Black | 6 | 10 | 2.25x | |
| Mithril | 21 | 20 | 2.50x | |
| Adamant | 31 | 30 | 3.00x | |
| Rune | 41 | 40 | 3.50x | |
| Dragon Hatchet | 61 | 60 | 3.85x (+10% over Rune) | Dagannoth Kings drop. Spec (100%): `+3` WC boost. |
| Inferno Adze | 61 | 40 | 3.85x (Dragon WC speed) | **1/3 (33.3%) chance** to incinerate chopped log for full Firemaking XP (0 log yielded). Req 92 FM, 61 WC, 41 Mining. |

##### Tree Tiers, Depletion & Respawn
- **Single-Log Trees** (Normal, Achey, Dead): `100%` depletion after 1 log.
- **Multi-Log Trees** (Oak through Magic): Each successful log rolls **`1/8` (12.5%)** depletion check (no fixed timer in 2009 RS2; timer-based trees are OSRS 2023).

| Tree | WC Lvl | XP | Depletion | Respawn (Ticks) | Notes |
|---|---:|---:|---|---:|---|
| Normal / Dead / Achey | 1 | 25 | 100% (1 log) | 100 (60s) | |
| Oak | 15 | 37.5 | 1/8 per log | 14 (8.4s) | |
| Willow | 30 | 67.5 | 1/8 per log | 14 (8.4s) | |
| Teak | 35 | 85 | 1/8 per log | 15 (9.0s) | Karamja/Ape Atoll |
| Maple | 45 | 100 | 1/8 per log | 60 (36s) | Seers' Village |
| Hollow (Bark) | 45 | 82.5 | 1/8 per log | 60 (36s) | Mort Myre |
| Mahogany | 50 | 125 | 1/8 per log | 15 (9.0s) | Tai Bwo Wannai / Ape Atoll |
| Arctic Pine | 54 | 40 | 1/8 per log | 20 (12s) | Neitiznot (Fremennik Isles) |
| Eucalyptus | 58 | 165 | 1/8 per log | 60 (36s) | Oo'glog (As a First Resort, 2008) |
| Yew | 60 | 175 | 1/8 per log | 100 (60s) | |
| **Choking Ivy** | 68 | **332.5** | Depletes after N chops | 40 (24s) | Released Sep 17, 2009. Yields **0 logs**, can drop Bird's Nests. AFK meta. |
| Magic | 75 | 250 | 1/8 per log | 320 (192s) | |

##### Bird's Nests & Canoes
- **Bird's Nest Drop**: **`1/256`** per log chopped (or per Ivy cut). Drops to ground beneath player, despawns after **50 ticks (30s)** if unlooted.
  - **Strung Rabbit Foot** (Hunter): Increases nest chance by ~5% (to ~`1/243`) and shifts table toward Bird Eggs & Seeds over Rings.
  - **Nest Contents**: Tree Seeds (~62%), Rings (~32%), Bird's Eggs — Red/Green/Blue (~3%, hatchable via Summoning 70 into God Birds), Empty (`3%`).
- **Canoe Carving (River Lum)**: Log (`12` WC, 30 XP, 1 station), Dugout (`27` WC, 60 XP, 2 stations), Stable Dugout (`42` WC, 90 XP, 3 stations), Waka (`57` WC, 150 XP, anywhere including Wilderness Pond).
- **Lumberjack Outfit** (Temple Trekking): Hat (`+0.4%`), Top (`+0.8%`), Legs (`+0.6%`), Boots (`+0.2%`), Full Set Bonus (`+0.5%`) = **`+2.5%` WC XP**.

---

#### 4.2.3 Fishing
##### Cycle & Spot Movement
- **Roll Cycle**: **5 ticks (3.0s)** per catch attempt (Barbarian Heavy Rod: 5 ticks; Karambwan: 4 ticks).
- **Spot Movement**: Fishing spots relocate periodically within their local anchor pool every **260–530 ticks (~2.6–5.3 minutes)** (LRC Cavefish/Rocktail shoals move every ~3–5 minutes).
- **Invisible Summoning Boosts**: **Ibis** (56 Summoning, `+3` invisible Fishing + passive fish foraging), **Granite Lobster** (74 Summoning, `+4` invisible Fishing + passive Swordfish/Shark foraging).

##### Fishing Methods & Fish Tiers

| Method / Tool | Fish | Fish Lvl | XP | Bait / Extra | Notes |
|---|---|---:|---:|---|---|
| Small Fishing Net | Shrimps / Anchovies | 1 / 15 | 10 / 40 | None | Cascading roll |
| Fishing Rod + Bait | Sardine / Herring / Pike | 5 / 10 / 25 | 20 / 30 / 60 | Fishing bait | |
| Big Fishing Net | Mackerel / Cod / Bass | 16 / 23 / 46 | 20 / 45 / 100 | None | Also rolls junk/caskets/oysters |
| Fly Fishing Rod | Trout / Salmon | 20 / 30 | 50 / 70 | Feathers | Shilo Village / Barb Village |
| Harpoon | Tuna / Swordfish | 35 / 50 | 80 / 100 | None (Barehand: 55/70 Fish + 35/50 Str) | Barbarian Training |
| Lobster Pot | Lobster | 40 | 90 | None | |
| Barbarian Heavy Rod | Leaping Trout / Salmon / Sturgeon | 48 / 58 / 70 | 50 / 70 / 80 | Feathers / Roe / Caviar | Also grants 5/6/7 Agi & Str XP; Otto's Grotto |
| Small Net (Piscatoris) | Monkfish | 62 | 120 | Swan Song quest | |
| Karambwan Vessel | Karambwan | 65 | 50 | Raw Karambwanji (5 Fish) | 4-tick cycle |
| Harpoon | Shark | 76 | 110 | None (Barehand: 96 Fish + 76 Str) | |
| Fishing Rod (LRC) | **Cavefish** | **85** | **300** | Fishing bait | Released Sep 17, 2009 (Living Rock Caverns) |
| Fishing Rod (LRC) | **Rocktail** | **90** | **380** | Living minerals | Released Sep 17, 2009 (Living Rock Caverns) |

---

#### 4.2.4 Hunter
##### Simultaneous Trap Limits
```text
max_traps(lvl, in_wilderness) = 1 + floor(lvl / 20) + (in_wilderness ? 1 : 0)
```
- **Thresholds**: `1` (Lvl 1–19), `2` (20–39), `3` (40–59), `4` (60–79), `5` (80–99). Wilderness grants **`+1`** (up to `6` at 80+).
- **Trap Timeout / Collapse**: Placed trap stays armed for **100 ticks (60s)**; if triggered or timed out, it enters collapsed/caught state for **100 ticks (60s)** before despawning (120s total lifetime if untouched).
- **Modifiers**:
  - **Smoking Traps** (using lit Torch on trap): Removes player scent, modest `+~2–5%` catch rate bonus.
  - **Camouflage Gear** (Polar, Jungle, Wood, Desert, Larupia, Graahk, Kyatt): Reduces detection radius in matching biome.
  - **Arctic Bear** (71 Summoning): `+7` invisible Hunter boost.

##### Trap Types & Key Creatures (2009 Meta)

| Trap / Method | Examples | Level | XP | Notes |
|---|---|---:|---:|---|
| Bird Snare | Crimson Swift / Tropical Wagtail | 1 / 19 | 34 / 95.8 | 1-tile snare |
| Tracking | Polar Kebbit / Razor-backed Kebbit | 1 / 49 | 30 / 348 | Noose wand + trail inspection |
| Butterfly Net | Ruby Harvest / Black Warlock | 15 / 45 | 24 / 54 | Barehanded requires +10 Hunter & Agility |
| Deadfall | Wild Kebbit / Prickly Kebbit | 23 / 37 | 128 / 204 | Max 1 deadfall at a time |
| Rabbit Snare | Ferret / White Rabbit | 27 | 115 / 144 | Burrow flushing with ferret |
| Net Trap | Swamp Lizard / Orange / Red / Black Salamander | 29 / 47 / 59 / 67 | 152 / 224 / 272 / 319.5 | Uses rope + small net on young tree; Red Salamanders = top mid-lvl XP |
| Pitfall | Spined Larupia / Horned Graahk / Sabre-toothed Kyatt | 31 / 41 / 55 | 180 / 240 / 300 | Teasing stick + logs + knife |
| Falconry | Spotted / Dark / Dashing Kebbit | 43 / 57 / 69 | 104 / 132 / 156 | 500 gp entry, Piscatoris |
| Box Trap | Grey Chinchompa / **Red Chinchompa** / **Grenwall** | 53 / 63 / 77 | 198.4 / 265 / 1,100 | Grenwalls (Isafdar, Oct 2009) baited with raw pawya meat -> Grenwall spikes (for Extreme Ranging!) |

##### Implings & Puro-Puro (December 2009 Roster)
- **Tools**: Butterfly Net (or Magic Butterfly Net `+8` Hunter roll bonus) + Impling Jar.
- **Overworld vs Puro-Puro**: Catching in overworld yields higher XP (`~1.2x`).
- **2009 Impling Roster (11 Types)**: Baby (`17`), Young (`22`), Gourmet (`28`), Earth (`36`), Essence (`42`), Eclectic (`50`), **Spirit (`54`, added 2008)**, Nature (`58`), Magpie (`65`), Ninja (`74`), **Dragon (`83`, 300/390 XP)**.
- **Era Exclusion**: **Zombie (`87`)** and **Kingly (`91`)** Implings were released **22 February 2010** and are **strictly excluded** from December 2009.

---

### 4.3 Artisan Skills

#### 4.3.1 Smithing
##### Smelting (Furnace — 4 ticks / bar)

| Bar | Smith Lvl | Ores Required | XP | Special Mechanics |
|---|---:|---|---:|---|
| Bronze | 1 | 1 Copper + 1 Tin | 6.2 | |
| Blurite | 8 | 1 Blurite | 8.0 | |
| Iron | 15 | 1 Iron | 12.5 | **Flat `50%` fail rate** at all Smithing levels `15–99` in Dec 2009 *(the `50%→80%` scaling at Lvl 45 was added 3 March 2010 — excluded)*. **`100%` success** with **Ring of Forging** (`140` bars, player-bound varp), **Superheat Item**, or **Blast Furnace**. |
| Silver | 20 | 1 Silver | 13.7 | |
| Steel | 30 | 1 Iron + 2 Coal | 17.5 | |
| Gold | 40 | 1 Gold | 22.5 | **Goldsmith Gauntlets** (Family Crest): **56.2 XP** (`2.5x`, exact +33.7 XP). |
| Mithril | 50 | 1 Mithril + 4 Coal | 30.0 | |
| Adamantite | 70 | 1 Adamantite + 6 Coal | 37.5 | |
| Runite | 85 | 1 Runite + 8 Coal | 50.0 | |

- **Superheat Item** (43 Magic, 1 Nature + 4 Fire): Instantaneous smelt in inventory (3 ticks), 100% Iron success, grants full Smithing XP (including Goldsmith Gauntlets) + 53 Magic XP.

##### Anvil Smithing (5 ticks / item; 3 ticks for Nails/Bolts/Dart tips)
- **XP per Bar Used**: Bronze `12.5`, Iron `25.0`, Steel `37.5`, Mithril `50.0`, Adamant `62.5`, Rune `75.0`.
- **Bar Costs**: Dagger/Dart tips/Nails/Arrowtips/Bolts (`1` bar), Sword/Scimitar/Medium Helm/Throwing knives (`1–2` bars), Full Helm/Longsword/Square Shield (`2` bars), Platelegs/Plateskirt/Kiteshield/2H Sword (`3` bars), Platebody (`5` bars — Rune Platebody requires **99 Smithing**).
- **Special 2009 Smithing Recipes**:
  - **Cannonballs**: 35 Smithing (Dwarf Cannon), 1 Steel bar -> 4 Cannonballs, `25.6` XP, 9 ticks/bar at furnace with Ammo mould.
  - **Godsword Blade**: 80 Smithing, combine Shards 1+2+3 on anvil (`200` XP total).
  - **Dragonfire Shield**: 90 Smithing, Draconic Visage + Anti-dragon shield (`2,000` XP).
  - **Dragon Platebody**: 92 Smithing (While Guthix Sleeps, Nov 2008), Ruined Dragon Armour (lump + slice + shard) at the **Dragon Forge** (Ancient Cavern) using a Blast Fusion Hammer (`2,000` XP).

##### Blast Furnace (Keldagrim, 2005)
- **Core Mechanic**: Requires **half the Coal** for Steel (`1`), Mithril (`2`), Adamant (`3`), and Rune (`4`) bars.
- **Cooperative Stations**: Conveyor Belt (load up to 28 primary ores + 254 coal), Stove (shovel coke), Pump (maintain green pressure gauge; red explodes/damages), Pedals (drive belt), Pipe Repair (hammer), Bar Dispenser (cool with bucket of water or wear Ice Gloves).

---

#### 4.3.2 Crafting
- **Tick Speeds**: Leather/D'hide `3` ticks, Gem cutting `2` ticks, Jewellery smelting `3` ticks, Glassblowing `3` ticks, Battlestaves `2` ticks, Flax spinning `3` ticks.
- **Leather & Dragonhide**: Soft Leather (`1–18`), Hard Leather (`28`, 35 XP), Green D'hide (`57/60/63`, 62 XP/hide), Blue (`66/68/71`, 70 XP/hide), Red (`73/75/77`, 78 XP/hide), Black (`79/82/84`, 86 XP/hide — Black D'hide Body = `258` XP / 3 hides).
- **Gem Cutting (Chisel)**: Opal (`1`, 15 XP, crushable), Jade (`13`, 20 XP), Red Topaz (`16`, 25 XP), Sapphire (`20`, 50 XP), Emerald (`27`, 67.5 XP), Ruby (`34`, 85 XP), Diamond (`43`, 107.5 XP), Dragonstone (`55`, 137.5 XP), Onyx (`67`, 167.5 XP).
- **Jewellery (Furnace + Mould)**: Gold Ring (`5`), Necklace (`6`), Bracelet (`7`, added 2007), Amulet (`8`), Tiara (`23`, Silver). Gem tiers scale up to **Onyx Amulet (90 Crafting, 165 XP)**.
- **Glassblowing**: Molten glass (Soda ash + Bucket of sand at furnace, or Superglass Make lunar spell `77` Magic = `1.3x` avg yield) -> Beer glass (`1`), Unpowered orb (`46`, 52.5 XP), Lantern lens (`49`, 55 XP), Dorgeshuun light orb (`87`, 70 XP).
- **Battlestaves**: Attach charged orb to Battlestaff: Water (`54`, 100 XP), Earth (`58`, 112.5 XP), Fire (`62`, 125 XP), Air (`66`, 137.5 XP).
- **Slayer Rings (Smoking Kills, 2008)**: **75 Crafting** (300 Slayer points unlock), Gold bar + Enchanted Gem + Ring mould -> `15` XP, 8 teleports (Slayer Tower, Fremennik Dungeon, Tarn's Lair, Sumona).
- **Other**: Flax -> Bowstring (`10`, 15 XP), Pottery (`1–25`), Loom/Sacks/Baskets (`21–36`), Snelms (`15`, 32.5 XP).

---

#### 4.3.3 Fletching
- **Bows (Knife on Log -> Unstrung `3t`; Bowstring on Unstrung -> Strung `2t`)**:

| Tier | Shortbow Lvl (Cut/Str) | Shortbow XP (Cut/Str) | Longbow Lvl (Cut/Str) | Longbow XP (Cut/Str) |
|---|---:|---:|---:|---:|
| Normal | 5 / 5 | 5 / 5 | 10 / 10 | 10 / 10 |
| Oak | 20 / 20 | 16.5 / 16.5 | 25 / 25 | 25 / 25 |
| Willow | 35 / 35 | 33.3 / 33.3 | 40 / 40 | 41.5 / 41.5 |
| Maple | 50 / 50 | 50 / 50 | 55 / 55 | 58.3 / 58.3 |
| Yew | 65 / 65 | 67.5 / 67.5 | 70 / 70 | 75 / 75 |
| Magic | 80 / 80 | 83.3 / 83.3 | 85 / 85 | 91.5 / 91.5 |

- **Arrows (15 per action, 2 ticks)**: Shafts (`1`, 15/log, 5 XP) + Feathers -> Headless (`1`, 15 XP) + Tips -> Bronze (`1`, 19.5), Iron (`15`, 37.5), Steel (`30`, 75), Mithril (`45`, 112.5), **Broad (`52`, 150 XP, 300 Slayer pts)**, Adamant (`60`, 150), Rune (`75`, 187.5), Dragon (`90`, 225).
- **Crossbows & Bolts**: Stock + Limbs + Crossbow String (`9` Bronze -> `69` Rune). Bolts feathered 10/action (`0` tick delay in RS2 = spam-clickable, or `1t` in Make-X): Bronze (`9`) -> Runite (`69`, 100 XP/10), **Broad Bolts (`55`, 30 XP/10, 300 Slayer pts)**. Gem-tipped bolts (`11` Opal -> `73` Onyx, enchantable via Magic).
- **Darts**: Feather + Dart Tip (`10` per click, **0-tick/instant**): Bronze (`10`, 18 XP) -> Dragon (`95`, 250 XP).

---

#### 4.3.4 Cooking
##### Cooking Surfaces & Burn Mechanics
- **Action Cycle**: **4 ticks (2.4s)** per item.
- **Burn Roll**: Uses `stat_random(Cooking_lvl, low, high)` where `low`/`high` depend on food + surface + gloves.
  - **Range vs Fire**: Ranges have higher `low`/`high` than open fires (lower burn rate).
  - **Lumbridge Castle Range** (Cook's Assistant): Additional `+~5–10%` burn reduction for low/mid-tier foods (and lowers stop-burn levels by 1–4 levels on selected fish).
  - **Cooking Gauntlets** (Family Crest): Dramatically lowers stop-burn levels for **Lobster, Swordfish, Monkfish, Shark, Cavefish, Rocktail** (does NOT affect Karambwan, Tuna, or Pies).

##### Food Heal Values & Burn Stop Levels (2009 Pre-LP x10)

| Food | Cook Lvl | XP | Heal (HP) | Stop Burn (Fire / Range) | Stop Burn (+Gauntlets) | Notes |
|---|---:|---:|---:|---:|---:|---|
| Shrimps | 1 | 30 | 3 | 34 / 34 | — | |
| Trout | 15 | 70 | 7 | 50 / 49 | — | |
| Salmon | 25 | 90 | 9 | 58 / 58 | — | |
| Tuna | 30 | 100 | 10 | 65 / 63 | 63 (no effect) | |
| Lobster | 40 | 120 | 12 | 74 / 74 | **64** | |
| Swordfish | 45 | 140 | 14 | 86 / 86 | **80** (81 on fire) | |
| Monkfish | 62 | 150 | 16 | 92 / 90 | **87–90** | |
| Karambwan | 30 | 190 | 18 | 99+ (never stops) | Never stops | Combo-eat food (0-tick eat delay after main food) |
| Shark | 80 | 210 | 20 | Never stops | **94** | |
| Sea Turtle | 82 | 211.3 | 21 | Never stops | Never stops | Fishing Trawler |
| **Cavefish** | **88** | **214** | **20** | Never stops | **94** | Sep 2009; also grants random `+2` combat stat boost |
| Manta Ray | 91 | 216.3 | 22 | Never stops | Never stops | Fishing Trawler |
| **Rocktail** | **93** | **225** | **23** | Never stops | **94** | Sep 2009; **overheals up to `MaxHP + 10`** (109/99) |

##### Multi-Step Foods & Wines
- **Potatoes**: Baked Potato (`7`) + Butter (`39`) + Topping -> Chilli (`41`, 14 HP), Cheese (`47`, 16 HP), Egg (`51`, 16 HP), Mushroom (`64`, 20 HP), **Tuna Potato (`68`, 22 HP, 309.5 total XP)**.
- **Pies**: Redberry (`10`), Garden (`34`, `+3` Farming), Fish (`47`, `+3` Fishing), Admiral (`70`, `+5` Fishing), Wild (`85`, `+5` Slayer, 11x2 HP), **Summer Pie (`95`, `+5` Agility, 11x2 HP + 10% run energy)**.
- **Jug of Wine** (`35` Cooking, Grapes + Jug of Water): Ferments after **20 ticks (12 seconds)** of no new wines being made; grants **`200` XP** per successful jug (ferment timer resets on each new wine made, enabling massive batch XP drops). Stop-fail level: **68**.
- **Gnome Cooking**: Battas, Bowls, Crunchies, Cocktails (`1–42` Cooking).

---

#### 4.3.5 Firemaking
##### Log Tiers & Lighting Mechanics
- **Action**: Use Tinderbox on Log on a walkable, fire-free, non-blocked tile.
- **Success Roll**: `stat_random(FM_lvl, 64, 512)` (effectively 100% by ~lvl 43+ for normal logs; higher logs have lower `low` values). Fails retry every **2 ticks** until lit.
- **Step-Off Tile Priority**: Upon lighting, player automatically steps 1 tile in strict priority order: **West -> East -> South -> North** (checking walkability/collision).
- **Fire Duration & Ashes**: Fire burns for **100–200 ticks (60–120s, randomized)**, then converts to 1 pile of Ashes on ground (despawns after 100t).

| Log | FM Lvl | XP | Notes |
|---|---:|---:|---|
| Normal / Achey | 1 | 40 | |
| Oak | 15 | 60 | |
| Willow | 30 | 90 | |
| Teak | 35 | 105 | |
| Arctic Pine | 42 | 125 | |
| Maple | 45 | 135 | |
| Mahogany | 50 | 157.5 | |
| Eucalyptus | 58 | 193.5 | |
| Yew | 60 | 202.5 | |
| Magic | 75 | 303.8 | |
| Pyre Logs (Shades of Mort'ton) | 5–80 | 50–404.5 | Sacred oil + logs; +5 FM lvl above base log |

##### Light Sources & Cave Gas Explosions
- **Open Flames** (Candle `1`, Torch `1`, Oil Lamp `12`, Candle Lantern `4`) explode in Swamp Gas caves (Lumbridge Swamp Cave), dealing `~15–25` damage and extinguishing light.
- **Enclosed Safe Lights**: Oil Lantern (`26`), **Bullseye Lantern (`49`)**, Mining Helmet (`65`), **Seers' Headband** (Diary, hands-free light).

##### Beacon Network — All Fired Up (August 2008)
- **Structure**: **14 Beacons** stretching from River Salve to Wilderness Volcano (requires `43`–`92` FM across network; `92` FM for Beacon 14 — Wilderness Volcano, plus 59 Smithing / 56 Construction / 70 Woodcutting / 60 Crafting / 64 Agility optional shortcut repairs).
- **Fuel**: Each beacon takes `20` logs (same type, up to Magic) to light + `5` logs to keeper NPC to maintain; burns ~12–18 minutes depending on log tier.
- **Simultaneous Lit Rewards (from King Roald)**:
  - **6 Beacons**: **Ring of Fire** (`+2%` Firemaking XP).
  - **10 Beacons**: **Flame Gloves** (`+2%` Firemaking XP; worn with Ring of Fire = **`+5%` set bonus**).
  - **14 Beacons**: **Inferno Adze** (Rune Pickaxe + Dragon Hatchet + 1/3 auto-burn for FM XP; requires 92 FM, 61 WC, 41 Mining).

---

#### 4.3.6 Herblore
##### Core Pipeline
1. **Clean Grimy Herb**: Instant (`1` tick, clickable per herb) -> small XP (`2.5` Guam -> `15.0` Torstol).
2. **Unfinished Potion**: Clean Herb + Vial of Water (`1` tick, `0` XP).
3. **Finished Potion (3-dose)**: Unfinished Potion + Secondary Ingredient (`2` ticks, full XP).
4. **Decanting**: Combine partial vials manually, or NPC **Bob Barter (Herbs)** at Grand Exchange decants noted/unnoted potions into 4-dose vials for free.
5. **Barbarian Mixes** (`4–86` Herblore): Add Roe (low-tier) or Caviar (high-tier) to a 2-dose potion -> 2-dose Mix (heals `+3` or `+6` HP per dose + grants bonus Herblore XP).

##### Standard Herb Tiers

| Herb | Clean Lvl | Clean XP | Key Potions |
|---|---:|---:|---|
| Guam | 3 | 2.5 | Attack (3) |
| Marrentill | 5 | 3.8 | Antipoison (5), Guthix Rest (18) |
| Tarromin | 11 | 5.0 | Strength (12), Serum 207 (15) |
| Harralander | 20 | 6.3 | Restore (22), Energy (26), Combat (36) |
| Ranarr | 25 | 7.5 | Defence (30), **Prayer (38, 87.5 XP)** |
| Toadflax | 30 | 8.0 | Agility (34), **Saradomin Brew (81, 180 XP)** |
| Irit | 40 | 8.8 | Super Attack (45, 100 XP), Super Antipoison (48) |
| Avantoe | 48 | 10.0 | Fishing (50), Super Energy (52, 117.5 XP), Hunter (53) |
| Kwuarm | 54 | 11.3 | **Super Strength (55, 125 XP)**, Weapon Poison (60) |
| Snapdragon | 59 | 11.8 | **Super Restore (63, 142.5 XP)** |
| Cadantine | 65 | 12.5 | **Super Defence (66, 150 XP)** |
| Lantadyme | 67 | 13.1 | **Antifire (69, 157.5 XP)**, Magic (76, 172.5 XP) |
| Dwarf Weed | 70 | 13.8 | **Ranging (72, 162.5 XP)** |
| Torstol | 75 | 15.0 | Zamorak Brew (78, 175 XP), **Overload (96, 1,000 XP)** |

##### Complete Canonical 2009 Potion & Brew Mathematical Formulas (Tradeable Core Roster)
All integer boosts cap at `base_level + boost_delta` (drinking again refreshes up to that cap, never stacking infinitely). Drains evaluate against **`current_level`** and clamp at a floor of **`1`** (`current_HP` clamps at `1` for Zamorak Brew). *(Strict Exclusion: **Super Combat Potion** [OSRS Aug 2014] and **Super Saradomin/Zamorak Brews** [RS3 2013] did NOT exist in 2009.)*

| Potion | Herb Lvl | Secondary Ingredient | XP | Exact Per-Dose Mathematical Effect (1–99 Scale) |
|---|---:|---|---:|---|
| **Attack / Strength / Defence** | `3 / 12 / 30` | Eye of Newt / Limpwurt Root / White Berries | `25 / 50 / 75` | `+floor(0.10 * Base) + 3` (`112/99`) |
| **Restore Potion** | `22` | Red Spiders' Eggs | `62.5` | Restores drained `Atk, Str, Def, Rng, Mag` by `+floor(0.30 * Base) + 10` (`0` Prayer/non-combat restore) |
| **Energy / Super Energy** | `26 / 52` | Chocolate Dust / Mort Myre Fungus | `67.5 / 117.5` | **`+20%` / `+40%` Run Energy** (doubled in 9 Jun 2009 update) |
| **Agility / Fishing / Hunter** | `34 / 50 / 53` | Toad's Legs / Snape Grass / Kebbit Teeth Dust | `80 / 112.5 / 120` | Flat **`+3`** visible boost to respective skill |
| **Combat Potion** | `36` | Goat Horn Dust (Harralander) | `84` | Boosts `Attack` & `Strength` by `+floor(0.10 * Base) + 3` (`112/99`) |
| **Prayer Potion** | `38` | Snape Grass | `87.5` | Restores `floor(0.25 * BasePrayer) + 7` Prayer pts (`floor(0.27 * BasePrayer) + 7` w/ Holy Wrench) |
| **Summoning Potion** | `40` | Cockatrice Egg (Spirit Weed) | `92` | Restores `floor(0.25 * BaseSumm) + 7` Summoning pts + **`+15` Familiar Special Move pts** |
| **Super Attack / Strength / Defence** | `45 / 55 / 66` | Eye of Newt / Limpwurt Root / White Berries | `100 / 125 / 150` | `+floor(0.15 * Base) + 5` (**`118/99`**) |
| **Super Restore** | `63` | Red Spiders' Eggs (Snapdragon) | `142.5` | Restores **ALL** drained skills (combat, non-combat & **Summoning pts**) by `floor(0.25 * Base) + 8` (`+32` at 99) AND **Prayer pts** by `floor(0.25 * BasePrayer) + 8` (`0.27` w/ Wrench) |
| **Sanfew Serum** | `65` | Unicorn Horn Dust + Snake Weed + Nail Beast Nails | `160` | Super Restore (`floor(0.25 * BasePrayer) + 9` Prayer; `floor(0.30 * Base) + 4` stats) + cures Poison & Disease + `6m` (`600t`) poison immunity |
| **Antifire Potion** | `69` | Dragon Scale Dust | `157.5` | Partial dragonfire protection for **`6 minutes` (`600 ticks`)** (`100%` immune when paired w/ Anti-dragon/DFS shield) |
| **Ranging Potion** | `72` | Wine of Zamorak | `162.5` | `+floor(0.10 * BaseRng) + 4` (**`112/99`**) |
| **Magic Potion** | `76` | Potato Cactus | `172.5` | Flat **`+4`** visible Magic boost (**`103/99`**) |
| **Zamorak Brew** | `78` | Jangerberries (Torstol) | `175` | **`+floor(0.20 * BaseAtk) + 2` Atk** (`120/99`), **`+floor(0.12 * BaseStr) + 2` Str** (`112/99`), **`-floor(0.10 * CurDef) - 2` Def** (min `1`), **`+floor(0.10 * BasePrayer)` Prayer**, non-lethal self-damage **`floor(0.10 * CurHP) + 2`** (clamped so `CurHP >= 1`) |
| **Saradomin Brew** | `81` | Crushed Bird's Nest (Toadflax) | `180` | **Overheals HP** by **`+floor(0.15 * BaseHP) + 2`** (cap `BaseHP + floor(0.15 * BaseHP) + 2` = **`115/99`**; `64 HP` per 4-dose vial!), boosts **Defence** by **`+floor(0.20 * BaseDef) + 2`** (`120/99`), drains **current** `Atk, Str, Mag, Rng` by **`floor(0.10 * CurStat) + 2`** (clamped to min `1`) |

##### October 7, 2009 High-Level Herblore Update (UNTRADEABLE in 2009!)
All potions below were **strictly untradeable** in 2009 (cannot be assisted via Assist System; boostable via Spicy Stew).

| Potion | Herb Lvl | Recipe (uses 3-dose base) | XP | Exact 2009 Effect |
|---|---:|---|---:|---|
| **Recover Special** | 84 | Super Energy (3) + Papaya Fruit | 200 | Restores **`+25%` Special Attack** energy. 30-second (50-tick) cooldown. Disabled in PvP/Wilderness. |
| **Super Antifire** | 85 | Antifire (3) + Phoenix Feather | 210 | **100% dragonfire immunity** for **6 minutes (600 ticks)** without needing Anti-dragon/DFS shield. |
| **Extreme Attack** | 88 | Super Attack (3) + Clean Avantoe | 220 | Boosts Attack by `floor(5 + 0.22 * L)` (`+26` -> **125/99**). |
| **Extreme Strength** | 89 | Super Strength (3) + Clean Dwarf Weed | 230 | Boosts Strength by `floor(5 + 0.22 * L)` (`+26` -> **125/99**). |
| **Extreme Defence** | 90 | Super Defence (3) + Clean Lantadyme | 240 | Boosts Defence by `floor(5 + 0.22 * L)` (`+26` -> **125/99**). |
| **Extreme Magic** | 91 | Magic Potion (3) + Ground Mud Runes | 250 | Boosts Magic by **`+7` flat** (**106/99**). |
| **Extreme Ranging** | 92 | Ranging Potion (3) + 5 Grenwall Spikes | 260 | Boosts Ranged by `floor(4 + 0.1923 * L)` (`+23` -> **122/99**). |
| **Super Prayer** | 94 | Prayer Potion (3) + Wyvern Bonemeal | 270 | Restores `floor(7 + 0.35 * Prayer)` (`+41` pts at 99). |
| **Overload** | **96** | All 5 Extremes (3) + Clean Torstol | **1,000** | Leaves 5 empty vials. See exact state machine below. |

##### Exact 2009 Overload State Machine
1. **Drink Guard**: Rejected if `current_HP <= 50` or already overloaded.
2. **Initial Damage Phase**: Deals **`5` hits of `10` HP** (`50` total damage), 1 hit every **2 ticks (1.2s)** across 10 ticks. Triggers hit-recoil animation; cannot be blocked by prayers/shields.
3. **Active Buff Phase (500 ticks / 5 minutes)**:
   - Applies all 5 Extreme boosts (`125` Atk/Str/Def, `122` Rng, `106` Mag at 99).
   - **Refresh Pulse**: Every **25 ticks (15 seconds)**, re-applies the Extreme boost delta (countering normal stat decay AND Saradomin Brew drains).
4. **Expiry Phase (at tick 500)**:
   - Boosts immediately reset to `base_level` (no lingering decay).
   - Restores **`+50` HP** (capped at `max_HP`). Early death or logout cancels the 50 HP heal.
   - **PvP Restriction**: Extremes & Overloads were disabled in PvP Worlds / Bounty Hunter shortly after release (PvM only).

##### Spicy Stews (*Recipe for Disaster — Freeing Evil Dave*)
- Adding `1–3` doses of each spice color (`25` Cooking req, max `3` doses per color, up to all `4` colors in one bowl; heals `6` HP) applies an independent random visible modifier per skill in that color's group (`1` dose: `[-2, +2]` | `2` doses: `[-4, +4]` | `3` doses: **`[-6, +6]`**):
  - **Red Spice (Combat — 5 skills):** `Attack`, `Strength`, `Defence`, `Ranged`, `Magic`.
  - **Orange Spice (Artisan / Skillcraft — 7 skills):** `Smithing`, `Cooking`, `Crafting`, `Firemaking`, `Fletching`, `Runecrafting`, `Construction`.
  - **Yellow Spice (Character / Support — 5 skills):** `Agility`, `Prayer` *(modifies current Prayer points only — does NOT boost usable Prayer level!)*, `Thieving`, `Slayer`, `Hunter`.
  - **Brown Spice (Gathering + Herblore — 5 skills):** `Mining`, `Woodcutting`, `Fishing`, `Farming`, `Herblore`.
  - *(Hitpoints and Summoning are unaffected by all 4 spices.)*

---

#### 4.3.7 Runecrafting
##### Essence & Altar Tiers
- **Rune Essence**: Air, Mind, Water, Earth, Fire, Body only.
- **Pure Essence**: All runes (required for Cosmic through Blood, Combination, and Ourania).
- **Era Note**: **Blood Altar** (Legacy of Seergaze, Apr 2008) is the highest altar in 2009. **Soul Altar** did **not** exist in 2009 (only obtainable randomly via Ourania Altar).

| Rune | RC Lvl | XP / Ess | Multiple Rune Thresholds (`2x / 3x / 4x / ...`) | Essence |
|---|---:|---:|---|---|
| Air | 1 | 5.0 | 11 (`2x`), 22 (`3x`), 33 (`4x`), 44 (`5x`), 55 (`6x`), 66 (`7x`), 77 (`8x`), 88 (`9x`), 99 (`10x`) | Normal/Pure |
| Mind | 2 | 5.5 | 14 (`2x`), 28 (`3x`), 42 (`4x`), 56 (`5x`), 70 (`6x`), 84 (`7x`), 98 (`8x`) | Normal/Pure |
| Water | 5 | 6.0 | 19 (`2x`), 38 (`3x`), 57 (`4x`), 76 (`5x`), 95 (`6x`) | Normal/Pure |
| Earth | 9 | 6.5 | 26 (`2x`), 52 (`3x`), 78 (`4x`) | Normal/Pure |
| Fire | 14 | 7.0 | 35 (`2x`), 70 (`3x`) | Normal/Pure |
| Body | 20 | 7.5 | 46 (`2x`), 92 (`3x`) | Normal/Pure |
| Cosmic | 27 | 8.0 | 59 (`2x`) | Pure |
| Chaos | 35 | 8.5 | 74 (`2x`) | Pure |
| Astral | 40 | 8.7 | 82 (`2x`) | Pure |
| Nature | 44 | 9.0 | 91 (`2x`) | Pure |
| Law | 54 | 9.5 | 95 (`2x` — *note: 2009 had NO 2x Law; 1x only!*) | Pure |
| Death | 65 | 10.0 | 99 (`2x` — *2009 had 1x only!*) | Pure |
| Blood | 77 | 10.5 | 1x only (Legacy of Seergaze, 2008) | Pure |

##### Combination Runes
- Crafted by using elemental runes + matching talisman (or Magic Imbue lunar spell `82` Magic) on opposite altar: Mist (`6`, 8/8.5 XP), Dust (`10`, 8.3/9), Mud (`13`, 9.3/9.5), Smoke (`15`, 8.5/9.5), Steam (`19`, 9.3/10), **Lava (`23`, 10/10.5 XP)**.
- **Success Rate**: `50%` base; **`100%`** while wearing a **Binding Necklace** (16 charges, breaks on 16th craft).

##### Essence Pouches & Degradation

| Pouch | RC Lvl | Capacity | Degrades After (Fills) | Degraded Capacity |
|---|---:|---:|---:|---:|
| Small | 1 | 3 | Never | — |
| Medium | 25 | 6 | 45 | 3 |
| Large | 50 | 9 | 29 | 7 -> 5 -> 3 |
| Giant | 75 | 12 | 11 | 9 -> 6 -> 3 |

- **Repair**: Free via **Dark Mage** in Abyss center or **NPC Contact** (67 Magic, Lunar spellbook).

##### The Abyss, Ourania (ZMI) Altar & Great Orb Project (2008)
- **The Abyss**: Teleport via Mage of Zamorak (Wilderness lvl 5) -> **Skulls player** & **drains Prayer to `0`**. Outer ring has 5 obstacles (Mining, Agility, Thieving, Woodcutting, Firemaking) with success chance `(skill_level + 1)%`. Inner ring contains portals to all altars (except Astral).
- **Ourania (ZMI) Altar** (Sep 2007): Requires Pure Essence only. Grants **`2.0x` (double) XP** per essence in 2009 RS2! Produces random runes (including Soul Runes) weighted progressively higher by RC level. Banker Eniola charges `20` runes of any type per bank open.
- **Great Orb Project (Aug 2008)** & **Omni-Tiara**: 50 RC Guild minigame. Rewards **Runecrafter Robes** (cosmetic/weight), **Water/Blood/etc. Altar Teleport Tablets**, and the **Omni-Talisman / Omni-Tiara / Omni-Talisman Staff** (requires showing all 13 talismans to Wizard Elriss -> enters any altar).

---

#### 4.3.8 Construction (Player-Owned Houses)
##### Grid & Architecture
- **Buildable Grid**: Up to **`33x33` rooms** (max active rooms scales with level: `20` at lvl 1 up to **`30` rooms** at lvl 96+; actually `20` at 1, `+1` per 6 levels, max `30`–`32` across **3 Floors**: Dungeon, Ground, Upstairs). Each room is `8x8` tiles with fixed **hotspots** (furniture slots).
- **Modes**: **Building Mode** (white ghost hotspots visible, guests ejected) vs **Normal Mode** (functional interactions, guests allowed via House Portal).

##### Planks & Costs

| Plank | Sawmill Cost | Plank Make (86 Magic) | XP / Plank |
|---|---:|---:|---:|
| Regular Plank | 100 gp | 70 gp + 2 Astral + 1 Nature + 15 Earth | 29 |
| Oak Plank | 250 gp | 175 gp + runes | 60 |
| Teak Plank | 500 gp | 350 gp + runes | 90 |
| Mahogany Plank | 1,500 gp | 1,050 gp + runes | 140 |

- **Construction Action**: `2` ticks build, `1` tick remove (Oak Larders `33` = 8 Oak planks / 480 XP; Oak Dungeon Doors `74` = 10 Oak planks / 600 XP; Mahogany Tables `52` = 6 Mahogany planks / 840 XP).

##### Servants / Butlers (Requires 2 Bedrooms)

| Servant | Con Lvl | Wage (per 8 Trips) | Carry Cap | Bank Trip Time |
|---|---:|---:|---:|---:|
| Rick | 20 | 500 gp | 6 | 60s (100t) |
| Maid | 25 | 1,000 gp | 10 | 30s (50t) |
| Cook | 30 | 3,000 gp | 16 | 17s (28t) |
| Butler | 40 | 5,000 gp | 20 | 12s (20t) |
| **Demon Butler** | **50** | **10,000 gp** | **26** | **7s (12t)** |

##### Key Functional Rooms (2009)
- **Chapel (45)**: **Gilded Altar** (`75` Con, `2` Marble Blocks + `4` Gold Leaves + `2` Mahogany Planks) + `2` Lit Marble Burners (Marrentill) = **`350%` Prayer XP** (`250%` altar + `50%` per burner).
- **Portal Chamber (50)**: Up to 3 permanent teleports (Varrock, Lumbridge, Falador, Camelot, Ardougne, Yanille, Kharyrll).
- **Quest Hall (35)**: **Mounted Amulet of Glory** (`47` Con) — unlimited Glory teleports.
- **Workshop (15)**: **Armour Stand** (`55` Con) — repairs Barrows armour with discount `cost * (1 - Smithing_lvl / 200)` (up to 50% off at 99 Smithing).
- **Study (40)**: **Lectern** (`40–67` Con) — crafts Soft Clay teleport/enchant/Bones-to-Peaches tablets.
- **Costume Room (42)**: Stores Treasure Trail items, Holiday items, Skillcapes, Magic sets, Armour sets (saves bank space).
- **Combat Ring (32)** & **Dungeon (70)**: Safe PvP dueling & trap/boss rooms (Steel Dragon `99` Con).

---

#### 4.3.9 Barbarian Training (3 July 2007)
Unlocked via **Otto Godblessed** (Otto's Grotto, south of Baxtorian Falls). Adds 5 cross-skill methods:
1. **Bow Firemaking (`42–75` FM):** Light Normal–Magic logs using any Shortbow/Longbow instead of a Tinderbox.
2. **Barehanded Fishing:** Catch Tuna (`55` Fish, `35` Str), Swordfish (`70` Fish, `50` Str), and Shark (`96` Fish, `76` Str) without a Harpoon (awards bonus Strength XP).
3. **Heavy Rod Fishing:** Catch Leaping Trout (`48` Fish, `15` Agi/Str), Leaping Salmon (`58` Fish, `30` Agi/Str), and Leaping Sturgeon (`70` Fish, `45` Agi/Str) with Barbarian Rod + Feathers/Offcuts. Gutting with a Knife yields **Roe** or **Caviar** + Fish Offcuts.
4. **Hastae Smithing:** Smith 1-handed Bronze–Rune **Hastae** (`1` bar + `1` log on Barbarian Anvil; same Smithing level as Spears).
5. **Barbarian Potion Mixes (`4–86` Herblore):** Add **Roe** (low-tier) or **Caviar** (high-tier) to a 2-dose potion → `2`-dose Mix (heals `+3` HP [Roe] or `+6` HP [Caviar] per dose + Herblore XP).
6. **Pyre Ships (Otto's Lake):** Use `1` Hatchet + `1` Log (Normal–Magic) + `1` Bow + **Mangled Bones** (feral barbarian spirit) OR **Chewed Bones** (`~1/42` drop from Mithril Dragons) → awards **`+250` to `+3,000` Firemaking XP**, `+50` to `+300` Prayer XP, and a **`1/250` chance for Dragon Full Helm** (Chewed Bones only).

---

### 4.4 Support Skills

#### 4.4.1 Agility
##### 2009 Agility Courses (No Rooftops — OSRS Only!)

| Course | Agi Lvl | Lap XP (2009) | Approx Lap Time | Fail / Damage Notes |
|---|---:|---:|---:|---|
| Gnome Stronghold | 1 | 86.5 | ~35s | Zero fail |
| Brimhaven Agility Arena | 1 (20/40 obs) | Tickets (1/min) | 60s/pillar | 1,000 tickets = 320,000 XP; Pirates' Hook (800) |
| Agility Pyramid | 30 | ~1,014 + 10k gp | ~140s | Stops failing at 70; Desert heat |
| Penguin Course | 30 | 540 | ~65s | Cold War quest; Penguin suit required |
| Barbarian Outpost | 35 | 153.2 | ~30s | Bar Crawl miniquest; low fail damage |
| Ape Atoll | 48 | 580 | ~42s | Monkey Madness + Ninja Greegree; **stops failing at 75** |
| Wilderness | 52 | 571.4 | ~40s | Revenant/PvP danger; pitfall deals ~`floor(MaxHP * 0.2) + 2` |
| Werewolf Course | 60 | 540 (+190 stick) | ~40s | Creature of Fenkenstrain + Ring of Charos |
| Dorgesh-Kaan | 70 | 2,750 (avg) | ~160s | Death to the Dorgeshuun; light source + spanner |
| **Advanced Gnome** (Jun 22, 2009) | **85** | **725.0** | ~38s | Stops failing at **89**; **250 perfect laps -> Agile Legs (-10 kg)** |
| **Advanced Barbarian** (Jun 22, 2009) | **90** | **740.7** | ~36s | Stops failing at **93**; **250 perfect laps -> Agile Top (-12 kg)** |

##### Obstacle Fail Mechanics & Weight-Reducing Gear
- **Fail Formula**: Standard `stat_random(Agility_lvl, low, high)` per obstacle; failure deals flat or `% MaxHP` damage (typically `2–12` HP) and resets player to obstacle start or pit.
- **Weight-Reducing Equipment (2009)**:
  - **Agile Top**: `-12 kg` (Req 35 Def, 35 HP; 250 perfect Adv. Barbarian laps).
  - **Agile Legs**: `-10 kg` (Req 35 Def, 35 HP; 250 perfect Adv. Gnome laps).
  - **Boots of Lightness**: `-4.5 kg` (Temple of Ikov).
  - **Spotted Cape** (`40` Hunter): `-2.2 kg` | **Spottier Cape** (`66` Hunter): `-4.5 kg`.
  - **Penance Gloves** (Barbarian Assault): `-4.5 kg` (req 40 Def).
  - *Note*: Negative effective weight (`< 0 kg`) is clamped to `0 kg` for run energy drain calculations.

---

#### 4.4.2 Thieving
##### Pickpocketing
- **Cycle**: **2 ticks (1.2s)** per attempt.
- **Success Roll**: `stat_random(Thieving_lvl, low, high)`.
- **Failure Penalty**: Stunned for **8 ticks (4.8s)** (5s; 6s for Master Farmer/higher NPCs) + takes **1–6 HP damage** (Man `1`, Knight `3`, Paladin `3`, Hero `4`, Elf `5`, Dwarf Trader `4`).
- **Modifiers**:
  - **Gloves of Silence** (54 Hunter): `+5%` pickpocket success chance (breaks after 62 failed pickpockets).
  - **Ardougne Cloak 2 / 3** (Ardougne Diary, Oct 2009): `+10%` pickpocket success in Ardougne (Cloak 3: everywhere).
  - **Rogue Outfit** (Rogues' Den): Cosmetic in 2009 (*double loot perk was added in OSRS 2016, NOT in 2009!*).
- **Notable Targets**: Man (`1`, 8 XP), Master Farmer (`38`, 43 XP, seeds — stops failing at 94 w/ diary/gloves), Guard (`40`, 46.5 XP), Knight of Ardougne (`55`, 84.3 XP — stops failing at 95), Menaphite Thug (`65`, 137.5 XP — blackjacking), Paladin (`70`, 151.75 XP), Hero (`80`, 275 XP), Elf (`85`, 353.3 XP), **Dwarf Trader (`90`, 556.5 XP, Keldagrim)**.
- **Blackjacking (Pollnivneach)**: Knock-out (2t) + 2 Pickpockets (2t each) on Bearded Pollnivnian Bandit (`45`, 65 XP), Bandit (`55`, 84.3 XP), Menaphite Thug (`65`, 137.5 XP).

##### Market Stalls & Chests
- **Stalls**: `100%` success if unobserved by Guards/Merchants. Respawn timers: Bakery (`5` Lvl, 4t), Silk (`20`, 8t), Fur (`35`, 25t), Silver (`50`, 50t), Spice (`65`, 133t), Gem (`75`, 300t).
- **Chests**: Require right-click `Search for traps` (otherwise triggers poison/damage trap). E.g., Nature Rune Chest (`28`), Blood Rune Chest (`59`), Ardougne Castle Chest (`72`), Dorgesh-Kaan Rich Chest (`78`, 650 XP).

##### Pyramid Plunder (Sophanem, 2006)
- **Structure**: **8 Rooms** requiring Thieving levels `21, 31, 41, 51, 61, 71, 81, 91`.
- **Timer**: **5 minutes (500 ticks)** per run before Guardian Mummy ejects player.
- **Objects**: Urns (check for snakes / loot), Grand Gold Chest (1 per room, spawns Scarab Swarm), Sarcophagus (Strength check, spawns Mummy).
- **Rare Drop**: **Pharaoh's Sceptre** (`1/1,000` per Grand Gold Chest or Sarcophagus; 3 teleport charges to Jalsavrah, Jaleustrophos, Jaldraocht). Top 91–99 Thieving XP method in 2009 (`~240k+` XP/hr).

##### Sorceress's Garden & Rogues' Den
- **Sorceress's Garden**: Stealth patrol AI (Elementals with deterministic line-of-sight cones; spotted = instant teleport to start). Gardens: Winter (`1`, 350 XP), Spring (`25`, 1,350 XP), Autumn (`45`, 2,350 XP), **Summer (`65`, 3,000 XP/Sq'irk juice)**.
- **Rogues' Den Maze** (`50` Thieving & `50` Agility): Trap-laden obstacle maze; wall safe at end awards Rogue Equipment piece or Rogue Kit.

---

#### 4.4.3 Slayer
##### 2009 Slayer Masters & Point Table (Smoking Kills, Jun 2008)
- **Slayer Points**: Require completion of **Smoking Kills** for full points (0 points for first 4 tasks in a streak; 50% points if Smoking Kills not done).
- **Task Streak Multipliers**: Base (`1x`), Every **10th** task (`5x`), Every **50th** task (`15x`).

| Master | Location | Req (Combat / Slayer) | Base Pts | 10th Task | 50th Task | Notes |
|---|---|---|---:|---:|---:|---|
| Turael | Burthorpe | 3 / 1 | 0 | 0 | 0 | Resets streak to 0 if used to skip |
| Mazchna | Canifis | 20 / 1 | 1 (2*) | 5 | 15 | Priest in Peril |
| Vannaka | Edgeville Dungeon | 40 / 1 | 4 | 20 | 60 | |
| Chaeldar | Zanaris | 70 / 1 | 10 | 50 | 150 | Lost City |
| Sumona | Pollnivneach | 85 / 35 | 12 | 60 | 180 | Smoking Kills |
| Duradel / Lapalok | Shilo Village | 100 / 50 | 15 | 75 | 225 | Shilo Village (Lapalok post-WGS) |
| **Kuradal** (Dec 8, 2009) | **Ancient Cavern** | **110 / 75** | **18** | **90** | **270** | Avg `28.8` pts/task; Fairy Ring `BJQ` |

##### Slayer Reward Shop (2009)
- **Cancel Current Task**: `30` points (preserves streak).
- **Block Task Permanently**: `100` points (up to **4–5 slots**: 1 slot per 50 Quest Points; max 5 slots at 250 QP).
- **Unlocks**: **Slayer Helmet (`400` pts)**, **Slayer Rings (`300` pts)**, **Broad Bolts/Arrows (`300` pts)**, **Auto-killing Gargoyles** (*added 2010 — NOT in 2009!*).
- **Purchases**: 10,000 Slayer XP (`400` pts), Slayer Dart runes (`35` pts), 250 Broad Bolts/Arrows (`35` pts).

##### Slayer Helmet & Kuradal's Dungeon (Dec 8, 2009)
- **Slayer Helmet** (55 Crafting + 400 pts): Combines **Black Mask** (`+15%` Melee Atk & Str on task — *no Ranged/Magic imbue in 2009!*), **Facemask**, **Earmuffs**, **Nosepeg**, **Spiny Helmet**.
- **Kuradal's Dungeon**: Task-only dungeon (Kuradal assignments only; Dwarf Multicannon **prohibited**). Houses Blue/Iron/Steel Dragons, Hellhounds, Greater Demons, Gargoyles, Abyssal Demons, Dark Beasts, Waterfiends. Shortcuts: 86 Agility (2 low walls), 90 Agility (wall run).
- **Ferocious Ring** (untradeable drop from all monsters inside Kuradal's Dungeon):
  - **5 Teleports** directly to Kuradal (Murky Matt at GE combines charges).
  - **`+4` flat bonus damage** on every non-zero hit inside Kuradal's Dungeon (stacks with Black Mask/Slayer Helmet; minimum non-zero hit becomes `5`).
  - Acts as a **Ring of Life** inside the dungeon (teleports to Kuradal at `<10%` HP).

##### Monster-Specific Slayer Gear Requirements

| Monster | Slayer Lvl | Mandatory Item / Mechanic |
|---|---:|---|
| Wall Beast | 35 | Spiny Helmet |
| Dust Devil | 65 | Facemask (else drains stats & hits 15) |
| Banshee | 15 | Earmuffs |
| Aberrant Spectre | 60 | Nosepeg |
| Basilisk / Cockatrice | 40 / 25 | Mirror Shield / V's Shield |
| Cave Horror | 58 | Witchwood Icon + Light Source |
| Turoth / Kurask | 55 / 70 | Leaf-Bladed Spear/Sword, Broad Arrows/Bolts, or Slayer Dart |
| Rockslug | 20 | Bag of Salt (manual use at `<=4` HP) |
| Desert Lizard | 22 | Ice Cooler (manual use at `<=4` HP) |
| Gargoyle | 75 | Rock Hammer (manual use at `<=9` HP) |

---

#### 4.4.4 Farming
##### Global Farming Growth Tick Architecture (RS2)
Farming in 2009 RS2 operates on a **dual-clock model**:
1. **Personal Growth Tick**: Fires every **500 game ticks (~5 minutes)** while logged in (or evaluated offline on login).
2. **Global Growth Stage Windows**: Fixed **5-minute UTC windows** repeating on power-of-2 intervals (`5, 10, 20, 40, 80, 160, 320, 640` minutes). A planted crop advances 1 stage ONLY when a player's growth tick falls inside that crop's active window.
   - *Known RS2 Quirks*: Logging in/out right before a growth window can reset the 5-minute personal tick and skip a window ("farming tick glitch").

##### Patch Types, Cycles & Stages

| Patch Type | Cycle Window | Stages | Total Growth Time | Examples (Lvl / Check-Health or Harvest XP) |
|---|---:|---:|---:|---|
| Weeds / Saplings | 5 min | 3 / 1 | 15m / 5m | Potted tree seed + water -> Sapling |
| Flowers | 5 min | 4 | 20 min | Marigold (2), Limpwurt (26), White Lily (N/A) |
| Allotments | 10 min | 4–7 | 40–70 min | Potato (1) -> Sweetcorn (20, 60m) -> Watermelon (47, 70m) |
| Hops | 10 min | 4–8 | 40–80 min | Barley (3) -> Krandorian (21) -> Wildblood (28) |
| Herbs | 20 min | 4 | 80 min | Guam (9) -> Ranarr (32) -> Snapdragon (62) -> Torstol (85) |
| Bushes | 20 min | 5–8 | 100–160 min | Redberry (10) -> Whiteberry (59) -> Poison Ivy (70, immune) |
| Wood Trees | 40 min | 5–12 | 200–480 min | Oak (15, 467.3), Willow (30, 1,456.5), Maple (45, 3,403.4), Yew (60, 7,069.9), Magic (75, 13,768.3) |
| Mushrooms | 40 min | 6 | 240 min | Bittercap (53, Canifis) |
| Belladonna | 80 min | 4 | 320 min | Nightshade (63, Draynor Manor) |
| Cactus | 80 min | 7 | 560 min | Cactus Spine (55, Al Kharid) |
| Fruit Trees | 160 min | 6 | 960 min (16h) | Apple (27, 1,199.5) -> Curry (42) -> Papaya (57, 6,146.4) -> Palm (68, 10,150.1) |
| Calquat Tree | 160 min | 8 | 1,280 min (21.3h) | Calquat (72, 12,096 XP, Tai Bwo Wannai) |
| Spirit Tree | 320 min | 12 | 3,840 min (64h) | Spirit Tree (83, 19,301.8 XP, max 1 planted in 2009) |
| Jade Vine | 320 min | 3 | ~16h | Back to my Roots (2007); killable boss for 2,500 Slayer + 1,500 Farm XP |

##### Disease State Machine & Compost Mechanics
- **State Transitions** (evaluated on each growth stage advance `s -> s+1` for `s >= 1`):
  - `HEALTHY` -> rolls `P_disease = base_disease_rate * compost_mult * water_mult`
    - **No Compost**: `1.0x` base rate.
    - **Compost**: `0.5x` disease rate.
    - **Supercompost**: `0.2x` disease rate (80% reduction).
    - **Watering** (Allotments/Flowers/Hops only): Reduces disease chance for the current stage only (clears on stage advance).
    - **Farmer Payment Protection**: `P_disease = 0.0` (100% immune).
    - **White Lilies** (not in 2009) / **Marigold** (protects Onions/Tomatoes/Potatoes), **Rosemary** (Cabbages), **Nasturtiums** (Watermelons), **Scarecrow** (Sweetcorn).
  - `HEALTHY -> DISEASED`: Crop halts growth. Can be cured with **Plant Cure** (or Secateurs for trees, Cure Plant Lunar spell `66` Magic).
  - `DISEASED -> DEAD`: If uncured when the next growth cycle window fires, crop dies (`DEAD` -> must be cleared with Spade).

##### Harvest Lives System (Herbs & Allotments)
- Harvestable patches initialize with **`L_lives`** harvest lives:
  - **No Compost**: `3` lives | **Compost**: `4` lives | **Supercompost**: **`5` lives**.
- On each pick, roll a **save check** using `stat_random(Farming_lvl, low, high)` (higher Farming level increases save chance):
  - **Save succeeds**: Yield 1 crop, `L_lives` unchanged.
  - **Save fails**: Yield 1 crop, `L_lives -= 1`. Patch depletes when `L_lives == 0`.
- **Magic Secateurs** (Fairy Tale Part I): Equipped in weapon slot, grants **`+10%`** multiplicative bonus to crop yield (effectively raises save roll probability across Herbs, Allotments, Hops, and Grapevines).
- **Tool Leprechaun**: Stores farming tools (Rake, Seed Dibber, Spade, Secateurs, Watering Can, Trowel, Plant Cure, up to 255 Buckets / Compost / Supercompost) and **converts harvested crops into Bank Notes** for free when used on him.

##### Complete December 2009 Active Farming Patch Inventory
*(Strict Era Exclusions: Herblore Habitat [Nov 2010], Manor Farm 4th Spirit Tree & 2-tree limit [Feb 2011 *Prisoner of Glouphrie*], Prifddinas [2014], Wilderness Herb [2016], and OSRS Kourend/Hosidius/Weiss/Farming Guild patches MUST NOT exist.)*

| Patch Category | Count (Dec 2009) | Exact World Locations, Gardeners & Quest/Diary Modifiers |
|---|---:|---|
| **Herb Patches** | **`5`** | 1. **South-East of Falador** (*Elstan*; `+10%` XP w/ Falador Shield 2+; Explorer's Ring 3 cabbage-port)<br>2. **North of Catherby** (*Dantaera*)<br>3. **North of East Ardougne / Manor Farm** (*Kragen*; Ardougne Cloak 2/3 tele)<br>4. **West of Port Phasmatys** (*Lyra*; req. *Priest in Peril*; Ectophial tele)<br>5. **Troll Stronghold Roof** (*My Arm*; req. *My Arm's Big Adventure* — **100% Disease-Free**; herb-only, no allotments/flowers) |
| **Allotment + Flower Sites** | **`4` sites** (`8` Allot + `4` Flower) + `1` quest | **Falador**, **Catherby**, **East Ardougne**, **Port Phasmatys** (each site has `2` Allotment patches, `1` central Flower patch, `1` Herb patch, `1` Compost Bin, and a Tool Leprechaun), plus **Harmony Island** (`1` standalone Allotment patch, req. *The Great Brain Robbery*). |
| **Hops Patches** | **`4`** | 1. **North of Lumbridge** (*Vasquen*)<br>2. **North of McGrubor's Wood** (*Rhonen*)<br>3. **Yanille** (*Selena*)<br>4. **Entrana** (*Francis*; no weapons/armour allowed on island) |
| **Bush Patches** | **`4`** | 1. **West of Champions' Guild** (*Dreven*)<br>2. **Rimmington** (*Taria*)<br>3. **South of East Ardougne** (*Torrell*; Ardougne Cloak 1+ Monastery tele)<br>4. **South-West Etceteria** (*Rhazien*; req. *Fremennik Trials*) |
| **Wood Tree Patches** | **`5`** | 1. **Lumbridge Castle** (*Fayeth*)<br>2. **Varrock Palace Courtyard** (*Treznor*)<br>3. **Falador Park** (*Heskel*; `+10%` XP w/ Falador Shield 2+)<br>4. **Taverley** (*Alain*)<br>5. **Tree Gnome Stronghold** (*Prissy Scilla*) |
| **Fruit Tree Patches** | **`5`** | 1. **Tree Gnome Stronghold** (*Bolongo*)<br>2. **Tree Gnome Village** (*Gileth*)<br>3. **Catherby Beach** (*Ellena*)<br>4. **Brimhaven** (*Garth*)<br>5. **Lletya** (*Liliwen*; added 22 Jan 2008, req. *Mourning's Ends Part I* started) |
| **Spirit Tree Patches** | **`3` spots** (**Max `1` active** at `83` Farm!) | **Port Sarim** (*Frizzy Skernip*), **Etceteria** (*Heskel/Rhazien*), **Brimhaven** (*Auguste*). Only **`1`** player-grown Spirit Tree may exist simultaneously in Dec 2009 (gardener payment: `5` Monkey Nuts + `1` Monkey Bar + `1` Ground Suqah Tooth). |
| **Special Patches** | **`6`** (`1` each) | • **Mushroom** (`53` Farm): West of Canifis (*Morytania*)<br>• **Cactus** (`55` Farm): Al Kharid<br>• **Belladonna** (`63` Farm): Draynor Manor (harvest wearing gloves, else poisons)<br>• **Calquat** (`72` Farm): North of Tai Bwo Wannai (*Imiago*)<br>• **Jade Vine** (`51` Farm, `59` Slay): East Ardougne Handelmort Mansion (*Back to my Roots*, Nov 2007)<br>• **White Tree** (`64` Farm): Ice Mountain (*Garden of Tranquillity* — permanent White Tree Fruit source once grown) |

---

#### 4.4.5 Managing Miscellania & Royal Trouble
Unlocked via *Throne of Miscellania* (`10` workers, `50,000 gp/day` max coffer draw, `500k` optimal cap) and upgraded via *Royal Trouble* (`15` workers, **`+50%` productivity**, **`75,000 gp/day` max coffer draw**, `750k` optimal cap).
- **Approval Rating (`25%..100%`):**
  - Decays daily at `00:00` tick: **`-1%` / day** (Throne only) or **`-2.5%` / day** (with *Royal Trouble*), floored at `25%`.
  - Raised toward `100%` by skilling on Miscellania/Etceteria (raking weeds, mining coal, chopping maples/teaks/mahogany, fishing).
- **Daily Resource Roll (`24h` Cycle):**
  - Deducts `dailyCost = min(maxDraw, floor(cofferGp * 0.10))` (`75,000 gp` at `>= 750,000 gp` coffer).
  - Effective multiplier: `M = (approvalRating / 100) * (dailyCost / 75_000)` (for Royal Trouble).
  - Players distribute `15` workers (`0..10` max per resource) across **6 resources** (100% allocation ≈ daily yields at `100%` approval + `75k` draw):
    - **Herbs:** `~61` Grimy Herbs (Guam–Dwarf Weed) + Island Seeds.
    - **Maples:** `~892` Maple Logs + **`8` Bird's Nests** (`1` nest per `100` logs).
    - **Coal:** `~546` Coal.
    - **Flax:** `~1,250` Flax.
    - **Fish:** `~571` Raw Tuna + `~134` Raw Swordfish + Caskets/Clues.
    - **Teak / Mahogany:** `~301` Teak Logs OR `~223` Mahogany Logs (split yields both) + Bird's Nests.

---

## Section 5: Items, Containers, Banking, Grand Exchange, Trade, Lending, Shops & Economy Architecture

**Canonical Era Snapshot**: December 2009 (RS2 HD, Client Revision ~550–578)  
**Tick Rate**: `600 ms` (`1` game tick = `0.6 s`; `100` ticks = `60 s`; `6,000` ticks = `1 hour`)  
**Strict Era Exclusions**: No Money Pouch (2011), no Toolbelt (2011), no GE free-price removal (Feb 2011), no Bank Placeholders (OSRS/RS3), no Aura or Pocket equipment slots, no Bonds, no Looting Bag, no Shift-Click Drop.

---

### 5.1 Item Definition & Lifecycle Model

#### 5.1.1 Canonical Item Definition Schema (`ItemDef`)

Every item in the game cache/database is keyed by an immutable unsigned 16-bit/32-bit `id`. Noted, lent, and degraded variants are distinct `ItemDef` records linked via template/reference IDs.

```typescript
interface ItemDef {
  id: number;                      // Canonical item ID (0..65535)
  name: string;                    // Display name
  examine: string;                 // Examine text
  stackable: boolean;              // True for coins, runes, arrows, notes, etc.
  noteable: boolean;               // True if bankable as a certified banknote
  notedId: number | null;          // Linked banknote ItemDef.id (null if unnoteable)
  unnotedId: number | null;        // Back-reference to base item if this is a note
  tradeable: boolean;              // Can be traded P2P, listed on GE, or appear public on drop
  members: boolean;                // P2P-only item (unusable/untradeable on F2P worlds)
  baseValue: number;               // Store base value (gp)
  // Derived Alchemy & Store Constants:
  //   storeBuyValue   = baseValue                 (1.0x)
  //   highAlchValue   = Math.floor(baseValue * 0.6)
  //   lowAlchValue    = Math.floor(baseValue * 0.4)
  weightKg: number;                // Signed float (negative for Boots of Lightness, Spottier Cape, Penance Gloves)
  equipSlot: EquipSlot | null;     // Null if non-equippable
  twoHanded: boolean;              // If true and equipSlot === WEAPON, clears/blocks SHIELD
  bonuses: ItemBonuses;            // 14 core combat bonuses + 2009 Summoning Defence
  requirements: SkillReq[];        // Array of { skill: SkillId, level: number } + optional quest flags
  destroyable: boolean;            // True = "Destroy" option with confirmation modal instead of "Drop"
  lendable: boolean;               // True if eligible for Item Lending
  lentId: number | null;           // Linked lent-clone ItemDef.id (null if not lendable)
  unlentId: number | null;         // Back-reference if this is a lent clone
  geBuyLimit4h: number;            // 4-hour Grand Exchange purchase cap (0 if untradeable)
  geLimitGroupId: string | null;   // Shared limit family (e.g., "potions:prayer", "godswords", "barrows:dharok")
  coinShareEligible: boolean;      // True for high-value boss uniques eligible for CoinShare
  metallicTorsoInterference?: boolean; // True on metallic BODY armour/Fighter Torso/Ahrim's top (blocks Ava's devices)
  degradeProfile: DegradeProfile | null;
}

interface ItemBonuses {
  // Attack Bonuses [0..4]
  attackStab: number;
  attackSlash: number;
  attackCrush: number;
  attackMagic: number;
  attackRanged: number;
  // Defence Bonuses [5..9] + [10] Summoning (RS2 2008+)
  defenceStab: number;
  defenceSlash: number;
  defenceCrush: number;
  defenceMagic: number;
  defenceRanged: number;
  defenceSummoning: number;        // Added Jan 2008; index 10 in RS2 rev 550+ bonus array
  // Other Bonuses [11..14]
  meleeStrength: number;
  rangedStrength: number;
  magicDamagePercent: number;      // +10% for Ahrim's/Ancient/Zuriel's/Corrupt Zuriel's staff, Master wand, Void mace (Sep 2009); 0 otherwise
  prayer: number;
}
```

#### 5.1.2 Item Stack Cap & Overflow Guards

- **Hard Stack Cap**: `INT32_MAX = 2,147,483,647` (`2^31 - 1`, signed 32-bit integer) per container slot.
- **Overflow Invariant**: All arithmetic adding to an existing stack MUST promote operands to `int64` / `BigInt`:
  ```typescript
  function canAddStack(current: number, delta: number): boolean {
    if (delta < 0 || !Number.isInteger(delta)) return false;
    return BigInt(current) + BigInt(delta) <= 2147483647n;
  }
  ```
- **Failure Handling**:
  - Inventory/Bank deposit exceeding `INT32_MAX`: reject transaction with `"Not enough space in your inventory/bank."` (never wrap to negative).
  - Trade/GE payout exceeding `INT32_MAX`: block trade confirmation or hold overflow coins in Collection Box until space is cleared.
  - Non-stackable items in Bank: collapse into a single bank stack slot with `amount <= INT32_MAX`.

#### 5.1.3 Degradation & Charge Systems

```typescript
interface ItemInstance {
  itemId: number;
  amount: number;                  // 1 for non-stackables in inventory/equipment
  charges?: number;                // Per-item charge/tick counter (stored via itemId variant or per-player varp)
}
```

| System | Trigger | Total Capacity / Duration | Stages & Item ID Transitions | Tradeability | Repair / Recharge Mechanics |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Barrows Equipment** | Active combat ticks (dealing or taking damage) | `15 hours` (`90,000` ticks; `1,000` internal degradation steps of `90` ticks each) | `Fresh` -> `100` (on 1st hit) -> `75` -> `50` -> `25` -> `0` (broken, unequipable). No stat loss until `0`. | `Fresh` and `0` (broken) ONLY. `100/75/50/25` are untradeable. | NPCs (**Bob**, **Tindel Marchant**, **Dunstan**, **Squire**): Helm `60,000`, Legs `80,000`, Body `90,000`, Weapon `100,000` gp (Full set `330,000` gp), scaled linearly by `(1000 - remainingSteps) / 1000`. **POH Armour Stand**: `floor(npcCost * (1 - smithingLevel / 200))` (`0.5%` discount per Smithing level, stat boosts apply; Lv 99 = `49.5%` off). |
| **Crystal Bow & Shield** | Bow: shots fired; Shield: hits received | `2,500` hits (`250` hits per stage) | `New` -> `10/10` -> `9/10` ... -> `1/10` -> `Crystal seed`. **2009 Rule**: Ranged/Defence stats decay linearly per `1/10` stage! | `Crystal seed` is tradeable; charged bow/shield is untradeable. | **Ilfeen** (Isafdar) recharges seed. Per-player recharge counter `n` (`0..4`, shared across bow & shield): Bow = `max(180_000, 900_000 - 180_000 * n)`; Shield = `max(150_000, 750_000 - 150_000 * n)`. (`900k -> 720k -> 540k -> 360k -> 180k` for Bow). |
| **Normal PvP Gear** (Vesta, Statius, Zuriel, Morrigan) | Active combat ticks | `60 minutes` (`6,000` ticks) | `New` -> `(deg)` on first combat hit or `30 s` worn -> **Dust** (deleted). | `New` is tradeable; `(deg)` is untradeable. | **Unrepairable** (degrades to dust). |
| **Corrupt PvP Gear** (P2P Lv 20/40 Ancient Warriors) | **Equipped time** (ticks down even out of combat!) | `15 minutes` (`1,500` ticks) | `New` -> `(deg)` after `30 s` worn or 1st combat tick -> **Dust** (deleted). | `New` is tradeable; `(deg)` is untradeable. | **Unrepairable** (degrades to dust). |
| **Corrupt Dragon Gear** (F2P Lv 60) | **Equipped time** (ticks down even out of combat!) | `30 minutes` (`3,000` ticks) | `New` -> `(deg)` after `30 s` worn or 1st combat tick -> **Dust** (deleted). | `New` is tradeable; `(deg)` is untradeable. | **Unrepairable** (degrades to dust). |
| **Jewelry (Crumbling)** | Teleport / proc consumption | `Ring of duelling (8)`, `Games necklace (8)`, `Ring of recoil (40 dmg)`, `Ring of forging (140 iron)`, `Binding necklace (16)` | Decrements item ID `(N) -> (N-1)` -> **Crumbles to dust** on `0`. Note: Recoil/Forging store remaining charges on player varp! | Tradeable at max charge `(8)` (or any charge for Duelling/Games; Recoil/Forging tradeable as single ID). | Non-rechargeable. |
| **Jewelry (Rechargeable)** | Teleport consumption | `Amulet of glory (4)`, `Combat bracelet (4)`, `Skills necklace (4)` | `(4) -> (3) -> (2) -> (1) -> Uncharged` (kept as shell). | All charge states tradeable (GE lists `(4)` and `Uncharged`). | Heroes' Guild Fountain (Glory), Legends' Guild Totem (Combat Bracelet / Skills Necklace), or Lunar `Recharge Dragonstone` spell. |
| **Dragonfire Shield (DFS)** | Absorbing dragonfire breath (`+1` charge); Special attack (`-1` charge) | `0–50` charges | `Uncharged (11284)` <-> `Charged (11283)`. Each charge adds `+1` to Stab/Slash/Crush/Ranged Defence (`+50` max). Special attack has `200`-tick (`2 min`) cooldown. | `11284` (0 charges) is tradeable; `11283` (`>=1` charge) is untradeable until emptied. | Absorb dragonfire from dragons or use bottled dragonfire (uncommon); "Empty" option resets to `11284`. |
| **Abyssal Pouches** | Filling with Rune/Pure Essence (per-essence degradation) | **Small** (`3` ess): never degrades.<br>**Medium** (`6` ess): `270` ess (`45` fills).<br>**Large** (`9` ess): `261` ess (`29` fills).<br>**Giant** (`12` ess): `120` ess (`10` full fills; degrades on `11th` fill). | Degraded pouches lose capacity (`Medium -> 3`, `Large -> 7 -> 5`, `Giant -> 9 -> 6 -> 3`) and switch to darkened Item ID. | Untradeable. | Free repair via **Dark Mage** in the Abyss or Lunar `NPC Contact` spell (repairs all pouches in inventory and bank simultaneously). |

#### 5.1.4 Ground Item Lifecycle & Floor Stacking

```typescript
enum GroundItemVisibility {
  PRIVATE = "PRIVATE",   // Visible only to ownerId
  PUBLIC  = "PUBLIC",    // Visible to all players on same plane/region
  GLOBAL_SPAWN = "GLOBAL_SPAWN" // Map-placed static respawn item
}

interface GroundItem {
  uid: bigint;
  itemId: number;
  amount: number;
  x: number;
  y: number;
  plane: number;
  ownerId: number | null;
  visibility: GroundItemVisibility;
  ticksUntilTransition: number;
  source: "PLAYER_DROP" | "NPC_LOOT" | "PVP_LOOT" | "TABLE_DROP" | "MAP_SPAWN";
}
```

**State Machine & Timers**:
1. **Standard Tradeable Player Drop / NPC Loot**:
   - Spawns `PRIVATE` (`ownerId = dropper/killer`) for **`100` ticks (`60 s`)**.
   - At tick `100`, transitions to `PUBLIC` for **`100` ticks (`60 s`)** (total lifetime `200` ticks / `120 s`).
   - **2009 Drop-Trade Guard** (active when `ENABLE_2009_TRADE_LIMIT = true`): If `source === "PLAYER_DROP"` and `geMidPrice * amount > 3_000` gp (or exceeds dropper's remaining trade margin), the item **skips the `PUBLIC` transition** and stays `PRIVATE` until despawn at tick `200`.
2. **Table Placement** (using item on a table object):
   - `PRIVATE` for `100` ticks (`60 s`) -> `PUBLIC` for `900` ticks (`9 min`) -> Despawn (`1,000` ticks total).
3. **Untradeable Drops**:
   - If `def.destroyable === true`: No ground item created; opens Destroy confirmation modal -> permanently deleted.
   - If `def.destroyable === false && def.tradeable === false`: Spawns `PRIVATE` for **`300` ticks (`180 s`)**, never transitions to `PUBLIC`, then despawns.
4. **Death & Gravestone Exception (2009 Canon)**:
   - Safe deaths keep all items. Standard PvM deaths in 2009 retain `3` most valuable items (`+1` with Protect Item prayer, `0` if skulled) and place dropped items under a **Gravestone** (base duration `3 min` to `6 min` depending on gravestone tier; extendable up to `60 min` via Bless by another player with `70+` Prayer). Only after gravestone collapse do items transition to `PUBLIC` (for `60 s`) or despawn.
   - PvP Worlds / Bounty Hunter deaths: Do not spawn gravestones; 2009 PvP Worlds generate system-rolled **PvP Drop Potential (EP)** loot piles (`PRIVATE` to killer for `100` ticks -> `PUBLIC` `100` ticks).
5. **Telekinetic Grab (Lv 33 Magic, 1 Law + 1 Air)**:
   - Valid only if target `GroundItem` is visible to caster (`visibility === PUBLIC || ownerId === casterId`) and line-of-sight is clear (can cross fences/water/tables).
   - Atomically removes `GroundItem` on spell impact tick (if still present; race-safe).
6. **Region-Floor Stacking Rules**:
   - On `(x, y, plane)`, if a newly dropped **stackable** item matches an existing `GroundItem` with identical `(itemId, ownerId, visibility)` and `existing.amount + newAmount <= INT32_MAX`, merge into existing record and reset `ticksUntilTransition`.
   - Non-stackable items remain separate records on the tile. Client renders top `N` items sorted descending by `geMidPrice` (fallback `baseValue`). Per-tile soft cap (`MAX_TILE_GROUND_ITEMS = 128`) evicts lowest-value public item if exceeded.

---

### 5.2 Container Systems

#### 5.2.1 Inventory (`28` Slots)

- **Layout**: `4` columns × `7` rows (`slot 0..27`).
- **Operations**:
  - `SWAP(slotA, slotB)`: Swaps contents of two slots (no auto-compaction).
  - `USE(slotA, slotB)` / `USE_ON_OBJECT` / `USE_ON_NPC`.
  - `DROP(slot)`: Right-click context menu **ONLY** (or primary click if item has no Use/Eat/Wield). **Shift-Click Drop MUST NOT exist** (added to OSRS in 2017; non-existent in 2009).
- **Invariants**: Non-stackable items always have `amount === 1`. Adding an item to a full inventory (`28/28` occupied and no matching stackable slot) fails atomically.

#### 5.2.2 Equipment (`11` Slots)

**Strict 2009 Slot Topology** (NO Aura slot, NO Pocket slot):

| Logical Index | RS2 Protocol Slot | Enum Name | Notes |
| :---: | :---: | :--- | :--- |
| `0` | `0` | `HEAD` | Helms, hats, hoods, coifs, Slayer helm |
| `1` | `1` | `CAPE` | Capes, Ava's devices, Skillcapes |
| `2` | `2` | `NECK` | Amulets, necklaces, stoles |
| `3` | `3` | `WEAPON` | 1H & 2H weapons, bows, staves |
| `4` | `4` | `BODY` | Platebodies, tops, robes, chainbodies |
| `5` | `5` | `SHIELD` | Shields, books, defenders, Toktz-ket-xil |
| `6` | `7` | `LEGS` | Platelegs, plateskirts, chaps, robe bottoms |
| `7` | `9` | `HANDS` | Gloves, gauntlets, vambraces, bracelets |
| `8` | `10` | `FEET` | Boots, climbing boots |
| `9` | `12` | `RING` | Rings |
| `10` | `13` | `AMMO` | Arrows, bolts, blessings (none in 2009), bolt racks |

**2H Weapon & Shield Mutual Exclusion & Full-Inventory Edge Cases**:
1. **Equipping 2H Weapon while holding 1H Weapon + Shield**:
   - Requires `>= 1` free inventory slot (the 2H weapon vacates its own slot for the 1H weapon, so the Shield needs 1 additional free slot).
   - If `freeSlots === 0`: abort with `"You don't have enough free inventory space to do that."`
   - Otherwise: atomically place `2H` into `WEAPON`, move old `WEAPON` to the 2H's former inventory slot, move old `SHIELD` to first free inventory slot, clear `SHIELD`.
2. **Equipping Shield while holding 2H Weapon**:
   - Atomically move `SHIELD` from inventory slot `i` to `SHIELD`, move old `2H` from `WEAPON` to inventory slot `i`, clear `WEAPON`. Always succeeds even with `0` free slots.
3. **Equipping Stackable Ammo / Thrown Weapons (`AMMO` or `WEAPON`)**:
   - If equipped item has identical `itemId`, merge stacks up to `INT32_MAX`; leave remainder in inventory slot `i`.
   - If different `itemId`, swap entire stacks (valid even with `0` free slots).

#### 5.2.3 Bank (December 2009 Specification)

```typescript
interface BankState {
  f2pCapacity: number;             // Canonical Dec 2009: 68 (configurable via BANK_F2P_SLOTS)
  p2pExtraCapacity: number;        // Canonical Dec 2009: 400 (Total P2P = 468; configurable up to 508)
  tabs: BankTab[];                 // Index 0 = Main Tab (∞), Index 1..8 = Custom Tabs (max 9 tabs total)
  insertMode: boolean;             // false = SWAP, true = INSERT
  withdrawAsNote: boolean;         // false = ITEM, true = NOTE
  lastWithdrawX: number;           // Remembered X value (July 2008 update)
  pin: BankPinState;
}

interface BankTab {
  tabIndex: number;                // 0..8
  items: ItemInstance[];           // Ordered list; NO empty gaps, NO placeholders!
  // Tab header icon is always items[0].itemId (tab 0 shows ∞ symbol)
}
```

**Canonical 2009 Bank Mechanics**:
- **Capacity Enforcement**:
  - Active Member: `totalUsedSlots <= f2pCapacity + p2pExtraCapacity` (`468`).
  - Lapsed Member on F2P world: Members' items occupy `p2pExtraCapacity` first; F2P items occupy `f2pCapacity`. Cannot deposit new unique F2P item IDs if F2P slots are full (`>= 68`), though stacking onto existing items is permitted.
- **Bank Tabs (14 July 2008)**:
  - Maximum `9` tabs (`Tab 0` Main + `Tabs 1..8` custom).
  - Creating a tab: Drag any banked item onto the `+` tab header (creates lowest unused tab `1..8`).
  - **No Placeholders (Strict 2009 Rule)**: Withdrawing the entire stack of an item immediately removes its slot and **shifts all subsequent items in that tab one index left**. If the last item of a custom tab `k` is withdrawn, tab `k` is deleted and tabs `k+1..8` shift left by `1`.
  - Collapsing a tab: Right-click tab header -> `"Collapse tab"` appends all its items to the end of `Tab 0` and shifts subsequent tabs left.
- **Withdraw & Deposit Options**:
  - Withdraw: `1`, `5`, `10`, `Withdraw-<lastX>` (persisted per session/account), `Withdraw-X`, `All`, `All-but-1` (added 29 July 2008 as the manual workaround for preserving item positions without placeholders).
  - Withdraw-as-Note: If `withdrawAsNote === true` and `def.noteable === true`, withdraws `def.notedId`; otherwise withdraws unnoted item with chat message `"This item cannot be withdrawn as a note."`
  - **Deposit-All Buttons (3 March 2009)**:
    1. `Deposit Inventory` — deposits all `28` inventory slots (stops cleanly if bank full).
    2. `Deposit Worn Equipment` — deposits all `11` equipped items.
    3. `Deposit Beast of Burden` — deposits all items stored in active Summoning BoB familiar.
- **Search Filter**: Substring case-insensitive match on `ItemDef.name` across all `9` tabs, displaying flat filtered view.
- **Equipment Stats Overlay**: Button inside Bank header opens Equipment Bonuses view without closing the bank (allows equipping/unequipping directly from bank screen).
- **Bank PIN**:
  - `4`-digit numeric PIN (`0000..9999`).
  - **Randomized Keypad**: Digits `0..9` shuffle to random button coordinates after every single digit click; hovering a button hides its label to defeat screen-capture keyloggers.
  - **Recovery / Cancellation Delay**: Configurable `3 days` (default) or `7 days` real-time countdown before a pending PIN deletion or reset takes effect.
  - **Session Scope**: Once unlocked, remains unlocked for the active login session (re-prompts on next login after grace timeout). Also guards Grand Exchange, Trade (optional), and POH Costume Room/Money Vaults.

---

### 5.3 Grand Exchange (2009 Engine Spec)

#### 5.3.1 Slot Allocation & Offer State Machine

- **Slots**: `2` slots for F2P (`0..1`), `6` slots for P2P (`0..5`). (Lapsed members with items in slots `2..5` may still abort/collect from them, but cannot create new offers in slots `2..5`).

```typescript
enum GeOfferState {
  EMPTY      = "EMPTY",
  SUBMITTING = "SUBMITTING",       // Transient atomic lock during validation & escrow
  ACTIVE     = "ACTIVE",           // Resting on order book; 0 filled
  PARTIAL    = "PARTIAL",          // Resting on order book; 0 < filled < quantity
  PAUSED_LIM = "PAUSED_LIM",       // Buy offer temporarily paused due to 4h buy limit
  OUT_OF_RNG = "OUT_OF_RNG",       // Existing offer drifted outside daily +/-5% guide band
  COMPLETED  = "COMPLETED",        // filled === quantity; awaiting collection
  ABORTED    = "ABORTED"           // Cancelled by player; remainder/proceeds awaiting collection
}

interface GeOffer {
  offerId: bigint;
  playerId: number;
  slot: number;                    // 0..5
  side: "BUY" | "SELL";
  itemId: number;                  // Always canonical unnoted ItemDef.id
  quantity: number;                // 1..INT32_MAX
  limitPrice: number;              // Per-unit gp; validated within +/-5% guide band
  filledQty: number;
  totalGoldSpentOrEarned: bigint;  // Actual matched value
  escrowGold: bigint;              // For BUY: (quantity - filledQty) * limitPrice
  escrowItems: number;             // For SELL: (quantity - filledQty)
  collectSlot0: ItemInstance | null; // Bought items (BUY) or earned coins (SELL) or returned unsold items
  collectSlot1: ItemInstance | null; // Price surplus refund coins (BUY)
  state: GeOfferState;
  createdAtTick: bigint;
  prioritySeq: bigint;             // Monotonic global sequence number for price-time FIFO
}
```

#### 5.3.2 Canonical 2009 +/-5% Guide Price Band

In December 2009 (prior to the 1 February 2011 Free Trade / GE price restriction removal), **every offer MUST lie within `+/-5%` of the item's current Guide Price**:

```typescript
function getAllowedPriceBand(guidePrice: number, shopFloor: number): { min: number; max: number } {
  const rawMin = Math.floor(guidePrice * 0.95);
  const rawMax = Math.ceil(guidePrice * 1.05);
  // 2009 invariant: GE minimum never drops below 1 gp (or predefined shop floor if configured)
  const min = Math.max(1, shopFloor, rawMin);
  const max = Math.max(min, rawMax);
  return { min, max };
}
```

- **Submission Validation**: Reject if `limitPrice < min || limitPrice > max` or `BigInt(quantity) * BigInt(limitPrice) > 2147483647n`.
- **Daily Drift Handling (6 May 2009 Patch)**: When the daily guide price updates, resting offers whose `limitPrice` falls outside the new `[min, max]` band transition to `OUT_OF_RNG`, display an out-of-range warning icon in the GE UI, and are excluded from matching until the player aborts and re-lists them.

#### 5.3.3 Order Matching Engine (Price-Time Priority & Surplus Refund)

Order book per `itemId` maintains:
- **Bids (Buy Orders)**: Max-heap sorted by `(limitPrice DESC, prioritySeq ASC)`.
- **Asks (Sell Orders)**: Min-heap sorted by `(limitPrice ASC, prioritySeq ASC)`.

**Matching Algorithm (on incoming offer `T`)**:
```typescript
function matchIncomingOffer(T: GeOffer, book: OrderBook): void {
  const oppositeBook = T.side === "BUY" ? book.asks : book.bids;

  while (T.filledQty < T.quantity && oppositeBook.length > 0) {
    const M = oppositeBook.peek(); // Best resting maker offer
    if (M.state === GeOfferState.OUT_OF_RNG || M.state === GeOfferState.PAUSED_LIM) {
      oppositeBook.skip(M);
      continue;
    }

    // Crossing condition
    const crosses = T.side === "BUY"
      ? T.limitPrice >= M.limitPrice
      : T.limitPrice <= M.limitPrice;
    if (!crosses) break;

    // Self-trade prevention (optional; in RS2 players could self-buy if not blocked,
    // but checking buy-limit prevents infinite volume wash-trading)
    const buyOffer  = T.side === "BUY" ? T : M;
    const sellOffer = T.side === "SELL" ? T : M;

    // Enforce 4-hour rolling buy limit on buyer
    const buyerRemainingLimit = getRemainingBuyLimit4h(buyOffer.playerId, T.itemId);
    if (buyerRemainingLimit <= 0) {
      buyOffer.state = GeOfferState.PAUSED_LIM;
      if (T.side === "BUY") break;
      oppositeBook.skip(M);
      continue;
    }

    const matchQty = Math.min(
      T.quantity - T.filledQty,
      M.quantity - M.filledQty,
      buyerRemainingLimit
    );

    // CRITICAL RS2 RULE: Execution price is ALWAYS the resting maker's price (M.limitPrice):
    // - Incoming BUY crossing resting SELL at lower ask pays M.limitPrice and receives
    //   (T.limitPrice - M.limitPrice) * matchQty as instant surplus coin refund.
    // - Incoming SELL crossing resting BUY at higher bid receives M.limitPrice.
    const execPrice = M.limitPrice;
    const tradeGold = BigInt(matchQty) * BigInt(execPrice);

    // Atomic settlement
    buyOffer.filledQty += matchQty;
    sellOffer.filledQty += matchQty;
    recordBuyLimitUsage(buyOffer.playerId, T.itemId, matchQty);

    // Credit buyer: items + surplus refund
    const buyerEscrowUsed = BigInt(matchQty) * BigInt(buyOffer.limitPrice);
    const buyerRefund = buyerEscrowUsed - tradeGold;
    buyOffer.escrowGold -= buyerEscrowUsed;
    addToCollectionSlot(buyOffer, 0, T.itemId, matchQty);
    if (buyerRefund > 0n) addToCollectionSlot(buyOffer, 1, COINS_ID, Number(buyerRefund));

    // Credit seller: gold
    sellOffer.escrowItems -= matchQty;
    addToCollectionSlot(sellOffer, 0, COINS_ID, Number(tradeGold));

    // Record trade for daily guide price calculation & player history
    recordTradeLedger(T.itemId, matchQty, execPrice, buyOffer.playerId, sellOffer.playerId);

    updateOfferState(M);
    if (M.filledQty === M.quantity) oppositeBook.pop();
    updateOfferState(T);
  }

  if (T.filledQty < T.quantity && T.state !== GeOfferState.PAUSED_LIM) {
    (T.side === "BUY" ? book.bids : book.asks).push(T);
  }
}
```

#### 5.3.4 4-Hour Rolling Buy Limits

- **Window**: `4 hours` (`14,400 s` / `24,000` ticks) starting from the **first** matched purchase of an item (or shared `geLimitGroupId`).
- **No Sell Limits**: Players may sell unlimited quantities.
- **No Resell Reset (2009 Rule)**: Selling an item back does NOT restore buy limit capacity.
- **Unfreeze Behavior**: When a `PAUSED_LIM` buy offer's 4-hour window expires, it re-enters matching with a **new `prioritySeq`** (behaving as a fresh taker offer, thus benefiting from resting asks below its `limitPrice`).
- **Canonical 2009 Category Buy Limits**:

| Category | 4-Hour Buy Limit | Shared Limit Group Examples |
| :--- | :---: | :--- |
| God Wars Armour (Bandos, Armadyl), Spirit Shields, Partyhats/Rares | `1`–`2` | GWD pieces (`1`–`2`), Treasure Trail sets (`2`) |
| Godswords, Dragon Armour, Whip, Barrows Pieces, PvP Armour | `10` | All Godsword hilts/blades/shards (`10`); Barrows repaired/broken/sets per brother (`10`) |
| Metal Armour (Bronze–Rune), Dragonhide, Bows, Jewels | `100` | Rune armour pieces (`100`), Black d'hide set pieces (`100`) |
| Potions, Cooked Food, Herbs, Seeds | `1,000` | All doses `(1)..(4)` of same potion share `1,000` |
| Ores, Bars, Logs, Raw Fish, Bones, Planks, Gems | `5,000`–`10,000` | Most skilling raw materials (`10,000`; high-tier `5,000`) |
| Runes, Arrows, Bolts, Pure Essence, Feathers | `25,000` | Elemental/combat runes (`25,000`), Pure Essence (`25,000`) |

#### 5.3.5 Daily Guide Price Update Algorithm

Executed once per `24-hour` cycle (randomized window in RS2 to deter sniping):
```typescript
function updateDailyGuidePrice(item: GeMarketStats): number {
  if (item.dailyVolume < item.minVolumeThreshold) {
    // Low-volume items accumulate trades across days until threshold is met
    return item.guidePrice;
  }
  const vwap = Number(item.dailyGoldVolume / BigInt(item.dailyVolume));
  // Cap movement to +/-5% per update cycle to resist manipulation
  const lowerCap = Math.floor(item.guidePrice * 0.95);
  const upperCap = Math.ceil(item.guidePrice * 1.05);
  const nextGuide = Math.max(1, Math.min(upperCap, Math.max(lowerCap, Math.round(vwap))));
  item.guidePrice = nextGuide;
  item.dailyVolume = 0;
  item.dailyGoldVolume = 0n;
  flagOutOfRangeOffers(item.itemId, nextGuide);
  return nextGuide;
}
```

#### 5.3.6 Item Sets, History & Price Checker

- **Item Sets**: GE Clerks offer an `"Exchange Sets"` interface that atomically packs specific full armour sets (e.g., `Rune armour set (lg)` = full helm + platebody + platelegs + kiteshield; Barrows sets; Dragonhide sets) into a single tradeable `Set` item ID, and unpacks a `Set` item back into its component pieces (requires `N - 1` free inventory slots).
- **Trade History**: Displays the player's **last `5` completed/aborted GE transactions** (side, item, quantity, total gp).
- **Price Checker (25 February 2009)**: Accessible from the Equipment tab (`Price Checker` button). Provides a `28`-slot non-destructive staging interface showing each staged item's `geMidPrice`, line subtotal (`qty * geMidPrice`), and total portfolio valuation. Closing the interface atomically returns all staged items to inventory.

---

### 5.4 Player-to-Player Trade, Lending & 2009 Trade Limit

#### 5.4.1 Two-Screen Trade State Machine

```
IDLE -> REQUESTED -> SCREEN_1_OFFER <-> (item modified: reset both accepts + 5-tick lock)
                  -> BOTH_ACCEPTED_1 -> SCREEN_2_CONFIRM -> BOTH_ACCEPTED_2 -> ATOMIC_COMMIT -> IDLE
```

- **Screen 1 (Offer Screen)**:
  - Each player has a `28`-slot offer container + `1` dedicated **Loan Slot**.
  - Displays both players' GE-valued offer totals, net wealth transfer delta, and remaining 15-minute trade limit (when `ENABLE_2009_TRADE_LIMIT = true`).
  - **Scam Protections**:
    - Removing or reducing any offered item triggers a **flashing red `!` exclamation mark** over the modified slot, resets both `accepted` flags to `false`, and imposes a **`5`-tick (`3.0 s`) accept lockout** on both players.
    - Displays target player's current free inventory slots (`"X has Y free inventory slots"`).
- **Screen 2 (Confirmation Screen)**:
  - Read-only itemized text summary of all items given, received, and lent (with loan duration).
  - Both players must click `Accept`.
- **Pre-Commit Validation**:
  - Verify neither player has disconnected, moved, or entered combat.
  - Verify both players have sufficient free inventory slots for incoming items (accounting for stackable merges and vacated offered slots) and no stack overflows `INT32_MAX`.
  - Verify 2009 Trade Limit (if enabled).

#### 5.4.2 2009 Free Trade Limit (Canonical Formula & Config Toggle)

Controlled by server config flag:
```typescript
const ENABLE_2009_TRADE_LIMIT: boolean = true; // Set false for unrestricted free-trade mode
```

When `ENABLE_2009_TRADE_LIMIT === true` (Canonical 30 September 2008 – December 2009 ruleset):
- **Max Unbalanced Wealth Transfer per `15-minute` (`1,500`-tick) Rolling Window**:
  ```typescript
  function getTradeLimit15Min(questPoints: number, isMember: boolean): number {
    const qpClamped = Math.max(0, Math.min(260, questPoints - 10));
    const rawLimit = Math.floor(5000 + (qpClamped * 55000) / 260);
    return isMember ? Math.min(60000, rawLimit) : Math.min(10000, rawLimit);
  }
  ```
  - Verification points (matches official Jagex 30 Sept 2008 table):
    - `0–10 QP`: `5,000 gp`
    - `34 QP` (F2P cap): `10,000 gp`
    - `75 QP`: `18,750 gp`
    - `100 QP`: `24,038 gp`
    - `150 QP`: `34,615 gp`
    - `200 QP`: `45,192 gp`
    - `270+ QP` (P2P cap): `60,000 gp`
- **Valuation & Rolling Window**:
  - Every traded item is valued at its **Grand Exchange guide (mid) price** (`Coins = 1 gp`).
  - Net transfer for player `A` = `value(receivedFromB) - value(givenToB)`.
  - Each player maintains a rolling 15-minute ledger of `(timestamp, netDelta)`. Trade is allowed iff **both** players' cumulative `|netDelta|` over the trailing 15 minutes stays `<= getTradeLimit15Min(qp, isMember)`.
  - Also enforced on **Duel Arena stakes**, **Rat Pits**, and **Item Lending fees**.

#### 5.4.3 Item Lending System (July 2008 – 2009)

```typescript
interface ActiveLoan {
  loanId: bigint;
  lenderId: number;
  borrowerId: number;
  baseItemId: number;              // Original item held in escrow
  lentItemId: number;              // Cloned lent ItemDef.id held by borrower
  durationHours: number;           // 0 = UNTIL_LOGOUT; 1..24 = timed hours (2009 max: 24h)
  expiresAtEpochMs: number | null; // Null if durationHours === 0
}
```

- **Capacity**: Max `1` item lent out AND `1` item borrowed simultaneously per player.
- **Initiation**: Right-click lendable item in inventory while in Trade Screen 1 -> `"Lend"`. Moves item to the dedicated Loan Slot; lender sets duration (`Until logout` or `1–24 hours` — 72h was post-2009).
- **Trade Limit Interaction**: Lending/borrowing for `0` payment consumes **`0` gp** of trade limit. Any gp/items offered in exchange for the loan count normally against the Trade Limit.
- **Lent Item (`lentId`) Restrictions**:
  - Identical combat stats and level/quest requirements as `baseItemId`.
  - **Cannot** be traded, dropped (option is `"Discard"`, which returns it to lender), High/Low Alched, stored in a Beast of Burden, degraded, or risked in PvP/PvM death (always kept or returned to lender on death).
  - Can be banked by borrower (if timed loan).
- **Return & Collection Triggers**:
  - **Timed Loan (`1..24h`)**: Auto-revoked from borrower's inventory/equipment/bank on expiry; original `baseItemId` is deposited into lender's **Collection Box** (`Returned Item Box`). Lender cannot demand early.
  - **`Until logout` (`0`)**: Auto-revoked immediately if **either** lender or borrower logs out, if borrower uses lent item on lender / clicks `"Discard"`, or if lender clicks `"Demand"` in Collection Box. Returned to lender's Collection Box.

#### 5.4.4 Assist System (2007 – 2009)

- **Eligible Skills (Exact 9)**: `Runecrafting`, `Crafting`, `Fletching`, `Construction`, `Farming`, `Magic` (non-combat spells only: alchemy, enchanting, teleport-other, Lunar utility), `Smithing`, `Cooking`, `Herblore`.
- **Ineligible**: All combat skills (Attack, Strength, Defence, Ranged, Prayer, Hitpoints), gathering/other skills (Mining, Woodcutting, Fishing, Firemaking, Agility, Thieving, Slayer, Hunter, Summoning), Quests, and Minigames.
- **Mechanics**:
  - Right-click player -> `"Req Assist"` (respects target's Assist chat filter: `On / Friends / Off`).
  - Assister toggles which of the 9 skills to share; temporary stat boosts (e.g., Spicy Stew, Mature Dwarven Stout) transfer to the assisted player.
  - **XP Routing & Cap**: If the assisted player lacks the required level for an action, `100%` of the XP is credited to the **assister**, up to a combined cap of **`30,000 XP` per `24-hour` rolling window** (2009 canon: rolling 24h from first assisted XP gain). Once capped, assisting may continue for `0 XP`. If the assisted player already meets the level requirement, they earn the XP themselves.
  - **Session Termination**: Breaks immediately if distance exceeds `20` tiles, either player logs out/hops worlds, enters an instance, or cancels via the Assist interface.

---

### 5.5 LootShare, CoinShare, NPC Shops & Collection Box

#### 5.5.1 LootShare & LootShare Potential (LSP)

- **Activation**: Available on designated LootShare worlds within a **Clan Chat** (2009 terminology; renamed Friends Chat later) where Clan Owner enabled LootShare and player meets minimum rank. Toggling LootShare ON incurs a **`200`-tick (`2-minute`) activation delay** before the player becomes eligible for drops.
- **Eligibility**: On NPC death in a multiway combat zone, all Clan Chat members with active LootShare who are within **`16` tiles** of the defeated NPC and participated in combat (or dealt damage / tanked) form the eligible pool `E` (`|E| >= 1`).
- **LSP Score & Drop Allocation**:
  - Each player has a hidden signed float `lsp` (initialized to `0`, persists across clan chats and logins).
  - **Daily Decay**: Once per 24h, `lsp = lsp * 0.90` (`10%` decay toward `0`).
  - For each rolled drop item with value `V = geMidPrice(item) * qty`:
    1. Winner `w ∈ E` is selected via weighted probability strongly favoring higher `lsp` (highest `lsp` has dominant weight, with small stochastic variance).
    2. Winner loses LSP: `w.lsp -= V`.
    3. Every non-winning eligible member `u ∈ E \ {w}` gains LSP: `u.lsp += V / (|E| - 1)` (if `|E| > 1`).
    4. Drop spawns `PRIVATE` (`100` ticks) to winner `w`; Clan Chat broadcasts `"<w> received: <qty> x <itemName>"`.

#### 5.5.2 CoinShare (Canonical 2008–2009 Engine Behavior)

Active when Clan Chat Owner enables **both** LootShare and CoinShare and an eligible NPC drops an item with `def.coinShareEligible === true` (e.g., Godsword hilts, Armadyl/Bandos armour, Dragon chainbody, Draconic visage, Spirit shields):
1. **No physical item drops on the floor**.
2. **System GE Listing**: The engine immediately injects a system-owned `SELL` offer for `1 x itemId` onto the Grand Exchange at **`guidePrice` (GE mid-price)**.
3. **Immediate Coin Payout (2009 Canon)**: The engine computes the total payout from the item's **GE lowest price boundary** (`totalPayout = Math.floor(guidePrice * 0.95)`) and spawns `Math.floor(totalPayout / |E|)` coins on the floor as a `PRIVATE` ground item for **each** eligible member `u ∈ E`.
4. **LSP Neutrality**: CoinShare splits do **not** alter any player's `lsp`.
*(Implementation Note: Because 2009 CoinShare paid out coins immediately even if the system GE offer took time to clear, it acted as a temporary/net GP faucet during price crashes — this is historically accurate to December 2009.)*

#### 5.5.3 NPC Shops (2 September 2009 Personalised Split-Stock System)

Following the **2 September 2009 Personalised Shops** update, shop inventories are **isolated per player** (no cross-player stock competition or shop-transfer RWT).

```typescript
interface ShopDef {
  shopId: number;
  name: string;
  isGeneralStore: boolean;         // True = buys any tradeable item; False = buys only stocked items
  currencyItemId: number;          // Default 995 (Coins); exceptions: Tokkul, Trading Sticks, Slayer Points
  mainStock: ShopStockTemplate[];  // Restocking finite per-player inventory
  buyMultiplier: number;           // Default 1.0 (or 1.3 for some specialty shops)
  sellMultiplier: number;          // General store: 0.40 (Low Alch); Specialty: 0.55–0.60 (High Alch)
  priceDeltaPerStock: number;      // % price decay per unit overstocked (floor: 10% of baseValue)
  dailyResetOnly: boolean;         // True for daily-reset shops (e.g., Zaff's Battlestaves)
}

interface PlayerShopState {
  playerId: number;
  shopId: number;
  mainStockCurrent: Map<number, number>;   // Restocks +1 per restockIntervalTicks up to maxStock
  playerStock: Map<number, number>;        // Items sold by this player (decays -1 per decayIntervalTicks)
}
```

- **Two-Tab UI**:
  - **Main Stock Tab**: Per-player finite stock defined by `ShopDef.mainStock`. Buying reduces only that player's `mainStockCurrent`; slowly regenerates toward `maxStock` (or resets at 00:00 UTC for daily-capped items). Priced at predefined `Math.floor(baseValue * buyMultiplier)`.
  - **Player Stock Tab**: Holds items sold by the player to the shop.
    - **Selling to Shop**: `unitBuyback = Math.max(Math.floor(baseValue * 0.10), Math.floor(baseValue * (sellMultiplier - overstock * priceDeltaPerStock)))`.
    - **Buying back from Player Stock**: Priced at **`Math.max(predefinedShopPrice, geMidPrice)`** to prevent RWT/arbitrage.
- **2009 Shop Exceptions**:
  - **Charter Ships**: Shared-theme coastal supply shops selling Soda Ash, Buckets of Sand, Pineapple, Slime; personalised stock post-Sept 2009.
  - **Rune Shops** (Aubury, Betty, Baba Yaga, Lundail, Magic Guild): Large personalised main stock (e.g., 1,000 elemental runes, 300–500 mind/body/chaos) with gradual restock.
  - **Slayer Masters**: Personalised stock of Broad bolts/arrowheads, Enchanted gems, Slayer gear.
  - **Culinaromancer's Chest** (Recipe for Disaster): Food & Barrows Gloves unlocked by subquest progress; personalised stock.
  - **Warriors' Guild**: Food & Potion shops (personalised stock).

#### 5.5.4 Collection Box

Accessible from any **Banker**, **Bank Booth** (`Collect` option), or **Grand Exchange Clerk**:
- Displays all `6` GE offer slots (`2` F2P) + `1` dedicated **Item Lending Return Slot**.
- Supports withdrawing coins/items directly to **Inventory** (as item or note) or **Bank** (one-click `"Collect to Bank"`).

---

### 5.6 Anti-Duplication & Atomic Economy Invariants

Every item/coin mutation across Inventory, Equipment, Bank, Trade, GE, Lending, Shops, and Ground Items MUST obey these invariants:

1. **Single-Authority Atomic Transactions**:
   - Multi-player mutations (Trade, Lending, GE Match) MUST acquire locks in deterministic ascending `playerId` order (`min(A, B)` then `max(A, B)`) to eliminate deadlocks.
   - All container checks (slot availability, stack overflow `<= INT32_MAX`, item ownership, trade limit) execute **inside** the lock before any mutation. Any failure rolls back the entire transaction cleanly.
2. **Conservation of Wealth (Zero-Duplication Check)**:
   - For every non-faucet/non-sink transfer (`Trade`, `Bank`, `GE`, `Lend`, `Ground Drop/Pickup`): `sum(itemId before) === sum(itemId after)`.
   - Lending strictly moves `baseItemId` into system escrow and mints `1` linked `lentItemId`; revocation strictly destroys `lentItemId` before releasing `baseItemId` to the Collection Box.
3. **Crash-Recovery Idempotency**:
   - GE offers, active loans, and completed trades persist to durable storage with monotonic `txId` before acknowledging to clients.
   - Pending Trade/Price Checker staging containers never delete items from the player's inventory until final `ATOMIC_COMMIT` (or return staged items on disconnect hook).
4. **Tick-Boundary Isolation**:
   - Ground item pickups (`Take` / `Telekinetic Grab`) execute sequentially on the server game tick; first processed player removes the `GroundItem` UID, subsequent requests on the same tick see `null` and no-op cleanly.

---

## Section 6: NPC Architecture, AI, Drop Table Engine, Charm Drops & 2009 Boss Encounter State Machines

**Canonical Era Snapshot:** December 2009 (RS2 HD, ~rev 550–578, pre-Constitution x10 HP rework).  
**Tick Rate:** 1 game tick = `0.6s` (600ms). All HP values are canonical 1–99 scale (e.g., Graardor = 255 HP, Corporeal Beast = 2,000 HP, TzTok-Jad = 250 HP).  
**Era Exclusions Enforced:** No Nex (2011), Nomad (Jan 2010), QBD (2012), Strykewyrms (Feb 2010), Glacors (2011), Elite Clue Scrolls (Sep 2010), Ancient Effigies (2010), Fight Kiln (2012), Boss Pets (2014), Venom (2015), Staff of the Dead / Armadyl Crossbow (2013), Ecumenical Keys (2014), or Spirit Gems (2013).

---

### 6.1 NPC Entity & AI Architecture

#### 6.1.1 Canonical NPC Definition Schema

```typescript
interface NpcDefinition {
  id: number;                        // Cache NPC definition ID
  name: string;
  combatLevel: number;
  size: 1 | 2 | 3 | 4 | 5;           // Square tile footprint; anchored at Southwest tile (x, y)
  maxHp: number;                     // Canonical 1-99 scale (pre-March 2010)
  stats: {
    attack: number;
    strength: number;
    defence: number;
    magic: number;
    ranged: number;
  };
  offensiveBonuses: {
    attackBonus: number;             // Generic melee attack bonus
    strengthBonus: number;
    magicAttack: number;
    magicStrength: number;
    rangedAttack: number;
    rangedStrength: number;
  };
  defensiveBonuses: {
    stab: number;
    slash: number;
    crush: number;
    magic: number;
    ranged: number;                  // Single unified ranged defence in 2009 RS2
  };
  attackSpeed: number;               // In game ticks (e.g., 4 = 2.4s, 6 = 3.6s)
  maxHit: number;                    // Primary attack max hit
  attackType: 'STAB' | 'SLASH' | 'CRUSH' | 'RANGED' | 'MAGIC' | 'DRAGONFIRE' | 'MIXED';
  respawnTicks: number;              // Ticks spent in RESPAWN_WAIT after death animation
  wanderRadius: number;              // Chebyshev radius from spawn anchor (0 = stationary)
  aggressionRadius: number;          // Chebyshev detection range from occupied footprint
  aggressionMode: 'PASSIVE' | 'LEVEL_CHECK' | 'ALWAYS' | 'FACTION_GWD';
  poisonImmune: boolean;
  stunImmune: boolean;               // Dragon spear / Zamorakian spear shove immunity
  freezeImmune: boolean;             // Bind / Entangle / Ice Barrage / ZGS immunity
  // Note: Venom did NOT exist in 2009 RS2.
  cannonImmune: boolean;             // Dwarf Multicannon immunity
  slayerLevel: number;               // 0 if no Slayer requirement
  slayerXp: number;                  // Typically maxHp * xpBonusMultiplier
  xpBonusMultiplier: number;         // Combat XP modifier (e.g., 1.0, 1.325, 1.55)
  dropTableId: string;               // Pointer to Main Drop Table
  charmTableId: string | null;       // Pointer to Independent Summoning Charm Table
  attributes: Array<'DEMON' | 'DRAGON' | 'UNDEAD' | 'GHOST' | 'KALPHITE' | 'SHADE' | 'FLYING' | 'BOSS'>;
}
```

#### 6.1.2 NPC AI State Machine

Every active NPC executes one state evaluation per game tick (`600ms`) during the NPC processing phase (after player movement/input, before combat hit resolution).

```
                 ┌──────────────────────────────────────────┐
                 │                                          │
                 ▼                                          │
          [ IDLE / WANDER ] ──(valid target in aggro)──► [ AGGRO_SCAN ]
                 ▲                                          │
                 │ (arrived at spawn)                       │ (target acquired)
                 │                                          ▼
          [ RETREAT / LEASH ] ◄──(dist > leash ||    [ APPROACH ]
                 ▲                target invalid)           │
                 │                                          │ (in attack range + LoS)
                 │                                          ▼
                 └─────────(target dead/lost)─────── [ COMBAT ]
                                                            │
                                                            │ (hp <= 0)
                                                            ▼
                                                       [ DYING ] (death anim: 4–7 ticks)
                                                            │
                                                            ▼
                                                   [ RESPAWN_WAIT ] (respawnTicks)
                                                            │
                                                            ▼
                                                    [ IDLE / WANDER ] (reset HP, stats, damageMap)
```

**State Transition Rules:**
1. **`IDLE / WANDER`**:
   - Each tick, `1/8` chance to pick a random walkable tile within `wanderRadius` (Chebyshev distance) of `spawnAnchor` and walk 1 tile toward it.
   - Executes `AGGRO_SCAN` every tick if `aggressionMode != 'PASSIVE'`.
2. **`AGGRO_SCAN`**:
   - Scans players within `aggressionRadius` of NPC's occupied tiles.
   - **`LEVEL_CHECK`**: Aggros only if `player.combatLevel <= (npc.combatLevel * 2)` AND player's 10-minute area aggression tolerance timer (`1,000 ticks` in current 21×21 region) has not expired.
   - **`ALWAYS`** (Bosses, Wilderness monsters, GWD boss rooms, Fight Cave): Ignores combat level and 10-minute tolerance timer.
   - **`FACTION_GWD`**: Aggros any player not wearing an aligned god item; also aggros opposing faction NPCs.
   - **Single-Combat Check**: In single-way zones, cannot aggro a player already in combat (`inCombatTimer > 0`) unless player initiated attack.
3. **`APPROACH`**:
   - Moves 1 tile per tick toward target using **RS2 Dumb Pathfinding** (see §6.1.3).
   - Transitions to `COMBAT` once valid attack geometry & Line of Sight (LoS) are satisfied.
   - Transitions to `RETREAT / LEASH` if Chebyshev distance from `spawnAnchor` exceeds `leashRadius` (typically `wanderRadius + 6` to `12` tiles; bosses in enclosed rooms have room-wide leash).
4. **`COMBAT`**:
   - Decrements `attackCooldown` each tick. When `attackCooldown == 0` and target is in valid attack range + LoS, executes attack and sets `attackCooldown = attackSpeed`.
   - If target moves out of range, attempts 1 step of `APPROACH` on the same tick before checking attack.
   - **HP Regeneration**: Standard NPCs regenerate `1 HP` every `100 ticks` (`60s`). Boss overrides (e.g., Corporeal Beast out-of-combat regen) take precedence.
5. **`RETREAT / LEASH`**:
   - Clears `currentTarget`, walks back toward `spawnAnchor`.
   - Non-bosses retain damage until healed; enclosed bosses (GWD, Corporeal Beast) reset HP & stats if room becomes empty.
6. **`DYING`**:
   - Triggered when `hp <= 0`. NPC becomes unattackable (`isDying = true`), plays death animation (`4–7 ticks` depending on NPC), resolves Damage Ownership & Drop Table on the final tick of `DYING`, then despawns into `RESPAWN_WAIT`.

#### 6.1.3 Multi-Tile Size Geometry & RS2 Dumb Pathfinding

- **Southwest Anchor Footprint**: An NPC of size `S` anchored at `(nx, ny)` occupies the square set of tiles:
  $$F(\text{NPC}) = \{ (x, y) \mid nx \le x \le nx + S - 1,\; ny \le y \le ny + S - 1 \}$$
- **Closest-Tile Distance Calculation**: Given a player at `(px, py)`, clamp `(px, py)` to the NPC's bounding box to find the closest occupied tile `(cx, cy)`:
  $$cx = \text{clamp}(px, nx, nx + S - 1), \quad cy = \text{clamp}(py, ny, ny + S - 1)$$
  $$\Delta x = |px - cx|, \quad \Delta y = |py - cy|$$
  - **Chebyshev Distance** (Ranged/Magic range): $d_\infty = \max(\Delta x, \Delta y)$.
  - **Manhattan Distance** (Melee adjacency): $d_1 = \Delta x + \Delta y$.
- **Melee Diagonal Block**:
  - A melee NPC can ONLY attack a player if $d_1 == 1$ (strictly cardinally adjacent: N, S, E, or W of an occupied edge tile) AND no wall/fence clip flag blocks that edge.
  - If $\Delta x == 1$ and $\Delta y == 1$ (diagonal corner), melee is **blocked**; the NPC must step cardinally first.
- **RS2 Dumb Pathfinding & Safespotting (East–West Priority)**:
  - Unlike players (who use BFS smart pathfinding), RS2 NPCs use greedy 1-step **dumb pathfinding**:
    1. Compute desired step `dx = sign(px - cx)` and `dy = sign(py - cy)`.
    2. If both `dx != 0` and `dy != 0`: attempt diagonal step `(nx + dx, ny + dy)` (requires all newly entered tiles AND both intermediate cardinal edges to be unblocked).
    3. **East–West Priority Fallback**: If diagonal is blocked (or only one axis differs), **ALWAYS test horizontal `(nx + dx, ny)` FIRST**. Only if horizontal is blocked (or `dx == 0`) does the NPC test vertical `(nx, ny + dy)`.
    4. If the chosen step is blocked by a clip flag (wall, rock, another NPC in non-stacking zones), the NPC does **not** path around the obstacle—creating canonical RS2 **safespots** (especially for `S >= 2` NPCs like Dagannoth Rex or Fight Cave monsters).
- **Under-Entity Stepping (Anti-Under-Stacking)**:
  - If a player stands **inside** the NPC's footprint (`dx == 0 && dy == 0`, i.e., `nx <= px <= nx + S - 1` and `ny <= py <= ny + S - 1`), the NPC cannot melee attack.
  - Each tick while a target is underneath, the NPC selects a random cardinal direction `{N, S, E, W}` and attempts to step 1 tile out to re-establish $d_1 == 1$. (Exception: Corporeal Beast triggers its **Stomp** attack instead of purely stepping off.)

#### 6.1.4 Damage Ownership, Slayer Credit & LootShare/CoinShare

- **Damage Map**: Every NPC maintains `damageMap: Map<PlayerId, number>` accumulating all direct damage dealt (melee, ranged, magic, cannon, recoil, Vengeance, familiar damage). Poison damage does **not** attribute to a specific player in 2009 RS2.
- **Standard Drop & Slayer Credit**:
  - On death, the player with $\arg\max_{p} \text{damageMap}[p]$ receives:
    1. Exclusive visibility of ground drops for `100 ticks` (`60s`), followed by `100 ticks` (`60s`) public visibility before despawn (total `200 ticks` / `2m`).
    2. Full Slayer XP (`npc.slayerXp`) and `-1` Slayer task decrement.
  - **Tie-breaker**: First player to reach the tied maximum damage value wins.
  - **Damage Map Reset**: Cleared on `RESPAWN_WAIT` or boss room full reset.
- **LootShare / CoinShare Override (2007/2008 Canonical)**:
  - Active when players are in a Clan Chat with LootShare enabled, on a LootShare world, within `16 tiles` of the kill, and eligible (`>= 1` damage or tanking).
  - **LootShare**: Drop is assigned to the eligible clan member with the highest **LootShare Potential (LSP)** (weighted RNG biased by LSP). The recipient's LSP decreases by the GE value of the item; all other eligible participants' LSP increases by `itemValue / (N - 1)`. LSP decays by `10%` per day toward `0`.
  - **CoinShare**: When a designated high-value unique (e.g., GWD hilt, Corp sigil, Dragon claws) drops with CoinShare enabled, the item is instantly listed on the Grand Exchange at minimum/mid price, and `floor(GE_Mid_Price / N)` coins drop directly to each eligible participant's pile.

---

### 6.2 Drop Table Engine (2009 Canonical)

Every NPC death executes **four sequential, independent resolution layers**:

```
NPC Death
 ├── Layer 1: Always Drops (100% deterministic: bones, ashes, hides, quest items)
 ├── Layer 2: Main Drop Table (1 weighted integer roll -> Item OR Sub-Table Pointer)
 │             └── Sub-Table Pointer -> [ Gem Drop Table ] OR [ Rare Drop Table ]
 │                                              │                    │
 │                                              ▼                    ▼
 │                                       [ Mega-Rare Table ] ◄───────┘
 ├── Layer 3: Independent Summoning Charm Roll (1 weighted roll: Gold/Green/Crimson/Blue/None)
 └── Layer 4: Independent Tertiary Rolls (Clue Scroll, Champion Scroll, Slayer/Boss Heads)
```

#### 6.2.1 Layer 1 & Layer 2: Always & Main Drop Tables

- **Always Drops**: Spawned unconditionally on the NPC's death tile (Southwest anchor `(nx, ny)` for multi-tile NPCs).
- **Main Drop Table**:
  - Uses an integer denominator `D` (canonically `128` for standard monsters/DKs/KQ, `127` for GWD bosses, `512` for Corporeal Beast).
  - Roll `r = randInt(0, D - 1)`. Walk cumulative weights `w_i` until `r < sum(w)`.
  - Some bosses (e.g., Kalphite Queen, Chaos Elemental) execute a secondary **Consumables / Minor** roll alongside the Main roll.

#### 6.2.2 Layer 2 Sub-Tables: Canonical 2009 RDT, Gem Drop Table & Mega-Rare Table

*(Pre-March 2011 RDT rework — no Vecna Skull, no Brawling Gloves from RDT, no Hazelmeres, no Super Restores/Brew RDT drops.)*

##### A. Rare Drop Table (128 Slots — Unaffected Directly by Ring of Wealth)
| Item | Quantity | Weight (`/128`) |
| :--- | :--- | :--- |
| Coins | 3,000 | 21 |
| Loop half of key | 1 | 20 |
| Tooth half of key | 1 | 20 |
| **Pointer: Gem Drop Table** | — | **20** |
| **Pointer: Mega-Rare Drop Table** | — | **15** |
| Runite bar | 1 | 5 |
| Nature rune | 67 | 3 |
| Rune 2h sword | 1 | 3 |
| Rune battleaxe | 1 | 3 |
| Adamant javelin | 20 | 2 |
| Death rune | 45 | 2 |
| Law rune | 45 | 2 |
| Rune arrow | 42 | 2 |
| Steel arrow | 150 | 2 |
| Rune sq shield | 1 | 2 |
| Dragonstone | 1 | 2 |
| Silver ore (noted) | 100 | 2 |
| Dragon med helm | 1 | 1 |
| Rune kiteshield | 1 | 1 |
| **Total** | | **128** |

##### B. Gem Drop Table (128 Slots Base -> 65 Slots with Ring of Wealth)
| Item | Quantity | Base Weight (`/128`) | With Ring of Wealth (`/65`) |
| :--- | :--- | :--- | :--- |
| **Nothing (Empty)** | — | **63** | **0 (Removed)** |
| Uncut sapphire | 1 | 32 | 32 |
| Uncut emerald | 1 | 16 | 16 |
| Uncut ruby | 1 | 8 | 8 |
| Chaos / Nature talisman\* | 1 | 3 | 3 |
| Uncut diamond | 1 | 2 | 2 |
| Rune javelin | 5 | 1 | 1 |
| Loop half of key | 1 | 1 | 1 |
| Tooth half of key | 1 | 1 | 1 |
| **Pointer: Mega-Rare Table**\*\* | — | **1** | **1** |
| **Total** | | **128** | **65** |

\* **Talisman Rule**: Drops **Nature talisman** above ground; drops **Chaos talisman** underground.  
\*\* **Legends' Quest Gate**: When accessing Mega-Rare via the **Gem Drop Table**, if the player has **not** completed *Legends' Quest*, this slot yields a Chaos/Nature talisman instead. Accessing Mega-Rare directly via the **Rare Drop Table** (`15/128`) does **NOT** require *Legends' Quest*.

##### C. Mega-Rare Drop Table (128 Slots Base -> 15 Slots with Ring of Wealth)
| Item | Quantity | Base Weight (`/128`) | With Ring of Wealth (`/15`) |
| :--- | :--- | :--- | :--- |
| **Nothing (Empty)** | — | **113** | **0 (Removed)** |
| Rune spear | 1 | 8 | 8 |
| Shield left half | 1 | 4 | 4 |
| Dragon spear | 1 | 3 | 3 |
| **Total** | | **128** | **15** |

##### D. Exact 2009 Ring of Wealth (RoW) Mechanics
- **What RoW DOES**:
  1. Removes all `63` empty "Nothing" slots from the **Gem Drop Table** (`128 -> 65`, ~`1.97x` rate).
  2. Removes all `113` empty "Nothing" slots from the **Mega-Rare Table** (`128 -> 15`, `8.53x` rate via RDT, `16.8x` rate via GDT).
  3. Guarantees upgraded charm/gem quantities at **Bork** (hardcoded exception).
- **What RoW DOES NOT DO in 2009**:
  - Does **NOT** increase unique drop rates on boss/monster Main Drop Tables (GWD hilts, Bandos/Armadyl armour, Abyssal whip, Dragon claws, Corporeal Beast sigils, Dagannoth rings, Draconic visage, Dragon chainbody).
  - Does **NOT** affect the **GWD-variant RDT/GDT** (GWD bosses replace all RDT/GDT empty slots with `19,500–20,000` coins and ignore RoW).
  - Does **NOT** affect LootShare rolls or Barrows Chest rolls.

#### 6.2.3 Layer 3 & Layer 4: Summoning Charms & Tertiary Drops

##### Summoning Charms (Independent 100% Roll per Kill)
- Every charm-dropping NPC has an independent weighted table summing to `100%` across `{Gold, Green, Crimson, Blue, None}`, plus a fixed `quantity` per drop (usually `1`; exceptions: Corporeal Beast `13`, Tormented Demons `3`, Bork `2–7` each).
- **Spirit Gems** did **NOT** exist in 2009 (released 2013).
- **Canonical 2009 Charm Benchmark Profiles**:

| Monster | Qty | Gold % | Green % | Crimson % | Blue % | None % |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| Waterfiends | 1 | ~9% | ~5% | **~79%** | ~2% | ~5% |
| Rock Lobsters | 1 | ~10% | ~8% | **~50%** | ~5% | ~27% |
| Tormented Demons | 3 | ~10% | ~5% | ~10% | **~45%** | ~30% |
| Corporeal Beast | 13 | ~8% | ~11% | **~24%** | **~33%** | ~24% |
| Abyssal Demons | 1 | ~9% | ~4% | ~32% | ~1% | ~54% |
| Mithril Dragons | 1 | ~10% | ~25% | ~15% | ~5% | ~45% |
| Bork (1x/day) | Fixed | 0% | 100% (2–5) | 100% (2–7) | 100% (2–5) | 0% |

##### Tertiary / Independent Rolls (2009 Canonical)
- **Clue Scrolls (Level 1 Easy / Level 2 Medium / Level 3 Hard ONLY)**:
  - **NO Elite Clue Scrolls** (released Sep 2010).
  - **Hard Cap Rule (2009)**: A player may own a **maximum of 1 Clue Scroll of ANY tier** across inventory + bank. If `player.hasAnyClueScroll() == true`, the tertiary clue roll is skipped (`0%`).
- **Champion Scrolls**: `1/5,000` independent roll on eligible races (Imp, Goblin, Skeleton, Zombie, Giant, Hobgoblin, Ghoul, Earth Warrior, Jogre, Lesser Demon; Banshee/Aberrant Spectre/Mummy added later).
- **Trophy Heads**: KBD Heads (`1/128`), KQ Head (`1/128`), Abyssal Head (`1/6,000`), Crawling Hand (`1/500`), Cockatrice/Basilisk/Kurask Heads (`1/1,000`–`1/3,000`).

---

### 6.3 Major 2009 Boss Encounter State Machines

#### 6.3.1 God Wars Dungeon (4 Factions — 2007 Canonical)

##### Global Dungeon & Entry Rules
- **Snowstorm Surface**: Drains run energy and all stats periodically outside the dungeon entrance; `1 rope` permanent placement to enter hole (requires 60 Strength or 60 Agility).
- **Killcount (KC) Gate**: Requires **40 KC** of the target boss's faction to pass through the boss chamber door. KC resets to `0` upon leaving GWD (teleporting/exiting).
- **Faction Aggression & God-Item Immunity**: All four factions fight each other in the main hall. Wearing at least 1 equipped item aligned with a god (Bandos, Armadyl, Saradomin, Zamorak) grants 100% passive immunity to that faction's non-boss NPCs.
- **Wing Entry Barriers**:
  - **Bandos**: `70 Strength` + Hammer (bang big door).
  - **Armadyl**: `70 Ranged` + Crossbow + Mithril Grapple (grapple pillar).
  - **Saradomin**: `70 Agility` (unboostable) + `2 Ropes` (first visit permanent).
  - **Zamorak**: `70 Hitpoints` (cross icy bridge; **drains Prayer to 0** immediately on crossing).
- **Boss Chamber Altar**: Restores Prayer to max (`+2` with aligned god item), **10-minute (`1,000-tick`) cooldown** per player; also provides instant teleport exit out of the boss chamber.
- **Room Reset**: If `playersInRoom == 0`, boss and all 3 minions reset to full HP and base stats. Respawn timer: `150 ticks` (`90s`) for bosses; `50 ticks` (`30s`) for minions.

##### Boss 1: General Graardor (Bandos — Combat 624)
- **Stats**: `4x4`, `255 HP`, Atk `280`, Str `350`, Def `250`, Mag `80`, Rng `350` | Off: Atk `+120`, Str `+43`, RngAtk `+100`, RngStr `+40` | Def: Stab/Slash/Crush `+90`, Mag `+298`, Rng `+90` | Speed: `6 ticks` (`3.6s`) | Poison Immune.
- **Attack State Machine**:
  - Targets highest-aggro / tank player; switches target periodically or if tank moves under.
  - **Roll `rand(0..2)`**:
    - `0, 1` (`2/3`): **Melee Crush** (single-target, requires $d_1 == 1$, max hit `60`). If target not in melee range, approaches or defaults to Ranged.
    - `2` (`1/3`): **Ranged Slam** (room-wide AoE hitting all players in chamber; rolls Ranged accuracy per player; uniform hit `15–35` on success).
- **Minions** (all `2x2`, respawn `50 ticks`):
  - *Sergeant Strongstack* (Lvl 141, Melee Crush, max `15`, `128 HP`).
  - *Sergeant Steelwill* (Lvl 142, Magic, max `16`, `127 HP`).
  - *Sergeant Grimspike* (Lvl 142, Ranged, max `21`, `146 HP`).
- **2009 Uniques (`/127` Main Table)**: Bandos Chestplate (`1/381`), Bandos Tassets (`1/381`), Bandos Boots (`1/381`), Bandos Hilt (`1/508`), Godsword Shards 1/2/3 (`1/762` each; `1/254` any). Minions drop armour at `1/16,256` and shards at `1/1,524` each.

##### Boss 2: Kree'arra (Armadyl — Combat 580)
- **Stats**: `5x5`, `255 HP`, Atk `300`, Str `200`, Def `260`, Mag `200`, Rng `380` | Off: Atk `+136`, Str `+12`, RngAtk `+120`, RngStr `+50` | Def: Melee `+180`, Mag/Rng `+200` | Speed: `3 ticks` (`1.8s`) | Attribute: `FLYING` (**unmeleeable** — melee attacks rejected with message; Red Chinchompa splash off minions is canonical 2009 meta) | Poison Immune.
- **Attack State Machine**:
  - **Anti-Melee / Idle Rule**: If Kree'arra is **not** being targeted/attacked by her current target, she walks into melee distance and uses **Magical Melee** (max `25`, rolls against Melee defence).
  - **Standard Room AoE** (while under attack):
    - **Ranged Tornado** (blue/grey cyclone, max `69`, knocks target back 1 tile if walkable).
    - **Magic Tornado** (rolls against **Ranged Defence** despite being a Magic attack! Max `21`, blocked by Protect from Magic).
- **Minions**:
  - *Flight Kilisa* (Lvl 159, Melee, max `18`, `159 HP` — meleeable).
  - *Wingman Skree* (Lvl 143, Magic, max `16`, `121 HP` — flying).
  - *Flockleader Geerin* (Lvl 149, Ranged, max `25`, `132 HP` — flying).
- **2009 Uniques**: Armadyl Helmet (`1/381`), Armadyl Chestplate (`1/381`), Armadyl Chainskirt (`1/381`), Armadyl Hilt (`1/508`), Godsword Shards (`1/762` each).

##### Boss 3: Commander Zilyana (Saradomin — Combat 596)
- **Stats**: `2x2`, `255 HP`, Atk `280`, Str `196`, Def `300`, Mag `300`, Rng `250` | Off: Atk `+195`, Str `+20`, Mag `+200` | Def: All `+100` | Speed: **`2 ticks` (`1.2s`)** | Poison Immune, Freeze-resistant.
- **Attack State Machine**:
  - Extremely fast movement & attack cadence (`2 ticks`); kiting around chamber perimeter prevents melee/magic triggers.
  - Only attacks when within melee range ($d_1 == 1$):
    - **Melee Crush** (max `27`).
    - **Magic Lightning AoE** (hits all players near her in melee range; uniform `10–20` damage on hit; blocked by Protect from Magic).
- **Minions**:
  - *Starlight* (Lvl 149, Melee, max `15`, `160 HP`).
  - *Growler* (Lvl 139, Magic, max `16`, `146 HP`).
  - *Bree* (Lvl 146, Ranged, max `16`, `162 HP`).
- **2009 Uniques**: Saradomin Sword (`1/127`), Saradomin Hilt (`1/508`), Godsword Shards (`1/762` each). *(Strictly NO Armadyl Crossbow or Saradomin's Light in 2009.)*

##### Boss 4: K'ril Tsutsaroth (Zamorak — Combat 650)
- **Stats**: `5x5`, `255 HP`, Atk `340`, Str `300`, Def `270`, Mag `200`, Rng `1` | Off: Atk `+160`, Str `+31` | Def: Stab/Slash/Crush `+80`, Mag `+130` (canonical 2009 pre-2025 nerf), Rng `+80` | Speed: `6 ticks` (`3.6s`) | Poisonous (`16` starting poison) | Attribute: `DEMON` (Darklight/Silverlight applicable, Greater Demon Slayer task) | Poison Immune.
- **Attack State Machine**:
  - **Roll**: `2/3` Melee branch, `1/3` Magic branch.
  - **Melee Branch**:
    - If target has **Protect from Melee** active: `1/9` chance (overall `2/27`) to execute **Enraged Special Attack** (`"YARRRRRRR!"`): **pierces Protect from Melee**, guaranteed hit for uniform **`35–49` damage**, and drains `floor(target.prayer / 2)` Prayer points.
    - Otherwise: Standard **Melee Slash** (max `46`, can inflict `16` poison).
  - **Magic Branch**: Room-wide AoE fire blast, uniform `10–30` damage on hit.
- **Minions**:
  - *Tstanon Karlak* (Lvl 145, Melee, max `15`, `142 HP`).
  - *Balfrug Kreeyath* (Lvl 151, Magic, max `16`, `161 HP`).
  - *Zakl'n Gritch* (Lvl 142, Ranged, max `21`, `150 HP`).
- **2009 Uniques**: Zamorakian Spear (`1/127`), Steam Battlestaff (`1/127`), Zamorak Hilt (`1/508`), Godsword Shards (`1/762` each). Always drops regular **Ashes** (not Infernal Ashes). *(Strictly NO Staff of the Dead in 2009.)*

---

#### 6.3.2 Corporeal Beast (Released Sep 15, 2008 — Combat 785)

- **Access**: Requires *Summer's End* quest; located in deep Wilderness lair (Level 21–35 cave). Multi-combat, no private instances in 2009.
- **Stats**: `5x5`, **`2,000 HP`**, Atk `320`, Str `320`, Def `310`, Mag `350`, Rng `150` | Off: Atk `+50` | Def: **Stab `+25`**, Slash `+200`, Crush `+100`, Mag `+150`, Rng `+230` | Speed: `4 ticks` (`2.4s`) | Respawn: `50 ticks` (`30s`) | XP Bonus: `+55%`.
- **Core Damage Mitigation Rules (2009 Canonical)**:
  - **50% Non-Spear Damage Reduction**: ALL Melee and Ranged attacks that are **NOT** a two-handed **Spear** on the **Stab** style (canonical meta: **Zamorakian Spear**) have their final hit halved (`floor(damage * 0.5)`). *(Halberds did NOT bypass this in 2009.)*
  - **Magic**: Deals `100%` unreduced damage, but faces `350 Magic` + `+150 Magic Defence` (extremely inaccurate).
  - **Stat-Draining Spec Vulnerability**: Bandos Godsword (BGS), Statius's Warhammer (SWH, PvP armour era Oct 2008), and Darklight drain Corporeal Beast's Defence/Attack/Strength/Magic stats normally; drained stats do **not** reset when players leave the cave, though Corporeal Beast rapidly regenerates HP when the room is empty.
- **Encounter State Machine & Attacks**:
  1. **Stomp Check (Priority 1)**: If any player is standing underneath Corp's `5x5` footprint on attack tick, executes **Stomp** dealing **`30–51` typeless damage** (ignores Prayer) to all players underneath.
  2. **Summoning Familiar Consumption**: If any player has an active Summoning familiar inside the room, Corporeal Beast can **eat the familiar**, instantly dismissing/killing it and **healing Corporeal Beast** (typically `~10–30 HP` / familiar's remaining HP).
  3. **Melee Attack** (when target at $d_1 == 1$): Crush attack, max hit **`51`** in 2009 RS2 (blocked by Protect from Melee).
  4. **Magic Attacks** (3 distinct projectiles; **Protect from Magic reduces damage by 33% only**, NOT 100%):
     - *High-Damage Dark Orb*: Single-target Magic, max hit **`65`** (reduced to `~43` with Protect from Magic).
     - *Stat-Draining Spike Orb*: Single-target Magic (max `55`); on hit, drains **Magic, Prayer, or Summoning** by `1–5` levels.
     - *Splashing AoE Orb*: Fires at target tile (max `42`), then splits into **5 secondary projectiles** landing on nearby tiles (`3x3`–`5x5` scatter) dealing up to `~30` Magic damage to anyone standing on impact tiles (dodgeable by moving 2+ tiles).
  5. **Dark Energy Core (Level 75, `25 HP`, `1x1`)**:
     - **Spawn Trigger**: Whenever Corporeal Beast takes a hit of **`>= 32` damage**, `1/8` chance to eject a Dark Energy Core (only 1 Core active at a time; higher effective rate under 50% HP).
     - **Core AI**: Each tick, if any player is on or adjacent (`Chebyshev <= 1`) to the Core, drains **`5–13 HP`** per tick from every adjacent player and **heals Corporeal Beast by the exact total drained**. If no player is adjacent, leaps (`2-tick` arc) to a random player's tile.
     - **Neutralization**: Poisoning the Core stuns/disables its jump; killing the Core **while stunned/poisoned** (or killing it via cannon/spear) suppresses respawn for the remainder of the kill (if ashes do not spawn / killed during jump-stun, permanently disabled for that kill).
- **2009 Canonical Drop Table (`/512` Main Table)**:
  - **Sigil Table (`1/512`)** -> sub-roll `/8`:
    - Spectral Sigil (`3/8` -> `1/1,365.3`)
    - Arcane Sigil (`3/8` -> `1/1,365.3`)
    - Elysian Sigil (`1/8` -> `1/4,096`)
    - **Divine Sigil** (`1/8` -> `1/4,096`) *(Canonical 2008/2009!)*
  - Spirit Shield (`8/512` = `1/64`), Holy Elixir (`3/512` = `1/170.7`), Regen Bracelet (2009 RS2 exclusive), Onyx Bolts (e) x175 (`20/512`), `10x` Gem Drop Table rolls (`12/512`).
  - **Charms**: `13` charms per roll (~33% Blue, ~24% Crimson).

---

#### 6.3.3 Tormented Demons (Released Nov 26, 2008 — Combat 450)

- **Access**: Requires *While Guthix Sleeps* quest; located in Ancient Guthix Temple (multi-combat cavern).
- **Stats**: `3x3`, **`326 HP`** (commonly cited as `320`), Atk `255`, Str `166`, Def `300`, Mag `255`, Rng `255` | Speed: `6 ticks` (`3.6s`) | Respawn: `~30 ticks` | Attribute: `DEMON` | Cannon Immune.
- **State Machine**:
  1. **Fire Shield (`shieldActive = true`)**:
     - Spawns with a glowing flame aura reducing **ALL incoming damage by 75%** (`floor(dmg * 0.25)`).
     - **Shield Removal**: Dealing **`>= 1` damage** with **Darklight**, **Silverlight**, or **Holy Water** removes the Fire Shield for **`100 ticks` (`60 seconds`)** (`"The demon's shield has been weakened!"`). After 60s, the shield automatically reactivates.
  2. **Overhead Protection Prayer (`activePrayer` $\in$ `{MELEE, RANGED, MAGIC}`)**:
     - Spawns praying against one random style (`100%` immunity to prayed style).
     - Tracks `cumulativeDamage[style]` since last prayer switch.
     - Immediately upon `cumulativeDamage[style] >= 31`, the Tormented Demon switches its overhead Protection Prayer to `style` and resets all cumulative counters to `0`.
     - *(Requires players to hybrid at least 2 combat styles, or use a Summoning familiar such as Steel Titan/Unicorn/Bunyip to force prayer switches.)*
  3. **Attack Style Rotation (`attackTimer = 16 ticks` / `~10s`)**:
     - Attacks with **Melee** (max `18`, Crush, only if in melee range), **Ranged** (spiked projectile, max `26`), or **Magic** (3x3 AoE fireball, max `26`).
     - Every `~16 ticks` (`~10s`), performs a **Roar/Stomp** animation (no damage) and switches to a new attack style:
       - If player is **outside** melee range during the switch, the demon chooses between Ranged and Magic (or attempts to walk in for Melee if Melee is selected).
       - Note: The first attack after a Roar is `100%` telegraphed by the projectile/approach, allowing reactive prayer switching.
- **2009 Canonical Drops**:
  - **Dragon Claws**: `~1/256`
  - **Ruined Dragon Armour** (Lump, Slice, Shard — forged into Dragon Platebody): `~1/256` each (`~1/85` any piece)
  - **Charms**: `3x` Blue Charms (~45% rate). Always drops **Infernal/Regular Ashes** (regular Ashes in 2009).

---

#### 6.3.4 TzHaar Fight Cave (63 Waves & TzTok-Jad)

##### Wave Spawning Binary-Decomposition Algorithm
Let `wave` $\in \{1, 2, \dots, 62\}$. The monsters spawned on `wave` are determined by a greedy/binary decomposition of `wave` using the 5 base monster weights:

| Monster | Level | Weight (`W`) | Size | HP | Max Hit | Special Mechanic |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **Tz-Kih** | 22 | `1` | `2x2` | 10 | 4 | Drains `1 + damage` Prayer points per hit (even on 0s) |
| **Tz-Kek** | 45 | `2` | `3x3` | 20 | 7 | Recoils `1` melee dmg; splits into two Lvl 22 Tz-Kek (`10 HP`) on death |
| **Tok-Xil** | 90 | `4` | `3x3` | 40 | 13 | Ranged + Melee |
| **Yt-MejKot** | 180 | `8` | `4x4` | 80 | 25 | Melee; heals self/adjacent TzHaar by `1–10 HP` when `< 50% HP` |
| **Ket-Zek** | 360 | `16` | `4x4` | 160 | 49 | Magic (49) + Melee (49); Protect from Magic mandatory |

**Exact Wave Formula (Waves 1–62)**:
```python
def get_wave_monsters(wave: int) -> list[str]:
    if wave == 63:
        return ["TzTok-Jad"]
    monsters = []
    remaining = wave
    # Each tier can appear at most twice: when remaining >= 2*W (except Ket-Zek on wave 62)
    # Standard RS2 progression: subtract largest W such that (remaining >= W),
    # with the rule that a tier doubles on the wave just before the next tier introduces:
    # Wave 1: 1 | Wave 2: 1,1 | Wave 3: 2 | Wave 4: 2,1 | Wave 5: 2,1,1 | Wave 6: 2,2 | Wave 7: 4 ...
    # Exact greedy tier decomposition for wave w in [1..62]:
    #   Wave 62 = Ket-Zek + Ket-Zek (31 + 31 = 62 -> two 360s)
    #   Wave 31 = Ket-Zek (360)
    #   Wave 15 = Yt-MejKot (180)
    #   Wave 7  = Tok-Xil (90)
    #   Wave 3  = Tz-Kek (45)
    #   Wave 1  = Tz-Kih (22)
    # Exact algorithm using tier thresholds [31, 15, 7, 3, 1]:
    tiers = [(31, "Ket-Zek"), (15, "Yt-MejKot"), (7, "Tok-Xil"), (3, "Tz-Kek"), (1, "Tz-Kih")]
    for cost, name in tiers:
        while remaining >= cost:
            monsters.append(name)
            remaining -= cost
    return monsters
```
*Verification*: Wave 1 = `[Tz-Kih]`; Wave 2 = `[Tz-Kih, Tz-Kih]`; Wave 3 = `[Tz-Kek]`; Wave 6 = `[Tz-Kek, Tz-Kek]`; Wave 7 = `[Tok-Xil]`; Wave 31 = `[Ket-Zek]`; Wave 62 = `[Ket-Zek, Ket-Zek]`. **100% exact.**

##### Wave 63: TzTok-Jad (Combat 702)
- **Stats**: `5x5`, **`250 HP`**, Atk `640`, Str `960`, Def `480`, Mag `480`, Rng `960` | Off: Mag `+60` | Def: All `+0` | Speed: **`8 ticks` (`4.8s`)**.
- **Telegraph & Damage Calculation Window**:
  - **Melee** (only if player at $d_1 == 1$): Instant bite, max hit **`97`**. No telegraph window (damage calculated on animation tick).
  - **Ranged** (max hit **`97`**): Jad slams front legs down (stomp / hover-and-slam, crisp crack sound). Prayer check occurs **3 ticks (`1.8s`) after animation start**, just before boulder drops.
  - **Magic** (max hit **`95`**): Jad rears up on hind legs, dangles front legs, and inhales/roars (distinct rising whoosh sound). Prayer check occurs **3 ticks (`1.8s`) after animation start**, on fireball release.
- **Yt-HurKot Healers (4x Level 108, `60 HP`, `2x2`)**:
  - Spawn around the cave when Jad drops to **`<= 125 HP` (`50%`)**.
  - Path to Jad and heal him every `4 ticks` until each healer is aggroed by the player (attacked once).
  - **Respawn Edge Case**: If healers restore Jad to **`250 HP` (`100%`)**, any killed healers will **respawn** the next time Jad drops below `125 HP`.
- **Rewards**: **Fire Cape** + `8,032 Tokkul` on Wave 63 completion. Dying/exiting early awards proportional Tokkul (`floor(wave * (wave + 1) * 2)` approx.) and zero item loss (safe minigame).

---

#### 6.3.5 Dagannoth Kings (Waterbirth Island — Combat 303 Each)

- **Shared Properties**: `3x3`, `255 HP`, Speed `4 ticks` (`2.4s`), Respawn `150 ticks` (`90s`), Always drop **Dagannoth Bones** + **Dagannoth Hide**, 100% aggressive.

| Boss | Style & Max Hit | Stats (Atk/Str/Def/Mag/Rng) | Defences (Mel / Mag / Rng) | Weakness & Special Mechanics | Unique Drops (`1/128` each) |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Dagannoth Rex** | Melee Slash (`26`) | `255/255/255/0/255` | `+255 / +10 / +255` | **Weak to Magic**. Pure melee; **safespottable** along East ridge using RS2 E–W pathfinding. | Berserker Ring, Warrior Ring, Dragon Hatchet |
| **Dagannoth Prime** | Magic (`50`) | `255/255/255/255/0` | `+255 / +255 / +10` | **Weak to Ranged**. `3x3` AoE splash around target; Water Wave sound. | Seers Ring, Mud Battlestaff, Dragon Hatchet |
| **Dagannoth Supreme** | Ranged (`30`, Poison) | `255/255/128/255/255` | `+10 / +255 / +255`\* | **Weak to Melee**. `6x6` AoE around target; inflicts Poison. | Archers Ring, Seercull, Dragon Hatchet |

\* *2009 RS2 Ranged defence was `+255` (the `+550` buff was OSRS 2017).*

- **Spinolyps (Level 76, Stationary in water around perimeter)**:
  - Attack all players in room continuously with **Ranged** (rolls against Ranged def, max `11`, inflicts **Poison `6`**) and **Magic** (rolls against Ranged def in classic RS2, max `11`, **drains `1` Prayer point** on hit).

---

#### 6.3.6 Kalphite Queen (Kalphite Lair — Combat 333)

- **Access**: `2 Ropes` consumed per trip (no permanent Diary ropes in 2009).
- **Shared Stats**: `5x5`, `255 HP` per phase (`510 HP` total), Atk `300`, Str `300`, Def `300`, Mag `150`, Rng `1` | Speed: `4 ticks` (`2.4s`) | Respawn: `50 ticks` (`30s`).
- **Two-Phase State Machine**:
  - **Phase 1 (Crawling — `id: 1158`)**:
    - Overhead displays **Protect from Magic + Protect from Missiles**. In RS2, these are **NOT** 100% immunities—they represent high defence bonuses: Stab `+50`, Slash `+50`, **Crush `+10`**, Magic `+100`, Ranged `+100`.
    - **Verac's Set Effect** (`25%` chance to ignore Defence & Prayer) is the canonical 2009 solo/duo meta.
  - **Transformation (`20 ticks` / `12s`)**: Upon Phase 1 reaching `0 HP`, KQ becomes unattackable, sheds exoskeleton, and emerges as Phase 2 with `255 HP`. Stat drains (e.g., BGS/DWH-equivalent) **carry over** from Phase 1 to Phase 2.
  - **Phase 2 (Airborne — `id: 1160`)**:
    - Overhead displays **Protect from Melee**: Melee Def `+100`, **Magic `+10`**, **Ranged `+10`**.
    - If Phase 2 remains alive for `> 20 minutes` (`2,000 ticks`), reverts to Phase 1.
- **100% Accuracy Mechanics**:
  - **Ranged (Barbed Spines)**: **`100%` accuracy** (ignores player Ranged Defence), max hit `31`, hits target + nearby players, drains `1` Prayer point.
  - **Magic (Lightning)**: **`100%` accuracy**, max hit `31`, **chains/bounces** to adjacent players.
  - **Melee (Stab)**: Standard accuracy roll, max hit `31`.
- **2009 Canonical Drops**: Rolls 1 Main item (`/126`) + 1 Consumable. Uniques: **Dragon Chainbody (`1/128`)**, **Dragon 2h Sword (`1/256`)**, **KQ Head (`1/128`)**. *(Strictly NO Dragon Pickaxe in 2009—D-Pick dropped from Chaos Dwarf Battlefield in Sep 2009.)*

---

#### 6.3.7 Barrows Brothers (Morytania Crypts)

##### The 6 Brothers (All `1x1`, `100 HP`, `25%` proc rate on set effects)
| Brother | Combat | Style | Max Hit | Speed | Special Effect (On Hit) | Weaknesses |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **Dharok the Wretched** | 115 | Melee (Slash/Crush) | `29` (full HP) -> **`57`** (1 HP) | 7 ticks | Max hit scales by `1 + (missingHp / 100)` | Magic (low Mag Def) |
| **Verac the Defiled** | 115 | Melee (Crush) | `23` | 5 ticks | `25%` chance to **pierce Protect from Melee** & Defence (`+1` dmg) | Magic |
| **Guthan the Infested** | 115 | Melee (Stab/Slash) | `24` | 5 ticks | `25%` chance to heal self for `100%` of damage dealt | Magic |
| **Torag the Corrupted** | 115 | Melee (Crush) | `23` | 5 ticks | `25%` chance to drain `20%` of player's Run Energy | Magic |
| **Karil the Tainted** | 98 | Ranged | `20` | 4 ticks | `25%` chance to drain player's Agility by `20%` | Melee |
| **Ahrim the Blighted** | 98 | Magic (Fire Wave) | `20` | 6 ticks | Casts Confuse/Weaken/Curse + `25%` chance to drain Strength by `5` | Ranged / Melee |

##### Crypt, Prayer Drain & Tunnel State Machine
- **Prayer Drain Pulse**: Every **`30 ticks` (`18 seconds`)** spent inside the crypts or tunnels, a ghostly brother head flashes on screen and drains **`8 + brothersKilled`** Prayer points (i.e., `8` to `14`–`16` points).
- **Hidden Tunnel**: At the start of each run, 1 of the 6 brothers is randomly selected as the **Tunnel Brother**. Searching their sarcophagus offers entry to the subterranean maze instead of spawning them.
- **4-Door Puzzle**: Entering the inner chest room requires solving a 1-of-4 visual shape/sequence puzzle on the unlocked outer door. Failing scrambles the maze doors.
- **Tunnel Spawns**: Opening any tunnel door has a chance to spawn the Tunnel Brother (if not yet killed) or a crypt monster (Skeleton Lvl 77, Bloodworm Lvl 52, Giant Crypt Spider Lvl 79, Crypt Rat Lvl 43/76). Opening the Chest guarantees the Tunnel Brother spawns if still alive.

##### Exact Barrows Chest Reward Formula (2009 Canonical)
Let $N \in \{0, 1, 2, 3, 4, 5, 6\}$ be the number of distinct Barrows Brothers killed, and let $C_n$ be the combat level of every monster killed in the run (including brothers; all 6 brothers sum to `656`).
1. **Eligibility**: Must kill at least `1` monster (brother or crypt) to loot.
2. **Number of Rolls**:
   $$\text{Rolls} = 1 + N \quad (\text{max } 7 \text{ rolls at } N = 6)$$
3. **Unique Pre-Roll (executed on each of the $1+N$ rolls)**:
   $$P(\text{Barrows Piece} \mid \text{roll}) = \frac{1}{450 - 58N}$$
   - At $N=6$: `1/102` per roll across `7` rolls -> **`1/15.01`** chance of $\ge 1$ piece per chest (`~1/14.57` expected pieces/chest).
   - Pool consists strictly of the $4N$ equipment pieces belonging to slain brothers. Once rolled, an item is removed from the pool for remaining rolls (no duplicates in a single chest).
4. **Reward Potential ($RP$) & Non-Unique Roll** (executed whenever a roll misses the unique table):
   $$RP = \min\!\left(\sum_n C_n,\; 1000\right) + 2N \quad (\text{max } 1012)$$
   - Roll $r = \text{randInt}(1, RP)$ and award based on bracket:

| Roll Value `r` | Reward Item | Max Quantity (Base 2009) | Optimal RP Strategy Note |
| :--- | :--- | :--- | :--- |
| `1 – 380` | Coins | `2 – 774` | Always unlocked |
| `381 – 505` | Mind runes | `253 – 336` | |
| `506 – 630` | Chaos runes | `112 – 139` | |
| `631 – 755` | Death runes | `70 – 83` | |
| `756 – 880` | Blood runes | `37 – 43` | **880 RP (`86.9%`)** = Max runes without diluting into Bolt Racks! |
| `881 – 1005` | Bolt racks | `35 – 40` | Dilutes rune EV if `RP > 880` |
| `1006 – 1011` | Half key (Loop/Tooth) | `1` | `6/1012` at max RP |
| `1012` | Dragon med helm | `1` | `1/1012` at max RP |

*(No Elite Clue Scrolls and no Morytania Diary +50% rune bonus in 2009.)*

---

#### 6.3.8 Other Canonical 2009 Bosses

##### King Black Dragon (Wilderness Level 42 Lair — Combat 276)
- **Stats**: `5x5`, `240 HP`, Atk/Str/Def/Mag `240`, Rng `1` | Def: Stab `+40`, Slash/Crush `+90`, Mag `+80`, Rng `+70` | Speed: `4 ticks` (`2.4s`) | Respawn: `16 ticks` (`9.6s`) | Safe instance-like lair (non-Wilderness once lever pulled).
- **4 Dragonfire Breath Types + Melee**:
  - **Melee (Stab)**: Max `25` (only at $d_1 == 1$).
  - **Fiery Breath**: Standard Dragonfire, max `65`. Reduced to `15` with Anti-dragon shield/DFS, `10` with Antifire potion + shield, **`0`** with Super Antifire (Herblore 85, released Oct 2009!).
  - **Poisonous Breath**: Max `65` unprotected -> `10` max with shield; inflicts **Poison `8`**.
  - **Shocking Breath**: Max `65` unprotected -> `10` max with shield; drains combat stats by `2`.
  - **Freezing Breath**: Max `65` unprotected -> `10` max with shield; freezes player in place for `8 ticks` (`4.8s`).
  - *Note*: Protect from Magic does **NOT** fully block KBD's special breaths, only slightly reduces unprotected damage.
- **2009 Uniques**: **Draconic Visage (`1/5,000`)**, **KBD Heads (`1/128`)**, Dragon Med Helm (`1/128`), 100% Dragon Bones + `2` Black Dragonhides.

##### Chaos Elemental (Wilderness Level 50–56 — Combat 305)
- **Stats**: `3x3`, `250 HP`, Atk/Str/Def/Mag/Rng `270` | Def: All `+70` | Speed: `4 ticks` (`2.4s`) | Respawn: **`250 ticks` (`150s`)** in 2009.
- **3 Attack State Machine**:
  1. **Discord (Primary)**: Fires tri-style projectile (randomly Magic, Ranged, or Melee), max hit **`28`**.
  2. **Confusion (Teleport)**: Green projectile; teleports target `1–10` tiles away in a random walkable direction, breaking combat.
  3. **Madness (Disarm)**: Red/pink projectile; unequips `1–4` equipped items into the player's inventory. **Counterplay**: If `player.inventory.freeSlots == 0`, Madness **fails completely** (cannot unequip items; canonical 2009 strategy uses pies/stews/curry that leave bowls/dishes).
- **2009 Drops**: Always 1 Major + 1 Minor drop. Unique: **Dragon 2h Sword (`1/64`)**. *(Strictly NO Dragon Pickaxe or Blighted supplies in 2009.)*

##### Giant Mole (Falador Mole Lair — Combat 230)
- **Stats**: `3x3`, `200 HP`, Atk/Str/Def/Mag `200`, Rng `1` | Def: Stab `+60`, Slash `+80`, Crush `+100`, Mag `+80`, Rng `+60` | Speed: `4 ticks` (`2.4s`) | Max Hit: `21` (Melee Crush) | Respawn: `16 ticks` (`9.6s`).
- **Light Source Mechanic**: Lair is dark; without an active lit light source, player takes periodic darkness/insect damage (`1–4 dmg` every few ticks).
- **Burrow State Machine**:
  - Whenever Giant Mole is at **`< 50% HP` (`<= 99 HP`)** and receives **any non-zero player hit**, there is a **`25%` chance** to immediately **Burrow**:
    - Drops aggro, extinguishes uncapped candles/torches (not Bullseye lanterns), and teleports to 1 of ~15 fixed burrow coordinates across the cavern.
    - **2009 Tracking**: **Falador Shield 3** (released 2009 Falador Diary) displays a directional arrow pointing to the Mole's exact burrow location.
- **Drops**: Always `1` Mole Claw + `1–3` Mole Skins (tradeable to Wyson the Gardener for Bird Nests).

##### Bork (Chaos Tunnels Daily D&D Boss — Combat 267)
- **Access**: Requires *What Lies Below* quest; fightable **once per calendar day** (resets at `00:00 UTC`).
- **Stats**: `3x3`, `150 HP`, Melee Crush max hit `20`, Speed `5 ticks` (`3.0s`).
- **State Machine**:
  - At **`<= 60% HP` (`<= 90 HP`)**, triggers **Earthquake** (minor room-wide AoE) and spawns **3 Ork Legion** minions (Lvl 60, Melee/Ranged). Killing Bork despawns remaining Ork Legions.
- **Guaranteed 2009 Drop & Multiplier Matrix**:
  - **Base**: `2` Blue, `5` Crimson, `2` Green charms + `2` Uncut Gems (Sapphire/Emerald/Ruby) + `2,000–10,000` Coins + `1` Big Bones.
  - **Ring of Wealth**: Guarantees higher gem tier (Uncut Ruby/Diamond) and increases charm quantities (`+2` Blue, `+2` Crimson, `+1` Green).
  - ***Hunt for Surok* Miniquest Completion + Ring of Wealth**: Stacks to boost Bork's daily charm/gem yields (`~7` Blue, `~10` Crimson, `~5` Green charms). *(Note: Varrock Armour 4 Bork teleport & Elite Diary rework were released in 2010 and are excluded.)*

---

#### 6.3.9 Notable 2009 High-Level Monsters & Slayer Benchmarks

| Monster | Era / Req | Combat | HP | Size | Key 2009 Mechanics & Signature Drops |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Abyssal Demon** | 85 Slayer | 124 | 150 | `1x1` | Teleports self or player 1–2 tiles on hit; **Abyssal Whip (`1/512`)**. |
| **Dark Beast** | 90 Slayer (MEP2) | 182 | 220 | `2x2` | Always aggressive (ignores 10m timer); Melee (`17`) + Magic (`8`) if out of melee range; **Dark Bow (`1/512`)**. |
| **Skeletal Wyvern** | 72 Slayer | 140 | 200 | `3x3` | Icy Breath (requires Elemental/Mind/DFS shield; max `50+` unprotected, freezes); **Granite Legs (`1/512`)**, **Draconic Visage (`1/10,000`)**. |
| **Mithril Dragon** | Ancient Cavern (2007) | 304 | 254 | `4x4` | Tri-style (Melee/Ranged/Magic + Dragonfire); **Dragon Full Helm (`1/32,768`)**, **Chewed Bones (`~1/42`)**, **Draconic Visage (`1/10,000`)**. |
| **Barrelchest** | Quest Boss (2007) | 170 | 200 | `3x3` | Drains Prayer by `50%` of damage dealt; knocks back; awards **Barrelchest Anchor** (quest). |
| **Living Rock Creatures** | Sep 2009 (73 Mining) | 120–140 | 120–200 | `2x2` | Protectors & Strikers in Living Rock Caverns; corpses mineable for **Living Minerals** (Rocktail bait). |
| **Kuradal's Dungeon** | Dec 8, 2009 (75+ Slayer) | Varies | Varies | Varies | Task-only dungeon (Abyssal Demons, Dark Beasts, Iron/Steel Dragons, Gargoyles, Hellhounds, Blue Dragons, Greater Demons); drops **Ferocious Ring** (`+4` flat damage bonus inside Kuradal's Dungeon!). |

---

#### 6.3.10 Wilderness Revenants (Normal Worlds — Dec 10, 2007 to Feb 1, 2011)

In December 2009, player-vs-player combat is disabled in the Wilderness on **standard F2P and P2P worlds**; instead, ghostly **Revenants** patrol the **surface Wilderness** (`Levels 1–56`) to replicate PKer danger.
- **World Isolation Invariant:** Revenants spawn **ONLY on standard (`NORMAL_F2P` / `NORMAL_P2P`) worlds**. They MUST NOT spawn on PvP Worlds or Bounty Hunter Worlds.
- **Strict Era Exclusions:** **Forinthry Dungeon** (Revenants were banished underground on **1 Feb 2011**), **Forinthry Bracelet** (Feb 2011), **Bracelet of Ethereum**, **Wilderness Weapons**, and **Revenant Maledictus** (OSRS 2017+) **MUST NOT exist** in Dec 2009.

##### Complete 17-Variant 2009 Revenant Roster (1–99 Hitpoints Scale)
All Revenants carry attributes `UNDEAD` and `GHOST`: **Salve Amulet** (`+15%`) and **Salve Amulet (e)** (`+20%`) boost Melee accuracy and damage against all Revenants, and equipping a **Ghostspeak Amulet** translates their ghostly overhead taunts.

| Revenant Variant | Combat Lvl | HP | Size | World Tier | Max Hit | Food Heals | Special Notes |
|---|---:|---:|---|---|---:|---:|---|
| **Revenant imp** | `7` | `10` | `1x1` | F2P & P2P | `5` | `5` | Lowest-level patrol |
| **Revenant goblin** (4 variants) | `15 / 22 / 30 / 37` | `14 / 20 / 27 / 34` | `1x1` | F2P & P2P | `8–17` | `8–12` | 4 distinct cache NPC IDs |
| **Revenant icefiend** | `45` | `40` | `1x1` | F2P & P2P | `16` | `10` | |
| **Revenant pyrefiend** | `52` | `48` | `1x1` | F2P & P2P | `18` | `10` | |
| **Revenant hobgoblin** | `60` | `62` | `1x1` | F2P & P2P | `20` | `12` | |
| **Revenant vampyre** | `68` | `65` | `1x1` | F2P & P2P | `21` | `12` | |
| **Revenant werewolf** | `75` | `75` | `1x1` | F2P & P2P | `22` | `12` | |
| **Revenant cyclops** | `82` | `90` | `2x2` | F2P & P2P | `24` | `14` | |
| **Revenant hellhound** | `90` | `80` | `2x2` | F2P & P2P | `25` | `14` | |
| **Revenant demon** | `98` | `90` | `2x2` | F2P & P2P | `26` | `15` | Also carries `DEMON` attribute |
| **Revenant ork** | `105` | `105` | `2x2` | F2P & P2P | `28` | `15` | |
| **Revenant dark beast** | `120` | `140` | `3x3` | F2P & P2P | `30` | `16` | |
| **Revenant knight** | `126` | `143` | `1x1` | F2P & P2P | `35` | `18` | Strongest F2P Revenant |
| **Revenant dragon** *(15 Jan 2008)* | **`135`** | **`155`** | **`5x5`** | **P2P Only** | **`38`** | **`20`** | Inflicts **Poison (`6`–`8`)** on Ranged hit; uses ghostly Magic/Ranged/Melee (NOT dragonfire — Antifire/DFS has no effect!) |

##### PKer-Mimic Roaming & Combat State Machine (`5`-Tick Speed)
1. **Wilderness-Bracket Aggression Gate:**
   - Unlike normal NPCs (`2x` combat level rule), a Revenant of level `R` can **only** initiate aggression against a player if `R` lies within the classic Wilderness PvP bracket:
     `PlayerEffectiveCL - WildyLevel <= R <= PlayerEffectiveCL + WildyLevel`
   - Any player may still manually attack any Revenant regardless of bracket. Revenants **ignore** the 10-minute area tolerance timer.
2. **Multi-Region Surface Roaming, Door Phasing & Anti-Safespot Teleport:**
   - Revenants patrol huge Wilderness corridors rather than a tiny `wanderRadius`.
   - **Door/Gate Phasing:** Revenants phase directly through closed non-locked doors and gates (any gate permitting projectile LoS).
   - **Short-Range Blink:** If safespotted behind terrain or if a melee target retreats out of reach, a Revenant has a chance to teleport closer or blink away to reset positioning.
3. **Reactive Tri-Style Switching (`Melee` / `Ranged` / `Magic`, `5` ticks):**
   - Before each attack, the Revenant inspects the target's active **Protection Prayer / Deflect Curse** and **lowest Defence bonus**:
     - Prioritizes styles **not** currently protected by overhead prayers, weighted toward the player's weakest defence.
     - At distance (`2 <= d <= 10`), selects between **Magic** and **Ranged**; at `d_1 == 1`, selects among all **3 styles**.
4. **Teleblock & Ice Freeze Specials:**
   - **Magic Attack:** High-accuracy ghostly blast (AoE `3x3` in multi-way); on hit against an un-teleblocked player, applies **Teleblock** for **`5 minutes` (`500 ticks`)** (**`2.5 minutes` / `250 ticks`** if Protect/Deflect Magic active).
   - **Ranged / Ice Freeze Attack:** Applies an Ice Barrage-style root freezing the target for **`10–15 seconds` (`16–25 ticks`)** with standard `5`-tick post-thaw immunity.
5. **Finite Food-Healing (`<= 50% HP`) & Self-Poison Cure:**
   - Each Revenant spawns with `healsRemaining` (`5..20`, see table) and an internal `healCooldown` (`15 ticks` / `9.0s`).
   - Whenever `0 < hp <= floor(maxHp * 0.50)`, `healsRemaining > 0`, and `healCooldown == 0`, the Revenant consumes `1` heal charge on its combat tick (playing an eat sound/spotanim instead of attacking), restoring **`floor(maxHp * 0.20) + 4` HP** and resetting `healCooldown = 15`.
   - Periodically cures itself of Poison if poisoned. *(Edge case: if killed on the exact tick a heal animation starts, `hp == 0` takes precedence and normal loot drops.)*

##### 2009 Revenant Drop Table Formula (`R`-Number Scaling)
- **F2P Worlds:** Coins (`1` to `~2,000 gp` scaled by combat level) only.
- **P2P Worlds (Post–15 Oct 2008 PvP Equipment Table):**
  Let $G = \max(1, \lfloor \sqrt{\text{combatLevel}} \rfloor) \in [2..11]$ and $R = \lfloor 60{,}000 / G \rfloor$ (e.g., Revenant Dragon `135` → $G = 11$, $R = 5{,}454$; Revenant Imp `7` → $G = 2$, $R = 30{,}000$):
  - **Ancient Artefacts:** Independent `1 / R` rolls across statuettes/artefacts from **Broken Statue Headdress (`5,000 gp`)** up to **Ancient Statuette (`5,000,000 gp`)**.
  - **Ancient Warriors' & Corrupt Equipment:** Rare `~1 / (2R)`–`1 / (5R)` rolls for **Vesta's, Statius's, Zuriel's, Morrigan's** (normal & corrupt) and **Corrupt Dragon** pieces.
  - **Brawling Gloves Sub-Table (`1 / R`):** Rolls 1 of the **13 Brawling Gloves** (`2/15` weight each for Smithing & Hunter; `1/15` weight each for the other 11 skills).

---

## Section 7: Quest Engine, Achievement Diaries, 2009 Minigames, D&Ds, Treasure Trails, World Regions & Transportation Networks

> **Canonical Era Boundary:** December 2009 (RS2 HD ~rev 550–578, up to *The Temple at Senntisten* [3 Dec 2009], *Kuradal's Dungeon* [8 Dec 2009], and *Blood Runs Deep* [15 Dec 2009]; **160 Quests**, **295 Max Quest Points**).
> **Strictly Excluded (2010+):** Lodestone Network (2012), Elite Achievement Diaries (2010), Elite Clue Scrolls & Celtic Knots (Aug 2010), Dragon Defender (Dec 2010), *Nomad's Requiem* (Jan 2010), Conquest (2010), Dominion Tower (2011), Shattered Heart (2010), Troll Invasion (2011), 10x Constitution LP scaling (Mar 2010 — all HP values below use the 1–99 Hitpoints scale).

---

### 7.1 Quest & World-State Engine

#### 7.1.1 Persistent & Volatile Variable Architecture (`Varps`, `Varbits`, `Varcs`)
All quest stages, world morphs, diary progress, minigame states, and unlock flags are driven by a three-tier variable system synchronized between server and client:

| Type | Scope & Persistence | Bit Width | Client Sync Opcode | Primary Use Cases |
| :--- | :--- | :--- | :--- | :--- |
| **Varp** (`varp[id]`) | Player-scoped, persisted to savefile | Signed 32-bit integer (`int32`) | `VARP_SMALL` (1 byte) / `VARP_LARGE` (4 bytes) | Legacy quest stage integers (e.g., `varp[29]` Cook's Assistant), total QP (`varp[101]`), toggle flags, bit-packed containers for Varbits |
| **Varbit** (`varbit[id]`) | Bit-slice `[lsb..msb]` inside a backing `Varp` | `1` to `32` bits (`msb - lsb + 1`) | Server sends backing `Varp`; client extracts `(varp[base] >>> lsb) & ((1 << width) - 1)` | Modern quests (2004–2009), Achievement Diary task bits, Multi-loc / Multi-NPC morph indices, Farming patches, PoH state |
| **Varc** (`varc[id]`) / **Varcstr** | Client-side volatile (not persisted on server) | `int32` / `string` | `VARC_SMALL` / `VARC_LARGE` / `VARC_STR` | UI widget state, temporary chatbox input, minigame HUD counters, cutscene subtitles |

```typescript
interface VarbitDefinition {
  id: number;           // Cache archive 22 (ConfigType.VARBIT)
  baseVarp: number;     // Backing Varp ID
  lsb: number;          // Least significant bit (0..31)
  msb: number;          // Most significant bit (lsb..31)
}

function getVarbit(player: Player, def: VarbitDefinition): number {
  const mask = (1 << (def.msb - def.lsb + 1)) - 1;
  return (player.varps[def.baseVarp] >>> def.lsb) & mask;
}

function setVarbit(player: Player, def: VarbitDefinition, value: number): void {
  const mask = (1 << (def.msb - def.lsb + 1)) - 1;
  const cleared = player.varps[def.baseVarp] & ~(mask << def.lsb);
  player.varps[def.baseVarp] = cleared | ((value & mask) << def.lsb);
  syncVarpToClient(player, def.baseVarp);
}
```

#### 7.1.2 Per-Player World Morphing (Multi-Loc & Multi-NPC Transmogrification)
The RS2 engine renders **different objects or NPCs on the exact same map tile per player** without instancing the region, using cache definitions (`LocType` / `NpcType`) that reference a `varbitId` or `varpId` and a `transforms[]` array:

```typescript
interface MultiTransformDef {
  id: number;               // Base Loc or NPC ID placed on map
  varbitId: number;         // -1 if using varpId
  varpId: number;           // -1 if using varbitId
  transforms: number[];     // Index = var value; -1 = invisible/non-existent
  defaultTransform: number; // Fallback when value >= transforms.length (-1 = hidden)
}
```

- **Resolution Rule:** Both server (for collision/interaction validation) and client (for rendering/right-click menu options) evaluate `idx = varbitId != -1 ? getVarbit(player, varbitId) : player.varps[varpId]`, then resolve `resolvedId = (idx >= 0 && idx < transforms.length) ? transforms[idx] : defaultTransform`.
- **Canonical Examples:**
  - *Quest progression obstacles:* Bridges repaired, doors unlocked (e.g., *Priest in Peril* temple gate, *Monkey Madness* glider, *The Temple at Senntisten* Zarosian Altar restoration).
  - *Farming patches & Construction hotspots:* Single base loc ID per patch morphs across growth stages / weeds / diseased / dead states via Varbit.
  - *NPC state changes:* Zanik following/waiting, Lumbridge Guide, Evil Bob, Achievement Diary NPC dialogue options, hidden quest bosses appearing only at specific stages.
  - **Collision invariant:** Server pathfinding and interaction checks MUST resolve the per-player `LocType` if `loc.transforms` is non-null, so a player with a cleared rubble pile can walk through while another player is blocked.

#### 7.1.3 Dialogue & Cutscene Scripting Engine
Dialogue runs as a suspendable coroutine (`Player.activeDialogue`) that pauses execution on client resume packets (`RESUME_PAUSEBUTTON`, `RESUME_COUNTDIALOG`, `RESUME_NAMEDIALOG`, `RESUME_OBJDIALOG`). Moving, entering combat, or receiving a non-modal interruption cancels the dialogue.

##### Standard Dialogue Widgets
| Widget Type | Parameters | Client Behavior |
| :--- | :--- | :--- |
| **NPC / Player Chat** | `entityId` (or self), `headAnimId` (expressions: `HAPPY=9847`, `CALM=9803`, `ANGRY=9785`, `SAD=9760`, `SHOCKED=9750`, `EVIL_LAUGH=9842`), `lines[1..4]` | Renders animated 3D chathead in chatbox, "Click here to continue" |
| **Option Tree** | `title`, `options[2..5]` | Renders 2–5 clickable options (keyboard `1`–`5` supported in 2009); returns 1-based choice index |
| **Item-Show / Double-Item** | `itemId1`, `itemZoom1`, `[itemId2]`, `lines[1..4]` | Displays 3D item model(s) alongside text (e.g., quest item receipt, clue scroll hint) |
| **Statement Box** | `lines[1..5]`, `noContinue?: boolean` | Centered narrative text with optional pause lock |

##### Cutscene Controller (Instanced + Camera Splines)
Cutscenes execute via a server-managed script state machine (`CutsceneSession`):
1. **Fade-to-Black Transition:** Opens overlay interface (`fadeOut` -> hold -> `fadeIn`) while teleporting player to a dynamically constructed `MapRegion` instance (`BUILD_DYNAMIC_REGION` packet copying 8×8 map chunks from template coordinates into private `(x, y)` space) or locking player movement (`lockPlayer(true)`).
2. **Camera Control Packets:**
   - `CAM_LOOKAT(localX, localY, height, speed, accel)`: Directs camera target to tile/elevation.
   - `CAM_MOVETO(localX, localY, height, speed, accel)`: Smoothly interpolates camera position along spline to target coordinates.
   - `CAM_SHAKE(type, jitter, amplitude, frequency)`: Screen shake (e.g., explosions, boss arrivals, *While Guthix Sleeps* / *Temple at Senntisten*).
   - `CAM_RESET()`: Restores normal player-follow camera.
3. **Instanced Actors:** Cutscene spawns non-persistent `CutsceneNpc` actors with scripted waypoints, animations, `forceChat`, projectiles, and spotanims (`SpotAnim`). On completion or disconnect, the dynamic region is freed, player is restored to pre-cutscene coordinates, and quest Varbit advances atomically.

#### 7.1.4 Quest Definition Schema
```typescript
interface QuestDefinition {
  id: number;
  name: string;
  members: boolean;
  difficulty: 'Novice' | 'Intermediate' | 'Experienced' | 'Master' | 'Grandmaster';
  length: 'Short' | 'Medium' | 'Long' | 'Very Long';
  questPoints: number;
  stateVar: { type: 'varp' | 'varbit'; id: number; startValue: number; completeValue: number };
  prerequisites: {
    quests: number[];                       // Required completed quest IDs
    skills: Array<{ skill: SkillId; level: number; boostable: boolean }>;
    minQuestPoints?: number;
    kudos?: number;                         // e.g., 125 Varrock Museum Kudos for Temple at Senntisten
    miniquests?: string[];                  // e.g., Barcrawl, Mage Arena
  };
  journalEntries: Array<{
    minStage: number;
    strikeAtStage?: number;                 // Renders with <str>...</str> once player reaches strikeAtStage
    text: string | ((p: Player) => string); // Dynamic player-specific variables (e.g., items left to collect)
  }>;
  rewards: {
    questPoints: number;
    xp: Array<{ skill: SkillId; amount: number }>;
    items: Array<{ itemId: number; qty: number }>;
    unlockFlags: string[];                  // Spellbooks, areas, prayers, gear equip permissions
    scrollIconItemId: number;               // 3D item displayed on Quest Complete scroll
  };
}
```
- **Quest List Color Coding:** Red (`stage == 0`), Yellow (`0 < stage < completeValue`), Green (`stage >= completeValue`). Driven automatically on the Quest Tab client script from the quest's `stateVar`.

#### 7.1.5 Landmark 2009 Quest Unlocks Matrix
As of December 2009 (**160 Quests**, **295 Max QP**), the following quests gate major mechanical systems:

| Quest (Release) | Core Prerequisites | Exact Mechanical Unlocks |
| :--- | :--- | :--- |
| **Druidic Ritual** (2002) | None | Unlocks **Herblore** skill (0 -> 250 XP, Lv 3) |
| **Wolf Whistle** (Jan 2008) | None | Unlocks **Summoning** skill (0 -> 276 XP, Lv 4) & Pikkupstix's obelisk/shop |
| **Rune Mysteries** (2001) | None | Unlocks **Runecrafting** skill & Rune Essence mine teleport |
| **Priest in Peril** (2001) | None | Unlocks **Morytania** region (Canifis, Barrows, Slayer Tower, Port Phasmatys) |
| **Lost City** (2002) | 31 Craft, 36 WC | Unlocks **Zanaris**, Dragon Dagger & Dragon Longsword equip |
| **Heroes' Quest** (2002) | 55 QP, Shield of Arrav, Lost City, Merlin's Crystal, Dragon Slayer | Unlocks **Heroes' Guild**, Fountain of Heroes (recharges Amulet of Glory to 4), Dragon Battleaxe & Dragon Mace |
| **Legends' Quest** (2003) | 107 QP, Family Crest, Heroes', Shilo Village, Underground Pass, Waterfall | Unlocks **Legends' Guild**, Cape of Legends, Charge Dragonstone Jewellery, Kharazi Jungle |
| **Monkey Madness** (2004) | Grand Tree, Tree Gnome Village | Unlocks **Dragon Scimitar** equip, Ape Atoll, Greegrees |
| **Desert Treasure** (2005) | 53 Thiev, 50 FM/Magic, Dig Site, Temple of Ikov, Tourist Trap, Troll Stronghold, Priest in Peril, Waterfall | Unlocks **Ancient Magicks** spellbook (Ice Barrage, Blood Barrage, Smoke/Shadow) & Pyramid altar |
| **Lunar Diplomacy** (2006) | 61 Craft, 40 Def, 49 FM, 5 Herb, 65 Magic, 60 Mine, 55 WC, Fremennik Trials, Lost City, Rune Mysteries, Shilo Village | Unlocks **Lunar Spellbook** (Vengeance, Cure Me, Superglass Make, Humidify, NPC Contact) & Lunar Isle |
| **Dream Mentor** (2007) | 85 Combat, Lunar Diplomacy, Eadgar's Ruse | Unlocks 7 additional Lunar spells (String Jewellery, Plank Make, Stat Spy, Dream, Humidify, Hunter Kit, Monster Examine) |
| **Fairytale II – Cure a Queen** (2006) | Started only (full reqs: 40 Thiev, 49 Farm, 57 Herb, Fairytale I) | Unlocks **Fairy Ring** transportation network (requires Dramen or Lunar staff in 2009) |
| **Tree Gnome Village / The Grand Tree** (2002) | None / 25 Agil | Unlocks **Spirit Tree** network & **Gnome Glider** network |
| **Recipe for Disaster** (2006) | 175 QP, 70 Cooking, Desert Treasure, Monkey Madness, Legends', etc. (8 subquests) | Unlocks **Culinaromancer's Chest** -> Bronze through **Barrows Gloves** (+12 all Attack/Def/Str) |
| **King's Ransom + Knight Waves** (2007) | 45 Magic, 65 Def, 60/70 Prayer, Black Knights' Fortress, Holy Grail, Murder Mystery, One Small Favour | Unlocks **Chivalry** (60 Prayer) & **Piety** (70 Prayer) |
| **Death Plateau + Troll Stronghold** (2002) | 15 Agil, 30 Thiev | Unlocks **God Wars Dungeon** access (with 60 Str or 60 Agil) & Climbing Boots |
| **Regicide / Roving Elves / Mourning's Ends Pt I–II / Within the Light** (2004–Oct 2009) | Up to 75 Agil, 69 Fletch, 70 WC, 65 Range | Unlocks **Tirannwn**, **Dragon Halberd**, **Crystal Bow / Crystal Shield**, **Death Altar**, **Temple of Light** |
| **Smoking Kills** (Jun 2008) | 35 Slayer, 25 Craft, 85 Combat, Icthlarin's Little Helper, Restless Ghost | Unlocks **Slayer Points** reward system, **Slayer Helmet**, **Slayer Ring**, Pollnivneach Slayer Dungeon |
| **While Guthix Sleeps** (Nov 2008) | **270 QP**, 65 Def/Farm/Herb/Magic, 75 Thiev, 23 Summ, Defender of Varrock, Path of Glouphrie, etc. | Unlocks **Tormented Demons** (Dragon Claws, Ruined Dragon Armour Lump/Slice/Shard -> **Dragon Platebody**), 4×100k XP lamps |
| **Forgiveness of a Chaos Dwarf** (Sep 2009) | 61 Hunter, 61 FM, 61 Str, Between a Rock, Forgettable Tale | Unlocks **Chaos Dwarf Battlefield** (**Dragon Pickaxe**, Hand Cannon) |
| **The Temple at Senntisten** (Dec 3, 2009) | 50 Prayer, 125 Museum Kudos, Desert Treasure, Devious Minds, Curse of Arrav | Unlocks **Ancient Curses** prayer book (Turmoil [95], Soul Split [92], Deflect Curses [65–71], Leech Curses [74–80], Berserker [59]) & Zarosian Altar |
| **Kuradal's Dungeon** (Dec 8, 2009) | 110 Combat, 75 Slayer (no quest; Barbarian Training for Ferocious Ring) | Unlocks **Kuradal** (highest 2009 Slayer Master) & **Ferocious Ring** (+4 max hit in dungeon) |
| **Blood Runs Deep** (Dec 15, 2009) | 75 Atk/Str/Slayer, 65 Craft, Dream Mentor, Glorious Memories, Horror from the Deep | Unlocks **Balmung** (anti-Dagannoth axe), 3×150k combat XP, Dagannoth Sentinel cave |

#### 7.1.6 New Player Onboarding (Dec 2009): *Unstable Foundations* & Advisor System
- **Release:** **17 September 2009** (replaced *Learning the Ropes*, which had replaced Tutorial Island in 2008).
- **Flow:** New characters spawn in an instanced **Tutorial Cellar** beneath **Roddeck's** house in Lumbridge alongside **Sir Vant** fighting a three-headed/renegade dragon. Players complete guided steps covering Mining/Smithing, Cooking, Woodcutting/Firemaking, and Combat, then exit into Lumbridge Courtyard with **Advisor Roddeck (`?` minimap button)** unlocked for contextual skill/quest hints. *(Note: Tutorial Island is not active in Dec 2009.)*

---

### 7.2 Achievement Diaries (2009 Roster: 7 Regions, Easy / Medium / Hard Only)

> **Era Rule:** In December 2009, exactly **7 Achievement Diaries** exist (Karamja, Varrock, Lumbridge/Draynor, Falador, Fremennik, Seers' Village, and **Ardougne** [released 20 Oct 2009]), each with **3 tiers**. **NO Elite Diaries** exist (Elite tasks were released in 2010). Note that Lumbridge/Draynor is F2P and uses **Beginner / Easy / Medium** for its 3 tiers (Explorer's Ring 1/2/3).

#### 7.2.1 Task Verification Engine
- Every task is backed by a 1-bit `Varbit` (`0 = incomplete`, `1 = complete`).
- Server hooks trigger verification on event completion (e.g., `onCraft`, `onKillNpc`, `onTeleport`, `onShopBuy`, `onAgilityObstacle`) checking `player.inArea(diaryArea)` and `taskRequirements`.
- Completing all tasks in Tier `N` unlocks the reward claim from the tier's Taskmaster NPC; tiers must be claimed sequentially (`1 -> 2 -> 3`). Reclaiming lost reward items is free from the respective Taskmaster.

#### 7.2.2 Complete 2009 Achievement Diary & Reward Matrix

| Diary (Release) | Tiers (Dec 2009) | Taskmasters (T1 / T2 / T3) | Reward Item (Slot) | Exact Mechanical Perks (Cumulative up to Tier 3 in Dec 2009) |
| :--- | :--- | :--- | :--- | :--- |
| **Karamja** (May 2007) | Easy, Medium, Hard | Pirate Jackie the Fruit / Kaleb Paramaya / Jungle Forester | **Karamja Gloves 1–3** (Hands) | **T1:** Half-price boat fares (15 gp Brimhaven–Ardougne / Musa Point–Port Sarim); Karamja shop discounts (TzHaar, Musa Point, Brimhaven). **T2:** +10% Agility XP from Brimhaven Agility Arena tickets (worn); access to Shilo Village underground gem mine (requires T3 to tele). **T3:** **Unlimited teleport to Shilo Village underground Gem Mine**; Jiminua's Jungle Store & Karamja General Store discounts. *XP Lamps:* 1k / 5k / 10k. |
| **Varrock** (Sep 2007) | Easy, Medium, Hard | Rat Burgiss / Reldo / Vannaka | **Varrock Armour 1–3** (Body; Steel Plate stats) | **T1:** 10% chance to mine 2 ores up to Coal; 10% chance to smelt 2 bars at Edgeville furnace up to Steel; 16 discounted battlestaves/day from Naff (7k gp each); toggle Varrock Teleport to Grand Exchange; improved Skull Sceptre part drops. **T2:** Double ore/smelt extended to **Mithril**; 32 battlestaves/day. **T3:** Double ore/smelt extended to **Adamantite**; 64 battlestaves/day; enter Cooks' Guild without Chef's Hat & **access Cooks' Guild bank**. *XP Lamps:* 1k / 5k / 10k. *(Note: Bork double-drops & 1/day Bork tele were 2010 VA4).* |
| **Lumbridge / Draynor** (Jul 2008, **F2P**) | Beginner, Easy, Medium | Explorer Jack / Bob / Ned | **Explorer's Ring 1–3** (Ring; +1 Prayer) | **T1:** 30×/day **Low Level Alchemy** (no runes); 1×/day 50% run energy restore; 10% chance of bonus elemental runes (Air/Water/Earth/Fire) when Runecrafting. **T2:** 2×/day 50% run energy restore. **T3:** **3×/day 50% run energy restore**; **Unlimited Cabbage-port** to Falador Farm cabbage patch (south of Falador). *XP Lamps:* 500 / 1k / 1.5k (or 1k/1.5k/2.5k). *(Note: High Alch / Ring 4 was 2010).* |
| **Falador** (Dec 2008) | Easy, Medium, Hard | Redbeard Frank / Chemist / White Knight (Squire Asrol) | **Falador Shield 1–3** (Shield; +5 Prayer at T3) | **T1:** 1×/day **25% Prayer restore**; White Knight shop discounts. **T2:** 1×/day **50% Prayer restore**; +10% Farming XP at Falador Park tree patch; Wyson gives extra mole parts. **T3:** 1×/day **100% Prayer restore**; **Giant Mole locator arrow** inside Mole Lair. *XP Lamps:* 1k / 5k / 10k. |
| **Fremennik** (Dec 2008) | Easy, Medium, Hard | Council Workman / Yrsa / Advisor Ghrim | **Fremennik Sea Boots 1–3** (Feet) | **T1:** **Peer the Seer acts as bank deposit box** without Ring of Charos; cheaper charter/boat fares; Fossegrimen grants +1 extra charge on Enchanted Lyre. **T2:** 1×/day free Enchanted Lyre teleport (no charge consumed); broken pier shortcut between Miscellania & Etceteria; faster Miscellania approval gain; Lyre can tele to Waterbirth Island. **T3:** **2×/day free Lyre teleports** & teleports to **Neitiznot / Jatizso**; Skulgrimen trades Suqah hide 1:1 for Suqah teeth; +1 extra Lyre charge (up to 4 with Manta Ray/Sea Turtle). *XP Lamps:* 1k / 5k / 10k. |
| **Seers' Village** (Jan 2009; buffed Feb 2009) | Easy, Medium, Hard | Any Seer / Stankers / Sir Kay | **Seers' Headband 1–3** (Head) | **T1:** Extra normal log chance; 30 free noted flax/day from Geoffrey; Coal Trucks hold 140 coal; acts as inextinguishable light source (in inv/worn). **T2:** +10 Woodcutting XP per Maple log (110 vs 100); 60 flax/day; Coal Trucks hold 168 coal; faster spinning at Seers' wheel. **T3:** **120 free noted flax/day**; **33% faster Seers' spinning wheel** (1.2s/bowstring); **Coal Trucks hold 196 coal**; **Camelot Teleport toggle** to Seers' Village center; +20 Prayer boost at Seers' altar; Thormac mystic staff enchant 27k (down from 40k); **Enhanced Excalibur** from Lady of the Lake (+38 Stab, +47 Slash, +45 Str; 100% Spec = +15% Def & heals **20 HP** [4 HP × 5 pulses over 12s]). *XP Lamps:* 1k / 5k / 10k. |
| **Ardougne** (20 Oct 2009) | Easy, Medium, Hard | Doctor Orbon / Town Crier / Aleck | **Ardougne Cloak 1–3** (Cape; Stab/Magic/Prayer stats) | **T1:** Unlimited teleport to **Ardougne Monastery**; 2× Death Runes (200) when trading cats to West Ardougne citizens; 10% reduced chance of failing pickpocketing/stalls in Ardougne. **T2:** **1×/day** teleport to **Ardougne Farming Patch**; 100 free Pure Essence/day from Wizard Cromperty; +10% pickpocketing success in Ardougne; Ring of Life triggers at Ardougne if configured. **T3:** **2×/day** (or unlimited post-rework) Ardougne Farming Patch teleport; **+10% global** pickpocketing & chest-stealing success anywhere in RuneScape; 150 Pure Essence/day from Cromperty; Watchtower Teleport toggle to Yanille center; 10s PvP immunity after East Ardougne Wilderness lever; improved Rune/Herblore/Farming perks in Kandarin. *XP Lamps:* 1k / 5k / 10k. *(Note: Ardougne Cloak 4 / Elite & Bert's auto-sand were 2010).* |

---

### 7.3 2009 Minigame State Machines & Reward Systems

#### 7.3.1 Soul Wars (Released 10 Feb 2009)
- **Access:** Portal in Edgeville -> Nomad's island (P2P, Safe PvP).
- **Teams & Lobby:** 2 teams — **Blue (Avatar of Creation)** vs **Red (Avatar of Destruction)**; 3 waiting areas (Blue, Red, Guthix balance portal).
- **Match Loop:**
  - `LOBBY` (3 min post-game / min players) -> `ACTIVE` (**20 minutes**) -> `END` (score tally, Zeal payout, teleport to lobby).
  - Late-join penalty: Entering a match past the 10-minute midpoint awards **0 Zeal**.
- **Core Entities & Mechanics:**
  - **Avatars:** Combat Lv 525, **1,000 HP** (1–99 scale; or 100% bar), starts at **Slayer Level 100** (invulnerable to all players). Only players with `Slayer >= Avatar.slayerLevel` can damage the enemy Avatar.
  - **Soul Obelisk (Center):** Capturable territory (team with more players inside radius fills capture bar). Controlling team sacrifices **Soul Fragments** (dropped by Pyrefiends [1, Lv 30 Slay] and Jellies [2, Lv 52 Slay]; also dropped on player death) -> **-1 enemy Avatar Slayer level per fragment** (down to 0).
  - **2 Graveyards (East & West):** Capturable respawn territories. Dying transforms player into a **Ghost for 15 seconds** at nearest owned graveyard (or home base). Burying enemy player **Bones** inside a controlled graveyard has a chance to **restore +1 friendly Avatar Slayer level** and restores player Prayer/Activity. Capturing a graveyard also heals friendly Avatar / damages enemy Avatar slightly.
  - **Supplies:** Base tables provide **Bandages** (heals 10% max HP, cures poison, +50% run energy), **Barricades** (max 10/team), **Explosive Potions** (destroys barricades / 15 dmg on drop).
  - **Activity Bar:** Decays continuously; refilled by PvP combat, using bandages on teammates, capturing territories, burying bones, or sacrificing fragments. Hitting `0%` kicks player from match with **0 Zeal**.
- **Victory & Rewards:**
  - **Win Condition:** Most enemy Avatar kills (tiebreaker: lowest remaining enemy Avatar HP -> most fragments sacrificed).
  - **Zeal Payout:** **Win = 3 Zeal**, **Draw = 2 Zeal**, **Loss = 1 Zeal**.
  - **Zeal Shop (Nomad):**
    - **Combat XP:** Formula per Zeal (no boosts apply; 10% bonus when spending 100 Zeal at once):
      - `Atk / Str / Def / HP`: `floor(Level² / 600) * 525` (max 8,400 XP/Zeal at 99)
      - `Ranged / Magic`: `floor(Level² / 600) * 480`
      - `Prayer`: `floor(Level² / 600) * 270`
      - `Slayer`: `floor(Level² / 600) * 230` (approx. half melee)
    - **Charms:** Gold / Green / Crimson / Blue charm packs.
    - **Slayer Pets (requires Slayer trophy head + Slayer level + Zeal):** Abyssal Minion, Creeping Hand, Minitrice, Baby Basilisk, Baby Kurask, TzRek-Jad (added later; 2009 had the 5 Slayer pets).
    - **Gamble:** 2 Zeal for random herbs/ores/runes/seeds.

#### 7.3.2 Castle Wars
- **Access:** South-west of Yanille (Ring of Dueling tele). P2P, Safe PvP, 20-minute CTF.
- **Teams:** **Saradomin (Blue)** vs **Zamorak (Red)** (plus Guthix balance portal). Capes/hoods forced into slot; no capes/helms allowed into portal.
- **State Machine & Mechanics:**
  - **Flag Capture:** Grab enemy Standard from top floor of enemy castle -> return to own castle's standard stand -> `+1` point. Carrying flag unequips weapon/shield. Dropping or dying drops flag on ground (clickable to return by defenders or pick up by attackers; auto-returns after 5 min).
  - **Base & Underground Mechanics:**
    - **Barricades:** Max **10 active per team**; block movement (not projectiles/spells). Destroyed by Tinderbox (burns) or Explosive Potions (instant).
    - **Explosive Potions:** Instant barricade destroy; destroys enemy Catapult; triggers **Underground Rockfalls** (deals heavy AoE damage & collapses tunnel; cleared with Pickaxe).
    - **Bandages:** Heal 10% HP (15% with Castle Wars Bracelet), cure poison, restore 30% run energy. Can be used on teammates.
    - **Catapult:** Built/repaired with Toolkit; fires at targeted map coordinates for AoE damage; destroyed with Tinderbox/Explosives.
    - **Stepping Stones, Main Doors (200 HP, repairable with Toolkit, breachable with Battering Ram), Side Doors (lockpickable).**
- **Rewards (Castle Wars Tickets):**
  - **Payout:** Win = **2 Tickets** (Draw = 1 Ticket [2 if 0–0], Loss = 0 Tickets).
  - **Shop (Lanthus):** Red/White/Gold Decorative Melee Armour (Iron/Steel/Adamant stats), Hoods, Cloaks, Banners.

#### 7.3.3 Pest Control
- **Access:** Void Knights' Outpost (ferry from Port Sarim). P2P, Safe PvM co-op.
- **3 Lander Boats:**
  - **Novice:** Combat 40+, **2 Commendations**/win, Portals 200 HP, Void Knight 200 HP.
  - **Intermediate:** Combat 70+, **3 Commendations**/win, Portals 250 HP, Void Knight 250 HP.
  - **Veteran:** Combat 100+, **4 Commendations**/win, Portals 250 HP, Void Knight 250 HP.
  - *Capacity:* 5–25 players per boat; 5-minute launch timer (priority queue if full).
- **Match State Machine (Max 20 min):**
  - **4 Portals:** West (Purple, Lv 174), East (Blue, Lv 174), South-East (Yellow, Lv 174), South-West (Red, Lv 174). All start **Shielded**.
  - **Shield Drop Schedule:** 1st shield drops at `t = 15s`, 2nd at `t = 45s`, 3rd at `t = 75s`, 4th at `t = 105s` (random permutation). Destroying a portal heals the Void Knight by **+50 HP**.
  - **Portal Weaknesses:** Purple (Ranged), Blue (Magic), Yellow (Slash/Stab), Red (Crush).
  - **Pests:** Shifters (teleport to Void Knight), Spinners (heal portals — kill priority!), Torchers/Defilers (ranged/magic), Ravagers (destroy barricades/gates), Splatters (explode on death), Brawlers (block pathing).
  - **Activity Bar:** Must deal at least **50 damage** (or repair gates) to maintain green activity bar; dropping to 0 forfeits Commendations.
- **Rewards (Void Knights' Exchange):**
  - **XP:** Combat skills (1/10/100 pts; 10% bonus at 100 pts).
  - **Void Knight Equipment** (42 Atk/Str/Def/HP/Range/Magic, 22 Prayer):
    - Top (250 pts), Robe (250 pts), Gloves (150 pts), Mace (250 pts), Helms: **Melee / Ranger / Mage** (200 pts each).
    - **Full Set Bonuses (Helm + Top + Robe + Gloves):**
      - **Void Melee:** `+10%` Melee Accuracy & `+10%` Melee Damage.
      - **Void Ranged:** `+10%` Ranged Accuracy & `+10%` Ranged Damage (in 2009 RS2, +10% accuracy and +10% damage; Note: Elite Void was 2010 *The Void Stares Back* — **EXCLUDED**).
      - **Void Magic:** `+30%` Magic Accuracy.

#### 7.3.4 Barbarian Assault
- **Access:** Barbarian Outpost (Games Necklace). P2P, Safe 5-player co-op, 10 Waves (Waves 1–9 + Wave 10 Penance Queen).
- **4 Roles (5 players — one role doubled, usually Attacker or Healer):**
  - **Attacker:** Kills Penance Fighters & Rangers using the **called combat style** (Aggressive/Accurate/Controlled/Defensive or Wind/Water/Earth/Fire spells or Bullet/Field/Blunt/Barbed arrows).
  - **Defender:** Lures Penance Runners to East/West traps using **called bait** (Tofu, Crackers, Worms); repairs traps with Hammer & Logs.
  - **Collector:** Picks up **called egg color** (Red, Green, Blue) dropped by dead Penance and loads Egg Hopper for cannon.
  - **Healer:** Poisons Penance Healers using **called poisoned food** (Tofu, Worms, Meat) and heals teammates with Vial from Healer Spring.
- **30-Second Callout Swap Loop:**
  - Every **30 seconds** (50 ticks), each player's Horn interface receives a new icon indicating what their paired role must use (`Attacker <-> Collector`, `Defender <-> Healer`).
  - Players MUST right-click their Horn to call the new style to their partner. Using the **wrong style/bait/egg/food** inflicts a **point penalty** (`-2` to `-5` Honour points) and deals 0 damage/fails action.
- **Wave 10 (Penance Queen) Omega Egg Assembly Pipeline:**
  1. Kill all regular Penance -> Queen spawns.
  2. Collector picks up **Yellow Eggs** -> uses on Healer -> Healer dips in Poison Crater -> uses on Attacker -> Attacker spikes with Penance Spikes -> uses on Defender -> Defender dips in Lava Crater -> returns **Omega Egg** to Collector -> loads Egg Hopper -> fire cannon (8 hits to kill Queen).
- **Honour Points & Rewards:**
  - Role points awarded per wave (minus penalties for wrong calls, escaped runners, team deaths); upgrading Role Levels (1–5) improves role stats/horn healing/egg capacity.
  - **Key Rewards:** **Fighter Torso** (+4 Str, 375 pts each role + Queen kill), **Penance Gloves** (-4.5 kg weight reduction), **Fighter/Ranger/Healer/Runner Hats**, **Penance Skirt**, **High Gamble** (500 pts any role -> random loot, Dragon Chainbody [1/16,000]).

#### 7.3.5 Stealing Creation (Released 11 Nov 2008)
- **Access:** Gamers' Grotto / Wilderness edge (north of Falador, Games Necklace). P2P, Safe PvP/Skilling, **20-minute** matches, 2 teams (Red vs Blue).
- **Map & Resource Mechanics:**
  - Procedurally assembled 8×8 grid of 8×8-tile regions containing Sacred Clay nodes (**Classes 1–5**), Kilns, Fog clouds (stealth — hides players outside fog), and Agility Barriers.
  - **Sacred Clay Classes:** Class 1 (Lv 1), Class 2 (Lv 20), Class 3 (Lv 40), Class 4 (Lv 60), Class 5 (Lv 80). Gathered via Mining (rocks), Woodcutting (trees), Fishing (pools), Hunter (swarms), or hand-collected (Class 1 fragments).
  - **Creation Kiln:** Processes raw clay into Class 1–5 tools, weapons, armour, food (Cooking), potions (Herblore), runes (Runecrafting), and Summoning familiars (Beasts of Burden to haul clay).
  - **PvP & Pickpocketing:** Players can attack enemies to loot carried clay/gear, or **Pickpocket** enemies (Thieving level vs target's Thieving + 20) to steal clay directly without killing.
  - **Scoring:** `15 pts × Class` for gathering, processing, and depositing at base barrier (plus combat/healing points).
- **Reward Point Conversion & 2x XP Tools (Dec 2008 Rework — Active in 2009):**
  - Score converts to Reward Points: `1 pt per 1,000 score` up to 20 pts (20k score), then logarithmic scaling up to 26 pts (146k+ score).
  - **Sacred Clay Equipment & Tools (20 pts each; requires Lv 50 in skill):**
    - **Morphic / Proto-Tool (20 pts):** Player chooses exact tool (Pickaxe, Hatchet, Harpoon, Butterfly Net, Hammer, Needle, Fletching Knife). Grants **2× XP** while used until **24,450 bonus XP** is consumed (degrades gradually by XP gained; recharged for 20 pts).
    - **Volatile Clay Tool (20 pts):** Transforms into a **random** tool; grants **2× XP** up to **29,340 bonus XP** (+20% more than Morphic). Re-morphing loses 10% XP per shift.
    - **Sacred Clay Combat Gear (20–30 pts/piece):** Switchable between Melee/Ranged/Magic forms; grants **2× combat XP** up to **24,450 bonus XP** per piece (except shield).

#### 7.3.6 Mobilising Armies (Released 8 Jul 2009)
- **Access:** South of Feldip Hills / west of Oo'glog (Ring of Dueling, Spirit Tree, Lv 10 Standard Teleport). P2P, 4-player RTS minigame.
- **Economy & Squads:**
  - Trade surplus commodities (crafted jewellery, fletched bows, etc.) at the Command Centre for **Investment Credits**.
  - Hire up to **10 Squads** (Light [fast, weak] vs Heavy [slow, strong]) across the **Combat Triangle**: **Dwarves (Melee)** > **Goblins (Ranged)** > **Elves (Magic)** > **Dwarves**.
  - Equip up to **5 Special Units** (Gliders, Exploding Chinchompas, Cannons, Barricades, Distractors, Repair Kits, Locusts).
- **4 Scenarios (30-min cap, 4 players):**
  1. **Conflict (Rank 0+):** Free-for-all elimination; last commander standing wins.
  2. **Siege (after 1 Conflict):** First to breach one of the 4 central castle walls (direct squad assault or build Catapult from shipwreck parts + fire rocks).
  3. **Hoard (after 1 Siege):** Dragon's volcano; first to gather **100,000 gold** from caves and ferry back to boat (or eliminate all rivals).
  4. **Rescue (after 1 Hoard):** Locate and extract trapped survivors across hazard terrain.
- **Rank & Reward Credits:**
  - **Rank:** `+2` for 1st place; `+1` for 2nd–4th **if** player survives `>= 4 minutes` and issues `>= 10 commands`.
  - **Reward Credits:** Based on wagered Investment Credits, survival time, and enemy squads killed.
- **Officers' Tower Rewards & Ring Imbuing (Added Jul–Aug 2009):**
  - Quest Kits (multi-tool storage), Resource Locators (Bronze–Rune, teleports to ore/tree nodes), Spoils of War, Commander Titles.
  - **Ring Imbuing (Lord Marshal Brogan, Rank 300+ required for top tier):**

| Base Ring | Min Rank | Reward Credits | Imbued Stats (2009 Pre-EoC Scale) |
| :--- | :--- | :--- | :--- |
| **Onyx Ring (i)** | 300 | 144,100 | **+6** all Attack (Stab/Slash/Crush/Magic/Ranged), **+6** all Defence |
| **Berserker Ring (i)** | 300 | 205,900 | **+8 Strength**, +8 Crush Defence (double base +4) |
| **Archers' Ring (i)** | 300 | 205,900 | **+8 Ranged Attack**, +8 Ranged Defence |
| **Seers' Ring (i)** | 300 | 205,900 | **+8 Magic Attack**, +8 Magic Defence |
| **Warrior Ring (i)** | 300 | 205,900 | **+8 Slash Attack**, +8 Slash Defence |
| **Dragonstone Ring (i)** | 200 | 141,300 | +4 all Attack & Defence |
| **Lunar Ring (i)** | 200 | 123,700 | +4 Magic Attack & Defence |
| **Diamond / Ruby / Emerald / Sapphire (i)** | 100 | 74,600–89,600 | +1 to +3 all Attack & Defence |

#### 7.3.7 Fist of Guthix (Released 9 Apr 2008)
- **Access:** Wilderness volcano north of Varrock (F2P & P2P, Safe 1v1 PvP, max 250 players/world).
- **2-Round Match State Machine:**
  - Players alternate roles: **Hunted** vs **Hunter** (2 rounds, max 15 min/round).
  - **Hunted:** Picks up **Stone of Power** from dispenser (unequips weapon/shield), accumulates **Charges** every 3 seconds (max **5,000 charges** ends round early).
    - **Spatial Charge Rate:** Highest at **Centre** ("Fist of Guthix", ~3–4× edge rate), lowest at **Outer Edge** (~1 charge/sec). Wielding the Stone deals periodic self-damage (higher inside portal houses).
    - **Evasion Tools:** 1-use **Tele-Orb** (teleports to centre), 8 **Portal Houses** (breaks line of sight / random exit), Bandages (5 provided).
  - **Hunter:** Tracks Hunted via arrow/radar; kills Hunted to end round immediately.
- **Victory & Rewards (Reggie's Shop):**
  - Winner = highest total charges across both rounds. Awards **Rating** (500+ for Hiscores) and **FoG Tokens** (Win: 2–25+ based on charges; Loss: 1 token if both >1,000 charges; Forfeit: 0).
  - **Degradable Equipment (tradeable ONLY when fully uncharged; recharged by Reggie for 10% token cost):**
    - **Battle Robes (P2P, 50 Magic/Def):** Top (400), Bottom (300), Hood (200) — chance to save runes on combat spells.
    - **Druidic Mage Robes (P2P, 35 Magic/Def)** & **Combat Robes (F2P, 20 Magic/Def)**.
    - **Spiked Shields (F2P/P2P):** Rune Berserker Shield (200 tokens, +4 Str, degradable), Adamant/Rune Gauntlets, Dragonhide Coifs.
  - **Crumble-to-Dust Skill Gloves (Untradeable, non-rechargeable):**
    - **Runecrafting Gloves (Air/Water/Earth — 75 tokens):** 2× RC XP for 1,000 essence.
    - **Fishing Gloves (Swordfish/Shark — 75–200 tokens):** +100 XP/catch for 1,000 fish.
    - **Herb Gloves (Irit/Avantoe/Kwuarm/Cadantine — 75–200 tokens):** 50% chance next herb drop is that herb (100 procs).
    - **Dragon Slayer Gloves (200 tokens, 70 Slayer):** **+15% Slayer XP** & **+10% Accuracy** vs assigned Dragons (1,000 kills).

#### 7.3.8 Duel Arena (2009 Staking Restrictions & Duel Tournaments)
- **Access:** Al Kharid (Ring of Dueling). Available on both **F2P** (since Dec 2007) and **P2P** worlds.
- **Duel Modes:**
  1. **Friendly Duel:** Zero stake, full rule customization.
  2. **Staked Duel (2009 Trade Limit Cap):** Following the Nov 2007 / Jan 2008 unbalanced trade removal, **net winnings/losses per 15 minutes are strictly capped by the player's Trade Limit**: **5,000 gp to 60,000 gp** scaling with Quest Points (F2P cap: **10,000 gp**). Item values use Grand Exchange market price. Logging out forfeits stake. Boosted stats reset on arena entry.
  3. **Duel Tournaments (P2P, Underground Dungeon):** High-stakes alternative to restricted staking. 5 Registrars host up to **64-player** knockout brackets (entry fees up to **1,000,000 gp** on Registrar 5; 1st place wins **80%** of pot, 2nd place **20%**).
     - *Oct 20, 2009 Rework:* Players auto-assigned to Registrar 1–5 based on highest combat stat; rank caps at 1999 / 2499 / 2999 / 3499 / Unlimited; ranks lock at every 500 milestone. All combat styles always allowed.
- **Exact Rule Toggle Matrix (2-Screen Confirmation):**
  - *Combat/Action Toggles (11):* `No Forfeit`, `No Movement`, `No Ranged`, `No Melee`, `No Magic`, `No Drinks`, `No Food`, `No Prayer`, `No Special Attacks`, `Fun Weapons`, `Obstacles`.
  - *Equipment Slot Locks (11):* `Head`, `Cape`, `Amulet`, `Weapon`, `Body`, `Shield`, `Legs`, `Gloves`, `Boots`, `Ring`, `Ammo` (plus `No 2H` when Shield locked).
  - *2-Screen Anti-Scam Protocol:* Any rule/stake modification resets both players' `Accept` flags and enforces a 3-second lock before advancing to Screen 2 (read-only summary + final confirm).

#### 7.3.9 Secondary 2009 Minigames (Concise Specifications)

| Minigame | Location / Access | Core Loop | Key 2009 Rewards |
| :--- | :--- | :--- | :--- |
| **Warriors' Guild** | Burthorpe (130 Atk+Str or 99 Atk/Str) | Animate Bronze–Rune armour sets (10–40 tokens) or play Shot Put/Keg/Dummy/Catapult -> spend **10 tokens/min** in Cyclops room. | **Bronze -> Iron -> Steel -> Black -> Mithril -> Adamant -> Rune Defender** (must show current tier to Kamfreena to unlock next; **NO Dragon Defender in 2009**!). |
| **Mage Training Arena** | North of Duel Arena (P2P) | 4 rooms earning Pizzazz Points: Telekinetic Theatre, Alchemists' Playground, Enchantment Chamber, Creature Graveyard. | **Bones to Peaches** spell unlock, **Infinity Robes**, **Mage's Book**, **Master Wand**. |
| **TzHaar Fight Pits** | TzHaar City (Safe PvP) | Last-man-standing FFA; winner gets Red Skull & `+TokKul` based on eliminated combat levels. | TokKul, Champion title. *(Fight Cave / Fire Cape is covered in Combat/PvM).* |
| **Shades of Mort'ton** | Mort'ton (P2P) | Maintain Temple sanctity (limestone + mortar + olive oil) -> sanctify oil -> burn Loar/Phrin/Riyl/Asyn/Fiyr remains on Pyre logs. | Fine Cloth (Splitbark), Bronze–Gold Keys -> Shade chests (Flamtaer Hammer, Rune/Dragon med/coins). |
| **Trouble Brewing** | Mos Le'Harmless (Cabin Fever) | 20-min 2-team Rum brewing sabotage/coop; earn Pieces of Eight (max 100/game for water + rum). | Naval outfits, "The Stuff" (+Brewing mature ale chance), Pirate flags. |
| **Fishing Trawler** | Port Khazard (15 Fishing) | 12-min boat trip; bail water, plug leaks with Swamp Paste, fix net. | Raw Sea Turtles, Manta Rays, Sharks. *(Angler outfit did not exist in 2009).* |
| **Gnome Restaurant** | Tree Gnome Stronghold | Cook Gnome cocktails/crunchies/battas/bowls & deliver within time limit (Easy/Hard). | **Gnome Scarf**, **Gnome Goggles**, Mint Cake, Grand Seed Pod. |
| **Great Orb Project** | Runecrafting Guild (50 RC, **F2P & P2P**) | 2 teams (Green vs Yellow), 8 altars × 2 min; use Attractor/Repeller/Barrier wands to pull orbs to altar. | **Runecrafter Robes**, **Altar Teleport Tablets**, **Water Talisman**, Pure Essence. |
| **Brimhaven Agility Arena** | Brimhaven (200 gp entry) | Tag flashing dispenser pillar every 60s across traps; consecutive tags award 1 Agility Ticket. | XP (1/10/25/100/1000 tickets; +10% with Karamja Gloves 2+), Pirate's Hook, Snapdragons. |
| **Blast Furnace** | Keldagrim (The Giant Dwarf) | Cooperative smelting using **half coal** (steel=1, mith=2, addy=3, rune=4); player-operated pump/pedals/belt/coke. | 50% coal savings on Mithril–Runite bars. |
| **Pyramid Plunder** | Sophanem (21–91 Thieving) | 5-min raid across 8 rooms; loot Urns, Grand Gold Chest, Sarcophagus before timer expires. | High Thieving XP, **Pharaoh's Sceptre** (3 charges -> Jalsavrah/Jaleustrophos/Jaldraocht). |
| **Sorceress's Garden** | Al Kharid (Prince Ali Rescue) | Stealth maze past Elemental Guardians (Winter/Spring/Autumn/Summer) -> pick Sq'irk fruit. | Sq'irkjuice (Thieving XP + Farming XP), Herbs. |
| **Rogues' Den** | Burthorpe Pub basement (50 Agil/Thiev) | Obstacle/trap maze to wall safe at center. | **Rogue Equipment** (5 pieces), Rogue's Kit. |

---

### 7.4 Treasure Trails & Distractions & Diversions (2008–2009)

#### 7.4.1 Treasure Trails (Level 1 Easy / Level 2 Medium / Level 3 Hard ONLY)
> **Era Rule:** **Elite Clue Scrolls, Scroll Boxes, Scan Clues, Compass Clues, Celtic Knots, and Meerkats were released 4 August 2010 and are STRICTLY EXCLUDED.** In December 2009, clues are named simply `Clue scroll` (internally Level 1, 2, or 3) and players may hold **at most 1 clue scroll** at a time (bank + inventory).

| Tier | Steps per Trail | Reward Rolls | Clue Types Included | Combat Encounters | Iconic 2009 Unique Loot |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **Level 1 (Easy)** | 2–5 | 2–4 | Simple Cryptic, Map, Emote (Uri), Search Crate/Drawer | None | Black (t)/(g), Trimmed Wizard, Highwayman Mask, Bob Shirts, God Pages (Sara/Guthix/Zammy) |
| **Level 2 (Medium)** | 3–5 | 3–5 | Cryptic, Anagram, Map, Coordinate (Sextant/Watch/Chart), Emote (Uri) | None (except rare Wilderness coords) | **Ranger Boots**, Wizard Boots, Adamant (t)/(g), Elegant Clothing, Boaters, Headbands, God Pages |
| **Level 3 (Hard)** | 4–6 | 4–6 | Cryptic, Anagram, Map, Coordinate, Emote (Uri + **Double Agent** Lv 108), **5×5 Puzzle Box** (24 sliding tiles + 1 blank; Troll/Castle/Tree) | **Saradomin Wizard** (Lv 108, non-Wildy coords), **Zamorak Wizard** (Lv 65, Wildy coords), **Double Agent** (Lv 108) | **3rd Age Melee / Range / Mage** (ultra-rare), **Robin Hood Hat**, **Gilded Armour**, Rune (t)/(g)/God sets, Cavalier, Pirate Hat, Enchanted Robes, Blessed Dragonhide, God Pages |

- **Coordinate Clue Validation:** Player must carry **Sextant**, **Watch**, and **Chart** (from Observatory/Murphy/Brother Kojo) in inventory to dig at the exact `(Degrees/Minutes N/S, Degrees/Minutes E/W)` tile.
- **Emote Clue Flow:** Equip exact listed items -> perform emote at designated area -> (Hard non-Wildy) kill **Double Agent** -> perform emote again -> talk to **Uri** for next clue/casket.

#### 7.4.2 Distractions & Diversions (2008–2009 Roster)

| D&D (Release) | Cadence / Reset | Core Mechanics | Exact 2009 Rewards |
| :--- | :--- | :--- | :--- |
| **Tears of Guthix** (2005) | Weekly (7 days **AND** `>= 100k XP` gained or `>= 1 QP` gained since last visit) | Collect Blue Tear streams (avoid Green Tear streams which drain bowl) for `duration = QuestPoints` ticks (approx. `0.6s × QP`). | XP in player's **lowest-level skill** (scales with level; requires Tears of Guthix quest). |
| **Bork** (Feb 2008, *Chaos Tunnels*) | Daily (midnight GMT) | Solo instanced fight vs Bork (Lv 267) + Ork Legions; requires *What Lies Below* & *The Hunt for Surok*. | 1,500 Slayer XP (first kill 5,000), Guaranteed Charms (**2 Blue, 7 Crimson, 5 Green** — boosted with Ring of Wealth), Gems, Coins. |
| **Penguin Hide and Seek** (Sep 2008) | Weekly (Wednesday 00:00 GMT) | Spy **10 undercover penguins** (disguised as bushes, crates, rocks, toadstools, barrels, cacti, snowmen) wandering Gielinor. No minimap dots; emit audio cues. | **1 pt** (easy/F2P areas) or **2 pts** (members/quest-locked areas; max ~15–16 pts/week in 2009; *Cold War* unlocks 2-pt spawns). Turn in to Larry (Ardougne Zoo): `25 × Level × Points` XP in any skill, or `6,500 gp × Points`. |
| **Shooting Stars** (Sep 2008) | Every ~2 hours per world; **1 Sprite reward/day** | Track via PoH Telescope (Wooden/Oak/Mahogany = ±20/±10/±2 min window). Crashes at **Size Tier 1–9** (requires `Tier × 10` Mining). Mine outer layers down to core -> collect up to **200 Stardust** -> talk to **Star Sprite**. | First discoverer: `75 × Mining Level` bonus XP. Sprite (200 dust): ~50k gp, 150+ Cosmic/Astral runes, 20 noted Gold ore + **15-minute Mining Buff** (chance to mine 2 ores at once). |
| **Balthazar Beauregard's Big Top Bonanza (Circus)** (Sep 2008) | Weekly (Wednesday 00:00 GMT) | Ticket Vendor moves weekly among 12 towns. Perform 10 actions each in **Magic**, **Ranged**, and **Agility** (tiers Lv 10–99; higher tiers = more points/XP, higher fail risk; emotes boost audience score). | Up to ~10k–20k XP/skill/week + **Ringmaster / Acrobat / Clown / Giant Hand** cosmetic outfits (unlocked by score thresholds). |
| **Phoenix Lair** (Jan 2009, *In Pyre Need*) | Daily | Clear 5 twigs -> fight Phoenix (Lv 235) -> collect **Phoenix Quill**. | 5 Phoenix Quills (Phoenix Summoning pouch / Phoenix arrows) + rare **Phoenix Eggling** pet. |
| **Evil Trees** (Feb 2009) | Every ~2 hours per world; **max 2 trees/day** | Track via Spirit Tree hints. Tiers: **Normal (1)**, **Oak (15)**, **Willow (30)**, **Maple (45)**, **Yew (60)**, **Magic (75)**, **Elder (85)**. Phase 1: **Nurture** sapling (Farming XP) -> Phase 2: **Chop** roots & trunk (WC XP, Kindling) + **Light** fire on trunk (FM XP). | Reward chest (logs, coins, bird's nests, clues, half keys) + **Auto-Bank Woodcutting Buff** (6–30 min depending on tree tier; logs auto-banked!). |
| **Skeletal Horror** (Nov 2009, *Fur 'n' Seek* Wish List) | Weekly (7 days) | Fight 3-phase Skeletal Horror (Lv 320) at Odd Old Man's bone pit after completing *Fur 'n' Seek* wish list. | **1,250 Slayer XP** + **1,000 Prayer XP** + guaranteed **Level 3 (Hard) Clue Scroll** (if not holding one). |

---

### 7.5 World Map Regions & 2009 Transportation Network

#### 7.5.1 World Region Taxonomy & Zone Rules
- **F2P Boundaries (Free Worlds):**
  - *Misthalin:* Lumbridge, Draynor Village, Varrock, Edgeville, Barbarian Village, Al Kharid (west of Shantay Pass).
  - *Asgarnia:* Falador, Port Sarim, Rimmington, Mudskipper Point, Crafting Guild, Dwarven Mine.
  - *Karamja (North):* Musa Point, Karamja Volcano (Crandor dungeon).
  - *Wilderness:* Levels 1–56 (F2P accessible; in **2009**, PvP is **disabled** in normal Wilderness — roamed on the surface by **Revenants** Lv `7–126` on F2P and Lv `7–135` [incl. Revenant Dragon] on P2P; PvP occurs on dedicated **PvP Worlds** & **Bounty Hunter Worlds**!).
- **P2P Regions (Members Worlds):**
  - *Kandarin:* Catherby, Seers' Village, Camelot, Ardougne (East/West), Yanille, Tree Gnome Stronghold, Piscatoris, Feldip Hills, Oo'glog.
  - *Fremennik Province:* Rellekka, Waterbirth Island, Miscellania & Etceteria, Jatizso, Neitiznot, Lunar Isle.
  - *Kharidian Desert:* Shantay Pass, Bandit Camp, Pollnivneach, Nardah, Sophanem, Menaphos (closed), Uzer.
  - *Morytania:* Canifis, Port Phasmatys, Mort'ton, Burgh de Rott, Meiyerditch, Barrows.
  - *Karamja (South):* Brimhaven, Tai Bwo Wannai, Shilo Village, Kharazi Jungle, TzHaar City.
  - *Tirannwn:* Isafdar, Lletya, Tyras Camp, Prifddinas (closed walls in 2009).
  - *Islands & Underground:* Ape Atoll, Mos Le'Harmless, Braindeath Island, Entrana, Keldagrim, Dorgesh-Kaan, Zanaris, Chaos Tunnels, God Wars Dungeon, Kuradal's Dungeon.
- **Zone Flag Bitmask (`MapZone`):** `MULTI_COMBAT`, `WILDERNESS_LEVEL (1..56)`, `PVP_SAFE`, `NO_TELEPORT_ABOVE_20` (30 for Dragonstone jewelry), `DESERT_HEAT`, `DARKNESS` (requires light source), `SLAYER_HELM_REQUIRED` (Smoke Dungeon/Dust Devils), `NO_FAMILIAR`.

#### 7.5.2 Complete 2009 Transportation Matrix

##### 1. Magic Spellbooks & Teleport Tablets
- **Home Teleport (Lv 0, All Spellbooks):** Free teleport on a **30-minute cooldown** — **Lumbridge** (Standard), **Edgeville** (Ancient), **Lunar Isle** (Lunar).
- **Standard Spellbook (Craftable as PoH Lectern Tablets for Varrock, Lumbridge, Falador, Camelot, Ardougne, Watchtower, House):**
  - Mobilising Armies (10), Varrock (25 — toggleable to GE), Lumbridge (31), Falador (37), Teleport to House (40), Camelot (45 — toggleable to Seers' Village), Ardougne (51), Watchtower (58 — Yanille), Trollheim (61), Ape Atoll (64).
- **Ancient Magicks (Desert Treasure):** Paddewwa (54, Edgeville Dungeon), Senntisten (60, Digsite), Kharyrll (66, Canifis), Lassar (72, Ice Mountain), Dareeyak (78, Wildy Lv 23), Carrallangar (84, Wildy Lv 19), Annakarl (90, Wildy Lv 46), Ghorrock (96, Wildy Lv 44 — added Dec 3, 2009!).
- **Lunar Spellbook (Lunar Diplomacy; +Group Teleports):** Moonclan (69), Waterbirth (72), Barbarian Outpost (75), Khazard (78), Fishing Guild (85), Catherby (87), Ice Plateau (89, Wildy Lv 50).

##### 2. Teleportation Jewellery & Special Items
| Item | Charges / Recharge | Exact 2009 Destinations |
| :--- | :--- | :--- |
| **Amulet of Glory** | 4 (Heroes' Fountain / Legend's) | Edgeville, Karamja (Musa Point), Draynor Village, Al Kharid *(Works up to Lv 30 Wildy)* |
| **Ring of Dueling** | 8 (crumbles) | Duel Arena, Castle Wars, **Mobilising Armies** (added Jul 2009) |
| **Games Necklace** | 8 (crumbles) | Burthorpe Games Room, Barbarian Outpost, Clan Wars / Wilderness Volcano (near Corporeal Beast cave) |
| **Skills Necklace** | 4 (Legends' Guild) | Fishing Guild, Mining Guild, Crafting Guild, Cooking Guild *(Works up to Lv 30 Wildy)* |
| **Combat Bracelet** | 4 (Legends' Guild) | Warriors' Guild, Champions' Guild, Monastery (Edgeville), Ranging Guild *(Works up to Lv 30 Wildy)* |
| **Ring of Wealth** | 4 (Legends' Guild; *teleport added in 2011* — **NO teleports in 2009!** Only RDT luck boost) | *N/A in 2009* |
| **Slayer Ring** | 8 (crumbles; 75 Craft + Smoking Kills) | Sumona (Pollnivneach), Slayer Tower, Fremennik Slayer Dungeon, Tarn's Lair |
| **Explorer's Ring 3** | Unlimited | Falador Farm Cabbage Patch |
| **Karamja Gloves 3** | Unlimited | Shilo Village Underground Gem Mine |
| **Ectophial** | Unlimited (auto-refills) | Ectofuntus (Port Phasmatys) |
| **Elf Teleport Crystal** | 4 (recharge Eluned) | Lletya (Tirannwn) |
| **Enchanted Lyre** | 2–4 (Fossegrimen; +1–2 free/day w/ FSB 2–3) | Rellekka (+ Waterbirth / Neitiznot / Jatizso with Fremennik Sea Boots) |
| **Broomstick / Pharaoh's Sceptre** | Unlimited / 3 | Sorceress's Garden / Pyramid Plunder, Agility Pyramid, Ancient Pyramid |
| **Digsite Pendant** | 5 (crumbles) | Digsite |
| **Ring of Life** | 1 (auto-proc at `<10% HP`) | Lumbridge / Falador / Camelot / Soul Wars respawn |

##### 3. World Transport Networks
| Network | Unlock Requirement | Nodes / Mechanics |
| :--- | :--- | :--- |
| **Fairy Rings** | Start *Fairytale II* + wield **Dramen Staff** or **Lunar Staff** | 3-letter dial codes (`A-D`, `I-L`, `P-S`) via Zanaris hub. Key codes: `BIQ` (Kalphite), `BJR` (Fisher Realm), `BKR` (Mort Myre), `BLR` (Legends' Guild), `CKS` (Canifis), `DJR` (Sinclair Mansion), `DKP` (Karamja), `DKR` (Edgeville), `DKS` (Snowy Hunter), `DIS` (Wizards' Tower). *(Teleblocked players cannot use Fairy Rings as of Jul 2009).* |
| **Spirit Trees** | *Tree Gnome Village* | Tree Gnome Village, Tree Gnome Stronghold, Battlefield of Khazard, Grand Exchange (varrock), **Mobilising Armies** (Jul 2009), +1 Player-grown Spirit Tree (83 Farming: Etceteria / Brimhaven / Port Sarim). |
| **Gnome Gliders** | *The Grand Tree* | Ta Quir Priw (Stronghold), Sindarpos (White Wolf Mtn), Lemanto Andra (Digsite), Kar-Hewo (Al Kharid), Gandius (Karamja), Lemantolly Undri (Feldip Hills — *One Small Favour*). |
| **Hot Air Balloons** | *Enlightened Journey* (1 log per flight) | Entrana (Normal), Taverley (Normal), Crafting Guild (Oak), Varrock (Willow), Castle Wars (Yew), Grand Tree (Magic). |
| **Charter Ships** | Coins (50% off w/ Ring of Charos [a] or Cabin Fever) | Port Sarim, Catherby, Brimhaven, Musa Point, Port Khazard, Port Phasmatys, Port Tyras, Shipyard, Mos Le'Harmless, Oo'glog. |
| **Magic Carpets** | 200 gp (100 gp w/ Ring of Charos [a]) | Shantay Pass <-> Pollnivneach <-> Uzer / Bedabin Camp / Nardah / Sophanem / Menaphos. |
| **Minecarts** | *The Giant Dwarf* / *Another Slice of H.A.M.* | Keldagrim <-> Dwarven Mine / Ice Mountain / White Wolf Mtn / Grand Exchange (GE cart added!). Dorgesh-Kaan <-> Keldagrim Train. |
| **Wilderness Obelisks** | None (Wilderness Lv 13, 19, 27, 35, 44, 50) | Activate 4 pillars -> 5s delay -> teleports all players on 3×3 pad to a **random** other Wilderness Obelisk. |
| **Canoe System** | 12–57 Woodcutting + Hatchet | River Lum stations: Lumbridge, Champions' Guild, Barbarian Village, Edgeville, Wilderness Pond (Lv 35, Waka only, 57 WC). |

#### 7.5.3 Chaos Tunnels Portal Network (Released Feb 2008)
- **Structure:** `46`-room **Multi-Combat** subterranean dungeon beneath Wilderness Levels `1–16`. Entered via Wilderness rifts (Edgeville, Monastery, Chaos Temple) or the *What Lies Below* tunnel; **entering does NOT skull the player**.
- **Portal Mechanics:** Room portals map deterministically to target rooms, **with a `~1/16` (`6.25%`) misfire chance** that teleports the player to a **random** Chaos Tunnels portal instead.
- **Contents & Restrictions:** Houses **Bork** (daily D&D boss), Green/Black/Baby Black Dragons, Dust Devils, Gargoyles, Nechryaels, Abyssal Demons, Waterfiends, and Black Demons. **Dwarf Multicannon is prohibited** inside the Chaos Tunnels.

#### 7.5.4 Complete 2009 Skill & Adventurer Guilds Roster (11 Guilds)
*(Strict Era Exclusions: **Thieves' Guild** [Apr 2010 *Buyers and Cellars*], OSRS **Mining/Fishing Guild `+7` invisible boosts & expansion banks** [Jun 2017], and OSRS **Woodcutting/Farming/Myths' Guilds** [2016+] MUST NOT exist in Dec 2009.)*

| Guild | Tier & Location | Exact Dec 2009 Entry Gate | Boostable? | Mechanical Facilities & Perks |
|---|---|---|---|---|
| **Champions' Guild** | F2P — SW of Varrock | **`32` Quest Points** (`33` w/ *Swept Away*) | No | Starts *Dragon Slayer*; Scavvo's Rune Store; Valaine's shop; P2P basement **Champions' Challenge** (`10` Champion Scrolls + Leprechaun). |
| **Cooks' Guild** | F2P — West of Varrock | **`32` Cooking** + worn **Chef's Hat**, **Cooking Cape**, or **Varrock Armour 1–3** | **Yes** | Windmill, flour bin, ranges, apple/dish spawns. **Varrock Armour 3** unlocks internal **Cooks' Guild Bank** & hatless entry. |
| **Crafting Guild** | F2P — North of Rimmington | **`40` Crafting** + worn **Brown Apron** or **Crafting Cape** | **Yes** | `7` Gold, `6` Silver, `6` Clay rocks; potter's wheel & oven; upstairs **Tanner** (`1–20 gp` hides) + jewellery moulds + sink. *(No internal bank chest in 2009.)* |
| **Mining Guild** | F2P — SE Falador / Dwarven Mine | **`60` Mining** | **Yes** | **`37` Coal rocks** + **`5` Mithril rocks**. **Zero** invisible Mining boost and **no** internal bank or Runite/Amethyst area in 2009. |
| **Edgeville Monastery** *(Prayer Guild)* | F2P — West of Edgeville | **`31` Prayer** (for 2nd-floor ladder) | No | Upstairs **Monk Altar** recharges Prayer to **`BasePrayer + 2`**; Monk's Robes spawn; Brother Jered blesses Holy Symbols. |
| **Runecrafting Guild** *(12 Aug 2008)* | F2P & P2P — Wizards' Tower Top Portal | **`50` Runecrafting** + *Rune Mysteries* | **Yes** | **The Great Orb Project** minigame; Runecrafter Robes & Altar Tablets; P2P **Wizard Elriss** awards **Omni-Talisman / Omni-Tiara / Omni-Talisman Staff** upon showing all `13` talismans. |
| **Fishing Guild** | P2P — North of East Ardougne | **`68` Fishing** | **Yes** (e.g. `63` + Admiral Pie) | Full **Bank**, Range, Roachey's Fishing Shop, North & South docks (Lobster, Tuna, Swordfish, Shark, Bass/Cod). **Zero** invisible Fishing boost in 2009. |
| **Ranging Guild** | P2P — East of Hemenster | **`40` Ranged** | **Yes** | Target-shooting minigame (`Archery Tickets` → Rune Arrows, Studded Body/Chaps); Dargaud's Bow/Armour & Tribal Weapon shops (Rune Thrownaxes); Tannery. |
| **Wizards' Guild** *(Magic Guild)* | P2P — Yanille | **`66` Magic** | **Yes** (e.g. `62` + Magic Pot) | Zavistic Rarve; Robe Store (Mystic Robes) & Rune Store (Soul/Blood/Death/Nature + Battlestaves); **3 one-way Portals** (Wizards' Tower, Dark Wizards' Tower, East Ardougne tower). |
| **Warriors' Guild** | P2P — West Burthorpe | **`BaseAtk + BaseStr >= 130`** OR **`BaseAtk == 99`** OR **`BaseStr == 99`** | **No** (Base levels only!) | Magical Animator + 4 token minigames; cheap Potato w/ Cheese & Potion shops; top-floor Cyclopes (`10` tokens/min → **Bronze through Rune Defender**; **NO Dragon Defender** in 2009). |
| **Heroes' & Legends' Guilds** | P2P — Burthorpe / NE Ardougne | *Heroes' Quest* (`55` QP) / *Legends' Quest* (`107` QP) | N/A | **Heroes':** **Fountain of Heroes** (recharges Amulet of Glory to `4`), Blue Dragon cage, `2` Runite rocks, Dragon Battleaxe/Mace shop. **Legends':** **Totem Pole** (recharges Combat Bracelet & Skills Necklace to `4`), **Cape of Legends** (`675 gp`, `+7` all Def), Shield Right Half (`750k gp`), bank & dungeon. |

#### 7.5.5 Wilderness Ditch, Warning Prompts & Deep Wilderness Teleport Levers
- **Wilderness Ditch (`y = 3521..3522` across Misthalin/Asgarnia northern border):**
  - **Warning Interface (`382`):** First click on `Cross` (unless suppressed via `"Don't ask me this again"`, resettable at **Doomsayer** in Lumbridge) opens modal warning of roaming Revenants (normal worlds) or permanent skull/item loss (PvP/BH worlds).
  - **Exact `3`-Tick Crossing:** Locks player (`p_delay(3)`), plays jump animation (`6132`), emits `ForceMovement` (`ExactMove`) across `y: 3520 <-> 3523`, and updates the Wilderness HUD (`WildyLevel = floor((y - 3520) / 8) + 1` for `y >= 3524`). Ranged/Magic projectiles and spells CAN cross the Ditch on PvP/BH worlds.
- **Deep Wilderness Teleport Levers (All Blocked by Teleblock!):**
  1. **East Ardougne Lever** `(2561, 3311)` & **Edgeville Ruins Lever** `(3090, 3475)` *(Edgeville lever added **16 June 2009**)*:
     - Prompts Wilderness warning (toggleable at Doomsayer), plays pull anim (`2140`), stalls **`3` ticks (`1.8s`)**, and teleports to the **Deserted Keep** `(3153, 3923)` in **Level 54 Wilderness** (surrounded by lava; exiting north requires slashing a **Spiderweb** [`~50%`–`75%` cut chance] using a `Slash` weapon or `Knife` in inventory; respawns after `100` ticks).
     - **Ardougne Cloak 3 Perk (20 Oct 2009):** Pulling the **East Ardougne** lever while wearing Ardougne Cloak 3 grants **`10 seconds` (`17 ticks`) of PvP attack immunity** upon arriving at the Deserted Keep.
  2. **Deserted Keep Return Lever** `(3153, 3923)`:
     - Bypasses the Level 20/30 spellbook teleport restriction (unless **Teleblocked**). Stalls `3` ticks and teleports to **East Ardougne** on P2P worlds, or **Edgeville** on F2P worlds.
  3. **Mage Arena Bank Levers** (`Level 56 Wilderness` ruined hut `(3090, 3956)` behind `2` slashable webs <-> **Safe Underground Mage Arena Bank** `(2539, 4712)`):
     - Underground bank is **non-Wilderness** and **Single-Way Combat** (patched 25 Feb 2009 for PvP worlds), housing **Gundai** (Banker), **Kolodion**, and **Lundail's Rune Shop**. A separate eastern lever `(3105, 3951)` enters/exits the Mage Arena ring.
  4. **King Black Dragon Lair Lever** (`Level 42 Wilderness` Lava Maze dungeon `(3067, 10253)` <-> **Safe KBD Lair** `(2271, 4680)`):
     - Teleports into KBD's non-Wilderness multi-combat instance/lair (`3`-tick stall; standard teleports work freely inside the lair).

---

## Section 8: Client/UI/UX, Social Systems, Audio/Visual Presentation, Networking/Sync Architecture, Canonical Data Schemas & Agent Verification Matrix

**Canonical Era Snapshot:** December 2009 — RuneScape 2 High Detail (RS2 HD), **RuneTek 5** engine (`rev 550–578`).
**Era Boundary Enforcement:**
- **INCLUDED:** RS2 HD Fixed (`765×503`), Resizable, and Fullscreen modes; RuneTek 5 Software (SD) & OpenGL (HD) renderers; Post-login **Welcome Screen** (`interface 378`); Top-right Minimap + 4 Data Orbs (HP, Prayer/Quick-Prayers, Run/Rest, Summoning); 14-Tab Stone Control Panel (including July 2009 Notes tab, Sep 2009 Objectives tab, Sep 2009 Magic Spellbook filters & staffless autocast); Game Filter chat tab; Friends-list-backed Clan Chat (ranks, kickban, LootShare/CoinShare); Quick Chat (2008); Music Player (~600+ tracks, Air Guitar at 500); May 2009 3-pillar Report Abuse system; RS2 GPI/GNI Delta Sync.
- **STRICTLY EXCLUDED:** DirectX renderer (May 2010), RuneScape Lobby (3 March 2010), Constitution ×10 HP (March 2010), Dungeoneering (April 2010), Clan Camp / Clan Citadels / Friends Chat split (April 2011), Action Bar / EoC (2012), NIS customizable panels (2013), Squeal of Fortune / Solomon's Store (2012).

---

### 8.1 RS2 HD Client & Interface Layout (December 2009)

#### 8.1.1 Login Flow & Welcome Screen (Pre-Lobby)
In December 2009, there is **no Lobby screen** (Lobby replaced the Welcome Screen on 3 March 2010).
1. **Login Screen (`interface 744`):** Username/Password authentication, World Select, Graphics/Audio pre-login options, animated 3D flyover background.
2. **Welcome Screen (`interface 378`):** Displayed immediately upon successful world login *unless* the player is logging into a dangerous PvP/Wilderness zone or creating a new character:
   - Displays: Last login time & IP address, Message Centre unread count, Membership days remaining, Recovery Questions & Email registration status, Message of the Week banner, and the **"Click Here to Play"** button (`component 45`).
   - Clicking Play closes `378` and hands control to the active root window (`548` or `746`).

#### 8.1.2 Display Modes & RuneTek 5 Graphics Engine
RuneTek 5 (released 2 September 2009) unified **Software (Standard Detail)** and **OpenGL (High Detail)** onto a single cross-platform engine. *(Note: DirectX support did not launch until May 2010.)*

| Mode | Root Interface ID | Viewport Dimensions | Availability | Layout Behavior |
| :--- | :--- | :--- | :--- | :--- |
| **Fixed** | `548` | Applet `765×503`; 3D scene `512×334` | F2P & P2P | Opaque classic stone borders; chatbox anchored bottom-left; 2-row stone tabs anchored right (`7` top + `7` bottom around side panel). |
| **Resizable** | `746` | Dynamic (`min 765×503`, fills browser) | F2P & P2P (SD & HD) | Full-bleed 3D canvas; translucent chatbox bottom-left (collapsible via `All` tab); stone tabs docked in 1–2 rows bottom-right; minimap + orbs top-right. |
| **Fullscreen** | `746` | Hardware exclusive fullscreen (selectable resolution) | P2P only | Identical HUD anchoring to Resizable; supports 2× / 4× hardware anti-aliasing (OpenGL HD). |

**RuneTek 5 Configurable Graphics Options (`interface 742`):**
- **Renderer:** `Software (SD)` vs `OpenGL (HD)`.
- **Lighting Detail:** `High` (dynamic spherical point lights for torches/fires + specular highlights on metallic armor) vs `Low` (legacy vertex-baked lighting).
- **Water Detail:** `High` (translucent refractive/rippling water showing underwater seabed & fish) vs `Low` (opaque animated water texture).
- **Ground Blending & Textures:** Smooth tile-edge texture/color interpolation (`On`/`Off`).
- **Fog & Sky Colour:** Distance fog smoothly attenuating geometry at draw-distance boundary (prevents pop-in).
- **Shadows:** `High` (dynamic multi-level sun-angle shadows across all height planes `0–3`), `Low` (ground-plane only), `Off`.
- **Idle Animations, Flickering Effects, Roof Removal, Character Shadows, Ground Decoration, Anti-Aliasing (`Off`, `2x`, `4x`).**

#### 8.1.3 Top-Right Minimap & Data Orbs
Anchored to the top-right cluster of both `548` and `746`:

| Widget | Interface ID | Visual State / Tints | Left-Click Action | Right-Click / Context Actions |
| :--- | :--- | :--- | :--- | :--- |
| **Compass** | Embedded | Rotates with camera yaw (`0–2047`) | Reset camera yaw to North (`0°`) | `Face North` |
| **World Map** | `755` (toggle) | Globe icon; shows `"You are here"` marker (Jan 2009) | Open/close full interactive World Map | — |
| **Advisor (`?`)** | Roddeck (17 Sep 2009) | Question-mark button beside Logout | Open contextual Advisor / mini-tutorials | — |
| **Logout (`X`)** | `182` (moved 8 Jul 2009) | Red `X` at top-right corner | Open Logout confirmation panel (`Click here to logout`) | — |
| **Hitpoints Orb** | `748` | Red fill (`currentHp / maxHp`); **Green tint** = Poisoned; **Yellow tint** = Diseased | None (display only in Dec 2009; click-to-cure poison was added post-2009) | — |
| **Prayer Orb** | `749` | Cyan/Blue fill (`currentPrayer / maxPrayer`); **Glowing Cyan highlight** when any Prayer/Curse is active | **Toggle Quick-Prayers** On/Off | `Turn quick-prayers on/off`, `Select quick-prayers` (opens quick-select checkboxes in `271`) |
| **Run Energy Orb** | `750` | Yellow/Orange fill (`0–100`); running-boot icon lit when Run active | **Toggle Run / Walk** | `Turn run mode on/off`, **`Rest`** (added 9 Jun 2009; sits character down for accelerated Run Energy & HP regen; boosted near Musicians) |
| **Summoning Orb** | `747` | Teal/Blue fill (`specialMovePoints / 60`); dim/inactive when no familiar summoned | Executes player-configured **Default Action** | `Follower details` (opens `662`), `Cast special move`, `Attack`, `Call follower`, `Dismiss follower`, `Take BoB`, `Renew familiar`, `Select left-click option` (`interface 880`) |

#### 8.1.4 Stone Control Panel (December 2009 Canonical Layout)
Following the **8 July 2009** (Notes tab added; Logout moved to top-right `X`; Summoning moved to minimap orb) and **17 September 2009** (Objectives tab filled the blank stone left of Friends List) updates, the stone panel exposes the canonical 14 core functional tabs (plus the Objectives/Diary sub-toggles) across Top and Bottom stone rows.

**Canonical 2009 Hotkeys (Reassigned 8 July 2009):**
- `F1` = Inventory | `F2` = Worn Equipment | `F3` = Prayer / Curses | `F4` = Magic Spellbook | `F5` = Combat Options

| Row | Tab Name | Interface ID | Hotkey | Required Functionality & 2009 Specifics |
| :--- | :--- | :--- | :--- | :--- |
| **Top 1** | **Combat Options** | `884` | `F5` | Weapon name & combat level; 3–4 Attack Styles (Accurate/Aggressive/Defensive/Controlled or Rapid/Longrange); **Auto-Retaliate** toggle; **Special Attack Bar** (`0–100%`, 10% increments, clickable toggle when weapon has special). |
| **Top 2** | **Stats / Skills** | `320` | — | 24 skills (`Attack` through `Summoning`; no Dungeoneering). Displays `current / base` level + **Total Level**. Hover tooltip displays exact `Current XP`, `Next Level XP`, and `Remaining XP`. Click opens **Skill Guide** (`499`) with category tabs. |
| **Top 3** | **Quest List / Diaries** | `190` / `259` | — | Toggle between **Quest List** (`190`: Quest Points, Red = Not Started, Yellow = In Progress, Green = Complete, Filter/Hide Done) and **Achievement Diaries** (`259`: Karamja, Varrock, Lumbridge/Draynor, Falador, Fremennik, Seers' Village, Ardougne [Easy/Medium/Hard only — added 20 Oct 2009; no Elite tier in 2009]). |
| **Top 4** | **Inventory** | `149` | `F1` | `28` slots (`4×7` grid). Drag-and-drop reordering (`IF_MOVE_SUB`), left-click primary op (`Eat`, `Drink`, `Wield`, `Use`), right-click context menu (`Drop`, `Examine`, etc.). |
| **Top 5** | **Worn Equipment** | `387` | `F2` | `11` slots (`Head, Cape, Neck, Ammo, Weapon, Body, Shield, Legs, Hands, Feet, Ring`). Bottom action buttons: **Show Equipment Stats** (`667`: Attack/Defence/Other bonuses + Weight in kg), **Items Kept on Death** (`102`: skull/Protect Item preview), **Price Checker** (`206`: GE mid-price valuation of up to 28 items). |
| **Top 6** | **Prayer / Curses** | `271` | `F3` | Displays Standard Prayers (`27` prayers, capping at Chivalry [`60`] & Piety [`70`]; Rigour/Augury excluded [Apr 2010]) OR **Ancient Curses** (`20` curses, Lvl `50–95` up to Turmoil, added 3 Dec 2009). Hover shows level req & drain rate. |
| **Top 7** | **Magic Spellbook** | `192` / `193` / `430` | `F4` | Standard (`192`), Ancient (`193`), or Lunar (`430`). **2009 Controls:** 3 **Sort** modes (Level [default], Combat first, Teleport first — Jan 2009); 4 **Filter** toggles at bottom (**Combat**, **Teleport**, **Skill**, **Misc** — Sep 2009); **Defensive Casting** toggle (bottom-left, awards Magic+Defence XP on both autocast and single-cast); **Staffless Autocast** (Sep 2009: Standard combat spells default left-click = `Autocast`, right-click = `Cast`; Ancient combat spells default left-click = `Cast`, right-click = `Autocast`; Lunar = no autocast). |
| **Bottom 1** | **Objectives** *(or Summoning Details)* | `891` / `662` | — | Signpost icon (17 Sep 2009): Track 1 Skill Level goal or Quest goal with `%` XP progress bar & random objective generator. *(Summoning Follower Details `662` opens here on demand when invoked via the Summoning Orb.)* |
| **Bottom 2** | **Friends List** | `550` | — | Capacity: **200 (P2P) / 100 (F2P)**. Shows online world (green) or offline (red). Left-click online friend to compose PM; `Add Friend` / `Delete Friend` buttons. |
| **Bottom 3** | **Ignore List** | `551` | — | Capacity: **100 (F2P & P2P)**. Blocks Public, Private, Clan Chat entry, and Trade/Assist requests from listed players. |
| **Bottom 4** | **Clan Chat** | `589` | — | Displays current channel name, owner, member list with rank badges & world numbers, `Join/Leave Chat`, `Clan Setup` (`590`), and `Toggle LootShare` button. |
| **Bottom 5** | **Options** | `261` | — | Sub-menus: **Graphics Options** (`742`), **Audio Options** (`743`), **Mouse Buttons** (`1-button` / `2-button`), **Chat Effects** (`On`/`Off`), **Split Private Chat** (`On`/`Off`), **Accept Aid** (`On`/`Off`), **House Options** (POH building mode, teleport inside/outside, expel guests, leave house). |
| **Bottom 6** | **Emotes** | `464` | — | Standard emotes, holiday/event/Stronghold emotes, **Skillcape Emote** (requires wearing a Level 99 Cape of Accomplishment or Quest Point Cape), and **Air Guitar** (unlocked at `>= 500` Music Tracks). |
| **Bottom 7** | **Music Player** | `187` | — | ~600+ tracks (Dec 2009). Green = unlocked, Red = locked (right-click locked track -> `Unlock hint`). Modes: **Auto** (region-driven), **Manual** (play selected), **Loop** toggle. Tracks unlocked counter (`X / N`). |
| **Bottom 8** | **Notes** | `34` | — | Added 8 July 2009. Up to **30 notes**, max **50 characters each** (`1,500` chars total). Green `+` button adds note. Right-click note: `Edit`, `Colour` (**White** [default], **Red**, **Green**, **Amber**), `Delete` / `Delete all`. |

#### 8.1.5 Chatbox (`752` / `751`), Quick Chat, Effects, Context Menu & Hit Splats

##### Chatbox Filter Bar (`interface 751`)
| Tab | Left-Click | Right-Click Filter States | Notes |
| :--- | :--- | :--- | :--- |
| **All** | Show all unfiltered channels | — | In Resizable mode, clicking active `All` toggles chatbox visibility. |
| **Game** | Show game/system messages only | **`On`** (all), **`Filter`** (hides repetitive skilling spam like *"You swing your pick..."*) | Added to reduce skilling chat clutter. |
| **Public** | Show public chat only | `On`, `Friends`, `Off`, `Hide` (overhead only, omitted from chatbox) | Unread messages flash tab blue unless set to `Off`. |
| **Private** | Show PMs & friend login/out | `On`, `Friends`, `Off` | Controls online visibility to other players. |
| **Clan** | Show Clan Chat only | `On`, `Friends`, `Off` | Prefix `/` in `All` tab sends to Clan Chat; typing while `Clan` tab active sends directly. |
| **Trade** | Show Trade/Duel requests only | `On`, `Friends`, `Off` | Filters incoming trade & duel requests. |
| **Assist** | Show Assist requests only | `On`, `Friends`, `Off` | Filters incoming Assist System requests. |
| **Report Abuse** | Open 2-screen Report Abuse UI | — | Always pinned far-right of chatbox bar. |

##### Quick Chat (2008)
- **Activation:** Press `Enter` (when input line is empty) or click the Quick Chat speech-bubble icon; hotkeys: `F9` (auto-response), `F10` (open Quick Chat menu), `F11` (repeat last Quick Chat phrase).
- **Navigation:** Hierarchical category tree navigable via keyboard shortcuts (`A–Z`, `0–9`) or mouse click.
- **Dynamic Variables:** Server substitutes authoritative live values (`[Skill] level is X`, `[Item Name]`, `[Slayer Task]`, `[Clan/World]`) before broadcasting with the Quick Chat blue bubble icon. Required on Quick Chat-only worlds and for muted / under-13 accounts.

##### Public Chat Color & Animation Effects
Rendered **only** in floating overhead text above the speaking player (never stylized in the chatbox; disabled if viewer sets `Chat Effects: Off`).
- **Syntax:** `[color_code:][anim_code:]Message` (case-insensitive; **strict order**: color must precede animation; max 1 color + 1 animation; no space before colon).
- **Solid Colors:** `yellow:` (default), `red:`, `green:` (lime), `cyan:` (aqua), `purple:`, `white:`.
- **Multi-Color Transitions:**
  - `flash1:` (rapid red ↔ yellow, 8 flashes)
  - `flash2:` (rapid cyan ↔ blue, 8 flashes)
  - `flash3:` (rapid dark green ↔ pale green, 8 flashes)
  - `glow1:` (smooth fade red → orange → yellow → green → cyan)
  - `glow2:` (smooth fade red → pink → purple → blue → purple → pink → red)
  - `glow3:` (smooth fade white → light green → green → light green → white → cyan)
- **Motion Animations:** `wave:` (vertical sine), `wave2:` (diagonal sine), `scroll:` (right → left marquee), `slide:` (drop-in from top, exit bottom), `shake:` (rapid vibrate then settle).

##### Right-Click Context Menu Priority Ordering
When multiple entities/objects occupy the clicked screen pixel, the client builds the context menu deterministically from top (default Left-Click) to bottom:
1. **Active Spell / `Use Item -> Target`** (if cursor is in target-selection mode).
2. **Primary World Actions** (sorted by entity depth/type: `NPC` > `Player` > `Loc/Object` > `GroundItem`):
   - **Combat Attack Rule:** If an NPC or attackable Player has `targetCombatLevel > localPlayerCombatLevel` (and attackable), `Attack` is demoted **below `Walk here`** (preventing accidental left-click attacks on stronger foes) unless overridden by left-click attack rules.
   - Combat-level color coding relative to local player (`delta = targetLvl - playerLvl`): `<= -10` Bright Green, `-9..-1` Yellow-Green, `0` Yellow, `+1..+9` Orange, `>= +10` Red.
3. **`Walk here`** (always present on walkable terrain).
4. **Secondary / Tertiary Entity Options** (e.g., `Follow`, `Trade with`, `Req Assist`, `Pickpocket`, `Talk-to` when lower priority).
5. **`Examine`** (for all hovered NPCs, Objects, Ground Items).
6. **`Cancel`** (always bottom-most).

##### Floating Overhead Text & Hit Splats (2009 Classic)
- **Overhead Text:** Centered above entity model height; persists `150` client cycles (`3.0s` / `5 ticks`); forced chat (yellow, e.g., `"Taste vengeance!"`, `"Smashing!"`) renders overhead without logging to other players' chatboxes.
- **Hit Splats (Max 2 simultaneous per tick via `HIT_1` / `HIT_2` masks; 1–99 scale, pre-Constitution ×10):**
  - **Red Splat:** Successful hit (`damage > 0`).
  - **Blue Splat:** Miss / Blocked hit / Splash (`damage === 0`).
  - **Green Splat:** Poison damage (`> 0`).
  - **Yellow Splat:** Disease stat drain (`> 0`).
- **HP Bar:** Green-over-red horizontal bar (30px wide) rendered above entity head for `300` client cycles (`6.0s` / `10 ticks`) after taking damage or engaging in combat.

---

### 8.2 Social & Community Systems (2009)

#### 8.2.1 Friends List, Ignore List & Private Messaging
- **Capacities (Dec 2009):**
  - **Friends List:** `200` slots (P2P) / `100` slots (F2P). *(F2P cap was not raised to 200 until May 2010.)*
  - **Ignore List:** `100` slots (F2P & P2P).
- **Online Visibility Matrix (Private Chat Setting):**
  - `On`: Visible online to everyone (except users on your Ignore List); can receive PMs from anyone.
  - `Friends`: Visible online **only** to users on your Friends List; non-friends see you as Offline and cannot PM you.
  - `Off`: Appear Offline to everyone; cannot receive PMs.
- **Cross-World PMs:** Routed through central social/login relay across all game worlds; max `255` characters per PM; right-click previous PM to reply.
- **Split Private Chat:** When enabled in Options (`261`), incoming/outgoing PMs render in cyan/magenta text floating directly above the chatbox (auto-fading after ~5–10s) rather than inside the chatbox scrollback.
- **World Hopping:** Requires logging out to Login Screen (`744`), selecting a new world, and re-authenticating (no in-game/lobby quick-hop in 2009). Server enforces a single-instance character lock during transition.

#### 8.2.2 Clan Chat (2007–2009 Friends-List-Backed Architecture)
In December 2009, Clan Chat is **100% backed by the channel owner's Friends List** (the separate Clan Camp / Clan Citadel / Friends Chat split did not occur until April 2011).

- **Channel Identity:** Named by the owner (`1–12` alphanumeric chars) and joined by entering the **Owner's Display Name**.
- **Capacity:** Maximum **`100`** concurrent users per channel. If a channel is at 100/100 and a higher-ranked user joins, the lowest-ranked unranked user is automatically evicted to make room.
- **Rejoin Persistence:** Added 13 October 2009 — logging out while in a Clan Chat automatically rejoins that channel on next login (if permissions still allow).
- **Rank Hierarchy (Stored per entry on Owner's Friends List):**

| Enum Value | Rank Name | Badge Icon | Notes |
| :--- | :--- | :--- | :--- |
| `-1` | `Not in clan` | None | Any non-friend guest |
| `0` | `Friend` | Yellow Smiley | On Owner's Friends List, no explicit rank |
| `1` | `Recruit` | Banana / 1-Chevron | Lowest assigned rank |
| `2` | `Corporal` | 2-Chevrons | — |
| `3` | `Sergeant` | 3-Chevrons | — |
| `4` | `Lieutenant` | Bronze Star | — |
| `5` | `Captain` | Silver Star | — |
| `6` | `General` | Gold Star | Highest delegated rank |
| `7` | `Owner` | Gold Key | Channel owner (immutable, all perms) |
| `127` | `Jagex Moderator` | Gold Crown | Global override |

- **Permission Gates (Configured in Clan Setup `interface 590`):**
  1. `whoCanEnter`: `Anyone (-1)` | `Any friends (0)` | `Recruit+ (1)` .. `General+ (6)` | `Only me (7)`.
  2. `whoCanTalk`: `Anyone (-1)` | `Any friends (0)` | `Recruit+ (1)` .. `General+ (6)` | `Only me (7)`.
  3. `whoCanKick`: `Corporal+ (2)` .. `General+ (6)` | `Only me (7)` (default: `Only me`).
  4. `whoCanShareLoot`: `No-one (7)` | `Any friends (0)` | `Recruit+ (1)` .. `General+ (6)`. *(Unranked non-friends `-1` can NEVER LootShare.)*
- **Kick & Ban Mechanics:**
  - Kicker must satisfy `kicker.rank >= channel.whoCanKick` AND `kicker.rank > target.rank` (cannot kick self or equal/higher rank; cannot kick JMods).
  - **Temporary Ban Duration:** **`1 hour` (`3,600,000 ms`)** from the channel. Cleared early if the channel empties to `0` members.
  - **Permanent Ban:** Owner adds target to Owner's **Ignore List** (ignored players are permanently barred from entering Owner's Clan Chat).
- **LootShare & CoinShare:**
  - Active only on designated **LootShare worlds** in multi-way PvM combat (disabled in PvP).
  - Owner enables LootShare (and optionally toggles **CoinShare**) in `590`. Each eligible member clicks the LootShare button in `589`, triggering a **2-minute (`200 ticks`) warmup timer** before participation activates.
  - **Drop Eligibility:** All LootShare-active clanmates within **`16 tiles`** (Chebyshev) of the slain NPC who participated in the kill.
  - **LootShare Potential (LSP):** Hidden per-player scalar. When a drop worth `V` (GE mid-price) goes to player `P`, `P.lsp -= V`, and every other eligible clanmate `Q` gains `Q.lsp += V / (eligibleCount - 1)`. Highest LSP has weighted advantage for the next drop. LSP decays by **10% every 24 hours** toward `0`.
  - **CoinShare:** When enabled by Owner and an eligible rare drop rolls, the server instantly lists the item on the Grand Exchange at mid-price and distributes `floor(floor(geMidPrice * 0.95) / eligibleCount)` coins (GE `-5%` minimum price boundary) directly to each eligible clanmate's ground tile as a private pile.

#### 8.2.3 Player Appearance, Masking & Overhead Icons
- **Identity Kits (`7` Body Part Slots):**
  - `Gender`: `0` (Male), `1` (Female).
  - Slots: `0: HEAD/HAIR`, `1: JAW/BEARD` (Male only; `-1` for Female), `2: TORSO`, `3: ARMS`, `4: HANDS`, `5: LEGS`, `6: FEET`.
- **Color Palettes (`5` Appearance Colors):**
  - `0: HAIR`, `1: TORSO`, `2: LEGS`, `3: FEET`, `4: SKIN`.
- **Equipment-Overrides-Body-Part Masking Rules:**
  When serializing the `APPEARANCE` update block (12 equipment/kit slots), equipped items override base identity kits according to item flags:
  - `HEAD` slot:
    - `FULL_HELM` (e.g., Rune full helm, Verac's helm): hides `HEAD/HAIR` **and** `JAW/BEARD`.
    - `MED_HELM` / `HAT` (e.g., Helm of Neitiznot, Partyhat): hides `HEAD/HAIR` only; `JAW/BEARD` remains visible.
    - `OPEN_HEAD` (e.g., Tiara, Eyepatch): preserves both `HEAD/HAIR` and `JAW/BEARD`.
  - `BODY` slot:
    - `FULL_BODY` / `PLATEBODY` (e.g., Rune platebody, Ahrim's robetop): hides `TORSO` **and** `ARMS`.
    - `SLEEVELESS_BODY` (e.g., Chainbody, Fighter torso, Bandos chestplate): hides `TORSO` only; renders kit `ARMS`.
  - `HANDS` slot: Any equipped gloves/vambraces hides kit `HANDS`.
  - `LEGS` slot: Any equipped platelegs/plateskirt/chaps/robes hides kit `LEGS`.
  - `FEET` slot: Any equipped boots hides kit `FEET`.
- **Overhead Icons (Rendered above player model):**
  - **PK / Skull Icons (`pkIcon`):** `-1` None, `0` White Skull (standard PvP), `1` Red Skull (Fight Pits / high-risk), `2–6` Bounty Hunter Target Skulls (Bronze, Silver, Green, Blue, Red wealth tiers in 2009 BH Worlds).
  - **Prayer / Curse Icons (`prayerIcon`):** `-1` None, `0` Protect from Melee, `1` Protect from Missiles, `2` Protect from Magic, `3` Retribution, `4` Redemption, `5` Smite, `12` Deflect Melee, `13` Deflect Missiles, `14` Deflect Magic, `15` Wrath, `16` Soul Split. *(Mutually exclusive — activating any overhead prayer/curse deactivates the previous one.)*

#### 8.2.4 Moderation, Report Abuse & Anti-Scam Protections
- **May 2009 Report Abuse Rework (11 May 2009):** Replaced numbered rules 1–15 with 3 top-level categories in a 2-screen UI (Screen 1: Target Name -> Screen 2: Offence Category):
  1. **Honour:** Macroing/botting, Real-World Trading, Account Sharing/Trading, Multi-logging abuse, Bug Abuse, Staff Impersonation, Scamming, Encouraging Rule Breaking, Advert Blocking.
  2. **Respect:** Offensive/Obscene Language, Discrimination, Bullying/Harassment, Solicitation, Inappropriate Username, Spamming/Disruptive Behaviour.
  3. **Security:** Asking for/Sharing Personal Details, Illegal Activity, Website Advertising.
- **60-Second Ring Buffer & Cooldown:** Submitting a report snapshots the last **60 seconds** of Public, Private, Clan, and Trade chat logs involving the reporter and reported player. Non-moderator players have a **60-second cooldown** between reports and cannot report themselves.
- **Account Moderation Flags:** `rights` (`0` Player, `1` Player Moderator [Silver Crown], `2` Jagex Moderator [Gold Crown]), `mutedUntil` (restricts player to Quick Chat only), `bannedUntil`, `pModTempMute` (PMods can issue 48-hour temp mutes with report).
- **Trade & Duel Scam Warnings:**
  - Mandatory 2-screen confirmation for both Trade and Duel Arena.
  - Removing or reducing any item stack on Trade Screen 1 triggers **flashing red `!` warnings** on both players' windows and locks the `Accept` button for **3 seconds (`5 ticks`)**.
  - Trade Screen 1 displays live **GE Market Value** of both offers and enforces the 2009 Trade Limit imbalance cap (scaled by Quest Points: `5,000 gp` base up to `60,000 gp` per 15 minutes at max QP).
  - Duel Arena highlights any modified combat/equipment rule in flashing red and resets both players' `Accept` states.

---

### 8.3 Audio & Animation Layering

#### 8.3.1 Animation (`Seq`) Priority System
Every character maintains a base **Render Animation (BAS)** (idle, walk, run, turn-90, turn-180, derived from equipped weapon) and an active **Action Animation (`Seq`)**:
- Each `SeqDefinition` defines: `id`, `priority` (`0–15`), `forcedPriority` (`0–15`), `frameLengths[]` (in `20ms` client cycles; `30 cycles = 1 game tick`), `loopOffset`, `leftHandItem`/`rightHandItem` temporary model overrides.
- **Override Rule:** Incoming animation `B` replaces currently playing animation `A` if and only if:
  `B.id === -1` (explicit reset) **OR** `A` has finished **OR** `B.priority >= A.priority`.
- Example priority hierarchy: Weapon attack (`5`) > Block/Defend (`3`) > Skilling loop (`2`) > Movement/BAS (`0`); Death (`15`) & Teleport (`10–12`) override all combat/skilling animations.

#### 8.3.2 Graphics (`SpotAnim` / GFX) Layering
- Parameters: `gfxId` (`uint16`), `height` (`uint16`, model units: `0` = ground, `92–100` = torso/head, `124` = overhead), `delay` (`uint16`, in `20ms` client cycles), `rotation` (`0–7`).
- RS2 HD (`rev 550+`) supports **dual concurrent SpotAnims** (Primary + Secondary GFX slots) so overlapping effects (e.g., Vengeance + Ice Barrage freeze + Turmoil aura) do not cancel each other.

#### 8.3.3 Forced Movement (`ForceMovement` / ExactMove)
Used for Agility obstacles, Wilderness ditch jump, Dragon Spear / knockback, and cutscene slides:
- Payload: `startLocalX, startLocalY, endLocalX, endLocalY, startCycle, endCycle, faceDirection (0=N, 1=E, 2=S, 3=W)`.
- **Server/Client Contract:** Client linearly interpolates visual model position between `start` and `end` over `[startCycle, endCycle]` (in `20ms` cycles) while ignoring normal walk queues. Server locks player input during the movement ticks and commits the authoritative `WorldTile` change atomically on the completion tick.

#### 8.3.4 Sound Effects, Ambient Audio & Music System
Three independent volume sliders in Audio Options (`interface 743`, range `0–255` + Mute, Mono/Stereo toggle):
1. **Local Sound Effects (`SoundEffect`):** Played exclusively to the triggering player (e.g., UI clicks, eating, prayer activation, level-up jingle). Params: `soundId`, `volume`, `delayCycles`, `repeatCount`.
2. **Spatial / Area Sound Effects (`AreaSound`):** Broadcast to all players within `radius` tiles (`1–15`) of origin `WorldTile` (e.g., cannon firing, tree falling, spell impact). Client attenuates volume linearly by Chebyshev distance: `effectiveVol = max(0, baseVol * (1 - dist / (radius + 1)))`.
3. **Ambient Area Sounds:** Continuous environmental loops bound to map object/region definitions (waterfalls, furnaces, wind, tavern chatter).
4. **Music Player (~600+ Tracks in Dec 2009):**
   - Each `64×64` map `regionId` maps to a default `trackId` (with sub-polygon overrides for dungeons/quest zones).
   - Entering a region in `Auto` mode cross-fades to that region's track. If the track's bit in `player.unlockedMusicBitset` is `0`, server sets the bit to `1`, sends `"You have unlocked a new music track: <Name>."`, and checks `popcount(unlockedMusicBitset) >= 500` to unlock the **Air Guitar** emote (`"You've unlocked 500 music tracks and can use a new emote!"`).

---

### 8.4 Technical Architecture & Networking Blueprint (Agent Implementation Guide)

#### 8.4.1 Authoritative Server Model
The server is the sole source of truth for all world state. **The client sends intent packets only** (`WALK`, `OP_NPC`, `OP_LOC`, `OP_OBJ`, `OP_PLAYER`, `IF_BUTTON`, `USE_ITEM_ON_*`, `CHAT`, `COMMAND`).
Every incoming packet MUST pass server-side validation before mutating state:
1. **Session & Interface Validity:** Verify player is logged in, not stunned/dead/locked (e.g., during ForceMovement/Teleport), and that the referenced `interfaceId` is currently open on the server's `InterfaceManager`.
2. **Item Ownership & Slot Integrity:** Never trust client-supplied `itemId`; look up `container[slot]` on server and assert `container[slot].id === packet.itemId && container[slot].amount > 0`.
3. **Reachability & Interaction Distance:** Validate adjacency for melee/objects/NPCs (accounting for multi-tile `size × size` footprints and bank-booth/gate wall-reach exceptions) or weapon/spell range for Ranged/Magic.
4. **Dual Line-of-Sight (LOS):**
   - **Movement Clip (`ClipFlags.MOVEMENT`):** Blocked by solid walls, water, fences, low walls, closed doors, impassable scenery.
   - **Projectile Clip (`ClipFlags.PROJECTILE`):** Passes over water, low fences, halberd-range gaps, and safespot tables; blocked only by full-height walls/pillars (`BLOCKS_PROJECTILES`).
5. **Requirements & Cooldowns:** Verify Skill levels, Quest stages, Membership flag, Rune/Ammo availability, Special Attack energy, and per-action tick cooldowns (`actionDelay`, `eatDelay`, `potionDelay`, `combatDelay`).

#### 8.4.2 Delta Entity Synchronization (GPI / GNI Architecture)
Executed once per **600ms game tick** after all world logic completes, sending delta packets to each connected player:
- **Viewport Radius:** `15` tiles Chebyshev distance (`|entity.x - player.x| <= 15 && |entity.y - player.y| <= 15 && entity.plane === player.plane`) — a `31×31` visible tile square.
- **Local Entity Caps:** Max **`255`** visible players in `localPlayers[]` and max **`255`** visible NPCs in `localNpcs[]`.
- **Per-Tick Addition Cap:** Cap newly added entities per tick (e.g., `15–40` players/tick) so crowded hubs (Grand Exchange) never overflow the `VAR_SHORT` packet buffer (`<= 5,000 bytes` safe budget).
- **Packet Structure (Bit-Packed Header + Byte-Aligned Update Blocks):**
  1. **Local Player Movement:** `0` (no update) | `1` + type (`0` mask-only, `1` 3-bit walk dir, `2` 6-bit run dirs, `3` teleport local X/Y/plane).
  2. **Existing Local Entities Loop:** For each entity in `localList`, emit `0` (no change) or `1` + movement/removal opcode (`remove` if disconnected, hidden, teleported out, or `distance > 15`).
  3. **External Entities Addition Loop:** Scan spatial index within 15 tiles; add unseen entities up to cap (`255` total / per-tick budget), flagging `APPEARANCE` mask automatically for newly visible players.
  4. **Update Mask Blocks (Byte-Aligned):** For every entity flagged `updateRequired` in steps 1–3, write a 1-to-2 byte bitmask (extended bit set if `mask >= 0x100`) followed by active payloads in deterministic revision order:
     - `APPEARANCE` (gender, icons, equipment/kits, colors, BAS, displayName, combatLevel, hidden)
     - `ANIMATION` (`animId`, `delay`)
     - `GRAPHICS` (primary & secondary: `gfxId`, `height << 16 | delay`, `rotation`)
     - `HIT_1` (`damage`, `splatType`, `hpRatio`) & `HIT_2` (`damage`, `splatType`)
     - `FACE_ENTITY` (`npcIndex` or `playerIndex + 32768`; `65535` = clear)
     - `FACE_TILE` (`orientation 0..16383` or `2*tileX + 1, 2*tileY + 1`)
     - `FORCED_CHAT` (null-terminated overhead string)
     - `CHAT` (`colorEffect`, `rights`, `huffmanBytes`)
     - `FORCE_MOVEMENT` (`startX, startY, endX, endY, startCycle, endCycle, dir`)
     - `MOVEMENT_TYPE` (walk/run/crawl override)
- **Post-Sync Cleanup:** Clear all per-tick `updateMaskFlags`, movement steps, and pending hit splats after all clients are serialized.

#### 8.4.3 Region Map Chunk Streaming
- **World Grid:** Partitioned into `64×64` tile **Map Regions** (`regionId = ((x >> 6) << 8) | (y >> 6)`), subdivided into `8×8` tile **Chunks/Zones** (`chunkX = x >> 3`, `chunkY = y >> 3`).
- **Client Local Scene:** **`104×104` tiles** (`13×13` chunks), centered on `(baseChunkX, baseChunkY)` where `baseX = (baseChunkX - 6) * 8`, `baseY = (baseChunkY - 6) * 8`.
- **Scene Rebuild Trigger:** On every tick after movement, compute player's local scene coordinates:
  `localX = player.x - baseX`, `localY = player.y - baseY`.
  If `localX < 16 || localX >= 88 || localY < 16 || localY >= 88` (within **16 tiles** of the 104×104 scene edge) OR `plane` changed across an instance boundary:
  1. Re-center `(baseChunkX, baseChunkY)` on `(player.x >> 3, player.y >> 3)`.
  2. Transmit `REBUILD_NORMAL` (with XTEA keys for surrounding `3×3` / `4×4` regions) or `REBUILD_REGION` (dynamic `13×13×4` chunk palette for instanced areas: POH, Fight Caves, Pest Control, Barrows).
  3. Re-sync local ground items, dynamic objects (`Loc` changes), and region music track.

#### 8.4.4 Persistence & Anti-Duplication Invariants
1. **Single-Instance Character Lock:**
   - Before loading a player onto World `W`, acquire an atomic distributed lock `account_lock:{accountId} -> { worldId: W, sessionId, expiresAt }` (heartbeat-renewed every 10s).
   - Reject concurrent login on World `W2` with `ResponseCode.ALREADY_LOGGED_IN (5)`.
   - On logout, flush the final character save **and await durable commit** BEFORE releasing `account_lock:{accountId}`.
2. **Atomic Transaction Boundaries:**
   - **Trade:** Both players' inventories & trade offers lock simultaneously; on dual Screen-2 accept, validate combined space + `INT32_MAX` (`2,147,483,647`) stack limits for both players, execute swap atomically in one tick, and mark both accounts dirty for immediate transactional DB flush.
   - **Grand Exchange:** Offer creation deducts coins (Buy) or items (Sell) into escrow atomically before inserting the offer into the matching engine; collection moves escrowed items/coins to inventory/bank and clears the slot in the same transaction.
   - **Death & Gravestones:** Clear dropped items from inventory/equipment **before** spawning ground items / gravestone container; if server crashes mid-tick, transactional rollback prevents both keeping and dropping items.
   - **Ground Item Pickup:** Assert `groundItem.state === ACTIVE`, transition to `CLAIMED` atomically inside the single-threaded world tick before adding to player inventory.
3. **Rollback-Safe Container Mutations (`ContainerTransaction`):**
   - Never mutate containers piecemeal. Stage all removals and additions in a transaction object; validate `(1)` every removal exists, `(2)` sufficient free slots, `(3)` no stack exceeds `2,147,483,647`, `(4)` zero-sum item conservation across non-faucet/non-sink transfers. Commit all-or-nothing.

---

### 8.5 Canonical Data Schemas (TypeScript Interfaces)

Standalone, strict TypeScript definitions covering all core 2009 RS2 systems.

```typescript
// ============================================================================
// CORE PRIMITIVES & ENUMS (RS2 2009 Canonical — Rev 550–578)
// ============================================================================

export type Int32 = number; // 32-bit signed integer (max stack: 2_147_483_647)
export type Tick = number;  // Monotonic 600ms server tick counter

export enum SkillId {
  Attack = 0, Defence = 1, Strength = 2, Hitpoints = 3, Ranged = 4,
  Prayer = 5, Magic = 6, Cooking = 7, Woodcutting = 8, Fletching = 9,
  Fishing = 10, Firemaking = 11, Crafting = 12, Smithing = 13, Mining = 14,
  Herblore = 15, Agility = 16, Thieving = 17, Slayer = 18, Farming = 19,
  Runecrafting = 20, Hunter = 21, Construction = 22, Summoning = 23,
} // Exactly 24 skills in Dec 2009 (no Dungeoneering)

export enum EquipmentSlot {
  Head = 0, Cape = 1, Neck = 2, Weapon = 3, Body = 4,
  Shield = 5, Legs = 7, Hands = 9, Feet = 10, Ring = 12, Ammo = 13,
} // 11 active wearable slots matching RS2 equipment container indices

export enum Spellbook { Standard = 0, Ancient = 1, Lunar = 2 }
export enum PrayerBook { Standard = 0, AncientCurses = 1 }
export enum HitSplatType { Miss = 0, Damage = 1, Poison = 2, Disease = 3 }

export enum ClanRank {
  NotInClan = -1, Friend = 0, Recruit = 1, Corporal = 2,
  Sergeant = 3, Lieutenant = 4, Captain = 5, General = 6, Owner = 7,
}

export enum ChatFilterMode { On = 0, Friends = 1, Off = 2, Hide = 3 }

export type WorldType =
  | 'NORMAL_F2P' | 'NORMAL_P2P'
  | 'PVP_F2P'    | 'PVP_P2P'
  | 'BH_F2P'     | 'BH_P2P' | 'BH_PLUS_ONE';

// ============================================================================
// 1. WORLD TICK, COORDINATES, QUEUES/TIMERS & 32-BIT COLLISION FLAGS
// ============================================================================

export interface GameTickState {
  tick: Tick;
  timestampMs: number;
  tickDurationMs: 600;
  pidOrder: Int32[];                // Shuffled player indices determining tick priority
  activePlayers: Int32;
  activeNpcs: Int32;
  pendingGroundItems: Int32;
  serverLoadMs: number;             // Execution time of previous tick (must stay < 600ms)
}

export interface WorldTile {
  x: Int32;                         // Global X coordinate (0..16383)
  y: Int32;                         // Global Y coordinate (0..16383)
  plane: 0 | 1 | 2 | 3;             // Height level (0 = ground)
}

export interface QueuedScript {
  id: string;
  priority: 'WEAK' | 'NORMAL' | 'STRONG' | 'SOFT';
  executeCycle: Tick;
  logoutPolicy?: 'ACCELERATE' | 'DISCARD';
}

export interface ActiveTimer {
  id: string;
  kind: 'SOFT' | 'NORMAL';
  periodTicks: Int32;
  remainingTicks: Int32;
}

/** 32-bit bitmask per tile matching Section 1.3.4 verbatim */
export interface ClipFlags {
  readonly flags: Int32;
}
export const ClipFlagBits = {
  WALL_NORTH_WEST:        0x00000001,
  WALL_NORTH:             0x00000002,
  WALL_NORTH_EAST:        0x00000004,
  WALL_EAST:              0x00000008,
  WALL_SOUTH_EAST:        0x00000010,
  WALL_SOUTH:             0x00000020,
  WALL_SOUTH_WEST:        0x00000040,
  WALL_WEST:              0x00000080,
  OBJECT_TILE:            0x00000100, // Solid Loc (blocks walk)
  WALL_NORTH_WEST_PROJ:   0x00000200,
  WALL_NORTH_PROJ:        0x00000400,
  WALL_NORTH_EAST_PROJ:   0x00000800,
  WALL_EAST_PROJ:         0x00001000,
  WALL_SOUTH_EAST_PROJ:   0x00002000,
  WALL_SOUTH_PROJ:        0x00004000,
  WALL_SOUTH_WEST_PROJ:   0x00008000,
  WALL_WEST_PROJ:         0x00010000,
  OBJECT_PROJECTILE:      0x00020000, // Blocks Ranged/Magic/Cannon LoS
  FLOOR_DECORATION:       0x00040000,
  NPC_OCCUPIED:           0x00080000, // Checked by NPC movement, ignored by players
  PLAYER_OCCUPIED:        0x00100000, // Blocking entity (e.g., Pest Control Brawler)
  FLOOR_BLOCKED:          0x00200000, // Water / lava / void (allows projectiles)
  WALL_NW_ROUTE_BLOCKER:  0x00400000, // Rev 550+ Tier 3 bank-booth/counter route blockers
  WALL_N_ROUTE_BLOCKER:   0x00800000,
  WALL_NE_ROUTE_BLOCKER:  0x01000000,
  WALL_E_ROUTE_BLOCKER:   0x02000000,
  WALL_SE_ROUTE_BLOCKER:  0x04000000,
  WALL_S_ROUTE_BLOCKER:   0x08000000,
  WALL_SW_ROUTE_BLOCKER:  0x10000000,
  WALL_W_ROUTE_BLOCKER:   0x20000000,
  LOC_ROUTE_BLOCKER:      0x40000000,
  ROOF:                   0x80000000,
} as const;

// ============================================================================
// 2. ITEMS, EQUIPMENT & COMBAT PROFILES
// ============================================================================

export interface ItemStack {
  id: Int32;
  amount: Int32;                    // 1..2_147_483_647
  charges?: Int32;                  // Optional per-instance degradation metadata (Barrows, Crystal, DFS)
}

export interface EquipmentBonuses {
  // Attack Bonuses [0..4]
  attackStab: Int32;
  attackSlash: Int32;
  attackCrush: Int32;
  attackMagic: Int32;
  attackRanged: Int32;
  // Defence Bonuses [5..10]
  defenceStab: Int32;
  defenceSlash: Int32;
  defenceCrush: Int32;
  defenceMagic: Int32;
  defenceRanged: Int32;
  defenceSummoning: Int32;          // Added with Summoning (Jan 2008)
  // Other Bonuses [11..14]
  meleeStrength: Int32;
  rangedStrength: Int32;
  magicDamagePercent: Int32;        // +10% for Ahrim's/Master Wand/Ancient/Zuriel's/Void Mace (Sep 2009)
  prayerBonus: Int32;
}

export interface ItemDefinition {
  id: Int32;
  name: string;
  examine: string;
  stackable: boolean;
  noteable: boolean;
  notedId: Int32;                   // -1 if none
  lentId: Int32;                    // -1 if not lendable
  tradeable: boolean;
  membersOnly: boolean;
  destroyable: boolean;
  coinShareEligible: boolean;
  metallicTorsoInterference?: boolean; // True on metallic BODY armour/Fighter Torso/Ahrim's top (blocks Ava's)
  weightKg: number;
  baseValue: Int32;                 // High Alch = floor(baseValue * 0.6), Low Alch = floor(baseValue * 0.4)
  geGuidePrice: Int32;
  geBuyLimit4h: Int32;
  geLimitGroupId: string | null;
  equipmentSlot: EquipmentSlot | null;
  twoHanded: boolean;
  bodyMask?: 'FULL_HELM' | 'MED_HELM' | 'OPEN_HEAD' | 'FULL_BODY' | 'SLEEVELESS_BODY' | 'NONE';
  bonuses?: EquipmentBonuses;
  attackSpeedTicks?: Int32;         // e.g., 4 = Whip/Scimitar, 5 = Longsword, 6 = Godsword
  hasSpecialAttack?: boolean;
  specialEnergyCost?: Int32;        // 0..100
  requirements?: Partial<Record<SkillId, Int32>>;
}

export interface CombatProfile {
  combatStyle: 'ACCURATE' | 'AGGRESSIVE' | 'DEFENSIVE' | 'CONTROLLED' | 'RAPID' | 'LONGRANGE' | 'MAGIC' | 'MAGIC_DEFENSIVE';
  autoRetaliate: boolean;
  specialAttackActive: boolean;
  specialEnergy: Int32;             // 0..100 (regens +10 every 50 ticks / 30s)
  recoverSpecialCooldownUntilTick: Tick; // Oct 2009 Recover Special (50-tick cooldown)
  autocastSpellId: Int32 | null;
  defensiveCasting: boolean;        // Sep 2009 Magic tab bottom-left toggle
  bonuses: EquipmentBonuses;
  combatDelayUntilTick: Tick;
  eatDelayUntilTick: Tick;
  karambwanDelayUntilTick: Tick;    // Independent combo-eat cooldown
  potionDelayUntilTick: Tick;
  inCombatUntilTick: Tick;
  lastAttackerEntityId: Int32 | null;
  poisonDamage: Int32;              // 0 = not poisoned
  poisonImmunityUntilTick: Tick;
  diseaseActive: boolean;
  antifireUntilTick: Tick;
  superAntifireUntilTick: Tick;     // Oct 2009 Super Antifire (600 ticks, 100% shieldless immunity)
  overloadState: { activeTicksRemaining: Int32; initialHitsRemaining: Int32 } | null;
  vengeanceActive: boolean;
  vengeanceCooldownUntilTick: Tick;
  teleblockedUntilTick: Tick;
  frozenUntilTick: Tick;
  freezeImmunityUntilTick: Tick;
}

// ============================================================================
// 3. SUBSYSTEM STATE CONTAINERS (SLAYER, FARMING, PVP, ECONOMY, D&DS)
// ============================================================================

export interface SlayerTaskState {
  masterId: Int32 | null;
  taskCategory: string | null;
  remainingCount: Int32;
  taskStreak: Int32;
  slayerPoints: Int32;              // Smoking Kills (Jun 2008)
  blockedTasks: string[];           // Max 5 slots (1 per 50 QP)
  unlockedSlayerHelm: boolean;
  unlockedSlayerRings: boolean;
  unlockedBroadFletching: boolean;
}

export interface FarmingPatchState {
  patchId: string;                  // Keys into Dec 2009 patch roster (5 Herb, 5 Tree, 5 Fruit, etc.)
  seedItemId: Int32 | null;
  stage: Int32;
  maxStages: Int32;
  diseaseState: 'HEALTHY' | 'DISEASED' | 'DEAD';
  compostTier: 0 | 1 | 2;           // 0 = None, 1 = Compost, 2 = Supercompost
  wateredThisStage: boolean;
  farmerPaidProtection: boolean;
  harvestLivesRemaining: Int32;
}

export interface PvpWorldState {
  skulledUntilTick: Tick;           // Permanent on PvP/BH worlds
  earningPotentialPct: number;      // 0..100 (caps at 40 in coolzones)
  bhTargetPlayerIndex: Int32 | null;
  bhTargetBarSegments: Int32;       // 0..8 (7.5 min/segment)
  bhTargetCooldownTicks: Int32;
  safezoneGraceTicks: Int32;        // 17 ticks (10s) countdown on entering safezone in combat
  leverImmunityTicks: Int32;        // 17 ticks (10s) Ardougne Cloak 3 Deserted Keep immunity
}

export interface ActiveLoanState {
  loanId: string;
  lenderAccountId: string;
  borrowerAccountId: string;
  baseItemId: Int32;
  lentItemId: Int32;
  durationHours: Int32;             // 0 = UNTIL_LOGOUT, 1..24 = timed hours
  expiresAtMs: number | null;
}

export interface AssistSessionState {
  assisterIndex: Int32;
  assistedIndex: Int32;
  enabledSkills: SkillId[];         // Subset of the 9 eligible Assist skills
}

export interface PlayerEconomyState {
  bankPin: string | null;           // 4-digit PIN
  pinUnlockedThisSession: boolean;
  insertMode: boolean;
  withdrawAsNote: boolean;
  lastWithdrawX: Int32;
  geOffers: (GrandExchangeOffer | null)[]; // Length 6 (slots 0..1 F2P, 0..5 P2P)
  geBuyLimitLedger: Record<string, { boughtQty: Int32; windowExpiresAtMs: number }>;
  tradeLimitLedger15m: { timestampMs: number; netDeltaGp: Int32 }[];
  lentOutLoanId: string | null;
  borrowedLoanId: string | null;
  returnedLoanItem: ItemStack | null;
  assistXpEarned24h: number;        // Cap 30,000 XP per rolling 24h window
  activeAssist: AssistSessionState | null;
  personalisedShops: Record<Int32, { mainStock: Record<Int32, Int32>; playerStock: Record<Int32, Int32> }>;
}

// ============================================================================
// 4. ENTITIES (PLAYER, NPC & GROUND ITEM) + UPDATE MASKS
// ============================================================================

export interface PlayerAppearance {
  gender: 0 | 1;                    // 0 = Male, 1 = Female
  kits: [Int32, Int32, Int32, Int32, Int32, Int32, Int32]; // Head, Jaw, Torso, Arms, Hands, Legs, Feet
  colors: [Int32, Int32, Int32, Int32, Int32];             // Hair, Torso, Legs, Feet, Skin
  pkIcon: Int32;                    // -1 None, 0 White, 1 Red, 2..6 BH Skulls
  prayerIcon: Int32;                // -1 None, 0..16 Overhead Prayer/Curse icon
  basId: Int32;                     // Base Render Animation ID
  hidden: boolean;
}

export interface PendingHitSplat {
  damage: Int32;
  type: HitSplatType;
  sourceEntityId: Int32;
  delayTicks: Int32;
}

export interface EntityUpdateMasks {
  appearance: boolean;
  animation?: { id: Int32; delayCycles: Int32 };
  graphicsPrimary?: { id: Int32; height: Int32; delayCycles: Int32; rotation: Int32 };
  graphicsSecondary?: { id: Int32; height: Int32; delayCycles: Int32; rotation: Int32 };
  hit1?: PendingHitSplat;
  hit2?: PendingHitSplat;
  faceEntityIndex?: Int32;          // NPC index or Player index + 32768; 65535 clears
  faceTile?: WorldTile;
  forcedChat?: string;
  chat?: { colorEffect: Int32; rights: Int32; text: string };
  forceMovement?: {
    start: WorldTile; end: WorldTile;
    startCycle: Int32; endCycle: Int32; direction: 0 | 1 | 2 | 3;
  };
}

export interface PlayerEntity {
  index: Int32;                     // 1..2047
  accountId: string;
  username: string;
  displayName: string;
  rights: 0 | 1 | 2;                // 0 = Player, 1 = PMod, 2 = JMod
  members: boolean;
  mutedUntilMs: number | null;
  tile: WorldTile;
  lastTile: WorldTile;              // Used for Follow trailing-tile dancing (§1.4.4)
  baseSceneChunk: { chunkX: Int32; chunkY: Int32 };
  delayTicks: Int32;                // Active p_delay lock (§1.6.3)
  actionQueue: QueuedScript[];      // FIFO queue (WEAK / NORMAL / STRONG / SOFT)
  activeTimers: ActiveTimer[];      // Soft & Normal player timers
  pendingTimers: ActiveTimer[];     // Migrated after timer pass (enables 1-tick flicking)
  varps: Record<Int32, Int32>;      // Backing store for all Quests, Diaries, Varbits & Morphs (§7.1.1)
  combatLevel: Int32;               // Base 3..126 + Summoning (up to 138)
  skills: Record<SkillId, { level: Int32; baseLevel: Int32; xp: number }>;
  hitpoints: Int32;                 // 0..99 (+ overheals up to 115; pre-Constitution x10)
  prayerPoints: Int32;              // 0..99 (+ altar boosts)
  prayerDrainCounter: Int32;        // Internal drain resistance accumulator (§3.1.1)
  summoningPoints: Int32;           // 0..99 (§3.5.2)
  runEnergy: number;                // 0.0..100.0 (June 2009 Agility/Rest/Musician engine)
  running: boolean;
  resting: boolean;
  homeTeleportCooldownUntilTick: Tick;
  recoilChargesRemaining: Int32;    // 1..40 player-bound Ring of Recoil counter (§2.9.4)
  forgingChargesRemaining: Int32;   // 1..140 player-bound Ring of Forging counter (§5.1.3)
  crystalSeedRechargeTier: Int32;   // 0..4 Ilfeen cost discount counter (§5.1.3)
  brawlingGloveCharges: Partial<Record<Int32, Int32>>; // Remaining charges per brawler itemId (§2.8.3)
  avaMinigameUnlocked: { castleWars: boolean; soulWars: boolean }; // (§2.9.3)
  appearance: PlayerAppearance;
  combat: CombatProfile;
  spellbook: Spellbook;
  spellbookSwapRevertTick: Tick | null; // Lunar Spellbook Swap (§3.4.4)
  prayerBook: PrayerBook;
  activePrayers: Int32[];
  quickPrayers: Int32[];            // Standard Prayer preset (§3.1.2)
  quickCurses: Int32[];             // Ancient Curses preset (§3.1.2)
  inventory: (ItemStack | null)[];  // Length 28
  equipment: Partial<Record<EquipmentSlot, ItemStack>>;
  bankTabs: ItemStack[][];          // Max 9 tabs, NO placeholders (§5.2.3)
  economy: PlayerEconomyState;      // GE, Bank PIN, Trade Limit, Lending, Assist, Split-Stock Shops
  familiar: { npcIndex: Int32; familiarId: Int32; remainingTicks: Int32; specialPoints: Int32; bobItems: (ItemStack | null)[] } | null;
  activePet: PetState | null;       // Mutually exclusive with active Summoning familiar (§3.6)
  cannon: CannonState | null;       // Active Dwarf Multicannon or Nulodion reclaim state (§2.9.1)
  activeGravestone: GravestoneEntity | null; // Active PvM gravestone (§2.8.2)
  slayer: SlayerTaskState;          // Task, streak, Smoking Kills points & blocks (§4.4.3)
  farming: {
    personalTickCounter: Int32;     // 500-tick personal clock (§4.4.4)
    patches: Record<string, FarmingPatchState>;
    boundAmuletOfNaturePatchId: string | null;
    leprechaunTools: Record<Int32, Int32>;
  };
  miscellania: MiscellaniaState;    // Kingdom coffer, approval & worker split (§4.4.5)
  pvp: PvpWorldState;               // Skull, EP, BH Target, Safezone & Lever timers (§2.8.3)
  randomEvents: {                   // Post-25 Feb 2009 non-hostile random event state (§1.7)
    points: Int32;
    nextThreshold: Int32;
    activeEventNpcIndex: Int32 | null;
    returnTile: WorldTile | null;
  };
  tolerance: { originTile: WorldTile; ticksInZone: Int32 }; // 1000-tick NPC aggro tolerance (§2.5)
  friends: { username: string; clanRank: ClanRank }[];      // Cap: 200 P2P / 100 F2P
  ignores: string[];                // Cap: 100
  activeClanOwner: string | null;
  lootShareActive: boolean;
  lootShareWarmupUntilTick: Tick;
  lootSharePotential: number;
  notes: { text: string; color: 0 | 1 | 2 | 3 }[];          // Max 30 notes, 50 chars each
  unlockedMusicIds: Int32[];        // >= 500 unlocks Air Guitar emote
  chatFilters: {
    gameFiltered: boolean;
    publicMode: ChatFilterMode;
    privateMode: ChatFilterMode;
    clanMode: ChatFilterMode;
    tradeMode: ChatFilterMode;
    assistMode: ChatFilterMode;
  };
  localPlayerIndices: Int32[];      // Max 255
  localNpcIndices: Int32[];         // Max 255
  updateMasks: EntityUpdateMasks;
}

export interface NpcEntity {
  index: Int32;                     // 0..32767
  npcId: Int32;
  name: string;
  tile: WorldTile;
  spawnTile: WorldTile;
  wanderRadius: Int32;
  size: 1 | 2 | 3 | 4 | 5;          // SW-anchored footprint
  aiState: 'IDLE' | 'AGGRO_SCAN' | 'APPROACH' | 'COMBAT' | 'RETREAT' | 'DYING' | 'RESPAWN_WAIT';
  combatLevel: Int32;
  hitpoints: Int32;
  maxHitpoints: Int32;
  stats: { attack: Int32; strength: Int32; defence: Int32; magic: Int32; ranged: Int32 };
  respawnTicks: Int32;
  aggressionMode: 'PASSIVE' | 'LEVEL_CHECK' | 'ALWAYS' | 'FACTION_GWD' | 'REVENANT_BRACKET';
  attackable: boolean;
  poisonImmune: boolean;
  cannonImmune: boolean;
  attributes: Array<'DEMON' | 'DRAGON' | 'UNDEAD' | 'GHOST' | 'KALPHITE' | 'SHADE' | 'FLYING' | 'BOSS'>;
  bonuses: EquipmentBonuses;
  attackSpeedTicks: Int32;
  attackCooldownTicks: Int32;
  maxHit: Int32;
  attackStyle: 'STAB' | 'SLASH' | 'CRUSH' | 'RANGED' | 'MAGIC' | 'DRAGONFIRE' | 'MIXED';
  revenantHealsRemaining?: Int32;   // Finite food supply for Wilderness Revenants (§6.3.10)
  slayerLevelReq: Int32;
  dropTableId: Int32;
  damageMap: Record<string, Int32>; // accountId -> total damage for drop/Slayer ownership (§6.1.4)
  softTimer: ActiveTimer | null;    // Max 1 soft timer slot per NPC (§1.6.2)
  ownerPlayerIndex: Int32 | null;   // Non-null for Summoning familiars, pets, randoms & quest spawns
  updateMasks: EntityUpdateMasks;
}

export interface GroundItemEntity {
  uid: string;
  item: ItemStack;
  tile: WorldTile;
  ownerAccountId: string | null;
  visibility: 'PRIVATE' | 'PUBLIC' | 'GLOBAL_SPAWN';
  ticksUntilTransition: Int32;
  suppressPublicTradeLimit: boolean; // True if > 3,000 gp / exceeds 2009 trade limit (§5.1.4)
}

// ============================================================================
// 5. PRAYERS, SPELLS, FAMILIARS, SKILLING, DROPS, QUESTS, GE, CLANS & WORLD
// ============================================================================

export interface PrayerDefinition {
  id: Int32;
  name: string;
  book: PrayerBook;
  levelReq: Int32;
  drainEffect: Int32;               // Drain resistance points per tick
  overheadIcon: Int32 | null;       // Mutually exclusive if non-null
  exclusiveGroup: string[];         // Deactivates prayers in matching groups
  statModifiers?: {
    attackMult?: number;
    strengthMult?: number;
    defenceMult?: number;
    rangedMult?: number;
    magicMult?: number;
    dynamicTargetScale?: boolean;   // True for Turmoil (Ancient Curses)
  };
  specialEffect?: 'PROTECT_ITEM' | 'SMITE' | 'REDEMPTION' | 'RETRIBUTION' | 'DEFLECT' | 'SOUL_SPLIT' | 'WRATH' | 'SAP' | 'LEECH' | 'BERSERKER';
}

export interface SpellDefinition {
  id: Int32;
  name: string;
  spellbook: Spellbook;
  category: 'COMBAT' | 'TELEPORT' | 'SKILL' | 'MISC'; // 2009 Spellbook filter buttons
  levelReq: Int32;
  baseXp: number;
  baseMaxHit?: Int32;
  autocastable: boolean;            // False for Lunar; True for Standard/Ancient combat spells
  multiTargetRadius?: Int32;        // e.g., 1 (3x3) for Burst/Barrage
  freezeTicks?: Int32;              // e.g., 33 ticks (20s) for Ice Barrage
  runes: ItemStack[];
  castAnimId: Int32;
  castGfxId?: Int32;
  projectileId?: Int32;
  impactGfxId?: Int32;
}

export interface FamiliarDefinition {
  id: Int32;
  pouchItemId: Int32;
  scrollItemId: Int32;
  npcId: Int32;
  name: string;
  levelReq: Int32;
  summoningPointsCost: Int32;
  durationTicks: Int32;             // e.g., 5800..6400 ticks for Pack Yak / Steel Titan
  specialMoveName: string;
  specialMoveCost: Int32;           // Out of 60 familiar special points
  bobCapacity: Int32;               // 0 for non-BoB, up to 30 for Pack Yak
  passiveType: 'COMBAT' | 'BOB' | 'FORAGER' | 'HEALER' | 'SKILL_BOOST' | 'TELEPORT';
  skillBoost?: { skill: SkillId; flatBoost: Int32; invisible: boolean };
}

export interface SkillActionDefinition {
  id: string;
  skill: SkillId;
  levelReq: Int32;
  xpAwarded: number;
  cycleTicks: Int32;
  requiredTools: Int32[];
  consumedItems: ItemStack[];
  producedItems: ItemStack[];
  animationId: Int32;
  soundId?: Int32;
  successFormula: {
    lowChanceAt1: Int32;            // 0..255 out of 256 interpolation at Lvl 1
    highChanceAt99: Int32;          // 0..255 out of 256 interpolation at Lvl 99
  };
  depletionChance?: number;         // 0.0..1.0 per successful gather
  respawnTicks?: Int32;
}

export interface DropTableEntry {
  itemId: Int32;
  minAmount: Int32;
  maxAmount: Int32;
  weight: Int32;                    // Numerator over table totalWeight (0 = Always)
  membersOnly: boolean;
  announceLootShare?: boolean;
}

export interface DropTableDefinition {
  id: Int32;
  alwaysDrops: DropTableEntry[];
  mainTableTotalWeight: Int32;
  mainTable: DropTableEntry[];
  rareDropTableWeight: Int32;       // Roll into RDT (Gem/Mega-Rare modified by Ring of Wealth)
  charmWeights?: { gold: number; green: number; crimson: number; blue: number; none: number };
}

export interface QuestDefinition {
  id: Int32;
  name: string;
  membersOnly: boolean;
  difficulty: 'NOVICE' | 'INTERMEDIATE' | 'EXPERIENCED' | 'MASTER' | 'GRANDMASTER';
  questPointsReward: Int32;
  varpId: Int32;
  varbitId?: Int32;
  notStartedValue: Int32;
  completedValue: Int32;
  skillRequirements: Partial<Record<SkillId, Int32>>;
  questPrerequisites: Int32[];
  xpRewards: Partial<Record<SkillId, number>>;
}

export interface GrandExchangeOffer {
  offerId: string;
  slot: 0 | 1 | 2 | 3 | 4 | 5;      // 6 slots P2P (2 slots F2P)
  ownerAccountId: string;
  type: 'BUY' | 'SELL';
  itemId: Int32;
  quantityTotal: Int32;
  quantityFilled: Int32;
  pricePerItem: Int32;              // Constrained within +/-5% of daily guide price
  coinsSpentOrEarned: number;       // Accumulated matched value (supports > INT32_MAX total)
  collectionBox: [ItemStack | null, ItemStack | null];
  state: 'ACTIVE' | 'PARTIAL' | 'PAUSED_LIM' | 'OUT_OF_RNG' | 'COMPLETED' | 'ABORTED';
  prioritySeq: number;              // Monotonic price-time FIFO sequence
  createdAtMs: number;
}

export interface ClanChannelState {
  ownerUsername: string;
  channelName: string;
  whoCanEnter: ClanRank;
  whoCanTalk: ClanRank;
  whoCanKick: ClanRank;
  whoCanShareLoot: ClanRank;        // Min Friend (0); NotInClan (-1) disallowed
  coinShareEnabled: boolean;
  members: { username: string; displayName: string; worldId: Int32; rank: ClanRank }[]; // Max 100
  tempBans: Record<string, number>; // username -> expiresAtMs (now + 3_600_000)
}

export interface CannonState {
  ownerAccountId: string;
  tile: WorldTile;
  facingDir: 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7; // N, NE, E, SE, S, SW, W, NW (clockwise 1/tick)
  cannonballsLoaded: Int32;         // 0..30
  decayTicksRemaining: Int32;       // 2500 ticks (25 min); warn at 500 remaining
  reclaimableAtNulodion: boolean;
}

export interface MiscellaniaState {
  approvalRating: number;           // 25.0..100.0 (-1.0/day Throne, -2.5/day Royal Trouble)
  cofferCoins: Int32;               // Optimal cap 750_000 gp (Royal Trouble) / 500_000 gp
  workersAllocated: {
    herbs: Int32; maples: Int32; coal: Int32;
    flax: Int32; fish: Int32; hardwood: Int32;
  };                                // Sum <= 15 (Royal Trouble) or 10; max 10 per resource
  lastTickEpochMs: number;
}

export interface PetState {
  petItemId: Int32;
  npcId: Int32;
  speciesType: 'CAT' | 'SUMMONING_PET';
  catStage?: 'KITTEN' | 'CAT' | 'OVERGROWN' | 'WILY' | 'LAZY' | 'HELLCAT';
  growthPct: number;                // 0..100
  hungerPct: number;                // 0..100 (runs away permanently at 100)
  menagerieStoredIds: Int32[];
}

export interface GravestoneEntity {
  ownerAccountId: string;
  worldId: Int32;
  tile: WorldTile;
  tier: 'MEMORIAL' | 'FLAG' | 'SMALL' | 'ORNATE' | 'FONT' | 'GOD_SYMBOL' | 'ANGEL_OF_DEATH';
  ticksRemaining: Int32;            // Base 300..600 ticks (3..6 min); up to 6000 (60 min) if blessed
  blessed: boolean;
  items: ItemStack[];               // Includes dropped BoB items in static PvM
}

/** Root Authoritative World State Container wiring all subsystems end-to-end */
export interface WorldServerState {
  worldId: Int32;
  worldType: WorldType;
  enable2009TradeLimit: boolean;
  tickState: GameTickState;
  players: (PlayerEntity | null)[]; // Slots 1..2047 (0 reserved null)
  npcs: (NpcEntity | null)[];       // Slots 0..32767
  groundItemsByZone: Record<Int32, GroundItemEntity[]>;
  activeCannons: Record<string, CannonState>;
  activeGravestones: Record<string, GravestoneEntity>;
  geOrderBooks: Record<Int32, { bids: GrandExchangeOffer[]; asks: GrandExchangeOffer[] }>;
  activeLoans: Record<string, ActiveLoanState>;
  clanChannels: Record<string, ClanChannelState>;
}
```

---

### 8.6 Agent Implementation & Verification Test Matrix

An autonomous coding agent implementing this 2009 RuneScape specification MUST pass every invariant and acceptance test below before declaring compliance.

| Test ID | Domain | Verification Case / Invariant | Deterministic Expected Result |
| :--- | :--- | :--- | :--- |
| **T-01** | **XP & Level Table** | Compute `xpForLevel(L)` for `L ∈ {1, 2, 50, 92, 99}` and clamp XP at cap. | `L1 = 0`, `L2 = 83`, `L50 = 101,333`, `L92 = 6,517,253` (~50% of 99), `L99 = 13,034,431`; XP strictly capped at `200,000,000.0`. |
| **T-02** | **2009 Combat Level** | Calculate Combat Level with `99` in all combat stats + `1` Summoning vs `99` Summoning. | `99` Attack/Str/Def/HP/Prayer + `1` Summoning = **`126`**; with `99` Summoning = **`138`** (`floor(0.25 * (Def + HP + floor(Pray/2) + floor(Summ/2)) + max(0.325*(Att+Str), 0.325*floor(1.5*Rng), 0.325*floor(1.5*Mag)))`). |
| **T-03** | **Hit Chance & Accuracy** | Evaluate `hitChance(A, D)` when `A > D` vs `A <= D`. | `A > D => 1 - (D + 2) / (2 * (A + 1))`; `A <= D => A / (2 * (D + 1))`. Strictly bounded `(0, 1)`. |
| **T-04** | **Dragon Claws 4-Hit Spec** | Simulate all 5 accuracy-roll branches of Dragon Claws special attack (`50%` spec, `maxHit = M`). | Branch 1 (1st hits): `[h1, floor(h1/2), floor(h1/4), floor(h1/4)+1]` where `h1 ∈ [floor(M/2), M-1]`. Branch 2 (1st misses, 2nd hits): `[0, h2, floor(h2/2), floor(h2/2)+1]` (`h2 ∈ [floor(3M/8), floor(7M/8)]`). Branch 3 (1st–2nd miss, 3rd hits): `[0, 0, h3, h3+1]` (`h3 ∈ [floor(M/4), floor(3M/4)]`). Branch 4 (1st–3rd miss, 4th hits): `[0, 0, 0, h4]` (`h4 ∈ [floor(M/4), floor(5M/4)]`). Branch 5 (all 4 miss): `[0,0,1,1]` or `[0,0,0,0]` per §2.6. |
| **T-05** | **600ms Tick Ordering & PID** | Two players simultaneously attack each other on tick `T` with fatal damage. | Strictly follows §1.2.2 pipeline: `1. Login/Inbound Packets/World Timers -> 2. NPCs (ascending index) -> 3. Players in shuffled PID order (Queues -> Timers -> Movement -> Combat) -> 4. Zone/GPI/GNI Sync -> 5. Flush & Mask Reset`. Player processed first in PID order resolves lethal hit first. |
| **T-06** | **GE ±5% Band & Matching** | Item guide price = `10,000 gp`. Attempt Buy at `10,600` (reject); post Sell at `9,800` then Buy at `10,200`. | `10,600` rejected (exceeds `[9,500, 10,500]` ±5% band). Buy `10,200` matches resting Sell `9,800` at **`9,800 gp`** (resting price); Buyer receives item + **`400 gp` refund** in collection box. |
| **T-07** | **GE & Trade Anti-Dupe** | Concurrent cancel + match on GE; Trade of `2,147,483,647` coins + `1` coin; simultaneous login on World 1 & World 2. | GE state machine serializes cancel/match (never emits both item and refund). Trade rejects `INT32_MAX` overflow atomically with zero state mutation. World 2 login rejected with `ALREADY_LOGGED_IN` until World 1 save commits and releases lock. |
| **T-08** | **Farming Growth Windows** | Plant Herbs (20-min cycle) with Supercompost; log out/in across a growth window boundary. | Patch advances 1 stage per aligned global 20-min window; logging in/out does not double-advance; Supercompost reduces disease roll; Gardener payment sets `farmerPaidProtection = true` (0% death rate). |
| **T-09** | **Pathfinding & Safespot Geometry** | `2×2` NPC chases player behind a `1×1` pillar (East/West vs North/South); player attacks with Ranged over a low fence. | NPC uses dumb-pathing (prioritizes X-axis then Y-axis), getting stuck on `1×1` obstacle when aligned on blocked axis. Ranged attack succeeds because fence sets `OBJECT_TILE` (blocks movement) without `OBJECT_PROJECTILE` (allows LOS). |
| **T-10** | **Ancient Curses: Turmoil & Soul Split** | Activate Turmoil at `99` Att/Str/Def against target with `99` Att/Str/Def; hit `40` with Soul Split active; enable Protect from Melee. | Turmoil sets effective levels to `99 + floor(99*0.15) + min(14, floor(99*0.15)) = 127` Att/Def and `99 + floor(99*0.23) + min(9, floor(99*0.10)) = 130` Str (draining target `-15%` Att/Def, `-10%` Str). Soul Split heals `floor(40 * 0.20) = 8 HP` and drains PvP target Prayer by `8`. Enabling Protect from Melee deactivates Soul Split. |
| **T-11** | **GPI/GNI Viewport & Scene Rebuild** | Place 300 players within 10 tiles; move player to `localX = 15`. | Client receives at most `255` players in `localPlayers[]` and `0` entities beyond Chebyshev distance `15`. Reaching `localX < 16` immediately triggers `REBUILD_NORMAL` re-centering `104×104` scene on player's chunk. |
| **T-12** | **2009 UI & Social Invariants** | Add 31st Note / 51-char Note; F2P adds 101st Friend; Clan Corporal kicks Sergeant; unlock 500th Music Track; switch Spellbook filter. | 31st Note rejected & Note text truncated/rejected at 50 chars. F2P 101st Friend rejected (`cap = 100`; P2P `cap = 200`). Corporal kick of Sergeant rejected (`kicker.rank <= target.rank`). 500th track unlocks **Air Guitar** emote. Magic Spellbook filters toggle Combat/Teleport/Skill/Misc visibility without staff requirement for autocast. |
| **T-13** | **Dwarf Multicannon & Boosts** | Load `30` cannonballs in Multi-Way vs Single-Way; test 25-min decay; test Crystal Saw + POH Tea Construction boost. | Cannon rotates clockwise `1` dir/tick (`8` ticks/rev), hits up to `30` max hit (`2.0×` Ranged XP, `0` HP XP), decays after `2,500` ticks (reclaimable free from Nulodion). Crystal Saw (`+3` invisible) stacks with Gilded Tea (`+3` visible) for `+6` effective Construction. |
| **T-14** | **Miscellania, Pets & Death** | Run Miscellania daily tick (`750k` coffer, `100%` approval, Royal Trouble); die in POH vs Instanced Quest Boss vs Static PvM with full Pack Yak. | Miscellania deducts `75,000 gp` and yields scaled resources (`-2.5%` daily approval decay). POH death is safe (`0` lost). Instanced Quest Boss death loses all non-kept items permanently. Static PvM death places unkept items + Pack Yak BoB contents under a `3–6 min` Gravestone. |
| **T-15** | **Ava's Devices, Recoil & Obsidian** | Fire 1,000 Rune Arrows wearing Accumulator + Black D'hide Body vs Fighter Torso; take `19` dmg & `1` dmg wearing Ring of Recoil at `2` charges left, then swap to new ring; swing Tzhaar-ket-om w/ Berserker Necklace. | Accumulator saves `~72%`, drops `~8%`, breaks `~20%` with Black D'hide, and saves **`0%`** with Fighter Torso (`metallicTorsoInterference = true`). Hit of `19` deals `floor(19*0.10)+1 = 2` recoil (shattering ring #1 & resetting player counter to `40`); if at `1` charge left, `19` dmg deals `1` recoil, shatters ring, and fresh ring starts at `40`. Berserker Necklace multiplies Tzhaar-ket-om Max Hit by `1.20x` (`-10` Atk, `-20` Def). |
| **T-16** | **2009 Potions, Brews & Spicy Stews** | Drink Saradomin Brew at `99/99` all stats, then Super Restore; test Overload 25-tick refresh after Sara Brew; smelt Iron at Lvl `45` Smithing; eat 3-dose Orange vs Brown Spicy Stew. | Sara Brew sets HP `115/99` (`+floor(0.15*99)+2`), Def `120/99` (`+floor(0.20*99)+2`), and drains Att/Str/Mag/Rng to `88` (`99 - (floor(0.10*99)+2)`). Super Restore restores `+32` (`floor(0.25*99)+8`) to all drained skills, Prayer, and Summoning. Overload re-applies `125/122/106` every `25` ticks. Iron smelting at Lvl `45` succeeds at flat **`50%`** (`80%` scaling is Mar 2010 — excluded). Orange Spice affects Smithing/Construction/RC; Brown affects Herblore/Farming/Mining; **Super Combat Potion does not exist**. |
| **T-17** | **Revenants, Ditch/Levers & Brawlers** | Spawn Revenant Dragon (`Lvl 135`) on Normal P2P vs PvP World; cross Wilderness Ditch; pull East Ardougne lever w/ Ardougne Cloak 3 vs while Teleblocked; offer Dragon Bones on POH Gilded Altar w/ Prayer Brawlers on PvP vs Normal world. | Revenants spawn ONLY on Normal worlds, aggro iff `R ∈ [CL - Wildy, CL + Wildy]`, take `+20%` melee from Salve `(e)`, cast 5m Teleblock + Ice freeze, and heal `<=50% HP` up to `20` times. Ditch enforces `3`-tick `ForceMovement`. Ardougne lever grants `17`-tick (`10s`) PvP immunity w/ Cloak 3; Deserted Keep/Mage Bank levers fail if Teleblocked. Prayer Brawlers yield `252 * 1.5 = 378 XP`/bone on PvP-world POH (`4.0x` in PvP/BH Wildy; `1.0x` on Normal worlds) and High Alch for `30,000 gp` at `1` charge. |
| **T-18** | **2009 Farming Patches & Skill Guilds** | Attempt to plant a 2nd Spirit Tree at `86` Farming; disease-roll Trollheim Herb patch; enter Mining Guild (`60` Mine) & Warriors' Guild (`64` Atk + `62` Str boosted to `132` via Super pots). | 2nd Spirit Tree rejected (`max = 1` in Dec 2009; `5` Herb, `5` Tree, `5` Fruit Tree, `4` Hops, `4` Bush patches total). Trollheim Herb patch has `0%` disease rate. Mining Guild grants **`+0` invisible boost** (`37` Coal, `5` Mithril). Warriors' Guild rejects boosted stats (`BaseAtk + BaseStr = 126 < 130`) and Cyclopes cap at **Rune Defender** (no Dragon Defender). |

---
