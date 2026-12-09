#!/usr/bin/bash
#
# Loads the niwaniwa QuickShell configuration's windows inside a built image,
# on Qt's offscreen platform, and fails on QML errors: every Settings panel,
# the Bluetooth pairing prompt, the bar, the login screen and the lock
# screen, whose password, key and fingerprint checks are run against PAM
# services of the test's own. It also runs commands through Settings' Command
# and checks their order and failure text.
#
# Usage:
#   ./tests/quickshell-load.test.sh [image]
#
# The image is the argument, else TEST_IMAGE (scripts/test.sh sets it), else
# localhost/niwaniwa:latest. Without podman or that image the test is
# skipped, as in the Checks workflow, which builds no image; the image
# build runs it against the image it built. The configuration is mounted read-only from this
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
IMAGE="${1:-${TEST_IMAGE:-localhost/niwaniwa:latest}}"

PASS=0
FAIL=0
ok()   { echo "  ok    $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL  $1"; FAIL=$((FAIL + 1)); }
check() {  # $1: description, $2: expected, $3: actual
    if [ "$2" = "$3" ]; then ok "$1"; else fail "$1 (expected '$2', got '$3')"; fi
}

if ! command -v podman >/dev/null || ! podman image exists "${IMAGE}" 2>/dev/null; then
    echo "skipped: no podman or no image ${IMAGE}"
    exit 0
fi

WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT
# The container's user is not the host's, so it reads the copy as "other".
chmod 0755 "${WORK}"
# Stands in for the image's own applet folder. The applets the image installs
# come from other projects, change with their releases and open layer-shell
# windows that cannot load here; the checks below use applets of their own.
mkdir -m 0755 "${WORK}/no-applets"

# Runs qs on one file of a configuration folder for a few seconds and prints
# its log. $1: folder, $2: file, then further options for podman.
qml_output() {
    local folder="$1" file="$2"
    shift 2
    podman run --rm --user 1000:1000 --network=none \
        -v "${WORK}/no-applets:/usr/share/quickshell/bar-applets:ro,Z" \
        -e HOME=/tmp -e XDG_RUNTIME_DIR=/tmp/rt -e QT_QPA_PLATFORM=offscreen -e LANG=C.UTF-8 \
        -e QF="${file}" "$@" -v "${folder}:/q:ro,Z" "${IMAGE}" \
        bash -c 'mkdir -m700 -p /tmp/rt; timeout 6 qs --no-color -p "/q/${QF}"' 2>&1
}

# Prints only the QML errors of qml_output, with the same arguments.
qml_errors() {
    qml_output "$@" |
        grep -E 'ERROR|Could not open|TypeError|ReferenceError|is not a type|unavailable|Cannot assign|not loaded|will not function|cannot read' |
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

# Without PipeWire pactl lists no sound cards; a stand-in lists two, so the
# Sound panel's cards are read and shown.
mkdir -m 0755 "${WORK}/fake-pactl"
cat > "${WORK}/fake-pactl/pactl" <<'SH'
#!/bin/sh
cat <<'JSON'
[{"name":"alsa_card.pci-0000_00_1f.3","properties":{"device.description":"Built-in Audio"},
  "active_profile":"output:analog-stereo",
  "profiles":{"off":{"description":"Off","available":true},
              "output:analog-stereo":{"description":"Analog Stereo Output","available":true},
              "output:hdmi-stereo":{"description":"Digital Stereo (HDMI) Output","available":false}}},
 {"name":"alsa_card.usb-headset","properties":{},"active_profile":"off",
  "profiles":{"off":{"description":"Off","available":true}}}]
JSON
SH
chmod 0755 "${WORK}/fake-pactl/pactl"
check_clean "sound, with two sound cards" "${CONFIG}" control-center.qml -e NIWANIWA_SETTINGS_PANEL=sound \
    -v "${WORK}/fake-pactl:/fake:ro,Z" -e PATH=/fake:/usr/bin:/usr/sbin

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
    Component.onCompleted: console.warn("demo applet: " + theme.barHeight + " " + theme.barFontSize + " " + theme.accent)
}
QML
log="$(qml_output "${WORK}/bar" shell.qml -v "${WORK}/applets:/tmp/.local/share/quickshell/bar-applets:ro,Z")"
if grep -q 'demo applet: 30 13 #' <<< "${log}"; then
    ok "an applet in the account's folder is loaded and given the theme"
