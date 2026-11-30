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
// When Settings > Security lets the login screen take a fingerprint or a
// security key (login= in /etc/niwaniwa/auth), Enter with no password typed
// asks for those: the screen leaves a one-attempt mark for
// niwaniwa-auth-quick in /run/niwaniwa-greeter, which PAM checks. With a
// password typed they are not asked, so the password never waits on them.
//
// Keys: Enter logs in, F2 picks the next user, F3 the next session, F4
// switches between the list of users and typing a user name (for an account
// not in the list, or when there is none).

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
    property bool usersLoaded: false
    // True while the user name is typed instead of picked from the list.
    property bool otherUser: false
    property string otherName: ""

    property string message: ""
    property bool messageIsError: false
    // The quick ways to log in Settings chose for this screen: "none", or
    // fingerprint and key, comma-separated.
    property string quickMethods: "none"
    readonly property bool quick: quickMethods !== "none" && quickMethods !== ""

    // The password typed, held until greetd asks for it.
    property string pendingPassword: ""
    // True while greetd waits for an answer the person still has to type.
    property bool awaitingAnswer: false
    property bool answerVisible: false

    readonly property var user: users[userIndex] ?? ({ name: "", label: "" })
    readonly property var session: sessions[sessionIndex] ?? ({ name: "Niwaniwa", command: "niwaniwa-session" })
    // The account to log in to: the one picked, or the name typed.
    readonly property string loginName: otherUser ? otherName.trim() : user.name

    // A remembered user not in the list (or an empty list) is typed in.
    function pickRemembered() {
        const u = users.findIndex(x => x.name === lastUser);
        if (u >= 0) {
            userIndex = u;
            otherUser = false;
        } else if (usersLoaded && (users.length === 0 || lastUser !== "")) {
            otherUser = true;
            otherName = lastUser;
        }
        focusWanted();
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
            if (loginName === "")
                return;
            message = "";
            pendingPassword = text;
            mark.command = text === "" && quick
                ? ["sh", "-c", "printf '%s' \"$1\" > /run/niwaniwa-greeter/quick", "sh", loginName]
                : ["rm", "-f", "/run/niwaniwa-greeter/quick"];
            mark.running = true;
        } else if (awaitingAnswer) {
            awaitingAnswer = false;
            Greetd.respond(text);
        }
    }

    // Asks the primary screen to put the typing where it belongs now.
    signal focusWanted

    function toggleOtherUser() {
        otherUser = !otherUser || users.length === 0;
        focusWanted();
    }

    // F2 next user, F3 next session, F4 list or typed name.
    function handleKey(event) {
        if (event.key === Qt.Key_F2 && users.length > 0) {
            otherUser = false;
            userIndex = (userIndex + 1) % users.length;
        } else if (event.key === Qt.Key_F3 && sessions.length > 0) {
            sessionIndex = (sessionIndex + 1) % sessions.length;
        } else if (event.key === Qt.Key_F4) {
            toggleOtherUser();
        } else {
            return;
        }
        event.accepted = true;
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
                root.usersLoaded = true;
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

    // Leaves or removes the mark, then starts the login.
    Process {
        id: mark
        onExited: Greetd.createSession(root.loginName)
    }

    FileView {
        path: "/etc/niwaniwa/auth"
        printErrors: false
        onLoaded: root.quickMethods = (text().match(/^login=(.*)$/m) ?? [])[1] ?? "none"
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
            root.loginName, root.session.name, root.stateFile]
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
                    font { family: Theme.font; pixelSize: 64; bold: true }
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.bottomMargin: 24
                    text: Qt.formatDate(clock.date, "dddd d MMMM")
                    color: Theme.muted
                    font { family: Theme.font; pixelSize: Theme.fontSizeHeading }
                }

                Chooser {
                    visible: !root.otherUser
                    label: root.user.label
                    count: root.users.length
                    onNext: root.userIndex = (root.userIndex + 1) % root.users.length
                }

                Field {
                    id: userName
                    visible: root.otherUser
                    placeholder: "User name"
                    text: root.otherName
                    onTextEdited: root.otherName = text
                    onAccepted: password.takeFocus()
                    onTabPressed: password.takeFocus()
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    visible: root.users.length > 0
                    text: root.otherUser ? "[ choose from the list ]" : "[ another user ]"
                    color: otherArea.containsMouse ? Theme.accent : Theme.muted
                    font { family: Theme.font; pixelSize: Theme.fontSize }

                    MouseArea {
                        id: otherArea
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: root.toggleOtherUser()
                    }
                }

                Field {
                    id: password
                    placeholder: root.awaitingAnswer ? "Answer"
                        : !root.quick ? "Password"
                        : root.quickMethods === "fingerprint" ? "Password, or Enter for fingerprint"
                        : root.quickMethods === "key" ? "Password, or Enter for security key"
                        : "Password, or Enter for fingerprint or key"
                    secret: !root.answerVisible
                    inputEnabled: Greetd.state === GreetdState.Inactive || root.awaitingAnswer
                    onAccepted: {
                        root.submit(text);
                        text = "";
                    }
                    onTabPressed: if (root.otherUser) userName.takeFocus()
                }

                // The primary screen's typing goes to the user name while it
                // is typed and is empty, else to the password.
                Connections {
                    target: root
                    enabled: window.primary
                    function onFocusWanted() {
                        if (root.otherUser && root.otherName === "")
                            userName.takeFocus();
                        else
                            password.takeFocus();
                    }
                }
                Component.onCompleted: if (window.primary) root.focusWanted()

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
                        { label: "restart", command: ["systemctl", "reboot"] },
                        { label: "power off", command: ["systemctl", "poweroff"] },
                    ]

                    Text {
                        required property var modelData
                        text: "[ " + modelData.label + " ]"
                        color: area.containsMouse ? Theme.accent : Theme.muted
                        font { family: Theme.font; pixelSize: Theme.fontSize }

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

    // A line to type in, in a thin frame with a block cursor and a grey hint
    // while it is empty. F2, F3 and F4 go to handleKey; Tab is passed on as
    // tabPressed.
    component Field: Rectangle {
        id: field

        property string placeholder
        property bool secret: false
        property alias text: input.text
        property alias inputEnabled: input.enabled
        signal accepted
        signal textEdited
        signal tabPressed

        function takeFocus() {
            input.forceActiveFocus();
        }

        Layout.fillWidth: true
        implicitHeight: 40
        color: "transparent"
        border.width: 1
        border.color: input.activeFocus ? Theme.accent : Theme.line

        TextInput {
            id: input
            anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
            verticalAlignment: TextInput.AlignVCenter
            echoMode: field.secret ? TextInput.Password : TextInput.Normal
            passwordCharacter: "*"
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
                font: input.font
                text: "M"
            }
            onAccepted: field.accepted()
            onTextEdited: field.textEdited()
            Keys.onTabPressed: event => { field.tabPressed(); event.accepted = true; }
            Keys.onBacktabPressed: event => { field.tabPressed(); event.accepted = true; }
            Keys.onPressed: event => root.handleKey(event)

            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: input.text === ""
                leftPadding: cell.advanceWidth + 2
                text: field.placeholder
                color: Theme.muted
                font: input.font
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
            font { family: Theme.font; pixelSize: chooser.small ? Theme.fontSize : Theme.fontSizeTitle; bold: !chooser.small }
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
