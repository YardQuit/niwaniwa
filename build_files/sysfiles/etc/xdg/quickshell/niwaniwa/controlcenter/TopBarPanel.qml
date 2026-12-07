// Top bar: which items the bar shows, on which side, in what order and at
// what text size. Each side is a group listing its items in order; an item's
// switch shows or hides it, its list moves it to another side, [↑] and [↓]
// move it along, and its size box gives it a text size of its own ("bar" is
// the bar's, set under Appearance). Saved as the bar_* settings (see
// BarLayout.qml), which the bar follows at once.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "../tui"
import ".."

Panel {
    id: panel
    title: "Top bar"

    readonly property var sideTitles: ["Left", "Middle", "Right"]

    // Changes the arrangement and saves it. edit(sides, hidden) changes
    // copies of BarLayout's, in place.
    function change(edit) {
        const sides = {
            left: BarLayout.sides.left.slice(),
            center: BarLayout.sides.center.slice(),
            right: BarLayout.sides.right.slice(),
        };
        const hidden = BarLayout.hidden.filter(id => BarLayout.known.includes(id));
        edit(sides, hidden);
        BarLayout.save(sides, hidden);
    }

    Repeater {
        model: BarLayout.sideNames

        Group {
            id: sideGroup
            required property string modelData
            required property int index
            readonly property var items: BarLayout.sides[modelData]

            title: panel.sideTitles[index]
            description: modelData === "right" ? "An applet just installed comes first here." : ""

            Option {
                visible: sideGroup.items.length === 0
                label: "Nothing on this side."
            }

            Repeater {
                model: sideGroup.items

                Option {
                    id: item
                    required property string modelData
                    required property int index

                    label: BarLayout.name(modelData)
                    description: modelData.startsWith("applet:") ? "Applet" : ""

                    RowLayout {
                        spacing: 6

                        Switch {
                            checked: !BarLayout.hidden.includes(item.modelData)
                            onToggled: panel.change((sides, hidden) => {
                                const at = hidden.indexOf(item.modelData);
                                if (checked && at >= 0)
                                    hidden.splice(at, 1);
                                else if (!checked && at < 0)
                                    hidden.push(item.modelData);
                            })
                        }
                        ComboBox {
                            implicitWidth: 110
                            model: panel.sideTitles
                            currentIndex: sideGroup.index
                            onActivated: to => panel.change(sides => {
                                const from = sideGroup.modelData;
                                sides[from].splice(sides[from].indexOf(item.modelData), 1);
                                sides[BarLayout.sideNames[to]].push(item.modelData);
                            })
                        }
                        Button {
                            text: "↑"
                            enabled: item.index > 0
                            onClicked: panel.change(sides => {
                                const list = sides[sideGroup.modelData];
                                list.splice(item.index - 1, 0, list.splice(item.index, 1)[0]);
                            })
                        }
                        Button {
                            text: "↓"
                            enabled: item.index < sideGroup.items.length - 1
                            onClicked: panel.change(sides => {
                                const list = sides[sideGroup.modelData];
                                list.splice(item.index + 1, 0, list.splice(item.index, 1)[0]);
                            })
                        }
                        // 7, below the smallest size, stands for the bar's.
                        SpinBox {
                            from: 7
                            to: 32
                            value: BarLayout.sizes[item.modelData] ?? 7
                            textFromValue: v => v < 8 ? "bar" : v + " px"
                            valueFromText: t => parseInt(t) || 7
                            onValueModified: BarLayout.saveSize(item.modelData, value)
                        }
                    }
                }
            }
        }
    }
}
