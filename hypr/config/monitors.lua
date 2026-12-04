-- Monitor wiki https://wiki.hypr.land/Configuring/Basics/Monitors/
-- Outputs are named in variables.lua by description (desc:...), never by port.

-- Main: MSI MAG 272Q X24, 2560x1440 @ 240 Hz, VRR in fullscreen only (games/video)
hl.monitor({
    output   = MONITOR1,
    mode     = "2560x1440@239.97",
    position = "0x0",
    scale    = 1,
    vrr      = 2,
})

-- Future vertical monitor (feed column). Uncomment and fill MONITOR2 in variables.lua
-- once it is connected; get its description from `hyprctl monitors all`.
-- transform = 1 rotates 90 degrees; use 3 if it ends up upside down.
-- hl.monitor({
--     output    = MONITOR2,
--     mode      = "preferred",
--     position  = "auto-right",
--     scale     = 1,
--     transform = 1,
-- })

-- Fallback for anything else plugged in
hl.monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = "auto",
})
