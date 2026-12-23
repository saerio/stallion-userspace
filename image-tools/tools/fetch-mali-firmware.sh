#!/usr/bin/env bash
# Stage optional public Mali firmware separately. Never reads a device.
set -euo pipefail
[[ $# == 1 ]] || { printf 'Usage: %s NEW_FIRMWARE_DIRECTORY\n' "$0" >&2; exit 2; }
here=$(cd -- "$(dirname -- "$0")" && pwd -P)
base=https://gitlab.com/kernel-firmware/linux-firmware/-/raw/930ef9046e3848df688d98b7d5e68154b031dc66
mkdir -- "$1"
finished=0
trap '[[ $finished == 1 ]] || rm -rf -- "$1"' EXIT
cd -- "$1"
# The EXIT trap must not depend on a relative path after cd.
cleanup_dir=$(pwd -P)
trap '[[ $finished == 1 ]] || rm -rf -- "$cleanup_dir"' EXIT
curl -fsSL --proto '=https' --proto-redir '=https' "$base/LICENCE.mali_csffw" -o LICENCE.mali_csffw
curl -fsSL --proto '=https' --proto-redir '=https' "$base/arm/mali/arch11.8/mali_csffw.bin" -o mali_csffw.bin
sha256sum -c "$here/../locks/mali-arch11.8.sha256"
zstd -q -o mali_csffw.bin.zst mali_csffw.bin
finished=1
printf 'Firmware staged separately at %s; review LICENCE.mali_csffw before use.\n' "$cleanup_dir"
