#!/usr/bin/bash
#
# Loads the niwaniwa QuickShell configuration's windows inside a built image,
# on Qt's offscreen platform, and fails on QML errors: every Settings panel,
# the Bluetooth pairing prompt, the bar and the login screen.
#
# Usage:
#   ./tests/quickshell-load.test.sh [image]
#
# The image defaults to localhost/niwaniwa:latest. Without podman or that
# image the test is skipped, so it passes in CI, where no image is built
# before the checks run. The configuration is mounted read-only from this
# checkout; the bar and the login screen are checked from a copy in a
# temporary directory, as a FloatingWindow, because a PanelWindow needs a
# real compositor. D-Bus,
# PipeWire and Hyprland are absent in the container, so the services show
# nothing, but every binding and file is still loaded.
#
# set -e is deliberately absent: this reports rather than aborts.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CONFIG="${ROOT}/build_files/sysfiles/etc/xdg/quickshell/niwaniwa"
IMAGE="${1:-localhost/niwaniwa:latest}"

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
# The container's user is not the host's, so it reads the copy as "other".
chmod 0755 "${WORK}"

# Runs qs on one file of a configuration folder for a few seconds and prints
# its log. $1: folder, $2: file, then further options for podman.
qml_output() {
    local folder="$1" file="$2"
    shift 2
    podman run --rm --user 1000:1000 --network=none \
        -e HOME=/tmp -e XDG_RUNTIME_DIR=/tmp/rt -e QT_QPA_PLATFORM=offscreen -e LANG=C.UTF-8 \
        -e QF="${file}" "$@" -v "${folder}:/q:ro,Z" "${IMAGE}" \
        bash -c 'mkdir -m700 -p /tmp/rt; timeout 6 qs --no-color -p "/q/${QF}"' 2>&1
}

# Prints only the QML errors of qml_output, with the same arguments.
qml_errors() {
    qml_output "$@" |
        grep -E 'ERROR|Could not open|TypeError|ReferenceError|is not a type|unavailable|Cannot assign|not loaded|will not function' |
        grep -vE 'Could not find an available backend|pipewire|greetd'
}

check_clean() {  # $1: description, then qml_errors' arguments
    local name="$1" errors
    shift
    errors="$(qml_errors "$@")"
    if [ -z "${errors}" ]; then
        ok "${name}"
    else
        fail "${name}"
        printf '        %s\n' "${errors//$'\n'/$'\n'        }"
    fi
}

echo "settings panels"
panels="$(grep -oE '\{ id: "[a-z]+"' "${CONFIG}/control-center.qml" | cut -d'"' -f2)"
for panel in ${panels}; do
    check_clean "${panel}" "${CONFIG}" control-center.qml -e NIWANIWA_SETTINGS_PANEL="${panel}"
done

echo "bluetooth prompt"
for kind in confirm display pin passkey authorize service; do
    check_clean "${kind}" "${CONFIG}" bluetooth-prompt.qml -e NIWANIWA_BT_KIND="${kind}" \
        -e NIWANIWA_BT_DEVICE=Keyboard -e NIWANIWA_BT_CODE=012345 -e NIWANIWA_BT_ANSWER=/tmp/rt/answer
done

