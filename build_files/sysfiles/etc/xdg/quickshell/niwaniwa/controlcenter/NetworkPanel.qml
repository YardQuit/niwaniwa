// Network: Wi-Fi on or off and its networks, the wired connections, and the
// connection editor for everything else (VPN, enterprise Wi-Fi, fixed
// addresses). Everything goes to NetworkManager, which keeps the saved
// connections and their passwords.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "../tui"
import Quickshell
import Quickshell.Networking
import ".."

Panel {
    id: panel
    title: "Network"

    readonly property var devices: Networking.devices.values
    readonly property var wifiDevices: devices.filter(d => d.type === DeviceType.Wifi)
    readonly property var wiredDevices: devices.filter(d => d.type === DeviceType.Wired)

    // Security that needs more than a password: certificates, user names.
    readonly property var enterprise: [WifiSecurityType.WpaEap, WifiSecurityType.Wpa2Eap, WifiSecurityType.Wpa3SuiteB192,
                                       WifiSecurityType.Leap, WifiSecurityType.DynamicWep]

    function stateText(state) {
        switch (state) {
        case ConnectionState.Connecting: return "Connecting…";
        case ConnectionState.Connected: return "Connected";
        case ConnectionState.Disconnecting: return "Disconnecting…";
        default: return "";
        }
    }

    // Connected first, then saved networks, then by signal strength.
    function sorted(networks) {
        return networks.filter(n => n.name !== "").sort((a, b) =>
            (b.connected - a.connected) || (b.known - a.known) || (b.signalStrength - a.signalStrength));
    }

    Group {
        title: "Internet"
        visible: Networking.canCheckConnectivity && Networking.connectivityCheckEnabled

        Option {
            label: ({
                [NetworkConnectivity.Full]: "Connected to the internet",
                [NetworkConnectivity.Limited]: "Connected, but the internet cannot be reached",
                [NetworkConnectivity.Portal]: "The network asks you to sign in",
                [NetworkConnectivity.None]: "Not connected",
            })[Networking.connectivity] ?? "Checking…"
            Button {
                text: "Check again"
                onClicked: Networking.checkConnectivity()
            }
        }
    }

    Repeater {
        model: panel.wifiDevices

        Group {
            id: wifi
            required property var modelData
            title: panel.wifiDevices.length > 1 ? "Wi-Fi (" + modelData.name + ")" : "Wi-Fi"

            // Scan only while the panel is open.
            Binding {
                target: wifi.modelData
                property: "scannerEnabled"
                value: Networking.wifiEnabled
            }

            Option {
                label: "Wi-Fi"
                description: Networking.wifiHardwareEnabled ? "" : "Turned off by the computer's wireless switch or key."
                Switch {
                    enabled: Networking.wifiHardwareEnabled
                    checked: Networking.wifiEnabled
                    onToggled: Networking.wifiEnabled = checked
                }
            }

            // The network waiting for its password, in a row of its own so
            // that the list below can re-sort while it is typed.
            property var pending: null
            property string message: ""

            Option {
                visible: wifi.pending !== null
                label: "Password for " + (wifi.pending?.name ?? "")
                description: wifi.message
                RowLayout {
                    spacing: 8
                    TextField {
                        id: password
                        implicitWidth: 200
                        echoMode: TextInput.Password
                        onVisibleChanged: { text = ""; if (visible) forceActiveFocus(); }
                        onAccepted: if (text !== "") wifi.pending.connectWithPsk(text)
                    }
                    Button {
                        text: "Cancel"
                        onClicked: { wifi.pending = null; wifi.message = ""; }
                    }
                    Button {
                        text: "Connect"
                        highlighted: true
                        enabled: password.text !== ""
                        onClicked: wifi.pending.connectWithPsk(password.text)
                    }
                }
            }

            Option {
                visible: wifi.pending === null && wifi.message !== ""
                label: wifi.message
            }

            Repeater {
                model: Networking.wifiEnabled ? panel.sorted(wifi.modelData.networks.values) : []

                Option {
                    id: network
                    required property var modelData
                    readonly property bool isEnterprise: panel.enterprise.includes(modelData.security)
                    readonly property bool isOpen: modelData.security === WifiSecurityType.Open
                                                   || modelData.security === WifiSecurityType.Owe

                    label: modelData.name
                    description: [
                        panel.stateText(modelData.state) || (modelData.known ? "Saved" : ""),
                        isOpen ? "Open" : isEnterprise ? "Enterprise, set up in the connection editor" : "",
                    ].filter(s => s !== "").join(" · ")

                    Connections {
                        target: network.modelData
                        function onConnectionFailed(reason) {
                            if (reason === ConnectionFailReason.NoSecrets && !network.isEnterprise) {
                                wifi.message = wifi.pending === network.modelData ? "Wrong password, try again." : "";
                                wifi.pending = network.modelData;
                            } else {
                                wifi.message = "Could not connect to " + network.modelData.name + ".";
                            }
                        }
                        function onConnectedChanged() {
                            if (network.modelData.connected && wifi.pending === network.modelData) {
                                wifi.pending = null;
                                wifi.message = "";
                            }
                        }
                    }

                    RowLayout {
                        spacing: 8

                        Label {
                            Layout.preferredWidth: 44
                            horizontalAlignment: Text.AlignRight
                            text: Math.round(network.modelData.signalStrength * 100) + " %"
                            color: Theme.muted
                        }
                        Button {
                            visible: network.modelData.known
                            text: "Forget"
                            onClicked: network.modelData.forget()
                        }
                        Button {
                            enabled: !network.modelData.stateChanging
                            text: network.modelData.connected ? "Disconnect" : "Connect"
                            onClicked: {
                                wifi.message = "";
                                if (network.modelData.connected)
                                    network.modelData.disconnect();
                                else if (network.isEnterprise && !network.modelData.known)
                                    Quickshell.execDetached(["nm-connection-editor", "--create", "--type=802-11-wireless"]);
                                else
                                    network.modelData.connect();
                            }
                        }
                    }
                }
            }
        }
    }

    Repeater {
        model: panel.wiredDevices

        Group {
            id: wired
            required property var modelData
            title: panel.wiredDevices.length > 1 ? "Wired (" + modelData.name + ")" : "Wired"

            Option {
                label: "Ethernet"
                description: !wired.modelData.hasLink ? "Cable unplugged"
                    : wired.modelData.connected ? "Connected, " + wired.modelData.linkSpeed + " Mb/s"
                    : panel.stateText(wired.modelData.state) || "Cable plugged in"
                Button {
                    visible: wired.modelData.hasLink && wired.modelData.network !== null
                    text: wired.modelData.connected ? "Disconnect" : "Connect"
                    onClicked: wired.modelData.connected ? wired.modelData.disconnect() : wired.modelData.network.connect()
                }
            }
        }
    }

    Group {
        title: "Other connections"
        description: "VPN, enterprise Wi-Fi, hidden networks, fixed addresses and DNS servers."

        Option {
            label: "Connection editor"
            Button {
                text: "Open"
                onClicked: Quickshell.execDetached(["nm-connection-editor"])
            }
        }
    }

    Group {
        visible: panel.devices.length === 0
        Option {
            label: "No network device found"
        }
    }

    Item { Layout.preferredHeight: 12 }
}
