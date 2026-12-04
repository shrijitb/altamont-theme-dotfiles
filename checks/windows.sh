#!/usr/bin/env bash
# Verification for build step 5 (window behaviour). Exit code = number of failed checks.
fail=0
check() { local name=$1; shift; if "$@" >/dev/null 2>&1; then echo "PASS  $name"; else echo "FAIL  $name"; fail=$((fail+1)); fi; }
opt() { hyprctl getoption "$1" | head -1; }
CFG=~/.config/hypr/config

# --- focus edge and shadow ---
check "hyprland config has no errors"   sh -c '[ -z "$(hyprctl configerrors | tr -d "[:space:]")" ]'
check "border is a 1px hairline"        sh -c '[ "$(hyprctl getoption general:border_size | head -1)" = "int: 1" ]'
check "inactive border is invisible"    sh -c 'hyprctl getoption general:col.inactive_border | head -1 | grep -qE "data: 0+ "'
check "shadow on"                       sh -c 'hyprctl getoption decoration:shadow:enabled | head -1 | grep -q true'
check "shadow is soft (range >= 16)"    sh -c '[ "$(hyprctl getoption decoration:shadow:range | head -1 | cut -d" " -f2)" -ge 16 ]'
check "no shadow on inactive windows"   sh -c 'hyprctl getoption decoration:shadow:color_inactive | head -1 | grep -qE "data: 0+ "'
check "inactive windows still dimmed"   sh -c 'hyprctl getoption decoration:dim_inactive | head -1 | grep -q true'

# --- animations: short, eased, no bounce ---
check "no spring/overshoot animations"  sh -c '! grep -E "^[^-]*hl\.animation.*(spring|overshoot|rubber)" '"$CFG"'/animations.lua'
check "no bouncy curves defined"        sh -c '! grep -E "^[^-]*hl\.curve.*(type = \"spring\"|overshoot)" '"$CFG"'/animations.lua'

# --- rules ---
check "Noctalia rules removed"          sh -c '! grep -qi noctalia '"$CFG"'/windowrules.lua'
check "marked windows get olive edge"   sh -c 'grep -q "tag = \"marked\"" '"$CFG"'/windowrules.lua'
for cls in mpv vlc org.kde.haruna net.lutris.Lutris org.pulseaudio.pavucontrol; do
    check "test window '$cls' floats"   sh -c '
        kitty --class '"$cls"' -o confirm_os_window_close=0 sh -c "sleep 4" >/dev/null 2>&1 & pid=$!
        for i in $(seq 20); do sleep 0.15; hyprctl clients -j | grep -q "\"class\": \"'"$cls"'\"" && break; done
        sleep 0.2
        hyprctl clients -j | python3 -I -c "import json,sys; c=[c for c in json.load(sys.stdin) if c[\"class\"]==\"'"$cls"'\"]; sys.exit(0 if c and c[0][\"floating\"] else 1)"
        r=$?; kill $pid; exit $r'
done

# --- binds and marking ---
hasbind() { hyprctl binds -j | python3 -I -c "import json,sys; sys.exit(0 if any(b[\"modmask\"]==$1 and b[\"key\"].lower()==\"$2\" for b in json.load(sys.stdin)) else 1)"; }
check "Super+Shift+Space anchors/floats" hasbind 65 space
check "Super+middle-click marks"         hasbind 64 mouse:274
check "Super+Shift+R resets layout"      hasbind 65 r
check "Super+Q closes via rice_win"      sh -c 'hyprctl binds -j | python3 -I -c "import json,sys; sys.exit(0 if any(b[\"modmask\"]==64 and b[\"key\"]==\"Q\" and b[\"dispatcher\"].startswith(\"function\") for b in json.load(sys.stdin)) else 1)"'
check "Super+Shift+Q clears marks"       hasbind 65 q
check "mark + close removes only marked" sh -c '
    # set aside any marks the user already has, so the test never closes their windows
    saved=$(hyprctl clients -j | python3 -I -c "import json,sys; print(\" \".join(c[\"address\"] for c in json.load(sys.stdin) if \"marked\" in c[\"tags\"]))")
    for a in $saved; do hyprctl eval "rice_win.toggle_mark(\"address:$a\")" >/dev/null; done
    pids=""; for w in a b c; do kitty --class rice-mark-$w -o confirm_os_window_close=0 sh -c "sleep 30" >/dev/null 2>&1 & pids="$pids $!"; done
    sleep 1.5
    addr() { hyprctl clients -j | python3 -I -c "import json,sys; print([c[\"address\"] for c in json.load(sys.stdin) if c[\"class\"]==\"$1\"][0])"; }
    for w in rice-mark-a rice-mark-b; do hyprctl eval "rice_win.toggle_mark(\"address:$(addr $w)\")" >/dev/null; done
    hyprctl eval "rice_win.close()" >/dev/null; sleep 1
    left=$(hyprctl clients -j | grep -c "\"class\": \"rice-mark-")
    kill $pids 2>/dev/null
    for a in $saved; do hyprctl eval "rice_win.toggle_mark(\"address:$a\")" >/dev/null; done
    [ "$left" = 1 ]'
check "anchor toggle floats, reset re-tiles" sh -c '
    kitty --class rice-anchor -o confirm_os_window_close=0 sh -c "sleep 20" >/dev/null 2>&1 & pid=$!; sleep 1.2
    st() { hyprctl clients -j | python3 -I -c "import json,sys; print([c[\"floating\"] for c in json.load(sys.stdin) if c[\"class\"]==\"rice-anchor\"][0])"; }
    a=$(hyprctl clients -j | python3 -I -c "import json,sys; print([c[\"address\"] for c in json.load(sys.stdin) if c[\"class\"]==\"rice-anchor\"][0])")
    hyprctl eval "rice_win.toggle_anchor(\"address:$a\")" >/dev/null; f1=$(st)
    hyprctl eval "rice_win.reset_layout()" >/dev/null; f2=$(st)
    kill $pid; [ "$f1" = True ] && [ "$f2" = False ]'

# --- corner pill: dropped at the user's request (Super shortcuts instead) ---
check "no corner pill layer"            sh -c '! hyprctl layers | grep -q "namespace: rice-corner"'
check "one shell instance"               sh -c '[ "$(pgrep -cx qs)" = 1 ]'
exit $fail
