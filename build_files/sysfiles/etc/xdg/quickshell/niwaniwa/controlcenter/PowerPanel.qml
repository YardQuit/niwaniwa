// Power: the battery, when there is one, and the power profile (saving,
// balanced, performance), which tuned-ppd carries out.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import Quickshell
import Quickshell.Services.UPower
import ".."

Panel {
    id: panel
    title: "Power"

    readonly property var battery: UPower.displayDevice
    readonly property bool hasBattery: battery !== null && battery.isLaptopBattery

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
}
