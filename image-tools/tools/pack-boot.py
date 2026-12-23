#!/usr/bin/env python3
"""Assemble Android v4 image files using AOSP mkbootimg. No device access."""
import argparse
import hashlib
from pathlib import Path
import re
import shutil
import stat
import struct
import subprocess
import sys
import tempfile


def regular(path):
    p = Path(path)
    if not p.is_file() or not stat.S_ISREG(p.stat().st_mode):
        raise ValueError(f"Expected a regular file: {p}")
    return p.resolve()


def hashfile(path):
    digest = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def emit_lz4(src, dst):
    with open(dst, "wb") as out:
        subprocess.run(["lz4", "-l", "-9", "-c", str(src)], stdout=out, check=True)


def positive(value):
    i = int(value, 0)
    if i <= 0:
        raise argparse.ArgumentTypeError("expected a positive size")
    return i


def address(value):
    i = int(value, 0)
    if not 0 <= i <= 0xffffffff:
        raise argparse.ArgumentTypeError("expected a 32-bit nonnegative address")
    return hex(i)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--mkbootimg", type=regular, required=True, help="AOSP mkbootimg.py with v4 support")
    p.add_argument("--kernel-image", type=regular, required=True, help="Uncompressed ARM64 Image")
    p.add_argument("--vendor-cpio", type=regular, required=True, help="Locally built newc vendor ramdisk")
    p.add_argument("--dtb", type=regular, required=True, help="Matching board DTB")
    p.add_argument("--vendor-cmdline-file", type=regular)
    p.add_argument("--boot-cmdline-file", type=regular)
    p.add_argument("--vendor-bootconfig", type=regular)
    p.add_argument("--vendor-pagesize", choices=["2048", "4096", "8192", "16384"], required=True)
    p.add_argument("--kernel-addr", type=address, required=True)
    p.add_argument("--ramdisk-addr", type=address, required=True)
    p.add_argument("--dtb-addr", type=address, required=True)
    p.add_argument("--tags-addr", type=address, required=True)
    p.add_argument("--ramdisk-name", required=True, help="Name of the one platform fragment, or '' for empty")
    p.add_argument("--board", default="")
    p.add_argument("--boot-max-bytes", type=positive, required=True)
    p.add_argument("--vendor-max-bytes", type=positive, required=True)
    p.add_argument("--out", type=Path, required=True, help="New output directory; must not exist")
    a = p.parse_args()
    for value, label, maxlen in [(a.ramdisk_name, "ramdisk name", 31), (a.board, "board", 15)]:
        if not re.fullmatch(r"[A-Za-z0-9_.-]*", value) or len(value) > maxlen:
            p.error(f"invalid {label}")
    with a.kernel_image.open("rb") as f:
        f.seek(56)
        if f.read(4) != b"ARM\x64":
            p.error("input is not an uncompressed ARM64 Image")
    with a.dtb.open("rb") as f:
        hdr = f.read(8)
        if len(hdr) != 8 or hdr[:4] != b"\xd0\x0d\xfe\xed" or not 40 <= int.from_bytes(hdr[4:8], "big") <= a.dtb.stat().st_size:
            p.error("invalid input DTB header")
    with a.vendor_cpio.open("rb") as f:
        if f.read(6) != b"070701":
            p.error("input vendor ramdisk is not uncompressed newc")

    def cmdline(path):
        if path is None:
            return ""
        value = path.read_text(encoding="ascii").removesuffix("\n")
        if len(value) > 1535 or any(not 32 <= ord(c) <= 126 for c in value):
            p.error("command line must be one printable ASCII line")
        return value

    a.out.mkdir(mode=0o750)
    try:
        with tempfile.TemporaryDirectory(dir=a.out) as t:
            t = Path(t)
            k, v = t / "Image.lz4", t / "vendor.cpio.lz4"
            emit_lz4(a.kernel_image, k)
            emit_lz4(a.vendor_cpio, v)
            boot, vendor = t / "boot.img", t / "vendor_kernel_boot.img"
            mk = [sys.executable, "-B", str(a.mkbootimg), "--header_version", "4"]
            subprocess.run(mk + ["--kernel", str(k), "--cmdline", cmdline(a.boot_cmdline_file), "--output", str(boot)], check=True)
            argv = ["--vendor_boot", str(vendor), "--base", "0", "--pagesize", a.vendor_pagesize,
                    "--dtb", str(a.dtb), "--dtb_offset", a.dtb_addr, "--kernel_offset", a.kernel_addr,
                    "--ramdisk_offset", a.ramdisk_addr, "--tags_offset", a.tags_addr,
                    "--board", a.board, "--vendor_cmdline", cmdline(a.vendor_cmdline_file),
                    "--ramdisk_type", "platform", "--ramdisk_name", a.ramdisk_name,
                    "--vendor_ramdisk_fragment", str(v)]
            if a.vendor_bootconfig:
                argv.extend(["--vendor_bootconfig", str(a.vendor_bootconfig)])
            subprocess.run(mk + argv, check=True)
            for img, magic, limit in [(boot, b"ANDROID!", a.boot_max_bytes), (vendor, b"VNDRBOOT", a.vendor_max_bytes)]:
                with img.open("rb") as f:
                    if f.read(8) != magic or not 0 < img.stat().st_size <= limit:
                        raise ValueError(f"Unexpected magic or partition size limit exceeded: {img.name}")
            with boot.open("rb") as f:
                h = f.read(1584)
                if struct.unpack_from("<II", h, 8) != (k.stat().st_size, 0) or struct.unpack_from("<I", h, 40)[0] != 4:
                    raise ValueError("Unexpected boot v4 kernel/ramdisk layout")
            with vendor.open("rb") as f:
                h = f.read(2128)
                fields = struct.unpack_from("<8s5I", h)
                if fields[:3] != (b"VNDRBOOT", 4, int(a.vendor_pagesize)) or fields[5] != v.stat().st_size:
                    raise ValueError("Unexpected vendor v4 layout")
            images = [boot, vendor]
            (t / "SHA256SUMS").write_text("".join(f"{hashfile(x)}  {x.name}\n" for x in images))
            for x in images + [t / "SHA256SUMS"]:
                shutil.move(x, a.out / x.name)
    except BaseException:
        # Remove only this run's new output directory/files.
        shutil.rmtree(a.out)
        raise


if __name__ == "__main__":
    main()
