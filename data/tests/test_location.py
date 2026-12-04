"""[location] in palette.toml drives the weather feed and the home tile's place name."""

from pathlib import Path

import pytest

from rice_data import cli


def test_location_from_palette(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    p = tmp_path / "palette.toml"
    p.write_text('[location]\nname = "Tokyo"\nlat = 35.68\nlon = 139.69\ntz = "Asia/Tokyo"\n')
    monkeypatch.setattr(cli, "PALETTE", p)
    assert cli._location() == ("Tokyo", 35.68, 139.69)


def test_location_falls_back_to_altamont(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(cli, "PALETTE", tmp_path / "missing.toml")
    assert cli._location() == cli.ALTAMONT


def test_stale_weather_keeps_place(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    p = tmp_path / "palette.toml"
    p.write_text('[location]\nname = "Here"\nlat = 1\nlon = 2\ntz = "UTC"\n')
    monkeypatch.setattr(cli, "PALETTE", p)
    monkeypatch.setattr(cli, "CACHE", tmp_path)

    def boom(lat: float, lon: float) -> dict[str, object]:
        raise OSError("offline")

    monkeypatch.setattr(cli.weather, "fetch", boom)
    cli.run_weather()
    import json

    data = json.loads((tmp_path / "weather.json").read_text())
    assert data["place"] == "Here" and data["stale"] is True
