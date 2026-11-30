// A button drawn as its text in square brackets, "[ Apply ]": in the accent
// colour while hovered or focused, reversed while pressed or checked, and
// bold when highlighted (the button a dialog suggests).
//
// The controls in this folder take the place of QtQuick.Controls.Basic's
// when "tui" is imported after it, so a file keeps writing Button, Switch
// and so on.

import QtQuick
import QtQuick.Controls.Basic as B
import ".."

B.Button {
    id: control

    readonly property bool reversed: control.down || control.checked

    padding: 4
    horizontalPadding: 2
    font.bold: control.highlighted

    contentItem: Text {
        text: "[ " + control.text + " ]"
        font: control.font
        elide: Text.ElideRight
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        color: !control.enabled ? Theme.muted
            : control.reversed ? Theme.background
            : control.hovered || control.visualFocus || control.highlighted ? Theme.accent
            : Theme.foreground
    }

    background: Rectangle {
        implicitHeight: 28
        color: control.reversed ? Theme.accent : "transparent"
    }
}
