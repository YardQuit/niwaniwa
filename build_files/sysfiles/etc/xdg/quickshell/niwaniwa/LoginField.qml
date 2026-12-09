// A line to type in on the login and lock screens, in a thin frame with a
// block cursor and a grey hint while it is empty. Keys it does not use itself
// are passed on as keyPressed, so the screen can take its own (the login
// screen's F2, F3 and F4); Tab and Shift+Tab are passed on as tabPressed.
// While inputEnabled is false, as while PAM checks a password (about 2 s for
// a wrong one), the field is dimmed so the wait shows.

import QtQuick
import QtQuick.Layouts

Rectangle {
    id: field

    property string placeholder
    property bool secret: false
    property alias text: input.text
    property alias inputEnabled: input.enabled
    signal accepted
    signal textEdited
    signal tabPressed
    signal keyPressed(var event)

    // Puts the typing here.
    function takeFocus() {
        input.forceActiveFocus();
    }

    Layout.fillWidth: true
    implicitHeight: 40
    opacity: input.enabled ? 1 : 0.4
    color: "transparent"
    border.width: 1
    border.color: input.activeFocus ? Theme.accent : Theme.line

    TextInput {
        id: input
        anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
        verticalAlignment: TextInput.AlignVCenter
        echoMode: field.secret ? TextInput.Password : TextInput.Normal
        passwordCharacter: "*"
        color: Theme.foreground
        selectionColor: Theme.accent
        selectedTextColor: Theme.background
        font { family: Theme.font; pixelSize: Theme.fontSizeHeading }
        cursorDelegate: Rectangle {
            width: cell.advanceWidth
            color: Theme.accent
            opacity: 0.6
        }

        TextMetrics {
            id: cell
            font: input.font
            text: "M"
        }
        onAccepted: field.accepted()
        onTextEdited: field.textEdited()
        Keys.onTabPressed: event => { field.tabPressed(); event.accepted = true; }
        Keys.onBacktabPressed: event => { field.tabPressed(); event.accepted = true; }
        Keys.onPressed: event => field.keyPressed(event)

        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: input.text === ""
            leftPadding: cell.advanceWidth + 2
            text: field.placeholder
            textFormat: Text.PlainText
            color: Theme.muted
            font: input.font
        }
    }
}
