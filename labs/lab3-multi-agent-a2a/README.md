# Lab 3: Coordinated Multi-Agent Network (A2A + HashiCorp Consul Discovery)

**Duration:** ~60 minutes  
**Builds on:** Lab 2 (`${P}-currency-mcp-server` and `${P}-currency-agent`)  
**Goal:** Evolve your system into the full 3-tier multi-agent architecture — exposing `currency-agent` via the **Agent2Agent (A2A)** protocol, registering its Agent Card in **HashiCorp Consul** for dynamic discovery, and building `travel-agent` (with an in-process `weather_agent` sub-agent) to orchestrate work across Cloud Run with least-privilege IAM.

---

## Architecture Deployed in Lab 3 (4 Participant Cloud Run Services)

| Service | Cloud Run Name | Service Account | Role |
|---|---|---|---|
| Currency MCP Server *(from Lab 2)* | `${P}-currency-mcp-server` | `${P}-mcp-sa` | Streamable HTTP FX tools |
| OSS Service Discovery | `${P}-consul` | default / isolated | **HashiCorp Consul** storing A2A Agent Card metadata |
| Currency Agent (A2A) | `${P}-currency-agent` | `${P}-curr-sa` | Exposes `/.well-known/agent-card.json` via `to_a2a()` & registers in Consul |
| Travel Agent (Orchestrator) | `${P}-travel-agent` | `${P}-trvl-sa` | In-process `weather_agent` + dynamically discovered `RemoteA2aAgent` → `currency-agent` |

---

## Step 1: Complete the `TODO`s in `labs/lab3-multi-agent-a2a/starter/`

1. **`currency_agent/a2a_server.py`**
   - Wrap `root_agent` using ADK's `to_a2a(root_agent, ...)` with an explicit `AgentCard` pointing at `PUBLIC_URL` (so Cloud Run advertises its real HTTPS URL, not `0.0.0.0`).
   - Complete `register_with_consul()` to `PUT` the Agent Card URL and skills into `${CONSUL_URL}/v1/agent/service/register` using a Cloud Run OIDC token.
2. **`travel_agent/travel_agent/discovery.py`**
   - Complete `discover_a2a_agent_card(service_name)` to query `${CONSUL_URL}/v1/catalog/service/{service_name}` and return `ServiceMeta["agent_card_url"]`.
3. **`travel_agent/travel_agent/agent.py`**
   - Wire `RemoteA2aAgent` using the dynamically discovered Agent Card URL and an `httpx.AsyncClient(auth=CloudRunIAMAuth(card_url))`.
   - Attach both `weather_agent` (in-process sub-agent) and `currency_remote_agent` (remote A2A sub-agent) to `root_agent`.

*(Tip: Check `../solution/` if you need a hint or want to fast-forward.)*

---

## Step 2: Test Locally Across Ports First (Optional Quick Check)

1. Start a local Consul dev container (or set `CURRENCY_AGENT_URL=http://localhost:8082` to test A2A directly without Consul):
   ```bash
   docker run --rm -p 8500:8500 hashicorp/consul:1.20 agent -dev -client=0.0.0.0 -ui
   ```
2. Terminal 1 — Currency MCP Server (from Lab 2 on port `8081`).
3. Terminal 2 — Currency A2A Server (`labs/lab3-multi-agent-a2a/starter/currency_agent`):
   ```bash
   uv sync
   export PORT=8082 PUBLIC_URL=http://localhost:8082 CONSUL_URL=http://localhost:8500
   export LLM_API_BASE=http://localhost:1234/v1 LLM_MODEL=google/gemma-4-e4b LLM_AUTH_MODE=none
   export MCP_SERVER_URL=http://localhost:8081/mcp
   uv run python a2a_server.py
   ```
   Verify the A2A Agent Card: `curl -s http://localhost:8082/.well-known/agent-card.json | jq`
4. Terminal 3 — Travel Agent (`labs/lab3-multi-agent-a2a/starter/travel_agent`):
   ```bash
   uv sync
   export CONSUL_URL=http://localhost:8500
   export LLM_API_BASE=http://localhost:1234/v1 LLM_MODEL=google/gemma-4-e4b LLM_AUTH_MODE=none
   uv run adk web --port 8000
   ```

---

## Step 3: Deploy the Multi-Agent Network to Cloud Run

```bash
source .env.workshop
cd labs/lab3-multi-agent-a2a
./scripts/deploy.sh starter
# (Or `./scripts/deploy.sh solution`)
```

What `deploy.sh` provisions automatically:
1. Deploys `${P}-consul` (`hashicorp/consul:1.20`, ~15s, no build!).
2. Redeploys `${P}-currency-agent` as an A2A server and registers its live Cloud Run HTTPS Agent Card in `${P}-consul`.
3. Creates `${P}-trvl-sa` with least-privilege IAM:
   - `roles/run.invoker` on `${P}-currency-agent`
   - `roles/run.invoker` on `${P}-consul`
   - `roles/run.invoker` on `shared-gemma4-ollama`
   - *(Notice `${P}-trvl-sa` does **NOT** have direct access to `${P}-currency-mcp-server` — strict defense-in-depth!)*
4. Deploys `${P}-travel-agent` pointing at `${P}-consul` (zero hardcoded `CURRENCY_AGENT_URL`!).

---

## Step 4: Verify Discovery & Multi-Agent Delegation on Cloud Run

1. **Inspect your registered A2A agent in Consul UI:**
   ```bash
   gcloud run services proxy "${PARTICIPANT_ID}-consul" --project="${PROJECT_ID}" --region="${REGION}" --port=8500
   # Open http://localhost:8500/ui -> Services -> currency-agent -> Metadata
   ```
2. **Open `${P}-travel-agent` in a second terminal:**
   ```bash
   gcloud run services proxy "${PARTICIPANT_ID}-travel-agent" --project="${PROJECT_ID}" --region="${REGION}" --port=8080
   # Open http://localhost:8080
   ```
3. Ask a combined multi-agent question:
   > *"I'm planning a trip to Tokyo next week. What is the weather like in Tokyo, and how much is 500 USD in JPY?"*
4. Watch the ADK Events tab:
   - `travel_agent` delegates weather to the in-process **`weather_agent`**
   - `travel_agent` delegates currency conversion over authenticated **A2A** to the remote **`${P}-currency-agent`** (discovered via Consul!), which calls **`${P}-currency-mcp-server`**!

---

## Checkpoint Before Moving to Lab 4
- [ ] `${P}-consul` lists `currency-agent` with its HTTPS `agent_card_url` metadata
- [ ] `${P}-travel-agent` answers combined weather + currency prompts end-to-end on Cloud Run
- [ ] `${P}-trvl-sa` has least-privilege IAM (no direct invoker permission on `${P}-currency-mcp-server`)

👉 **Next:** [Lab 4 — Production Observability (Arize Phoenix) & OSS Guardrails (Presidio + ShieldGemma)](../lab4-production-observability/README.md)
