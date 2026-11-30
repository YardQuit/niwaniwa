// Appearance: the theme and its dark or light mode, the wallpaper among the
// theme's backgrounds and the pictures in ~/Pictures/Wallpapers, and the
// fonts of the system, the top bar and the terminals. Changes go through
// niwaniwa-theme and the settings, as they would from a terminal.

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
        description: "Colours for the bar, windows and GTK applications, and the wallpaper."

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

        Option {
            label: "Dark or light"
            description: "For applications and file choosers. Against the theme's own, applications keep their stock colours with the theme's accent."
            ComboBox {
                readonly property var modes: ["", "dark", "light"]
                implicitWidth: 200
                model: ["The theme's own", "Dark", "Light"]
                currentIndex: Math.max(0, modes.indexOf(Settings.values.mode ?? ""))
                onActivated: i => Settings.save({ mode: modes[i] })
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

    // Monospace font families, as fontconfig lists them, for the terminals.
    property var monoFamilies: []

    Process {
        running: true
        command: ["fc-list", ":spacing=mono", "family"]
        stdout: StdioCollector {
            onStreamFinished: panel.monoFamilies = [...new Set(text.split("\n")
                .map(l => l.split(",")[0].trim()).filter(f => f !== ""))].sort()
        }
    }

    // A font family from those given, the first entry meaning the setting is
    // empty, and a size in the unit given; both saved as settings.
    component FontChoice: RowLayout {
        id: choice
        required property string familyKey
        required property string sizeKey
        required property string unset
        required property int defaultSize
        property var families: Qt.fontFamilies()
        property string unit: "px"

        spacing: 8

        ComboBox {
            implicitWidth: 240
            model: [choice.unset].concat(choice.families)
            currentIndex: choice.families.indexOf(Settings.values[choice.familyKey] ?? "") + 1
            onActivated: i => Settings.save({ [choice.familyKey]: i === 0 ? "" : choice.families[i - 1] })
        }
        SpinBox {
            from: 8
            to: 32
            value: Theme.size(Settings.values[choice.sizeKey], choice.defaultSize)
            textFromValue: v => v + " " + choice.unit
            valueFromText: t => parseInt(t) || choice.defaultSize
            onValueModified: Settings.save({ [choice.sizeKey]: value })
        }
    }

    Group {
        title: "Fonts"
        description: "A monospace font keeps the terminal look; the icons need a Nerd Font installed."

        Option {
            label: "System"
            description: "The shell, Settings and the launcher; GTK applications too, once a font is chosen."
            FontChoice {
                familyKey: "font"
                sizeKey: "font_size"
                unset: "Cascadia Mono NF"
                defaultSize: 13
            }
        }
        Option {
            label: "Top bar"
            FontChoice {
                familyKey: "bar_font"
                sizeKey: "bar_font_size"
                unset: "Same as the system"
                defaultSize: Theme.fontSize
            }
        }
        Option {
            label: "Terminal"
            description: "kitty, Alacritty, Ghostty, foot and WezTerm; the size in points."
            FontChoice {
                familyKey: "terminal_font"
                sizeKey: "terminal_font_size"
                unset: "Cascadia Mono NF"
                defaultSize: 11
                families: panel.monoFamilies
                unit: "pt"
            }
        }
    }

    Item { Layout.preferredHeight: 12 }
}
