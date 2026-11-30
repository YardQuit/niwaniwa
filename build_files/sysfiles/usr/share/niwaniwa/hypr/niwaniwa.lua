-- Niwaniwa's Hyprland defaults.
--
-- Loaded by ~/.config/hypr/hyprland.lua, which niwaniwa-session writes on the
-- first login. Change things there, after the line that loads this file: a
-- later setting wins over an earlier one. This file is part of the image and
-- is replaced on every update.
--
-- Keybindings follow Omarchy's where Omarchy has one.

local terminal = "kitty"
local launcher = "qs -c niwaniwa ipc call launcher toggle"
local files = "nautilus --new-window"
local browser = "firefox"
local editor = "tuatara --gui"

------------------------------------------------------------------------------
-- Monitors and environment
------------------------------------------------------------------------------

hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })

-- The screens as set in Settings > Displays, one hl.monitor line per screen.
local config_home = os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")
local monitors_file = config_home .. "/niwaniwa/monitors.lua"
local monitors = io.open(monitors_file, "r")
if monitors then
    monitors:close()
    dofile(monitors_file)
end

hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")
hl.env("GDK_BACKEND", "wayland,x11,*")
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
-- Qt asks the desktop portal for file dialogs and for dark or light, so
-- Settings' file chooser is the GTK one and follows the mode.
hl.env("QT_QPA_PLATFORMTHEME", "xdgdesktopportal")
hl.env("MOZ_ENABLE_WAYLAND", "1")
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "wayland")
hl.env("XDG_SESSION_TYPE", "wayland")
hl.env("XDG_CURRENT_DESKTOP", "Hyprland")
hl.env("XDG_SESSION_DESKTOP", "Hyprland")

------------------------------------------------------------------------------
-- Look and feel
------------------------------------------------------------------------------

hl.config({
    general = {
        gaps_in = 5,
        gaps_out = 10,
        border_size = 2,
        col = {
            active_border = "rgba(7aa2f7ee)",
            inactive_border = "rgba(414868aa)",
        },
        resize_on_border = true,
        layout = "dwindle",
    },
    decoration = {
        rounding = 0,
        shadow = { enabled = true, range = 4, render_power = 3, color = 0xee1a1a1a },
        blur = { enabled = true, size = 3, passes = 1 },
    },
    animations = { enabled = true },
    dwindle = { preserve_split = true },
    scrolling = { fullscreen_on_one_column = true },
    misc = { force_default_wallpaper = 0, disable_hyprland_logo = true },
    input = { follow_mouse = 1 },
})

------------------------------------------------------------------------------
-- Keyboard, mouse and touchpad, as set in Settings (niwaniwa-settings)
------------------------------------------------------------------------------

-- The settings: the image's defaults, then the account's own, where a key
-- wins. "key=value" lines, as niwaniwa-settings reads them.
local settings = {}
for _, path in ipairs({ "/usr/share/niwaniwa/settings", config_home .. "/niwaniwa/settings" }) do
    local file = io.open(path, "r")
    if file then
        for line in file:lines() do
            local key, value = line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
            if key then
                settings[key] = value
            end
        end
        file:close()
    end
end

local function flag(key, default)
    if settings[key] == "true" then return true end
    if settings[key] == "false" then return false end
    return default
end

local function number(key, default)
    return tonumber(settings[key] or "") or default
end

-- No layout of the account's own means the computer's (system-keyboard.lua).
local keyboard = dofile("/usr/share/niwaniwa/hypr/system-keyboard.lua")
local own_layout = (settings.kb_layout or "") ~= ""

hl.config({
    input = {
        kb_layout = own_layout and settings.kb_layout or keyboard.layout,
        kb_variant = own_layout and (settings.kb_variant or "") or keyboard.variant,
        kb_options = own_layout and (settings.kb_options or "") or keyboard.options,
        repeat_rate = number("repeat_rate", 25),
        repeat_delay = number("repeat_delay", 600),
        sensitivity = number("pointer_speed", 0),
        accel_profile = flag("pointer_acceleration", true) and "adaptive" or "flat",
        natural_scroll = flag("mouse_natural_scroll", false),
        left_handed = flag("left_handed", false),
        touchpad = {
            natural_scroll = flag("touchpad_natural_scroll", true),
            tap_to_click = flag("touchpad_tap_to_click", true),
            disable_while_typing = flag("touchpad_disable_while_typing", true),
            -- Tap, then move: the pointer drags. With drag lock the drag
            -- outlasts a lifted finger, so it can be placed again and go on.
            tap_and_drag = flag("touchpad_tap_and_drag", true),
            drag_lock = flag("touchpad_drag_lock", false) and 2 or 0,
        },
    },
})

hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })

-- In a virtual machine the hardware cursor of the virtual graphics card is
-- often drawn in the wrong place or not at all, so Hyprland draws it instead.
-- niwaniwa-vm-display, started below, follows the window's size.
local in_vm = os.execute("systemd-detect-virt --vm --quiet")
if in_vm then
    hl.config({ cursor = { no_hardware_cursors = 1 } })
end

------------------------------------------------------------------------------
-- Theme
------------------------------------------------------------------------------
--
-- The "theme" setting names a folder in Omarchy's theme format (see
-- niwaniwa-theme). Its hyprland.lua sets the border colours above over again.
-- Settings are "key=value" lines: the defaults in /usr/share/niwaniwa/settings,
-- then the account's own ~/.config/niwaniwa/settings, where a key wins.

local function read_settings()
    local settings = {}
    for _, path in ipairs({ "/usr/share/niwaniwa/settings", config_home .. "/niwaniwa/settings" }) do
        local file = io.open(path, "r")
        if file then
            for line in file:lines() do
                local key, value = line:match("^%s*([%w_]+)%s*=%s*(.-)%s*$")
                if key then
                    settings[key] = value
                end
            end
            file:close()
        end
    end
    return settings
end

local theme = read_settings().theme or "ao"
for _, dir in ipairs({ config_home .. "/niwaniwa/themes/" .. theme, "/usr/share/niwaniwa/themes/" .. theme }) do
    local file = io.open(dir .. "/hyprland.lua", "r")
    if file then
        file:close()
        dofile(dir .. "/hyprland.lua")
        break
    end
end

