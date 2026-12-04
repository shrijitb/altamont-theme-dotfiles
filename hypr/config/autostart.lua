-- Auto-start config
-- if you dont use UWSM add your auto start programs here, otherwise use XDG autostart https://wiki.archlinux.org/title/XDG_Autostart

hl.on("hyprland.start", function ()
    hl.exec_cmd("dbus-update-activation-environment --systemd --all")
    -- shell: rice-shell.service (systemd user unit, ~/dotfiles/systemd/user); Noctalia retired 2026-11-30
    hl.exec_cmd("xhost +SI:localuser:root")
    -- always start on workspace 1
    hl.dispatch(hl.dsp.focus({ workspace = 1 }))
end)
