from datetime import UTC, date, datetime, timedelta
from zoneinfo import ZoneInfo

from rice_theme.solar import sun_position, sun_times

LAT, LON = 37.737, -121.651  # Altamont Pass
TZ = ZoneInfo("America/Los_Angeles")


def _max_elevation(day: date) -> float:
    start = datetime(day.year, day.month, day.day, tzinfo=TZ)
    return max(sun_position(start + timedelta(minutes=m), LAT, LON)[0] for m in range(0, 1440, 5))


def test_summer_solstice_noon_elevation() -> None:
    assert abs(_max_elevation(date(2026, 6, 21)) - 75.6) < 1.0


def test_winter_solstice_noon_elevation() -> None:
    assert abs(_max_elevation(date(2026, 12, 21)) - 28.8) < 1.0


def test_midnight_sun_is_below_horizon() -> None:
    when = datetime(2026, 6, 21, 0, 30, tzinfo=TZ)
    assert sun_position(when, LAT, LON)[0] < -20


def test_naive_datetime_rejected() -> None:
    import pytest

    with pytest.raises(ValueError):
        sun_position(datetime(2026, 6, 21, 12, 0), LAT, LON)


def test_day_length_summer_vs_winter() -> None:
    rise, sset = sun_times(date(2026, 6, 21), LAT, LON, TZ)  # type: ignore[misc]
    summer = (sset - rise).total_seconds() / 3600
    rise, sset = sun_times(date(2026, 12, 21), LAT, LON, TZ)  # type: ignore[misc]
    winter = (sset - rise).total_seconds() / 3600
    assert abs(summer - 14.6) < 0.3
    assert abs(winter - 9.7) < 0.3


def test_hour_angle_sign_morning_negative() -> None:
    morning = datetime(2026, 9, 1, 9, 0, tzinfo=TZ)
    evening = datetime(2026, 9, 1, 17, 0, tzinfo=TZ)
    assert sun_position(morning, LAT, LON)[1] < 0 < sun_position(evening, LAT, LON)[1]
    assert morning.astimezone(UTC).tzinfo is not None
