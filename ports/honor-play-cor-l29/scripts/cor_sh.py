#!/usr/bin/env python3
"""Minimal raw TCP telnet shell client for Honor Play COR-L29 (192.168.2.15:23)."""
import re
import socket
import sys
import time

HOST = "192.168.2.15"
PORT = 23
END_MARKER = "__COR_END_MARKER_9917__"
END_RE = re.compile(rb"(?:^|\n)" + END_MARKER.encode() + rb":\d+\r?\n")


def run_cmd(cmd: str, timeout: float = 15.0) -> str:
    s = socket.create_connection((HOST, PORT), timeout=5)
    try:
        s.settimeout(0.5)
        buf = bytearray()

        def drain(wait_s: float = 0.3):
            t0 = time.time()
            while time.time() - t0 < wait_s:
                try:
                    data = s.recv(4096)
                    if not data:
                        break
                    # Strip telnet IAC negotiations (FF xx xx) and reply WONT/DONT
                    i = 0
                    while i < len(data):
                        if data[i] == 0xFF and i + 2 < len(data):
                            verb, opt = data[i + 1], data[i + 2]
                            if verb == 0xFD:  # DO -> WONT
                                s.sendall(bytes([0xFF, 0xFC, opt]))
                            elif verb == 0xFB:  # WILL -> DONT
                                s.sendall(bytes([0xFF, 0xFE, opt]))
                            i += 3
                        else:
                            buf.append(data[i])
                            i += 1
                    if wait_s > 1.0 and END_RE.search(buf):
                        return
                except socket.timeout:
                    if END_RE.search(buf):
                        break
                except OSError:
                    break

        drain(0.6)
        buf.clear()
        payload = f"{cmd}\necho {END_MARKER}:$?\n".encode("utf-8")
        s.sendall(payload)
        drain(timeout)
    finally:
        s.close()
    text = buf.decode("utf-8", errors="replace").replace("\r", "")
    lines = text.splitlines()
    out = []
    for line in lines:
        if END_MARKER in line:
            if line.startswith(END_MARKER + ":"):
                break
            continue
        out.append(line)
    # Strip echoed command header if present
    return "\n".join(out)


if __name__ == "__main__":
    cmd = " ".join(sys.argv[1:]) if len(sys.argv) > 1 else "uname -a"
    print(run_cmd(cmd))
