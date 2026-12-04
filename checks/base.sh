#!/usr/bin/env bash
# Verification for build step 2 (Base). Exit code = number of failed checks.
fail=0
check() { local name=$1; shift; if "$@" >/dev/null 2>&1; then echo "PASS  $name"; else echo "FAIL  $name"; fail=$((fail+1)); fi; }

check "monitor 2560x1440@239.97"      sh -c 'hyprctl monitors | grep -q "2560x1440@239.97"'
check "monitor VRR capable"           sh -c 'hyprctl monitors | grep -q "vrrCapable: yes"'
check "hyprland config has no errors" sh -c '[ -z "$(hyprctl configerrors | tr -d "[:space:]")" ]'
check "sans-serif is Figtree"         sh -c 'fc-match sans-serif | grep -q Figtree'
check "monospace is JetBrainsMono NF" sh -c 'fc-match monospace | grep -q "JetBrainsMono Nerd Font"'
check "kanji falls back to Noto CJK"  sh -c 'fc-match "sans-serif:charset=65e5" | grep -q "Noto Sans CJK"'
check "DejaVu is not the default"     sh -c '! fc-match sans-serif | grep -qi dejavu'
check "12-hour time (AM/PM)"          sh -c 'date +%X | grep -qE "(AM|PM)$"'
check "LC_TIME pinned system-wide"    sh -c 'grep -qx "LC_TIME=en_US.UTF-8" /etc/locale.conf'
check "bluetooth active"              systemctl is-active bluetooth
check "pipewire active"               systemctl --user is-active pipewire
check "wireplumber active"            systemctl --user is-active wireplumber
check "portal (hyprland) active"      systemctl --user is-active xdg-desktop-portal-hyprland
check "quickshell installed"          command -v qs
check "GPU smooth-desktop rule installed" test -f /etc/udev/rules.d/70-rx9060xt-desktop-smooth.rules
# found by PCI vendor:device, not bus address (addresses can change between kernels/boots)
check "RX 9060 XT on 3D_FULL_SCREEN"   sh -c 'for d in /sys/bus/pci/devices/*; do [ "$(cat $d/vendor 2>/dev/null)" = 0x1002 ] && [ "$(cat $d/device 2>/dev/null)" = 0x7590 ] && grep -q "3D_FULL_SCREEN\*" $d/pp_power_profile_mode && exit 0; done; exit 1'
exit $fail
