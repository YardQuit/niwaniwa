// Niwaniwa's settings, as the bar sees them.
//
// "key=value" lines: the defaults in /usr/share/niwaniwa/settings, then the
// account's own ~/.config/niwaniwa/settings, where a key wins. The account's
// file is watched, and niwaniwa-settings also asks for a reload over IPC
// ("qs -c niwaniwa ipc call settings reload") after it writes, which covers
// a file that did not exist when the shell started.

pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string configHome: Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")

    property string defaultsText: ""
    property string userText: ""

    // Every setting, the account's value winning.
    readonly property var values: Object.assign({}, parse(defaultsText), parse(userText))

    // The theme's name (see Theme.qml).
    readonly property string theme: values.theme || "ao"

    // Changes settings for this account, all in one write, through
    // niwaniwa-settings, which also tells whatever applies them:
    // save({ key: value, ... }).
    function save(changes) {
        const command = ["niwaniwa-settings", "set"];
        for (const key in changes)
            command.push(key, String(changes[key]));
        Quickshell.execDetached(command);
    }

    // Turns "key=value" lines into an object; other lines are ignored.
    function parse(text) {
        const result = {};
        for (const line of String(text).split("\n")) {
            const match = line.match(/^\s*([A-Za-z0-9_]+)\s*=\s*(.*?)\s*$/);
            if (match)
                result[match[1]] = match[2];
        }
        return result;
    }

    FileView {
        path: "/usr/share/niwaniwa/settings"
        onLoaded: root.defaultsText = text()
    }

    FileView {
        id: userFile
        path: root.configHome + "/niwaniwa/settings"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.userText = text()
        onLoadFailed: root.userText = ""
    }

    IpcHandler {
        target: "settings"

        // Reads the account's settings file again.
        function reload(): void {
            userFile.reload();
        }
    }
}
