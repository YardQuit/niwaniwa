// Sound: the output and input devices with their volumes, the volume of
// each application playing sound, each sound card's profile, Off among
// them, and a switch that takes a card or a device away from every
// application. Everything goes straight to PipeWire; WirePlumber remembers a
// card's profile, and niwaniwa-sound keeps what is switched off.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "../tui"
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import ".."

Panel {
    id: panel
    title: "Sound"

    readonly property var nodes: Pipewire.nodes.values.filter(n => n.audio)
    readonly property var outputs: nodes.filter(n => n.isSink && !n.isStream)
    readonly property var inputs: nodes.filter(n => !n.isSink && !n.isStream)
    readonly property var streams: nodes.filter(n => n.isStream && n.isSink === false)

    // { name, label, active, profiles: [{ name, label }] } for each sound
    // card, from pactl.
    property var cards: []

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

    Process {
        id: cardList
        running: true
        command: ["pactl", "-f", "json", "list", "cards"]
        stdout: StdioCollector {
            onStreamFinished: {
                // Nothing at all: PipeWire is not running, so there are no cards.
                if (text.trim() === "") {
                    panel.cards = [];
                    return;
                }
                try {
                    panel.cards = JSON.parse(text).map(card => ({
                        name: card.name,
                        label: card.properties["device.description"] || card.name,
                        active: card.active_profile,
                        // A profile whose device is unplugged is left out,
                        // unless it is the one in use.
                        profiles: Object.entries(card.profiles)
                            .filter(([name, profile]) => profile.available || name === card.active_profile)
                            .map(([name, profile]) => ({ name: name, label: profile.description || name })),
                    }));
                } catch (e) {
                    console.warn("Sound: cannot read pactl's list of cards: " + e);
                    panel.cards = [];
                }
            }
        }
    }

    // Every card added, removed or changed, by a plug, a profile switched
    // anywhere or a restart of WirePlumber, reads the cards again. pactl
    // reports each card as WirePlumber brings it back, so a restart is seen
    // whole however long it takes.
    Process {
        id: cardEvents
        running: true
        command: ["pactl", "subscribe"]
        onStarted: cardList.running = true
        stdout: SplitParser {
            onRead: line => {
                if (line.includes(" on card "))
                    cardReread.restart();
            }
        }
        // pactl stops when the sound server does; it is started again once
        // the server is back.
        onExited: cardEventsAgain.start()
    }

    Timer {
        id: cardEventsAgain
        interval: 2000
        onTriggered: cardEvents.running = true
    }

    // Gathers a burst of card events into one read.
    Timer {
        id: cardReread
        interval: 150
        onTriggered: {
            if (cardList.running)
                restart();
            else
                cardList.running = true;
        }
    }

    Command {
        id: setProfile
        onDone: cardList.running = true
    }

    Group {
        title: "Sound cards"
        description: setProfile.error !== "" ? setProfile.error
            : "What each card is used for. Off turns a card off, so its devices leave the lists above."
        visible: panel.cards.length > 0

        Repeater {
            model: panel.cards

            Option {
                id: card
                required property var modelData
                label: modelData.label
                ComboBox {
                    implicitWidth: 320
                    enabled: !setProfile.busy
                    model: card.modelData.profiles.map(p => p.label)
                    currentIndex: card.modelData.profiles.findIndex(p => p.name === card.modelData.active)
                    onActivated: i => {
                        setProfile.run(["pactl", "set-card-profile", card.modelData.name,
                            card.modelData.profiles[i].name]);
                        currentIndex = Qt.binding(() =>
                            card.modelData.profiles.findIndex(p => p.name === card.modelData.active));
                    }
                }
            }
        }
    }

    // { kind, name, label } for each card and device switched off with
    // niwaniwa-sound, read from the list it keeps (one tab-separated line
    // each) and read again whenever it changes, from here or elsewhere.
    // PipeWire no longer knows them, so this list is the only place they can
    // be switched on again from.
    property var switchedOff: []

    FileView {
        id: offFile
        path: Settings.configHome + "/niwaniwa/sound-off"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: panel.switchedOff = text().split("\n").filter(l => l !== "").map(line => {
            const [kind, name, label] = line.split("\t");
            return { kind: kind, name: name, label: label };
        })
        onLoadFailed: panel.switchedOff = []
    }

    // What the switch of an entry is about: a whole card, or one device of a
    // card, which plays (alsa_output.*) or records (alsa_input.*).
    function kindText(entry) {
        if (entry.kind === "card")
            return "Sound card";
        return entry.name.startsWith("alsa_output.") ? "Output" : "Input";
    }

    Command {
        id: switchDevice
        // The file may not have existed to be watched before this change.
        onDone: offFile.reload()
    }

    Group {
        title: "Available to applications"
        visible: !panel.compact
        description: switchDevice.error !== "" ? switchDevice.error
            : switchDevice.busy ? "Restarting the sound service…"
            : "A card or device switched off is gone for every application, also after a restart "
              + "and when it is plugged in again. Switching restarts the sound service, so sound "
              + "stops for a moment."

        Repeater {
            // Only ALSA cards and devices, USB and HDMI among them; Bluetooth
            // ones belong to the Bluetooth panel.
            model: {
                const off = panel.switchedOff.map(e => e.name);
                const present = [
                    ...panel.cards.map(c => ({ kind: "card", name: c.name, label: c.label })),
                    ...panel.outputs.concat(panel.inputs)
                        .map(n => ({ kind: "device", name: n.name, label: panel.label(n) })),
                ].filter(e => e.name.startsWith("alsa_") && !off.includes(e.name));
                return present.map(e => Object.assign(e, { on: true }))
                    .concat(panel.switchedOff.map(e => Object.assign({}, e, { on: false })));
            }

            Option {
                id: entry
                required property var modelData
                label: modelData.label
                description: panel.kindText(modelData) + (modelData.on ? "" : ", switched off")
                Switch {
                    enabled: !switchDevice.busy
                    checked: entry.modelData.on
                    onToggled: {
                        switchDevice.run(checked ? ["niwaniwa-sound", "on", entry.modelData.name]
                            : ["niwaniwa-sound", "off", entry.modelData.kind, entry.modelData.name,
                                entry.modelData.label]);
                        checked = Qt.binding(() => entry.modelData.on);
                    }
                }
            }
        }
    }

    Item { Layout.preferredHeight: 12 }
}
