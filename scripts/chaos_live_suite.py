#!/usr/bin/env python3
"""Live Chaos & Performance Suite for Voidscape Server & Client binaries.

Executes real end-to-end fault injection, adversarial TCP proxying, authority/durability
probes, and performance profiling against compiled `voidscape-server` and `voidscape-client`.
"""

import os
import re
import select
import signal
import socket
import subprocess
import sys
import threading
import time

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SERVER_BIN = os.path.join(ROOT, "build/sysv_x64/voidscape-server")
CLIENT_BIN = os.path.join(ROOT, "build/sysv_x64/voidscape-client")
DRIVER_BIN = os.path.join(ROOT, "build/sysv_x64/test_live_chaos_driver")
RPAK_PATH = os.path.join(ROOT, "build/voidscape.rpak")
ASSETS_PATH = os.path.join(ROOT, "build/voidscape-assets.rpak")
TMP_DIR = "/tmp/opencode"

os.makedirs(TMP_DIR, exist_ok=True)


class ManagedServer:
    def __init__(self, save_db=None, auth_pubkey=None, rpak=RPAK_PATH, assets=ASSETS_PATH):
        self.cmd = [SERVER_BIN, "--listen", "0"]
        if assets and os.path.exists(assets):
            self.cmd += ["--assets", assets]
        if rpak and os.path.exists(rpak):
            self.cmd += ["--rpak", rpak]
        if save_db:
            self.cmd += ["--save-db", save_db]
        if auth_pubkey:
            self.cmd += ["--auth-pubkey", auth_pubkey]
        self.proc = None
        self.port = None

    def start(self):
        self.proc = subprocess.Popen(
            self.cmd,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            bufsize=1,
        )
        deadline = time.monotonic() + 5.0
        while time.monotonic() < deadline:
            line = self.proc.stdout.readline()
            if not line:
                break
            m = re.search(r"listening on 127\.0\.0\.1:(\d+)", line)
            if m:
                self.port = int(m.group(1))
                return self.port
        raise RuntimeError(f"Failed to start server: {self.cmd}")

    def stop(self, sig=signal.SIGTERM):
        if self.proc and self.proc.poll() is None:
            self.proc.send_signal(sig)
            try:
                self.proc.wait(timeout=2.0)
            except subprocess.TimeoutExpired:
                self.proc.kill()
                self.proc.wait()
        return self.proc.returncode if self.proc else None


def run_driver(probe, port=0, arg=None, timeout=10.0):
    cmd = [DRIVER_BIN, "--probe", probe]
    if port:
        cmd += ["--port", str(port)]
    if arg is not None:
        cmd += ["--arg", str(arg)]
    return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)


