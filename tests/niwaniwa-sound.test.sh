#!/usr/bin/bash
#
# Checks niwaniwa-sound, which keeps the list of sound cards and devices
# switched off and writes WirePlumber's rules from it.
#
# Usage:
#   ./tests/niwaniwa-sound.test.sh
#
# Everything runs in a temporary directory: HOME and XDG_CONFIG_HOME point
# there. systemctl is a stub that records each call instead of restarting the
# host's WirePlumber, and fails while the file "restart-fails" exists.
#
# set -e is deliberately absent: this reports rather than aborts.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BIN="${ROOT}/build_files/sysfiles/usr/bin"

PASS=0
FAIL=0
## Records a check that passed; $1 says what was checked.
ok()   { echo "  ok    $1"; PASS=$((PASS + 1)); }
## Records a check that failed; $1 says what was checked and why it failed.
fail() { echo "  FAIL  $1"; FAIL=$((FAIL + 1)); }
check() {  # $1: description, $2: expected, $3: actual
    if [ "$2" = "$3" ]; then ok "$1"; else fail "$1 (expected '$2', got '$3')"; fi
}

WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT

export HOME="${WORK}/home" XDG_CONFIG_HOME="${WORK}/home/.config"
mkdir -p "${HOME}" "${WORK}/stubs"
cat > "${WORK}/stubs/systemctl" <<STUB
#!/usr/bin/bash
echo "\$*" >> "${WORK}/restarts"
[ ! -e "${WORK}/restart-fails" ] || { echo "Failed to connect to bus" >&2; exit 1; }
STUB
chmod +x "${WORK}/stubs/systemctl"
export PATH="${BIN}:${WORK}/stubs:${PATH}"

LIST="${XDG_CONFIG_HOME}/niwaniwa/sound-off"
RULES="${XDG_CONFIG_HOME}/wireplumber/wireplumber.conf.d/90-niwaniwa-sound-off.conf"
CARD="alsa_card.usb-Generic_USB_Audio-00"
HDMI="alsa_output.pci-0000_00_1f.3.hdmi-stereo"

restarts() {  # prints how many times WirePlumber was restarted so far
    if [ -f "${WORK}/restarts" ]; then wc -l < "${WORK}/restarts"; else echo 0; fi
}

