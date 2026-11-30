// New notifications popping up in the top right corner of the focused
// screen, under the bar, newest on top. Each goes after its own time (the
// sender's, or Notifications.defaultSeconds); an urgent one stays until it
// is clicked or closed. They stay in the list under the bell.

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

PanelWindow {
    id: window

    screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
    visible: Notifications.toasts.length > 0
    anchors { top: true; right: true }
    margins { top: 8; right: 8 }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "niwaniwa-notifications"
    implicitWidth: 380
    implicitHeight: Math.max(1, stack.implicitHeight)
    color: "transparent"

    Column {
        id: stack
        width: parent.width
        spacing: 8

        Repeater {
            model: Notifications.toasts

            NotificationCard {
                id: toast
                required property var modelData
                notification: modelData
                width: stack.width
                onFinished: Notifications.hideToast(modelData)

                Timer {
                    running: !toast.urgent
                    interval: (toast.modelData.expireTimeout > 0 ? toast.modelData.expireTimeout
                        : Notifications.defaultSeconds) * 1000
                    onTriggered: Notifications.hideToast(toast.modelData)
                }
            }
        }
    }
}
