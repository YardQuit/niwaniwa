// A titled box of settings within a panel. Its rows (Option.qml) go inside as
// children, separated by thin lines.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import ".."

ColumnLayout {
    id: group

    property string title
    property string description
    default property alias rows: box.data

    Layout.fillWidth: true
    spacing: 6

    Label {
        visible: group.title !== ""
        text: group.title
        textFormat: Text.PlainText
        font.bold: true
    }

    Label {
        Layout.fillWidth: true
        visible: group.description !== ""
        text: group.description
        color: Theme.muted
        wrapMode: Text.Wrap
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: box.implicitHeight
        radius: 10
        color: Theme.surface

        ColumnLayout {
            id: box
            width: parent.width
            spacing: 0
        }
    }
}
