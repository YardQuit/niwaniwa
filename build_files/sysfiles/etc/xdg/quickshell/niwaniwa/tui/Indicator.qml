// The text mark of a check box, radio button or switch, "[x]", "(•)" or
// "[on ]", in the accent colour and bold when on.

import QtQuick
import ".."

Text {
    // The control it belongs to, and its marks for on and off.
    required property var button
    required property string on
    required property string off
    // Whether the "on" mark shows; a check box also shows it partly checked.
    property bool active: button.checked

    x: button.mirrored ? button.width - width - button.rightPadding : button.leftPadding
    y: button.topPadding + (button.availableHeight - height) / 2
    text: active ? on : off
    font.family: button.font.family
    font.pixelSize: button.font.pixelSize
    font.bold: active
    color: !button.enabled ? Theme.line
        : button.hovered || button.visualFocus ? Theme.accent
        : active ? Theme.accent
        : Theme.muted
}
