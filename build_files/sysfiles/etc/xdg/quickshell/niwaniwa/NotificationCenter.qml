// The list under the bell on the bar: every kept notification, newest
// first, with "[ Clear ]" and the do not disturb switch above them.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "tui"

ColumnLayout {
    id: center

    // Set by the popup on everything it holds; nothing changes here.
    property bool compact: true

    spacing: 10

    RowLayout {
        Layout.fillWidth: true
        Layout.margins: 14
        Layout.bottomMargin: 0

        Label {
            Layout.fillWidth: true
            text: "Notifications"
            color: Theme.accent
            font.pixelSize: Theme.fontSizeTitle
            font.bold: true
        }
        Button {
            text: "Clear"
            enabled: Notifications.list.length > 0
            onClicked: Notifications.clearAll()
        }
    }

    Switch {
        Layout.leftMargin: 14
        text: "Do not disturb"
        checked: Notifications.doNotDisturb
        onToggled: Notifications.setDoNotDisturb(checked)
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.leftMargin: 14
        Layout.rightMargin: 14
        implicitHeight: 1
        color: Theme.line
    }

    Label {
        Layout.leftMargin: 14
        visible: Notifications.list.length === 0
        text: "Nothing new."
        color: Theme.muted
    }

    ListView {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.leftMargin: 14
        Layout.rightMargin: 14
        Layout.bottomMargin: 14
        clip: true
        spacing: 8
        model: Notifications.list
        ScrollBar.vertical: ScrollBar {}

        delegate: NotificationCard {
            required property var modelData
            width: ListView.view.width
            notification: modelData
            onFinished: modelData.dismiss()
        }
    }
}
