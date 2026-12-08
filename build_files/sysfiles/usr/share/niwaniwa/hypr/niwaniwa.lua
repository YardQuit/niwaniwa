-- Niwaniwa's Hyprland defaults.
--
-- Loaded by ~/.config/hypr/hyprland.lua, which niwaniwa-session writes on the
-- first login. Change things there, after the line that loads this file: a
-- later setting wins over an earlier one. This file is part of the image and
-- is replaced on every update.
--
-- Keybindings follow Omarchy's where Omarchy has one; they are listed in
-- /usr/share/niwaniwa/keybindings and changed in Settings.

local terminal = "kitty"
local launcher = "qs -c niwaniwa ipc call launcher toggle"
local files = "folio"
local browser = "firefox"
local editor = "tuatara --gui"

------------------------------------------------------------------------------
-- Monitors and environment
------------------------------------------------------------------------------

hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })

-- The screens as set in Settings > Displays, one hl.monitor line per screen.
local config_home = os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")
-- NIWANIWA_DATA_DIR replaces /usr/share/niwaniwa, for the tests.
local data_dir = os.getenv("NIWANIWA_DATA_DIR") or "/usr/share/niwaniwa"

-- The settings (niwaniwa-settings): "key=value" lines, the image's defaults
-- in /usr/share/niwaniwa/settings, then the account's own, where a key wins.
local settings = {}
for _, path in ipairs({ data_dir .. "/settings", config_home .. "/niwaniwa/settings" }) do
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
local monitors_file = config_home .. "/niwaniwa/monitors.lua"
local monitors = io.open(monitors_file, "r")
if monitors then
    monitors:close()
    dofile(monitors_file)
end

-- workspace_<n>_screen (Settings > Displays) puts workspace n on that
-- screen. The lowest workspace a screen has is the one it shows when it
-- comes on; elsewhere Hyprland would take the lowest free one.
local own_workspaces = {}
for key, screen in pairs(settings) do
    local n = tonumber(key:match("^workspace_(%d+)_screen$") or "")
    if n and screen ~= "" then
        own_workspaces[#own_workspaces + 1] = { n = n, screen = screen }
    end
end
table.sort(own_workspaces, function(a, b) return a.n < b.n end)
local has_default = {}
for _, w in ipairs(own_workspaces) do
    hl.workspace_rule({ workspace = tostring(w.n), monitor = w.screen, default = not has_default[w.screen] })
    has_default[w.screen] = true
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
-- Look and feel; the window_* settings come from Settings > Windows
------------------------------------------------------------------------------

hl.config({
    general = {
        gaps_in = number("window_gaps_in", 0),
        gaps_out = number("window_gaps_out", 0),
        border_size = number("window_border", 2),
        col = {
            active_border = "rgba(7aa2f7ee)",
            inactive_border = "rgba(414868aa)",
        },
        resize_on_border = true,
        layout = "dwindle",
    },
    decoration = {
        rounding = number("window_rounding", 0),
        -- window_dim is how much darker unfocused windows are, in percent.
        dim_inactive = number("window_dim", 0) > 0,
        dim_strength = math.min(math.max(number("window_dim", 0), 0), 100) / 100,
        shadow = { enabled = flag("window_shadow", true), range = 4, render_power = 3, color = 0xee1a1a1a },
        blur = { enabled = flag("window_blur", true), size = 3, passes = 1 },
    },
    animations = { enabled = flag("window_animations", false) },
    dwindle = { preserve_split = true },
    scrolling = { fullscreen_on_one_column = true },
    misc = { force_default_wallpaper = 0, disable_hyprland_logo = true },
    -- Focus follows the pointer (1), or a click moves it (2), while the
    -- wheel still scrolls the window under the pointer.
    input = { follow_mouse = settings.window_focus == "click" and 2 or 1 },
})

-- window_animations above switches every animation; each window_animate_*
-- setting then switches one kind. All take window_animation_ms, which
-- Hyprland counts in tenths of a second; the animations not named here
-- inherit from the one above them ("global" at the top).
local animation_speed = math.max(0.1, number("window_animation_ms", 150) / 100)
local function animate(leaf, enabled, style)
    hl.animation({ leaf = leaf, enabled = enabled, speed = animation_speed, bezier = "default", style = style })
end
local workspace_styles = { slide = "slide", slidevert = "slidevert", fade = "fade" }
animate("global", true)
animate("windows", flag("window_animate_windows", true))
animate("fade", flag("window_animate_fade", true))
animate("border", flag("window_animate_fade", true))
animate("layers", flag("window_animate_popups", true))
animate("fadeLayers", flag("window_animate_popups", true))
animate("workspaces", flag("window_animate_workspaces", true),
    workspace_styles[settings.window_workspace_style] or "slide")

-- window_smart_gaps: a lone tiled window (w[tv1]), or a full-screen one
-- (f[1]), fills its workspace without gaps, border or rounded corners.
if flag("window_smart_gaps", false) then
    for _, workspace in ipairs({ "w[tv1]", "f[1]" }) do
        hl.workspace_rule({ workspace = workspace, gaps_in = 0, gaps_out = 0 })
        hl.window_rule({
            name = "alone-" .. workspace,
            match = { float = false, workspace = workspace },
            border_size = 0,
            rounding = 0,
        })
    end
end

------------------------------------------------------------------------------
-- Keyboard, mouse and touchpad, as set in Settings (niwaniwa-settings)
------------------------------------------------------------------------------

-- No layout of the account's own means the computer's (system-keyboard.lua).
local keyboard = dofile(data_dir .. "/hypr/system-keyboard.lua")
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
    -- The pointer hides after cursor_hide_seconds still (0 never), and on a
    -- key press with cursor_hide_while_typing; moving the mouse shows it.
    cursor = {
        inactive_timeout = math.max(number("cursor_hide_seconds", 0), 0),
        hide_on_key_press = flag("cursor_hide_while_typing", false),
    },
})

