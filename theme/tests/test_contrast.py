import pytest

from rice_theme.contrast import composite, contrast_ratio
from rice_theme.palette import Color, Mode, Theme

AA_TEXT = 4.5
AA_UI = 3.0


def test_known_ratios() -> None:
    assert contrast_ratio(Color.parse("#000000"), Color.parse("#ffffff")) == pytest.approx(21.0)
    assert contrast_ratio(Color.parse("#777777"), Color.parse("#777777")) == pytest.approx(1.0)


def test_composite_alpha() -> None:
    over = composite(Color.parse("rgba(0,0,0,0.5)"), Color.parse("#ffffff"))
    assert over.hex() == "#808080"


def _modes(theme: Theme) -> list[tuple[str, Mode]]:
    return [("day", theme.day), ("night", theme.night)]


def test_text_on_base_and_surface(theme: Theme) -> None:
    for name, m in _modes(theme):
        for bg in ("base", "surface"):
            for fg in ("text", "text_muted"):
                ratio = contrast_ratio(m.colors[fg], m.colors[bg])
                assert ratio >= AA_TEXT, f"{name}: {fg} on {bg} = {ratio:.2f}"


def test_text_on_glass_over_worst_backdrop(theme: Theme) -> None:
    for name, m in _modes(theme):
        glass = composite(m.colors["glass"], m.colors["backdrop"])
        for fg in ("text", "text_muted"):
            ratio = contrast_ratio(m.colors[fg], glass)
            assert ratio >= AA_TEXT, f"{name}: {fg} on glass = {ratio:.2f}"


def test_highlight_pair(theme: Theme) -> None:
    for name, m in _modes(theme):
        ratio = contrast_ratio(m.colors["on_highlight"], m.colors["highlight"])
        assert ratio >= AA_TEXT, f"{name}: on_highlight = {ratio:.2f}"


def test_accent_is_visible_as_ui(theme: Theme) -> None:
    for name, m in _modes(theme):
        ratio = contrast_ratio(m.colors["accent"], m.colors["base"])
        assert ratio >= AA_UI, f"{name}: accent on base = {ratio:.2f}"


def test_terminal_colours_readable(theme: Theme) -> None:
    for name, m in _modes(theme):
        for i in (1, 2, 3, 4, 5, 6, 9, 10, 11, 12, 13, 14):
            ratio = contrast_ratio(m.ansi[i], m.colors["base"])
            assert ratio >= AA_UI, f"{name}: ansi {i} = {ratio:.2f}"