echo "bar"
# The bar's copy and the applet folder are side by side, not one inside the
# other: each mount's ":Z" gives its folder a label of its own.
mkdir -m 0755 "${WORK}/bar"
cp "${CONFIG}"/*.qml "${WORK}/bar/"
cp -r "${CONFIG}/controlcenter" "${CONFIG}/tui" "${WORK}/bar/"
sed -i 's/^PanelWindow {/FloatingWindow {/; s/^    anchors { top: true; left: true; right: true }/    implicitWidth: 1200/' \
    "${WORK}/bar/Bar.qml"
# The bar's popups are layer-shell windows too.
sed -i 's/^PanelWindow {/FloatingWindow {/; /anchors { top: true; bottom: true/d; /exclusionMode:/d; /WlrLayershell/d' \
    "${WORK}/bar/BarPopup.qml"
printf 'import Quickshell\nShellRoot { Bar {} }\n' > "${WORK}/bar/shell.qml"
check_clean "the bar loads, and only applets from their own folders" "${WORK}/bar" shell.qml

mkdir -p "${WORK}/applets/demo"
chmod -R 0755 "${WORK}/applets"
cat > "${WORK}/applets/demo/BarWidget.qml" <<'QML'
import QtQuick
Item {
    property var theme
    property var barWindow
    Component.onCompleted: console.warn("demo applet: " + theme.barHeight)
}
QML
log="$(qml_output "${WORK}/bar" shell.qml -v "${WORK}/applets:/tmp/.local/share/quickshell/bar-applets:ro,Z")"
if grep -q 'demo applet: [0-9]' <<< "${log}"; then
    ok "an applet in the account's folder is loaded and given the theme"
else
    fail "an applet in the account's folder is loaded and given the theme"
fi

echo "bar arrangement"
# BarLayout prints what each side shows, from an account's settings, every
# second; the last line counts, once the files have been read.
cat > "${WORK}/bar/layout.qml" <<'QML'
import QtQuick
import Quickshell
ShellRoot {
    Timer {
        interval: 1000
        repeat: true
        running: true
        onTriggered: console.warn("sides " + ["left", "center", "right"].map(s => BarLayout.shown(s)).join(" | "))
    }
}
QML
mkdir -m 0755 "${WORK}/config"
printf 'bar_left=clock,workspaces\nbar_center=\nbar_right=tray,volume\nbar_hidden=volume\n' > "${WORK}/config/settings"
chmod 0644 "${WORK}/config/settings"
check_sides() {  # $1: description, $2: expected, then qml_output's further options
    local name="$1" expected="$2" got
    shift 2
    got="$(qml_output "${WORK}/bar" layout.qml "$@" | sed -n 's/.*WARN qml: sides //p' | tail -n 1)"
    if [ "${got}" = "${expected}" ]; then ok "${name}"; else fail "${name}"; echo "        got: ${got}"; fi
}
check_sides "the defaults, with no applet folder adding anything" \
    "workspaces,layout | title | tray,network,bluetooth,volume,battery,clock,notifications,power"
check_sides "the account's order and hidden items; unnamed parts go to their side's end" \
    "clock,workspaces,layout | title | tray,network,bluetooth,battery,notifications,power" \
    -v "${WORK}/config:/tmp/.config/niwaniwa:ro,Z"
check_sides "an applet named nowhere comes first on the right" \
    "workspaces,layout | title | applet:demo,tray,network,bluetooth,volume,battery,clock,notifications,power" \
    -v "${WORK}/applets:/tmp/.local/share/quickshell/bar-applets:ro,Z"

echo "displays arrangement"
# Three screens from a stand-in hyprctl: a laptop at 125 %, a 4K screen at
# 150 % and a 1080p one turned 90°. Dragging the turned one to just left of
# the laptop snaps it to the laptop's edge, and the layout starts at 0, 0.
mkdir -m 0755 "${WORK}/hypr"
cat > "${WORK}/hypr/hyprctl" <<'STUB'
#!/bin/sh
[ "$*" = "monitors all -j" ] && cat <<'JSON'
[{"name":"eDP-1","width":2560,"height":1600,"x":0,"y":0,"scale":1.25,"transform":0,"disabled":false},
 {"name":"DP-1","width":3840,"height":2160,"x":2048,"y":0,"scale":1.5,"transform":0,"disabled":false},
 {"name":"HDMI-A-1","width":1920,"height":1080,"x":4608,"y":0,"scale":1,"transform":1,"disabled":false}]
JSON
STUB
chmod 0755 "${WORK}/hypr/hyprctl"
cat > "${WORK}/bar/displays-place.qml" <<'QML'
import QtQuick
import Quickshell
import "controlcenter"
ShellRoot {
    FloatingWindow {
        DisplaysPanel {
            id: panel
            Timer {
                interval: 1500
                running: true
                onTriggered: {
                    panel.place(2, -1050, 20, 80);
                    console.warn("placed " + panel.pending.map(p => p.name + "@" + p.x + "x" + p.y).join(" "));
                }
            }
        }
    }
}
QML
got="$(qml_output "${WORK}/bar" displays-place.qml -e PATH=/hypr:/usr/bin:/bin -v "${WORK}/hypr:/hypr:ro,Z" \
    | sed -n 's/.*WARN qml: placed //p' | tail -n 1)"
if [ "${got}" = "eDP-1@1080x0 DP-1@3128x0 HDMI-A-1@0x0" ]; then
    ok "a dragged screen snaps to the next one's edge, and the layout starts at 0, 0"
else
    fail "a dragged screen snaps to the next one's edge, and the layout starts at 0, 0"
    echo "        got: ${got}"
fi

echo "screensaver"
# Started at once, as a FloatingWindow, like the bar.
sed -i -e 's/^        PanelWindow {/        FloatingWindow {/' -e '/anchors { top: true; bottom: true/d' \
    -e '/exclusionMode:/d' -e '/WlrLayershell/d' \
    -e 's/^    property bool active: false/    property bool active: true/' "${WORK}/bar/Screensaver.qml"
printf 'import Quickshell\nShellRoot { Screensaver {} }\n' > "${WORK}/bar/screensaver-only.qml"
check_clean "the screensaver loads" "${WORK}/bar" screensaver-only.qml

echo "notifications"
# The toasts as a FloatingWindow, beside the list under the bell. There is
# no session bus in the container, so the service only says it cannot start.
sed -i -e 's/^PanelWindow {/FloatingWindow {/' -e '/anchors { top: true; right: true }/d' \
    -e '/margins { top: 8; right: 8 }/d' -e '/exclusionMode:/d' -e '/WlrLayershell/d' "${WORK}/bar/Toasts.qml"
printf 'import Quickshell\nShellRoot { Toasts {}\n FloatingWindow { NotificationCenter {} } }\n' \
    > "${WORK}/bar/notifications-only.qml"
check_clean "the toasts and the notification list load" "${WORK}/bar" notifications-only.qml

echo "login screen"
sed -i 's/^        PanelWindow {/        FloatingWindow {/; /anchors { top: true; bottom: true/d; /exclusionMode:/d; /WlrLayershell/d' \
    "${WORK}/bar/greeter.qml"
check_clean "the login screen loads" "${WORK}/bar" greeter.qml

echo
echo "${PASS} passed, ${FAIL} failed"
[ "${FAIL}" -eq 0 ]
