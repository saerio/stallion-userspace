#!/bin/sh
set -u
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
case "${1:-}" in greeter) role=greeter; session=phrog;; phosh) role=phosh; session=phosh;; *) exit 1;; esac
[ -n "${WAYLAND_DISPLAY:-}" ] && [ -n "${XDG_RUNTIME_DIR:-}" ] || exit 1
case "$WAYLAND_DISPLAY" in /*) display=$WAYLAND_DISPLAY;; *) display=$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY;; esac
[ -S "$display" ] || exit 1
: > "$XDG_RUNTIME_DIR/$role-wayland-ready"
: > "$XDG_RUNTIME_DIR/$role-session-requested"
exec /usr/bin/gnome-session --session="$session"
