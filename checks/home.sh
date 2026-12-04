#!/usr/bin/env bash
# Verification for build step 6 (home tile + ticker). Exit code = number of failed checks.
# Non-destructive: uses a throwaway HOME for the fetcher tests; never touches the real watchlist.
fail=0
check() { local name=$1; shift; if "$@" >/dev/null 2>&1; then echo "PASS  $name"; else echo "FAIL  $name"; fail=$((fail+1)); fi; }
D=~/dotfiles
RD=$D/data/.venv/bin/rice-data
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/.config/rice" "$T/bin"
printf '#!/bin/sh\necho "$*" >> %s/notes.log\n' "$T" > "$T/bin/notify-send"; chmod +x "$T/bin/notify-send"

check "data unit tests pass"             sh -c "cd $D/data && .venv/bin/python -m pytest -q"
check "venv on uv-managed python"        sh -c "readlink -f $D/data/.venv/bin/python | grep -q '/uv/python/'"
check "ticker/weather timers active"     sh -c 'systemctl --user is-active rice-data-ticker.timer rice-data-weather.timer rice-data-ticker.path'
check "watchlist exists, outside repo"   sh -c "test -f ~/.config/rice/watchlist.txt && case \$(realpath ~/.config/rice/watchlist.txt) in $D/*) exit 1;; esac"
check "caches private (0600)"            sh -c 'for f in ~/.cache/rice/*.json; do [ "$(stat -c %a "$f")" = 600 ] || exit 1; done'
check "weather cache valid, 12 h times"  sh -c "python3 -I -c \"import json,os,re; d=json.load(open(os.path.expanduser('~/.cache/rice/weather.json'))); assert 'temp' in d and re.match(r'^\\d{1,2}:\\d{2} (AM|PM)$', d['sunrise'])\""

printf '$AAPL|200|1.5\n$ZZZZQX|10|1\n$BAD|x|1\n' > "$T/.config/rice/watchlist.txt"
check "fetch: valid row + per-line errors" sh -c "HOME=$T PATH=$T/bin:\$PATH $RD ticker --force && python3 -I -c \"import json; d=json.load(open('$T/.cache/rice/ticker.json')); assert [r['symbol'] for r in d['rows']]==['AAPL']; assert [e['line'] for e in d['errors']]==[2,3]; assert len(d['rows'][0]['spark'])>=2\""
check "invalid tickers notify (forced run, as on save)" sh -c "grep -q 'line 2' $T/notes.log && grep -q 'line 3' $T/notes.log"
check "save triggers a refresh (path unit)" sh -c 'systemctl --user is-enabled -q rice-data-ticker.path && grep -q "PathChanged=%h/.config/rice/watchlist.txt" ~/.config/systemd/user/rice-data-ticker.path && grep -q -- "--force" ~/.config/systemd/user/rice-data-ticker-save.service'
check "offline keeps data, marks stale"  sh -c "HOME=$T PATH=$T/bin:\$PATH HTTPS_PROXY=http://127.0.0.1:9 https_proxy=http://127.0.0.1:9 $RD ticker --force; python3 -I -c \"import json; d=json.load(open('$T/.cache/rice/ticker.json')); assert d['stale'] and d['rows']\""
check "no advice language in ticker"     sh -c "! grep -rhoiwE 'buy|sell|hold' $D/data/src/rice_data/ticker.py $D/data/src/rice_data/cli.py $D/quickshell/rice/home/TickerCard.qml $D/quickshell/rice/home/Home.qml | grep -q ."
check "health finds CPU and GPU temps"   sh -c "$D/bin/rice-health | python3 -I -c \"import json,sys; d=json.load(sys.stdin); assert d['cpu_temp'] and d['gpu_temp']\""
check "no hwmonN/cardN paths in tile"    sh -c "! grep -rnE 'hwmon[0-9]|card[0-9]' $D/bin/rice-health $D/quickshell/rice/home"
check "Super+H bound"                    sh -c 'hyprctl binds -j | python3 -I -c "import json,sys; sys.exit(0 if any(b[\"modmask\"]==64 and b[\"key\"]==\"H\" for b in json.load(sys.stdin)) else 1)"'
check "Super+H summons and dismisses"    sh -c 'qs -c rice ipc call home toggle; sleep 0.5; a=$(qs -c rice ipc call home shown); qs -c rice ipc call home toggle; sleep 0.3; echo "$a" | grep -q ":true"'
check "one shell instance"               sh -c '[ "$(pgrep -cx qs)" = 1 ]'
check "health rows not rebuilt per poll" sh -c "! grep -qE 'model: \\[\\s*\$' ~/dotfiles/quickshell/rice/home/Home.qml && grep -q 'model: \\[\"cpu\"' ~/dotfiles/quickshell/rice/home/Home.qml"
# ---- idle tile: opens after 10 min without input over the live wallpaper (windows stay open behind it),
# any input hides it; a Super+H tile closes only on Escape/Super+H. Never over fullscreen, games, Discord or
# browsers on the shown workspace. Idle/input are simulated over IPC: nothing waits on the user.
H="qs -c rice ipc call home"
fst() { qs -c rice ipc call home state | jq -r --arg m "$(hyprctl monitors -j | jq -r '.[]|select(.focused).name')" ".[]|select(.screen==\$m)|.$1"; }
wall_level() { hyprctl layers -j | jq -r --arg m "$(hyprctl monitors -j | jq -r '.[]|select(.focused).name')" '.[$m].levels|to_entries[]|select(.value[]?.namespace=="rice-wallpaper")|.key' | head -1; }
export -f fst wall_level
check "hypridle: lock 20 min, screen off 21, suspend 30" python3 -I -c "
import re,os; s=open(os.path.expanduser('$D/hypr/hypridle.conf')).read()
L=re.findall(r'listener\s*\{(.*?)\}', s, re.S); t={int(re.search(r'timeout\s*=\s*(\d+)',x).group(1)):x for x in L}
assert sorted(t)==[1200,1260,1800] and 'lock-session' in t[1200] and 'dpms' in t[1260] and 'suspend' in t[1800]"
check "idle watcher: 600 s, media does not hold it back" sh -c "tr -d '\n' < $D/quickshell/rice/home/Home.qml | grep -qE 'IdleMonitor *\{[^}]*timeout: *600[^}]*respectInhibitors: *false'"
check "no ambient tile on an empty workspace 1"  sh -c "! grep -qi 'ambient' $D/quickshell/rice/home/Home.qml $D/quickshell/rice/shell.qml"
check "a click on empty space no longer dismisses" sh -c "! grep -q 'onClicked: root.summoned = false' $D/quickshell/rice/home/Home.qml"
check "exception apps: games, Discord, browsers, video players" sh -c "r=\$($H exceptions 'steam_app_1245620,gamescope,vesktop,discord,firefox,zen,librewolf,chromium,google-chrome,brave-browser,vivaldi-stable,org.mozilla.firefox,com.brave.Browser,app.zen_browser.zen,dev.vencord.Vesktop,vlc,mpv,io.mpv.Mpv,org.kde.haruna,game.exe,Minecraft* 1.20.1,kitty,org.gnome.Nautilus,steam'); [ \"\$r\" = 'true,true,true,true,true,true,true,true,true,true,true,true,true,true,true,true,true,true,true,true,true,false,false,false' ]"
skip() { echo "SKIP  $1 ($2)"; }
trap '$H reset >/dev/null 2>&1; rm -rf "$T"' EXIT     # an aborted run never leaves the tile stuck open
win_list() { hyprctl clients -j | jq -r '[.[].address]|sort|join(",")'; }
check "Super+H over a fullscreen window keeps its dark backdrop" bash -c '
    kitty --class rice-idle-fs -o confirm_os_window_close=0 sh -c "sleep 15" >/dev/null 2>&1 & pid=$!; sleep 1.2
    hyprctl dispatch "hl.dsp.window.fullscreen({ window = \"class:^(rice-idle-fs)\$\" })" >/dev/null; sleep 0.5
    '"$H"' toggle >/dev/null; sleep 0.8; r=$(fst scrim); '"$H"' reset >/dev/null; kill $pid; wait $pid 2>/dev/null; sleep 0.5; [ "$r" = true ]'
