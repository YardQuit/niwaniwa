// Niwaniwa's shell: a top bar and a dock on every screen.
//
// Started with "qs -c niwaniwa". A copy of this directory in
// ~/.config/quickshell/niwaniwa/ is used instead of this one.

import QtQuick
import Quickshell

ShellRoot {
    Variants {
        model: Quickshell.screens

        Scope {
            id: perScreen
            required property ShellScreen modelData

            Bar { screen: perScreen.modelData }
            Dock { screen: perScreen.modelData }
        }
    }
}
