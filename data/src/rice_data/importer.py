"""Fidelity "Portfolio_Positions_*.csv" -> watchlist text.

- one line per symbol, merged across accounts: shares summed, cost = total cost basis / shares
- money market / cash (SPAXX**, "Pending activity") skipped; their total is returned separately
- CUSIPs (Treasuries, bonds, 401(k) trusts) get the statement's last price as a 4th field, since
  Yahoo Finance can't price them; Treasuries are quoted as % of face value, which the gain maths
  doesn't mind (both prices are on the same scale)
- lines the user adds below MANUAL_MARKER survive every re-import
"""

from __future__ import annotations

import csv
import io
from dataclasses import dataclass

from .watchlist import is_cusip

MANUAL_MARKER = "# --- manual: lines below this are yours and survive re-imports ---"


@dataclass
class _Pos:
    shares: float = 0.0
    cost: float = 0.0
    last: float | None = None


def _money(raw: str | None) -> float | None:
    raw = (raw or "").strip().replace("$", "").replace(",", "").replace("+", "")
    if not raw or raw in {"--", "n/a"}:
        return None
    try:
        return float(raw)
    except ValueError:
        return None


def _is_cash(symbol: str, description: str) -> bool:
    return symbol.endswith("**") or "MONEY MARKET" in description.upper()


def import_fidelity(text: str, source: str = "") -> tuple[str, float]:
    rows = csv.DictReader(io.StringIO(text.lstrip("﻿")))
    positions: dict[str, _Pos] = {}
    cash = 0.0
    for row in rows:
        symbol = (row.get("Symbol") or "").strip()
        if not symbol or not row.get("Account number", "").strip():
            continue  # blank lines and the disclaimer footer
        description = row.get("Description") or ""
        if symbol.lower().startswith("pending"):
            continue  # unsettled trades: neither a holding nor settled cash
        if _is_cash(symbol, description):
            cash += _money(row.get("Current value")) or 0.0
            continue
        qty = _money(row.get("Quantity"))
        if not qty or qty <= 0:
            continue
        avg = _money(row.get("Average cost basis"))
        if is_cusip(symbol) and avg is not None:
            # bonds: quantity is face value but prices are quoted per 100 of face, so cost/qty is on
            # a different scale from Last price; the average-cost column is on the price's scale
            cost = avg * qty
        else:
            cost = _money(row.get("Cost basis total"))
            if cost is None and avg is not None:
                cost = avg * qty
        if cost is None:
            continue
        p = positions.setdefault(symbol.upper(), _Pos())
        p.shares += qty
        p.cost += cost
        p.last = _money(row.get("Last price")) or p.last

    lines = [
        "# Rice ticker watchlist, generated from " + (source or "a Fidelity positions export") + ".",
        "#   $TICKER|PRICE AT PURCHASE|SHARES[|STATEMENT PRICE for CUSIPs Yahoo can't price]",
        f"# Cash / money market not shown as a ticker: ${cash:,.2f}",
    ]
    for symbol in sorted(positions):
        p = positions[symbol]
        line = f"${symbol}|{p.cost / p.shares:.4f}|{p.shares:g}"
        if is_cusip(symbol) and p.last:
            line += f"|{p.last:g}"
        lines.append(line)
    return "\n".join(lines) + "\n", round(cash, 2)


def merge_manual(generated: str, old: str) -> str:
    """Generated block, then the marker and everything the user wrote below it last time."""
    manual = old.split(MANUAL_MARKER, 1)[1].lstrip("\n") if MANUAL_MARKER in old else ""
    return generated + "\n" + MANUAL_MARKER + "\n" + manual
