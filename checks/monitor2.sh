#!/usr/bin/env bash
# Verification for build step 9 (second, vertical monitor). Exit = failures.
# Live part: plugs in a virtual (headless) 1080x1920 portrait screen for a few seconds, checks the shell and
# wallpaper adapt, unplugs it and checks everything is back on the main screen. Windows are not touched.
fail=0
check() { local name=$1; shift; if "$@" >/dev/null 2>&1; then echo "PASS  $name"; else echo "FAIL  $name"; fail=$((fail+1)); fi; }
D=~/dotfiles
T=RICETEST   # fixed name: re-runs replace their own monitor rule instead of piling up new ones
# main screen found by its description (from variables.lua), never by port name
desc=$(sed -nE 's/^MONITOR1 *= *"desc:(.*)".*/\1/p' $D/hypr/config/variables.lua)
MAIN=$(hyprctl monitors -j | jq -r --arg d "$desc" '.[] | select(.description | startswith($d)) | .name')

# pre-written rules, commented until the screen exists
check "MONITOR2 variable reserved"          grep -q '^MONITOR2 *=' $D/hypr/config/variables.lua
check "portrait rule pre-written (transform)" sh -c "grep -q '^-- *output *= *MONITOR2' $D/hypr/config/monitors.lua && grep -q '^-- *transform *= *1' $D/hypr/config/monitors.lua"
check "feed workspaces pre-bound to MONITOR2" grep -q '^-- hl.workspace_rule({ workspace = \"4\", monitor = MONITOR2' $D/hypr/config/workspaces.lua

trap 'hyprctl output remove $T >/dev/null 2>&1' EXIT
hyprctl output create headless $T >/dev/null
hyprctl eval "hl.monitor({ output = \"$T\", mode = \"1920x1080\", position = \"auto-right\", scale = 1.5, transform = 1 })" >/dev/null
sleep 3
S=$(qs -c rice ipc call wallpaper screens 2>/dev/null)
py() { python3 -I -c "import json,sys; s={x['screen']:x for x in json.loads(sys.argv[1])}; $1" "$S"; }

check "shell draws a wallpaper on the new screen" sh -c "hyprctl layers -j | jq -e '.\"$T\".levels[][] | select(.namespace==\"rice-wallpaper\")'"
check "shell draws a bar on the new screen"       sh -c "hyprctl layers -j | jq -e '.\"$T\".levels[][] | select(.namespace==\"rice-bar\")'"
check "portrait wallpaper is cropped, not stretched" py "w=s['$T']; sys.exit(0 if w['crop'][2] < 0.5 and w['crop'][3] > 0.9 else 1)"
# scaled 1.5x: 720x1280 logical, 1080x1920 physical. Art pixels must be whole PHYSICAL pixels.
check "portrait sized in physical pixels"            py "w=s['$T']; sys.exit(0 if w['phys']==[1080,1920] and w['scale']==7 else 1)"
check "portrait art pixels are whole screen pixels"  py "w=s['$T']; sys.exit(0 if all(abs(a*w['scale']-p)<0.5 for a,p in zip(w['art'],w['phys'])) else 1)"
check "main screen still shows the full scene"       py "w=s['$MAIN']; sys.exit(0 if w['crop']==[0,0,1,1] and w['scale']==5 else 1)"

hyprctl output remove $T >/dev/null; trap - EXIT
sleep 2
check "unplugged: no workspace left on a missing screen" sh -c "[ -z \"\$(hyprctl workspaces -j | jq -r --argjson m \"\$(hyprctl monitors -j | jq '[.[].name]')\" '.[] | select(.id > 0) | select(.monitor as \$x | \$m | index(\$x) | not) | .name')\" ]"
check "unplugged: every window on a live screen"          sh -c "[ -z \"\$(hyprctl clients -j | jq -r --argjson m \"\$(hyprctl monitors -j | jq '[.[].id]')\" '.[] | select(.monitor as \$x | \$m | index(\$x) | not) | .title')\" ]"
check "unplugged: one wallpaper per live screen"         sh -c "[ \"\$(qs -c rice ipc call wallpaper screens | jq length)\" = \"\$(hyprctl monitors -j | jq length)\" ]"
exit $fail
