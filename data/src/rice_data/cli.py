"""rice-data ticker [--force] | rice-data weather | rice-data import [CSV] [--force]

Writes JSON caches under ~/.cache/rice/ for the shell. A failed fetch never deletes data: the
previous cache is kept and marked stale. Invalid watchlist lines raise one desktop notification
each, on save (the path unit runs `ticker --force`) or whenever the set of problems changes.
"""

from __future__ import annotations

import argparse
import fcntl
import json
import os
import subprocess
import sys
import tempfile
import tomllib
from datetime import UTC, datetime
from pathlib import Path
from typing import Any

from . import importer, ticker, weather
from .watchlist import parse_watchlist

HOME = Path.home()
WATCHLIST = HOME / ".config/rice/watchlist.txt"
CACHE = HOME / ".cache/rice"
PALETTE = Path(os.environ.get("RICE_PALETTE") or HOME / "dotfiles/theme/palette.toml")
ALTAMONT = ("Altamont Pass", 37.737, -121.651)  # if palette.toml has no usable [location]

TEMPLATE = """# Rice ticker watchlist: one holding per line, read by the home tile.
#   $TICKER|PRICE AT PURCHASE|NUMBER OF SHARES   (shares can be fractional)
# Example:
#   $VTI|250.10|2.5
# Lines starting with # are ignored. Saving this file refreshes the tile.
"""


def _read_json(path: Path) -> dict[str, Any] | None:
    try:
        return json.loads(path.read_text())
    except (OSError, ValueError):
        return None


def _write_json(path: Path, data: dict[str, Any]) -> None:
    """Atomic (the shell never reads a half-written file) and private (mode 0600)."""
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=path.parent, prefix=path.name, suffix=".tmp")
    try:
        with os.fdopen(fd, "w") as f:
            f.write(json.dumps(data, indent=1))
        os.replace(tmp, path)
    except BaseException:
        Path(tmp).unlink(missing_ok=True)
        raise


def _notify(title: str, body: str) -> None:
    try:
        subprocess.run(["notify-send", "-a", "Ticker", "-u", "normal", title, body],
                       check=False, timeout=5)
    except (OSError, subprocess.SubprocessError):
        pass


def run_ticker(force: bool) -> int:
    # the timer and the on-save unit can overlap: one run at a time
    CACHE.mkdir(parents=True, exist_ok=True)
    with open(CACHE / "ticker.lock", "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        return _run_ticker(force)


def _run_ticker(force: bool) -> int:
    if not WATCHLIST.exists():
        WATCHLIST.parent.mkdir(parents=True, exist_ok=True)
        WATCHLIST.write_text(TEMPLATE)
    out = CACHE / "ticker.json"
    prev = _read_json(out)
    now = datetime.now(UTC)
    last = datetime.fromisoformat(prev["updated"]) if prev and prev.get("updated") else None
    if not ticker.should_fetch(last, now, force):
        return 0

    holdings, parse_errors = parse_watchlist(WATCHLIST.read_text())
    try:
        snap = ticker.snapshot(holdings, parse_errors, now, prev_rows=(prev or {}).get("rows", []))
    except Exception as e:  # offline, rate-limited, Yahoo changed: keep showing what we had
        stale = prev or {"rows": [], "errors": []}
        stale.update({"stale": True, "stale_reason": type(e).__name__,
                      "market_open": ticker.is_market_open(now)})
        _write_json(out, stale)
        print(f"ticker: fetch failed ({e}); kept previous data", file=sys.stderr)
        return 0

    old_errors = {(e["line"], e["symbol"], e["message"]) for e in (prev or {}).get("errors", [])}
    new_errors = {(e["line"], e["symbol"], e["message"]) for e in snap["errors"]}
    if new_errors and (force or new_errors != old_errors):
        for line, symbol, message in sorted(new_errors):
            _notify(f"Watchlist line {line}: {symbol or '?'}", message)
    _write_json(out, snap)
    return 0


STATE = HOME / ".local/state/rice"


def run_import(csv_path: str | None, force: bool) -> int:
    """Newest ~/Downloads/Portfolio_Positions_*.csv (or the given file) -> watchlist, keeping the
    user's manual section. Skips a file it has already imported unless forced."""
    if csv_path:
        src = Path(csv_path).expanduser()
    else:
        found = sorted((HOME / "Downloads").glob("Portfolio_Positions_*.csv"), key=lambda p: p.stat().st_mtime)
        if not found:
            return 0
        src = found[-1]
    marker = STATE / "last-import"
    stamp = f"{src.resolve()}:{src.stat().st_mtime_ns}"
    if not force and marker.exists() and marker.read_text().strip() == stamp:
        return 0
    generated, cash = importer.import_fidelity(src.read_text(encoding="utf-8-sig"), source=src.name)
    old = WATCHLIST.read_text() if WATCHLIST.exists() else ""
    WATCHLIST.parent.mkdir(parents=True, exist_ok=True)
    tmp = WATCHLIST.with_suffix(".tmp")
    tmp.write_text(importer.merge_manual(generated, old))
    os.chmod(tmp, 0o600)
    os.replace(tmp, WATCHLIST)  # the watchlist .path unit then refreshes prices
    STATE.mkdir(parents=True, exist_ok=True)
    marker.write_text(stamp)
    n = sum(1 for line in generated.splitlines() if line.startswith("$"))
    print(f"imported {n} holdings from {src.name} (cash ${cash:,.2f} not shown as a ticker)")
    _notify("Watchlist updated", f"{n} holdings from {src.name}")
    return 0


def _location() -> tuple[str, float, float]:
    try:
        loc = tomllib.loads(PALETTE.read_text())["location"]
        return str(loc.get("name", "")), float(loc["lat"]), float(loc["lon"])
    except (OSError, KeyError, ValueError, tomllib.TOMLDecodeError):
        return ALTAMONT


def run_weather() -> int:
    out = CACHE / "weather.json"
    now = datetime.now(UTC).isoformat()
    place, lat, lon = _location()
    try:
        data = weather.fetch(lat, lon)
        data.update({"updated": now, "stale": False})
    except Exception as e:
        data = _read_json(out) or {}
        data.update({"stale": True, "stale_reason": type(e).__name__})
        print(f"weather: fetch failed ({e}); kept previous data", file=sys.stderr)
    data["place"] = place
    _write_json(out, data)
    return 0


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(prog="rice-data")
    sub = ap.add_subparsers(dest="cmd", required=True)
    t = sub.add_parser("ticker", help="refresh watchlist prices")
    t.add_argument("--force", action="store_true", help="ignore the refresh interval")
    sub.add_parser("weather", help="refresh weather for [location]")
    im = sub.add_parser("import", help="watchlist from a Fidelity Portfolio_Positions CSV")
    im.add_argument("csv", nargs="?", help="default: newest ~/Downloads/Portfolio_Positions_*.csv")
    im.add_argument("--force", action="store_true", help="re-import even if already imported")
    args = ap.parse_args(argv)
    if args.cmd == "ticker":
        return run_ticker(args.force)
    if args.cmd == "import":
        return run_import(args.csv, args.force)
    return run_weather()


if __name__ == "__main__":
    raise SystemExit(main())
