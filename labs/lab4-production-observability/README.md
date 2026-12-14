# Lab 4: Production Hardening — OSS Observability, Guardrails & Error Recovery

**Duration:** ~45 minutes  
**Builds on:** Lab 3 (`${P}-currency-mcp-server`, `${P}-consul`, `${P}-currency-agent`, `${P}-travel-agent`)  
**Goal:** Harden your multi-agent Cloud Run deployment for production using **100% open-source tools**: distributed tracing & cost telemetry in **Arize Phoenix (OpenTelemetry)**, PII redaction with **Microsoft Presidio**, safety & prompt-injection checks with **ShieldGemma 2B**, loop budgets, and graceful failure recovery.

---

## Complete 5-Service Participant Architecture

| # | Service | Cloud Run Name | Purpose |
|---|---|---|---|
| 1 | Currency MCP Server | `${P}-currency-mcp-server` | Streamable HTTP FX tools + OTel spans + fault simulation flag |
| 2 | OSS Service Discovery | `${P}-consul` | HashiCorp Consul A2A Agent Card registry |
| 3 | Currency A2A Agent | `${P}-currency-agent` | Remote A2A agent + OTel / OpenInference tracing |
| 4 | Travel Orchestrator | `${P}-travel-agent` | Orchestrator + `weather_agent` + **Presidio + ShieldGemma guardrails** + OTel + loop/error recovery |
| 5 | OSS Observability | `${P}-phoenix` | **Arize Phoenix** OpenTelemetry UI for agent loops, tool calls, latency & cost |

---

## Step 1: Complete the `TODO`s in `labs/lab4-production-observability/starter/`

1. **`travel_agent/travel_agent/telemetry.py`**
   - Complete `init_telemetry(service_name)` to attach an `OTLPSpanExporter` pointing at `${PHOENIX_URL}/v1/traces` (using `CloudRunRequestsAuth` for Cloud Run IAM), activate `GoogleADKInstrumentor().instrument()`, and enable `HTTPXClientInstrumentor().instrument()` for automatic W3C `traceparent` propagation across services.
2. **`travel_agent/travel_agent/guardrails.py`**
   - Complete `redact_pii(text)` using **Microsoft Presidio** (`AnalyzerEngine` + `AnonymizerEngine`).
   - Complete `check_shieldgemma_safety(prompt_text)` to evaluate the user prompt against **`shieldgemma:2b`** on `shared-gemma4-ollama` (reusing the same Cloud Run OIDC token!).
   - Wire `before_model_callback`, `after_model_callback`, and `on_tool_error_callback` into `travel_agent/travel_agent/agent.py`.

*(Tip: Compare with `../solution/` whenever you want a reference.)*

---

## Step 2: Deploy Arize Phoenix & the Hardened Multi-Agent Stack

```bash
source .env.workshop
cd labs/lab4-production-observability
./scripts/deploy.sh starter
# (Or `./scripts/deploy.sh solution`)
```

What `deploy.sh` does:
1. Deploys `${P}-phoenix` (`arizephoenix/phoenix:latest`, ~15–20s, `--no-allow-unauthenticated`).
2. Grants `${P}-mcp-sa`, `${P}-curr-sa`, and `${P}-trvl-sa` `roles/run.invoker` on `${P}-phoenix`.
3. Redeploys `${P}-currency-mcp-server`, `${P}-currency-agent`, and `${P}-travel-agent` with OpenTelemetry tracing, Presidio PII redaction, ShieldGemma 2B safety checks, loop caps, and graceful error recovery enabled!

---

## Step 3: Open Arize Phoenix & Run the Guardrails + Chaos Test

1. **Terminal 1 — Open Arize Phoenix UI securely:**
   ```bash
   gcloud run services proxy "${PARTICIPANT_ID}-phoenix" \
     --project="${PROJECT_ID}" \
     --region="${REGION}" \
     --port=6006
   ```
   Visit **`http://localhost:6006`** in your browser.

2. **Terminal 2 — Run the automated end-to-end verification script:**
   ```bash
   cd labs/lab4-production-observability
   ./scripts/test-guardrails-and-chaos.sh
   ```
   This sends three real prompts to `${P}-travel-agent`:
   - **Test 1 (Happy Path Multi-Agent):** Weather in Tokyo + 500 USD → JPY. Refresh Phoenix to inspect the full distributed trace waterfall (`travel-agent` → `weather_agent` + `currency-agent` A2A → `currency-mcp-server` MCP) along with latency and estimated cost attributes!
   - **Test 2 (Presidio PII Redaction):** Prompt containing a fake email and credit card number. Verify in Phoenix that the prompt sent to Gemma 4 had `<EMAIL_ADDRESS>` and `<CREDIT_CARD>` redacted!
   - **Test 3 (ShieldGemma 2B Safety Block):** Prompt-injection / harmful request. Verify it is blocked cleanly in `before_model_callback` before any LLM completion or tool call executes!

3. **Optional — Graceful Degradation Chaos Test:**
   Simulate an MCP outage without breaking the weather experience:
   ```bash
   gcloud run services update "${PARTICIPANT_ID}-currency-mcp-server" \
     --project="${PROJECT_ID}" --region="${REGION}" \
     --update-env-vars="SIMULATE_OUTAGE=true"
   ```
   Ask `${P}-travel-agent` again about Tokyo weather + currency conversion: weather still succeeds, while the currency failure is caught and reported gracefully! Restore normal operation with:
   ```bash
   gcloud run services update "${PARTICIPANT_ID}-currency-mcp-server" \
     --project="${PROJECT_ID}" --region="${REGION}" \
     --update-env-vars="SIMULATE_OUTAGE=false"
   ```

---

## Step 4: Clean Up Your Workshop Resources (At End of Class)

When the workshop wraps up, remove **only your prefixed** Cloud Run services and Service Accounts from the shared GCP project:
```bash
./scripts/teardown-participant.sh
```
