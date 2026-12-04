from pathlib import Path

import pytest

from rice_theme.palette import Theme, load

PALETTE = Path(__file__).resolve().parents[1] / "palette.toml"


@pytest.fixture(scope="session")
def theme() -> Theme:
    return load(PALETTE)
