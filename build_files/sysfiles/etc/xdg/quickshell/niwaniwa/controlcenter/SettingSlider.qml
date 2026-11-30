// A slider for a number setting, with its value beside it. It is saved once
// the slider has been still for half a second, since saving some settings
// reloads Hyprland.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "../tui"
import ".."

RowLayout {
    id: slider

    // The setting, its range, its value when unset, the steps it moves in,
    // and the decimals and unit shown.
    required property string key
    property real from: 0
    property real to: 1
    property real defaultValue: 0
    property real stepSize: 1
    property int decimals: 0
    property string unit

    readonly property real saved: {
        const v = parseFloat(Settings.values[key] ?? "");
        return isNaN(v) ? defaultValue : v;
    }

    spacing: 8

    Timer {
        id: settle
        interval: 500
        onTriggered: Settings.save({ [slider.key]: control.value.toFixed(slider.decimals) })
    }
    Slider {
        id: control
        implicitWidth: 220
        from: slider.from
        to: slider.to
        stepSize: slider.stepSize
        value: slider.saved
        onMoved: settle.restart()
    }
    Label {
        Layout.preferredWidth: 80
        text: control.value.toFixed(slider.decimals) + (slider.unit !== "" ? " " + slider.unit : "")
    }
}