------------------------------------------------------------------------------
-- Workspace layouts: tiling (Hyprland's dwindle) or scrolling, per workspace
------------------------------------------------------------------------------
--
-- niwaniwa-workspace-layout switches the active workspace and records the
-- choice in ~/.local/state/niwaniwa/workspace-layouts, one "<id> <layout>"
-- per line. Reading it back here keeps each workspace's layout across logins.

local state_home = os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")
local saved_layouts = io.open(state_home .. "/niwaniwa/workspace-layouts", "r")
if saved_layouts then
    for line in saved_layouts:lines() do
        local id, layout = line:match("^(%d+)%s+(%a+)$")
        if id and (layout == "dwindle" or layout == "scrolling") then
            hl.workspace_rule({ workspace = id, layout = layout })
        end
    end
    saved_layouts:close()
end

------------------------------------------------------------------------------
-- Keybindings
------------------------------------------------------------------------------

local function bind(keys, action, options)
    if type(action) == "string" then
        action = hl.dsp.exec_cmd(action)
    end
    hl.bind(keys, action, options)
end

-- Applications
bind("SUPER + RETURN", terminal)
bind("SUPER + SPACE", launcher)
bind("SUPER + SHIFT + F", files)
bind("SUPER + SHIFT + B", browser)
bind("SUPER + SHIFT + RETURN", browser)
bind("SUPER + SHIFT + N", editor)

-- Windows
bind("SUPER + W", hl.dsp.window.close())
bind("SUPER + Q", hl.dsp.window.close())
bind("SUPER + J", hl.dsp.layout("togglesplit"))
bind("SUPER + P", hl.dsp.window.pseudo())
bind("SUPER + T", hl.dsp.window.float({ action = "toggle" }))
bind("SUPER + F", hl.dsp.window.fullscreen({ mode = "fullscreen" }))
bind("SUPER + ALT + F", hl.dsp.window.fullscreen({ mode = "maximized" }))
bind("SUPER + L", "niwaniwa-workspace-layout")
bind("SUPER + ALT + L", "niwaniwa-workspace-layout")

for _, d in ipairs({ { "LEFT", "l" }, { "RIGHT", "r" }, { "UP", "u" }, { "DOWN", "d" } }) do
    bind("SUPER + " .. d[1], hl.dsp.focus({ direction = d[2] }))
    bind("SUPER + SHIFT + " .. d[1], hl.dsp.window.swap({ direction = d[2] }))
end

bind("SUPER + minus", hl.dsp.window.resize({ x = -100, y = 0, relative = true }))
bind("SUPER + equal", hl.dsp.window.resize({ x = 100, y = 0, relative = true }))
bind("SUPER + SHIFT + minus", hl.dsp.window.resize({ x = 0, y = -100, relative = true }))
bind("SUPER + SHIFT + equal", hl.dsp.window.resize({ x = 0, y = 100, relative = true }))

bind("SUPER + mouse:272", hl.dsp.window.drag(), { mouse = true })
bind("SUPER + mouse:273", hl.dsp.window.resize(), { mouse = true })

bind("ALT + TAB", hl.dsp.window.cycle_next())
bind("ALT + SHIFT + TAB", hl.dsp.window.cycle_next({ next = false }))

-- Workspaces
for i = 1, 10 do
    local key = i % 10
    bind("SUPER + " .. key, hl.dsp.focus({ workspace = i }))
    bind("SUPER + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }))
end
bind("SUPER + TAB", hl.dsp.focus({ workspace = "m+1" }))
bind("SUPER + SHIFT + TAB", hl.dsp.focus({ workspace = "m-1" }))
bind("SUPER + CTRL + TAB", hl.dsp.focus({ workspace = "previous_per_monitor" }))
bind("SUPER + S", hl.dsp.workspace.toggle_special("scratchpad"))
bind("SUPER + ALT + S", hl.dsp.window.move({ workspace = "special:scratchpad", follow = false }))
bind("SUPER + mouse_down", hl.dsp.focus({ workspace = "m+1" }))
bind("SUPER + mouse_up", hl.dsp.focus({ workspace = "m-1" }))

-- Session
bind("SUPER + ESCAPE", "hyprlock")
bind("SUPER + SHIFT + ESCAPE", "hyprctl dispatch 'hl.dsp.exit()'")
bind("SUPER + CTRL + SHIFT + SPACE", "niwaniwa-theme next")

-- Screenshots: a region to the clipboard, or the whole screen to a file
bind("PRINT", "sh -c 'grim -g \"$(slurp)\" - | wl-copy'")
bind("SHIFT + PRINT", "sh -c 'mkdir -p ~/Pictures && grim ~/Pictures/screenshot-$(date +%Y%m%d-%H%M%S).png'")

-- Media and hardware keys
local locked = { locked = true }
local repeating = { locked = true, repeating = true }
bind("XF86AudioRaiseVolume", "wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+", repeating)
bind("XF86AudioLowerVolume", "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-", repeating)
bind("XF86AudioMute", "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle", locked)
bind("XF86AudioMicMute", "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle", locked)
bind("XF86MonBrightnessUp", "brightnessctl -e4 -n2 set 5%+", repeating)
bind("XF86MonBrightnessDown", "brightnessctl -e4 -n2 set 5%-", repeating)
bind("XF86AudioNext", "playerctl next", locked)
bind("XF86AudioPause", "playerctl play-pause", locked)
bind("XF86AudioPlay", "playerctl play-pause", locked)
bind("XF86AudioPrev", "playerctl previous", locked)

------------------------------------------------------------------------------
-- Started with the session
------------------------------------------------------------------------------

-- The XDG autostart entries in /etc/xdg/autostart and ~/.config/autostart
-- (the Bluetooth pairing agent, the VM clipboard agent)
-- run as systemd user services once the environment is imported; entries
-- meant only for other desktops are skipped by their OnlyShowIn lines.
-- The polkit agent, which asks for the password when Settings or anything
-- else needs an administrator, starts in the same command: its unit skips
-- itself when WAYLAND_DISPLAY has not been imported yet, and each exec_cmd
-- runs in parallel with the others.
hl.on("hyprland.start", function()
    hl.exec_cmd("dbus-update-activation-environment --systemd --all"
        .. " && systemctl --user start xdg-desktop-autostart.target hyprpolkitagent.service")
    hl.exec_cmd("niwaniwa-theme apply")
    hl.exec_cmd("niwaniwa-vm-display")
    hl.exec_cmd("niwaniwa-idle")
    hl.exec_cmd("qs -c niwaniwa")
end)
