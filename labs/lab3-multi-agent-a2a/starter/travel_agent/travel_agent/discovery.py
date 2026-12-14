"""Lab 3 Starter: Dynamic A2A service discovery via HashiCorp Consul."""

import logging
import os
import httpx

from .llm_config import get_cloud_run_id_token

logger = logging.getLogger("travel-discovery")


def discover_a2a_agent_card(
    service_name: str = "currency-agent",
    fallback_base_url: str | None = None,
) -> str:
    """Resolve an A2A agent's Agent Card URL dynamically from HashiCorp Consul.

    Falls back to `fallback_base_url` / `CURRENCY_AGENT_URL` only when CONSUL_URL is unset.
    """
    consul_url = os.getenv("CONSUL_URL", "").rstrip("/")
    if consul_url:
        # TODO (Lab 3 - Step 1):
        # 1. Fetch Cloud Run OIDC token via get_cloud_run_id_token(consul_url) and set Authorization header if present.
        # 2. GET f"{consul_url}/v1/catalog/service/{service_name}" with httpx.get(..., headers=headers, timeout=10.0).
        # 3. Parse the JSON list of service instances; inspect entry.get("ServiceMeta", {}).get("agent_card_url").
        # 4. Return the discovered agent_card_url!
        raise NotImplementedError("Complete discover_a2a_agent_card() in travel_agent/discovery.py")

    base = (fallback_base_url or os.getenv("CURRENCY_AGENT_URL", "http://localhost:8082")).rstrip("/")
    return f"{base}/.well-known/agent-card.json"
