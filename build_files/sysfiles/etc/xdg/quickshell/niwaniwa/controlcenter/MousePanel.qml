// Mouse & touchpad: pointer speed and acceleration, scroll direction and
// the primary button for every pointing device, and tapping, scrolling and
// typing for a touchpad. Saved as settings, which niwaniwa.lua applies.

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

    // A true/false setting as a switch.
    component SettingSwitch: Switch {
        required property string key
        property bool defaultValue: false
        checked: (Settings.values[key] ?? String(defaultValue)) === "true"
        onToggled: Settings.save({ [key]: checked })
    }

    Process {
        running: true
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    panel.hasTouchpad = JSON.parse(text).mice.some(m => /touchpad|trackpad/i.test(m.name));
                } catch (e) {
                    panel.hasTouchpad = false;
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

    Item { Layout.preferredHeight: 12 }
}
