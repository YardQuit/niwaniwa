// Firewall: firewalld on or off; the profile, which is firewalld's zone for
// the computer's networks; simple rules (the services and ports let in, and
// rules for one address or network made from a form); and custom rules,
// firewalld rich rules typed in full; and the ssh server: on or off, root
// login, and keys only.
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
    // firewalld's LogDenied: which refused packets it logs.
    property string logDenied: "off"
    property bool showLog: false
    // The ssh server: running, whether root may log in, whether passwords
    // are taken, and how many keys this account lists in authorized_keys.
    property bool sshOn: false
    property bool sshRoot: true
    property bool sshPasswords: true
    property int sshKeys: 0
    // The custom rule being added, until firewalld answers.
    property string pendingCustom: ""

    // The zones as profiles: a plain name each, the likely ones first; any
    // other zone firewalld has follows under its own name.
    readonly property var profiles: [
        { zone: "home", name: "Home" },
        { zone: "work", name: "Work" },
        { zone: "public", name: "Public" },
        { zone: "FedoraWorkstation", name: "Fedora desktop" },
        { zone: "drop", name: "Strict" },
        { zone: "block", name: "Block" },
        { zone: "trusted", name: "Trusted" },
    ]
    readonly property var profileList: profiles.filter(p => zones.includes(p.zone))
    readonly property var otherZones: zones.filter(z => !profiles.some(p => p.zone === z))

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

    // Whether the "Add a rule" form could have made this rule: it is then
    // listed with the simple rules, else with the custom ones.
    function isSimple(rule) {
        const action = actions.find(a => rule.endsWith(" " + a.rule));
        const service = rule.match(/ service name="([^"]+)"/);
        const port = rule.match(/ port port="([^"]+)" protocol="([^"]+)"/);
        const source = rule.match(/ source address="([^"]+)"/);
        if (!action || !source)
            return false;
        return rule === richRule(action.rule, service ? service[1] : "", port ? port[1] + "/" + port[2] : "", source[1]);
    }

    function setZone(zone) {
        message = "";
        change.command = ["firewall-cmd", "--set-default-zone", zone];
        change.running = true;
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
            "echo \"logdenied: $(firewall-cmd --get-log-denied 2>/dev/null)\"",
            "echo \"sshd: $(systemctl is-active sshd.service 2>/dev/null)\"",
            // niwaniwa-admin's copy: sshd_config.d itself is root's alone.
            "echo \"sshroot: $(sed -n 's/^root=//p' /etc/niwaniwa/ssh 2>/dev/null)\"",
            "echo \"sshpasswords: $(sed -n 's/^passwords=//p' /etc/niwaniwa/ssh 2>/dev/null)\"",
            "echo \"sshkeys: $(grep -cE '^(ssh-|ecdsa-|sk-)' ~/.ssh/authorized_keys 2>/dev/null || echo 0)\"",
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
                panel.logDenied = f.logdenied ?? "off";
                panel.sshOn = f.sshd === "active";
                // Without niwaniwa's file, Fedora's defaults: root with a key, passwords taken.
                panel.sshRoot = (f.sshroot || "yes") === "yes";
                panel.sshPasswords = (f.sshpasswords || "yes") === "yes";
                panel.sshKeys = parseInt(f.sshkeys) || 0;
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
        // A custom rule's field empties only once firewalld took the rule.
        onExited: exitCode => {
            if (exitCode === 0 && customRule.text.trim() === panel.pendingCustom)
                customRule.text = "";
            panel.pendingCustom = "";
            panel.load();
        }
    }

    function apply(args) {
        message = "";
        change.command = ["sh", "-c", "firewall-cmd \"$@\" && firewall-cmd --permanent \"$@\"", "sh", ...args];
        change.running = true;
    }

    // Sets the ssh server through niwaniwa-admin: on, root login, passwords.
    function setSsh(on, root, passwords) {
        message = "";
        power.command = ["pkexec", "/usr/libexec/niwaniwa-admin", "ssh", on ? "on" : "off",
                         root ? "yes" : "no", passwords ? "yes" : "no"];
        power.running = true;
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
        description: panel.message

        Option {
            label: "Firewall"
            description: panel.running
                ? "Other computers reach only what is let in below."
                : "Off: other computers can reach every service this computer runs."
            RowLayout {
                spacing: 8
                Button {
                    visible: panel.running
                    text: "Log"
                    checked: panel.showLog
                    onClicked: panel.showLog = !panel.showLog
                }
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
    }

    FirewallLog {
        visible: panel.running && panel.showLog
        active: visible
        logDenied: panel.logDenied
        onLogDeniedChosen: value => {
            panel.message = "";
            change.command = ["firewall-cmd", "--set-log-denied=" + value];
            change.running = true;
        }
    }

    Group {
        visible: panel.running
        title: "Profile"
        description: "How much other computers on your networks may reach. Rules below belong to the profile chosen."

        Repeater {
            model: panel.profileList

            Option {
                id: profile
                required property var modelData
                label: modelData.name
                description: (panel.zoneHelp[modelData.zone] ?? "") + " (zone " + modelData.zone + ")"
                RadioButton {
                    checked: panel.zone === profile.modelData.zone
                    enabled: !change.running
                    onClicked: panel.setZone(profile.modelData.zone)
                }
            }
        }

        Option {
            visible: panel.otherZones.length > 0
            label: "Other zone"
            description: panel.otherZones.includes(panel.zone) ? panel.zoneHelp[panel.zone] ?? "" : "Zones for servers and routers."
            ComboBox {
                implicitWidth: 200
                model: ["None of these"].concat(panel.otherZones)
                currentIndex: panel.otherZones.indexOf(panel.zone) + 1
                enabled: !change.running
                onActivated: i => { if (i > 0) panel.setZone(panel.otherZones[i - 1]); }
            }
        }
    }

    Group {
        visible: panel.running
        title: "Simple rules: let in"
        description: "Services and ports other computers may reach."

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
        title: "Simple rules: one address or network"
        description: "Refuse and Ignore come before everything let in above."

        Repeater {
            model: panel.rules.filter(r => panel.isSimple(r))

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

    Group {
        title: "SSH"
        description: panel.sshKeys > 0
            ? "Keys in your ~/.ssh/authorized_keys: " + panel.sshKeys + "."
            : "No key in your ~/.ssh/authorized_keys yet: add one from the other computer (ssh-copy-id) before turning on keys only."

        Option {
            label: "Allow ssh connections"
            description: "Runs the ssh server and lets ssh in through the firewall."
            Switch {
                checked: panel.sshOn
                enabled: !power.running
                onToggled: {
                    panel.setSsh(checked, panel.sshRoot, panel.sshPasswords);
                    checked = Qt.binding(() => panel.sshOn);
                }
            }
        }
        Option {
            label: "Root may log in"
            description: "With a key only, never a password."
            Switch {
                checked: panel.sshRoot
                enabled: !power.running
                onToggled: {
                    panel.setSsh(panel.sshOn, checked, panel.sshPasswords);
                    checked = Qt.binding(() => panel.sshRoot);
                }
            }
        }
        Option {
            label: "Keys only"
            description: "No passwords over ssh; logging in at this computer still takes yours."
            Switch {
                checked: !panel.sshPasswords
                // Turning it on with no key would shut this account out over ssh.
                enabled: !power.running && (panel.sshKeys > 0 || !checked)
                onToggled: {
                    panel.setSsh(panel.sshOn, panel.sshRoot, !checked);
                    checked = Qt.binding(() => !panel.sshPasswords);
                }
            }
        }
    }

    Group {
        visible: panel.running
        title: "Custom rules"
        description: "firewalld rich rules, typed in full (man firewalld.richlanguage). A rule firewalld does not accept is not added, and its message shows at the top."

        Repeater {
            model: panel.rules.filter(r => !panel.isSimple(r))

            Option {
                id: custom
                required property string modelData
                label: panel.describe(modelData)
                description: modelData
                Button {
                    text: "Remove"
                    enabled: !change.running
                    onClicked: panel.apply(["--zone", panel.zone, "--remove-rich-rule", custom.modelData])
                }
            }
        }

        Option {
            label: "Add a custom rule"
            description: "For example: rule family=\"ipv4\" source address=\"10.0.0.0/8\" port port=\"22\" protocol=\"tcp\" accept"
            RowLayout {
                spacing: 8
                TextField {
                    id: customRule
                    implicitWidth: 300
                    placeholderText: "rule ..."
                    validator: RegularExpressionValidator { regularExpression: /rule .+/ }
                    onAccepted: if (addCustom.enabled) addCustom.clicked()
                }
                Button {
                    id: addCustom
                    text: "Add"
                    enabled: !change.running && customRule.acceptableInput
                    onClicked: {
                        panel.pendingCustom = customRule.text.trim();
                        panel.apply(["--zone", panel.zone, "--add-rich-rule", panel.pendingCustom]);
                    }
                }
            }
        }
    }

    Item { Layout.preferredHeight: 12 }
}
