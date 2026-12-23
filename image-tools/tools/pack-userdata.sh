#!/usr/bin/env bash
# Package a clean rootfs directory as an ext4 image. Never touches devices.
set -euo pipefail
if [[ $# != 3 && $# != 4 ]]; then
    echo 'Usage: pack-userdata.sh STAGED_ROOT SIZE_MIB NEW_OUTPUT_DIR [--sparse]' >&2
    exit 2
fi
[[ -d $1 && ! -L $1 && $2 =~ ^[1-9][0-9]{1,5}$ ]]
root=$(realpath -- "$1")
[[ $root != / && -f $root/.stallion-build-root && ! -L $root/.stallion-build-root ]]
[[ $(<"$root/.stallion-build-root") == stallion-userspace-build ]]
case ${4:-} in ''|--sparse) ;; *) exit 2;; esac
new=$(realpath -m -- "$3")
case $new/ in "$root/"*) echo 'Output cannot be inside input rootfs' >&2; exit 2;; esac
mkdir -- "$3"
out=$(realpath -- "$3")
finished=0
cleanup() {
    rm -f -- "$out/.userdata.raw.img"
    if [[ $finished == 0 ]]; then
        rm -f -- "$out/userdata.img" "$out/SHA256SUMS"
        rmdir -- "$out" || :
    fi
}
trap cleanup EXIT
raw=$out/.userdata.raw.img
truncate -s "${2}M" -- "$raw"
mke2fs -q -F -t ext4 -b 4096 -m 0 -L NURA -d "$root" "$raw"
e2fsck -fn "$raw"
if [[ ${4:-} == --sparse ]]; then
    img2simg "$raw" "$out/userdata.img" 4096
else
    mv -- "$raw" "$out/userdata.img"
fi
(cd -- "$out" && sha256sum userdata.img > SHA256SUMS)
finished=1
printf 'Built and checked %s/userdata.img\n' "$out"
