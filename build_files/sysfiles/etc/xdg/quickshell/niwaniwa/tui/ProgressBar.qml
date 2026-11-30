// A progress bar drawn as a row of blocks filled to its value, "██████░░░░";
// while indeterminate, a short run of blocks moves along the row.

import QtQuick
import QtQuick.Controls.Basic as B
import ".."

B.ProgressBar {
    id: control

    contentItem: BlockBar {
        id: blocks
        implicitHeight: 20
        position: control.indeterminate ? 0 : control.visualPosition
        font: control.font

        Text {
            id: runner
            visible: control.indeterminate
            text: "███"
            font: control.font
            color: Theme.accent
            anchors.verticalCenter: parent.verticalCenter

            NumberAnimation on x {
                running: control.indeterminate && control.visible
                from: 0
                to: Math.max(0, blocks.width - runner.width)
                duration: 1200
                loops: Animation.Infinite
            }
        }
    }

    background: Item {
        implicitWidth: 200
        implicitHeight: 20
    }
}
