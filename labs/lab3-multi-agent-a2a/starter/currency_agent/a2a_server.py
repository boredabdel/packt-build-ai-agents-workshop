"""Lab 3 Starter: Exposes currency_agent as an A2A server and registers it with HashiCorp Consul."""

import logging
import os
from urllib.parse import urlparse

import httpx
import uvicorn
from google.adk.a2a.utils.agent_to_a2a import to_a2a

from currency_agent import root_agent
from currency_agent.llm_config import get_cloud_run_id_token

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger("currency-a2a-server")

PORT = int(os.getenv("PORT", "8080"))
PUBLIC_URL = os.getenv("PUBLIC_URL", f"http://localhost:{PORT}").rstrip("/")
CONSUL_URL = os.getenv("CONSUL_URL", "").rstrip("/")
PARTICIPANT_ID = os.getenv("PARTICIPANT_ID", "local")


def register_with_consul() -> None:
    """Register this A2A agent's Agent Card URL in HashiCorp Consul."""
    if not CONSUL_URL:
        logger.info("CONSUL_URL not set; skipping Consul registration.")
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

    # TODO (Lab 3 - Step 1):
    # 1. Build headers = {"Content-Type": "application/json"}
    # 2. Fetch Cloud Run OIDC token via get_cloud_run_id_token(CONSUL_URL);
    #    if present, set headers["Authorization"] = f"Bearer {token}".
    # 3. PUT `payload` to f"{CONSUL_URL}/v1/agent/service/register" using httpx.put(..., timeout=10.0)
    #    and log success (catch exceptions so startup does not crash if Consul is warming up).
    _ = payload
    logger.warning("TODO: implement register_with_consul() in a2a_server.py")


_parsed = urlparse(PUBLIC_URL)
_protocol = _parsed.scheme or "http"
_host = _parsed.hostname or "localhost"
_public_port = _parsed.port or (443 if _protocol == "https" else 80)

# TODO (Lab 3 - Step 1):
# Wrap `root_agent` using `to_a2a(root_agent, host=_host, port=_public_port, protocol=_protocol)`
app = to_a2a(root_agent, host=_host, port=_public_port, protocol=_protocol)


if __name__ == "__main__":
    register_with_consul()
    uvicorn.run(app, host="0.0.0.0", port=PORT)
