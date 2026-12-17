#!/usr/bin/env bash
# scripts/play.sh — Build, pack .rpak, launch voidscape-server, and open voidscape-client (Voidscape Build 1).
# Cleans up the server automatically when the client closes or on Ctrl+C.

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

PORT="${VOIDSCAPE_PORT:-}"
PORT_EXPLICIT=0
if [ -n "$PORT" ]; then
	PORT_EXPLICIT=1
fi
ACCOUNT="${VOIDSCAPE_ACCOUNT:-}"
SAVE_DB="${VOIDSCAPE_SAVE_DB:-build/world.kkv}"
RPAK_PATH="${VOIDSCAPE_RPAK:-build/voidscape.rpak}"
ASSETS_RPAK="${VOIDSCAPE_ASSETS:-build/world}"
ASSETS_EXPLICIT=0
if [ -n "${VOIDSCAPE_ASSETS:-}" ]; then
	ASSETS_EXPLICIT=1
fi
CACHE_DIR="${VOIDSCAPE_CACHE:-}"
XTEAS_JSON="${XTEAS_JSON:-}"
TARBALL_DEFAULT="$HOME/Downloads/cache-runescape-live-en-b578-2009-12-21-17-57-35-openrs2#259.tar.gz"

usage() {
	cat <<EOF
Usage: $0 [--port <port>] [--account <u64>] [--assets <file.rpak>] [--cache <dir>] [--xteas <path>] [--save-db <path>]

Builds Voidscape Build 1 (if needed), packs $RPAK_PATH (10-chunk TOML + Kahlua),
converts cache + XTEAs into $ASSETS_RPAK (if available), starts voidscape-server on
127.0.0.1:<port> (defaults to 43594, falling back to an OS-assigned free port
if 43594 is already in use), and opens voidscape-client connected to it.
EOF
}

while [ "$#" -gt 0 ]; do
	case "$1" in
		--port)
			[ "$#" -ge 2 ] || { echo "[ERR] --port requires a value" >&2; usage >&2; exit 1; }
			PORT="$2"; PORT_EXPLICIT=1; shift 2 ;;
		--account)
			[ "$#" -ge 2 ] || { echo "[ERR] --account requires a value" >&2; usage >&2; exit 1; }
			ACCOUNT="$2"; shift 2 ;;
		--assets)
			[ "$#" -ge 2 ] || { echo "[ERR] --assets requires a value" >&2; usage >&2; exit 1; }
			ASSETS_RPAK="$2"; ASSETS_EXPLICIT=1; shift 2 ;;
		--cache)
			[ "$#" -ge 2 ] || { echo "[ERR] --cache requires a value" >&2; usage >&2; exit 1; }
			CACHE_DIR="$2"; shift 2 ;;
		--xteas)
			[ "$#" -ge 2 ] || { echo "[ERR] --xteas requires a value" >&2; usage >&2; exit 1; }
			XTEAS_JSON="$2"; shift 2 ;;
		--save-db)
			[ "$#" -ge 2 ] || { echo "[ERR] --save-db requires a value" >&2; usage >&2; exit 1; }
			SAVE_DB="$2"; shift 2 ;;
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
	echo "[sys] building voidscape ($HOST_ABI)..."
	make all
fi

# 2. Resolve Build 578 cache directory (explicit > build/rs578 > /tmp/opencode/rs578 > auto-extract tarball)
if [ -z "$CACHE_DIR" ]; then
	if [ -f "build/rs578/cache/255/5.dat" ]; then
		CACHE_DIR="build/rs578/cache"
	elif [ -f "/tmp/opencode/rs578/cache/255/5.dat" ]; then
		CACHE_DIR="/tmp/opencode/rs578/cache"
	elif [ -f "$TARBALL_DEFAULT" ]; then
		echo "[sys] extracting Build 578 cache into build/rs578..."
		mkdir -p build/rs578
		tar -xzf "$TARBALL_DEFAULT" -C build/rs578
		if [ -f "build/rs578/cache/255/5.dat" ]; then
			CACHE_DIR="build/rs578/cache"
		fi
	fi
fi

# 2b. Resolve optional XTEA keys JSON (env/flag > build/rs578 > /tmp/opencode/rs578)
if [ -z "$XTEAS_JSON" ]; then
	if [ -f "build/rs578/xteas.json" ]; then
		XTEAS_JSON="build/rs578/xteas.json"
	elif [ -f "/tmp/opencode/rs578/xteas.json" ]; then
		XTEAS_JSON="/tmp/opencode/rs578/xteas.json"
	fi
fi

