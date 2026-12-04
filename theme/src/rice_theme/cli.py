"""rice-theme: status / apply / set."""

from __future__ import annotations

import argparse
import glob
import os
import shutil
import subprocess
import sys
from datetime import datetime, timedelta
from pathlib import Path
from zoneinfo import ZoneInfo

from .blend import daylight, mix_modes, mode_for
from .palette import Theme, load
from .render import TARGETS, render_all, write_changed
from .solar import sun_position, sun_times

DEFAULT_PALETTE = Path(__file__).resolve().parents[2] / "palette.toml"
OVERRIDE_REL = ".local/state/rice/override"
OVERRIDES = ("day", "night", "auto")


def _fmt(dt: datetime) -> str:
    return f"{dt:%-I:%M %p}"


def _now(theme: Theme, at: str | None) -> datetime:
    tz = ZoneInfo(theme.location.tz)
    if at is None:
        return datetime.now(tz)
    when = datetime.fromisoformat(at)
    return when if when.tzinfo else when.replace(tzinfo=tz)


def _override(root: Path) -> str:
    path = root / OVERRIDE_REL
    value = path.read_text().strip() if path.exists() else "auto"
    return value if value in OVERRIDES else "auto"


def _next_event(theme: Theme, now: datetime) -> tuple[str, datetime] | None:
    loc = theme.location
    tz = ZoneInfo(loc.tz)
    local = now.astimezone(tz)
    for offset in (0, 1):
        times = sun_times((local + timedelta(days=offset)).date(), loc.lat, loc.lon, tz)
        if times is None:
            continue
        for name, at in zip(("sunrise", "sunset"), times, strict=True):
            if at > local:
                return name, at
    return None


def _compute(theme: Theme, now: datetime, root: Path) -> tuple[float, float, str]:
    elevation, _ = sun_position(now, theme.location.lat, theme.location.lon)
    override = _override(root)
    if override == "day":
        t = 1.0
    elif override == "night":
        t = 0.0
    else:
        t = daylight(elevation, theme.twilight_low, theme.twilight_high)
    return t, elevation, override


def cmd_status(args: argparse.Namespace) -> int:
    theme = load(args.palette)
    now = _now(theme, args.at)
    t, elevation, override = _compute(theme, now, args.root)
    print(f"time: {_fmt(now)}")
    print(f"mode: {mode_for(t)}  (blend t={t:.2f}, sun {elevation:+.1f} deg, override={override})")
    nxt = _next_event(theme, now)
    if nxt:
        print(f"next: {nxt[0]} at {_fmt(nxt[1])}")
    return 0


def _hyprctl() -> list[str] | None:
    exe = shutil.which("hyprctl")
    if exe is None:
        return None
    if os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        return [exe]
    runtime = os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}")
    return [exe, "-i", "0"] if glob.glob(f"{runtime}/hypr/*/.socket.sock") else None


def hypr_eval_code(palette_lua: str) -> str:
    """Wrap the generated palette so hyprctl never reads its leading `--` comment as a flag."""
    return f"do\n{palette_lua}\nrice_apply()\nend\n"


def _run(cmd: list[str]) -> None:
    try:
        subprocess.run(cmd, check=False, capture_output=True, timeout=10)
    except (OSError, subprocess.TimeoutExpired) as exc:
        print(f"hook failed: {cmd[0]}: {exc}", file=sys.stderr)


def _hooks(changed: list[str], rendered: dict[str, str], mode: str, theme: Theme) -> None:
    if "hyprland" in changed and (hc := _hyprctl()):
        _run([*hc, "eval", hypr_eval_code(rendered["hyprland"])])
    if "gtk4" in changed and shutil.which("gsettings"):
        light = mode == "day"
        iface = "org.gnome.desktop.interface"
        scheme = "prefer-light" if light else "prefer-dark"
        gtk_theme = "adw-gtk3" if light else "adw-gtk3-dark"
        _run(["gsettings", "set", iface, "color-scheme", scheme])
        _run(["gsettings", "set", iface, "gtk-theme", gtk_theme])
        f = theme.fonts
        _run(["gsettings", "set", iface, "font-name", f"{f['ui']} {f['ui_size']}"])
        _run(["gsettings", "set", iface, "monospace-font-name", f"{f['mono']} {f['mono_size']}"])
    if "kitty" in changed and (kitten := shutil.which("kitten")):
        runtime = os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}")
        theme_file = str(Path.home() / TARGETS["kitty"])
        for sock in glob.glob(f"{runtime}/kitty-rice-*"):
            _run([kitten, "@", "--to", f"unix:{sock}", "set-colors", "-a", "-c", theme_file])


def cmd_apply(args: argparse.Namespace) -> int:
    theme = load(args.palette)
    now = _now(theme, args.at)
    t, _, override = _compute(theme, now, args.root)
    nxt = _next_event(theme, now)
    info = {
        "override": override,
        "next_event": nxt[0] if nxt else "",
        "next_at": _fmt(nxt[1]) if nxt else "",
    }
    rendered = render_all(theme, mix_modes(theme.night, theme.day, t), t=t, info=info)
    changed = write_changed(rendered, args.root)
    if changed and not args.no_hooks:
        _hooks(changed, rendered, mode_for(t), theme)
    if args.verbose or changed:
        print(f"{mode_for(t)} t={t:.3f} changed: {', '.join(changed) or 'nothing'}")
    return 0


def cmd_set(args: argparse.Namespace) -> int:
    path = args.root / OVERRIDE_REL
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(args.value + "\n")
    print(f"override: {args.value}")
    return 0


def main(argv: list[str] | None = None) -> int:
    common = argparse.ArgumentParser(add_help=False)
    common.add_argument("--palette", type=Path, default=DEFAULT_PALETTE)
    common.add_argument("--root", type=Path, default=Path.home(), help="home dir to write into")
    common.add_argument("--no-hooks", action="store_true", help="write files only, no live reload")

    p = argparse.ArgumentParser(prog="rice-theme", description=__doc__)
    sub = p.add_subparsers(dest="cmd", required=True)
    st = sub.add_parser("status", parents=[common], help="show mode and next sunrise/sunset")
    st.add_argument("--at", help="ISO time to simulate")
    st.set_defaults(func=cmd_status)
    ap = sub.add_parser("apply", parents=[common], help="render and apply the current palette")
    ap.add_argument("--at", help="ISO time to simulate")
    ap.add_argument("-v", "--verbose", action="store_true")
    ap.set_defaults(func=cmd_apply)
    se = sub.add_parser("set", parents=[common], help="override: day, night or auto")
    se.add_argument("value", choices=OVERRIDES)
    se.set_defaults(func=cmd_set)

    args = p.parse_args(argv)
    result: int = args.func(args)
    return result


if __name__ == "__main__":
    raise SystemExit(main())
