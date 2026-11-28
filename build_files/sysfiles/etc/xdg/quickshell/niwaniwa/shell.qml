// Niwaniwa's shell: a top bar on every screen, and a dock when it is turned
// on.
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

            // Off unless the "dock" setting is true (niwaniwa-settings set
            // dock true); made and removed as the setting changes.
            LazyLoader {
                active: Settings.dock
                Dock { screen: perScreen.modelData }
            }
        }
    }
}