# 2c. Resolve prebuilt sharded world or adjacent prebuilt asset pack before raw conversion
assets_ready() {
	[ -f "$1/core.rpak" ] || [ -f "$1" ]
}
if [ "$ASSETS_EXPLICIT" -eq 0 ] && ! assets_ready "$ASSETS_RPAK"; then
	if [ -f "build/voidscape-assets.rpak" ]; then
		ASSETS_RPAK="build/voidscape-assets.rpak"
	elif [ -f "$ROOT_DIR/../voidscape-cache/voidscape-assets.rpak" ]; then
		ASSETS_RPAK="$ROOT_DIR/../voidscape-cache/voidscape-assets.rpak"
	fi
fi

# 2d. Convert full 1,337-region Build 578 world into sharded build/world if missing
if ! assets_ready "$ASSETS_RPAK" && [ -n "$CACHE_DIR" ] && command -v python3 >/dev/null 2>&1; then
	echo "[sys] converting full Build 578 world into $ASSETS_RPAK..."
	JOBS="$(nproc 2>/dev/null || echo 4)"
	CONV_ARGS=(--config content/pipeline.toml --preset world-all --cache "$CACHE_DIR" --out-dir "$ASSETS_RPAK" --jobs "$JOBS")
	if [ -n "$XTEAS_JSON" ]; then
		CONV_ARGS+=(--xteas "$XTEAS_JSON")
	fi
	python3 tools/convert_cache.py "${CONV_ARGS[@]}"
fi

# 3. Pack 10-chunk content .rpak archive (TOML + Kahlua Cook & Lumbridge scripts)
"$TOOLKIT_BIN" pack "$RPAK_PATH" >/dev/null

# 4. Launch server with automatic cleanup on exit
SRV_PID=""
SRV_LOG="$(mktemp "${TMPDIR:-/tmp}/voidscape-srv.XXXXXX")"
cleanup() {
	if [ -n "$SRV_PID" ] && kill -0 "$SRV_PID" 2>/dev/null; then
		kill "$SRV_PID" 2>/dev/null || true
		wait "$SRV_PID" 2>/dev/null || true
	fi
	rm -f "$SRV_LOG"
}
trap cleanup EXIT INT TERM

start_server_on() {
	local req_port="$1"
	: > "$SRV_LOG"
	local srv_args=(--listen "$req_port" --rpak "$RPAK_PATH" --save-db "$SAVE_DB")
	if assets_ready "$ASSETS_RPAK"; then
		srv_args+=(--assets "$ASSETS_RPAK")
	fi
	"$SERVER_BIN" "${srv_args[@]}" >"$SRV_LOG" 2>&1 &
	SRV_PID="$!"
	local bound=""
	for _ in $(seq 1 40); do
		if grep -q "listening on 127.0.0.1:" "$SRV_LOG" 2>/dev/null; then
			bound="$(sed -n 's/.*listening on 127\.0\.0\.1:\([0-9][0-9]*\).*/\1/p' "$SRV_LOG" | head -n 1)"
			if [ -n "$bound" ]; then
				PORT="$bound"
				return 0
			fi
		fi
		if ! kill -0 "$SRV_PID" 2>/dev/null; then
			wait "$SRV_PID" 2>/dev/null || true
			SRV_PID=""
			return 1
		fi
		sleep 0.05
	done
	return 1
}

if [ "$PORT_EXPLICIT" -eq 1 ]; then
	if ! start_server_on "$PORT"; then
		cat "$SRV_LOG" >&2
		echo "[ERR] voidscape-server failed to listen on port $PORT" >&2
		exit 1
	fi
else
	if ! start_server_on 43594; then
		echo "[sys] port 43594 busy; binding ephemeral loopback port"
		if ! start_server_on 0; then
			cat "$SRV_LOG" >&2
			echo "[ERR] voidscape-server failed to start" >&2
			exit 1
		fi
	fi
fi

cat "$SRV_LOG"

# 5. Launch client connected to the local server
CLIENT_ARGS=(--connect "127.0.0.1:$PORT")
if [ -n "$ACCOUNT" ]; then
	CLIENT_ARGS+=(--account "$ACCOUNT")
fi
if assets_ready "$ASSETS_RPAK"; then
	CLIENT_ARGS+=(--assets "$ASSETS_RPAK")
elif [ -n "$CACHE_DIR" ]; then
	CLIENT_ARGS+=(--cache "$CACHE_DIR")
	if [ -n "$XTEAS_JSON" ]; then
		CLIENT_ARGS+=(--xteas "$XTEAS_JSON")
	fi
fi

"$CLIENT_BIN" "${CLIENT_ARGS[@]}"
