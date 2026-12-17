#!/usr/bin/env python3
"""
tools/convert_cache.py — Zero-dependency RS2 Build 578 flat cache -> Voidscape .rpak converter.

Packs a Build 578 OpenRS2 flat cache (--cache <dir>) + xteas.json (--xteas <path>)
directly into Voidscape's native .rpak archive format (LZ4-compressed chunks,
CRC32C Castagnoli per-chunk checksums, BLAKE3-256 archive root digest) and
optionally emits a typed Kahlua Lua 5.5 region interaction scaffold (--emit-kahlua).

Python 3 standard library ONLY — zero external pip dependencies.
"""

import argparse
import bz2
import concurrent.futures
import gzip
import hashlib
import json
import os
import struct
import sys
import time
import tomllib
from typing import Any, Dict, List, Optional, Sequence, Set, Tuple

# ---- Voidscape .rpak Format Constants (common/rpak.hydro) ----

RPAK_MAGIC = 0x4B415052  # "RPAK" little-endian
RPAK_VERSION = 1
RPAK_FLAG_LZ4 = 1
RPAK_FLAG_SORTED_TOC = 2
RPAK_HEADER_SIZE = 64
RPAK_TOC_ENTRY_SIZE = 48

RPAK_TYPE_PALETTE = 20
RPAK_TYPE_REGION_MAP = 21
RPAK_TYPE_REGION_COLL = 22
RPAK_TYPE_REGION_LOCS = 23
RPAK_TYPE_MODEL = 24
RPAK_TYPE_SPRITE = 25
RPAK_TYPE_FONT = 26
RPAK_TYPE_LOC_DEFS = 27
RPAK_TYPE_ANIM = 28
RPAK_TYPE_ANIM_BASE = 29
RPAK_TYPE_VSKIN = 30
RPAK_TYPE_LOC_ANIMS = 31
RPAK_TYPE_NPC_DEFS = 32
RPAK_TYPE_ITEM_DEFS = 33
RPAK_TYPE_IDK = 34
RPAK_TYPE_REGION_LINKS = 35
RPAK_TYPE_AUDIO_SFX = 36
RPAK_TYPE_AUDIO_MUSIC = 37
RPAK_TYPE_AUDIO_JINGLE = 38
RPAK_TYPE_AUDIO_PATCH = 39
RPAK_TYPE_AUDIO_VORBIS = 40
RPAK_TYPE_AUDIO_ENUMS = 41

LINK_DIR_UP = 1
LINK_DIR_DOWN = 2
LINK_DIR_PORTAL = 3
LINK_FLAG_SAME_TILE = 1

# Exhaustive Build 578 premium / members / toll / border access gates removed during world baking
# (verified globally against idx 16 + all 1,265 decrypted regions: zero reuse on ordinary buildings/farms)
PREMIUM_GATE_OBJ_IDS = frozenset({
    28690, 28691,                                           # Taverley members gate (45_53)
    24369, 24370,                                           # Falador SW/Taverley, Karamja/Brimhaven, Varrock NE/Silvarea borders
    35549, 35551,                                           # Al Kharid <-> Lumbridge 10gp toll gate (51_50)
    45852, 45853,                                           # Al Kharid N <-> Digsite border gate (51_52)
    24560, 24561,                                           # Varrock East Fence <-> Digsite border gate (51_53)
    45845, 45846,                                           # Barbarian Village <-> Edgeville border gate (48_53)
    35400, 35542, 35543, 35544, 35545, 35546, 35547, 35548, # Shantay Pass desert barrier (51_48)
    1596, 1597,                                             # Wilderness F2P <-> Members fence gates (6 pairs)
    29319, 29320,                                           # Edgeville Dungeon <-> Wilderness members gate (48_154)
    27852, 27854,                                           # Duel Arena members tournament gate (52_51)
    27845, 27847,                                           # Al Kharid Palace East unopenable gate (51_50)
    46282, 46283, 46307, 31152,                             # Varrock Sawmill members gates & west office door (51_54)
    26810,                                                  # Cooking Guild members bank door (49_53)
    3944, 3945,                                             # Arandar Pass <-> Tirannwn/Elf Lands huge gate (37_52)
    9738, 9330,                                             # East <-> West Ardougne wall doors (39_51)
    190,                                                    # Tree Gnome Stronghold 5x2 main gate (38_52)
    3506, 3507,                                             # Mort Myre Swamp gate (53_54)
    9038, 9039,                                             # Tai Bwo Wannai Hardwood Grove toll gate (44_48)
    12045, 12047,                                           # Zanaris Market diamond toll gates (38_69)
})

# Coordinate-specific removals for shared IDs (obj_id, wx, wy, plane)
PREMIUM_GATE_COORDS = frozenset({
    (3550, 3303, 3116, 0), (3550, 3305, 3116, 0),           # Shantay Pass inner walls under pass tiles
    (20391, 3283, 2809, 0), (20391, 3284, 2809, 0),         # Sophanem plague gate (do NOT open empty Menaphos!)
})

# Ground tiles where m<rx>_<ry> tile_flags & 1 (CLIP_GROUND) was baked under a removed border gate (wx, wy, plane)
PREMIUM_GATE_CLEAR_GROUND = frozenset({
    (2384, 3334, 0), (2385, 3334, 0), (2386, 3334, 0), (2387, 3334, 0), # Arandar Pass
    (2558, 3299, 0), (2558, 3300, 0),                                   # East <-> West Ardougne wall
})

NPC_MODEL_ID_BASE = 910000
ITEM_MODEL_ID_BASE = 920000
WORN_MALE_MODEL_BASE = 940000
WORN_FEMALE_MODEL_BASE = 960000

# Canonical Dec 2009 Lumbridge & Misthalin starter NPCs packed with full Build 578 3D models & defs
WORLD_NPC_IDS: Tuple[int, ...] = (
    0,     # Hans
    1,     # Man
    2,     # Man
    4,     # Woman
    41,    # Chicken
    43,    # Sheep
    81,    # Cow
    86,    # Giant rat
    100,   # Goblin (lv 2)
    101,   # Goblin (lv 5)
    278,   # Cook
    456,   # Father Aereck
    519,   # Bob
    520,   # Shopkeeper
    521,   # Shop assistant
    705,   # Melee instructor (Harlan)
    741,   # Duke Horacio
    1861,  # Ranged instructor (Nemarti)
    2238,  # Donie
    2244,  # Lumbridge Sage
    4474,  # Magic dummy (Combat training)
    4707,  # Magic instructor (Mikasi)
    4906,  # Wilfred (Woodcutting tutor)
    5913,  # Banker
    7891,  # Melee dummy (Combat training)
)

# Canonical Dec 2009 Lumbridge + F2P/Members ground, starter, combat, equipment, quest & skilling items packed with Build 578 3D models & defs (352 items)
WORLD_ITEM_IDS: Tuple[int, ...] = (
    39, 40, 41, 42, 43, 44,                          # Bronze..Rune arrowtips
    50, 52, 53, 54, 60, 64, 68, 72,                  # Unstrung shortbows & arrow shafts
    91, 99, 113, 115, 117, 119,                      # Unf potions & Strength potions
    121, 123, 125, 133, 135, 137, 139, 141, 143,     # Attack, Defence, Prayer potions (3..1)
    145, 147, 149, 157, 159, 161, 163, 165, 167,     # Super attack/strength/defence (3..1)
    169, 171, 173, 175, 177, 179, 181, 183, 185,     # Ranging, Antipoison, Super antipoison (3..1)
    199, 207, 219, 221, 223, 227, 229, 231,          # Grimy herbs, herblore secondaries, vials
    249, 257, 269,                                   # Clean herbs (guam, ranarr, torstol)
    290, 291,                                        # Research package & Research notes (Rune Mysteries)
    301, 303, 307, 309, 313, 314,                    # Fishing gear, bait & feathers
    315, 317, 323, 329, 331, 333, 335,               # Shrimps, burnt fish, salmon, trout
    371, 373, 377, 379, 383, 385,                    # Swordfish, lobster, shark
    436, 438, 440, 442, 444, 447, 449, 451, 453,     # Ores & coal
    526, 536,                                        # Bones & Dragon bones
    552, 553,                                        # Ghostspeak amulet & Muddy skull (Restless Ghost)
    554, 555, 556, 557, 558, 559, 560, 561, 562, 563, 564, 565, 566,  # Runes
    590, 592,                                        # Tinderbox & Ashes
    776,                                             # Goldsmith gauntlets
    841, 843, 849, 853, 857, 861,                    # Shortbows (normal..magic)
    882, 884, 886, 888, 890, 892,                    # Bronze..Rune arrows
    946, 952, 960, 995,                              # Knife, Spade, Plank, Coins
    1007, 1019, 1052, 1059, 1061,                    # Capes, leather gloves & boots
    1067, 1069, 1071, 1073, 1075, 1079,              # Bronze..Rune platelegs
    1095, 1103,                                      # Leather chaps & Bronze chainbody
    1115, 1117, 1119, 1121, 1123, 1127, 1129,        # Platebodies & Leather body
    1139, 1153, 1155, 1157, 1159, 1161, 1163, 1169,  # Helms & Coif
    1171, 1189, 1191, 1193, 1197, 1199, 1201,        # Wooden shield & Bronze..Rune kiteshields
    1203, 1205, 1207, 1209, 1211, 1213, 1215,        # Bronze..Dragon daggers
    1265, 1267, 1269, 1271, 1273, 1275,              # Bronze..Rune pickaxes
    1277,                                            # Bronze sword
    1321, 1323, 1325, 1329, 1331, 1333,              # Bronze..Rune scimitars
    1349, 1351, 1353, 1355, 1357, 1359,              # Bronze..Rune hatchets
    1381, 1383, 1385, 1387,                          # Elemental staves
    1393, 1395, 1397, 1399, 1401, 1403, 1405, 1407,  # Battlestaves & Mystic staves
    1436, 1438,                                      # Rune essence & Air talisman
    1511, 1513, 1515, 1517, 1519, 1521,              # Normal..Magic logs
    1601, 1603, 1605, 1607, 1615,                    # Cut gems
    1617, 1619, 1621, 1623, 1631,                    # Uncut gems
    1704, 1725, 1727, 1731,                          # Amulets
    1733, 1734, 1735, 1737, 1739, 1741,              # Needle, thread, shears, wool, cowhide, leather
    1755, 1759, 1761, 1777, 1779, 1787,              # Chisel, ball of wool, clay, bowstring, flax, unfired pot
    1891, 1893, 1895,                                # Cake, 2/3 cake, slice of cake
    1925, 1927, 1931, 1933, 1935, 1942, 1944, 1965,  # Bucket, milk, pot, flour, jug, potato, egg, cabbage
    2140, 2142, 2309, 2347,                          # Cooked chicken, cooked meat, bread, hammer
    2349, 2351, 2353, 2355, 2357, 2359, 2361, 2363,  # Smelted bars (bronze..runite)
    2428, 2432, 2434, 2436, 2440, 2442, 2444, 2446, 2448,  # 4-dose potions
    2528, 2550, 2568,                                # Genie lamp, Ring of recoil, Ring of forging
    3000, 3004, 3024, 3026, 3028, 3030,              # Snapdragon & Super restore (4..1)
    3040, 3042, 3044, 3046, 3051, 3053, 3054,        # Magic potions, grimy snapdragon, lava staves
    3144, 4081, 4121, 4131, 4151, 4675,              # Karambwan, salve amulet, boots, whip, ancient staff
    5291, 5295, 5304, 5318, 5341, 5343,              # Farming seeds, rake & seed dibber
    5698, 6032, 6034, 6036,                          # Dragon dagger (p++), composts, plant cure
    6562, 6563, 6685, 6687, 6689, 6691, 6693,        # Mud staves, Saradomin brews, crushed nest
    6737, 6739, 7409, 7936,                          # Berserker ring, dragon hatchet, secateurs, pure essence
    8778, 8780, 8782, 8794,                          # Construction planks & saw
    9075, 9144, 9185,                                # Astral rune, runite bolts, rune crossbow
    10006, 10008, 10034, 10088, 10091,               # Hunter traps, red chinchompa, feathers
    10499, 10588, 11736, 11738,                      # Ava's accumulator, salve (e), steam staves
    12007, 12029, 12031, 12047, 12093, 12155,        # Summoning pouches
    12158, 12159, 12160, 12161, 12162, 12163, 12183, # Summoning charms & spirit shards
    12539, 12790, 13263, 13560,                      # Grenwall spikes, steel titan, slayer helm, explorer's ring
    14484, 15259, 15270, 15272,                      # Dragon claws, dragon pickaxe, rocktails
    15309, 15313, 15317, 15321, 15325,               # Extreme potions
    15332, 15333, 15334, 15335,                      # Overload (4..1)
)

# Verified Build 578 per-NPC (stand, walk, attack, death) skeletal sequence map
NPC_ANIM_PROFILES: Dict[int, Tuple[int, int, int, int]] = {
    # Humanoid town/castle NPCs (AnimBase 0)
    0:    (9870, 9869,  422, 7185),  # Hans
    1:    ( 808,  819,  422, 7185),  # Man
    2:    ( 808,  819,  422, 7185),  # Man
    4:    ( 808,  819,  422, 7185),  # Woman
    278:  (9870, 9869,  422, 7185),  # Cook
    456:  (9870, 9869,  422, 7185),  # Father Aereck
    519:  (12290, 12291, 422, 7185), # Bob
    520:  (12290, 12291, 422, 7185), # Shopkeeper
    521:  (9870, 9869,  422, 7185),  # Shop assistant
    705:  (9868, 9869,  422, 7185),  # Melee instructor (Harlan)
    741:  (9870, 9869,  422, 7185),  # Duke Horacio
    1861: (9870, 9869,  422, 7185),  # Ranged instructor (Nemarti)
    2238: (4857, 4858,  422, 7185),  # Donie
    2244: (12296, 12296, 12296, 12296), # Lumbridge Sage (BASType 1627, AnimBase 2616 — stationary expressive idle)
    4707: (9119, 9676,  422, 7185),  # Magic instructor (Mikasi)
    4906: (9870, 9869,  422, 7185),  # Wilfred
    5913: ( 808,  819,  422, 7185),  # Banker
    # Non-human Lumbridge NPCs
    41:   (5386, 5385, 5387, 5389),  # Chicken (AnimBase 1255)
    43:   (5335, 5334, 5337, 5343),  # Sheep (AnimBase 1247)
    81:   (5852, 5848, 5849, 5851),  # Cow (AnimBase 1338)
    86:   (4932, 4931, 4933, 4935),  # Giant rat (AnimBase 1152)
    100:  (6181, 6180, 6184, 6182),  # Goblin lv2 (AnimBase 1415)
    101:  (6186, 6187, 6189, 6190),  # Goblin lv5 (AnimBase 1415)
}

RPAK_ANIM_MAGIC_SKEL = 0x534B454C  # "SKEL" little-endian

RS578_MAX_VERTS = 4096
RS578_MAX_FACES = 4096
LOC_ANIM_MAX_VERTS = 1024
PIPELINE_SCHEMA_VER = "b578-v2-full-idk-login744"

PLAYER_PART_IDS = (230, 249, 292, 151, 176, 40250, 181)
GOBLIN_PART_IDS = (24458, 24482, 24431, 24472, 24441, 24448)
MERGED_PLAYER_MODEL_ID = 900001
MERGED_GOBLIN_MODEL_ID = 900002

# Core animated actor & weapon models that also receive RPAK_TYPE_VSKIN (30)
CORE_VSKIN_MODEL_IDS = (
    MERGED_PLAYER_MODEL_ID,
    MERGED_GOBLIN_MODEL_ID,
    49838,  # Cook
    490,    # Bronze scimitar
    48112,  # Rune scimitar
)

IDENTIKIT_HEAD_MODEL_IDS: Set[int] = {
    230, 210, 214, 217, 223, 215, 235, 206,
    403, 378, 387, 390, 393, 399, 391, 408,
}

# Curated Build 578 Character Creation IdentiKit single-part models (both MODEL(24) & VSKIN(30))
IDENTIKIT_SINGLE_MODEL_IDS = (
    # Male Hair (8)
    230, 210, 214, 217, 223, 215, 235, 206,
    # Male Beard (5)
    249, 250, 251, 247, 246,
    # Male Torso single parts (3)
    292, 310, 40202,
    # Male Arms (6)
    151, 167, 170, 162, 163, 158,
    # Male Hands (2)
    176, 10218,
    # Male Legs (6)
    40250, 40252, 40265, 40257, 275, 40251,
    # Male Feet (2)
    181, 183,
    # Female Hair (8)
    403, 378, 387, 390, 393, 399, 391, 408,
    # Female Torso (6)
    456, 469, 470, 471, 40419, 27673,
    # Female Arms (5)
    332, 40401, 346, 348, 343,
    # Female Hands (2)
    353, 10706,
    # Female Legs (6)
    40489, 433, 40488, 428, 421, 438,
    # Female Feet (2)
    358, 360,
)

# Curated Build 578 merged Male emblem torsos (both MODEL(24) & VSKIN(30))
IDENTIKIT_MERGED_MODELS: Dict[int, Tuple[int, ...]] = {
    900101: (292, 322),
    900102: (292, 326),
    900103: (292, 320),
}

# Build 578 AnimBase IDs to pack into RPAK_TYPE_ANIM_BASE (29)
ANIM_BASE_IDS = (0, 1152, 1247, 1255, 1338, 1415, 2616)

# Build 578 skeletal sequences: (seq_id, expected_base_id, label)
BUILD578_ANIM_SPECS: Tuple[Tuple[int, int, str], ...] = (
    # Player & Humanoid (base_id = 0)
    (808,   0, "player_stand"),
    (819,   0, "player_walk"),
    (824,   0, "player_run"),
    (451,   0, "player_slash"),
    (879,   0, "player_woodcut"),
    (883,   0, "player_cook"),
    (711,   0, "player_magic_cast"),
    (855,   0, "player_yes"),
    (858,   0, "player_bow"),
    (862,   0, "player_cheer"),
    (863,   0, "player_wave"),
    (866,   0, "player_dance"),
    (422,   0, "human_punch"),
    (423,   0, "player_kick"),
    (390,   0, "player_chop"),
    (386,   0, "player_stab"),
    (376,   0, "player_jab"),
    (395,   0, "player_axe"),
    (401,   0, "player_crush"),
    (400,   0, "player_spike"),
    (1658,  0, "player_whip"),
    (419,   0, "player_staff"),
    (426,   0, "player_bow"),
    (4230,  0, "player_crossbow"),
    (393,   0, "player_claw"),
    (1067,  0, "player_claw_stab"),
    (407,   0, "player_2h_slash"),
    (7048,  0, "player_2h_smash"),
    (10961, 0, "player_spec_claws"),
    (1062,  0, "player_spec_dds"),
    (1074,  0, "player_spec_bow"),
    (7185,  0, "human_death"),
    (9870,  0, "cook_stand"),
    (9869,  0, "town_walk"),
    (9868,  0, "harlan_stand"),
    (4857,  0, "donie_stand"),
    (4858,  0, "donie_walk"),
    (9119,  0, "mikasi_stand"),
    (9676,  0, "mikasi_walk"),
    (12290, 0, "bob_stand"),
    (12291, 0, "bob_walk"),
    (12295, 2616, "sage_stand"),
    (12294, 2616, "sage_blink"),
    (12296, 2616, "sage_gesture"),
    # Goblin (base_id = 1415)
    (6181, 1415, "goblin_stand"),
    (6180, 1415, "goblin_walk"),
    (6184, 1415, "goblin_attack"),
    (6182, 1415, "goblin_death"),
    (6186, 1415, "goblin5_stand"),
    (6187, 1415, "goblin5_walk"),
    (6189, 1415, "goblin5_attack"),
    (6190, 1415, "goblin5_death"),
    # Cow (base_id = 1338)
    (5852, 1338, "cow_stand"),
    (5848, 1338, "cow_walk"),
    (5849, 1338, "cow_attack"),
    (5851, 1338, "cow_death"),
    # Chicken (base_id = 1255)
    (5386, 1255, "chicken_stand"),
    (5385, 1255, "chicken_walk"),
    (5387, 1255, "chicken_attack"),
    (5389, 1255, "chicken_death"),
    # Sheep (base_id = 1247)
    (5335, 1247, "sheep_stand"),
    (5334, 1247, "sheep_walk"),
    (5337, 1247, "sheep_attack"),
    (5343, 1247, "sheep_death"),
    # Giant rat (base_id = 1152)
    (4932, 1152, "rat_stand"),
    (4931, 1152, "rat_walk"),
    (4933, 1152, "rat_attack"),
    (4935, 1152, "rat_death"),
)

# ---- Collision Bitmasks (common/types.hydro & engine/world/collision.hydro) ----

CLIP_WALL_NORTH_WEST = 0x00000001
CLIP_WALL_NORTH = 0x00000002
CLIP_WALL_NORTH_EAST = 0x00000004
CLIP_WALL_EAST = 0x00000008
CLIP_WALL_SOUTH_EAST = 0x00000010
CLIP_WALL_SOUTH = 0x00000020
CLIP_WALL_SOUTH_WEST = 0x00000040
CLIP_WALL_WEST = 0x00000080
CLIP_LOC = 0x00000100

CLIP_WALL_NW_PROJ = 0x00000200
CLIP_WALL_N_PROJ = 0x00000400
CLIP_WALL_NE_PROJ = 0x00000800
CLIP_WALL_E_PROJ = 0x00001000
CLIP_WALL_SE_PROJ = 0x00002000
CLIP_WALL_S_PROJ = 0x00004000
CLIP_WALL_SW_PROJ = 0x00008000
CLIP_WALL_W_PROJ = 0x00010000
CLIP_LOC_PROJ = 0x00020000

CLIP_GROUND_DECOR = 0x00040000
CLIP_GROUND = 0x00200000
CLIP_WALK_BLOCKED = 0x00240100

DIR_NORTH = 0
DIR_EAST = 1
DIR_SOUTH = 2
DIR_WEST = 3
DIR_NORTH_WEST = 4
DIR_NORTH_EAST = 5
DIR_SOUTH_EAST = 6
DIR_SOUTH_WEST = 7

# ---- Build 1 Core Asset Manifests (client/cache_assets.hydro) ----

BRONZE_SCIM_RECOLORS = (
    (127, 4580),
    (82, 4535),
    (75, 4528),
    (41, 4494),
    (48, 4501),
    (57, 4510),
)

WIND_STRIKE_RECOLORS = (
    (947, 127),
    (926, 43119),
    (11200, 127),
)

CORE_MODEL_IDS = (
    # 7-part male player
    230, 249, 292, 151, 176, 40250, 181,
    # Cook
    49838,
    # Goblin (6 parts)
    24458, 24482, 24431, 24472, 24441, 24448,
    # Weapons + inventory icons
    490, 2373, 48112, 48105,
    2484, 2437, 2504, 2406, 2435, 2440,
    # Spell GFX
    3081, 3087, 6387, 16828,
    # Fallback scenery
    1570, 37372, 1270, 12616, 37408, 5528, 50136,
)

CORE_MODEL_RECOLORS: Dict[int, Sequence[Tuple[int, int]]] = {
    490: BRONZE_SCIM_RECOLORS,
    2373: BRONZE_SCIM_RECOLORS,
    3081: WIND_STRIKE_RECOLORS,
}

# All 82 Build 1 UI sprites (55 HUD/tab/skill + 14 Build 578 UI chrome + 13 modular carved-stone backing): (sprite_id, frame_idx)
BUILD1_SPRITES: Tuple[Tuple[int, int], ...] = (
    (169, 0),
    (1207, 0),
    (1208, 0), (1209, 0), (1210, 0), (1244, 0),
    (1197, 0), (1198, 0), (1199, 0), (1200, 0),
    (298, 0), (298, 1),
    (440, 0), (440, 1), (440, 2),
    (1835, 0), (1836, 0),
    # 14 tab icons
    (1817, 0), (1818, 0), (1819, 0), (1821, 0), (1822, 0), (1823, 0), (1824, 0),
    (1825, 0), (1826, 0), (1827, 0), (1828, 0), (1829, 0), (1830, 0), (1832, 0),
    # 24 skill icons
    (197, 0), (198, 0), (199, 0), (200, 0), (201, 0), (202, 0), (203, 0), (204, 0),
    (205, 0), (206, 0), (207, 0), (208, 0), (209, 0), (210, 0), (211, 0), (212, 0),
    (213, 0), (214, 0), (215, 0), (216, 0), (217, 0), (220, 0), (221, 0), (222, 0),
    # 14 Build 578 UI chrome sprites (compass, minimap bezel, stone side panel, chatbox, buttons, map orbs, minimap dots)
    (1129, 0),
    (1130, 0),
    (1131, 0),
    (1204, 0),
    (1019, 0),
    (1024, 0),
    (1186, 0),
    (1776, 0),
    (300, 0), (300, 1), (300, 2), (300, 3), (300, 4), (300, 5),
    # 13 Build 578 modular carved-stone UI backing pieces (Interface 548 & 746)
    (1031, 0),
    (1033, 0),
    (1034, 0),
    (1035, 0),
    (1838, 0),
    (1839, 0),
    (1840, 0),
    (1018, 0),
    (1039, 0),
    (1120, 0),
    (2198, 0),
    (2201, 0),
    (2204, 0),
    # 14 Build 578 Equipment Panel (Interface 387) sprites: 11 slot silhouettes + slot box + v/h connector lines
    (156, 0), (157, 0), (158, 0), (159, 0), (160, 0), (161, 0),
    (162, 0), (163, 0), (164, 0), (165, 0), (166, 0),
    (170, 0), (821, 0), (822, 0),
    # Build 578 Interface 499 (Skill Guide) parchment [X] close + CS2 Script 23 scrollbar
    (541, 0), (793, 0), (794, 0), (795, 0), (796, 0), (797, 0), (798, 0),
    # Build 578 Interface 744 (Login Screen) authentic original sprites (backdrop, logo, carved stone box, pillars, inputs, buttons, checkboxes, audio)
    (1407, 0), (498, 0), (1561, 0), (1393, 0), (1537, 0), (1395, 0), (1394, 0),
    (884, 0), (1397, 0), (1398, 0), (1808, 0), (1809, 0), (1810, 0), (1811, 0),
    (1717, 0), (1718, 0), (1252, 0), (1253, 0), (1254, 0), (1255, 0), (1257, 0), (1258, 0),
)

LOGIN_744_SPRITES: Tuple[Tuple[int, int], ...] = (
    (1407, 0), (498, 0), (1561, 0), (1393, 0), (1537, 0), (1395, 0), (1394, 0),
    (884, 0), (1397, 0), (1398, 0), (1808, 0), (1809, 0), (1810, 0), (1811, 0),
    (1717, 0), (1718, 0), (1252, 0), (1253, 0), (1254, 0), (1255, 0), (1257, 0), (1258, 0),
)

BUILD1_FONTS = (494, 495, 496, 497)

# ============================================================================
# 1. Pure-Python Zero-Dependency Crypto & Compression (CRC32C, BLAKE3, LZ4)
# ============================================================================

def _build_crc32c_table() -> Tuple[int, ...]:
    poly = 0x82F63B78
    tbl = []
    for i in range(256):
        c = i
        for _ in range(8):
            if c & 1:
                c = (c >> 1) ^ poly
            else:
                c >>= 1
        tbl.append(c)
    return tuple(tbl)


_CRC32C_TABLE = _build_crc32c_table()


def crc32c(data: bytes) -> int:
    """CRC32C (Castagnoli 0x82F63B78), matching std/hash/crc32c.asm."""
    tbl = _CRC32C_TABLE
    c = 0xFFFFFFFF
    for b in data:
        c = tbl[(c ^ b) & 0xFF] ^ (c >> 8)
    return c ^ 0xFFFFFFFF


# ---- BLAKE3-256 (standard spec, bit-for-bit identical to std/crypto/blake3.asm) ----

_B3_IV = (
    0x6A09E667, 0xBB67AE85, 0x3C6EF372, 0xA54FF53A,
    0x510E527F, 0x9B05688C, 0x1F83D9AB, 0x5BE0CD19,
)

_B3_MSG_PERM = (2, 6, 3, 10, 7, 0, 4, 13, 1, 11, 12, 5, 9, 14, 15, 8)

_B3_CHUNK_START = 1
_B3_CHUNK_END = 2
_B3_PARENT = 4
_B3_ROOT = 8


def _b3_compress(cv: List[int], block_words: List[int], counter: int, block_len: int, flags: int) -> List[int]:
    s0, s1, s2, s3, s4, s5, s6, s7 = cv[0], cv[1], cv[2], cv[3], cv[4], cv[5], cv[6], cv[7]
    s8, s9, s10, s11 = _B3_IV[0], _B3_IV[1], _B3_IV[2], _B3_IV[3]
    s12 = counter & 0xFFFFFFFF
    s13 = (counter >> 32) & 0xFFFFFFFF
    s14 = block_len & 0xFFFFFFFF
    s15 = flags & 0xFFFFFFFF
    m = block_words
    M32 = 0xFFFFFFFF

    for r in range(7):
        # Column step 0: (0, 4, 8, 12, m[0], m[1])
        s0 = (s0 + s4 + m[0]) & M32; x = s12 ^ s0; s12 = ((x >> 16) | (x << 16)) & M32
        s8 = (s8 + s12) & M32; x = s4 ^ s8; s4 = ((x >> 12) | (x << 20)) & M32
        s0 = (s0 + s4 + m[1]) & M32; x = s12 ^ s0; s12 = ((x >> 8) | (x << 24)) & M32
        s8 = (s8 + s12) & M32; x = s4 ^ s8; s4 = ((x >> 7) | (x << 25)) & M32
        # Column step 1: (1, 5, 9, 13, m[2], m[3])
        s1 = (s1 + s5 + m[2]) & M32; x = s13 ^ s1; s13 = ((x >> 16) | (x << 16)) & M32
        s9 = (s9 + s13) & M32; x = s5 ^ s9; s5 = ((x >> 12) | (x << 20)) & M32
        s1 = (s1 + s5 + m[3]) & M32; x = s13 ^ s1; s13 = ((x >> 8) | (x << 24)) & M32
        s9 = (s9 + s13) & M32; x = s5 ^ s9; s5 = ((x >> 7) | (x << 25)) & M32
        # Column step 2: (2, 6, 10, 14, m[4], m[5])
        s2 = (s2 + s6 + m[4]) & M32; x = s14 ^ s2; s14 = ((x >> 16) | (x << 16)) & M32
        s10 = (s10 + s14) & M32; x = s6 ^ s10; s6 = ((x >> 12) | (x << 20)) & M32
        s2 = (s2 + s6 + m[5]) & M32; x = s14 ^ s2; s14 = ((x >> 8) | (x << 24)) & M32
        s10 = (s10 + s14) & M32; x = s6 ^ s10; s6 = ((x >> 7) | (x << 25)) & M32
        # Column step 3: (3, 7, 11, 15, m[6], m[7])
        s3 = (s3 + s7 + m[6]) & M32; x = s15 ^ s3; s15 = ((x >> 16) | (x << 16)) & M32
        s11 = (s11 + s15) & M32; x = s7 ^ s11; s7 = ((x >> 12) | (x << 20)) & M32
        s3 = (s3 + s7 + m[7]) & M32; x = s15 ^ s3; s15 = ((x >> 8) | (x << 24)) & M32
        s11 = (s11 + s15) & M32; x = s7 ^ s11; s7 = ((x >> 7) | (x << 25)) & M32
        # Diagonal step 0: (0, 5, 10, 15, m[8], m[9])
        s0 = (s0 + s5 + m[8]) & M32; x = s15 ^ s0; s15 = ((x >> 16) | (x << 16)) & M32
        s10 = (s10 + s15) & M32; x = s5 ^ s10; s5 = ((x >> 12) | (x << 20)) & M32
        s0 = (s0 + s5 + m[9]) & M32; x = s15 ^ s0; s15 = ((x >> 8) | (x << 24)) & M32
        s10 = (s10 + s15) & M32; x = s5 ^ s10; s5 = ((x >> 7) | (x << 25)) & M32
        # Diagonal step 1: (1, 6, 11, 12, m[10], m[11])
        s1 = (s1 + s6 + m[10]) & M32; x = s12 ^ s1; s12 = ((x >> 16) | (x << 16)) & M32
        s11 = (s11 + s12) & M32; x = s6 ^ s11; s6 = ((x >> 12) | (x << 20)) & M32
        s1 = (s1 + s6 + m[11]) & M32; x = s12 ^ s1; s12 = ((x >> 8) | (x << 24)) & M32
        s11 = (s11 + s12) & M32; x = s6 ^ s11; s6 = ((x >> 7) | (x << 25)) & M32
        # Diagonal step 2: (2, 7, 8, 13, m[12], m[13])
        s2 = (s2 + s7 + m[12]) & M32; x = s13 ^ s2; s13 = ((x >> 16) | (x << 16)) & M32
        s8 = (s8 + s13) & M32; x = s7 ^ s8; s7 = ((x >> 12) | (x << 20)) & M32
        s2 = (s2 + s7 + m[13]) & M32; x = s13 ^ s2; s13 = ((x >> 8) | (x << 24)) & M32
        s8 = (s8 + s13) & M32; x = s7 ^ s8; s7 = ((x >> 7) | (x << 25)) & M32
        # Diagonal step 3: (3, 4, 9, 14, m[14], m[15])
        s3 = (s3 + s4 + m[14]) & M32; x = s14 ^ s3; s14 = ((x >> 16) | (x << 16)) & M32
        s9 = (s9 + s14) & M32; x = s4 ^ s9; s4 = ((x >> 12) | (x << 20)) & M32
        s3 = (s3 + s4 + m[15]) & M32; x = s14 ^ s3; s14 = ((x >> 8) | (x << 24)) & M32
        s9 = (s9 + s14) & M32; x = s4 ^ s9; s4 = ((x >> 7) | (x << 25)) & M32

        if r < 6:
            m = [m[2], m[6], m[3], m[10], m[7], m[0], m[4], m[13],
                 m[1], m[11], m[12], m[5], m[9], m[14], m[15], m[8]]

    return [
        s0 ^ s8, s1 ^ s9, s2 ^ s10, s3 ^ s11,
        s4 ^ s12, s5 ^ s13, s6 ^ s14, s7 ^ s15,
    ]


def blake3_256(data: bytes) -> bytes:
    """Standard BLAKE3-256 hash matching std/crypto/blake3.asm bit-for-bit."""
    n = len(data)
    unpack16 = struct.Struct("<16I").unpack_from
    pack8 = struct.Struct("<8I").pack
    iv = list(_B3_IV)

    if n <= 1024:
        # Single-chunk fast path (including empty input)
        cv = iv
        if n == 0:
            out = _b3_compress(cv, [0] * 16, 0, 0, _B3_CHUNK_START | _B3_CHUNK_END | _B3_ROOT)
            return pack8(*out)
        pos = 0
        blocks_done = 0
        while pos < n:
            rem = n - pos
            blen = 64 if rem > 64 else rem
            if blen == 64:
                words = list(unpack16(data, pos))
            else:
                padded = data[pos:pos + blen] + b"\x00" * (64 - blen)
                words = list(unpack16(padded, 0))
            fl = 0
            if blocks_done == 0:
                fl |= _B3_CHUNK_START
            if pos + blen >= n:
                fl |= _B3_CHUNK_END | _B3_ROOT
            cv = _b3_compress(cv, words, 0, blen, fl)
            pos += blen
            blocks_done += 1
        return pack8(*cv)

    cv_stack: List[List[int]] = []
    chunk_counter = 0
    pos = 0
    while pos < n:
        chunk_end = min(pos + 1024, n)
        is_last_chunk = (chunk_end == n)
        cv = iv
        bpos = pos
        blocks_done = 0
        while bpos < chunk_end:
            rem = chunk_end - bpos
            blen = 64 if rem > 64 else rem
            if blen == 64:
                words = list(unpack16(data, bpos))
            else:
                padded = data[bpos:bpos + blen] + b"\x00" * (64 - blen)
                words = list(unpack16(padded, 0))
            fl = 0
            if blocks_done == 0:
                fl |= _B3_CHUNK_START
            if bpos + blen >= chunk_end:
                fl |= _B3_CHUNK_END
            cv = _b3_compress(cv, words, chunk_counter, blen, fl)
            bpos += blen
            blocks_done += 1

        if not is_last_chunk:
            chunk_counter += 1
            total_chunks = chunk_counter
            new_cv = cv
            while (total_chunks & 1) == 0:
                left_cv = cv_stack.pop()
                new_cv = _b3_compress(iv, left_cv + new_cv, 0, 64, _B3_PARENT)
                total_chunks >>= 1
            cv_stack.append(new_cv)
        else:
            # Final merge up to ROOT
            cur_cv = cv
            while len(cv_stack) > 1:
                left_cv = cv_stack.pop()
                cur_cv = _b3_compress(iv, left_cv + cur_cv, 0, 64, _B3_PARENT)
            left_cv = cv_stack.pop()
            root_cv = _b3_compress(iv, left_cv + cur_cv, 0, 64, _B3_PARENT | _B3_ROOT)
            return pack8(*root_cv)

        pos = chunk_end

    raise RuntimeError("unreachable")


