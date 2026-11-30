// Bluetooth: the adapter on or off, the paired devices, and the devices
// nearby that can be paired. Everything goes to BlueZ; questions during
// pairing (a number to confirm, a PIN) come from niwaniwa-bluetooth-agent.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "../tui"
import Quickshell
import Quickshell.Bluetooth
import ".."

Panel {
    id: panel
    title: "Bluetooth"

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool on: adapter !== null && adapter.enabled
    readonly property var devices: adapter ? adapter.devices.values : []
    readonly property var paired: devices.filter(d => d.paired || d.bonded)
    // Devices that give no name of their own are left out: there is no telling
    // what they are.
    readonly property var nearby: devices.filter(d => !d.paired && !d.bonded && d.deviceName !== "")

    function stateText(device) {
        switch (device.state) {
        case BluetoothDeviceState.Connecting: return "Connecting…";
        case BluetoothDeviceState.Disconnecting: return "Disconnecting…";
        case BluetoothDeviceState.Connected:
            return device.batteryAvailable ? "Connected, battery " + Math.round(device.battery * 100) + " %" : "Connected";
        default: return "Not connected";
        }
    }

    // Devices paired from this panel, by address: once paired they are
    // trusted, so that they may reconnect by themselves, and connected. This
    // lives here and not in the device's row, which goes away as soon as the
    // device is paired.
    property var requested: ({})

    function pair(device) {
        requested[device.address] = true;
        device.pair();
    }

    Instantiator {
        model: panel.devices
        delegate: Connections {
            required property var modelData
            target: modelData
            function onPairedChanged() {
                if (modelData.paired && panel.requested[modelData.address]) {
                    delete panel.requested[modelData.address];
                    modelData.trusted = true;
                    modelData.connect();
                }
            }
        }
    }

    // Look for devices only while the panel is open.
    Binding {
        when: panel.on
        target: panel.adapter
        property: "discovering"
        value: true
    }

    Group {
        visible: panel.adapter === null
        Option {
            label: "No Bluetooth adapter found"
        }
    }

    Group {
        visible: panel.adapter !== null

        Option {
            label: "Bluetooth"
            description: panel.adapter?.state === BluetoothAdapterState.Blocked
                ? "Turned off by the computer's wireless switch or key." : ""
            Switch {
                enabled: panel.adapter?.state !== BluetoothAdapterState.Blocked
                checked: panel.on
                onToggled: panel.adapter.enabled = checked
            }
        }

        Option {
            visible: panel.on
            label: "Visible to other devices"
            description: "Shown to devices nearby as “" + (panel.adapter?.name ?? "") + "” while this panel is open."
            Switch {
                checked: panel.adapter?.discoverable ?? false
                onToggled: panel.adapter.discoverable = checked
            }
        }
    }

    Group {
        title: "My devices"
        visible: panel.on && panel.paired.length > 0

        Repeater {
            model: panel.paired

            Option {
                id: device
                required property var modelData
                label: modelData.name
                description: panel.stateText(modelData)

                RowLayout {
                    spacing: 8
                    Button {
                        text: "Forget"
                        onClicked: device.modelData.forget()
                    }
                    Button {
                        enabled: device.modelData.state === BluetoothDeviceState.Connected
                                 || device.modelData.state === BluetoothDeviceState.Disconnected
                        text: device.modelData.connected ? "Disconnect" : "Connect"
                        onClicked: device.modelData.connected = !device.modelData.connected
                    }
                }
            }
        }
    }

    Group {
        title: "Devices nearby"
        description: panel.nearby.length === 0
            ? "Looking for devices… Put the device in pairing mode; see its manual for how."
            : "Put the device in pairing mode, then pair."
        visible: panel.on

        Repeater {
            model: panel.nearby

            Option {
                id: candidate
                required property var modelData
                label: modelData.name
                description: modelData.pairing ? "Pairing…" : ""

                Button {
                    text: candidate.modelData.pairing ? "Cancel" : "Pair"
                    onClicked: candidate.modelData.pairing ? candidate.modelData.cancelPair() : panel.pair(candidate.modelData)
                }
            }
        }
    }

    Item { Layout.preferredHeight: 12 }
}
