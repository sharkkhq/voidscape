// tests/test_rpak_m3.asm — Milestone M3 Verification Executable
// Proves:
//   1. Packs real content/ files into a temp .rpak (TMPDIR/TEMP/TMP fallback)
//   2. Reads .rpak back, validates BLAKE3 + CRC32C, extracts & decompresses
//      content/items/starter.toml and content/quests/cook_assistant/script.lua
//      and verifies exact byte-for-byte match against disk originals
//   3. Flips 1 bit in archive payload and proves rpak_validate_archive rejects tampering
//   4. Exercises std/os/watch.asm open/add/next_event(0)/close cleanly and removes temp .rpak

import "std/host_exe.asm" as host
import "std/cli.asm" as cli
import "std/os/io.asm" as io
import "std/os/fs.asm" as osfs
import "std/os/vm.asm" as vm
import "std/os/watch.asm" as watch
import "std/str.asm" as sstr
import "std/mem.asm" as smem
import "std/toml.asm" as toml
import "std/hash/crc32c.asm" as crc32c
import "std/crypto/blake3.asm" as blake3
import "std/compress/lz4.asm" as lz4
import "build/gen/common/rpak.hydro.asm" as rpak
import "build/gen/toolkit/packer.hydro.asm" as packer

assert rpak.RpakHeader.SIZE == 64
assert rpak.RpakTocEntry.SIZE == 48
assert watch.Watcher.SIZE == 64
assert watch.WatchEvent.SIZE == 280

ARENA_BYTES    = 524288
WORK_CAP       = 262144
ARCH_CAP       = 131072
CHUNK_CAP      = 32768
PATH_CAP       = 1024
WATCH_SCR_CAP  = 4096

OFF_WORK_BUF   = 0
OFF_ARCH_BUF   = 262144
OFF_EXT_BUF    = 393216
OFF_ORIG_BUF   = 425984
OFF_PATH_BUF   = 458752
OFF_TOC_ENTRY  = 459776
OFF_WATCH_ST   = 459840
OFF_WATCH_EV   = 459904
OFF_WATCH_SCR  = 460800

org host.ORG_BASE

emit host.header_wx(entry=host._start, text_end=text_end, mem_end=mem_end)
emit host.start_main(entry_fn=main)

s_tmpdir:
	byte "TMPDIR", 0
s_temp:
	byte "TEMP", 0
s_tmp:
	byte "TMP", 0
s_fallback_tmp:
	byte "/tmp", 0
s_rpak_name:
	byte "voidscape_test_rpak_m3.rpak", 0
s_items_path:
	byte "content/items/starter.toml", 0
s_script_path:
	byte "content/quests/cook_assistant/script.lua", 0
s_content_dir:
	byte "content", 0
msg_pass:
	byte "[PASS] test_rpak_m3\n"
msg_pass_end:
	MSG_PASS_LEN = 20
	assert (msg_pass_end - msg_pass) == MSG_PASS_LEN

emit crc32c.rodata
emit packer.rodata

contract main
	inputs    abi.arg0, abi.arg1, abi.arg2
	outputs   abi.ret0
	clobbers  abi.volatile, abi.lr, flags
	stack_max 3072
	stack_net 0
end