# ---- LZ4 Raw Block Compressor & Self-Test Decompressor ----

def lz4_compress_block(src: bytes) -> bytes:
    """Fast hash-table LZ4 raw block compressor compatible with std/compress/lz4.asm."""
    n = len(src)
    if n == 0:
        return b""
    out = bytearray()
    if n < 13:
        # Emit all as a single literal-only sequence (n is 1..12 < 15)
        out.append(n << 4)
        out.extend(src)
        return bytes(out)

    # 14-bit hash table (16384 slots) mapping 4-byte sequence hash -> src index
    hash_table = [-1] * 16384
    mflimit = n - 12
    matchlimit = n - 5
    anchor = 0
    ip = 0
    mv = memoryview(src)

    while ip <= mflimit:
        # Find next match using 4-byte multiplicative hash
        step = 1
        search_match_nb = 1 << 6
        found = False
        ref = -1
        while ip <= mflimit:
            seq = (src[ip] | (src[ip + 1] << 8) | (src[ip + 2] << 16) | (src[ip + 3] << 24))
            h = ((seq * 2654435761) & 0xFFFFFFFF) >> 18
            ref = hash_table[h]
            hash_table[h] = ip
            if ref >= 0 and (ip - ref) <= 65535 and (
                src[ref] == src[ip] and src[ref + 1] == src[ip + 1]
                and src[ref + 2] == src[ip + 2] and src[ref + 3] == src[ip + 3]
            ):
                found = True
                break
            ip += step
            search_match_nb += 1
            step = search_match_nb >> 6

        if not found:
            break

        # Extend match backwards if possible
        while ip > anchor and ref > 0 and src[ip - 1] == src[ref - 1]:
            ip -= 1
            ref -= 1

        # Count match length >= 4
        mlen = 4
        max_mlen = matchlimit - ip
        # Fast chunked comparison for long zero/repeat runs
        while mlen + 64 <= max_mlen and mv[ip + mlen:ip + mlen + 64] == mv[ref + mlen:ref + mlen + 64]:
            mlen += 64
        while mlen < max_mlen and src[ip + mlen] == src[ref + mlen]:
            mlen += 1

        lit_len = ip - anchor
        m_extra = mlen - 4
        tok_lit = lit_len if lit_len < 15 else 15
        tok_mat = m_extra if m_extra < 15 else 15
        out.append((tok_lit << 4) | tok_mat)

        if lit_len >= 15:
            rem = lit_len - 15
            while rem >= 255:
                out.append(255)
                rem -= 255
            out.append(rem)

        if lit_len > 0:
            out.extend(mv[anchor:ip])

        offset = ip - ref
        out.append(offset & 0xFF)
        out.append((offset >> 8) & 0xFF)

        if m_extra >= 15:
            rem = m_extra - 15
            while rem >= 255:
                out.append(255)
                rem -= 255
            out.append(rem)

        ip += mlen
        anchor = ip

        # Populate hash at ip - 2 for better chaining
        if ip <= mflimit:
            p2 = ip - 2
            seq2 = (src[p2] | (src[p2 + 1] << 8) | (src[p2 + 2] << 16) | (src[p2 + 3] << 24))
            hash_table[((seq2 * 2654435761) & 0xFFFFFFFF) >> 18] = p2

    # Emit final literals
    last_lit = n - anchor
    if last_lit >= 15:
        out.append(0xF0)
        rem = last_lit - 15
        while rem >= 255:
            out.append(255)
            rem -= 255
        out.append(rem)
    else:
        out.append(last_lit << 4)
    if last_lit > 0:
        out.extend(mv[anchor:n])

    return bytes(out)


def lz4_decompress_block(src: bytes, raw_size: int) -> bytes:
    """Reference LZ4 raw block decompressor for self-verification."""
    if raw_size == 0:
        return b""
    out = bytearray()
    pos = 0
    slen = len(src)
    while pos < slen:
        tok = src[pos]
        pos += 1
        lit_len = tok >> 4
        if lit_len == 15:
            while True:
                b = src[pos]
                pos += 1
                lit_len += b
                if b != 255:
                    break
        out.extend(src[pos:pos + lit_len])
        pos += lit_len
        if pos >= slen:
            break
        offset = src[pos] | (src[pos + 1] << 8)
        pos += 2
        if offset == 0 or offset > len(out):
            raise ValueError(f"invalid LZ4 match offset {offset}")
        m_len = (tok & 0xF) + 4
        if (tok & 0xF) == 15:
            while True:
                b = src[pos]
                pos += 1
                m_len += b
                if b != 255:
                    break
        start = len(out) - offset
        if offset >= m_len:
            out.extend(out[start:start + m_len])
        else:
            for i in range(m_len):
                out.append(out[start + i])
    if len(out) != raw_size:
        raise ValueError(f"LZ4 decompressed size mismatch: got {len(out)}, expected {raw_size}")
    return bytes(out)


# ============================================================================
# 2. RS2 Build 578 Flat Cache Readers & Decoders
# ============================================================================

def rs578_djb2(name: str) -> int:
    """RS2 JS5 name hash (h = h * 31 + signed_byte), matching common/rs578_cache.hydro."""
    h = 0
    for b in name.encode("latin1"):
        c = b if b < 128 else b - 256
        h = ((h * 31) + c) & 0xFFFFFFFF
    return h


def rs578_hsl_to_argb(hsl: int) -> int:
    """RS2 16-bit HSL -> ARGB8888 with 0.8 gamma lift, matching common/rs578_cache.hydro."""
    h_i = (hsl >> 10) & 63
    s_i = (hsl >> 7) & 7
    l_i = hsl & 127

    h = (h_i / 64.0) + 0.0078125
    s = (s_i / 8.0) + 0.0625
    l = l_i / 128.0

    q = l * (1.0 + s) if l < 0.5 else (l + s) - (l * s)
    p = 2.0 * l - q

    def hue_to_rgb(t: float) -> float:
        if t < 0.0:
            t += 1.0
        if t > 1.0:
            t -= 1.0
        if t < 0.16666667:
            return p + (q - p) * 6.0 * t
        if t < 0.5:
            return q
        if t < 0.66666667:
            return p + (q - p) * (0.66666667 - t) * 6.0
        return p

    def gamma08(v: float) -> int:
        if v <= 0.0:
            return 0
        if v >= 1.0:
            return 255
        iv = int((v ** 0.8) * 255.0 + 0.5)
        return 0 if iv < 0 else (255 if iv > 255 else iv)

    r = gamma08(hue_to_rgb(h + 0.33333334))
    g = gamma08(hue_to_rgb(h))
    b = gamma08(hue_to_rgb(h - 0.33333334))
    return 0xFF000000 | (r << 16) | (g << 8) | b


def rs578_old18_tex_argb(tex_id: int) -> int:
    """OLD18 textured face albedo fallback, matching common/rs578_cache.hydro."""
    if tex_id in (1, 24):
        return 0xFF4C7298
    if tex_id in (2, 3, 6, 7, 11):
        return 0xFF7C7972
    if tex_id in (4, 5, 22, 35):
        return 0xFF7B5B38
    return 0xFF3E7828


def js5_decompress(data: bytes) -> bytes:
    """Decompress a JS5 container (uncompressed / bzip2-raw / gzip)."""
    if len(data) < 5:
        raise ValueError("JS5 container too short")
    ctype = data[0]
    clen = struct.unpack_from(">I", data, 1)[0]
    if ctype == 0:
        return data[5:5 + clen]
    if len(data) < 9:
        raise ValueError("JS5 compressed container too short")
    ulen = struct.unpack_from(">I", data, 5)[0]
    payload = data[9:9 + clen]
    if ctype == 1:
        dec = bz2.decompress(b"BZh1" + payload)
    elif ctype == 2:
        dec = gzip.decompress(payload)
    else:
        raise ValueError(f"unsupported JS5 compression type {ctype}")
    if len(dec) != ulen:
        raise ValueError(f"JS5 decompressed length mismatch: {len(dec)} != {ulen}")
    return dec


def xtea_decrypt_js5(data: bytes, key4: Sequence[int]) -> bytes:
    """Decrypt a JS5 container in-place using big-endian 32-round XTEA."""
    buf = bytearray(data)
    if len(buf) < 5:
        return bytes(buf)
    ctype = buf[0]
    if ctype > 2:
        raise ValueError(f"invalid js5 compression type {ctype}")
    clen = struct.unpack_from(">I", buf, 1)[0]
    extra = 0 if ctype == 0 else 4
    raw_span = clen + extra
    enc_len = raw_span & ~7
    if 5 + enc_len > len(buf):
        raise ValueError(f"js5 xtea slice OOB: 5+{enc_len} > {len(buf)}")
    k = [w & 0xFFFFFFFF for w in key4]
    if not any(k) or enc_len == 0:
        return bytes(buf)
    delta = 0x9E3779B9
    M32 = 0xFFFFFFFF
    for off in range(5, 5 + enc_len, 8):
        v0, v1 = struct.unpack_from(">II", buf, off)
        s = (delta * 32) & M32
        for _ in range(32):
            v1 = (v1 - ((((v0 << 4) ^ (v0 >> 5)) + v0) ^ (s + k[(s >> 11) & 3]))) & M32
            s = (s - delta) & M32
            v0 = (v0 - ((((v1 << 4) ^ (v1 >> 5)) + v1) ^ (s + k[s & 3]))) & M32
        struct.pack_into(">II", buf, off, v0, v1)
    return bytes(buf)


def parse_ref_table(ref: bytes) -> Tuple[List[int], Dict[int, int], Dict[int, List[int]]]:
    """Parse a JS5 protocol 5/6 reference table -> (archive_ids, name_hash->arch_id, arch_id->file_ids)."""
    proto = ref[0]
    pos = 1 + (4 if proto >= 6 else 0)
    flags = ref[pos]
    pos += 1
    has_names = bool(flags & 1)
    has_wp = bool(flags & 2)
    count = struct.unpack_from(">H", ref, pos)[0]
    pos += 2

    aids: List[int] = []
    acc = 0
    for _ in range(count):
        acc += struct.unpack_from(">H", ref, pos)[0]
        pos += 2
        aids.append(acc)

    names: Dict[int, int] = {}
    if has_names:
        for i in range(count):
            nh = struct.unpack_from(">I", ref, pos)[0]
            pos += 4
            names[nh] = aids[i]

    pos += count * 4  # CRC32
    if has_wp:
        pos += count * 64  # Whirlpool
    pos += count * 4  # Versions

    fcounts = [struct.unpack_from(">H", ref, pos + i * 2)[0] for i in range(count)]
    pos += count * 2

    fids: Dict[int, List[int]] = {}
    for i in range(count):
        fc = fcounts[i]
        acc = 0
        arr: List[int] = []
        for _ in range(fc):
            acc += struct.unpack_from(">H", ref, pos)[0]
            pos += 2
            arr.append(acc)
        fids[aids[i]] = arr
    return aids, names, fids


def unpack_js5_archive(dec: bytes, fids: Sequence[int]) -> Dict[int, bytes]:
    """Unpack a multi-file JS5 archive into {file_id: bytes}."""
    fc = len(fids)
    if fc == 0:
        return {}
    if fc == 1:
        return {fids[0]: dec}
    chunks = dec[-1]
    footer_off = len(dec) - 1 - chunks * fc * 4
    out = [bytearray() for _ in range(fc)]
    pos = 0
    for c in range(chunks):
        acc = 0
        for j in range(fc):
            delta = struct.unpack_from(">i", dec, footer_off + (c * fc + j) * 4)[0]
            acc += delta
            out[j].extend(dec[pos:pos + acc])
            pos += acc
    return {fids[j]: bytes(out[j]) for j in range(fc)}


# ---- Palette Decoder (idx 2/1 underlays + 2/4 overlays) ----

def _parse_underlay_def(buf: bytes) -> int:
    pos = 0
    n = len(buf)
    rgb = 0
    while pos < n:
        op = buf[pos]
        pos += 1
        if op == 0:
            break
        elif op == 1:
            if pos + 3 > n:
                break
            rgb = 0xFF000000 | (buf[pos] << 16) | (buf[pos + 1] << 8) | buf[pos + 2]
            pos += 3
        elif op in (2, 3):
            pos += 2
        elif op == 4:
            pass
        else:
            break
    return rgb


def _parse_overlay_def(buf: bytes) -> int:
    pos = 0
    n = len(buf)
    rgb = 0
    sec_rgb = 0
    while pos < n:
        op = buf[pos]
        pos += 1
        if op == 0:
            break
        elif op == 1:
            if pos + 3 > n:
                break
            rgb = 0xFF000000 | (buf[pos] << 16) | (buf[pos + 1] << 8) | buf[pos + 2]
            pos += 3
        elif op in (2, 11, 14, 16):
            pos += 1
        elif op in (3, 9, 15):
            pos += 2
        elif op == 7:
            if pos + 3 > n:
                break
            sec_rgb = 0xFF000000 | (buf[pos] << 16) | (buf[pos + 1] << 8) | buf[pos + 2]
            pos += 3
        elif op == 13:
            pos += 3
        elif op in (5, 8, 10, 12):
            pass
        else:
            break
    if rgb != 0 and rgb != 0xFFFF00FF:
        return rgb
    if sec_rgb != 0 and sec_rgb != 0xFFFF00FF:
        # Magenta primaryRgb (0xFF00FF) means invisible in 3D; keep sec_rgb with alpha=0 for minimap only
        if rgb == 0xFFFF00FF:
            return sec_rgb & 0x00FFFFFF
        return sec_rgb
    return 0


def build_palette_chunk(cache_dir: str) -> bytes:
    """Build exact Rs578Palette struct (2060B, matching common/rs578_cache.hydro)."""
    ref2 = js5_decompress(open(os.path.join(cache_dir, "255", "2.dat"), "rb").read())
    _, _, fids2 = parse_ref_table(ref2)

    underlay_rgb = [0] * 256
    overlay_rgb = [0] * 256

    ul_dec = js5_decompress(open(os.path.join(cache_dir, "2", "1.dat"), "rb").read())
    ul_files = unpack_js5_archive(ul_dec, fids2[1])
    ul_cnt = 0
    for fid, fbuf in ul_files.items():
        slot = fid + 1
        if slot < 256:
            underlay_rgb[slot] = _parse_underlay_def(fbuf)
            ul_cnt += 1

    ov_dec = js5_decompress(open(os.path.join(cache_dir, "2", "4.dat"), "rb").read())
    ov_files = unpack_js5_archive(ov_dec, fids2[4])
    ov_cnt = 0
    for fid, fbuf in ov_files.items():
        slot = fid + 1
        if slot < 256:
            overlay_rgb[slot] = _parse_overlay_def(fbuf)
            ov_cnt += 1

    # Exact common/rs578_cache.hydro Rs578Palette layout (2060 bytes):
    #   underlay_rgb[256]u32, overlay_rgb[256]u32, underlay_count: u32,
    #   overlay_count: u32, loaded: u8 = 1, _pad: [3]u8 = 0
    return struct.pack(
        "<256I256IIIB3B",
        *underlay_rgb, *overlay_rgb, ul_cnt, ov_cnt, 1, 0, 0, 0,
    )


# ---- Terrain Map Decoder (idx 5, m<rx>_<ry>) ----

def decode_map_4planes(raw: bytes):
    """Decode m<rx>_<ry> into 4x4096 terrain arrays (idx = (y << 6) | x)."""
    heights = [[0] * 4096 for _ in range(4)]
    underlays = [bytearray(4096) for _ in range(4)]
    overlays = [bytearray(4096) for _ in range(4)]
    shapes = [bytearray(4096) for _ in range(4)]
    rots = [bytearray(4096) for _ in range(4)]
    flags = [bytearray(4096) for _ in range(4)]

    pos = 0
    n = len(raw)
    for plane in range(4):
        for x in range(64):
            for y in range(64):
                idx = (y << 6) | x
                while True:
                    if pos >= n:
                        raise ValueError("truncated m<rx>_<ry> map stream")
                    op = raw[pos]
                    pos += 1
                    if op == 0:
                        if plane > 0:
                            h = heights[plane - 1][idx] + 480
                            heights[plane][idx] = max(-32768, min(32767, h))
                        break
                    elif op == 1:
                        hval = raw[pos]
                        pos += 1
                        if hval == 1:
                            hval = 0
                        if plane == 0:
                            heights[0][idx] = hval * 16
                        else:
                            h = heights[plane - 1][idx] + hval * 16
                            heights[plane][idx] = max(-32768, min(32767, h))
                        break
                    elif op <= 49:
                        ov_id = raw[pos]
                        pos += 1
                        m = op - 2
                        overlays[plane][idx] = ov_id
                        shapes[plane][idx] = m >> 2
                        rots[plane][idx] = m & 3
                    elif op <= 81:
                        flags[plane][idx] = op - 49
                    else:
                        underlays[plane][idx] = op - 81

    return heights, underlays, overlays, shapes, rots, flags


def pack_region_map_chunk(heights, underlays, overlays, shapes, rots, flags) -> bytes:
    """Pack 64x64x4 terrain arrays -> 114,688 bytes little-endian."""
    parts = []
    p_h = struct.Struct("<4096h").pack
    for p in range(4):
        parts.append(p_h(*heights[p]))
    for arr in (underlays, overlays, shapes, rots, flags):
        for p in range(4):
            parts.append(bytes(arr[p]))
    blob = b"".join(parts)
    assert len(blob) == 114688
    return blob


# ---- Landscape Placement Decoder (idx 5, l<rx>_<ry>) ----

def _read_smart_inc(buf: bytes, pos: int) -> Tuple[int, int]:
    b = buf[pos]
    if b < 128:
        return b, pos + 1
    v = (b << 8) | buf[pos + 1]
    return v - 32768, pos + 2


def decode_landscape_locs(buf: bytes) -> List[Tuple[int, int, int, int, int, int]]:
    """Decode l<rx>_<ry> into list of (obj_id, lx, ly, plane, ltype, rot)."""
    out: List[Tuple[int, int, int, int, int, int]] = []
    pos = 0
    n = len(buf)
    obj_id = -1
    while pos < n:
        # Build 578 uses extended smart (readIncrSmallSmart) for d_obj since LocDef IDs exceed 32767
        d_obj = 0
        while pos < n:
            part, pos = _read_smart_inc(buf, pos)
            d_obj += part
            if part != 32767:
                break
        if d_obj == 0:
            break
        obj_id += d_obj
        packed_pos = 0
        while pos < n:
            d_pos, pos = _read_smart_inc(buf, pos)
            if d_pos == 0:
                break
            packed_pos += d_pos - 1
            if pos >= n:
                break
            attrs = buf[pos]
            pos += 1
            ly = packed_pos & 63
            lx = (packed_pos >> 6) & 63
            plane = (packed_pos >> 12) & 3
            ltype = (attrs >> 2) & 63
            rot = attrs & 3
            out.append((obj_id, lx, ly, plane, ltype, rot))
    return out


# ---- Material Table Decoder (idx 26, 26/0.dat) ----

def load_materials(cache_dir: str) -> Tuple[Tuple[int, ...], Tuple[int, ...], Tuple[int, ...]]:
    """Parse Build 578 26/0.dat -> (mat_hsl, mat_alpha, mat_low_detail) tuples indexed by material ID."""
    path = os.path.join(cache_dir, "26", "0.dat")
    if not os.path.exists(path):
        return (), (), ()
    mat = js5_decompress(open(path, "rb").read())
    if len(mat) < 2:
        return (), (), ()
    cnt = struct.unpack_from(">H", mat, 0)[0]
    off = 2 + cnt
    if off + 10 * cnt > len(mat):
        return (), (), ()
    mat_low_detail = tuple(mat[off : off + cnt])
    mat_alpha = tuple(mat[off + 5 * cnt : off + 6 * cnt])
    mat_hsl = struct.unpack_from(f">{cnt}H", mat, off + 8 * cnt)
    return mat_hsl, mat_alpha, mat_low_detail


# ---- LocType Config Parser (idx 16) ----

class LocDef:
    __slots__ = (
        "obj_id", "name", "size_x", "size_y", "clip_type", "blocks_proj",
        "models_by_type", "models_default", "actions", "recol", "retex",
        "mirror", "scale_x", "scale_y", "scale_z", "off_x", "off_y", "off_z",
        "decor_offset", "contour_ground", "morph_default", "anim_id",
    )

    def __init__(self, obj_id: int):
        self.obj_id = obj_id
        self.name = ""
        self.size_x = 1
        self.size_y = 1
        self.clip_type = 2
        self.blocks_proj = True
        self.models_by_type: Dict[int, List[int]] = {}
        self.models_default: List[int] = []
        self.actions: List[str] = ["", "", "", "", ""]
        self.recol: List[Tuple[int, int]] = []
        self.retex: List[Tuple[int, int]] = []
        self.mirror: bool = False
        self.scale_x: int = 128
        self.scale_y: int = 128
        self.scale_z: int = 128
        self.off_x: int = 0
        self.off_y: int = 0
        self.off_z: int = 0
        self.decor_offset: int = 16
        self.contour_ground: int = 0
        self.morph_default: int = -1
        self.anim_id: int = -1


def parse_loc_def(obj_id: int, buf: bytes) -> LocDef:
    d = LocDef(obj_id)
    pos = 0
    n = len(buf)
    while pos < n:
        op = buf[pos]
        pos += 1
        if op == 0:
            break
        elif op == 1:
            cnt = buf[pos]
            pos += 1
            for _ in range(cnt):
                mid = struct.unpack_from(">H", buf, pos)[0]
                pos += 2
                shape = buf[pos]
                pos += 1
                d.models_by_type.setdefault(shape, []).append(mid)
        elif op == 2:
            end = buf.index(0, pos)
            d.name = buf[pos:end].decode("latin1")
            pos = end + 1
        elif op == 5:
            cnt = buf[pos]
            pos += 1
            for _ in range(cnt):
                mid = struct.unpack_from(">H", buf, pos)[0]
                pos += 2
                d.models_default.append(mid)
        elif op == 14:
            d.size_x = buf[pos]
            pos += 1
        elif op == 15:
            d.size_y = buf[pos]
            pos += 1
        elif op == 17:
            d.clip_type = 0
            d.blocks_proj = False
        elif op == 18:
            d.blocks_proj = False
        elif op == 21:
            d.contour_ground = 1
        elif op == 24:
            aid = struct.unpack_from(">H", buf, pos)[0]
            pos += 2
            d.anim_id = -1 if aid == 0xFFFF else aid
        elif op == 27:
            d.clip_type = 1
        elif op == 28:
            d.decor_offset = buf[pos]
            pos += 1
        elif 30 <= op < 35:
            end = buf.index(0, pos)
            d.actions[op - 30] = buf[pos:end].decode("latin1")
            pos = end + 1
        elif op == 40:
            cnt = buf[pos]
            pos += 1
            for _ in range(cnt):
                s, t = struct.unpack_from(">HH", buf, pos)
                pos += 4
                d.recol.append((s, t))
        elif op == 41:
            cnt = buf[pos]
            pos += 1
            for _ in range(cnt):
                s, t = struct.unpack_from(">HH", buf, pos)
                pos += 4
                d.retex.append((s, t))
        elif op == 42:
            cnt = buf[pos]
            pos += 1 + cnt
        elif op == 62:
            d.mirror = True
        elif op == 65:
            d.scale_x = struct.unpack_from(">H", buf, pos)[0]
            pos += 2
        elif op == 66:
            d.scale_y = struct.unpack_from(">H", buf, pos)[0]
            pos += 2
        elif op == 67:
            d.scale_z = struct.unpack_from(">H", buf, pos)[0]
            pos += 2
        elif op == 70:
            d.off_x = struct.unpack_from(">h", buf, pos)[0]
            pos += 2
        elif op == 71:
            d.off_y = struct.unpack_from(">h", buf, pos)[0]
            pos += 2
        elif op == 72:
            d.off_z = struct.unpack_from(">h", buf, pos)[0]
            pos += 2
        elif op == 93:
            d.contour_ground = 2
            pos += 2
        elif op in (19, 29, 39, 69, 75, 81, 101, 104, 178):
            pos += 1
        elif op in (22, 23, 64, 73, 74, 82, 88, 89, 90, 91, 94, 95, 96, 97, 98, 103, 105, 168, 169, 177):
            pass
        elif op in (60, 102, 107, 164, 165, 166, 167, 170, 171):
            pos += 2
        elif op == 77 or op == 92:
            pos += 4  # varbit, varp
            default_id = 0xFFFF
            if op == 92:
                default_id = struct.unpack_from(">H", buf, pos)[0]
                pos += 2
            cnt = buf[pos]
            pos += 1
            first_valid = -1
            for _ in range(cnt + 1):
                cid = struct.unpack_from(">H", buf, pos)[0]
                pos += 2
                if first_valid < 0 and cid != 0xFFFF:
                    first_valid = cid
            if default_id != 0xFFFF:
                d.morph_default = default_id
            elif first_valid >= 0:
                d.morph_default = first_valid
        elif op == 78:
            pos += 3
        elif op == 79:
            pos += 5
            cnt = buf[pos]
            pos += 1 + cnt * 2
        elif op in (99, 100):
            pos += 3
        elif op == 106:
            cnt = buf[pos]
            pos += 1
            best_aid = -1
            for _ in range(cnt):
                aid_106, _wt = struct.unpack_from(">HB", buf, pos)
                pos += 3
                if aid_106 != 0xFFFF:
                    best_aid = aid_106
            if d.anim_id < 0 and best_aid >= 0:
                d.anim_id = best_aid
        elif 150 <= op < 155:
            z = buf.index(0, pos)
            act_m = buf[pos:z].decode("latin-1")
            if not d.actions[op - 150]:
                d.actions[op - 150] = act_m
            pos = z + 1
        elif op == 160:
            cnt = buf[pos]
            pos += 1 + cnt * 2
        elif op in (162, 163, 173):
            pos += 4
        elif op == 249:
            cnt = buf[pos]
            pos += 1
            for _ in range(cnt):
                is_str = buf[pos]
                pos += 4
                if is_str == 1:
                    pos = buf.index(0, pos) + 1
                else:
                    pos += 4
        else:
            raise ValueError(f"unknown Build 578 LocType op {op} in obj {obj_id}")
    return d


class LocCache:
    """Lazy per-archive loader for Build 578 idx 16 LocType definitions."""

    def __init__(self, cache_dir: str):
        self.cache_dir = cache_dir
        ref16 = js5_decompress(open(os.path.join(cache_dir, "255", "16.dat"), "rb").read())
        _, _, self.fids16 = parse_ref_table(ref16)
        self._arch_cache: Dict[int, Dict[int, LocDef]] = {}

    def get(self, obj_id: int) -> Optional[LocDef]:
        aid = obj_id >> 8
        fid = obj_id & 0xFF
        arch = self._arch_cache.get(aid)
        if arch is None:
            path = os.path.join(self.cache_dir, "16", f"{aid}.dat")
            if not os.path.exists(path) or aid not in self.fids16:
                self._arch_cache[aid] = {}
                return None
            dec = js5_decompress(open(path, "rb").read())
            files = unpack_js5_archive(dec, self.fids16[aid])
            arch = {f: parse_loc_def((aid << 8) | f, b) for f, b in files.items()}
            self._arch_cache[aid] = arch
        return arch.get(fid)

    def resolve_effective(self, obj_id: int) -> Optional[LocDef]:
        """Resolve LocDef, following op 77/92 default morph once if needed."""
        d = self.get(obj_id)
        if d is None:
            return None
        if not d.models_by_type and not d.models_default and d.morph_default >= 0:
            child = self.get(d.morph_default)
            if child is not None:
                return child
        return d

    def resolve_model_ids(self, d: LocDef, ltype: int) -> List[int]:
        if ltype in d.models_by_type:
            mids = [m for m in d.models_by_type[ltype] if m > 0]
            if mids:
                return mids
        if d.models_default:
            mids = [m for m in d.models_default if m > 0]
            if mids:
                return mids
        for ml in d.models_by_type.values():
            mids = [m for m in ml if m > 0]
            if mids:
                return mids
        return []

    def resolve_model_id(self, d: LocDef, ltype: int) -> int:
        mids = self.resolve_model_ids(d, ltype)
        return mids[0] if mids else 0


# ---- Collision Grid Baker (matching engine/world/collision.hydro) ----

def _clip_add_flag(grid: List[int], lx: int, ly: int, mask: int) -> None:
    if 0 <= lx < 64 and 0 <= ly < 64:
        grid[(lx << 6) | ly] |= mask


def _clip_add_wall(grid: List[int], lx: int, ly: int, direction: int, blocks_proj: bool) -> None:
    if not (0 <= lx < 64 and 0 <= ly < 64):
        return
    if direction == DIR_NORTH:
        m0 = CLIP_WALL_NORTH | (CLIP_WALL_N_PROJ if blocks_proj else 0)
        m1 = CLIP_WALL_SOUTH | (CLIP_WALL_S_PROJ if blocks_proj else 0)
        _clip_add_flag(grid, lx, ly, m0)
        _clip_add_flag(grid, lx, ly + 1, m1)
    elif direction == DIR_EAST:
        m0 = CLIP_WALL_EAST | (CLIP_WALL_E_PROJ if blocks_proj else 0)
        m1 = CLIP_WALL_WEST | (CLIP_WALL_W_PROJ if blocks_proj else 0)
        _clip_add_flag(grid, lx, ly, m0)
        _clip_add_flag(grid, lx + 1, ly, m1)
    elif direction == DIR_SOUTH:
        m0 = CLIP_WALL_SOUTH | (CLIP_WALL_S_PROJ if blocks_proj else 0)
        m1 = CLIP_WALL_NORTH | (CLIP_WALL_N_PROJ if blocks_proj else 0)
        _clip_add_flag(grid, lx, ly, m0)
        _clip_add_flag(grid, lx, ly - 1, m1)
    elif direction == DIR_WEST:
        m0 = CLIP_WALL_WEST | (CLIP_WALL_W_PROJ if blocks_proj else 0)
        m1 = CLIP_WALL_EAST | (CLIP_WALL_E_PROJ if blocks_proj else 0)
        _clip_add_flag(grid, lx, ly, m0)
        _clip_add_flag(grid, lx - 1, ly, m1)
    elif direction == DIR_NORTH_WEST:
        m0 = CLIP_WALL_NORTH_WEST | (CLIP_WALL_NW_PROJ if blocks_proj else 0)
        m1 = CLIP_WALL_SOUTH_EAST | (CLIP_WALL_SE_PROJ if blocks_proj else 0)
        _clip_add_flag(grid, lx, ly, m0)
        _clip_add_flag(grid, lx - 1, ly + 1, m1)
    elif direction == DIR_NORTH_EAST:
        m0 = CLIP_WALL_NORTH_EAST | (CLIP_WALL_NE_PROJ if blocks_proj else 0)
        m1 = CLIP_WALL_SOUTH_WEST | (CLIP_WALL_SW_PROJ if blocks_proj else 0)
        _clip_add_flag(grid, lx, ly, m0)
        _clip_add_flag(grid, lx + 1, ly + 1, m1)
    elif direction == DIR_SOUTH_EAST:
        m0 = CLIP_WALL_SOUTH_EAST | (CLIP_WALL_SE_PROJ if blocks_proj else 0)
        m1 = CLIP_WALL_NORTH_WEST | (CLIP_WALL_NW_PROJ if blocks_proj else 0)
        _clip_add_flag(grid, lx, ly, m0)
        _clip_add_flag(grid, lx + 1, ly - 1, m1)
    elif direction == DIR_SOUTH_WEST:
        m0 = CLIP_WALL_SOUTH_WEST | (CLIP_WALL_SW_PROJ if blocks_proj else 0)
        m1 = CLIP_WALL_NORTH_EAST | (CLIP_WALL_NE_PROJ if blocks_proj else 0)
        _clip_add_flag(grid, lx, ly, m0)
        _clip_add_flag(grid, lx - 1, ly - 1, m1)


def bake_region_collision(
    tile_flags,
    locs: Sequence[Tuple[int, int, int, int, int, int]],
    loc_cache: LocCache,
) -> List[List[int]]:
    """Bake 4x4096 collision grid indexed by ((lx & 63) << 6) | (ly & 63)."""
    coll = [[0] * 4096 for _ in range(4)]

    # 1. Terrain water/unwalkable flags with RS2 bridge rule
    for p in range(4):
        for lx in range(64):
            for ly in range(64):
                map_idx = (ly << 6) | lx
                if (tile_flags[p][map_idx] & 1) != 0:
                    eff_p = p
                    if (tile_flags[1][map_idx] & 2) != 0:
                        eff_p = p - 1
                    if eff_p >= 0:
                        coll[eff_p][(lx << 6) | ly] |= CLIP_GROUND

    # 2. Landscape object collision (walls 0..3, solid 9..11, ground decor 22)
    for obj_id, lx, ly, plane, ltype, rot in locs:
        map_idx = (ly << 6) | lx
        eff_p = plane
        if (tile_flags[1][map_idx] & 2) != 0:
            eff_p = plane - 1
        if eff_p < 0 or eff_p >= 4:
            continue

        d = loc_cache.resolve_effective(obj_id)
        if d is None or d.clip_type == 0:
            continue

        grid = coll[eff_p]
        bp = d.blocks_proj

        if ltype == 0:
            # Straight wall: rot 0=W, 1=N, 2=E, 3=S
            wdir = (DIR_WEST, DIR_NORTH, DIR_EAST, DIR_SOUTH)[rot & 3]
            _clip_add_wall(grid, lx, ly, wdir, bp)
        elif ltype in (1, 3):
            # Corner pillar: rot 0=NW, 1=NE, 2=SE, 3=SW
            wdir = (DIR_NORTH_WEST, DIR_NORTH_EAST, DIR_SOUTH_EAST, DIR_SOUTH_WEST)[rot & 3]
            _clip_add_wall(grid, lx, ly, wdir, bp)
        elif ltype == 2:
            # L-shaped corner wall
            pairs = (
                (DIR_WEST, DIR_NORTH),
                (DIR_NORTH, DIR_EAST),
                (DIR_EAST, DIR_SOUTH),
                (DIR_SOUTH, DIR_WEST),
            )
            d0, d1 = pairs[rot & 3]
            _clip_add_wall(grid, lx, ly, d0, bp)
            _clip_add_wall(grid, lx, ly, d1, bp)
        elif ltype in (9, 10, 11):
            # Solid object with rotated (size_x, size_y) footprint
            sx, sy = (d.size_y, d.size_x) if (rot & 1) else (d.size_x, d.size_y)
            mask = CLIP_LOC | (CLIP_LOC_PROJ if bp else 0)
            for dx in range(sx):
                for dy in range(sy):
                    _clip_add_flag(grid, lx + dx, ly + dy, mask)
        elif ltype == 22 and d.clip_type == 1:
            _clip_add_flag(grid, lx, ly, CLIP_GROUND_DECOR)

    return coll


def pack_collision_chunk(coll: List[List[int]]) -> bytes:
    p = struct.Struct("<4096I").pack
    blob = b"".join(p(*coll[plane]) for plane in range(4))
    assert len(blob) == 65536
    return blob


