// A horizontal slider drawn as a row of blocks filled to its value,
// "██████░░░░"; it is dragged or clicked anywhere along the row.

import QtQuick
import QtQuick.Controls.Basic as B
import ".."

B.Slider {
    id: control

    padding: 2

    background: BlockBar {
        x: control.leftPadding
        y: control.topPadding + (control.availableHeight - height) / 2
        width: control.availableWidth
        position: control.visualPosition
        font: control.font
        fill: !control.enabled ? Theme.muted
            : control.pressed || control.hovered || control.visualFocus ? Theme.accent
            : Theme.foreground
    }

    // The row itself is the handle; this only marks the value's place.
    handle: Item {
        x: control.leftPadding + control.visualPosition * control.availableWidth
        y: control.topPadding
        implicitWidth: 1
        implicitHeight: 1
    }
}
