"""WCAG 2.x contrast helpers."""

from __future__ import annotations

from .palette import Color


def _channel(c: int) -> float:
    s = c / 255
    return s / 12.92 if s <= 0.04045 else ((s + 0.055) / 1.055) ** 2.4


def luminance(c: Color) -> float:
    return 0.2126 * _channel(c.r) + 0.7152 * _channel(c.g) + 0.0722 * _channel(c.b)


def composite(fg: Color, bg: Color) -> Color:
    """Paint a translucent `fg` over an opaque `bg`."""
    return bg.with_alpha(1.0).mix(fg.with_alpha(1.0), fg.a)


def contrast_ratio(a: Color, b: Color) -> float:
    la, lb = sorted((luminance(a), luminance(b)), reverse=True)
    return (la + 0.05) / (lb + 0.05)