# ---- 3D Model Decoder (idx 7, NEW23 & OLD18, uncapped) ----

def _get_smart_signed(buf: bytes, pos: int) -> Tuple[int, int]:
    b0 = buf[pos]
    if b0 < 128:
        return b0 - 64, pos + 1
    v = (b0 << 8) | buf[pos + 1]
    return v - 49152, pos + 2


def decode_model_parts(
    raw: bytes,
    recolors: Sequence[Tuple[int, int]] = (),
    retex: Sequence[Tuple[int, int]] = (),
    mat_hsl: Sequence[int] = (),
    mat_low_detail: Sequence[int] = (),
    mirror: bool = False,
    scale: Tuple[int, int, int] = (128, 128, 128),
    offset: Tuple[int, int, int] = (0, 0, 0),
    z_mirror: bool = False,
    stats: Optional[Dict[str, int]] = None,
) -> Optional[Tuple[List[int], List[int], List[int], List[int], List[int], List[int], List[int], List[int]]]:
    """Decode RS2 NEW23/OLD18 model into (vx, vy, vz, fa, fb, fc, face_argb, vgroups)."""
    raw_len = len(raw)
    if raw_len < 18:
        return None

    is_new23 = (raw_len >= 23 and raw[raw_len - 2] == 255 and raw[raw_len - 1] == 255)
    old18_has_types = False
    new23_has_types = False
    f_type_off = 0
    new23_has_tex = False
    f_mat_off = 0
    has_alpha = False
    f_alpha_off = 0
    vskin_off = -1

    if is_new23:
        ft = raw_len - 23
        vc, fc = struct.unpack_from(">HH", raw, ft)
        tc = raw[ft + 4]
        flags = raw[ft + 5]
        pri = raw[ft + 6]
        alpha = raw[ft + 7]
        tskin = raw[ft + 8]
        tex = raw[ft + 9]
        vskin = raw[ft + 10]
        xlen, ylen, zlen, ilen, tlen = struct.unpack_from(">HHHHH", raw, ft + 11)
        new23_has_tex = (tex == 1)

        if vc == 0 or fc == 0:
            return None

        off = tc
        v_flags_off = off
        off += vc
        if flags & 1:
            new23_has_types = True
            f_type_off = off
            off += fc
        f_comp_off = off
        off += fc
        if pri == 255:
            off += fc
        if tskin == 1:
            off += fc
        if vskin == 1:
            vskin_off = off
            off += vc
        if alpha == 1:
            has_alpha = True
            f_alpha_off = off
            off += fc
        f_idx_off = off
        off += ilen
        if tex == 1:
            f_mat_off = off
            off += fc * 2 + tlen
        f_col_off = off
        off += fc * 2
        vx_off = off
        off += xlen
        vy_off = off
        off += ylen
        vz_off = off
        off += zlen
        if off > ft:
            return None
    else:
        ft = raw_len - 18
        vc, fc = struct.unpack_from(">HH", raw, ft)
        tc = raw[ft + 4]
        has_types = raw[ft + 5]
        pri = raw[ft + 6]
        alpha = raw[ft + 7]
        tskin = raw[ft + 8]
        vskin = raw[ft + 9]
        xlen, ylen, zlen, ilen = struct.unpack_from(">HHHH", raw, ft + 10)

        if vc == 0 or fc == 0:
            return None

        off = 0
        v_flags_off = off
        off += vc
        f_comp_off = off
        off += fc
        if pri == 255:
            off += fc
        if tskin == 1:
            off += fc
        if has_types == 1:
            old18_has_types = True
            f_type_off = off
            off += fc
        if vskin == 1:
            vskin_off = off
            off += vc
        if alpha == 1:
            has_alpha = True
            f_alpha_off = off
            off += fc
        f_idx_off = off
        off += ilen
        f_col_off = off
        off += fc * 2
        off += tc * 6
        vx_off = off
        off += xlen
        vy_off = off
        off += ylen
        vz_off = off
        off += zlen
        if off > ft:
            return None

    # Decode vertices
    x_pos, y_pos, z_pos = vx_off, vy_off, vz_off
    cx = cy = cz = 0
    vx = [0] * vc
    vy = [0] * vc
    vz = [0] * vc
    for vi in range(vc):
        vf = raw[v_flags_off + vi]
        if vf & 1:
            d, x_pos = _get_smart_signed(raw, x_pos)
            cx += d
        if vf & 2:
            d, y_pos = _get_smart_signed(raw, y_pos)
            cy += d
        if vf & 4:
            d, z_pos = _get_smart_signed(raw, z_pos)
            cz += d
        vx[vi] = max(-32768, min(32767, cx))
        vy[vi] = max(-32768, min(32767, cy))
        vz[vi] = max(-32768, min(32767, cz))

    vgroups = list(raw[vskin_off : vskin_off + vc]) if vskin_off >= 0 else [-1] * vc

    # Apply LocType geometry modifiers: mirror (op 62), scale (op 65/66/67), offset (op 70/71/72)
    flip_winding = False
    if mirror:
        for vi in range(vc):
            v = -vz[vi]
            vz[vi] = 32767 if v > 32767 else (-32768 if v < -32768 else v)
        flip_winding = not flip_winding

    sx, sy, sz = scale
    if sx != 128 or sy != 128 or sz != 128:
        for vi in range(vc):
            if sx != 128:
                v = (vx[vi] * sx) >> 7
                vx[vi] = 32767 if v > 32767 else (-32768 if v < -32768 else v)
            if sy != 128:
                v = (vy[vi] * sy) >> 7
                vy[vi] = 32767 if v > 32767 else (-32768 if v < -32768 else v)
            if sz != 128:
                v = (vz[vi] * sz) >> 7
                vz[vi] = 32767 if v > 32767 else (-32768 if v < -32768 else v)

    ox, oy, oz = offset
    if ox != 0 or oy != 0 or oz != 0:
        for vi in range(vc):
            if ox != 0:
                v = vx[vi] + ox
                vx[vi] = 32767 if v > 32767 else (-32768 if v < -32768 else v)
            if oy != 0:
                v = vy[vi] + oy
                vy[vi] = 32767 if v > 32767 else (-32768 if v < -32768 else v)
            if oz != 0:
                v = vz[vi] + oz
                vz[vi] = 32767 if v > 32767 else (-32768 if v < -32768 else v)

    if z_mirror:
        for vi in range(vc):
            v = -vz[vi]
            vz[vi] = 32767 if v > 32767 else (-32768 if v < -32768 else v)
        flip_winding = not flip_winding

    # Build sequential recolor / retex maps
    recol_list = list(recolors) if recolors else []
    retex_list = list(retex) if retex else []
    mat_hsl_len = len(mat_hsl)
    mat_low_detail_len = len(mat_low_detail)

    # Decode triangles & face colors
    idx_pos = f_idx_off
    a = b = c = last = 0
    fa = [0] * fc
    fb = [0] * fc
    fc_arr = [0] * fc
    face_argb = [0] * fc

    for fi in range(fc):
        t = raw[f_comp_off + fi]
        if t == 1:
            d, idx_pos = _get_smart_signed(raw, idx_pos)
            a = d + last
            last = a
            d, idx_pos = _get_smart_signed(raw, idx_pos)
            b = d + last
            last = b
            d, idx_pos = _get_smart_signed(raw, idx_pos)
            c = d + last
            last = c
        elif t == 2:
            b = c
            d, idx_pos = _get_smart_signed(raw, idx_pos)
            c = d + last
            last = c
        elif t == 3:
            a = c
            d, idx_pos = _get_smart_signed(raw, idx_pos)
            c = d + last
            last = c
        elif t == 4:
            a, b = b, a
            d, idx_pos = _get_smart_signed(raw, idx_pos)
            c = d + last
            last = c
        else:
            return None

        if a < 0 or b < 0 or c < 0 or a >= vc or b >= vc or c >= vc:
            return None

        fa[fi] = a
        if flip_winding:
            fb[fi] = c
            fc_arr[fi] = b
        else:
            fb[fi] = b
            fc_arr[fi] = c

        hsl = (raw[f_col_off + fi * 2] << 8) | raw[f_col_off + fi * 2 + 1]
        is_tex_face = False
        if has_alpha and raw[f_alpha_off + fi] == 255:
            argb = 0
            if stats is not None:
                stats["alpha_skipped"] = stats.get("alpha_skipped", 0) + 1
        elif new23_has_types and (raw[f_type_off + fi] & 2) != 0:
            argb = 0
            if stats is not None:
                stats["skipped_hidden_type_faces"] = stats.get("skipped_hidden_type_faces", 0) + 1
        elif hsl == 65535:
            argb = 0
        elif new23_has_tex:
            raw_mat = (raw[f_mat_off + fi * 2] << 8) | raw[f_mat_off + fi * 2 + 1]
            mat_id = (raw_mat - 1) if (0 < raw_mat < 65535) else -1
            if mat_id >= 0:
                if retex_list:
                    for src_m, dst_m in retex_list:
                        if mat_id == src_m:
                            mat_id = dst_m
                is_diffuse = (mat_low_detail[mat_id] != 0) if (0 <= mat_id < mat_low_detail_len) else True
                if is_diffuse and 0 <= mat_id < mat_hsl_len and mat_hsl[mat_id] != 0:
                    argb = rs578_hsl_to_argb(mat_hsl[mat_id])
                    is_tex_face = True
                    if stats is not None and hsl == 0:
                        stats["restored_tex_faces"] = stats.get("restored_tex_faces", 0) + 1
                else:
                    argb = rs578_hsl_to_argb(hsl)
            else:
                argb = rs578_hsl_to_argb(hsl)
                if stats is not None and hsl == 0:
                    stats["restored_black_faces"] = stats.get("restored_black_faces", 0) + 1
        elif old18_has_types and (raw[f_type_off + fi] & 2) != 0:
            argb = rs578_old18_tex_argb(hsl)
            is_tex_face = True
        else:
            argb = rs578_hsl_to_argb(hsl)

        if argb != 0 and recol_list and not is_tex_face:
            cur_hsl = hsl
            for src_h, dst_h in recol_list:
                if cur_hsl == src_h:
                    cur_hsl = dst_h
                    argb = rs578_hsl_to_argb(dst_h)
        if argb != 0 and has_alpha:
            fa_raw = raw[f_alpha_off + fi]
            if 0 < fa_raw < 255:
                argb = ((255 - fa_raw) << 24) | (argb & 0x00FFFFFF)
        face_argb[fi] = argb

    return vx, vy, vz, fa, fb, fc_arr, face_argb, vgroups


def enhance_head_eyes(
    vx: List[int],
    vy: List[int],
    vz: List[int],
    fa: List[int],
    fb: List[int],
    fc_arr: List[int],
    face_argb: List[int],
    vgroups: List[int],
) -> None:
    """Keep authentic Build 578 head eye geometry intact (no synthetic white sclera or protruding pupils),
    softening pure #000000 eye sockets slightly to warm dark espresso (#1A1410) for clean flat shading."""
    eye_tris = []
    for fi, col in enumerate(face_argb):
        if col == 0xFF000000:
            a, b, c = fa[fi], fb[fi], fc_arr[fi]
            cy = (vy[a] + vy[b] + vy[c]) / 3.0
            if cy < -155.0:
                eye_tris.append(fi)
    if not eye_tris or len(eye_tris) > 8:
        return
    for fi in eye_tris:
        face_argb[fi] = 0xFF1A1410


def merge_model_parts(
    parts_list: Sequence[Tuple[List[int], List[int], List[int], List[int], List[int], List[int], List[int], List[int]]],
) -> Tuple[List[int], List[int], List[int], List[int], List[int], List[int], List[int], List[int]]:
    """Merge multiple decoded model parts into one combined mesh."""
    mvx: List[int] = []
    mvy: List[int] = []
    mvz: List[int] = []
    mfa: List[int] = []
    mfb: List[int] = []
    mfc: List[int] = []
    margb: List[int] = []
    mvg: List[int] = []
    v_off = 0
    for vx, vy, vz, fa, fb, fc_arr, face_argb, vgroups in parts_list:
        mvx.extend(vx)
        mvy.extend(vy)
        mvz.extend(vz)
        mvg.extend(vgroups)
        if v_off == 0:
            mfa.extend(fa)
            mfb.extend(fb)
            mfc.extend(fc_arr)
        else:
            mfa.extend(a + v_off for a in fa)
            mfb.extend(b + v_off for b in fb)
            mfc.extend(c + v_off for c in fc_arr)
        margb.extend(face_argb)
        v_off += len(vx)
    return mvx, mvy, mvz, mfa, mfb, mfc, margb, mvg


def pack_model_parts(
    model_id: int,
    vx: Sequence[int],
    vy: Sequence[int],
    vz: Sequence[int],
    fa: Sequence[int],
    fb: Sequence[int],
    fc_arr: Sequence[int],
    face_argb: Sequence[int],
) -> bytes:
    vc = len(vx)
    fc = len(fa)
    return b"".join((
        struct.pack("<HHI", vc, fc, model_id),
        struct.pack(f"<{vc}h", *vx),
        struct.pack(f"<{vc}h", *vy),
        struct.pack(f"<{vc}h", *vz),
        struct.pack(f"<{fc}H", *fa),
        struct.pack(f"<{fc}H", *fb),
        struct.pack(f"<{fc}H", *fc_arr),
        struct.pack(f"<{fc}I", *face_argb),
    ))


def decode_model_raw(
    raw: bytes,
    model_id: int,
    recolors: Sequence[Tuple[int, int]] = (),
    retex: Sequence[Tuple[int, int]] = (),
    mat_hsl: Sequence[int] = (),
    mat_low_detail: Sequence[int] = (),
    mirror: bool = False,
    scale: Tuple[int, int, int] = (128, 128, 128),
    offset: Tuple[int, int, int] = (0, 0, 0),
    z_mirror: bool = False,
    stats: Optional[Dict[str, int]] = None,
) -> Optional[bytes]:
    """Decode RS2 NEW23/OLD18 model into compact little-endian RPAK_TYPE_MODEL payload."""
    parts = decode_model_parts(
        raw,
        recolors=recolors,
        retex=retex,
        mat_hsl=mat_hsl,
        mat_low_detail=mat_low_detail,
        mirror=mirror,
        scale=scale,
        offset=offset,
        z_mirror=z_mirror,
        stats=stats,
    )
    if parts is None:
        return None
    vx, vy, vz, fa, fb, fc_arr, face_argb, _ = parts
    return pack_model_parts(model_id, vx, vy, vz, fa, fb, fc_arr, face_argb)


# ---- Skeletal Animation Decoder (idx 20 SeqType, idx 0 AnimFrame, idx 1 AnimBase) ----

def parse_seq_type(
    cache_dir: str,
    fids20: Dict[int, List[int]],
    seq_id: int,
    seq_arch_cache: Optional[Dict[int, Dict[int, bytes]]] = None,
) -> Tuple[List[int], List[int]]:
    """Parse Build 578 idx 20 SeqType -> (frame_ids, delays)."""
    aid = seq_id >> 7
    fid = seq_id & 0x7F
    files: Optional[Dict[int, bytes]] = None
    if seq_arch_cache is not None:
        files = seq_arch_cache.get(aid)
    if files is None:
        path = os.path.join(cache_dir, "20", f"{aid}.dat")
        if aid not in fids20 or not os.path.exists(path):
            return [], []
        dec = js5_decompress(open(path, "rb").read())
        files = unpack_js5_archive(dec, fids20[aid])
        if seq_arch_cache is not None:
            seq_arch_cache[aid] = files
    buf = files.get(fid)
    if buf is None:
        return [], []
    pos = 0
    n = len(buf)
    frames: List[int] = []
    delays: List[int] = []
    while pos < n:
        op = buf[pos]
        pos += 1
        if op == 0:
            break
        elif op == 1:
            cnt = struct.unpack_from(">H", buf, pos)[0]
            pos += 2
            delays = list(struct.unpack_from(f">{cnt}H", buf, pos))
            pos += cnt * 2
            f_lo = struct.unpack_from(f">{cnt}H", buf, pos)
            pos += cnt * 2
            f_hi = struct.unpack_from(f">{cnt}H", buf, pos)
            pos += cnt * 2
            frames = [(f_hi[i] << 16) | f_lo[i] for i in range(cnt)]
        elif op in (2, 6, 7, 17, 19):
            pos += 2
        elif op in (5, 8, 9, 10, 11):
            pos += 1
        elif op in (4, 14, 15, 16, 18):
            pass
        elif op == 3:
            c = buf[pos]
            pos += 1 + c
        elif op == 12:
            c = buf[pos]
            pos += 1 + c * 4
        elif op == 13:
            c = struct.unpack_from(">H", buf, pos)[0]
            pos += 2
            for _ in range(c):
                sc = buf[pos]
                pos += 1
                if sc > 0:
                    pos += 3 + (sc - 1) * 2
        elif op == 20:
            pos += 4
        else:
            raise ValueError(f"unknown Build 578 SeqType op {op} in seq {seq_id}")
    return frames, delays


def parse_anim_base(cache_dir: str, base_id: int) -> Tuple[List[int], List[List[int]]]:
    """Parse Build 578 idx 1 AnimBase -> (types, groups)."""
    raw = js5_decompress(open(os.path.join(cache_dir, "1", f"{base_id}.dat"), "rb").read())
    cnt = raw[0]
    btypes = list(raw[1 : 1 + cnt])
    # Skip 3*cnt (shadow u8 + part u16)
    lens = list(raw[1 + 4 * cnt : 1 + 5 * cnt])
    pos = 1 + 5 * cnt
    groups: List[List[int]] = []
    for l in lens:
        groups.append(list(raw[pos : pos + l]))
        pos += l
    if pos != len(raw):
        raise ValueError(f"AnimBase {base_id} trailing bytes: {len(raw) - pos}")
    return btypes, groups


def parse_anim_frame(fraw: bytes, btypes: Sequence[int]) -> List[Tuple[int, int, int, int, int]]:
    """Parse Build 578 idx 0 AnimFrame -> list of (bone_idx, ttype, dx, dy, dz)."""
    cnt = fraw[2]
    fpos = 3
    vpos = 3 + cnt
    ops: List[Tuple[int, int, int, int, int]] = []
    last_bone = -1
    for i in range(cnt):
        fl = fraw[fpos + i]
        if fl == 0:
            continue
        ttype = btypes[i]
        if ttype != 0:
            for k in range(i - 1, last_bone, -1):
                if btypes[k] == 0:
                    ops.append((k, 0, 0, 0, 0))
                    break
        default = 128 if ttype == 3 else 0
        dx = default
        dy = default
        dz = default
        if fl & 1:
            dx, vpos = _get_smart_signed(fraw, vpos)
        if fl & 2:
            dy, vpos = _get_smart_signed(fraw, vpos)
        if fl & 4:
            dz, vpos = _get_smart_signed(fraw, vpos)
        ops.append((i, ttype, dx, dy, dz))
        last_bone = i
    if vpos != len(fraw):
        raise ValueError(f"AnimFrame trailing bytes: {len(fraw) - vpos}")
    return ops


def pack_vskin_chunk(vgroups: Sequence[int]) -> bytes:
    """Pack RPAK_TYPE_VSKIN (30): <HH (vert_count, 0) + u8[vert_count] (255 = unskinned)."""
    vc = len(vgroups)
    vskins = bytes((g & 0xFF) if (0 <= g <= 254) else 255 for g in vgroups)
    return struct.pack("<HH", vc, 0) + vskins


def pack_anim_base_chunk(
    base_id: int,
    bgroups: Sequence[Sequence[int]],
) -> Tuple[bytes, int, int]:
    """Pack RPAK_TYPE_ANIM_BASE (29): header(8B) + bone_head[bone_count] + bone_len[bone_count] + group_ids."""
    bone_count = len(bgroups)
    heads: List[int] = []
    lens: List[int] = []
    group_ids = bytearray()
    for glist in bgroups:
        heads.append(len(group_ids))
        lens.append(len(glist))
        for g in glist:
            if not (0 <= g <= 255):
                raise ValueError(f"AnimBase {base_id} group id {g} out of u8 range")
            group_ids.append(g)
    total_group_refs = len(group_ids)
    if total_group_refs > 65535:
        raise ValueError(f"AnimBase {base_id} total_group_refs {total_group_refs} exceeds u16")
    blob = b"".join((
        struct.pack("<HHI", base_id, bone_count, total_group_refs),
        struct.pack(f"<{bone_count}H", *heads),
        struct.pack(f"<{bone_count}H", *lens),
        bytes(group_ids),
    ))
    return blob, bone_count, total_group_refs


def pack_anim_skel_chunk(
    cache_dir: str,
    fids20: Dict[int, List[int]],
    fids0: Dict[int, List[int]],
    anim_id: int,
    expected_base_id: int,
    frame_arch_cache: Dict[int, Dict[int, bytes]],
    base_cache: Dict[int, Tuple[List[int], List[List[int]]]],
) -> Tuple[bytes, int, int, int]:
    """Pack an RS2 Build 578 sequence into a compact SKEL op-stream RPAK_TYPE_ANIM (28) payload."""
    frames, delays = parse_seq_type(cache_dir, fids20, anim_id)
    frame_count = len(frames)
    if frame_count == 0:
        raise ValueError(f"animation {anim_id} has 0 frames")

    base = base_cache.get(expected_base_id)
    if base is None:
        base = parse_anim_base(cache_dir, expected_base_id)
        base_cache[expected_base_id] = base
    btypes, bgroups = base
    bone_count = len(bgroups)

    frame_table_parts: List[bytes] = []
    op_parts: List[bytes] = []
    total_ops = 0
    total_ms = 0

    for fidx, fid_full in enumerate(frames):
        aid = fid_full >> 16
        fid = fid_full & 0xFFFF
        arch = frame_arch_cache.get(aid)
        if arch is None:
            dec = js5_decompress(open(os.path.join(cache_dir, "0", f"{aid}.dat"), "rb").read())
            arch = unpack_js5_archive(dec, fids0[aid])
            frame_arch_cache[aid] = arch
        fraw = arch[fid]
        frame_base_id = struct.unpack_from(">H", fraw, 0)[0]
        if frame_base_id != expected_base_id:
            raise ValueError(
                f"animation {anim_id} frame {fidx} has base_id={frame_base_id}, expected {expected_base_id}"
            )
        raw_ops = parse_anim_frame(fraw, btypes)
        op_offset = total_ops
        op_count = 0
        for bone_idx, ttype, dx, dy, dz in raw_ops:
            if ttype not in (0, 1, 2, 3):
                continue
            if not (0 <= bone_idx < bone_count):
                raise ValueError(
                    f"animation {anim_id} frame {fidx} bone_idx={bone_idx} >= bone_count={bone_count}"
                )
            cx = -32768 if dx < -32768 else (32767 if dx > 32767 else dx)
            cy = -32768 if dy < -32768 else (32767 if dy > 32767 else dy)
            cz = -32768 if dz < -32768 else (32767 if dz > 32767 else dz)
            op_parts.append(struct.pack("<BBhhh", bone_idx & 0xFF, ttype & 0xFF, cx, cy, cz))
            op_count += 1
        d_ms = max(20, delays[fidx] * 20)
        total_ms += d_ms
        frame_table_parts.append(struct.pack("<HHI", d_ms, op_count, op_offset))
        total_ops += op_count

    if total_ops > 65535:
        raise ValueError(f"animation {anim_id} total_ops={total_ops} exceeds u16")

    header = struct.pack(
        "<HHHHII",
        anim_id,
        frame_count,
        expected_base_id,
        total_ops,
        total_ms,
        RPAK_ANIM_MAGIC_SKEL,
    )
    blob = header + b"".join(frame_table_parts) + b"".join(op_parts)
    assert len(blob) == 16 + frame_count * 8 + total_ops * 8
    return blob, frame_count, total_ops, total_ms


def resolve_scenery_anim(
    cache_dir: str,
    fids20: Dict[int, List[int]],
    fids0: Dict[int, List[int]],
    anim_id: int,
    seq_arch_cache: Dict[int, Dict[int, bytes]],
    frame_arch_cache: Dict[int, Dict[int, bytes]],
    base_cache: Dict[int, Tuple[List[int], List[List[int]]]],
    result_cache: Dict[int, Optional[Tuple[int, bytes, int, int, int]]],
) -> Optional[Tuple[int, bytes, int, int, int]]:
    """
    Validate & pack a scenery SeqType if it has >= 1 geometric op (ttype in (1, 2, 3)).
    Returns (base_id, skel_blob, frame_count, total_ops, total_ms) or None.
    """
    if anim_id in result_cache:
        return result_cache[anim_id]
    try:
        frames, delays = parse_seq_type(cache_dir, fids20, anim_id, seq_arch_cache)
        if not frames:
            result_cache[anim_id] = None
            return None

        base_id = -1
        btypes: List[int] = []
        bgroups: List[List[int]] = []
        bone_count = 0
        frame_table_parts: List[bytes] = []
        op_parts: List[bytes] = []
        total_ops = 0
        total_ms = 0
        geom_ops = 0

        for fidx, fid_full in enumerate(frames):
            aid = fid_full >> 16
            fid = fid_full & 0xFFFF
            arch = frame_arch_cache.get(aid)
            if arch is None:
                fpath = os.path.join(cache_dir, "0", f"{aid}.dat")
                if aid not in fids0 or not os.path.exists(fpath):
                    result_cache[anim_id] = None
                    return None
                dec = js5_decompress(open(fpath, "rb").read())
                arch = unpack_js5_archive(dec, fids0[aid])
                frame_arch_cache[aid] = arch
            fraw = arch.get(fid)
            if fraw is None or len(fraw) < 3:
                result_cache[anim_id] = None
                return None
            frame_base_id = struct.unpack_from(">H", fraw, 0)[0]
            if base_id < 0:
                base_id = frame_base_id
                base = base_cache.get(base_id)
                if base is None:
                    bpath = os.path.join(cache_dir, "1", f"{base_id}.dat")
                    if not os.path.exists(bpath):
                        result_cache[anim_id] = None
                        return None
                    base = parse_anim_base(cache_dir, base_id)
                    base_cache[base_id] = base
                btypes, bgroups = base
                bone_count = len(bgroups)
                # Validate packable AnimBase limits
                tot_refs = sum(len(gl) for gl in bgroups)
                if tot_refs > 65535 or any(any(g < 0 or g > 255 for g in gl) for gl in bgroups):
                    result_cache[anim_id] = None
                    return None
            elif frame_base_id != base_id:
                result_cache[anim_id] = None
                return None

            raw_ops = parse_anim_frame(fraw, btypes)
            op_offset = total_ops
            op_count = 0
            for bone_idx, ttype, dx, dy, dz in raw_ops:
                if ttype not in (0, 1, 2, 3):
                    continue
                if not (0 <= bone_idx < bone_count):
                    result_cache[anim_id] = None
                    return None
                if ttype in (1, 2, 3):
                    geom_ops += 1
                cx = -32768 if dx < -32768 else (32767 if dx > 32767 else dx)
                cy = -32768 if dy < -32768 else (32767 if dy > 32767 else dy)
                cz = -32768 if dz < -32768 else (32767 if dz > 32767 else dz)
                op_parts.append(struct.pack("<BBhhh", bone_idx & 0xFF, ttype & 0xFF, cx, cy, cz))
                op_count += 1
            d_ms = max(20, delays[fidx] * 20)
            total_ms += d_ms
            frame_table_parts.append(struct.pack("<HHI", d_ms, op_count, op_offset))
            total_ops += op_count

        if geom_ops == 0 or total_ops > 65535 or base_id < 0:
            result_cache[anim_id] = None
            return None

        frame_count = len(frames)
        header = struct.pack(
            "<HHHHII",
            anim_id & 0xFFFF,
            frame_count,
            base_id & 0xFFFF,
            total_ops,
            total_ms,
            RPAK_ANIM_MAGIC_SKEL,
        )
        blob = header + b"".join(frame_table_parts) + b"".join(op_parts)
        res = (base_id, blob, frame_count, total_ops, total_ms)
        result_cache[anim_id] = res
        return res
    except Exception:
        result_cache[anim_id] = None
        return None


# ---- Sprite Decoder (idx 8) ----

def decode_sprite_chunk(raw: bytes, frame_idx: int) -> bytes:
    """Decode RS2 indexed sprite frame into compact RPAK_TYPE_SPRITE payload."""
    raw_len = len(raw)
    if raw_len < 7:
        raise ValueError("truncated sprite")
    n = struct.unpack_from(">H", raw, raw_len - 2)[0]
    if n == 0 or frame_idx >= n or raw_len < 7 + n * 8:
        raise ValueError(f"sprite frame {frame_idx} out of range (n={n})")
    pos = raw_len - 7 - n * 8
    max_w, max_h = struct.unpack_from(">HH", raw, pos)
    pal_sz = raw[pos + 4] + 1
    pal_bytes = (pal_sz - 1) * 3
    pal_off = pos - pal_bytes
    if pal_off < 0:
        raise ValueError("sprite palette OOB")

    pal = [0] * 256
    for pi in range(1, pal_sz):
        o = pal_off + (pi - 1) * 3
        rgb = (raw[o] << 16) | (raw[o + 1] << 8) | raw[o + 2]
        if rgb == 0:
            rgb = 1
        pal[pi] = 0xFF000000 | rgb

    meta = pos + 5
    p = 0
    for fi in range(frame_idx + 1):
        fl = raw[p]
        p += 1
        fw = struct.unpack_from(">H", raw, meta + n * 4 + fi * 2)[0]
        fh = struct.unpack_from(">H", raw, meta + n * 6 + fi * 2)[0]
        npix = fw * fh
        has_alpha = bool(fl & 2)
        need = npix * 2 if has_alpha else npix
        if p + need > pal_off:
            raise ValueError("sprite pixel stream OOB")
        if fi == frame_idx:
            off_x = struct.unpack_from(">H", raw, meta + fi * 2)[0]
            off_y = struct.unpack_from(">H", raw, meta + n * 2 + fi * 2)[0]
            col_major = bool(fl & 1)
            pixels = [0] * npix
            for y in range(fh):
                for x in range(fw):
                    idx = x * fh + y if col_major else y * fw + x
                    cidx = raw[p + idx]
                    if cidx == 0:
                        argb = 0
                    elif has_alpha:
                        a = raw[p + npix + idx]
                        argb = 0 if a == 0 else ((a << 24) | (pal[cidx] & 0x00FFFFFF))
                    else:
                        argb = pal[cidx]
                    pixels[y * fw + x] = argb
            # Match Rs578Sprite header byte-for-byte: loaded=1 at +14, _pad=0 at +15
            hdr = struct.pack("<HHHHHHHBB", fw, fh, off_x, off_y, max_w, max_h, n, 1, 0)
            return hdr + struct.pack(f"<{npix}I", *pixels)
        p += need
    raise ValueError("sprite decode failed")


# ---- Font Decoder (idx 8 + idx 13) -> Exact Rs578Font (25,060B) ----

def decode_font_chunk(cache_dir: str, font_id: int) -> bytes:
    """Decode RS2 proportional bitmap font into exact Rs578Font struct (25,060B)."""
    dec = js5_decompress(open(os.path.join(cache_dir, "8", f"{font_id}.dat"), "rb").read())
    raw_len = len(dec)
    n = struct.unpack_from(">H", dec, raw_len - 2)[0]
    pos = raw_len - 7 - n * 8
    max_h = struct.unpack_from(">H", dec, pos + 2)[0]
    pal_sz = dec[pos + 4] + 1
    pal_off = pos - (pal_sz - 1) * 3
    meta = pos + 5

    line_height = max_h if (0 < max_h <= 255) else 12
    max_ascent = line_height
    max_descent = 0
    gw = [0] * 96
    gh = [0] * 96
    gx = [0] * 96
    gy = [0] * 96
    adv = [0] * 96
    bits = bytearray(24576)

    p = 0
    for fi in range(min(n, 128)):
        fl = dec[p]
        p += 1
        fw = struct.unpack_from(">H", dec, meta + n * 4 + fi * 2)[0]
        fh = struct.unpack_from(">H", dec, meta + n * 6 + fi * 2)[0]
        npix = fw * fh
        has_alpha = bool(fl & 2)
        need = npix * 2 if has_alpha else npix
        if fi >= 32:
            g = fi - 32
            ox = min(127, struct.unpack_from(">H", dec, meta + fi * 2)[0])
            oy = min(127, struct.unpack_from(">H", dec, meta + n * 2 + fi * 2)[0])
            gx[g] = ox
            gy[g] = oy
            cw = min(16, fw)
            ch = min(16, fh)
            gw[g] = cw
            gh[g] = ch
            adv[g] = 4 if (fi == 32 and cw == 0) else (cw + 1)
            col_major = bool(fl & 1)
            base = g * 256
            for y in range(ch):
                for x in range(cw):
                    idx = x * fh + y if col_major else y * fw + x
                    cidx = dec[p + idx]
                    if cidx != 0:
                        cov = dec[p + npix + idx] if has_alpha else 255
                        bits[base + y * 16 + x] = cov
        p += need

    # Optional proportional metrics from 13/<font_id>.dat
    mpath = os.path.join(cache_dir, "13", f"{font_id}.dat")
    if os.path.exists(mpath):
        mdec = js5_decompress(open(mpath, "rb").read())
        if len(mdec) >= 263 and mdec[0] == 0 and mdec[1] == 0:
            for g in range(96):
                adv[g] = mdec[g + 34]
            line_height = mdec[258]
            max_ascent = mdec[261]
            max_descent = mdec[262]

    blob = struct.pack(
        "<BBBB96B96B96b96b96B",
        1, line_height, max_ascent, max_descent,
        *gw, *gh, *gx, *gy, *adv,
    ) + bytes(bits)
    assert len(blob) == 25060
    return blob