else
    fail "an applet in the account's folder is loaded and given the theme"
fi

echo "polkit prompt"
# Without polkitd the agent never has a request, so the copy opens the
# window at once, as a FloatingWindow, with no request in it.
sed -e 's/^        active: agent.isActive/        active: true/' \
    -e 's/^        PanelWindow {/        FloatingWindow {/' \
    -e '/anchors { top: true; bottom: true/d; /exclusionMode:/d; /WlrLayershell/d; /^            screen:/d' \
    "${CONFIG}/PolkitPrompt.qml" > "${WORK}/bar/PolkitPrompt.qml"
check_clean "the password prompt loads" "${WORK}/bar" polkit.qml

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

echo "bar sizes"
# The applet is given its own size, out-of-range sizes are ignored, and the
# bar grows to fit the largest: 20 px * 2.3.
mkdir -m 0755 "${WORK}/sized"
printf 'bar_sizes=applet:demo=20,clock=40,tray=9\n' > "${WORK}/sized/settings"
chmod 0644 "${WORK}/sized/settings"
cat > "${WORK}/bar/sizes.qml" <<'QML'
import QtQuick
import Quickshell
ShellRoot {
    Timer {
        interval: 1000
        repeat: true
        running: true
        onTriggered: console.warn("sizes " + ["applet:demo", "clock", "tray", "title"].map(BarLayout.size).join(" ")
                                  + " height " + BarLayout.barHeight)
    }
}
QML
got="$(qml_output "${WORK}/bar" sizes.qml -v "${WORK}/sized:/tmp/.config/niwaniwa:ro,Z" \
    | sed -n 's/.*WARN qml: sizes //p' | tail -n 1)"
check "an item's own size, the bar's for the rest" "20 13 9 13 height 46" "${got}"
log="$(qml_output "${WORK}/bar" shell.qml -v "${WORK}/sized:/tmp/.config/niwaniwa:ro,Z" \
    -v "${WORK}/applets:/tmp/.local/share/quickshell/bar-applets:ro,Z")"
if grep -q 'demo applet: 46 20 #' <<< "${log}"; then
    ok "an applet's theme carries its own size and the bar's height"
else
    fail "an applet's theme carries its own size and the bar's height"
    grep 'demo applet' <<< "${log}" | sed 's/^/        /'
fi

echo "ssh switches"
# The Firewall page reads the ssh choices from /etc/niwaniwa/ssh, since
# sshd_config.d is root's alone. Clicking "Root may log in" off then asks
# niwaniwa-admin for no root and keeps passwords as the file has them. A
# stand-in pkexec prints what it was asked on stderr, which the page shows.
# Before either read is in, the page shows no choice as made.
mkdir -m 0755 "${WORK}/ssh" "${WORK}/ssh/stubs"
printf 'root=yes\npasswords=no\n' > "${WORK}/ssh/state"
printf '#!/bin/sh\necho "pkexec $*" >&2\nexit 1\n' > "${WORK}/ssh/stubs/pkexec"
chmod 0644 "${WORK}/ssh/state"
chmod 0755 "${WORK}/ssh/stubs/pkexec"
cat > "${WORK}/bar/ssh-root.qml" <<'QML'
import QtQuick
import Quickshell
import "controlcenter"
ShellRoot {
    FloatingWindow {
        FirewallPanel {
            id: panel
            // The switch inside the Option labelled "Root may log in".
            function find(item, label) {
                for (const child of item.children) {
                    if (child.label === label)
                        return child;
                    const found = find(child, label);
                    if (found)
                        return found;
                }
                return null;
            }
            function switchIn(item) {
                for (const child of item.children) {
                    if (child.toggled !== undefined && child.checked !== undefined)
                        return child;
                    const found = switchIn(child);
                    if (found)
                        return found;
                }
                return null;
            }
            // Until its first read the page shows no state of its own: the
            // ssh switches are off limits and the firewall says it is reading.
            Component.onCompleted: console.warn("before read " + panel.switchIn(panel.find(panel, "Root may log in")).enabled
                + " " + panel.find(panel, "Firewall").description)
            // The switch is clicked once the page shows keys only.
            Timer {
                interval: 200
                repeat: true
                running: true
                onTriggered: {
                    if (panel.sshPasswords)
                        return;
                    running = false;
                    const sw = panel.switchIn(panel.find(panel, "Root may log in"));
                    console.warn("root switch " + sw.checked);
                    sw.toggle();
                    sw.toggled();
                }
            }
            onMessageChanged: console.warn("asked " + message)
        }
    }
}
QML
log="$(qml_output "${WORK}/bar" ssh-root.qml -e PATH=/stubs:/usr/bin:/bin \
    -v "${WORK}/ssh/stubs:/stubs:ro,Z" -v "${WORK}/ssh/state:/etc/niwaniwa/ssh:ro,Z")"
