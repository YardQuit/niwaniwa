# Niwaniwa

Niwaniwa is a Fedora Atomic desktop, delivered as a bootable container image
(a "bootc" image). It runs [Hyprland](https://hypr.land) with a
[QuickShell](https://quickshell.org) top bar, and keybindings that
follow Omarchy's. The whole system is defined by a `Containerfile`, built by
GitHub Actions, published to `ghcr.io`, and installed with `bootc switch` or
from an ISO.

It started as a template for bootc images and still runs on that machinery:
the build, the signing, the rename script and the tests below are the
template's. The desktop is added on top, starting from `fedora-bootc` rather
than from one of Fedora's ready-made desktops, with Hyprland and QuickShell
built from source in the image build.

It is for **RPM-based** bases: `build_files/build.sh` installs with `dnf5` or
`dnf` and records what arrived with `rpm`. Fedora is what it is built and
tested on, and the template side also covers CentOS Stream - the full list is
under [What you need](#what-you-need).

Everything here is plain YAML, TOML and Bash - no build tool to install, no
generated files, nothing hidden.

<!-- toc -->

- [What you get out of the box](#what-you-get-out-of-the-box)
- [The desktop](#the-desktop)
- [Keybindings](#keybindings)
- [Bar applets](#bar-applets)
- [Packages built from source](#packages-built-from-source)
- [What you need](#what-you-need)
- [Quick start](#quick-start)
- [What each file does](#what-each-file-does)
- [Customising the image](#customising-the-image)
- [Packages that install into /opt](#packages-that-install-into-opt)
- [How the image identifies itself](#how-the-image-identifies-itself)
- [Building locally](#building-locally)
- [Checks](#checks)
  - [Removing the tests](#removing-the-tests)
- [ISOs in CI](#isos-in-ci)
- [Keeping machines up to date](#keeping-machines-up-to-date)
- [What an image-based system buys you](#what-an-image-based-system-buys-you)
- [Recovering from a bad change](#recovering-from-a-bad-change)
- [Updating from the template](#updating-from-the-template)
- [Signing (required)](#signing-required)
  - [Verifying updates on the running system](#verifying-updates-on-the-running-system)
  - [Building without signatures](#building-without-signatures)
- [Graphical boot](#graphical-boot)
- [Deliberately not included](#deliberately-not-included)
- [Why the workflows use podman directly](#why-the-workflows-use-podman-directly)
- [License](#license)

<!-- /toc -->

## What you get out of the box

The image builds a usable desktop as it stands, and every default below is a
plain, commented line in `build_files/build.sh` or `build_files/rpm_packages`
that you can delete:

- **A Hyprland desktop.** A login screen, a session with a top bar, the Ao
  themes and a set of keybindings - see "The desktop" below.
- **Hyprland and QuickShell built from source.** Fedora does not package them,
  so the image build compiles them from pinned release tarballs - see
  "Packages built from source" below.
- **A graphical boot.** plymouth, plus the `rhgb quiet` kernel arguments, plus
  an initramfs that actually contains plymouth - see "Graphical boot" below.
  `fedora-bootc` ships none of the three.
- **Automatic updates, staged not applied.** `bootc-fetch-apply-updates.timer`
  is enabled, with a drop-in that removes `--apply`, so a new image downloads
  quietly and goes live at your next reboot. Nothing reboots under you.
- **A working `/etc/cron.daily`.** `cronie-anacron` and `crontabs` are
  installed and `crond` enabled; anacron catches up jobs whose window was
  missed while the machine was off.
- **`tuned` and `firewalld`** installed and enabled. firewalld's polkit policy
  is Fedora Workstation's: an administrator at the machine changes the
  firewall without a password.
- **Fingerprints and security keys, per service.** `fprintd` and `pam_u2f`
  are installed; Settings > Security enrolls fingers, registers FIDO2/U2F
  keys, and chooses for the login screen, `sudo` and the lock screen
  whether either works besides the password. authselect's
  `with-fingerprint` feature is off, so nothing asks for a finger until it
  is chosen there. The choices are written by a root helper,
  `/usr/libexec/niwaniwa-admin`, run through `pkexec` after an
  administrator's password, into `/etc/pam.d/niwaniwa-auth-<service>`,
  which each service's PAM file includes. Security keys are kept in
  `/etc/niwaniwa/u2f_keys`, which only root can change. On the login screen
  the quick ways are asked when Enter is pressed with no password typed.
- **No sleep with the lid closed while docked.** A logind drop-in
  (`build_files/sysfiles/usr/lib/systemd/logind.conf.d/10-lid-docked.conf`)
  ignores the lid when the laptop is docked or on mains power, so you can keep
  working on an external screen. On battery, closing the lid still suspends.
- **A desktop package set** in `build_files/rpm_packages` - kitty, fuzzel (a
  spare launcher), pavucontrol, Firefox, Chromium, PipeWire, Cascadia Mono
  NF as the monospace font, icon themes, plus command line tools such as
  `bat`, `btop`, `distrobox`, `fastfetch`, `fzf`, `ripgrep`, `tmux` and
  `zoxide` - all in one flat alphabetical list.
- **Tuatara, csvdt and facematch.** Our own programs, installed from their
  newest release on every build - see section 5a of `build.sh`. Beside them
  comes what Tuatara and its packages use: LibreOffice Writer, Calc and
  Impress for Office files, XeLaTeX for Org export to PDF, and WeasyPrint.
- **Tuatara as the only editor.** The base image's nano and vi are removed,
  and `EDITOR` and `VISUAL` name Tuatara, so `git commit`, `sudoedit`,
  `visudo` and `systemctl edit` open it in the terminal.
- **Remote desktop.** [gliff](https://github.com/omacom/gliff), Omarchy's
  remote desktop for Hyprland over ssh, built from its release: run `gliff
  user@host` (or Gliff in the launcher) to see and use another Hyprland
  machine that runs an ssh server; this machine's `gliff-server` answers
  the same way. See [Packages built from source](#packages-built-from-source).
- **Files.** [Folio](https://github.com/omacom/folio), Omarchy's file
  manager, built from its release in place of Nautilus: `Super+Shift+F`, or
  Files in the launcher. It opens folders for other applications and follows
  the theme: `niwaniwa-theme` links the current theme to
  `~/.local/state/omarchy/current/theme`, where Omarchy's applications look,
  and writes the `font_size` setting to `~/.config/omarchy/shell.toml` unless
  that file is Omarchy's own.
- **MEGA and Tailscale.** MEGAcmd from MEGA's own signed repository, with
  [megacmd-applet](https://github.com/YardQuit/megacmd-applet)'s core and its
  sync engine started at login (section 5b), and Tailscale from Fedora with
  `tailscaled` enabled (section 8). Their bar applets install by themselves
  once their QuickShell packages are released (section 5c); see
  [Bar applets](#bar-applets).
- **The image identifies as itself.** `/etc/os-release` is rebranded with your
  image's name and repository URLs (kept in step by `set-image-name.sh`), so
  About pages and bug-report links point at you, not at the base - see "How
  the image identifies itself" below.
- **Signed, verified updates.** CI signs every published image and the image
  refuses to update to anything unsigned. This one needs something from you -
  a cosign key pair, see "Signing" below - and the first build fails until it
  has one.

Commented examples, off by default, cover packages that install into `/opt`,
COPR repos, third-party repos, upstream `curl | sh` installers, requiring a
YubiKey for `sudo`, and changing the firewalld default zone.

## The desktop

**Session and login.** `greetd` runs the login screen on the first virtual
terminal (section 8a of `build.sh`). The screen is `greeter.qml` in the
QuickShell configuration, in the same colours as the bar, shown by a Hyprland
of its own (`/usr/share/niwaniwa/greeter/hyprland.lua`) that has no key
bindings, so nothing can be started from it before a login. greetd checks the
password with PAM; the screen runs as the unprivileged `greetd` account and
only passes on what is typed. The form shows on every screen, and the keyboard goes
to the one under the mouse. It lists every session in
`/usr/share/wayland-sessions` and starts Niwaniwa unless you pick another
(`F2` picks the next user, `F3` the next session). *Another user* (or `F4`)
lets you type a user name instead, for an account not in the list. It
remembers the last user and session. The keyboard layout is the one set at installation. The
session entry is `usr/share/wayland-sessions/niwaniwa.desktop`, and it runs
`niwaniwa-session`, which starts Hyprland with `start-hyprland`. The session
also starts the XDG autostart entries (`/etc/xdg/autostart`,
`~/.config/autostart`) as systemd user services, so the Bluetooth pairing
agent (`niwaniwa-bluetooth-agent`, which asks in a small window before a
device pairs) and the VM clipboard agent run; entries meant only for other
desktops are skipped. The default boot target is `graphical.target`.

**Lock screen.** `Super+Escape`, *lock* in the power menu, the idle times in
Settings > Power and every suspend lock the screen with `niwaniwa-lock`. The
screen is `lock.qml`, in the login screen's look and the current theme, run
as a QuickShell instance of its own so that nothing in the bar can take it
down. It locks through Wayland's session lock protocol: Hyprland itself hides
the desktop and keeps input from every other program until the lock screen
says the password was right, and a suspend waits until the screen is locked.
The password is checked by PAM (`/etc/pam.d/niwaniwa-lock`), in a helper
process of QuickShell's. When Settings > Security chooses them for the lock
screen, a fingerprint works at any time and a security key on Enter with
nothing typed, each through a PAM service of its own
(`niwaniwa-lock-fingerprint`, `niwaniwa-lock-key`).

If the lock screen ever crashes, the screen stays locked and Hyprland shows a
message saying so. To get back in, switch to a text console with
`Ctrl+Alt+F3`, log in, and start a new lock screen, which then unlocks as
usual:

```bash
hyprctl --instance 0 eval 'hl.config({ misc = { allow_session_lock_restore = true } })'
hyprctl --instance 0 dispatch 'hl.dsp.exec_cmd("niwaniwa-lock")'
hyprctl --instance 0 eval 'hl.config({ misc = { allow_session_lock_restore = false } })'
```

The last command turns the setting off again: while it is on, any program in
the session could replace the lock screen. Return with `Ctrl+Alt+F2` (or
whichever console the session is on).

**Bar.** The shell is a small QuickShell configuration in
`/etc/xdg/quickshell/niwaniwa/`, started with `qs -c niwaniwa` when the session
starts, with a bar on every screen. The bar, the launcher, the login screen
and Settings look like a terminal program: one monospace font, square
corners, thin frames, and text set apart by weight, colour and a few sizes
rather than by boxes and shadows. Network, Bluetooth, volume and battery are
icons on the bar, as in Omarchy, and a click on one opens its Settings panel in a
popup under it; what is chosen is shown reversed.

| File | Purpose |
| --- | --- |
| `shell.qml` | Puts a bar on every screen. |
| `Bar.qml` | The top bar: by default workspaces and the active workspace's layout on the left, the window title in the middle, installed applets, tray, network, Bluetooth, volume, battery, clock, notifications (a bell opening their list, with do not disturb) and the power menu (stay awake, do not disturb, lock, log out, suspend, restart, shut down) on the right. Network, Bluetooth, volume and battery open their Settings panel under them (`BarPanelButton.qml`, `BarPopup.qml`). |
| `BarLayout.qml` | Which items the bar shows, on which side and in what order, from the `bar_*` settings (Settings' Top bar panel), and the applets installed; see [Bar applets](#bar-applets). |
| `Launcher.qml` | The application launcher on `Super+Space`: type to search the installed applications, Enter starts one. Those you start most often come first among equal matches; the counts are in `~/.local/state/niwaniwa/launcher-history`. |
| `PolkitPrompt.qml`, `polkit.qml` | The session's polkit agent, in a QuickShell process of its own and always the image's copy: when Settings, `pkexec` or another program needs a password, it asks for it over the focused screen, in the theme's look. |
| `Notifications.qml` | The session's notification service: new notifications pop up in the top right corner (`Toasts.qml`), and every one is kept in the list under the bell (`NotificationCenter.qml`) until dismissed. Do not disturb (the `do_not_disturb` setting) lets only urgent ones pop up. |
| `Theme.qml` | Colours, font and sizes shared by the bar, the applets, the login screen and Settings, read from the current theme. |
| `tui/` | Settings' controls drawn in the manner of a terminal: `[ Apply ]` buttons, `[x]` check boxes, `[on ]` switches, block sliders. A file that imports `tui` after `QtQuick.Controls.Basic` gets them in place of Basic's. |
| `Settings.qml` | The settings the shell reads; see "Settings and themes" below. |

A copy of that directory in `~/.config/quickshell/niwaniwa/` is used instead of
the image's.

**Layouts.** Each workspace is either tiled, using Hyprland's dwindle layout,
or scrolling, where windows sit in a row you scroll along. `Super+L` switches
the active workspace between the two. The choice is written to
`~/.local/state/niwaniwa/workspace-layouts` by `niwaniwa-workspace-layout` and
read back at the next login, so each workspace keeps its layout. There is no
floating mode: windows are always part of the layout, and a single window can
be floated with `Super+T`.

**Keybindings.** See [Keybindings](#keybindings) below.

**In a virtual machine.** The image carries the guest tools for QEMU/KVM
(virt-manager, GNOME Boxes), VMware, VirtualBox and Hyper-V; each starts only
on its own hypervisor (section 8b of `build.sh`). In a VM the screen follows
the window's size: `niwaniwa-vm-display`, started with the session, reloads
Hyprland when the virtual graphics card announces a new size, so Hyprland
picks it up. In virt-manager turn on *View → Scale Display → Auto resize VM
with window*. Hyprland also draws the cursor itself in a VM, where the
hardware cursor is often invisible.

**The Settings app.** *Settings* in the launcher (or `niwaniwa-control-center`,
optionally with a panel name) opens niwaniwa's own settings app, written in
QuickShell like the bar and in the same colours. Its panels:

| Panel | What it changes |
| --- | --- |
| Appearance | The theme and whether applications are dark or light, the wallpaper among the theme's backgrounds and your pictures in `~/Pictures/Wallpapers`, and the fonts: the system's (the shell, Settings, the launcher and, once chosen, GTK applications), the top bar's and the terminals', each a family and a size. |
| Windows | Whether the keys go to the window under the pointer or the one last clicked, the gaps between windows and at the screen's edges (none by default), the border's width, rounded corners and their radius, shadow and blur, and whether windows animate and for how long. |
| Top bar | Which items the bar shows, on which side, in what order and at what text size: workspaces, layout, window title, tray, network, Bluetooth, volume, battery, clock, power menu and each installed applet. An item left at "bar" takes the bar's font size from Appearance; icons are drawn a little larger than text of the same size. |
| Displays | Where the screens stand, dragged in a map of them that snaps to their edges, and each screen's resolution, scale, orientation (turned and flipped), variable refresh rate (off, on, or only for full-screen windows or full-screen games and video) and whether it is used. Saved to `~/.config/niwaniwa/monitors.lua`, which `niwaniwa.lua` loads; unless you keep a change within 15 seconds, the previous settings come back. With more than one screen, Workspaces puts each of the workspaces 1 to 10 on a screen of its own (the `workspace_<n>_screen` settings) and moves it there at once. |
| Sound | Output and input devices, their volume and mute, each playing application's volume, each sound card's profile, and a switch that takes a card or a single device (an HDMI output, a USB microphone) away from every application for good. |
| Power | The battery, the power mode (performance, balanced, power saver), when the screensaver starts, the screen turns off and the computer suspends, separately on AC and on battery, and when the password is asked for: as the screensaver ends, as the screen turns off, or never. |
| Network | Wi-Fi on or off, its networks (connect, password, forget) and the wired connections. VPN, enterprise Wi-Fi and fixed addresses open `nm-connection-editor`. |
| Bluetooth | The adapter on or off and visible, pairing, connecting and forgetting devices. Pairing questions come from `niwaniwa-bluetooth-agent`. |
| Keyboard | Layouts and the key to switch between them, Caps Lock and the compose key, key repeat; and the computer's layout (for the login screen) through `localectl`. |
| Keyboard shortcuts | Every keybinding by section: click its keys and press new ones, put the default back, or unbind it. Keys used twice are marked. |
| Mouse & touchpad | Pointer speed and acceleration, left-handed, natural scrolling for mouse and touchpad, tap to click, touchpad off while typing, tap to drag and drag lock (a drag goes on after the finger lifts). |
| Users | Your name on the login screen and your picture (through AccountsService), and your password (`passwd` in a terminal). |
| Security | Fingerprints per finger, security keys, and where each is used: the login screen, `sudo`, the lock screen. |
| Firewall | firewalld on or off; the profile (Home, Work, Public, Fedora desktop, Strict, Block, Trusted, or another firewalld zone); simple rules: the services and ports let in, and rules that allow, refuse or ignore one address or network; custom rules typed as firewalld rich rules; a live log of refused (or logged) packets with a filter; and SSH: the server on or off (let in through the firewall with it), root login (with a key only) and keys only. |
| About | The computer's name, the system and its image, the hardware, and updates: a check for a newer image, downloading it, and restarting into a downloaded one. An administrator needs no password for the check and the download (`niwaniwa-update`, through `pkexec`). |

It changes things through the same commands and files you would use by hand,
so it keeps no state of its own. The app is `control-center.qml` and the
panels are in `controlcenter/`, in `/etc/xdg/quickshell/niwaniwa/`.

**Settings and themes.** Settings are `key=value` lines. The defaults are
in `/usr/share/niwaniwa/settings`, and your own go in
`~/.config/niwaniwa/settings`, where a key wins over the default.
`niwaniwa-settings` prints them and `niwaniwa-settings set <key> <value>`
changes one. The bar follows a change at once.

| Setting | Default | Meaning |
| --- | --- | --- |
| `theme` | `ao` | The theme. |
| `mode` | (empty) | `dark` or `light` for GTK applications, Firefox, Chromium and file choosers; empty means the theme's own. |
| `wallpaper` | (empty) | An image to use as the wallpaper; empty means the theme's own. Switching theme empties it. |
| `screen_off_ac` | `600` | Seconds idle on AC before the screen locks and turns off; `0` is never. |
| `suspend_ac` | `0` | Seconds idle on AC before the computer suspends; `0` is never. |
| `screen_off_battery` | `180` | As `screen_off_ac`, on battery. |
| `suspend_battery` | `300` | As `suspend_ac`, on battery. |
| `kb_layout`, `kb_variant`, `kb_options` | (empty) | Keyboard layouts (`us,no`), their variants and XKB options, as Hyprland takes them. An empty layout means the computer's, set at installation. |
| `repeat_rate`, `repeat_delay` | `25`, `600` | Key repeat: keys a second, and milliseconds before it starts. |
| `pointer_speed` | `0` | From `-1` to `1`. |
| `pointer_acceleration`, `left_handed` | `true`, `false` | |
| `mouse_natural_scroll`, `touchpad_natural_scroll` | `false`, `true` | |
| `touchpad_tap_to_click`, `touchpad_disable_while_typing` | `true`, `true` | |
| `cursor_hide_seconds`, `cursor_hide_while_typing` | `0`, `false` | Seconds still before the pointer hides (`0` is never); whether a key press hides it. |
| `device_<id>_name`, `device_<id>_pointer_speed`, `device_<id>_pointer_acceleration`, `device_<id>_natural_scroll`, `device_<id>_left_handed` | (none) | One mouse or touchpad's own settings: the name is Hyprland's for it (`hyprctl devices`), `<id>` that name with all but `a-z` and `0-9` made `_`. What it leaves out follows the settings above; an empty name turns them off. |
| `window_gaps_in`, `window_gaps_out` | `0`, `0` | Pixels between windows and around them at the screen's edges. |
| `window_border`, `window_rounding` | `2`, `0` | The border's width and the corners' radius in pixels; `0` rounding is square. |
| `window_border_active`, `window_border_inactive` | (empty) | The border's colour for the focused window and the others, `#rrggbb` or `#rrggbbaa`; empty keeps the theme's. |
| `window_smart_gaps` | `false` | No gaps, border or rounded corners while one tiled window, or one full-screen window, is on a workspace. |
| `window_dim` | `0` | How much darker, in percent, the windows without the focus are. |
| `window_animations`, `window_animation_ms` | `false`, `150` | Whether anything animates, and each animation's length in milliseconds. |
| `window_animate_windows`, `window_animate_fade`, `window_animate_popups`, `window_animate_workspaces` | `true` | One kind of animation each: windows opening, closing and moving; fading and border colours; the launcher, notifications and menus; workspace switches. |
| `window_workspace_style` | `slide` | How workspaces switch: `slide`, `slidevert` (up and down) or `fade`. |
| `window_blur`, `window_shadow` | `true`, `true` | Blur behind see-through windows; shadows. |
| `window_focus` | `pointer` | Which window takes the keys: `pointer` for the one under the mouse pointer, `click` for the one last clicked. |
| `workspace_<n>_screen` | (empty) | The screen workspace `n` (1 to 10) opens on, as `hyprctl monitors` names it (`DP-1`); the lowest workspace a screen has is the one it shows when it comes on. Empty is the screen in use. |
| `terminal_font`, `terminal_font_size` | (empty) | The terminals' font and size in points; empty is each terminal's own. |

The keyboard, mouse, touchpad, window and workspace settings are read by
`niwaniwa.lua`, and `niwaniwa-settings set` reloads Hyprland when one
changes; lines of your own in `~/.config/hypr/hyprland.lua` still win.
`niwaniwa-settings set` takes several key and value pairs at once.

The idle times are carried out by `niwaniwa-idle`, started with the
session, which runs hypridle with the times for the power source in use
and switches when the computer is plugged in or unplugged. The screensaver
is the shell's own (`Screensaver.qml`): the time, bold and large, drifting
across a dark screen until a key or the mouse moves.

A theme is a folder in Omarchy's theme format: `colors.toml` for the
palette and whether it is dark or light, `hyprland.lua` for the window
borders, `backgrounds/` for the wallpaper (the first image by name) and
`icons.theme` for the icon theme. The image ships Ao (dark, on a black
wallpaper, the default) and Ao Light, from
[omarchy-ao-themes](https://github.com/YardQuit/omarchy-ao-themes). Your own
themes go in `~/.config/niwaniwa/themes/`, where a theme with the same name
as one in the image takes its place. `niwaniwa-theme` lists the themes,
`niwaniwa-theme <name>` switches, and `Super+Ctrl+Shift+Space` moves to the
next one. Switching sets the bar's colours, the borders, the
wallpaper (drawn by swaybg) and GTK's dark or light preference, which
Firefox follows. The desktop applications are GNOME's (pavucontrol, the
network connection editor), and they get the theme's own colours:
`niwaniwa-theme` writes them to `niwaniwa.css` in `~/.config/gtk-4.0` for
libadwaita and in `~/.config/gtk-3.0` for GTK 3, which draws with adw-gtk3 to
look the same, and adds one `@import` line at the top of each `gtk.css`; the
rest of your `gtk.css` is kept. The same file gives their windows square
corners, matching the square frames Hyprland draws. Dark or light changes in
open windows at once; the colours reach a window when its application next
starts. Flatpak's GTK applications follow too: the first `niwaniwa-theme
apply` lets every Flatpak application read the two GTK folders (`flatpak
override --user`; `flatpak override --user --reset` undoes it).

Ao is dark and Ao Light is light: a theme's `colors.toml` says which, and
switching theme switches GTK applications, Firefox, Chromium and file
choosers with it. The `mode` setting (Settings > Appearance, "Dark or
light") overrides that, so a dark theme can have light applications or the
other way round. Against the theme's own mode the applications keep GTK's
stock light or dark colours with the theme's accent, while the bar and the
terminals keep the theme's colours. Qt's file dialogs, such as the picture
chooser in Settings > Users, come from the GTK portal, so they follow the
mode too.

The terminals follow the theme as well, whether they are installed yet or
not, so one installed later starts in the theme. `niwaniwa-theme` writes the
theme's colours and the `terminal_font` setting to a `niwaniwa-theme` file
in each terminal's folder under `~/.config`, and adds one line to its config
that loads it, keeping the rest:

| Terminal | Config | Line added |
| --- | --- | --- |
| kitty | `kitty/kitty.conf` | `include niwaniwa-theme.conf` (open windows reload) |
| Alacritty | `alacritty/alacritty.toml` | `general.import = [".../niwaniwa-theme.toml"]` |
| Ghostty | `ghostty/config` (or `config.ghostty`) | `config-file = ?.../niwaniwa-theme` |
| foot | `foot/foot.ini` | `include=.../niwaniwa-theme.ini` |
| WezTerm | `wezterm/wezterm.lua` | written only if you have none; otherwise add `require("niwaniwa")(config)` (the file is `niwaniwa.lua`) |

An `alacritty.toml` that has a `[general]` table or an import of its own is
left alone; add the theme file to its `import` list yourself. A theme may
ship Omarchy's `kitty.conf`, `alacritty.toml` or `ghostty.conf`, which are
then used as they are. Otherwise the 16 colours are the theme's `color0` to
`color15` when it has them, or else its named colours (`red`,
`bright_red`, ...).

**Your own configuration.** The defaults live in the image, in
`/usr/share/niwaniwa/hypr/niwaniwa.lua`, and are replaced by every update.
Yours live in your home directory. On your first login `niwaniwa-session`
copies a starter file to `~/.config/hypr/hyprland.lua` and never touches it
again. The starter loads the defaults with one `dofile` line, and your settings
go after it. Hyprland applies them in order, so a later setting wins: a new
`hl.config` value replaces the default, and a further `hl.bind` adds a key or
takes one over. To start from nothing instead of the defaults, delete the
`dofile` line. The file is Lua, as Hyprland's configuration now is.

## Keybindings

These are the keys every Niwaniwa session starts with. They follow Omarchy's
where Omarchy has one, so someone coming from Omarchy finds the same keys.
They are listed in `/usr/share/niwaniwa/keybindings`, one per line as
`name | keys | what it does`, and `niwaniwa.lua` binds them. Change one in
Settings > Keyboard shortcuts, or with `niwaniwa-keys set <name> "<keys>"`
(`niwaniwa-keys` lists the names); either writes `name=keys` to
`~/.config/niwaniwa/keybindings` and reloads Hyprland, and `niwaniwa-keys
reset <name>` gives the default back. Bindings of your own that are not in
the list go in `~/.config/hypr/hyprland.lua` as `hl.bind` lines (see "Your
own configuration" above).

**Applications**

| Keys | Action |
| --- | --- |
| `Super+Return` | Terminal (kitty) |
| `Super+Space` | Application launcher |
| `Super+Shift+F` | Files (Folio) |
| `Super+Shift+B` or `Super+Shift+Return` | Browser (Firefox) |
| `Super+Shift+N` | Editor (Tuatara) |

**Windows**

| Keys | Action |
| --- | --- |
| `Super+W` or `Super+Q` | Close the window |
| `Super+L` or `Super+Alt+L` | Switch the workspace between tiling and scrolling |
| `Super+J` | Toggle the split direction |
| `Super+P` | Pseudo-tile the window |
| `Super+T` | Float or unfloat the window |
| `Super+F` | Fullscreen |
| `Super+Alt+F` | Maximise |
| `Super+Arrows` | Move focus |
| `Super+Shift+Arrows` | Swap the window with its neighbour |
| `Super+-` and `Super+=` | Shrink or grow the window sideways |
| `Super+Shift+-` and `Super+Shift+=` | Shrink or grow the window vertically |
| `Super+left mouse button` | Drag the window |
| `Super+right mouse button` | Resize the window |
| `Alt+Tab`, `Alt+Shift+Tab` | Cycle through windows |

**Workspaces**

| Keys | Action |
| --- | --- |
| `Super+1` to `Super+0` | Go to workspace 1 to 10 |
| `Super+Shift+1` to `Super+Shift+0` | Move the window to workspace 1 to 10 |
| `Super+Tab`, `Super+Shift+Tab` | Next or previous workspace |
| `Super+scroll wheel` | Next or previous workspace |
| `Super+Ctrl+Tab` | Back to the previous workspace |
| `Super+S` | Show or hide the scratchpad |
| `Super+Alt+S` | Send the window to the scratchpad |
| Three-finger horizontal swipe | Next or previous workspace |

**Session and screenshots**

| Keys | Action |
| --- | --- |
| `Super+Escape` | Lock the screen |
| `Super+Shift+Escape` | Exit Hyprland |
| `Super+Ctrl+Shift+Space` | Next theme |
| `Print` | Screenshot of a region, to the clipboard |
| `Shift+Print` | Screenshot of the screen, to `~/Pictures` |

**Media and hardware keys.** These also work on the lock screen.

| Keys | Action |
| --- | --- |
| Volume up and down | Volume in 5% steps, held down to repeat |
| Mute | Mute or unmute the speakers |
| Microphone mute | Mute or unmute the microphone |
| Brightness up and down | Screen brightness in 5% steps, held down to repeat |
| Play, Pause, Next, Previous | Control the playing media (playerctl) |

## Bar applets

Other packages can add an applet to the top bar, such as the MEGA and
Tailscale applets. An applet installs a folder holding `BarWidget.qml`:

```
/usr/share/quickshell/bar-applets/<applet id>/BarWidget.qml
```

A folder of the same name in `~/.local/share/quickshell/bar-applets/` takes
the place of the installed one, which is handy while developing an applet.
Settings' Top bar panel turns each applet on or off and places it; one it has
not placed yet, such as one just installed, comes first on the right.
`BarLayout.qml` in the shell finds the applets and `Bar.qml` loads them.

The widget gets two properties when it is created, if it declares them:

| Property | What it is |
| --- | --- |
| `theme` | Colours, font and sizes: `background`, `surface`, `foreground`, `muted`, `accent`, `urgent`, `line` (frames and rules), `font`, `fontSize`, `fontSizeSmall`, `fontSizeHeading`, `fontSizeTitle`, `barFont`, `barFontSize` (the applet's text size: the bar's, or the one Settings > Top bar gives it) and `barHeight` (the bar's height). |
| `barWindow` | The bar's window, to anchor the applet's popup to. |

The widget sizes itself with `implicitWidth` and `implicitHeight`, staying
within `theme.barHeight`, and opens and closes its own popup. It must not rely
on anything else in niwaniwa's shell, so the same applet works in any
QuickShell bar that passes these two properties.

## Packages built from source

Hyprland and QuickShell are not in Fedora, and neither are several libraries
they need, nor gliff, Omarchy's remote desktop for Hyprland over ssh, nor
Folio, its file manager. The
image builds them itself, in a separate stage of the
`Containerfile` called `packages-build`, then installs the finished RPMs in section
3a of `build.sh` and checks that each program starts and that no library is
missing. Compilers and `-devel` packages stay in that stage and never reach the
image.

What is in `packages/`:

| File | Purpose |
| --- | --- |
| `sources` | The pin file: one line per package, in build order. |
| `build-requires` | The Fedora packages the builder stage installs to compile everything. |
| `cmake-project.spec` | One generic RPM spec for every CMake project. It also splits out a `-devel` package, so later packages can build against earlier ones. |
| `<name>.spec` | A spec for one package that is not a CMake project, used in place of the generic one: `gliff.spec` builds gliff with Cargo. |
| `build-rpms.sh` | Downloads, checks, builds and installs each package. |

Each line of `sources` has these fields, separated by spaces:

| Field | Meaning |
| --- | --- |
| name | The RPM's name. |
| version | The upstream release, without a leading `v`. |
| image | `yes` if the package goes into the image, `no` if it is only needed to build the ones after it. |
| url | The release tarball. |
| sha256 | The tarball's checksum, verified before anything is unpacked. |
| flags | Any number of extra CMake options, one word each. Optional. |

A package can use anything listed above it, so order matters. Everything here
is pinned to a version and a hash. Our own programs (section 5a) are the
exception: they follow their newest release.

The build runs in three steps. `build-rpms.sh fetch` downloads and verifies every
tarball. `build-rpms.sh vendor` downloads, for a Rust project, the crates its
`Cargo.lock` pins, each checked by Cargo against the lock file's hash. These
two are the only steps with a network. `build-rpms.sh build` then runs
with `--network=none`, so a build that tries to fetch something more fails
instead of pulling in an unpinned dependency. It installs each package into the
builder as it goes, and copies the ones marked `yes` to `/rpms`.

Finished RPMs are cached in a build cache mount. A package is rebuilt only when
something that went into it changed: its line in `sources`, the spec, the list
of build requirements, the builder's Qt version (QuickShell uses Qt's private
interface) or the package before it. A change near the end of `sources`
therefore rebuilds only what follows it. To add a package, add a line in the
right place, with the checksum of its tarball, and add whatever it needs to
`build-requires`.

In CI the finished RPMs are also published, as a small image of their own:
`ghcr.io/<owner>/niwaniwa-packages:<key>`. The key comes from
`scripts/packages-key.sh` and changes when any file in `packages/` changes or
Fedora ships a new Qt. The daily build works out the key first. If that image
exists, it pulls it and skips the compile, which would otherwise take most of
an hour. If not, it compiles the packages and publishes them for the next run.
The `Containerfile` takes the image as `--build-arg PACKAGES_IMAGE=...`;
without it, as in a local build, the RPMs come from the `packages` stage.

Nobody edits the versions in `sources` by hand. Each night
`.github/workflows/bump.yml` runs `scripts/bump-sources.sh` for three groups
in turn: the Hyprland chain (the hyprwm libraries, Hyprland, its companions
and glaze), QuickShell with cpptrace, and Omarchy's own gliff and Folio. The Hyprland chain moves as
one, because hyprutils changes its soname often and its pieces are only known
to work together. For each package in a group the script looks up the newest
stable GitHub release; when it is newer than the pin, it writes the new
version, url and sha256 (and QuickShell's `GIT_REVISION`). The job then
builds the packages and the image, runs every test against that image, and
pushes the change only when all of it passes. A failure leaves the pins as
they were, and the run says why. The image built from new pins is published
by the nightly build three hours later.

To move a pin yourself, run the script for its group and commit the result:
`./scripts/bump-sources.sh quickshell`. A new line in `sources` must be added
to a group in that script, or every run fails until it is.

## What you need

- A GitHub repository (the workflows publish to that repository's `ghcr.io`).
- `cosign`, once, to create the signing key pair the build requires - see
  "Signing" below.
- `podman` if you want to build locally. Nothing else is required for CI.
- An RPM-based bootc base image. Which ones, and how sure, below.

**Bases.** `build.sh` speaks dnf and rpm, so the base has to as well. The ISO
path is narrower still: `--type iso` is built by `bootc-image-builder`, which
assembles an Anaconda installer out of dnf repositories, so ISOs exist for
Fedora and CentOS and nowhere else. Container and disk images are not affected.

| Base | Status |
| --- | --- |
| `quay.io/fedora/fedora-bootc:45` | the default, set by `BASE_IMAGE` in the `Containerfile`; built and tested |
| `quay.io/fedora-ostree-desktops/*` - `silverblue`, `kinoite`, `cosmic-atomic`, `sway-atomic`, `xfce-atomic`, `budgie-atomic`, `lxqt-atomic`, `base-atomic` | built and tested before Niwaniwa moved to `fedora-bootc`. They bring a desktop of their own, which is not wanted here |
| `quay.io/centos-bootc/centos-bootc` | built and tested. Its repositories carry a different package set, so expect to reconcile `rpm_packages` rather than inherit it, and the packages built from source need Fedora's libraries |
| `quay.io/almalinuxorg/almalinux-bootc:10` | built and tested. Behaves like CentOS Stream, and is dnf 4 too. Rocky publishes no bootc image that could be found, on quay or Docker Hub, so it is not listed |
| `quay.io/hummingbird-community/bootc-os` - Red Hat's Project Hummingbird, itself experimental | built and tested here, after trimming. The machinery is all there (Fedora-derived, `dnf5`, `rpm`, `dracut`, and `policy.json` already at the `/usr/share` location), but nearly every name in `rpm_packages` does not arrive, and its repositories carry no `tuned`, `crontabs`, `cronie-anacron` or `plymouth` either - so section 8's `pkg_install` stops until you drop those, and section 9b has nothing to install. Trimmed to that it builds and lints clean. Disk images build; ISOs do not - `bootc-image-builder` has no distro definition for it |

Red Hat's `rhel-bootc` images are left out on purpose. They would work - same
dnf, rpm and dracut - but they need a subscription to pull and an entitlement
certificate to install from, and an image layered on one carries RHEL content
that is not freely redistributable. That sits badly with a template that
publishes to a public `ghcr.io` package by default. AlmaLinux and Rocky give
you the RHEL-compatible userland with none of it.

openSUSE is **not** supported, and the package manager is the smaller half of
why. `build.sh` works out which installer the base has once, at the top of
section 3, and a zypper clause would go in that one place - the comment there
says so. What is missing is a base: there is no openSUSE bootc image on
`registry.opensuse.org`, `registry.suse.com` or quay, and an installer the
template can drive is not the same thing as a base `bootc` can boot. Non-RPM
bases (Debian, Ubuntu, Arch) are further out again, and would lose the ISO path
entirely.

## Quick start

1. Copy these files into your repository.
2. Set the name of your image (and your GitHub user or organisation):

   ```bash
   ./scripts/set-image-name.sh mydesktop yardquit
   ```

   The second argument is your GitHub account or organisation handle - the part
   between `github.com/` and the repository name - not your display name.

   Type the name in whatever case you like; the script normalises it per file,
   because the same name is needed in three forms at once:

   | form | where | example |
   | --- | --- | --- |
   | lowercase | every image reference - registries reject uppercase | `ghcr.io/yardquit/niwaniwa` |
   | Capitalised | prose, this README's title | `Niwaniwa` |
   | UPPERCASE | the ISO filename | `Fedora-NIWANIWA-Atomic-45….iso` |

   The owner is always lowercased. One caveat: renaming is a whole-word text
   substitution across the repository, README prose included, so avoid naming
   your image after an ordinary English word that appears here. The script
   refuses what would corrupt a later rename, listing the collisions it
   found: an image name that already appears in the build-critical files
   (`build` and the like), an owner that appears anywhere
   in the rewritten files - README prose included, since the owner
   substitution rewrites prose too - and a name and owner that overlap each
   other as whole words.

3. Create your signing key pair - the build requires one, see "Signing"
   below:

   ```bash
   cosign generate-key-pair          # press Enter twice for no passphrase
   mv cosign.pub build_files/cosign.pub
   ```

   Then add the contents of `cosign.key` as a repository secret named
   `SIGNING_SECRET`.
4. Choose a base image (`BASE_IMAGE` at the top of `Containerfile`), and list
   the packages you want in `build_files/rpm_packages`.
5. Commit and push to your default branch. The build workflow triggers on
   `main` and `master` and publishes `ghcr.io/yardquit/mydesktop:latest` from
   whichever is your repository's default; if yours is named something else,
   add it to the two branch lists in `.github/workflows/build.yml`. The ISO
   workflow is manual, and `checks.yml` runs on every branch, so neither needs
   that edit.
6. On the machine you want to run it:

   ```bash
   sudo bootc switch ghcr.io/yardquit/mydesktop:latest
   systemctl reboot
   ```

   From an existing `rpm-ostree` system, use
   `rpm-ostree rebase ostree-unverified-registry:ghcr.io/yardquit/mydesktop:latest`
   instead.

   The `unverified` in that refspec is deliberate, and it is not a gap in the
   signing this template sets up. It is a bootstrap: the public key that proves
   the image is *inside* the image, so the stock Fedora system you are rebasing
   away from has no way to check the first pull - no key, no `sigstoreSigned`
   rule, no registries.d entry telling it to look for a signature. Every upgrade
   after that first boot **is** verified, because the image carries all three;
   see "Verifying updates on the running system".

   To verify the first hop too, put those three on the machine by hand before
   rebasing - the key somewhere like `/etc/pki/containers/`, a `sigstoreSigned`
   rule for your repository in `/etc/containers/policy.json`, and a registries.d
   file with `use-sigstore-attachments: true` - then rebase with
   `ostree-image-signed:registry:` instead. That is a manual bootstrap of trust:
   you are getting the key to the machine by some route you already trust,
   rather than from the image you are about to start trusting.

The first push also creates the package on GitHub. It starts out **private** -
open *Packages -> your image -> Package settings* and make it public if you
want to install it without logging in to `ghcr.io`.

Each build publishes one version carrying three tags - `latest`, the date, and
`latest.<date>`, all the same digest - and a nightly schedule would otherwise
leave a version per day on the package page forever. The `prune` job in
`build.yml` keeps the 30 most recent and deletes the rest; `latest` always
rides the newest, so it can never be pruned away. Change
`min-versions-to-keep`, or delete the job to keep everything.

## What each file does

| File | Purpose |
| --- | --- |
| `Containerfile` | The image recipe: the base image, the `packages` stage that builds source packages, and a run of `build.sh`. |
| `build_files/build.sh` | Everything done inside the image: copy files, install packages (including the ones built from source), enable services, set up the login screen. |
| `packages/` | Packages built from source: `sources` (the pin file), `build-requires`, `cmake-project.spec` and `build-rpms.sh`. See "Packages built from source". |
| `build_files/rpm_packages` | The desktop's Fedora packages, one per line. Comments allowed. |
| `build_files/cosign.pub` | Your signing public key - you add this; updates are verified against it. |
| `build_files/sysfiles/` | Files copied into the image, mirroring the real layout (`sysfiles/etc/foo` -> `/etc/foo`). |
| `build_files/sysfiles/usr/bin/niwaniwa-session` | Starts the desktop: writes your starter Hyprland file on first login, then runs Hyprland. |
| `build_files/sysfiles/usr/bin/niwaniwa-workspace-layout` | Switches a workspace between tiling and scrolling, and remembers the choice. |
| `build_files/sysfiles/usr/share/niwaniwa/hypr/niwaniwa.lua` | The desktop's Hyprland defaults and keybindings. Replaced by updates. |
| `build_files/sysfiles/usr/share/niwaniwa/hypr/hyprland.lua` | The starter file copied to `~/.config/hypr/` on first login. |
| `build_files/sysfiles/usr/share/wayland-sessions/niwaniwa.desktop` | The session entry the login screen lists. |
| `build_files/sysfiles/etc/xdg/quickshell/niwaniwa/` | The QuickShell bar, theme and settings (`*.qml`), the login screen (`greeter.qml`) and the lock screen (`lock.qml`, its checks in `LockAuth.qml`). |
| `build_files/sysfiles/usr/share/niwaniwa/greeter/hyprland.lua` | The Hyprland that shows the login screen. |
| `build_files/sysfiles/usr/bin/niwaniwa-control-center` | Opens the Settings app (`control-center.qml`). |
| `build_files/sysfiles/usr/bin/niwaniwa-sound` | Switches sound cards and devices off for every application, and on again, through WirePlumber rules (Settings > Sound). |
| `build_files/sysfiles/usr/bin/niwaniwa-idle` | Locks, turns the screen off and suspends after the idle times, on AC or battery (runs hypridle). |
| `build_files/sysfiles/usr/bin/niwaniwa-bluetooth-agent` | Answers Bluetooth pairing requests, asking in `bluetooth-prompt.qml`. |
| `build_files/sysfiles/usr/libexec/niwaniwa-admin` | The root helper behind Settings > Security and the firewall switch (run through `pkexec`, polkit action `org.niwaniwa.admin`). |
| `build_files/sysfiles/usr/libexec/niwaniwa-update` | The root helper behind Settings > About's update check and download (`bootc upgrade --check`, and the timer's own `bootc-fetch-apply-updates.service` for the download, so it goes on when Settings is closed; polkit action `org.niwaniwa.update`, without a password for an administrator at the computer). |
| `build_files/sysfiles/usr/libexec/niwaniwa-auth-quick` | Tells the login screen's PAM whether to ask for a fingerprint or key. |
| `build_files/sysfiles/usr/bin/niwaniwa-lock` | Locks the screen, running `lock.qml` once at a time. |
| `build_files/sysfiles/usr/lib/systemd/logind.conf.d/20-lock-before-sleep.conf` | Gives the lock screen 15 seconds to come up before a suspend. |
| `build_files/sysfiles/etc/pam.d/niwaniwa-lock*` | The lock screen's PAM services: the password, the security key and the fingerprint. |
| `build_files/sysfiles/usr/share/niwaniwa/settings` | The default settings. |
| `build_files/sysfiles/usr/share/niwaniwa/keybindings` | The keybindings and their default keys. |
| `build_files/sysfiles/usr/bin/niwaniwa-keys` | Lists the keybindings and changes them for your account. |
| `build_files/sysfiles/usr/lib/tmpfiles.d/10-image-var-dirs.conf` | Recreates the `/var` directories the installed packages expect, on every boot. |
| `build_files/sysfiles/usr/lib/bootc/kargs.d/00-graphical-boot.toml` | Kernel arguments (`rhgb quiet`) so plymouth draws a boot splash. |
| `build_files/sysfiles/usr/lib/systemd/system/bootc-fetch-apply-updates.service.d/10-stage-only.conf` | Makes the update timer stage updates without rebooting. |
| `disk_config/disk.toml` | Partitioning and users for VM disk images. |
| `disk_config/iso.toml` | Installer settings for the ISO. |
| `scripts/set-image-name.sh` | Renames the image everywhere in this repository; `--check` reports placeholders the template left behind. |
| `scripts/build.sh` | Builds the container locally. |
| `scripts/bump-sources.sh` | Moves a group of pins in `packages/sources` to the newest upstream releases. |
| `scripts/packages-key.sh` | Prints the tag of the packages image for this checkout. |
| `scripts/packages-image.sh` | Pulls the packages image for this checkout, or builds it (and publishes it with `--push`). |
| `scripts/build-disk.sh` | Builds an ISO or VM disk locally. |
| `scripts/test.sh` | Runs every test, as CI does; given an image, runs the image tests against it. |
| `tests/` | Tests for the scripts, the README, the session and the QuickShell windows. Need no network or root; `hyprland-config` and `quickshell-load` use a built image and are skipped without one. |
| `.github/workflows/build.yml` | Builds and publishes the container image, and prunes old versions. |
| `.github/workflows/build-disk.yml` | Builds the installer ISO on demand. |
| `.github/workflows/bump.yml` | Nightly: moves the source pins to new releases, builds and tests, and pushes the move when everything passes. |
| `.github/actions/prepare-runner/` | Frees disk space on the runner and sets podman's storage driver, for the workflows that build. |
| `.github/workflows/checks.yml` | ShellCheck, the rename tests, and a parse of every YAML and TOML file. |
| `.github/workflows/base-check.yml` | Weekly: can the other bases still install what `build.sh` asks for? |
| `.github/dependabot.yml` | Keeps the actions the workflows use up to date. The base image is left to you. |
| `LICENSE` | MIT. Replace the copyright line with your own name if you build on this. |

## Customising the image

**Optional features in `build.sh`** - the file is one commented script, and
anything you can switch on is switched on the same way: uncomment every line
between a pair of `# ----` rulers. Everything that feature needs is inside
them, including steps that belong to another section, so there is never a
second place to remember. A lone commented command has no rulers,
because a single line cannot be half-enabled.

**Packages** - add them to `build_files/rpm_packages`, one per line. It is one
flat alphabetical list rather than grouped sections, so a name is easy to find
and easy to slot in. Check a name first with `dnf info <package>`.

Not everything the image installs is on that list. Anything a later section of
`build.sh` needs *by name* - `tuned` and `firewalld` for the units section 8
enables, `crontabs` and `cronie-anacron` for `crond`, `plymouth` for the splash
screen, `fprintd` and `fprintd-pam` for fingerprint login - is installed in
`build.sh` itself, next to the thing that needs it. Rewriting `rpm_packages` is
expected; losing a service out of the image while doing it is not. Those
installs are also not skippable, unlike the list itself: a name the
repositories cannot provide stops the build where the package is named, rather
than three sections later where a systemd unit is.

A name the repos do not provide does not fail the build - `--skip-unavailable`
is deliberate, because a new Fedora release renames, merges and drops packages,
and failing there would block the release upgrade itself until every name had
been chased down. Better to take the new base and reconcile the list after. So
that a missing package is not simply invisible, the build writes down what did
not arrive:

| Where | What |
| --- | --- |
| the build log | a `### PACKAGES NOT INSTALLED` block |
| the run summary | the same list, on the workflow run page in CI |
| `/usr/share/image-build/skipped-packages` | in the image, readable on the machine |
| `/usr/share/image-build/rpm_packages` | what that image asked for, to compare against |

Both files are always present, so an empty `skipped-packages` means everything
on the list is installed. After a base-image bump, that file is the to-do list.

They ship *inside the image*, so the machine can answer the question long after
the build log has expired:

```bash
cat /usr/share/image-build/skipped-packages       # what did not arrive
grep -x btop /usr/share/image-build/rpm_packages  # was it even asked for?
```

Between them those two answer the question you actually have when a tool is
missing on a running machine: did I forget to add it, or did the repos stop
providing it? Neither is visible from the machine otherwise.

**Files** - drop them under `build_files/sysfiles/` using the path they should
have in the image. For example `build_files/sysfiles/etc/motd.d/10-welcome`
becomes `/etc/motd.d/10-welcome`.

**Services, config edits, extra repositories** - `build_files/build.sh` has a
commented example for each of these (COPR repos, RPMs from a URL, `systemctl
enable`, editing config files with `sed`).

**A different base** - change `BASE_IMAGE` at the top of `Containerfile`. The
file lists the common Fedora and CentOS options. The packages built from source
are built on the same base, so they always match its libraries.

Two things are worth knowing when you write build steps:

- `/var` is reset on every deployment, so a directory created during the build
  never reaches a freshly installed machine. Add a line to
  `build_files/sysfiles/usr/lib/tmpfiles.d/10-image-var-dirs.conf` instead, and
  systemd-tmpfiles recreates it on every boot. `bootc container lint` names any
  directory that still needs one, and the build is warning-free as it stands -
  so a new warning means a package you added brought a directory with it.
- The build ends on `bootc container lint`, which fails if the image is not a
  valid bootable container. Its *warnings* do not fail the build - they are
  lifted onto the CI run summary instead, beside the skipped-package list.

  That split is deliberate, and it was briefly the other way round. Warnings
  describe a system that boots and then misbehaves (the `/var` case above is
  one), so they are worth reading - but they fire on ordinary packages rather
  than on mistakes. Add `cups` and `postgresql-server` and you get `/run/cups`
  and `/var/lib/pgsql`, which is simply what those packages are; with
  `--fatal-warnings` that is a failed build for doing the one thing this
  template exists to let you do. Add the flag in the `Containerfile` if you
  want them enforced, and expect to pair it with `--skip <name>` as your
  package list grows; `bootc container lint --list` names every check.

## Packages that install into /opt

Chrome and a number of vendor RPMs install into `/opt`, and on Fedora's
ostree-based images `/opt` is a symlink to `/var/opt`. `/var` belongs to the
machine, not to the image: it is filled in when a system is first installed and
left alone afterwards. A package installed into `/opt` during the build
therefore never reaches a machine that switches to your image, and never
updates on one that already has it.

`build_files/build.sh` section 2 has a commented block that turns `/opt` into a
real directory before packages are installed, which puts the content in the
image where `bootc upgrade` manages it. Uncomment it if you need such a
package. The trade-off is that `/opt` becomes read-only on the running system,
so you can no longer put files there by hand.

If the application also wants to write inside its own directory, move that
directory to `/var` and leave a symlink behind - the approach the bootc
documentation recommends:

```bash
dnf5 -y install examplepkg
mv /opt/examplepkg/logs /var/log/examplepkg
ln -sr /var/log/examplepkg /opt/examplepkg/logs
```

Directories under `/var` that must exist on a fresh machine belong in a
systemd-tmpfiles rule rather than in the build - add
`build_files/sysfiles/usr/lib/tmpfiles.d/examplepkg.conf` with a line like
`d /var/log/examplepkg 0755 root root -`.

Background: [bootc filesystem](https://bootc.dev/bootc/filesystem.html) and
[building guidance](https://bootc.dev/bootc/building/guidance.html).

## How the image identifies itself

`hostnamectl`, the desktop's About page, fastfetch and the bootloader entries
all read `/etc/os-release`, and left alone it says whatever the base says and
points every support URL at that project's tracker. Section 9a of
`build_files/build.sh` therefore rebrands it by default - the names come from
the same placeholders `set-image-name.sh` rewrites, so after the Quick start
rename the image already identifies as yours (delete the section to keep the
base's identity instead):

```
VERSION="45.20260819.0 (NIWANIWA Atomic)"
PRETTY_NAME="Fedora Linux 45.20260819.0 (NIWANIWA Atomic)"
VARIANT="NIWANIWA Atomic"
VARIANT_ID=niwaniwa-atomic
IMAGE_ID=niwaniwa
IMAGE_VERSION="45.20260819.0"
DEFAULT_HOSTNAME="niwaniwa"
HOME_URL / DOCUMENTATION_URL / SUPPORT_URL / BUG_REPORT_URL -> your repository
```

The version is not hardcoded: it is read back out of the base's own `VERSION`,
so it follows the base forward on its own. The section also deletes the
`REDHAT_BUGZILLA_*` and `REDHAT_SUPPORT_*` keys, so `abrt` stops offering to
file crashes in your image against Fedora's Bugzilla, and it verifies its own
edits - a rename that half-missed these values fails the build rather than
shipping an image with a mixed identity.

`NAME`, `ID`, `VERSION_ID`, `CPE_NAME`, `LOGO` and `ANSI_COLOR` are left as the
base set them. The distribution underneath really is Fedora (or CentOS), and
vulnerability scanners match its advisories on `CPE_NAME`. Rewriting `ID` is
what forces Universal Blue to patch `grub2-switch-to-blscfg` and
`/etc/system-release` afterwards to undo the fallout - worth knowing before you
follow them there.

Because `NAME` and the leading field of `VERSION` are untouched, the ISO name
CI derives from them is unaffected.

## Building locally

```bash
./scripts/build.sh                  # localhost/niwaniwa:latest
./scripts/build-disk.sh iso         # installer ISO   -> ./output/
./scripts/build-disk.sh qcow2       # VM disk image   -> ./output/
```

A local container build is a good way to test package names quickly; you do not
need to push to test whether the image builds.

A local build compiles the source packages itself, which takes most of an
hour the first time. To use RPMs already built, name a packages image:
`PACKAGES_IMAGE=$(./scripts/packages-image.sh ghcr.io/<owner>/niwaniwa-packages) ./scripts/build.sh`.

`./scripts/build-disk.sh --check qcow2` runs the checks a real build would -
which config file it would read, and the placeholder-password refusal below -
and stops there, so you can ask "would this build?" without waiting for one.

`build-disk.sh qcow2` and `raw` read `disk_config/disk.toml`, which defines the
account you log in with. It ships with the placeholder password `changeme` on a
user in `wheel`, and the script refuses to build while it says that - a disk
image built from it unedited would have a sudo login whose password is written
down in a public repository. Replace it with an SSH key (best), a hash from
`openssl passwd -6` (so the repository never holds the real password), or a
different password if the image never leaves your machine. To keep the
account out of the repository altogether, copy `disk.toml` somewhere else,
set the account there, and name the copy with `DISK_CONFIG`:
`DISK_CONFIG=~/vm-disk.toml ./scripts/build-disk.sh qcow2`. The same guard
applies to it. The ISO is unaffected: there Anaconda asks for a user at
install time.

## Checks

```bash
./scripts/test.sh                            # image tests skip without localhost/niwaniwa:latest
./scripts/test.sh localhost/niwaniwa:latest  # image tests against this image
shellcheck --severity=warning --exclude=SC1090 \
    build_files/build.sh scripts/*.sh tests/*.sh
```

| Suite | Covers |
| --- | --- |
| `tests/set-image-name.test.sh` | The rename script's guards. |
| `tests/build-disk-guard.test.sh` | The `disk.toml` placeholder-password guard. |
| `tests/readme-toc.test.sh` | That this README's table of contents still matches its headings. |
| `tests/build-sh-blocks.test.sh` | That every `# ----` block in `build.sh` is formed, closes, is switched wholly on or wholly off, and still parses once uncommented. |
| `tests/build-sh-token.test.sh` | That `build.sh`'s trace never prints the GitHub token. |
| `tests/bump-sources.test.sh` | `bump-sources.sh` against fixed release data. |
| `tests/packages-sources.test.sh` | That `packages/sources` is complete and well formed. |
| `tests/packages-key.test.sh` | The packages image's tag from `packages-key.sh`. |
| `tests/keybindings.test.sh` | `niwaniwa-keys` and the keys `niwaniwa.lua` binds. |
| `tests/session-start.test.sh` | The order in which the session starts its programs. |
| `tests/niwaniwa-theme.test.sh` | `niwaniwa-settings` and `niwaniwa-theme`. |
| `tests/niwaniwa-sound.test.sh` | `niwaniwa-sound` and the WirePlumber rules it writes. |
| `tests/niwaniwa-idle.test.sh` | `niwaniwa-idle` and the hypridle configuration it writes. |
| `tests/niwaniwa-lock.test.sh` | `niwaniwa-lock`'s guard against a second lock screen. |
| `tests/niwaniwa-admin.test.sh` | `niwaniwa-admin` and `niwaniwa-auth-quick`. |
| `tests/niwaniwa-update.test.sh` | `niwaniwa-update`, against stand-ins for bootc and systemctl. |
| `tests/polkit-policy.test.sh` | That the built image has firewalld's desktop polkit policy, as on Fedora Workstation. |
| `tests/tui-controls.test.sh` | That every QuickShell file using Qt's controls imports the shell's own text-drawn ones after them. |
| `tests/hyprland-config.test.sh` | The Hyprland configurations, with Hyprland's own check, and that every program the session starts is installed, in a built image. |
| `tests/quickshell-load.test.sh` | Every QuickShell window loads in a built image without QML errors; the lock and login checks against test PAM services. |

`.github/workflows/checks.yml` runs all of them on every push and pull request,
along with a parse of every YAML and TOML file in the repository. It needs no
registry and no signing key, so unlike the image build it never skips. It
builds no image, so the two image tests skip there; `build.yml` runs every
suite against the image it built before it pushes anything, and the bump
workflow does the same before it commits new pins.

`.github/workflows/base-check.yml` asks a different question, weekly and on
demand: can each base the `Containerfile` offers still install what `build.sh`
asks for? It builds nothing - it runs the package list and the six packages
sections 8 and 9b install by name against each base in a throwaway container,
which takes a minute or two rather than ten. The failure it exists to catch is
not a change here but a change *there*: a base that drops or renames a package
breaks a build that worked yesterday, and nothing in this repository would
otherwise notice until you pushed. The one base that is *expected* to fall
short - Project Hummingbird, which carries none of the six - is reported rather
than failed, which is also how the missing `--skip-broken` was found: its
repositories hold a package with a dependency nothing provides, and that is a
shape no other base here produces.

Delete it along with `tests/` if you have settled on one base; nothing else
refers to it.

The rename tests run twice: once against the repository as it stands, and once
against a copy renamed to something else. That second pass is how they run for
you - a repository created from this template was renamed on day one, and a
test that assumed the template's own name was still in use would be red on your
first push for a reason that has nothing to do with your changes.

The rename script gets tests because of how it fails: it rewrites every image
reference with whole-word text substitution, and when a guard is wrong it does
not crash - it writes a plausible-looking file, the build stays green, and the
first symptom is a machine that cannot upgrade.

The `# ----` blocks get a suite because they make a promise: uncomment every
line from one ruler to the other and the feature is on, with nothing to find
elsewhere in the file. Breaking that is easy and quiet - add a command outside
the rulers, flip half the lines inside them, drop a closing ruler - and nobody
finds out until someone enables the feature and gets a build that fails, or one
that succeeds while silently missing a step. So the test uncomments each block
exactly as the file says to and hands the result to `bash -n`.

The half-on check is the one that earns its keep in *your* repository rather
than in the template: here the blocks all ship switched off, but a project built
from this one turns them on, and a block left half flipped is a feature half
enabled. Prose inside a block is ignored, because `# ## note` becomes `## note`
when the block is switched on and stays a comment either way - only the commands
say which state the block is in.

The `disk.toml` guard gets them for the mirror-image reason. Refusing the
placeholder is the half that is obvious to test; letting a correctly configured
file through is the half that breaks silently, and did - the first version
matched `changeme` anywhere in the file, including the comments explaining what
the placeholder is, so it refused every disk build forever.

### Removing the tests

These test the template's own scripts - `set-image-name.sh` and
`build-disk.sh` - which your project runs but does not edit, and this README's
table of contents. That makes them the template's furniture rather than yours,
and deleting them is a reasonable first thing to do in a new project:

```bash
rm -rf tests/
```

That is the whole operation. `scripts/test.sh` discovers the suites rather
than naming them, so with the directory gone it reports "nothing to run" and
stays green; the ShellCheck step drops them from its file list the same way.
No workflow edit, no red build.

GitHub copies the entire default branch when a repository is created from a
template - there is no `.templateignore` and no way to hold a directory back -
so shipping them and making them easy to delete is as close as the mechanism
allows.

Worth keeping if you ever copy a newer `set-image-name.sh` down from upstream:
the tests are what confirm its guards still behave in your tree, and that
script fails quietly when it fails at all.

## ISOs in CI

Go to *Actions -> Build ISO -> Run workflow*. It builds from the image already
published to `ghcr.io`, so run the container build first.

The *tag* input picks which published image goes onto the ISO. It does not
decide what the installed machine follows afterwards - the kickstart in
`disk_config/iso.toml` points that at `:latest`, and it runs after the switch
bootc-image-builder writes for the tag being built, so it wins. An ISO built
from `v2` therefore installs `v2` and then tracks `:latest`. That is also what
makes a locally built ISO usable: `scripts/build-disk.sh` hands the builder
`localhost/<name>:<tag>`, which the installed machine could never reach.
Pin the tag in `iso.toml` if you would rather hold machines on a release.

The ISO is named after what is inside the image rather than after anything
hardcoded, so changing the base in the `Containerfile` renames it by itself:

```
Fedora-NIWANIWA-Atomic-45.20260819.0.iso     # from a Fedora base
CentOS-NIWANIWA-Atomic-10.iso                # from a CentOS Stream base
```

The distribution and version come from the image's `/etc/os-release`, and the
image name from `IMAGE_NAME`, uppercased. `Atomic` is fixed text - edit it in
`.github/workflows/build-disk.yml` if it does not suit your base.

By default the ISO is attached to the run as an artifact. Tick *Upload to S3*
instead to send it to object storage, which needs these repository secrets:

| secret | example |
| --- | --- |
| `S3_PROVIDER` | `Minio`, `Cloudflare`, `Wasabi`, `AWS` … |
| `S3_ACCESS_KEY_ID` | |
| `S3_SECRET_ACCESS_KEY` | |
| `S3_REGION` | `us-east-1` |
| `S3_ENDPOINT` | `https://s3.example.com` |
| `S3_BUCKET_NAME` | `my-isos` |

Each build lands under a dated prefix (`20260819/…`) so a new ISO never
overwrites an older one.

Only ISOs are built in CI. `scripts/build-disk.sh` still builds `qcow2` and
`raw` locally, using `disk_config/disk.toml`.

## Keeping machines up to date

Machines update themselves, but they never reboot themselves.

`bootc-fetch-apply-updates.timer` is enabled in section 8 of
`build_files/build.sh`. It ships with the `bootc` package, disabled out of the
box; here it is switched on, together with a drop-in at
`build_files/sysfiles/usr/lib/systemd/system/bootc-fetch-apply-updates.service.d/10-stage-only.conf`
that replaces the stock `bootc upgrade --apply` with a plain `bootc upgrade`.

That distinction is the whole point. `--apply` reboots the moment a new image
has been staged, which on a desktop means losing whatever you were in the middle
of at a time you did not choose. Without it, the update is fetched and staged in
the background and goes live at your next reboot, via
`ostree-finalize-staged.service`. Delete the drop-in to get the stock behaviour
back.

The schedule is the stock one: an hour after boot, then every 8 hours with up to
2 hours of jitter - roughly three checks a day. Since nothing reboots, an extra
check costs only a manifest fetch and a new image gets staged sooner. Section 8
shows how to cut it to exactly once a day with a second drop-in, if you prefer.

Both units come from the `bootc` package rather than being created here, so the
drop-ins leave the distro's own files alone and survive a `bootc` update.

To update by hand at any time: `sudo bootc upgrade && systemctl reboot`.

Unlike a plain bootc base, this image does have a working `/etc/cron.daily` -
`cronie-anacron`, `crontabs` and an enabled `crond` - so a daily script dropped
in there runs. Use it for your own jobs; the image updates itself through bootc,
not through cron.

## What an image-based system buys you

Worth being concrete about, because the trade is real in both directions.

**The machine is a file you can read.** `Containerfile` plus
`build_files/build.sh` *is* the operating system. There is no accumulated
residue of eighteen months of `dnf install` at 2am - a machine installed today
and one installed last year from the same tag are the same machine. When you
want to know why something is configured the way it is, you read a diff.

**`/usr` is read-only, so nothing drifts.** Not a policy, a mount option.
Nothing running on the machine can quietly alter the OS, which is what makes
"they're all identical" true rather than aspirational.

**Updates are staged, not applied underneath you.** `bootc upgrade` fetches and
prepares the next deployment while you carry on working; it becomes real at the
next reboot. There is no window where half the new packages are installed.

**The previous system is still on the disk.** Rolling back is a reboot, not a
restore from backup - see below.

**What you ship is what you tested.** The image CI built and signed is
bit-for-bit the one that installs. And because this template requires
signatures, a machine will refuse an image that is not yours.

The costs, honestly: adding a package means a rebuild and a reboot rather than
`dnf install`; `/var` is not versioned and never rolls back; and a hand-edited
file in `/etc` silently stops tracking the image, which is the subject of the
next section.

## Recovering from a bad change

Three directories, three different rules. Knowing which one you broke tells you
which fix applies.

| | comes from | on rollback |
| --- | --- | --- |
| `/usr` | the image, read-only | always reverted |
| `/etc` | image defaults, 3-way merged with your edits | reverted only if the edit is newer than the deployment you roll back to |
| `/var` | the machine, shared by every deployment | **never** reverted |

**Find out what you changed.** `/etc` is merged rather than replaced, so ostree
knows exactly which files differ from the image:

```bash
sudo ostree admin config-diff        # M = modified, A = added, D = deleted
```

**Undo one file.** The image's own copy lives at `/usr/etc` on an installed
system, so putting a file back is a copy:

```bash
sudo cp /usr/etc/fstab /etc/fstab
```

That is usually better than rolling the whole system back: you keep the current
image and undo only what you broke.

**Go back to the previous image.**

```bash
bootc status                         # what is booted, staged and rollback
sudo bootc rollback && systemctl reboot
```

If the machine will not boot far enough to run that, pick the previous entry in
the boot menu - the same thing, chosen earlier. Both work because the old
deployment is still on disk.

One catch worth knowing before you need it: rollback restores the `/etc` that
deployment had. An edit you made *since* booting the current image is undone. An
edit you made *before* the last upgrade was merged forward into both, so it
survives - use `config-diff` and `/usr/etc` for that one.

**Keep a known-good deployment from being pruned.**

```bash
sudo ostree admin pin 0              # or: pin booted
```

**Try something without rebuilding.** A transient overlay on `/usr`, gone at the
next reboot - for testing whether a package fixes something, not for running
that way:

```bash
sudo bootc usr-overlay
sudo dnf install <package>           # vanishes on reboot
```

If it does fix it, put it in `rpm_packages` and rebuild. That is the loop this
template exists for: the machine is not where changes live.

## Updating from the template

When a fix lands in the template and you want it, copy the file down and run
the rename again with the values you already use:

```bash
./scripts/set-image-name.sh mydesktop yardquit   # the same values as before
```

<!-- template-literals -->
That second run is not redundant. Every per-project name in this repository -
`IMAGE_NAME` in both workflows, the signature policy scope in
`build_files/build.sh`, the kickstart in `disk_config/iso.toml`, the
`registries.d` scope, the motd - starts life as the template's `myimage` and
`myorg`, and a file copied down from the template brings those back with it.

Running the script again is what removes them. It rewrites the template's
placeholders as well as the name in use, so a fresh copy is repaired by the
same command that renamed the repository in the first place. Nothing else
changes: files that were already correct are reported `unchanged`.

To see whether anything is stale without changing a file:

```bash
./scripts/set-image-name.sh --check
```

It lists every placeholder that outlived the rename and exits non-zero when it
finds one. Both workflows run it before they build, so a forgotten placeholder
is a red build rather than an image whose signature policy guards a repository
nobody publishes to, or an ISO that installs a system pointing at one.

One case it cannot cover: a name or owner that contains `myimage` or `myorg`
as a whole word - `myorg-labs`, say. The substitutions cannot tell the two
apart there, so both the repair and the check stand down for that value and
say so; look for it by hand after copying files down.

What none of this settles is a genuine merge, where the template and your copy
have both changed and you want both. That is still a diff you read yourself -
but it will be about the change you came for, not about names.

<!-- /template-literals -->

## Signing (required)

Images built from this template are signed, and the machines running them
verify that signature before installing an update. Both halves are on by
default, so a key pair is a prerequisite rather than an extra - without one
the build fails, on pull requests and nightly runs as much as on a push.

```bash
cosign generate-key-pair          # creates cosign.key and cosign.pub
```

Press Enter twice when it asks for a passphrase. CI has no terminal to type
one into, so a passphrase-protected key fails to sign with an error that
never mentions passphrases - if you do want one, add it as a second
repository secret named `SIGNING_SECRET_PASSWORD`.

Then put the public half where the build looks for it, and the private half
where the workflow looks for it:

```bash
mv cosign.pub build_files/cosign.pub    # commit this
```

Add the contents of `cosign.key` as a repository secret named
`SIGNING_SECRET` (*Settings -> Secrets and variables -> Actions*), and never
commit `cosign.key` - `.gitignore` already excludes it.

The template deliberately ships **no** key: yours is the only one that
belongs in your image, so the first build of a fresh repository fails until
you add it, with a message saying exactly this. CI also checks that
`SIGNING_SECRET` really is the private half of the committed
`build_files/cosign.pub` - before it builds or pushes anything - so a key and
a secret that drift apart show up as a red build rather than as machines that
quietly cannot update.

Others can then verify an image with:

```bash
cosign verify --key build_files/cosign.pub \
  --insecure-ignore-tlog=true ghcr.io/yardquit/niwaniwa:latest
```

`--insecure-ignore-tlog=true` is required, not optional. The signing step
passes `--tlog-upload=false`, so these signatures are deliberately not in the
public Rekor transparency log, and without the flag `cosign verify` refuses
them for being absent from a log they were never sent to. Drop both flags
together if you want the public record.

If you would rather not sign at all, see "Building without signatures" below.

### Verifying updates on the running system

Signing on its own only helps whoever runs `cosign verify` by hand: `bootc
upgrade` pulls an unsigned image happily unless the system is told to check.
Three things make it check, and all three are active in the template:

1. **Ship the public key and require a valid signature.** Section 9c of
   `build_files/build.sh` installs `build_files/cosign.pub` into the image and
   merges a `sigstoreSigned` rule for your repository into the
   `/etc/containers/policy.json` the base provides (merged rather than
   replaced, so the defaults that let every other image be pulled survive).

   The rule is scoped to the repository the workflow is actually publishing
   to, handed to the build as `IMAGE_REPO`, rather than to a second copy of
   the name kept in `build.sh`. Two values that have to agree can drift
   apart, and a rule scoped to a repository you never publish to matches
   nothing at all - which does not fail, it silently accepts every image
   unverified. A check at the end of the section fails the build if the rule
   ever stops matching your image.

2. **Let containers/image look for the signature.** Already active - the
   template ships
   `build_files/sysfiles/etc/containers/registries.d/sigstore-attachments.yaml`,
   and `scripts/set-image-name.sh` keeps the repository in it up to date. It is
   inert on its own: it only says "look for an attachment", never "require one"
   - step 1 is what makes it a requirement.

   That file ships verbatim, so unlike the policy scope it cannot follow
   `IMAGE_REPO` by itself. Section 9c checks that its scope covers the image
   being built and fails the build when it does not: a signature that is never
   fetched fails every upgrade with *"A signature was required, but no
   signature exists"*, on an image that was signed perfectly well.

   (containers/image reads this only from `/etc/containers/registries.d` - there
   is no `/usr` location, so it has to ship under `sysfiles/etc/`.)

What this does **not** constrain is worth stating, because it looks broader
than it is. The rule is scoped to your repository and the policy's `default`
stays `insecureAcceptAnything`, so nothing else changes: `bootc usr-overlay`
then `dnf install` works (those are RPMs, GPG-checked by rpm - `policy.json`
has no opinion on them), so does `rpm-ostree install`, so do Flatpaks, and so
does pulling any other image with podman, toolbox or distrobox. The one thing
it constrains is `bootc upgrade` and `bootc switch` *to your own repository*,
which is the entire intent.

Four things worth knowing about running this way:

* Verification is **mandatory** for that repository. If signing ever breaks,
  `bootc upgrade` refuses to install rather than silently accepting an
  unverified image - which is the point, but it does mean a broken signing step
  now blocks updates.
* Rotating the key has an order to it, because the public half ships *inside*
  the image. Build an image carrying the **new** key but signed with the
  **old** one, let every machine take that update, and only then switch CI to
  sign with the new key. The other order strands machines: they demand a key
  they have not been given yet.
* A stranded machine is not lost. `/etc` belongs to the machine rather than to
  the image, so editing `/etc/containers/policy.json` there to relax the rule
  lets the next update through, after which the new image's own policy takes
  over again.
* cosign 3.x writes signatures in the OCI 1.1 referrers format, which
  containers/image cannot read yet. `build.yml` pins cosign to the 2.x series
  for exactly this reason; if you unpin it, verification will start failing with
  *"A signature was required, but no signature exists"* even though the image is
  signed.

You can check the whole chain from any machine with skopeo, without rebooting -
but not by pointing it at that machine's own `/etc/containers/policy.json`.
That is the *host's* policy, and on an ordinary machine it is
`insecureAcceptAnything` for everything, so the copy succeeds whether the image
was signed or not. (It may not even be at that path: the default moved to
`/usr/share/containers/policy.json` in containers-common 0.69, which is why
section 9c of `build.sh` merges into whichever of the two it finds.)

Write the two files the check actually needs instead - a policy that requires
the signature, and the registries.d entry that sends containers/image looking
for it:

```bash
mkdir -p /tmp/verify/registries.d && cd /tmp/verify
cp /path/to/your/repo/build_files/cosign.pub .

cat > policy.json <<'EOF'
{
  "default": [{ "type": "reject" }],
  "transports": {
    "docker": {
      "ghcr.io/yardquit/niwaniwa": [
        {
          "type": "sigstoreSigned",
          "keyPath": "/tmp/verify/cosign.pub",
          "signedIdentity": { "type": "matchRepository" }
        }
      ]
    }
  }
}
EOF

cat > registries.d/ghcr.yaml <<'EOF'
docker:
  ghcr.io/yardquit/niwaniwa:
    use-sigstore-attachments: true
EOF

skopeo --policy policy.json --registries.d registries.d \
  copy docker://ghcr.io/yardquit/niwaniwa:latest dir:./copy
```

An unsigned image, one signed with a different key, or one whose signature the
registry never received all fail the same way:

```
FATA[0000] Source image rejected: A signature was required, but no signature exists
```

That is the same refusal `bootc upgrade` gives on a machine running the image,
which is the point of doing it this way: it is the running system's own check,
made by hand.

### Building without signatures

Signing can be switched off, but only as a pair - the image's demand for a
signature and CI's production of one have to go together:

1. comment out every command in section 9c of `build_files/build.sh`;
2. comment out the three cosign steps in `.github/workflows/build.yml`
   ("Install cosign", "Check signing key" and "Sign image").

Drop only the first and the workflow still insists on a key nothing uses;
drop only the second and every machine keeps demanding a signature nothing
produces, which blocks updates entirely. Both files say the same at the spot
where you make the edit.

## Graphical boot

A splash screen instead of a wall of kernel messages needs three things, and a
plain `fedora-bootc` base has none of them:

1. `plymouth` and `plymouth-system-theme` installed - section 9b of
   `build_files/build.sh` does that itself, rather than relying on
   `rpm_packages`.
2. plymouth *inside the initramfs*. This is the part that catches people out:
   the initramfs is prebuilt in the base image, and layering a package on top
   does not change it. Section 9b of `build_files/build.sh` regenerates it with
   `dracut` - but only if the base has not already done it, so on a base that
   already has it, such as Silverblue or COSMIC, nothing is rebuilt and no build
   time is spent.
3. the `rhgb` kernel argument, shipped as
   `build_files/sysfiles/usr/lib/bootc/kargs.d/00-graphical-boot.toml` and
   applied by `bootc` when the image is installed or switched to. `bootc
   container lint` parses that file during the build, so a syntax error there
   fails CI rather than shipping.

The build then checks the finished initramfs really does contain plymouth,
because the failure mode otherwise is a silent one: the image boots fine, just
to a text console.

While `dracut` runs it prints `dracut-install: ERROR: installing '/root'`. That
comes from the base image's own dracut configuration - it happens with or
without plymouth - and dracut still exits 0 and writes a working initramfs.

To go back to a text boot, delete the `kargs.d` file; to change the theme, set
`Theme=` in `/etc/plymouth/plymouthd.conf` via `sysfiles`.

## Deliberately not included

**Rechunking.** Re-splitting a finished image into evenly sized layers can cut
update download sizes several-fold, and you will see it in other image build
pipelines. It is left out here on purpose: it adds 6-10 minutes to every build,
it needs rootful podman and a reload of the image before pushing, it strips the
labels so they have to be reapplied, and the rechunked image is not identical to
the one you tested - permissions under directories such as systemd and polkit
can be relaxed, which has caused boot failures on desktops its authors had not
tested. If you decide you want it, build a disk image from the result and boot
it before switching a real machine to it.

## Why the workflows use podman directly

Container-build actions such as `redhat-actions/buildah-build` and
`redhat-actions/push-to-registry` override the container storage driver with
`fuse-overlayfs` whenever `/etc/containers/storage.conf` says `driver =
"overlay"` - which the GitHub runner images do. Every write then goes through
FUSE, and build times grow several times over (one real image went from ~12 to
~60 minutes; the commit phase alone went from 2 to 33 minutes).

Calling `podman build`, `podman push` and `podman run` directly avoids that, and
has the pleasant side effect that the workflows read like the commands you would
type yourself.

## License

MIT - see [LICENSE](LICENSE). The images this template builds are labelled
`org.opencontainers.image.licenses=MIT` to match, in `.github/workflows/build.yml`.

If you build on this, put your own name on the copyright line. Change both if
you relicense.
