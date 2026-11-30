// Keyboard: the layouts and how to switch between them, what Caps Lock and
// the compose key do, and key repeat. Saved as the kb_* and repeat_*
// settings, which niwaniwa.lua applies; until a layout is chosen here the
// computer's own (set at installation) is used. The computer's layout, which
// the login screen uses, can be set to the same with localectl.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "../tui"
import Quickshell
import Quickshell.Io
import ".."

Panel {
    id: panel
    title: "Keyboard"

    // From XKB's list: [{ name, label }] for layouts, and for each layout
    // name its variants as [{ name, label }].
    property var allLayouts: []
    property var allVariants: ({})
    // The computer's keyboard, from localectl's file.
    property var system: ({ layout: "us", variant: "", options: "" })

    readonly property bool own: (Settings.values.kb_layout ?? "") !== ""
    readonly property var layouts: {
        const names = (own ? Settings.values.kb_layout : system.layout).split(",");
        const variants = (own ? (Settings.values.kb_variant ?? "") : system.variant).split(",");
        return names.map((name, i) => ({ name: name.trim(), variant: (variants[i] ?? "").trim() }));
    }
    readonly property var options: (own ? (Settings.values.kb_options ?? "") : system.options)
        .split(",").map(o => o.trim()).filter(o => o !== "")

    // Choices that each stand for one XKB option out of a family; "" is
    // the keyboard's own behaviour.
    readonly property var switchKeys: [
        { label: "Alt+Shift", option: "grp:alt_shift_toggle" },
        { label: "Ctrl+Shift", option: "grp:ctrl_shift_toggle" },
        { label: "Both Shift keys", option: "grp:shifts_toggle" },
        { label: "Caps Lock", option: "grp:caps_toggle" },
    ]
    readonly property var capsKeys: [
        { label: "Caps Lock", option: "" },
        { label: "Ctrl", option: "ctrl:nocaps" },
        { label: "Escape", option: "caps:escape" },
        { label: "Backspace", option: "caps:backspace" },
    ]
    readonly property var composeKeys: [
        { label: "None", option: "" },
        { label: "Right Alt", option: "compose:ralt" },
        { label: "Right Ctrl", option: "compose:rctrl" },
        { label: "Menu", option: "compose:menu" },
    ]

    function layoutLabel(entry) {
        const variant = (allVariants[entry.name] ?? []).find(v => v.name === entry.variant);
        if (variant)
            return variant.label;
        return allLayouts.find(l => l.name === entry.name)?.label ?? entry.name;
    }

    // The option of a family in use, or "".
    function chosen(family) {
        return options.find(o => family.some(f => f.option !== "" && f.option === o)) ?? "";
    }

    // Saves the layouts and options; options of other families are kept.
    function save(newLayouts, replace) {
        let opts = options;
        for (const family in replace) {
            const known = panel[family].map(f => f.option).filter(o => o !== "");
            opts = opts.filter(o => !known.includes(o));
            if (replace[family] !== "")
                opts.push(replace[family]);
        }
        // Several layouts need a key to switch with.
        if (newLayouts.length > 1 && !opts.some(o => o.startsWith("grp:")))
            opts.push("grp:alt_shift_toggle");
        Settings.save({
            kb_layout: newLayouts.map(l => l.name).join(","),
            kb_variant: newLayouts.map(l => l.variant).join(","),
            kb_options: opts.join(","),
        });
    }

    FileView {
        path: "/usr/share/X11/xkb/rules/evdev.lst"
        onLoaded: {
            const layouts = [];
            const variants = {};
            let section = "";
            for (const line of text().split("\n")) {
                if (line.startsWith("! ")) {
                    section = line.slice(2).trim();
                    continue;
                }
                const m = line.match(/^\s+(\S+)\s+(.*)$/);
                if (!m)
                    continue;
                if (section === "layout") {
                    layouts.push({ name: m[1], label: m[2] });
                } else if (section === "variant") {
                    const v = m[2].match(/^([^:]+):\s*(.*)$/);
                    if (v)
                        (variants[v[1]] = variants[v[1]] ?? []).push({ name: m[1], label: v[2] });
                }
            }
            layouts.sort((a, b) => a.label.localeCompare(b.label));
            panel.allLayouts = layouts;
            panel.allVariants = variants;
        }
    }

    FileView {
        path: "/etc/X11/xorg.conf.d/00-keyboard.conf"
        printErrors: false
        onLoaded: {
            const t = text();
            const get = key => (t.match(new RegExp('Option\\s+"' + key + '"\\s+"([^"]*)"')) ?? [])[1] ?? "";
            panel.system = { layout: get("XkbLayout") || "us", variant: get("XkbVariant"), options: get("XkbOptions") };
        }
    }

    Group {
        title: "Layouts"
        description: panel.own ? "The first is used when you log in."
                               : "The computer's layout, set at installation. Changing it here sets your own."

        Repeater {
            model: panel.layouts

            Option {
                id: entry
                required property var modelData
                required property int index
                label: panel.layoutLabel(modelData)
                description: modelData.variant === "" ? modelData.name : modelData.name + ", " + modelData.variant

                RowLayout {
                    spacing: 8
                    Button {
                        visible: entry.index > 0
                        text: "Move up"
                        onClicked: {
                            const l = panel.layouts.slice();
                            l.splice(entry.index - 1, 0, l.splice(entry.index, 1)[0]);
                            panel.save(l, {});
                        }
                    }
                    Button {
                        visible: panel.layouts.length > 1
                        text: "Remove"
                        onClicked: panel.save(panel.layouts.filter((_, i) => i !== entry.index), {})
                    }
                }
            }
        }

        Option {
            label: "Add a layout"
            RowLayout {
                spacing: 8
                ComboBox {
                    id: addLayout
                    implicitWidth: 220
                    model: panel.allLayouts.map(l => l.label)
                }
                ComboBox {
                    id: addVariant
                    readonly property var variants: [{ name: "", label: "Standard" },
                        ...(panel.allVariants[panel.allLayouts[addLayout.currentIndex]?.name] ?? [])]
                    implicitWidth: 200
                    model: variants.map(v => v.label)
                }
                Button {
                    text: "Add"
                    enabled: panel.layouts.length < 4 && addLayout.currentIndex >= 0
                    onClicked: panel.save([...panel.layouts, {
                        name: panel.allLayouts[addLayout.currentIndex].name,
                        variant: addVariant.variants[addVariant.currentIndex]?.name ?? "",
                    }], {})
                }
            }
        }

        Option {
            visible: panel.layouts.length > 1
            label: "Switch layouts with"
            ComboBox {
                implicitWidth: 200
                model: panel.switchKeys.map(k => k.label)
                currentIndex: Math.max(0, panel.switchKeys.findIndex(k => k.option === panel.chosen(panel.switchKeys)))
                onActivated: i => panel.save(panel.layouts, { switchKeys: panel.switchKeys[i].option })
            }
        }
    }

    Group {
        title: "Keys"

        Option {
            label: "Caps Lock works as"
            ComboBox {
                implicitWidth: 200
                model: panel.capsKeys.map(k => k.label)
                currentIndex: Math.max(0, panel.capsKeys.findIndex(k => k.option === panel.chosen(panel.capsKeys)))
                onActivated: i => panel.save(panel.layouts, { capsKeys: panel.capsKeys[i].option })
            }
        }

        Option {
            label: "Compose key"
            description: "Press it, then two keys, for a character not on the keyboard: ' and e give é."
            ComboBox {
                implicitWidth: 200
                model: panel.composeKeys.map(k => k.label)
                currentIndex: Math.max(0, panel.composeKeys.findIndex(k => k.option === panel.chosen(panel.composeKeys)))
                onActivated: i => panel.save(panel.layouts, { composeKeys: panel.composeKeys[i].option })
            }
        }
    }

    Group {
        title: "Key repeat"
        description: "A key held down repeats after the delay, this many times a second."

        Option {
            label: "Delay"
            SettingSlider { key: "repeat_delay"; from: 150; to: 1000; defaultValue: 600; unit: "ms" }
        }
        Option {
            label: "Speed"
            SettingSlider { key: "repeat_rate"; from: 10; to: 60; defaultValue: 25; unit: "a second" }
        }
        Option {
            label: "Try it here"
            TextField { implicitWidth: 220 }
        }
    }

    Group {
        title: "Login screen"
        description: "The login screen, and the console, use the computer's layout."

        Option {
            label: "Use the first layout for the computer too"
            description: "Asks for an administrator's password."
            Button {
                text: "Set"
                enabled: panel.own
                onClicked: Quickshell.execDetached(["localectl", "set-x11-keymap", panel.layouts[0].name, "",
                                                    panel.layouts[0].variant, panel.options.join(",")])
            }
        }
    }

    Item { Layout.preferredHeight: 12 }
}