check "nothing is shown as set before the page has read it" "false Reading the firewall settings…" \
    "$(sed -n 's/.*WARN qml: before read //p' <<< "${log}" | tail -n 1)"
check "the root switch shows the saved choice" "true" "$(sed -n 's/.*WARN qml: root switch //p' <<< "${log}" | tail -n 1)"
check "turning it off asks for no root, keeping keys only" "pkexec /usr/libexec/niwaniwa-admin ssh off no no" \
    "$(sed -n 's/.*WARN qml: asked //p' <<< "${log}" | tail -n 1)"

echo "setting choices"
# A drop-down shows the saved choice, the default's entry for an unset
# setting or an unknown value, and saves a choice through niwaniwa-settings,
# here a stand-in that writes what it was asked into a file.
mkdir -m 0777 "${WORK}/choice" "${WORK}/choice/out"
mkdir -m 0755 "${WORK}/choice/config" "${WORK}/choice/stubs"
printf 'window_workspace_style=fade\nlock_on=sometimes\n' > "${WORK}/choice/config/settings"
printf '#!/bin/sh\necho "$*" > /out/saved\n' > "${WORK}/choice/stubs/niwaniwa-settings"
chmod 0644 "${WORK}/choice/config/settings"
chmod 0755 "${WORK}/choice/stubs/niwaniwa-settings"
cat > "${WORK}/bar/choice.qml" <<'QML'
import QtQuick
import Quickshell
import "controlcenter"
ShellRoot {
    FloatingWindow {
        Column {
            SettingChoice {
                id: saved
                key: "window_workspace_style"
                defaultValue: "slide"
                choices: [
                    { value: "slide", label: "a" }, { value: "slidevert", label: "b" }, { value: "fade", label: "c" }
                ]
            }
            SettingChoice {
                id: unknown
                key: "lock_on"
                defaultValue: "screen_off"
                choices: [{ value: "screensaver", label: "a" }, { value: "screen_off", label: "b" }]
            }
            SettingChoice {
                id: unset
                key: "no_such_setting"
                defaultValue: "5"
                choices: [{ value: "0", label: "a" }, { value: "5", label: "b" }]
            }
        }
        // The account's settings file is read a moment after start.
        Timer {
            interval: 1000
            running: true
            onTriggered: {
                console.warn("indexes " + saved.currentIndex + " " + unknown.currentIndex + " " + unset.currentIndex);
                saved.activated(1);
            }
        }
    }
}
QML
log="$(qml_output "${WORK}/bar" choice.qml -e PATH=/stubs:/usr/bin:/bin -v "${WORK}/choice/stubs:/stubs:ro,Z" \
    -v "${WORK}/choice/config:/tmp/.config/niwaniwa:ro,Z" -v "${WORK}/choice/out:/out:Z")"
check "the saved choice, else the default's, is shown" "2 1 1" \
    "$(sed -n 's/.*WARN qml: indexes //p' <<< "${log}" | tail -n 1)"
check "a choice is saved by its value" "set window_workspace_style slidevert" \
    "$(cat "${WORK}/choice/out/saved" 2>/dev/null)"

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

echo "displays refresh rate and workspaces"
# The same three screens. monitors.lua gives DP-1 "full-screen windows" (2),
# which the panel reads back and writes again, and the settings put
# workspace 6 on DP-1 and workspace 4 on DP-3, not connected. Choosing
# HDMI-A-1 for workspace 6 saves it and moves the workspace there.
mkdir -m 0755 "${WORK}/ws" "${WORK}/ws/stubs" "${WORK}/ws/config" "${WORK}/ws/out"
chmod 0777 "${WORK}/ws/out"
cat > "${WORK}/ws/stubs/hyprctl" <<'STUB'
#!/bin/sh
case "$*" in
    "monitors all -j") cat <<'JSON' ;;
