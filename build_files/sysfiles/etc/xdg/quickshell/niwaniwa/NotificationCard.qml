// One notification in a thin frame (red for an urgent one): the sending
// application small and muted, the summary bold, the body, and its actions
// as "[ Action ]". A click on it runs its default action, if it has one;
// "x" dismisses it.

import QtQuick
import Quickshell.Services.Notifications

Rectangle {
    id: card

    required property var notification
    // Emitted when the card is done with: its action ran or it was closed.
    signal finished

    readonly property bool urgent: notification.urgency === NotificationUrgency.Critical
    readonly property var actions: Array.from(notification.actions ?? [])
    readonly property var defaultAction: actions.find(a => a.identifier === "default")

    implicitWidth: 380
    implicitHeight: content.implicitHeight + 20
    color: Theme.background
    border.width: 1
    border.color: urgent ? Theme.urgent : Theme.line

    component Line: Text {
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        elide: Text.ElideRight
        color: Theme.foreground
        font.family: Theme.font
        font.pixelSize: Theme.fontSize
    }

    MouseArea {
        anchors.fill: parent
        onClicked: {
            if (card.defaultAction)
                card.defaultAction.invoke();
            card.finished();
        }
    }

    Column {
        id: content
        x: 12
        y: 10
        width: parent.width - 24
        spacing: 4

        Line {
            width: parent.width - 20
            text: card.notification.appName || "notification"
            color: card.urgent ? Theme.urgent : Theme.muted
            font.pixelSize: Theme.fontSizeSmall
            maximumLineCount: 1
        }
        Line {
            text: card.notification.summary
            font.bold: true
            maximumLineCount: 2
        }
        Line {
            visible: text !== ""
            text: card.notification.body
            maximumLineCount: 5
        }
        Flow {
            width: parent.width
            spacing: 10
            visible: buttons.count > 0

            Repeater {
                id: buttons
                model: card.actions.filter(a => a.identifier !== "default")

                Text {
                    required property var modelData
                    text: "[ " + modelData.text + " ]"
                    color: actionArea.containsMouse ? Theme.accent : Theme.foreground
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize

                    MouseArea {
                        id: actionArea
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: {
                            parent.modelData.invoke();
                            card.finished();
                        }
                    }
                }
            }
        }
    }

    Text {
        anchors { top: parent.top; right: parent.right; topMargin: 6; rightMargin: 10 }
        text: "x"
        color: closeArea.containsMouse ? Theme.accent : Theme.muted
        font.family: Theme.font
        font.pixelSize: Theme.fontSize
        font.bold: closeArea.containsMouse

        MouseArea {
            id: closeArea
            anchors.fill: parent
            anchors.margins: -6
            hoverEnabled: true
            onClicked: {
                card.notification.dismiss();
                card.finished();
            }
        }
    }
}
