-- ${header}
-- mode=${mode} t=${t} (0 = forest night, 1 = cream day)

RICE = {
    base         = "${base_hypr}",
    surface      = "${surface_hypr}",
    glass        = "${glass_hypr}",
    text         = "${text_hypr}",
    text_muted   = "${text_muted_hypr}",
    accent       = "${accent_hypr}",
    accent_soft  = "${accent_soft_hypr}",
    accent_deep  = "${accent_deep_hypr}",
    sage         = "${sage_hypr}",
    ochre        = "${ochre_hypr}",
    hairline     = "${hairline_hypr}",
    none         = "${none_hypr}",
}

-- Called at startup (decorations.lua) and live by `rice-theme apply` via `hyprctl eval`.
function rice_apply()
    hl.config({
        general = {
            col = {
                active_border = RICE.accent_soft,
                inactive_border = RICE.none,
            },
        },
        group = {
            col = {
                border_active = RICE.accent_soft,
                border_inactive = RICE.none,
                border_locked_active = RICE.accent_deep,
                border_locked_inactive = RICE.none,
            },
            groupbar = {
                col = {
                    active = RICE.accent,
                    inactive = RICE.sage,
                    locked_active = RICE.accent_deep,
                    locked_inactive = RICE.sage,
                },
            },
        },
        misc = {
            col = { splash = RICE.accent },
        },
    })
end