[{"name":"eDP-1","width":2560,"height":1600,"x":0,"y":0,"scale":1.25,"transform":0,"disabled":false},
 {"name":"DP-1","width":3840,"height":2160,"x":2048,"y":0,"scale":1.5,"transform":0,"disabled":false},
 {"name":"HDMI-A-1","width":1920,"height":1080,"x":4608,"y":0,"scale":1,"transform":1,"disabled":false}]
JSON
    dispatch*) echo "$*" >> /out/hyprctl ;;
esac
STUB
printf '#!/bin/sh\necho "$*" > /out/saved\n' > "${WORK}/ws/stubs/niwaniwa-settings"
chmod 0755 "${WORK}/ws/stubs/hyprctl" "${WORK}/ws/stubs/niwaniwa-settings"
cat > "${WORK}/ws/config/monitors.lua" <<'LUA'
hl.monitor({ output = "DP-1", mode = "preferred", position = "auto", scale = 1.5, transform = 0, vrr = 2 })
LUA
printf 'workspace_6_screen=DP-1\nworkspace_4_screen=DP-3\n' > "${WORK}/ws/config/settings"
chmod 0644 "${WORK}/ws/config/monitors.lua" "${WORK}/ws/config/settings"
cat > "${WORK}/bar/displays-workspaces.qml" <<'QML'
import QtQuick
import Quickshell
import "controlcenter"
ShellRoot {
    FloatingWindow {
        DisplaysPanel {
            id: panel
            function find(item, key) {
                if (item.key === key)
                    return item;
                for (const child of item.children) {
                    const found = find(child, key);
                    if (found)
                        return found;
                }
                return null;
            }
            Timer {
                interval: 1500
                running: true
                onTriggered: {
                    const choice = panel.find(panel, "workspace_6_screen");
                    console.warn("vrr " + panel.pending.map(p => p.vrr).join(" "));
                    console.warn("rule " + panel.rules().split("\n")[2]);
                    console.warn("choices " + choice.model.join(",") + " at " + choice.currentIndex);
                    choice.activated(3);
                }
            }
        }
    }
}
QML
log="$(qml_output "${WORK}/bar" displays-workspaces.qml -e PATH=/stubs:/usr/bin:/bin \
    -v "${WORK}/ws/stubs:/stubs:ro,Z" -v "${WORK}/ws/config:/tmp/.config/niwaniwa:ro,Z" -v "${WORK}/ws/out:/out:Z")"
check "a screen's refresh rate is read from monitors.lua" "0 2 0" \
    "$(sed -n 's/.*WARN qml: vrr //p' <<< "${log}" | tail -n 1)"
check "a screen's refresh rate is written to monitors.lua" \
    'hl.monitor({ output = "DP-1", mode = "preferred", position = "2048x0", scale = 1.5, transform = 0, vrr = 2 })' \
    "$(sed -n 's/.*WARN qml: rule //p' <<< "${log}" | tail -n 1)"
check "a workspace offers every screen and its saved one, not connected" \
    "Any screen,eDP-1,DP-1,HDMI-A-1,DP-3 (not connected) at 2" \
    "$(sed -n 's/.*WARN qml: choices //p' <<< "${log}" | tail -n 1)"
check "choosing a workspace's screen saves it" "set workspace_6_screen HDMI-A-1" \
    "$(cat "${WORK}/ws/out/saved" 2>/dev/null)"
check "choosing a workspace's screen moves the workspace there" \
    'dispatch hl.dsp.workspace.move({ workspace = "6", monitor = "HDMI-A-1" })' \
    "$(cat "${WORK}/ws/out/hyprctl" 2>/dev/null)"

echo "update download"
# Download is pressed twice in About, then another panel is opened before the
# stand-in niwaniwa-update finishes. It runs once, to its end, and a
# notification says the update is downloaded.
mkdir -m 0755 "${WORK}/update"
printf '#!/bin/sh\necho "$*" >> /tmp/rt/pkexec.log\nsleep 1.5\necho staged 43\n' > "${WORK}/update/pkexec"
printf '#!/bin/sh\necho "$*" >> /tmp/rt/notified\n' > "${WORK}/update/notify-send"
chmod 0755 "${WORK}/update/pkexec" "${WORK}/update/notify-send"
cat > "${WORK}/bar/update-download.qml" <<'QML'
import QtQuick
import Quickshell
import Quickshell.Io
ShellRoot {
    FloatingWindow {
        Loader { id: about; source: "controlcenter/AboutPanel.qml" }
        Timer {
            interval: 500
            running: true
            onTriggered: {
                about.item.runUpdate("download");
                about.item.runUpdate("download");
                about.source = "controlcenter/SoundPanel.qml";
            }
        }
        Process {
            id: report
            command: ["sh", "-c", "sed 's/^/ran /' /tmp/rt/pkexec.log; sed 's/^/notified /' /tmp/rt/notified"]
            stdout: SplitParser { onRead: line => console.warn("update " + line) }
        }
        Timer { interval: 3500; running: true; onTriggered: report.running = true }
    }
}
QML
log="$(qml_output "${WORK}/bar" update-download.qml -e PATH=/update:/usr/bin:/bin -v "${WORK}/update:/update:ro,Z" \
    | sed -n 's/.*WARN qml: update //p')"
