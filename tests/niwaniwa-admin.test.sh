#!/usr/bin/bash
#
# Checks niwaniwa-admin, the root helper behind Settings > Security and
# Settings > Firewall, and
# niwaniwa-auth-quick, the login screen's gate.
#
# Usage:
#   ./tests/niwaniwa-admin.test.sh
#
# Runs as the ordinary user: NIWANIWA_ADMIN_ROOT points every file at a
# temporary directory, PKEXEC_UID is the test's own account and
# NIWANIWA_ADMIN_SYSTEMCTL a stand-in that only records its arguments.
# Nothing in the real /etc is read or written and no service is touched.
#
# set -e is deliberately absent: this reports rather than aborts.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ADMIN="${ROOT}/build_files/sysfiles/usr/libexec/niwaniwa-admin"

PASS=0
FAIL=0
ok()   { echo "  ok    $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL  $1"; FAIL=$((FAIL + 1)); }
check() {  # $1: description, $2: expected, $3: actual
    if [ "$2" = "$3" ]; then ok "$1"; else fail "$1 (expected '$2', got '$3')"; fi
}
refused() {  # $1: description, then the arguments
    local name="$1"
    shift
    if "${ADMIN}" "$@" 2>/dev/null; then fail "${name}"; else ok "${name}"; fi
}

WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT
PKEXEC_UID="$(id -u)"
export NIWANIWA_ADMIN_ROOT="${WORK}" PKEXEC_UID
ME="$(id -un)"
K1="AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA1,BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB1,es256,+presence"
K2="AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA2,BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB2,es256,+presence"
K3="AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA3,BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB3,eddsa,+presence"

echo "auth"
"${ADMIN}" auth sudo fingerprint
check "the choice is kept" "login=none sudo=fingerprint lock=none" "$(paste -sd ' ' "${WORK}/etc/niwaniwa/auth")"
check "sudo gets pam_fprintd" "1" "$(grep -c '^auth .*sufficient .*pam_fprintd.so' "${WORK}/etc/pam.d/niwaniwa-auth-sudo")"
check "sudo has no gate" "0" "$(grep -c pam_exec "${WORK}/etc/pam.d/niwaniwa-auth-sudo")"

"${ADMIN}" auth login key,fingerprint
login="${WORK}/etc/pam.d/niwaniwa-auth-login"
check "the order is normalised" "login=fingerprint,key" "$(grep '^login=' "${WORK}/etc/niwaniwa/auth")"
check "other services keep their choice" "sudo=fingerprint" "$(grep '^sudo=' "${WORK}/etc/niwaniwa/auth")"
check "the login gate jumps over exactly the modules after it" \
    "2 2" "$(sed -n 's/.*default=\([0-9]*\)].*/\1/p' "${login}") $(grep -c 'sufficient' "${login}")"
check "the gate comes first" "pam_exec.so" "$(grep '^auth' "${login}" | head -n 1 | grep -o 'pam_exec.so')"
check "keys use the fixed origin and the root-owned file" "1" \
    "$(grep -c 'pam_u2f.so authfile=/etc/niwaniwa/u2f_keys origin=pam://niwaniwa appid=pam://niwaniwa' "${login}")"

"${ADMIN}" auth login none
check "none leaves no auth line" "0" "$(grep -c '^auth' "${login}")"

"${ADMIN}" auth lock fingerprint,key
lock_finger="${WORK}/etc/pam.d/niwaniwa-auth-lock-fingerprint"
check "the lock screen's key file has no fingerprint" "0" "$(grep -c pam_fprintd "${WORK}/etc/pam.d/niwaniwa-auth-lock")"
check "but the key" "1" "$(grep -c pam_u2f "${WORK}/etc/pam.d/niwaniwa-auth-lock")"
check "the fingerprint has a file of its own" "1" "$(grep -c '^auth.*sufficient.*pam_fprintd.so' "${lock_finger}")"
check "with nothing else in it" "1" "$(grep -c '^auth' "${lock_finger}")"
"${ADMIN}" auth lock key
check "and off, it has no auth line" "0" "$(grep -c '^auth' "${lock_finger}")"
check "the key stays" "1" "$(grep -c pam_u2f "${WORK}/etc/pam.d/niwaniwa-auth-lock")"
"${ADMIN}" auth sudo fingerprint
check "other services leave the lock screen's fingerprint file alone" "0" "$(grep -c '^auth' "${lock_finger}")"
check "and write no hyprlock file" "no" "$([ -e "${WORK}/etc/niwaniwa/hyprlock-auth.conf" ] && echo yes || echo no)"

refused "an unknown service is refused" auth sshd fingerprint
refused "an unknown method is refused" auth sudo password
refused "a method list with junk is refused" auth sudo 'fingerprint;rm'
refused "missing arguments are refused" auth sudo

