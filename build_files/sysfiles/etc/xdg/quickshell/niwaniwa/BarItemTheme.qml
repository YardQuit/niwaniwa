// The theme a bar applet is given as its "theme" property: Theme's colours,
// fonts and sizes, with barFontSize the applet's own text size from Settings
// > Top bar and barHeight the bar's height. README.md, under "Bar applets",
// lists what an applet may rely on.

import QtQuick

QtObject {
    // The applet's text size in pixels.
    required property int size

    readonly property color background: Theme.background
    readonly property color surface: Theme.surface
    readonly property color foreground: Theme.foreground
    readonly property color muted: Theme.muted
    readonly property color accent: Theme.accent
    readonly property color urgent: Theme.urgent
    readonly property color line: Theme.line
    readonly property string font: Theme.font
    readonly property int fontSize: Theme.fontSize
    readonly property int fontSizeSmall: Theme.fontSizeSmall
    readonly property int fontSizeHeading: Theme.fontSizeHeading
    readonly property int fontSizeTitle: Theme.fontSizeTitle
    readonly property string barFont: Theme.barFont
    readonly property int barFontSize: size
    readonly property int barHeight: BarLayout.barHeight
}