expected="ran /usr/libexec/niwaniwa-update download
notified --app-name=Settings Update downloaded The newer image is used after a restart."
if [ "${log}" = "${expected}" ]; then
    ok "a download runs once, goes on in another panel and ends with a notification"
else
    fail "a download runs once, goes on in another panel and ends with a notification"
    printf '        got: %s\n' "${log//$'\n'/$'\n'             }"
fi

echo "update download under way"
# Settings opens while the download unit runs, started by an earlier Settings
# or the timer: About says it is downloading and waits for the unit, without
# root, then reloads the image status. The stand-in systemctl says
# "activating" once, then "inactive".
mkdir -m 0755 "${WORK}/unit"
cat > "${WORK}/unit/systemctl" <<'STUB'
#!/bin/sh
echo "$*" >> /tmp/rt/systemctl.log
[ "$(wc -l < /tmp/rt/systemctl.log)" -le 1 ] && echo activating || echo inactive
STUB
printf '#!/bin/sh\necho "$*" >> /tmp/rt/pkexec.log\n' > "${WORK}/unit/pkexec"
chmod 0755 "${WORK}/unit/systemctl" "${WORK}/unit/pkexec"
cat > "${WORK}/bar/update-watch.qml" <<'QML'
import QtQuick
import Quickshell
import Quickshell.Io
import "controlcenter"
ShellRoot {
    FloatingWindow {
        Loader { id: about; source: "controlcenter/AboutPanel.qml" }
        Timer {
            interval: 1000
            running: true
            onTriggered: console.warn("update at first " + Updater.busy + " " + Updater.verb + " " + Updater.state)
        }
        Connections {
            target: Updater
            function onFinished() { console.warn("update then " + Updater.busy + " '" + Updater.state + "'"); report.running = true; }
        }
        Process {
            id: report
            command: ["sh", "-c", "sed 's/^/asked /' /tmp/rt/systemctl.log; sed 's/^/root /' /tmp/rt/pkexec.log 2>/dev/null"]
            stdout: SplitParser { onRead: line => console.warn("update " + line) }
        }
    }
}
QML
log="$(qml_output "${WORK}/bar" update-watch.qml -e PATH=/unit:/usr/bin:/bin -v "${WORK}/unit:/unit:ro,Z" \
    | sed -n 's/.*WARN qml: update //p')"
expected="at first true download Downloading… This can take a few minutes.
then false ''
asked is-active bootc-fetch-apply-updates.service
asked is-active bootc-fetch-apply-updates.service"
if [ "${log}" = "${expected}" ]; then
    ok "a download under way is shown and waited for without root"
else
    fail "a download under way is shown and waited for without root"
    printf '        got: %s\n' "${log//$'\n'/$'\n'             }"
fi

echo "update check during a download"
# Check is pressed before Settings has seen that the download unit runs: the
# stand-in niwaniwa-update answers "downloading", and About then waits for
# the unit as when it was running at the start. The stand-in systemctl says
# "inactive", then "activating" once, then "inactive".
mkdir -m 0755 "${WORK}/during"
cat > "${WORK}/during/systemctl" <<'STUB'
#!/bin/sh
echo "$*" >> /tmp/rt/systemctl.log
[ "$(wc -l < /tmp/rt/systemctl.log)" -eq 2 ] && echo activating || echo inactive
STUB
printf '#!/bin/sh\necho downloading\n' > "${WORK}/during/pkexec"
chmod 0755 "${WORK}/during/systemctl" "${WORK}/during/pkexec"
cat > "${WORK}/bar/update-during.qml" <<'QML'
import QtQuick
import Quickshell
import "controlcenter"
ShellRoot {
    FloatingWindow {
        Loader { id: about; source: "controlcenter/AboutPanel.qml" }
        Timer { interval: 500; running: true; onTriggered: about.item.runUpdate("check") }
        Timer {
            interval: 1500
            running: true
            onTriggered: console.warn("update then " + Updater.busy + " " + Updater.verb + " " + Updater.state)
        }
        Connections {
            target: Updater
            function onFinished() { console.warn("update ended '" + Updater.state + "'"); }
        }
    }
}
QML
log="$(qml_output "${WORK}/bar" update-during.qml -e PATH=/during:/usr/bin:/bin -v "${WORK}/during:/during:ro,Z" \
    | sed -n 's/.*WARN qml: update //p')"
