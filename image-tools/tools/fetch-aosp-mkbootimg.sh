#!/usr/bin/env bash
set -euo pipefail
[[ $# == 1 ]] || { printf 'Usage: %s NEW_TOOL_DIRECTORY\n' "$0" >&2; exit 2; }
repo=$(cd -- "$(dirname -- "$0")/.." && pwd -P)
ref=$(<"$repo/locks/aosp-mkbootimg.ref")
[[ $ref =~ ^[0-9a-f]{40}$ ]]
mkdir -- "$1"
finished=0
trap '[[ $finished == 1 ]] || rm -rf -- "$1"' EXIT
git -C "$1" init -q
git -C "$1" fetch --quiet --depth 1 https://android.googlesource.com/platform/system/tools/mkbootimg "$ref"
git -C "$1" checkout --quiet --detach FETCH_HEAD
[[ $(git -C "$1" rev-parse HEAD) == "$ref" ]]
finished=1
printf 'Pinned AOSP mkbootimg ready: %s\n' "$1"
