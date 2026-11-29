-- Hyprland for Niwaniwa's login screen, started by niwaniwa-greeter as the
-- greetd account. It shows the login screen (greeter.qml in the niwaniwa
-- QuickShell configuration) and exits when that does, after which greetd
-- starts the chosen session.
--
-- There are deliberately no key bindings: anything a binding started would run
-- as the greetd account, outside the login. Hyprland is started without
-- start-hyprland for the same reason, since after a crash its watchdog would
-- bring Hyprland back in safe mode, whose default configuration has bindings.

hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })

hl.env("QT_QPA_PLATFORM", "wayland")
hl.env("XCURSOR_SIZE", "24")

-- The keyboard layout set at installation (localectl set-x11-keymap), so that
-- the password is typed on the layout the person expects.
local layout, variant = "us", ""
local keyboard = io.open("/etc/X11/xorg.conf.d/00-keyboard.conf", "r")
if keyboard then
    for line in keyboard:lines() do
        layout = line:match('Option%s+"XkbLayout"%s+"([^"]+)"') or layout
        variant = line:match('Option%s+"XkbVariant"%s+"([^"]*)"') or variant
    end
    keyboard:close()
end

hl.config({
    input = { kb_layout = layout, kb_variant = variant, numlock_by_default = true },
    animations = { enabled = false },
    misc = {
        force_default_wallpaper = 0,
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
        disable_watchdog_warning = true,
    },
})

if os.execute("systemd-detect-virt --vm --quiet") then
    hl.config({ cursor = { no_hardware_cursors = 1 } })
end

hl.on("hyprland.start", function()
    hl.exec_cmd("qs -p /etc/xdg/quickshell/niwaniwa/greeter.qml || touch \"$XDG_RUNTIME_DIR/niwaniwa-greeter-failed\"; hyprctl dispatch 'hl.dsp.exit()'")
end)
