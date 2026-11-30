// A check box drawn as "[x]" or "[ ]" before its text; "[-]" when partly checked.

import QtQuick
import QtQuick.Controls.Basic as B
import ".."

B.CheckBox {
    id: control

    spacing: 8
    padding: 4

    indicator: Indicator {
        button: control
        on: control.checkState === Qt.PartiallyChecked ? "[-]" : "[x]"
        off: "[ ]"
        active: control.checkState !== Qt.Unchecked
    }
    contentItem: CheckLabel {
        button: control
    }
}
