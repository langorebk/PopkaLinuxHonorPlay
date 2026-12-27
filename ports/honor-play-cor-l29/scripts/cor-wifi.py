#!/usr/bin/env python3
"""Honor Play COR-L29 (Hi1102) safe direct Wi-Fi helper.

Avoids `wpa_supplicant -u` (D-Bus mode), which triggers an unkillable R-state
kernel spinloop holding the nl80211 mutex on Kirin 970 Linux 4.9.148+.
Uses `iw` for scanning and `wpa_supplicant -Dnl80211 -iwlan0 -c /etc/cor-wifi.conf`
for connecting.
"""
import json
import os
import re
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
    run(["rm", "-f", os.path.join(CTRL_DIR, IFACE)], timeout=3)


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
        rc, block, err = run(["wpa_passphrase", ssid, psk], timeout=5)
        if rc != 0:
            return {"ok": False, "error": err.strip() or "wpa_passphrase failed"}
        ssid_hex = ssid.encode("utf-8").hex()
        psk_lines = [ln for ln in block.splitlines() if ln.strip().startswith("psk=")]
        if not psk_lines:
            return {"ok": False, "error": "wpa_passphrase returned no psk"}
        net_cfg = f"network={{\n\tssid={ssid_hex}\n\t{psk_lines[0].strip()}\n}}"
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
    if status()["connected"]:
        if run(["which", "dhclient"], timeout=3)[0] == 0:
            run(["dhclient", "-1", IFACE], timeout=15)
        elif run(["which", "udhcpc"], timeout=3)[0] == 0:
            run(["udhcpc", "-n", "-q", "-i", IFACE], timeout=15)
        elif run(["which", "busybox"], timeout=3)[0] == 0:
            run(["busybox", "udhcpc", "-n", "-q", "-i", IFACE], timeout=15)
    return {"ok": status()["connected"], "status": status()}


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
        res = connect(sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else "")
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
