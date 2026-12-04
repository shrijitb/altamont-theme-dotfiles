from rice_data.watchlist import Holding, parse_watchlist


def test_parses_user_format() -> None:
    text = "$AAPL|185.20|10\n$VTI|250|2.5\n"
    holdings, errors = parse_watchlist(text)
    assert errors == []
    assert holdings == [
        Holding(symbol="AAPL", buy_price=185.20, shares=10.0, line=1),
        Holding(symbol="VTI", buy_price=250.0, shares=2.5, line=2),
    ]


def test_tolerates_spaces_case_blank_lines_and_comments() -> None:
    text = "# my list\n\n  $msft | 410.5 | 0.75  \n"
    holdings, errors = parse_watchlist(text)
    assert errors == []
    assert holdings == [Holding(symbol="MSFT", buy_price=410.5, shares=0.75, line=3)]


def test_dollar_sign_optional() -> None:
    holdings, errors = parse_watchlist("BRK-B|400|1\n")
    assert errors == []
    assert [h.symbol for h in holdings] == ["BRK-B"]


def test_bad_lines_are_reported_per_line_and_others_still_parse() -> None:
    text = "$AAPL|185|10\n$BAD|abc|1\n$X|10\n$NEG|-5|1\n$Z|5|0\n$GOOD|1|1\n"
    holdings, errors = parse_watchlist(text)
    assert [h.symbol for h in holdings] == ["AAPL", "GOOD"]
    assert [(e.line, e.symbol) for e in errors] == [(2, "BAD"), (3, "X"), (4, "NEG"), (5, "Z")]
    assert all(e.message for e in errors)


def test_bad_symbol_characters() -> None:
    _, errors = parse_watchlist("$AA PL|1|1\n$|1|1\n")
    assert [e.line for e in errors] == [1, 2]


def test_empty_file_is_fine() -> None:
    assert parse_watchlist("") == ([], [])


def test_exchange_suffixes_kept_class_shares_dashed() -> None:
    holdings, errors = parse_watchlist("$RY.TO|1|1\n$7203.T|1|1\n$BRK.B|1|1\n$BF.A|1|1\n")
    assert errors == []
    assert [h.symbol for h in holdings] == ["RY.TO", "7203.T", "BRK-B", "BF-A"]
