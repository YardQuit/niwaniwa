// Appearance: the theme, and the wallpaper among the theme's backgrounds and
// the pictures in ~/Pictures/Wallpapers. Changes go through niwaniwa-theme
// and the "wallpaper" setting, as they would from a terminal.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "../tui"
import Quickshell
import Quickshell.Io
import ".."

Panel {
    id: panel
    title: "Appearance"

    // Theme names, the current one first marked by niwaniwa-theme with "*".
    property var themes: []
    property var wallpapers: []
    readonly property string home: Quickshell.env("HOME")

    function refresh() {
        themeList.running = true;
        wallpaperList.running = true;
    }

    Component.onCompleted: refresh()

    Process {
        id: themeList
        command: ["niwaniwa-theme"]
        stdout: StdioCollector {
            onStreamFinished: panel.themes = text.split("\n").filter(l => l.trim() !== "")
                .map(l => ({ name: l.slice(2).trim(), current: l.startsWith("*") }))
        }
    }

    // The current theme's backgrounds (the account's copy first), then the
    // account's own wallpaper folder.
    Process {
        id: wallpaperList
        command: ["sh", "-c", "t=$(niwaniwa-settings get theme); "
            + "d=\"${XDG_CONFIG_HOME:-$HOME/.config}/niwaniwa/themes/$t\"; [ -d \"$d\" ] || d=/usr/share/niwaniwa/themes/$t; "
            + "find \"$d/backgrounds\" \"$HOME/Pictures/Wallpapers\" -maxdepth 1 -type f "
            + "\\( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' \\) 2>/dev/null | sort"]
        stdout: StdioCollector {
            onStreamFinished: panel.wallpapers = text.split("\n").filter(l => l !== "")
        }
    }

    Process {
        id: run
        onExited: panel.refresh()
    }

    Group {
        title: "Theme"
        description: "Colours for the bar, windows, GTK and Qt applications, and the wallpaper."

        Flow {
            Layout.fillWidth: true
            Layout.margins: 14
            spacing: 10

            Repeater {
                model: panel.themes

                Button {
                    required property var modelData
                    text: modelData.name
                    checkable: true
                    checked: modelData.current
                    onClicked: {
                        run.command = ["niwaniwa-theme", modelData.name];
                        run.running = true;
                    }
                }
            }
        }
    }

    Group {
        title: "Wallpaper"
        description: "The theme's backgrounds, and your own pictures in ~/Pictures/Wallpapers."

        GridLayout {
            Layout.fillWidth: true
            Layout.margins: 14
            columns: Math.max(1, Math.floor(width / 170))
            columnSpacing: 10
            rowSpacing: 10

            Repeater {
                model: panel.wallpapers

                Rectangle {
                    id: tile
                    required property string modelData
                    Layout.fillWidth: true
                    Layout.preferredHeight: width * 9 / 16
                    readonly property bool chosen: Settings.values.wallpaper === modelData
                    color: Theme.background
                    border.width: chosen ? 2 : 1
                    border.color: chosen ? Theme.accent : Theme.line

                    Image {
                        anchors { fill: parent; margins: 3 }
                        source: "file://" + tile.modelData
                        sourceSize.width: 320
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            run.command = ["sh", "-c", "niwaniwa-settings set wallpaper \"$1\" && niwaniwa-theme apply",
                                "sh", tile.modelData];
                            run.running = true;
                        }
                    }
                }
            }
        }
    }
}
