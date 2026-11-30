// The base of a window's contents in the theme's colours and font: fills the
// window and gives the Basic-style controls inside it (buttons, fields,
// switches) the theme's palette. The window's contents go in contentItem.

import QtQuick
import QtQuick.Controls.Basic
import "tui"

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
}
