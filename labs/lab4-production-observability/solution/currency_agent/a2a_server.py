"""Lab 4: Instrumented A2A Server for currency_agent (OpenTelemetry -> Arize Phoenix + Consul)."""

import logging
import os
from urllib.parse import urlparse

import httpx
import requests
import uvicorn
from google.adk.a2a.utils.agent_to_a2a import to_a2a
from openinference.instrumentation.google_adk import GoogleADKInstrumentor
from opentelemetry import propagate, trace
from opentelemetry.exporter.otlp.proto.http.trace_exporter import OTLPSpanExporter
from opentelemetry.instrumentation.httpx import HTTPXClientInstrumentor
from opentelemetry.sdk.resources import Resource
from opentelemetry.sdk.trace import TracerProvider
from opentelemetry.sdk.trace.export import BatchSpanProcessor
from starlette.middleware.base import BaseHTTPMiddleware
from starlette.requests import Request

from currency_agent import root_agent
from currency_agent.llm_config import CloudRunRequestsAuth, get_cloud_run_id_token

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger("currency-a2a-server")

PORT = int(os.getenv("PORT", "8080"))
PUBLIC_URL = os.getenv("PUBLIC_URL", f"http://localhost:{PORT}").rstrip("/")
CONSUL_URL = os.getenv("CONSUL_URL", "").rstrip("/")
PHOENIX_URL = os.getenv("PHOENIX_URL", "").rstrip("/")
PARTICIPANT_ID = os.getenv("PARTICIPANT_ID", "local")


def init_telemetry() -> trace.Tracer:
    resource = Resource.create(
        {
            "service.name": f"{PARTICIPANT_ID}-currency-agent",
            "openinference.project.name": os.getenv("PHOENIX_PROJECT_NAME", "travel-multi-agent"),
        }
    )
    provider = TracerProvider(resource=resource)
    if PHOENIX_URL:
        session = requests.Session()
        session.auth = CloudRunRequestsAuth(PHOENIX_URL)
        exporter = OTLPSpanExporter(endpoint=f"{PHOENIX_URL}/v1/traces", session=session)
        provider.add_span_processor(BatchSpanProcessor(exporter))
        logger.info("Exporting OTel traces to Arize Phoenix at %s/v1/traces", PHOENIX_URL)
    trace.set_tracer_provider(provider)
    GoogleADKInstrumentor().instrument(tracer_provider=provider)
    HTTPXClientInstrumentor().instrument(tracer_provider=provider)
    return trace.get_tracer("currency-a2a-server")


tracer = init_telemetry()


def register_with_consul() -> None:
    if not CONSUL_URL:
        return
    parsed = urlparse(PUBLIC_URL)
    card_url = f"{PUBLIC_URL}/.well-known/agent-card.json"
    payload = {
        "ID": f"{PARTICIPANT_ID}-currency-agent",
        "Name": "currency-agent",
        "Tags": ["a2a", "currency", "fx", PARTICIPANT_ID],
        "Address": parsed.hostname or "localhost",
        "Port": parsed.port or (443 if parsed.scheme == "https" else 80),
        "Meta": {
            "agent_card_url": card_url,
            "service_url": PUBLIC_URL,
            "protocol": "a2a",
            "participant": PARTICIPANT_ID,
        },
    }
    headers = {"Content-Type": "application/json"}
    token = get_cloud_run_id_token(CONSUL_URL)
    if token:
        headers["Authorization"] = f"Bearer {token}"
    try:
        resp = httpx.put(f"{CONSUL_URL}/v1/agent/service/register", json=payload, headers=headers, timeout=10.0)
        resp.raise_for_status()
        logger.info("Registered A2A Agent Card in Consul: %s", card_url)
    except Exception as exc:
        logger.warning("Consul registration failed: %s", exc)


class TraceContextMiddleware(BaseHTTPMiddleware):
    async def dispatch(self, request: Request, call_next):
        ctx = propagate.extract(dict(request.headers))
        with tracer.start_as_current_span("a2a.currency_agent.request", context=ctx):
            return await call_next(request)


_parsed = urlparse(PUBLIC_URL)
_protocol = _parsed.scheme or "http"
_host = _parsed.hostname or "localhost"
_public_port = _parsed.port or (443 if _protocol == "https" else 80)

app = to_a2a(root_agent, host=_host, port=_public_port, protocol=_protocol)
app.add_middleware(TraceContextMiddleware)


if __name__ == "__main__":
    register_with_consul()
    uvicorn.run(app, host="0.0.0.0", port=PORT)
