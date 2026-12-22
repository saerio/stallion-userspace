#!/bin/sh
# Readiness key files are created by the unprivileged compositor session child.
set -u
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
export WLR_BACKENDS=drm,libinput WLR_RENDERER=pixman WLR_DRM_DEVICES=/dev/dri/card0
export WLR_NO_HARDWARE_CURSORS=1 LIBSEAT_BACKEND=logind GSK_RENDERER=cairo LIBGL_ALWAYS_SOFTWARE=1
case "${1:-}" in
    greeter)
        [ "$(id -un)" = greetd ] || exit 1
        export XDG_CURRENT_DESKTOP=Phrog:Phosh:GNOME
        export GNOME_SESSION_AUTOSTART_DIR=/usr/share/phrog/autostart:/etc/phrog/autostart
        role=greeter
        HOME=/var/lib/greetd
        ;;
    phosh)
        [ "$(id -un)" = pmos ] || exit 1
        export XDG_CURRENT_DESKTOP=Phosh:GNOME XDG_SESSION_DESKTOP=phosh
        role=phosh
        HOME=/home/pmos
        ;;
    *) exit 1;;
esac
uid=$(id -u)
[ "${XDG_RUNTIME_DIR-}" = "/run/user/$uid" ] || exit 1
export HOME XDG_RUNTIME_DIR
[ "$(stat -c '%u:%a' "$XDG_RUNTIME_DIR")" = "$(id -u):700" ] || exit 1
# GNOME and its systemd user units must share one bus. Never start a second bus here.
[ -S "$XDG_RUNTIME_DIR/bus" ] || { printf '%s\n' 'Nura: systemd user bus unavailable' >&2; exit 1; }
export DBUS_SESSION_BUS_ADDRESS="unix:path=$XDG_RUNTIME_DIR/bus"
cd "$HOME" || exit 1
umask 077
# Verify the actual process UID can write to POSIX SHM before invoking Phoc.
shm_test=$(busybox mktemp /dev/shm/nura-phoc.XXXXXX) || { printf 'POSIX_SHM_CREATE_FAILED role=%s\n' "$role"; exit 1; }
if ! printf 'nura shm check\n' > "$shm_test"; then rm -f "$shm_test"; printf 'POSIX_SHM_WRITE_FAILED role=%s\n' "$role"; exit 1; fi
rm -f "$shm_test" || exit 1
: > "$XDG_RUNTIME_DIR/$role-shm-writable"
printf 'POSIX_SHM_WRITABLE role=%s\n' "$role"
: > "$XDG_RUNTIME_DIR/$role-phoc-exec"
gpu_note() {
    printf '%s\n' "$*"
    printf '%s\n' "$*" >> "$XDG_RUNTIME_DIR/phosh-gpu-decision.log"
    logger -t nura-phosh -- "$*" 2>/dev/null || :
}
# Keep the greeter on the established Pixman path. Accelerate authenticated Phosh.
if [ "$role" = phosh ] && [ ! -e /etc/nura-stallion/disable-gpu-compositor ]; then
    gpu_phoc=/usr/local/lib/nura-stallion/phoc-gpu-alt-0.59.0
    if [ -x "$gpu_phoc" ] && [ ! -L "$gpu_phoc" ] &&
        [ "$(stat -c '%u:%g:%a' "$gpu_phoc")" = 0:0:755 ] &&
        [ "$(basename "$(readlink -f /sys/class/drm/card0/device/driver)")" = gs-decon ]; then
        gpu_render=''
        gpu_result=timeout-waiting-for-preflight
        # Only authenticated Phosh waits for the per-boot, root-owned result.
        # After ready, verify udev/logind made the node accessible to this user.
        for _ in $(seq 1 20); do
            if [ -r /run/nura-stallion-gpu/result ]; then
                IFS= read -r gpu_result < /run/nura-stallion-gpu/result || gpu_result=unreadable-preflight
                case "$gpu_result" in
                    'ready /dev/dri/renderD'*)
                        node=${gpu_result#ready }
                        n=/sys/class/drm/${node##*/}
                        if [ "$(basename "$(readlink -f "$n/device" 2>/dev/null)")" = 1f000000.gpu ] &&
                           [ "$(basename "$(readlink -f "$n/device/driver" 2>/dev/null)")" = panthor ] &&
                           [ -c "$node" ] && [ -w "$node" ]; then
                            gpu_render=$node
                            break
                        fi
                        ;;
                    *) break ;;
                esac
            fi
            sleep 1
        done
        if [ -n "$gpu_render" ]; then
            rm -f -- "$XDG_RUNTIME_DIR/$role-wayland-ready" "$XDG_RUNTIME_DIR/$role-session-requested"
            gpu_note "PHOC_GPU_EXEC role=$role renderer=gles2 display=/dev/dri/card0 render=$gpu_render"
            (
                unset LIBGL_ALWAYS_SOFTWARE
                export WLR_RENDERER=gles2 WLR_RENDER_DRM_DEVICE="$gpu_render" NURA_STALLION_DECON_ALLOCATOR=1
                exec "$gpu_phoc" -S -C /etc/nura-graphical/phoc.ini -E "/etc/nura-graphical/session-child.sh $role"
            )
            gpu_rc=$?
            # Only retry in Pixman before a user session was started. Do not
            # relaunch a session the user just logged out of or deliberately closed.
            if [ -f "$XDG_RUNTIME_DIR/$role-session-requested" ]; then exit "$gpu_rc"; fi
            gpu_note "PHOC_GPU_FALLBACK before_session status=$gpu_rc"
        else
            gpu_note "PHOC_GPU_FALLBACK no accessible matched Panthor node: $gpu_result"
        fi
    else
        gpu_note "PHOC_GPU_FALLBACK alternate or DECON unavailable"
    fi
fi
printf 'PHOC_EXEC role=%s backend=drm,libinput renderer=pixman card=/dev/dri/card0\n' "$role"
exec /usr/bin/phoc -S -C /etc/nura-graphical/phoc.ini -E "/etc/nura-graphical/session-child.sh $role"
