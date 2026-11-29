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
# hyprctl, swaybg, pkill, setsid, notify-send, qs, dbus-send and flatpak are stubs that record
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
for stub in gsettings hyprctl swaybg pkill setsid notify-send qs dbus-send flatpak; do
    printf '#!/usr/bin/bash\necho "%s $*" >> "%s"\n' "${stub}" "${LOG}" > "${WORK}/stubs/${stub}"
    chmod +x "${WORK}/stubs/${stub}"
done
export PATH="${BIN}:${WORK}/stubs:${PATH}"

make_theme() {  # $1: folder, $2: mode, $3: wallpaper names
    mkdir -p "$1/backgrounds"
    printf 'mode = "%s"\naccent = "#123456"\nbackground = "#000000"\nforeground = "#ffffff"\n' "$2" \
        > "$1/colors.toml"
    for w in $3; do touch "$1/backgrounds/${w}"; done
}
make_theme "${NIWANIWA_DATA_DIR}/themes/ao" dark "2-b.png 1-ao-black.png"
make_theme "${NIWANIWA_DATA_DIR}/themes/ao-light" light "1-ao-white.png"

echo "settings"
check "the default theme is ao" "ao" "$(niwaniwa-settings get theme)"
niwaniwa-settings set theme ao-light
check "set writes the account's file" "theme=ao-light" "$(cat "${XDG_CONFIG_HOME}/niwaniwa/settings")"
check "the account's value wins" "ao-light" "$(niwaniwa-settings get theme)"
niwaniwa-settings set theme ao
check "setting a key again replaces it" "1" "$(grep -c '^theme=' "${XDG_CONFIG_HOME}/niwaniwa/settings")"
if niwaniwa-settings set 'bad key' x 2>/dev/null; then
    fail "a key with a space is refused"
else
    ok "a key with a space is refused"
fi
niwaniwa-settings set kb_layout us,no kb_variant ,nodeadkeys
check "several settings in one call" "us,no ,nodeadkeys" \
    "$(niwaniwa-settings get kb_layout) $(niwaniwa-settings get kb_variant)"
check "input settings reload Hyprland once" "1" "$(grep -c '^hyprctl reload' "${LOG}")"
niwaniwa-settings set kb_layout fr 'bad key' x 2>/dev/null
check "one bad pair writes none of them" "us,no" "$(niwaniwa-settings get kb_layout)"
if niwaniwa-settings set kb_layout 2>/dev/null; then
    fail "a key without a value is refused"
else
    ok "a key without a value is refused"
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

KDE="${XDG_CONFIG_HOME}/kdeglobals"
grep -A1 -x '\[Colors:Window\]' "${KDE}" | grep -qx 'BackgroundNormal=0,0,0' \
    && ok "Qt's window colour comes from the theme" || fail "Qt's window colour comes from the theme"
grep -q 'dbus-send .*notifyChange' "${LOG}" && ok "running Qt applications are told" \
    || fail "running Qt applications are told"
grep -q 'dbus-send .*notifyChange int32:4' "${LOG}" && ok "running Qt applications reload their icons" \
    || fail "running Qt applications reload their icons"
grep -q '^flatpak override --user --filesystem=xdg-config/kdeglobals:ro --env=QT_QPA_PLATFORMTHEME=kde$' "${LOG}" \
    && ok "Flatpak's Qt applications may read the colours" || fail "Flatpak's Qt applications may read the colours"
mkdir -p "${HOME}/.local/share/flatpak/overrides"
printf '[Context]\nfilesystems=xdg-config/kdeglobals:ro;\n' > "${HOME}/.local/share/flatpak/overrides/global"
: > "${LOG}"
niwaniwa-theme apply
grep -q '^flatpak' "${LOG}" && fail "the Flatpak override is set only once" || ok "the Flatpak override is set only once"
printf '[General]\nfixed=Hack\n' >> "${KDE}"
niwaniwa-theme apply
check "kdeglobals keeps lines of its own" "fixed=Hack" "$(grep -x 'fixed=Hack' "${KDE}")"
check "applying again does not repeat the colour groups" "1" "$(grep -cx '\[Colors:Window\]' "${KDE}")"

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

touch "${WORK}/mine-picked.png"
niwaniwa-settings set wallpaper "${WORK}/mine-picked.png"
: > "${LOG}"
niwaniwa-theme apply
grep -q "swaybg --image ${WORK}/mine-picked.png" "${LOG}" \
    && ok "a chosen wallpaper wins over the theme's" || fail "a chosen wallpaper wins over the theme's"
niwaniwa-settings set wallpaper "${WORK}/gone.png"
: > "${LOG}"
niwaniwa-theme apply
grep -q "swaybg --image ${XDG_CONFIG_HOME}/niwaniwa/themes/ao/backgrounds/mine.png" "${LOG}" \
    && ok "a missing chosen wallpaper falls back to the theme's" \
    || fail "a missing chosen wallpaper falls back to the theme's"
niwaniwa-settings set wallpaper "${WORK}/mine-picked.png"
niwaniwa-theme ao-light >/dev/null
check "switching theme drops the chosen wallpaper" "" "$(niwaniwa-settings get wallpaper)"
niwaniwa-theme ao >/dev/null

if niwaniwa-theme no-such-theme 2>/dev/null; then
    fail "an unknown theme is refused"
else
    ok "an unknown theme is refused"
fi
check "a refused theme leaves the setting alone" "ao" "$(niwaniwa-settings get theme)"

echo
echo "${PASS} passed, ${FAIL} failed"
[ "${FAIL}" -eq 0 ]
