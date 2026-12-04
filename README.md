# Altamont theme dotfiles

A calm Hyprland + Quickshell rice for an AMD desktop on CachyOS (Arch), built around a **living pixel-art
wallpaper of Altamont Pass**: wind turbines on gold-and-green hills, Highway 205 traffic, oaks and a power
line. The wallpaper follows the real sun, the season and the local weather, and changes between loops with
an art-pixel dissolve instead of a cut.

- Day/night palette that blends at twilight: **cream** by day, **forest** at night, pushed to Hyprland,
  Quickshell, GTK, Qt, kitty and RGB lighting.
- Quickshell shell: bar and taskbar, Super-tap launcher, notifications, quick settings, OSD, and a home tile
  (Super+H) with weather, a stock watchlist and system health.
- Window behaviour: 1 px hairline borders, calm animations, float rules for video and games, one-key
  float/anchor toggle, layout reset.
- Update-proof by design: hardware is found by name or PCI id, never `cardN`/`hwmonN`; Python tools pin
  uv-managed interpreters; `rice-doctor` checks for post-update breakage at login.

## Layout

| Path | What |
|---|---|
| `hypr/` | Hyprland config (Lua format), hypridle, hyprlock |
| `quickshell/rice/` | the shell (QML), shaders, wallpaper player |
| `theme/` | palette (`palette.toml`) and the day/night engine (`rice-theme`, uv project) |
| `data/` | weather (Open-Meteo) and watchlist prices (yfinance) for the home tile (`rice-data`, uv project) |
| `wallpaper/blender/` | the procedural Altamont scene (Blender, headless) + pixel pass, `render.sh`, `encode.sh` |
| `bin/` | helper scripts (wallpaper state/build, doctor, screenshot, controller pairing, lighting) |
| `systemd/user/` | user services and timers |
| `config/`, `fontconfig/`, `system/` | GTK/Qt/kitty, fonts, udev and Bluetooth snippets |
| `hardware/` | notes on cooler, RGB and controller support |
| `checks/` | verification scripts: PASS/FAIL per line, exit status = failures |

## Setup (outline)

Expects the repo at `~/dotfiles`. Needs Hyprland (Lua config), Quickshell, Qt 6 multimedia, uv, Blender 5,
ffmpeg; optional: OpenRGB, trcc (Thermalright cooler display).

1. Link `hypr/` to `~/.config/hypr`, `quickshell/` to `~/.config/quickshell`, `fontconfig/` to
   `~/.config/fontconfig`, the scripts in `bin/` into `~/.local/bin`, and the units in `systemd/user/` into
   `~/.config/systemd/user/`; then `systemctl --user daemon-reload` and enable `rice-shell`, the
   `rice-theme`, `rice-data-*` and `rice-wallpaper-build` timers.
2. `uv sync` in `theme/` and in `data/`.
3. Set your place in `theme/palette.toml` under `[location]` (name, lat, lon, tz). It drives the
   day/night switch, the wallpaper's sun and the weather. The default is Altamont Pass itself.
4. Optional watchlist: `~/.config/rice/watchlist.txt`, one `$TICKER|PRICE|SHARES` per line (kept outside the repo).
5. Wallpaper loops render in the background (`rice-wallpaper-build.timer`, about 5 minutes per clip, capped at
   7 GB RAM and low priority); a stand-in wallpaper shows until the first clip exists.
6. Run `bash checks/*.sh` to verify.

Monitor names are matched by description in `hypr/config/variables.lua`; set yours there. A vertical
second monitor is pre-written (commented) in `monitors.lua` and `workspaces.lua`.

The stock tile only shows prices and changes. It never gives buy, sell or hold advice.