expected="ended 'Downloading… This can take a few minutes.'
then true download Downloading… This can take a few minutes.
ended ''"
if [ "${log}" = "${expected}" ]; then
    ok "a check during a download shows the download and waits for it"
else
    fail "a check during a download shows the download and waits for it"
    printf '        got: %s\n' "${log//$'\n'/$'\n'             }"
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

echo "password field"
# The field the login screen, the lock screen and the polkit prompt share:
# dimmed while it takes no typing, as while PAM checks a password.
cat > "${WORK}/bar/field.qml" <<'QML'
import QtQuick
import Quickshell
ShellRoot {
    FloatingWindow {
        LoginField {
            Component.onCompleted: {
                const seen = [opacity];
                inputEnabled = false;
                seen.push(opacity);
                inputEnabled = true;
                seen.push(opacity);
                console.warn("field " + seen.join(" "));
            }
        }
    }
}
QML
got="$(qml_output "${WORK}/bar" field.qml | sed -n 's/.*WARN qml: field //p' | tail -n 1)"
check "dimmed while it takes no typing, full again after" "1 0.4 1" "${got}"

echo "lock screen"
# The session lock needs a compositor, so a stand-in with the same properties
# takes its place, and the screens are FloatingWindows.
cat > "${WORK}/bar/LockStub.qml" <<'QML'
import QtQuick
Item {
    property bool locked
    property bool secure: true
    default property list<QtObject> surfaces
}
QML
sed -i 's/^    WlSessionLock {/    LockStub {/; s/^        WlSessionLockSurface {/        FloatingWindow {/' "${WORK}/bar/lock.qml"
check_clean "the lock screen loads" "${WORK}/bar" lock.qml

echo "lock screen checks"
# LockAuth against PAM services of the test's own: the password is "right"
# (pam_exec reads it), and the key and fingerprint services either let
# anyone in (open) or no one (shut). The lock screen's choices come from a
# stand-in /etc/niwaniwa/auth. Steps run a third of a second apart:
# "type:<text>" is Enter with that text, "active" starts the fingerprint
# reader, "maxtries" reports a fingerprint check that ran out of tries.
cat > "${WORK}/bar/lock-auth.qml" <<'QML'
import QtQuick
import Quickshell
import Quickshell.Services.Pam
ShellRoot {
    id: test
    property var steps: Quickshell.env("STEPS").split(";")
    property int step: 0
    LockAuth {
        id: auth
        pamDirectory: Quickshell.env("PAM_DIR")
        onSucceeded: console.warn("auth: succeeded")
        onMessageChanged: if (message !== "") console.warn("auth: message " + message)
        onFingerprintMessageChanged: console.warn("auth: fingerprint " + fingerprintMessage)
    }
    Timer {
        interval: 330
        repeat: true
        running: test.step < test.steps.length
        onTriggered: {
            const s = test.steps[test.step++];
            if (s.startsWith("type:"))
                auth.submit(s.slice(5));
            else if (s === "active")
                auth.active = true;
            else if (s === "maxtries")
                auth.readerEnded(PamResult.MaxTries, 5000);
        }
    }
}
QML
mkdir -m 0755 "${WORK}/pam" "${WORK}/pam/open" "${WORK}/pam/shut" "${WORK}/choice"
printf '#!/bin/sh\n[ "$(tr -d "\\000")" = right ]\n' > "${WORK}/pam/check"
for dir in open shut; do
    echo "auth required pam_exec.so quiet expose_authtok /pam/check" > "${WORK}/pam/${dir}/niwaniwa-lock"
done
for service in niwaniwa-lock-key niwaniwa-lock-fingerprint; do
    echo "auth required pam_permit.so" > "${WORK}/pam/open/${service}"
    echo "auth required pam_deny.so" > "${WORK}/pam/shut/${service}"
