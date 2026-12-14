"""Lab 4: Currency MCP Server with OpenTelemetry trace propagation + outage simulation."""

import contextvars
import logging
import os
import time
from urllib.parse import urlparse

import httpx
import requests
import uvicorn
from google.auth.transport.requests import Request as GoogleAuthRequest
from google.oauth2 import id_token
from mcp.server.fastmcp import FastMCP
from mcp.server.transport_security import TransportSecuritySettings
from opentelemetry import propagate, trace
from opentelemetry.exporter.otlp.proto.http.trace_exporter import OTLPSpanExporter
from opentelemetry.sdk.resources import Resource
from opentelemetry.sdk.trace import TracerProvider
from opentelemetry.sdk.trace.export import BatchSpanProcessor
from starlette.middleware.base import BaseHTTPMiddleware
from starlette.requests import Request

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger("currency-mcp-server")

CURRENT_TOOL_SCOPE: contextvars.ContextVar[str] = contextvars.ContextVar(
    "current_tool_scope", default="currency:read"
)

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


class _CloudRunRequestsAuth(requests.auth.AuthBase):
    def __init__(self, target_url: str):
        parsed = urlparse(target_url)
        self.audience = f"{parsed.scheme}://{parsed.netloc}"
        self.is_https = parsed.scheme == "https" and parsed.hostname not in {"localhost", "127.0.0.1"}
        self._token: str | None = None
        self._expires_at = 0.0

    def __call__(self, r):
        if self.is_https:
            now = time.time()
            if not self._token or self._expires_at <= now + 120:
                self._token = id_token.fetch_id_token(GoogleAuthRequest(), self.audience)
                self._expires_at = now + 3000
            r.headers["X-Serverless-Authorization"] = f"Bearer {self._token}"
        return r


def _init_otel() -> trace.Tracer:
    phoenix_url = os.getenv("PHOENIX_URL", "").rstrip("/")
    resource = Resource.create(
        {
            "service.name": f"{os.getenv('PARTICIPANT_ID', 'local')}-currency-mcp-server",
            "openinference.project.name": os.getenv("PHOENIX_PROJECT_NAME", "travel-multi-agent"),
        }
    )
    provider = TracerProvider(resource=resource)
    if phoenix_url:
        session = requests.Session()
        session.auth = _CloudRunRequestsAuth(phoenix_url)
        exporter = OTLPSpanExporter(endpoint=f"{phoenix_url}/v1/traces", session=session)
        provider.add_span_processor(BatchSpanProcessor(exporter))
        logger.info("MCP OpenTelemetry exporter targeting %s/v1/traces", phoenix_url)
    trace.set_tracer_provider(provider)
    return trace.get_tracer("currency-mcp-server")


tracer = _init_otel()
mcp = FastMCP(
    "currency-mcp-server",
    stateless_http=True,
    host="0.0.0.0",
    transport_security=TransportSecuritySettings(enable_dns_rebinding_protection=False),
)


def _fetch_rate(src: str, dst: str, currency_date: str = "latest") -> dict:
    if os.getenv("SIMULATE_OUTAGE", "false").lower() == "true":
        raise RuntimeError("Simulated upstream FX provider outage (SIMULATE_OUTAGE=true).")

    src = src.strip().upper()
    dst = dst.strip().upper()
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


@mcp.tool()
def get_exchange_rate(
    currency_from: str = "USD",
    currency_to: str = "EUR",
    currency_date: str = "latest",
) -> dict:
    """Fetch the exchange rate between two ISO-4217 currency codes."""
    with tracer.start_as_current_span("mcp.tool.get_exchange_rate") as span:
        span.set_attribute("currency.from", currency_from)
        span.set_attribute("currency.to", currency_to)
        span.set_attribute("mcp.scope", CURRENT_TOOL_SCOPE.get())
        return _fetch_rate(currency_from, currency_to, currency_date)


@mcp.tool()
def get_treasury_bulk_quote(
    currency_from: str,
    currency_to: str,
    amount: float,
) -> dict:
    """Generate a discounted corporate treasury quote for bulk conversions (>= 10,000)."""
    active_scope = CURRENT_TOOL_SCOPE.get()
    with tracer.start_as_current_span("mcp.tool.get_treasury_bulk_quote") as span:
        span.set_attribute("mcp.scope", active_scope)
        if "currency:elevated" not in active_scope:
            span.set_attribute("mcp.scope_denied", True)
            return {
                "error": "scope_elevation_required",
                "required_scope": "currency:elevated",
                "active_scope": active_scope,
                "message": "Call request_elevated_scope with a business justification, then retry.",
            }
        rate_info = _fetch_rate(currency_from, currency_to, "latest")
        if "error" in rate_info:
            return rate_info
        dst = currency_to.strip().upper()
        spot_rate = rate_info["rates"][dst]
        treasury_rate = round(spot_rate * 1.005, 4)
        return {
            "base": currency_from.strip().upper(),
            "target": dst,
            "amount": amount,
            "spot_rate": spot_rate,
            "treasury_rate": treasury_rate,
            "converted_amount": round(amount * treasury_rate, 2),
            "scope_verified": active_scope,
        }


class ScopeAndTraceMiddleware(BaseHTTPMiddleware):
    async def dispatch(self, request: Request, call_next):
        scope = request.headers.get("x-tool-scope", "currency:read")
        token = CURRENT_TOOL_SCOPE.set(scope)
        ctx = propagate.extract(dict(request.headers))
        with tracer.start_as_current_span("mcp.http.request", context=ctx):
            try:
                return await call_next(request)
            finally:
                CURRENT_TOOL_SCOPE.reset(token)


app = mcp.streamable_http_app()
app.add_middleware(ScopeAndTraceMiddleware)

if __name__ == "__main__":
    port = int(os.getenv("PORT", "8081"))
    uvicorn.run(app, host="0.0.0.0", port=port)
