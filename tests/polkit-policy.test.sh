#!/usr/bin/bash
#
# Checks the polkit policies a built image ends up with, where they decide
# how often Settings asks for a password: firewalld's must be the desktop
# choice, as on Fedora Workstation. With the server choice, which firewalld's
# install script picks for fedora-bootc, reading the firewall's
# configuration needs an administrator's password for every firewall-cmd
# run, and Settings > Firewall asks again and again just to show its page.
#
# Usage:
#   ./tests/polkit-policy.test.sh [image]
#
# The image is the argument, else TEST_IMAGE (scripts/test.sh sets it), else
# localhost/niwaniwa:latest; without podman or that image the test is
# skipped. Nothing of the host's is read.
#
# set -e is deliberately absent: this reports rather than aborts.
set -uo pipefail

IMAGE="${1:-${TEST_IMAGE:-localhost/niwaniwa:latest}}"

PASS=0
FAIL=0
ok()   { echo "  ok    $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL  $1"; FAIL=$((FAIL + 1)); }

if ! command -v podman >/dev/null || ! podman image exists "${IMAGE}" 2>/dev/null; then
    echo "skipped: no podman or no image ${IMAGE}"
    exit 0
fi

links="$(podman run --rm --network=none "${IMAGE}" bash -c '
    readlink /usr/share/polkit-1/actions/org.fedoraproject.FirewallD1.policy
    readlink /usr/share/polkit-1/rules.d/org.fedoraproject.FirewallD1.rules' 2>&1)"
policy="$(sed -n 1p <<< "${links}")"
rules="$(sed -n 2p <<< "${links}")"

if [ "${policy}" = org.fedoraproject.FirewallD1.desktop.policy.choice ]; then
    ok "firewalld's polkit policy is the desktop one"
else
    fail "firewalld's polkit policy is the desktop one (got '${policy}')"
fi
if [ "${rules}" = org.fedoraproject.FirewallD1.desktop.rules.choice ]; then
    ok "administrators at the machine change the firewall without a password"
else
    fail "administrators at the machine change the firewall without a password (got '${rules}')"
fi

echo
echo "${PASS} passed, ${FAIL} failed"
[ "${FAIL}" -eq 0 ]
