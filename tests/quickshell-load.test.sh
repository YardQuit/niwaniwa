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
        grep -E 'ERROR|Could not open|TypeError|ReferenceError|is not a type|unavailable|Cannot assign|not loaded' |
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
sed -i 's/^PanelWindow {/FloatingWindow {/; s/^    anchors { top: true; left: true; right: true }/    implicitWidth: 1200/' \
    "${WORK}/bar/Bar.qml"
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

echo "login screen"
sed -i 's/^        PanelWindow {/        FloatingWindow {/; /anchors { top: true; bottom: true/d; /exclusionMode:/d; /WlrLayershell/d' \
    "${WORK}/bar/greeter.qml"
check_clean "the login screen loads" "${WORK}/bar" greeter.qml

echo
echo "${PASS} passed, ${FAIL} failed"
[ "${FAIL}" -eq 0 ]
