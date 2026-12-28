#!/usr/bin/env python3
"""Honor Play COR-L29 (Hi1102) safe direct Wi-Fi helper.

Avoids `wpa_supplicant -u` (D-Bus mode), which triggers an unkillable R-state
kernel spinloop holding the nl80211 mutex on Kirin 970 Linux 4.9.148+.
Uses `iw` for scanning and `wpa_supplicant -Dnl80211 -iwlan0 -c /etc/cor-wifi.conf`
for connecting.
"""
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import time

IFACE = "wlan0"
CONF = "/etc/cor-wifi.conf"
CTRL_DIR = "/run/wpa_supplicant"
LOG = "/tmp/cor-wpa.log"


def run(cmd, timeout=12):
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout, check=False)
        return p.returncode, p.stdout, p.stderr
    except (subprocess.TimeoutExpired, FileNotFoundError) as exc:
        return 124, "", str(exc)


def ensure_up():
    run(["ip", "link", "set", IFACE, "up"], timeout=5)


def scan():
    ensure_up()
    rc, out, err = run(["iw", "dev", IFACE, "scan"], timeout=10)
    if rc != 0:
        return {"ok": False, "error": err.strip() or "iw scan failed", "networks": []}
    nets = []
    cur = None
    for line in out.splitlines():
        m = re.match(r"^BSS ([0-9a-f:]{17})", line)
        if m:
            if cur and cur.get("ssid"):
                nets.append(cur)
            cur = {"bssid": m.group(1), "ssid": "", "signal": -100, "secure": False}
            continue
        if cur is None:
            continue
        s = line.strip()
        if s.startswith("SSID: "):
            cur["ssid"] = s[6:].strip()
        elif s.startswith("signal: "):
            try:
                cur["signal"] = float(s.split()[1])
            except Exception:
                pass
        elif s.startswith(("RSN:", "WPA:")):
            cur["secure"] = True
    if cur and cur.get("ssid"):
        nets.append(cur)
    # Deduplicate by SSID keeping strongest signal
    best = {}
    for n in nets:
        ssid = n["ssid"]
        if ssid not in best or n["signal"] > best[ssid]["signal"]:
            best[ssid] = n
    ordered = sorted(best.values(), key=lambda x: x["signal"], reverse=True)
    return {"ok": True, "networks": ordered}


def stop_wpa():
    run(["wpa_cli", "-p", CTRL_DIR, "-i", IFACE, "terminate"], timeout=5)
    time.sleep(0.3)
    # Kill orphaned wpa_supplicant or DHCP clients bound to wlan0 so they do not fight Hi1102
    for pat in (f"wpa_supplicant.*{IFACE}", f"dhclient.*{IFACE}", f"udhcpc.*{IFACE}"):
        run(["pkill", "-TERM", "-f", pat], timeout=3)
    time.sleep(0.2)
    run(["rm", "-f", os.path.join(CTRL_DIR, IFACE)], timeout=3)
    run(["ip", "addr", "flush", "dev", IFACE], timeout=3)


def iface_ipv4() -> str:
    rc, out, _ = run(["ip", "-4", "-o", "addr", "show", "dev", IFACE], timeout=3)
    if rc == 0:
        m = re.search(r"inet\s+(\d+\.\d+\.\d+\.\d+)", out)
        if m:
            return m.group(1)
    return ""


def status():
    rc, out, _ = run(["wpa_cli", "-p", CTRL_DIR, "-i", IFACE, "status"], timeout=5)
    info = {"connected": False, "state": "DISCONNECTED", "ssid": "", "ip": ""}
    if rc == 0:
        for line in out.splitlines():
            if "=" in line:
                k, v = line.split("=", 1)
                if k == "wpa_state":
                    info["state"] = v
                    info["connected"] = v == "COMPLETED"
                elif k == "ssid":
                    info["ssid"] = v
                elif k == "ip_address":
                    info["ip"] = v
    if info["connected"] and not info["ip"]:
        info["ip"] = iface_ipv4()
    return info


def connect(ssid: str, psk: str = ""):
    if not ssid or any(ch in ssid for ch in ("\n", "\r", "\x00")):
        return {"ok": False, "error": "invalid SSID"}
    ensure_up()
    stop_wpa()
    os.makedirs(CTRL_DIR, exist_ok=True)
    if psk:
        if any(ch in psk for ch in ("\n", "\r", "\x00")):
            return {"ok": False, "error": "invalid passphrase"}
        if not (8 <= len(psk) <= 63):
            return {"ok": False, "error": "passphrase must be 8..63 characters"}
        # Derive PMK in Python so plaintext PSK never appears in /proc/<pid>/cmdline
        ssid_bytes = ssid.encode("utf-8")
        ssid_hex = ssid_bytes.hex()
        pmk = hashlib.pbkdf2_hmac("sha1", psk.encode("utf-8"), ssid_bytes, 4096, 32).hex()
        net_cfg = f"network={{\n\tssid={ssid_hex}\n\tpsk={pmk}\n}}"
    else:
        ssid_hex = ssid.encode("utf-8").hex()
        net_cfg = f"network={{\n\tssid={ssid_hex}\n\tkey_mgmt=NONE\n}}"
    fd = os.open(CONF, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        f.write(
            f"ctrl_interface={CTRL_DIR}\n"
            "update_config=1\n"
            "p2p_disabled=1\n"
            "disable_scan_offload=1\n"
            "eapol_version=1\n"
            "fast_reauth=1\n"
            "pmf=1\n"
            "ap_scan=1\n\n"
            f"{net_cfg}\n"
        )
    os.chmod(CONF, 0o600)
    try:
        if os.path.exists(LOG) and os.path.getsize(LOG) > 512 * 1024:
            with open(LOG, "wb"):
                pass
    except OSError:
        pass
    rc, _, err = run(
        ["wpa_supplicant", "-B", "-Dnl80211", f"-i{IFACE}", "-c", CONF, "-f", LOG],
        timeout=10,
    )
    if rc != 0:
        return {"ok": False, "error": err.strip() or "wpa_supplicant start failed"}
    for _ in range(15):
        time.sleep(0.7)
        st = status()
        if st["connected"]:
            break
    # Request IPv4 lease via dhclient / udhcpc / busybox udhcpc
    st = status()
    if st["connected"]:
        if shutil.which("dhclient"):
            run(["dhclient", "-1", IFACE], timeout=15)
        elif shutil.which("udhcpc"):
            run(["udhcpc", "-b", "-n", "-i", IFACE], timeout=15)
        elif shutil.which("busybox"):
            run(["busybox", "udhcpc", "-b", "-n", "-i", IFACE], timeout=15)
        st = status()
        if not st.get("ip"):
            st["ip"] = iface_ipv4()
    if not st["connected"] or not st.get("ip"):
        stop_wpa()
        return {"ok": False, "status": st}
    return {"ok": True, "status": st}


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else "status"
    if cmd == "scan":
        res = scan()
    elif cmd == "status":
        res = status()
    elif cmd == "connect":
        if len(sys.argv) < 3:
            sys.stderr.write("usage: cor-wifi.py connect <ssid> [psk]\n")
            return 1
        psk = sys.argv[3] if len(sys.argv) > 3 else ""
        if psk == "-":
            psk = sys.stdin.readline().rstrip("\r\n")
        res = connect(sys.argv[2], psk)
    elif cmd == "disconnect":
        stop_wpa()
        res = {"ok": True, "state": "DISCONNECTED"}
    else:
        sys.stderr.write(f"unknown command: {cmd}\n")
        return 1
    print(json.dumps(res, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
