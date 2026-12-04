import pytest

from rice_theme.blend import daylight, mix_modes, mode_for
from rice_theme.palette import Color, Theme


def test_daylight_clamps_and_centres() -> None:
    assert daylight(-30, -6, 6) == 0.0
    assert daylight(45, -6, 6) == 1.0
    assert daylight(0, -6, 6) == pytest.approx(0.5)


def test_daylight_is_monotonic() -> None:
    values = [daylight(e / 10, -6, 6) for e in range(-80, 81)]
    assert values == sorted(values)


def test_mix_modes_endpoints(theme: Theme) -> None:
    night = mix_modes(theme.night, theme.day, 0.0)
    day = mix_modes(theme.night, theme.day, 1.0)
    assert night.colors["base"] == theme.night.colors["base"]
    assert day.colors["base"] == theme.day.colors["base"]
    assert day.ansi == theme.day.ansi


def test_mode_for_threshold() -> None:
    assert mode_for(0.49) == "night"
    assert mode_for(0.5) == "day"


def _chroma(c: Color) -> float:
    from rice_theme.palette import to_oklab

    _, a, b = to_oklab(c)
    return float((a * a + b * b) ** 0.5)


def test_dawn_blend_keeps_colour_instead_of_going_grey(theme: Theme) -> None:
    # Halfway between forest night and cream day must not wash out to grey:
    # blending in OKLab keeps at least as much chroma as the duller endpoint.
    for token in ("base", "wall_sky_mid", "wall_horizon"):
        night, day = theme.night.colors[token], theme.day.colors[token]
        mid = mix_modes(theme.night, theme.day, 0.5).colors[token]
        assert _chroma(mid) >= 0.9 * min(_chroma(night), _chroma(day)), token


def test_perceptual_mix_endpoints() -> None:
    a, b = Color.parse("#1b2118"), Color.parse("#f3eedf")
    assert a.mix_oklab(b, 0.0) == a
    assert a.mix_oklab(b, 1.0) == b
