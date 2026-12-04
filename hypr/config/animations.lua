-- Calm animations: short, eased, no bounce or wobble (design brief 2.2).
-- speed is in tenths of a second (2 = 200 ms). See https://wiki.hypr.land/Configuring/Advanced-and-Cool/Animations/

-- Curves (all settle without overshoot)
hl.curve("calm",    { type = "bezier", points = { {0.22, 1},   {0.36, 1} } })  -- ease-out quint
hl.curve("glide",   { type = "bezier", points = { {0.4, 0},    {0.2, 1}  } })  -- ease-in-out, for workspaces
hl.curve("linear",  { type = "bezier", points = { {0, 0},      {1, 1}    } })

hl.animation({ leaf = "global",              enabled = true, speed = 2,   bezier = "calm" })
hl.animation({ leaf = "windowsIn",           enabled = true, speed = 1.8, bezier = "calm",  style = "popin 92%" })
hl.animation({ leaf = "windowsOut",          enabled = true, speed = 1.4, bezier = "calm",  style = "popin 92%" })
hl.animation({ leaf = "windowsMove",         enabled = true, speed = 2,   bezier = "calm" })
hl.animation({ leaf = "fade",                enabled = true, speed = 1.6, bezier = "calm" })
hl.animation({ leaf = "border",              enabled = true, speed = 2,   bezier = "calm" })
hl.animation({ leaf = "borderangle",         enabled = false })
hl.animation({ leaf = "workspaces",          enabled = true, speed = 2.6, bezier = "glide", style = "slide" })
hl.animation({ leaf = "specialWorkspaceIn",  enabled = true, speed = 2,   bezier = "calm",  style = "slidevert" })
hl.animation({ leaf = "specialWorkspaceOut", enabled = true, speed = 1.6, bezier = "calm",  style = "slidevert" })
