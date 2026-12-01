// Niwaniwa's lock screen, started by niwaniwa-lock (Super+Escape, the power
// menu's lock, and hypridle after the idle time or before a suspend).
//
// It locks through the Wayland ext-session-lock protocol, so Hyprland itself
// keeps the session hidden and its input away from every other program until
// this screen unlocks. If it crashes or is killed, the screen stays locked:
// see "If the lock screen crashes" in the README.
//
// LockAuth checks the password, a security key or a fingerprint through PAM;
// the screen unlocks only on its succeeded signal. The look is the login
// screen's (greeter.qml) in the current theme: the time, the date, the
// account's name and a field to type in, on every screen, since the keyboard
// goes to whichever screen Hyprland has focused. What is typed is shared
// between them.

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

ShellRoot {
    id: root

    // The password typed so far, on whichever screen.
    property string typed: ""
    property bool unlocking: false

    function unlock() {
        if (unlocking)
            return;
        unlocking = true;
        typed = "";
        lock.locked = false;
        quitAnyway.start();
    }

    LockAuth {
        id: auth
        active: lock.secure && !root.unlocking
        onSucceeded: root.unlock()
    }

    WlSessionLock {
        id: lock
        locked: true

        // Unlocked, or refused by Hyprland because another lock screen
        // already holds the session: either way this one is done.
        onLockedChanged: if (!locked) quitAnyway.start()
        onSecureChanged: if (!secure && root.unlocking) Qt.quit()

        WlSessionLockSurface {
            id: surface
            color: Theme.background

            SystemClock {
                id: clock
                precision: SystemClock.Minutes
            }

            ColumnLayout {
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

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: Quickshell.env("USER") ?? ""
                    color: Theme.foreground
                    font { family: Theme.font; pixelSize: Theme.fontSizeTitle; bold: true }
                }

                LoginField {
                    id: field
                    placeholder: auth.placeholder
                    secret: !auth.answerVisible
                    // Nothing is checked before Hyprland has confirmed the
                    // lock: an unlock before then is a protocol error.
                    inputEnabled: lock.secure && !root.unlocking && (!auth.busy || auth.awaitingAnswer)
                    text: root.typed
                    onTextEdited: root.typed = text
                    onAccepted: {
                        const typed = root.typed;
                        root.typed = "";
                        auth.submit(typed);
                    }
                    Component.onCompleted: takeFocus()
                    onInputEnabledChanged: if (inputEnabled) takeFocus()
                }

                Text {
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: auth.message
                    wrapMode: Text.Wrap
                    horizontalAlignment: Text.AlignHCenter
                    color: auth.messageIsError ? Theme.urgent : Theme.foreground
                    font { family: Theme.font; pixelSize: Theme.fontSize }
                }

                Text {
                    Layout.fillWidth: true
                    visible: auth.fingerprint && text !== ""
                    text: auth.fingerprintMessage
                    wrapMode: Text.Wrap
                    horizontalAlignment: Text.AlignHCenter
                    color: Theme.muted
                    font { family: Theme.font; pixelSize: Theme.fontSize }
                }
            }
        }
    }

    // Leaves once Hyprland has taken the unlock; the timer covers the case
    // where it says nothing more.
    Timer {
        id: quitAnyway
        interval: 1000
        onTriggered: Qt.quit()
    }

    // A lock Hyprland never confirms (another lock screen holds the session)
    // would otherwise keep niwaniwa-lock's guard taken for good.
    Timer {
        interval: 15000
        running: !lock.secure && !root.unlocking
        onTriggered: {
            console.warn("niwaniwa-lock: Hyprland did not confirm the lock; giving up");
            Qt.quit();
        }
    }
}
