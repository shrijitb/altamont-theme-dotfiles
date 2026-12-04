"""Fidelity 'Portfolio_Positions' CSV -> watchlist. Synthetic data only (never real positions)."""

from rice_data.importer import MANUAL_MARKER, import_fidelity, merge_manual
from rice_data.watchlist import parse_watchlist

HEADER = ("Account number,Account name,Symbol,Description,Quantity,Last price,Last price change,"
          "Current value,Today's gain/loss dollar,Today's gain/loss percent,Total gain/loss dollar,"
          "Total gain/loss percent,Percent of account,Cost basis total,Average cost basis,Type\n")

CSV = "﻿" + HEADER + (
    "A1,Individual,AAA,ALPHA CORP,2,$110.00,+$1,$220.00,,,,,50%,$200.00,$100.00,Cash,\n"
    "A1,Individual,SPAXX**,HELD IN MONEY MARKET,,,,$50.00,,,,,10%,,,Cash,\n"
    "A2,ROTH IRA,AAA,ALPHA CORP,1,$110.00,+$1,$110.00,,,,,20%,$130.00,$130.00,Cash,\n"
    "A2,ROTH IRA,FZZZX,FUND,10.5,$20.00,,$210.00,,,,,30%,$199.50,$19.00,Cash,\n"
    "A3,401K,123456AB7,TARGET DATE TRUST,100,$15.50,,$1550.00,,,,,100%,$1600.00,$16.00,,\n"
    "A1,Individual,912797QX1,UNITED STATES TREAS BILLS ZERO CPN,1000,$99.40,,$994.00,,,,,40%,$985.00,$98.50,Cash,\n"
    "A1,Individual,Pending activity,,,,,$12.00,,,,,,,,,\n"
    "\n\"The data and information in this spreadsheet is provided to you solely for your use...\"\n"
)


def test_import_merges_accounts_skips_cash_and_keeps_statement_price_for_cusips() -> None:
    text, cash = import_fidelity(CSV)
    holdings, errors = parse_watchlist(text)
    assert errors == []
    by = {h.symbol: h for h in holdings}
    assert set(by) == {"AAA", "FZZZX", "123456AB7", "912797QX1"}
    assert by["AAA"].shares == 3 and round(by["AAA"].buy_price, 4) == round(330 / 3, 4)  # cost total / qty
    assert by["FZZZX"].statement_price is None                                          # priced live
    assert by["123456AB7"].statement_price == 15.5                                    # not on Yahoo
    assert by["912797QX1"].statement_price == 99.40 and by["912797QX1"].buy_price == 98.5  # % of par
    assert cash == 50.0


def test_manual_lines_survive_reimport() -> None:
    old = "generated\n$AAA|1|1\n" + MANUAL_MARKER + "\n$MINE|5|2\n# note\n"
    merged = merge_manual("new generated\n$BBB|2|2\n", old)
    assert merged.endswith(MANUAL_MARKER + "\n$MINE|5|2\n# note\n")
    assert "$AAA" not in merged and "$BBB" in merged


def test_four_field_line_and_cusip_without_price_is_an_error() -> None:
    holdings, errors = parse_watchlist("$912797QX1|98.5|1000|99.4\n$912797QX1|98.5|1000\n")
    assert holdings[0].statement_price == 99.4
    assert [e.line for e in errors] == [2]
    assert "statement price" in errors[0].message
