#!/usr/bin/env bash
# Encode a rendered loop (f0000.png ... from `altamont.py --frames N --outdir DIR`) into:
#   DIR/loop-native.mkv   lossless AV1 at 2x the art-pixel grid (e.g. 1024x576), 4:2:0. At 2x every art pixel is a
#                         2x2 block, so 4:2:0 chroma lines up with art pixels exactly (no colour bleed). AV1 because
#                         its lossless mode is in the Main profile the GPU decodes (VA-API); lossless H.264 needs
#                         High 4:4:4 Predictive, which it can't, so playback fell back to the CPU.
#                         The shell upscales with nearest-neighbour.
#   DIR/preview.mp4       full resolution, 4:2:0, for sharing/phones.
# usage: encode.sh DIR [fps=12] [pixel=5] [--native-only]
set -euo pipefail
dir=$1; fps=${2:-12}; px=${3:-5}
nice -n 15 ffmpeg -v error -y -framerate "$fps" -i "$dir/f%04d.png" \
  -vf "scale=2*iw/$px:2*ih/$px:flags=neighbor" -c:v libsvtav1 -svtav1-params lossless=1 -preset 6 -pix_fmt yuv420p \
  "$dir/loop-native.mkv"
[ "${4:-}" = "--native-only" ] && { ls -la "$dir/loop-native.mkv"; exit 0; }
nice -n 15 ffmpeg -v error -y -framerate "$fps" -i "$dir/f%04d.png" \
  -c:v libx264 -crf 16 -preset slow -tune animation -pix_fmt yuv420p -movflags +faststart \
  "$dir/preview.mp4"
ls -la "$dir/loop-native.mkv" "$dir/preview.mp4"
