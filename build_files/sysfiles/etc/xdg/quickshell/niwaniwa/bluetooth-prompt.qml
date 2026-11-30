// A Bluetooth pairing question, shown by niwaniwa-bluetooth-agent in a small
// window of its own. The agent says what to ask in environment variables:
//
//   NIWANIWA_BT_KIND    confirm    do both sides show this number?
//                       display    type this number on the device
//                       pin        type the device's PIN here
//                       passkey    type the number the device shows here
//                       authorize  may this device pair?
//                       service    may this paired device connect?
//   NIWANIWA_BT_DEVICE  the device's name
//   NIWANIWA_BT_CODE    the number to show, for confirm and display
//   NIWANIWA_BT_ANSWER  the file a typed PIN or passkey is written to
//
// The window exits with 0 when the person agrees and 1 when they refuse or
// close it.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "tui"
import Quickshell
import Quickshell.Io

ShellRoot {
    id: root

    readonly property string kind: Quickshell.env("NIWANIWA_BT_KIND") ?? ""
    readonly property string device: Quickshell.env("NIWANIWA_BT_DEVICE") ?? "A device"
    readonly property string code: Quickshell.env("NIWANIWA_BT_CODE") ?? ""
    readonly property bool typed: kind === "pin" || kind === "passkey"

    readonly property var texts: ({
        confirm: { title: "Pair with " + device + "?", body: "Check that " + device + " shows this number.", yes: "Pair" },
        display: { title: "Pairing with " + device, body: "Type this number on " + device + ", then press Enter on it.", yes: "" },
        pin: { title: "Pair with " + device, body: "Type the PIN for " + device + ". It is often 0000 or 1234, or written in its manual.", yes: "Pair" },
        passkey: { title: "Pair with " + device, body: "Type the number " + device + " shows.", yes: "Pair" },
        authorize: { title: "Pair with " + device + "?", body: device + " asks to pair with this computer.", yes: "Pair" },
        service: { title: "Allow " + device + " to connect?", body: device + " is paired but not trusted, and asks to connect.", yes: "Allow" },
    })
    readonly property var text: texts[kind] ?? texts.authorize

    function answer(agreed) {
        if (agreed && typed) {
            if (field.text === "")
                return;
            answerFile.setText(field.text);
        }
        Qt.exit(agreed ? 0 : 1);
    }

    FileView {
        id: answerFile
        path: Quickshell.env("NIWANIWA_BT_ANSWER") ?? ""
        blockWrites: true
        preload: false
    }

    FloatingWindow {
        title: "Bluetooth"
        implicitWidth: 420
        implicitHeight: content.implicitHeight + 48
        color: Theme.background
        onVisibleChanged: if (!visible) Qt.exit(1)

        ThemedRoot {
            padding: 24

            contentItem: ColumnLayout {
                id: content
                spacing: 14

                Label {
                    Layout.fillWidth: true
                    text: root.text.title
                    // The device names itself.
                    textFormat: Text.PlainText
                    font.bold: true
                    font.pixelSize: Theme.fontSizeHeading
                    wrapMode: Text.Wrap
                }

                Label {
                    Layout.fillWidth: true
                    text: root.text.body
                    textFormat: Text.PlainText
                    color: Theme.muted
                    wrapMode: Text.Wrap
                }

                Label {
                    Layout.alignment: Qt.AlignHCenter
                    visible: root.code !== ""
                    text: root.code
                    font.pixelSize: Theme.fontSizeTitle * 2
                    font.bold: true
                    font.letterSpacing: 6
                    color: Theme.accent
                }

                TextField {
                    id: field
                    Layout.fillWidth: true
                    visible: root.typed
                    focus: root.typed
                    maximumLength: root.kind === "passkey" ? 6 : 16
                    validator: RegularExpressionValidator {
                        regularExpression: root.kind === "passkey" ? /[0-9]{0,6}/ : /.{0,16}/
                    }
                    onAccepted: root.answer(true)
                }

                RowLayout {
                    Layout.alignment: Qt.AlignRight
                    spacing: 8

                    Button {
                        text: root.text.yes === "" ? "Done" : "Cancel"
                        onClicked: root.answer(false)
                    }
                    Button {
                        visible: root.text.yes !== ""
                        text: root.text.yes
                        highlighted: true
                        enabled: !root.typed || field.text !== ""
                        onClicked: root.answer(true)
                    }
                }
            }
        }
    }
}
