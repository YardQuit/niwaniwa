// The top bar, in the manner of a terminal's status line: by default the
// workspaces and the active workspace's layout on the left, the window title
// in the middle, and applets, tray, network, Bluetooth, volume, battery,
// clock and the power menu on the right. Which items show, where and in what order is set in
// Settings (see BarLayout.qml).
//
// Readings are a short muted name and a value, "vol 45%"; the focused
// workspace is reversed, and the time is bold and a little larger.

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Hyprland
import Quickshell.Networking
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

    // Plain text: window titles and network names come from outside.
    component Label: Text {
        textFormat: Text.PlainText
        color: Theme.foreground
        font.family: Theme.font
        font.pixelSize: Theme.fontSize
        verticalAlignment: Text.AlignVCenter
    }

    // A reading: a short name in the muted colour, then its value. The Row
    // sits inside an item so that a reading can hold a MouseArea filling it.
    component Reading: Item {
        id: reading
        property string name
        property string value
        property color valueColor: Theme.foreground
        property bool strong: false

        implicitWidth: pair.implicitWidth
        implicitHeight: pair.implicitHeight

        Row {
            id: pair
            spacing: 6

            Label {
                text: reading.name
                color: Theme.muted
            }
            Label {
                text: reading.value
                color: reading.valueColor
                font.bold: reading.strong
            }
        }
    }

    // One side's items, in the order BarLayout gives. An inline component
    // cannot see this file's ids, so the window and the parts come in.
    component Side: RowLayout {
        id: row
        required property string side
        required property var window
        required property var parts

        spacing: 16

        Repeater {
            model: BarLayout.shown(row.side).split(",").filter(id => id !== "")

            Loader {
                id: slot
                required property string modelData
                readonly property bool applet: modelData.startsWith("applet:")

                // An applet is given its two properties as it is created,
                // once the window is known.
                function loadApplet() {
                    const folder = BarLayout.appletFolder(modelData);
                    if (folder !== "")
                        setSource(folder + "/BarWidget.qml", { theme: Theme, barWindow: row.window });
                }

                Layout.alignment: Qt.AlignVCenter
                // A part with nothing to show (no battery, no Bluetooth
                // adapter) says so with "present".
                visible: status === Loader.Ready && (item.present ?? true)
                sourceComponent: applet ? null : row.parts?.[modelData] ?? null

                Component.onCompleted: if (applet) Qt.callLater(loadApplet)
                onStatusChanged: if (status === Loader.Error) console.warn("Bar applet not loaded: " + modelData)
            }
        }
    }

    readonly property var parts: ({
        workspaces: workspaces,
        layout: layout,
        title: title,
        tray: tray,
        network: network,
        bluetooth: bluetooth,
        volume: volume,
        battery: battery,
        clock: clock,
        power: power,
    })

    // Hyprland reports a workspace's layout only in its IPC data, so refresh
    // that whenever something may have changed it.
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "workspace" || event.name === "focusedmon" || event.name === "configreloaded")
                Hyprland.refreshWorkspaces();
        }
    }

    PwObjectTracker { objects: [Pipewire.defaultAudioSink] }

    Side {
        side: "left"
        window: bar
        parts: bar.parts
        anchors { left: parent.left; verticalCenter: parent.verticalCenter; leftMargin: 6 }
    }
    Side {
        side: "center"
        window: bar
        parts: bar.parts
        anchors.centerIn: parent
    }
    Side {
        side: "right"
        window: bar
        parts: bar.parts
        anchors { right: parent.right; verticalCenter: parent.verticalCenter; rightMargin: 10 }
    }

    // This screen's workspaces by number, the focused one reversed and an
    // urgent one in the urgent colour.
    Component {
        id: workspaces

        Row {
            Repeater {
                model: Hyprland.workspaces

                Rectangle {
                    id: workspace
                    required property HyprlandWorkspace modelData

                    visible: modelData.id > 0 && modelData.monitor === bar.monitor
                    implicitWidth: number.implicitWidth + 14
                    implicitHeight: Theme.barHeight - 8
                    color: modelData.focused ? Theme.accent : "transparent"

                    Label {
                        id: number
                        anchors.centerIn: parent
                        text: workspace.modelData.id
                        font.bold: workspace.modelData.focused || workspace.modelData.urgent
                        color: workspace.modelData.focused ? Theme.background
                            : workspace.modelData.urgent ? Theme.urgent
                            : Theme.foreground
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: workspace.modelData.activate()
                    }
                }
            }
        }
    }

    // The active workspace's layout; a click switches it.
    Component {
        id: layout

        Label {
            readonly property string tiled: bar.monitor?.activeWorkspace?.lastIpcObject?.tiledLayout ?? "dwindle"
            text: tiled === "scrolling" ? "scrolling" : "tiling"
            color: Theme.muted

            MouseArea {
                anchors.fill: parent
                onClicked: Quickshell.execDetached(["niwaniwa-workspace-layout"])
            }
        }
    }

    Component {
        id: title

        Label {
            width: Math.min(implicitWidth, bar.width / 3)
            elide: Text.ElideRight
            text: Hyprland.activeToplevel?.title ?? ""
        }
    }

    Component {
        id: tray

        Row {
            spacing: 8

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
                                trayIcon.modelData.display(bar, trayIcon.mapToItem(null, 0, 0).x, bar.height);
                            else
                                trayIcon.modelData.activate();
                        }
                    }
                }
            }
        }
    }

    // The connected network: the Wi-Fi network's name, "wired", or
    // "offline". A click opens the Network panel of Settings.
    Component {
        id: network

        Reading {
            readonly property var devices: Networking.devices.values.filter(d => d.connected)
            readonly property var wifi: devices.find(d => d.type === DeviceType.Wifi)
            readonly property var wifiNetwork: wifi ? wifi.networks.values.find(n => n.connected) : undefined
            name: "net"
            value: wifiNetwork ? wifiNetwork.name
                : devices.some(d => d.type === DeviceType.Wired) ? "wired"
                : "offline"
            valueColor: devices.length > 0 ? Theme.foreground : Theme.muted

            MouseArea {
                anchors.fill: parent
                onClicked: Quickshell.execDetached(["niwaniwa-control-center", "network"])
            }
        }
    }

    // The number of devices connected, "on", or "off". A click opens the
    // Bluetooth panel of Settings.
    Component {
        id: bluetooth

        Reading {
            readonly property var adapter: Bluetooth.defaultAdapter
            readonly property int connected: adapter ? adapter.devices.values.filter(d => d.connected).length : 0
            readonly property bool present: adapter !== null
            name: "bt"
            value: !adapter?.enabled ? "off" : connected > 0 ? String(connected) : "on"
            valueColor: connected > 0 ? Theme.foreground : Theme.muted

            MouseArea {
                anchors.fill: parent
                onClicked: Quickshell.execDetached(["niwaniwa-control-center", "bluetooth"])
            }
        }
    }

    // A click opens the mixer; the wheel changes the volume.
    Component {
        id: volume

        Reading {
            readonly property var audio: Pipewire.defaultAudioSink?.audio
            readonly property bool present: audio !== undefined && audio !== null
            name: "vol"
            value: audio ? (audio.muted ? "muted" : Math.round(audio.volume * 100) + "%") : ""
            valueColor: audio?.muted ? Theme.muted : Theme.foreground

            MouseArea {
                anchors.fill: parent
                onClicked: Quickshell.execDetached(["pavucontrol"])
                onWheel: wheel => Quickshell.execDetached(["wpctl", "set-volume", "-l", "1", "@DEFAULT_AUDIO_SINK@",
                                                            wheel.angleDelta.y > 0 ? "5%+" : "5%-"])
            }
        }
    }

    // "bat" on battery, "ac" plugged in; low on battery shows in the urgent
    // colour.
    Component {
        id: battery

        Reading {
            readonly property var device: UPower.displayDevice
            readonly property bool present: device !== null && device.isPresent && device.isLaptopBattery
            readonly property bool low: UPower.onBattery && device !== null && device.percentage < 0.15
            name: UPower.onBattery ? "bat" : "ac"
            value: device ? Math.round(device.percentage * 100) + "%" : ""
            valueColor: low ? Theme.urgent : Theme.foreground
            strong: low
        }
    }

    // The date muted, the time bold and a little larger.
    Component {
        id: clock

        Row {
            spacing: 8

            SystemClock { id: time; precision: SystemClock.Minutes }

            Label {
                anchors.baseline: hours.baseline
                text: Qt.formatDateTime(time.date, "ddd d MMM")
                color: Theme.muted
            }
            Label {
                id: hours
                text: Qt.formatDateTime(time.date, "HH:mm")
                font.bold: true
                font.pixelSize: Theme.fontSizeHeading
            }
        }
    }

    // "⏻", opening a menu to log out, suspend or shut down. Suspending locks
    // the screen first (hypridle's before_sleep_cmd).
    Component {
        id: power

        Label {
            id: button
            text: "⏻"
            font.pixelSize: Theme.fontSizeHeading
            color: menu.visible || area.containsMouse ? Theme.accent : Theme.muted

            MouseArea {
                id: area
                anchors.fill: parent
                hoverEnabled: true
                onClicked: menu.visible = !menu.visible
            }

            PopupWindow {
                id: menu
                anchor.item: button
                anchor.rect.y: button.height + 6
                anchor.edges: Edges.Bottom | Edges.Right
                anchor.gravity: Edges.Bottom | Edges.Left
                implicitWidth: entries.implicitWidth + 2
                implicitHeight: entries.implicitHeight + 2
                color: "transparent"

                HyprlandFocusGrab {
                    active: menu.visible
                    windows: [menu]
                    onCleared: menu.visible = false
                }

                Rectangle {
                    anchors.fill: parent
                    color: Theme.background
                    border.width: 1
                    border.color: Theme.accent

                    Column {
                        id: entries
                        x: 1
                        y: 1

                        Repeater {
                            model: [
                                { label: "log out", command: ["hyprctl", "dispatch", "hl.dsp.exit()"] },
                                { label: "suspend", command: ["systemctl", "suspend"] },
                                { label: "shut down", command: ["systemctl", "poweroff"] },
                            ]

                            Rectangle {
                                id: entry
                                required property var modelData
                                width: 150
                                height: Theme.barHeight
                                color: entryArea.containsMouse ? Theme.accent : "transparent"

                                Label {
                                    anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                                    text: entry.modelData.label
                                    font.bold: entryArea.containsMouse
                                    color: entryArea.containsMouse ? Theme.background : Theme.foreground
                                }

                                MouseArea {
                                    id: entryArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onClicked: {
                                        menu.visible = false;
                                        Quickshell.execDetached(entry.modelData.command);
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
