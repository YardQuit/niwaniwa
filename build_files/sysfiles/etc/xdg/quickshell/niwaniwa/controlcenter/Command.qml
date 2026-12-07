// Runs the commands a Settings panel uses to change something, one at a time
// and in the order asked: run() while one is running waits its turn instead
// of being lost. When a command fails, error holds a sentence a person can
// read: what the command printed, without a program's own prefix, or, for a
// polkit refusal, what went wrong in plain words.
//
//     Command {
//         id: rename
//         onDone: ok => panel.load()
//     }
//     Button { onClicked: rename.run(["hostnamectl", "set-hostname", name]) }
//     Text { text: rename.error }

import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: action

    // True from run() until the last waiting command has finished.
    readonly property bool busy: started || queue.length > 0
    // Why the last command failed, or "" after a success and while one runs.
    property string error: ""
    // Emitted after each command, with ok false when it failed.
    signal done(bool ok)

    property var queue: []
    // Set from the start of a command to its exit. Process.running turns
    // true only once the program has started, so a run() just after another
    // would see it false and replace the command not yet started.
    property bool started: false
    property string stderrText: ""

    // Runs command (a list: program, then its arguments) now, or after the
    // commands already waiting.
    function run(command) {
        queue = [...queue, command];
        if (!started)
            next();
    }

    // Turns what a failed command printed into the sentence error shows.
    function explain(text, exitCode) {
        if (/No authentication agent|Interactive authentication required/.test(text))
            return "No password agent is running, so the administrator's password could not be asked for. "
                + "Log out and in again to start it.";
        if (/Not authorized|Access denied|Request dismissed/i.test(text) || exitCode === 126)
            return "The administrator's password was not given, so nothing was changed.";
        const line = text.split("\n").map(l => l.trim()).find(l => l !== "") ?? "";
        const plain = line.replace(/^(niwaniwa-[a-z-]+|Error executing command as another user): /, "");
        return plain !== "" ? plain : "It failed (exit code " + exitCode + ").";
    }

    function next() {
        if (queue.length === 0)
            return;
        error = "";
        stderrText = "";
        proc.command = queue[0];
        queue = queue.slice(1);
        started = true;
        proc.running = true;
    }

    Process {
        id: proc
        stderr: StdioCollector {
            onStreamFinished: action.stderrText = text
        }
        onExited: exitCode => {
            const ok = exitCode === 0;
            action.started = false;
            action.error = ok ? "" : action.explain(action.stderrText, exitCode);
            action.done(ok);
            action.next();
        }
    }
}
