// How the lock screen (lock.qml) checks who is at the keyboard, through PAM,
// as the account that is locked:
//
//   - the password, typed and sent with Enter (PAM service niwaniwa-lock);
//   - a security key, on Enter with nothing typed (niwaniwa-lock-key);
//   - a fingerprint, at any time while the screen is locked
//     (niwaniwa-lock-fingerprint), beside the password.
//
// The key and the fingerprint work only when Settings > Security chose them
// for the lock screen: niwaniwa-admin then writes their lines into
// /etc/pam.d/niwaniwa-auth-lock and niwaniwa-auth-lock-fingerprint, which the
// two services include, and each service ends in pam_deny. This file reads
// the same choice (lock= in /etc/niwaniwa/auth) only to word its hints and
// to know whether to start the fingerprint reader.
//
// succeeded() is emitted when, and only when, PAM reports success. Every
// other outcome, an error or a crash of PAM's helper included, keeps the
// screen locked and says what went wrong.

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam

Scope {
    id: root

    // Where the PAM services are read from.
    property string pamDirectory: "/etc/pam.d"
    // The fingerprint reader runs while this is true.
    property bool active: false

    // The ways Settings chose for the lock screen besides the password:
    // "none", or fingerprint and key, comma-separated.
    property string methods: "none"
    readonly property bool fingerprint: methods.split(",").indexOf("fingerprint") >= 0
    readonly property bool key: methods.split(",").indexOf("key") >= 0

    // The last thing the password or key check said, and whether it was an
    // error.
    property string message: ""
    property bool messageIsError: false
    // What the fingerprint reader last said.
    property string fingerprintMessage: ""
    // True while a password or key check runs.
    readonly property bool busy: password.active
    // True while that check waits for an answer the person still has to
    // type (a security key's PIN, say), and whether the answer may show.
    property bool awaitingAnswer: false
    property bool answerVisible: false

    readonly property string placeholder: awaitingAnswer ? "Answer"
        : fingerprint && key ? "Password, fingerprint, or Enter for key"
        : key ? "Password, or Enter for security key"
        : fingerprint ? "Password, or fingerprint"
        : "Password"

    // Emitted once PAM has accepted the password, the key or the
    // fingerprint.
    signal succeeded

    // The password typed, held until PAM asks for it.
    property string pending: ""
    property bool done: false
    // Fingerprint checks that ended within a few seconds of starting, in a
    // row: a reader that is missing or has no finger enrolled ends at once,
    // and is then left alone.
    property int quickFingerprintEnds: 0
    property double fingerprintStarted: 0
    // Fingerprint checks that ran out of tries (three wrong fingers each).
    // After three of them the reader stops until the next lock and only the
    // password, or a key, unlocks.
    property int fingerprintRunsFailed: 0

    // Enter in the field: starts a check with the text typed, or answers
    // the question the running one asked.
    function submit(text) {
        if (done)
            return;
        if (password.active) {
            if (awaitingAnswer) {
                awaitingAnswer = false;
                password.respond(text);
            }
            return;
        }
        if (text === "" && !key)
            return;
        message = "";
        messageIsError = false;
        pending = text;
        password.config = text === "" ? "niwaniwa-lock-key" : "niwaniwa-lock";
        if (!password.start()) {
            pending = "";
            message = "The password check could not start";
            messageIsError = true;
        }
    }

    function pass() {
        if (done)
            return;
        done = true;
        pending = "";
        if (password.active)
            password.abort();
        if (reader.active)
            reader.abort();
        succeeded();
    }

    function startReader() {
        if (done || !active || !fingerprint || reader.active || quickFingerprintEnds >= 3 || fingerprintRunsFailed >= 3)
            return;
        fingerprintStarted = Date.now();
        if (!reader.start())
            fingerprintMessage = "The fingerprint reader could not start";
    }

    onActiveChanged: active ? startReader() : reader.abort()
    onFingerprintChanged: fingerprint ? startReader() : reader.abort()

    FileView {
        path: "/etc/niwaniwa/auth"
        printErrors: false
        onLoaded: root.methods = (text().match(/^lock=(.*)$/m) ?? [])[1] ?? "none"
    }

    PamContext {
        id: password
        configDirectory: root.pamDirectory

        onPamMessage: {
            if (responseRequired && !responseVisible && root.pending !== "") {
                respond(root.pending);
                root.pending = "";
                return;
            }
            root.message = message;
            root.messageIsError = messageIsError;
            root.awaitingAnswer = responseRequired;
            root.answerVisible = responseVisible;
        }

        onCompleted: result => {
            root.pending = "";
            root.awaitingAnswer = false;
            root.answerVisible = false;
            if (result === PamResult.Success) {
                root.pass();
                return;
            }
            root.message = result === PamResult.Failed ? (config === "niwaniwa-lock" ? "Wrong password" : "Not unlocked")
                : result === PamResult.MaxTries ? "Too many tries"
                : "The check failed (" + PamResult.toString(result) + ")";
            root.messageIsError = true;
        }
    }

    PamContext {
        id: reader
        config: "niwaniwa-lock-fingerprint"
        configDirectory: root.pamDirectory

        onPamMessage: root.fingerprintMessage = message

        onCompleted: result => root.readerEnded(result, Date.now() - root.fingerprintStarted)
    }

    // A fingerprint check ended with result, after milliseconds: unlocks on
    // success, else tries again unless the reader is missing or has had too
    // many wrong fingers.
    function readerEnded(result, milliseconds) {
        if (result === PamResult.Success) {
            pass();
            return;
        }
        quickFingerprintEnds = milliseconds < 3000 ? quickFingerprintEnds + 1 : 0;
        if (result === PamResult.MaxTries)
            fingerprintRunsFailed++;
        if (fingerprintRunsFailed >= 3)
            fingerprintMessage = "Too many wrong fingers; type the password";
        else if (quickFingerprintEnds >= 3)
            fingerprintMessage = "No fingerprint reader to use";
        retry.restart();
    }

    Timer {
        id: retry
        interval: 1500
        onTriggered: root.startReader()
    }
}
