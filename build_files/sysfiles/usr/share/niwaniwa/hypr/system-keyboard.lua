-- The keyboard set for the whole computer, at installation or with
-- "localectl set-x11-keymap": returns a table with layout, variant and
-- options, as Hyprland's kb_layout, kb_variant and kb_options take them.
-- US English when nothing is set. Used by the login screen and by
-- niwaniwa.lua when the account has no layout of its own.

local keyboard = { layout = "us", variant = "", options = "" }
local file = io.open("/etc/X11/xorg.conf.d/00-keyboard.conf", "r")
if file then
    for line in file:lines() do
        keyboard.layout = line:match('Option%s+"XkbLayout"%s+"([^"]+)"') or keyboard.layout
        keyboard.variant = line:match('Option%s+"XkbVariant"%s+"([^"]*)"') or keyboard.variant
        keyboard.options = line:match('Option%s+"XkbOptions"%s+"([^"]*)"') or keyboard.options
    end
    file:close()
end
return keyboard
