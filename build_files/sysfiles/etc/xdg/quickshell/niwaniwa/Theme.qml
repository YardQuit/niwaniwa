// Colours and sizes shared by the bar, the dock and the bar applets.
//
// The colours come from the current theme's colors.toml (Omarchy's theme
// format), found in ~/.config/niwaniwa/themes/<theme>/ or else in
// /usr/share/niwaniwa/themes/<theme>/, where <theme> is the "theme" setting.
// They change as soon as the theme does. Until a theme is read, and for a key
// a theme leaves out, the colours are Ao's dark ones.

pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property string userText: ""
    property string systemText: ""
    readonly property var colors: parse(userText !== "" ? userText : systemText)

    readonly property color background: colors.background || "#080d15"
    readonly property color surface: colors.lighter_background || "#1f2937"
    readonly property color foreground: colors.foreground || "#dadada"
    readonly property color muted: colors.muted || "#838a97"
    readonly property color accent: colors.accent || "#45b1e8"
    readonly property color urgent: colors.red || "#fa7970"
    readonly property bool dark: (colors.mode || "dark") !== "light"

    readonly property string font: "JetBrains Mono"
    readonly property int fontSize: 13
    readonly property int barHeight: 30
    readonly property int dockIconSize: 40

    // Reads the key = "value" lines of a colors.toml; other lines are ignored.
    function parse(text) {
        const result = {};
        for (const line of String(text).split("\n")) {
            const match = line.match(/^\s*([A-Za-z0-9_]+)\s*=\s*"([^"]*)"/);
            if (match)
                result[match[1]] = match[2];
        }
        return result;
    }

    FileView {
        path: Settings.configHome + "/niwaniwa/themes/" + Settings.theme + "/colors.toml"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.userText = text()
        onLoadFailed: root.userText = ""
    }

    FileView {
        path: "/usr/share/niwaniwa/themes/" + Settings.theme + "/colors.toml"
        onLoaded: root.systemText = text()
        onLoadFailed: root.systemText = ""
    }
}
