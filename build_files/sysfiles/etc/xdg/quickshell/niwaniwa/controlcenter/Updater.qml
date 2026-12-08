// Checks for a newer image and downloads it, for About's Updates. It lives
// as long as Settings, not as long as the About panel, so a download goes on
// while another panel is open, and a notification says when it is done.
//
// niwaniwa-update does the work, as root through pkexec, which lets an
// administrator at the computer through without a password. It prints
// "available <version>", "staged <version>" or "none" as its last line, or
// "downloading" for a check while the download unit runs.
//
// The download itself is bootc-fetch-apply-updates.service, which goes on
// when Settings is closed and which the image's timer also starts. When the
// unit is already running, Updater says so and waits for it to end, without
// root, and About then shows what was staged.

pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: updater

    // What niwaniwa-update last found: "available", "staged", "none",
    // "downloading" or "".
    property string found: ""
    // A sentence for About saying what is going on or what was found.
    property string state: ""
    // True while a check or a download runs, or a download started elsewhere
    // is waited for.
    readonly property bool busy: process.running || watching
    // "check" or "download": what runs now, or ran last.
    readonly property string verb: watching ? "download" : process.verb
    // True while a download this Updater did not start is waited for.
    property bool watching: false

    readonly property string unit: "bootc-fetch-apply-updates.service"
    readonly property string downloading: "Downloading… This can take a few minutes."

    Component.onCompleted: unitState.running = true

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
        onStarted: updater.state = verb === "check" ? "Checking…" : updater.downloading
        stdout: StdioCollector {
            onStreamFinished: {
                const words = text.trim().split("\n").pop().split(" ");
                const version = words.slice(1).join(" ");
                updater.found = words[0];
                updater.state = words[0] === "available"
                    ? "A newer image" + (version ? ", version " + version + "," : "") + " is ready to download."
                    : words[0] === "staged" ? "The newer image is downloaded. It is used after a restart."
                    : words[0] === "none" ? "This is the newest image."
                    : words[0] === "downloading" ? updater.downloading : "";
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
            if (updater.found === "downloading")
                unitState.running = true;
        }
    }

    // Asks systemd, without root, whether the download unit runs; while it
    // does, asks again every few seconds, and when it ends, says how.
    Process {
        id: unitState
        command: ["systemctl", "is-active", updater.unit]
        stdout: StdioCollector {
            onStreamFinished: {
                const s = text.trim();
                if (s === "activating" && !process.running) {
                    if (!updater.watching) {
                        updater.watching = true;
                        updater.found = "";
                        updater.state = updater.downloading;
                    }
                    poll.start();
                } else if (updater.watching) {
                    updater.watching = false;
                    updater.state = s === "failed" ? "Could not download the update." : "";
                    updater.finished();
                }
            }
        }
    }

    Timer {
        id: poll
        interval: 3000
        onTriggered: unitState.running = true
    }
}
