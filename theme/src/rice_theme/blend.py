"""Sun elevation -> daylight factor -> blended palette."""

from __future__ import annotations

from typing import Literal

from .palette import Mode

ModeName = Literal["day", "night"]


def daylight(elevation: float, low: float, high: float) -> float:
    """0 at/below `low` degrees, 1 at/above `high`, smoothstep in between."""
    if elevation <= low:
        return 0.0
    if elevation >= high:
        return 1.0
    x = (elevation - low) / (high - low)
    return x * x * (3 - 2 * x)


def mix_modes(night: Mode, day: Mode, t: float) -> Mode:
    colors = {k: night.colors[k].mix_oklab(day.colors[k], t) for k in night.colors}
    ansi = tuple(n.mix_oklab(d, t) for n, d in zip(night.ansi, day.ansi, strict=True))
    return Mode(colors, ansi)


def mode_for(t: float) -> ModeName:
    """Discrete consumers (GTK, Qt, kitty, btop) flip at the midpoint, i.e. ~sunrise/sunset."""
    return "day" if t >= 0.5 else "night"
