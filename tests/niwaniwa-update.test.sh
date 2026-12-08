#!/usr/bin/bash
#
# Checks niwaniwa-update, the root helper behind Settings > About's update
# check and download. bootc and systemctl are stand-ins that record their
# arguments, and bootc answers "status --json" with a file the test writes,
# so nothing reaches the real bootc, systemd or a registry.
#
# Usage:
#   ./tests/niwaniwa-update.test.sh
#
# set -e is deliberately absent: this reports rather than aborts.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
UPDATE="${ROOT}/build_files/sysfiles/usr/libexec/niwaniwa-update"

PASS=0
FAIL=0
ok()   { echo "  ok    $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL  $1"; FAIL=$((FAIL + 1)); }
check() {  # $1: description, $2: expected, $3: actual
    if [ "$2" = "$3" ]; then ok "$1"; else fail "$1 (expected '$2', got '$3')"; fi
}

WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT
cat > "${WORK}/bootc" <<STUB
#!/usr/bin/bash
echo "\$*" >> "${WORK}/calls"
[ "\$1" = status ] && cat "${WORK}/status.json"
exit 0
STUB
cat > "${WORK}/systemctl" <<STUB
#!/usr/bin/bash
echo "systemctl \$*" >> "${WORK}/calls"
[ "\$1" = is-active ] && cat "${WORK}/active" 2>/dev/null
exit 0
STUB
chmod +x "${WORK}/bootc" "${WORK}/systemctl"
export NIWANIWA_UPDATE_BOOTC="${WORK}/bootc" NIWANIWA_UPDATE_SYSTEMCTL="${WORK}/systemctl"

status() {  # $1: booted digest, $2: cached update digest or "", $3: staged digest or ""
    local cached=null staged=null
    [ -z "$2" ] || cached="{\"imageDigest\": \"$2\", \"version\": \"43.2\"}"
    [ -z "$3" ] || staged="{\"image\": {\"imageDigest\": \"$3\", \"version\": \"43.2\"}}"
    printf '{"status": {"booted": {"image": {"imageDigest": "%s"}, "cachedUpdate": %s}, "staged": %s}}\n' \
        "$1" "${cached}" "${staged}" > "${WORK}/status.json"
}

status sha256:a "" ""
check "nothing newer is none" "none" "$("${UPDATE}" check)"
check "check asks bootc to check only" \
    "systemctl is-active bootc-fetch-apply-updates.service|upgrade --check|status --format json" \
    "$(paste -sd "|" "${WORK}/calls")"
status sha256:a sha256:a ""
check "an update that is the running image is none" "none" "$("${UPDATE}" check)"
status sha256:a sha256:b ""
check "a newer image is available, with its version" "available 43.2" "$("${UPDATE}" check)"
: > "${WORK}/calls"
status sha256:a sha256:b sha256:b
check "download stages it" "staged 43.2" "$("${UPDATE}" download)"
check "download starts the update unit, which goes on without Settings" \
    "systemctl start bootc-fetch-apply-updates.service" "$(head -n 1 "${WORK}/calls")"
status sha256:a sha256:c sha256:b
check "an image newer than the staged one is available" "available 43.2" "$("${UPDATE}" check)"
: > "${WORK}/calls"
echo activating > "${WORK}/active"
check "while the unit downloads, check says so" "downloading" "$("${UPDATE}" check)"
check "and asks no registry" "systemctl is-active bootc-fetch-apply-updates.service" "$(paste -sd "|" "${WORK}/calls")"
rm "${WORK}/active"
if "${UPDATE}" switch quay.io/other/image 2>/dev/null; then
    fail "anything but check and download is refused"
else
    ok "anything but check and download is refused"
fi
if "${UPDATE}" check --apply 2>/dev/null; then
    fail "extra arguments are refused"
else
    ok "extra arguments are refused"
fi
if env -u NIWANIWA_UPDATE_BOOTC "${UPDATE}" check 2>/dev/null; then
    fail "outside pkexec it will not run the real bootc"
else
    ok "outside pkexec it will not run the real bootc"
fi

echo
echo "${PASS} passed, ${FAIL} failed"
[ "${FAIL}" -eq 0 ]
