#!/usr/bin/bash
#
# Checks that build.sh, which traces every command with set -x, does not
# print the GitHub token it reads from the build secret github_token.
#
# Usage:
#   ./tests/build-sh-token.test.sh
#
# The lines of build.sh that read the secret are taken out and run under
# bash -x with the secret and the header file it writes in a temporary
# directory; the trace must not hold the token.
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

TOKEN="ghs_test0123456789abcdef"
printf '%s\n' "${TOKEN}" > "${WORK}/github_token"

# From "GITHUB_API_AUTH=()" to the "fi" that closes its if.
sed -n '/^GITHUB_API_AUTH=()$/,/^fi$/p' "${ROOT}/build_files/build.sh" |
    sed -e "s|/run/secrets/github_token|${WORK}/github_token|g" -e "s|/tmp/github-api-auth|${WORK}/auth|g" \
    > "${WORK}/block.sh"

if ! grep -q 'github_token' "${WORK}/block.sh"; then
    fail "build.sh still reads the secret where this test looks"
else
    trace="$(bash -x -e -u -o pipefail "${WORK}/block.sh" 2>&1)"
    if grep -qF "${TOKEN}" <<< "${trace}"; then
        fail "the trace does not show the token"
    else
        ok "the trace does not show the token"
    fi
    if grep -qxF "Authorization: Bearer ${TOKEN}" "${WORK}/auth" 2>/dev/null; then
        ok "the header file holds the token"
    else
        fail "the header file holds the token"
    fi
fi

echo
echo "${PASS} passed, ${FAIL} failed"
[ "${FAIL}" -eq 0 ]
