// The session's polkit agent (PolkitPrompt.qml), in a QuickShell process of
// its own: a crash or a hang in the shell, a notification or a bar applet
// does not take the password prompt with it.
//
// Started by the Hyprland session with
// "qs -p /etc/xdg/quickshell/niwaniwa/polkit.qml", always from the image: a
// copy of the shell in ~/.config/quickshell/niwaniwa/ changes the bar, never
// the prompt that asks for an administrator's password.

import Quickshell

ShellRoot {
    PolkitPrompt {}
}
