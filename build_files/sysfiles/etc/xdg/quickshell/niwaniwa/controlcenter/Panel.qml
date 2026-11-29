// A settings panel: a title, then its groups, scrolling when they do not fit.
// The groups (Group.qml) go inside as children.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import ".."

ScrollView {
    id: panel

    property string title
    default property alias content: column.data

    contentWidth: availableWidth
    clip: true

    ColumnLayout {
        id: column
        width: Math.min(panel.availableWidth - 64, 720)
        x: Math.max(32, (panel.availableWidth - width) / 2)
        spacing: 18

        Label {
            Layout.topMargin: 28
            text: panel.title
            font.pixelSize: Theme.fontSize + 10
            font.bold: true
        }

        // Children of the panel are placed here, after the title.
    }
}
