// Firewall: firewalld's zone for the network, and the services and ports
// let in through it. Changes go through firewall-cmd, both for now and
// permanently; firewalld's own polkit rules ask for an administrator's
// password.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import Quickshell
import Quickshell.Io
import ".."

Panel {
    id: panel
    title: "Firewall"

    property bool running: false
    property string zone: ""
    property var zones: []
    property var services: []
    property var ports: []
    property var allServices: []
    property string message: ""

    readonly property var zoneHelp: ({
        drop: "Lets nothing in and does not answer.",
        block: "Lets nothing in, and says so.",
        public: "For networks you do not trust: lets in only what is listed.",
        external: "For a router's outside network.",
        dmz: "For a computer reachable from outside.",
        work: "For a work network.",
        home: "For a home network: lets in a few sharing services.",
        internal: "For an inside network.",
        trusted: "Lets everything in.",
        FedoraWorkstation: "Fedora's desktop zone: lets in ports above 1024.",
        FedoraServer: "Fedora's server zone.",
    })

    function load() {
        state.running = true;
    }

    Component.onCompleted: load()

    // One line per fact, as "name: values".
    Process {
        id: state
        command: ["sh", "-c", [
            "echo \"state: $(firewall-cmd --state 2>&1)\"",
            "zone=$(firewall-cmd --get-default-zone) || exit 0",
            "echo \"zone: $zone\"",
            "echo \"zones: $(firewall-cmd --get-zones)\"",
            "echo \"services: $(firewall-cmd --zone=\"$zone\" --list-services)\"",
            "echo \"ports: $(firewall-cmd --zone=\"$zone\" --list-ports)\"",
            "echo \"all: $(firewall-cmd --get-services)\"",
        ].join("\n")]
        stdout: StdioCollector {
            onStreamFinished: {
                const f = {};
                for (const line of text.split("\n")) {
                    const i = line.indexOf(": ");
                    if (i > 0)
                        f[line.slice(0, i)] = line.slice(i + 2).trim();
                }
                const words = key => (f[key] ?? "").split(/\s+/).filter(w => w !== "");
                panel.running = f.state === "running";
                panel.zone = f.zone ?? "";
                panel.zones = words("zones");
                panel.services = words("services");
                panel.ports = words("ports");
                panel.allServices = words("all");
            }
        }
    }

    // Runs a firewall-cmd change now and permanently, then reads again.
    Process {
        id: change
        stderr: StdioCollector {
            onStreamFinished: panel.message = text.trim()
        }
        onExited: panel.load()
    }

    function apply(args) {
        message = "";
        change.command = ["sh", "-c", "firewall-cmd \"$@\" && firewall-cmd --permanent \"$@\"", "sh", ...args];
        change.running = true;
    }

    Group {
        visible: !panel.running
        Option {
            label: "The firewall is not running"
            description: "Start it with “sudo systemctl enable --now firewalld”."
        }
    }

    Group {
        visible: panel.running
        title: "Zone"
        description: panel.message

        Option {
            label: "Zone for this computer's networks"
            description: panel.zoneHelp[panel.zone] ?? ""
            ComboBox {
                implicitWidth: 220
                model: panel.zones
                currentIndex: panel.zones.indexOf(panel.zone)
                enabled: !change.running
                onActivated: i => {
                    panel.message = "";
                    change.command = ["firewall-cmd", "--set-default-zone", panel.zones[i]];
                    change.running = true;
                }
            }
        }
    }

    Group {
        visible: panel.running
        title: "Let in"
        description: "Services and ports other computers may reach in the " + panel.zone + " zone."

        Repeater {
            model: panel.services

            Option {
                id: service
                required property string modelData
                label: modelData
                description: "Service"
                Button {
                    text: "Remove"
                    enabled: !change.running
                    onClicked: panel.apply(["--zone", panel.zone, "--remove-service", service.modelData])
                }
            }
        }

        Repeater {
            model: panel.ports

            Option {
                id: port
                required property string modelData
                label: modelData
                description: "Port"
                Button {
                    text: "Remove"
                    enabled: !change.running
                    onClicked: panel.apply(["--zone", panel.zone, "--remove-port", port.modelData])
                }
            }
        }

        Option {
            label: "Add a service"
            RowLayout {
                spacing: 8
                ComboBox {
                    id: newService
                    readonly property var choices: panel.allServices.filter(s => !panel.services.includes(s))
                    implicitWidth: 220
                    model: choices
                }
                Button {
                    text: "Add"
                    enabled: !change.running && newService.currentIndex >= 0
                    onClicked: panel.apply(["--zone", panel.zone, "--add-service", newService.choices[newService.currentIndex]])
                }
            }
        }

        Option {
            label: "Add a port"
            description: "A port or a range, and tcp or udp: 8080/tcp, 60000-61000/udp."
            RowLayout {
                spacing: 8
                TextField {
                    id: newPort
                    implicitWidth: 220
                    placeholderText: "8080/tcp"
                    validator: RegularExpressionValidator { regularExpression: /[0-9]{1,5}(-[0-9]{1,5})?\/(tcp|udp|sctp|dccp)/ }
                }
                Button {
                    text: "Add"
                    enabled: !change.running && newPort.acceptableInput
                    onClicked: {
                        panel.apply(["--zone", panel.zone, "--add-port", newPort.text]);
                        newPort.text = "";
                    }
                }
            }
        }
    }

    Item { Layout.preferredHeight: 12 }
}
