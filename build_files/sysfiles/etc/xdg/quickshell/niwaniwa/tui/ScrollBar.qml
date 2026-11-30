// A scroll bar as a thin square block, shown while scrolling or hovered.

import QtQuick
import QtQuick.Controls.Basic as B
import ".."

B.ScrollBar {
    id: control

    padding: 2

    contentItem: Rectangle {
        implicitWidth: control.interactive ? 6 : 2
        implicitHeight: control.interactive ? 6 : 2
        color: control.pressed ? Theme.accent : Theme.muted
        opacity: control.policy === B.ScrollBar.AlwaysOn || (control.active && control.size < 1.0) ? 1 : 0

        Behavior on opacity {
            NumberAnimation { duration: 150 }
        }
    }
}
