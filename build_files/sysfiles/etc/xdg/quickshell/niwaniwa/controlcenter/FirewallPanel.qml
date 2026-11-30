// Firewall: firewalld on or off, its zone for the network, the services and
// ports let in through it, and rules for single addresses or networks.
// Switching it goes through niwaniwa-admin and pkexec; every other change
// goes through firewall-cmd, both for now and permanently, and firewalld's
// own polkit rules ask for an administrator's password.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "../tui"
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
    property var rules: []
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

    readonly property var actions: [
        { label: "Allow", rule: "accept" },
        { label: "Refuse", rule: "reject" },
        { label: "Ignore", rule: "drop" },
    ]

    // A firewalld rich rule in words: "Refuse ssh from 10.0.0.0/8".
    function describe(rule) {
        const action = actions.find(a => new RegExp(" " + a.rule + "( |$)").test(rule));
        const service = rule.match(/service name="([^"]+)"/);
        const port = rule.match(/port port="([^"]+)" protocol="([^"]+)"/);
        const source = rule.match(/source (NOT )?address="([^"]+)"/);
        const what = service ? service[1] : port ? port[1] + "/" + port[2] : "everything";
        const from = source ? (source[1] ? " from anywhere but " : " from ") + source[2] : "";
        return (action ? action.label : "Rule") + ": " + what + from;
    }

    // The rich rule for a choice in "Add a rule"; every part is checked by
    // its field's validator, so nothing in it can hold a quote.
    function richRule(action, service, port, address) {
        const parts = ["rule"];
        if (address !== "") {
            parts.push(address.includes(":") ? "family=\"ipv6\"" : "family=\"ipv4\"");
            parts.push("source address=\"" + address + "\"");
        }
        if (service !== "")
            parts.push("service name=\"" + service + "\"");
        if (port !== "") {
            const [number, protocol] = port.split("/");
            parts.push("port port=\"" + number + "\" protocol=\"" + protocol + "\"");
        }
        parts.push(action);
        return parts.join(" ");
    }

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
            "firewall-cmd --zone=\"$zone\" --list-rich-rules | sed 's/^/rule: /'",
        ].join("\n")]
        stdout: StdioCollector {
            onStreamFinished: {
                const f = {};
                const rules = [];
                for (const line of text.split("\n")) {
                    const i = line.indexOf(": ");
                    if (i <= 0)
                        continue;
                    if (line.startsWith("rule: "))
                        rules.push(line.slice(i + 2).trim());
                    else
                        f[line.slice(0, i)] = line.slice(i + 2).trim();
                }
                const words = key => (f[key] ?? "").split(/\s+/).filter(w => w !== "");
                panel.running = f.state === "running";
                panel.zone = f.zone ?? "";
                panel.zones = words("zones");
                panel.services = words("services");
                panel.ports = words("ports");
                panel.allServices = words("all");
                panel.rules = rules;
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

    // Switches firewalld on or off, now and at boot.
    Process {
        id: power
        stderr: StdioCollector {
            onStreamFinished: if (text.trim() !== "") panel.message = text.trim().replace(/^niwaniwa-admin: /, "")
        }
        onExited: panel.load()
    }

    Group {
        description: panel.running ? "" : panel.message

        Option {
            label: "Firewall"
            description: panel.running
                ? "Other computers reach only what is let in below."
                : "Off: other computers can reach every service this computer runs."
            Switch {
                checked: panel.running
                enabled: !power.running && !state.running
                onToggled: {
                    panel.message = "";
                    power.command = ["pkexec", "/usr/libexec/niwaniwa-admin", "firewall", checked ? "on" : "off"];
                    power.running = true;
                    checked = Qt.binding(() => panel.running);
                }
            }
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

    Group {
        visible: panel.running
        title: "Rules"
        description: "For one address or network. Refuse and Ignore come before everything let in above."

        Repeater {
            model: panel.rules

            Option {
                id: rule
                required property string modelData
                label: panel.describe(modelData)
                description: modelData
                Button {
                    text: "Remove"
                    enabled: !change.running
                    onClicked: panel.apply(["--zone", panel.zone, "--remove-rich-rule", rule.modelData])
                }
            }
        }

        Option {
            label: "Add a rule"
            description: "What to do, and with what."
            RowLayout {
                spacing: 8
                ComboBox {
                    id: ruleAction
                    implicitWidth: 110
                    model: panel.actions.map(a => a.label)
                }
                ComboBox {
                    id: ruleKind
                    implicitWidth: 140
                    model: ["Everything", "A service", "A port"]
                }
                ComboBox {
                    id: ruleService
                    visible: ruleKind.currentIndex === 1
                    implicitWidth: 180
                    model: panel.allServices
                }
                TextField {
                    id: rulePort
                    visible: ruleKind.currentIndex === 2
                    implicitWidth: 180
                    placeholderText: "8080/tcp"
                    validator: RegularExpressionValidator { regularExpression: /[0-9]{1,5}(-[0-9]{1,5})?\/(tcp|udp|sctp|dccp)/ }
                }
            }
        }

        Option {
            label: "From"
            description: "An address or a network, 192.168.1.20 or 192.168.1.0/24; empty for anywhere."
            RowLayout {
                spacing: 8
                TextField {
                    id: ruleAddress
                    implicitWidth: 220
                    placeholderText: "anywhere"
                    validator: RegularExpressionValidator {
                        regularExpression: /([0-9]{1,3}(\.[0-9]{1,3}){3}(\/[0-9]{1,2})?|[0-9A-Fa-f:]*:[0-9A-Fa-f:]*(\/[0-9]{1,3})?)?/
                    }
                }
                Button {
                    text: "Add"
                    // A rule for everything from anywhere would undo the zone.
                    enabled: !change.running && ruleAddress.acceptableInput
                        && (ruleKind.currentIndex !== 0 || ruleAddress.text !== "")
                        && (ruleKind.currentIndex !== 1 || ruleService.currentIndex >= 0)
                        && (ruleKind.currentIndex !== 2 || rulePort.acceptableInput)
                    onClicked: {
                        panel.apply(["--zone", panel.zone, "--add-rich-rule", panel.richRule(
                            panel.actions[ruleAction.currentIndex].rule,
                            ruleKind.currentIndex === 1 ? panel.allServices[ruleService.currentIndex] : "",
                            ruleKind.currentIndex === 2 ? rulePort.text : "",
                            ruleAddress.text)]);
                        rulePort.text = "";
                        ruleAddress.text = "";
                    }
                }
            }
        }
    }

    Item { Layout.preferredHeight: 12 }
}