done
chmod -R a+rX "${WORK}/pam"
chmod 0755 "${WORK}/pam/check"
lock_log() {  # $1: PAM services (open or shut), $2: lock= choice, $3: steps; prints LockAuth's lines
    printf 'login=none\nsudo=none\nlock=%s\n' "$2" > "${WORK}/choice/auth"
    chmod 0644 "${WORK}/choice/auth"
    qml_output "${WORK}/bar" lock-auth.qml --user 973:973 -e PAM_DIR="/pam/$1" -e STEPS="$3" \
        -v "${WORK}/pam:/pam:ro,Z" -v "${WORK}/choice:/etc/niwaniwa:ro,Z" | sed -n 's/.*WARN qml: auth: //p'
}
check_lock() {  # $1: description, $2: "unlocks" or "stays locked", then lock_log's arguments
    local name="$1" want="$2" log got="stays locked"
    shift 2
    log="$(lock_log "$@")"
    [ "$(grep -c '^succeeded$' <<< "${log}")" -eq 1 ] && got="unlocks"
    if [ "${got}" = "${want}" ]; then ok "${name}"; else fail "${name}"; printf '        %s\n' "${log//$'\n'/$'\n'        }"; fi
}
check_lock "a wrong password stays locked" "stays locked" shut none "type:wrong"
check_lock "the right one unlocks" "unlocks" shut none "type:wrong;type:right"
check_lock "Enter with nothing typed does nothing when no key was chosen" "stays locked" open none "type:"
check_lock "with a key chosen it asks the key, which unlocks" "unlocks" open key "type:"
check_lock "a key PAM refuses stays locked" "stays locked" shut key "type:"
check_lock "the fingerprint reader does not run when not chosen" "stays locked" open none "active"
check_lock "nor before the screen is locked" "stays locked" open fingerprint "type:wrong"
check_lock "a fingerprint, when chosen, unlocks" "unlocks" open fingerprint "active"
check_lock "a fingerprint PAM refuses stays locked" "stays locked" shut fingerprint,key "active;type:;type:wrong"
check_lock "after three runs of wrong fingers the reader stops" "stays locked" open fingerprint \
    "maxtries;maxtries;maxtries;active"
check_lock "two such runs do not stop it" "unlocks" open fingerprint "maxtries;maxtries;active"
log="$(lock_log shut fingerprint active)"
if grep -q '^fingerprint No fingerprint reader to use$' <<< "${log}"; then
    ok "a reader that keeps failing at once is left alone"
else
    fail "a reader that keeps failing at once is left alone"
fi

echo "settings commands"
# Three commands asked for at once all run, in order, with Qt's controls
# imported as the panels have them. Failures read as sentences: a polkit
# refusal with no password agent, and a program's own message without its
# prefix.
cat > "${WORK}/bar/command.qml" <<'QML'
import QtQuick
import QtQuick.Controls.Basic
import Quickshell
import "controlcenter"
ShellRoot {
    property var log: []
    Command {
        id: command
        onDone: ok => {
            log = [...log, (ok ? "ok" : "failed: " + error)];
            if (!busy) {
                for (const line of log)
                    console.warn("command " + line);
                Qt.quit();
            }
        }
    }
    Component.onCompleted: {
        command.run(["true"]);
        command.run(["sh", "-c", "echo \"$1\" >&2; exit 127", "sh",
            "Error executing command as another user: No authentication agent found."]);
        command.run(["sh", "-c", "echo 'niwaniwa-admin: no such zone' >&2; exit 1"]);
    }
}
QML
no_agent="No password agent is running, so the administrator's password could not be asked for."
no_agent+=" Log out and in again to start it."
got="$(qml_output "${WORK}/bar" command.qml | sed -n 's/.*WARN qml: command //p')"
check "queued commands all run, in order" 3 "$(printf '%s\n' "${got}" | grep -c .)"
check "the first succeeds" "ok" "$(printf '%s\n' "${got}" | sed -n 1p)"
check "no password agent is named as such" \
    "failed: ${no_agent}" \
    "$(printf '%s\n' "${got}" | sed -n 2p)"
check "a program's message loses its prefix" "failed: no such zone" "$(printf '%s\n' "${got}" | sed -n 3p)"

echo
echo "${PASS} passed, ${FAIL} failed"
[ "${FAIL}" -eq 0 ]
