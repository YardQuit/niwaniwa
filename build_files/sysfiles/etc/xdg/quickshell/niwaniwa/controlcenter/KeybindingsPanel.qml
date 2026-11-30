// Keyboard shortcuts: every keybinding in /usr/share/niwaniwa/keybindings,
// by section, with its keys. Clicking the keys records new ones; "default"
// puts the default back and "none" unbinds. Keys used by two bindings are
// marked with "!" and the other binding named. Changes go through niwaniwa-keys, which reloads Hyprland.
//
// While recording, Hyprland is switched to the empty "niwaniwa-record"
// submap (niwaniwa.lua), so a combination that is already bound reaches this
// window instead of doing its work. Escape, the only key bound there, leaves
// the submap, as does a pause of ten seconds.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "../tui"
import Quickshell
import Quickshell.Io
import ".."

Panel {
    id: panel
    title: "Keyboard shortcuts"

    // { section, name, keys, defaultKeys, description } for every binding.
    property var bindings: []
    readonly property var sections: [...new Set(bindings.map(b => b.section))]
    // The name of the binding being recorded, or "".
    property string recording: ""

    // A combination as compared: capitals, no spaces.
    function normal(combo) {
        return combo.toUpperCase().replace(/\s+/g, "");
    }

    // For each combination, the descriptions of the bindings using it.
    readonly property var users: {
        const map = {};
        for (const b of bindings)
            for (const combo of b.keys.split(",").map(normal).filter(c => c !== ""))
                (map[combo] = map[combo] || []).push(b.description);
        return map;
    }

    // The other bindings sharing a combination with this one.
    function clashes(binding) {
        const others = new Set();
        for (const combo of binding.keys.split(",").map(normal).filter(c => c !== ""))
            for (const d of users[combo] || [])
                if (d !== binding.description)
                    others.add(d);
        return [...others];
    }

    function refresh() {
        list.running = true;
    }

    function run(command) {
        change.command = command;
        change.running = true;
    }

    function startRecording(name) {
        recording = name;
        recorder.forceActiveFocus();
        giveUp.restart();
        Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.submap(\"niwaniwa-record\")"]);
    }

    function stopRecording() {
        recording = "";
        giveUp.stop();
        Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.submap(\"reset\")"]);
    }

    // Hyprland's name for a key, from Qt's: letters and digits as they are,
    // named keys by their XKB names, and anything else by its key code.
    function keyName(event) {
        const k = event.key;
        if (k >= Qt.Key_A && k <= Qt.Key_Z)
            return String.fromCharCode(k);
        if (k >= Qt.Key_0 && k <= Qt.Key_9)
            return String.fromCharCode(k);
        if (k >= Qt.Key_F1 && k <= Qt.Key_F24)
            return "F" + (k - Qt.Key_F1 + 1);
        const named = {
            [Qt.Key_Return]: "RETURN", [Qt.Key_Enter]: "RETURN", [Qt.Key_Escape]: "ESCAPE",
            [Qt.Key_Tab]: "TAB", [Qt.Key_Backtab]: "TAB", [Qt.Key_Space]: "SPACE",
            [Qt.Key_Backspace]: "BACKSPACE", [Qt.Key_Delete]: "DELETE", [Qt.Key_Insert]: "INSERT",
            [Qt.Key_Home]: "HOME", [Qt.Key_End]: "END", [Qt.Key_PageUp]: "Prior", [Qt.Key_PageDown]: "Next",
            [Qt.Key_Left]: "LEFT", [Qt.Key_Right]: "RIGHT", [Qt.Key_Up]: "UP", [Qt.Key_Down]: "DOWN",
            [Qt.Key_Print]: "PRINT", [Qt.Key_Minus]: "minus", [Qt.Key_Equal]: "equal",
            [Qt.Key_Comma]: "comma", [Qt.Key_Period]: "period", [Qt.Key_Slash]: "slash",
            [Qt.Key_Semicolon]: "semicolon", [Qt.Key_Apostrophe]: "apostrophe", [Qt.Key_Backslash]: "backslash",
            [Qt.Key_BracketLeft]: "bracketleft", [Qt.Key_BracketRight]: "bracketright",
            [Qt.Key_QuoteLeft]: "grave",
            [Qt.Key_VolumeUp]: "XF86AudioRaiseVolume", [Qt.Key_VolumeDown]: "XF86AudioLowerVolume",
            [Qt.Key_VolumeMute]: "XF86AudioMute", [Qt.Key_MicMute]: "XF86AudioMicMute",
            [Qt.Key_MonBrightnessUp]: "XF86MonBrightnessUp", [Qt.Key_MonBrightnessDown]: "XF86MonBrightnessDown",
            [Qt.Key_MediaNext]: "XF86AudioNext", [Qt.Key_MediaPrevious]: "XF86AudioPrev",
            [Qt.Key_MediaPlay]: "XF86AudioPlay", [Qt.Key_MediaPause]: "XF86AudioPause",
            [Qt.Key_MediaTogglePlayPause]: "XF86AudioPlay",
        };
        if (named[k] !== undefined)
            return named[k];
        // With Shift held Qt names the shifted symbol ("!" for 1); the key code
        // is the same either way.
        return "code:" + event.nativeScanCode;
    }

    Component.onCompleted: refresh()

    Process {
        id: list
        command: ["niwaniwa-keys"]
        stdout: StdioCollector {
            onStreamFinished: panel.bindings = text.split("\n").filter(l => l !== "").map(l => {
                const f = l.split("|");
                return { section: f[0], name: f[1], keys: f[2], defaultKeys: f[3], description: f[4] };
            })
        }
    }

    Process {
        id: change
        onExited: panel.refresh()
    }

    Timer {
        id: giveUp
        interval: 10000
        onTriggered: panel.stopRecording()
    }

    // Takes the keys while recording. Modifiers alone wait for the key they
    // go with.
    Item {
        id: recorder
        Keys.onPressed: event => {
            event.accepted = true;
            if (panel.recording === "")
                return;
            if ([Qt.Key_Meta, Qt.Key_Super_L, Qt.Key_Super_R, Qt.Key_Control, Qt.Key_Alt, Qt.Key_Shift,
                 Qt.Key_AltGr, Qt.Key_CapsLock].includes(event.key))
                return;
            const parts = [];
            if (event.modifiers & Qt.MetaModifier) parts.push("SUPER");
            if (event.modifiers & Qt.ControlModifier) parts.push("CTRL");
            if (event.modifiers & Qt.AltModifier) parts.push("ALT");
            if (event.modifiers & Qt.ShiftModifier) parts.push("SHIFT");
            parts.push(panel.keyName(event));
            const name = panel.recording;
            panel.stopRecording();
            panel.run(["niwaniwa-keys", "set", name, parts.join(" + ")]);
        }
    }

    Repeater {
        model: panel.sections

        Group {
            id: section
            required property string modelData
            title: modelData

            Repeater {
                model: panel.bindings.filter(b => b.section === section.modelData)

                Option {
                    id: row
                    required property var modelData
                    readonly property var others: panel.clashes(modelData)
                    label: modelData.description
                    description: others.length > 0 ? "Also: " + others.join(", ") : ""

                    RowLayout {
                        spacing: 6

                        Button {
                            implicitWidth: 260
                            text: panel.recording === row.modelData.name ? "Press the keys…"
                                : (row.modelData.keys !== "" ? row.modelData.keys : "None")
                                  + (row.others.length > 0 ? " !" : "")
                            checkable: true
                            checked: panel.recording === row.modelData.name
                            onClicked: panel.recording === row.modelData.name ? panel.stopRecording()
                                                                              : panel.startRecording(row.modelData.name)
                        }
                        Button {
                            text: "default"
                            enabled: row.modelData.keys !== row.modelData.defaultKeys
                            ToolTip.visible: hovered
                            ToolTip.text: "Back to " + (row.modelData.defaultKeys || "none")
                            onClicked: panel.run(["niwaniwa-keys", "reset", row.modelData.name])
                        }
                        Button {
                            text: "none"
                            enabled: row.modelData.keys !== ""
                            ToolTip.visible: hovered
                            ToolTip.text: "No keys"
                            onClicked: panel.run(["niwaniwa-keys", "set", row.modelData.name, ""])
                        }
                    }
                }
            }
        }
    }

    Label {
        Layout.fillWidth: true
        Layout.margins: 4
        wrapMode: Text.Wrap
        color: Theme.muted
        font.pixelSize: Theme.fontSizeSmall
        text: "Super with the left mouse button moves a window, with the right one resizes it, and with the "
            + "wheel goes through the workspaces. Bindings of your own go in ~/.config/hypr/hyprland.lua."
    }

    Item { Layout.preferredHeight: 12 }
}
