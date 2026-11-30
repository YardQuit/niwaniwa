// Security: fingerprints (enrolled per finger with fprintd), security keys
// (registered with pamu2fcfg), and where each may be used instead of the
// password: the login screen, sudo and the lock screen. Keys and the
// choices are system files, changed through niwaniwa-admin with an
// administrator's password; fingerprints are fprintd's own.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "../tui"
import Quickshell
import Quickshell.Io
import ".."

Panel {
    id: panel
    title: "Security"

    readonly property string user: Quickshell.env("USER") ?? ""
    readonly property string admin: "/usr/libexec/niwaniwa-admin"
    readonly property string origin: "pam://niwaniwa"
    readonly property var fingers: [
        "right-index-finger", "left-index-finger", "right-thumb", "left-thumb", "right-middle-finger",
        "left-middle-finger", "right-ring-finger", "left-ring-finger", "right-little-finger", "left-little-finger",
    ]

    property bool hasReader: false
    property var enrolled: []
    property string enrollMessage: ""
    property int enrollStages: 0
    property string keyMessage: ""
    // From /etc/niwaniwa/auth: { login, sudo, lock } each "none" or a list.
    property var choices: ({ login: "none", sudo: "none", lock: "none" })
    property var keys: []

    function fingerLabel(name) {
        return name.replace(/-/g, " ").replace(/^./, c => c.toUpperCase());
    }

    function listFingers() {
        fingerList.running = true;
    }

    Component.onCompleted: listFingers()

    Process {
        id: fingerList
        command: ["fprintd-list", panel.user]
        stdout: StdioCollector {
            onStreamFinished: {
                panel.hasReader = !/No devices available/.test(text) && /found [1-9]/i.test(text);
                panel.enrolled = (text.match(/#\d+: \S+/g) ?? []).map(m => m.replace(/^#\d+: /, ""));
            }
        }
    }

    Process {
        id: fingerDelete
        onExited: panel.listFingers()
    }

    // fprintd-enroll prints one result line per touch.
    Process {
        id: enroll
        property string finger
        command: ["fprintd-enroll", "-f", finger, panel.user]
        onStarted: {
            panel.enrollStages = 0;
            panel.enrollMessage = "Touch the reader with your " + panel.fingerLabel(finger).toLowerCase() + ".";
        }
        stdout: SplitParser {
            onRead: line => {
                const result = (line.match(/Enroll result: (\S+)/) ?? [])[1];
                switch (result) {
                case undefined: return;
                case "enroll-stage-passed":
                    panel.enrollStages += 1;
                    panel.enrollMessage = "Good. Lift the finger and touch again (" + panel.enrollStages + ").";
                    return;
                case "enroll-completed": panel.enrollMessage = "Fingerprint saved."; return;
                case "enroll-retry-scan": panel.enrollMessage = "Try again."; return;
                case "enroll-swipe-too-short": panel.enrollMessage = "Too short, try again."; return;
                case "enroll-finger-not-centered": panel.enrollMessage = "Put the finger in the middle."; return;
                case "enroll-remove-and-retry": panel.enrollMessage = "Lift the finger and try again."; return;
                case "enroll-duplicate": panel.enrollMessage = "That finger is saved already."; return;
                case "enroll-data-full": panel.enrollMessage = "The reader has no room for more fingerprints."; return;
                default: panel.enrollMessage = "Enrolling failed (" + result + ").";
                }
            }
        }
        onExited: code => {
            if (code !== 0 && panel.enrollMessage.indexOf("saved") < 0 && panel.enrollMessage.indexOf("failed") < 0)
                panel.enrollMessage = "Enrolling stopped.";
            panel.listFingers();
        }
    }

    FileView {
        path: "/etc/niwaniwa/auth"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const c = { login: "none", sudo: "none", lock: "none" };
            for (const line of text().split("\n")) {
                const m = line.match(/^(login|sudo|lock)=(.*)$/);
                if (m)
                    c[m[1]] = m[2];
            }
            panel.choices = c;
        }
    }

    FileView {
        path: "/etc/niwaniwa/u2f_keys"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const line = text().split("\n").find(l => l.split(":")[0] === panel.user);
            panel.keys = line ? line.split(":").slice(1) : [];
        }
        onLoadFailed: panel.keys = []
    }

    // pamu2fcfg waits for a touch, then prints ":handle,key,type,flags".
    Process {
        id: register
        command: ["pamu2fcfg", "-n", "-o", panel.origin, "-i", panel.origin]
        onStarted: panel.keyMessage = "Touch the security key when it blinks."
        stdout: StdioCollector {
            onStreamFinished: {
                const credential = text.trim().replace(/^:/, "");
                if (credential === "") {
                    panel.keyMessage = "No key was touched, or none is plugged in.";
                    return;
                }
                panel.keyMessage = "";
                adminRun.command = ["pkexec", panel.admin, "key-add", credential];
                adminRun.running = true;
            }
        }
    }

    Process {
        id: adminRun
        stderr: StdioCollector {
            onStreamFinished: if (text.trim() !== "") panel.keyMessage = text.trim().replace(/^niwaniwa-admin: /, "")
        }
    }

    function setChoice(service, method, on) {
        const now = choices[service] === "none" ? [] : choices[service].split(",");
        const next = on ? [...new Set([...now, method])] : now.filter(m => m !== method);
        adminRun.command = ["pkexec", admin, "auth", service, next.length === 0 ? "none" : next.join(",")];
        adminRun.running = true;
    }

    Group {
        title: "Fingerprints"
        description: panel.hasReader ? "" : "No fingerprint reader found."

        Repeater {
            model: panel.enrolled

            Option {
                id: finger
                required property string modelData
                label: panel.fingerLabel(modelData)
                Button {
                    text: "Delete"
                    onClicked: {
                        fingerDelete.command = ["fprintd-delete", panel.user, "-f", finger.modelData];
                        fingerDelete.running = true;
                    }
                }
            }
        }

        Option {
            visible: panel.hasReader
            label: "Add a fingerprint"
            description: panel.enrollMessage
            RowLayout {
                spacing: 8
                ComboBox {
                    id: newFinger
                    readonly property var free: panel.fingers.filter(f => !panel.enrolled.includes(f))
                    implicitWidth: 200
                    model: free.map(f => panel.fingerLabel(f))
                    enabled: !enroll.running
                }
                Button {
                    text: enroll.running ? "Stop" : "Add"
                    enabled: enroll.running || newFinger.free.length > 0
                    onClicked: {
                        if (enroll.running) {
                            enroll.signal(15);
                        } else {
                            enroll.finger = newFinger.free[newFinger.currentIndex];
                            enroll.running = true;
                        }
                    }
                }
            }
        }
    }

    Group {
        title: "Security keys"
        description: "A FIDO2 or U2F key (YubiKey, Nitrokey, SoloKey): touch it instead of typing the password."

        Repeater {
            model: panel.keys

            Option {
                id: key
                required property int index
                label: "Key " + (index + 1)
                Button {
                    text: "Remove"
                    onClicked: {
                        adminRun.command = ["pkexec", panel.admin, "key-remove", String(key.index + 1)];
                        adminRun.running = true;
                    }
                }
            }
        }

        Option {
            label: "Add a key"
            description: panel.keyMessage !== "" ? panel.keyMessage : "Plug the key in first. Asks for an administrator's password."
            Button {
                text: "Add"
                enabled: !register.running && !adminRun.running && panel.keys.length < 10
                onClicked: register.running = true
            }
        }
    }

    Group {
        title: "Where they are used"
        description: "Besides the password, which always works. On the login screen, press Enter with no password "
            + "to use them. Changes ask for an administrator's password."

        Repeater {
            model: [
                { service: "login", label: "Login screen" },
                { service: "sudo", label: "sudo in a terminal" },
                { service: "lock", label: "Lock screen" },
            ]

            Option {
                id: place
                required property var modelData
                readonly property string methods: panel.choices[modelData.service] ?? "none"
                label: modelData.label
                RowLayout {
                    spacing: 16
                    CheckBox {
                        text: "Fingerprint"
                        enabled: !adminRun.running
                        checked: place.methods.split(",").includes("fingerprint")
                        // Shows the saved choice again until the file changes.
                        onClicked: {
                            panel.setChoice(place.modelData.service, "fingerprint", checked);
                            checked = Qt.binding(() => place.methods.split(",").includes("fingerprint"));
                        }
                    }
                    CheckBox {
                        text: "Security key"
                        enabled: !adminRun.running
                        checked: place.methods.split(",").includes("key")
                        // Shows the saved choice again until the file changes.
                        onClicked: {
                            panel.setChoice(place.modelData.service, "key", checked);
                            checked = Qt.binding(() => place.methods.split(",").includes("key"));
                        }
                    }
                }
            }
        }
    }

    Item { Layout.preferredHeight: 12 }
}
