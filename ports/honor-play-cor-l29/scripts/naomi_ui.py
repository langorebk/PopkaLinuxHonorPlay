#!/usr/bin/env python3
"""Pixel-exact touch injection (event5), power key wake (event2), and native SIGUSR2 PNG capture for Honor Play COR-L29."""
import os
import socket
import struct
import sys
import time

sys.path.insert(0, os.path.dirname(__file__))
from cor_sh import run_cmd

OUT_DIR = r"d:\BRED\honor-play-port\out\shots"
os.makedirs(OUT_DIR, exist_ok=True)


def shell_pid() -> str:
    out = run_cmd("ps | awk '/[o]pt\\/naomi\\/app\\/naomi-shell$/ {print $1}'").strip()
    pids = [ln.strip() for ln in out.splitlines() if ln.strip().isdigit()]
    return pids[-1] if pids else ""


def inject_key(dev: str, code: int, hold_s: float = 0.08):
    cmd = f"""chroot /mnt/r /usr/bin/python3 -c '
import os, struct, time
fd = os.open("{dev}", os.O_WRONLY)
try:
    def ev(t, c, v):
        now = time.time()
        s = int(now); us = int((now - s) * 1e6)
        os.write(fd, struct.pack("qqHHi", s, us, t, c, v))
    ev(1, {code}, 1); ev(0, 0, 0)
    time.sleep({hold_s})
    ev(1, {code}, 0); ev(0, 0, 0)
finally:
    os.close(fd)
'"""
    run_cmd(cmd, timeout=10)


def wake():
    # Power key code 116 on /dev/input/event2 (hisi_on)
    inject_key("/dev/input/event2", 116, 0.08)
    time.sleep(0.6)


def tap(x: int, y: int, hold_s: float = 0.08):
    # huawei,ts_kit is Protocol Type A converted by mtdev inside Qt evdevtouch:
    # ABS_MT_TRACKING_ID(0x39), ABS_MT_POSITION_X(0x35), ABS_MT_POSITION_Y(0x36),
    # ABS_MT_TOUCH_MAJOR(0x30), ABS_MT_PRESSURE(0x3a), SYN_MT_REPORT(0,2), BTN_TOUCH(1,0x14a), SYN_REPORT(0,0)
    cmd = f"""chroot /mnt/r /usr/bin/python3 -c '
import os, struct, time
fd = os.open("/dev/input/event5", os.O_WRONLY)
try:
    def ev(t, c, v):
        now = time.time()
        s = int(now); us = int((now - s) * 1e6)
        os.write(fd, struct.pack("qqHHi", s, us, t, c, v))
    ev(3, 0x39, 1)
    ev(3, 0x35, {x})
    ev(3, 0x36, {y})
    ev(3, 0x30, 20)
    ev(3, 0x3a, 80)
    ev(0, 2, 0)         # SYN_MT_REPORT
    ev(1, 0x14a, 1)     # BTN_TOUCH = 1
    ev(0, 0, 0)         # SYN_REPORT
    time.sleep({hold_s})
    ev(0, 2, 0)         # empty SYN_MT_REPORT = release
    ev(1, 0x14a, 0)     # BTN_TOUCH = 0
    ev(0, 0, 0)         # SYN_REPORT
finally:
    os.close(fd)
'"""
    run_cmd(cmd, timeout=10)


def swipe(x1: int, y1: int, x2: int, y2: int, steps: int = 12, dt: float = 0.015):
    steps = max(1, int(steps))
    cmd = f"""chroot /mnt/r /usr/bin/python3 -c '
import os, struct, time
fd = os.open("/dev/input/event5", os.O_WRONLY)
try:
    def ev(t, c, v):
        now = time.time()
        s = int(now); us = int((now - s) * 1e6)
        os.write(fd, struct.pack("qqHHi", s, us, t, c, v))
    for i in range({steps}+1):
        x = int({x1} + ({x2}-{x1})*i/{steps})
        y = int({y1} + ({y2}-{y1})*i/{steps})
        ev(3, 0x39, 1)
        ev(3, 0x35, x)
        ev(3, 0x36, y)
        ev(3, 0x30, 20)
        ev(3, 0x3a, 80)
        ev(0, 2, 0)
        if i == 0:
            ev(1, 0x14a, 1)
        ev(0, 0, 0)
        time.sleep({dt})
    ev(0, 2, 0)
    ev(1, 0x14a, 0)
    ev(0, 0, 0)
finally:
    os.close(fd)
'"""
    run_cmd(cmd, timeout=10)


def shot(name: str, port: int = 8085) -> str:
    pid = shell_pid()
    if not pid:
        raise RuntimeError("naomi-shell not running")
    # Real PID is the child naomi-shell (dbus-run-session is parent)
    run_cmd(f"rm -f /mnt/r/tmp/naomi-shot.png; kill -USR2 {pid}; sleep 0.9", timeout=10)
    out = run_cmd("ls -la /mnt/r/tmp/naomi-shot.png 2>/dev/null").strip()
    if "naomi-shot.png" not in out:
        raise RuntimeError(f"screenshot missing for pid={pid}: {out}")
    run_cmd(
        f'chroot /mnt/r /usr/bin/python3 -c "import socket; s=socket.socket(); s.settimeout(10); '
        f's.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1); s.bind((\'0.0.0.0\',{port})); '
        f's.listen(1); c,_=s.accept(); c.sendall(open(\'/tmp/naomi-shot.png\',\'rb\').read()); c.close(); s.close()" >/dev/null 2>&1 &',
        timeout=5,
    )
    buf = bytearray()
    last_err = None
    for _ in range(6):
        time.sleep(0.25)
        try:
            with socket.create_connection(("192.168.2.15", port), timeout=5) as s:
                while True:
                    ch = s.recv(65536)
                    if not ch:
                        break
                    buf.extend(ch)
            last_err = None
            break
        except OSError as exc:
            last_err = exc
    if last_err is not None:
        raise last_err
    safe_name = os.path.basename(name) or "shot"
    dest = os.path.join(OUT_DIR, f"{safe_name}.png")
    with open(dest, "wb") as f:
        f.write(buf)
    print(f"SHOT {safe_name}: {len(buf)} bytes -> {dest}")
    return dest


if __name__ == "__main__":
    action = sys.argv[1]
    if action == "wake":
        wake()
    elif action == "tap":
        tap(int(sys.argv[2]), int(sys.argv[3]))
    elif action == "swipe":
        swipe(int(sys.argv[2]), int(sys.argv[3]), int(sys.argv[4]), int(sys.argv[5]))
    elif action == "shot":
        shot(sys.argv[2])
    elif action == "pid":
        print(shell_pid())
