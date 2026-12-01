// About: the computer's name, the system and its image, the hardware, and
// updates. Updates come as new images: the image's timer downloads and
// stages them, and they are used after a restart. rpm-ostree reports which
// image is running and which is staged; Updater asks for a newer one and
// downloads it.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "../tui"
import Quickshell
import Quickshell.Io
import ".."

Panel {
    id: panel
    title: "About"

    // "key=value" facts gathered by the script below.
    property var facts: ({})
    // rpm-ostree's deployments: the booted one and a staged one, if any.
    property var booted: null
    property var staged: null

    function load() {
        gather.running = true;
        status.running = true;
    }

    Component.onCompleted: load()

    Process {
        id: gather
        command: ["sh", "-c", [
            ". /etc/os-release",
            "echo \"system=${PRETTY_NAME:-Linux}\"",
            "echo \"hostname=$(hostnamectl hostname 2>/dev/null || hostname)\"",
            "echo \"kernel=$(uname -r)\"",
            "echo \"cpu=$(sed -n 's/^model name[[:space:]]*: //p' /proc/cpuinfo | head -n 1)\"",
            "echo \"cores=$(nproc)\"",
            "echo \"memory=$(awk '/^MemTotal/ { printf \"%.1f GB\", $2 / 1048576 }' /proc/meminfo)\"",
            "echo \"disk=$(df -h --output=size,avail /var 2>/dev/null | awk 'NR == 2 { print $2 \" free of \" $1 }')\"",
            "command -v lspci >/dev/null && echo \"graphics=$(lspci -mm 2>/dev/null"
                + " | awk -F'\"' '/VGA|3D|Display/ { print $6 \" \" $8 }' | paste -sd ';')\"",
            "true",
        ].join("\n")]
        stdout: StdioCollector {
            onStreamFinished: {
                const f = {};
                for (const line of text.split("\n")) {
                    const i = line.indexOf("=");
                    if (i > 0)
                        f[line.slice(0, i)] = line.slice(i + 1);
                }
                panel.facts = f;
            }
        }
    }

    Process {
        id: status
        command: ["rpm-ostree", "status", "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text).deployments ?? [];
                    panel.booted = d.find(x => x.booted) ?? null;
                    panel.staged = d.find(x => x.staged) ?? null;
                } catch (e) {
                    panel.booted = null;
                    panel.staged = null;
                }
            }
        }
    }

    Connections {
        target: Updater
        function onFinished() { status.running = true; }
    }

    // Starts an update check or download, which goes on if another panel is
    // opened; see Updater.
    function runUpdate(verb) {
        Updater.run(verb);
    }

    Process {
        id: rename
        onExited: panel.load()
    }

    function image(deployment) {
        if (!deployment)
            return "";
        const ref = String(deployment["container-image-reference"] ?? "").replace(/^[^:]*:(docker:\/\/)?/, "");
        return ref + (deployment.version ? ", version " + deployment.version : "");
    }

    Group {
        Option {
            label: "Computer name"
            description: "How the computer is known on the network. Asks for an administrator's password."
            RowLayout {
                spacing: 8
                TextField {
                    id: hostname
                    implicitWidth: 220
                    text: panel.facts.hostname ?? ""
                    validator: RegularExpressionValidator { regularExpression: /[A-Za-z0-9][A-Za-z0-9-]{0,62}/ }
                }
                Button {
                    text: "Rename"
                    enabled: hostname.acceptableInput && hostname.text !== (panel.facts.hostname ?? "")
                    onClicked: {
                        rename.command = ["hostnamectl", "set-hostname", hostname.text];
                        rename.running = true;
                    }
                }
            }
        }
    }

    Group {
        title: "System"

        Option { label: "System"; description: panel.facts.system ?? "" }
        Option { label: "Image"; description: panel.image(panel.booted) || "Unknown" }
        Option { label: "Kernel"; description: panel.facts.kernel ?? "" }
    }

    Group {
        title: "Hardware"

        Option { label: "Processor"; description: (panel.facts.cpu ?? "") + " (" + (panel.facts.cores ?? "?") + " threads)" }
        Option { label: "Memory"; description: panel.facts.memory ?? "" }
        Option { label: "Disk"; description: panel.facts.disk ?? "" }
        Option {
            visible: (panel.facts.graphics ?? "") !== ""
            label: "Graphics"
            description: (panel.facts.graphics ?? "").split(";").join("\n")
        }
    }

    Group {
        title: "Updates"
        description: "New images are downloaded by themselves and used after a restart."

        Option {
            visible: panel.staged !== null
            label: "An update is ready"
            description: panel.image(panel.staged) + ". It is used after a restart."
            Button {
                text: "Restart now"
                onClicked: Quickshell.execDetached(["systemctl", "reboot"])
            }
        }

        Option {
            label: "Check for a newer image"
            description: Updater.state
            RowLayout {
                spacing: 8
                Button {
                    readonly property bool downloading: Updater.busy && Updater.verb === "download"
                    text: downloading ? "Downloading…" : "Download"
                    visible: Updater.found === "available" || downloading
                    enabled: !Updater.busy
                    highlighted: true
                    onClicked: panel.runUpdate("download")
                }
                Button {
                    text: "Check"
                    enabled: !Updater.busy
                    onClicked: panel.runUpdate("check")
                }
            }
        }
    }

    Item { Layout.preferredHeight: 12 }
}
