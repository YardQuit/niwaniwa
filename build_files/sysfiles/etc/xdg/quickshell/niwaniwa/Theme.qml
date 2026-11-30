// Colours and sizes shared by the bar, the bar applets, the login screen and
// Settings.
//
// The look is a terminal's: one monospace font, square corners and thin
// frames. Text differs by weight (bold for titles, headings and what is
// current), by colour (muted for what explains, the accent for focus, the
// accent behind the text for a selection) and by a small set of sizes.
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
    // Frames and rules: the muted colour, fainter.
    readonly property color line: Qt.rgba(muted.r, muted.g, muted.b, 0.6)

    readonly property string font: "Cascadia Mono NF"
    readonly property int fontSize: 13
    readonly property int fontSizeSmall: fontSize - 2
    readonly property int fontSizeHeading: fontSize + 2
    readonly property int fontSizeTitle: fontSize + 7
    readonly property int barHeight: 30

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
