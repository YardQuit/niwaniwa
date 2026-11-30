// Niwaniwa's shell: a top bar on every screen, the application launcher and
// the screensaver.
//
// Started with "qs -c niwaniwa". A copy of this directory in
// ~/.config/quickshell/niwaniwa/ is used instead of this one.

import QtQuick
import Quickshell

ShellRoot {
    Launcher {}
    Screensaver {}

    Variants {
        model: Quickshell.screens

        Scope {
            id: perScreen
            required property ShellScreen modelData

            Bar { screen: perScreen.modelData }
        }
    }
}
