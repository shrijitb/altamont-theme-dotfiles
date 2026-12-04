import json
from pathlib import Path

from rice_theme.blend import mix_modes
from rice_theme.palette import Theme
from rice_theme.render import TARGETS, render_all, write_changed


def _render(theme: Theme, t: float) -> dict[str, str]:
    blended = mix_modes(theme.night, theme.day, t)
    return render_all(theme, blended, t=t, info={"next_event": "sunset", "next_at": "4:52 PM"})


def test_renders_every_target(theme: Theme) -> None:
    out = _render(theme, 1.0)
    assert set(out) == set(TARGETS)


def test_day_and_night_values_land_in_files(theme: Theme) -> None:
    day, night = _render(theme, 1.0), _render(theme, 0.0)
    assert "#f3eedf" in day["gtk4"].lower()
    assert "#1b2118" in night["gtk4"].lower()
    assert "rgba(" in day["hyprland"]
    assert "Figtree" in day["gtk4"]


def test_qt_scheme_has_21_roles(theme: Theme) -> None:
    for line in _render(theme, 1.0)["qt6ct"].splitlines():
        if "_colors=" in line:
            assert len(line.split("=", 1)[1].split(",")) == 21


def test_kitty_has_16_colours(theme: Theme) -> None:
    text = _render(theme, 0.0)["kitty"]
    for i in range(16):
        assert f"color{i} " in text


def test_btop_has_core_keys(theme: Theme) -> None:
    text = _render(theme, 0.0)["btop"]
    for key in ("main_bg", "main_fg", "hi_fg", "selected_bg", "cpu_start", "proc_box"):
        assert f"theme[{key}]" in text


def test_state_json(theme: Theme) -> None:
    data = json.loads(_render(theme, 0.25)["state"])
    assert data["t"] == 0.25
    assert data["mode"] == "night"
    assert set(data["current"]) == set(data["day"]) == set(data["night"])
    assert data["fonts"]["ui"] == "Figtree"


def test_discrete_targets_follow_mode_not_blend(theme: Theme) -> None:
    # GTK cannot fade: at t=0.4 it must still be fully night
    assert "#1b2118" in _render(theme, 0.4)["gtk4"].lower()


def test_write_changed_is_idempotent(theme: Theme, tmp_path: Path) -> None:
    out = _render(theme, 1.0)
    first = write_changed(out, tmp_path)
    second = write_changed(out, tmp_path)
    assert set(first) == set(TARGETS)
    assert second == []
    assert (tmp_path / TARGETS["kitty"]).exists()


def test_hyprlock_is_themed_and_12_hour(theme: Theme) -> None:
    day, night = _render(theme, 1.0), _render(theme, 0.0)
    assert "hyprlock" in TARGETS
    assert "%-I:%M %p" in day["hyprlock"]  # 12-hour clock
    assert "Nunito" in day["hyprlock"] and "Figtree" in day["hyprlock"]
    assert day["hyprlock"] != night["hyprlock"]  # follows the mode
    assert "rgba(" in night["hyprlock"]
