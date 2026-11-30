// A row of block characters filled to a fraction, "██████░░░░", the width it
// is given: the track of the sliders and progress bars.

import QtQuick
import ".."

Item {
    id: bar

    // How full, from 0 to 1, and the colour of the filled part.
    property real position: 0
    property color fill: Theme.accent
    property font font

    readonly property int cells: Math.max(1, Math.floor(width / cell.advanceWidth))
    readonly property int filled: Math.round(Math.max(0, Math.min(1, position)) * cells)

    implicitWidth: 200
    implicitHeight: cell.height

    TextMetrics {
        id: cell
        font: bar.font
        text: "█"
    }

    Row {
        anchors.verticalCenter: parent.verticalCenter

        Text {
            text: "█".repeat(bar.filled)
            font: bar.font
            color: bar.fill
        }
        Text {
            text: "░".repeat(bar.cells - bar.filled)
            font: bar.font
            color: Theme.line
        }
    }
}
