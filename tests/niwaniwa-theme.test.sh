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
# hyprctl, swaybg, pkill, setsid, notify-send, qs and flatpak are stubs that record their
# arguments. No real setting, theme or wallpaper is touched.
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
for stub in gsettings hyprctl swaybg pkill setsid notify-send qs flatpak; do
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
niwaniwa-settings get theme >/dev/null \
    && ok "get succeeds before the account has a settings file" \
    || fail "get succeeds before the account has a settings file"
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

grep -q "font-name" "${LOG}" && fail "GTK keeps its own font while none is set" \
    || ok "GTK keeps its own font while none is set"
: > "${LOG}"
niwaniwa-settings set font "Noto Sans" font_size 16
grep -qF "gsettings set org.gnome.desktop.interface font-name Noto Sans 12" "${LOG}" \
    && ok "a font set reaches GTK, in points" || fail "a font set reaches GTK, in points"
: > "${LOG}"
niwaniwa-theme apply
grep -qF "gsettings set org.gnome.desktop.interface font-name Noto Sans 12" "${LOG}" \
    && ok "applying the theme sets the font too" || fail "applying the theme sets the font too"
niwaniwa-settings set font "" font_size ""

grep -q "gsettings set org.gnome.desktop.interface gtk-theme adw-gtk3-dark" "${LOG}" \
    && ok "GTK 3 applications get the libadwaita look" || fail "GTK 3 applications get the libadwaita look"
GTK4="${XDG_CONFIG_HOME}/gtk-4.0" GTK3="${XDG_CONFIG_HOME}/gtk-3.0"
grep -qx '  --window-bg-color: #000000;' "${GTK4}/niwaniwa.css" \
    && ok "libadwaita's window colour comes from the theme" || fail "libadwaita's window colour comes from the theme"
grep -qx '  --accent-bg-color: #123456;' "${GTK4}/niwaniwa.css" \
    && ok "libadwaita's accent comes from the theme" || fail "libadwaita's accent comes from the theme"
grep -q 'error-color' "${GTK4}/niwaniwa.css" && fail "a colour the theme lacks is left out" \
    || ok "a colour the theme lacks is left out"
grep -qx '@define-color window_bg_color #000000;' "${GTK3}/niwaniwa.css" \
    && ok "GTK 3's window colour comes from the theme" || fail "GTK 3's window colour comes from the theme"
grep -qx '  --window-radius: 0px;' "${GTK4}/niwaniwa.css" \
    && ok "libadwaita windows have square corners" || fail "libadwaita windows have square corners"
grep -qx '  border-radius: 0;' "${GTK3}/niwaniwa.css" \
    && ok "GTK 3 windows have square corners" || fail "GTK 3 windows have square corners"
check "gtk.css imports the colours" '@import url("niwaniwa.css");' "$(head -n 1 "${GTK4}/gtk.css")"
check "GTK 3's gtk.css imports the colours" '@import url("niwaniwa.css");' "$(head -n 1 "${GTK3}/gtk.css")"
grep -q '^flatpak override --user --filesystem=xdg-config/gtk-4.0:ro --filesystem=xdg-config/gtk-3.0:ro$' "${LOG}" \
    && ok "Flatpak's GTK applications may read the colours" || fail "Flatpak's GTK applications may read the colours"
mkdir -p "${HOME}/.local/share/flatpak/overrides"
printf '[Context]\nfilesystems=xdg-config/gtk-4.0:ro;xdg-config/gtk-3.0:ro;\n' \
    > "${HOME}/.local/share/flatpak/overrides/global"
: > "${LOG}"
niwaniwa-theme apply
grep -q '^flatpak' "${LOG}" && fail "the Flatpak override is set only once" || ok "the Flatpak override is set only once"
printf 'window { font-size: 12pt; }\n' >> "${GTK4}/gtk.css"
niwaniwa-theme apply
check "gtk.css keeps lines of its own" "window { font-size: 12pt; }" "$(grep -x 'window.*' "${GTK4}/gtk.css")"
check "applying again does not repeat the import" "1" "$(grep -c '@import' "${GTK4}/gtk.css")"
rm -rf "${GTK3}"
printf 'label { color: red; }\n' > "${WORK}/own.css"
mkdir -p "${GTK3}" && cp "${WORK}/own.css" "${GTK3}/gtk.css"
niwaniwa-theme apply
check "an existing gtk.css gets the import first" '@import url("niwaniwa.css");|label { color: red; }' \
    "$(paste -sd '|' "${GTK3}/gtk.css")"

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
