#!/usr/bin/bash
#
# Checks that the login screen and the lock screen wait 0.5 s after a wrong
# password rather than system-auth's 2 s: both check the password through
# /etc/pam.d/niwaniwa-password, which asks pam_faildelay for 0.5 s and keeps
# pam_unix from asking for its own 2 s.
#
# Usage:
#   ./tests/pam-fail-delay.test.sh
#
# The greetd part runs build.sh's own sed line on a copy of the PAM file greetd
# ships, in a temporary directory, so nothing in /etc is read or changed.
#
# set -e is deliberately absent: this reports rather than aborts.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PAMD="${ROOT}/build_files/sysfiles/etc/pam.d"

PASS=0
FAIL=0
ok()   { echo "  ok    $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL  $1"; FAIL=$((FAIL + 1)); }
expect() {  # $1: description, then the command that must succeed
    local what="$1"
    shift
    if "$@"; then ok "${what}"; else fail "${what}"; fi
}

WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT

echo "niwaniwa-password"
password="${PAMD}/niwaniwa-password"
expect "it exists" test -f "${password}"
expect "it asks pam_faildelay for 0.5 s" \
    grep -qE '^auth[[:space:]]+required[[:space:]]+pam_faildelay\.so[[:space:]]+delay=500000$' "${password}"
expect "pam_unix asks for no delay of its own" \
    grep -qE '^auth[[:space:]].*pam_unix\.so.*[[:space:]]nodelay([[:space:]]|$)' "${password}"
expect "no other line asks for a delay" \
    test "$(grep -cE '^auth[[:space:]].*(pam_faildelay|pam_unix)' "${password}" 2>/dev/null)" = 2
expect "it does not pull in system-auth" bash -c '! grep -qE "^auth[[:space:]].*system-auth" "$1"' _ "${password}"
expect "it ends in pam_deny" \
    test "$(grep -E '^auth[[:space:]]' "${password}" 2>/dev/null | tail -n 1 | awk '{print $3}')" = pam_deny.so

echo "lock screen"
expect "niwaniwa-lock checks the password through niwaniwa-password" \
    test "$(grep -E '^auth[[:space:]]' "${PAMD}/niwaniwa-lock")" = "auth       include      niwaniwa-password"

echo "login screen"
cat > "${WORK}/greetd" <<'GREETD'
#%PAM-1.0
auth       include      niwaniwa-auth-login
auth       substack    system-auth
-auth       optional    pam_gnome_keyring.so
auth       include     postlogin
account    include     system-auth
password   include     system-auth
session    include     system-auth
GREETD
edit="$(grep -E "^sed -i .*niwaniwa-password/' /etc/pam.d/greetd$" "${ROOT}/build_files/build.sh")"
expect "build.sh edits greetd's PAM file" test -n "${edit}"
printf '%s "$1"\n' "${edit% /etc/pam.d/greetd}" > "${WORK}/edit.sh"
[ -z "${edit}" ] || bash "${WORK}/edit.sh" "${WORK}/greetd"
expect "greetd checks the password through niwaniwa-password" \
    grep -qxE 'auth[[:space:]]+substack[[:space:]]+niwaniwa-password' "${WORK}/greetd"
expect "and no longer through system-auth" bash -c '! grep -qE "^auth[[:space:]].*system-auth" "$1"' _ "${WORK}/greetd"
expect "its account, password and session lines keep system-auth" \
    test "$(grep -cE '^(account|password|session)[[:space:]]+include[[:space:]]+system-auth$' "${WORK}/greetd")" = 3
expect "the quick ways still come first" \
    test "$(grep -E '^auth[[:space:]]' "${WORK}/greetd" | head -n 1 | awk '{print $3}')" = niwaniwa-auth-login

echo
echo "${PASS} passed, ${FAIL} failed"
[ "${FAIL}" -eq 0 ]
