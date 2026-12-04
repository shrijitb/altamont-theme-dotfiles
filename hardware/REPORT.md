# Step 7: lighting and cooler display — hardware report

Probed 2026-11-30 (kernel 7.3.6-3-cachyos), read-only. Nothing installed or applied; nothing tested on hardware yet.
Key IDs re-verified independently: hidraw8 = 0416:8001, hidraw6 = 0b05:19af, GPU subsystem 1849:5408,
amdgpu ppfeaturemask 0xfff7bfff (overdrive off).

| Device | ID | Tool | Status |
|---|---|---|---|
| Thermalright digital cooler | 0416:8001 (`/dev/hidraw8`) | trcc-linux | Likely |
| ASUS B650E Aura | 0b05:19af (`/dev/hidraw6`) | OpenRGB | Supported |
| Razer Lancehead TE | 1532:0060 | OpenRGB (or OpenRazer) | Supported |
| ASRock RX 9060 XT RGB bar | 1002:7590 sub 1849:5408 | none | Unsupported |
| ASRock RX 9060 XT fan | same | LACT | Supported (needs kernel param) |
| Epomaker HE75 V2 | 3151:5054 | none | Unsupported |

## Cooler (0416:8001)
- Vendor-page HID, 64-byte in/out reports, no report ID: the host-driven pipe used by Thermalright
  "Digital" segment-display coolers. The display is blank because the cooler has no logic of its own;
  on Windows the TRCC app streams data to it.
- trcc-linux (Lexonight1, GPL-3.0) lists 0416:8001 "HID LED" for AX120, PA120, Peerless Assassin 120
  Digital, Assassin X 120R, Phantom Spirit 120 Digital EVO, HR10 Pro Digital, etc. Model is detected by
  a handshake (a device write), so the exact model is still unknown. Issue #175 (dark display) fixed in 9.7.x.
  https://github.com/Lexonight1/thermalright-trcc-linux
- Fallback: MathieuxHugo/digital_thermal_right_lcd (its udev rule is world-writable, avoid).
- OpenRGB/liquidctl: no support.
- Needs: upstream trcc release package, `trcc system setup` (udev rules), reboot. Per-user daemon.
- Risks: reverse-engineered protocol; handshake answers once per power cycle, so never run two tools on
  it; do not let trcc's RGB modules drive the Aura controller that OpenRGB owns.

## ASUS Aura (0b05:19af)
- OpenRGB `AsusAuraUSBControllerDetect.cpp`: `AURA_MOTHERBOARD_3_PID 0x19AF`, usage page 0xFF72 / 0xA1:
  exact match to this device's descriptor.
- Needs openrgb + its packaged udev rules; no group. Resize ARGB header zones in the GUI.
- Board may revert to rainbow after power loss/suspend (resume re-apply unit covers this).
- You already have ACL access to amdgpu i2c buses /dev/i2c-4..14 (ddcutil rule). Do not join `i2c`.

## Razer Lancehead TE (1532:0060)
- In both OpenRazer and OpenRGB device lists. Recommend OpenRGB (userspace, no DKMS/plugdev/reboot).
  Never run both on the mouse.

