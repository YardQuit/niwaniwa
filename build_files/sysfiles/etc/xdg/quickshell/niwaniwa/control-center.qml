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
import Quickshell
import "controlcenter"

ShellRoot {
    id: root

    readonly property var panels: [
        { id: "appearance", name: "Appearance", icon: "\u{f03d8}", source: "controlcenter/AppearancePanel.qml" },
        { id: "topbar", name: "Top bar", icon: "\u{f1513}", source: "controlcenter/TopBarPanel.qml" },
        { id: "windows", name: "Windows", icon: "\u{f05af}", source: "controlcenter/WindowsPanel.qml" },
        { id: "displays", name: "Displays", icon: "\u{f0379}", source: "controlcenter/DisplaysPanel.qml" },
        { id: "sound", name: "Sound", icon: "\u{f057e}", source: "controlcenter/SoundPanel.qml" },
        { id: "power", name: "Power", icon: "\u{f0079}", source: "controlcenter/PowerPanel.qml" },
        { id: "network", name: "Network", icon: "\u{f05a9}", source: "controlcenter/NetworkPanel.qml" },
        { id: "bluetooth", name: "Bluetooth", icon: "\u{f00af}", source: "controlcenter/BluetoothPanel.qml" },
        { id: "keyboard", name: "Keyboard", icon: "\u{f030c}", source: "controlcenter/KeyboardPanel.qml" },
        { id: "keybindings", name: "Keyboard shortcuts", icon: "\u{f0313}", source: "controlcenter/KeybindingsPanel.qml" },
        { id: "mouse", name: "Mouse & touchpad", icon: "\u{f037d}", source: "controlcenter/MousePanel.qml" },
        { id: "users", name: "Users", icon: "\u{f000e}", source: "controlcenter/UsersPanel.qml" },
        { id: "security", name: "Security", icon: "\u{f0237}", source: "controlcenter/SecurityPanel.qml" },
        { id: "firewall", name: "Firewall", icon: "\u{f1a11}", source: "controlcenter/FirewallPanel.qml" },
        { id: "about", name: "About", icon: "\u{f02fc}", source: "controlcenter/AboutPanel.qml" },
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
                                // Nerd Font icons: text, so they are drawn in the
                                // theme's colours whatever its icon set.
                                Label {
                                    Layout.preferredWidth: Theme.fontSizeTitle + 4
                                    text: entry.modelData.icon
                                    font.pixelSize: Theme.fontSizeTitle
                                    horizontalAlignment: Text.AlignHCenter
                                    color: entry.highlighted ? Theme.background : Theme.muted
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
