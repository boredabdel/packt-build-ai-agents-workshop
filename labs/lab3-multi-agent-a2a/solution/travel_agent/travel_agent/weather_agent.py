"""In-process Weather sub-agent (mirrors Google Codelab 1 & 2 architecture)."""

import httpx
from google.adk.agents import Agent

from .llm_config import create_llm

FALLBACK_WEATHER: dict[str, dict] = {
    "tokyo": {"temp_c": 18, "condition": "Partly cloudy", "wind_kph": 12},
    "paris": {"temp_c": 14, "condition": "Light rain", "wind_kph": 16},
    "london": {"temp_c": 12, "condition": "Overcast", "wind_kph": 19},
    "new york": {"temp_c": 16, "condition": "Sunny", "wind_kph": 11},
    "casablanca": {"temp_c": 22, "condition": "Clear skies", "wind_kph": 14},
    "san francisco": {"temp_c": 15, "condition": "Coastal fog", "wind_kph": 18},
}


def get_weather(city: str) -> dict:
    """Get current weather information for a destination city using Open-Meteo (with offline fallback).

    Args:
        city: Name of the city (e.g., "Tokyo", "Paris", "London").
    """
    city_clean = city.strip()
    try:
        geo = httpx.get(
            "https://geocoding-api.open-meteo.com/v1/search",
            params={"name": city_clean, "count": 1, "language": "en", "format": "json"},
            timeout=4.0,
        )
        geo.raise_for_status()
        results = geo.json().get("results") or []
        if results:
            lat, lon = results[0]["latitude"], results[0]["longitude"]
            resolved_name = results[0].get("name", city_clean)
            wx = httpx.get(
                "https://api.open-meteo.com/v1/forecast",
                params={"latitude": lat, "longitude": lon, "current_weather": "true"},
                timeout=4.0,
            )
            wx.raise_for_status()
            cw = wx.json().get("current_weather", {})
            return {
                "city": resolved_name,
                "temperature_c": cw.get("temperature"),
                "windspeed_kph": cw.get("windspeed"),
                "source": "open-meteo",
            }
    except Exception:
        pass

    fallback = FALLBACK_WEATHER.get(
        city_clean.lower(), {"temp_c": 20, "condition": "Mild and pleasant", "wind_kph": 10}
    )
    return {"city": city_clean, **fallback, "source": "offline_fallback"}


weather_agent = Agent(
    name="weather_agent",
    model=create_llm(),
    description="Provides current weather conditions for travel destinations.",
    instruction=(
        "You are a weather specialist. Always call `get_weather` to look up the weather "
        "for the requested city and return a concise forecast with packing advice."
    ),
    tools=[get_weather],
)
