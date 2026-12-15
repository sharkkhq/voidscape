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
import gzip
import json
import os
import struct
import sys
import time
from typing import Dict, List, Optional, Sequence, Tuple

# ---- Voidscape .rpak Format Constants (common/rpak.hydro) ----

RPAK_MAGIC = 0x4B415052  # "RPAK" little-endian
RPAK_VERSION = 1
RPAK_FLAG_LZ4 = 1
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

RPAK_ANIM_MAGIC_SKEL = 0x534B454C  # "SKEL" little-endian

RS578_MAX_VERTS = 4096
RS578_MAX_FACES = 4096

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
ANIM_BASE_IDS = (0, 1415)

# All 16 Build 578 skeletal sequences: (seq_id, expected_base_id, label)
BUILD578_ANIM_SPECS: Tuple[Tuple[int, int, str], ...] = (
    # Player (base_id = 0)
    (808, 0, "player_stand"),
    (819, 0, "player_walk"),
    (824, 0, "player_run"),
    (451, 0, "player_slash"),
    (879, 0, "player_woodcut"),
    (883, 0, "player_cook"),
    (711, 0, "player_magic_cast"),
    (855, 0, "player_yes"),
    (858, 0, "player_bow"),
    (862, 0, "player_cheer"),
    (863, 0, "player_wave"),
    (866, 0, "player_dance"),
    # Cook (base_id = 0)
    (9870, 0, "cook_stand"),
    # Goblin (base_id = 1415)
    (6181, 1415, "goblin_stand"),
    (6180, 1415, "goblin_walk"),
    (6184, 1415, "goblin_attack"),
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
)

BUILD1_FONTS = (495, 496)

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
        d_obj, pos = _read_smart_inc(buf, pos)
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
        "decor_offset", "contour_ground", "morph_default",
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
        elif op in (24, 60, 102, 107, 164, 165, 166, 167, 170, 171):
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
            pos += 1 + cnt * 3
        elif 150 <= op < 155:
            pos = buf.index(0, pos) + 1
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
                if (is_diffuse or hsl == 0) and 0 <= mat_id < mat_hsl_len and mat_hsl[mat_id] != 0:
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
        face_argb[fi] = argb

    return vx, vy, vz, fa, fb, fc_arr, face_argb, vgroups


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

