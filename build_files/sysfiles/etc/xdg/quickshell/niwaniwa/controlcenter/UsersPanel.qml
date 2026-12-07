// Users: this account's name as shown on the login screen, its picture and
// its password. The name and picture go to AccountsService over D-Bus
// (busctl), which keeps them for the whole system; the password is changed
// with passwd in a terminal, where it is typed.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "../tui"
import QtQuick.Dialogs
import Quickshell
import Quickshell.Io
import ".."

Panel {
    id: panel
    title: "Users"

    // AccountsService's properties for this account, as busctl gives them.
    property var account: ({})
    readonly property string userName: Quickshell.env("USER") ?? ""

    // Runs busctl on this account's AccountsService object; the object path
    // takes the account's number, which id gives.
    function busctl(args) {
        return ["sh", "-c", "exec busctl --system --json=short call org.freedesktop.Accounts "
            + "\"/org/freedesktop/Accounts/User$(id -u)\" \"$@\"", "sh", ...args];
    }

    function load() {
        read.running = true;
    }

    Component.onCompleted: load()

    Process {
        id: read
        command: panel.busctl(["org.freedesktop.DBus.Properties", "GetAll", "s", "org.freedesktop.Accounts.User"])
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const props = JSON.parse(text).data[0];
                    const plain = {};
                    for (const key in props)
                        plain[key] = props[key].data;
                    panel.account = plain;
                } catch (e) {
                    panel.account = {};
                }
            }
        }
    }

    Command {
        id: change
        onDone: panel.load()
    }

    function set(method, value) {
        change.run(busctl(["org.freedesktop.Accounts.User", method, "s", value]));
    }

    FileDialog {
        id: picker
        title: "Choose a picture"
        nameFilters: ["Pictures (*.png *.jpg *.jpeg *.webp)"]
        currentFolder: "file://" + Quickshell.env("HOME") + "/Pictures"
        onAccepted: panel.set("SetIconFile", decodeURIComponent(String(selectedFile).replace(/^file:\/\//, "")))
    }

    Group {
        title: panel.userName
        description: change.error !== "" ? change.error
            : panel.account.AccountType === 1 ? "Administrator: may install software and change the system."
                                              : "Standard account."

        Option {
            label: "Picture"
            RowLayout {
                spacing: 12
                Rectangle {
                    implicitWidth: 56
                    implicitHeight: 56
                    color: Theme.background
                    border.width: 1
                    border.color: Theme.line
                    clip: true
                    Image {
                        anchors { fill: parent; margins: 1 }
                        source: panel.account.IconFile ? "file://" + panel.account.IconFile : ""
                        fillMode: Image.PreserveAspectCrop
                        cache: false
                        sourceSize: Qt.size(112, 112)
                    }
                }
                Button {
                    text: "Choose…"
                    onClicked: picker.open()
                }
                Button {
                    text: "Remove"
                    onClicked: panel.set("SetIconFile", "")
                }
            }
        }

        Option {
            label: "Name"
            description: "Shown on the login screen."
            RowLayout {
                spacing: 8
                TextField {
                    id: realName
                    implicitWidth: 220
                    text: panel.account.RealName ?? ""
                    onAccepted: if (text.trim() !== "") panel.set("SetRealName", text.trim())
                }
                Button {
                    text: "Save"
                    enabled: realName.text.trim() !== "" && realName.text !== (panel.account.RealName ?? "")
                    onClicked: panel.set("SetRealName", realName.text.trim())
                }
            }
        }

        Option {
            label: "Password"
            description: "Changed in a terminal, which asks for the current one first."
            Button {
                text: "Change…"
                onClicked: Quickshell.execDetached(["kitty", "--title", "Change password", "sh", "-c",
                    "passwd; printf '\\nPress Enter to close.'; read _"])
            }
        }
    }

    Item { Layout.preferredHeight: 12 }
}