align 16
main:
	do
		let a0 @ abi.arg0, a1 @ abi.arg1, a2 @ abi.arg2, a3 @ abi.arg3, a4 @ abi.arg4
		let r0 @ abi.ret0
		let t0 @ abi.t0, t1 @ abi.t1
		let s_arena @ abi.s0, s_envp @ abi.s1, s_path @ abi.s2, s_arch @ abi.s3, s_arch_len @ abi.s4

		frame save abi.lr, abi.s0, abi.s1, abi.s2, abi.s3, abi.s4, align 16
			s_envp := a2

			// Allocate 512 KiB RW arena
			movi @a0, ARENA_BYTES
			invoke vm.alloc_rw
			if r0 == 0 then
				r0 = 1
				goto .done_nofree
			end
			s_arena := r0

			movi @t0, OFF_PATH_BUF
			s_path := s_arena
			s_path += t0

			movi @t0, OFF_ARCH_BUF
			s_arch := s_arena
			s_arch += t0

			// Resolve temp directory: TMPDIR -> TEMP -> TMP -> /tmp
			a0 := s_envp
			addr.near @a1, s_tmpdir
			invoke cli.env_get
			if r0 == 0 then
				a0 := s_envp
				addr.near @a1, s_temp
				invoke cli.env_get
			end
			if r0 == 0 then
				a0 := s_envp
				addr.near @a1, s_tmp
				invoke cli.env_get
			end
			if r0 == 0 then
				addr.near @r0, s_fallback_tmp
			end
			t0 = mem8[r0]
			if t0 == 0 then
				addr.near @r0, s_fallback_tmp
			end

			// Build <tmpdir>/voidscape_test_rpak_m3.rpak
			a1 := r0
			a0 := s_path
			addr.near @a2, s_rpak_name
			movi @a3, PATH_CAP
			invoke sstr.path_join
			if r0 == 0 then
				r0 = 2
				goto .done
			end

			// ================================================================
			// Test 1: Pack real content/ files into temp .rpak
			// ================================================================
			a0 := s_path
			a1 := s_arena
			movi @a2, WORK_CAP
			invoke packer.rpak_pack_content
			if r0 <=s 0 then
				r0 = 10
				goto .done
			end
			s_arch_len := r0

			// ================================================================
			// Test 2: Read .rpak back, validate BLAKE3 + CRC32C, extract & verify
			// ================================================================
			a0 := s_path
			a1 := s_arch
			movi @a2, ARCH_CAP
			invoke osfs.read_file_buf
			if r0 ~= s_arch_len then
				r0 = 20
				goto .cleanup
			end

			a0 := s_arch
			a1 := s_arch_len
			invoke rpak.rpak_validate_archive
			if r0 ~= 0 then
				r0 = 21
				goto .cleanup
			end

			// Find & extract content/items/starter.toml (RPAK_TYPE_ITEMS, id=1)
			a0 := s_arch
			a1 := s_arch_len
			a2 = rpak.RPAK_TYPE_ITEMS
			a3 = 1
			movi @t0, OFF_TOC_ENTRY
			a4 := s_arena
			a4 += t0
			invoke rpak.rpak_find_chunk
			if r0 ~= 1 then
				r0 = 22
				goto .cleanup
			end

			a0 := s_arch
			a1 := s_arch_len
			movi @t0, OFF_TOC_ENTRY
			a2 := s_arena
			a2 += t0
			movi @t0, OFF_EXT_BUF
			a3 := s_arena
			a3 += t0
			movi @a4, CHUNK_CAP
			invoke rpak.rpak_extract_chunk
			if r0 <=s 0 then
				r0 = 23
				goto .cleanup
			end
			s_envp := r0

			// Read original content/items/starter.toml and verify exact byte match
			addr.near @a0, s_items_path
			movi @t0, OFF_ORIG_BUF
			a1 := s_arena
			a1 += t0
			movi @a2, CHUNK_CAP
			invoke osfs.read_file_buf
			if r0 ~= s_envp then
				r0 = 24
				goto .cleanup
			end

			movi @t0, OFF_EXT_BUF
			a0 := s_arena
			a0 += t0
			movi @t0, OFF_ORIG_BUF
			a1 := s_arena
			a1 += t0
			a2 := s_envp
			invoke smem.eq
			if r0 ~= 1 then
				r0 = 25
				goto .cleanup
			end

			// Find & extract content/quests/cook_assistant/script.lua (RPAK_TYPE_KAHLUA_SRC, id=1)
			a0 := s_arch
			a1 := s_arch_len
			a2 = rpak.RPAK_TYPE_KAHLUA_SRC
			a3 = 1
			movi @t0, OFF_TOC_ENTRY
			a4 := s_arena
			a4 += t0
			invoke rpak.rpak_find_chunk
			if r0 ~= 1 then
				r0 = 26
				goto .cleanup
			end

			a0 := s_arch
			a1 := s_arch_len
			movi @t0, OFF_TOC_ENTRY
			a2 := s_arena
			a2 += t0
			movi @t0, OFF_EXT_BUF
			a3 := s_arena
			a3 += t0
			movi @a4, CHUNK_CAP
			invoke rpak.rpak_extract_chunk
			if r0 <=s 0 then
				r0 = 27
				goto .cleanup
			end
			s_envp := r0

			// Read original script.lua and verify exact byte match
			addr.near @a0, s_script_path
			movi @t0, OFF_ORIG_BUF
			a1 := s_arena
			a1 += t0
			movi @a2, CHUNK_CAP
			invoke osfs.read_file_buf
			if r0 ~= s_envp then
				r0 = 28
				goto .cleanup
			end

			movi @t0, OFF_EXT_BUF
			a0 := s_arena
			a0 += t0
			movi @t0, OFF_ORIG_BUF
			a1 := s_arena
			a1 += t0
			a2 := s_envp
			invoke smem.eq
			if r0 ~= 1 then
				r0 = 29
				goto .cleanup
			end

			// ================================================================
			// Test 3: Flip 1 bit in archive payload -> must reject tampering
			// ================================================================
			t0 = mem8[s_arch + 320]
			t0 ~= 1
			mem8[s_arch + 320] = t0

			a0 := s_arch
			a1 := s_arch_len
			invoke rpak.rpak_validate_archive
			if r0 >=s 0 then
				r0 = 30
				goto .cleanup
			end

			// Flip bit back and confirm archive validates again
			t0 = mem8[s_arch + 320]
			t0 ~= 1
			mem8[s_arch + 320] = t0

			a0 := s_arch
			a1 := s_arch_len
			invoke rpak.rpak_validate_archive
			if r0 ~= 0 then
				r0 = 31
				goto .cleanup
			end

			// Duplicate (chunk_type, chunk_id): copy slot0 type/id into slot1 + recompute BLAKE3 -> must reject
			t0 = mem16[s_arch + 64]
			mem16[s_arch + 112] = t0
			t0 = mem32[s_arch + 68]
			mem32[s_arch + 116] = t0
			a0 := s_arch
			a0 += 64
			a1 := s_arch_len
			a1 -= 64
			a2 := s_arch
			a2 += 32
			a3 = 32
			invoke blake3.hash

			a0 := s_arch
			a1 := s_arch_len
			invoke rpak.rpak_validate_archive
			if r0 >=s 0 then
				r0 = 32
				goto .cleanup
			end

			// Synthetic 1-chunk uncompressed (flags == 0) archive in OFF_EXT_BUF (64 hdr + 48 toc + 4 raw = 116 B)
			movi @t0, OFF_EXT_BUF
			s_envp := s_arena
			s_envp += t0
			a0 := s_envp
			a1 = 128
			invoke smem.zero

			movi @t0, 0x44332211
			mem32[s_envp + 112] = t0
			a0 := s_envp
			a0 += 112
			a1 = 4
			invoke crc32c.hash
			mem32[s_envp + 64 + rpak.RpakTocEntry.crc32c] = r0:32

			t0 = rpak.RPAK_TYPE_ITEMS
			mem16[s_envp + 64 + rpak.RpakTocEntry.chunk_type] = t0
			t0 = 0
			mem16[s_envp + 64 + rpak.RpakTocEntry.flags] = t0
			t0 = 99
			mem32[s_envp + 64 + rpak.RpakTocEntry.chunk_id] = t0
			t0 = 112
			mem64[s_envp + 64 + rpak.RpakTocEntry.offset] = t0
			t0 = 4
			mem32[s_envp + 64 + rpak.RpakTocEntry.comp_size] = t0
			mem32[s_envp + 64 + rpak.RpakTocEntry.raw_size] = t0

			movi @t0, rpak.RPAK_MAGIC
			mem32[s_envp + rpak.RpakHeader.magic] = t0
			t0 = rpak.RPAK_VERSION
			mem16[s_envp + rpak.RpakHeader.version] = t0
			t0 = 0
			mem16[s_envp + rpak.RpakHeader.flags] = t0
			t0 = 1
			mem32[s_envp + rpak.RpakHeader.chunk_count] = t0
			t0 = 64
			mem32[s_envp + rpak.RpakHeader.toc_offset] = t0
			t0 = 116
			mem64[s_envp + rpak.RpakHeader.total_bytes] = t0

			a0 := s_envp
			a0 += 64
			a1 = 52
			a2 := s_envp
			a2 += 32
			a3 = 32
			invoke blake3.hash

			a0 := s_envp
			a1 = 116
			invoke rpak.rpak_validate_archive
			if r0 ~= 0 then
				r0 = 33
				goto .cleanup
			end

			a0 := s_envp
			a1 = 116
			a2 := s_envp
			a2 += 64
			movi @t0, OFF_ORIG_BUF
			a3 := s_arena
			a3 += t0
			a4 = 16
			invoke rpak.rpak_extract_chunk
			if r0 ~= 4 then
				r0 = 34
				goto .cleanup
			end

			// Corrupt raw_size (8 != comp_size 4) on flags == 0 chunk + rehash BLAKE3 -> must reject
			t0 = 8
			mem32[s_envp + 64 + rpak.RpakTocEntry.raw_size] = t0
			a0 := s_envp
			a0 += 64
			a1 = 52
			a2 := s_envp
			a2 += 32
			a3 = 32
			invoke blake3.hash

			a0 := s_envp
			a1 = 116
			invoke rpak.rpak_validate_archive
			if r0 >=s 0 then
				r0 = 35
				goto .cleanup
			end

			// ================================================================
			// Test 4: std/os/watch.asm open/add/next_event(0)/close on content/
			// ================================================================
			movi @t0, OFF_WATCH_ST
			a0 := s_arena
			a0 += t0
			movi @t0, OFF_WATCH_SCR
			a1 := s_arena
			a1 += t0
			movi @a2, WATCH_SCR_CAP
			invoke watch.open
			if r0 <s 0 then
				r0 = 40
				goto .cleanup
			end

			movi @t0, OFF_WATCH_ST
			a0 := s_arena
			a0 += t0
			addr.near @a1, s_content_dir
			movi @a2, watch.WATCH_CREATE | watch.WATCH_MODIFY
			invoke watch.add
			if r0 <s 0 then
				movi @t0, OFF_WATCH_ST
				a0 := s_arena
				a0 += t0
				invoke watch.close
				r0 = 41
				goto .cleanup
			end

			movi @t0, OFF_WATCH_ST
			a0 := s_arena
			a0 += t0
			movi @t0, OFF_WATCH_EV
			a1 := s_arena
			a1 += t0
			a2 = 0
			invoke watch.next_event
			if r0 <s 0 then
				movi @t0, OFF_WATCH_ST
				a0 := s_arena
				a0 += t0
				invoke watch.close
				r0 = 42
				goto .cleanup
			end

			movi @t0, OFF_WATCH_ST
			a0 := s_arena
			a0 += t0
			invoke watch.close
			if r0 <s 0 then
				r0 = 43
				goto .cleanup
			end

			// Delete temp .rpak and print [PASS] banner
			a0 := s_path
			invoke osfs.remove
			if r0 <s 0 then
				r0 = 44
				goto .done
			end

			a0 = io.STDOUT_FD
			addr.near @a1, msg_pass
			a2 = MSG_PASS_LEN
			invoke io.write_all
			t0 = MSG_PASS_LEN
			if r0 ~= t0 then
				r0 = 45
				goto .done
			end

			r0 = 0
			goto .done

			.cleanup:
			s_envp := r0
			a0 := s_path
			invoke osfs.remove
			r0 := s_envp

			.done:
			s_envp := r0
			a0 := s_arena
			movi @a1, ARENA_BYTES
			invoke vm.free
			r0 := s_envp

			.done_nofree:
		end
		ret
	end

emit cli.text
emit io.text
emit osfs.text
emit vm.text
emit watch.text
emit sstr.text
emit smem.text
emit toml.text
emit crc32c.text
emit blake3.text
emit lz4.text
emit rpak.text
emit packer.text

align host.PAGE_SIZE
text_end:
	emit host.footer
mem_end:
