#!/usr/bin/env bash
# Assemble an offline R11-format image set; no device access and no kernel build.
set -euo pipefail
usage() { printf 'Usage: %s AOSP_TOOLS ARM64_IMAGE DTB VENDOR_TREE STAGED_ROOTFS BOOT_MAX_BYTES VENDOR_MAX_BYTES USERDATA_MIB NEW_OUTPUT [--sparse]\n' "$0" >&2; }
[[ $# == 9 || $# == 10 ]] || { usage; exit 2; }
case ${10:-} in ''|--sparse) ;; *) usage; exit 2;; esac
root=$(realpath -- "$5")
vr=$(realpath -- "$4")
[[ -d $root && -d $vr && $root != / && $vr != / && $root != "$vr" ]]
out=$(realpath -m -- "$9")
case $out/ in "$root/"*|"$vr/"*) echo 'Output must be outside both input trees.' >&2; exit 2;; esac
here=$(cd -- "$(dirname -- "$0")" && pwd -P)
aosp=$(realpath -- "$1")
ref=$(<"$here/../locks/aosp-mkbootimg.ref")
[[ $(git -C "$aosp" rev-parse HEAD) == "$ref" && -z $(git -C "$aosp" status --porcelain) ]] || { echo 'Use fetch-aosp-mkbootimg.sh to prepare a clean pinned checkout.' >&2; exit 2; }
mkdir -- "$out"
finished=0
trap '[[ $finished == 1 ]] || rm -rf -- "$out"' EXIT
"$here/make-vendor-cpio.sh" "$vr" "$out/vendor.newc"
"$here/pack-boot.py" --mkbootimg "$aosp/mkbootimg.py" --kernel-image "$2" --dtb "$3" \
    --vendor-cpio "$out/vendor.newc" --vendor-pagesize 2048 --kernel-addr 0x10008000 \
    --ramdisk-addr 0x11000000 --dtb-addr 0x11f00000 --tags-addr 0x10000100 --ramdisk-name '' \
    --boot-max-bytes "$6" --vendor-max-bytes "$7" --out "$out/boot-pair"
format=()
[[ ${10:-} != --sparse ]] || format+=(--sparse)
"$here/pack-userdata.sh" "$root" "$8" "$out/root-image" "${format[@]}"
mv -- "$out/boot-pair/boot.img" "$out/boot-pair/vendor_kernel_boot.img" "$out/root-image/userdata.img" "$out/"
rm -- "$out/vendor.newc" "$out/boot-pair/SHA256SUMS" "$out/root-image/SHA256SUMS"
rmdir -- "$out/boot-pair" "$out/root-image"
(cd -- "$out" && sha256sum boot.img vendor_kernel_boot.img userdata.img > SHA256SUMS)
finished=1
printf 'Build files and SHA256SUMS: %s\n' "$out"
