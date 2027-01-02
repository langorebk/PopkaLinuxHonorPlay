#!/usr/bin/env python3
"""Pack out/kernel-cor-unbound-v5.img preserving stock/v4 2048-byte bootimg header verbatim."""
import hashlib, struct, subprocess

V4 = "/mnt/d/BRED/honor-play-port/out/kernel-cor-unbound-v4.img"
V5 = "/mnt/d/BRED/honor-play-port/out/kernel-cor-unbound-v5.img"
IMG_GZ = "/root/cor-port/kernel/out/arch/arm64/boot/Image.gz"

v4_hdr = open(V4, "rb").read(2048)
kernel = open(IMG_GZ, "rb").read()
hdr = bytearray(v4_hdr)
struct.pack_into("<I", hdr, 8, len(kernel))

page = 2048
pad_len = (page - (len(kernel) % page)) % page
out = bytes(hdr) + kernel + (b"\x00" * pad_len)
open(V5, "wb").write(out)

sha = hashlib.sha256(out).hexdigest()
print(f"V4 ksize={struct.unpack_from('<I', v4_hdr, 8)[0]} raddr={hex(struct.unpack_from('<I', v4_hdr, 20)[0])} saddr={hex(struct.unpack_from('<I', v4_hdr, 28)[0])}")
print(f"V5 ksize={len(kernel)} raddr={hex(struct.unpack_from('<I', hdr, 20)[0])} saddr={hex(struct.unpack_from('<I', hdr, 28)[0])}")
print(f"V5 total={len(out)} bytes SHA256={sha}")
