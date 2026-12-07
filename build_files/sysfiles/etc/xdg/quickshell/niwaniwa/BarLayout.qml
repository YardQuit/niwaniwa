// What the top bar shows, on which side and in what order, for the bar and
// for the Top bar panel of Settings.
//
// Five settings hold it: bar_left, bar_center and bar_right list item ids in
// order, bar_hidden lists the items turned off, and bar_sizes gives an item
// its own text size, as "id=px,id=px"; one not named there takes the bar's. An item is a built-in
// part (below) or an installed applet, "applet:<id>". An applet named in no
// list, such as one just installed, comes first on the right; a built-in
// part named in none goes to the end of its usual side.
//
// Applets are folders holding BarWidget.qml in /usr/share/quickshell/
// bar-applets/ (installed by packages) and in ~/.local/share/quickshell/
// bar-applets/ (handy while developing one), where a folder of the same name
// takes the place of the installed one.

pragma Singleton

// QtCore by name: its own Settings type would hide ours.
import QtCore as Core
import QtQuick
import Qt.labs.folderlistmodel
import Quickshell

Singleton {
    id: root

    // The built-in parts in their usual order, with their names in Settings.
    readonly property var parts: [
        { id: "workspaces", name: "Workspaces", side: "left" },
        { id: "layout", name: "Layout of the workspace", side: "left" },
        { id: "title", name: "Window title", side: "center" },
        { id: "tray", name: "Tray", side: "right" },
        { id: "network", name: "Network", side: "right" },
        { id: "bluetooth", name: "Bluetooth", side: "right" },
        { id: "volume", name: "Volume", side: "right" },
        { id: "battery", name: "Battery", side: "right" },
        { id: "clock", name: "Clock", side: "right" },
        { id: "notifications", name: "Notifications", side: "right" },
        { id: "power", name: "Power menu", side: "right" },
    ]
    readonly property var sideNames: ["left", "center", "right"]

    // The two applet folders, the installed one first.
    readonly property string systemApplets: "file:///usr/share/quickshell/bar-applets"
    readonly property string accountApplets: Core.StandardPaths.writableLocation(Core.StandardPaths.GenericDataLocation)
        + "/quickshell/bar-applets"

    // Installed applets: id (the folder's name) to the folder's URL.
    readonly property var applets: {
        const result = {};
        for (const [model, folder] of [[system, systemApplets], [account, accountApplets]]) {
            for (let i = 0; i < model.count; i++) {
                const url = String(model.get(i, "fileUrl"));
                // A folder that does not exist makes FolderListModel list the
                // current directory instead; nothing outside it is taken.
                if (url.startsWith(String(folder) + "/"))
                    result[model.get(i, "fileName")] = url;
            }
        }
        return result;
    }

    readonly property var known: parts.map(p => p.id).concat(Object.keys(applets).sort().map(a => "applet:" + a))
    readonly property var hidden: list("bar_hidden")

    // Item id to its own text size in pixels, for the items that have one.
    readonly property var sizes: {
        const result = {};
        for (const entry of list("bar_sizes")) {
            const at = entry.lastIndexOf("=");
            const px = parseInt(entry.slice(at + 1));
            if (at > 0 && px >= 8 && px <= 32)
                result[entry.slice(0, at)] = px;
        }
        return result;
    }
    // The bar's height: Theme.barHeight, or taller for an item given a
    // larger size than the bar's.
    readonly property int barHeight: Math.max(Theme.barHeight,
                                              Math.round(Math.max(...Object.values(sizes), 0) * 2.3))

    // Each side's items in order, the hidden ones included:
    // { left: [...], center: [...], right: [...] }.
    readonly property var sides: {
        const result = { left: [], center: [], right: [] };
        const placed = new Set();
        for (const side of sideNames) {
            for (const id of list("bar_" + side)) {
                if (known.includes(id) && !placed.has(id)) {
                    placed.add(id);
                    result[side].push(id);
                }
            }
        }
        const newApplets = known.filter(id => id.startsWith("applet:") && !placed.has(id));
        result.right = newApplets.concat(result.right);
        for (const part of parts) {
            if (!placed.has(part.id))
                result[part.side].push(part.id);
        }
        return result;
    }

    // The items one side shows, in order, as "id,id,...": a string, so that
    // a settings change elsewhere does not rebuild the bar.
    function shown(side) {
        return (sides?.[side] ?? []).filter(id => !hidden.includes(id)).join(",");
    }

    // The name an item goes by in Settings.
    function name(id) {
        const part = parts.find(p => p.id === id);
        return part ? part.name : id.replace(/^applet:/, "");
    }

    // An item's text size in pixels: its own, else the bar's.
    function size(id) {
        return sizes[id] ?? Theme.barFontSize;
    }

    // Gives an item its own text size, or the bar's again for 0.
    function saveSize(id, px) {
        const result = Object.assign({}, sizes);
        if (px >= 8 && px <= 32)
            result[id] = px;
        else
            delete result[id];
        Settings.save({ bar_sizes: Object.keys(result).sort().map(k => k + "=" + result[k]).join(",") });
    }

    // The folder of an applet item, or "" when it is not installed.
    function appletFolder(id) {
        return applets[id.replace(/^applet:/, "")] ?? "";
    }

    // Saves a whole arrangement: sides as in "sides", hidden as a list of ids.
    function save(newSides, newHidden) {
        Settings.save({
            bar_left: newSides.left.join(","),
            bar_center: newSides.center.join(","),
            bar_right: newSides.right.join(","),
            bar_hidden: newHidden.join(","),
        });
    }

    // A setting holding comma-separated ids, as a list.
    function list(key) {
        return String(Settings.values?.[key] ?? "").split(",").map(s => s.trim()).filter(s => s !== "");
    }

    FolderListModel {
        id: system
        folder: root.systemApplets
        showFiles: false
        showDotAndDotDot: false
        sortField: FolderListModel.Name
    }

    FolderListModel {
        id: account
        folder: root.accountApplets
        showFiles: false
        showDotAndDotDot: false
        sortField: FolderListModel.Name
    }
}
