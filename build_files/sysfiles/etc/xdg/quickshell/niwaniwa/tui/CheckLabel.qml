// The text beside a check box, radio button or switch, after its mark.

import QtQuick
import ".."

Text {
    // The control it belongs to.
    required property var button

    leftPadding: button.indicator && !button.mirrored ? button.indicator.width + button.spacing : 0
    rightPadding: button.indicator && button.mirrored ? button.indicator.width + button.spacing : 0
    text: button.text
    font: button.font
    color: button.enabled ? Theme.foreground : Theme.muted
    elide: Text.ElideRight
    verticalAlignment: Text.AlignVCenter
}
