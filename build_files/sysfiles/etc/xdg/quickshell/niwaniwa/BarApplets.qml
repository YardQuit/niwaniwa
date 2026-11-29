// Loads the bar applets installed in one folder, one after another in a row.
//
// An applet is a folder holding BarWidget.qml, installed by its own package
// as <folder>/<applet id>/BarWidget.qml. Applets are loaded in the order of
// their folder names, and a folder without BarWidget.qml is left out.
//
// Each widget gets two properties when it is created, if it declares them:
//
//   theme      colours, font and sizes (Theme.qml): background, surface,
//              foreground, muted, accent, urgent, font, fontSize, barHeight
//   barWindow  the bar's window, to anchor a popup to
//
// The widget sizes itself with implicitWidth and implicitHeight, keeping
// within theme.barHeight, and opens and closes its own popup. It must not
// depend on anything else in this configuration, so the same applet works in
// any QuickShell bar that passes these two properties.

import QtQuick
import QtQuick.Layouts
import Qt.labs.folderlistmodel
import Quickshell

RowLayout {
    id: row

    // The folder to look in, as a file:// URL.
    required property url folder
    // The bar window handed to every widget as barWindow.
    required property var barWindow

    spacing: 14

    Repeater {
        model: FolderListModel {
            folder: row.folder
            showFiles: false
            showDirs: true
            showDotAndDotDot: false
            sortField: FolderListModel.Name
        }

        Loader {
            id: applet
            required property url fileUrl

            // When the folder does not exist, FolderListModel lists the
            // current directory instead (/ for the bar); nothing outside the
            // folder is loaded.
            readonly property bool inFolder: String(fileUrl).startsWith(String(row.folder).replace(/\/$/, "") + "/")

            Layout.alignment: Qt.AlignVCenter
            visible: status === Loader.Ready
            Component.onCompleted: if (inFolder) setSource(fileUrl + "/BarWidget.qml", { theme: Theme, barWindow: row.barWindow })
            onStatusChanged: if (status === Loader.Error) console.warn("Bar applet not loaded: " + fileUrl)
        }
    }
}
