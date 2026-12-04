import pytest

from rice_theme.palette import REQUIRED_TOKENS, Color, Theme


def test_parse_hex_and_rgba() -> None:
    c = Color.parse("#F3EEDF")
    assert (c.r, c.g, c.b, c.a) == (0xF3, 0xEE, 0xDF, 1.0)
    g = Color.parse("rgba(250,246,234,0.55)")
    assert (g.r, g.g, g.b) == (250, 246, 234)
    assert g.a == pytest.approx(0.55)


def test_parse_rejects_garbage() -> None:
    with pytest.raises(ValueError):
        Color.parse("olive")


def test_formats() -> None:
    c = Color.parse("rgba(250,246,234,0.5)")
    assert c.hex() == "#faf6ea"
    assert c.hypr() == "rgba(faf6ea80)"
    assert c.qt() == "#80faf6ea"
    assert c.rgb_csv() == "250, 246, 234"


def test_mix_endpoints_and_midpoint() -> None:
    a, b = Color.parse("#000000"), Color.parse("#ffffff")
    assert a.mix(b, 0.0) == a
    assert a.mix(b, 1.0) == b
    assert a.mix(b, 0.5).hex() == "#808080"


def test_both_modes_define_every_token(theme: Theme) -> None:
    for mode in (theme.day, theme.night):
        assert REQUIRED_TOKENS <= set(mode.colors)
        assert len(mode.ansi) == 16
    assert set(theme.day.colors) == set(theme.night.colors)


def test_location_and_fonts(theme: Theme) -> None:
    assert theme.location.tz == "America/Los_Angeles"
    assert theme.fonts["ui"] == "Figtree"
    assert theme.fonts["mono"] == "JetBrainsMono Nerd Font"
    assert theme.twilight_low < theme.twilight_high
