#!/usr/bin/bash
#
# Checks scripts/packages-key.sh, which names the published packages image.
#
# Usage:
#   ./tests/packages-key.test.sh
#
# A key that stays the same when it should change is the dangerous failure:
# the daily build would keep reusing RPMs built from old pins, or a QuickShell
# built against a Qt the image no longer has, and nothing would fail until
# QuickShell refused to start. So the test checks that the key changes with a
# file in packages/, with the Qt version and with the base image, and stays
# the same when nothing changed.
#
# It runs on a copy of the repository's packages/ in a temporary directory,
# with a stub podman that prints a Qt version chosen by the test, so it needs
# no network and no container.
#
# set -e is deliberately absent: this reports rather than aborts.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"

PASS=0
FAIL=0
ok()   { echo "  ok    $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL  $1"; FAIL=$((FAIL + 1)); }

WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT

mkdir -p "${WORK}/repo/scripts" "${WORK}/bin"
cp "${ROOT}/scripts/packages-key.sh" "${WORK}/repo/scripts/"
cp -r "${ROOT}/packages" "${WORK}/repo/packages"
echo "ARG BASE_IMAGE=quay.io/fedora/fedora-bootc:45" > "${WORK}/repo/Containerfile"
cat > "${WORK}/bin/podman" <<'EOF'
#!/usr/bin/bash
echo "${STUB_QT}"
EOF
chmod +x "${WORK}/bin/podman"

key() {  # $1: Qt version the stub reports, $2: optional base image
    STUB_QT="$1" PATH="${WORK}/bin:${PATH}" "${WORK}/repo/scripts/packages-key.sh" ${2:+"$2"}
}

base="$(key 6.11.2-3.fc45)"
if [[ ${base} =~ ^[0-9a-f]{16}$ ]]; then
    ok "the key is 16 hex digits"
else
    fail "the key is '${base}', not 16 hex digits"
fi

[ "$(key 6.11.2-3.fc45)" = "${base}" ] \
    && ok "the same inputs give the same key" \
    || fail "the same inputs gave a different key"

[ "$(key 6.11.3-1.fc45)" != "${base}" ] \
    && ok "a new Qt changes the key" \
    || fail "a new Qt left the key unchanged"

[ "$(key 6.11.2-3.fc45 quay.io/fedora/fedora-bootc:46)" != "${base}" ] \
    && ok "a different base image changes the key" \
    || fail "a different base image left the key unchanged"

echo "# changed" >> "${WORK}/repo/packages/sources"
[ "$(key 6.11.2-3.fc45)" != "${base}" ] \
    && ok "a change in packages/ changes the key" \
    || fail "a change in packages/ left the key unchanged"

if STUB_QT="" PATH="${WORK}/bin:${PATH}" "${WORK}/repo/scripts/packages-key.sh" >/dev/null 2>&1; then
    fail "a missing Qt still printed a key"
else
    ok "a missing Qt is an error, not a key"
fi

echo
echo "${PASS} passed, ${FAIL} failed"
[ "${FAIL}" -eq 0 ]
