#!/usr/bin/bash
#
# Checks niwaniwa-idle, which writes hypridle's configuration from the idle
# settings for the power source in use.
#
# Usage:
#   ./tests/niwaniwa-idle.test.sh
#
# Everything runs in a temporary directory: HOME, XDG_CONFIG_HOME and
# XDG_RUNTIME_DIR point there, NIWANIWA_DATA_DIR stands in for
# /usr/share/niwaniwa and NIWANIWA_POWER_SUPPLY_DIR for
# /sys/class/power_supply. hypridle and udevadm are stubs: hypridle records
# each start, udevadm passes on lines written to a pipe the test controls.
#
# set -e is deliberately absent: this reports rather than aborts.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BIN="${ROOT}/build_files/sysfiles/usr/bin"

PASS=0
FAIL=0
ok()   { echo "  ok    $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL  $1"; FAIL=$((FAIL + 1)); }

WORK="$(mktemp -d)"
DAEMON=""
trap '[ -n "${DAEMON}" ] && kill "${DAEMON}" 2>/dev/null; rm -rf "${WORK}"' EXIT

export HOME="${WORK}/home" XDG_CONFIG_HOME="${WORK}/home/.config" XDG_RUNTIME_DIR="${WORK}/run"
export NIWANIWA_DATA_DIR="${WORK}/data" NIWANIWA_POWER_SUPPLY_DIR="${WORK}/supply"
mkdir -p "${HOME}" "${XDG_RUNTIME_DIR}" "${NIWANIWA_DATA_DIR}" "${WORK}/stubs" "${WORK}/supply/AC"
cp "${ROOT}/build_files/sysfiles/usr/share/niwaniwa/settings" "${NIWANIWA_DATA_DIR}/settings"
echo Mains > "${WORK}/supply/AC/type"
echo 1 > "${WORK}/supply/AC/online"
mkfifo "${WORK}/events"

cat > "${WORK}/stubs/hypridle" <<STUB
#!/usr/bin/bash
cat "\$2" > "${WORK}/started.\$\$"
echo "\$\$" >> "${WORK}/starts"
exec sleep 600
STUB
cat > "${WORK}/stubs/udevadm" <<STUB
#!/usr/bin/bash
exec cat "${WORK}/events"
STUB
printf '#!/usr/bin/bash\n' > "${WORK}/stubs/qs"
chmod +x "${WORK}/stubs/"*
export PATH="${BIN}:${WORK}/stubs:${PATH}"

# Waits up to 5 s until hypridle has been started $1 times, then prints the
# configuration of the last start.
config_after() {
    for _ in $(seq 50); do
        [ "$(wc -l 2>/dev/null < "${WORK}/starts" || echo 0)" -ge "$1" ] && break
        sleep 0.1
    done
    cat "${WORK}/started.$(tail -n 1 "${WORK}/starts" 2>/dev/null)" 2>/dev/null
}

check_has() {  # $1: description, $2: text expected, $3: configuration
    if grep -qF -- "$2" <<< "$3"; then ok "$1"; else fail "$1 (no '$2')"; fi
}
check_lacks() {
    if grep -qF -- "$2" <<< "$3"; then fail "$1 (found '$2')"; else ok "$1"; fi
}

niwaniwa-idle &
DAEMON=$!
exec {feed}> "${WORK}/events"

SAVER="qs -c niwaniwa ipc call screensaver"

echo "on AC"
conf="$(config_after 1)"
check_has "the screensaver starts after the AC time" "timeout = 300" "${conf}"
check_has "the screensaver is started" "on-timeout = ${SAVER} start" "${conf}"
check_has "ending it asks for the password, by default" "on-resume = ${SAVER} stop; loginctl lock-session" "${conf}"
check_has "the screen turns off after the AC time" "timeout = 600" "${conf}"
check_lacks "turning the screen off does not lock again" "loginctl lock-session; hyprctl dispatch" "${conf}"
check_has "suspending locks" "before_sleep_cmd = loginctl lock-session" "${conf}"
check_has "and waits until the screen is locked" "inhibit_sleep = 3" "${conf}"
check_has "the lock is niwaniwa's own" "lock_cmd = niwaniwa-lock" "${conf}"
check_lacks "no suspend on AC by default" "systemctl suspend" "${conf}"

echo "the password when the screen turns off"
niwaniwa-settings set lock_on screen_off
conf="$(config_after 2)"
check_has "turning off locks first" "loginctl lock-session; hyprctl dispatch" "${conf}"
check_lacks "the screensaver ends without the password" "${SAVER} stop; loginctl" "${conf}"

echo "never the password"
niwaniwa-settings set lock_on never
conf="$(config_after 3)"
check_lacks "nothing locks, suspending neither" "lock-session" "${conf}"
check_lacks "and a suspend does not wait for a lock" "inhibit_sleep" "${conf}"

echo "no screensaver"
niwaniwa-settings set screensaver_ac 0 lock_on screensaver
conf="$(config_after 4)"
check_lacks "no screensaver" "${SAVER}" "${conf}"
check_has "the password then comes when the screen turns off" "loginctl lock-session; hyprctl dispatch" "${conf}"

echo "stay awake"
niwaniwa-settings set stay_awake true
conf="$(config_after 5)"
check_lacks "nothing happens when idle" "listener" "${conf}"
check_has "suspending still locks" "before_sleep_cmd = loginctl lock-session" "${conf}"
niwaniwa-settings set stay_awake false
conf="$(config_after 6)"
check_has "the idle times come back" "listener" "${conf}"

echo "a changed setting"
niwaniwa-settings set suspend_ac 1800
conf="$(config_after 7)"
check_has "reload brings in the new suspend time" "timeout = 1800" "${conf}"
check_has "and suspends then" "on-timeout = systemctl suspend" "${conf}"

echo "unplugged"
echo 0 > "${WORK}/supply/AC/online"
echo "change power_supply" >&"${feed}"
conf="$(config_after 8)"
check_has "the battery's screensaver time" "timeout = 120" "${conf}"
check_has "the battery's screen time" "timeout = 180" "${conf}"
check_has "the battery's suspend time" "timeout = 300" "${conf}"
check_has "the configuration names its source" '"battery"' "${conf}"

echo "never"
niwaniwa-settings set screen_off_battery 0
niwaniwa-settings set suspend_battery x
niwaniwa-settings set screensaver_battery 0
conf="$(config_after 11)"
check_lacks "0 and a non-number mean never" "listener" "${conf}"

echo "stopping"
kill "${DAEMON}"
wait "${DAEMON}" 2>/dev/null
DAEMON=""
last="$(tail -n 1 "${WORK}/starts")"
if kill -0 "${last}" 2>/dev/null; then fail "hypridle stops with it"; kill "${last}"; else ok "hypridle stops with it"; fi
if [ -e "${XDG_RUNTIME_DIR}/niwaniwa/idle.pid" ]; then fail "the pid file is removed"; else ok "the pid file is removed"; fi
for pid in $(cat "${WORK}/starts"); do kill "${pid}" 2>/dev/null; done

echo
echo "${PASS} passed, ${FAIL} failed"
[ "${FAIL}" -eq 0 ]
