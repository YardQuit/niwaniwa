// A number between "[-]" and "[+]", which step it down and up.

import QtQuick
import QtQuick.Controls.Basic as B
import ".."

B.SpinBox {
    id: control

    padding: 4
    leftPadding: (control.mirrored ? up.indicator : down.indicator).width + 6
    rightPadding: (control.mirrored ? down.indicator : up.indicator).width + 6

    component Step: Text {
        required property bool pressed
        required property bool hovered
        required property bool atEnd
        height: control.height
        font.family: control.font.family
        font.pixelSize: control.font.pixelSize
        verticalAlignment: Text.AlignVCenter
        color: !control.enabled || atEnd ? Theme.line : pressed || hovered ? Theme.accent : Theme.foreground
    }

    contentItem: TextInput {
        text: control.displayText
        font: control.font
        color: control.enabled ? Theme.foreground : Theme.muted
        selectionColor: Theme.accent
        selectedTextColor: Theme.background
        horizontalAlignment: Qt.AlignHCenter
        verticalAlignment: Qt.AlignVCenter
        readOnly: !control.editable
        validator: control.validator
        inputMethodHints: control.inputMethodHints
        clip: width < implicitWidth
    }

    up.indicator: Step {
        x: control.mirrored ? 0 : control.width - width
        text: "[+]"
        pressed: control.up.pressed
        hovered: control.up.hovered
        atEnd: control.value >= Math.max(control.from, control.to)
    }

    down.indicator: Step {
        x: control.mirrored ? control.width - width : 0
        text: "[-]"
        pressed: control.down.pressed
        hovered: control.down.hovered
        atEnd: control.value <= Math.min(control.from, control.to)
    }

    background: Item {
        implicitWidth: 120
        implicitHeight: 28
    }
}
