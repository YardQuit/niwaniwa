#!/usr/bin/bash
#
# Checks niwaniwa-workspace-layout, which switches the active workspace
# between tiling and scrolling.
#
# Usage:
#   ./tests/niwaniwa-workspace-layout.test.sh
#
# hyprctl, notify-send and qs are stubs that record their arguments; hyprctl
# reports workspace 3 in the layout held in a file of the test's own.
# XDG_STATE_HOME points into a temporary directory, so no real choice is
# touched.
#
# set -e is deliberately absent: this reports rather than aborts.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LAYOUT="${ROOT}/build_files/sysfiles/usr/bin/niwaniwa-workspace-layout"

PASS=0
FAIL=0
ok()   { echo "  ok    $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL  $1"; FAIL=$((FAIL + 1)); }
check() {  # $1: description, $2: expected, $3: actual
    if [ "$2" = "$3" ]; then ok "$1"; else fail "$1 (expected '$2', got '$3')"; fi
}

WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT
export XDG_STATE_HOME="${WORK}/state"
LOG="${WORK}/calls"
mkdir -p "${WORK}/stubs"
echo dwindle > "${WORK}/current"
cat > "${WORK}/stubs/hyprctl" <<STUB
#!/usr/bin/bash
echo "hyprctl \$*" >> "${LOG}"
[ "\$1" = activeworkspace ] && printf '{"id": 3, "tiledLayout": "%s"}\n' "\$(cat "${WORK}/current")"
exit 0
STUB
for stub in notify-send qs; do
    printf '#!/usr/bin/bash\necho "%s $*" >> "%s"\n' "${stub}" "${LOG}" > "${WORK}/stubs/${stub}"
done
chmod +x "${WORK}/stubs/"*
export PATH="${WORK}/stubs:${PATH}"

echo "switching"
check "current prints the active workspace's layout" "dwindle" "$("${LAYOUT}" current)"
: > "${LOG}"
"${LAYOUT}"
grep -qF 'hyprctl eval hl.workspace_rule({ workspace = "3", layout = "scrolling" })' "${LOG}" \
    && ok "tiling switches to scrolling" || fail "tiling switches to scrolling"
check "the choice is kept" "3 scrolling" "$(cat "${XDG_STATE_HOME}/niwaniwa/workspace-layouts")"
grep -qx "qs -c niwaniwa ipc call workspaces refresh" "${LOG}" \
    && ok "the bar is told to read the workspace again" || fail "the bar is told to read the workspace again"
echo scrolling > "${WORK}/current"
"${LAYOUT}"
check "and back to tiling, one line per workspace" "3 dwindle" "$(cat "${XDG_STATE_HOME}/niwaniwa/workspace-layouts")"

echo
echo "${PASS} passed, ${FAIL} failed"
[ "${FAIL}" -eq 0 ]
