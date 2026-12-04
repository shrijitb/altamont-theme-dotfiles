# Step 7 install (run in order, after reviewing bin/ and systemd/)

## 1. OpenRGB + LACT
1. `sudo pacman -S --needed openrgb lact`
2. `pacman -Ql openrgb | grep udev` (packaged uaccess rules exist)
3. `sudo udevadm control --reload-rules && sudo udevadm trigger`
4. Verify: `getfacl /dev/hidraw6` lists you; `openrgb --list-devices` shows ASUS Aura Motherboard and
   Razer Lancehead; `openrgb --help | grep -i server` (if no `--server-host`, drop it from openrgb-server.service).
5. If device names differ, edit `OPENRGB_TARGETS` in `bin/lighting-sync`. Resize ARGB zones in the GUI.

## 2. Thermalright cooler (trcc-linux)
1. Download `trcc-linux-*-any.pkg.tar.zst` from
   https://github.com/Lexonight1/thermalright-trcc-linux/releases and inspect with `pacman -Qip <file>`.
2. `sudo pacman -U ./trcc-linux-*-any.pkg.tar.zst`
3. `trcc system setup` (installs /etc/udev/rules.d/70-trcc-*.rules; asks for sudo)
4. Reboot (internal header, can't replug).
5. Verify: `getfacl /dev/hidraw8`; `trcc detect`; `trcc led snapshot 0416:8001`;
   `trcc led temp-source 0416:8001 cpu; trcc led mode 0416:8001 static; trcc led color 0416:8001 "#2f4a2b"`.
6. On failure: `trcc report`, file upstream.

## 3. GPU fan curve (LACT) — optional, taints kernel
1. `sudoedit /etc/default/limine`: append `amdgpu.ppfeaturemask=0xfff7ffff` to `KERNEL_CMDLINE[default]`.
2. `sudo limine-update` (check with `pacman -Qo limine-update`), reboot.
3. Verify: `cat /sys/module/amdgpu/parameters/ppfeaturemask` = 0xfff7ffff;
   `ls /sys/class/drm/card1/device/gpu_od/fan_ctrl` exists.
4. `sudo systemctl enable --now lactd`; set the quiet curve in `lact gui`.

## 4. Scripts and user units (no sudo)
1. Link `bin/lighting-sync`, `bin/cooler-temp` into `~/.local/bin/` and the user units into
   `~/.config/systemd/user/`; `systemctl --user daemon-reload`.
2. Test: `lighting-sync --dry-run`, `lighting-sync --force`, `cooler-temp --once`.
3. `systemctl --user enable --now openrgb-server.service cooler-temp.service lighting-sync.path`
4. Verify with `journalctl --user -u cooler-temp -n 50`, `lighting-sync --off`, `lighting-sync --color '#ff0000'`.

## 5. Optional
- Resume re-apply: system unit `systemd/lighting-sync-resume.service` (edit user/UID first), or a
  hypridle `after_sleep_cmd` instead (no root).
- Cooler before login: `sudo loginctl enable-linger $USER`.
- Keyboard web driver access:
  `SUBSYSTEM=="hidraw", ATTRS{idVendor}=="3151", ATTRS{idProduct}=="5054", TAG+="uaccess"` in
  /etc/udev/rules.d/70-epomaker-he75.rules. Set colour once; don't flash firmware.
- Do NOT: join `i2c`, use OpenRGB builds with ASRock GPU patches, or run another cooler tool alongside trcc.
