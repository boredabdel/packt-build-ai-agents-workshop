"""Lab 3 Solution: Dynamic A2A service discovery via HashiCorp Consul."""

import logging
import os
import httpx

from .llm_config import get_cloud_run_id_token

logger = logging.getLogger("travel-discovery")


def discover_a2a_agent_card(
    service_name: str = "currency-agent",
    fallback_base_url: str | None = None,
) -> str:
    """Resolve an A2A agent's Agent Card URL dynamically from HashiCorp Consul."""
    consul_url = os.getenv("CONSUL_URL", "").rstrip("/")
    if consul_url:
        headers: dict[str, str] = {}
        token = get_cloud_run_id_token(consul_url)
        if token:
            headers["Authorization"] = f"Bearer {token}"
        try:
            resp = httpx.get(
                f"{consul_url}/v1/catalog/service/{service_name}",
                headers=headers,
                timeout=10.0,
            )
            resp.raise_for_status()
            entries = resp.json()
            for entry in entries:
                meta = entry.get("ServiceMeta") or {}
                card_url = meta.get("agent_card_url")
                if card_url:
                    logger.info("Discovered %s via Consul -> %s", service_name, card_url)
                    return card_url
        except Exception as exc:
            logger.warning("Consul lookup failed for '%s': %s", service_name, exc)

    base = (fallback_base_url or os.getenv("CURRENCY_AGENT_URL", "http://localhost:8082")).rstrip("/")
    return f"{base}/.well-known/agent-card.json"
