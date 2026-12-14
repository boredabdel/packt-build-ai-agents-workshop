# Workshop Architecture & Lab Evolution

This document explains how the codebase evolves cleanly from **Lab 1 → Lab 4** without rewriting core agent logic.

---

## The Portability Principle

Every agent in this workshop uses a shared LLM factory backed by **ADK's `LiteLlm`** pointing at an **OpenAI-compatible `/v1` API**:

| Environment | `LLM_API_BASE` | `LLM_MODEL` | `LLM_AUTH_MODE` | Code Changes |
|---|---|---|---|---|
| **Lab 1 (Laptop / LM Studio)** | `http://localhost:1234/v1` | `gemma-4-e4b-it` | `none` | — |
| **Labs 2–4 (Cloud Run / Ollama)** | `https://shared-gemma4-ollama-....run.app/v1` | `gemma4:e4b` | `cloud_run_iam` | **0 lines** |

When `LLM_AUTH_MODE=cloud_run_iam`, our thin `CloudRunLiteLlm` wrapper dynamically fetches and caches a **Google OIDC Identity Token** (`google.oauth2.id_token.fetch_id_token`) scoped to the target Cloud Run service audience and injects `Authorization: Bearer <token>` on every request (auto-refreshing before the 1-hour expiry).

---

## Lab-by-Lab Evolution

### Lab 1 — Local Agent (Zero Cloud)
```mermaid
flowchart LR
    U["User (adk web / CLI)"] --> CA["currency-agent\n(ADK + LiteLlm)\nLocal FX Tool"]
    CA -- "HTTP /v1" --> LMS["LM Studio\n(Gemma 4 on Laptop)"]
```

### Lab 2 — Cloud Run + Secure MCP + IAM + Scoped Tools
```mermaid
flowchart LR
    U["User (Cloud Run Proxy)"] --> CA["${P}-currency-agent\nSA: ${P}-curr-sa"]
    CA -- "OIDC Token + X-Tool-Scope\n(McpToolset Streamable HTTP)" --> MCP["${P}-currency-mcp-server\nSA: ${P}-mcp-sa\n(--no-allow-unauthenticated)"]
    CA -- "OIDC Token" --> LLM["shared-gemma4-ollama\n(Gemma 4 on L4 GPU)"]
```
- **Least-Privilege IAM:** Only `${P}-curr-sa` has `roles/run.invoker` on `${P}-currency-mcp-server`.
- **Dynamic Scope Elevation:** Standard FX lookups (`get_exchange_rate`) require `scope=currency:read`; privileged tools (`get_historical_rates` / bulk treasury rates) require an elevated scope header (`X-Tool-Scope: currency:elevated`) verified by the MCP server.

### Lab 3 — Multi-Agent Network (A2A + HashiCorp Consul Discovery)
```mermaid
flowchart LR
    U["User"] --> TA["${P}-travel-agent\nSA: ${P}-trvl-sa\n(Orchestrator + in-process weather_agent)"]
    TA -- "1. Lookup 'currency-agent'\n(OIDC Token)" --> CONSUL["${P}-consul\n(HashiCorp Consul)"]
    CA["${P}-currency-agent\nSA: ${P}-curr-sa\n(to_a2a() server)"] -. "Registers Agent Card URL" .-> CONSUL
    TA -- "2. RemoteA2aAgent\n(OIDC Token)" --> CA
    CA -- "3. McpToolset\n(OIDC Token)" --> MCP["${P}-currency-mcp-server"]
    TA -- "OIDC Token" --> LLM["shared-gemma4-ollama"]
    CA -- "OIDC Token" --> LLM
```
- **Zero hardcoded downstream URLs:** `travel-agent` queries `${P}-consul` at runtime for healthy services tagged `a2a-currency`, reads the `agent_card_url` metadata, and instantiates an authenticated `RemoteA2aAgent`.
- **Both ADK delegation patterns:**
  - **In-process sub-agent:** `travel-agent` → `weather_agent`
  - **Distributed A2A agent:** `travel-agent` → remote `${P}-currency-agent`

### Lab 4 — Production Hardening (Arize Phoenix + Presidio + ShieldGemma + Recovery)
```mermaid
flowchart TB
    U["User"] --> G1["ADK before_model_callback\n1. Presidio PII Redaction\n2. ShieldGemma 2B Safety Check\n3. Loop & Tool-Call Budget"]
    G1 --> TA["${P}-travel-agent"]
    TA --> CA["${P}-currency-agent"]
    CA --> MCP["${P}-currency-mcp-server"]
    TA --> G2["ADK after_model_callback\nOutput PII Scrub + Token/Cost Telemetry"]
    TA -. "OTel + OpenInference\n(W3C traceparent)" .-> PHX["${P}-phoenix\n(Arize Phoenix)"]
    CA -. "OTel + OpenInference" .-> PHX
    MCP -. "OTel Spans" .-> PHX
```
- **Distributed Tracing:** W3C `traceparent` headers flow across `travel-agent` → `currency-agent` (A2A) → `currency-mcp-server` (MCP), producing a single unified waterfall trace in **Arize Phoenix**.
- **Guardrails (100% OSS):**
  - **Microsoft Presidio** masks emails, credit cards, SSNs, and phone numbers in-process before prompts reach the LLM or return to the user.
  - **ShieldGemma 2B** (hosted on `shared-gemma4-ollama` alongside Gemma 4) evaluates prompts against safety & prompt-injection policies.
  - **Loop & Error Recovery:** Strict max tool-call budget + timeout/fallback wrapper so a down `currency-agent` or `currency-mcp-server` degrades gracefully (weather still answers!) instead of crashing the orchestrator.
