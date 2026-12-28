#!/usr/bin/env python3
"""Pack a standard Android v0 boot/recovery image for MediaTek MT6765 (Oppo A5s CPH1909)."""
import hashlib
import struct
import sys

def pad_up(data: bytes, page: int) -> bytes:
    rem = len(data) % page
    return data + (b"\x00" * (page - rem) if rem else b"")

def main():
    if len(sys.argv) != 4:
        print("Usage: make_bootimg.py <Image.gz-dtb> <initrd.img> <out.img>", file=sys.stderr)
        sys.exit(1)

    kernel = open(sys.argv[1], "rb").read()
    ramdisk = open(sys.argv[2], "rb").read()
    page = 2048

    kaddr = 0x40080000
    raddr = 0x55000000
    saddr = 0x40f78000
    tags = 0x54000000
    os_ver = 0x2004063c
    cmdline = b"bootopt=64S3,32N2,64N2 buildvariant=user loglevel=8 selinux=0 systemd.unified_cgroup_hierarchy=0 systemd.legacy_systemd_cgroup_controller=yes root=/dev/ram0 rw clk_ignore_unused"

    h = hashlib.sha1()
    h.update(kernel)
    h.update(struct.pack("<I", len(kernel)))
    h.update(ramdisk)
    h.update(struct.pack("<I", len(ramdisk)))
    h.update(struct.pack("<I", 0))  # second_size
    digest = h.digest().ljust(32, b"\x00")

    hdr = struct.pack(
        "<8s10I16s512s32s1024s",
        b"ANDROID!",
        len(kernel), kaddr,
        len(ramdisk), raddr,
        0, saddr,
        tags, page,
        0, os_ver,
        b"".ljust(16, b"\x00"),
        cmdline.ljust(512, b"\x00")[:512],
        digest,
        b"\x00" * 1024,
    )

    out = pad_up(hdr, page) + pad_up(kernel, page) + pad_up(ramdisk, page)
    open(sys.argv[3], "wb").write(out)
    print(f"Wrote {sys.argv[3]} ({len(out)} bytes, kernel={len(kernel)}, ramdisk={len(ramdisk)})")

if __name__ == "__main__":
    main()
