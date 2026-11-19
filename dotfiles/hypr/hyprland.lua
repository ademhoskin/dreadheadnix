-- Lua because Hyprland 0.57 removed hyprlang (hyprwm/Hyprland#15539);
-- installed as hypr/hyprland.lua, the name the binary loads.

-- ###############
-- ## MONITORS ###
-- ###############

-- Name eDP-1 explicitly: iio-hyprland's per-output rotation rule outranks a
-- wildcard rule and leaves scale unset, which falls back to the DPI-derived
-- auto scale of 1.5 on this panel.
hl.monitor({
	output = "eDP-1",
	mode = "preferred",
	position = "auto",
	scale = 1,
})

-- ##################
-- ## MY PROGRAMS ###
-- ##################

-- Kitty is the only terminal: it natively speaks the kitty graphics protocol
-- and, from 0.50, has Wayland touchscreen support.
local terminal = "kitty"
local fileManager = "dolphin"
local menu = "wofi --show drun"
-- Chrome rather than the xdg-open default so the bind does not depend on
-- mimeapps.list staying correct; NIXOS_OZONE_WL is set below, so it runs
-- natively on Wayland.
local browser = "google-chrome"

-- ################
-- ## AUTOSTART ###
-- ################

-- Wallpaper: the daemon owns the layer surface, `wallpaper --restore` reapplies
-- the last image chosen with `wallpaper <file>`. The helper stores the path in
-- ~/.config/awww/current, so a reboot does not need the original download.
--
-- nixpkgs calls the package `awww`; the old `swww` attribute is a deprecated
-- alias. The binaries are awww/awww-daemon — invoking `swww` would fail with
-- command-not-found and leave the session with no wallpaper.
hl.on("hyprland.start", function()
	hl.exec_cmd("awww-daemon")
	hl.exec_cmd("wallpaper --restore")

	hl.exec_cmd("waybar")
	hl.exec_cmd("wl-paste --type text --watch cliphist store")
	hl.exec_cmd("wl-paste --type image --watch cliphist store")

	-- 2-in-1: auto-rotate display, touch and stylus from the accelerometer.
	-- On this Dell the sensor sits in the base rather than the display; if
	-- rotation comes out inverted: hl.exec_cmd("iio-hyprland --transform 3,0,1,2")
	hl.exec_cmd("iio-hyprland")

	-- Small daemon (nixos/tablet.nix) that shows/hides wvkbd from the
	-- SW_TABLET_MODE switch when the lid folds into tablet mode.
	hl.exec_cmd("tablet-osk")
end)

-- ############################
-- ## ENVIRONMENT VARIABLES ###
-- ############################

hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")
-- Hyprland is started by SDDM, so it never sees home-manager's session
-- variables; the cursor theme has to be exported here as well as in
-- home-manager/home.nix (which owns the package and the GTK setting).
-- HYPRCURSOR_THEME is the one Hyprland itself uses; XCURSOR_THEME covers
-- Wayland clients that read the standard variable.
hl.env("XCURSOR_THEME", "Bibata-Modern-Ice")
hl.env("HYPRCURSOR_THEME", "Bibata-Modern-Ice")
hl.env("QT_QPA_PLATFORM", "wayland")
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")

-- Chrome's nixpkgs wrapper only appends --ozone-platform-hint=auto when this
-- is set, which is what makes it run natively on Wayland instead of through
-- XWayland. Hyprland's env is inherited by everything it spawns, so a Chrome
-- started from a keybind or wofi sees it too.
hl.env("NIXOS_OZONE_WL", "1")

-- ####################
-- ## LOOK AND FEEL ###
-- ####################

-- VS Code Dark Modern palette, shared with dotfiles/wofi/style.css and waybar.
--   bg #1f1f1f  surface #181818  line #2b2b2b  selection #264f78
--   fg #cccccc  muted #666666  accent #0078d4  purple #bc3fbc  red #f14c4c
hl.config({
	general = {
		gaps_in = 8,
		gaps_out = 16,
		border_size = 2,
		col = {
			-- Blue to purple on the diagonal. 45deg keeps both stops visible on
			-- short windows, whose borders are almost entirely horizontal.
			active_border = { colors = { "rgba(0078d4ff)", "rgba(bc3fbcff)" }, angle = 45 },
			-- Surface grey so unfocused windows recede behind the active accent.
			inactive_border = "rgba(2b2b2baa)",
		},
		resize_on_border = true,
		allow_tearing = false,
		layout = "dwindle",
	},

	decoration = {
		rounding = 14,
		active_opacity = 1.0,
		inactive_opacity = 0.92,

		shadow = {
			enabled = true,
			-- A wide, low-alpha neutral dark glow rather than a coloured shadow:
			-- the base is already #1f1f1f, so this reads as depth without tinting
			-- the wallpaper.
			range = 24,
			render_power = 3,
			color = "rgba(000000b0)",
		},

		blur = {
			enabled = true,
			-- Size 8 / 3 passes is where text behind the glass bars turns into
			-- colour rather than legible shapes; vibrancy 0.3 saturates what
			-- survives, so the accent border reads as glass, not a flat tint.
			size = 8,
			passes = 3,
			vibrancy = 0.3,
		},
	},

	animations = {
		enabled = true,
	},
})

hl.curve("easeOut", { type = "bezier", points = { { 0.05, 0.9 }, { 0.1, 1.05 } } })
hl.animation({ leaf = "windows", enabled = true, speed = 5, bezier = "easeOut" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 4, bezier = "default", style = "popin 80%" })
hl.animation({ leaf = "border", enabled = true, speed = 10, bezier = "default" })
hl.animation({ leaf = "fade", enabled = true, speed = 5, bezier = "default" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 6, bezier = "default" })

hl.config({
	dwindle = {
		-- `pseudotile` was removed in Hyprland 0.55; pseudotiling is now the
		-- `pseudo` window-rule effect instead of a layout option.
		preserve_split = true,
	},

	master = {
		new_status = "master",
	},

	misc = {
		force_default_wallpaper = 0,
		disable_hyprland_logo = true,
	},
})

-- Layer surfaces. `blur` on its own is not enough for the two glass bars:
-- layer-shell clients are not windows, so they never inherit decoration.blur
-- and their corners stay square/opaque unless the compositor blurs the layer
-- itself. ignore_alpha tells Hyprland to skip pixels below the threshold,
-- which preserves the rounded, transparent corners instead of smearing the
-- wallpaper through them.
--
-- Waybar and wofi both advertise fully opaque-background layer surfaces by
-- default; their CSS alpha is what lets the blur show through. The 0.2
-- threshold sits safely below wofi's 0.86 body alpha and waybar's 0.78-0.84
-- gradient, so the glass blurs while the fully transparent corners are
-- skipped.
hl.layer_rule({ match = { namespace = "waybar" }, blur = true, ignore_alpha = 0.2 })
hl.layer_rule({ match = { namespace = "wofi" }, blur = true, ignore_alpha = 0.2 })

-- ###########
-- ## INPUT ###
-- ###########

hl.config({
	input = {
		kb_layout = "us",
		follow_mouse = 1,
		sensitivity = 0,
		touchpad = {
			natural_scroll = true,
			tap_to_click = true,
			disable_while_typing = true,
		},
	},
})

-- Hyprland 0.51 reworked gestures and removed `workspace_swipe` and
-- `workspace_swipe_fingers`; the `hl.gesture(...)` call replaced those options
-- and there is no longer an enable toggle. nixos-unstable ships 0.57.2.
hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })

