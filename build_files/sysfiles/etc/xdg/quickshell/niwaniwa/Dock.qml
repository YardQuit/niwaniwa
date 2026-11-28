// The dock: pinned applications, then every other open window's
// application. A dot marks an application with a window open; clicking starts
// it, or brings its window forward when one is open.

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets

PanelWindow {
    id: dock

    anchors { bottom: true }
    margins { bottom: 6 }
    implicitWidth: row.implicitWidth + 16
    implicitHeight: Theme.dockIconSize + 16
    color: "transparent"

    // Desktop file ids, without ".desktop". Edit a copy of this shell in
    // ~/.config/quickshell/niwaniwa/ to change them.
    readonly property list<string> pinned: [
        "Alacritty",
        "org.gnome.Nautilus",
        "org.mozilla.firefox",
        "tuatara",
    ]

    readonly property var windows: ToplevelManager.toplevels.values

    function windowFor(appId) {
        const id = appId.toLowerCase();
        return windows.find(w => w.appId.toLowerCase() === id) ?? null;
    }

    readonly property var unpinnedApps: {
        const pinnedLower = pinned.map(p => p.toLowerCase());
        const seen = [];
        for (const w of windows) {
            const id = w.appId;
            if (id && !pinnedLower.includes(id.toLowerCase()) && !seen.includes(id))
                seen.push(id);
        }
        return seen;
    }

    Rectangle {
        anchors.fill: parent
        radius: 12
        color: Theme.background
        border.color: Theme.surface
    }

    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: 8

        Repeater {
            model: dock.pinned.concat(dock.unpinnedApps)

            Item {
                id: app
                required property string modelData

                readonly property DesktopEntry entry: DesktopEntries.heuristicLookup(modelData)
                readonly property var window: dock.windowFor(modelData)

                implicitWidth: Theme.dockIconSize
                implicitHeight: Theme.dockIconSize

                IconImage {
                    anchors.fill: parent
                    anchors.margins: 2
                    source: Quickshell.iconPath(app.entry?.icon ?? app.modelData, "application-x-executable")
                }

                Rectangle {
                    visible: app.window !== null
                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: -6 }
                    width: 5; height: 5; radius: 2.5
                    color: app.window?.activated ? Theme.accent : Theme.muted
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        if (app.window)
                            app.window.activate();
                        else if (app.entry)
                            app.entry.execute();
                    }
                }
            }
        }
    }
}