def bake_interface_499_backdrop(cache_dir: str) -> bytes:
    """Render authentic Build 578 Interface 499 3D scroll models (20852/20836/20850/20837) into a 512x334 indexed parchment backdrop."""
    import math
    W, H = 512, 334
    img = bytearray(W * H * 4)

    def unpack_m(mid: int):
        raw = js5_decompress(open(os.path.join(cache_dir, "7", f"{mid}.dat"), "rb").read())
        blob = decode_model_raw(raw, mid)
        vc, fc, _ = struct.unpack_from("<HHI", blob, 0)
        off = 8
        vx = struct.unpack_from(f"<{vc}h", blob, off); off += 2 * vc
        vy = struct.unpack_from(f"<{vc}h", blob, off); off += 2 * vc
        vz = struct.unpack_from(f"<{vc}h", blob, off); off += 2 * vc
        fa = struct.unpack_from(f"<{fc}H", blob, off); off += 2 * fc
        fb = struct.unpack_from(f"<{fc}H", blob, off); off += 2 * fc
        fc_a = struct.unpack_from(f"<{fc}H", blob, off); off += 2 * fc
        fargb = struct.unpack_from(f"<{fc}I", blob, off)
        return vx, vy, vz, fa, fb, fc_a, fargb

    def render_widget(mid: int, wx: int, wy: int, ww: int, wh: int, ox: int, oy: int, rx: int, ry: int, rz: int, zoom: int, sy_scale: float = 1.0, is_roller: bool = False):
        vx, vy, vz, fa, fb, fc_a, fargb = unpack_m(mid)
        ay = ry * 2.0 * math.pi / 2048.0
        ax = rx * 2.0 * math.pi / 2048.0
        az = rz * 2.0 * math.pi / 2048.0
        cy_r, sy_r = math.cos(ay), math.sin(ay)
        cx_r, sx_r = math.cos(ax), math.sin(ax)
        cz_r, sz_r = math.cos(az), math.sin(az)

        cx = wx + ww * 0.5 + ox
        cy = wy + wh * 0.5 + oy
        pts = []
        for x, y, z in zip(vx, vy, vz):
            x1 = x * cy_r + z * sy_r
            z1 = z * cy_r - x * sy_r
            y1 = y
            x2 = x1 * cz_r + y1 * sz_r
            y2 = y1 * cz_r - x1 * sz_r
            z2 = z1
            yc = y2 * cx_r - z2 * sx_r
            zc = y2 * sx_r + z2 * cx_r + zoom
            xc = x2
            if zc < 8.0:
                zc = 8.0
            px = cx + (xc * 512.0) / zc
            py = cy + (yc * 512.0 * sy_scale) / zc
            pts.append((px, py, zc, xc, yc, zc))

        vnx = [0.0] * len(vx)
        vny = [0.0] * len(vx)
        vnz = [0.0] * len(vx)
        for i in range(len(fa)):
            a, b, c = fa[i], fb[i], fc_a[i]
            ux, uy, uz = pts[b][3] - pts[a][3], pts[b][4] - pts[a][4], pts[b][5] - pts[a][5]
            vx_, vy_, vz_ = pts[c][3] - pts[a][3], pts[c][4] - pts[a][4], pts[c][5] - pts[a][5]
            nx = uy * vz_ - uz * vy_
            ny = uz * vx_ - ux * vz_
            nz = ux * vy_ - uy * vx_
            if nz > 0.0:
                nx, ny, nz = -nx, -ny, -nz
            for k in (a, b, c):
                vnx[k] += nx
                vny[k] += ny
                vnz[k] += nz
        vshade = []
        lx, ly, lz = -0.35, -0.45, -0.82
        for k in range(len(vx)):
            nl = math.sqrt(vnx[k] * vnx[k] + vny[k] * vny[k] + vnz[k] * vnz[k])
            if nl > 1e-5:
                dot = max(0.0, (vnx[k] * lx + vny[k] * ly + vnz[k] * lz) / nl)
                vshade.append(0.58 + 0.48 * dot)
            else:
                vshade.append(0.92)

        zbuf = [1e18] * (W * H)
        for i in range(len(fa)):
            a, b, c = fa[i], fb[i], fc_a[i]
            argb = fargb[i]
            if ((argb >> 24) & 0xFF) < 16:
                continue
            br = (argb >> 16) & 0xFF
            bg = (argb >> 8) & 0xFF
            bb = argb & 0xFF
            if br == 0xD9 and bg == 0xCB and bb == 0xB5:
                if is_roller:
                    br, bg, bb = 0xCE, 0xB4, 0x82
                else:
                    br, bg, bb = 0xE2, 0xCC, 0x9C

            x0, y0, z0, s0 = pts[a][0], pts[a][1], pts[a][2], vshade[a]
            x1, y1, z1, s1 = pts[b][0], pts[b][1], pts[b][2], vshade[b]
            x2, y2, z2, s2 = pts[c][0], pts[c][1], pts[c][2], vshade[c]
            area = (x1 - x0) * (y2 - y0) - (y1 - y0) * (x2 - x0)
            if abs(area) < 0.01:
                continue
            minx = max(0, int(math.floor(min(x0, x1, x2))))
            maxx = min(W - 1, int(math.ceil(max(x0, x1, x2))))
            miny = max(0, int(math.floor(min(y0, y1, y2))))
            maxy = min(H - 1, int(math.ceil(max(y0, y1, y2))))
            inv_a = 1.0 / area
            for py_i in range(miny, maxy + 1):
                py_c = py_i + 0.5
                for px_i in range(minx, maxx + 1):
                    px_c = px_i + 0.5
                    w0 = ((x1 - px_c) * (y2 - py_c) - (y1 - py_c) * (x2 - px_c)) * inv_a
                    w1 = ((x2 - px_c) * (y0 - py_c) - (y2 - py_c) * (x0 - px_c)) * inv_a
                    w2 = 1.0 - w0 - w1
                    if w0 >= -1e-4 and w1 >= -1e-4 and w2 >= -1e-4:
                        zz = w0 * z0 + w1 * z1 + w2 * z2
                        idx = py_i * W + px_i
                        if zz < zbuf[idx]:
                            zbuf[idx] = zz
                            sh = w0 * s0 + w1 * s1 + w2 * s2
                            n1 = math.sin(px_i * 0.13 + py_i * 0.07) * math.cos(px_i * 0.05 - py_i * 0.11)
                            n2 = ((px_i * 73856093 ^ py_i * 19349663) & 15) / 15.0 - 0.5
                            s = sh * (1.0 + n1 * 0.025 + n2 * 0.020)
                            o = idx * 4
                            img[o]     = min(255, max(0, int(br * s)))
                            img[o + 1] = min(255, max(0, int(bg * s)))
                            img[o + 2] = min(255, max(0, int(bb * s)))
                            img[o + 3] = 255

    # Interface 499 child draw order: 1 (header), 2 (main), 3 (right scroll), 4 & 5 (rollers), 27 (top-right mini scroll)
    render_widget(20852,  11,   7, 334,  51,   0,  -3, 512, 1024, 0, 1357)
    render_widget(20836,  -4,  66, 372, 264,  74, -21, 512,    0, 0, 1393)
    render_widget(20850, 359,  38, 142, 280, -17,   1, 520, 1024, 0, 1442, sy_scale=1.105)
    render_widget(20837, 353,  32, 154,  12,  -2,  -1, 517, 1024, 0, 1442, is_roller=True)
    render_widget(20837, 352, 316, 154,  12,  -2,  -1, 517, 1024, 0, 1442, is_roller=True)
    render_widget(20852, 349,   8, 130,  20,   0,  -2, 512, 1024, 0, 3500)

    # 1px dark sepia outline around torn parchment silhouettes
    out = bytearray(img)
    for y in range(H):
        for x in range(W):
            if img[(y * W + x) * 4 + 3] == 0:
                near = False
                for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1)):
                    nx, ny = x + dx, y + dy
                    if 0 <= nx < W and 0 <= ny < H and img[(ny * W + nx) * 4 + 3] == 255:
                        near = True
                        break
                if near:
                    o = (y * W + x) * 4
                    out[o] = 0x3A; out[o + 1] = 0x29; out[o + 2] = 0x14; out[o + 3] = 255

    # Quantize to <=256 palette entries (0 = transparent, 1..255 = RGB555-bucketed exact averages)
    buckets: Dict[int, List[int]] = {}
    for i in range(W * H):
        o = i * 4
        if out[o + 3] == 0:
            continue
        r, g, b = out[o], out[o + 1], out[o + 2]
        key = ((r >> 2) << 12) | ((g >> 2) << 6) | (b >> 2)
        acc = buckets.get(key)
        if acc is None:
            buckets[key] = [r, g, b, 1]
        else:
            acc[0] += r; acc[1] += g; acc[2] += b; acc[3] += 1

    # Top 255 most frequent buckets
    top = sorted(buckets.items(), key=lambda kv: kv[1][3], reverse=True)[:255]
    pal = [0] * 256
    key_to_idx: Dict[int, int] = {}
    pal_rgb: List[Tuple[int, int, int]] = []
    for idx, (k, acc) in enumerate(top, start=1):
        rr = acc[0] // acc[3]
        gg = acc[1] // acc[3]
        bb = acc[2] // acc[3]
        pal[idx] = 0xFF000000 | (rr << 16) | (gg << 8) | bb
        key_to_idx[k] = idx
        pal_rgb.append((rr, gg, bb))

    pix = bytearray(W * H)
    fallback_cache: Dict[int, int] = {}
    for i in range(W * H):
        o = i * 4
        if out[o + 3] == 0:
            continue
        r, g, b = out[o], out[o + 1], out[o + 2]
        key = ((r >> 2) << 12) | ((g >> 2) << 6) | (b >> 2)
        ci = key_to_idx.get(key)
        if ci is None:
            ci = fallback_cache.get(key)
            if ci is None:
                best_d = 1 << 30
                best_i = 1
                for j, (pr, pg, pb) in enumerate(pal_rgb, start=1):
                    d = (r - pr) * (r - pr) + (g - pg) * (g - pg) + (b - pb) * (b - pb)
                    if d < best_d:
                        best_d = d
                        best_i = j
                ci = best_i
                fallback_cache[key] = ci
        pix[i] = ci

    return struct.pack("<HHHH", W, H, 256, 0) + struct.pack("<256I", *pal) + bytes(pix)


UI_ATLAS_SPRITE_IDS: Tuple[int, ...] = tuple(sorted(set((
    # Orbs empty + active fills (748/749/750/747)
    1245, 1800, 1801, 1802,
    # Shared stone chrome, chat tabs (751), modal controls
    851, 852, 831, 417, 1020, 1022,
    # Combat (884), Skills (320), Quests (190/259), Equipment (387)
    1410, 174, 175, 697, 699, 675, 1715, 912,
    # Prayer chrome (271) + 27 Standard Prayers + 20 Ancient Curses
    155, 651, 938,
    115, 116, 117, 133, 134, 118, 119, 120, 121, 122,
    123, 502, 503, 124, 125, 126, 944, 127, 128, 129,
    504, 505, 131, 130, 132, 945, 946,
    2329, 2325, 2326, 2324, 2323, 2345, 2339, 2341, 2340, 2328,
    2331, 2332, 2333, 2334, 2336, 2337, 2346, 2322, 2330, 2321,
    # Magic (192 Modern, 193 Ancient, 430 Lunar) + toolbar
    356, 15, 17, 19, 71, 73, 76, 79, 82, 85, 88, 90, 94,
    96, 98, 101, 102, 815, 816, 817, 818, 369, 370, 371, 80, 91,
    375, 376, 377, 378, 383, 384, 385, 386,
    614, 611,
    1701, 2191, 2192, 2193, 2194, 2195, 1704, 1705, 1706,
    # Clan (589), Logout (182)
    1070, 177, 178,
    # Options / Settings (261 + 743)
    761, 762, 1392, 661, 663, 662, 664, 665, 677, 676, 660, 673,
    692, 693, 694, 695, 696, 1465,
    # Emotes (464)
    700, 701, 702, 703, 704, 705, 706, 707, 708, 709,
    710, 711, 712, 713, 714, 715, 716, 717, 718, 719, 720, 721, 759,
    # Music (187)
    9, 846, 847, 848, 849, 828, 841,
    # Bank (762) + Grand Exchange (105)
    1454, 1729, 1730, 1423, 1425, 1427,
    1164, 1170, 1168, 1137,
))))


def pack_ui_sprite_atlas(cache_dir: str) -> bytes:
    """Pack sorted 24-byte UiSpriteMeta table + contiguous ARGB32 pixel buffer for all Build 578 UI icons."""
    entries: List[Tuple[int, int, int]] = [(sid, 0, sid) for sid in UI_ATLAS_SPRITE_IDS]
    # Pack all 8 frames of Build 578 sprite 299 (click cross: 0..3 yellow -> keys 2990..2993, 4..7 red -> keys 2994..2997)
    for fi in range(8):
        entries.append((299, fi, 2990 + fi))
    entries.sort(key=lambda e: e[2])
    metas = bytearray()
    px_chunks: List[bytes] = []
    px_off = 0
    raw_cache: Dict[int, bytes] = {}
    for sid, fidx, key_id in entries:
        sraw = raw_cache.get(sid)
        if sraw is None:
            sraw = js5_decompress(open(os.path.join(cache_dir, "8", f"{sid}.dat"), "rb").read())
            raw_cache[sid] = sraw
        sblob = decode_sprite_chunk(sraw, fidx)
        fw, fh, off_x, off_y, max_w, max_h = struct.unpack_from("<HHHHHH", sblob, 0)
        px_bytes = sblob[16 : 16 + fw * fh * 4]
        metas += struct.pack("<IHHIHHHHHH", key_id, fidx, 0, px_off, fw, fh, off_x, off_y, max_w, max_h)
        px_chunks.append(px_bytes)
        px_off += fw * fh
    return struct.pack("<II", len(entries), px_off) + bytes(metas) + b"".join(px_chunks)


# ============================================================================
# 3. Voidscape .rpak Archive Writer
# ============================================================================

def _fnv1a64(s: bytes) -> int:
    h = 0xCBF29CE484222325
    for b in s:
        h ^= b
        h = (h * 0x100000001B3) & 0xFFFFFFFFFFFFFFFF
    return h


class RpakBuilder:
    """Assembles a validated Voidscape .rpak archive with LZ4 + CRC32C + BLAKE3-256."""

    def __init__(self) -> None:
        self._chunks: List[Tuple[int, int, bytes, bytes, int, int]] = []
        self._seen: set = set()

    def add_chunk(self, chunk_type: int, chunk_id: int, raw: bytes, name: str = "") -> None:
        key = (chunk_type, chunk_id)
        if key in self._seen:
            raise ValueError(f"duplicate .rpak chunk ({chunk_type}, {chunk_id})")
        self._seen.add(key)
        comp = lz4_compress_block(raw)
        c32 = crc32c(comp)
        nhash = _fnv1a64(name.encode("utf-8")) if name else 0
        self._chunks.append((chunk_type, chunk_id, raw, comp, c32, nhash))

    def put_chunk_replace(self, chunk_type: int, chunk_id: int, raw: bytes, name: str = "") -> None:
        key = (chunk_type, chunk_id)
        if key in self._seen:
            self._chunks = [c for c in self._chunks if (c[0], c[1]) != key]
            self._seen.remove(key)
        self.add_chunk(chunk_type, chunk_id, raw, name)

    def add_precompressed_chunk(self, chunk_type: int, chunk_id: int, raw_len: int, comp: bytes, c32: int, nhash: int) -> None:
        key = (chunk_type, chunk_id)
        if key in self._seen:
            return
        self._seen.add(key)
        # Store raw_len sentinel bytes-like length via placeholder; build() only needs len(raw)
        self._chunks.append((chunk_type, chunk_id, raw_len, comp, c32, nhash))  # type: ignore[arg-type]

    def chunk_counts_by_type(self) -> Dict[int, int]:
        counts: Dict[int, int] = {}
        for ctype, *_ in self._chunks:
            counts[ctype] = counts.get(ctype, 0) + 1
        return counts

    def build(self) -> bytes:
        # Sort TOC deterministically by (chunk_type, chunk_id)
        chunks = sorted(self._chunks, key=lambda c: (c[0], c[1]))
        n = len(chunks)
        toc_offset = RPAK_HEADER_SIZE
        data_offset = toc_offset + n * RPAK_TOC_ENTRY_SIZE

        toc_parts: List[bytes] = []
        data_parts: List[bytes] = []
        cur_off = data_offset

        for ctype, cid, raw, comp, c32, nhash in chunks:
            raw_len = raw if isinstance(raw, int) else len(raw)
            toc_parts.append(struct.pack(
                "<HHIQIIIIQQ",
                ctype,
                RPAK_FLAG_LZ4,
                cid,
                cur_off,
                len(comp),
                raw_len,
                c32,
                0,
                nhash,
                0,
            ))
            data_parts.append(comp)
            cur_off += len(comp)

        body = b"".join(toc_parts) + b"".join(data_parts)
        total_bytes = RPAK_HEADER_SIZE + len(body)
        root_digest = blake3_256(body)
        assert len(root_digest) == 32

        header = struct.pack(
            "<IHHIIQQ32s",
            RPAK_MAGIC,
            RPAK_VERSION,
            RPAK_FLAG_LZ4 | RPAK_FLAG_SORTED_TOC,
            n,
            toc_offset,
            total_bytes,
            0,
            root_digest,
        )
        assert len(header) == RPAK_HEADER_SIZE
        return header + body


# ============================================================================
# 4. Kahlua Lua 5.5 Region Interaction Scaffold Emitter
# ============================================================================

def _lua_escape(s: str) -> str:
    return (
        s.replace("\\", "\\\\")
        .replace('"', '\\"')
        .replace("\n", "\\n")
        .replace("\r", "\\r")
    )


def emit_kahlua_scaffold(
    out_path: str,
    region_summaries: Dict[int, Dict[int, Tuple[str, str, int, Tuple[int, int, int]]]],
) -> None:
    lines = [
        "-- Auto-generated by tools/convert_cache.py — Kahlua Lua 5.5 region interaction scaffold",
        "-- Lists every interactive LocType (named or actionable) placed in converted regions.",
        "",
        "local RegionLocs = {",
    ]
    for region_id in sorted(region_summaries.keys()):
        rx, ry = region_id >> 8, region_id & 255
        entries = region_summaries[region_id]
        lines.append(f"  [{region_id}] = {{ -- region ({rx}, {ry}), {len(entries)} interactive loc types")
        for obj_id in sorted(entries.keys()):
            name, action0, cnt, (sx, sy, sp) = entries[obj_id]
            lines.append(
                f'    [{obj_id}] = {{ obj_id = {obj_id}, name = "{_lua_escape(name)}", '
                f'action0 = "{_lua_escape(action0)}", count = {cnt}, '
                f'sample = {{ x = {sx}, y = {sy}, plane = {sp} }} }},'
            )
        lines.append("  },")
    lines.append("}")
    lines.append("")
    lines.append("return RegionLocs")
    lines.append("")

    parent = os.path.dirname(os.path.abspath(out_path))
    if parent:
        os.makedirs(parent, exist_ok=True)
    with open(out_path, "w", encoding="utf-8") as f:
        f.write("\n".join(lines))


# ============================================================================
# 5. Build 578 ObjType (idx 19), NpcType (idx 18), Inventory & Def Exporter
# ============================================================================

def _toml_escape(s: str) -> str:
    out: List[str] = []
    for ch in s:
        o = ord(ch)
        if ch == "\\":
            out.append("\\\\")
        elif ch == '"':
            out.append('\\"')
        elif ch == "\n":
            out.append("\\n")
        elif ch == "\r":
            out.append("\\r")
        elif ch == "\t":
            out.append("\\t")
        elif o < 0x20 or o == 0x7F:
            out.append(f"\\u{o:04x}")
        else:
            out.append(ch)
    return "".join(out)


def _toml_str_array(items: Sequence[str]) -> str:
    return "[" + ", ".join(f'"{_toml_escape(x)}"' for x in items) + "]"


def _load_xteas(xteas_path: str) -> Dict[int, List[int]]:
    xteas: Dict[int, List[int]] = {}
    if xteas_path and os.path.exists(xteas_path):
        with open(xteas_path, "r", encoding="utf-8") as f:
            for entry in json.load(f):
                ms = entry.get("mapsquare")
                key = entry.get("key")
                if ms is not None and isinstance(key, list) and len(key) == 4:
                    xteas[int(ms)] = [int(w) for w in key]
    return xteas


def discover_all_regions(names5: Dict[int, int]) -> List[int]:
    """Discover all m<rx>_<ry> region IDs present in idx 5, sorted ascending."""
    out: List[int] = []
    for rx in range(128):
        for ry in range(256):
            if rs578_djb2(f"m{rx}_{ry}") in names5:
                out.append((rx << 8) | ry)
    return out


def parse_obj_def(item_id: int, buf: bytes) -> Dict[str, Any]:
    """Parse Build 578 idx 19 ObjType (Item) definition."""
    pos = 0
    n = len(buf)
    name = ""
    inv_model = 0
    male_wear1 = 0
    male_wear2 = 0
    female_wear1 = 0
    female_wear2 = 0
    zoom2d = 2000
    xan2d = 0
    yan2d = 0
    zan2d = 0
    value = 1
    stackable = False
    members = False
    tradeable = False
    cert_id = -1
    cert_template = -1
    lent_id = -1
    lent_template = -1
    actions = ["", "", "", "", ""]
    recol: List[Tuple[int, int]] = []
    retex: List[Tuple[int, int]] = []
    while pos < n:
        op = buf[pos]
        pos += 1
        if op == 0:
            break
        elif op == 1:
            inv_model = struct.unpack_from(">H", buf, pos)[0]
            pos += 2
        elif op == 2:
            end = buf.index(0, pos)
            name = buf[pos:end].decode("latin1")
            pos = end + 1
        elif op == 4:
            zoom2d = struct.unpack_from(">H", buf, pos)[0]
            pos += 2
        elif op == 5:
            xan2d = struct.unpack_from(">H", buf, pos)[0]
            pos += 2
        elif op == 6:
            yan2d = struct.unpack_from(">H", buf, pos)[0]
            pos += 2
        elif op == 95:
            zan2d = struct.unpack_from(">H", buf, pos)[0]
            pos += 2
        elif op == 23:
            male_wear1 = struct.unpack_from(">H", buf, pos)[0]
            pos += 2
        elif op == 24:
            male_wear2 = struct.unpack_from(">H", buf, pos)[0]
            pos += 2
        elif op == 25:
            female_wear1 = struct.unpack_from(">H", buf, pos)[0]
            pos += 2
        elif op == 26:
            female_wear2 = struct.unpack_from(">H", buf, pos)[0]
            pos += 2
        elif op in (7, 8, 18, 78, 79, 90, 91, 92, 93, 110, 111, 112):
            pos += 2
        elif op == 97:
            cert_id = struct.unpack_from(">H", buf, pos)[0]
            pos += 2
        elif op == 98:
            cert_template = struct.unpack_from(">H", buf, pos)[0]
            pos += 2
        elif op == 121:
            lent_id = struct.unpack_from(">H", buf, pos)[0]
            pos += 2
        elif op == 122:
            lent_template = struct.unpack_from(">H", buf, pos)[0]
            pos += 2
        elif op == 11:
            stackable = True
        elif op == 12:
            value = struct.unpack_from(">i", buf, pos)[0]
            pos += 4
        elif op == 16:
            members = True
        elif op in (96, 113, 114, 115):
            pos += 1
        elif 30 <= op < 35:
            pos = buf.index(0, pos) + 1
        elif 35 <= op < 40:
            end = buf.index(0, pos)
            actions[op - 35] = buf[pos:end].decode("latin1")
            pos = end + 1
        elif op == 40:
            cnt = buf[pos]
            pos += 1
            for _ in range(cnt):
                recol.append(struct.unpack_from(">HH", buf, pos))
                pos += 4
        elif op == 41:
            cnt = buf[pos]
            pos += 1
            for _ in range(cnt):
                retex.append(struct.unpack_from(">HH", buf, pos))
                pos += 4
        elif op == 42:
            cnt = buf[pos]
            pos += 1 + cnt
        elif op == 65:
            tradeable = True
        elif 100 <= op < 110:
            pos += 4
        elif op in (125, 126, 127, 128, 129, 130):
            pos += 3
        elif op == 132:
            cnt = buf[pos]
            pos += 1 + cnt * 2
        elif op == 249:
            cnt = buf[pos]
            pos += 1
            for _ in range(cnt):
                is_str = buf[pos]
                pos += 4
                if is_str == 1:
                    pos = buf.index(0, pos) + 1
                else:
                    pos += 4
        else:
            raise ValueError(f"unknown Build 578 ObjType op {op} in item {item_id}")
    val_clamped = max(0, value)
    return {
        "id": item_id,
        "name": name,
        "value": value,
        "low_alch": (val_clamped * 2) // 5,
        "high_alch": (val_clamped * 3) // 5,
        "stackable": stackable,
        "members": members,
        "tradeable": tradeable,
        "inv_model": inv_model,
        "male_wear1": male_wear1,
        "male_wear2": male_wear2,
        "female_wear1": female_wear1,
        "female_wear2": female_wear2,
        "zoom2d": zoom2d,
        "xan2d": xan2d,
        "yan2d": yan2d,
        "zan2d": zan2d,
        "cert_id": cert_id,
        "cert_template": cert_template,
        "lent_id": lent_id,
        "lent_template": lent_template,
        "actions": actions,
        "recol": recol,
        "retex": retex,
    }


def resolve_obj_templates(objs: Dict[int, Dict[str, Any]]) -> None:
    """Resolve bank-note (op 97/98) and lent-item (op 121/122) template inheritance in-place."""
    for od in objs.values():
        cert_template = od.get("cert_template", -1)
        cert_id = od.get("cert_id", -1)
        if cert_template >= 0 and cert_id in objs:
            base = objs[cert_id]
            od["name"] = base["name"]
            od["value"] = base["value"]
            val_clamped = max(0, base["value"])
            od["low_alch"] = (val_clamped * 2) // 5
            od["high_alch"] = (val_clamped * 3) // 5
            od["members"] = base["members"]
            od["stackable"] = True
        lent_template = od.get("lent_template", -1)
        lent_id = od.get("lent_id", -1)
        if lent_template >= 0 and lent_id in objs:
            base = objs[lent_id]
            od["name"] = base["name"]
            od["value"] = base["value"]
            val_clamped = max(0, base["value"])
            od["low_alch"] = (val_clamped * 2) // 5
            od["high_alch"] = (val_clamped * 3) // 5
            od["members"] = base["members"]
            od["tradeable"] = False


def parse_npc_def(npc_id: int, buf: bytes) -> Dict[str, Any]:
    """Parse Build 578 idx 18 NpcType definition."""
    pos = 0
    n = len(buf)
    name = ""
    size = 1
    combat_level = 0
    actions = ["", "", "", "", ""]
    models: List[int] = []
    recol: List[Tuple[int, int]] = []
    retex: List[Tuple[int, int]] = []
    width_scale = 128
    height_scale = 128
    bas_id = -1
    while pos < n:
        op = buf[pos]
        pos += 1
        if op == 0:
            break
        elif op == 1:
            cnt = buf[pos]
            pos += 1
            for _ in range(cnt):
                models.append(struct.unpack_from(">H", buf, pos)[0])
                pos += 2
        elif op == 2:
            end = buf.index(0, pos)
            name = buf[pos:end].decode("latin1")
            pos = end + 1
        elif op == 12:
            size = buf[pos]
            pos += 1
        elif 30 <= op < 35:
            end = buf.index(0, pos)
            actions[op - 30] = buf[pos:end].decode("latin1")
            pos = end + 1
        elif 150 <= op < 155:
            end = buf.index(0, pos)
            actions[op - 150] = buf[pos:end].decode("latin1")
            pos = end + 1
        elif op == 40:
            cnt = buf[pos]
            pos += 1
            for _ in range(cnt):
                recol.append(struct.unpack_from(">HH", buf, pos))
                pos += 4
        elif op == 41:
            cnt = buf[pos]
            pos += 1
            for _ in range(cnt):
                retex.append(struct.unpack_from(">HH", buf, pos))
                pos += 4
        elif op == 42:
            cnt = buf[pos]
            pos += 1 + cnt
        elif op == 60:
            cnt = buf[pos]
            pos += 1 + cnt * 2
        elif op in (93, 99, 107, 109, 111, 141, 143):
            pass
        elif op == 95:
            combat_level = struct.unpack_from(">H", buf, pos)[0]
            pos += 2
        elif op == 97:
            width_scale = struct.unpack_from(">H", buf, pos)[0]
            pos += 2
        elif op == 98:
            height_scale = struct.unpack_from(">H", buf, pos)[0]
            pos += 2
        elif op == 127:
            bas_id = struct.unpack_from(">H", buf, pos)[0]
            pos += 2
        elif op in (102, 103, 114, 115, 122, 123, 137, 138, 139, 142):
            pos += 2
        elif op in (100, 101, 119, 125, 128, 140):
            pos += 1
        elif op == 113:
            pos += 4
        elif op in (106, 118):
            pos += 4
            if op == 118:
                pos += 2
            cnt = buf[pos]
            pos += 1 + (cnt + 1) * 2
        elif op == 121:
            cnt = buf[pos]
            pos += 1 + cnt * 4
        elif op == 134:
            pos += 9
        elif op in (135, 136):
            pos += 3
        elif op == 160:
            cnt = buf[pos]
            pos += 1 + cnt * 2
        elif op == 249:
            cnt = buf[pos]
            pos += 1
            for _ in range(cnt):
                is_str = buf[pos]
                pos += 4
                if is_str == 1:
                    pos = buf.index(0, pos) + 1
                else:
                    pos += 4
        else:
            raise ValueError(f"unknown Build 578 NpcType op {op} in npc {npc_id}")
    return {
        "id": npc_id,
        "name": name,
        "combat_level": combat_level,
        "size": size,
        "actions": actions,
        "models": models,
        "recol": recol,
        "retex": retex,
        "width_scale": width_scale,
        "height_scale": height_scale,
        "bas_id": bas_id,
    }


INVENTORY_INDICES: Tuple[Tuple[int, str], ...] = (
    (0, "AnimFrames"),
    (1, "AnimBases"),
    (2, "Config"),
    (4, "SoundEffects"),
    (5, "Maps/Landscapes"),
    (6, "Music"),
    (7, "Models"),
    (8, "Sprites"),
    (11, "Music2"),
    (13, "FontMetrics"),
    (14, "Synths/MidiSFX"),
    (16, "LocTypes"),
    (18, "NpcTypes"),
    (19, "ObjTypes"),
    (20, "SeqTypes"),
    (21, "SpotAnims"),
    (22, "Structs"),
    (23, "WorldMap"),
    (26, "Materials"),
)


def run_inventory(cache_dir: str, xteas_path: str, json_out: Optional[str] = None) -> Dict[str, Any]:
    """Audit Build 578 cache indices + xteas.json and print clean coverage summary."""
    t0 = time.monotonic()
    xteas = _load_xteas(xteas_path)

    idx_summary: Dict[str, Any] = {}
    for idx, label in INVENTORY_INDICES:
        ref_path = os.path.join(cache_dir, "255", f"{idx}.dat")
        if not os.path.exists(ref_path):
            idx_summary[str(idx)] = {"label": label, "present": False, "archives": 0, "files": 0, "disk_bytes": 0}
            continue
        ref = js5_decompress(open(ref_path, "rb").read())
        aids, _, fids = parse_ref_table(ref)
        total_files = sum(len(fl) for fl in fids.values())
        idx_dir = os.path.join(cache_dir, str(idx))
        disk_bytes = 0
        disk_files = 0
        if os.path.isdir(idx_dir):
            for entry in os.scandir(idx_dir):
                if entry.name.endswith(".dat") and entry.is_file():
                    disk_files += 1
                    disk_bytes += entry.stat().st_size
        idx_summary[str(idx)] = {
            "label": label,
            "present": True,
            "archives": len(aids),
            "files": total_files,
            "disk_files": disk_files,
            "disk_bytes": disk_bytes,
        }

    # Regions & XTEA decrypt audit (idx 5)
    ref5 = js5_decompress(open(os.path.join(cache_dir, "255", "5.dat"), "rb").read())
    _, names5, _ = parse_ref_table(ref5)
    all_regions = discover_all_regions(names5)
    l_present = 0
    xtea_matched = 0
    xtea_decrypt_ok = 0
    unencrypted_ok = 0
    for rid in all_regions:
        rx, ry = rid >> 8, rid & 255
        l_aid = names5.get(rs578_djb2(f"l{rx}_{ry}"))
        if l_aid is None:
            continue
        l_present += 1
        l_path = os.path.join(cache_dir, "5", f"{l_aid}.dat")
        if not os.path.exists(l_path):
            continue
        l_raw = open(l_path, "rb").read()
        key4 = xteas.get(rid)
        if key4 is not None:
            xtea_matched += 1
            try:
                js5_decompress(xtea_decrypt_js5(l_raw, key4))
                xtea_decrypt_ok += 1
            except Exception:
                pass
        else:
            try:
                js5_decompress(l_raw)
                unencrypted_ok += 1
            except Exception:
                pass

    # LocTypes audit (idx 16)
    ref16 = js5_decompress(open(os.path.join(cache_dir, "255", "16.dat"), "rb").read())
    aids16, _, fids16 = parse_ref_table(ref16)
    loc_total = 0
    loc_animated = 0
    loc_named = 0
    for aid in aids16:
        p = os.path.join(cache_dir, "16", f"{aid}.dat")
        if not os.path.exists(p):
            continue
        dec = js5_decompress(open(p, "rb").read())
        for fid, buf in unpack_js5_archive(dec, fids16[aid]).items():
            d = parse_loc_def((aid << 8) | fid, buf)
            loc_total += 1
            if d.anim_id >= 0:
                loc_animated += 1
            if d.name:
                loc_named += 1

    # NpcTypes audit (idx 18)
    ref18 = js5_decompress(open(os.path.join(cache_dir, "255", "18.dat"), "rb").read())
    aids18, _, fids18 = parse_ref_table(ref18)
    npc_total = 0
    npc_named = 0
    npc_combat = 0
    for aid in aids18:
        p = os.path.join(cache_dir, "18", f"{aid}.dat")
        if not os.path.exists(p):
            continue
        dec = js5_decompress(open(p, "rb").read())
        for fid, buf in unpack_js5_archive(dec, fids18[aid]).items():
            nd = parse_npc_def((aid << 7) | fid, buf)
            npc_total += 1
            if nd["name"]:
                npc_named += 1
            if nd["combat_level"] > 0:
                npc_combat += 1

    # ObjTypes / Items audit (idx 19)
    ref19 = js5_decompress(open(os.path.join(cache_dir, "255", "19.dat"), "rb").read())
    aids19, _, fids19 = parse_ref_table(ref19)
    objs: Dict[int, Dict[str, Any]] = {}
    for aid in aids19:
        p = os.path.join(cache_dir, "19", f"{aid}.dat")
        if not os.path.exists(p):
            continue
        dec = js5_decompress(open(p, "rb").read())
        for fid, buf in unpack_js5_archive(dec, fids19[aid]).items():
            oid = (aid << 8) | fid
            objs[oid] = parse_obj_def(oid, buf)
    resolve_obj_templates(objs)
    obj_total = len(objs)
    obj_named = sum(1 for od in objs.values() if od["name"])
    obj_tradeable = sum(1 for od in objs.values() if od["tradeable"])

    mat_hsl, _, _ = load_materials(cache_dir)
    audio_archives = sum(idx_summary[str(i)]["archives"] for i in (4, 6, 11, 14) if str(i) in idx_summary)
    audio_files = sum(idx_summary[str(i)]["files"] for i in (4, 6, 11, 14) if str(i) in idx_summary)

    report: Dict[str, Any] = {
        "build": 578,
        "cache_dir": cache_dir,
        "xteas_path": xteas_path,
        "indices": idx_summary,
        "regions": {
            "maps": len(all_regions),
            "landscapes": l_present,
            "xteas_loaded": len(xteas),
            "xtea_matched": xtea_matched,
            "xtea_decrypt_ok": xtea_decrypt_ok,
            "unencrypted_ok": unencrypted_ok,
            "total_readable_landscapes": xtea_decrypt_ok + unencrypted_ok,
        },
        "defs": {
            "loc_types": loc_total,
            "loc_animated": loc_animated,
            "loc_named": loc_named,
            "npc_types": npc_total,
            "npc_named": npc_named,
            "npc_combat": npc_combat,
            "obj_types": obj_total,
            "obj_named": obj_named,
            "obj_tradeable": obj_tradeable,
            "seq_types": idx_summary["20"]["files"],
            "models": idx_summary["7"]["archives"],
            "sprites": idx_summary["8"]["archives"],
            "audio_archives": audio_archives,
            "audio_files": audio_files,
            "materials": len(mat_hsl),
        },
        "elapsed_s": round(time.monotonic() - t0, 3),
    }

    print(f"=== RS2 Build 578 Cache Inventory ({cache_dir}) ===")
    print(f"{'Idx':>4s}  {'Name':<16s}  {'Archives':>9s}  {'Files':>9s}  {'Disk MiB':>9s}")
    print("-" * 55)
    for idx, label in INVENTORY_INDICES:
        info = idx_summary[str(idx)]
        mib = info["disk_bytes"] / (1024 * 1024)
        print(f"{idx:4d}  {label:<16s}  {info['archives']:9,d}  {info['files']:9,d}  {mib:9.2f}")
    print("-" * 55)
    print(
        f"Regions   : {len(all_regions):,} maps | {l_present:,} landscapes | "
        f"XTEAs={len(xteas):,} | decrypt_ok={xtea_decrypt_ok:,}/{xtea_matched:,} (+{unencrypted_ok:,} unencrypted)"
    )
    print(f"LocTypes  : {loc_total:,} total | {loc_named:,} named | {loc_animated:,} animated (op 24)")
    print(f"NpcTypes  : {npc_total:,} total | {npc_named:,} named | {npc_combat:,} combat")
    print(f"ObjTypes  : {obj_total:,} total | {obj_named:,} named | {obj_tradeable:,} tradeable")
    print(
        f"Assets    : SeqTypes={idx_summary['20']['files']:,} | Models={idx_summary['7']['archives']:,} | "
        f"Sprites={idx_summary['8']['archives']:,} | Audio={audio_archives:,} arch ({audio_files:,} files) | "
        f"Materials={len(mat_hsl):,}"
    )
    print(f"[ok] inventory completed in {report['elapsed_s']:.2f}s")

    if json_out:
        parent = os.path.dirname(os.path.abspath(json_out))
        if parent:
            os.makedirs(parent, exist_ok=True)
        with open(json_out, "w", encoding="utf-8") as f:
            json.dump(report, f, indent=2, sort_keys=True)
            f.write("\n")
        print(f"[ok] wrote inventory JSON -> {json_out}")

    return report


