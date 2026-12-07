// A top bar item drawn as one Nerd Font icon that opens a Settings panel
// under it, in a BarPopup: the same panel Settings shows, made compact, with
// "[ Settings ]" at its foot to open the full app there. A click on the icon
// opens and closes it; the right button and the wheel are passed on.

import QtQuick
import QtQuick.Layouts
import Quickshell
import "tui"

Text {
    id: button

    // The Settings panel: its id (as niwaniwa-control-center takes it, or ""
    // for a popup with no Settings panel behind it) and the panel itself,
    // and the screen of the bar.
    required property string panel
    required property Component content
    required property var barScreen
    // The icon's colour while not hovered or open.
    property color tint: Theme.foreground
    // The item's text size in pixels; the icon is drawn 2 larger.
    property int size: Theme.barFontSize

    signal rightClicked
    // +1 for a wheel step up, -1 down.
    signal scrolled(int step)

    property bool open: false
    property real rightEdge: 0

    font.family: Theme.barFont
    font.pixelSize: size + 2
    verticalAlignment: Text.AlignVCenter
    color: open || area.containsMouse ? Theme.accent : tint

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton) {
                button.rightClicked();
                return;
            }
            button.rightEdge = button.mapToItem(null, button.width, 0).x;
            button.open = !button.open;
        }
        onWheel: wheel => button.scrolled(wheel.angleDelta.y > 0 ? 1 : -1)
    }

    LazyLoader {
        active: button.open

        BarPopup {
            screen: button.barScreen
            rightEdge: button.rightEdge
            onDismissed: button.open = false

            Item {
                width: 440
                height: Math.min(620, (button.barScreen?.height ?? 800) - Theme.barHeight - 40)

                ThemedRoot {
                    contentItem: ColumnLayout {
                        spacing: 0

                        Loader {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            sourceComponent: button.content
                            onLoaded: item.compact = true
                        }
                        Rectangle {
                            Layout.fillWidth: true
                            visible: button.panel !== ""
                            implicitHeight: 1
                            color: Theme.line
                        }
                        Button {
                            visible: button.panel !== ""
                            Layout.alignment: Qt.AlignRight
                            Layout.margins: 6
                            text: "Settings"
                            onClicked: {
                                button.open = false;
                                Quickshell.execDetached(["niwaniwa-control-center", button.panel]);
                            }
                        }
                    }
                }
            }
        }
    }
}
