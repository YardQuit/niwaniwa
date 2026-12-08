#!/usr/bin/bash
#
# Checks niwaniwa's Hyprland configurations with Hyprland's own
# --verify-config inside a built image: the session's defaults, with and
# without an account's settings and monitors.lua, and the login screen's.
#
# Usage:
#   ./tests/hyprland-config.test.sh [image]
#
# The image is the argument, else TEST_IMAGE (scripts/test.sh sets it), else
# localhost/niwaniwa:latest; without podman or that image the test is
# skipped. /usr/share/niwaniwa is mounted read-only from
# this checkout and HOME is a temporary directory, so nothing of the host's
# is read. HOME is mounted at /tmp/home: in the image /home leads into /var,
# which is empty until a machine boots, and crun on the GitHub runner cannot
# make a mount point through it.
#
# set -e is deliberately absent: this reports rather than aborts.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
IMAGE="${1:-${TEST_IMAGE:-localhost/niwaniwa:latest}}"

PASS=0
FAIL=0
ok()   { echo "  ok    $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL  $1"; FAIL=$((FAIL + 1)); }

if ! command -v podman >/dev/null || ! podman image exists "${IMAGE}" 2>/dev/null; then
    echo "skipped: no podman or no image ${IMAGE}"
    exit 0
fi

WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT
mkdir -p "${WORK}/home/.config/niwaniwa"
chmod -R 0755 "${WORK}"

verify() {  # $1: description, $2: configuration under /usr/share/niwaniwa
    local out
    out="$(podman run --rm --user 973:973 --network=none -e XDG_RUNTIME_DIR=/tmp/rt -e HOME=/tmp/home \
        -v "${ROOT}/build_files/sysfiles/usr/share/niwaniwa:/usr/share/niwaniwa:ro,Z" \
        -v "${WORK}/home:/tmp/home:ro,Z" "${IMAGE}" \
        bash -c "mkdir -m700 -p /tmp/rt; Hyprland --verify-config --config /usr/share/niwaniwa/$2" 2>&1)"
    if grep -qx 'config ok' <<< "${out}"; then
        ok "$1"
    else
        fail "$1"
        tail -n 8 <<< "${out}" | sed 's/^/        /'
    fi
}

verify "the session's defaults" hypr/niwaniwa.lua
verify "the login screen" greeter/hyprland.lua

cat > "${WORK}/home/.config/niwaniwa/settings" <<'SETTINGS'
kb_layout=us,no
kb_variant=,nodeadkeys
kb_options=grp:alt_shift_toggle,caps:escape
repeat_rate=40
repeat_delay=250
pointer_speed=-0.5
pointer_acceleration=false
touchpad_tap_and_drag=false
touchpad_drag_lock=true
device_logitech_g502_name=logitech-g502
device_logitech_g502_pointer_speed=-0.4
device_logitech_g502_pointer_acceleration=false
device_logitech_g502_natural_scroll=true
device_logitech_g502_left_handed=true
device_elan0412_00_04f3_3240_touchpad_name=elan0412:00-04f3:3240-touchpad
device_elan0412_00_04f3_3240_touchpad_pointer_speed=0.3
device_off_mouse_name=
device_off_mouse_pointer_speed=0.9
mouse_natural_scroll=true
left_handed=true
touchpad_tap_to_click=false
window_gaps_in=4
window_gaps_out=8
window_border=1
window_border_active=#ff8800
window_border_inactive=#33445580
window_rounding=10
window_animations=true
window_animation_ms=250
window_animate_windows=false
window_animate_fade=true
window_animate_popups=false
window_animate_workspaces=true
window_workspace_style=slidevert
window_smart_gaps=true
window_dim=25
cursor_hide_seconds=5
cursor_hide_while_typing=true
window_blur=false
window_shadow=false
window_focus=click
workspace_1_screen=Virtual-1
workspace_2_screen=Virtual-1
workspace_6_screen=DP-1
workspace_7_screen=
SETTINGS
printf 'terminal=SUPER + T, SUPER + code:36\nfloat=\n' > "${WORK}/home/.config/niwaniwa/keybindings"
cat > "${WORK}/home/.config/niwaniwa/monitors.lua" <<'LUA'
hl.monitor({ output = "Virtual-1", mode = "preferred", position = "auto", scale = 1, transform = 0, vrr = 2 })
LUA
verify "with an account's settings, keybindings and monitors.lua" hypr/niwaniwa.lua

printf '%s\n' repeat_rate=fast pointer_acceleration=maybe window_border_active=red window_border_inactive=#12345 \
    window_workspace_style=spin window_dim=-20 cursor_hide_seconds=soon workspace_x_screen=DP-1 \
    > "${WORK}/home/.config/niwaniwa/settings"
verify "settings that are not numbers, true/false or colours fall back to the defaults" hypr/niwaniwa.lua

## Every program the session starts is in the image. The commands are
## chained with &&, so one missing program also stops everything after it,
## and nothing says so: a missing dbus-update-activation-environment once
## left the session without a polkit agent and without autostart entries.
programs="$(sed -n '/hl.on("hyprland.start"/,/^end)/p' "${ROOT}/build_files/sysfiles/usr/share/niwaniwa/hypr/niwaniwa.lua" \
    | sed -z 's/"\n *\.\. "//g' | grep -o 'hl.exec_cmd("[^"]*")' | sed 's/^hl.exec_cmd("//; s/")$//' \
    | sed 's/&&\|||\|;\||/\n/g' | awk 'NF { print $1 }' | sort -u)"
if [ -z "${programs}" ]; then
    fail "the session's programs are found in niwaniwa.lua"
else
    missing="$(podman run --rm --network=none "${IMAGE}" \
        bash -c 'for p in "$@"; do command -v "$p" >/dev/null || echo "$p"; done' bash ${programs})"
    if [ -z "${missing}" ]; then
        ok "every program the session starts is installed"
    else
        fail "every program the session starts is installed"
        sed 's/^/        missing: /' <<< "${missing}"
    fi
fi

echo
echo "${PASS} passed, ${FAIL} failed"
[ "${FAIL}" -eq 0 ]
