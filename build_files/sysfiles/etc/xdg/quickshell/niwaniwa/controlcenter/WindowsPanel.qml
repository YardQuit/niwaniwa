// Windows: which window has the focus, the gaps between and around windows,
// the border's width and colours, the corners, dimming, blur and shadow, and
// which animations play and how long they take. Saved as the window_*
// settings, which niwaniwa.lua applies as Hyprland reloads.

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
            label: "Focus"
            description: "Which window the keys go to."
            SettingChoice {
                key: "window_focus"
                defaultValue: "pointer"
                choices: [
                    { value: "pointer", label: "The one under the pointer" },
                    { value: "click", label: "The one last clicked" }
                ]
            }
        }
        Option {
            label: "Dim other windows"
            description: "How much darker the windows without the focus are; 0 leaves them as they are."
            SettingSlider { key: "window_dim"; from: 0; to: 60; stepSize: 5; unit: "%" }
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
        Option {
            label: "A lone window fills the screen"
            description: "No gaps, border or rounded corners while one tiled window is on the workspace, "
                + "or one window is full screen."
            SettingSwitch { key: "window_smart_gaps" }
        }
    }

    Group {
        title: "Frame"
        description: "A window is resized by dragging its border, or anywhere with Super and the right button."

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
        description: "Off, everything appears and moves at once."

        Option {
            label: "Animations"
            SettingSwitch { id: animate; key: "window_animations" }
        }
        Option {
            label: "Length"
            description: "Of every animation."
            enabled: animate.checked
            SettingSlider {
                key: "window_animation_ms"
                from: 50; to: 1500; stepSize: 50; defaultValue: 150; unit: "ms"
            }
        }
        Option {
            label: "Windows"
            description: "Windows grow or slide as they open, close and move."
            enabled: animate.checked
            SettingSwitch { key: "window_animate_windows"; defaultValue: true }
        }
        Option {
            label: "Fading"
            description: "Windows fade in and out, and borders change colour gradually."
            enabled: animate.checked
            SettingSwitch { key: "window_animate_fade"; defaultValue: true }
        }
        Option {
            label: "Pop-ups"
            description: "The launcher, notifications and menus slide and fade."
            enabled: animate.checked
            SettingSwitch { key: "window_animate_popups"; defaultValue: true }
        }
        Option {
            label: "Workspaces"
            enabled: animate.checked
            SettingSwitch { id: animateWorkspaces; key: "window_animate_workspaces"; defaultValue: true }
        }
        Option {
            label: "Workspace switch"
            enabled: animate.checked && animateWorkspaces.checked
            SettingChoice {
                key: "window_workspace_style"
                defaultValue: "slide"
                choices: [
                    { value: "slide", label: "Slide sideways" },
                    { value: "slidevert", label: "Slide up and down" },
                    { value: "fade", label: "Fade" }
                ]
            }
        }
    }

    Item { Layout.preferredHeight: 12 }
}
