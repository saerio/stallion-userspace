#!/bin/sh
# Stage Nura source/config files into a caller-owned fresh root, not a live root.
set -eu
[ "$#" = 1 ] || { echo 'Usage: stage-overlay.sh BUILD_ROOT' >&2; exit 2; }
repo=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd -P)
[ -d "$1" ] && [ ! -L "$1" ] || exit 2
root=$(CDPATH='' cd -- "$1" && pwd -P)
[ "$root" != / ] && [ -f "$root/.stallion-build-root" ] && [ ! -L "$root/.stallion-build-root" ] || { echo 'Use a fresh builder-generated directory, not a live root.' >&2; exit 2; }

# Reject symlinked destination directories so extraction cannot leave the target.
find "$repo/overlay" -type d | while IFS= read -r source; do
    rel=${source#"$repo/overlay"}
    [ -z "$rel" ] && continue
    [ ! -L "$root$rel" ] || { echo "Refusing symlinked overlay destination: $rel" >&2; exit 2; }
done
(cd "$repo/overlay" && tar -cf - .) | (cd "$root" && tar --no-same-owner -xpf -)
