// A switch drawn as "[on ]" or "[off]" before its text.

import QtQuick
import QtQuick.Controls.Basic as B
import ".."

B.Switch {
    id: control

    spacing: 8
    padding: 4

    indicator: Indicator {
        button: control
        on: "[on ]"
        off: "[off]"
    }
    contentItem: CheckLabel {
        button: control
    }
}
