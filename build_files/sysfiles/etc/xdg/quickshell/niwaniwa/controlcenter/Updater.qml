// Checks for a newer image and downloads it, for About's Updates. It lives
// as long as Settings, not as long as the About panel, so a download goes on
// while another panel is open, and a notification says when it is done.
//
// niwaniwa-update does the work, as root through pkexec, which lets an
// administrator at the computer through without a password. It prints
// "available <version>", "staged <version>" or "none" as its last line.

pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: updater

    // What niwaniwa-update last found: "available", "staged", "none" or "".
    property string found: ""
    // A sentence for About saying what is going on or what was found.
    property string state: ""
    // True while a check or a download runs.
    readonly property bool busy: process.running
    // "check" or "download": what runs now, or ran last.
    readonly property string verb: process.verb

    // Sent when a check or a download ends, well or not.
    signal finished()

    // Starts a check or a download; does nothing while one runs.
    function run(verb) {
        if (process.running)
            return;
        process.verb = verb;
        process.running = true;
    }

    Process {
        id: process
        property string verb: "check"
        command: ["pkexec", "/usr/libexec/niwaniwa-update", verb]
        onStarted: updater.state = verb === "check" ? "Checking…" : "Downloading… This can take a few minutes."
        stdout: StdioCollector {
            onStreamFinished: {
                const words = text.trim().split("\n").pop().split(" ");
                const version = words.slice(1).join(" ");
                updater.found = words[0];
                updater.state = words[0] === "available"
                    ? "A newer image" + (version ? ", version " + version + "," : "") + " is ready to download."
                    : words[0] === "staged" ? "The newer image is downloaded. It is used after a restart."
                    : words[0] === "none" ? "This is the newest image." : "";
            }
        }
        onExited: code => {
            if (code !== 0) {
                updater.found = "";
                updater.state = verb === "check" ? "Could not check for updates." : "Could not download the update.";
            }
            if (verb === "download")
                Quickshell.execDetached(code === 0
                    ? ["notify-send", "--app-name=Settings", "Update downloaded",
                       "The newer image is used after a restart."]
                    : ["notify-send", "--app-name=Settings", "--urgency=critical", "Update not downloaded",
                       "Open Settings > About to try again."]);
            updater.finished();
        }
    }
}
