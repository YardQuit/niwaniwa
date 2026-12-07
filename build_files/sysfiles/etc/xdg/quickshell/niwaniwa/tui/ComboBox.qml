// A drop-down list: the chosen entry in a thin frame with "▾" at its end,
// opening a framed list whose entries are ItemDelegates.

import QtQuick
import QtQuick.Controls.Basic as B
import ".."

B.ComboBox {
    id: control

    readonly property bool lit: control.hovered || control.visualFocus || control.popup.visible

    padding: 4
    leftPadding: 8
    rightPadding: arrow.width + 16

    delegate: ItemDelegate {
        required property var model
        required property int index
        width: ListView.view.width
        text: !control.textRole ? model.modelData ?? model.display ?? ""
            : Array.isArray(control.model) ? model.modelData[control.textRole]
            : model[control.textRole]
        highlighted: control.highlightedIndex === index
        font.bold: control.currentIndex === index || highlighted
        hoverEnabled: control.hoverEnabled
    }

    indicator: Text {
        id: arrow
        x: control.mirrored ? 8 : control.width - width - 8
        y: control.topPadding + (control.availableHeight - height) / 2
        text: "▾"
        font: control.font
        color: control.lit ? Theme.accent : Theme.muted
    }

    contentItem: Text {
        text: control.displayText
        textFormat: Text.PlainText
        font: control.font
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
        color: control.enabled ? Theme.foreground : Theme.muted
    }

    background: Rectangle {
        implicitWidth: 160
        implicitHeight: 28
        color: "transparent"
        border.width: 1
        border.color: control.lit ? Theme.accent : Theme.line
    }

    popup: B.Popup {
        y: control.height
        width: control.width
        height: Math.min(contentItem.implicitHeight + 2, control.Window.height - topMargin - bottomMargin)
        topMargin: 6
        bottomMargin: 6
        padding: 1

        contentItem: ListView {
            clip: true
            implicitHeight: contentHeight
            model: control.delegateModel
            currentIndex: control.highlightedIndex
            highlightMoveDuration: 0
            B.ScrollBar.vertical: ScrollBar {}
        }

        background: Rectangle {
            color: Theme.background
            border.width: 1
            border.color: Theme.accent
        }
    }
}