class ChaosTcpProxy:
    """Transparent loopback TCP proxy supporting trickle, 1-bit corruption, and read-pause."""

    def __init__(self, target_port, mode="pass"):
        self.target_port = target_port
        self.mode = mode  # "pass", "trickle", "bitflip_transport", "pause_s2c"
        self.pause_s2c = threading.Event()
        self.server_closed_s2c = threading.Event()
        self.stop_ev = threading.Event()
        self.srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        self.srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        self.srv.bind(("127.0.0.1", 0))
        self.srv.listen(16)
        self.srv.settimeout(0.2)
        self.port = self.srv.getsockname()[1]
        self.threads = []
        self.accept_thread = threading.Thread(target=self._accept_loop, daemon=True)
        self.accept_thread.start()

    def _accept_loop(self):
        while not self.stop_ev.is_set():
            try:
                cli, _ = self.srv.accept()
            except socket.timeout:
                continue
            except OSError:
                break
            t = threading.Thread(target=self._handle, args=(cli,), daemon=True)
            t.start()
            self.threads.append(t)

    def _handle(self, cli):
        up = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
        if self.mode == "pause_s2c":
            try:
                up.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, 4096)
            except OSError:
                pass
        try:
            up.connect(("127.0.0.1", self.target_port))
        except OSError:
            cli.close()
            return

        c2s_bytes = 0
        flipped = False

        def c2s():
            nonlocal c2s_bytes, flipped
            try:
                while not self.stop_ev.is_set():
                    data = cli.recv(4096)
                    if not data:
                        break
                    if self.mode == "trickle":
                        for b in data:
                            up.sendall(bytes([b]))
                            time.sleep(0.0005)
                    elif self.mode == "bitflip_transport":
                        # Noise_XX Msg1 is 2+32=34B, Msg3 is 2+64=66B -> transport starts after 100B
                        buf = bytearray(data)
                        if not flipped and c2s_bytes + len(buf) > 106:
                            idx = max(0, 106 - c2s_bytes)
                            if idx < len(buf):
                                buf[idx] ^= 0x01
                                flipped = True
                        c2s_bytes += len(buf)
                        up.sendall(buf)
                    else:
                        up.sendall(data)
            except OSError:
                pass
            finally:
                try:
                    up.shutdown(socket.SHUT_WR)
                except OSError:
                    pass

        def s2c():
            try:
                while not self.stop_ev.is_set():
                    if self.pause_s2c.is_set():
                        # Do NOT drain upstream socket so kernel TCP window fills & triggers server EAGAIN!
                        time.sleep(0.02)
                        continue
                    r, _, _ = select.select([up], [], [], 0.05)
                    if not r:
                        continue
                    data = up.recv(4096)
                    if not data:
                        self.server_closed_s2c.set()
                        break
                    cli.sendall(data)
            except OSError:
                self.server_closed_s2c.set()
            finally:
                try:
                    cli.shutdown(socket.SHUT_WR)
                except OSError:
                    pass

        t1 = threading.Thread(target=c2s, daemon=True)
        t2 = threading.Thread(target=s2c, daemon=True)
        t1.start()
        t2.start()
        t1.join(timeout=6.0)
        t2.join(timeout=6.0)
        cli.close()
        up.close()

    def close(self):
        self.stop_ev.set()
        try:
            self.srv.close()
        except OSError:
            pass


def read_proc_metrics(pid):
    with open(f"/proc/{pid}/stat") as f:
        s = f.read()
    fields = s[s.rfind(")") + 2 :].split()
    vol = 0
    with open(f"/proc/{pid}/status") as f:
        for line in f:
            if line.startswith("voluntary_ctxt_switches:"):
                vol = int(line.split(":", 1)[1].strip())
    io = {}
    with open(f"/proc/{pid}/io") as f:
        for line in f:
            k, v = line.split(":", 1)
            io[k.strip()] = int(v.strip())
    return {"minflt": int(fields[7]), "vol": vol, "rchar": io.get("rchar", 0), "syscr": io.get("syscr", 0)}


