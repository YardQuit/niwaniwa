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
import Quickshell
import Quickshell.Widgets
import "controlcenter"

ShellRoot {
    id: root

    readonly property var panels: [
        { id: "appearance", name: "Appearance", icon: "preferences-desktop-theme", source: "controlcenter/AppearancePanel.qml" },
        { id: "displays", name: "Displays", icon: "preferences-desktop-display", source: "controlcenter/DisplaysPanel.qml" },
        { id: "sound", name: "Sound", icon: "audio-volume-high", source: "controlcenter/SoundPanel.qml" },
        { id: "power", name: "Power", icon: "battery", source: "controlcenter/PowerPanel.qml" },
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

        Control {
            anchors.fill: parent
            font { family: Theme.font; pixelSize: Theme.fontSize }
            palette {
                window: Theme.background
                windowText: Theme.foreground
                base: Theme.surface
                alternateBase: Theme.background
                text: Theme.foreground
                button: Theme.surface
                buttonText: Theme.foreground
                highlight: Theme.accent
                highlightedText: Theme.background
                placeholderText: Theme.muted
                mid: Theme.muted
                dark: Theme.accent
                light: Theme.surface
                midlight: Theme.surface
            }

            contentItem: RowLayout {
                spacing: 0

                Rectangle {
                    Layout.fillHeight: true
                    Layout.preferredWidth: 230
                    color: Theme.surface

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
                            height: 40
                            highlighted: index === root.current
                            onClicked: root.current = index

                            background: Rectangle {
                                radius: 8
                                color: entry.highlighted ? Theme.accent : entry.hovered ? Theme.background : "transparent"
                            }
                            contentItem: RowLayout {
                                spacing: 10
                                IconImage {
                                    implicitSize: 20
                                    source: Quickshell.iconPath(entry.modelData.icon, "preferences-system")
                                }
                                Label {
                                    Layout.fillWidth: true
                                    text: entry.modelData.name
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
