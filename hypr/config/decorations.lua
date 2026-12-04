-- Look and feel configuration

hl.config({
    general = {
        gaps_in = 3,
        gaps_out = 8,
        -- Focus edge: a 1px tone-on-tone hairline on the active window only (colours: palette.lua)
        border_size = 1,
        extend_border_grab_area = 10,
        resize_on_border = true,
        col = {
            active_border = {
                colors = { CACHYLGREEN, CACHYDGREEN },
                angle = 45,
            },
            inactive_border = CACHYGRAY,
        },
    },
    group = {
        col = {
            border_active = CACHYLBLUE,
            border_inactive = CACHYGRAY,
            border_locked_active = CACHYDBLUE,
            border_locked_inactive = CACHYGRAY,
        },
        groupbar = {
            col = {
                active = CACHYLGREEN,
                inactive = CACHYGRAY,
                locked_active = CACHYDBLUE,
                locked_inactive = CACHYGRAY,
            },
        },
    },
    decoration = {
        dim_special = 0.3,
        rounding = 10,
        -- Windows are slightly see-through but never blurred (no frosted/shower-door look; blur is
        -- for the shell's glass only, see windowrules.lua). Focus also shows by dimming the rest.
        active_opacity = 0.95,
        inactive_opacity = 0.92,
        fullscreen_opacity = 1.0,
        dim_inactive = true,
        dim_strength = 0.10,
        -- Soft, wide, low shadow under the active window only; inactive windows sit flat
        shadow = {
            enabled = true,
            range = 22,
            render_power = 3,
            offset = { 0, 4 },
            color = "rgba(0a0d0952)",
            color_inactive = "rgba(00000000)",
        },
        blur = {
            size = 5,
            passes = 4,
            special = true,
        },
    },
})

-- Palette colours from rice-theme (generated hypr/config/palette.lua; overrides the Cachy colours above)
if pcall(require, "config.palette") and rice_apply then
    rice_apply()
end
