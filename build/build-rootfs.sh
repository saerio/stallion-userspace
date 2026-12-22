#!/usr/bin/env bash
set -euo pipefail
usage() { echo 'Usage (in a disposable native aarch64 build VM, as root): build-rootfs.sh NEW_OUTPUT_DIR'; }
[[ $# == 1 ]] || { usage >&2; exit 2; }
[[ $(id -u) == 0 && $(uname -m) == aarch64 ]] || { usage >&2; exit 2; }
repo=$(cd -- "$(dirname -- "$0")/.." && pwd -P)
profile=$repo/profiles/r11
key=$profile/keys/build.postmarketos.org.rsa.pub
[[ -f $key && ${key##*/} == build.postmarketos.org.rsa.pub ]]
expected_key=b70e6ffc64a652d63aee0c28cb9ecb2ca3b49d759ca7a023bcb854d08780964b
printf '%s  %s\n' "$expected_key" "$key" | sha256sum -c -
mkdir -- "$1"  # Never reuse or overwrite a root filesystem.
output=$(cd -- "$1" && pwd -P)
root=$output/rootfs
mkdir -- "$root" "$output/downloads"
tarball=alpine-minirootfs-3.25.1-aarch64.tar.gz
curl --proto '=https' --proto-redir '=https' --fail --location --show-error --silent \
    --output "$output/downloads/$tarball" \
    "https://dl-cdn.alpinelinux.org/alpine/v3.25/releases/aarch64/$tarball"
(cd -- "$output/downloads" && sha256sum -c "$profile/minirootfs.sha256")
tar --numeric-owner -xzpf "$output/downloads/$tarball" -C "$root"
install -m 0644 "$key" "$root/etc/apk/keys/"
install -m 0644 "$profile/repositories" "$root/etc/apk/repositories"
mapfile -t packages < <(grep -vE '^(#|$)' "$profile/world")
(( ${#packages[@]} > 0 ))
# Run the target's native APK transaction. Scripts run only in the build VM;
# no ARM emulation or package-script suppression is used in this recipe.
cp -L -- /etc/resolv.conf "$root/etc/resolv.conf"
chroot "$root" /sbin/apk --no-cache add "${packages[@]}"
rm -f -- "$root/etc/resolv.conf"
# A distributable build should not inherit the VM's machine identity or host keys.
install -m 0644 /dev/null "$root/etc/machine-id"
rm -f -- "$root/etc/ssh/ssh_host_"*
printf '%s\n' stallion-userspace-build > "$root/.stallion-build-root"
"$repo/build/stage-overlay.sh" "$root"
chroot "$root" /sbin/apk info -e systemd postmarketos-ui-phosh-systemd flatpak
chroot "$root" /sbin/apk info -v > "$output/packages.installed"
printf 'Staged %s; see docs/BUILD-INPUTS.md before using it on hardware.\n' "$root"
