#!/usr/bin/env bash
# Verification for build step 3 (palette + day/night). Exit code = number of failed checks.
# Simulations write into a temp dir; nothing here changes the live theme.
fail=0
T=~/dotfiles/theme
R=$T/.venv/bin/rice-theme
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
check() { local name=$1; shift; if "$@" >/dev/null 2>&1; then echo "PASS  $name"; else echo "FAIL  $name"; fail=$((fail+1)); fi; }
state() { python3 -c "import json,sys; print(json.load(open('$1'))$2)"; }
sim() { rm -rf "$TMP/h"; "$R" apply --root "$TMP/h" --no-hooks --at "$1" >/dev/null; }

check "pytest"                  sh -c "cd $T && .venv/bin/pytest -q"
check "ruff lint + format"      sh -c "cd $T && .venv/bin/ruff check . && .venv/bin/ruff format --check ."
check "mypy strict"             sh -c "cd $T && .venv/bin/mypy"

sim 2026-06-21T12:00:00-07:00
check "sim noon -> day"         sh -c "[ \"\$(python3 -c \"import json;print(json.load(open('$TMP/h/.local/state/rice/palette.json'))['mode'])\")\" = day ]"
sim 2026-06-21T20:35:00-07:00
check "sim sunset -> blending"  python3 -c "import json,sys; t=json.load(open('$TMP/h/.local/state/rice/palette.json'))['t']; sys.exit(0 if 0<t<1 else 1)"
sim 2026-06-21T23:59:00-07:00
check "sim midnight -> night"   python3 -c "import json,sys; sys.exit(json.load(open('$TMP/h/.local/state/rice/palette.json'))['mode']!='night')"
N=$("$T/.venv/bin/python" -c 'from rice_theme.render import TARGETS; print(len(TARGETS))')
check "sim writes all $N files"  sh -c "[ \$(find $TMP/h -type f -not -name override | wc -l) -eq $N ]"
"$R" set day --root "$TMP/h" >/dev/null; sim_keep() { "$R" apply --root "$TMP/h" --no-hooks --at 2026-06-21T23:59:00-07:00 >/dev/null; }; sim_keep
check "override day beats night" python3 -c "import json,sys; sys.exit(json.load(open('$TMP/h/.local/state/rice/palette.json'))['mode']!='day')"

S=~/.local/state/rice/palette.json
check "live state file exists"  test -f "$S"
for f in .config/hypr/config/palette.lua .config/gtk-3.0/rice-colors.css .config/gtk-4.0/rice-colors.css \
         .config/qt6ct/colors/rice.conf .config/kitty/themes/rice.conf .config/btop/themes/rice.theme; do
  check "live $f"               test -s ~/"$f"
done
MODE=$(state "$S" "['mode']")
WANT=$([ "$MODE" = day ] && echo prefer-light || echo prefer-dark)
check "gsettings matches $MODE" sh -c "gsettings get org.gnome.desktop.interface color-scheme | grep -q $WANT"
ACC=$(state "$S" "['current']['accent']" | tr -d '#')
check "hyprland border = palette" sh -c "hyprctl getoption general:col.active_border | grep -qi 59$ACC"
check "hyprland inactive = none" sh -c "hyprctl getoption general:col.inactive_border | grep -q 'gradient data: 0 '"
check "hyprland config no errors" sh -c '[ -z "$(hyprctl configerrors | tr -d "[:space:]")" ]'
check "timer active"            systemctl --user is-active rice-theme.timer
check "palette.path active"     systemctl --user is-active rice-theme-palette.path
check "last apply succeeded"    sh -c "systemctl --user show rice-theme.service -p Result | grep -q success"
check "noctalia templates off"  grep -qE '^\s*builtin_ids = \[\]' ~/.config/noctalia/config.toml
check "no noctalia colour files" sh -c '! ls ~/.config/gtk-4.0/noctalia.css ~/.config/kitty/themes/noctalia.conf ~/.config/btop/themes/noctalia.theme 2>/dev/null | grep -q .'
exit $fail
