"""Local Python tools ('skills') for Lab 1.

In Lab 2, we will extract get_exchange_rate into an independent,
IAM-secured MCP Server on Cloud Run.
"""

import httpx
from google.adk.tools import ToolContext

# Deterministic fallback rates (USD base) in case offline or API rate-limited
FALLBACK_USD_RATES: dict[str, float] = {
    "USD": 1.0,
    "EUR": 0.92,
    "GBP": 0.79,
    "JPY": 154.5,
    "CHF": 0.88,
    "CAD": 1.38,
    "AUD": 1.53,
    "MAD": 9.85,
}


def get_exchange_rate(
    currency_from: str = "USD",
    currency_to: str = "EUR",
    currency_date: str = "latest",
) -> dict:
    """Fetch the exchange rate between two ISO-4217 currency codes.

    Args:
        currency_from: 3-letter source currency code (e.g. "USD", "GBP").
        currency_to: 3-letter target currency code (e.g. "EUR", "JPY").
        currency_date: "latest" or a date in YYYY-MM-DD format.

    Returns:
        A dictionary containing the exchange rate, base currency, target currency, and date.
    """
    src = currency_from.strip().upper()
    dst = currency_to.strip().upper()

    if src == dst:
        return {"base": src, "date": currency_date, "rates": {dst: 1.0}, "source": "identity"}

    try:
        resp = httpx.get(
            f"https://api.frankfurter.app/{currency_date}",
            params={"from": src, "to": dst},
            timeout=5.0,
        )
        resp.raise_for_status()
        data = resp.json()
        data["source"] = "frankfurter"
        return data
    except Exception:
        if src in FALLBACK_USD_RATES and dst in FALLBACK_USD_RATES:
            rate = round(FALLBACK_USD_RATES[dst] / FALLBACK_USD_RATES[src], 4)
            return {
                "base": src,
                "date": currency_date,
                "rates": {dst: rate},
                "source": "offline_fallback",
            }
        return {"error": f"Unsupported currency pair {src}->{dst} while offline."}


def save_preferred_currency(currency_code: str, tool_context: ToolContext) -> dict:
    """Save the user's preferred/home currency in ADK session state.

    Args:
        currency_code: 3-letter ISO-4217 currency code (e.g. "EUR", "USD").
    """
    code = currency_code.strip().upper()
    tool_context.state["preferred_currency"] = code
    return {"status": "saved", "preferred_currency": code}