def _classify_interactive_loc(name: str, actions: Sequence[str]) -> str:
    nl = name.lower()
    acts_l = [a.lower() for a in actions if a]
    if any(k in nl for k in ("door", "gate", "stile", "portcullis", "trapdoor")) or any(
        a in ("open", "close", "pick-lock") for a in acts_l
    ):
        return "doors"
    if any(k in nl for k in ("stair", "ladder", "steps", "ramp")) or any(
        a.startswith("climb") for a in acts_l
    ):
        return "stairs"
    if any(k in nl for k in ("bank", "deposit box")) or any(
        a in ("bank", "collect", "deposit") for a in acts_l
    ):
        return "banks"
    if any(k in nl for k in ("altar", "obelisk")) or any(
        a in ("pray", "pray-at", "recharge", "craft-rune") for a in acts_l
    ):
        return "altars"
    if any(a == "chop down" for a in acts_l) or any(
        k in nl for k in ("tree", "oak", "willow", "maple", "yew", "teak", "mahogany")
    ):
        return "trees"
    if any(a == "mine" for a in acts_l) or any(k in nl for k in ("rocks", "ore", "vein")):
        return "rocks"
    if any(a in ("cook", "smelt", "smith", "spin") for a in acts_l) or any(
        k in nl for k in ("range", "stove", "furnace", "anvil", "fireplace", "spinning wheel", "loom", "potter")
    ):
        return "ranges"
    return "other"


def export_defs(
    cache_dir: str,
    xteas_path: str,
    out_dir: str,
    region_ids: Sequence[int],
) -> None:
    """Export deterministic Build 578 items_578.toml, npcs_578.toml, and grouped region loc Lua tables."""
    t0 = time.monotonic()
    os.makedirs(out_dir, exist_ok=True)

    # 1. items_578.toml (idx 19)
    ref19 = js5_decompress(open(os.path.join(cache_dir, "255", "19.dat"), "rb").read())
    aids19, _, fids19 = parse_ref_table(ref19)
    objs: Dict[int, Dict[str, Any]] = {}
    for aid in sorted(aids19):
        p = os.path.join(cache_dir, "19", f"{aid}.dat")
        if not os.path.exists(p):
            continue
        dec = js5_decompress(open(p, "rb").read())
        files = unpack_js5_archive(dec, fids19[aid])
        for fid in sorted(files.keys()):
            oid = (aid << 8) | fid
            objs[oid] = parse_obj_def(oid, files[fid])
    resolve_obj_templates(objs)
    items: List[Dict[str, Any]] = [objs[k] for k in sorted(objs.keys())]

    items_path = os.path.join(out_dir, "items_578.toml")
    with open(items_path, "w", encoding="utf-8") as f:
        f.write("# Auto-generated by tools/convert_cache.py from RS2 Build 578 idx 19 (ObjType)\n\n")
        f.write("[meta]\n")
        f.write("build = 578\n")
        f.write(f"count = {len(items)}\n\n")
        for it in items:
            f.write("[[item]]\n")
            f.write(f"id = {it['id']}\n")
            f.write(f'name = "{_toml_escape(it["name"])}"\n')
            f.write(f"value = {it['value']}\n")
            f.write(f"low_alch = {it['low_alch']}\n")
            f.write(f"high_alch = {it['high_alch']}\n")
            f.write(f"stackable = {'true' if it['stackable'] else 'false'}\n")
            f.write(f"members = {'true' if it['members'] else 'false'}\n")
            f.write(f"tradeable = {'true' if it['tradeable'] else 'false'}\n")
            f.write(f"inv_model = {it['inv_model']}\n")
            f.write(f"actions = {_toml_str_array(it['actions'])}\n\n")

    # 2. npcs_578.toml (idx 18)
    ref18 = js5_decompress(open(os.path.join(cache_dir, "255", "18.dat"), "rb").read())
    aids18, _, fids18 = parse_ref_table(ref18)
    npcs: List[Dict[str, Any]] = []
    for aid in sorted(aids18):
        p = os.path.join(cache_dir, "18", f"{aid}.dat")
        if not os.path.exists(p):
            continue
        dec = js5_decompress(open(p, "rb").read())
        files = unpack_js5_archive(dec, fids18[aid])
        for fid in sorted(files.keys()):
            npcs.append(parse_npc_def((aid << 7) | fid, files[fid]))
    npcs.sort(key=lambda x: x["id"])

    npcs_path = os.path.join(out_dir, "npcs_578.toml")
    with open(npcs_path, "w", encoding="utf-8") as f:
        f.write("# Auto-generated by tools/convert_cache.py from RS2 Build 578 idx 18 (NpcType)\n\n")
        f.write("[meta]\n")
        f.write("build = 578\n")
        f.write(f"count = {len(npcs)}\n\n")
        for nd in npcs:
            f.write("[[npc]]\n")
            f.write(f"id = {nd['id']}\n")
            f.write(f'name = "{_toml_escape(nd["name"])}"\n')
            f.write(f"combat_level = {nd['combat_level']}\n")
            f.write(f"size = {nd['size']}\n")
            f.write(f"actions = {_toml_str_array(nd['actions'])}\n\n")

    # 3. regions/r_<rx>_<ry>_locs.lua (grouped Kahlua Lua 5.5 interactive loc tables)
    regions_dir = os.path.join(out_dir, "regions")
    os.makedirs(regions_dir, exist_ok=True)
    xteas = _load_xteas(xteas_path)
    ref5 = js5_decompress(open(os.path.join(cache_dir, "255", "5.dat"), "rb").read())
    _, names5, _ = parse_ref_table(ref5)
    loc_cache = LocCache(cache_dir)

    categories = ("doors", "stairs", "banks", "altars", "trees", "rocks", "ranges", "other")
    lua_written = 0
    for rid in sorted(set(region_ids)):
        rx, ry = rid >> 8, rid & 255
        l_aid = names5.get(rs578_djb2(f"l{rx}_{ry}"))
        if l_aid is None:
            continue
        l_path = os.path.join(cache_dir, "5", f"{l_aid}.dat")
        if not os.path.exists(l_path):
            continue
        l_file = open(l_path, "rb").read()
        key4 = xteas.get(rid)
        if key4 is not None:
            l_file = xtea_decrypt_js5(l_file, key4)
        try:
            locs = decode_landscape_locs(js5_decompress(l_file))
        except Exception:
            continue

        grouped: Dict[str, Dict[int, Dict[str, Any]]] = {c: {} for c in categories}
        for obj_id, lx, ly, plane, _ltype, _rot in locs:
            d = loc_cache.resolve_effective(obj_id)
            if d is None:
                continue
            act0 = next((a for a in d.actions if a), "")
            if not d.name and not act0 and d.anim_id < 0:
                continue
            cat = _classify_interactive_loc(d.name, d.actions)
            bucket = grouped[cat]
            entry = bucket.get(obj_id)
            if entry is None:
                bucket[obj_id] = {
                    "obj_id": obj_id,
                    "name": d.name,
                    "actions": [a for a in d.actions if a],
                    "anim_id": d.anim_id,
                    "count": 1,
                    "sample": (lx, ly, plane),
                }
            else:
                entry["count"] += 1

        lua_path = os.path.join(regions_dir, f"r_{rx}_{ry}_locs.lua")
        lines = [
            f"-- Auto-generated by tools/convert_cache.py — Region {rid} ({rx}_{ry}) interactive locs",
            "local RegionLocs = {",
            f"  region_id = {rid},",
            f"  rx = {rx},",
            f"  ry = {ry},",
        ]
        for cat in categories:
            bucket = grouped[cat]
            lines.append(f"  {cat} = {{ -- {len(bucket)} loc types")
            for obj_id in sorted(bucket.keys()):
                e = bucket[obj_id]
                sx, sy, sp = e["sample"]
                acts_lua = "{" + ", ".join(f'"{_lua_escape(a)}"' for a in e["actions"]) + "}"
                lines.append(
                    f'    [{obj_id}] = {{ obj_id = {obj_id}, name = "{_lua_escape(e["name"])}", '
                    f'actions = {acts_lua}, anim_id = {e["anim_id"]}, count = {e["count"]}, '
                    f'sample = {{ x = {sx}, y = {sy}, plane = {sp} }} }},'
                )
            lines.append("  },")
        lines.append("}")
        lines.append("")
        lines.append("return RegionLocs")
        lines.append("")
        with open(lua_path, "w", encoding="utf-8") as f:
            f.write("\n".join(lines))
        lua_written += 1

    elapsed = time.monotonic() - t0
    print(
        f"[ok] exported defs in {elapsed:.2f}s -> {items_path} ({len(items):,} items), "
        f"{npcs_path} ({len(npcs):,} npcs), {lua_written} region Lua tables in {regions_dir}"
    )


# ============================================================================
# 6. Main Conversion Pipeline (Single-Pack & Sharded World-All)
# ============================================================================

def pack_loc_defs_chunk(used_loc_defs: Dict[int, Tuple[LocDef, int]]) -> bytes:
    """Pack RPAK_TYPE_LOC_DEFS: <u32 count> + count * 64-byte sorted records."""
    sorted_ids = sorted(used_loc_defs.keys())
    parts = [struct.pack("<I", len(sorted_ids))]
    for obj_id in sorted_ids:
        d, vmodel_id = used_loc_defs[obj_id]
        name_b = d.name.encode("utf-8", errors="replace")[:31]
        name_b = name_b + b"\x00" * (32 - len(name_b))
        act0 = next((a for a in d.actions if a), "")
        act0_b = act0.encode("utf-8", errors="replace")[:19]
        act0_b = act0_b + b"\x00" * (20 - len(act0_b))
        fl = (1 if d.blocks_proj else 0) | (2 if d.recol else 0) | (4 if act0 else 0) | (8 if d.mirror else 0)
        parts.append(struct.pack(
            "<IIBBBB32s20s",
            obj_id,
            vmodel_id,
            d.size_x & 0xFF,
            d.size_y & 0xFF,
            d.clip_type & 0xFF,
            fl,
            name_b,
            act0_b,
        ))
    return b"".join(parts)


def pack_loc_anims_chunk(loc_anims: Dict[int, Tuple[int, int]]) -> bytes:
    """Pack RPAK_TYPE_LOC_ANIMS (31): <I count> + sorted records of <IHH (obj_id, anim_id, base_id)."""
    sorted_ids = sorted(loc_anims.keys())
    parts = [struct.pack("<I", len(sorted_ids))]
    for obj_id in sorted_ids:
        anim_id, base_id = loc_anims[obj_id]
        parts.append(struct.pack("<IHH", obj_id, anim_id & 0xFFFF, base_id & 0xFFFF))
    return b"".join(parts)


def _filter_premium_gates(
    region_id: int,
    locs: Sequence[Tuple[int, int, int, int, int, int]],
    tile_flags: List[List[int]],
) -> List[Tuple[int, int, int, int, int, int]]:
    """Remove Build 578 premium/members/toll access gates and clear baked CLIP_GROUND beneath them."""
    rx, ry = region_id >> 8, region_id & 255
    bx, by = rx * 64, ry * 64
    for gwx, gwy, gpl in PREMIUM_GATE_CLEAR_GROUND:
        if bx <= gwx < bx + 64 and by <= gwy < by + 64 and 0 <= gpl < 4:
            lx, ly = gwx - bx, gwy - by
            tile_flags[gpl][(ly << 6) | lx] &= ~1
    if not locs:
        return []
    out: List[Tuple[int, int, int, int, int, int]] = []
    for rec in locs:
        oid, lx, ly, pl, ltype, rot = rec
        if oid in PREMIUM_GATE_OBJ_IDS:
            continue
        if PREMIUM_GATE_COORDS and (oid, bx + lx, by + ly, pl) in PREMIUM_GATE_COORDS:
            continue
        out.append(rec)
    return out


# Verified Build 578 special non-+6400 & wide-offset underground/dungeon/city portals:
# (a_oid, a_wx, a_wy, a_eff_p, b_oid, b_wx, b_wy, b_eff_p, a_dir, b_dir)
# If b_oid > 0, emits BOTH directions (A -> B and B -> A); if b_oid == 0, emits A -> B only.
CURATED_WORLD_PORTALS: Tuple[Tuple[int, int, int, int, int, int, int, int, int, int], ...] = (
    # Lumbridge Castle Cellar <-> Dorgeshuun Mines <-> Dorgesh-Kaan & Swamp Caves
    (36687, 3209, 3216, 0, 29355, 3209, 9616, 0, LINK_DIR_DOWN, LINK_DIR_UP),
    (6898,  3219, 9618, 0, 6899,  3221, 9618, 0, LINK_DIR_PORTAL, LINK_DIR_PORTAL),
    (32952, 3316, 9601, 0, 22945, 2747, 5375, 0, LINK_DIR_PORTAL, LINK_DIR_PORTAL),
    (32953, 3318, 9601, 0, 0,     2747, 5374, 0, LINK_DIR_PORTAL, 0),
    (5947,  3169, 3172, 0, 5946,  3169, 9572, 0, LINK_DIR_DOWN, LINK_DIR_UP),
    (32944, 3225, 9540, 0, 22914, 2742, 5260, 0, LINK_DIR_PORTAL, LINK_DIR_PORTAL),
    # H.A.M. Hideout (d=16, exceeds auto r<=6)
    (5492,  3165, 3252, 0, 5493,  3149, 9653, 0, LINK_DIR_DOWN, LINK_DIR_UP),
    # Zanaris Fairy Rings (surface -> Zanaris hub & Zanaris hub -> Lumbridge Swamp)
    (14064, 2996, 3114, 0, 0,     2412, 4434, 0, LINK_DIR_PORTAL, 0),
    (14082, 3108, 3149, 0, 0,     2412, 4434, 0, LINK_DIR_PORTAL, 0),
    (14097, 3129, 3496, 0, 12128, 2412, 4434, 0, LINK_DIR_PORTAL, LINK_DIR_PORTAL),
    (12094, 2452, 4473, 0, 0,     3201, 3169, 0, LINK_DIR_PORTAL, 0),
    # Varrock Sewers, Edgeville Dungeon, Stronghold of Security & Stronghold of Player Safety
    (881,   3237, 3458, 0, 24366, 3237, 9858, 0, LINK_DIR_DOWN, LINK_DIR_UP),
    (26933, 3097, 3468, 0, 29355, 3097, 9867, 0, LINK_DIR_DOWN, LINK_DIR_UP),
    (12389, 3116, 3452, 0, 29355, 3116, 9852, 0, LINK_DIR_DOWN, LINK_DIR_UP),
    (29358, 3088, 3571, 0, 29355, 3088, 9971, 0, LINK_DIR_DOWN, LINK_DIR_UP),
    (16154, 3081, 3420, 0, 16148, 1859, 5244, 0, LINK_DIR_DOWN, LINK_DIR_UP),
    (29603, 3075, 3456, 0, 29623, 3139, 4230, 2, LINK_DIR_DOWN, LINK_DIR_UP),
    (29728, 3076, 3463, 0, 29729, 3159, 4280, 3, LINK_DIR_DOWN, LINK_DIR_UP),
    # Dwarven Mine, Living Rock Caverns, Falador Giant Mole Lair & Taverley Dungeon
    (30942, 3019, 3450, 0, 30941, 3019, 9850, 0, LINK_DIR_DOWN, LINK_DIR_UP),
    (30944, 3059, 3376, 0, 30943, 3059, 9776, 0, LINK_DIR_DOWN, LINK_DIR_UP),
    (45077, 3012, 9831, 0, 45078, 3651, 5122, 0, LINK_DIR_DOWN, LINK_DIR_UP),
    (12202, 2996, 3377, 0, 12230, 1752, 5136, 1, LINK_DIR_DOWN, LINK_DIR_UP),
    (20987, 2884, 3397, 0, 32015, 2884, 9797, 0, LINK_DIR_DOWN, LINK_DIR_UP),
    # Karamja Volcano <-> TzHaar City & Brimhaven Dungeon
    (492,   2856, 3168, 0, 1764,  2856, 9569, 0, LINK_DIR_DOWN, LINK_DIR_UP),
    (31284, 2867, 9570, 0, 9359,  2479, 5176, 0, LINK_DIR_PORTAL, LINK_DIR_PORTAL),
    (5083,  2743, 3153, 0, 5084,  2714, 9564, 0, LINK_DIR_DOWN, LINK_DIR_UP),
    # God Wars Dungeon, Corporeal Beast & Chaos Tunnels (5 Wilderness Rifts)
    (26342, 2917, 3745, 0, 26293, 2881, 5311, 2, LINK_DIR_DOWN, LINK_DIR_UP),
    (38815, 3209, 3780, 0, 37928, 2883, 4370, 2, LINK_DIR_PORTAL, LINK_DIR_PORTAL),
    (28891, 3059, 3550, 0, 28782, 3183, 5470, 0, LINK_DIR_DOWN, LINK_DIR_UP),
    (28893, 3119, 3571, 0, 28782, 3248, 5490, 0, LINK_DIR_DOWN, LINK_DIR_UP),
    (28893, 3107, 3639, 0, 28782, 3234, 5559, 0, LINK_DIR_DOWN, LINK_DIR_UP),
    (28892, 3165, 3561, 0, 28782, 3292, 5479, 0, LINK_DIR_DOWN, LINK_DIR_UP),
    (28892, 3165, 3618, 0, 28782, 3291, 5538, 0, LINK_DIR_DOWN, LINK_DIR_UP),
    # Paterdomus Basement <-> Morytania (Holy Barrier 3443 portal!)
    (30571, 3405, 3507, 0, 30575, 3405, 9907, 0, LINK_DIR_DOWN, LINK_DIR_UP),
    (30573, 3422, 3484, 0, 3443,  3440, 9886, 0, LINK_DIR_DOWN, LINK_DIR_UP),
    # Barrows Crypt Stairs -> Surface Mounds
    (6707,  3578, 9703, 3, 0,     3557, 3298, 0, LINK_DIR_UP, 0),
    (6704,  3557, 9718, 3, 0,     3575, 3298, 0, LINK_DIR_UP, 0),
    (6703,  3557, 9718, 3, 0,     3575, 3298, 0, LINK_DIR_UP, 0),
    (6702,  3558, 9703, 3, 0,     3565, 3289, 0, LINK_DIR_UP, 0),
    (6705,  3534, 9705, 3, 0,     3577, 3283, 0, LINK_DIR_UP, 0),
    (6704,  3534, 9705, 3, 0,     3577, 3283, 0, LINK_DIR_UP, 0),
    (6706,  3546, 9685, 3, 0,     3565, 3276, 0, LINK_DIR_UP, 0),
    (6706,  3565, 9683, 3, 0,     3553, 3283, 0, LINK_DIR_UP, 0),
    # Kalphite Lair & Smoke Dungeon
    (3827,  3227, 3108, 0, 3829,  3483, 9510, 2, LINK_DIR_DOWN, LINK_DIR_UP),
    (23596, 3515, 9520, 2, 3832,  3508, 9494, 0, LINK_DIR_DOWN, LINK_DIR_UP),
    (36002, 3310, 2962, 0, 31367, 3318, 9356, 0, LINK_DIR_DOWN, LINK_DIR_UP),
    (6481,  3233, 2888, 0, 6439,  3205, 9379, 0, LINK_DIR_DOWN, LINK_DIR_UP),
    # Kandarin / Fremennik: Waterfall, Ancient Cavern, Fremennik Slayer, Keldagrim, Waterbirth, Underground Pass
    (37247, 2511, 3464, 0, 32711, 2574, 9860, 0, LINK_DIR_PORTAL, LINK_DIR_PORTAL),
    (25274, 2510, 3506, 1, 0,     1763, 5365, 1, LINK_DIR_DOWN, 0),
    (25216, 1761, 5362, 0, 0,     2531, 3446, 0, LINK_DIR_UP, 0),
    (4499,  2797, 3614, 0, 4500,  2809, 10001, 0, LINK_DIR_PORTAL, LINK_DIR_PORTAL),
    (5008,  2731, 3712, 0, 5014,  2771, 10161, 0, LINK_DIR_PORTAL, LINK_DIR_PORTAL),
    (5973,  2781, 10161, 0, 5998, 2838, 10123, 0, LINK_DIR_PORTAL, LINK_DIR_PORTAL),
    (8929,  2519, 3738, 0, 8966,  2440, 10146, 0, LINK_DIR_DOWN, LINK_DIR_UP),
    (4006,  2313, 3215, 0, 4007,  2312, 9623, 0, LINK_DIR_PORTAL, LINK_DIR_PORTAL),
    (41425, 2723, 3375, 0, 29355, 2723, 9774, 0, LINK_DIR_DOWN, LINK_DIR_UP),
)

_TRANS_NAME_KWS = (
    "ladder", "stair", "trapdoor", "manhole", "cave", "dungeon", "tunnel",
    "steps", "hole", "entrance", "exit", "cellar", "basement", "sewer",
    "crevice", "rope", "well", "rift", "whirlpool", "fairy ring", "holy barrier",
)
_UG_AUTO_EXCLUDE_KWS = ("portal", "teleport", "pipe", "railing", "dense forest", "bush", "tree")


def _classify_trans_loc(name: str, actions: Sequence[str]) -> Tuple[bool, bool, bool, bool, bool]:
    """Return (is_trans, can_up, can_down, is_vert_ladder_stair, allow_same_tile)."""
    nm = name.lower()
    acts = [a.lower() for a in actions if a]
    has_up = any(a.startswith(("climb-up", "walk-up", "go-up", "ascend")) or a == "climb" for a in acts)
    has_dn = any(a.startswith(("climb-down", "walk-down", "go-down", "descend")) or a == "climb" for a in acts)
    has_en = any(a.startswith(("enter", "exit", "leave", "crawl", "squeeze", "pass-through", "go-through")) for a in acts)
    has_op = any(a.startswith(("open", "climb")) for a in acts) and any(k in nm for k in ("trapdoor", "manhole", "hole"))
    is_vert = ("ladder" in nm or "stair" in nm or "steps" in nm or "rope" in nm) and (has_up or has_dn)
    is_trans = has_up or has_dn or has_en or has_op or any(k in nm for k in _TRANS_NAME_KWS)
    if not acts and not any(k in nm for k in ("trapdoor", "manhole", "ladder", "stair", "cave", "dungeon", "tunnel")):
        is_trans = False
    same_tile = any(k in nm for k in ("trapdoor", "manhole", "hole", "stair", "ladder", "rope", "steps"))
    return is_trans, has_up, has_dn or has_en or has_op, is_vert, same_tile


def pack_region_links_chunk(links: Sequence[Tuple[int, int, int, int, int, int, int, int, int]]) -> bytes:
    """Pack RPAK_TYPE_REGION_LINKS (35): <I count + N * 16B VpakRegionLink records."""
    parts = [struct.pack("<I", len(links))]
    for src_lx, src_ly, src_p, dir_k, src_oid, dst_wx, dst_wy, dst_p, flags in links:
        parts.append(struct.pack(
            "<BBBBIHHBBH",
            src_lx & 63, src_ly & 63, src_p & 3, dir_k & 0xFF,
            src_oid & 0xFFFFFFFF,
            dst_wx & 0x3FFF, dst_wy & 0x3FFF, dst_p & 3, flags & 0xFF, 0,
        ))
    return b"".join(parts)


def _worker_scan_region_links(
    args: Tuple[str, int, int, Optional[int], Optional[List[int]]],
) -> Tuple[int, List[bytes], List[Tuple[int, int, int, int, int, int, int, int, str, Tuple[str, ...]]]]:
    """Lightweight parallel scan for global link solving: returns (rid, coll_planes_bytes[4], trans_locs)."""
    cache_dir, region_id, m_aid, l_aid, key4 = args
    rx, ry = region_id >> 8, region_id & 255
    bx, by = rx * 64, ry * 64
    m_raw = js5_decompress(open(os.path.join(cache_dir, "5", f"{m_aid}.dat"), "rb").read())
    _h, _u, _o, _s, _r, tile_flags = decode_map_4planes(m_raw)
    locs: List[Tuple[int, int, int, int, int, int]] = []
    if l_aid is not None:
        l_path = os.path.join(cache_dir, "5", f"{l_aid}.dat")
        if os.path.exists(l_path):
            l_file = open(l_path, "rb").read()
            if key4 is not None:
                l_file = xtea_decrypt_js5(l_file, key4)
            try:
                locs = decode_landscape_locs(js5_decompress(l_file))
            except Exception:
                locs = []
    locs = _filter_premium_gates(region_id, locs, tile_flags)
    loc_cache = LocCache(cache_dir)
    coll = bake_region_collision(tile_flags, locs, loc_cache)
    # Compact 1-bit-per-tile walkability + cardinal wall bits (4x4096 uint32 -> packed bytes)
    p = struct.Struct("<4096I").pack
    coll_packed = [p(*coll[pl]) for pl in range(4)]

    trans: List[Tuple[int, int, int, int, int, int, int, int, str, Tuple[str, ...]]] = []
    for oid, lx, ly, pl, ltype, rot in locs:
        d = loc_cache.resolve_effective(oid)
        if d is None:
            continue
        nm = d.name or ""
        acts = tuple(a for a in d.actions if a)
        is_t, _u, _dn, _v, _st = _classify_trans_loc(nm, acts)
        if not is_t:
            continue
        eff_p = pl - 1 if (tile_flags[1][(ly << 6) | lx] & 2) != 0 else pl
        if eff_p < 0 or eff_p > 3:
            continue
        sx, sy = (d.size_y, d.size_x) if (rot & 1) else (d.size_x, d.size_y)
        trans.append((bx + lx, by + ly, eff_p, oid, ltype, rot, max(1, sx), max(1, sy), nm, acts))
    return region_id, coll_packed, trans


def solve_global_region_links(
    cache_dir: str,
    names5: Dict[int, int],
    xteas: Dict[int, List[int]],
    region_ids: Sequence[int],
    jobs: int = 1,
    quiet: bool = False,
) -> Dict[int, List[Tuple[int, int, int, int, int, int, int, int, int]]]:
    """
    Global 3-tier transition solver across all target regions:
      Tier A: CURATED_WORLD_PORTALS (non-+6400 & wide-offset underground/dungeon/city links)
      Tier B: Automatic Chebyshev <= 6 surface <-> underground (y +/- 6400) pairing
      Tier C: Automatic footprint Chebyshev <= 4 intra-region vertical (eff_p <-> eff_p +/- 1) pairing
    Every destination tile is verified walkable against baked 4-plane collision!
    """
    tasks = []
    for rid in sorted(set(region_ids)):
        rx, ry = rid >> 8, rid & 255
        m_aid = names5.get(rs578_djb2(f"m{rx}_{ry}"))
        if m_aid is None:
            continue
        l_aid = names5.get(rs578_djb2(f"l{rx}_{ry}"))
        tasks.append((cache_dir, rid, m_aid, l_aid, xteas.get(rid)))

    if jobs > 1 and len(tasks) > 1:
        with concurrent.futures.ProcessPoolExecutor(max_workers=min(jobs, len(tasks))) as pool:
            scanned = list(pool.map(_worker_scan_region_links, tasks))
    else:
        scanned = [_worker_scan_region_links(t) for t in tasks]

    coll_by_rid: Dict[int, List[Tuple[int, ...]]] = {}
    trans_by_rid: Dict[int, List[Tuple[int, int, int, int, int, int, int, int, str, Tuple[str, ...]]]] = {}
    all_trans: List[Tuple[int, int, int, int, int, int, int, int, str, Tuple[str, ...]]] = []
    unpack_plane = struct.Struct("<4096I").unpack
    for rid, cbytes, tlist in scanned:
        coll_by_rid[rid] = [unpack_plane(b) for b in cbytes]
        trans_by_rid[rid] = tlist
        all_trans.extend(tlist)

    def tile_flags_at(wx: int, wy: int, pl: int) -> Optional[int]:
        if pl < 0 or pl > 3 or wx < 0 or wy < 0:
            return None
        rid = ((wx >> 6) << 8) | (wy >> 6)
        c = coll_by_rid.get(rid)
        if c is None:
            return None
        return c[pl][((wx & 63) << 6) | (wy & 63)]

    def is_walkable_with_exit(wx: int, wy: int, pl: int) -> bool:
        fl = tile_flags_at(wx, wy, pl)
        if fl is None or (fl & CLIP_WALK_BLOCKED) != 0:
            return False
        # Require at least one open cardinal neighbor so player never lands trapped in a 1x1 box
        for dx, dy, wbit, rbit in (
            (0, 1, CLIP_WALL_NORTH, CLIP_WALL_SOUTH),
            (1, 0, CLIP_WALL_EAST, CLIP_WALL_WEST),
            (0, -1, CLIP_WALL_SOUTH, CLIP_WALL_NORTH),
            (-1, 0, CLIP_WALL_WEST, CLIP_WALL_EAST),
        ):
            if (fl & wbit) != 0:
                continue
            nf = tile_flags_at(wx + dx, wy + dy, pl)
            if nf is not None and (nf & (CLIP_WALK_BLOCKED | rbit)) == 0:
                return True
        return False

    def find_walkable_landing(wx: int, wy: int, pl: int, sx: int = 1, sy: int = 1, rot: int = 0) -> Optional[Tuple[int, int]]:
        # Pass 1: Wall-free cardinal ring around footprint [wx..wx+sx-1] x [wy..wy+sy-1]
        # Preferred facing direction by RS2 rot (0=W,1=N,2=E,3=S)
        # Each entry: (adj_cx, adj_cy, fp_fx, fp_fy, fp_wall_bit, adj_wall_bit)
        side_edges = [
            [(wx - 1, wy + dy, wx, wy + dy, CLIP_WALL_WEST, CLIP_WALL_EAST) for dy in range(sy)],
            [(wx + dx, wy + sy, wx + dx, wy + sy - 1, CLIP_WALL_NORTH, CLIP_WALL_SOUTH) for dx in range(sx)],
            [(wx + sx, wy + dy, wx + sx - 1, wy + dy, CLIP_WALL_EAST, CLIP_WALL_WEST) for dy in range(sy)],
            [(wx + dx, wy - 1, wx + dx, wy, CLIP_WALL_SOUTH, CLIP_WALL_NORTH) for dx in range(sx)],
        ]
        for k in range(4):
            for cx, cy, fx, fy, wbit, rbit in side_edges[(rot + k) & 3]:
                ffl = tile_flags_at(fx, fy, pl)
                cfl = tile_flags_at(cx, cy, pl)
                if ffl is not None and cfl is not None and (ffl & wbit) == 0 and (cfl & rbit) == 0:
                    if is_walkable_with_exit(cx, cy, pl):
                        return (cx, cy)

        # Pass 2: Own tile(s) (e.g. walkable trapdoor / portal), then cardinal/diagonal/ring-2 fallback
        cands: List[Tuple[int, int]] = []
        for dx in range(sx):
            for dy in range(sy):
                cands.append((wx + dx, wy + dy))
        for k in range(4):
            for cx, cy, _fx, _fy, _wb, _rb in side_edges[(rot + k) & 3]:
                cands.append((cx, cy))
        for rad in (1, 2):
            for dx in range(-rad, sx + rad):
                for dy in range(-rad, sy + rad):
                    cands.append((wx + dx, wy + dy))
        seen_c: Set[Tuple[int, int]] = set()
        for cx, cy in cands:
            if (cx, cy) in seen_c:
                continue
            seen_c.add((cx, cy))
            if is_walkable_with_exit(cx, cy, pl):
                return (cx, cy)
        # Relaxed fallback: tile itself not CLIP_WALK_BLOCKED
        for cx, cy in cands:
            fl = tile_flags_at(cx, cy, pl)
            if fl is not None and (fl & CLIP_WALK_BLOCKED) == 0:
                return (cx, cy)
        return None

    # Index locs by exact (oid, wx, wy, eff_p) for Tier A footprint lookup
    loc_meta: Dict[Tuple[int, int, int, int], Tuple[int, int, int]] = {}
    for wx, wy, pl, oid, _lt, rot, sx, sy, _nm, _acts in all_trans:
        loc_meta[(oid, wx, wy, pl)] = (sx, sy, rot)

    links_by_rid: Dict[int, List[Tuple[int, int, int, int, int, int, int, int, int]]] = {}
    seen_key: Set[Tuple[int, int, int, int, int, int]] = set()  # (rid, oid, lx, ly, eff_p, dir_k)
    linked_ug_exit: Set[Tuple[int, int, int, int]] = set()  # (oid, wx, wy, eff_p)

    def add_link(src_oid: int, src_wx: int, src_wy: int, src_p: int, dir_k: int, dst_wx: int, dst_wy: int, dst_p: int, same_tile: bool) -> bool:
        srid = ((src_wx >> 6) << 8) | (src_wy >> 6)
        drid = ((dst_wx >> 6) << 8) | (dst_wy >> 6)
        if srid not in coll_by_rid or drid not in coll_by_rid:
            return False
        lx, ly = src_wx & 63, src_wy & 63
        key = (srid, src_oid, lx, ly, src_p, dir_k)
        if key in seen_key:
            return False
        seen_key.add(key)
        lsx, lsy, _ = loc_meta.get((src_oid, src_wx, src_wy, src_p), (1, 1, 0))
        flags = (LINK_FLAG_SAME_TILE if same_tile else 0) | (((min(max(lsx, 1), 4) - 1) & 3) << 2) | (((min(max(lsy, 1), 4) - 1) & 3) << 4)
        links_by_rid.setdefault(srid, []).append((lx, ly, src_p, dir_k, src_oid, dst_wx, dst_wy, dst_p, flags))
        return True

    # ---- Tier A: Curated Special / Non-+6400 / Wide-Offset Portals ----
    tier_a_cnt = 0
    for a_oid, a_wx, a_wy, a_p, b_oid, b_wx, b_wy, b_p, a_dir, b_dir in CURATED_WORLD_PORTALS:
        if b_oid == 0 and is_walkable_with_exit(b_wx, b_wy, b_p):
            land_b: Optional[Tuple[int, int]] = (b_wx, b_wy)
        else:
            bsx, bsy, brot = loc_meta.get((b_oid, b_wx, b_wy, b_p), (1, 1, 0)) if b_oid else (1, 1, 0)
            land_b = find_walkable_landing(b_wx, b_wy, b_p, bsx, bsy, brot)
        if land_b is not None and add_link(a_oid, a_wx, a_wy, a_p, a_dir, land_b[0], land_b[1], b_p, True):
            tier_a_cnt += 1
            if a_wy >= 4200 and b_wy < 4200:
                linked_ug_exit.add((a_oid, a_wx, a_wy, a_p))
        if b_oid > 0 and b_dir > 0:
            asx, asy, arot = loc_meta.get((a_oid, a_wx, a_wy, a_p), (1, 1, 0))
            land_a = find_walkable_landing(a_wx, a_wy, a_p, asx, asy, arot)
            if land_a is not None and add_link(b_oid, b_wx, b_wy, b_p, b_dir, land_a[0], land_a[1], a_p, True):
                tier_a_cnt += 1
                if b_wy >= 4200 and a_wy < 4200:
                    linked_ug_exit.add((b_oid, b_wx, b_wy, b_p))

    # ---- Tier B: Auto Surface <-> Underground (y +/- 6400, Chebyshev <= 6, 0 false positives) ----
    ug_by_cell: Dict[Tuple[int, int], List[Tuple[int, int, int, int, int, int, int, int, str, Tuple[str, ...]]]] = {}
    surf_by_cell: Dict[Tuple[int, int], List[Tuple[int, int, int, int, int, int, int, int, str, Tuple[str, ...]]]] = {}
    for rec in all_trans:
        wx, wy, pl, oid, _lt, _rot, _sx, _sy, nm, acts = rec
        if pl != 0:
            continue
        nml = nm.lower()
        if any(ex in nml for ex in _UG_AUTO_EXCLUDE_KWS):
            continue
        if 8900 <= wy <= 10600:
            ug_by_cell.setdefault((wx >> 3, wy >> 3), []).append(rec)
        elif 2496 <= wy <= 4200:
            surf_by_cell.setdefault((wx >> 3, wy >> 3), []).append(rec)

    tier_b_cnt = 0
    for rec in all_trans:
        wx, wy, pl, oid, _lt, rot, sx, sy, nm, acts = rec
        if pl != 0 or not (2496 <= wy <= 4200):
            continue
        nml = nm.lower()
        if any(ex in nml for ex in _UG_AUTO_EXCLUDE_KWS):
            continue
        _is_t, _u, can_dn, _v, same_t = _classify_trans_loc(nm, acts)
        if not can_dn:
            continue
        tx, ty = wx, wy + 6400
        best = None
        for cx in range((tx >> 3) - 1, (tx >> 3) + 2):
            for cy in range((ty >> 3) - 1, (ty >> 3) + 2):
                for urec in ug_by_cell.get((cx, cy), ()):
                    dx, dy = abs(urec[0] - tx), abs(urec[1] - ty)
                    if max(dx, dy) > 6:
                        continue
                    _ut, u_up, _udn, _uv, _ust = _classify_trans_loc(urec[8], urec[9])
                    u_exit = u_up or any(a.lower().startswith(("exit", "leave", "climb")) for a in urec[9]) or ("exit" in urec[8].lower())
                    if not u_exit:
                        continue
                    score = (dx * dx + dy * dy, 0 if (nml == urec[8].lower()) else 1)
                    if best is None or score < best[0]:
                        best = (score, urec)
        if best is not None:
            urec = best[1]
            land_u = find_walkable_landing(urec[0], urec[1], 0, urec[6], urec[7], urec[5])
            land_s = find_walkable_landing(wx, wy, 0, sx, sy, rot)
            if land_u is not None and add_link(oid, wx, wy, 0, LINK_DIR_DOWN, land_u[0], land_u[1], 0, same_t):
                tier_b_cnt += 1
            if land_s is not None and add_link(urec[3], urec[0], urec[1], 0, LINK_DIR_UP, land_s[0], land_s[1], 0, True):
                tier_b_cnt += 1
                linked_ug_exit.add((urec[3], urec[0], urec[1], 0))

    # Symmetrically catch any remaining UG p0 upward exits whose surface counterpart is within r<=6
    for rec in all_trans:
        wx, wy, pl, oid, _lt, rot, sx, sy, nm, acts = rec
        if pl != 0 or not (8900 <= wy <= 10600) or (oid, wx, wy, 0) in linked_ug_exit:
            continue
        nml = nm.lower()
        if any(ex in nml for ex in _UG_AUTO_EXCLUDE_KWS):
            continue
        _is_t, can_up, _dn, _v, same_t = _classify_trans_loc(nm, acts)
        if not (can_up or any(a.lower().startswith(("exit", "leave")) for a in acts)):
            continue
        tx, ty = wx, wy - 6400
        best = None
        for cx in range((tx >> 3) - 1, (tx >> 3) + 2):
            for cy in range((ty >> 3) - 1, (ty >> 3) + 2):
                for srec in surf_by_cell.get((cx, cy), ()):
                    dx, dy = abs(srec[0] - tx), abs(srec[1] - ty)
                    if max(dx, dy) <= 6:
                        score = dx * dx + dy * dy
                        if best is None or score < best[0]:
                            best = (score, srec)
        if best is not None:
            srec = best[1]
            land_s = find_walkable_landing(srec[0], srec[1], 0, srec[6], srec[7], srec[5])
            if land_s is not None and add_link(oid, wx, wy, 0, LINK_DIR_UP, land_s[0], land_s[1], 0, same_t):
                tier_b_cnt += 1
                linked_ug_exit.add((oid, wx, wy, 0))

    # ---- Tier C: Auto Intra-Region Vertical Floor Ladders & Staircases (eff_p <-> eff_p +/- 1, fd <= 4) ----
    def fp_cheb_dist(x0: int, y0: int, sx0: int, sy0: int, x1: int, y1: int, sx1: int, sy1: int) -> int:
        dx = max(0, max(x0 - (x1 + sx1 - 1), x1 - (x0 + sx0 - 1)))
        dy = max(0, max(y0 - (y1 + sy1 - 1), y1 - (y0 + sy0 - 1)))
        return max(dx, dy)

    tier_c_cnt = 0
    for rid, tlist in trans_by_rid.items():
        if not tlist:
            continue
        by_plane: Dict[int, List[Tuple[int, int, int, int, int, int, int, int, str, Tuple[str, ...]]]] = {0: [], 1: [], 2: [], 3: []}
        for rec in tlist:
            _is_t, _u, _dn, is_vert, _st = _classify_trans_loc(rec[8], rec[9])
            if is_vert or ("trapdoor" in rec[8].lower()):
                by_plane[rec[2]].append(rec)

        for pl in range(4):
            for rec in by_plane[pl]:
                wx, wy, _p, oid, _lt, rot, sx, sy, nm, acts = rec
                _is_t, can_up, can_dn, _v, same_t = _classify_trans_loc(nm, acts)
                is_ladder = "ladder" in nm.lower() or "rope" in nm.lower()
                # Upward (pl -> pl + 1): never hijack an already-linked underground p0 surface exit!
                if can_up and pl < 3 and not (pl == 0 and (oid, wx, wy, 0) in linked_ug_exit):
                    best = None
                    for cand in by_plane[pl + 1]:
                        _ct, _cu, c_dn, _cv, _cst = _classify_trans_loc(cand[8], cand[9])
                        if not c_dn:
                            continue
                        fd = fp_cheb_dist(wx, wy, sx, sy, cand[0], cand[1], cand[6], cand[7])
                        if fd > 4:
                            continue
                        c_lad = "ladder" in cand[8].lower() or "rope" in cand[8].lower()
                        md = abs(wx - cand[0]) + abs(wy - cand[1])
                        score = (fd, 0 if (is_ladder == c_lad) else 1, md, 0 if (rot == cand[5]) else 1)
                        if best is None or score < best[0]:
                            best = (score, cand)
                    if best is not None:
                        cand = best[1]
                        land = find_walkable_landing(cand[0], cand[1], pl + 1, cand[6], cand[7], cand[5])
                        if land is not None and add_link(oid, wx, wy, pl, LINK_DIR_UP, land[0], land[1], pl + 1, same_t):
                            tier_c_cnt += 1
                # Downward (pl -> pl - 1): only for pl > 0 (p0 downward goes underground via Tier A/B)
                if can_dn and pl > 0:
                    best = None
                    for cand in by_plane[pl - 1]:
                        _ct, c_up, _cd, _cv, _cst = _classify_trans_loc(cand[8], cand[9])
                        if not c_up:
                            continue
                        fd = fp_cheb_dist(wx, wy, sx, sy, cand[0], cand[1], cand[6], cand[7])
                        if fd > 4:
                            continue
                        c_lad = "ladder" in cand[8].lower() or "rope" in cand[8].lower()
                        md = abs(wx - cand[0]) + abs(wy - cand[1])
                        score = (fd, 0 if (is_ladder == c_lad) else 1, md, 0 if (rot == cand[5]) else 1)
                        if best is None or score < best[0]:
                            best = (score, cand)
                    if best is not None:
                        cand = best[1]
                        land = find_walkable_landing(cand[0], cand[1], pl - 1, cand[6], cand[7], cand[5])
                        if land is not None and add_link(oid, wx, wy, pl, LINK_DIR_DOWN, land[0], land[1], pl - 1, same_t):
                            tier_c_cnt += 1

    if not quiet:
        print(
            f"[ok] global link solver: regions={len(links_by_rid)} | "
            f"links={tier_a_cnt + tier_b_cnt + tier_c_cnt} "
            f"(tierA_portals={tier_a_cnt}, tierB_ug6400={tier_b_cnt}, tierC_vertical={tier_c_cnt})"
        )
    return links_by_rid


