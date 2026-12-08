// Mouse & touchpad: pointer speed and acceleration, scroll direction, the
// primary button and when the pointer hides for every pointing device;
// tapping, scrolling and typing for a touchpad; and speed, acceleration,
// scrolling and the primary button for one device of its own. Saved as
// settings, which niwaniwa.lua applies.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "../tui"
import Quickshell
import Quickshell.Io
import ".."

Panel {
    id: panel
    title: "Mouse & touchpad"

    property bool hasTouchpad: false
    // Hyprland's names for the pointing devices connected now.
    property var connected: []
    // Those, and any device not connected that has settings of its own, so
    // they can be turned off.
    readonly property var devices: {
        const saved = Object.keys(Settings.values)
            .filter(k => /^device_[a-z0-9_]+_name$/.test(k) && Settings.values[k] !== "")
            .map(k => Settings.values[k]);
        return [...new Set([...connected, ...saved])].sort();
    }
    readonly property string device: devices[deviceChoice.currentIndex] ?? ""
    // The start of the chosen device's own settings' keys.
    readonly property string own: "device_" + device.toLowerCase().replace(/[^a-z0-9]/g, "_") + "_"
    readonly property bool ownOn: device !== "" && (Settings.values[own + "name"] ?? "") !== ""

    Process {
        running: true
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const mice = JSON.parse(text).mice.map(m => m.name);
                    panel.hasTouchpad = mice.some(name => /touchpad|trackpad/i.test(name));
                    panel.connected = mice;
                } catch (e) {
                    panel.hasTouchpad = false;
                    panel.connected = [];
                }
            }
        }
    }

    Group {
        title: "Pointer"

        Option {
            label: "Speed"
            SettingSlider { key: "pointer_speed"; from: -1; to: 1; stepSize: 0.1; decimals: 1 }
        }
        Option {
            label: "Acceleration"
            description: "Fast movements take the pointer further."
            SettingSwitch { key: "pointer_acceleration"; defaultValue: true }
        }
        Option {
            label: "Left-handed"
            description: "The right button is the primary one."
            SettingSwitch { key: "left_handed" }
        }
        Option {
            label: "Hide when still"
            description: "The pointer disappears until the mouse moves again."
            SettingChoice {
                key: "cursor_hide_seconds"
                defaultValue: "0"
                implicitWidth: 170
                choices: [
                    { value: "0", label: "Never" },
                    { value: "3", label: "After 3 s" },
                    { value: "5", label: "After 5 s" },
                    { value: "10", label: "After 10 s" },
                    { value: "30", label: "After 30 s" }
                ]
            }
        }
        Option {
            label: "Hide while typing"
            description: "A key press hides the pointer until the mouse moves."
            SettingSwitch { key: "cursor_hide_while_typing" }
        }
    }

    Group {
        title: "Mouse"

        Option {
            label: "Natural scrolling"
            description: "The content moves the way the wheel turns."
            SettingSwitch { key: "mouse_natural_scroll" }
        }
    }

    Group {
        title: "Touchpad"
        visible: panel.hasTouchpad

        Option {
            label: "Natural scrolling"
            description: "The content moves the way the fingers move."
            SettingSwitch { key: "touchpad_natural_scroll"; defaultValue: true }
        }
        Option {
            label: "Tap to click"
            description: "One finger clicks, two fingers right-click."
            SettingSwitch { key: "touchpad_tap_to_click"; defaultValue: true }
        }
        Option {
            label: "Off while typing"
            SettingSwitch { key: "touchpad_disable_while_typing"; defaultValue: true }
        }
        Option {
            label: "Tap to drag"
            description: "Tap, then move with the finger down: the pointer drags."
            SettingSwitch { key: "touchpad_tap_and_drag"; defaultValue: true }
        }
        Option {
            label: "Drag lock"
            description: "A drag goes on after the finger lifts, so it can be placed again; a tap ends it."
            SettingSwitch { key: "touchpad_drag_lock" }
        }
    }

    Group {
        title: "Each device"
        description: "A mouse or touchpad can have a speed, acceleration, scrolling and buttons of its own. "
            + "What it does not change follows the settings above."
        visible: panel.devices.length > 0

        Option {
            label: "Device"
            ComboBox {
                id: deviceChoice
                implicitWidth: 320
                model: panel.devices
            }
        }
        Option {
            label: "Settings of its own"
            Switch {
                checked: panel.ownOn
                onToggled: {
                    Settings.save({ [panel.own + "name"]: checked ? panel.device : "" });
                    checked = Qt.binding(() => panel.ownOn);
                }
            }
        }
        Option {
            visible: panel.ownOn
            label: "Speed"
            SettingSlider {
                key: panel.own + "pointer_speed"
                from: -1; to: 1; stepSize: 0.1; decimals: 1
                defaultValue: Number(Settings.values.pointer_speed ?? 0)
            }
        }
        Option {
            visible: panel.ownOn
            label: "Acceleration"
            SettingSwitch {
                key: panel.own + "pointer_acceleration"
                defaultValue: (Settings.values.pointer_acceleration ?? "true") === "true"
            }
        }
        Option {
            visible: panel.ownOn
            label: "Natural scrolling"
            SettingSwitch {
                key: panel.own + "natural_scroll"
                defaultValue: (Settings.values[/touchpad|trackpad/i.test(panel.device)
                    ? "touchpad_natural_scroll" : "mouse_natural_scroll"] ?? "false") === "true"
            }
        }
        Option {
            visible: panel.ownOn
            label: "Left-handed"
            SettingSwitch {
                key: panel.own + "left_handed"
                defaultValue: (Settings.values.left_handed ?? "false") === "true"
            }
        }
    }

    Item { Layout.preferredHeight: 12 }
}