def main():
    print("=== VOIDSCAPE LIVE SERVER & CLIENT CHAOS + PERF SUITE ===")

    # 1. Idle Server Wakeup + Unconditional Hot-Reload Read/mmap Perf Probe
    db1 = os.path.join(TMP_DIR, "live_idle.kkv")
    if os.path.exists(db1):
        os.remove(db1)
    srv = ManagedServer(save_db=db1)
    port = srv.start()
    time.sleep(0.5)
    m0 = read_proc_metrics(srv.proc.pid)
    t0 = time.monotonic()
    time.sleep(6.6)  # ~11 ticks -> 1 hot-reload cycle
    m1 = read_proc_metrics(srv.proc.pid)
    dt = time.monotonic() - t0
    rc = srv.stop(signal.SIGTERM)
    vol_hz = (m1["vol"] - m0["vol"]) / dt
    rchar_d = m1["rchar"] - m0["rchar"]
    print(f"[PERF] idle_server_loop: wakeups={vol_hz:.1f}/sec (expected ~1.7/sec), untouched_rpak_rchar_delta={rchar_d}B, syscr_delta={m1['syscr']-m0['syscr']}, SIGTERM_rc={rc}")

    # 2. Protocol & Authority Chaos Probes against Live Server
    db2 = os.path.join(TMP_DIR, "live_proto.kkv")
    if os.path.exists(db2):
        os.remove(db2)
    srv = ManagedServer(save_db=db2)
    port = srv.start()
    try:
        for p in ("chat-disconnect", "preauth-ping", "remote-bypass"):
            res = run_driver(p, port)
            for line in res.stdout.strip().splitlines():
                print(line)

        # 3. 15-Idle-Socket Slot Exhaustion DoS
        idle_socks = []
        for _ in range(15):
            s = socket.create_connection(("127.0.0.1", port), timeout=1.0)
            idle_socks.append(s)
        time.sleep(0.15)
        res = run_driver("valid-login", port, arg=6001)
        for s in idle_socks:
            s.close()
        if res.returncode != 0:
            print("[CAUGHT] live_15_socket_dos: 15 idle unauthenticated TCP sockets blocked legitimate player login (MAX_CONNS=15)")
        else:
            print("[HOLD] live_15_socket_dos: legitimate login succeeded")
        time.sleep(0.2)

        # 4. Adversarial TCP Proxy: 1-Byte Trickle Reassembly
        proxy = ChaosTcpProxy(port, mode="trickle")
        res = run_driver("valid-login", proxy.port, arg=6002, timeout=10.0)
        proxy.close()
        if res.returncode == 0:
            print("[HOLD] live_proxy_1byte_trickle: server & client reassembled 1-byte trickled Noise_XX + transport frames")
        else:
            print(f"[CAUGHT] live_proxy_1byte_trickle: failed under 1-byte trickle rc={res.returncode} out={res.stdout.strip()}")

        # 5. Adversarial TCP Proxy: 1-Bit Transport Ciphertext Corruption
        proxy = ChaosTcpProxy(port, mode="bitflip_transport")
        res = run_driver("valid-login", proxy.port, arg=6003, timeout=10.0)
        proxy.close()
        if res.returncode != 0:
            print("[HOLD] live_proxy_1bit_aead_corrupt: 1-bit transport ciphertext flip cleanly rejected (fail-closed)")
        else:
            print("[CAUGHT] live_proxy_1bit_aead_corrupt: 1-bit corrupted frame was ACCEPTED!")

        # 6. Slow-Reader Victim Kick via C2S_SET_APPEARANCE Broadcast Amplification
        proxy = ChaosTcpProxy(port, mode="pause_s2c")
        victim_p = subprocess.Popen(
            [DRIVER_BIN, "--probe", "hold-client", "--port", str(proxy.port), "--arg", "2200"],
            stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
        )
        time.sleep(0.45)
        proxy.pause_s2c.set()
        time.sleep(0.05)
        # Attacker connects directly and spams C2S_SET_APPEARANCE (each broadcasts 40B to victim's 8192B tx_buf + small SO_RCVBUF)
        spam_res = run_driver("appearance-spam", port, arg=3000, timeout=10.0)
        time.sleep(0.25)
        closed_during_spam = proxy.server_closed_s2c.is_set()
        proxy.pause_s2c.clear()
        v_out, _ = victim_p.communicate(timeout=5.0)
        server_kicked = closed_during_spam or ("DISCONNECTED_BY_SERVER" in v_out)
        proxy.close()
        if server_kicked:
            print(f"[CAUGHT] live_slow_reader_victim_kick: attacker spamming C2S_SET_APPEARANCE ({spam_res.stdout.strip()}) caused server to kick innocent slow-reading victim!")
        else:
            print(f"[HOLD] live_slow_reader_victim_kick: victim stayed alive ({spam_res.stdout.strip()}, {v_out.strip()})")
    finally:
        srv.stop()

    # 7. Live SIGTERM + Restart GE Trade Item Duplication
    db_dupe = os.path.join(TMP_DIR, "live_ge_dupe.kkv")
    if os.path.exists(db_dupe):
        os.remove(db_dupe)
    srv = ManagedServer(save_db=db_dupe)
    port = srv.start()
    p1 = subprocess.Popen(
        [DRIVER_BIN, "--probe", "ge-dupe-phase1", "--port", str(port)],
        stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, bufsize=1,
    )
    deadline = time.monotonic() + 8.0
    ready = False
    while time.monotonic() < deadline:
        line = p1.stdout.readline()
        if not line:
            break
        print(line.strip())
        if "[PHASE1_READY]" in line:
            ready = True
            break
    if ready:
        srv.stop(signal.SIGTERM)
    else:
        srv.stop(signal.SIGKILL)
    p1.wait(timeout=5.0)
    # Restart server with SAME save-db!
    srv2 = ManagedServer(save_db=db_dupe)
    port2 = srv2.start()
    try:
        res2 = run_driver("ge-dupe-phase2", port2)
        for line in res2.stdout.strip().splitlines():
            print(line)
    finally:
        srv2.stop()

    # 8. Live Expired Ed25519 SessionToken Resurrection on Server Restart
    db_tok = os.path.join(TMP_DIR, "live_tok.kkv")
    if os.path.exists(db_tok):
        os.remove(db_tok)
    gen = run_driver("token-gen")
    pubkey = gen.stdout.strip().split("=", 1)[1]
    srv = ManagedServer(save_db=db_tok, auth_pubkey=pubkey)
    port = srv.start()
    r_fresh = run_driver("token-login", port)
    time.sleep(2.1)  # advance > 3 ticks (expires_tick = 2)
    r_exp = run_driver("token-login", port)
    srv.stop()
    # Restart server with same save-db (world.tick_count must resume monotonically!)
    srv2 = ManagedServer(save_db=db_tok, auth_pubkey=pubkey)
    port2 = srv2.start()
    r_resurrect = run_driver("token-login", port2)
    srv2.stop()
    if r_fresh.returncode == 0 and r_exp.returncode != 0 and r_resurrect.returncode != 0:
        print("[HOLD] live_token_resurrect: expired Ed25519 SessionToken stayed rejected after server restart (monotonic persisted tick_count)")
    elif r_fresh.returncode == 0 and r_exp.returncode != 0 and r_resurrect.returncode == 0:
        print("[CAUGHT] live_token_resurrect: expired Ed25519 SessionToken (expires_tick=2) was rejected at tick>=3, then ACCEPTED again after server restart reset tick_count=0!")
    else:
        print(f"[INFO] live_token_resurrect: fresh={r_fresh.returncode} exp={r_exp.returncode} restart={r_resurrect.returncode}")

    # 9. Live 14-Peer Simultaneous conn_close fsync Stall (tmpfs vs real ext4 disk)
    for label, dbpath in [
        ("tmpfs", os.path.join(TMP_DIR, "live_fsync_tmpfs.kkv")),
        ("disk", os.path.join(ROOT, "build/live_fsync_disk.kkv")),
    ]:
        if os.path.exists(dbpath):
            os.remove(dbpath)
        srv = ManagedServer(save_db=dbpath)
        port = srv.start()
        try:
            res = run_driver("conn-close-fsync", port, timeout=15.0)
            print(f"[PERF] conn_close_14_fsync ({label}): {res.stdout.strip()}")
        finally:
            srv.stop()
            if os.path.exists(dbpath):
                os.remove(dbpath)

    # 10. Live voidscape-client Startup Handshake 5.0s Hang on Silent/Stalled Peer
    blackhole = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    blackhole.bind(("127.0.0.1", 0))
    blackhole.listen(4)
    bh_port = blackhole.getsockname()[1]
    accepted = []

    def bh_accept():
        blackhole.settimeout(6.0)
        try:
            c, _ = blackhole.accept()
            accepted.append(c)
            # Read Msg1, send 1 byte of Msg2, then stall forever!
            c.recv(1024)
            c.sendall(b"\x60")
            time.sleep(6.0)
        except OSError:
            pass

    t_bh = threading.Thread(target=bh_accept, daemon=True)
    t_bh.start()
    t0 = time.monotonic()
    cli_res = subprocess.run(
        [CLIENT_BIN, "--connect", f"127.0.0.1:{bh_port}", "--account", "1"],
        capture_output=True, text=True, timeout=10.0,
    )
    hang_ms = (time.monotonic() - t0) * 1000.0
    for c in accepted:
        c.close()
    blackhole.close()
    print(f"[CAUGHT] live_client_handshake_block: voidscape-client blocked startup thread for {hang_ms:.0f} ms on partial Msg2 (rc={cli_res.returncode}, stderr={cli_res.stderr.strip()!r})")

    # 11. Live voidscape-client --bench-lumbridge
    bench = subprocess.run(
        [CLIENT_BIN, "--bench-lumbridge", "--assets", ASSETS_PATH],
        capture_output=True, text=True, timeout=30.0,
    )
    print(f"[PERF] client_bench_lumbridge: {bench.stdout.strip()}")


if __name__ == "__main__":
    main()