def parse_seq_type(cache_dir: str, fids20: Dict[int, List[int]], seq_id: int) -> Tuple[List[int], List[int]]:
    """Parse Build 578 idx 20 SeqType -> (frame_ids, delays)."""
    aid = seq_id >> 7
    fid = seq_id & 0x7F
    dec = js5_decompress(open(os.path.join(cache_dir, "20", f"{aid}.dat"), "rb").read())
    files = unpack_js5_archive(dec, fids20[aid])
    buf = files[fid]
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
            toc_parts.append(struct.pack(
                "<HHIQIIIIQQ",
                ctype,
                RPAK_FLAG_LZ4,
                cid,
                cur_off,
                len(comp),
                len(raw),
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
            RPAK_FLAG_LZ4,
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
# 5. Main Conversion Pipeline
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


def convert_cache(
    cache_dir: str,
    xteas_path: str,
    out_path: str,
    region_ids: Sequence[int],
    emit_kahlua_path: Optional[str] = None,
) -> None:
    t0 = time.monotonic()

    # Load XTEAs indexed by mapsquare (region_id)
    xteas: Dict[int, List[int]] = {}
    if xteas_path and os.path.exists(xteas_path):
        with open(xteas_path, "r", encoding="utf-8") as f:
            for entry in json.load(f):
                ms = entry.get("mapsquare")
                key = entry.get("key")
                if ms is not None and isinstance(key, list) and len(key) == 4:
                    xteas[int(ms)] = [int(w) for w in key]

    # Parse index 5 reference table (maps & landscapes)
    ref5 = js5_decompress(open(os.path.join(cache_dir, "255", "5.dat"), "rb").read())
    _, names5, _ = parse_ref_table(ref5)
    loc_cache = LocCache(cache_dir)
    mat_hsl, mat_alpha, mat_low_detail = load_materials(cache_dir)
    print(f"[ok] loaded {len(mat_hsl)} RS2 materials from 26/0.dat")

    pak = RpakBuilder()

    # 1. Palette (RPAK_TYPE_PALETTE = 20, id = 0)
    pal_blob = build_palette_chunk(cache_dir)
    pak.add_chunk(RPAK_TYPE_PALETTE, 0, pal_blob, "palette")

    # Track models to pack:
    # vmodel_id -> (base_mids, recol_t, retex_t, mirror, scale_t, offset_t, z_mirror)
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
    # Deduplication map for modified or multi-part models -> 0x100000 + unique_idx (zero collisions)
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
            vid = 0x100000 + len(synth_key_to_vid)
            synth_key_to_vid[spec] = vid
            models_to_pack[vid] = spec
        return vid

    # Seed core Build 1 models
    for mid in CORE_MODEL_IDS:
        recol = tuple(CORE_MODEL_RECOLORS.get(mid, ()))
        models_to_pack[mid] = ((mid,), recol, (), False, (128, 128, 128), (0, 0, 0), False)

    # Seed merged skeletal base models (900001 = 7-part Player, 900002 = 6-part Goblin)
    models_to_pack[MERGED_PLAYER_MODEL_ID] = (PLAYER_PART_IDS, (), (), False, (128, 128, 128), (0, 0, 0), False)
    models_to_pack[MERGED_GOBLIN_MODEL_ID] = (GOBLIN_PART_IDS, (), (), False, (128, 128, 128), (0, 0, 0), False)

    # Seed curated Build 578 Character Creation IdentiKit models (skipping duplicates already in CORE_MODEL_IDS)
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

    used_loc_defs: Dict[int, Tuple[LocDef, int]] = {}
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

    # 2. Regions: Terrain Map (21), Collision (22), Landscape Locs (23)
    l2_corners_expanded = 0
    l5_decor_shifted = 0
    for region_id in region_ids:
        rx, ry = region_id >> 8, region_id & 255
        m_aid = names5.get(rs578_djb2(f"m{rx}_{ry}"))
        if m_aid is None:
            print(f"[warn] region {region_id} (m{rx}_{ry}) not found in idx 5, skipping", file=sys.stderr)
            continue

        m_raw = js5_decompress(open(os.path.join(cache_dir, "5", f"{m_aid}.dat"), "rb").read())
        heights, underlays, overlays, shapes, rots, tile_flags = decode_map_4planes(m_raw)
        pak.add_chunk(
            RPAK_TYPE_REGION_MAP,
            region_id,
            pack_region_map_chunk(heights, underlays, overlays, shapes, rots, tile_flags),
            f"m{rx}_{ry}",
        )

        # Try loading l<rx>_<ry> (using XTEA key if present, or unencrypted fallback)
        l_aid = names5.get(rs578_djb2(f"l{rx}_{ry}"))
        locs: List[Tuple[int, int, int, int, int, int]] = []
        has_landscape = False
        if l_aid is not None:
            l_path = os.path.join(cache_dir, "5", f"{l_aid}.dat")
            l_file = open(l_path, "rb").read()
            key4 = xteas.get(region_id)
            if key4 is not None:
                l_file = xtea_decrypt_js5(l_file, key4)
            try:
                l_dec = js5_decompress(l_file)
                locs = decode_landscape_locs(l_dec)
                has_landscape = True
            except Exception:
                has_landscape = False

        # Bake collision grid whenever we have landscape OR XTEA key (and terrain-only fallback otherwise)
        coll = bake_region_collision(tile_flags, locs if has_landscape else (), loc_cache)
        pak.add_chunk(
            RPAK_TYPE_REGION_COLL,
            region_id,
            pack_collision_chunk(coll),
            f"coll_{rx}_{ry}",
        )

        if region_id == 12850:
            spawn_flags = coll[0][(22 << 6) | 18]
            spawn_walkable = (spawn_flags & CLIP_WALK_BLOCKED) == 0
            print(
                f"[check] Lumbridge 12850 spawn tile (3222, 3218) = local (22, 18) p0: "
                f"flags=0x{spawn_flags:08X} walkable={spawn_walkable}"
            )

        if has_landscape:
            loc_records: List[bytes] = []
            plane_counts = [0, 0, 0, 0]
            reg_kahlua: Dict[int, Tuple[str, str, int, Tuple[int, int, int]]] = {}

            # Pre-index wall decor_offset (op 28) per (lx, ly, plane) for ltype == 5 wall decorations
            wall_decor_by_tile: Dict[Tuple[int, int, int], int] = {}
            for obj_id, lx, ly, plane, ltype, rot in locs:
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
                    # Displaced wall decoration: shift inward (+X in local model space) by host wall's decor_offset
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

                if ltype == 2:
                    # RS2 WALL_CORNER (ltype == 2): idx 7 stores a single mitered wall half along X=-64.
                    # Emit the second half (Z-mirrored at (rot + 1) & 3) so both walls meet seamlessly on the 45 deg miter.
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
            print(
                f"[region] {region_id} ({rx}_{ry}): placements={len(loc_records)} "
                f"(p0={plane_counts[0]}, p1={plane_counts[1]}, p2={plane_counts[2]}, p3={plane_counts[3]})"
            )
        else:
            print(f"[region] {region_id} ({rx}_{ry}): terrain+coll only (l{rx}_{ry} encrypted without key)")

    # 3. LocDefs (RPAK_TYPE_LOC_DEFS = 27, id = 0)
    pak.add_chunk(RPAK_TYPE_LOC_DEFS, 0, pack_loc_defs_chunk(used_loc_defs), "loc_defs")

    # 4. Models (RPAK_TYPE_MODEL = 24) & Vertex Skins (RPAK_TYPE_VSKIN = 30)
    packed_models = 0
    packed_vskins = set()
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
        if vmodel_id in vskin_model_ids:
            vskin_blob = pack_vskin_chunk(vgroups)
            assert len(vskin_blob) == 4 + len(vx)
            pak.add_chunk(RPAK_TYPE_VSKIN, vmodel_id, vskin_blob, f"vskin_{vmodel_id}")
            packed_vskins.add(vmodel_id)

    missing_vskins = sorted(vskin_model_ids - packed_vskins)
    if missing_vskins:
        raise ValueError(f"failed to pack required VSKIN models: {missing_vskins}")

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

    # 5. Build 1 UI Sprites (RPAK_TYPE_SPRITE = 25, id = (sprite_id << 8) | frame_idx)
    sprite_raw_cache: Dict[int, bytes] = {}
    for sid, fidx in BUILD1_SPRITES:
        sraw = sprite_raw_cache.get(sid)
        if sraw is None:
            sraw = js5_decompress(open(os.path.join(cache_dir, "8", f"{sid}.dat"), "rb").read())
            sprite_raw_cache[sid] = sraw
        sblob = decode_sprite_chunk(sraw, fidx)
        pak.add_chunk(RPAK_TYPE_SPRITE, (sid << 8) | fidx, sblob, f"sprite_{sid}_{fidx}")

    # 6. Build 1 Bitmap Fonts (RPAK_TYPE_FONT = 26, id = font_id)
    for fid in BUILD1_FONTS:
        fblob = decode_font_chunk(cache_dir, fid)
        pak.add_chunk(RPAK_TYPE_FONT, fid, fblob, f"font_{fid}")

    # 7. Skeletal AnimBase (RPAK_TYPE_ANIM_BASE = 29) & Compact SKEL Op-Streams (RPAK_TYPE_ANIM = 28)
    ref20 = js5_decompress(open(os.path.join(cache_dir, "255", "20.dat"), "rb").read())
    _, _, fids20 = parse_ref_table(ref20)
    ref0 = js5_decompress(open(os.path.join(cache_dir, "255", "0.dat"), "rb").read())
    _, _, fids0 = parse_ref_table(ref0)
    frame_arch_cache: Dict[int, Dict[int, bytes]] = {}
    base_cache: Dict[int, Tuple[List[int], List[List[int]]]] = {}

    for base_id in ANIM_BASE_IDS:
        btypes, bgroups = parse_anim_base(cache_dir, base_id)
        base_cache[base_id] = (btypes, bgroups)
        base_blob, bone_cnt, ref_cnt = pack_anim_base_chunk(base_id, bgroups)
        pak.add_chunk(RPAK_TYPE_ANIM_BASE, base_id, base_blob, f"anim_base_{base_id}")
        print(
            f"[anim_base] {base_id:4d}: bones={bone_cnt}, group_refs={ref_cnt}, bytes={len(base_blob)}"
        )

    for anim_id, expected_base_id, label in BUILD578_ANIM_SPECS:
        ablob, fcnt, tot_ops, tot_ms = pack_anim_skel_chunk(
            cache_dir, fids20, fids0, anim_id, expected_base_id,
            frame_arch_cache, base_cache,
        )
        pak.add_chunk(RPAK_TYPE_ANIM, anim_id, ablob, f"anim_{anim_id}_{label}")
        print(
            f"[anim] {anim_id:4d} ({label:17s}): base={expected_base_id:4d}, "
            f"frames={fcnt:2d}, ops={tot_ops:4d}, total_ms={tot_ms:4d}, bytes={len(ablob)}"
        )

    # 8. Finalize & write .rpak
    archive = pak.build()
    parent = os.path.dirname(os.path.abspath(out_path))
    if parent:
        os.makedirs(parent, exist_ok=True)
    with open(out_path, "wb") as f:
        f.write(archive)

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
    }
    for t in sorted(counts.keys()):
        print(f"     {type_names.get(t, str(t)):16s}: {counts[t]}")
    if emit_kahlua_path:
        print(f"[ok] emitted Kahlua scaffold -> {emit_kahlua_path}")


def main(argv: Optional[Sequence[str]] = None) -> int:
    ap = argparse.ArgumentParser(
        description="Convert RS2 Build 578 flat cache + xteas.json into Voidscape .rpak archive."
    )
    ap.add_argument("--cache", required=True, help="Path to Build 578 flat cache directory")
    ap.add_argument("--xteas", required=True, help="Path to OpenRS2 xteas.json")
    ap.add_argument("--out", default="build/voidscape-assets.rpak", help="Output .rpak path")
    ap.add_argument(
        "--regions",
        default="12850,12338,13105,13106,12853",
        help="Comma-separated region IDs (default: 12850,12338,13105,13106,12853)",
    )
    ap.add_argument("--emit-kahlua", default=None, help="Optional output path for Kahlua Lua 5.5 region scaffold")
    args = ap.parse_args(argv)

    region_ids = [int(x.strip()) for x in args.regions.split(",") if x.strip()]
    convert_cache(args.cache, args.xteas, args.out, region_ids, args.emit_kahlua)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