def _worker_decode_region(
    args: Tuple[str, int, int, Optional[int], Optional[List[int]]],
) -> Tuple[int, bytes, bytes, bool, List[Tuple[int, int, int, int, int, int]], Optional[int]]:
    """Top-level picklable worker: decode m<rx>_<ry>, optional l<rx>_<ry>, strip premium gates, and bake collision."""
    cache_dir, region_id, m_aid, l_aid, key4 = args
    m_raw = js5_decompress(open(os.path.join(cache_dir, "5", f"{m_aid}.dat"), "rb").read())
    heights, underlays, overlays, shapes, rots, tile_flags = decode_map_4planes(m_raw)

    locs: List[Tuple[int, int, int, int, int, int]] = []
    has_landscape = False
    if l_aid is not None:
        l_path = os.path.join(cache_dir, "5", f"{l_aid}.dat")
        if os.path.exists(l_path):
            l_file = open(l_path, "rb").read()
            if key4 is not None:
                l_file = xtea_decrypt_js5(l_file, key4)
            try:
                l_dec = js5_decompress(l_file)
                locs = decode_landscape_locs(l_dec)
                has_landscape = True
            except Exception:
                has_landscape = False

    locs = _filter_premium_gates(region_id, locs, tile_flags)
    map_blob = pack_region_map_chunk(heights, underlays, overlays, shapes, rots, tile_flags)

    loc_cache = LocCache(cache_dir)
    coll = bake_region_collision(tile_flags, locs if has_landscape else (), loc_cache)
    coll_blob = pack_collision_chunk(coll)
    spawn_flags = coll[0][(22 << 6) | 18] if region_id == 12850 else None
    return region_id, map_blob, coll_blob, has_landscape, locs, spawn_flags


