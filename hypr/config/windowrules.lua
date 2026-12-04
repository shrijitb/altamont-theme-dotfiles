-- Window rules wiki https://wiki.hypr.land/Configuring/Basics/Window-Rules/

-- Generic floating position
hl.window_rule({ match = { float = true }, persistent_size = true })

-- Picture-in-Picture
hl.window_rule({
    match             = { title = "^([Pp]icture[-\\s]?[Ii]n[-\\s]?[Pp]icture)(.*)$" },
    float             = true,
    keep_aspect_ratio = true,
    size              = { "max(monitor_w, monitor_h)*0.25", "min(monitor_w, monitor_h)*0.25" },
    pin               = true,
})

-- Gaming
local gamingApps = "^(steam_app.*|gamescope)$"
local gamingWorkspace = "name:gaming"

hl.window_rule({ match = { content = "game" }, workspace = gamingWorkspace })
hl.window_rule({ match = { xdg_tag = "^(.*game.*)$" }, workspace = gamingWorkspace, fullscreen_state = 2, content = "game", sync_fullscreen = true })
hl.window_rule({ match = { class = gamingApps }, workspace = gamingWorkspace })
-- Minecraft (Prism Launcher; XWayland class "Minecraft* 1.20.1"): no forced fullscreen, F11 is the game's own
hl.window_rule({ match = { class = "^(Minecraft.*)$" }, workspace = gamingWorkspace, content = "game" })
hl.window_rule({ match = { class = "^(steam)$", title = "^(Friends List)$" }, float = true })
hl.window_rule({ match = { class = "^(steam)$", title = "^(Launching\\.{3})$" }, float = true, center = true, workspace = gamingWorkspace })
hl.window_rule({
    match = {
        class         = gamingApps,
        title         = "^(.+)$",
        initial_title = "negative:^(.*\\\\home\\\\.*)$",
    },
    content          = "game",
    decorate         = false,
    fullscreen_state = 2,
    size             = { "monitor_w", "monitor_h" },
    sync_fullscreen  = true,
})
hl.window_rule({
    match = {
        class         = "^(steam_app.*)$",
        initial_title = "^$",
    },
    center           = true,
    float            = true,
    fullscreen       = false,
    fullscreen_state = 0,
    workspace        = gamingWorkspace,
})

-- Apps
hl.window_rule({ match = { class = "^(.*\\.exe)$", float = true }, monitor = PRIMARY_MONITOR, center = true, fullscreen_state = 0 })
hl.window_rule({ match = { class = "^(.*[Ll]auncher.*)$" }, float = true, monitor = PRIMARY_MONITOR })
hl.window_rule({ match = { class = "^(vesktop|discord)$" }, monitor = PRIMARY_MONITOR })
hl.window_rule({ match = { class = "^(.*[Cc]alc.*)$" }, float = true, size = { "max(monitor_w, monitor_h)*0.17", "min(monitor_w, monitor_h)*0.43" } })
hl.window_rule({ match = { class = "^(org\\.kde\\.keditfiletype)$" }, float = true })
hl.window_rule({ match = { class = "^(org\\.kde\\.ark)$" }, size = { "max(monitor_w, monitor_h)*0.40", "min(monitor_w, monitor_h)*0.40" } })
hl.window_rule({ match = { class = "^(.*swash)$", title = "^(Swash)$" }, min_size = { "max(monitor_w, monitor_h)*0.35", "min(monitor_w, monitor_h)*0.35" }, float = true })
hl.window_rule({
    match = {
        class = "^(org\\.kde\\.dolphin)$",
        title = "negative:^(Moving.*|Create New.*|Extract.*|Compress.*|Copying.*|Progress.*|Configure.*|Properties.*|Choose\\sApplication.*)$",
    },
    float = true,
    size = { "max(monitor_w, monitor_h)*0.50", "min(monitor_w, monitor_h)*0.55" },
    move = {
        "max(20, min(cursor_x - (window_w*0.50), monitor_w - window_w + 20))", -- X axis clamping
        "max(20, min(cursor_y - 50, monitor_h - window_h + 20))" -- Y axis clamping
    },
})

