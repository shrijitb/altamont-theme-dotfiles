"""Local weather from Open-Meteo (free, no key). Shared cache for the home tile and, later,
the orchard wallpaper. Only coordinates are sent; Fahrenheit and 12-hour times."""

from __future__ import annotations

import json
import urllib.parse
import urllib.request
from datetime import datetime
from typing import Any

# WMO weather interpretation codes -> (label, icon key for the shell)
_CODES: dict[int, tuple[str, str]] = {
    0: ("Clear", "clear"), 1: ("Mostly clear", "clear"), 2: ("Partly cloudy", "partly"),
    3: ("Overcast", "cloudy"), 45: ("Fog", "fog"), 48: ("Freezing fog", "fog"),
    51: ("Light drizzle", "drizzle"), 53: ("Drizzle", "drizzle"), 55: ("Heavy drizzle", "drizzle"),
    56: ("Freezing drizzle", "drizzle"), 57: ("Freezing drizzle", "drizzle"),
    61: ("Light rain", "rain"), 63: ("Rain", "rain"), 65: ("Heavy rain", "rain"),
    66: ("Freezing rain", "rain"), 67: ("Freezing rain", "rain"),
    71: ("Light snow", "snow"), 73: ("Snow", "snow"), 75: ("Heavy snow", "snow"), 77: ("Snow grains", "snow"),
    80: ("Showers", "rain"), 81: ("Showers", "rain"), 82: ("Heavy showers", "rain"),
    85: ("Snow showers", "snow"), 86: ("Snow showers", "snow"),
    95: ("Thunderstorm", "storm"), 96: ("Thunderstorm, hail", "storm"), 99: ("Thunderstorm, hail", "storm"),
}


def describe(code: int) -> tuple[str, str]:
    return _CODES.get(int(code), ("Unknown", "cloudy"))


def _twelve_hour(iso: str) -> str:
    return datetime.fromisoformat(iso).strftime("%-I:%M %p")


def parse_forecast(data: dict[str, Any]) -> dict[str, Any]:
    cur, day = data["current"], data["daily"]
    label, icon = describe(cur["weather_code"])
    t_label, t_icon = describe(day["weather_code"][1]) if len(day["weather_code"]) > 1 else ("", "")
    return {
        "temp": round(cur["temperature_2m"]),
        "feels": round(cur["apparent_temperature"]),
        "humidity": round(cur.get("relative_humidity_2m", 0)),
        "wind_mph": round(cur.get("wind_speed_10m", 0)),
        "code": int(cur["weather_code"]),
        "condition": label,
        "icon": icon,
        "is_day": bool(cur.get("is_day", 1)),
        "high": round(day["temperature_2m_max"][0]),
        "low": round(day["temperature_2m_min"][0]),
        "sunrise": _twelve_hour(day["sunrise"][0]),
        "sunset": _twelve_hour(day["sunset"][0]),
        "tomorrow": {
            "condition": t_label, "icon": t_icon,
            "high": round(day["temperature_2m_max"][1]) if len(day["temperature_2m_max"]) > 1 else None,
            "low": round(day["temperature_2m_min"][1]) if len(day["temperature_2m_min"]) > 1 else None,
        },
    }


def fetch(lat: float, lon: float, timeout: float = 10.0) -> dict[str, Any]:
    q = urllib.parse.urlencode({
        "latitude": lat, "longitude": lon,
        "current": "temperature_2m,apparent_temperature,weather_code,wind_speed_10m,relative_humidity_2m,is_day",
        "daily": "temperature_2m_max,temperature_2m_min,weather_code,sunrise,sunset",
        "temperature_unit": "fahrenheit", "wind_speed_unit": "mph",
        "timezone": "auto", "forecast_days": 2,
    })
    req = urllib.request.Request(f"https://api.open-meteo.com/v1/forecast?{q}",
                                 headers={"User-Agent": "rice-data/0.1"})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return parse_forecast(json.load(r))
