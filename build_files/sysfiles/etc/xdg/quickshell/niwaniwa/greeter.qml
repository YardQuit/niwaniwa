// Niwaniwa's login screen, run by greetd (see /etc/greetd/config.toml).
//
// greetd runs niwaniwa-greeter, which starts Hyprland with
// /usr/share/niwaniwa/greeter/hyprland.lua, which runs this file with "qs -p",
// all as the unprivileged greetd account. The password
// goes to greetd, which checks it with PAM; this screen never sees whether a
// password is right except through greetd's answer.
//
// The colours are the image's default theme, through Theme.qml. The last user
// and session chosen are kept in /var/cache/niwaniwa-greeter/last.
//
// Keys: Enter logs in, F2 picks the next user, F3 the next session.

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Greetd
import Quickshell.Wayland

ShellRoot {
    id: root

    readonly property string stateFile: "/var/cache/niwaniwa-greeter/last"

    // { name, label } for each account a person logs in to.
    property var users: []
    // { name, command } for each session in /usr/share/wayland-sessions.
    property var sessions: []
    property int userIndex: 0
    property int sessionIndex: 0
    property string lastUser: ""
    property string lastSession: "Niwaniwa"

    property string message: ""
    property bool messageIsError: false
    // The password typed, held until greetd asks for it.
    property string pendingPassword: ""
    // True while greetd waits for an answer the person still has to type.
    property bool awaitingAnswer: false
    property bool answerVisible: false

    readonly property var user: users[userIndex] ?? ({ name: "", label: "" })
    readonly property var session: sessions[sessionIndex] ?? ({ name: "Niwaniwa", command: "niwaniwa-session" })

    function pickRemembered() {
        const u = users.findIndex(x => x.name === lastUser);
        if (u >= 0)
            userIndex = u;
        const s = sessions.findIndex(x => x.name === lastSession);
        if (s >= 0)
            sessionIndex = s;
    }

    // Turns a desktop file's Exec line into a command list, dropping the
    // field codes (%f, %U and so on) a session never uses.
    function splitExec(exec) {
        return exec.split(/\s+/).filter(word => word !== "" && !/^%[a-zA-Z]$/.test(word));
    }

    function submit(text) {
        if (Greetd.state === GreetdState.Inactive) {
            if (user.name === "")
                return;
            message = "";
            pendingPassword = text;
            Greetd.createSession(user.name);
        } else if (awaitingAnswer) {
            awaitingAnswer = false;
            Greetd.respond(text);
        }
    }

    Process {
        running: true
        command: ["getent", "passwd"]
        stdout: StdioCollector {
            onStreamFinished: {
                const found = [];
                for (const line of text.split("\n")) {
                    const f = line.split(":");
                    const uid = Number(f[2]);
                    if (f.length < 7 || uid < 1000 || uid >= 60000 || /(nologin|false)$/.test(f[6]))
                        continue;
                    found.push({ name: f[0], label: f[4].split(",")[0] || f[0] });
                }
                root.users = found;
                root.pickRemembered();
            }
        }
    }

    Process {
        running: true
        command: ["sh", "-c", "for f in /usr/share/wayland-sessions/*.desktop; do "
            + "n=$(sed -n 's/^Name=//p' \"$f\" | head -n 1); e=$(sed -n 's/^Exec=//p' \"$f\" | head -n 1); "
            + "[ -n \"$n\" ] && [ -n \"$e\" ] && printf '%s\\t%s\\n' \"$n\" \"$e\"; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                const found = [];
                for (const line of text.split("\n")) {
                    const tab = line.indexOf("\t");
                    if (tab > 0)
                        found.push({ name: line.slice(0, tab), command: line.slice(tab + 1) });
                }
                found.sort((a, b) => a.name === "Niwaniwa" ? -1 : b.name === "Niwaniwa" ? 1 : a.name.localeCompare(b.name));
                root.sessions = found;
                root.pickRemembered();
            }
        }
    }

    FileView {
        path: root.stateFile
        onLoaded: {
            const lines = text().split("\n");
            root.lastUser = lines[0] ?? "";
            root.lastSession = lines[1] || "Niwaniwa";
            root.pickRemembered();
        }
    }

    Process {
        id: remember
        command: ["sh", "-c", "printf '%s\\n%s\\n' \"$1\" \"$2\" > \"$3\"", "sh",
            root.user.name, root.session.name, root.stateFile]
    }

    Connections {
        target: Greetd

        function onAuthMessage(text, error, responseRequired, echoResponse) {
            if (responseRequired && !echoResponse && root.pendingPassword !== "") {
                Greetd.respond(root.pendingPassword);
                root.pendingPassword = "";
                return;
            }
            root.message = text;
            root.messageIsError = error;
            root.awaitingAnswer = responseRequired;
            root.answerVisible = echoResponse;
        }

        function onAuthFailure(text) {
            root.pendingPassword = "";
            root.awaitingAnswer = false;
            root.answerVisible = false;
            root.message = text || "Login failed";
            root.messageIsError = true;
        }

        function onReadyToLaunch() {
            remember.running = true;
            Greetd.launch(root.splitExec(root.session.command));
        }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: window

            required property var modelData
            readonly property bool primary: modelData === Quickshell.screens[0]

            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: primary ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            color: Theme.background

            SystemClock {
                id: clock
                precision: SystemClock.Minutes
            }

            ColumnLayout {
                visible: window.primary
                anchors.centerIn: parent
                spacing: 14
                width: 360

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: Qt.formatTime(clock.date, "HH:mm")
                    color: Theme.foreground
                    font { family: Theme.font; pixelSize: 64 }
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.bottomMargin: 24
                    text: Qt.formatDate(clock.date, "dddd d MMMM")
                    color: Theme.muted
                    font { family: Theme.font; pixelSize: Theme.fontSize + 2 }
                }

                Chooser {
                    label: root.user.label
                    count: root.users.length
                    onNext: root.userIndex = (root.userIndex + 1) % root.users.length
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 40
                    radius: 8
                    color: Theme.surface
                    border.color: password.activeFocus ? Theme.accent : "transparent"

                    TextInput {
                        id: password
                        anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                        verticalAlignment: TextInput.AlignVCenter
                        focus: window.primary
                        echoMode: root.answerVisible ? TextInput.Normal : TextInput.Password
                        passwordCharacter: "•"
                        color: Theme.foreground
                        font { family: Theme.font; pixelSize: Theme.fontSize + 2 }
                        enabled: Greetd.state === GreetdState.Inactive || root.awaitingAnswer

                        onAccepted: {
                            root.submit(text);
                            text = "";
                        }
                        Keys.onPressed: event => {
                            if (event.key === Qt.Key_F2 && root.users.length > 0) {
                                root.userIndex = (root.userIndex + 1) % root.users.length;
                                event.accepted = true;
                            } else if (event.key === Qt.Key_F3 && root.sessions.length > 0) {
                                root.sessionIndex = (root.sessionIndex + 1) % root.sessions.length;
                                event.accepted = true;
                            }
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: password.text === ""
                            text: root.awaitingAnswer ? "Answer" : "Password"
                            color: Theme.muted
                            font: password.font
                        }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    visible: root.message !== ""
                    text: root.message
                    wrapMode: Text.Wrap
                    horizontalAlignment: Text.AlignHCenter
                    color: root.messageIsError ? Theme.urgent : Theme.foreground
                    font { family: Theme.font; pixelSize: Theme.fontSize }
                }

                Chooser {
                    Layout.topMargin: 12
                    label: root.session.name
                    count: root.sessions.length
                    small: true
                    onNext: root.sessionIndex = (root.sessionIndex + 1) % root.sessions.length
                }
            }

            Row {
                visible: window.primary
                anchors { right: parent.right; bottom: parent.bottom; margins: 20 }
                spacing: 18

                Repeater {
                    model: [
                        { icon: "\uf2f9", command: ["systemctl", "reboot"] },
                        { icon: "\uf011", command: ["systemctl", "poweroff"] },
                    ]

                    Text {
                        required property var modelData
                        text: modelData.icon
                        color: area.containsMouse ? Theme.accent : Theme.muted
                        font { family: "Font Awesome 7 Free"; weight: Font.Black; pixelSize: 20 }

                        MouseArea {
                            id: area
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: Quickshell.execDetached(parent.modelData.command)
                        }
                    }
                }
            }
        }
    }

    // A line showing one choice (a user or a session); a click, or the arrow,
    // moves to the next one when there is more than one.
    component Chooser: Item {
        id: chooser

        property string label
        property int count
        property bool small: false
        signal next

        Layout.fillWidth: true
        implicitHeight: text.implicitHeight

        Text {
            id: text
            anchors.horizontalCenter: parent.horizontalCenter
            text: chooser.label + (chooser.count > 1 ? "  ›" : "")
            color: chooserArea.containsMouse && chooser.count > 1 ? Theme.accent
                : chooser.small ? Theme.muted : Theme.foreground
            font { family: Theme.font; pixelSize: chooser.small ? Theme.fontSize : Theme.fontSize + 6 }
        }

        MouseArea {
            id: chooserArea
            anchors.fill: text
            hoverEnabled: true
            enabled: chooser.count > 1
            onClicked: chooser.next()
        }
    }
}
