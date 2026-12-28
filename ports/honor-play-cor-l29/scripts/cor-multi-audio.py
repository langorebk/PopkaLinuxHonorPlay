#!/usr/bin/env python3
"""Honor Play COR-L29 Multi-Audio manager (PulseAudio module-combine-sink).

Enables simultaneous playback to multiple connected audio outputs (e.g. two
Bluetooth headsets, wired jack + BT, USB DAC + BT) via `cor_multi_out`.
Usage:
  cor-multi-audio.py status
  cor-multi-audio.py list
  cor-multi-audio.py enable [sink1,sink2,...]
  cor-multi-audio.py disable
  cor-multi-audio.py sync      # applies cor_features.multiAudio from cor_features.conf
"""
import configparser
import json
import os
import subprocess
import sys

COMBINE_NAME = "cor_multi_out"
CONF_PATH = "/var/lib/naomi/state/cor_features.conf"


def pactl(*args):
    env = os.environ.copy()
    env["LC_ALL"] = "C"
    env.setdefault("XDG_RUNTIME_DIR", "/run/xdg")
    if "PULSE_SERVER" not in env:
        sock = "/run/pulse/native" if os.path.exists("/run/pulse/native") else f"{env['XDG_RUNTIME_DIR']}/pulse/native"
        env["PULSE_SERVER"] = f"unix:{sock}"
    try:
        p = subprocess.run(["pactl", *args], env=env, capture_output=True, text=True, timeout=5, check=False)
        return p.returncode, p.stdout.strip(), p.stderr.strip()
    except (OSError, subprocess.TimeoutExpired) as exc:
        return 124, "", str(exc)


def list_physical_sinks():
    rc, out, _ = pactl("list", "short", "sinks")
    if rc != 0:
        return []
    sinks = []
    for line in out.splitlines():
        parts = line.split("\t")
        if len(parts) < 2:
            continue
        name = parts[1].strip()
        if name == COMBINE_NAME or name == "auto_null":
            continue
        sinks.append({"index": parts[0].strip(), "name": name, "state": parts[4].strip() if len(parts) > 4 else ""})
    return sinks


def find_combine_module():
    rc, out, _ = pactl("list", "short", "modules")
    if rc != 0:
        return ""
    for line in out.splitlines():
        parts = line.split("\t")
        if len(parts) >= 3 and "module-combine-sink" in parts[1] and f"sink_name={COMBINE_NAME}" in parts[2]:
            return parts[0].strip()
    return ""


def move_all_inputs_to(target: str):
    combine_mod = find_combine_module()
    rc, out, _ = pactl("list", "sink-inputs")
    if rc != 0:
        return
    cur_id = ""
    cur_mod = ""
    def maybe_move():
        if cur_id and cur_id.isdigit() and (not combine_mod or cur_mod != combine_mod):
            pactl("move-sink-input", cur_id, target)
    for line in out.splitlines():
        if line.startswith("Sink Input #"):
            maybe_move()
            cur_id = line.split("#", 1)[1].strip()
            cur_mod = ""
        else:
            s = line.strip()
            if s.startswith("Owner Module:"):
                cur_mod = s.split(":", 1)[1].strip()
    maybe_move()


def disable():
    mod_id = find_combine_module()
    if mod_id:
        pactl("unload-module", mod_id)
    sinks = list_physical_sinks()
    if sinks:
        pactl("set-default-sink", sinks[0]["name"])
        move_all_inputs_to(sinks[0]["name"])
    return {"enabled": False, "restored": sinks[0]["name"] if sinks else ""}


def enable(selected=None):
    sinks = list_physical_sinks()
    names = [s["name"] for s in sinks]
    if selected:
        chosen = [n for n in selected if n in names]
    else:
        chosen = names
    if not chosen:
        return {"enabled": False, "error": "no audio sinks found", "sinks": sinks}
    old_id = find_combine_module()
    if old_id:
        pactl("unload-module", old_id)
    slaves = ",".join(chosen)
    rc, out, err = pactl(
        "load-module",
        "module-combine-sink",
        f"sink_name={COMBINE_NAME}",
        "sink_properties=device.description=Multi-Audio",
        f"slaves={slaves}",
    )
    if rc != 0:
        return {"enabled": False, "error": err or "load-module failed", "slaves": chosen}
    pactl("set-default-sink", COMBINE_NAME)
    move_all_inputs_to(COMBINE_NAME)
    return {"enabled": True, "module_id": out, "slaves": chosen}


def status():
    mod_id = find_combine_module()
    return {"enabled": bool(mod_id), "module_id": mod_id, "sinks": list_physical_sinks()}


def sync_from_conf():
    want = False
    if os.path.exists(CONF_PATH):
        cp = configparser.ConfigParser()
        try:
            cp.read(CONF_PATH, encoding="utf-8")
            want = cp.getboolean("cor_features", "multiAudio", fallback=False)
        except (configparser.Error, ValueError, OSError):
            want = False
    return enable() if want else disable()


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else "status"
    if cmd == "list":
        res = list_physical_sinks()
    elif cmd == "status":
        res = status()
    elif cmd == "enable":
        sel = [s.strip() for s in sys.argv[2].split(",") if s.strip()] if len(sys.argv) > 2 else None
        res = enable(sel)
    elif cmd == "disable":
        res = disable()
    elif cmd == "sync":
        res = sync_from_conf()
    else:
        sys.stderr.write(f"unknown command: {cmd}\n")
        return 1
    print(json.dumps(res, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