def _pack_regions_and_scenery(
    cache_dir: str,
    xteas: Dict[int, List[int]],
    names5: Dict[int, int],
    region_ids: Sequence[int],
    pak: RpakBuilder,
    include_core_assets: bool,
    jobs: int = 1,
    quiet: bool = False,
    links_by_region: Optional[Dict[int, List[Tuple[int, int, int, int, int, int, int, int, int]]]] = None,
    synth_base: int = 0x100000,
) -> Tuple[
    Dict[int, Dict[int, Tuple[str, str, int, Tuple[int, int, int]]]],
    int,
    int,
    int,
]:
    """
    Pack regions (21/22/23), LocDefs (27), Models (24), VSKIN (30),
    AnimBase (29), Anim (28), LocAnims (31), and optionally core Build 1 assets.
    Returns (kahlua_summaries, packed_models, skipped_models, packed_loc_anims).
    """
    loc_cache = LocCache(cache_dir)
    mat_hsl, _mat_alpha, mat_low_detail = load_materials(cache_dir)
    if not quiet:
        print(f"[ok] loaded {len(mat_hsl)} RS2 materials from 26/0.dat")

    if include_core_assets:
        pal_blob = build_palette_chunk(cache_dir)
        pak.add_chunk(RPAK_TYPE_PALETTE, 0, pal_blob, "palette")

    ModelSpec = Tuple[
        Tuple[int, ...],
        Tuple[Tuple[int, int], ...],
        Tuple[Tuple[int, int], ...],
        bool,
        Tuple[int, int, int],
        Tuple[int, int, int],
        bool,
    ]
    models_to_pack: Dict[int, ModelSpec] = {}
    synth_key_to_vid: Dict[ModelSpec, int] = {}

    def get_or_register_model(
        base_mids: Tuple[int, ...],
        recol_t: Tuple[Tuple[int, int], ...] = (),
        retex_t: Tuple[Tuple[int, int], ...] = (),
        mirror: bool = False,
        scale_t: Tuple[int, int, int] = (128, 128, 128),
        offset_t: Tuple[int, int, int] = (0, 0, 0),
        z_mirror: bool = False,
    ) -> int:
        has_mod = (
            len(base_mids) > 1
            or bool(recol_t)
            or bool(retex_t)
            or mirror
            or scale_t != (128, 128, 128)
            or offset_t != (0, 0, 0)
            or z_mirror
        )
        spec: ModelSpec = (base_mids, recol_t, retex_t, mirror, scale_t, offset_t, z_mirror)
        if not has_mod:
            mid0 = base_mids[0]
            if mid0 not in models_to_pack:
                models_to_pack[mid0] = spec
            return mid0
        vid = synth_key_to_vid.get(spec)
        if vid is None:
            vid = synth_base + len(synth_key_to_vid)
            synth_key_to_vid[spec] = vid
            models_to_pack[vid] = spec
        return vid

    vskin_model_ids: Set[int] = set()
    if include_core_assets:
        for mid in CORE_MODEL_IDS:
            recol = tuple(CORE_MODEL_RECOLORS.get(mid, ()))
            models_to_pack[mid] = ((mid,), recol, (), False, (128, 128, 128), (0, 0, 0), False)
        models_to_pack[MERGED_PLAYER_MODEL_ID] = (PLAYER_PART_IDS, (), (), False, (128, 128, 128), (0, 0, 0), False)
        models_to_pack[MERGED_GOBLIN_MODEL_ID] = (GOBLIN_PART_IDS, (), (), False, (128, 128, 128), (0, 0, 0), False)
        for mid in IDENTIKIT_SINGLE_MODEL_IDS:
            if mid not in models_to_pack:
                models_to_pack[mid] = ((mid,), (), (), False, (128, 128, 128), (0, 0, 0), False)
        for merged_id, part_ids in IDENTIKIT_MERGED_MODELS.items():
            models_to_pack[merged_id] = (part_ids, (), (), False, (128, 128, 128), (0, 0, 0), False)
        vskin_model_ids = (
            set(CORE_VSKIN_MODEL_IDS)
            | set(IDENTIKIT_SINGLE_MODEL_IDS)
            | set(IDENTIKIT_MERGED_MODELS.keys())
        )
        idk_blob_c, idk_models_c, idk_vskin_c, idk_heads_c = build_identikit_assets(cache_dir)
        for ivid, ispec in idk_models_c.items():
            models_to_pack[ivid] = ispec
        vskin_model_ids |= idk_vskin_c
        IDENTIKIT_HEAD_MODEL_IDS.update(idk_heads_c)
        if idk_blob_c:
            pak.put_chunk_replace(RPAK_TYPE_IDK, 0, idk_blob_c, "identikit_catalog")
        pack_build578_audio(pak, cache_dir, quiet=quiet)

        # Pack Build 578 World NPC 3D models & RPAK_TYPE_NPC_DEFS (32) catalog
        ref18_p = os.path.join(cache_dir, "255", "18.dat")
        if os.path.exists(ref18_p):
            _, _, fids18 = parse_ref_table(js5_decompress(open(ref18_p, "rb").read()))
            arch18_cache: Dict[int, Dict[int, bytes]] = {}
            npc_def_records: List[bytes] = []
            for nid in sorted(set(WORLD_NPC_IDS)):
                arch_id, fid = nid >> 7, nid & 0x7F
                if arch_id not in fids18 or fid not in fids18[arch_id]:
                    continue
                if arch_id not in arch18_cache:
                    ap = os.path.join(cache_dir, "18", f"{arch_id}.dat")
                    if not os.path.exists(ap):
                        continue
                    arch18_cache[arch_id] = unpack_js5_archive(js5_decompress(open(ap, "rb").read()), fids18[arch_id])
                nbuf = arch18_cache[arch_id].get(fid)
                if not nbuf:
                    continue
                nd = parse_npc_def(nid, nbuf)
                mids = tuple(nd["models"])
                if not mids:
                    continue
                vid_npc = NPC_MODEL_ID_BASE + nid
                sx = max(32, min(255, int(nd.get("width_scale", 128))))
                sy = max(32, min(255, int(nd.get("height_scale", 128))))
                models_to_pack[vid_npc] = (mids, tuple(nd["recol"]), tuple(nd["retex"]), False, (sx, sy, sx), (0, 0, 0), False)
                acts = nd["actions"]
                nflags = 0
                act0 = ""
                for a in acts:
                    al = a.lower()
                    if not act0 and a:
                        act0 = a
                    if al == "attack":
                        nflags |= 1
                    elif al == "talk-to":
                        nflags |= 2
                    elif al == "trade":
                        nflags |= 4
                    elif al == "bank":
                        nflags |= 8
                    elif al == "shear":
                        nflags |= 16
                if nd["combat_level"] > 0 and (nflags & 1) == 0 and any(a.lower() == "attack" for a in acts):
                    nflags |= 1
                name_b = nd["name"].encode("latin1", errors="ignore")[:27].ljust(28, b"\x00")
                act0_b = act0.encode("latin1", errors="ignore")[:15].ljust(16, b"\x00")
                sa_id, wa_id, aa_id, da_id = NPC_ANIM_PROFILES.get(nid, (0, 0, 0, 0))
                anim_pk = (sa_id & 0xFFFF) | ((wa_id & 0xFFFF) << 16)
                anim_cb = (aa_id & 0xFFFF) | ((da_id & 0xFFFF) << 16)
                npc_def_records.append(struct.pack(
                    "<HHBBBBII28s16sI",
                    nid & 0xFFFF,
                    nd["combat_level"] & 0xFFFF,
                    max(1, min(8, int(nd["size"]))),
                    nflags & 0xFF,
                    sx & 0xFF,
                    sy & 0xFF,
                    vid_npc,
                    anim_pk,
                    name_b,
                    act0_b,
                    anim_cb,
                ))
            if npc_def_records:
                npc_blob = struct.pack("<I", len(npc_def_records)) + b"".join(npc_def_records)
                pak.add_chunk(RPAK_TYPE_NPC_DEFS, 0, npc_blob, "npc_defs")
                if not quiet:
                    print(f"[ok] packed {len(npc_def_records)} Build 578 NPC defs + 3D models into RPAK_TYPE_NPC_DEFS (32)")

        # Pack Build 578 World Ground/Starter Item 3D models & RPAK_TYPE_ITEM_DEFS (33) catalog
        ref19_p = os.path.join(cache_dir, "255", "19.dat")
        if os.path.exists(ref19_p):
            _, _, fids19 = parse_ref_table(js5_decompress(open(ref19_p, "rb").read()))
            arch19_cache: Dict[int, Dict[int, bytes]] = {}
            item_def_records: List[bytes] = []
            for iid in sorted(set(WORLD_ITEM_IDS)):
                arch_id, fid = iid >> 8, iid & 0xFF
                if arch_id not in fids19 or fid not in fids19[arch_id]:
                    continue
                if arch_id not in arch19_cache:
                    ap = os.path.join(cache_dir, "19", f"{arch_id}.dat")
                    if not os.path.exists(ap):
                        continue
                    arch19_cache[arch_id] = unpack_js5_archive(js5_decompress(open(ap, "rb").read()), fids19[arch_id])
                ibuf = arch19_cache[arch_id].get(fid)
                if not ibuf:
                    continue
                od = parse_obj_def(iid, ibuf)
                imid = int(od.get("inv_model", 0))
                if iid == 995:
                    # Use authentic RS2 1000-coin stack model (Obj 1004 -> model 2488) so coin stacks look iconic!
                    imid = 2488
                if imid <= 0:
                    continue
                vid_item = ITEM_MODEL_ID_BASE + iid
                recol_t = tuple(od.get("recol", ()))
                retex_t = tuple(od.get("retex", ()))
                models_to_pack[vid_item] = ((imid,), recol_t, retex_t, False, (128, 128, 128), (0, 0, 0), False)
                mw1 = int(od.get("male_wear1", 0))
                mw2 = int(od.get("male_wear2", 0))
                if mw1 > 0:
                    mparts = (mw1, mw2) if mw2 > 0 else (mw1,)
                    models_to_pack[WORN_MALE_MODEL_BASE + iid] = (mparts, recol_t, retex_t, False, (128, 128, 128), (0, 0, 0), False)
                fw1 = int(od.get("female_wear1", 0))
                fw2 = int(od.get("female_wear2", 0))
                if fw1 > 0 and (fw1 != mw1 or fw2 != mw2):
                    fparts = (fw1, fw2) if fw2 > 0 else (fw1,)
                    models_to_pack[WORN_FEMALE_MODEL_BASE + iid] = (fparts, recol_t, retex_t, False, (128, 128, 128), (0, 0, 0), False)
                iflags = (1 if od.get("stackable") else 0) | (2 if od.get("members") else 0)
                xan_b = (int(od.get("xan2d", 0)) >> 3) & 0xFF
                yan_b = (int(od.get("yan2d", 0)) >> 3) & 0xFF
                zan_b = (int(od.get("zan2d", 0)) >> 3) & 0xFF
                name_b = od["name"].encode("latin1", errors="ignore")[:27].ljust(28, b"\x00")
                exam_b = f"It's {od['name']}.".encode("latin1", errors="ignore")[:19].ljust(20, b"\x00")
                item_def_records.append(struct.pack(
                    "<IIIBBBB28s20s",
                    iid & 0xFFFFFFFF,
                    vid_item,
                    max(0, int(od.get("value", 1))) & 0xFFFFFFFF,
                    iflags & 0xFF,
                    xan_b,
                    yan_b,
                    zan_b,
                    name_b,
                    exam_b,
                ))
            if item_def_records:
                item_blob = struct.pack("<I", len(item_def_records)) + b"".join(item_def_records)
                pak.add_chunk(RPAK_TYPE_ITEM_DEFS, 0, item_blob, "item_defs")
                if not quiet:
                    print(f"[ok] packed {len(item_def_records)} Build 578 Item defs + 3D models into RPAK_TYPE_ITEM_DEFS (33)")

    used_loc_defs: Dict[int, Tuple[LocDef, int]] = {}
    candidate_loc_anims: Dict[int, List[Tuple[int, int]]] = {}
    kahlua_summaries: Dict[int, Dict[int, Tuple[str, str, int, Tuple[int, int, int]]]] = {}
    raw_model_cache: Dict[int, Optional[bytes]] = {}
    valid_base_model: Dict[int, bool] = {}

    def get_raw_model(mid: int) -> Optional[bytes]:
        if mid in raw_model_cache:
            return raw_model_cache[mid]
        mpath = os.path.join(cache_dir, "7", f"{mid}.dat")
        if not os.path.exists(mpath):
            raw_model_cache[mid] = None
            return None
        try:
            raw_m = js5_decompress(open(mpath, "rb").read())
        except Exception:
            raw_m = None
        raw_model_cache[mid] = raw_m
        return raw_m

    def is_valid_base_model(mid: int) -> bool:
        v = valid_base_model.get(mid)
        if v is not None:
            return v
        raw_m = get_raw_model(mid)
        ok = (
            raw_m is not None
            and decode_model_parts(raw_m, mat_hsl=mat_hsl, mat_low_detail=mat_low_detail) is not None
        )
        valid_base_model[mid] = ok
        return ok

    # Decode regions (parallelized via ProcessPoolExecutor when jobs > 1 and len > 1)
    region_tasks: List[Tuple[str, int, int, Optional[int], Optional[List[int]]]] = []
    for region_id in dict.fromkeys(region_ids):
        rx, ry = region_id >> 8, region_id & 255
        m_aid = names5.get(rs578_djb2(f"m{rx}_{ry}"))
        if m_aid is None:
            if not quiet:
                print(f"[warn] region {region_id} (m{rx}_{ry}) not found in idx 5, skipping", file=sys.stderr)
            continue
        l_aid = names5.get(rs578_djb2(f"l{rx}_{ry}"))
        region_tasks.append((cache_dir, region_id, m_aid, l_aid, xteas.get(region_id)))

    if jobs > 1 and len(region_tasks) > 1:
        with concurrent.futures.ProcessPoolExecutor(max_workers=min(jobs, len(region_tasks))) as pool:
            decoded_regions = list(pool.map(_worker_decode_region, region_tasks))
    else:
        decoded_regions = [_worker_decode_region(t) for t in region_tasks]

    l2_corners_expanded = 0
    l5_decor_shifted = 0
    for region_id, map_blob, coll_blob, has_landscape, locs, spawn_flags in decoded_regions:
        rx, ry = region_id >> 8, region_id & 255
        pak.add_chunk(RPAK_TYPE_REGION_MAP, region_id, map_blob, f"m{rx}_{ry}")
        pak.add_chunk(RPAK_TYPE_REGION_COLL, region_id, coll_blob, f"coll_{rx}_{ry}")
        if links_by_region:
            rlinks = links_by_region.get(region_id)
            if rlinks:
                pak.add_chunk(RPAK_TYPE_REGION_LINKS, region_id, pack_region_links_chunk(rlinks), f"links_{rx}_{ry}")

        if region_id == 12850 and spawn_flags is not None and not quiet:
            spawn_walkable = (spawn_flags & CLIP_WALK_BLOCKED) == 0
            print(
                f"[check] Lumbridge 12850 spawn tile (3222, 3218) = local (22, 18) p0: "
                f"flags=0x{spawn_flags:08X} walkable={spawn_walkable}"
            )

        if has_landscape:
            loc_records: List[bytes] = []
            plane_counts = [0, 0, 0, 0]
            reg_kahlua: Dict[int, Tuple[str, str, int, Tuple[int, int, int]]] = {}

            wall_decor_by_tile: Dict[Tuple[int, int, int], int] = {}
            for obj_id, lx, ly, plane, ltype, _rot in locs:
                if ltype in (0, 1, 2, 3):
                    wd = loc_cache.resolve_effective(obj_id)
                    if wd is not None:
                        wall_decor_by_tile[(lx, ly, plane)] = wd.decor_offset

            for obj_id, lx, ly, plane, ltype, rot in locs:
                d = loc_cache.resolve_effective(obj_id)
                if d is None:
                    continue
                valid_mids = tuple(m for m in loc_cache.resolve_model_ids(d, ltype) if is_valid_base_model(m))
                if not valid_mids:
                    continue

                recol_t = tuple(d.recol)
                retex_t = tuple(d.retex)
                scale_t = (d.scale_x, d.scale_y, d.scale_z)
                off_x, off_y, off_z = d.off_x, d.off_y, d.off_z
                if ltype == 5:
                    w_off = wall_decor_by_tile.get((lx, ly, plane), 16)
                    if w_off != 0:
                        off_x += w_off
                        l5_decor_shifted += 1
                offset_t = (off_x, off_y, off_z)

                vmodel_id = get_or_register_model(
                    valid_mids, recol_t, retex_t, d.mirror, scale_t, offset_t, False
                )

                flags_byte = (rot & 3) | ((ltype & 31) << 2)
                loc_records.append(struct.pack("<IIBBBB", obj_id, vmodel_id, lx, ly, plane, flags_byte))
                plane_counts[plane & 3] += 1

                if (
                    d.anim_id >= 0
                    and not d.mirror
                    and scale_t == (128, 128, 128)
                    and offset_t == (0, 0, 0)
                ):
                    cand_list = candidate_loc_anims.setdefault(vmodel_id, [])
                    pair = (obj_id, d.anim_id)
                    if pair not in cand_list:
                        cand_list.append(pair)

                if ltype == 2:
                    vmodel_id_2 = get_or_register_model(
                        valid_mids, recol_t, retex_t, d.mirror, scale_t, offset_t, True
                    )
                    flags_byte_2 = ((rot + 1) & 3) | ((ltype & 31) << 2)
                    loc_records.append(struct.pack("<IIBBBB", obj_id, vmodel_id_2, lx, ly, plane, flags_byte_2))
                    plane_counts[plane & 3] += 1
                    l2_corners_expanded += 1

                if obj_id not in used_loc_defs:
                    used_loc_defs[obj_id] = (d, vmodel_id)

                act0 = next((a for a in d.actions if a), "")
                if d.name or act0:
                    prev = reg_kahlua.get(obj_id)
                    if prev is None:
                        reg_kahlua[obj_id] = (d.name, act0, 1, (lx, ly, plane))
                    else:
                        reg_kahlua[obj_id] = (prev[0], prev[1], prev[2] + 1, prev[3])

            locs_blob = struct.pack("<I", len(loc_records)) + b"".join(loc_records)
            pak.add_chunk(RPAK_TYPE_REGION_LOCS, region_id, locs_blob, f"l{rx}_{ry}")
            kahlua_summaries[region_id] = reg_kahlua
            if not quiet:
                print(
                    f"[region] {region_id} ({rx}_{ry}): placements={len(loc_records)} "
                    f"(p0={plane_counts[0]}, p1={plane_counts[1]}, p2={plane_counts[2]}, p3={plane_counts[3]})"
                )
        elif not quiet:
            print(f"[region] {region_id} ({rx}_{ry}): terrain+coll only (l{rx}_{ry} encrypted without key)")

    # 3. LocDefs (RPAK_TYPE_LOC_DEFS = 27, id = 0) — omit in core-only packs so zone shards own LOC_DEFS cleanly
    if region_ids or used_loc_defs:
        pak.add_chunk(RPAK_TYPE_LOC_DEFS, 0, pack_loc_defs_chunk(used_loc_defs), "loc_defs")

    # Prepare skeletal animation caches for scenery animation validation & core anims
    ref20 = js5_decompress(open(os.path.join(cache_dir, "255", "20.dat"), "rb").read())
    _, _, fids20 = parse_ref_table(ref20)
    ref0 = js5_decompress(open(os.path.join(cache_dir, "255", "0.dat"), "rb").read())
    _, _, fids0 = parse_ref_table(ref0)
    seq_arch_cache: Dict[int, Dict[int, bytes]] = {}
    frame_arch_cache: Dict[int, Dict[int, bytes]] = {}
    base_cache: Dict[int, Tuple[List[int], List[List[int]]]] = {}
    scenery_anim_res_cache: Dict[int, Optional[Tuple[int, bytes, int, int, int]]] = {}

    scenery_bases_needed: Set[int] = set()
    scenery_anims_needed: Dict[int, Tuple[int, bytes, int, int, int]] = {}
    loc_anims: Dict[int, Tuple[int, int]] = {}

    # 4. Models (RPAK_TYPE_MODEL = 24) & Vertex Skins (RPAK_TYPE_VSKIN = 30)
    packed_models = 0
    packed_vskins: Set[int] = set()
    skipped_models = 0
    model_stats: Dict[str, int] = {}
    mod_counts = {"mirror": 0, "scale": 0, "offset": 0, "retex": 0, "recol": 0, "z_mirror": 0, "merged": 0}

    for vmodel_id in sorted(models_to_pack.keys()):
        base_mids, recol_t, retex_t, mirror, scale_t, offset_t, z_mirror = models_to_pack[vmodel_id]
        decoded_parts = []
        for mid in base_mids:
            raw_m = get_raw_model(mid)
            if raw_m is None:
                continue
            part = decode_model_parts(
                raw_m,
                recolors=recol_t,
                retex=retex_t,
                mat_hsl=mat_hsl,
                mat_low_detail=mat_low_detail,
                mirror=mirror,
                scale=scale_t,
                offset=offset_t,
                z_mirror=z_mirror,
                stats=model_stats,
            )
            if part is not None:
                if mid in IDENTIKIT_HEAD_MODEL_IDS or (NPC_MODEL_ID_BASE <= vmodel_id < ITEM_MODEL_ID_BASE):
                    enhance_head_eyes(*part)
                decoded_parts.append(part)
        if not decoded_parts:
            skipped_models += 1
            continue
        if len(decoded_parts) > 1:
            total_vc = sum(len(p[0]) for p in decoded_parts)
            total_fc = sum(len(p[3]) for p in decoded_parts)
            if total_vc > RS578_MAX_VERTS or total_fc > RS578_MAX_FACES:
                vx, vy, vz, fa, fb, fc_arr, face_argb, vgroups = decoded_parts[0]
            else:
                vx, vy, vz, fa, fb, fc_arr, face_argb, vgroups = merge_model_parts(decoded_parts)
                mod_counts["merged"] += 1
        else:
            vx, vy, vz, fa, fb, fc_arr, face_argb, vgroups = decoded_parts[0]

        # Skin-preserving spatial vertex welding for oversized (>1024v / >2048f) World NPC & animated scenery models
        # (e.g., Lumbridge Sage 2244 / 49374 -> 955v/1896f; Owl & Carpet display 33512 / 46794 -> 978v/1610f)
        is_anim_target = (NPC_MODEL_ID_BASE <= vmodel_id < ITEM_MODEL_ID_BASE) or (vmodel_id in candidate_loc_anims)
        if is_anim_target and (len(vx) > LOC_ANIM_MAX_VERTS or len(fa) > 2048):
            for wstep in range(4, 33):
                buckets = {}
                vmap = [0] * len(vx)
                for vi in range(len(vx)):
                    key = (vx[vi] // wstep, vy[vi] // wstep, vz[vi] // wstep, vgroups[vi])
                    ent = buckets.get(key)
                    if ent is None:
                        idx_b = len(buckets)
                        buckets[key] = [idx_b, vx[vi], vy[vi], vz[vi], 1, vgroups[vi]]
                        vmap[vi] = idx_b
                    else:
                        ent[1] += vx[vi]
                        ent[2] += vy[vi]
                        ent[3] += vz[vi]
                        ent[4] += 1
                        vmap[vi] = ent[0]
                if len(buckets) > LOC_ANIM_MAX_VERTS:
                    continue
                nfa, nfb, nfc, nargb = [], [], [], []
                for ai, bi, ci, co in zip(fa, fb, fc_arr, face_argb):
                    na, nb, nc = vmap[ai], vmap[bi], vmap[ci]
                    if na != nb and nb != nc and nc != na:
                        nfa.append(na); nfb.append(nb); nfc.append(nc); nargb.append(co)
                if len(nfa) <= 2048:
                    nv = len(buckets)
                    nvx = [0] * nv; nvy = [0] * nv; nvz = [0] * nv; nvg = [255] * nv
                    for idx_b, sx_b, sy_b, sz_b, cnt_b, sk_b in buckets.values():
                        nvx[idx_b] = round(sx_b / cnt_b)
                        nvy[idx_b] = round(sy_b / cnt_b)
                        nvz[idx_b] = round(sz_b / cnt_b)
                        nvg[idx_b] = sk_b
                    vx, vy, vz, fa, fb, fc_arr, face_argb, vgroups = nvx, nvy, nvz, nfa, nfb, nfc, nargb, nvg
                    break

        mesh_blob = pack_model_parts(vmodel_id, vx, vy, vz, fa, fb, fc_arr, face_argb)
        if mirror:
            mod_counts["mirror"] += 1
        if scale_t != (128, 128, 128):
            mod_counts["scale"] += 1
        if offset_t != (0, 0, 0):
            mod_counts["offset"] += 1
        if retex_t:
            mod_counts["retex"] += 1
        if recol_t:
            mod_counts["recol"] += 1
        if z_mirror:
            mod_counts["z_mirror"] += 1
        pak.add_chunk(RPAK_TYPE_MODEL, vmodel_id, mesh_blob, f"model_{vmodel_id}")
        packed_models += 1

        # Auto-register scenery animation if geometric ops >= 1 AND vc <= 1024 AND skinned_v > 0
        # AND no baked mirror/scale/offset/z_mirror transform that would distort runtime skel_eval_frame
        cands = candidate_loc_anims.get(vmodel_id)
        if (
            cands
            and not mirror
            and scale_t == (128, 128, 128)
            and offset_t == (0, 0, 0)
            and not z_mirror
            and len(vx) <= LOC_ANIM_MAX_VERTS
        ):
            skinned_v = sum(1 for g in vgroups if 0 <= g <= 254)
            if skinned_v > 0:
                for obj_id, anim_id in cands:
                    anim_res = resolve_scenery_anim(
                        cache_dir, fids20, fids0, anim_id,
                        seq_arch_cache, frame_arch_cache, base_cache, scenery_anim_res_cache,
                    )
                    if anim_res is not None:
                        base_id = anim_res[0]
                        vskin_model_ids.add(vmodel_id)
                        scenery_bases_needed.add(base_id)
                        scenery_anims_needed[anim_id] = anim_res
                        if obj_id not in loc_anims:
                            loc_anims[obj_id] = (anim_id, base_id)

        # Auto-pack RPAK_TYPE_VSKIN (30) for every World NPC model and Worn Equipment model with vc <= 1024 and vertex skins!
        if ((NPC_MODEL_ID_BASE <= vmodel_id < ITEM_MODEL_ID_BASE) or (WORN_MALE_MODEL_BASE <= vmodel_id < 980000)) and len(vx) <= LOC_ANIM_MAX_VERTS:
            if sum(1 for g in vgroups if 0 <= g <= 254) > 0:
                vskin_model_ids.add(vmodel_id)

        if vmodel_id in vskin_model_ids:
            vskin_blob = pack_vskin_chunk(vgroups)
            assert len(vskin_blob) == 4 + len(vx)
            pak.add_chunk(RPAK_TYPE_VSKIN, vmodel_id, vskin_blob, f"vskin_{vmodel_id}")
            packed_vskins.add(vmodel_id)

    missing_vskins = sorted(vskin_model_ids - packed_vskins)
    if missing_vskins:
        raise ValueError(f"failed to pack required VSKIN models: {missing_vskins}")

    if not quiet:
        print(
            f"[ok] model fixes: restored_tex_faces={model_stats.get('restored_tex_faces', 0)} "
            f"skipped_hidden_type_faces={model_stats.get('skipped_hidden_type_faces', 0)} "
            f"restored_black_faces={model_stats.get('restored_black_faces', 0)} "
            f"alpha255_skipped={model_stats.get('alpha_skipped', 0)} | "
            f"baked mirror={mod_counts['mirror']} scale={mod_counts['scale']} "
            f"offset={mod_counts['offset']} retex={mod_counts['retex']} recol={mod_counts['recol']} "
            f"merged={mod_counts['merged']} "
            f"l2_zmirror={mod_counts['z_mirror']} (l2_expanded={l2_corners_expanded}, l5_shifted={l5_decor_shifted})"
        )

    # 5 & 6. Core UI Sprites (25) & Bitmap Fonts (26)
    if include_core_assets:
        sprite_raw_cache: Dict[int, bytes] = {}
        for sid, fidx in BUILD1_SPRITES:
            sraw = sprite_raw_cache.get(sid)
            if sraw is None:
                sraw = js5_decompress(open(os.path.join(cache_dir, "8", f"{sid}.dat"), "rb").read())
                sprite_raw_cache[sid] = sraw
            sblob = decode_sprite_chunk(sraw, fidx)
            pak.add_chunk(RPAK_TYPE_SPRITE, (sid << 8) | fidx, sblob, f"sprite_{sid}_{fidx}")

        for fid in BUILD1_FONTS:
            fblob = decode_font_chunk(cache_dir, fid)
            pak.add_chunk(RPAK_TYPE_FONT, fid, fblob, f"font_{fid}")

        sg_bg_blob = bake_interface_499_backdrop(cache_dir)
        pak.add_chunk(RPAK_TYPE_SPRITE, (49900 << 8) | 0, sg_bg_blob, "sprite_49900_0")
        ui_atlas_blob = pack_ui_sprite_atlas(cache_dir)
        pak.add_chunk(RPAK_TYPE_SPRITE, (49901 << 8) | 0, ui_atlas_blob, "sprite_49901_0")

    # 7. Skeletal AnimBase (29), Compact SKEL Op-Streams (28), and LocAnims (31)
    packed_bases: Set[int] = set()
    packed_anims: Set[int] = set()

    if include_core_assets:
        for base_id in ANIM_BASE_IDS:
            btypes, bgroups = parse_anim_base(cache_dir, base_id)
            base_cache[base_id] = (btypes, bgroups)
            base_blob, bone_cnt, ref_cnt = pack_anim_base_chunk(base_id, bgroups)
            pak.add_chunk(RPAK_TYPE_ANIM_BASE, base_id, base_blob, f"anim_base_{base_id}")
            packed_bases.add(base_id)
            if not quiet:
                print(
                    f"[anim_base] {base_id:4d}: bones={bone_cnt}, group_refs={ref_cnt}, bytes={len(base_blob)}"
                )

        for anim_id, expected_base_id, label in BUILD578_ANIM_SPECS:
            ablob, fcnt, tot_ops, tot_ms = pack_anim_skel_chunk(
                cache_dir, fids20, fids0, anim_id, expected_base_id,
                frame_arch_cache, base_cache,
            )
            pak.add_chunk(RPAK_TYPE_ANIM, anim_id, ablob, f"anim_{anim_id}_{label}")
            packed_anims.add(anim_id)
            if not quiet:
                print(
                    f"[anim] {anim_id:4d} ({label:17s}): base={expected_base_id:4d}, "
                    f"frames={fcnt:2d}, ops={tot_ops:4d}, total_ms={tot_ms:4d}, bytes={len(ablob)}"
                )

    for base_id in sorted(scenery_bases_needed - packed_bases):
        btypes, bgroups = base_cache[base_id]
        base_blob, _bone_cnt, _ref_cnt = pack_anim_base_chunk(base_id, bgroups)
        pak.add_chunk(RPAK_TYPE_ANIM_BASE, base_id, base_blob, f"anim_base_{base_id}")
        packed_bases.add(base_id)

    for anim_id in sorted(scenery_anims_needed.keys()):
        if anim_id in packed_anims:
            continue
        _base_id, ablob, _fcnt, _tot_ops, _tot_ms = scenery_anims_needed[anim_id]
        pak.add_chunk(RPAK_TYPE_ANIM, anim_id, ablob, f"anim_{anim_id}_scenery")
        packed_anims.add(anim_id)

    if region_ids or loc_anims:
        pak.add_chunk(RPAK_TYPE_LOC_ANIMS, 0, pack_loc_anims_chunk(loc_anims), "loc_anims")
    if not quiet:
        print(
            f"[ok] scenery animations: loc_anims={len(loc_anims)}, "
            f"scenery_seqs={len(scenery_anims_needed)}, scenery_bases={len(scenery_bases_needed)}"
        )

    return kahlua_summaries, packed_models, skipped_models, len(loc_anims)


def parse_identikits(cache_dir: str) -> List[Dict[str, Any]]:
    """Parse ALL Build 578 IdentiKit definitions from idx 2, archive 3."""
    ref2_p = os.path.join(cache_dir, "255", "2.dat")
    arch3_p = os.path.join(cache_dir, "2", "3.dat")
    if not os.path.exists(ref2_p) or not os.path.exists(arch3_p):
        return []
    _, _, fids2 = parse_ref_table(js5_decompress(open(ref2_p, "rb").read()))
    if 3 not in fids2:
        return []
    files = unpack_js5_archive(js5_decompress(open(arch3_p, "rb").read()), fids2[3])
    out: List[Dict[str, Any]] = []
    for idk_id in sorted(files.keys()):
        b = files[idk_id]
        pos = 0
        bp = -1
        models: List[int] = []
        recols: List[Tuple[int, int]] = []
        retex: List[Tuple[int, int]] = []
        non_sel = False
        while pos < len(b):
            op = b[pos]
            pos += 1
            if op == 0:
                break
            elif op == 1:
                bp = b[pos]; pos += 1
            elif op == 2:
                cnt = b[pos]; pos += 1
                for _ in range(cnt):
                    models.append(struct.unpack_from(">H", b, pos)[0]); pos += 2
            elif op == 3:
                non_sel = True
            elif op == 40:
                cnt = b[pos]; pos += 1
                for _ in range(cnt):
                    s, d = struct.unpack_from(">HH", b, pos); pos += 4
                    recols.append((s, d))
            elif op == 41:
                cnt = b[pos]; pos += 1
                for _ in range(cnt):
                    s, d = struct.unpack_from(">HH", b, pos); pos += 4
                    retex.append((s, d))
            elif 60 <= op < 70:
                pos += 2  # headModel[op - 60]
        if not non_sel and 0 <= bp <= 13 and models:
            out.append({
                "id": idk_id,
                "bp": bp,
                "models": tuple(models),
                "recol": tuple(recols),
                "retex": tuple(retex),
            })
    return out


def build_identikit_assets(cache_dir: str) -> Tuple[bytes, Dict[int, tuple], Set[int], Set[int]]:
    """Builds RPAK_TYPE_IDK (34) binary catalog + model specs for all 350 selectable Build 578 IdentiKits."""
    kits = parse_identikits(cache_dir)
    if not kits:
        return b"", {}, set(), set()

    # Deterministic virtual IDs for multi-part male torsos (preserving 900101..900103!)
    merged_map: Dict[Tuple[int, ...], int] = {
        (292, 322): 900101,
        (292, 326): 900102,
        (292, 320): 900103,
        (292, 327): 900104,
        (292, 324): 900105,
    }
    next_merged_vid = 900106

    extra_models: Dict[int, tuple] = {}
    extra_vskin: Set[int] = set()
    extra_heads: Set[int] = set()
    slot_counts = [0] * 14
    records: List[Tuple[int, int, int, int]] = []  # (bp, idk_id, flags, model_id)

    for k in sorted(kits, key=lambda x: (x["bp"], x["id"])):
        bp = k["bp"]
        idk_id = k["id"]
        mids = k["models"]
        recol = k["recol"]
        retex = k["retex"]
        flags = 1 if (recol or retex) else 0
        if len(mids) == 1 and not recol and not retex:
            vid = mids[0]
        elif not recol and not retex:
            if mids not in merged_map:
                merged_map[mids] = next_merged_vid
                next_merged_vid += 1
            vid = merged_map[mids]
        else:
            vid = 900200 + idk_id
        extra_models[vid] = (mids, recol, retex, False, (128, 128, 128), (0, 0, 0), False)
        extra_vskin.add(vid)
        if bp in (0, 7):
            for m in mids:
                extra_heads.add(m)
        slot_counts[bp] += 1
        records.append((bp, idk_id, flags, vid))

    # Binary RPAK_TYPE_IDK (34) chunk: 24B header ("IDK1") + N * 8B records
    header = struct.pack("<IHHI", 0x314B4449, 1, len(records), 0)[:8]
    header += bytes(slot_counts) + b"\x00\x00"
    assert len(header) == 24
    body = b"".join(struct.pack("<HBBI", idk_id, bp, flags, vid) for (bp, idk_id, flags, vid) in records)
    return header + body, extra_models, extra_vskin, extra_heads


def decode_jagex_music_track_flat(data: bytes) -> Optional[bytes]:
    """Decode Jagex Build 578 split-stream MusicTrack (idx 6 / idx 11) into a flat sorted runtime stream:
    Header (16B): <HIHII (ppqn, ev_count, tempo_count, init_tempo_us, total_ticks)
    Events (ev_count * 8B): <IBBBB (delta_ticks, status, d1, d2, d3) where status==0xFF is Tempo (d1<<16|d2<<8|d3)."""
    n = len(data)
    if n < 4:
        return None
    tracks = data[n - 3]
    ppqn = (data[n - 2] << 8) | data[n - 1]
    if tracks == 0 or ppqn == 0:
        return None

    # Pass 1: scan opcode stream
    pos = 0
    end_limit = n - 3
    c = [0] * 7
    tempo_cnt = 0
    eot_seen = 0
    op_start = 0
    while eot_seen < tracks:
        if pos >= end_limit:
            return None
        op = data[pos]
        pos += 1
        if op == 7:
            eot_seen += 1
        elif op == 23:
            tempo_cnt += 1
        else:
            c[op & 7] += 1
    op_end = pos

    # Skip VLQ delta stream (one VLQ per opcode)
    vlq_start = pos
    total_ops = op_end - op_start
    for _ in range(total_ops):
        while pos < end_limit:
            b = data[pos]
            pos += 1
            if (b & 0x80) == 0:
                break
    vlq_end = pos

    # Scan ctrlNum stream (c[2] bytes) to count per-CC sub-streams
    ctrl_start = pos
    ctrl_end = ctrl_start + c[2]
    if ctrl_end > end_limit:
        return None
    cc_counts: Dict[int, int] = {}
    cc_acc = 0
    for i in range(ctrl_start, ctrl_end):
        cc_acc = (cc_acc + data[i]) & 127
        cc_counts[cc_acc] = cc_counts.get(cc_acc, 0) + 1

    cc0_cnt = cc_counts.get(0, 0)
    cc1_cnt = cc_counts.get(1, 0)
    cc7_cnt = cc_counts.get(7, 0)
    cc10_cnt = cc_counts.get(10, 0)
    cc32_cnt = cc_counts.get(32, 0)
    cc64_cnt = cc_counts.get(64, 0)
    cc65_cnt = cc_counts.get(65, 0)
    rpn_cnt = sum(cc_counts.get(k, 0) for k in (98, 99, 100, 101))
    special_ccs = {0, 1, 7, 10, 32, 64, 65, 98, 99, 100, 101}
    other_cc_cnt = sum(v for k, v in cc_counts.items() if k not in special_ccs)

    p = ctrl_end
    pw_hi_p = p; p += c[3]
    ch_pr_p = p; p += c[4]
    ky_pr_p = p; p += c[5]
    cc1_p = p; p += cc1_cnt
    cc7_p = p; p += cc7_cnt
    cc10_p = p; p += cc10_cnt
    cc64_p = p; p += cc64_cnt
    cc65_p = p; p += cc65_cnt
    note_p = p; p += c[0] + c[1] + c[5]
    von_p = p; p += c[0]
    voff_p = p; p += c[1]
    oth_p = p; p += other_cc_cnt
    pb_p = p; p += c[6] + cc0_cnt + cc32_cnt
    pw_lo_p = p; p += c[3]
    rpn_p = p; p += rpn_cnt
    tmp_p = p; p += tempo_cnt * 3
    if p != end_limit:
        return None

    # Pass 2: walk tracks & merge all events with exact global channel/delta accumulators
    op_p = op_start
    vlq_p = vlq_start
    ctrl_p = ctrl_start

    ch = 0
    ctrl_acc = 0
    pw_hi_acc = 0
    pw_lo_acc = 0
    ch_pr_acc = 0
    ky_pr_acc = 0
    cc0_acc = 0
    cc1_acc = 0
    cc7_acc = 0
    cc10_acc = 0
    cc32_acc = 0
    cc64_acc = 0
    cc65_acc = 0
    note_acc = 0
    von_acc = 0
    voff_acc = 0
    oth_acc = 0

    merged: List[Tuple[int, int, int, int, int, int]] = []
    seq_idx = 0
    max_tick = 0
    init_tempo = 500000
    saw_init_tempo = False

    for _tr in range(tracks):
        abs_tick = 0
        while True:
            op = data[op_p]; op_p += 1
            # Read VLQ delta
            dt = 0
            while True:
                b = data[vlq_p]; vlq_p += 1
                dt = (dt << 7) | (b & 0x7F)
                if (b & 0x80) == 0:
                    break
            abs_tick += dt
            if abs_tick > max_tick:
                max_tick = abs_tick
            if op == 7:
                break
            elif op == 23:
                t0, t1, t2 = data[tmp_p], data[tmp_p + 1], data[tmp_p + 2]
                tmp_p += 3
                us = (t0 << 16) | (t1 << 8) | t2
                if abs_tick == 0 and not saw_init_tempo:
                    init_tempo = us
                    saw_init_tempo = True
                merged.append((abs_tick, seq_idx, 0xFF, t0, t1, t2))
                seq_idx += 1
            else:
                ch ^= (op >> 4)
                cmd = op & 7
                if cmd == 0:  # Note On
                    note_acc = (note_acc + data[note_p]) & 127; note_p += 1
                    von_acc = (von_acc + data[von_p]) & 127; von_p += 1
                    merged.append((abs_tick, seq_idx, 0x90 | ch, note_acc, von_acc, 0))
                    seq_idx += 1
                elif cmd == 1:  # Note Off
                    note_acc = (note_acc + data[note_p]) & 127; note_p += 1
                    voff_acc = (voff_acc + data[voff_p]) & 127; voff_p += 1
                    merged.append((abs_tick, seq_idx, 0x80 | ch, note_acc, voff_acc, 0))
                    seq_idx += 1
                elif cmd == 2:  # Control Change
                    ctrl_acc = (ctrl_acc + data[ctrl_p]) & 127; ctrl_p += 1
                    cc = ctrl_acc
                    if cc == 0:
                        cc0_acc = (cc0_acc + data[pb_p]) & 127; pb_p += 1; val = cc0_acc
                    elif cc == 32:
                        cc32_acc = (cc32_acc + data[pb_p]) & 127; pb_p += 1; val = cc32_acc
                    elif cc == 1:
                        cc1_acc = (cc1_acc + data[cc1_p]) & 127; cc1_p += 1; val = cc1_acc
                    elif cc == 7:
                        cc7_acc = (cc7_acc + data[cc7_p]) & 127; cc7_p += 1; val = cc7_acc
                    elif cc == 10:
                        cc10_acc = (cc10_acc + data[cc10_p]) & 127; cc10_p += 1; val = cc10_acc
                    elif cc == 64:
                        cc64_acc = (cc64_acc + data[cc64_p]) & 127; cc64_p += 1; val = cc64_acc
                    elif cc == 65:
                        cc65_acc = (cc65_acc + data[cc65_p]) & 127; cc65_p += 1; val = cc65_acc
                    elif cc in (98, 99, 100, 101):
                        val = data[rpn_p]; rpn_p += 1
                    else:
                        oth_acc = (oth_acc + data[oth_p]) & 127; oth_p += 1; val = oth_acc
                    merged.append((abs_tick, seq_idx, 0xB0 | ch, cc, val, 0))
                    seq_idx += 1
                elif cmd == 3:  # Pitch Wheel
                    pw_hi_acc = (pw_hi_acc + data[pw_hi_p]) & 127; pw_hi_p += 1
                    pw_lo_acc = (pw_lo_acc + data[pw_lo_p]) & 127; pw_lo_p += 1
                    merged.append((abs_tick, seq_idx, 0xE0 | ch, pw_lo_acc, pw_hi_acc, 0))
                    seq_idx += 1
                elif cmd == 4:  # Channel Pressure
                    ch_pr_acc = (ch_pr_acc + data[ch_pr_p]) & 127; ch_pr_p += 1
                    merged.append((abs_tick, seq_idx, 0xD0 | ch, ch_pr_acc, 0, 0))
                    seq_idx += 1
                elif cmd == 5:  # Key Pressure
                    note_acc = (note_acc + data[note_p]) & 127; note_p += 1
                    ky_pr_acc = (ky_pr_acc + data[ky_pr_p]) & 127; ky_pr_p += 1
                    merged.append((abs_tick, seq_idx, 0xA0 | ch, note_acc, ky_pr_acc, 0))
                    seq_idx += 1
                elif cmd == 6:  # Program Change (RAW)
                    prog = data[pb_p]; pb_p += 1
                    merged.append((abs_tick, seq_idx, 0xC0 | ch, prog, 0, 0))
                    seq_idx += 1

    merged.sort(key=lambda e: (e[0], e[1]))
    out = bytearray(struct.pack("<HIHII", ppqn, len(merged), tempo_cnt, init_tempo, max_tick))
    prev_tick = 0
    for atick, _s, st, d1, d2, d3 in merged:
        out.extend(struct.pack("<IBBBB", atick - prev_tick, st & 0xFF, d1 & 0xFF, d2 & 0xFF, d3 & 0xFF))
        prev_tick = atick
    return bytes(out)


def decode_jagex_music_patch_flat(data: bytes) -> bytes:
    """Decode Jagex Build 578 MusicPatch (idx 15) into a flat 128 * 8B = 1024B RsPatchNote table:
    <HHBBBB per note: (sample_id, root_pitch_q8 | loop_bit15, vol, pan, decay_rel, flags[bit0=is_vorbis, bits1..7=excl+1])."""
    p = 0
    n = len(data)
    def r8():
        nonlocal p
        b = data[p]; p += 1; return b
    def rs8():
        b = r8()
        return b - 256 if b >= 128 else b
    def rvlq():
        v = 0
        while True:
            b = r8()
            v = (v << 7) | (b & 0x7F)
            if (b & 0x80) == 0:
                return v

    # 1. Exclusive class zones
    l1 = []
    while True:
        b = r8()
        if b == 0: break
        l1.append(b)
    v1 = [r8() - 1 for _ in range(len(l1) + 1)]

    # 2. Pan zones
    l2 = []
    while True:
        b = r8()
        if b == 0: break
        l2.append(b)
    v2 = [((rs8() + 16) << 2) & 0xFF for _ in range(len(l2) + 1)]

    # 3. Envelope zones
    l3 = []
    while True:
        b = r8()
        if b == 0: break
        l3.append(b)
    n_zones = len(l3) + 1
    env_idx = [0] * n_zones
    if n_zones > 1:
        env_idx[0] = 0
        env_idx[1] = 1
        cur = 1
        num_envs = 2
        for i in range(2, n_zones):
            b = r8()
            if b == 0:
                cur = num_envs
                num_envs += 1
            else:
                if b <= cur: b -= 1
                cur = b
            env_idx[i] = cur
    else:
        num_envs = n_zones

    # 4. Envelope lengths
    vol_env_lens = [0] * num_envs
    rel_env_lens = [0] * num_envs
    for i in range(num_envs):
        vol_env_lens[i] = r8()
        rel_env_lens[i] = r8()

    # 5. Global curves
    gvol_len = r8()
    gpan_len = r8()

    # 6. Sample zone run lengths (len(sz) + 1 zones covering all 128 notes!)
    sz = []
    while True:
        b = r8()
        if b == 0: break
        sz.append(b)
    sz_full = sz + [max(0, 128 - sum(sz))]

    # 7. Base pitch offsets (i16[128])
    pitch = [0] * 128
    acc = 0
    for i in range(128):
        acc = (acc + r8()) & 0xFF
        pitch[i] = acc
    acc = 0
    for i in range(128):
        acc = (acc + r8()) & 0xFF
        pitch[i] |= (acc << 8)

    # 8. Sample IDs per sample zone
    sample_raw = [0] * 128
    note_pos = 0
    for run in sz_full:
        sid = rvlq()
        for _ in range(run):
            if note_pos < 128:
                sample_raw[note_pos] = sid
                if sid > 0:
                    pitch[note_pos] = (pitch[note_pos] & 0x7FFF) | (((sid - 1) & 2) << 14)
            note_pos += 1

    # 9. Assign exclusive_class, pan, envelope to active notes
    excl = [-1] * 128
    pan = [64] * 128
    note_env = [0] * 128
    def apply_zones(runs, vals, dst):
        z = 0
        rem = runs[0] if runs else 128
        for i in range(128):
            if sample_raw[i] > 0:
                dst[i] = vals[z]
            rem -= 1
            if rem == 0 and z < len(runs):
                z += 1
                rem = runs[z] if z < len(runs) else 128
    apply_zones(l1, v1, excl)
    apply_zones(l2, v2, pan)
    apply_zones(l3, env_idx, note_env)

    # 10. Per-zone volumes
    vols = [0] * 128
    note_pos = 0
    for run in sz_full:
        if note_pos < 128 and sample_raw[note_pos] > 0:
            v = r8() + 1
            for k in range(run):
                if note_pos + k < 128:
                    vols[note_pos + k] = v
        note_pos += run

    # 11. Global patch volume
    global_vol = r8() + 1

    # 12. Envelope amplitudes
    for i in range(num_envs):
        for _ in range(vol_env_lens[i]): r8()
        for _ in range(max(0, rel_env_lens[i] - 1)): r8()
    gvol_amps = [r8() for _ in range(gvol_len)]
    gpan_amps = [rs8() for _ in range(gpan_len)]

    # 13. Envelope times
    for i in range(num_envs):
        for _ in range(rel_env_lens[i]): r8()
    for i in range(num_envs):
        for _ in range(max(0, vol_env_lens[i] - 1)): r8()

    if gvol_len > 0:
        gt = [r8()]
        acc = gt[0]
        for _ in range(gvol_len - 1):
            acc = (1 + acc + r8()) & 0xFF
            gt.append(acc)
        for i in range(128):
            if vols[i] > 0:
                # Piecewise linear gvol lookup
                val = gvol_amps[0]
                if i >= gt[-1]:
                    val = gvol_amps[-1]
                else:
                    for k in range(len(gt) - 1):
                        if gt[k] <= i < gt[k + 1]:
                            span = max(1, gt[k + 1] - gt[k])
                            val = gvol_amps[k] + ((gvol_amps[k + 1] - gvol_amps[k]) * (i - gt[k])) // span
                            break
                vols[i] = max(1, min(255, (val * vols[i] + 32) >> 6))

    if gpan_len > 0:
        gp = [r8()]
        acc = gp[0]
        for _ in range(gpan_len - 1):
            acc = (1 + acc + r8()) & 0xFF
            gp.append(acc)
        for i in range(128):
            if sample_raw[i] > 0:
                val = gpan_amps[0]
                if i >= gp[-1]:
                    val = gpan_amps[-1]
                else:
                    for k in range(len(gp) - 1):
                        if gp[k] <= i < gp[k + 1]:
                            span = max(1, gp[k + 1] - gp[k])
                            val = gpan_amps[k] + ((gpan_amps[k + 1] - gpan_amps[k]) * (i - gp[k])) // span
                            break
                pan[i] = max(0, min(128, pan[i] + (val << 1)))

    # 14. Decay / Release / Vibrato
    decay_rates = [r8() for _ in range(num_envs)]
    rel_rates = [48] * num_envs
    for i in range(num_envs):
        if vol_env_lens[i] > 0: r8()
        if rel_env_lens[i] > 0: rel_rates[i] = r8()
        if decay_rates[i] > 0: r8()
    vib_rates = [r8() for _ in range(num_envs)]
    vib_depths = [r8() if vib_rates[i] > 0 else 0 for i in range(num_envs)]
    for i in range(num_envs):
        if vib_depths[i] > 0: r8()

    # Emit flat 128 * 8B RsPatchNote table
    out = bytearray()
    for i in range(128):
        sid = sample_raw[i]
        if sid <= 0:
            out.extend(b"\x00" * 8)
            continue
        raw = sid - 1
        is_vorb = 1 if (raw & 1) else 0
        smp_id = raw >> 2
        v_eff = max(1, min(255, (vols[i] * global_vol) >> 3))
        ei = note_env[i]
        d_nib = min(15, decay_rates[ei] >> 4)
        r_nib = min(15, rel_rates[ei] >> 4)
        ex_bits = (excl[i] + 1) & 0x7F if excl[i] >= 0 else 0
        fl = is_vorb | (ex_bits << 1)
        out.extend(struct.pack("<HHBBBB", smp_id & 0xFFFF, pitch[i] & 0xFFFF, v_eff & 0xFF, pan[i] & 0xFF, (d_nib | (r_nib << 4)) & 0xFF, fl & 0xFF))
    return bytes(out)


def pack_build578_audio(pak: RpakBuilder, cache_dir: str, quiet: bool = False) -> Tuple[int, int, int, int, int]:
    """Packs ALL authentic Build 578 audio into core.rpak:
    - RPAK_TYPE_AUDIO_SFX    (36, id=0): indexed catalog of all 8,360 idx 4 Synth SFX
    - RPAK_TYPE_AUDIO_MUSIC  (37, id=gid): all 726 idx 6 flat sorted MIDI music tracks
    - RPAK_TYPE_AUDIO_JINGLE (38, id=gid): all 409 idx 11 flat sorted MIDI jingles
    - RPAK_TYPE_AUDIO_PATCH  (39, id=0): flat 280 * 1024B decoded idx 15 SoundBank patch table
    - RPAK_TYPE_AUDIO_VORBIS (40, id=gid): gid=0 shared setup header + all 553 idx 14 Vorbis samples
    - RPAK_TYPE_AUDIO_ENUMS  (41, id=0): idx 17 Enum 1345 (names) + Enum 1351 (idx 6 archive IDs)."""
    n_sfx = n_mus = n_jng = n_pat = n_vrb = 0

    # 1. RPAK_TYPE_AUDIO_SFX (36, id=0): compact indexed catalog (<II + offsets[max_id+2] + raw blobs)
    d4 = os.path.join(cache_dir, "4")
    if os.path.isdir(d4):
        sfx_map: Dict[int, bytes] = {}
        for fn in os.listdir(d4):
            if fn.endswith(".dat") and fn[:-4].isdigit():
                sid = int(fn[:-4])
                try:
                    sfx_map[sid] = js5_decompress(open(os.path.join(d4, fn), "rb").read())
                except Exception:
                    pass
        if sfx_map:
            max_sid = max(sfx_map.keys())
            offs = [0] * (max_sid + 2)
            blob = bytearray()
            for sid in range(max_sid + 1):
                offs[sid] = len(blob)
                b = sfx_map.get(sid)
                if b:
                    blob.extend(b)
            offs[max_sid + 1] = len(blob)
            sfx_chunk = struct.pack("<II", max_sid + 1, len(sfx_map)) + struct.pack(f"<{len(offs)}I", *offs) + bytes(blob)
            pak.put_chunk_replace(RPAK_TYPE_AUDIO_SFX, 0, sfx_chunk, "audio_sfx_idx4")
            n_sfx = len(sfx_map)

    # 2. RPAK_TYPE_AUDIO_MUSIC (37, id=gid): all 726 idx 6 MIDI tracks
    d6 = os.path.join(cache_dir, "6")
    if os.path.isdir(d6):
        for fn in sorted(os.listdir(d6)):
            if fn.endswith(".dat") and fn[:-4].isdigit():
                gid = int(fn[:-4])
                try:
                    raw = js5_decompress(open(os.path.join(d6, fn), "rb").read())
                    flat = decode_jagex_music_track_flat(raw)
                    if flat:
                        pak.put_chunk_replace(RPAK_TYPE_AUDIO_MUSIC, gid, flat, f"music_{gid}")
                        n_mus += 1
                except Exception:
                    pass

    # 3. RPAK_TYPE_AUDIO_JINGLE (38, id=gid): all 409 idx 11 MIDI jingles
    d11 = os.path.join(cache_dir, "11")
    if os.path.isdir(d11):
        for fn in sorted(os.listdir(d11)):
            if fn.endswith(".dat") and fn[:-4].isdigit():
                gid = int(fn[:-4])
                try:
                    raw = js5_decompress(open(os.path.join(d11, fn), "rb").read())
                    flat = decode_jagex_music_track_flat(raw)
                    if flat:
                        pak.put_chunk_replace(RPAK_TYPE_AUDIO_JINGLE, gid, flat, f"jingle_{gid}")
                        n_jng += 1
                except Exception:
                    pass

    # 4. RPAK_TYPE_AUDIO_PATCH (39, id=0): flat 280 * 1024B SoundBank table (present mask + 280 tables)
    d15 = os.path.join(cache_dir, "15")
    if os.path.isdir(d15):
        max_pid = 280
        present = bytearray(max_pid)
        tables = bytearray(max_pid * 1024)
        for fn in os.listdir(d15):
            if fn.endswith(".dat") and fn[:-4].isdigit():
                pid = int(fn[:-4])
                if 0 <= pid < max_pid:
                    try:
                        raw = js5_decompress(open(os.path.join(d15, fn), "rb").read())
                        ft = decode_jagex_music_patch_flat(raw)
                        if len(ft) == 1024:
                            tables[pid * 1024:(pid + 1) * 1024] = ft
                            present[pid] = 1
                            n_pat += 1
                    except Exception:
                        pass
        if n_pat > 0:
            pat_chunk = struct.pack("<II", max_pid, n_pat) + bytes(present) + bytes(tables)
            pak.put_chunk_replace(RPAK_TYPE_AUDIO_PATCH, 0, pat_chunk, "audio_patch_idx15")

    # 5. RPAK_TYPE_AUDIO_VORBIS (40, id=gid): transcode all 553 idx 14 Vorbis samples to IADP 4-bit IMA-ADPCM via Sapphire std/audio/vorbis.asm
    d14 = os.path.join(cache_dir, "14")
    if os.path.isdir(d14):
        g0_path = os.path.join(d14, "0.dat")
        adpcm_bin = None
        for cand in ("build/aapcs64/idx14-adpcm", "build/sysv_x64/idx14-adpcm", "build/darwin_a64/idx14-adpcm"):
            if os.path.isfile(cand) and os.access(cand, os.X_OK):
                adpcm_bin = cand
                break
        if adpcm_bin and os.path.exists(g0_path):
            import subprocess, tempfile
            g0_raw = js5_decompress(open(g0_path, "rb").read())
            entries = []
            for fn in sorted(os.listdir(d14)):
                if fn.endswith(".dat") and fn[:-4].isdigit():
                    gid = int(fn[:-4])
                    if gid == 0:
                        continue
                    try:
                        entries.append((gid, js5_decompress(open(os.path.join(d14, fn), "rb").read())))
                    except Exception:
                        pass
            with tempfile.TemporaryDirectory() as td:
                in_p = os.path.join(td, "in.bin")
                out_p = os.path.join(td, "out.bin")
                with open(in_p, "wb") as f:
                    f.write(struct.pack("<I", len(g0_raw)))
                    f.write(g0_raw)
                    f.write(struct.pack("<I", len(entries)))
                    for gid, raw in entries:
                        f.write(struct.pack("<II", gid, len(raw)))
                        f.write(raw)
                subprocess.run([adpcm_bin, in_p, out_p], check=True)
                ob = open(out_p, "rb").read()
                op = 4
                ocnt = struct.unpack_from("<I", ob, 0)[0]
                for _ in range(ocnt):
                    gid, ilen = struct.unpack_from("<II", ob, op); op += 8
                    iblob = ob[op:op + ilen]; op += ilen
                    if ilen >= 24:
                        pak.put_chunk_replace(RPAK_TYPE_AUDIO_VORBIS, gid, iblob, f"vorbis_iadp_{gid}")
                        n_vrb += 1
        else:
            for fn in sorted(os.listdir(d14)):
                if fn.endswith(".dat") and fn[:-4].isdigit():
                    gid = int(fn[:-4])
                    try:
                        raw = js5_decompress(open(os.path.join(d14, fn), "rb").read())
                        pak.put_chunk_replace(RPAK_TYPE_AUDIO_VORBIS, gid, raw, f"vorbis_{gid}")
                        n_vrb += 1
                    except Exception:
                        pass

    # 6. RPAK_TYPE_AUDIO_ENUMS (41, id=0): idx 17 Enums 1345 (track names) + 1351 (idx 6 archive IDs)
    ref17_p = os.path.join(cache_dir, "255", "17.dat")
    if os.path.exists(ref17_p):
        try:
            _, _, fids17 = parse_ref_table(js5_decompress(open(ref17_p, "rb").read()))
            def load_enum(eid: int) -> Dict[int, object]:
                aid, fid = eid >> 8, eid & 0xFF
                ap = os.path.join(cache_dir, "17", f"{aid}.dat")
                if not os.path.exists(ap) or aid not in fids17:
                    return {}
                files = unpack_js5_archive(js5_decompress(open(ap, "rb").read()), fids17[aid])
                eb = files.get(fid)
                if not eb:
                    return {}
                ep = 0
                res: Dict[int, object] = {}
                while ep < len(eb):
                    op = eb[ep]; ep += 1
                    if op == 0: break
                    elif op in (1, 2): ep += 1
                    elif op == 3:
                        while ep < len(eb) and eb[ep] != 0: ep += 1
                        ep += 1
                    elif op == 4: ep += 4
                    elif op == 5:
                        cnt = (eb[ep] << 8) | eb[ep + 1]; ep += 2
                        for _ in range(cnt):
                            k = struct.unpack_from(">i", eb, ep)[0]; ep += 4
                            s0 = ep
                            while ep < len(eb) and eb[ep] != 0: ep += 1
                            res[k] = eb[s0:ep].decode("latin1", errors="ignore")
                            ep += 1
                    elif op == 6:
                        cnt = (eb[ep] << 8) | eb[ep + 1]; ep += 2
                        for _ in range(cnt):
                            k, v = struct.unpack_from(">ii", eb, ep); ep += 8
                            res[k] = v
                    else:
                        break
                return res
            names_e = load_enum(1345)
            ids_e = load_enum(1351)
            recs = []
            for slot_id in sorted(ids_e.keys()):
                aid = int(ids_e[slot_id])
                nm = str(names_e.get(slot_id, f"Track {aid}"))
                nm_b = nm.encode("latin1", errors="ignore")[:31].ljust(32, b"\x00")
                recs.append(struct.pack("<HH32s", slot_id & 0xFFFF, aid & 0xFFFF, nm_b))
            if recs:
                pak.put_chunk_replace(RPAK_TYPE_AUDIO_ENUMS, 0, struct.pack("<I", len(recs)) + b"".join(recs), "audio_music_enums")
        except Exception:
            pass

    if not quiet:
        print(f"[ok] packed Build 578 audio: sfx={n_sfx}, music={n_mus}, jingles={n_jng}, patches={n_pat}, vorbis={n_vrb}")
    return n_sfx, n_mus, n_jng, n_pat, n_vrb


def augment_rpak(base_rpak_path: str, cache_dir: str, out_path: str) -> None:
    """Preserves all existing decrypted regions/models/sprites from base_rpak_path and merges in
    all 350 Build 578 IdentiKit models + VSKINs + RPAK_TYPE_IDK(34) + all Interface 744 Login Screen sprites."""
    t0 = time.monotonic()
    base_data = open(base_rpak_path, "rb").read()
    magic, ver, flags, count, toc_off, total_bytes, _tick, _root = struct.unpack_from("<IHHIIQQ32s", base_data, 0)
    if magic != RPAK_MAGIC or total_bytes != len(base_data):
        raise ValueError(f"invalid base .rpak header in {base_rpak_path}")

    pak = RpakBuilder()
    for i in range(count):
        ctype, _cflags, cid, data_off, comp_sz, raw_sz, c32, _r0, nhash, _r1 = struct.unpack_from(
            "<HHIQIIIIQQ", base_data, toc_off + i * RPAK_TOC_ENTRY_SIZE
        )
        comp = base_data[data_off : data_off + comp_sz]
        pak.add_precompressed_chunk(ctype, cid, raw_sz, comp, c32, nhash)

    # 1. Pack all 350 Build 578 IdentiKits + RPAK_TYPE_IDK(34)
    idk_blob, extra_models, extra_vskin, extra_heads = build_identikit_assets(cache_dir)
    mat_hsl, mat_low_detail, _mat_alpha = load_materials(cache_dir)
    raw_model_cache: Dict[int, Optional[bytes]] = {}

    def get_raw_m(mid: int) -> Optional[bytes]:
        if mid not in raw_model_cache:
            mp = os.path.join(cache_dir, "7", f"{mid}.dat")
            raw_model_cache[mid] = js5_decompress(open(mp, "rb").read()) if os.path.exists(mp) else None
        return raw_model_cache[mid]

    packed_idk_models = 0
    for vid, spec in sorted(extra_models.items()):
        base_mids, recol_t, retex_t, mirror, scale_t, offset_t, z_mirror = spec
        decoded_parts = []
        for mid in base_mids:
            rm = get_raw_m(mid)
            if rm is None:
                continue
            part = decode_model_parts(
                rm, recolors=recol_t, retex=retex_t, mat_hsl=mat_hsl, mat_low_detail=mat_low_detail,
                mirror=mirror, scale=scale_t, offset=offset_t, z_mirror=z_mirror,
            )
            if part is not None:
                if mid in extra_heads or mid in IDENTIKIT_HEAD_MODEL_IDS:
                    enhance_head_eyes(*part)
                decoded_parts.append(part)
        if not decoded_parts:
            continue
        if len(decoded_parts) > 1:
            vx, vy, vz, fa, fb, fc_arr, face_argb, vgroups = merge_model_parts(decoded_parts)
        else:
            vx, vy, vz, fa, fb, fc_arr, face_argb, vgroups = decoded_parts[0]
        mblob = pack_model_parts(vid, vx, vy, vz, fa, fb, fc_arr, face_argb)
        pak.put_chunk_replace(RPAK_TYPE_MODEL, vid, mblob, f"idk_model_{vid}")
        if vid in extra_vskin:
            vblob = pack_vskin_chunk(vgroups)
            pak.put_chunk_replace(RPAK_TYPE_VSKIN, vid, vblob, f"idk_vskin_{vid}")
        packed_idk_models += 1

    if idk_blob:
        pak.put_chunk_replace(RPAK_TYPE_IDK, 0, idk_blob, "identikit_catalog")

    # 1b. Repack default merged player (900001) + ALL WORLD_NPC_IDS (including Combat Dummies 4474/7891, Nemarti 1861, and fixed eyes!)
    extra_npc_models: Dict[int, tuple] = {
        MERGED_PLAYER_MODEL_ID: (PLAYER_PART_IDS, (), (), False, (128, 128, 128), (0, 0, 0), False),
    }
    npc_def_records: List[bytes] = []
    ref18_p = os.path.join(cache_dir, "255", "18.dat")
    if os.path.exists(ref18_p):
        _, _, fids18 = parse_ref_table(js5_decompress(open(ref18_p, "rb").read()))
        arch18_cache: Dict[int, Dict[int, bytes]] = {}
        for nid in sorted(set(WORLD_NPC_IDS)):
            arch_id, fid = nid >> 7, nid & 0x7F
            if arch_id not in fids18 or fid not in fids18[arch_id]:
                continue
            if arch_id not in arch18_cache:
                ap = os.path.join(cache_dir, "18", f"{arch_id}.dat")
                if not os.path.exists(ap):
                    continue
                arch18_cache[arch_id] = unpack_js5_archive(js5_decompress(open(ap, "rb").read()), fids18[arch_id])
            nbuf = arch18_cache[arch_id].get(fid)
            if not nbuf:
                continue
            nd = parse_npc_def(nid, nbuf)
            mids = tuple(nd["models"])
            if not mids:
                continue
            vid_npc = NPC_MODEL_ID_BASE + nid
            sx = max(32, min(255, int(nd.get("width_scale", 128))))
            sy = max(32, min(255, int(nd.get("height_scale", 128))))
            extra_npc_models[vid_npc] = (mids, tuple(nd["recol"]), tuple(nd["retex"]), False, (sx, sy, sx), (0, 0, 0), False)
            acts = nd["actions"]
            nflags = 0
            act0 = ""
            for a in acts:
                al = a.lower()
                if not act0 and a:
                    act0 = a
                if al == "attack": nflags |= 1
                elif al == "talk-to": nflags |= 2
                elif al == "trade": nflags |= 4
                elif al == "bank": nflags |= 8
                elif al == "shear": nflags |= 16
            if nd["combat_level"] > 0 and (nflags & 1) == 0 and any(a.lower() == "attack" for a in acts):
                nflags |= 1
            name_b = nd["name"].encode("latin1", errors="ignore")[:27].ljust(28, b"\x00")
            act0_b = act0.encode("latin1", errors="ignore")[:15].ljust(16, b"\x00")
            sa_id, wa_id, aa_id, da_id = NPC_ANIM_PROFILES.get(nid, (0, 0, 0, 0))
            anim_pk = (sa_id & 0xFFFF) | ((wa_id & 0xFFFF) << 16)
            anim_cb = (aa_id & 0xFFFF) | ((da_id & 0xFFFF) << 16)
            npc_def_records.append(struct.pack(
                "<HHBBBBII28s16sI",
                nid & 0xFFFF, nd["combat_level"] & 0xFFFF, max(1, min(8, int(nd["size"]))),
                nflags & 0xFF, sx & 0xFF, sy & 0xFF, vid_npc, anim_pk, name_b, act0_b, anim_cb,
            ))
    for vid, spec in sorted(extra_npc_models.items()):
        base_mids, recol_t, retex_t, mirror, scale_t, offset_t, z_mirror = spec
        decoded_parts = []
        for mid in base_mids:
            rm = get_raw_m(mid)
            if rm is None:
                continue
            part = decode_model_parts(
                rm, recolors=recol_t, retex=retex_t, mat_hsl=mat_hsl, mat_low_detail=mat_low_detail,
                mirror=mirror, scale=scale_t, offset=offset_t, z_mirror=z_mirror,
            )
            if part is not None:
                if mid in extra_heads or mid in IDENTIKIT_HEAD_MODEL_IDS or vid >= NPC_MODEL_ID_BASE:
                    enhance_head_eyes(*part)
                decoded_parts.append(part)
        if not decoded_parts:
            continue
        if len(decoded_parts) > 1:
            vx, vy, vz, fa, fb, fc_arr, face_argb, vgroups = merge_model_parts(decoded_parts)
        else:
            vx, vy, vz, fa, fb, fc_arr, face_argb, vgroups = decoded_parts[0]
        if vid >= NPC_MODEL_ID_BASE and (len(vx) > LOC_ANIM_MAX_VERTS or len(fa) > 2048):
            for wstep in range(4, 33):
                buckets = {}
                vmap = [0] * len(vx)
                for vi in range(len(vx)):
                    key = (vx[vi] // wstep, vy[vi] // wstep, vz[vi] // wstep, vgroups[vi])
                    ent = buckets.get(key)
                    if ent is None:
                        idx_b = len(buckets)
                        buckets[key] = [idx_b, vx[vi], vy[vi], vz[vi], 1, vgroups[vi]]
                        vmap[vi] = idx_b
                    else:
                        ent[1] += vx[vi]; ent[2] += vy[vi]; ent[3] += vz[vi]; ent[4] += 1
                        vmap[vi] = ent[0]
                if len(buckets) > LOC_ANIM_MAX_VERTS:
                    continue
                nfa, nfb, nfc, nargb = [], [], [], []
                for ai, bi, ci, co in zip(fa, fb, fc_arr, face_argb):
                    na, nb, nc = vmap[ai], vmap[bi], vmap[ci]
                    if na != nb and nb != nc and nc != na:
                        nfa.append(na); nfb.append(nb); nfc.append(nc); nargb.append(co)
                if len(nfa) <= 2048:
                    nb_cnt = len(buckets)
                    nvx, nvy, nvz, nvg = [0]*nb_cnt, [0]*nb_cnt, [0]*nb_cnt, [255]*nb_cnt
                    for idx_b, sx_b, sy_b, sz_b, cnt_b, sk_b in buckets.values():
                        nvx[idx_b] = round(sx_b / cnt_b); nvy[idx_b] = round(sy_b / cnt_b); nvz[idx_b] = round(sz_b / cnt_b); nvg[idx_b] = sk_b
                    vx, vy, vz, fa, fb, fc_arr, face_argb, vgroups = nvx, nvy, nvz, nfa, nfb, nfc, nargb, nvg
                    break
        mblob = pack_model_parts(vid, vx, vy, vz, fa, fb, fc_arr, face_argb)
        pak.put_chunk_replace(RPAK_TYPE_MODEL, vid, mblob, f"npc_model_{vid}")
        if len(vx) <= LOC_ANIM_MAX_VERTS and sum(1 for g in vgroups if 0 <= g <= 254) > 0:
            pak.put_chunk_replace(RPAK_TYPE_VSKIN, vid, pack_vskin_chunk(vgroups), f"npc_vskin_{vid}")
    if npc_def_records:
        pak.put_chunk_replace(RPAK_TYPE_NPC_DEFS, 0, struct.pack("<I", len(npc_def_records)) + b"".join(npc_def_records), "npc_defs")

    # 1c. Pack ALL WORLD_ITEM_IDS (352 Build 578 items: inv 3D models, male/female worn models + vskins, and RPAK_TYPE_ITEM_DEFS)
    packed_items = 0
    ref19_p = os.path.join(cache_dir, "255", "19.dat")
    if os.path.exists(ref19_p):
        _, _, fids19 = parse_ref_table(js5_decompress(open(ref19_p, "rb").read()))
        arch19_cache: Dict[int, Dict[int, bytes]] = {}
        item_def_records: List[bytes] = []
        extra_item_models: Dict[int, tuple] = {}
        for iid in sorted(set(WORLD_ITEM_IDS)):
            arch_id, fid = iid >> 8, iid & 0xFF
            if arch_id not in fids19 or fid not in fids19[arch_id]:
                continue
            if arch_id not in arch19_cache:
                ap = os.path.join(cache_dir, "19", f"{arch_id}.dat")
                if not os.path.exists(ap):
                    continue
                arch19_cache[arch_id] = unpack_js5_archive(js5_decompress(open(ap, "rb").read()), fids19[arch_id])
            ibuf = arch19_cache[arch_id].get(fid)
            if not ibuf:
                continue
            od = parse_obj_def(iid, ibuf)
            imid = int(od.get("inv_model", 0))
            if iid == 995:
                imid = 2488
            if imid <= 0:
                continue
            vid_item = ITEM_MODEL_ID_BASE + iid
            recol_t = tuple(od.get("recol", ()))
            retex_t = tuple(od.get("retex", ()))
            extra_item_models[vid_item] = ((imid,), recol_t, retex_t)
            mw1 = int(od.get("male_wear1", 0))
            mw2 = int(od.get("male_wear2", 0))
            if mw1 > 0:
                mparts = (mw1, mw2) if mw2 > 0 else (mw1,)
                extra_item_models[WORN_MALE_MODEL_BASE + iid] = (mparts, recol_t, retex_t)
            fw1 = int(od.get("female_wear1", 0))
            fw2 = int(od.get("female_wear2", 0))
            if fw1 > 0 and (fw1 != mw1 or fw2 != mw2):
                fparts = (fw1, fw2) if fw2 > 0 else (fw1,)
                extra_item_models[WORN_FEMALE_MODEL_BASE + iid] = (fparts, recol_t, retex_t)
            iflags = (1 if od.get("stackable") else 0) | (2 if od.get("members") else 0)
            xan_b = (int(od.get("xan2d", 0)) >> 3) & 0xFF
            yan_b = (int(od.get("yan2d", 0)) >> 3) & 0xFF
            zan_b = (int(od.get("zan2d", 0)) >> 3) & 0xFF
            name_b = od["name"].encode("latin1", errors="ignore")[:27].ljust(28, b"\x00")
            exam_b = f"It's {od['name']}.".encode("latin1", errors="ignore")[:19].ljust(20, b"\x00")
            item_def_records.append(struct.pack(
                "<IIIBBBB28s20s",
                iid & 0xFFFFFFFF, vid_item, max(0, int(od.get("value", 1))) & 0xFFFFFFFF,
                iflags & 0xFF, xan_b, yan_b, zan_b, name_b, exam_b,
            ))
        for vid, (base_mids, recol_t, retex_t) in sorted(extra_item_models.items()):
            decoded_parts = []
            for mid in base_mids:
                rm = get_raw_m(mid)
                if rm is None:
                    continue
                part = decode_model_parts(rm, recolors=recol_t, retex=retex_t, mat_hsl=mat_hsl, mat_low_detail=mat_low_detail)
                if part is not None:
                    decoded_parts.append(part)
            if not decoded_parts:
                continue
            if len(decoded_parts) > 1:
                vx, vy, vz, fa, fb, fc_arr, face_argb, vgroups = merge_model_parts(decoded_parts)
            else:
                vx, vy, vz, fa, fb, fc_arr, face_argb, vgroups = decoded_parts[0]
            mblob = pack_model_parts(vid, vx, vy, vz, fa, fb, fc_arr, face_argb)
            pak.put_chunk_replace(RPAK_TYPE_MODEL, vid, mblob, f"item_model_{vid}")
            if vid >= WORN_MALE_MODEL_BASE and len(vx) <= LOC_ANIM_MAX_VERTS and sum(1 for g in vgroups if 0 <= g <= 254) > 0:
                pak.put_chunk_replace(RPAK_TYPE_VSKIN, vid, pack_vskin_chunk(vgroups), f"item_vskin_{vid}")
        if item_def_records:
            pak.put_chunk_replace(RPAK_TYPE_ITEM_DEFS, 0, struct.pack("<I", len(item_def_records)) + b"".join(item_def_records), "item_defs")
            packed_items = len(item_def_records)

    # 2. Pack all 22 authentic Build 578 Interface 744 Login Screen sprites
    packed_login_sprites = 0
    for sid, frame_idx in LOGIN_744_SPRITES:
        sp_path = os.path.join(cache_dir, "8", f"{sid}.dat")
        if not os.path.exists(sp_path):
            continue
        sblob = decode_sprite_chunk(js5_decompress(open(sp_path, "rb").read()), frame_idx)
        if sblob is not None:
            pak.put_chunk_replace(RPAK_TYPE_SPRITE, (sid << 8) | frame_idx, sblob, f"sprite_{sid}_{frame_idx}")
            packed_login_sprites += 1

    # 3. Pack ALL authentic Build 578 Audio (idx 4 SFX, idx 6 Music, idx 11 Jingles, idx 14 Vorbis, idx 15 Patches, idx 17 Enums)
    a_sfx, a_mus, a_jng, a_pat, a_vrb = pack_build578_audio(pak, cache_dir, quiet=False)

    archive = pak.build()
    _atomic_write_bytes(out_path, archive)
    elapsed = time.monotonic() - t0
    print(
        f"[ok] augmented {out_path} ({len(archive):,} bytes) from {base_rpak_path} in {elapsed:.2f}s | "
        f"idk_models={packed_idk_models}, items={packed_items}, login744_sprites={packed_login_sprites}, "
        f"audio=(sfx={a_sfx}, music={a_mus}, jingles={a_jng}, patches={a_pat}, vorbis={a_vrb})"
    )


def convert_cache(
    cache_dir: str,
    xteas_path: str,
    out_path: str,
    region_ids: Sequence[int],
    emit_kahlua_path: Optional[str] = None,
    jobs: int = 1,
) -> None:
    t0 = time.monotonic()
    xteas = _load_xteas(xteas_path)
    ref5 = js5_decompress(open(os.path.join(cache_dir, "255", "5.dat"), "rb").read())
    _, names5, _ = parse_ref_table(ref5)

    links_by_region = solve_global_region_links(cache_dir, names5, xteas, region_ids, jobs=jobs, quiet=False)
    pak = RpakBuilder()
    kahlua_summaries, packed_models, skipped_models, _n_loc_anims = _pack_regions_and_scenery(
        cache_dir, xteas, names5, region_ids, pak,
        include_core_assets=True, jobs=jobs, quiet=False,
        links_by_region=links_by_region,
    )

    archive = pak.build()
    _atomic_write_bytes(out_path, archive)

    if emit_kahlua_path:
        emit_kahlua_scaffold(emit_kahlua_path, kahlua_summaries)

    elapsed = time.monotonic() - t0
    counts = pak.chunk_counts_by_type()
    print(f"[ok] wrote {out_path} ({len(archive):,} bytes) in {elapsed:.2f}s")
    print(f"[ok] total chunks: {sum(counts.values())} | models={packed_models} (skipped={skipped_models})")
    type_names = {
        RPAK_TYPE_PALETTE: "PALETTE(20)",
        RPAK_TYPE_REGION_MAP: "REGION_MAP(21)",
        RPAK_TYPE_REGION_COLL: "REGION_COLL(22)",
        RPAK_TYPE_REGION_LOCS: "REGION_LOCS(23)",
        RPAK_TYPE_MODEL: "MODEL(24)",
        RPAK_TYPE_SPRITE: "SPRITE(25)",
        RPAK_TYPE_FONT: "FONT(26)",
        RPAK_TYPE_LOC_DEFS: "LOC_DEFS(27)",
        RPAK_TYPE_ANIM: "ANIM(28)",
        RPAK_TYPE_ANIM_BASE: "ANIM_BASE(29)",
        RPAK_TYPE_VSKIN: "VSKIN(30)",
        RPAK_TYPE_LOC_ANIMS: "LOC_ANIMS(31)",
        RPAK_TYPE_NPC_DEFS: "NPC_DEFS(32)",
        RPAK_TYPE_ITEM_DEFS: "ITEM_DEFS(33)",
        RPAK_TYPE_IDK: "IDK(34)",
        RPAK_TYPE_REGION_LINKS: "REGION_LINKS(35)",
    }
    for t in sorted(counts.keys()):
        print(f"     {type_names.get(t, str(t)):16s}: {counts[t]}")
    if emit_kahlua_path:
        print(f"[ok] emitted Kahlua scaffold -> {emit_kahlua_path}")


# ---- Sharded World-All Builder (core.rpak + zone_<zx>_<zy>.rpak + incremental manifest.toml) ----

_SCRIPT_SHA256_CACHE: Optional[str] = None


def _script_sha256() -> str:
    global _SCRIPT_SHA256_CACHE
    if _SCRIPT_SHA256_CACHE is None:
        h = hashlib.sha256()
        with open(os.path.abspath(__file__), "rb") as f:
            for chunk in iter(lambda: f.read(65536), b""):
                h.update(chunk)
        _SCRIPT_SHA256_CACHE = h.hexdigest()
    return _SCRIPT_SHA256_CACHE


def _atomic_write_bytes(out_path: str, data: bytes) -> None:
    parent = os.path.dirname(os.path.abspath(out_path))
    if parent:
        os.makedirs(parent, exist_ok=True)
    tmp_path = f"{out_path}.tmp.{os.getpid()}"
    try:
        with open(tmp_path, "wb") as f:
            f.write(data)
        os.replace(tmp_path, out_path)
    except BaseException:
        if os.path.exists(tmp_path):
            try:
                os.unlink(tmp_path)
            except OSError:
                pass
        raise


def _file_stat_sig(path: str) -> str:
    if not os.path.exists(path):
        return "missing"
    st = os.stat(path)
    return f"{st.st_size}:{st.st_mtime_ns}"


def _compute_core_input_digest(cache_dir: str) -> str:
    h = hashlib.sha256()
    h.update(f"{PIPELINE_SCHEMA_VER}|core|script={_script_sha256()}\n".encode("utf-8"))
    for rel in (
        "255/2.dat", "2/1.dat", "2/3.dat", "2/4.dat", "26/0.dat",
        "255/20.dat", "255/0.dat", "255/7.dat", "255/8.dat",
        "255/13.dat", "255/18.dat", "255/19.dat",
    ):
        h.update(f"{rel}={_file_stat_sig(os.path.join(cache_dir, rel))}\n".encode("utf-8"))
    h.update(f"core_models={CORE_MODEL_IDS}|identikit={IDENTIKIT_SINGLE_MODEL_IDS}|anims={BUILD578_ANIM_SPECS}\n".encode("utf-8"))
    return h.hexdigest()


def _compute_shard_input_digest(
    cache_dir: str,
    names5: Dict[int, int],
    xteas: Dict[int, List[int]],
    zx: int,
    zy: int,
    region_ids: Sequence[int],
    xteas_sig: str = "",
) -> str:
    h = hashlib.sha256()
    h.update(f"{PIPELINE_SCHEMA_VER}|zone_{zx}_{zy}|script={_script_sha256()}|xteas={xteas_sig}\n".encode("utf-8"))
    for rel in ("255/5.dat", "255/16.dat", "26/0.dat", "255/20.dat", "255/0.dat"):
        h.update(f"{rel}={_file_stat_sig(os.path.join(cache_dir, rel))}\n".encode("utf-8"))
    for rid in sorted(region_ids):
        rx, ry = rid >> 8, rid & 255
        m_aid = names5.get(rs578_djb2(f"m{rx}_{ry}"))
        l_aid = names5.get(rs578_djb2(f"l{rx}_{ry}"))
        m_sig = _file_stat_sig(os.path.join(cache_dir, "5", f"{m_aid}.dat")) if m_aid is not None else "none"
        l_sig = _file_stat_sig(os.path.join(cache_dir, "5", f"{l_aid}.dat")) if l_aid is not None else "none"
        key = xteas.get(rid)
        h.update(f"r={rid}|m={m_sig}|l={l_sig}|k={key}\n".encode("utf-8"))
    return h.hexdigest()


def build_core_rpak(cache_dir: str, out_path: str) -> Tuple[int, int, str]:
    """Build core.rpak containing shared palette, core/identikit models, sprites, fonts, core anims."""
    pak = RpakBuilder()
    _pack_regions_and_scenery(
        cache_dir, {}, {}, (), pak,
        include_core_assets=True, jobs=1, quiet=True,
    )
    archive = pak.build()
    _atomic_write_bytes(out_path, archive)
    counts = pak.chunk_counts_by_type()
    return sum(counts.values()), len(archive), archive[32:64].hex()


def _worker_build_shard(
    args: Tuple[str, str, int, int, List[int], str, str, Dict[int, List[Tuple[int, int, int, int, int, int, int, int, int]]]],
) -> Dict[str, Any]:
    """Top-level picklable worker: build a single zone_<zx>_<zy>.rpak shard."""
    cache_dir, xteas_path, zx, zy, region_ids, out_path, input_digest, shard_links = args
    xteas = _load_xteas(xteas_path)
    ref5 = js5_decompress(open(os.path.join(cache_dir, "255", "5.dat"), "rb").read())
    _, names5, _ = parse_ref_table(ref5)

    synth_base = 0x1000000 | ((zx & 0xF) << 20) | ((zy & 0x1F) << 15)
    pak = RpakBuilder()
    _kahlua, packed_models, _skipped, packed_loc_anims = _pack_regions_and_scenery(
        cache_dir, xteas, names5, region_ids, pak,
        include_core_assets=False, jobs=1, quiet=True,
        links_by_region=shard_links, synth_base=synth_base,
    )
    archive = pak.build()
    _atomic_write_bytes(out_path, archive)
    counts = pak.chunk_counts_by_type()
    return {
        "name": f"zone_{zx}_{zy}",
        "file": os.path.basename(out_path),
        "zx": zx,
        "zy": zy,
        "regions": sorted(region_ids),
        "chunks": sum(counts.values()),
        "models": packed_models,
        "loc_anims": packed_loc_anims,
        "links": sum(len(v) for v in shard_links.values()),
        "bytes": len(archive),
        "input_digest": input_digest,
        "blake3": archive[32:64].hex(),
    }


def convert_world_sharded(
    cache_dir: str,
    xteas_path: str,
    out_dir: str,
    shard_size: int = 8,
    jobs: int = 1,
    core_name: str = "core.rpak",
    manifest_name: str = "manifest.toml",
) -> None:
    """Build full world-all sharded into shard_size x shard_size super-sectors with incremental manifest."""
    t0 = time.monotonic()
    os.makedirs(out_dir, exist_ok=True)

    xteas = _load_xteas(xteas_path)
    ref5 = js5_decompress(open(os.path.join(cache_dir, "255", "5.dat"), "rb").read())
    _, names5, _ = parse_ref_table(ref5)
    all_regions = discover_all_regions(names5)

    sectors: Dict[Tuple[int, int], List[int]] = {}
    for rid in all_regions:
        rx, ry = rid >> 8, rid & 255
        key = (rx // shard_size, ry // shard_size)
        sectors.setdefault(key, []).append(rid)

    manifest_path = os.path.join(out_dir, manifest_name)
    prev_core: Dict[str, Any] = {}
    prev_shards: Dict[str, Dict[str, Any]] = {}
    if os.path.exists(manifest_path):
        try:
            with open(manifest_path, "rb") as f:
                prev = tomllib.load(f)
            prev_core = prev.get("core", {})
            for sh in prev.get("shard", []):
                if "name" in sh:
                    prev_shards[sh["name"]] = sh
        except Exception:
            prev_core = {}
            prev_shards = {}

    # 1. Core pack (incremental check)
    core_path = os.path.join(out_dir, core_name)
    core_digest = _compute_core_input_digest(cache_dir)
    if (
        os.path.exists(core_path)
        and os.path.getsize(core_path) == prev_core.get("bytes", -1)
        and prev_core.get("input_digest") == core_digest
        and prev_core.get("file") == core_name
    ):
        core_meta = prev_core
        core_rebuilt = False
    else:
        c_chunks, c_bytes, c_b3 = build_core_rpak(cache_dir, core_path)
        core_meta = {
            "file": core_name,
            "chunks": c_chunks,
            "bytes": c_bytes,
            "input_digest": core_digest,
            "blake3": c_b3,
        }
        core_rebuilt = True

    # 2. Zone shards (incremental check + global link pre-pass + parallel ProcessPoolExecutor)
    shard_metas: Dict[str, Dict[str, Any]] = {}
    pending_shards: List[Tuple[int, int, List[int], str, str]] = []
    skipped_shards = 0
    xteas_sig = _file_stat_sig(xteas_path) if xteas_path else "none"
    for zx, zy in sorted(sectors.keys()):
        sname = f"zone_{zx}_{zy}"
        fname = f"{sname}.rpak"
        spath = os.path.join(out_dir, fname)
        rids = sorted(sectors[(zx, zy)])
        sdigest = _compute_shard_input_digest(cache_dir, names5, xteas, zx, zy, rids, xteas_sig=xteas_sig)
        prev_entry = prev_shards.get(sname)
        if (
            os.path.exists(spath)
            and prev_entry is not None
            and os.path.getsize(spath) == prev_entry.get("bytes", -1)
            and prev_entry.get("input_digest") == sdigest
            and prev_entry.get("file") == fname
        ):
            shard_metas[sname] = prev_entry
            skipped_shards += 1
        else:
            pending_shards.append((zx, zy, rids, spath, sdigest))

    rebuilt_shards = len(pending_shards)
    if pending_shards:
        all_links = solve_global_region_links(cache_dir, names5, xteas, all_regions, jobs=jobs, quiet=False)
        tasks = [
            (
                cache_dir, xteas_path, zx, zy, rids, spath, sdigest,
                {rid: all_links[rid] for rid in rids if rid in all_links},
            )
            for zx, zy, rids, spath, sdigest in pending_shards
        ]
        if jobs > 1 and len(tasks) > 1:
            with concurrent.futures.ProcessPoolExecutor(max_workers=min(jobs, len(tasks))) as pool:
                for res in pool.map(_worker_build_shard, tasks):
                    shard_metas[res["name"]] = res
        else:
            for t in tasks:
                res = _worker_build_shard(t)
                shard_metas[res["name"]] = res

    # 3. Emit deterministic sorted manifest.toml
    ordered_shards = [shard_metas[k] for k in sorted(shard_metas.keys())]
    total_chunks = core_meta["chunks"] + sum(s["chunks"] for s in ordered_shards)
    total_bytes = core_meta["bytes"] + sum(s["bytes"] for s in ordered_shards)
    total_loc_anims = sum(s.get("loc_anims", 0) for s in ordered_shards)

    manifest_lines: List[str] = [
        "# Auto-generated by tools/convert_cache.py — Sharded Build 578 World Manifest\n\n",
        "[meta]\n",
        "build = 578\n",
        f'schema = "{PIPELINE_SCHEMA_VER}"\n',
        f"shard_size = {shard_size}\n",
        f"total_regions = {len(all_regions)}\n",
        f"total_shards = {len(ordered_shards)}\n",
        f"total_chunks = {total_chunks}\n",
        f"total_bytes = {total_bytes}\n\n",
        "[core]\n",
        f'file = "{_toml_escape(core_meta["file"])}"\n',
        f"chunks = {core_meta['chunks']}\n",
        f"bytes = {core_meta['bytes']}\n",
        f'input_digest = "{core_meta["input_digest"]}"\n',
        f'blake3 = "{core_meta["blake3"]}"\n\n',
    ]
    for s in ordered_shards:
        manifest_lines.extend([
            "[[shard]]\n",
            f'name = "{_toml_escape(s["name"])}"\n',
            f'file = "{_toml_escape(s["file"])}"\n',
            f"zx = {s['zx']}\n",
            f"zy = {s['zy']}\n",
            f"regions = {s['regions']}\n",
            f"chunks = {s['chunks']}\n",
            f"models = {s.get('models', 0)}\n",
            f"loc_anims = {s.get('loc_anims', 0)}\n",
            f"bytes = {s['bytes']}\n",
            f'input_digest = "{s["input_digest"]}"\n',
            f'blake3 = "{s["blake3"]}"\n\n',
        ])
    _atomic_write_bytes(manifest_path, "".join(manifest_lines).encode("utf-8"))

    elapsed = time.monotonic() - t0
    print(
        f"[ok] world-all sharded into {out_dir} in {elapsed:.2f}s | "
        f"regions={len(all_regions)} shards={len(ordered_shards)} "
        f"(rebuilt={rebuilt_shards}, skipped={skipped_shards}, core_rebuilt={core_rebuilt})"
    )
    print(
        f"[ok] total chunks={total_chunks:,} | total size={total_bytes:,} bytes "
        f"({total_bytes / (1024 * 1024):.2f} MiB) | loc_anims={total_loc_anims:,} | manifest={manifest_path}"
    )


def main(argv: Optional[Sequence[str]] = None) -> int:
    ap = argparse.ArgumentParser(
        description="Convert RS2 Build 578 flat cache + xteas.json into Voidscape .rpak archives."
    )
    ap.add_argument("--config", default=None, help="Path to TOML pipeline config (e.g. content/pipeline.toml)")
    ap.add_argument("--preset", default=None, help="Preset name defined under [presets.<name>] in --config")
    ap.add_argument("--cache", default=None, help="Path to Build 578 flat cache directory")
    ap.add_argument("--xteas", default=None, help="Path to OpenRS2 xteas.json")
    ap.add_argument("--out", default=None, help="Output .rpak path (single-pack mode)")
    ap.add_argument("--out-dir", default=None, help="Output directory override (sharded world-all mode)")
    ap.add_argument("--regions", default=None, help="Comma-separated region IDs")
    ap.add_argument("--jobs", type=int, default=1, help="Parallel worker processes (default: 1)")
    ap.add_argument("--emit-kahlua", default=None, help="Optional output path for Kahlua Lua 5.5 region scaffold")
    ap.add_argument("--inventory", action="store_true", help="Audit cache indices + XTEAs and print inventory summary")
    ap.add_argument("--inventory-json", default=None, help="Optional JSON output path for --inventory")
    ap.add_argument("--export-defs", default=None, help="Export Build 578 items_578.toml, npcs_578.toml & region Lua tables")
    ap.add_argument("--augment-rpak", default=None, help="Base .rpak to preserve while merging full Build 578 IdentiKit & Login 744 sprites from --cache")
    args = ap.parse_args(argv)

    cfg: Dict[str, Any] = {}
    if args.config:
        with open(args.config, "rb") as f:
            cfg = tomllib.load(f)

    cache_cfg = cfg.get("cache", {})
    cache_dir = args.cache or cache_cfg.get("cache_dir") or "/tmp/opencode/rs578/cache"
    xteas_path = args.xteas or cache_cfg.get("xteas_path") or "/tmp/opencode/rs578/xteas.json"
    jobs = max(1, args.jobs)

    # 1. --inventory mode
    if args.inventory:
        run_inventory(cache_dir, xteas_path, args.inventory_json)
        return 0

    # 1b. --augment-rpak mode
    if args.augment_rpak:
        out_path = args.out or "build/voidscape-assets.rpak"
        augment_rpak(args.augment_rpak, cache_dir, out_path)
        return 0

    # Resolve preset if specified
    preset_cfg: Dict[str, Any] = {}
    if args.preset:
        presets = cfg.get("presets", {})
        if args.preset not in presets:
            avail = ", ".join(sorted(presets.keys()))
            ap.error(f"unknown preset '{args.preset}' (available: {avail})")
        preset_cfg = presets[args.preset]

    mode = preset_cfg.get("mode", "single")

    # Resolve region_ids for single mode or --export-defs
    if args.regions is not None:
        region_ids = [int(x.strip()) for x in args.regions.split(",") if x.strip()]
    elif "regions" in preset_cfg:
        region_ids = [int(x) for x in preset_cfg["regions"]]
    elif mode == "sharded":
        ref5 = js5_decompress(open(os.path.join(cache_dir, "255", "5.dat"), "rb").read())
        _, names5, _ = parse_ref_table(ref5)
        region_ids = discover_all_regions(names5)
    else:
        region_ids = [12850, 12338, 13105, 13106, 12853]
    region_ids = list(dict.fromkeys(region_ids))

    # 2. --export-defs mode
    if args.export_defs:
        export_defs(cache_dir, xteas_path, args.export_defs, region_ids)
        if args.out is None and args.out_dir is None:
            return 0

    # 3. Sharded world-all mode vs single-pack mode
    if mode == "sharded":
        out_dir = args.out_dir or preset_cfg.get("out_dir", "build/world")
        shard_size = int(preset_cfg.get("shard_size", 8))
        core_name = str(preset_cfg.get("core_out", "core.rpak"))
        manifest_name = str(preset_cfg.get("manifest", "manifest.toml"))
        convert_world_sharded(
            cache_dir, xteas_path, out_dir,
            shard_size=shard_size, jobs=jobs,
            core_name=core_name, manifest_name=manifest_name,
        )
    else:
        out_path = args.out or preset_cfg.get("out") or "build/voidscape-assets.rpak"
        convert_cache(cache_dir, xteas_path, out_path, region_ids, args.emit_kahlua, jobs=jobs)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
