from datetime import UTC, datetime, timedelta

from rice_data.ticker import build_rows, is_market_open, should_fetch
from rice_data.watchlist import Holding

ET_OPEN = datetime(2026, 12, 1, 15, 0, tzinfo=UTC)   # Tue 10:00 ET
ET_CLOSED = datetime(2026, 12, 1, 23, 0, tzinfo=UTC)  # Tue 18:00 ET
SATURDAY = datetime(2026, 12, 5, 17, 0, tzinfo=UTC)


def test_market_hours() -> None:
    assert is_market_open(ET_OPEN)
    assert not is_market_open(ET_CLOSED)
    assert not is_market_open(SATURDAY)
    assert is_market_open(datetime(2026, 12, 1, 14, 30, tzinfo=UTC))       # 9:30 ET exactly
    assert not is_market_open(datetime(2026, 12, 1, 21, 0, tzinfo=UTC))    # 16:00 ET


def test_throttle() -> None:
    assert should_fetch(None, ET_OPEN, force=False)
    assert should_fetch(ET_OPEN - timedelta(minutes=2), ET_OPEN, force=False)
    assert not should_fetch(ET_OPEN - timedelta(seconds=30), ET_OPEN, force=False)
    assert not should_fetch(ET_CLOSED - timedelta(minutes=10), ET_CLOSED, force=False)
    assert should_fetch(ET_CLOSED - timedelta(minutes=31), ET_CLOSED, force=False)
    assert should_fetch(ET_CLOSED - timedelta(seconds=1), ET_CLOSED, force=True)


def test_rows_gain_trend_and_invalid() -> None:
    holdings = [
        Holding("AAPL", 100.0, 2.0, 1),
        Holding("DOWN", 50.0, 1.0, 2),
        Holding("NOPE", 10.0, 1.0, 3),
    ]
    series = {
        "AAPL": [100.0, 105.0, 110.0],
        "DOWN": [60.0, 55.0, 40.0],
        "NOPE": [],
    }
    rows, errors = build_rows(holdings, series)
    by = {r["symbol"]: r for r in rows}
    assert by["AAPL"]["price"] == 110.0
    assert round(by["AAPL"]["gain_pct"], 2) == 10.0
    assert by["AAPL"]["trend"] == "up"
    assert by["DOWN"]["trend"] == "down"
    assert round(by["DOWN"]["gain_pct"], 2) == -20.0
    assert "NOPE" not in by
    assert [(e.line, e.symbol) for e in errors] == [(3, "NOPE")]
    assert "not found" in errors[0].message.lower()


def test_no_advice_language_in_rows() -> None:
    rows, _ = build_rows([Holding("AAPL", 100.0, 1.0, 1)], {"AAPL": [1.0, 2.0]})
    text = repr(rows).lower()
    for word in ("buy", "sell", "hold"):
        assert word not in text.replace("buy_price", "")


# ---- holidays (rule-based, no table to expire) ----
def test_holidays_and_half_days() -> None:
    from rice_data.ticker import session_close
    assert session_close(datetime(2026, 11, 26).date()) is None          # Thanksgiving
    assert session_close(datetime(2026, 12, 25).date()) is None          # Christmas
    assert session_close(datetime(2027, 3, 26).date()) is None           # Good Friday 2027
    assert session_close(datetime(2026, 7, 3).date()) is None            # Jul 4 on Sat -> Fri off
    assert session_close(datetime(2026, 11, 27).date()).hour == 13       # day after Thanksgiving
    assert session_close(datetime(2026, 12, 24).date()).hour == 13       # Christmas Eve
    assert session_close(datetime(2026, 12, 1).date()).hour == 16
    assert not is_market_open(datetime(2026, 11, 26, 16, 0, tzinfo=UTC))  # 11:00 ET Thanksgiving
    assert not is_market_open(datetime(2026, 11, 27, 18, 30, tzinfo=UTC)) # 13:30 ET half day


# ---- network failure vs invalid ticker ----
from rice_data.ticker import snapshot  # noqa: E402


def _fetch(data):
    return lambda symbols, now: {s: data.get(s, []) for s in symbols}


def test_unreachable_raises_so_cli_keeps_stale_data() -> None:
    import pytest
    with pytest.raises(ConnectionError):
        snapshot([Holding("AAPL", 1.0, 1.0, 1)], [], ET_OPEN, fetch=_fetch({}))


def test_reachable_unknown_symbol_is_an_error() -> None:
    snap = snapshot([Holding("APPL", 1.0, 1.0, 1)], [], ET_OPEN, fetch=_fetch({"SPY": [1.0, 2.0]}))
    assert snap["rows"] == [] and snap["errors"][0]["symbol"] == "APPL"


def test_one_symbol_blip_carries_previous_row_forward() -> None:
    prev = [{"symbol": "AAPL", "price": 5.0, "gain_pct": 1.0, "trend": "up", "spark": [1, 2], "url": "u"}]
    snap = snapshot([Holding("AAPL", 1.0, 1.0, 1), Holding("MSFT", 1.0, 1.0, 2)], [], ET_OPEN,
                    fetch=_fetch({"MSFT": [1.0, 2.0], "SPY": [1.0, 2.0]}), prev_rows=prev)
    by = {r["symbol"]: r for r in snap["rows"]}
    assert by["AAPL"]["stale"] is True and by["AAPL"]["price"] == 5.0
    assert snap["errors"] == []


def test_cache_has_no_position_size() -> None:
    snap = snapshot([Holding("AAPL", 100.0, 3.0, 1)], [], ET_OPEN, fetch=_fetch({"AAPL": [1.0, 2.0], "SPY": [1.0]}))
    assert not {"shares", "value", "cost"} & set(snap["rows"][0])


def test_empty_watchlist_never_calls_yahoo() -> None:
    def boom(symbols, now):
        raise AssertionError("fetched")
    assert snapshot([], [], ET_OPEN, fetch=boom)["rows"] == []


def test_statement_priced_holdings_skip_yahoo_and_have_no_trendline() -> None:
    seen = []
    def fetch(symbols, now):
        seen.extend(symbols)
        return {s: [1.0, 2.0] for s in symbols}
    h = [Holding("912797QX1", 98.5, 1000.0, 1, 99.4), Holding("AAA", 1.0, 1.0, 2)]
    snap = snapshot(h, [], ET_OPEN, fetch=fetch)
    bond = next(r for r in snap["rows"] if r["symbol"] == "912797QX1")
    assert "912797QX1" not in seen
    assert bond["source"] == "statement" and bond["spark"] == [] and round(bond["gain_pct"], 2) == 0.91


def test_only_statement_holdings_never_call_yahoo() -> None:
    def boom(symbols, now):
        raise AssertionError("fetched")
    snap = snapshot([Holding("123456AB7", 16.0, 100.0, 1, 15.5)], [], ET_OPEN, fetch=boom)
    assert snap["rows"][0]["source"] == "statement"


def test_statement_row_is_never_marked_stale() -> None:
    prev = [{"symbol": "123456AB7", "price": 16.0, "gain_pct": 0.0, "trend": "flat", "spark": [], "url": "u"}]
    snap = snapshot([Holding("123456AB7", 16.0, 100.0, 1, 15.5), Holding("AAA", 1.0, 1.0, 2)], [], ET_OPEN,
                    fetch=_fetch({"AAA": [1.0, 2.0], "SPY": [1.0]}), prev_rows=prev)
    row = next(r for r in snap["rows"] if r["symbol"] == "123456AB7")
    assert not row.get("stale") and row["price"] == 15.5
