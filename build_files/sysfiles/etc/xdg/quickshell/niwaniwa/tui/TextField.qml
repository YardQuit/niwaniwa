// A text field in a thin frame, in the accent colour while it has the focus,
// with a block cursor.

import QtQuick
import QtQuick.Controls.Basic as B
import ".."

B.TextField {
    id: control

    padding: 4
    leftPadding: 8
    rightPadding: 8
    color: control.enabled ? Theme.foreground : Theme.muted
    placeholderTextColor: Theme.muted
    selectionColor: Theme.accent
    selectedTextColor: Theme.background
    verticalAlignment: TextInput.AlignVCenter

    TextMetrics {
        id: cell
        font: control.font
        text: "M"
    }

    // TextInput shows and hides the cursor to make it blink.
    cursorDelegate: Rectangle {
        width: cell.advanceWidth
        color: Theme.accent
        opacity: 0.6
    }

    background: Rectangle {
        implicitWidth: 200
        implicitHeight: 28
        color: "transparent"
        border.width: 1
        border.color: control.activeFocus ? Theme.accent : control.hovered ? Theme.muted : Theme.line
    }
}
