"""Watchlist file: one holding per line, `$TICKER|PRICE AT PURCHASE|SHARES`.

Optional 4th field `|STATEMENT PRICE` for holdings Yahoo can't price (CUSIPs: Treasuries, bonds,
collective trusts in a 401(k)); those use the given price and have no live trendline. A CUSIP
line without it is an error.

Blank lines and lines starting with `#` are ignored. Shares may be fractional. A bad line is
reported with its line number and never stops the other lines from loading.
"""

from __future__ import annotations

import re
from dataclasses import dataclass

# Letters/digits plus the separators Yahoo uses: BRK-B, ^GSPC, EURUSD=X, RY.TO
# CUSIP: 9 characters, mostly digits (912797QX1, 123456AB7); no exchange ticker looks like this
_CUSIP = re.compile(r"^(?=(?:[A-Z]*\d){5})[0-9A-Z]{9}$")
_CLASS_SHARE = re.compile(r"^[A-Z]+\.[A-Z]$")
_SYMBOL = re.compile(r"^[A-Z0-9^][A-Z0-9.\-=^]{0,14}$")


@dataclass(frozen=True)
class Holding:
    symbol: str
    buy_price: float
    shares: float
    line: int
    statement_price: float | None = None


@dataclass(frozen=True)
class LineError:
    line: int
    symbol: str
    message: str


def _number(raw: str) -> float | None:
    try:
        value = float(raw.strip().replace(",", "").lstrip("$"))
    except ValueError:
        return None
    return value if value == value and value not in (float("inf"), float("-inf")) else None


def is_cusip(symbol: str) -> bool:
    return bool(_CUSIP.match(symbol))


def parse_watchlist(text: str) -> tuple[list[Holding], list[LineError]]:
    holdings: list[Holding] = []
    errors: list[LineError] = []
    for n, raw in enumerate(text.splitlines(), start=1):
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        parts = [p.strip() for p in line.split("|")]
        symbol = parts[0].lstrip("$").strip().upper() if parts else ""
        # class shares (BRK.B, BF.A) are dashed on Yahoo; exchange suffixes (RY.TO, 7203.T) are not
        if _CLASS_SHARE.match(symbol):
            symbol = symbol.replace(".", "-")
        if len(parts) not in (3, 4):
            errors.append(LineError(n, symbol, "expected $TICKER|PRICE|SHARES"))
            continue
        if not _SYMBOL.match(symbol):
            errors.append(LineError(n, symbol, "ticker has invalid characters"))
            continue
        price, shares = _number(parts[1]), _number(parts[2])
        if price is None or price <= 0:
            errors.append(LineError(n, symbol, "price at purchase must be a number above 0"))
            continue
        if shares is None or shares <= 0:
            errors.append(LineError(n, symbol, "number of shares must be a number above 0"))
            continue
        statement = None
        if len(parts) == 4:
            statement = _number(parts[3])
            if statement is None or statement <= 0:
                errors.append(LineError(n, symbol, "statement price must be a number above 0"))
                continue
        elif is_cusip(symbol):
            errors.append(LineError(n, symbol, "not on Yahoo Finance (CUSIP): add |statement price as a 4th field"))
            continue
        holdings.append(Holding(symbol, price, shares, n, statement))
    return holdings, errors
