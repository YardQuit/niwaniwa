// A drop-down for a setting that takes one of a few values, saved as soon as
// one is chosen. A saved value not among the choices shows the default's
// entry, or the first.

import QtQuick
import QtQuick.Controls.Basic
import "../tui"
import ".."

ComboBox {
    id: choice

    // The setting; its choices as { value, label } in the order shown; the
    // value while the setting is unset.
    required property string key
    required property var choices
    property string defaultValue: ""

    implicitWidth: 260
    model: choices.map(c => c.label)
    currentIndex: {
        const values = choices.map(c => String(c.value));
        const i = values.indexOf(Settings.values[key] ?? defaultValue);
        return i >= 0 ? i : Math.max(0, values.indexOf(defaultValue));
    }
    onActivated: i => Settings.save({ [key]: choices[i].value })
}