-- No blur behind any window: transparency shows the wallpaper/windows clearly, not frosted.
-- (decoration.blur stays enabled because the shell's glass layers use it.)
hl.window_rule({ name = "rice-no-window-blur", match = { class = ".*" }, no_blur = true })

-- Opacity Overrides
local terminals = "^(kitty|ghostty|[Kk]onsole|Alacritty|gnome-terminal|xfce[0-9]?-terminal)$"

hl.window_rule({ match = { class = terminals }, opacity = "1.0 override" }) -- Override opacity in favor of terminal settings for opacity. If your terminal doesn't support transparency, you can remove this rule.
hl.window_rule({ match = { class = "^(mpv|org.kde.haruna|.*plex.*|org\\.kde\\.gwenview|.*vlc.*)$" }, opacity = "1.0 override" })

-- Float Utility Windows
local floatApps = {
    { class = "^(kvantummanager|qt[56]ct|nwg-look)$" },
    { class = "^(org\\.pulseaudio\\.pavucontrol|blueman-manager|nm-applet|nm-connection-editor)$" },
    { title = "^(Winetricks.*|Protontricks.*)$" },
    { class = "^(org\\.kde\\.bluedevil.*|\\.?blueman-.*|com\\.saivert\\.pwvucontrol)$" },
    { class = "^(net\\.lutris\\.Lutris|lutris)$" },
    { class = "^(hyprpolkitagent|org\\.hyprland\\.hyprpolkitagent|polkit-.*)$" },
}
for _, m in ipairs(floatApps) do hl.window_rule({ match = m, float = true, center = true }) end

-- Video players: float, centred, keep their aspect ratio, never dimmed or blurred
local videoApps = "^(mpv|vlc|org\\.videolan\\.VLC|org\\.kde\\.haruna|io\\.github\\.celluloid_player\\.Celluloid|com\\.github\\.rafostar\\.Clapper)$"
hl.window_rule({
    match = { class = videoApps },
    float = true,
    center = true,
    keep_aspect_ratio = true,
    size = { "monitor_w*0.55", "monitor_h*0.55" },
    no_dim = true,
})

-- Wine/Proton helper windows float centred. Not every *.exe: that would also catch Wine games
-- and, via the floating-.exe rule under "Apps", stop them starting fullscreen.
hl.window_rule({ match = { class = "^(explorer\\.exe|steam_proton)$" }, float = true, center = true })
hl.window_rule({ match = { content = "game" }, no_dim = true, no_shadow = true, no_blur = true })

-- Float Common Modals
local modalMatches = {
    { title = "^(Open|Authentication Required|Add Folder to Workspace|Choose Files|Save As|Confirm to replace files|File Operation Progress)$" },
    { initial_title = "^(Open File)$" },
    { class = "^([Xx]dg-desktop-portal-gtk)$" },
    { title = "^(File Upload|Choose wallpaper|Library)(.*)$" },
    { class = "^(.*dialog.*)$" },
    { title = "^(.*dialog.*)$" },
    { class = "^(hyprland-share-picker)$"},
    { class = "^(org\\.freedesktop\\.impl\\.portal\\.desktop\\.(kde|gtk|gnome))$" },
    { title = "^(Open Files?|Save File|Select Folder|Choose Folder)(.*)$" },
}
for _, m in ipairs(modalMatches) do hl.window_rule({ match = m, float = true, center = true }) end

-- Marked windows (Super+middle-click, see windowctl.lua): an olive edge so the selection is visible
hl.window_rule({ name = "rice-marked", match = { tag = "marked" }, border_color = (RICE and RICE.accent) or "rgba(9db07aff)", border_size = 2 })

-- Ignore maximize requests from all apps. You'll probably like this.
hl.window_rule({
    name  = "suppress-maximize-events",
    match = { class = ".*" },
    suppress_event = "maximize",
})

-- Fix some dragging issues with XWayland
hl.window_rule({
    name  = "fix-xwayland-drags",
    match = {
        class      = "^$",
        title      = "^$",
        xwayland   = true,
        float      = true,
        fullscreen = false,
        pin        = false,
    },
    no_focus = true,
})

-- Never idle-lock or sleep while any window is fullscreen (games, video)
hl.window_rule({ match = { class = ".*" }, idle_inhibit = "fullscreen" })