echo "keys"
"${ADMIN}" key-add "${K1}"
"${ADMIN}" key-add "${K2}"
check "two keys on one line for the account" "${ME}:${K1}:${K2}" "$(cat "${WORK}/etc/niwaniwa/u2f_keys")"
printf 'other:%s\n%s\n' "${K3}" "$(cat "${WORK}/etc/niwaniwa/u2f_keys")" > "${WORK}/etc/niwaniwa/u2f_keys"
refused "the same key twice is refused" key-add "${K1}"
refused "a credential that is not one is refused" key-add "x,y,es256,+presence"
refused "a credential with a colon is refused" key-add "${K1}:${K3}"
"${ADMIN}" key-remove 1
check "removing the first keeps the second" "${ME}:${K2}" "$(grep "^${ME}:" "${WORK}/etc/niwaniwa/u2f_keys")"
check "another account's keys are untouched" "other:${K3}" "$(grep '^other:' "${WORK}/etc/niwaniwa/u2f_keys")"
refused "a number past the end is refused" key-remove 5
refused "a number that is not one is refused" key-remove '1d'
"${ADMIN}" key-remove 1
check "removing the last removes the account's line" "0" "$(grep -c "^${ME}:" "${WORK}/etc/niwaniwa/u2f_keys")"
PKEXEC_UID=abc refused "a caller that is not a number is refused" key-add "${K3}"
NIWANIWA_ADMIN_ROOT='' refused "without pkexec or a test root it refuses" auth sudo none

echo "firewall"
printf '#!/bin/sh\necho "$@" >> "%s"\n' "${WORK}/systemctl.log" > "${WORK}/systemctl"
chmod +x "${WORK}/systemctl"
export NIWANIWA_ADMIN_SYSTEMCTL="${WORK}/systemctl"
"${ADMIN}" firewall on
"${ADMIN}" firewall off
check "on enables and starts, off disables and stops" \
    "enable --now firewalld.service|disable --now firewalld.service" "$(paste -sd '|' "${WORK}/systemctl.log")"
refused "anything but on or off is refused" firewall restart
refused "a missing state is refused" firewall

echo "ssh"
: > "${WORK}/systemctl.log"
printf '#!/bin/sh\necho "$@" >> "%s"\n' "${WORK}/firewall-cmd.log" > "${WORK}/firewall-cmd"
printf '#!/bin/sh\n[ "$1" = -t ] && ! grep -q broken "%s"\n' "${WORK}/etc/ssh/sshd_config.d/10-niwaniwa.conf" \
    > "${WORK}/sshd"
chmod +x "${WORK}/firewall-cmd" "${WORK}/sshd"
export NIWANIWA_ADMIN_FIREWALL_CMD="${WORK}/firewall-cmd" NIWANIWA_ADMIN_SSHD="${WORK}/sshd"
SSHD_CONF="${WORK}/etc/ssh/sshd_config.d/10-niwaniwa.conf"
SSH_STATE="${WORK}/etc/niwaniwa/ssh"
"${ADMIN}" ssh on no no
check "the choices are kept where a session can read them" "root=no|passwords=no" \
    "$(paste -sd '|' "${SSH_STATE}" 2>/dev/null)"
check "keys only, no root" "PermitRootLogin no|PasswordAuthentication no|KbdInteractiveAuthentication no|PubkeyAuthentication yes" \
    "$(grep -v '^#' "${SSHD_CONF}" | paste -sd '|')"
check "on enables and starts sshd and reloads it" "enable --now sshd.service|try-reload-or-restart sshd.service" \
    "$(paste -sd '|' "${WORK}/systemctl.log")"
check "on lets ssh in, now and for good" "--add-service=ssh|--permanent --add-service=ssh" \
    "$(paste -sd '|' "${WORK}/firewall-cmd.log")"
"${ADMIN}" ssh on yes no
check "root with a key only, when passwords are off" "PermitRootLogin prohibit-password" "$(grep '^PermitRootLogin' "${SSHD_CONF}")"
"${ADMIN}" ssh on yes yes
check "root never with a password, even when others may use one" "PermitRootLogin prohibit-password|PasswordAuthentication yes" \
    "$(grep -E '^(PermitRootLogin|PasswordAuthentication) ' "${SSHD_CONF}" | paste -sd '|')"
: > "${WORK}/systemctl.log"; : > "${WORK}/firewall-cmd.log"
"${ADMIN}" ssh off no no
check "off disables and stops sshd" "disable --now sshd.service" "$(paste -sd '|' "${WORK}/systemctl.log")"
check "off takes ssh out of the firewall" "--remove-service=ssh|--permanent --remove-service=ssh" \
    "$(paste -sd '|' "${WORK}/firewall-cmd.log")"
echo broken >> "${SSHD_CONF}"
before="$(cat "${SSHD_CONF}")"
printf '#!/bin/sh\nexit 1\n' > "${WORK}/sshd"
refused "a configuration sshd rejects is not kept" ssh on yes yes
check "the old configuration stays" "${before}" "$(cat "${SSHD_CONF}")"
check "and so do the choices Settings shows" "root=no|passwords=no" "$(paste -sd '|' "${SSH_STATE}")"
refused "anything but yes or no is refused" ssh on maybe no
refused "a missing choice is refused" ssh on no

echo "files"
check "files are readable by all, written by their owner" "644" "$(stat -c %a "${WORK}/etc/niwaniwa/u2f_keys")"
check "the ssh choices too, so Settings can show them" "644" "$(stat -c %a "${SSH_STATE}")"

echo
echo "${PASS} passed, ${FAIL} failed"
[ "${FAIL}" -eq 0 ]
