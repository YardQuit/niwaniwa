#!/usr/bin/bash
#
# Checks niwaniwa-settings and niwaniwa-theme, the two commands behind the
# settings file and the themes.
#
# Usage:
#   ./tests/niwaniwa-theme.test.sh
#
# Everything runs in a temporary directory: HOME and XDG_CONFIG_HOME point
# there, NIWANIWA_DATA_DIR stands in for /usr/share/niwaniwa, and gsettings,
# hyprctl, swaybg, pkill, setsid, notify-send and qs are stubs that record
# their arguments. No real setting, theme or wallpaper is touched.
#
# set -e is deliberately absent: this reports rather than aborts.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BIN="${ROOT}/build_files/sysfiles/usr/bin"

PASS=0
FAIL=0
ok()   { echo "  ok    $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL  $1"; FAIL=$((FAIL + 1)); }
check() {  # $1: description, $2: expected, $3: actual
    if [ "$2" = "$3" ]; then ok "$1"; else fail "$1 (expected '$2', got '$3')"; fi
}

WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT

export HOME="${WORK}/home" XDG_CONFIG_HOME="${WORK}/home/.config" NIWANIWA_DATA_DIR="${WORK}/data"
LOG="${WORK}/calls"
mkdir -p "${HOME}" "${WORK}/stubs" "${NIWANIWA_DATA_DIR}/themes"
cp "${ROOT}/build_files/sysfiles/usr/share/niwaniwa/settings" "${NIWANIWA_DATA_DIR}/settings"
for stub in gsettings hyprctl swaybg pkill setsid notify-send qs; do
    printf '#!/usr/bin/bash\necho "%s $*" >> "%s"\n' "${stub}" "${LOG}" > "${WORK}/stubs/${stub}"
    chmod +x "${WORK}/stubs/${stub}"
done
export PATH="${BIN}:${WORK}/stubs:${PATH}"

make_theme() {  # $1: folder, $2: mode, $3: wallpaper names
    mkdir -p "$1/backgrounds"
    printf 'mode = "%s"\naccent = "#123456"\n' "$2" > "$1/colors.toml"
    for w in $3; do touch "$1/backgrounds/${w}"; done
}
make_theme "${NIWANIWA_DATA_DIR}/themes/ao" dark "2-b.png 1-ao-black.png"
make_theme "${NIWANIWA_DATA_DIR}/themes/ao-light" light "1-ao-white.png"

echo "settings"
check "the default theme is ao" "ao" "$(niwaniwa-settings get theme)"
check "the dock is off by default" "false" "$(niwaniwa-settings get dock)"
niwaniwa-settings set dock true
check "set writes the account's file" "dock=true" "$(cat "${XDG_CONFIG_HOME}/niwaniwa/settings")"
check "the account's value wins" "true" "$(niwaniwa-settings get dock)"
niwaniwa-settings set dock false
check "setting a key again replaces it" "1" "$(grep -c '^dock=' "${XDG_CONFIG_HOME}/niwaniwa/settings")"
if niwaniwa-settings set 'bad key' x 2>/dev/null; then
    fail "a key with a space is refused"
else
    ok "a key with a space is refused"
fi

echo "themes"
list="$(niwaniwa-theme)"
status=$?
check "listing works without a themes folder of the account's own" "0" "${status}"
check "the list marks the current theme" "* ao|  ao-light" "$(printf '%s\n' "${list}" | paste -sd '|')"
: > "${LOG}"
niwaniwa-theme apply
grep -q "gsettings set org.gnome.desktop.interface color-scheme prefer-dark" "${LOG}" \
    && ok "a dark theme asks GTK for dark" || fail "a dark theme asks GTK for dark"
grep -q "swaybg --image ${NIWANIWA_DATA_DIR}/themes/ao/backgrounds/1-ao-black.png" "${LOG}" \
    && ok "the first wallpaper by name is used" || fail "the first wallpaper by name is used"

: > "${LOG}"
niwaniwa-theme next
check "next moves to the following theme" "ao-light" "$(niwaniwa-settings get theme)"
grep -q "color-scheme prefer-light" "${LOG}" && ok "a light theme asks GTK for light" \
    || fail "a light theme asks GTK for light"
grep -q "hyprctl reload" "${LOG}" && ok "switching reloads Hyprland" || fail "switching reloads Hyprland"
niwaniwa-theme next
check "next wraps around to the first" "ao" "$(niwaniwa-settings get theme)"

make_theme "${XDG_CONFIG_HOME}/niwaniwa/themes/ao" light "mine.png"
: > "${LOG}"
niwaniwa-theme apply
grep -q "swaybg --image ${XDG_CONFIG_HOME}/niwaniwa/themes/ao/backgrounds/mine.png" "${LOG}" \
    && ok "the account's theme of the same name wins" || fail "the account's theme of the same name wins"

if niwaniwa-theme no-such-theme 2>/dev/null; then
    fail "an unknown theme is refused"
else
    ok "an unknown theme is refused"
fi
check "a refused theme leaves the setting alone" "ao" "$(niwaniwa-settings get theme)"

echo
echo "${PASS} passed, ${FAIL} failed"
[ "${FAIL}" -eq 0 ]
