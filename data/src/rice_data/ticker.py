"""Prices for the watchlist, written to a cache file the shell's ticker card reads.

Display only: price, gain/loss since purchase and a 24 h trendline. No recommendations.
Only ticker symbols leave the machine (to Yahoo Finance via yfinance).
"""

from __future__ import annotations

import math
from collections.abc import Callable, Mapping, Sequence
from datetime import date, datetime, time, timedelta
from typing import Any
from zoneinfo import ZoneInfo

from .watchlist import Holding, LineError

ET = ZoneInfo("America/New_York")
OPEN_EVERY = timedelta(minutes=2)
CLOSED_EVERY = timedelta(minutes=30)
SPARK_POINTS = 48


def _nth_weekday(year: int, month: int, weekday: int, n: int) -> date:
    """n-th weekday (0=Mon) of a month; n=-1 for the last one."""
    if n > 0:
        d = date(year, month, 1)
        return d + timedelta(days=(weekday - d.weekday()) % 7 + 7 * (n - 1))
    d = date(year + (month == 12), month % 12 + 1, 1) - timedelta(days=1)
    return d - timedelta(days=(d.weekday() - weekday) % 7)


def _easter(year: int) -> date:
    """Gregorian Easter (anonymous algorithm)."""
    a, b, c = year % 19, year // 100, year % 100
    d, e = b // 4, b % 4
    f = (b + 8) // 25
    g = (b - f + 1) // 3
    h = (19 * a + b - d - g + 15) % 30
    i, k = c // 4, c % 4
    l = (32 + 2 * e + 2 * i - h - k) % 7  # noqa: E741
    m = (a + 11 * h + 22 * l) // 451
    month = (h + l - 7 * m + 114) // 31
    return date(year, month, (h + l - 7 * m + 114) % 31 + 1)


def _observed(d: date) -> date:
    return d - timedelta(days=1) if d.weekday() == 5 else d + timedelta(days=1) if d.weekday() == 6 else d


def nyse_holidays(year: int) -> set[date]:
    """NYSE full closures, computed from the rules (no hard-coded table to go out of date)."""
    days = {
        _nth_weekday(year, 1, 0, 3),                  # Martin Luther King Jr. Day
        _nth_weekday(year, 2, 0, 3),                  # Washington's Birthday
        _easter(year) - timedelta(days=2),            # Good Friday
        _nth_weekday(year, 5, 0, -1),                 # Memorial Day
        _observed(date(year, 6, 19)),                 # Juneteenth
        _observed(date(year, 7, 4)),                  # Independence Day
        _nth_weekday(year, 9, 0, 1),                  # Labor Day
        _nth_weekday(year, 11, 3, 4),                 # Thanksgiving
        _observed(date(year, 12, 25)),                # Christmas
    }
    ny = date(year, 1, 1)
    if ny.weekday() != 5:                             # NYSE skips New Year's observed on a Saturday
        days.add(_observed(ny))
    return days


def session_close(day: date) -> time | None:
    """Regular-session close (Eastern) for a date, or None when the market is shut."""
    if day.weekday() >= 5 or day in nyse_holidays(day.year):
        return None
    half = {
        _nth_weekday(day.year, 11, 3, 4) + timedelta(days=1),   # day after Thanksgiving
        date(day.year, 12, 24),                                  # Christmas Eve
        date(day.year, 7, 3),                                    # day before Independence Day
    }
    return time(13, 0) if day in half else time(16, 0)


def is_market_open(now: datetime) -> bool:
    """US equities regular session in Eastern time, holidays and half days included."""
    et = now.astimezone(ET)
    close = session_close(et.date())
    return close is not None and time(9, 30) <= et.time() < close


def should_fetch(last: datetime | None, now: datetime, force: bool) -> bool:
    if force or last is None:
        return True
    every = OPEN_EVERY if is_market_open(now) else CLOSED_EVERY
    return now - last >= every - timedelta(seconds=5)


def _downsample(values: Sequence[float], n: int) -> list[float]:
    if len(values) <= n:
        return [round(v, 4) for v in values]
    step = (len(values) - 1) / (n - 1)
    return [round(values[round(i * step)], 4) for i in range(n)]


