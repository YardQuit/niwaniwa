// The top bar, in the manner of a terminal's status line: by default the
// workspaces and the active workspace's layout on the left, the window title
// in the middle, and applets, tray, network, Bluetooth, volume, battery,
// clock, notifications and the power menu on the right. Which items show, where and in
// what order is set in Settings (see BarLayout.qml).
//
// Network, Bluetooth, volume and battery are icons, like Omarchy's, each
// opening its Settings panel under it. The focused workspace is reversed,
// and the time is bold and a little larger.
//
// Each item may have its own text size (Settings > Top bar): a part takes it
// as its "size" property, an applet as its theme's barFontSize. Icons are
// drawn a little larger than the text beside them.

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
import "controlcenter"

PanelWindow {
    id: bar

    anchors { top: true; left: true; right: true }
    implicitHeight: BarLayout.barHeight
    color: Theme.background

    readonly property HyprlandMonitor monitor: Hyprland.monitorFor(screen)

    // Plain text: window titles and network names come from outside.
    component Label: Text {
        // The text size in pixels.
        property int size: Theme.barFontSize

        textFormat: Text.PlainText
        color: Theme.foreground
        font.family: Theme.barFont
        font.pixelSize: size
        verticalAlignment: Text.AlignVCenter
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

                readonly property int size: BarLayout.size(modelData)
                readonly property BarItemTheme itemTheme: BarItemTheme { size: slot.size }

                // An applet is given its two properties as it is created,
                // once the window is known.
                function loadApplet() {
                    const folder = BarLayout.appletFolder(modelData);
                    if (folder !== "")
                        setSource(folder + "/BarWidget.qml", { theme: itemTheme, barWindow: row.window });
                }

                Layout.alignment: Qt.AlignVCenter
                // A part with nothing to show (no battery, no Bluetooth
                // adapter) says so with "present".
                visible: status === Loader.Ready && (item.present ?? true)
                sourceComponent: applet ? null : row.parts?.[modelData] ?? null

                Component.onCompleted: if (applet) Qt.callLater(loadApplet)
                onLoaded: if (!applet) item.size = Qt.binding(() => slot.size)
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
        notifications: notifications,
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
            id: workspaceRow
            property int size: Theme.barFontSize

            Repeater {
                model: Hyprland.workspaces

                Rectangle {
                    id: workspace
                    required property HyprlandWorkspace modelData

                    visible: modelData.id > 0 && modelData.monitor === bar.monitor
                    implicitWidth: number.implicitWidth + 14
                    implicitHeight: BarLayout.barHeight - 8
                    color: modelData.focused ? Theme.accent : "transparent"

                    Label {
                        id: number
                        anchors.centerIn: parent
                        text: workspace.modelData.id
                        size: workspaceRow.size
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
            id: trayRow
            property int size: Theme.barFontSize

            spacing: 8

            Repeater {
                model: SystemTray.items

                IconImage {
                    id: trayIcon
                    required property SystemTrayItem modelData

                    implicitSize: trayRow.size + 3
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

    // The connection as one icon, like Omarchy's: Wi-Fi by signal strength,
    // the wired plug, or Wi-Fi crossed out (muted) when offline. A click
    // opens the Network panel under it.
    Component {
        id: network

        BarPanelButton {
            readonly property var devices: Networking.devices.values.filter(d => d.connected)
            readonly property var wifi: devices.find(d => d.type === DeviceType.Wifi)
            readonly property var wifiNetwork: wifi ? wifi.networks.values.find(n => n.connected) : undefined
            readonly property int strength: Math.round((wifiNetwork?.signalStrength ?? 0) * 100)
            panel: "network"
            content: Component { NetworkPanel {} }
            barScreen: bar.screen
            text: devices.some(d => d.type === DeviceType.Wired) ? "\u{f0200}"
                : !wifiNetwork ? "\u{f092e}"
                : strength >= 60 ? "\u{f0928}"
                : strength >= 50 ? "\u{f0925}"
                : strength >= 40 ? "\u{f0922}"
                : strength >= 15 ? "\u{f091f}"
                : "\u{f092f}"
            tint: devices.length > 0 ? Theme.foreground : Theme.muted
        }
    }

    // Bluetooth as one icon: off (grey), on, or connected to a device. A
    // click opens the Bluetooth panel under it; the right button turns
    // Bluetooth on or off. Hidden without an adapter.
    Component {
        id: bluetooth

        BarPanelButton {
            readonly property var adapter: Bluetooth.defaultAdapter
            readonly property bool connected: adapter ? adapter.devices.values.some(d => d.connected) : false
            readonly property bool present: adapter !== null
            panel: "bluetooth"
            content: Component { BluetoothPanel {} }
            barScreen: bar.screen
            text: !adapter?.enabled ? "\u{f00b2}" : connected ? "\u{f00b1}" : "\u{f00af}"
            tint: adapter?.enabled ? Theme.foreground : Theme.muted
            onRightClicked: if (adapter) adapter.enabled = !adapter.enabled
        }
    }

    // The volume as one icon by its level (crossed out when muted). A click
    // opens the Sound panel under it, the right button mutes, the wheel
    // moves the volume 5 % a step.
    Component {
        id: volume

        BarPanelButton {
            readonly property var audio: Pipewire.defaultAudioSink?.audio
            readonly property bool present: audio !== undefined && audio !== null
            readonly property real level: audio?.volume ?? 0
            panel: "sound"
            content: Component { SoundPanel {} }
            barScreen: bar.screen
            text: !audio || audio.muted || level === 0 ? "\u{f0581}"
                : level < 0.34 ? "\u{f057f}"
                : level < 0.67 ? "\u{f0580}"
                : "\u{f057e}"
            tint: audio?.muted ? Theme.muted : Theme.foreground
            onRightClicked: if (audio) audio.muted = !audio.muted
            onScrolled: step => Quickshell.execDetached(["wpctl", "set-volume", "-l", "1", "@DEFAULT_AUDIO_SINK@",
                                                         step > 0 ? "5%+" : "5%-"])
        }
    }

    // The battery as one icon by its charge in tenths, with a bolt while
    // charging, on a laptop only; low on battery it shows in the urgent
    // colour. A click opens the Power panel under it.
    Component {
        id: battery

        BarPanelButton {
            readonly property var device: UPower.displayDevice
            readonly property bool present: device !== null && device.isPresent && device.isLaptopBattery
            readonly property real charge: device?.percentage ?? 0
            readonly property int tenth: Math.min(9, Math.floor(charge * 10))
            readonly property bool charging: !UPower.onBattery && charge < 0.995
            readonly property var draining: ["\u{f007a}", "\u{f007b}", "\u{f007c}", "\u{f007d}", "\u{f007e}",
                                             "\u{f007f}", "\u{f0080}", "\u{f0081}", "\u{f0082}", "\u{f0079}"]
            readonly property var filling: ["\u{f089c}", "\u{f0086}", "\u{f0087}", "\u{f0088}", "\u{f089d}",
                                            "\u{f0089}", "\u{f089e}", "\u{f008a}", "\u{f008b}", "\u{f0085}"]
            panel: "power"
            content: Component { PowerPanel {} }
            barScreen: bar.screen
            text: charge >= 0.995 ? "\u{f0085}" : charging ? filling[tenth] : draining[tenth]
            tint: UPower.onBattery && charge < 0.15 ? Theme.urgent : Theme.foreground
        }
    }

    // The date muted, the time bold and a little larger.
    Component {
        id: clock

        Row {
            id: clockRow
            property int size: Theme.barFontSize

            spacing: 8

            SystemClock { id: time; precision: SystemClock.Minutes }

            Label {
                anchors.baseline: hours.baseline
                text: Qt.formatDateTime(time.date, "ddd d MMM")
                size: clockRow.size
                color: Theme.muted
            }
            Label {
                id: hours
                text: Qt.formatDateTime(time.date, "HH:mm")
                font.bold: true
                size: clockRow.size + 2
            }
        }
    }

    // The bell: crossed out while do not disturb is on, with a dot when
    // notifications are kept. A click opens their list under it; the right
    // button turns do not disturb on or off.
    Component {
        id: notifications

        BarPanelButton {
            panel: ""
            content: Component { NotificationCenter {} }
            barScreen: bar.screen
            text: Notifications.doNotDisturb ? "\u{f009b}" : Notifications.list.length > 0 ? "\u{f116b}" : "\u{f009a}"
            tint: Notifications.doNotDisturb ? Theme.muted : Theme.foreground
            onRightClicked: Notifications.setDoNotDisturb(!Notifications.doNotDisturb)
        }
    }

    // "⏻", opening a menu with the stay awake and do not disturb switches,
    // then lock, log out, suspend, restart and shut down. Locking goes
    // through logind, so hypridle (niwaniwa-idle) starts the one lock screen (niwaniwa-lock). A cup stands
    // before it while the computer stays awake. Suspending locks the screen first when Settings >
    // Power asks for the password.
    Component {
        id: power

        Label {
            id: button
            property bool open: false
            property real rightEdge: 0
            readonly property bool awake: Settings.values.stay_awake === "true"

            text: (awake ? "\u{f0176} " : "") + "⏻"
            font.pixelSize: size + 2
            color: open || area.containsMouse ? Theme.accent : Theme.muted

            MouseArea {
                id: area
                anchors.fill: parent
                hoverEnabled: true
                onClicked: {
                    button.rightEdge = button.mapToItem(null, button.width, 0).x;
                    button.open = !button.open;
                }
            }

            LazyLoader {
                active: button.open

                BarPopup {
                    screen: bar.screen
                    rightEdge: button.rightEdge
                    onDismissed: button.open = false

                    Column {
                        Repeater {
                            // A switch shows its state and stays open when
                            // clicked; a command closes the menu.
                            model: [
                                { label: "stay awake", on: button.awake,
                                  toggle: () => Settings.save({ stay_awake: !button.awake }) },
                                { label: "do not disturb", on: Notifications.doNotDisturb,
                                  toggle: () => Notifications.setDoNotDisturb(!Notifications.doNotDisturb) },
                                { label: "lock", command: ["loginctl", "lock-session"] },
                                { label: "log out", command: ["hyprctl", "dispatch", "hl.dsp.exit()"] },
                                { label: "suspend", command: ["systemctl", "suspend"] },
                                { label: "restart", command: ["systemctl", "reboot"] },
                                { label: "shut down", command: ["systemctl", "poweroff"] },
                            ]

                            Rectangle {
                                id: entry
                                required property var modelData
                                width: 200
                                height: BarLayout.barHeight
                                color: entryArea.containsMouse ? Theme.accent : "transparent"

                                Label {
                                    anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                                    text: entry.modelData.toggle ? (entry.modelData.on ? "[on ] " : "[off] ") + entry.modelData.label
                                        : entry.modelData.label
                                    font.bold: entryArea.containsMouse
                                    color: entryArea.containsMouse ? Theme.background : Theme.foreground
                                }

                                MouseArea {
                                    id: entryArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onClicked: {
                                        if (entry.modelData.toggle) {
                                            entry.modelData.toggle();
                                            return;
                                        }
                                        button.open = false;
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
