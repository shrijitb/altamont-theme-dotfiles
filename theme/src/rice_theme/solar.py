# Offline NOAA solar position (no web call).
"""Sun position without third-party deps (NOAA low-precision formulas, ~0.5 deg accuracy)."""

from __future__ import annotations

import math
from datetime import UTC, date, datetime, timedelta, tzinfo

HORIZON_DEG = -0.833  # sunrise/sunset: refraction + solar radius


def sun_position(when: datetime, lat: float, lon: float) -> tuple[float, float]:
    """Return (elevation_deg, hour_angle_deg). Hour angle is negative before solar noon."""
    if when.tzinfo is None:
        raise ValueError("sun_position needs a timezone-aware datetime")
    utc = when.astimezone(UTC)
    doy = utc.timetuple().tm_yday
    frac_hour = utc.hour + utc.minute / 60 + utc.second / 3600
    g = 2 * math.pi / 365 * (doy - 1 + (frac_hour - 12) / 24)
    eqtime = 229.18 * (
        0.000075
        + 0.001868 * math.cos(g)
        - 0.032077 * math.sin(g)
        - 0.014615 * math.cos(2 * g)
        - 0.040849 * math.sin(2 * g)
    )
    decl = (
        0.006918
        - 0.399912 * math.cos(g)
        + 0.070257 * math.sin(g)
        - 0.006758 * math.cos(2 * g)
        + 0.000907 * math.sin(2 * g)
        - 0.002697 * math.cos(3 * g)
        + 0.00148 * math.sin(3 * g)
    )
    true_solar_min = frac_hour * 60 + eqtime + 4 * lon
    ha = (true_solar_min / 4 - 180 + 180) % 360 - 180
    la, ha_r = math.radians(lat), math.radians(ha)
    cos_zen = math.sin(la) * math.sin(decl) + math.cos(la) * math.cos(decl) * math.cos(ha_r)
    elevation = 90 - math.degrees(math.acos(max(-1.0, min(1.0, cos_zen))))
    return elevation, ha


def sun_times(day: date, lat: float, lon: float, tz: tzinfo) -> tuple[datetime, datetime] | None:
    """Local sunrise and sunset for a calendar day, or None if the sun never crosses."""
    start = datetime(day.year, day.month, day.day, tzinfo=tz)
    above = [
        sun_position(start + timedelta(minutes=m), lat, lon)[0] > HORIZON_DEG for m in range(1441)
    ]
    rises = [m for m in range(1, 1441) if above[m] and not above[m - 1]]
    sets = [m for m in range(1, 1441) if above[m - 1] and not above[m]]
    if not rises or not sets:
        return None
    return start + timedelta(minutes=rises[0]), start + timedelta(minutes=sets[-1])
