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
                radius: 12
                color: Theme.background
                border.color: Theme.accent
                border.width: 1

                ColumnLayout {
                    id: column
                    anchors { fill: parent; margins: 12 }
                    spacing: 8

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 40
                        radius: 8
                        color: Theme.surface

                        TextInput {
                            id: search
                            anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                            verticalAlignment: TextInput.AlignVCenter
                            focus: true
                            color: Theme.foreground
                            font { family: Theme.font; pixelSize: Theme.fontSize + 3 }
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
                                text: "Search applications"
                                color: Theme.muted
                                font: search.font
                            }
                        }
                    }

                    ListView {
                        id: list
                        Layout.fillWidth: true
                        implicitHeight: Math.min(count, 8) * 44
                        clip: true
                        model: root.results
                        currentIndex: root.selected
                        highlightMoveDuration: 0
                        boundsBehavior: Flickable.StopAtBounds

                        delegate: Rectangle {
                            id: row

                            required property var modelData
                            required property int index

                            width: list.width
                            height: 44
                            radius: 8
                            color: index === root.selected ? Theme.surface : rowArea.containsMouse ? Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.5) : "transparent"

                            RowLayout {
                                anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                                spacing: 12

                                IconImage {
                                    implicitSize: 28
                                    source: Quickshell.iconPath(row.modelData.icon, "application-x-executable")
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0

                                    Text {
                                        Layout.fillWidth: true
                                        text: row.modelData.name
                                        elide: Text.ElideRight
                                        color: row.index === root.selected ? Theme.accent : Theme.foreground
                                        font { family: Theme.font; pixelSize: Theme.fontSize + 1 }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        visible: text !== ""
                                        text: row.modelData.genericName || row.modelData.comment || ""
                                        elide: Text.ElideRight
                                        color: Theme.muted
                                        font { family: Theme.font; pixelSize: Theme.fontSize - 2 }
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
                        text: "No application matches"
                        color: Theme.muted
                        font { family: Theme.font; pixelSize: Theme.fontSize }
                    }
                }
            }
        }
    }
}
