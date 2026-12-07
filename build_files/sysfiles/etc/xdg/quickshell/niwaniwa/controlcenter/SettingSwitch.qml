// A switch for a true/false setting, saved as soon as it is flipped.

import QtQuick
import QtQuick.Controls.Basic
import "../tui"
import ".."

Switch {
    // The setting, and its value while the setting is unset.
    required property string key
    property bool defaultValue: false

    checked: (Settings.values[key] ?? String(defaultValue)) === "true"
    onToggled: Settings.save({ [key]: checked })
}
