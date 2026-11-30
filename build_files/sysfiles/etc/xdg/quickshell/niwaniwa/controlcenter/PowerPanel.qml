// Power: the battery, when there is one, the power profile (saving,
// balanced, performance), which tuned-ppd carries out, when the screensaver
// starts, the screen turns off and the computer suspends, on AC and on
// battery, and when the password is asked for, which niwaniwa-idle carries
// out.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "../tui"
import Quickshell
import Quickshell.Services.UPower
import ".."

Panel {
    id: panel
    title: "Power"

    readonly property var battery: UPower.displayDevice
    readonly property bool hasBattery: battery !== null && battery.isLaptopBattery

    // An idle time chosen from a list or typed in minutes. Saved as the
    // setting "key" in seconds, 0 meaning never.
    component IdleChoice: RowLayout {
        id: choice
        required property string key
        readonly property int seconds: parseInt(Settings.values[key] ?? "0") || 0
        readonly property var presets: [60, 120, 180, 300, 600, 900, 1200, 1800, 2700, 3600, 0]
        property bool custom: !presets.includes(seconds)

        function save(value) {
            Settings.save({ [key]: value });
        }

        spacing: 8

        ComboBox {
            implicitWidth: 170
            model: [...choice.presets.map(s => s === 0 ? "Never" : (s / 60) + " min"), "Custom"]
            currentIndex: choice.custom ? choice.presets.length : choice.presets.indexOf(choice.seconds)
            onActivated: i => {
                choice.custom = i === choice.presets.length;
                if (!choice.custom)
                    choice.save(choice.presets[i]);
            }
        }
        SpinBox {
            visible: choice.custom
            from: 1
            to: 1440
            editable: true
            value: Math.max(1, Math.round(choice.seconds / 60))
            textFromValue: v => v + " min"
            valueFromText: t => parseInt(t) || 1
            onValueModified: choice.save(value * 60)
        }
    }

    function duration(seconds) {
        if (!seconds || seconds <= 0)
            return "";
        const h = Math.floor(seconds / 3600);
        const m = Math.round((seconds % 3600) / 60);
        return h > 0 ? h + " h " + m + " min" : m + " min";
    }

    Group {
        title: "Battery"
        visible: panel.hasBattery

        Option {
            label: Math.round((panel.battery?.percentage ?? 0) * 100) + " %"
            description: UPower.onBattery
                ? (panel.duration(panel.battery?.timeToEmpty) ? panel.duration(panel.battery.timeToEmpty) + " left" : "On battery")
                : (panel.duration(panel.battery?.timeToFull) ? "Full in " + panel.duration(panel.battery.timeToFull) : "Plugged in")
            ProgressBar {
                implicitWidth: 240
                value: panel.battery?.percentage ?? 0
            }
        }
    }

    Group {
        title: "Power mode"
        description: "How the computer weighs speed against power use."

        Repeater {
            model: [
                { label: "Performance", description: "Fastest, uses the most power.", profile: PowerProfile.Performance },
                { label: "Balanced", description: "Speed when it is needed, saving otherwise.", profile: PowerProfile.Balanced },
                { label: "Power saver", description: "Slower and quieter, the battery lasts longer.", profile: PowerProfile.PowerSaver },
            ]

            Option {
                id: mode
                required property var modelData
                visible: modelData.profile !== PowerProfile.Performance || PowerProfiles.hasPerformanceProfile
                label: modelData.label
                description: modelData.description
                RadioButton {
                    checked: PowerProfiles.profile === mode.modelData.profile
                    onClicked: PowerProfiles.profile = mode.modelData.profile
                }
            }
        }
    }

    Repeater {
        model: [
            { title: "On AC", source: "ac" },
            { title: "On battery", source: "battery" },
        ]

        Group {
            id: idle
            required property var modelData
            visible: modelData.source === "ac" || panel.hasBattery
            title: panel.hasBattery ? modelData.title : "When idle"

            Option {
                label: "Start the screensaver after"
                description: "The time on a dark screen, until a key or the mouse moves."
                IdleChoice { key: "screensaver_" + idle.modelData.source }
            }
            Option {
                label: "Turn the screen off after"
                IdleChoice { key: "screen_off_" + idle.modelData.source }
            }
            Option {
                label: "Suspend after"
                IdleChoice { key: "suspend_" + idle.modelData.source }
            }
        }
    }

    Group {
        title: "Lock"

        Option {
            id: lock
            readonly property var choices: ["screensaver", "screen_off", "never"]
            label: "Ask for the password"
            description: "Suspending asks for it too, unless never."
            ComboBox {
                implicitWidth: 260
                model: ["When the screensaver ends", "When the screen turns off", "Never"]
                currentIndex: Math.max(0, lock.choices.indexOf(Settings.values.lock_on ?? "screensaver"))
                onActivated: i => Settings.save({ lock_on: lock.choices[i] })
            }
        }
    }

    Item { Layout.preferredHeight: 12 }
}
