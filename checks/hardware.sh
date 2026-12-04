#!/usr/bin/env bash
# Verification for build step 7 (lighting, cooler display, controller pairing). Exit = failures.
# Read-only except `lighting-sync --dry-run` (prints commands, touches nothing).
fail=0
check() { local name=$1; shift; if "$@" >/dev/null 2>&1; then echo "PASS  $name"; else echo "FAIL  $name"; fail=$((fail+1)); fi; }
D=~/dotfiles

check "openrgb installed with udev rules"   sh -c 'command -v openrgb && ls /usr/lib/udev/rules.d/60-openrgb.rules'
check "trcc on uv-managed python"           sh -c 'readlink -f ~/.local/share/uv/tools/trcc-linux/bin/python | grep -q /uv/python/'
check "cooler rule installed, by USB id"    sh -c 'cmp -s /etc/udev/rules.d/70-thermalright-cooler.rules '"$D"'/system/udev/70-thermalright-cooler.rules'
# trcc's daemon claims the USB device directly (detaching usbhid), so test the USB node, not hidraw
check "cooler USB device writable by user"  sh -c 'for d in /sys/bus/usb/devices/*; do [ "$(cat $d/idVendor 2>/dev/null)" = 0416 ] && [ "$(cat $d/idProduct)" = 8001 ] && [ -w /dev/bus/usb/$(printf %03d $(cat $d/busnum))/$(printf %03d $(cat $d/devnum)) ] && exit 0; done; exit 1'
check "trccd.service runs this install"     sh -c 'systemctl --user is-active -q trccd && ~/.local/share/uv/tools/trcc-linux/bin/python -I -c "from trcc.adapters.system._autostart import SystemdUserService as S; import sys; sys.exit(0 if S().runs_this_install() else 1)"'
check "exactly one trcc daemon, the service's" sh -c '[ "$(pgrep -fc "[t]rcc daemon")" = 1 ] && [ "$(systemctl --user show -p MainPID --value trccd)" = "$(pgrep -f "[t]rcc daemon")" ]'
check "cooler: static, CPU temperature"     sh -c 'trcc led snapshot 0416:8001 | grep -q "mode *STATIC" && trcc led snapshot 0416:8001 | grep -q "temp_source *cpu"'
check "OpenRGB still sees board and mouse"         sh -c 'out=$(timeout 60 openrgb --noautoconnect --list-devices); echo "$out" | grep -q "ASUS B650E MAX GAMING WIFI" && echo "$out" | grep -q "Razer Lancehead"'
check "night plan = dark green everywhere"  sh -c 'lighting-sync --dry-run --force --state /dev/null --palette <(python3 -I -c "import json,os; d=json.load(open(os.path.expanduser(\"~/.local/state/rice/palette.json\"))); d[\"mode\"]=\"night\"; print(json.dumps(d))") | grep -q "primary=#5e7a4f"'
check "day plan = cream everywhere"         sh -c 'lighting-sync --dry-run --force --state /dev/null --palette <(python3 -I -c "import json,os; d=json.load(open(os.path.expanduser(\"~/.local/state/rice/palette.json\"))); d[\"mode\"]=\"day\"; print(json.dumps(d))") | grep -qE "primary=#e[0-9a-f]{5} secondary=#e[0-9a-f]{5}"'
check "lighting follows theme + login"      sh -c 'systemctl --user is-active -q lighting-sync.path && systemctl --user is-enabled -q lighting-sync-login.service'
# run under the units' own environment: catches a PATH that can't see ~/.local/bin (trcc)
check "units' environment finds every tool"  sh -c 'out=$(systemd-run --user --wait --collect -q -P -p Environment=PATH=$HOME/.local/bin:/usr/local/bin:/usr/bin lighting-sync --dry-run --force --state /dev/null 2>&1); ! echo "$out" | grep -qE "\[(skip|error)\]" && grep -q "PATH=%h/.local/bin" '"$D"'/systemd/user/lighting-sync.service'
check "last unit run succeeded"             sh -c '! systemctl --user is-failed -q lighting-sync-login.service && ! systemctl --user is-failed -q lighting-sync.service'
check "lighting re-applied after sleep"     sh -c 'grep -q "lighting-sync-login" '"$D"'/hypr/hypridle.conf'
check "last sync matches current palette"   sh -c 'python3 -I -c "import json,os; st=json.load(open(os.path.expanduser(\"~/.local/state/rice/lighting-sync.state.json\"))); p=json.load(open(os.path.expanduser(\"~/.local/state/rice/palette.json\"))); assert st[\"mode\"]==p[\"mode\"] and \"trcc\" in st[\"backends\"]"'
check "no device numbers in step 7 files"   sh -c '! grep -nE "hidraw[0-9]|hwmon[0-9]|card[0-9]|/dev/i2c-[0-9]|-d [0-9]+ " '"$D"'/bin/lighting-sync '"$D"'/systemd/user/lighting-sync* '"$D"'/system/udev/70-thermalright-cooler.rules'
# a kernel update deletes the running kernel's modules until reboot: say so instead of a bare failure
[ -d /lib/modules/$(uname -r) ] || pending=" (reboot pending: kernel updated)"
check "controller drivers in kernel$pending"        sh -c 'for m in hid_playstation hid_nintendo hid_microsoft xpad; do modinfo -n $m >/dev/null || exit 1; done'
check "Pair controller runs the script"    sh -c 'grep -q "rice-pair-controller" '"$D"'/quickshell/rice/services/Bluetooth.qml && test -x ~/.local/bin/rice-pair-controller'
check "unsupported devices documented"      sh -c 'grep -q "## Unsupported" '"$D"'/hardware/REPORT.md'
check "doctor reports a pending reboot"       sh -c 'RICE_KERNEL_RELEASE=0.0-not-installed RICE_DOCTOR_QUIET=1 '"$D"'/bin/rice-doctor | grep -q "reboot"'
exit $fail
