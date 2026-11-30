// Niwaniwa's settings app: one window, a list of panels on the left and the
// chosen panel on the right, in the current theme's colours.
//
// Run by niwaniwa-control-center ("Settings" in the launcher), as its own
// process, so a fault here never takes the bar with it. The panels are in
// controlcenter/; each changes the system through the same commands and
// files a person would use (niwaniwa-theme, niwaniwa-settings, Hyprland's
// monitor rules), so the app keeps no state of its own.
//
// "niwaniwa-control-center <panel>" opens on a panel by name, for example
// "niwaniwa-control-center displays".

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "tui"
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import "controlcenter"

ShellRoot {
    id: root

    readonly property var panels: [
        { id: "appearance", name: "Appearance", icon: "preferences-desktop-appearance-symbolic", source: "controlcenter/AppearancePanel.qml" },
        { id: "topbar", name: "Top bar", icon: "view-app-grid-symbolic", source: "controlcenter/TopBarPanel.qml" },
        { id: "displays", name: "Displays", icon: "video-display-symbolic", source: "controlcenter/DisplaysPanel.qml" },
        { id: "sound", name: "Sound", icon: "audio-volume-high-symbolic", source: "controlcenter/SoundPanel.qml" },
        { id: "power", name: "Power", icon: "battery-symbolic", source: "controlcenter/PowerPanel.qml" },
        { id: "network", name: "Network", icon: "network-wireless-symbolic", source: "controlcenter/NetworkPanel.qml" },
        { id: "bluetooth", name: "Bluetooth", icon: "bluetooth-symbolic", source: "controlcenter/BluetoothPanel.qml" },
        { id: "keyboard", name: "Keyboard", icon: "input-keyboard-symbolic", source: "controlcenter/KeyboardPanel.qml" },
        { id: "mouse", name: "Mouse & touchpad", icon: "input-mouse-symbolic", source: "controlcenter/MousePanel.qml" },
        { id: "users", name: "Users", icon: "system-users-symbolic", source: "controlcenter/UsersPanel.qml" },
        { id: "security", name: "Security", icon: "auth-fingerprint-symbolic", source: "controlcenter/SecurityPanel.qml" },
        { id: "firewall", name: "Firewall", icon: "security-high-symbolic", source: "controlcenter/FirewallPanel.qml" },
        { id: "about", name: "About", icon: "help-about-symbolic", source: "controlcenter/AboutPanel.qml" },
    ]
    property int current: Math.max(0, panels.findIndex(p => p.id === Quickshell.env("NIWANIWA_SETTINGS_PANEL")))

    FloatingWindow {
        id: window
        title: "Settings"
        implicitWidth: 980
        implicitHeight: 680
        minimumSize: Qt.size(760, 480)
        color: Theme.background
        onVisibleChanged: if (!visible) Qt.quit()

        ThemedRoot {
            contentItem: RowLayout {
                spacing: 0

                Rectangle {
                    Layout.fillHeight: true
                    Layout.preferredWidth: 230
                    color: Theme.surface

                    // A rule between the list and the panel.
                    Rectangle {
                        anchors { top: parent.top; bottom: parent.bottom; right: parent.right }
                        width: 1
                        color: Theme.line
                    }

                    ListView {
                        anchors { fill: parent; margins: 10 }
                        spacing: 2
                        model: root.panels
                        currentIndex: root.current

                        delegate: ItemDelegate {
                            id: entry
                            required property var modelData
                            required property int index
                            width: ListView.view.width
                            height: 34
                            highlighted: index === root.current
                            onClicked: root.current = index

                            background: Rectangle {
                                color: entry.highlighted ? Theme.accent : entry.hovered ? Theme.background : "transparent"
                            }
                            contentItem: RowLayout {
                                spacing: 10
                                // One-colour icons drawn in the text's colour, so they
                                // show on any theme whatever its icon set.
                                IconImage {
                                    implicitSize: 20
                                    source: Quickshell.iconPath(entry.modelData.icon, "preferences-system-symbolic")
                                    layer.enabled: true
                                    layer.effect: MultiEffect {
                                        brightness: 1.0
                                        colorization: 1.0
                                        colorizationColor: entry.highlighted ? Theme.background : Theme.foreground
                                    }
                                }
                                Label {
                                    Layout.fillWidth: true
                                    text: entry.modelData.name
                                    font.bold: entry.highlighted
                                    color: entry.highlighted ? Theme.background : Theme.foreground
                                }
                            }
                        }
                    }
                }

                Loader {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    source: root.panels[root.current].source
                }
            }
        }
    }
}
