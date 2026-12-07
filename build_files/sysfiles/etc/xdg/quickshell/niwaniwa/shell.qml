// Niwaniwa's shell: a top bar on every screen, the application launcher,
// the screensaver, and the notification service with its toasts.
//
// "qs -c niwaniwa ipc call workspaces refresh" reads Hyprland's workspaces
// again: niwaniwa-workspace-layout calls it, since Hyprland sends no event
// when a workspace's layout changes and the bar would go on showing the old.
//
// Started with "qs -c niwaniwa". A copy of this directory in
// ~/.config/quickshell/niwaniwa/ is used instead of this one.

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

ShellRoot {
    Launcher {}
    Screensaver {}
    Toasts {}

    IpcHandler {
        target: "workspaces"

        // Reads every workspace's data from Hyprland again.
        function refresh(): void {
            Hyprland.refreshWorkspaces();
        }
    }

    Variants {
        model: Quickshell.screens

        Scope {
            id: perScreen
            required property ShellScreen modelData

            Bar { screen: perScreen.modelData }
        }
    }
}