-- A mouse or touchpad with settings of its own (Settings > Mouse &
-- touchpad): device_<id>_name is Hyprland's name for it, <id> being that
-- name with every character but a-z and 0-9 made "_", and device_<id>_ then
-- pointer_speed, pointer_acceleration, natural_scroll or left_handed its
-- own values. What it leaves unset follows the settings above, and an empty
-- name turns its own settings off.
for key, name in pairs(settings) do
    local id = key:match("^device_([%w_]+)_name$")
    if id and name ~= "" then
        local own = "device_" .. id .. "_"
        local acceleration = flag(own .. "pointer_acceleration", nil)
        hl.device({
            name = name,
            sensitivity = number(own .. "pointer_speed", nil),
            accel_profile = acceleration == nil and nil or (acceleration and "adaptive" or "flat"),
            natural_scroll = flag(own .. "natural_scroll", nil),
            left_handed = flag(own .. "left_handed", nil),
        })
    end
end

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

local theme = settings.theme or "ao"
for _, dir in ipairs({ config_home .. "/niwaniwa/themes/" .. theme, data_dir .. "/themes/" .. theme }) do
    local file = io.open(dir .. "/hyprland.lua", "r")
    if file then
        file:close()
        dofile(dir .. "/hyprland.lua")
        break
    end
end

-- window_border_active and window_border_inactive (Settings > Windows) give
-- the borders, and a window group's, colours of their own over the theme's:
-- "#rrggbb", or "#rrggbbaa" with opacity. Empty, or anything else, keeps
-- the theme's.
local function border_colour(key)
    local hex = (settings[key] or ""):match("^#?(%x+)$")
    if hex and #hex == 6 then
        return "rgb(" .. hex .. ")"
    elseif hex and #hex == 8 then
        return "rgba(" .. hex .. ")"
    end
