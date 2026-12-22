#!/usr/bin/env bash
set -euo pipefail
repo=$(cd -- "$(dirname -- "$0")/.." && pwd -P)
t=$(mktemp -d)
trap 'rm -rf -- "$t"' EXIT
for f in "$repo/build/"*.sh "$repo/packages/"*/APKBUILD; do bash -n "$f"; done
for f in "$repo/overlay/usr/local/lib/nura-stallion/"* "$repo/overlay/etc/nura-graphical/"*.sh; do
    case $f in *.py) python3 -c 'import ast,sys; ast.parse(open(sys.argv[1]).read())' "$f";; *) sh -n "$f";; esac
done
mkdir "$t/root" "$t/refuse"
if "$repo/build/stage-overlay.sh" "$t/refuse"; then echo 'Unmarked destination should fail' >&2; exit 1; fi
: > "$t/root/.stallion-build-root"
"$repo/build/stage-overlay.sh" "$t/root"
test -x "$t/root/usr/local/lib/nura-stallion/wifi-up"
test -f "$t/root/usr/share/deviceinfo/device-google-stallion"
test ! -d "$t/root/etc/systemd/user/mobi.phosh.Shell.service.d"
test ! -e "$t/root/etc/passwd"
mkdir -p "$t/refuse/real"
: > "$t/refuse/.stallion-build-root"
ln -s "$t/refuse/real" "$t/refuse/etc"
if "$repo/build/stage-overlay.sh" "$t/refuse"; then echo 'Symlink escape should fail' >&2; exit 1; fi
printf '%s\n' 'Source syntax, staged overlay and refuse-path checks passed.'
