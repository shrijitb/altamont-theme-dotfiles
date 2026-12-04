"""Load palette.toml into typed colours."""

from __future__ import annotations

import re
import tomllib
from dataclasses import dataclass
from pathlib import Path

REQUIRED_TOKENS = frozenset(
    {
        "base",
        "surface",
        "glass",
        "text",
        "text_muted",
        "accent",
        "accent_deep",
        "sage",
        "ochre",
        "danger",
        "hairline",
        "highlight",
        "on_highlight",
        "backdrop",
    }
)

_HEX = re.compile(r"^#([0-9a-fA-F]{6})([0-9a-fA-F]{2})?$")
_RGBA = re.compile(r"^rgba?\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*(?:,\s*([0-9.]+)\s*)?\)$")


@dataclass(frozen=True)
class Color:
    r: int
    g: int
    b: int
    a: float = 1.0

    @classmethod
    def parse(cls, text: str) -> Color:
        s = text.strip()
        if m := _HEX.match(s):
            v = m.group(1)
            alpha = int(m.group(2), 16) / 255 if m.group(2) else 1.0
            return cls(int(v[0:2], 16), int(v[2:4], 16), int(v[4:6], 16), alpha)
        if m := _RGBA.match(s):
            r, g, b = (int(m.group(i)) for i in (1, 2, 3))
            alpha = float(m.group(4)) if m.group(4) is not None else 1.0
            if not all(0 <= c <= 255 for c in (r, g, b)) or not 0 <= alpha <= 1:
                raise ValueError(f"colour out of range: {text!r}")
            return cls(r, g, b, alpha)
        raise ValueError(f"not a colour: {text!r}")

    @property
    def a8(self) -> int:
        return round(self.a * 255)

    def hex(self) -> str:
        return f"#{self.r:02x}{self.g:02x}{self.b:02x}"

    def hex8(self) -> str:
        return self.hex() if self.a8 == 255 else f"{self.hex()}{self.a8:02x}"

    def hypr(self) -> str:
        return f"rgba({self.r:02x}{self.g:02x}{self.b:02x}{self.a8:02x})"

    def qt(self) -> str:
        return f"#{self.a8:02x}{self.r:02x}{self.g:02x}{self.b:02x}"

    def css(self) -> str:
        if self.a8 == 255:
            return self.hex()
        return f"rgba({self.r}, {self.g}, {self.b}, {round(self.a, 3)})"

    def rgb_csv(self) -> str:
        return f"{self.r}, {self.g}, {self.b}"

    def with_alpha(self, a: float) -> Color:
        return Color(self.r, self.g, self.b, a)

    def mix_oklab(self, other: Color, t: float) -> Color:
        """Perceptual blend (used for day/night): stays colourful instead of going grey."""
        return _mix_oklab(self, other, t)

    def mix(self, other: Color, t: float) -> Color:
        """Linear blend: t=0 gives self, t=1 gives other."""

        def lerp(x: float, y: float) -> float:
            return x + (y - x) * t

        return Color(
            round(lerp(self.r, other.r)),
            round(lerp(self.g, other.g)),
            round(lerp(self.b, other.b)),
            round(lerp(self.a, other.a), 4),
        )


def _to_linear(c: float) -> float:
    s = c / 255
    return s / 12.92 if s <= 0.04045 else ((s + 0.055) / 1.055) ** 2.4


def _to_srgb8(c: float) -> int:
    c = max(0.0, min(1.0, c))
    s = c * 12.92 if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055
    return round(max(0.0, min(1.0, s)) * 255)


def to_oklab(c: Color) -> tuple[float, float, float]:
    """sRGB colour -> OKLab (L, a, b). Perceptually uniform: equal steps look equal."""
    r, g, b = _to_linear(c.r), _to_linear(c.g), _to_linear(c.b)
    lc = (0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b) ** (1 / 3)
    mc = (0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b) ** (1 / 3)
    sc = (0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b) ** (1 / 3)
    return (
        0.2104542553 * lc + 0.7936177850 * mc - 0.0040720468 * sc,
        1.9779984951 * lc - 2.4285922050 * mc + 0.4505937099 * sc,
        0.0259040371 * lc + 0.7827717662 * mc - 0.8086757660 * sc,
    )


def from_oklab(lab: tuple[float, float, float], alpha: float = 1.0) -> Color:
    L, a, b = lab
    lc = (L + 0.3963377774 * a + 0.2158037573 * b) ** 3
    mc = (L - 0.1055613458 * a - 0.0638541728 * b) ** 3
    sc = (L - 0.0894841775 * a - 1.2914855480 * b) ** 3
    return Color(
        _to_srgb8(4.0767416621 * lc - 3.3077115913 * mc + 0.2309699292 * sc),
        _to_srgb8(-1.2684380046 * lc + 2.6097574011 * mc - 0.3413193965 * sc),
        _to_srgb8(-0.0041960863 * lc - 0.7034186147 * mc + 1.7076147010 * sc),
        alpha,
    )


def _mix_oklab(a: Color, b: Color, t: float) -> Color:
    if t <= 0:
        return a
    if t >= 1:
        return b
    la, lb = to_oklab(a), to_oklab(b)
    lab = (
        la[0] + (lb[0] - la[0]) * t,
        la[1] + (lb[1] - la[1]) * t,
        la[2] + (lb[2] - la[2]) * t,
    )
    return from_oklab(lab, round(a.a + (b.a - a.a) * t, 4))


@dataclass(frozen=True)
class Mode:
    colors: dict[str, Color]
    ansi: tuple[Color, ...]


@dataclass(frozen=True)
class Location:
    lat: float
    lon: float
    tz: str


@dataclass(frozen=True)
class Theme:
    day: Mode
    night: Mode
    fonts: dict[str, str | int]
    location: Location
    twilight_low: float
    twilight_high: float


def _mode(table: dict[str, object], name: str) -> Mode:
    ansi_raw = table.get("ansi")
    if not isinstance(ansi_raw, list) or len(ansi_raw) != 16:
        raise ValueError(f"[{name}] needs exactly 16 ansi colours")
    colors = {k: Color.parse(str(v)) for k, v in table.items() if k != "ansi"}
    missing = REQUIRED_TOKENS - set(colors)
    if missing:
        raise ValueError(f"[{name}] missing tokens: {sorted(missing)}")
    return Mode(colors, tuple(Color.parse(str(c)) for c in ansi_raw))


def load(path: Path) -> Theme:
    data = tomllib.loads(path.read_text())
    day, night = _mode(data["day"], "day"), _mode(data["night"], "night")
    if set(day.colors) != set(night.colors):
        raise ValueError("day and night must define the same tokens")
    loc = data["location"]
    blend = data["blend"]
    return Theme(
        day=day,
        night=night,
        fonts=dict(data["fonts"]),
        location=Location(float(loc["lat"]), float(loc["lon"]), str(loc["tz"])),
        twilight_low=float(blend["twilight_low"]),
        twilight_high=float(blend["twilight_high"]),
    )
