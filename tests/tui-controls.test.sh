#!/usr/bin/bash
#
# Checks that every QML file in the niwaniwa shell that imports Qt's controls
# also imports the tui folder after them.
#
# Usage:
#   ./tests/tui-controls.test.sh
#
# The tui folder holds the shell's own Switch, Slider, Button and the rest,
# drawn as text ("[on ]", "[off]"). They take the place of Qt's controls only
# in a file that imports the folder after QtQuick.Controls; a file that forgets
# still loads and shows Qt's own control, so nothing fails and the mismatch is
# only seen on screen.
#
# set -e is deliberately absent: this reports rather than aborts.
set -uo pipefail

cd "$(dirname "$0")/.." || exit 1
SHELL_DIR="build_files/sysfiles/etc/xdg/quickshell/niwaniwa"

passed=0 failed=0
while IFS= read -r -d '' file; do
    controls="$(grep -n '^import QtQuick\.Controls' "${file}" | head -1 | cut -d: -f1)"
    [ -n "${controls}" ] || continue
    tui="$(grep -nE '^import "(\.\./)?tui"' "${file}" | head -1 | cut -d: -f1)"
    name="${file#"${SHELL_DIR}/"}"
    if [ -n "${tui}" ] && [ "${tui}" -gt "${controls}" ]; then
        passed=$((passed + 1))
    else
        echo "  FAIL  ${name}: imports QtQuick.Controls without the tui folder after it"
        failed=$((failed + 1))
    fi
done < <(find "${SHELL_DIR}" -name '*.qml' -not -path "${SHELL_DIR}/tui/*" -print0 | sort -z)

echo
echo "${passed} passed, ${failed} failed"
[ "${failed}" -eq 0 ]