$H reset >/dev/null 2>&1; $H simulateIdle >/dev/null 2>&1; sleep 0.8
pre=$(fst blockedBy)
if [ -n "$pre" ]; then
    skip "idle tile live checks" "something on screen already blocks it: $pre"
else
    focus0=$(hyprctl activewindow -j | jq -r '.address // ""'); wins0=$(win_list)
    check "idle opens the tile"                  bash -c '[ "$(fst idleShown)" = true ] && [ "$(fst shown)" = true ] && [ "$(fst scrim)" = false ]'
    check "live wallpaper drawn over the windows" bash -c '[ "$(wall_level)" = 2 ]'
    $H simulateInput >/dev/null 2>&1; sleep 0.8
    check "input hides the idle tile"            bash -c '[ "$(fst shown)" = false ]'
    check "wallpaper back under the windows"     bash -c '[ "$(wall_level)" = 0 ]'
    check "every window still open afterwards"   test "$(win_list)" = "$wins0"
    check "keyboard focus back on the same window" test "$(hyprctl activewindow -j | jq -r '.address // ""')" = "$focus0"
    # Super+H on an idle tile: Super itself is input (hides it), then H's toggle arrives -> must stay closed
    $H simulateIdle >/dev/null 2>&1; sleep 0.8; $H simulateInput >/dev/null 2>&1; $H toggle >/dev/null 2>&1; sleep 0.5
    check "Super+H on an idle tile closes it"    bash -c '[ "$(fst shown)" = false ]'
    $H reset >/dev/null 2>&1; sleep 2   # past the Super+H grace period
fi
$H toggle >/dev/null 2>&1; sleep 0.4; $H simulateInput >/dev/null 2>&1; sleep 0.4
check "input leaves a Super+H tile up"           bash -c '[ "$(fst summoned)" = true ] && [ "$(fst shown)" = true ]'
$H toggle >/dev/null 2>&1; sleep 0.4
check "Super+H closes it again"                  bash -c '[ "$(fst shown)" = false ]'
blocked_by() {   # spawn a window of class $1 on the shown workspace (fullscreen if $2=fs), go idle, expect reason $3
    kitty --class "$1" -o confirm_os_window_close=0 sh -c "sleep 15" >/dev/null 2>&1 & local pid=$!; sleep 1.2
    [ "${2:-}" = fs ] && hyprctl dispatch "hl.dsp.window.fullscreen({ window = \"class:^($1)\$\" })" >/dev/null && sleep 0.5
    $H reset >/dev/null; $H simulateIdle >/dev/null; sleep 0.8
    local r w; r=$(fst shown); w=$(fst blockedBy); kill $pid 2>/dev/null; wait $pid 2>/dev/null; sleep 0.5
    [ "$r" = false ] && [ "$w" = "$3" ]
}
check "never over a fullscreen window"           blocked_by rice-idle-fs fs fullscreen:rice-idle-fs
check "never while a browser is on screen"       blocked_by firefox no app:firefox
check "never over a windowed video player"       blocked_by vlc no app:vlc
exit $fail
