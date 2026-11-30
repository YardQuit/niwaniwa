// The firewall's log, live: what firewalld logs (its LogDenied setting),
// and the kernel's log lines about packets, newest at the bottom, as
// "time  action  protocol  from -> to". A filter keeps the lines holding
// its text; Pause stops the list moving, Clear empties it.
//
// The lines come from "journalctl -k -f", read while the section is shown.
// The system journal is readable by administrators (the wheel group);
// anyone else gets a note saying so.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "../tui"
import Quickshell.Io
import ".."

Group {
    id: log

    // Whether to read the journal: true while the section is shown.
    property bool active: false
    // firewalld's LogDenied value, and the choice to change it.
    property string logDenied: "off"
    signal logDeniedChosen(string value)

    property var lines: []
    property bool paused: false
    property string note: ""
    readonly property int keep: 500

    readonly property var choices: [
        { value: "off", label: "Nothing" },
        { value: "all", label: "Everything refused" },
        { value: "unicast", label: "Refused, sent to this computer" },
    ]

    // A kernel log line about a packet as its parts, or null for any other.
    function parse(raw) {
        const fields = {};
        const pair = /\b([A-Z]+)=(\S*)/g;
        let m;
        while ((m = pair.exec(raw)) !== null)
            fields[m[1]] = m[2];
        if (!fields.SRC)
            return null;
        const time = (raw.match(/T(\d\d:\d\d:\d\d)/) ?? [])[1] ?? "";
        const prefix = (raw.match(/kernel: (?:\[[^\]]*\] )?(.*?)\s*IN=/) ?? [])[1] ?? "";
        const port = p => p ? ":" + p : "";
        return {
            raw: raw,
            time: time,
            action: prefix.trim().replace(/:$/, "") || "packet",
            refused: /REJECT|DROP|DENY/i.test(prefix),
            text: (fields.PROTO ?? "?") + "  " + fields.SRC + port(fields.SPT) + " -> " + fields.DST + port(fields.DPT),
        };
    }

    readonly property var shown: {
        const words = filter.text.trim().toLowerCase();
        return words === "" ? lines : lines.filter(l => l.raw.toLowerCase().includes(words));
    }

    title: "Log"
    description: note

    Process {
        id: journal
        running: log.active
        command: ["journalctl", "-k", "-f", "-n", "300", "-o", "short-iso", "--no-pager"]
        stdout: SplitParser {
            onRead: data => {
                const line = log.parse(data);
                if (!line || log.paused)
                    return;
                const next = log.lines.concat([line]);
                log.lines = next.length > log.keep ? next.slice(next.length - log.keep) : next;
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                if (/not seeing messages|No journal files/i.test(text))
                    log.note = "Reading the system log needs an administrator account.";
            }
        }
    }

    Option {
        label: "Log"
        description: "Which packets firewalld writes to the log."
        ComboBox {
            implicitWidth: 260
            model: log.choices.map(c => c.label)
            currentIndex: Math.max(0, log.choices.findIndex(c => c.value === log.logDenied))
            onActivated: i => log.logDeniedChosen(log.choices[i].value)
        }
    }

    Option {
        label: "Filter"
        description: "Shows only the lines holding this text: an address, a port, REJECT."
        RowLayout {
            spacing: 8
            TextField {
                id: filter
                implicitWidth: 200
                placeholderText: "any"
            }
            Button {
                text: log.paused ? "Go on" : "Pause"
                checked: log.paused
                onClicked: log.paused = !log.paused
            }
            Button {
                text: "Clear"
                onClicked: log.lines = []
            }
        }
    }

    // The lines, in a thin frame; it follows the newest unless scrolled up.
    Rectangle {
        Layout.fillWidth: true
        Layout.leftMargin: 16
        Layout.rightMargin: 16
        Layout.bottomMargin: 8
        implicitHeight: 260
        color: "transparent"
        border.width: 1
        border.color: Theme.line

        Label {
            anchors.centerIn: parent
            visible: log.shown.length === 0
            text: log.logDenied === "off" ? "firewalld logs nothing now; choose what above." : "Nothing yet."
            color: Theme.muted
        }

        ListView {
            id: view
            anchors { fill: parent; margins: 6 }
            clip: true
            model: log.shown
            onCountChanged: if (atYEnd || count < 2) Qt.callLater(positionViewAtEnd)
            ScrollBar.vertical: ScrollBar {}

            delegate: RowLayout {
                required property var modelData
                width: ListView.view.width
                spacing: 10

                Label {
                    text: modelData.time
                    color: Theme.muted
                    font.pixelSize: Theme.fontSizeSmall
                }
                Label {
                    text: modelData.action
                    textFormat: Text.PlainText
                    font.bold: true
                    font.pixelSize: Theme.fontSizeSmall
                    color: modelData.refused ? Theme.urgent : Theme.accent
                }
                Label {
                    Layout.fillWidth: true
                    text: modelData.text
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    font.pixelSize: Theme.fontSizeSmall
                }
            }
        }
    }
}
