// The top bar: workspaces and the active workspace's layout on the left, the
// window title in the middle, and installed applets, tray, volume, battery
// and clock on the right.

import QtCore
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import Quickshell.Services.UPower
import Quickshell.Widgets

PanelWindow {
    id: bar

    anchors { top: true; left: true; right: true }
    implicitHeight: Theme.barHeight
    color: Theme.background

    readonly property HyprlandMonitor monitor: Hyprland.monitorFor(screen)

    component Label: Text {
        color: Theme.foreground
        font.family: Theme.font
        font.pixelSize: Theme.fontSize
        verticalAlignment: Text.AlignVCenter
    }

    // Hyprland reports a workspace's layout only in its IPC data, so refresh
    // that whenever something may have changed it.
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "workspace" || event.name === "focusedmon" || event.name === "configreloaded")
                Hyprland.refreshWorkspaces();
        }
    }

    RowLayout {
        anchors { left: parent.left; verticalCenter: parent.verticalCenter; leftMargin: 8 }
        spacing: 4

        Repeater {
            model: Hyprland.workspaces

            Rectangle {
                id: workspace
                required property HyprlandWorkspace modelData

                visible: modelData.id > 0 && modelData.monitor === bar.monitor
                implicitWidth: 24
                implicitHeight: 20
                radius: 4
                color: modelData.focused ? Theme.accent : (modelData.urgent ? Theme.urgent : Theme.surface)

                Label {
                    anchors.centerIn: parent
                    text: workspace.modelData.id
                    color: workspace.modelData.focused ? Theme.background : Theme.foreground
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: workspace.modelData.activate()
                }
            }
        }

        Label {
            Layout.leftMargin: 8
            readonly property string layout: bar.monitor?.activeWorkspace?.lastIpcObject?.tiledLayout ?? "dwindle"
            text: layout === "scrolling" ? "Scrolling" : "Tiling"
            color: Theme.muted

            MouseArea {
                anchors.fill: parent
                onClicked: Quickshell.execDetached(["niwaniwa-workspace-layout"])
            }
        }
    }

    Label {
        anchors.centerIn: parent
        width: Math.min(implicitWidth, bar.width / 3)
        elide: Text.ElideRight
        text: Hyprland.activeToplevel?.title ?? ""
    }

    RowLayout {
        anchors { right: parent.right; verticalCenter: parent.verticalCenter; rightMargin: 10 }
        spacing: 14

        // Applets installed by packages, then any in the account's own data
        // folder (for an applet being developed); see BarApplets.qml.
        BarApplets {
            folder: "file:///usr/share/quickshell/bar-applets"
            barWindow: bar
        }
        BarApplets {
            folder: StandardPaths.writableLocation(StandardPaths.GenericDataLocation) + "/quickshell/bar-applets"
            barWindow: bar
        }

        Repeater {
            model: SystemTray.items

            IconImage {
                id: trayIcon
                required property SystemTrayItem modelData

                implicitSize: 16
                source: modelData.icon

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: mouse => {
                        if (mouse.button === Qt.RightButton && trayIcon.modelData.hasMenu)
                            trayIcon.modelData.display(bar, trayIcon.x, bar.height);
                        else
                            trayIcon.modelData.activate();
                    }
                }
            }
        }

        PwObjectTracker { objects: [Pipewire.defaultAudioSink] }

        Label {
            readonly property var audio: Pipewire.defaultAudioSink?.audio
            visible: audio !== undefined && audio !== null
            text: audio ? (audio.muted ? "Muted" : "Vol " + Math.round(audio.volume * 100) + "%") : ""

            MouseArea {
                anchors.fill: parent
                onClicked: Quickshell.execDetached(["pavucontrol-qt"])
                onWheel: wheel => Quickshell.execDetached(["wpctl", "set-volume", "-l", "1", "@DEFAULT_AUDIO_SINK@",
                                                            wheel.angleDelta.y > 0 ? "5%+" : "5%-"])
            }
        }

        Label {
            readonly property var battery: UPower.displayDevice
            visible: battery !== null && battery.isPresent && battery.isLaptopBattery
            text: battery ? (UPower.onBattery ? "Bat " : "AC ") + Math.round(battery.percentage * 100) + "%" : ""
        }

        Label {
            SystemClock { id: clock; precision: SystemClock.Minutes }
            text: Qt.formatDateTime(clock.date, "ddd d MMM  HH:mm")
        }
    }
}
