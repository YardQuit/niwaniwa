// Colours and sizes shared by the bar and the dock.
//
// A fixed palette for now; reading Omarchy theme files (colors.toml) comes
// later and will set these same properties.

pragma Singleton

import QtQuick
import Quickshell

Singleton {
    readonly property color background: "#1a1b26"
    readonly property color surface: "#24283b"
    readonly property color foreground: "#c0caf5"
    readonly property color muted: "#565f89"
    readonly property color accent: "#7aa2f7"
    readonly property color urgent: "#f7768e"

    readonly property string font: "JetBrains Mono"
    readonly property int fontSize: 13
    readonly property int barHeight: 30
    readonly property int dockIconSize: 40
}
