// The screensaver: every screen in the theme's background with the time,
// bold and large, and the date muted under it, moving to a new place each
// half minute so that nothing stays lit in one spot.
//
// niwaniwa-idle starts and stops it through hypridle, after the
// screensaver_* idle time, with "qs -c niwaniwa ipc call screensaver start"
// and "... stop"; hypridle stops it at the first key or movement, and locks
// the screen then when Settings > Power asks for the password there.

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

Scope {
    id: root

    property bool active: false

    IpcHandler {
        target: "screensaver"

        function start(): void {
            root.active = true;
        }
        function stop(): void {
            root.active = false;
        }
    }

    Variants {
        model: root.active ? Quickshell.screens : []

        PanelWindow {
            id: window
            required property ShellScreen modelData

            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "niwaniwa-screensaver"
            // Keys go here, not to the windows underneath.
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            color: Theme.background

            SystemClock {
                id: clock
                precision: SystemClock.Minutes
            }

            Column {
                id: face
                spacing: 6

                function move() {
                    x = Math.random() * Math.max(0, window.width - width);
                    y = Math.random() * Math.max(0, window.height - height);
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatTime(clock.date, "HH:mm")
                    color: Theme.foreground
                    font { family: Theme.font; pixelSize: 96; bold: true }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatDate(clock.date, "dddd d MMMM")
                    color: Theme.muted
                    font { family: Theme.font; pixelSize: Theme.fontSizeHeading }
                }

                Behavior on x { NumberAnimation { duration: 2000; easing.type: Easing.InOutQuad } }
                Behavior on y { NumberAnimation { duration: 2000; easing.type: Easing.InOutQuad } }
            }

            Timer {
                interval: 30000
                running: true
                repeat: true
                triggeredOnStart: true
                onTriggered: face.move()
            }

            // A click ends it too, should hypridle not have noticed.
            MouseArea {
                anchors.fill: parent
                onClicked: root.active = false
            }
        }
    }
}
