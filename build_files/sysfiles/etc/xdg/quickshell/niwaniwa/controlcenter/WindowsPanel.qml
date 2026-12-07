// Windows: which window has the focus, the gaps between and around windows,
// the border's width and colours, the corners, the animations, blur and
// shadow. Saved as the window_* settings, which niwaniwa.lua applies as
// Hyprland reloads.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "../tui"
import ".."

Panel {
    id: panel
    title: "Windows"

    Group {
        title: "Focus"

        Option {
            id: focusChoice
            readonly property var choices: ["pointer", "click"]
            label: "Focus"
            description: "Which window the keys go to."
            ComboBox {
                implicitWidth: 260
                model: ["The one under the pointer", "The one last clicked"]
                currentIndex: Math.max(0, focusChoice.choices.indexOf(Settings.values.window_focus ?? "pointer"))
                onActivated: i => Settings.save({ window_focus: focusChoice.choices[i] })
            }
        }
    }

    Group {
        title: "Gaps"
        description: "Space between tiled windows and around them at the screen's edges."

        Option {
            label: "Between windows"
            SettingSlider { key: "window_gaps_in"; from: 0; to: 40; unit: "px" }
        }
        Option {
            label: "At the screen's edges"
            SettingSlider { key: "window_gaps_out"; from: 0; to: 60; unit: "px" }
        }
    }

    Group {
        title: "Frame"

        Option {
            label: "Border"
            description: "Its width; 0 draws none."
            SettingSlider { key: "window_border"; from: 0; to: 10; defaultValue: 2; unit: "px" }
        }
        Option {
            label: "Focused window's border"
            description: "Empty for the theme's colour."
            SettingColor { key: "window_border_active" }
        }
        Option {
            label: "Other windows' border"
            description: "Empty for the theme's colour."
            SettingColor { key: "window_border_inactive" }
        }
        Option {
            label: "Rounded corners"
            description: "The corners' radius; 0 keeps them square."
            SettingSlider { key: "window_rounding"; from: 0; to: 24; unit: "px" }
        }
        Option {
            label: "Shadow"
            SettingSwitch { key: "window_shadow"; defaultValue: true }
        }
        Option {
            label: "Blur"
            description: "A see-through window blurs what is behind it."
            SettingSwitch { key: "window_blur"; defaultValue: true }
        }
    }

    Group {
        title: "Animations"

        Option {
            label: "Animate windows"
            description: "Windows and workspaces slide and fade as they open, close and move."
            SettingSwitch { id: animate; key: "window_animations"; defaultValue: true }
        }
        Option {
            label: "Length"
            enabled: animate.checked
            SettingSlider { key: "window_animation_ms"; from: 100; to: 1500; stepSize: 50; defaultValue: 400; unit: "ms" }
        }
    }

    Item { Layout.preferredHeight: 12 }
}
