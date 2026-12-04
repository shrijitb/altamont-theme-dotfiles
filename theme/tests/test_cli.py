import json
from pathlib import Path

import pytest

from rice_theme.cli import main
from rice_theme.render import TARGETS

NOON = "2026-06-21T12:00:00-07:00"
MIDNIGHT = "2026-06-21T23:59:00-07:00"


def _run(args: list[str], tmp_path: Path) -> int:
    return main([*args, "--root", str(tmp_path), "--no-hooks"])


def test_status_uses_12_hour_times(tmp_path: Path, capsys: pytest.CaptureFixture[str]) -> None:
    assert _run(["status", "--at", NOON], tmp_path) == 0
    out = capsys.readouterr().out
    assert "mode: day" in out
    assert "PM" in out


def test_apply_writes_and_reports(tmp_path: Path) -> None:
    assert _run(["apply", "--at", MIDNIGHT], tmp_path) == 0
    state = json.loads((tmp_path / TARGETS["state"]).read_text())
    assert state["mode"] == "night"
    assert state["t"] == 0.0


def test_override_beats_the_sun(tmp_path: Path) -> None:
    assert _run(["set", "night"], tmp_path) == 0
    assert _run(["apply", "--at", NOON], tmp_path) == 0
    assert json.loads((tmp_path / TARGETS["state"]).read_text())["mode"] == "night"
    assert _run(["set", "auto"], tmp_path) == 0
    assert _run(["apply", "--at", NOON], tmp_path) == 0
    assert json.loads((tmp_path / TARGETS["state"]).read_text())["mode"] == "day"


def test_set_rejects_unknown(tmp_path: Path) -> None:
    with pytest.raises(SystemExit):
        _run(["set", "dusk"], tmp_path)


def test_hypr_eval_code_is_not_mistaken_for_a_flag() -> None:
    from rice_theme.cli import hypr_eval_code

    code = hypr_eval_code("-- generated header\nRICE = {}\nfunction rice_apply() end\n")
    assert not code.lstrip().startswith("-")
    assert code.rstrip().endswith("end")
    assert "rice_apply()" in code
