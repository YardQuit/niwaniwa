// An entry in a list: its text, reversed (the accent behind it) and bold
// when chosen, on a faint ground while hovered.

import QtQuick
import QtQuick.Controls.Basic as B
import ".."

B.ItemDelegate {
    id: control

    padding: 6
    horizontalPadding: 10
    font.bold: control.highlighted

    contentItem: Text {
        text: control.text
        textFormat: Text.PlainText
        font: control.font
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
        color: control.highlighted ? Theme.background : control.enabled ? Theme.foreground : Theme.muted
    }

    background: Rectangle {
        implicitHeight: 28
        color: control.highlighted ? Theme.accent
            : control.hovered || control.visualFocus ? Theme.surface
            : "transparent"
    }
}
