// Displays: each screen's resolution, scale, rotation and place, and whether
// it is used. "Apply" writes ~/.config/niwaniwa/monitors.lua, one hl.monitor
// line per screen, which niwaniwa.lua loads, and reloads Hyprland. Unless
// the change is kept within 15 seconds, the previous file comes back, so a
// screen that goes dark puts itself right.
//
// A screen's resolution is "Automatic" (Hyprland's preferred mode, the best
// fit, which follows a virtual machine's window) unless one is picked here.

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
    readonly property var rotations: ["Normal", "90°", "180°", "270°"]
    readonly property var places: [
        { label: "Automatic", value: "auto" },
        { label: "Right of the others", value: "auto-right" },
        { label: "Left of the others", value: "auto-left" },
        { label: "Above the others", value: "auto-up" },
        { label: "Below the others", value: "auto-down" },
    ]

    // The screens as Hyprland reports them, and the settings being edited.
    property var screens: []
    property var pending: []
    // monitors.lua as it was before "Apply", and whether it existed.
    property string previousText: ""
    property bool previousExisted: false
    property int countdown: 0

    function load() {
        monitors.running = true;
    }

    // The mode monitors.lua sets for a screen, or "preferred" when it sets
    // none.
    function savedMode(name) {
        const text = saved.loaded ? saved.text() : "";
        for (const line of text.split("\n")) {
            const m = line.match(/output = "((?:[^"\\]|\\.)*)", mode = "([^"]*)"/);
            if (m && m[1].replace(/\\(.)/g, "$1") === name)
                return m[2];
        }
        return "preferred";
    }

    // A pending entry for a screen as it is now.
    function entryFor(m) {
        return {
            name: m.name,
            enabled: !m.disabled,
            mode: savedMode(m.name),
            scale: Number(m.scale),
            transform: m.transform % 4,
            position: "auto",
        };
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
                    + ", position = " + luaString(p.position) + ", scale = " + p.scale
                    + ", transform = " + p.transform + " })");
        }
        return lines.join("\n") + "\n";
    }

    function apply() {
        previousExisted = saved.loaded;
        previousText = saved.loaded ? saved.text() : "";
        write.text = rules();
        write.running = true;
        countdown = 15;
    }

    function keep() {
        countdown = 0;
        load();
    }

    function revert() {
        countdown = 0;
        write.text = previousExisted ? previousText : "";
        write.running = true;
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
    Process {
        id: write
        property string text
        command: ["sh", "-c", "mkdir -p \"$(dirname \"$1\")\"; if [ -n \"$2\" ]; then printf '%s' \"$2\" > \"$1\"; "
            + "else rm -f \"$1\"; fi; hyprctl reload >/dev/null", "sh", panel.file, write.text]
        onExited: if (panel.countdown === 0) panel.load()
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

    Repeater {
        model: panel.screens

        Group {
            id: screenGroup
            required property var modelData
            required property int index
            readonly property var entry: panel.pending[index] ?? panel.entryFor(modelData)
            readonly property var modes: [...new Set((modelData.availableModes ?? []).map(m => m.replace(/Hz$/, "")))]
            readonly property int enabledCount: panel.pending.filter(p => p.enabled).length

            title: (modelData.make && modelData.model ? modelData.make + " " + modelData.model : modelData.description) + " (" + modelData.name + ")"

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
                label: "Rotation"
                visible: screenGroup.entry.enabled
                ComboBox {
                    implicitWidth: 240
                    model: panel.rotations
                    currentIndex: screenGroup.entry.transform
                    onActivated: i => panel.change(screenGroup.index, "transform", i)
                }
            }

            Option {
                label: "Place"
                visible: screenGroup.entry.enabled && panel.screens.length > 1
                ComboBox {
                    implicitWidth: 240
                    model: panel.places.map(p => p.label)
                    currentIndex: Math.max(0, panel.places.findIndex(p => p.value === screenGroup.entry.position))
                    onActivated: i => panel.change(screenGroup.index, "position", panel.places[i].value)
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
            enabled: panel.countdown === 0
            onClicked: panel.apply()
        }
        Button {
            text: "Use automatic settings"
            enabled: panel.countdown === 0 && saved.loaded
            ToolTip.visible: hovered
            ToolTip.text: "Forget the screens set here and let Hyprland choose."
            onClicked: {
                panel.previousExisted = saved.loaded;
                panel.previousText = saved.loaded ? saved.text() : "";
                write.text = "";
                write.running = true;
                panel.countdown = 15;
            }
        }
    }
}