end
local active_colour = border_colour("window_border_active")
local inactive_colour = border_colour("window_border_inactive")
hl.config({
    general = { col = { active_border = active_colour, inactive_border = inactive_colour } },
    group = { col = { border_active = active_colour, border_inactive = inactive_colour } },
})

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
--
-- The keys come from /usr/share/niwaniwa/keybindings ("name | keys | what it
-- does"), then the account's ~/.config/niwaniwa/keybindings ("name=keys"),
-- where a name wins; Settings > Keyboard shortcuts writes that file. The
-- actions are here, by name.

local function sh(command)
    return hl.dsp.exec_cmd(command)
end

local locked = { locked = true }
local repeating = { locked = true, repeating = true }

local actions = {
    terminal = sh(terminal),
    launcher = sh(launcher),
    files = sh(files),
    browser = sh(browser),
    editor = sh(editor),

    close = hl.dsp.window.close(),
    split = hl.dsp.layout("togglesplit"),
    pseudo = hl.dsp.window.pseudo(),
    float = hl.dsp.window.float({ action = "toggle" }),
    fullscreen = hl.dsp.window.fullscreen({ mode = "fullscreen" }),
    maximize = hl.dsp.window.fullscreen({ mode = "maximized" }),
    layout = sh("niwaniwa-workspace-layout"),
    narrower = hl.dsp.window.resize({ x = -100, y = 0, relative = true }),
    wider = hl.dsp.window.resize({ x = 100, y = 0, relative = true }),
    shorter = hl.dsp.window.resize({ x = 0, y = -100, relative = true }),
    taller = hl.dsp.window.resize({ x = 0, y = 100, relative = true }),
    cycle_next = hl.dsp.window.cycle_next(),
    cycle_previous = hl.dsp.window.cycle_next({ next = false }),

    next_workspace = hl.dsp.focus({ workspace = "m+1" }),
    previous_workspace = hl.dsp.focus({ workspace = "m-1" }),
    last_workspace = hl.dsp.focus({ workspace = "previous_per_monitor" }),
    scratchpad = hl.dsp.workspace.toggle_special("scratchpad"),
    move_to_scratchpad = hl.dsp.window.move({ workspace = "special:scratchpad", follow = false }),

    lock = sh("niwaniwa-lock"),
    log_out = sh("hyprctl dispatch 'hl.dsp.exit()'"),
    next_theme = sh("niwaniwa-theme next"),
    screenshot_region = sh("sh -c 'grim -g \"$(slurp)\" - | wl-copy'"),
    screenshot_screen = sh("sh -c 'mkdir -p ~/Pictures && grim ~/Pictures/screenshot-$(date +%Y%m%d-%H%M%S).png'"),

    volume_up = { sh("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"), repeating },
    volume_down = { sh("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"), repeating },
    mute = { sh("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), locked },
    mic_mute = { sh("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), locked },
    brightness_up = { sh("brightnessctl -e4 -n2 set 5%+"), repeating },
    brightness_down = { sh("brightnessctl -e4 -n2 set 5%-"), repeating },
    media_next = { sh("playerctl next"), locked },
    media_play_pause = { sh("playerctl play-pause"), locked },
    media_previous = { sh("playerctl previous"), locked },
}
for _, d in ipairs({ { "left", "l" }, { "right", "r" }, { "up", "u" }, { "down", "d" } }) do
    actions["focus_" .. d[1]] = hl.dsp.focus({ direction = d[2] })
    actions["swap_" .. d[1]] = hl.dsp.window.swap({ direction = d[2] })
end
for i = 1, 10 do
    actions["workspace_" .. i] = hl.dsp.focus({ workspace = i })
    actions["move_to_workspace_" .. i] = hl.dsp.window.move({ workspace = i })
end

local function trim(text)
    return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

local own_keys = {}
local own_file = io.open(config_home .. "/niwaniwa/keybindings", "r")
if own_file then
    for line in own_file:lines() do
        local name, keys = line:match("^%s*([%w_]+)%s*=(.*)$")
        if name then
            own_keys[name] = trim(keys)
        end
    end
    own_file:close()
end

local bindings = io.open(data_dir .. "/keybindings", "r")
if bindings then
    for line in bindings:lines() do
        local name, keys, description = line:match("^%s*([%w_]+)%s*|([^|]*)|(.*)$")
        local action = name and actions[name]
        if action then
            local options = {}
            if type(action) == "table" and action[2] then
                for k, v in pairs(action[2]) do options[k] = v end
                action = action[1]
            end
            options.description = trim(description)
            for key in (own_keys[name] or keys):gmatch("[^,]+") do
                if trim(key) ~= "" then
                    hl.bind(trim(key), action, options)
                end
            end
        end
    end
    bindings:close()
end

-- The mouse: Super and the left button moves a window, the right button
-- resizes it, and the wheel goes through the workspaces.
hl.bind("SUPER + mouse:272", hl.dsp.window.drag(), { mouse = true })
hl.bind("SUPER + mouse:273", hl.dsp.window.resize(), { mouse = true })
hl.bind("SUPER + mouse_down", hl.dsp.focus({ workspace = "m+1" }))
hl.bind("SUPER + mouse_up", hl.dsp.focus({ workspace = "m-1" }))

-- While Settings records a new shortcut it switches to this submap, which
-- has no bindings of its own, so the keys reach Settings instead of doing
-- what they are bound to. Escape leaves it, should Settings not.
hl.define_submap("niwaniwa-record", function()
    hl.bind("ESCAPE", hl.dsp.submap("reset"))
end)

------------------------------------------------------------------------------
-- Started with the session
------------------------------------------------------------------------------

-- The XDG autostart entries in /etc/xdg/autostart and ~/.config/autostart
-- (the Bluetooth pairing agent, the VM clipboard agent)
-- run as systemd user services once the environment is imported; entries
-- meant only for other desktops are skipped by their OnlyShowIn lines.
-- They start in the same command as the import, since each exec_cmd runs
-- in parallel with the others. The polkit agent, which asks for the password
-- when Settings or anything else needs an administrator, is polkit.qml in a
-- QuickShell process of its own, always the image's copy.
hl.on("hyprland.start", function()
    hl.exec_cmd("dbus-update-activation-environment --systemd --all"
        .. " && systemctl --user start xdg-desktop-autostart.target")
    hl.exec_cmd("niwaniwa-theme apply")
    hl.exec_cmd("niwaniwa-vm-display")
    hl.exec_cmd("niwaniwa-idle")
    hl.exec_cmd("qs -c niwaniwa")
    hl.exec_cmd("qs -p /etc/xdg/quickshell/niwaniwa/polkit.qml")
end)
