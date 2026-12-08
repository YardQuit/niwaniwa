// Displays: where the screens sit beside each other (dragged in a small
// map of them), and each screen's resolution, scale, orientation, variable
// refresh rate and whether it is used. "Apply" writes ~/.config/niwaniwa/monitors.lua, one hl.monitor
// line per screen, which niwaniwa.lua loads, and reloads Hyprland. Unless
// the change is kept within 15 seconds, the previous file comes back, so a
// screen that goes dark puts itself right.
//
// A screen's resolution is "Automatic" (Hyprland's preferred mode, the best
// fit, which follows a virtual machine's window) unless one is picked here.
//
// With more than one screen, each of the workspaces 1 to 10 can belong to a
// screen: the workspace_<n>_screen settings, which niwaniwa.lua turns into
// workspace rules. Choosing a screen also moves the workspace there now.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "../tui"
import Quickshell
import Quickshell.Io
import ".."

Panel {
    id: panel
    title: "Displays"

    readonly property string file: Settings.configHome + "/niwaniwa/monitors.lua"
    readonly property var scales: [1, 1.25, 1.5, 1.75, 2]
    // Hyprland's transforms 0 to 7: the four turns, then the same flipped.
    readonly property var rotations: ["Normal", "90°", "180°", "270°",
        "Flipped", "Flipped, 90°", "Flipped, 180°", "Flipped, 270°"]
    // Hyprland's vrr values 0 to 3.
    readonly property var refreshChoices: ["Off", "On", "Full-screen windows", "Full-screen games and video"]

    // The screens as Hyprland reports them, and the settings being edited.
    property var screens: []
    property var pending: []
    // monitors.lua as it was before "Apply", and whether it existed.
    property string previousText: ""
    property bool previousExisted: false
    property int countdown: 0
    // Whether the write in progress is one to confirm, so the countdown
    // starts when it has succeeded.
    property bool confirming: false

    // Writes monitors.lua with text, and when confirm is set asks whether to
    // keep the result.
    function writeFile(text, confirm) {
        confirming = confirm;
        write.run(["sh", "-c", "mkdir -p \"$(dirname \"$1\")\"; if [ -n \"$2\" ]; then printf '%s' \"$2\" > \"$1\"; "
            + "else rm -f \"$1\"; fi; hyprctl reload >/dev/null", "sh", panel.file, text]);
    }

    function load() {
        monitors.running = true;
    }

    // What monitors.lua sets as key (mode or vrr) for the screen called
    // name, as text, or fallback when it sets none.
    function savedField(name, key, fallback) {
        const text = saved.loaded ? saved.text() : "";
        for (const line of text.split("\n")) {
            const m = line.match(/output = "((?:[^"\\]|\\.)*)"/);
            if (!m || m[1].replace(/\\(.)/g, "$1") !== name)
                continue;
            const v = line.match(new RegExp("\\b" + key + ' = (?:"([^"]*)"|([-0-9.]+))'));
            return v ? (v[1] ?? v[2]) : fallback;
        }
        return fallback;
    }

    // A pending entry for a screen as it is now.
    function entryFor(m) {
        return {
            name: m.name,
            enabled: !m.disabled,
            mode: savedField(m.name, "mode", "preferred"),
            vrr: Number(savedField(m.name, "vrr", "0")),
            scale: Number(m.scale),
            transform: m.transform % 8,
            x: m.x ?? 0,
            y: m.y ?? 0,
            // Where it sits is kept as Hyprland has it until it is dragged.
            placed: true,
            width: m.width,
            height: m.height,
        };
    }

    // A pending screen's size on the desktop: its mode over its scale, turned
    // for 90° and 270°.
    function logicalSize(p) {
        const mode = /^(\d+)x(\d+)/.exec(p.mode);
        const w = mode ? Number(mode[1]) : p.width;
        const h = mode ? Number(mode[2]) : p.height;
        const turned = p.transform % 2 === 1;
        return { w: Math.round((turned ? h : w) / p.scale), h: Math.round((turned ? w : h) / p.scale) };
    }

    // Moves screen "index" to x, y, then to the nearest edge of another screen
    // within "snap", and shifts all of them so the top left is 0, 0.
    function place(index, x, y, snap) {
        const copy = pending.map(p => Object.assign({}, p));
        const me = logicalSize(copy[index]);
        let bestX = x, bestY = y, dx = snap, dy = snap;
        copy.forEach((o, i) => {
            if (i === index || !o.enabled)
                return;
            const s = logicalSize(o);
            for (const cx of [o.x + s.w, o.x - me.w, o.x, o.x + s.w - me.w])
                if (Math.abs(cx - x) < dx) { dx = Math.abs(cx - x); bestX = cx; }
            for (const cy of [o.y, o.y + s.h, o.y - me.h, o.y + s.h - me.h])
                if (Math.abs(cy - y) < dy) { dy = Math.abs(cy - y); bestY = cy; }
        });
        copy[index].x = Math.round(bestX);
        copy[index].y = Math.round(bestY);
        const used = copy.filter(p => p.enabled);
        const minX = Math.min(...used.map(p => p.x)), minY = Math.min(...used.map(p => p.y));
        for (const p of copy) {
            p.x -= minX;
            p.y -= minY;
            p.placed = true;
        }
        pending = copy;
    }

    // Lets Hyprland place every screen itself again.
    function placeAutomatically() {
        pending = pending.map(p => Object.assign({}, p, { placed: false }));
    }

    function change(index, key, value) {
        const copy = pending.map(p => Object.assign({}, p));
        copy[index][key] = value;
        pending = copy;
    }

    function luaString(s) {
        return "\"" + String(s).replace(/\\/g, "\\\\").replace(/"/g, "\\\"") + "\"";
    }

    function rules() {
        const lines = ["-- Written by Settings > Displays. Replaced when the screens are set there again."];
        for (const p of pending) {
            if (!p.enabled)
                lines.push("hl.monitor({ output = " + luaString(p.name) + ", disabled = true })");
            else
                lines.push("hl.monitor({ output = " + luaString(p.name) + ", mode = " + luaString(p.mode)
                    + ", position = " + luaString(p.placed ? p.x + "x" + p.y : "auto") + ", scale = " + p.scale
                    + ", transform = " + p.transform + ", vrr = " + p.vrr + " })");
        }
        return lines.join("\n") + "\n";
    }

    function apply() {
        previousExisted = saved.loaded;
        previousText = saved.loaded ? saved.text() : "";
        writeFile(rules(), true);
    }

    function keep() {
        countdown = 0;
        load();
    }

    function revert() {
        countdown = 0;
        writeFile(previousExisted ? previousText : "", false);
    }

    // The workspaces' screens: "" for any screen, else a screen's name.
    function workspaceScreen(n) {
        return Settings.values["workspace_" + n + "_screen"] ?? "";
    }

    // Moves workspace n to the screen called name, if the workspace exists;
    // the setting itself is saved by the drop-down.
    function moveWorkspace(n, name) {
        if (name !== "")
            Quickshell.execDetached(["hyprctl", "dispatch",
                "hl.dsp.workspace.move({ workspace = \"" + n + "\", monitor = " + luaString(name) + " })"]);
    }

    Component.onCompleted: load()

    Process {
        id: monitors
        command: ["hyprctl", "monitors", "all", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    panel.screens = JSON.parse(text);
                } catch (e) {
                    panel.screens = [];
                }
                panel.pending = panel.screens.map(m => panel.entryFor(m));
            }
        }
    }

    FileView {
        id: saved
        path: panel.file
        // Read before the screens are listed, which looks up their saved modes.
        blockLoading: true
        watchChanges: true
        onFileChanged: reload()
    }

    // Writes monitors.lua (or removes it when the text is empty, which brings
    // back Hyprland's own choice) and reloads Hyprland.
    Command {
        id: write
        onDone: ok => {
            if (ok && panel.confirming)
                panel.countdown = 15;
            else if (panel.countdown === 0)
                panel.load();
        }
    }

    Timer {
        running: panel.countdown > 0
        interval: 1000
        repeat: true
        onTriggered: {
            panel.countdown -= 1;
            if (panel.countdown === 0)
                panel.revert();
        }
    }

    Group {
        visible: write.error !== ""
        title: "The settings were not saved"
        description: write.error
    }

    Group {
        visible: panel.countdown > 0
        title: "Keep these settings?"
        description: "The previous settings come back in " + panel.countdown + " seconds."

        RowLayout {
            Layout.margins: 14
            spacing: 10
            Button { text: "Keep"; highlighted: true; onClicked: panel.keep() }
            Button { text: "Revert"; onClicked: panel.revert() }
        }
    }

    Group {
        visible: panel.pending.filter(p => p.enabled).length > 1
        title: "Arrangement"
        description: "Drag a screen to where it stands; it snaps to the edges of the others. Apply to use it."

        // The screens in use drawn to scale, each named and numbered.
        Item {
            id: map
            Layout.fillWidth: true
            Layout.margins: 14
            implicitHeight: 220

            readonly property var used: panel.pending.map((p, i) => ({ p: p, i: i, s: panel.logicalSize(p) }))
                .filter(e => e.p.enabled)
            readonly property real spanW: Math.max(1, ...used.map(e => e.p.x + e.s.w))
            readonly property real spanH: Math.max(1, ...used.map(e => e.p.y + e.s.h))
            // Desktop pixels to map pixels, leaving room to drag past the edges.
            readonly property real factor: Math.min(width / spanW, height / spanH) * 0.7
            readonly property real offsetX: (width - spanW * factor) / 2
            readonly property real offsetY: (height - spanH * factor) / 2

            Rectangle {
                anchors.fill: parent
                color: "transparent"
                border.width: 1
                border.color: Theme.line
            }

            Repeater {
                model: map.used

                Rectangle {
                    id: box
                    required property var modelData
                    readonly property bool dragging: area.drag.active

                    x: map.offsetX + modelData.p.x * map.factor
                    y: map.offsetY + modelData.p.y * map.factor
                    width: modelData.s.w * map.factor
                    height: modelData.s.h * map.factor
                    color: dragging ? Theme.accent : Theme.surface
                    border.width: 1
                    border.color: area.containsMouse || dragging ? Theme.accent : Theme.muted
                    z: dragging ? 1 : 0

                    Column {
                        anchors.centerIn: parent
                        Label {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: String(box.modelData.i + 1)
                            font.pixelSize: Theme.fontSizeTitle
                            font.bold: true
                            color: box.dragging ? Theme.background : Theme.foreground
                        }
                        Label {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: box.modelData.p.name
                            font.pixelSize: Theme.fontSizeSmall
                            color: box.dragging ? Theme.background : Theme.muted
                        }
                    }

                    MouseArea {
                        id: area
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.SizeAllCursor
                        drag.target: box
                        drag.threshold: 2
                        onReleased: {
                            if (!drag.active && Math.abs(box.x - (map.offsetX + box.modelData.p.x * map.factor)) < 1)
                                return;
                            panel.place(box.modelData.i, (box.x - map.offsetX) / map.factor,
                                        (box.y - map.offsetY) / map.factor, 80);
                        }
                    }
                }
            }
        }

        RowLayout {
            Layout.margins: 14
            Layout.topMargin: 0
            Label {
                Layout.fillWidth: true
                text: panel.pending.every(p => !p.placed) ? "Hyprland places them; drag one to place them yourself."
                    : panel.pending.filter(p => p.enabled).map((p, i) => p.name + " at " + p.x + ", " + p.y).join("   ")
                color: Theme.muted
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.Wrap
            }
            Button {
                text: "Place automatically"
                onClicked: panel.placeAutomatically()
            }
        }
    }

    Repeater {
        model: panel.screens

        Group {
            id: screenGroup
            required property var modelData
            required property int index
            readonly property var entry: panel.pending[index] ?? panel.entryFor(modelData)
            readonly property var modes: [...new Set((modelData.availableModes ?? []).map(m => m.replace(/Hz$/, "")))]
            readonly property int enabledCount: panel.pending.filter(p => p.enabled).length

            title: (index + 1) + ". " + (modelData.make && modelData.model ? modelData.make + " " + modelData.model
                : modelData.description) + " (" + modelData.name + ")"

            Option {
                label: "Use this screen"
                description: screenGroup.entry.enabled && screenGroup.enabledCount === 1 ? "The only screen in use stays on." : ""
                Switch {
                    checked: screenGroup.entry.enabled
                    enabled: !(screenGroup.entry.enabled && screenGroup.enabledCount === 1)
                    onToggled: panel.change(screenGroup.index, "enabled", checked)
                }
            }

            Option {
                label: "Resolution"
                visible: screenGroup.entry.enabled
                ComboBox {
                    readonly property var choices: ["preferred", ...screenGroup.modes]
                    implicitWidth: 280
                    model: choices.map(c => c === "preferred" ? "Automatic (best fit)" : c)
                    currentIndex: Math.max(0, choices.indexOf(screenGroup.entry.mode))
                    onActivated: i => panel.change(screenGroup.index, "mode", choices[i])
                }
            }

            Option {
                label: "Scale"
                visible: screenGroup.entry.enabled
                ComboBox {
                    implicitWidth: 240
                    model: panel.scales.map(s => Math.round(s * 100) + " %")
                    currentIndex: Math.max(0, panel.scales.indexOf(screenGroup.entry.scale))
                    onActivated: i => panel.change(screenGroup.index, "scale", panel.scales[i])
                }
            }

            Option {
                label: "Orientation"
                visible: screenGroup.entry.enabled
                ComboBox {
                    implicitWidth: 240
                    model: panel.rotations
                    currentIndex: screenGroup.entry.transform
                    onActivated: i => panel.change(screenGroup.index, "transform", i)
                }
            }

            Option {
                label: "Variable refresh rate"
                description: "The screen follows the frame rate of a game or video. It needs a screen with "
                    + "FreeSync or G-Sync Compatible, and some screens flicker with it."
                visible: screenGroup.entry.enabled
                ComboBox {
                    implicitWidth: 280
                    model: panel.refreshChoices
                    currentIndex: Math.min(Math.max(screenGroup.entry.vrr, 0), 3)
                    onActivated: i => panel.change(screenGroup.index, "vrr", i)
                }
            }
        }
    }

    Group {
        id: workspaces
        // A screen named in a setting but not connected stays a choice.
        readonly property var savedScreens: [...Array(10).keys()].map(i => panel.workspaceScreen(i + 1))
            .filter(s => s !== "")
        readonly property var choices: [{ value: "", label: "Any screen" }].concat(
            panel.screens.map(m => ({ value: m.name, label: m.name })),
            [...new Set(savedScreens)].filter(s => !panel.screens.some(m => m.name === s))
                .map(s => ({ value: s, label: s + " (not connected)" })))

        visible: panel.screens.length > 1 || savedScreens.length > 0
        title: "Workspaces"
        description: "The screen each workspace opens on; the first one a screen has is shown when it comes on. "
            + "A workspace whose screen is not connected opens on another."

        Repeater {
            model: 10

            Option {
                required property int index
                label: "Workspace " + (index + 1)
                SettingChoice {
                    key: "workspace_" + (index + 1) + "_screen"
                    choices: workspaces.choices
                    onActivated: i => panel.moveWorkspace(index + 1, workspaces.choices[i].value)
                }
            }
        }
    }

    RowLayout {
        Layout.bottomMargin: 28
        spacing: 10

        Button {
            text: "Apply"
            highlighted: true
            enabled: panel.countdown === 0 && !write.busy
            onClicked: panel.apply()
        }
        Button {
            text: "Use automatic settings"
            enabled: panel.countdown === 0 && !write.busy && saved.loaded
            ToolTip.visible: hovered
            ToolTip.text: "Forget the screens set here and let Hyprland choose."
            onClicked: {
                panel.previousExisted = saved.loaded;
                panel.previousText = saved.loaded ? saved.text() : "";
                panel.writeFile("", true);
            }
        }
    }
}
