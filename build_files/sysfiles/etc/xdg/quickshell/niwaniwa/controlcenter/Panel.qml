// A settings panel: its title in bold over a rule, then its groups,
// scrolling when they do not fit. The groups (Group.qml) go inside as
// children. Compact, it fills a narrow popup under the top bar
// (BarPanelButton.qml) with small margins.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "../tui"
import ".."

ScrollView {
    id: panel

    property string title
    property bool compact: false
    default property alias content: column.data

    contentWidth: availableWidth
    clip: true

    ScrollBar.vertical: ScrollBar {
        parent: panel
        x: panel.mirrored ? 0 : panel.width - width
        y: panel.topPadding
        height: panel.availableHeight
        active: panel.ScrollBar.horizontal.active
    }

    ColumnLayout {
        id: column
        width: panel.compact ? panel.availableWidth - 28 : Math.min(panel.availableWidth - 64, 720)
        x: panel.compact ? 14 : Math.max(32, (panel.availableWidth - width) / 2)
        spacing: panel.compact ? 16 : 22

        ColumnLayout {
            Layout.topMargin: panel.compact ? 12 : 24
            Layout.fillWidth: true
            spacing: 6

            Label {
                text: panel.title
                color: Theme.accent
                font.pixelSize: Theme.fontSizeTitle
                font.bold: true
            }
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 1
                color: Theme.line
            }
        }

        // Children of the panel are placed here, after the title.
    }
}
