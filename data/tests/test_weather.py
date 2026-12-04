from rice_data.weather import describe, parse_forecast

SAMPLE = {
    "current": {"time": "2026-12-01T19:45", "temperature_2m": 51.3, "apparent_temperature": 49.0,
                "weather_code": 3, "wind_speed_10m": 4.2, "relative_humidity_2m": 80, "is_day": 0},
    "daily": {"time": ["2026-12-01", "2026-12-02"], "temperature_2m_max": [58.1, 61.0],
              "temperature_2m_min": [41.2, 43.9], "weather_code": [3, 61],
              "sunrise": ["2026-12-01T07:03", "2026-12-02T07:04"],
              "sunset": ["2026-12-01T16:49", "2026-12-02T16:49"]},
}


def test_parse() -> None:
    w = parse_forecast(SAMPLE)
    assert w["temp"] == 51 and w["feels"] == 49 and w["high"] == 58 and w["low"] == 41
    assert w["condition"] == "Overcast" and w["is_day"] is False
    assert w["sunrise"] == "7:03 AM" and w["sunset"] == "4:49 PM"   # 12-hour
    assert w["tomorrow"]["condition"] == "Light rain"


def test_codes_map_to_conditions_and_unknown_is_safe() -> None:
    assert describe(0)[0] == "Clear"
    assert describe(95)[0] == "Thunderstorm"
    assert describe(1234)[0] == "Unknown"
