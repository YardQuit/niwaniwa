// A colour for a setting that is empty while the theme's colour applies: a
// "#rrggbb" or "#rrggbbaa" box, saved when Enter is pressed or the box loses
// the focus, a sample of the colour, Pick to take one from the screen with
// hyprpicker, and Theme's to empty it again.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import Quickshell.Io
import "../tui"
import ".."

RowLayout {
    id: setting

    // The setting.
    required property string key
    readonly property string value: Settings.values[key] ?? ""

    // Turns "#rrggbbaa" into the "#aarrggbb" Qt reads, so the sample shows the
    // opacity too.
    function qtColour(hex) {
        const digits = hex.replace(/^#/, "");
        return "#" + (digits.length === 8 ? digits.slice(6) + digits.slice(0, 6) : digits);
    }

    function save(text) {
        const digits = text.trim().replace(/^#/, "");
        const next = digits === "" ? "" : "#" + digits.toLowerCase();
        if (next !== value)
            Settings.save({ [key]: next });
    }

    spacing: 8

    Rectangle {
        implicitWidth: 24
        implicitHeight: 24
        color: setting.value !== "" ? setting.qtColour(setting.value) : "transparent"
        border.width: 1
        border.color: Theme.line
    }

    TextField {
        id: box
        implicitWidth: 120
        placeholderText: "theme's"
        text: setting.value
        validator: RegularExpressionValidator { regularExpression: /(#?([0-9a-fA-F]{6}|[0-9a-fA-F]{8}))?/ }
        onEditingFinished: if (acceptableInput) setting.save(text)
    }

    Button {
        text: "Pick"
        enabled: !picker.running
        ToolTip.visible: hovered
        ToolTip.text: "Click anywhere on the screen to take its colour."
        onClicked: picker.running = true
    }

    Button {
        text: "Theme's"
        enabled: setting.value !== ""
        onClicked: setting.save("")
    }

    Process {
        id: picker
        command: ["hyprpicker", "--format=hex", "--no-fancy", "--quiet"]
        stdout: StdioCollector {
            onStreamFinished: {
                const picked = text.trim();
                if (/^#[0-9a-fA-F]{6}$/.test(picked))
                    setting.save(picked);
            }
        }
    }
}
