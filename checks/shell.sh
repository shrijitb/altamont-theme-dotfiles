#!/usr/bin/env bash
# Verification for build step 4 (Quickshell "rice" shell). Exit code = number of failed checks.
fail=0
Q=~/dotfiles/quickshell/rice
check() { local name=$1; shift; if "$@" >/dev/null 2>&1; then echo "PASS  $name"; else echo "FAIL  $name"; fail=$((fail+1)); fi; }
LOG=$(ls -td /run/user/"$(id -u)"/quickshell/by-id/*/ 2>/dev/null | head -1)log.qslog

check "exactly one shell instance"     sh -c "[ \"\$(qs list --all 2>/dev/null | grep -c '^Instance')\" -eq 1 ]"
check "shell process running"          sh -c "qs -c rice ipc call bar ping | grep -qx pong"
check "config loaded"                  sh -c "qs log '$LOG' | grep -q 'Configuration Loaded'"
check "no QML errors in log"           sh -c "! qs log '$LOG' | grep -qE 'ERROR|caused by'"
check "no Qt/Quickshell ABI mismatch"  sh -c "! qs log '$LOG' | grep -q 'without rebuilding'"
check "bar layer present"              sh -c "hyprctl layers | grep -q 'namespace: rice-bar'"
check "rice layers are blurred"        sh -c "grep -q 'namespace = \"\\^rice-(bar' ~/dotfiles/hypr/config/shell.lua"
check "12-hour clock format"           sh -c "grep -q '\"h:mm AP\"' $Q/services/Time.qml"
# QML treats on+Capital names as signal handlers; such property names crash Qt (found 2026-11-30)
check "no on[A-Z] property names"      sh -c "! grep -rnE 'property +[a-z]+ +on[A-Z]' $Q"
check "pill shuffles to next card"     sh -c 'a=$(qs -c rice ipc call bar card); qs -c rice ipc call bar shuffle 1; [ "$(qs -c rice ipc call bar card)" != "$a" ]'
check "pill returns to time after idle" sh -c 'qs -c rice ipc call bar shuffle 1; sleep 8; [ "$(qs -c rice ipc call bar card)" = time ]'
check "scroll wheel shuffles pill"    grep -q WheelHandler $Q/bar/Bar.qml
check "cava only runs while playing"   sh -c 'l=$(qs -c rice ipc call bar levels); if echo "$l" | grep -q playing=true; then pgrep -x cava; elif echo "$l" | grep -q linger=true; then true; else ! pgrep -x cava; fi'  # lingers 20 s after pause
check "bar does not reserve screen"    sh -c "hyprctl monitors | grep -q 'reserved: 0 0 0 0'"
check "launcher finds apps"            sh -c "qs -c rice ipc call launcher search fire | grep -q Firefox"
check "launcher calc works"            sh -c "[ \"\$(qs -c rice ipc call launcher calc '2*(3+4)^2')\" = 98 ]"
check "launcher calc rejects code"     sh -c "[ -z \"\$(qs -c rice ipc call launcher calc 'alert(1)')\" ]"
check "Super+Space opens rice launcher" sh -c "grep -q 'Space\",.*launcher toggle' ~/dotfiles/hypr/config/binds.lua"
check "Super tap handler installed"    sh -c "grep -q 'input.keyboard.key' ~/dotfiles/hypr/config/binds.lua"
check "shell owns notification service" sh -c "busctl --user status org.freedesktop.Notifications | grep -q 'Comm=qs'"
check "notify-send lands in history"   sh -c 'b=$(qs -c rice ipc call notifications count); notify-send -a rice-check "check" "ok"; sleep 0.5; [ "$(qs -c rice ipc call notifications count)" -gt "$b" ]'
check "DND blocks normal pop-ups"      sh -c 'qs -c rice ipc call notifications dnd true; b=$(qs -c rice ipc call notifications popups); notify-send -a rice-check "quiet"; sleep 0.5; a=$(qs -c rice ipc call notifications popups); qs -c rice ipc call notifications dnd false; [ "$a" -eq "$b" ]'
check "Super+A opens notification panel" sh -c "grep -q 'notifications toggleCenter' ~/dotfiles/hypr/config/binds.lua"
check "quick settings reads power"     sh -c "[ \"\$(qs -c rice ipc call quicksettings power)\" = \"\$(powerprofilesctl get)\" ]"
check "quick settings reads theme"     sh -c "[ \"\$(qs -c rice ipc call quicksettings theme)\" = \"\$(cat ~/.local/state/rice/override)\" ]"
check "Super+X opens quick settings"   sh -c "grep -q 'quicksettings toggle' ~/dotfiles/hypr/config/binds.lua"
check "sky shader compiled & current"  sh -c "[ $Q/shaders/sky.frag.qsb -nt $Q/shaders/sky.frag ]"
check "wallpaper layer present"        sh -c "hyprctl layers | grep -q 'namespace: rice-wallpaper'"
check "no keybinds call Noctalia"      sh -c "! grep -q noctalia ~/dotfiles/hypr/config/binds.lua"
check "clipboard history recording"    sh -c "systemctl --user is-active cliphist-text cliphist-image"
check "polkit agent running"           systemctl --user is-active hyprpolkitagent
check "hypridle running"               systemctl --user is-active hypridle
check "emoji list loads"               sh -c "qs -c rice ipc call launcher emojiSearch 'green heart' | grep -q 'green heart' || (sleep 1; qs -c rice ipc call launcher emojiSearch 'green heart' | grep -q 'green heart')"
check "screenshot script installed"    test -x ~/.local/bin/rice-screenshot
check "shell runs under systemd"       systemctl --user is-active rice-shell
check "shell enabled at login"         systemctl --user is-enabled rice-shell
check "Noctalia not autostarted"       sh -c "! grep -qE '^[^-]*exec_cmd\\(\"noctalia' ~/dotfiles/hypr/config/autostart.lua"
check "Noctalia not running"           sh -c "! pgrep -x noctalia"
check "wallpaper state picks a clip"    sh -c "rice-wallpaper-state | python3 -I -c 'import json,sys; d=json.load(sys.stdin); sys.exit(0 if d[\"key\"] and d[\"weather\"] and d[\"season\"] else 1)'"
check "wallpaper: dusk at local sunset" sh -c "RICE_WALLPAPER_AT=2026-12-02T16:55:00-08:00 rice-wallpaper-state | grep -q '\"key\": \"dusk\"'"
check "wallpaper: night after dark"       sh -c "RICE_WALLPAPER_AT=2026-12-02T22:00:00-08:00 rice-wallpaper-state | grep -q '\"key\": \"night\"'"
# location comes from theme/palette.toml [location]: noon in Tokyo is 19:00 the day before in California
check "wallpaper follows the configured location" sh -c 'p=$(mktemp); printf "[location]\nname = \"Tokyo\"\nlat = 35.68\nlon = 139.69\ntz = \"Asia/Tokyo\"\n" > $p; RICE_PALETTE=$p RICE_WALLPAPER_AT=2026-12-02T19:00:00-08:00 rice-wallpaper-state | python3 -I -c "import json,sys; sys.exit(0 if json.load(sys.stdin)[\"key\"] in (\"day\",\"morning\",\"afternoon\") else 1)"; r=$?; rm -f $p; exit $r'
check "no coordinates hard-coded outside palette.toml" sh -c "! grep -rnE '37\.79|121\.21' ~/dotfiles/bin ~/dotfiles/data/src ~/dotfiles/quickshell ~/dotfiles/wallpaper/blender/altamont.py ~/dotfiles/theme/src"
check "home tile names the configured place"  grep -q 'root.weather.place' $Q/home/Home.qml
check "dissolve shader compiled & current" sh -c "[ $Q/shaders/dissolve.frag.qsb -nt $Q/shaders/dissolve.frag ]"
check "wallpaper loop playing (if clips)" sh -c '[ -z "$(ls ~/.cache/rice/wallpaper/clips 2>/dev/null)" ] || qs -c rice ipc call wallpaper state | grep -q "\"playing\":true"'
check "wallpaper pauses under fullscreen" grep -q "fullscreenHere" $Q/wallpaper/Wallpaper.qml
# ---- wallpaper clips: lossless AV1, decoded by the dGPU's video engine. (Lossless H.264 is High 4:4:4
# Predictive, which VA-API can't decode, so Qt fell back to the CPU.) dGPU found by PCI id, never renderDN.
D=~/dotfiles
CL=~/.cache/rice/wallpaper/clips
DGPU_NODE=$(for n in /sys/class/drm/renderD*; do [ "$(cat $n/device/vendor):$(cat $n/device/device)" = 0x1002:0x7590 ] && echo /dev/dri/${n##*/}; done | head -1)
DGPU_PDEV=$(basename "$(readlink -f /sys/class/drm/${DGPU_NODE##*/}/device)")
ET=$(mktemp -d); trap 'rm -rf "$ET"' EXIT
check "encoder: AV1, pixel-identical to its frames" bash -c "
    ffmpeg -v error -f lavfi -i testsrc2=s=2560x1440:r=12 -frames:v 6 '$ET/f%04d.png' &&
    $D/wallpaper/blender/encode.sh '$ET' 12 5 --native-only >/dev/null &&
    [ \"\$(ffprobe -v error -show_entries stream=codec_name -of csv=p=0 '$ET/loop-native.mkv')\" = av1 ] &&
    a=\$(ffmpeg -v error -framerate 12 -i '$ET/f%04d.png' -vf 'scale=2*iw/5:2*ih/5:flags=neighbor,format=yuv420p' -f framemd5 - | grep -v '^#' | awk -F, '{print \$NF}') &&
    b=\$(ffmpeg -v error -i '$ET/loop-native.mkv' -pix_fmt yuv420p -f framemd5 - | grep -v '^#' | awk -F, '{print \$NF}') &&
    [ -n \"\$a\" ] && [ \"\$a\" = \"\$b\" ]"
check "every wallpaper clip is AV1 (if clips)"   bash -c "for f in $CL/*.mkv; do [ -e \"\$f\" ] || continue; [ \"\$(ffprobe -v error -select_streams v:0 -show_entries stream=codec_name -of csv=p=0 \"\$f\")\" = av1 ] || exit 1; done"
check "clips decode on the dGPU through VA-API"  bash -c "f=\$(ls $CL/*.mkv | head -1); [ -z \"\$f\" ] && exit 0; out=\$(ffmpeg -v warning -hwaccel vaapi -hwaccel_device '$DGPU_NODE' -hwaccel_output_format vaapi -i \"\$f\" -frames:v 48 -f null - 2>&1); ! echo \"\$out\" | grep -qiE 'failed setup|error'"
check "shell log: no VA-API fallback since start" bash -c "since=\$(systemctl --user show rice-shell -p ActiveEnterTimestamp --value); ! journalctl --user -u rice-shell --since \"\$since\" -o cat | grep -q 'Failed setup for format vaapi'"
vcn_ns() {   # video-engine time the shell has used on the dGPU (amdgpu fdinfo; VCN 4+ decodes on its unified ring)
    local pid; pid=$(systemctl --user show rice-shell -p MainPID --value)
    for f in /proc/$pid/fdinfo/*; do grep -q "drm-pdev:.*$DGPU_PDEV" "$f" 2>/dev/null && grep -hE '^drm-engine-(dec|enc|vcn|jpeg)' "$f"; done | awk '{s+=$2} END {print s+0}'
}
export -f vcn_ns; export DGPU_PDEV
check "shell decodes the wallpaper on the dGPU"  bash -c 'qs -c rice ipc call wallpaper state | grep -q "\"playing\":true" || exit 0; a=$(vcn_ns); sleep 3; b=$(vcn_ns); [ "$b" -gt "$a" ]'
exit $fail