## RX 9060 XT RGB bar
- No ASRock RDNA4 GPU controller in OpenRGB releases. Only an unmerged MR (#5225) tested on a 9070 XT.
  ASRock's own fix for dead RGB is a Windows flasher.
- Do not experiment with i2c writes (risk to RGB MCU / monitor EEPROM).
- Check the card manual for an ARGB-sync cable/switch to the motherboard; if present, Aura drives it.

## RX 9060 XT fan (LACT)
- Overdrive bit 0x4000 currently off. Needs `amdgpu.ppfeaturemask=0xfff7ffff` and `lactd`.
- Enabling overdrive taints the kernel. Suggested quiet curve (junction): zero-RPM stop 50C;
  50C 25%, 65C 35%, 75C 50%, 85C 75%, 95C 100%.

## Epomaker HE75 V2 (3151:5054)
- Royuan vendor protocol (not QMK/VIA). OpenRGB knows Royuan PIDs 0x4003/4010/4011/4015/5029, not 0x5054.
- Recommendation: set a static olive colour once (Fn keys or Epomaker web driver); it is stored on the
  keyboard. lighting-sync excludes it. Avoid the vendor firmware updater.

## Drafted (not installed) — `~/dotfiles/hardware/`
- `bin/lighting-sync`: reads palette.json; night = accent (mobo, mouse) + accent_deep (cooler); day =
  warm white toward ochre. Changes only on mode flip; `--off`, `--dry-run`, `--force`, `--color`.
  Dry-run output in `sample/dry-run-output.txt`.
- `bin/cooler-temp`: supervises trcc to feed k10temp Tctl (read 43.5C in a test).
- `systemd/`: lighting-sync .service/.path, cooler-temp, openrgb-server (user); resume unit (system).

## Unknown
Exact cooler model; GPU SKU for 1849:5408; AUR PKGBUILD (bot-check page); OpenRGB device names here;
whether OpenRGB 1.1 has `--server-host`; whether `trcc daemon` stays in the foreground.

## Result (2026-12-01, installed)
| Device | How | State |
|---|---|---|
| Thermalright cooler display (0416:8001, trcc model_id 3, 30 segments) | trcc 9.12.4 via `uv tool` (uv-managed Python), `trccd.service` (trcc's own unit), udev rule `system/udev/70-thermalright-cooler.rules` | CPU temperature, static theme colour |
| Bluetooth controllers | Quick settings → Pair controller (scan, pair, trust, connect) | in-kernel drivers: hid_playstation, hid_nintendo, hid_microsoft, xpad |

Colours: night `accent_deep` (dark forest green) on every device; day warm cream (warm white + 25 % ochre).
`bin/lighting-sync` runs on day/night flips (`lighting-sync.path`), at login and after sleep
(`lighting-sync-login.service`, hypridle `after_sleep_cmd`). `lighting-sync --off`, `--color '#hex'`,
or a hex in `~/.local/state/rice/lighting-override` for a manual override.

## Unsupported (with reasons)
- **ASUS B650E Aura**: works in OpenRGB, but nothing is plugged into its three ARGB headers and the board
  has no LEDs of its own (user confirmed), so there is nothing to theme.
- **Razer Lancehead Tournament Edition** (1532:0060): OpenRGB 1.1 detects it, reports every change as
  applied (active mode reads back as Static), but the mouse never changes: tested static red, direct,
  "off", by name, by index and through the SDK server, 2026-12-01; no kernel/USB errors. The mouse stays
  white. Remaining option: OpenRazer (`openrazer-daemon` + `openrazer-driver-dkms` from extra), a
  kernel module rebuilt by DKMS on every CachyOS kernel update: not installed without the user's go-ahead.
- **ASRock RX 9060 XT light bar** (1002:7590, subsystem 1849:5408): no controller in OpenRGB 1.1; the only
  attempt is an unmerged change tested on a 9070 XT; a standalone 9060 XT tool found in search no longer
  exists (GitHub 404, checked 2026-12-01). Blind i2c writes risk the RGB MCU or the monitor EEPROM, so
  none are made. Workaround: if the card has an ARGB sync header/switch, cable it to the board and Aura drives it.
- **GPU fan curve**: deliberately not touched (user's choice): no LACT, no ppfeaturemask change.
- **Epomaker HE75 V2** (3151:5054): Royuan protocol, PID not known to OpenRGB. Set dark green once with
  the Fn keys (stored on the keyboard). No firmware flashing.
- **Xbox controllers**: work over Bluetooth with in-kernel hid_microsoft; `xpadneo` (rumble, full mapping)
  is a DKMS module that must rebuild on every CachyOS kernel, so it is not installed.

Superseded drafts (cooler supervisor, OpenRGB server, root resume unit) are kept in `hardware/superseded/`.
