// One setting in a group: its name and an optional description (smaller and
// muted) on the left, the control that changes it on the right. The control
// goes inside as the child.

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

    Layout.fillWidth: true
    implicitHeight: Math.max(44, row.implicitHeight + 14)

    RowLayout {
        id: row
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 16; rightMargin: 16 }
        spacing: 16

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
            implicitWidth: childrenRect.width
            implicitHeight: childrenRect.height
        }
    }
}
