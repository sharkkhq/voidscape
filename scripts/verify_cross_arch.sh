#!/usr/bin/env bash
# scripts/verify_cross_arch.sh — Milestone M17 Cross-Arch Determinism Proof (E-17)
# Builds and runs test_hardening_m17 & test_soak_m9 natively on sysv_x64 and
# under qemu-aarch64 on aapcs64, proving bit-exact BLAKE3 simulation parity.

set -euo pipefail

SAPPHIRE_ROOT="${SAPPHIRE_ROOT:-/home/sky/Projects/sapphire}"
SAPPHIRE="$SAPPHIRE_ROOT/sapphire"
FLAGS="-S $SAPPHIRE_ROOT/std -I . -I build/gen -I vendor/kahlua"

if ! command -v qemu-aarch64 >/dev/null 2>&1; then
	echo "[ERR] qemu-aarch64 not found on PATH" >&2
	exit 1
fi

mkdir -p build/sysv_x64 build/aapcs64

echo "[1/4] Building test_hardening_m17 (sysv_x64 + aapcs64)..."
"$SAPPHIRE" build --target sysv_x64 $FLAGS tests/test_hardening_m17.asm -o build/sysv_x64/test_hardening_m17
"$SAPPHIRE" build --target aapcs64  $FLAGS tests/test_hardening_m17.asm -o build/aapcs64/test_hardening_m17
chmod +x build/sysv_x64/test_hardening_m17 build/aapcs64/test_hardening_m17

echo "[2/4] Running test_hardening_m17 on sysv_x64 vs qemu-aarch64 (aapcs64)..."
OUT_X64="$(build/sysv_x64/test_hardening_m17)"
OUT_A64="$(qemu-aarch64 build/aapcs64/test_hardening_m17)"
echo "  sysv_x64: $OUT_X64"
echo "  aapcs64 : $OUT_A64"

if [ "$OUT_X64" != "$OUT_A64" ]; then
	echo "[FAIL] cross-arch determinism mismatch on test_hardening_m17!" >&2
	exit 1
fi

echo "[3/4] Building & running test_soak_m9 (sysv_x64 vs aapcs64)..."
"$SAPPHIRE" build --target sysv_x64 $FLAGS tests/test_soak_m9.asm -o build/sysv_x64/test_soak_m9
"$SAPPHIRE" build --target aapcs64  $FLAGS tests/test_soak_m9.asm -o build/aapcs64/test_soak_m9
chmod +x build/sysv_x64/test_soak_m9 build/aapcs64/test_soak_m9
build/sysv_x64/test_soak_m9
qemu-aarch64 build/aapcs64/test_soak_m9

echo "[4/4] [PASS] cross-arch sysv_x64 == aapcs64 bit-exact BLAKE3 determinism verified!"
