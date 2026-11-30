// A popup under an item of the top bar, in a thin accent frame. It sits in a
// clear layer over the whole screen, so a click anywhere outside it, or
// Escape, closes it: it emits dismissed, and its owner hides it. The
// contents go inside as children.
//
// Make it with a LazyLoader that is active while the popup is open, so no
// window exists while it is closed.

import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: popup

    // Where the item's right edge is on the screen; the popup's right edge
    // goes there, kept on the screen.
    required property real rightEdge
    default property alias content: box.data
    signal dismissed

    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "niwaniwa-popup"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    color: "transparent"

    MouseArea {
        anchors.fill: parent
        onClicked: popup.dismissed()
    }

    Item {
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: popup.dismissed()
    }

    Rectangle {
        x: Math.max(0, Math.min(popup.width - width, popup.rightEdge - width))
        y: Theme.barHeight
        width: box.childrenRect.width + 2
        height: box.childrenRect.height + 2
        color: Theme.background
        border.width: 1
        border.color: Theme.accent

        // Clicks on the frame do not close it.
        MouseArea { anchors.fill: parent }

        Item {
            id: box
            x: 1
            y: 1
            width: childrenRect.width
            height: childrenRect.height
        }
    }
}
