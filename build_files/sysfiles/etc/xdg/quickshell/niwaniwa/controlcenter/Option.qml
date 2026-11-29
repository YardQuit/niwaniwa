// One setting in a group: a label and an optional description on the left,
// the control that changes it on the right. The control goes inside as the
// child.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import ".."

Item {
    id: option

    property string label
    property string description
    default property alias control: slot.data

    Layout.fillWidth: true
    implicitHeight: Math.max(52, row.implicitHeight + 20)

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
                elide: Text.ElideRight
            }
            Label {
                Layout.fillWidth: true
                visible: option.description !== ""
                text: option.description
                textFormat: Text.PlainText
                color: Theme.muted
                font.pixelSize: Theme.fontSize - 1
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
