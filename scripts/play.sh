#!/usr/bin/env bash
# scripts/play.sh — Build, pack .rpak, launch voidscape-server, and open voidscape-client.
# Cleans up the server automatically when the client closes or on Ctrl+C.

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

PORT="${VOIDSCAPE_PORT:-43594}"
ACCOUNT="${VOIDSCAPE_ACCOUNT:-1}"
SAVE_DB="${VOIDSCAPE_SAVE_DB:-build/world.kkv}"
RPAK_PATH="${VOIDSCAPE_RPAK:-build/voidscape.rpak}"
CACHE_DIR="${VOIDSCAPE_CACHE:-}"
TARBALL_DEFAULT="$HOME/Downloads/cache-runescape-live-en-b578-2009-12-21-17-57-35-openrs2#259.tar.gz"

usage() {
	cat <<EOF
Usage: $0 [--port <port>] [--account <u64>] [--cache <dir>] [--save-db <path>]

Builds Voidscape (if needed), packs $RPAK_PATH, starts voidscape-server on
127.0.0.1:<port>, and opens voidscape-client connected to it.
EOF
}

while [ "$#" -gt 0 ]; do
	case "$1" in
		--port)
			PORT="${2:-}"; shift 2 ;;
		--account)
			ACCOUNT="${2:-}"; shift 2 ;;
		--cache)
			CACHE_DIR="${2:-}"; shift 2 ;;
		--save-db)
			SAVE_DB="${2:-}"; shift 2 ;;
		-h|--help)
			usage; exit 0 ;;
		*)
			echo "[ERR] unknown argument: $1" >&2
			usage >&2
			exit 1 ;;
	esac
done

OS="$(uname -s)"
ARCH="$(uname -m)"
if [ "$OS" = "Darwin" ]; then
	if [ "$ARCH" = "arm64" ]; then HOST_ABI="darwin_a64"; else HOST_ABI="darwin_x64"; fi
else
	if [ "$ARCH" = "aarch64" ] || [ "$ARCH" = "arm64" ]; then HOST_ABI="aapcs64"; else HOST_ABI="sysv_x64"; fi
fi

BIN_DIR="build/$HOST_ABI"
SERVER_BIN="$BIN_DIR/voidscape-server"
CLIENT_BIN="$BIN_DIR/voidscape-client"
TOOLKIT_BIN="$BIN_DIR/voidscape-toolkit"

# 1. Build binaries if any are missing
if [ ! -x "$SERVER_BIN" ] || [ ! -x "$CLIENT_BIN" ] || [ ! -x "$TOOLKIT_BIN" ]; then
	echo "[play] Building Voidscape ($HOST_ABI)..."
	make all
fi

# 2. Resolve Build 578 cache directory (explicit > build/rs578 > /tmp/opencode/rs578 > auto-extract tarball)
if [ -z "$CACHE_DIR" ]; then
	if [ -f "build/rs578/cache/255/5.dat" ]; then
		CACHE_DIR="build/rs578/cache"
	elif [ -f "/tmp/opencode/rs578/cache/255/5.dat" ]; then
		CACHE_DIR="/tmp/opencode/rs578/cache"
	elif [ -f "$TARBALL_DEFAULT" ]; then
		echo "[play] Extracting Build 578 cache into build/rs578..."
		mkdir -p build/rs578
		tar -xzf "$TARBALL_DEFAULT" -C build/rs578
		if [ -f "build/rs578/cache/255/5.dat" ]; then
			CACHE_DIR="build/rs578/cache"
		fi
	fi
fi

# 3. Pack .rpak archive
echo "[play] Packing $RPAK_PATH..."
"$TOOLKIT_BIN" pack "$RPAK_PATH"

# 4. Launch server with automatic cleanup on exit
SRV_PID=""
cleanup() {
	if [ -n "$SRV_PID" ] && kill -0 "$SRV_PID" 2>/dev/null; then
		kill "$SRV_PID" 2>/dev/null || true
		wait "$SRV_PID" 2>/dev/null || true
	fi
}
trap cleanup EXIT INT TERM

echo "[play] Starting voidscape-server on 127.0.0.1:$PORT (save-db: $SAVE_DB)..."
"$SERVER_BIN" --listen "$PORT" --rpak "$RPAK_PATH" --save-db "$SAVE_DB" &
SRV_PID="$!"

# Wait briefly for server startup & verify it stayed alive
for _ in 1 2 3 4 5 6 7 8 9 10; do
	if ! kill -0 "$SRV_PID" 2>/dev/null; then
		echo "[ERR] voidscape-server exited early (is port $PORT already in use?)" >&2
		exit 1
	fi
	sleep 0.05
done

# 5. Launch client connected to the local server
CLIENT_ARGS=(--connect "127.0.0.1:$PORT" --account "$ACCOUNT")
if [ -n "$CACHE_DIR" ]; then
	echo "[play] Opening voidscape-client with Build 578 cache: $CACHE_DIR"
	CLIENT_ARGS+=(--cache "$CACHE_DIR")
else
	echo "[play] Opening voidscape-client (procedural mode; pass --cache <dir> for Build 578 assets)"
fi

"$CLIENT_BIN" "${CLIENT_ARGS[@]}"
