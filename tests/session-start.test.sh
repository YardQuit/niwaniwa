#!/usr/bin/bash
#
# Checks the order of what the Hyprland session starts. Each hl.exec_cmd
# runs at once and in parallel with the others, so a systemd user unit that
# needs the session's environment (WAYLAND_DISPLAY and the like) must be
# started in the same command, after the environment is imported. It checks
# that the shell's polkit prompt is the session's polkit agent and that no other agent is
# started, since only one can register and without one no password prompt
# ever appears for pkexec or firewall-cmd. It also checks that Qt's file
# dialogs come from the GTK portal, which follows dark or light.
#
# Usage:
#   ./tests/session-start.test.sh
#
# Reads only this checkout.
#
# set -e is deliberately absent: this reports rather than aborts.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CONFIG="${ROOT}/build_files/sysfiles/usr/share/niwaniwa/hypr/niwaniwa.lua"

PASS=0
FAIL=0
ok()   { echo "  ok    $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL  $1"; FAIL=$((FAIL + 1)); }

## The hyprland.start handler, with each exec_cmd's string pieces joined so
## that one command is one line.
COMMANDS="$(sed -n '/hl.on("hyprland.start"/,/^end)/p' "${CONFIG}" \
    | sed -z 's/"\n *\.\. "//g' | grep -o 'hl.exec_cmd("[^"]*")')"

IMPORT='dbus-update-activation-environment --systemd --all && '

for unit in xdg-desktop-autostart.target; do
    line="$(grep -F "${unit}" <<< "${COMMANDS}")"
    if [ -z "${line}" ]; then
        fail "${unit} is started with the session"
    elif [[ "${line}" == *"${IMPORT}"*"systemctl --user start"*"${unit}"* ]]; then
        ok "${unit} starts after the environment is imported"
    else
        fail "${unit} starts after the environment is imported"
        echo "        ${line}"
    fi
done

## The shell answers polkit's requests; a second agent would fail to
## register, or take the requests from it.
SHELL_DIR="${ROOT}/build_files/sysfiles/etc/xdg/quickshell/niwaniwa"
## It runs from the image's path, so a copy of the shell in ~/.config cannot
## leave the session without it.
if grep -qF 'hl.exec_cmd("qs -p /etc/xdg/quickshell/niwaniwa/polkit.qml")' <<< "${COMMANDS}" \
    && grep -qE '^ *PolkitPrompt \{\}' "${SHELL_DIR}/polkit.qml" && grep -qE '^ *PolkitAgent \{' "${SHELL_DIR}/PolkitPrompt.qml"
then
    ok "the image's polkit prompt is the session's polkit agent, in a process of its own"
else
    fail "the image's polkit prompt is the session's polkit agent, in a process of its own"
fi
if grep -qiE 'polkit-?agent|policykit|polkit-gnome|polkit-kde' <<< "${COMMANDS}"; then
    fail "no other polkit agent is started"
else
    ok "no other polkit agent is started"
fi

## Qt's file dialogs (the Settings app's picture chooser) come from the GTK
## portal, which follows dark or light; Qt's own dialog is always light.
if grep -qF 'hl.env("QT_QPA_PLATFORMTHEME", "xdgdesktopportal")' "${CONFIG}"; then
    ok "Qt asks the desktop portal for file dialogs"
else
    fail "Qt asks the desktop portal for file dialogs"
fi
if grep -qx 'default=gtk' "${ROOT}/build_files/sysfiles/usr/share/xdg-desktop-portal/hyprland-portals.conf" 2>/dev/null
then
    ok "the GTK portal answers in the Hyprland session"
else
    fail "the GTK portal answers in the Hyprland session"
fi

echo
echo "${PASS} passed, ${FAIL} failed"
[ "${FAIL}" -eq 0 ]
