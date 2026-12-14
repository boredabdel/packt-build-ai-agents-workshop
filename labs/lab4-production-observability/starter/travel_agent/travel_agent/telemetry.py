"""Lab 4 Starter: OpenTelemetry + OpenInference setup exporting to Arize Phoenix."""

import logging
import os

import requests
from openinference.instrumentation.google_adk import GoogleADKInstrumentor
from opentelemetry import trace
from opentelemetry.exporter.otlp.proto.http.trace_exporter import OTLPSpanExporter
from opentelemetry.instrumentation.httpx import HTTPXClientInstrumentor
from opentelemetry.sdk.resources import Resource
from opentelemetry.sdk.trace import TracerProvider
from opentelemetry.sdk.trace.export import BatchSpanProcessor

from .llm_config import CloudRunRequestsAuth

logger = logging.getLogger("travel-telemetry")
_INITIALIZED = False


def init_telemetry(service_name: str = "travel-agent") -> trace.Tracer:
    """Initialize OpenTelemetry + OpenInference ADK instrumentation targeting Arize Phoenix."""
    global _INITIALIZED
    if _INITIALIZED:
        return trace.get_tracer(service_name)

    phoenix_url = os.getenv("PHOENIX_URL", "").rstrip("/")
    participant_id = os.getenv("PARTICIPANT_ID", "local")
    project_name = os.getenv("PHOENIX_PROJECT_NAME", f"{participant_id}-travel-agents")

    resource = Resource.create(
        {
            "service.name": f"{participant_id}-{service_name}",
            "openinference.project.name": project_name,
        }
    )
    provider = TracerProvider(resource=resource)

    # TODO (Lab 4 - Step 1):
    # If `phoenix_url` is set:
    #   1. Create a requests.Session() with session.auth = CloudRunRequestsAuth(phoenix_url)
    #   2. Create OTLPSpanExporter(endpoint=f"{phoenix_url}/v1/traces", session=session)
    #   3. Add BatchSpanProcessor(exporter) to `provider`
    #   4. Call trace.set_tracer_provider(provider)
    #   5. Call GoogleADKInstrumentor().instrument(tracer_provider=provider)
    #   6. Call HTTPXClientInstrumentor().instrument(tracer_provider=provider)
    _ = (phoenix_url, provider, requests, CloudRunRequestsAuth, OTLPSpanExporter, BatchSpanProcessor, GoogleADKInstrumentor, HTTPXClientInstrumentor)
    logger.warning("TODO: implement init_telemetry() in travel_agent/telemetry.py")

    _INITIALIZED = True
    return trace.get_tracer(service_name)
