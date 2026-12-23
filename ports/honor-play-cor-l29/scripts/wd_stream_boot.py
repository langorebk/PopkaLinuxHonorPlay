#!/usr/bin/env python3
"""Launch Waydroid on COR-L29 while streaming live kmsg + logcat to PC disk."""
import os
import socket
import threading
import time

HOST = "192.168.2.15"
PORT = 23
OUT_DIR = os.path.join(os.path.dirname(__file__), "..", "out")
os.makedirs(OUT_DIR, exist_ok=True)
KMSG_LOG = os.path.join(OUT_DIR, "wd_live_kmsg.log")
LOGCAT_LOG = os.path.join(OUT_DIR, "wd_live_logcat.log")

stop_evt = threading.Event()


def open_telnet():
    s = socket.create_connection((HOST, PORT), timeout=5)
    s.settimeout(0.5)
    t0 = time.time()
    while time.time() - t0 < 0.6:
        try:
            d = s.recv(4096)
            if not d:
                break
            i = 0
            while i < len(d):
                if d[i] == 0xFF and i + 2 < len(d):
                    v, o = d[i + 1], d[i + 2]
                    if v == 0xFD:
                        s.sendall(bytes([0xFF, 0xFC, o]))
                    elif v == 0xFB:
                        s.sendall(bytes([0xFF, 0xFE, o]))
                    i += 3
                else:
                    i += 1
        except socket.timeout:
            break
    return s


def stream_cmd(cmd: str, out_path: str, label: str):
    try:
        s = open_telnet()
        s.sendall((cmd + "\n").encode("utf-8"))
        with open(out_path, "wb") as f:
            while not stop_evt.is_set():
                try:
                    data = s.recv(4096)
                    if not data:
                        print(f"[{label}] EOF")
                        break
                    # strip telnet IACs
                    clean = bytearray()
                    i = 0
                    while i < len(data):
                        if data[i] == 0xFF and i + 2 < len(data):
                            i += 3
                        else:
                            clean.append(data[i])
                            i += 1
                    f.write(clean)
                    f.flush()
                except socket.timeout:
                    continue
                except OSError as e:
                    print(f"[{label}] socket err: {e}")
                    break
        s.close()
    except Exception as e:
        print(f"[{label}] failed: {e}")


def run_once(cmd: str, timeout: float = 15.0) -> str:
    s = open_telnet()
    marker = "__WD_END_4412__"
    s.sendall(f"{cmd}\necho {marker}:$?\n".encode("utf-8"))
    buf = bytearray()
    t0 = time.time()
    while time.time() - t0 < timeout:
        try:
            d = s.recv(4096)
            if not d:
                break
            buf.extend(d)
            if f"{marker}:".encode() in buf:
                break
        except socket.timeout:
            continue
        except OSError:
            break
    s.close()
    return buf.decode("utf-8", errors="replace").replace("\r", "")


if __name__ == "__main__":
    t_kmsg = threading.Thread(
        target=stream_cmd,
        args=(
            "chroot /mnt/r /usr/bin/python3 -u -c \"import os; f=open('/proc/kmsg','rb',0); [os.write(1,f.read(4096)) for _ in iter(int,1)]\"",
            KMSG_LOG,
            "kmsg",
        ),
        daemon=True,
    )
    t_kmsg.start()
    time.sleep(0.5)

    start_sh = r"""
chmod 666 /dev/anbox-binder /dev/anbox-vndbinder /dev/anbox-hwbinder /dev/mali0 /dev/ashmem /dev/ion /dev/fuse /dev/uhid /dev/net/tun
chroot /mnt/r /usr/lib/waydroid/data/scripts/waydroid-net.sh start
rm -f /mnt/r/root/.local/share/waydroid/data/tombstones/tombstone_* /mnt/r/tmp/wd-lxc.log
sync
/mnt/r/lib/ld-linux-aarch64.so.1 --library-path /mnt/r/lib/aarch64-linux-gnu:/mnt/r/usr/lib/aarch64-linux-gnu /mnt/r/usr/bin/python3 -c '
import ctypes, os
libc = ctypes.CDLL("libc.so.6", use_errno=True)
MS_REC, MS_MOVE, MS_PRIVATE = 16384, 8192, 1<<18
assert libc.unshare(0x00020000) == 0, ctypes.get_errno()
assert libc.mount(b"", b"/", None, MS_REC | MS_PRIVATE, None) == 0, ctypes.get_errno()
os.chdir("/mnt/r")
assert libc.mount(b".", b"/", None, MS_MOVE, None) == 0, ctypes.get_errno()
os.chroot(".")
os.chdir("/")
os.execv("/usr/bin/lxc-start", ["lxc-start", "-P", "/var/lib/waydroid/lxc", "-n", "waydroid", "-d", "-l", "INFO", "-o", "/tmp/wd-lxc.log"])
'
sleep 2
chroot /mnt/r lxc-info -P /var/lib/waydroid/lxc -n waydroid -pH
"""
    res = run_once(start_sh, 15.0)
    print("START OUTPUT:\n" + res[-400:])

    # Find WPID
    wpid = ""
    for line in res.splitlines():
        s = line.strip()
        if s.isdigit():
            wpid = s
    print("WPID:", wpid)

    t_lc = None
    if wpid:
        lc_cmd = f"chroot /mnt/r nsenter -t {wpid} -r -m -p -u -i -n -- /system/bin/logcat -v threadtime"
        t_lc = threading.Thread(
            target=stream_cmd, args=(lc_cmd, LOGCAT_LOG, "logcat"), daemon=True
        )
        t_lc.start()

    # Poll boot completion every 2s for up to 60s
    alive = True
    for i in range(30):
        time.sleep(2)
        try:
            chk = run_once(
                f"awk '/^(MemFree|MemAvailable|Cached|SwapFree):/{{print}}' /proc/meminfo; chroot /mnt/r lxc-info -P /var/lib/waydroid/lxc -n waydroid -s; "
                f"echo BC=$(chroot /mnt/r nsenter -t {wpid} -r -m -p -u -i -n -- /system/bin/getprop sys.boot_completed)",
                8.0,
            )
            print(f"--- t={ (i+1)*2 }s ---")
            for l in chk.splitlines():
                ls = l.strip()
                if any(k in ls for k in ("MemFree:", "MemAvailable:", "Cached:", "SwapFree:", "State:", "BC=")) and "echo" not in ls and "WD_END" not in ls and "awk" not in ls:
                    print(" ", ls)
            if any(l.strip() == "BC=1" for l in chk.splitlines()):
                print("BOOT COMPLETED!")
                break
        except Exception as e:
            print(f"CONNECTION LOST at t={(i+1)*2}s: {e}")
            alive = False
            break

    stop_evt.set()
    t_kmsg.join(timeout=1.5)
    if t_lc:
        t_lc.join(timeout=1.5)
    print(f"DONE alive={alive} kmsg_bytes={os.path.getsize(KMSG_LOG) if os.path.exists(KMSG_LOG) else 0} logcat_bytes={os.path.getsize(LOGCAT_LOG) if os.path.exists(LOGCAT_LOG) else 0}")
