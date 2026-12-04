-- Quickshell "rice" shell: glass blur for its layers only (namespaces start with "rice-").
-- Windows are not blurred here; see decorations.lua.

hl.config({
    decoration = {
        blur = {
            enabled = true,
            size = 9,
            passes = 3,
            noise = 0.025,
            contrast = 1.05,
            brightness = 1.0,
            vibrancy = 0.25,
            vibrancy_darkness = 0.15,
            popups = true,
        },
    },
})

-- ignore_alpha: only pixels more opaque than this get blurred, so the transparent gaps,
-- the soft shadows and their edge stay clear (glass is 0.55, so 0.45 still blurs it; at
-- 0.25 the shadow just outside the pill was blurred too, a second outline with a tighter corner).
-- (the wallpaper layer is excluded: blurring an opaque background costs GPU for nothing)
hl.layer_rule({ match = { namespace = "^rice-(bar|launcher|notif|osd|menu|switcher|home)$" }, blur = true, blur_popups = true, ignore_alpha = 0.45 })
hl.layer_rule({ match = { namespace = "^rice-(osd|notif)$" }, animation = "fade" })

