// One setting in a group: its name and an optional description (smaller and
// muted) on the left, the control that changes it on the right. The control
// goes inside as the child. When the two do not fit side by side, as in a
// narrow window or a popup under the bar, the control goes under the name.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "../tui"
import ".."

Item {
    id: option

    property string label
    property string description
    default property alias control: slot.data

    // The room the name needs beside the control: about 24 characters.
    readonly property real nameRoom: cell.advanceWidth * 24
    readonly property bool stacked: width - 48 - slot.implicitWidth < nameRoom

    Layout.fillWidth: true
    implicitHeight: Math.max(44, grid.implicitHeight + 14)

    TextMetrics {
        id: cell
        font.family: Theme.font
        font.pixelSize: Theme.fontSize
        text: "M"
    }

    GridLayout {
        id: grid
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 16; rightMargin: 16 }
        columns: option.stacked ? 1 : 2
        columnSpacing: 16
        rowSpacing: 8

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            Label {
                Layout.fillWidth: true
                text: option.label
                // Names of networks and devices come from outside.
                textFormat: Text.PlainText
                // Two lines at most, for a narrow popup under the bar.
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }
            Label {
                Layout.fillWidth: true
                visible: option.description !== ""
                text: option.description
                textFormat: Text.PlainText
                color: Theme.muted
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.Wrap
            }
        }

        Item {
            id: slot
            // Under the name it keeps to the right, as beside it.
            Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
            implicitWidth: childrenRect.width
            implicitHeight: childrenRect.height
        }
    }
}