-- ###################
-- ## KEYBINDINGS  ###
-- ###################

local mainMod = "SUPER"

-- Core
hl.bind(mainMod .. " + Return", hl.dsp.exec_cmd(terminal))
hl.bind(mainMod .. " + W", hl.dsp.exec_cmd(browser))
hl.bind(mainMod .. " + Q", hl.dsp.window.close())
hl.bind(mainMod .. " + SHIFT + E", hl.dsp.exit())
hl.bind(mainMod .. " + E", hl.dsp.exec_cmd(fileManager))
hl.bind(mainMod .. " + V", hl.dsp.window.float({ action = "toggle" }))
hl.bind(mainMod .. " + R", hl.dsp.exec_cmd(menu))
hl.bind(mainMod .. " + SPACE", hl.dsp.exec_cmd(menu))
hl.bind(mainMod .. " + F", hl.dsp.window.fullscreen())

-- Focus (vim-style)
hl.bind(mainMod .. " + H", hl.dsp.focus({ direction = "left" }))
hl.bind(mainMod .. " + L", hl.dsp.focus({ direction = "right" }))
hl.bind(mainMod .. " + K", hl.dsp.focus({ direction = "up" }))
hl.bind(mainMod .. " + J", hl.dsp.focus({ direction = "down" }))

