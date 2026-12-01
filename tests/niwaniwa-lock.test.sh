#!/usr/bin/bash
#
# Checks niwaniwa-lock's guard: it starts the lock screen, and while one runs
# it starts no second one and says so in the journal. qs and logger are
# stand-ins that write down how they were called; XDG_RUNTIME_DIR is a
# temporary directory, so no real session is touched.
#
# Usage:
#   ./tests/niwaniwa-lock.test.sh
#
# set -e is deliberately absent: this reports rather than aborts.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LOCK="${ROOT}/build_files/sysfiles/usr/bin/niwaniwa-lock"

PASS=0
FAIL=0
check() {  # $1: description, $2: expected, $3: actual
    if [ "$2" = "$3" ]; then
        echo "  ok    $1"; PASS=$((PASS + 1))
    else
        echo "  FAIL  $1 (expected '$2', got '$3')"; FAIL=$((FAIL + 1))
    fi
}

WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT
mkdir "${WORK}/bin" "${WORK}/run"
printf '#!/bin/sh\necho "qs $*" >> "%s/calls"\n' "${WORK}" > "${WORK}/bin/qs"
printf '#!/bin/sh\necho "logger $*" >> "%s/calls"\n' "${WORK}" > "${WORK}/bin/logger"
chmod 0755 "${WORK}/bin/qs" "${WORK}/bin/logger"
run() { PATH="${WORK}/bin:${PATH}" XDG_RUNTIME_DIR="${WORK}/run" "${LOCK}"; }

echo "niwaniwa-lock"
run
check "it starts the lock screen" "qs -p /etc/xdg/quickshell/niwaniwa/lock.qml" "$(cat "${WORK}/calls")"

: > "${WORK}/calls"
exec 9> "${WORK}/run/niwaniwa-lock.lock"
flock -n 9
run
status=$?
check "while one runs, no second one starts" "0" "$(grep -c '^qs ' "${WORK}/calls")"
check "and the journal says why" "1" "$(grep -c '^logger -t niwaniwa-lock .*already running' "${WORK}/calls")"
check "which is no error" "0" "${status}"
exec 9>&-

echo
echo "${PASS} passed, ${FAIL} failed"
[ "${FAIL}" -eq 0 ]