disabled() {  # $1: a node name; true when a node rule in the rule file matches it
    local value
    while IFS= read -r value; do
        if [[ ${value} == "~"* ]]; then
            ## SPA-JSON doubles each backslash; the regex has single ones.
            grep -Eq -- "$(sed 's/\\\\/\\/g' <<< "${value#\~}")" <<< "$1" && return 0
        elif [ "${value}" = "$1" ]; then
            return 0
        fi
    done < <(sed -n 's/.*node\.name = "\(.*\)" }.*/\1/p' "${RULES}" 2>/dev/null)
    return 1
}

check_disabled() {  # $1: node name, $2: "yes" when it should be disabled
    local got=no
    disabled "$1" && got=yes
    check "$1 disabled: $2" "$2" "${got}"
}

echo "nothing switched off"
check "the list is empty" "" "$(niwaniwa-sound)"
[ ! -e "${RULES}" ] && ok "no rule file" || fail "a rule file exists"

echo "a card and a device switched off"
niwaniwa-sound off card "${CARD}" "USB Audio"
niwaniwa-sound off device "${HDMI}" "HDMI / DisplayPort"
check "both are listed" "card	${CARD}	USB Audio
device	${HDMI}	HDMI / DisplayPort" "$(niwaniwa-sound)"
rules="$(cat "${RULES}" 2>/dev/null)"
grep -qF "device.name = \"${CARD}\"" <<< "${rules}" && ok "the card is matched by device.name" \
    || fail "the card is matched by device.name"
grep -qF "device.disabled = true" <<< "${rules}" && ok "the card is disabled" || fail "the card is disabled"
grep -qF "node.disabled = true" <<< "${rules}" && ok "the device is disabled" || fail "the device is disabled"
check "each change restarts WirePlumber" "2" "$(restarts)"
check "the restart is of the user's WirePlumber" "--user restart wireplumber.service" \
    "$(tail -n 1 "${WORK}/restarts")"

echo "the device stays off under another profile of its card"
check_disabled "${HDMI}" yes
check_disabled "alsa_output.pci-0000_00_1f.3.hdmi-surround" yes
check_disabled "alsa_output.pci-0000_00_1f.3.hdmi-surround71" yes
check_disabled "alsa_output.pci-0000_00_1f.3.hdmi-stereo-extra1" no
check_disabled "alsa_output.pci-0000_00_1f.3.analog-stereo" no
check_disabled "alsa_input.pci-0000_00_1f.3.hdmi-stereo" no
check_disabled "alsa_output.pci-0000_00_1fx3.hdmi-stereo" no
check_disabled "alsa_output.pci-0000_00_1f.3.hdmi-stereo.2" no
niwaniwa-sound off device "alsa_output.pci-0000_00_1f.3.hdmi-surround-extra1" "Second HDMI"
check_disabled "alsa_output.pci-0000_00_1f.3.hdmi-stereo-extra1" yes
check_disabled "alsa_output.pci-0000_00_1f.3.hdmi-stereo-extra2" no
niwaniwa-sound off device "alsa_input.usb-Mic-00.analog-stereo" "Microphone"
check_disabled "alsa_input.usb-Mic-00.analog-mono" yes
check_disabled "alsa_input.usb-Mic-00.iec958-stereo" no
niwaniwa-sound off device "alsa_output.usb-DAC-00.iec958-stereo" "Digital out"
check_disabled "alsa_output.usb-DAC-00.iec958-ac3-surround-51" yes
niwaniwa-sound off device "alsa_output.usb-Pro-00.pro-output-3" "Pro output"
check_disabled "alsa_output.usb-Pro-00.pro-output-3" yes
check_disabled "alsa_output.usb-Pro-00.pro-output-1" no
for name in alsa_output.pci-0000_00_1f.3.hdmi-surround-extra1 alsa_input.usb-Mic-00.analog-stereo \
    alsa_output.usb-DAC-00.iec958-stereo alsa_output.usb-Pro-00.pro-output-3; do
    niwaniwa-sound on "${name}"
done

echo "switched off twice"
before="$(restarts)"
niwaniwa-sound off card "${CARD}" "USB Audio"
check "it is listed once" "1" "$(niwaniwa-sound | grep -c "${CARD}")"
check "the second time leaves WirePlumber alone" "${before}" "$(restarts)"

echo "switched on again"
niwaniwa-sound on "${CARD}"
check "only the device is left" "device	${HDMI}	HDMI / DisplayPort" "$(niwaniwa-sound)"
grep -qF "${CARD}" "${RULES}" && fail "the card's rule is gone" || ok "the card's rule is gone"
before="$(restarts)"
niwaniwa-sound on "${CARD}" && ok "a name not switched off is no error" || fail "a name not switched off is no error"
check "it leaves WirePlumber alone" "${before}" "$(restarts)"
niwaniwa-sound on "${HDMI}"
check "the list is empty" "" "$(niwaniwa-sound)"
[ ! -e "${RULES}" ] && ok "the rule file is removed" || fail "the rule file is removed"

echo "a restart that fails"
niwaniwa-sound off device "${HDMI}" "HDMI / DisplayPort"
list_before="$(cat "${LIST}")" rules_before="$(cat "${RULES}")"
touch "${WORK}/restart-fails"
niwaniwa-sound off card "${CARD}" "USB Audio" 2>/dev/null && fail "switching off fails" || ok "switching off fails"
check "the list is as before" "${list_before}" "$(cat "${LIST}")"
check "the rules are as before" "${rules_before}" "$(cat "${RULES}")"
niwaniwa-sound on "${HDMI}" 2>/dev/null && fail "switching on fails" || ok "switching on fails"
check "the list is still as before" "${list_before}" "$(cat "${LIST}")"
rm "${WORK}/restart-fails"
niwaniwa-sound on "${HDMI}"

echo "card names from USB strings"
niwaniwa-sound off card "alsa_card.usb-ACME_(R)_Headset,_Rev_2-00" "Headset" \
    && ok "a card name with brackets and a comma" || fail "a card name with brackets and a comma"
grep -qF 'device.name = "alsa_card.usb-ACME_(R)_Headset,_Rev_2-00"' "${RULES}" 2>/dev/null \
    && ok "it is matched as it is" || fail "it is matched as it is"
niwaniwa-sound on "alsa_card.usb-ACME_(R)_Headset,_Rev_2-00"

echo "refused"
before="$(restarts)"
niwaniwa-sound off card "bluez_card.00_11_22" "Headset" 2>/dev/null && fail "a Bluetooth card" || ok "a Bluetooth card"
niwaniwa-sound off device "${CARD}" "USB" 2>/dev/null && fail "a card named as a device" \
    || ok "a card named as a device"
niwaniwa-sound off device 'alsa_output.x" } ] #' "Bad" 2>/dev/null && fail "a device name that breaks the rules" \
    || ok "a device name that breaks the rules"
niwaniwa-sound off card 'alsa_card.x" } ] #' "Bad" 2>/dev/null && fail "a card name that breaks the rules" \
    || ok "a card name that breaks the rules"
niwaniwa-sound off card 'alsa_card.x\' "Bad" 2>/dev/null && fail "a card name ending in a backslash" \
    || ok "a card name ending in a backslash"
niwaniwa-sound off device "${HDMI}" $'two\nlines' 2>/dev/null && fail "a label of two lines" \
    || ok "a label of two lines"
niwaniwa-sound off other "${HDMI}" "HDMI" 2>/dev/null && fail "an unknown kind" || ok "an unknown kind"
niwaniwa-sound on 'x\ty' 2>/dev/null && fail "switching on a name that is no card or device" \
    || ok "switching on a name that is no card or device"
check "nothing refused restarts WirePlumber" "${before}" "$(restarts)"
check "nothing refused is listed" "" "$(niwaniwa-sound)"

echo
echo "${PASS} passed, ${FAIL} failed"
[ "${FAIL}" -eq 0 ]