-- Move windows
hl.bind(mainMod .. " + CTRL + H", hl.dsp.window.move({ direction = "left" }))
hl.bind(mainMod .. " + CTRL + L", hl.dsp.window.move({ direction = "right" }))
hl.bind(mainMod .. " + CTRL + K", hl.dsp.window.move({ direction = "up" }))
hl.bind(mainMod .. " + CTRL + J", hl.dsp.window.move({ direction = "down" }))

-- Resize windows
hl.bind(mainMod .. " + ALT + H", hl.dsp.window.resize({ x = -50, y = 0, relative = true }), { repeating = true })
hl.bind(mainMod .. " + ALT + L", hl.dsp.window.resize({ x = 50, y = 0, relative = true }), { repeating = true })
hl.bind(mainMod .. " + ALT + K", hl.dsp.window.resize({ x = 0, y = -50, relative = true }), { repeating = true })
hl.bind(mainMod .. " + ALT + J", hl.dsp.window.resize({ x = 0, y = 50, relative = true }), { repeating = true })

-- Switch workspaces
hl.bind(mainMod .. " + 1", hl.dsp.focus({ workspace = 1 }))
hl.bind(mainMod .. " + 2", hl.dsp.focus({ workspace = 2 }))
hl.bind(mainMod .. " + 3", hl.dsp.focus({ workspace = 3 }))
hl.bind(mainMod .. " + 4", hl.dsp.focus({ workspace = 4 }))
hl.bind(mainMod .. " + 5", hl.dsp.focus({ workspace = 5 }))
hl.bind(mainMod .. " + 6", hl.dsp.focus({ workspace = 6 }))
hl.bind(mainMod .. " + 7", hl.dsp.focus({ workspace = 7 }))
hl.bind(mainMod .. " + 8", hl.dsp.focus({ workspace = 8 }))
hl.bind(mainMod .. " + 9", hl.dsp.focus({ workspace = 9 }))
hl.bind(mainMod .. " + 0", hl.dsp.focus({ workspace = 10 }))

-- Switch workspaces (vim-style: h is previous, l is next)
hl.bind(mainMod .. " + SHIFT + H", hl.dsp.focus({ workspace = "e-1" }))
hl.bind(mainMod .. " + SHIFT + L", hl.dsp.focus({ workspace = "e+1" }))

-- Move window to workspace
hl.bind(mainMod .. " + SHIFT + 1", hl.dsp.window.move({ workspace = 1 }))
hl.bind(mainMod .. " + SHIFT + 2", hl.dsp.window.move({ workspace = 2 }))
hl.bind(mainMod .. " + SHIFT + 3", hl.dsp.window.move({ workspace = 3 }))
hl.bind(mainMod .. " + SHIFT + 4", hl.dsp.window.move({ workspace = 4 }))
hl.bind(mainMod .. " + SHIFT + 5", hl.dsp.window.move({ workspace = 5 }))
hl.bind(mainMod .. " + SHIFT + 6", hl.dsp.window.move({ workspace = 6 }))
hl.bind(mainMod .. " + SHIFT + 7", hl.dsp.window.move({ workspace = 7 }))
hl.bind(mainMod .. " + SHIFT + 8", hl.dsp.window.move({ workspace = 8 }))
hl.bind(mainMod .. " + SHIFT + 9", hl.dsp.window.move({ workspace = 9 }))
hl.bind(mainMod .. " + SHIFT + 0", hl.dsp.window.move({ workspace = 10 }))

