#!/usr/bin/env python3
"""Read Honor Play COR-L29 physical volume buttons (hisi_gpio_key)
and forward VolumeUp / VolumeDown to org.naomi.Phone.Audio over system D-Bus."""
import glob
import os
import signal
import struct
import subprocess
import time

DEFAULT_DEV = "/dev/input/event1"
EV_KEY = 1
KEY_VOLUMEDOWN = 114
KEY_VOLUMEUP = 115
FMT = "qqHHi"
SIZE = struct.calcsize(FMT)
MIN_REPEAT_GAP = 0.08


def find_vol_dev() -> str:
    for name_path in sorted(glob.glob("/sys/class/input/event*/device/name")):
        try:
            with open(name_path, "r", encoding="utf-8") as f:
                name = f.read().strip()
            if "hisi_gpio_key" in name or "gpio-keys" in name:
                ev = os.path.basename(os.path.dirname(os.path.dirname(name_path)))
                cand = f"/dev/input/{ev}"
                if os.path.exists(cand):
                    return cand
        except OSError:
            continue
    return DEFAULT_DEV


def call_audio(method: str):
    try:
        subprocess.Popen(
            [
                "dbus-send", "--system", "--type=method_call", "--dest=org.naomi.Phone",
                "/org/naomi/Phone/Audio", f"org.naomi.Phone.Audio.{method}",
            ],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            close_fds=True,
        )
    except OSError:
        pass


def main():
    if hasattr(signal, "SIGCHLD") and hasattr(signal, "SIG_IGN"):
        signal.signal(signal.SIGCHLD, signal.SIG_IGN)
    last_ts = 0.0
    while True:
        dev = find_vol_dev()
        while not os.path.exists(dev):
            time.sleep(1.0)
            dev = find_vol_dev()
        try:
            fd = os.open(dev, os.O_RDONLY)
        except OSError:
            time.sleep(1.0)
            continue
        try:
            while True:
                data = os.read(fd, SIZE)
                if not data:
                    break
                if len(data) < SIZE:
                    continue
                _, _, ev_type, code, value = struct.unpack(FMT, data)
                if ev_type == EV_KEY and value in (1, 2):
                    now = time.monotonic()
                    if value == 2 and now - last_ts < MIN_REPEAT_GAP:
                        continue
                    last_ts = now
                    if code == KEY_VOLUMEUP:
                        call_audio("VolumeUp")
                    elif code == KEY_VOLUMEDOWN:
                        call_audio("VolumeDown")
        except OSError:
            time.sleep(1.0)
        finally:
            os.close(fd)


if __name__ == "__main__":
    main()
