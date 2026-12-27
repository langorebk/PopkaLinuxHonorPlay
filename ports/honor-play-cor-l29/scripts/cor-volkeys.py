#!/usr/bin/env python3
"""Read Honor Play COR-L29 physical volume buttons (/dev/input/event1, hisi_gpio_key)
and forward VolumeUp / VolumeDown to org.naomi.Phone.Audio over system D-Bus."""
import os
import struct
import subprocess
import time

DEV = "/dev/input/event1"
EV_KEY = 1
KEY_VOLUMEDOWN = 114
KEY_VOLUMEUP = 115
FMT = "qqHHi"
SIZE = struct.calcsize(FMT)


def call_audio(method: str):
    try:
        subprocess.run(
            [
                "dbus-send", "--system", "--type=method_call", "--dest=org.naomi.Phone",
                "/org/naomi/Phone/Audio", f"org.naomi.Phone.Audio.{method}",
            ],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=2,
            check=False,
        )
    except (OSError, subprocess.TimeoutExpired):
        pass


def main():
    while True:
        while not os.path.exists(DEV):
            time.sleep(1.0)
        try:
            fd = os.open(DEV, os.O_RDONLY)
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
