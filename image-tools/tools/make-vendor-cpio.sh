#!/usr/bin/env bash
# Build a newc archive from a caller-supplied staging tree.
set -euo pipefail
[[ $# == 2 && -d $1 && ! -L $1 && ! -e $2 && ! -L $2 ]]
input=$(realpath -- "$1")
[[ $input != / && -f $input/init && ! -L $input/init && -x $input/init ]]
out=$(realpath -m -- "$2")
case $out in "$input/"*) echo 'Output cannot be inside input tree' >&2; exit 2;; esac
[[ -z $(find "$input" ! -type f ! -type d ! -type l -print -quit) ]]
tmp=$(mktemp -- "${out}.part.XXXXXXXX")
trap 'rm -f -- "$tmp"' EXIT
(cd -- "$input"; LC_ALL=C find . -print0 | LC_ALL=C sort -z | cpio --quiet -0 -o -H newc --owner=0:0 --reproducible) > "$tmp"
ln -- "$tmp" "$out"
