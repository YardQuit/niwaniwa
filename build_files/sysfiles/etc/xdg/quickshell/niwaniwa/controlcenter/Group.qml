// A box of settings within a panel: a thin frame with the group's title set
// into its top line, "┌─ Title ───┐", and the description, if any, at the
// top inside. Its rows (Option.qml) go inside as children.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "../tui"
import ".."

Item {
    id: group

    property string title
    property string description
    default property alias rows: box.data

    readonly property real titleHeight: heading.visible ? heading.implicitHeight : 0

    Layout.fillWidth: true
    implicitHeight: titleHeight / 2 + frame.implicitHeight

    Rectangle {
        id: frame
        y: group.titleHeight / 2
        width: parent.width
        implicitHeight: inside.implicitHeight + group.titleHeight / 2 + 8
        color: "transparent"
        border.width: 1
        border.color: Theme.line

        ColumnLayout {
            id: inside
            y: group.titleHeight / 2 + 4
            width: parent.width
            spacing: 0

            Label {
                Layout.fillWidth: true
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                Layout.topMargin: 6
                Layout.bottomMargin: 2
                visible: group.description !== ""
                text: group.description
                color: Theme.muted
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.Wrap
            }

            ColumnLayout {
                id: box
                Layout.fillWidth: true
                spacing: 0
            }
        }
    }

    // The title covers the frame's line with the window's background.
    Label {
        id: heading
        x: 12
        visible: group.title !== ""
        leftPadding: 6
        rightPadding: 6
        text: group.title
        textFormat: Text.PlainText
        font.pixelSize: Theme.fontSizeHeading
        font.bold: true
        background: Rectangle { color: Theme.background }
    }
}
