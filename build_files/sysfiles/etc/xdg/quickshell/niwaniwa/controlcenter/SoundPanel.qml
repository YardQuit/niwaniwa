// Sound: the output and input devices with their volumes, and the volume of
// each application playing sound. Everything goes straight to PipeWire.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "../tui"
import Quickshell
import Quickshell.Services.Pipewire
import ".."

Panel {
    id: panel
    title: "Sound"

    readonly property var nodes: Pipewire.nodes.values.filter(n => n.audio)
    readonly property var outputs: nodes.filter(n => n.isSink && !n.isStream)
    readonly property var inputs: nodes.filter(n => !n.isSink && !n.isStream)
    readonly property var streams: nodes.filter(n => n.isStream && n.isSink === false)

    function label(node) {
        return node.description || node.nickname || node.name;
    }

    // PipeWire only keeps a node's volume up to date while it is tracked.
    PwObjectTracker {
        objects: panel.nodes
    }

    component Device: Group {
        id: device
        property var devices: []
        property var current: null
        property bool output: true

        Option {
            label: device.output ? "Output device" : "Input device"
            visible: device.devices.length > 0
            ComboBox {
                implicitWidth: 300
                model: device.devices.map(d => panel.label(d))
                currentIndex: device.devices.indexOf(device.current)
                onActivated: i => {
                    if (device.output)
                        Pipewire.preferredDefaultAudioSink = device.devices[i];
                    else
                        Pipewire.preferredDefaultAudioSource = device.devices[i];
                }
            }
        }

        Option {
            label: "Volume"
            visible: device.current !== null
            RowLayout {
                spacing: 8
                Slider {
                    implicitWidth: 240
                    from: 0
                    to: 1.5
                    value: device.current?.audio?.volume ?? 0
                    onMoved: if (device.current) device.current.audio.volume = value
                }
                Label {
                    Layout.preferredWidth: 48
                    text: Math.round((device.current?.audio?.volume ?? 0) * 100) + " %"
                }
            }
        }

        Option {
            label: device.output ? "Mute" : "Mute the microphone"
            visible: device.current !== null
            Switch {
                checked: device.current?.audio?.muted ?? false
                onToggled: if (device.current) device.current.audio.muted = checked
            }
        }

        Option {
            visible: device.devices.length === 0
            label: device.output ? "No output device found" : "No input device found"
        }
    }

    Device {
        title: "Output"
        output: true
        devices: panel.outputs
        current: Pipewire.defaultAudioSink
    }

    Device {
        title: "Input"
        output: false
        devices: panel.inputs
        current: Pipewire.defaultAudioSource
    }

    Group {
        title: "Applications"
        description: panel.streams.length === 0 ? "No application is playing sound." : ""

        Repeater {
            model: panel.streams

            Option {
                id: stream
                required property var modelData
                label: modelData.properties["application.name"] || panel.label(modelData)
                description: modelData.properties["media.name"] || ""
                RowLayout {
                    spacing: 8
                    Slider {
                        implicitWidth: 240
                        from: 0
                        to: 1.5
                        value: stream.modelData.audio.volume
                        onMoved: stream.modelData.audio.volume = value
                    }
                    Label {
                        Layout.preferredWidth: 48
                        text: Math.round(stream.modelData.audio.volume * 100) + " %"
                    }
                }
            }
        }
    }

    Item { Layout.preferredHeight: 12 }
}
