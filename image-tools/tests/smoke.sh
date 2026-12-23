#!/usr/bin/env bash
# Exercise formats from synthetic bytes only; this does not boot anything.
set -euo pipefail
export PYTHONDONTWRITEBYTECODE=1
[[ $# == 1 ]]
aosp=$(realpath -- "$1")
repo=$(cd -- "$(dirname -- "$0")/.." && pwd -P)
t=$(mktemp -d)
trap 'rm -rf -- "$t"' EXIT
mkdir -p "$t/vendor" "$t/root/etc"
printf '#!/bin/sh\nexit 0\n' > "$t/vendor/init"
chmod 755 "$t/vendor/init"
printf 'stallion-userspace-build\n' > "$t/root/.stallion-build-root"
printf 'synthetic source fixture\n' > "$t/root/etc/test-note"
printf '/dts-v1/;\n/ { compatible = "test,fixture"; };\n' > "$t/board.dts"
dtc -I dts -O dtb -o "$t/board.dtb" "$t/board.dts"
python3 - "$t/Image" <<'S3KL'
from pathlib import Path
import sys
Path(sys.argv[1]).write_bytes(bytes(56) + b'ARM\x64' + bytes(65000))
S3KL
"$repo/tools/make-vendor-cpio.sh" "$t/vendor" "$t/ramdisk.cpio"
cpio -it < "$t/ramdisk.cpio" | grep -Fx init
"$repo/tools/pack-boot.py" --mkbootimg "$aosp/mkbootimg.py" --kernel-image "$t/Image" \
    --vendor-cpio "$t/ramdisk.cpio" --dtb "$t/board.dtb" --vendor-pagesize 2048 \
    --kernel-addr 0 --ramdisk-addr 0 --dtb-addr 0 --tags-addr 0 --ramdisk-name platform \
    --boot-max-bytes 1048576 --vendor-max-bytes 1048576 --out "$t/pair"
(cd "$t/pair" && sha256sum -c SHA256SUMS)
python3 -B "$aosp/unpack_bootimg.py" --boot_img "$t/pair/boot.img" --out "$t/uboot"
python3 -B "$aosp/unpack_bootimg.py" --boot_img "$t/pair/vendor_kernel_boot.img" --out "$t/uvendor"
cmp "$t/board.dtb" "$t/uvendor/dtb"
lz4 -dc "$t/uboot/kernel" | cmp "$t/Image" -
lz4 -dc "$t/uvendor/vendor_ramdisk00" | cmp "$t/ramdisk.cpio" -
test ! -s "$t/uboot/ramdisk"
if "$repo/tools/pack-boot.py" --mkbootimg "$aosp/mkbootimg.py" --kernel-image "$t/Image" \
    --vendor-cpio "$t/ramdisk.cpio" --dtb "$t/board.dtb" --vendor-pagesize 2048 \
    --kernel-addr 0 --ramdisk-addr 0 --dtb-addr 0 --tags-addr 0 --ramdisk-name platform \
    --boot-max-bytes 2 --vendor-max-bytes 2 --out "$t/too-big"; then
    echo 'Size-limit check did not reject a too-small partition' >&2; exit 1
fi
test ! -e "$t/too-big"
"$repo/tools/pack-userdata.sh" "$t/root" 32 "$t/raw"
(cd "$t/raw" && sha256sum -c SHA256SUMS)
debugfs -R 'cat /etc/test-note' "$t/raw/userdata.img" | grep -Fx 'synthetic source fixture'
"$repo/tools/pack-userdata.sh" "$t/root" 32 "$t/sparse" --sparse
(cd "$t/sparse" && sha256sum -c SHA256SUMS)
simg2img "$t/sparse/userdata.img" "$t/unpacked.ext4"
e2fsck -fn "$t/unpacked.ext4"
debugfs -R 'cat /etc/test-note' "$t/unpacked.ext4" | grep -Fx 'synthetic source fixture'
if "$repo/tools/pack-userdata.sh" / 32 "$t/not-created"; then
    echo 'Live root should be rejected' >&2; exit 1
fi
test ! -e "$t/not-created"
"$repo/tools/build-all-r11.sh" "$aosp" "$t/Image" "$t/board.dtb" "$t/vendor" "$t/root" 1048576 1048576 32 "$t/all"
(cd "$t/all" && sha256sum -c SHA256SUMS)
test "$(find "$t/all" -maxdepth 1 -type f | wc -l)" = 4
e2fsck -fn "$t/all/userdata.img"
printf '%s\n' 'PASS: v4 boot, v4 vendor companion and raw/sparse ext4 formats.'
