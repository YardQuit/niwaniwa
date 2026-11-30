// Niwaniwa's shell: a top bar on every screen, the application launcher,
// the screensaver, and the notification service with its toasts.
//
// Started with "qs -c niwaniwa". A copy of this directory in
// ~/.config/quickshell/niwaniwa/ is used instead of this one.

import QtQuick
import Quickshell

ShellRoot {
    Launcher {}
    Screensaver {}
    Toasts {}

    Variants {
        model: Quickshell.screens

        Scope {
            id: perScreen
            required property ShellScreen modelData

            Bar { screen: perScreen.modelData }
        }
    }
}