def build_rows(
    holdings: Sequence[Holding], series: Mapping[str, Sequence[float]]
) -> tuple[list[dict[str, Any]], list[LineError]]:
    """series: symbol -> prices over the last 24 h, oldest first (empty = symbol not found)."""
    rows: list[dict[str, Any]] = []
    errors: list[LineError] = []
    for h in holdings:
        if h.statement_price is not None:  # CUSIP etc.: priced from the statement, no live series
            rows.append({
                "symbol": h.symbol,
                "price": h.statement_price,
                "gain_pct": (h.statement_price - h.buy_price) / h.buy_price * 100,
                "trend": "flat",
                "spark": [],
                "source": "statement",
                "url": f"https://finance.yahoo.com/lookup?s={h.symbol}",
            })
            continue
        prices = [p for p in series.get(h.symbol, []) if p is not None and not math.isnan(p)]
        if not prices:
            errors.append(LineError(h.line, h.symbol, f"{h.symbol}: ticker not found on Yahoo Finance"))
            continue
        price = prices[-1]
        rows.append({
            "symbol": h.symbol,
            "price": round(price, 4),
            "gain_pct": (price - h.buy_price) / h.buy_price * 100,
            "trend": "up" if prices[-1] >= prices[0] else "down",
            "spark": _downsample(prices, SPARK_POINTS),
            "source": "live",
            "url": f"https://finance.yahoo.com/quote/{h.symbol}",
        })
    return rows, errors


def fetch_series(symbols: Sequence[str], now: datetime) -> dict[str, list[float]]:
    """Last 24 h of 5-minute closes per symbol (pre/post market included). Empty list = unknown."""
    import yfinance as yf  # imported lazily: slow, and tests never need it

    out: dict[str, list[float]] = {s: [] for s in symbols}
    if not symbols:
        return out
    frame = yf.download(
        list(symbols), period="5d", interval="5m", prepost=True, group_by="ticker",
        progress=False, auto_adjust=False, threads=True,
    )
    if frame is None or frame.empty:
        return out
    cutoff = now - timedelta(hours=24)
    for s in symbols:
        try:
            closes = frame[s]["Close"]  # group_by="ticker": columns are (symbol, field)
        except KeyError:
            continue
        closes = closes.dropna()
        if closes.empty:
            continue
        recent = closes[closes.index >= cutoff]
        # weekends/holidays: fall back to the last 24 h of trading that exists
        if len(recent) < 2:
            last = closes.index[-1]
            recent = closes[closes.index >= last - timedelta(hours=24)]
        # mutual funds price once a day: 24 h is 1-2 points, so show their last 5 daily prices
        if len(recent) < 3:
            recent = closes
        out[s] = [float(v) for v in recent.tolist()]
    return out


CANARY = "SPY"  # a symbol that always exists: tells "Yahoo unreachable" from "ticker not found"


def snapshot(
    holdings: Sequence[Holding],
    parse_errors: Sequence[LineError],
    now: datetime,
    fetch: Callable[[Sequence[str], datetime], Mapping[str, Sequence[float]]] = fetch_series,
    prev_rows: Sequence[Mapping[str, Any]] = (),
) -> dict[str, Any]:
    """Raises ConnectionError when Yahoo could not be reached (the caller keeps the old cache).

    yfinance logs network errors instead of raising, so an empty result is ambiguous; the canary
    settles it. Once Yahoo is known reachable, a symbol with no data is a real error, unless it had
    data last time: then it is a per-symbol blip and its previous row is shown, marked stale.
    """
    symbols = sorted({h.symbol for h in holdings if h.statement_price is None})
    series: dict[str, Sequence[float]] = {}
    if symbols:  # empty watchlist: nothing to ask Yahoo
        series = dict(fetch(sorted({*symbols, CANARY}), now))
        if not any(series.get(s) for s in series):
            raise ConnectionError("no data from Yahoo Finance (offline or rate-limited)")

    previous = {r["symbol"]: r for r in prev_rows}
    blips = [h for h in holdings if h.statement_price is None and not series.get(h.symbol) and h.symbol in previous]
    rows, missing = build_rows([h for h in holdings if h not in blips], series)
    rows += [dict(previous[h.symbol], stale=True) for h in blips]
    order = {h.symbol: h.line for h in holdings}
    rows.sort(key=lambda r: order.get(r["symbol"], 0))
    errors = sorted([*parse_errors, *missing], key=lambda e: e.line)
    return {
        "updated": now.isoformat(),
        "market_open": is_market_open(now),
        "delayed_minutes": 15,
        "rows": rows,
        "errors": [{"line": e.line, "symbol": e.symbol, "message": e.message} for e in errors],
        "stale": False,
    }