-- Carry the active window to the previous/next workspace.
hl.bind(mainMod .. " + CTRL + SHIFT + H", hl.dsp.window.move({ workspace = "e-1" }))
hl.bind(mainMod .. " + CTRL + SHIFT + L", hl.dsp.window.move({ workspace = "e+1" }))

-- Scroll through workspaces
hl.bind(mainMod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mainMod .. " + mouse_up", hl.dsp.focus({ workspace = "e-1" }))

-- Move/resize with mouse
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

-- Media keys
hl.bind(
	"XF86AudioRaiseVolume",
	hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"),
	{ locked = true, repeating = true }
)
hl.bind(
	"XF86AudioLowerVolume",
	hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"),
	{ locked = true, repeating = true }
)
hl.bind(
	"XF86AudioMute",
	hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),
	{ locked = true, repeating = true }
)
hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd("brightnessctl set 5%+"), { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl set 5%-"), { locked = true, repeating = true })

-- Clipboard
hl.bind(mainMod .. " + C", hl.dsp.exec_cmd("cliphist list | wofi --dmenu | cliphist decode | wl-copy"))

-- Desktop bar. SIGUSR2 makes a running waybar re-read config.jsonc and
-- style.css in place. Needed after a rebuild: the ~/.config/waybar symlinks
-- move to a new store path, but the running process keeps the old files open.
hl.bind(mainMod .. " + B", hl.dsp.exec_cmd("pkill -SIGUSR2 waybar"))

-- The same menu as the power button on the bar.
hl.bind(mainMod .. " + SHIFT + P", hl.dsp.exec_cmd("sysmenu power"))

-- Screenshot
hl.bind("Print", hl.dsp.exec_cmd("hyprshot -m output"))
hl.bind("SHIFT + Print", hl.dsp.exec_cmd("hyprshot -m region"))

-- 2-in-1: on-screen keyboard for tablet mode (`osk` is defined in
-- nixos/tablet.nix and starts the themed wvkbd). `osk toggle` flips the running
-- instance via wvkbd's SIGRTMIN handler; tablet-osk handles auto-show.
hl.bind(mainMod .. " + Escape", hl.dsp.exec_cmd("osk toggle"))

-- #############################
-- ## WINDOWS AND WORKSPACES ###
-- #############################

-- Window rules. Props live in the `match` table and effects are sibling
-- fields; the hyprlang `match:` spelling is gone in 0.57. nixos-unstable
-- ships 0.57.2.
hl.window_rule({ match = { class = ".*" }, suppress_event = "maximize" })
hl.window_rule({ match = { class = "^$", title = "^$" }, no_focus = true })

-- jcode's launch hotkeys. jcode 1.1.2 `setup-hotkey` only knows
-- ~/.config/hypr/hyprland.conf, so it cannot manage a Hyprland 0.57 Lua setup;
-- the block is maintained here instead. Home-manager symlinks this file
-- read-only, so it also has to live in the store copy or the hotkeys vanish.
-- >>> jcode launch hotkeys (managed) >>>
-- jcode: home
hl.bind("SUPER + semicolon", hl.dsp.exec_cmd("'/home/dreadheadcoder/.jcode/hotkey/launch_jcode_0_cmd_semicolon.sh'"))
-- jcode: last project
hl.bind("SUPER + apostrophe", hl.dsp.exec_cmd("'/home/dreadheadcoder/.jcode/hotkey/launch_jcode_1_cmd_quote.sh'"))
-- jcode: self-dev
hl.bind(
	"SUPER + SHIFT + apostrophe",
	hl.dsp.exec_cmd("'/home/dreadheadcoder/.jcode/hotkey/launch_jcode_2_cmd_shift_quote.sh'")
)
-- <<< jcode launch hotkeys (managed) <<<
