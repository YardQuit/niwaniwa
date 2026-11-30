#!/usr/bin/bash
#
# Checks the keybindings: niwaniwa-keys, which lists and changes them, and
# niwaniwa.lua, which binds them. niwaniwa.lua is run by luajit with a stand-in
# for Hyprland's "hl" table that records every hl.bind, so the test sees
# which keys each binding in /usr/share/niwaniwa/keybindings got.
#
# Usage:
#   ./tests/keybindings.test.sh
#
# Everything runs in a temporary directory: XDG_CONFIG_HOME points there,
# NIWANIWA_DATA_DIR at this checkout's /usr/share/niwaniwa, and hyprctl is a
# stub. Without luajit the niwaniwa.lua half is skipped.
#
# set -e is deliberately absent: this reports rather than aborts.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BIN="${ROOT}/build_files/sysfiles/usr/bin"
DATA="${ROOT}/build_files/sysfiles/usr/share/niwaniwa"

PASS=0
FAIL=0
ok()   { echo "  ok    $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL  $1"; FAIL=$((FAIL + 1)); }
check() {  # $1: description, $2: expected, $3: actual
    if [ "$2" = "$3" ]; then ok "$1"; else fail "$1 (expected '$2', got '$3')"; fi
}

WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT

export HOME="${WORK}/home" XDG_CONFIG_HOME="${WORK}/home/.config" NIWANIWA_DATA_DIR="${DATA}"
LOG="${WORK}/calls"
mkdir -p "${HOME}" "${WORK}/stubs"
printf '#!/usr/bin/bash\necho "hyprctl $*" >> "%s"\n' "${LOG}" > "${WORK}/stubs/hyprctl"
chmod +x "${WORK}/stubs/hyprctl"
export PATH="${BIN}:${WORK}/stubs:${PATH}"
OWN="${XDG_CONFIG_HOME}/niwaniwa/keybindings"

echo "niwaniwa-keys"
check "a binding is listed with its section, keys, default and description" \
    "Applications|terminal|SUPER + RETURN|SUPER + RETURN|Terminal" "$(niwaniwa-keys | grep '|terminal|')"
check "every binding in the file is listed" \
    "$(grep -cE '^[a-z0-9_]+ \|' "${DATA}/keybindings")" "$(niwaniwa-keys | wc -l)"
check "no name is listed twice" "" "$(niwaniwa-keys | cut -d'|' -f2 | sort | uniq -d)"
niwaniwa-keys set terminal "SUPER + T"
check "set gives the account's keys" "SUPER + T|SUPER + RETURN" \
    "$(niwaniwa-keys | grep '|terminal|' | cut -d'|' -f3,4)"
check "set writes a name=keys line" "terminal=SUPER + T" "$(cat "${OWN}")"
grep -q '^hyprctl reload' "${LOG}" && ok "a change reloads Hyprland" || fail "a change reloads Hyprland"
niwaniwa-keys set terminal "SUPER + Y"
check "setting again replaces the line" "terminal=SUPER + Y" "$(cat "${OWN}")"
niwaniwa-keys set float ""
check "empty keys unbind" "" "$(niwaniwa-keys | grep '|float|' | cut -d'|' -f3)"
niwaniwa-keys reset terminal
check "reset brings the default back" "SUPER + RETURN" "$(niwaniwa-keys | grep '|terminal|' | cut -d'|' -f3)"
check "reset leaves other lines" "float=" "$(cat "${OWN}")"
if niwaniwa-keys set no_such_binding "SUPER + X" 2>/dev/null; then
    fail "an unknown name is refused"
else
    ok "an unknown name is refused"
fi
if niwaniwa-keys set terminal "SUPER | X" 2>/dev/null; then
    fail "keys with a | are refused"
else
    ok "keys with a | are refused"
fi

echo "niwaniwa.lua"
if ! command -v luajit >/dev/null; then
    echo "  skipped: no luajit"
else
    ## Any field of the stand-in is a function returning another stand-in, so
    ## hl.dsp.window.close() and the like work; hl.bind prints what it gets.
    cat > "${WORK}/run.lua" <<'LUA'
local function anything()
    return setmetatable({}, {
        __index = function() return anything() end,
        __call = function() return anything() end,
    })
end
hl = anything()
hl.bind = function(keys, action, options)
    print(keys .. "|" .. (options and options.description or "")
        .. "|" .. tostring(options and options.repeating or false))
end
hl.define_submap = function(name, fn) print("submap " .. name); fn() end
dofile(arg[1])
LUA
    mv "${OWN}" "${WORK}/own-keybindings"
    binds="$(luajit "${WORK}/run.lua" "${DATA}/hypr/niwaniwa.lua" 2>&1)"
    missing=""
    while IFS='|' read -r name keys description; do
        description="$(sed 's/^ *//; s/ *$//' <<< "${description}")"
        grep -qF "|${description}|" <<< "${binds}" || missing+=" ${name}"
    done < <(grep -E '^[a-z0-9_]+ \|' "${DATA}/keybindings")
    check "every binding in the file has an action" "" "${missing}"
    check "a binding with two keys is bound twice" "2" "$(grep -c '|Close the window|' <<< "${binds}")"
    check "volume up keeps repeating" "XF86AudioRaiseVolume|Volume up|true" "$(grep '|Volume up|' <<< "${binds}")"
    mv "${WORK}/own-keybindings" "${OWN}"
    binds="$(luajit "${WORK}/run.lua" "${DATA}/hypr/niwaniwa.lua" 2>&1)"
    check "the account's keys win" "SUPER + RETURN|Terminal|false" "$(grep '|Terminal|' <<< "${binds}")"
    grep -q '|Float or tile the window|' <<< "${binds}" && fail "an unbound binding gets no keys" \
        || ok "an unbound binding gets no keys"
    printf 'terminal=SUPER + Y, SUPER + U\n' > "${OWN}"
    binds="$(luajit "${WORK}/run.lua" "${DATA}/hypr/niwaniwa.lua" 2>&1)"
    check "the account's keys can be several" "SUPER + Y|SUPER + U" \
        "$(grep '|Terminal|' <<< "${binds}" | cut -d'|' -f1 | paste -sd '|')"
    grep -q '^submap niwaniwa-record$' <<< "${binds}" && grep -q '^ESCAPE|' <<< "${binds}" \
        && ok "the recording submap has a way out" || fail "the recording submap has a way out"
fi

echo
echo "${PASS} passed, ${FAIL} failed"
[ "${FAIL}" -eq 0 ]
