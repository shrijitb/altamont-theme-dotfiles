#!/usr/bin/env bash
# Render the orchard on the discrete GPU, at low CPU priority, inside a hard memory cap
# (default 7 GB, RICE_RENDER_MEM to change) so other apps keep running alongside it.
# Picks the GPU by PCI vendor:device (RX 9060 XT), never by card/render node number.
# usage: [RICE_SCENE=altamont] render.sh <scene args...>   e.g. render.sh --season bloom --elev 6 --out x.png
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
dgpu=$(for d in /sys/class/drm/renderD*; do v=$(<"$d/device/vendor"); id=$(<"$d/device/device"); if [ "$v" = 0x1002 ] && [ "$id" = 0x7590 ]; then echo "1002:7590"; fi; done | head -1)
export MESA_VK_DEVICE_SELECT=${dgpu:-${MESA_VK_DEVICE_SELECT:-}}
threads=$(( $(nproc) / 2 ))
script="$here/${RICE_SCENE:-orchard}.py"
exec systemd-run --user --scope -q -p MemoryMax="${RICE_RENDER_MEM:-7G}" -p MemorySwapMax=0 \
  nice -n 15 blender -b -t "$threads" -P "$script" -- "$@"
