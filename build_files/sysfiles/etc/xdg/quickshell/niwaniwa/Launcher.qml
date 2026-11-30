// The application launcher: a search box over the installed applications,
// opened on the focused screen.
//
// Opened and closed with "qs -c niwaniwa ipc call launcher toggle", which
// Super+Space runs. Type to search; Up and Down (or Ctrl+K and Ctrl+J) move,
// Enter starts the application, Escape or a click elsewhere closes.
//
// Applications come from their desktop files (DesktopEntries). A search
// matches the name first, then the generic name, keywords and comment; among
// equal matches the ones started most often come first. Those counts are kept
// in ~/.local/state/niwaniwa/launcher-history, one "<count> <desktop id>" per
// line.

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets

Scope {
    id: root

    property bool open: false
    property string query: ""
    property int selected: 0
    // Desktop id -> how often it was started from here.
    property var history: ({})

    readonly property string stateHome: Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")

    // How well an application matches the query; 0 is no match.
    function score(app, words) {
        const name = (app.name || "").toLowerCase();
        let total = 0;
        for (const word of words) {
            if (name.startsWith(word))
                total += 100;
            else if (name.split(/[\s\-_.]+/).some(part => part.startsWith(word)))
                total += 60;
            else if (name.includes(word))
                total += 40;
            else if ((app.genericName || "").toLowerCase().includes(word)
                     || app.keywords.some(k => k.toLowerCase().includes(word)))
                total += 20;
            else if ((app.comment || "").toLowerCase().includes(word))
                total += 10;
            else
                return 0;
        }
        return total;
    }

    readonly property var results: {
        const words = query.toLowerCase().split(/\s+/).filter(w => w !== "");
        const found = [];
        for (const app of DesktopEntries.applications.values) {
            if (app.noDisplay)
                continue;
            const s = words.length === 0 ? 1 : score(app, words);
            if (s > 0)
                found.push({ app: app, score: s, uses: history[app.id] || 0 });
        }
        found.sort((a, b) => b.score - a.score || b.uses - a.uses || a.app.name.localeCompare(b.app.name));
        return found.map(f => f.app);
    }

    function toggle() {
        if (open) {
            open = false;
        } else {
            query = "";
            selected = 0;
            open = true;
        }
    }

    function launch(app) {
        if (!app)
            return;
        open = false;
        const command = app.runInTerminal ? ["kitty", "-e"].concat(app.command) : app.command;
        Quickshell.execDetached({ command: command, workingDirectory: app.workingDirectory || Quickshell.env("HOME") });

        const counts = Object.assign({}, history);
        counts[app.id] = (counts[app.id] || 0) + 1;
        history = counts;
        historyFile.setText(Object.keys(counts).map(id => counts[id] + " " + id).join("\n") + "\n");
    }

    IpcHandler {
        target: "launcher"

        function toggle(): void {
            root.toggle();
        }
    }

    FileView {
        id: historyFile
        path: root.stateHome + "/niwaniwa/launcher-history"
        atomicWrites: true
        onLoaded: {
            const counts = {};
            for (const line of text().split("\n")) {
                const match = line.match(/^(\d+) (.+)$/);
                if (match)
                    counts[match[2]] = Number(match[1]);
            }
            root.history = counts;
        }
    }

    // The state directory may not exist yet; FileView does not make it.
    Process {
        running: true
        command: ["mkdir", "-p", root.stateHome + "/niwaniwa"]
    }

    LazyLoader {
        active: root.open

        PanelWindow {
            id: window

            screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
            anchors.top: true
            margins { top: Math.round(window.screen.height * 0.2) }
            implicitWidth: 560
            implicitHeight: box.implicitHeight
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            WlrLayershell.namespace: "niwaniwa-launcher"
            color: "transparent"

            HyprlandFocusGrab {
                active: true
                windows: [window]
                onCleared: root.open = false
            }

            Rectangle {
                id: box
                anchors.fill: parent
                implicitHeight: column.implicitHeight + 24
                color: Theme.background
                border.color: Theme.accent
                border.width: 1

                ColumnLayout {
                    id: column
                    anchors { fill: parent; margins: 12 }
                    spacing: 8

                    // A prompt, "> ", the search with a block cursor, and a
                    // rule under it.
                    Item {
                        Layout.fillWidth: true
                        implicitHeight: 36

                        Text {
                            id: prompt
                            anchors.verticalCenter: parent.verticalCenter
                            leftPadding: 4
                            text: ">"
                            color: Theme.accent
                            font { family: Theme.font; pixelSize: Theme.fontSizeHeading; bold: true }
                        }

                        Rectangle {
                            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                            height: 1
                            color: Theme.line
                        }

                        TextInput {
                            id: search
                            anchors { fill: parent; leftMargin: prompt.width + 10; rightMargin: 12 }
                            verticalAlignment: TextInput.AlignVCenter
                            focus: true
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
                                font: search.font
                                text: "M"
                            }
                            onTextChanged: {
                                root.query = text;
                                root.selected = 0;
                            }
                            onAccepted: root.launch(root.results[root.selected])

                            Keys.onPressed: event => {
                                const ctrl = event.modifiers & Qt.ControlModifier;
                                const last = root.results.length - 1;
                                if (event.key === Qt.Key_Escape) {
                                    root.open = false;
                                } else if (event.key === Qt.Key_Down || (ctrl && event.key === Qt.Key_J)) {
                                    root.selected = Math.min(root.selected + 1, last);
                                } else if (event.key === Qt.Key_Up || (ctrl && event.key === Qt.Key_K)) {
                                    root.selected = Math.max(root.selected - 1, 0);
                                } else if (event.key === Qt.Key_PageDown) {
                                    root.selected = Math.min(root.selected + 8, last);
                                } else if (event.key === Qt.Key_PageUp) {
                                    root.selected = Math.max(root.selected - 8, 0);
                                } else {
                                    return;
                                }
                                event.accepted = true;
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: search.text === ""
                                leftPadding: cell.advanceWidth + 2
                                text: "search applications"
                                color: Theme.muted
                                font: search.font
                            }
                        }
                    }

                    ListView {
                        id: list
                        Layout.fillWidth: true
                        implicitHeight: Math.min(count, 8) * 40
                        clip: true
                        model: root.results
                        currentIndex: root.selected
                        highlightMoveDuration: 0
                        boundsBehavior: Flickable.StopAtBounds

                        delegate: Rectangle {
                            id: row

                            required property var modelData
                            required property int index

                            readonly property bool chosen: index === root.selected

                            width: list.width
                            height: 40
                            color: chosen ? Theme.accent : rowArea.containsMouse ? Theme.surface : "transparent"

                            RowLayout {
                                anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                                spacing: 12

                                IconImage {
                                    implicitSize: 24
                                    source: Quickshell.iconPath(row.modelData.icon, "application-x-executable")
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0

                                    Text {
                                        Layout.fillWidth: true
                                        text: row.modelData.name
                                        elide: Text.ElideRight
                                        color: row.chosen ? Theme.background : Theme.foreground
                                        font { family: Theme.font; pixelSize: Theme.fontSize; bold: row.chosen }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        visible: text !== ""
                                        text: row.modelData.genericName || row.modelData.comment || ""
                                        elide: Text.ElideRight
                                        color: row.chosen ? Theme.background : Theme.muted
                                        font { family: Theme.font; pixelSize: Theme.fontSizeSmall }
                                    }
                                }
                            }

                            MouseArea {
                                id: rowArea
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: root.launch(row.modelData)
                            }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        Layout.bottomMargin: 4
                        visible: root.results.length === 0
                        horizontalAlignment: Text.AlignHCenter
                        text: "no application matches"
                        color: Theme.muted
                        font { family: Theme.font; pixelSize: Theme.fontSize }
                    }
                }
            }
        }
    }
}
