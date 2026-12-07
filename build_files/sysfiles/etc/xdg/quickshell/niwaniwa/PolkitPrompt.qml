// The password prompt for polkit: when Settings, pkexec or any other program
// asks polkit for an administrator, this asks for the password in the
// theme's colours and font, over the screen Hyprland has focused.
//
// polkit.qml runs it as the polkit agent of the login session
// (QuickShell's PolkitAgent); there is no other agent. Requests come one at
// a time, in the order they arrive. A wrong password leaves the prompt open
// for another try; Escape or Cancel refuses the request.
//
// The window is on the overlay layer and takes the keyboard for itself, so
// nothing else sees what is typed while it is open.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "tui"
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.Polkit
import Quickshell.Wayland

Scope {
    id: root

    readonly property AuthFlow flow: agent.flow
    // A password was sent for this request and identity. QuickShell also
    // marks the flow failed when another identity is chosen, before anything
    // was typed.
    property bool attempted: false

    // Sends what was typed and empties the field, so that the password is not
    // kept on screen or in memory longer than needed.
    function submit(field) {
        if (!flow || !flow.isResponseRequired)
            return;
        const typed = field.text;
        field.text = "";
        attempted = true;
        flow.submit(typed);
    }

    function cancel() {
        if (flow)
            flow.cancelAuthenticationRequest();
    }

    // Who the password is asked for: "Name (name)", or the name alone.
    function identityLabel(identity) {
        if (!identity)
            return "";
        const name = identity.string;
        const full = identity.displayName;
        return full && full !== name ? full + " (" + name + ")" : name;
    }

    // QuickShell logs it when the registration fails (another agent holds
    // the session, or the shell runs outside a login session).
    PolkitAgent {
        id: agent
        onAuthenticationRequestStarted: root.attempted = false
    }

    LazyLoader {
        active: agent.isActive

        PanelWindow {
            id: window

            screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            WlrLayershell.namespace: "niwaniwa-polkit"
            color: Qt.rgba(Theme.background.r, Theme.background.g, Theme.background.b, 0.7)

            // Also while PAM is still busy and the field takes no keys.
            Shortcut {
                sequence: "Escape"
                onActivated: root.cancel()
            }

            Connections {
                target: root.flow
                function onIsResponseRequiredChanged() {
                    if (root.flow.isResponseRequired)
                        field.takeFocus();
                }
            }

            Rectangle {
                anchors.centerIn: parent
                width: 460
                height: content.implicitHeight + 48
                color: Theme.background
                border.width: 1
                border.color: Theme.line

                ThemedRoot {
                    padding: 24

                    contentItem: ColumnLayout {
                        id: content
                        spacing: 14

                        Label {
                            Layout.fillWidth: true
                            text: "A password is needed"
                            font.bold: true
                            font.pixelSize: Theme.fontSizeHeading
                            color: Theme.accent
                            wrapMode: Text.Wrap
                        }

                        // The message comes from the action's polkit policy.
                        Label {
                            Layout.fillWidth: true
                            text: root.flow?.message ?? ""
                            textFormat: Text.PlainText
                            wrapMode: Text.Wrap
                        }

                        Label {
                            Layout.fillWidth: true
                            text: root.flow?.actionId ?? ""
                            textFormat: Text.PlainText
                            color: Theme.muted
                            font.pixelSize: Theme.fontSizeSmall
                            wrapMode: Text.WrapAnywhere
                        }

                        Label {
                            Layout.fillWidth: true
                            visible: (root.flow?.identities.length ?? 0) <= 1
                            text: "As " + root.identityLabel(root.flow?.selectedIdentity)
                            textFormat: Text.PlainText
                            color: Theme.muted
                        }

                        // Any of the administrators may answer; the password
                        // asked is the one chosen here.
                        ComboBox {
                            Layout.fillWidth: true
                            visible: (root.flow?.identities.length ?? 0) > 1
                            model: (root.flow?.identities ?? []).map(i => root.identityLabel(i))
                            currentIndex: root.flow?.identities.indexOf(root.flow.selectedIdentity) ?? -1
                            onActivated: i => {
                                field.text = "";
                                root.attempted = false;
                                root.flow.selectedIdentity = root.flow.identities[i];
                            }
                        }

                        LoginField {
                            id: field
                            placeholder: (root.flow?.inputPrompt ?? "").replace(/:\s*$/, "") || "Password"
                            secret: !(root.flow?.responseVisible ?? false)
                            inputEnabled: root.flow?.isResponseRequired ?? false
                            onAccepted: root.submit(field)
                            Component.onCompleted: takeFocus()
                        }

                        Label {
                            Layout.fillWidth: true
                            visible: text !== ""
                            readonly property bool wrong: root.attempted && (root.flow?.failed ?? false)
                            text: root.flow?.supplementaryMessage || (wrong ? "That password was not right. Try again." : "")
                            textFormat: Text.PlainText
                            color: root.flow?.supplementaryIsError || (wrong && !root.flow?.supplementaryMessage)
                                ? Theme.urgent : Theme.muted
                            wrapMode: Text.Wrap
                        }

                        RowLayout {
                            Layout.alignment: Qt.AlignRight
                            spacing: 8

                            Button {
                                text: "Cancel"
                                onClicked: root.cancel()
                            }
                            Button {
                                text: "Authenticate"
                                highlighted: true
                                enabled: root.flow?.isResponseRequired ?? false
                                onClicked: root.submit(field)
                            }
                        }
                    }
                }
            }
        }
    }
}
