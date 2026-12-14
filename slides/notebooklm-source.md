# Build AI Agents: From Local to Production Cloud — Slide Deck Source (NotebookLM)

> **Usage note for NotebookLM:** Upload this Markdown file as a source in NotebookLM and ask it to generate a technical workshop slide deck (16–18 slides) for a **4-hour hands-on software engineering workshop**. Each section below corresponds to a clean slide concept, including architecture diagrams, verified engineering trade-offs, live lab checkpoints, and real Cloud Run benchmarks.

---

## Slide 1: Title & Workshop Promise
- **Title:** Build AI Agents: From Local to Production Cloud
- **Subtitle:** Vendor-Neutral, Open-Standard Multi-Agent Systems on Google Cloud Run
- **Opening Hook:** Building an AI agent that works in a demo takes 15 minutes. Building one that survives production — portable across models, authenticated with least-privilege IAM, dynamically discoverable, observable, and protected by guardrails — is an engineering discipline.
- **Format:** 4-hour interactive, hands-on coding workshop across 4 progressive labs.
- **Takeaway:** You leave with a complete, deployable multi-agent codebase, automated Cloud Run infrastructure scripts, and zero vendor lock-in.

---

## Slide 2: Why Most Agent Tutorials Fail in Production
- **Vendor Lock-In from Line 1:** Hardcoded model SDKs, proprietary hosted agent runtimes, and closed AI gateways trap your core agent logic.
- **The Prototype-to-Production Gap:**
  - Public, unauthenticated services (`--allow-unauthenticated`) exposing internal tools and LLMs
  - Hardcoded downstream URLs (`MCP_SERVER_URL`, `AGENT_URL`) that break across revisions and teams
  - Black-box reasoning loops with zero tracing, token tracking, or latency visibility
  - Unprotected prompts leaking PII (emails, credit cards) or vulnerable to prompt injection
  - Cascading crashes whenever a downstream tool or agent times out
- **Our Opposite Approach:** Start 100% locally on your laptop with open models, migrate to serverless Cloud Run **without rewriting agent logic**, and build every production layer on open-source standards.

---

## Slide 3: The Portability Principle & 100% Open Stack
- **Design Constraint:** **Google Cloud Run** (with standard IAM & Service Accounts) is the *only* cloud platform runtime. Every AI and platform layer is **open-source & vendor-neutral**:
  - **Agent Framework:** Google ADK (Agent Development Kit — open source)
  - **Model Abstraction:** LiteLLM speaking the universal OpenAI-compatible `/v1` API
  - **Local Inference (Lab 1):** LM Studio + **Gemma 4** (`gemma-4-e4b-it`) on your laptop
  - **Cloud Inference (Labs 2–4):** Shared **Ollama** on Cloud Run GPU (NVIDIA L4) serving **Gemma 4 (`gemma4:e4b`)** + **ShieldGemma 2B (`shieldgemma:2b`)**
  - **Tool Standard:** **MCP** (Model Context Protocol — Streamable HTTP via FastMCP)
  - **Multi-Agent Standard:** **A2A** (Agent2Agent Protocol v1.0 — `to_a2a()` + `RemoteA2aAgent` + Agent Cards)
  - **Service Discovery (OSS):** **HashiCorp Consul**
  - **Observability (OSS):** **OpenTelemetry** + **OpenInference** + **Arize Phoenix**
  - **Guardrails (OSS):** **Microsoft Presidio** (PII redaction) + **ShieldGemma 2B** (safety & prompt injection)

---

## Slide 4: End-to-End 3-Tier Multi-Agent Architecture
- **5 Prefixed Cloud Run Services per Participant (`${P}-*`) + 1 Shared GPU Model Service:**
  1. **Tier 1 — Tool Server (`${P}-currency-mcp-server`):** FastMCP Streamable HTTP server fetching live exchange rates (Frankfurter API + deterministic offline fallback) and enforcing dynamic scope elevation on privileged corporate treasury quotes.
  2. **Tier 2 — Specialist A2A Agent (`${P}-currency-agent`):** ADK agent consuming the secured MCP server, exposed via `to_a2a()` at `/.well-known/agent-card.json`, self-registering in Consul on startup.
  3. **Tier 3 — Travel Orchestrator (`${P}-travel-agent`):** ADK root orchestrator combining an **in-process `weather_agent`** and a **remote A2A `currency_agent`** via `AgentTool`, protected by Presidio + ShieldGemma guardrails.
  4. **Service Discovery (`${P}-consul`):** HashiCorp Consul storing live A2A Agent Card URLs & capability tags.
  5. **Observability (`${P}-phoenix`):** Arize Phoenix visualizing end-to-end distributed traces, prompts, latencies, and token costs.
  6. **Shared Inference (`shared-gemma4-ollama`):** Instructor-managed NVIDIA L4 GPU Cloud Run service hosting both `gemma4:e4b` and `shieldgemma:2b` behind Cloud Run IAM.

---

## Slide 5: 4-Hour Progressive Workshop Roadmap
- **Lab 1 (45 min) — Bootstrap a Local Agent:** Build and run `currency-agent` locally on LM Studio + Gemma 4 with zero cloud accounts or API keys.
- **Lab 2 (50 min) — Cloud Run + Secure MCP + IAM:** Extract `currency-mcp-server`, switch LLM to shared Cloud Run Gemma 4 (env vars only!), enforce `--no-allow-unauthenticated`, dedicated Service Accounts, OIDC tokens, and dynamic scope elevation.
- **Lab 3 (60 min) — Multi-Agent Network (A2A + Consul):** Expose `currency-agent` via A2A, register its Agent Card in HashiCorp Consul, and deploy `travel-agent` (`weather_agent` + Consul-discovered `RemoteA2aAgent`).
- **Lab 4 (45 min) — Production Hardening:** Add Arize Phoenix OpenTelemetry distributed tracing, structured cost/latency telemetry, Microsoft Presidio PII redaction, ShieldGemma 2B safety checks, loop budgets, and chaos-tested graceful degradation.
- **Teardown (10 min):** Clean up only your `${PARTICIPANT_ID}-*` resources with one script.

---

## Slide 6: Lab 1 — Agent Anatomy & Local-First Development
- **Inside an ADK Agent:**
  - **System Instructions:** Clear domain boundaries, tool usage policy, and output formatting.
  - **Tools ("Skills"):** Typed Python functions with docstrings automatically exposed as JSON tool schemas (`get_exchange_rate`, `save_preferred_currency`).
  - **Session Memory (`ToolContext.state`):** Persists user preferences (like home currency) across turns.
  - **Pluggable Model (`LiteLlm`):** Routes to `openai/<model>` at `http://localhost:1234/v1` (LM Studio).
- **Why Start Local?** Instant iteration, zero cloud cost, full data privacy, and interactive event/tool inspection in `adk web`.
- **Lab 1 Checkpoint:** *"Remember that my home currency is EUR. How much is 100 USD in my home currency today?"* — executes tool calls and session memory 100% locally.

---

## Slide 7: Zero-Rewrite Cloud Migration (The Portability Principle in Action)
- **Switching from Laptop LM Studio → Cloud Run Ollama:**
  - **Local (Lab 1):** `LLM_API_BASE=http://localhost:1234/v1`, `LLM_MODEL=google/gemma-4-e4b`, `LLM_AUTH_MODE=none`
  - **Cloud Run (Labs 2–4):** `LLM_API_BASE=https://shared-gemma4-ollama-...run.app/v1`, `LLM_MODEL=gemma4:e4b`, `LLM_AUTH_MODE=cloud_run_iam`
  - **Lines of agent logic rewritten:** **Zero.**
- **How `CloudRunLiteLlm` Authenticates Cleanly:**
  - Subclasses `LiteLlm` to fetch and cache short-lived Google OIDC Identity Tokens (`google.oauth2.id_token.fetch_id_token`) scoped to the Cloud Run service audience.
  - Refreshes automatically before the 1-hour expiry — no static API keys to rotate or leak.

---

## Slide 8: Lab 2 — Secure MCP Tools, Least-Privilege IAM & Dynamic Scope Elevation
- **Decoupling Tools with MCP:** `currency-mcp-server` exposes tools over **Streamable HTTP (`/mcp`)** using `FastMCP(stateless_http=True, host="0.0.0.0", transport_security=TransportSecuritySettings(enable_dns_rebinding_protection=False))` so Cloud Run `*.a.run.app` Host headers are accepted cleanly.
- **Zero Public Endpoints:** Every service runs with `--no-allow-unauthenticated` and its own prefixed Service Account (`${P}-mcp-sa`, `${P}-curr-sa`). Only `${P}-curr-sa` has `roles/run.invoker` on `${P}-currency-mcp-server` and `shared-gemma4-ollama`.
- **Dynamic Scope Elevation Pattern:**
  - Standard FX lookups (`get_exchange_rate`) run under default `currency:read` scope.
  - Privileged bulk corporate quotes (`get_treasury_bulk_quote`) require `X-Tool-Scope: currency:elevated`.
  - ADK's `McpToolset(header_provider=...)` injects both the OIDC token and session scope on every call.
- **Verified Live Flow (6.6s total for 4 LLM turns + 3 tool calls):** `get_treasury_bulk_quote` denied (`scope_elevation_required`) → agent calls `request_elevated_scope(justification)` → retries with `currency:elevated` → receives verified corporate treasury quote!

---

## Slide 9: Lab 3 — Multi-Agent Orchestration: `sub_agents` vs. `AgentTool`
- **Two ADK Delegation Patterns Side-by-Side:**
  - **In-Process Specialist (`weather_agent`):** Lives inside `travel-agent`, low latency, shared container.
  - **Remote A2A Specialist (`currency_agent`):** Separate Cloud Run microservice exposed via `to_a2a(root_agent, host=..., port=443, protocol="https")`, auto-generating an A2A v1.0 Agent Card at `/.well-known/agent-card.json`.
- **Key Engineering Lesson — `AgentTool` vs. `transfer_to_agent`:**
  - ADK `sub_agents` (`transfer_to_agent`) hands full conversation control to *one* specialist at a time, causing back-and-forth bouncing on multi-part questions.
  - Wrapping both `weather_agent` and `RemoteA2aAgent("currency_agent")` in **`AgentTool`** lets `travel_agent` stay the true orchestrator, invoke **both** specialists in one turn, and synthesize a single combined travel briefing!
- **Defense-in-Depth IAM Graph:** `${P}-trvl-sa` can invoke `${P}-currency-agent` and `${P}-consul`, but has **NO direct permission** on `${P}-currency-mcp-server`.

---

## Slide 10: Lab 3 — Dynamic Discovery with HashiCorp Consul (OSS)
- **Eliminating Hardcoded Service URLs:** Hardcoded `AGENT_URL` environment variables rot across deployments and teams.
- **How HashiCorp Consul + A2A Work Together on Cloud Run:**
  1. Deploy `${P}-consul` from the pre-built `hashicorp/consul:1.20` image in ~15 seconds (`--no-allow-unauthenticated`).
  2. `${P}-currency-agent` registers its live Cloud Run HTTPS `agent_card_url` and tags (`a2a`, `currency`, `fx`) into Consul at boot (`PUT /v1/agent/service/register`).
  3. `${P}-travel-agent` queries Consul (`GET /v1/catalog/service/currency-agent`) using a Cloud Run OIDC token, resolves the live Agent Card URL, and instantiates `RemoteA2aAgent` with `httpx.AsyncClient(auth=CloudRunIAMAuth(card_url))`.
- **Lab 3 Checkpoint:** *"I'm flying to Tokyo tomorrow — what's the weather and how much is 500 USD in JPY?"* → Consul lookup → A2A v1.0 → MCP → unified Tokyo Travel Briefing.

---

## Slide 11: Lab 4 — Vendor-Neutral Observability with OpenTelemetry & Arize Phoenix
- **Solving the Multi-Agent Black Box:** Logs alone cannot reconstruct nested agent loops, A2A network hops, MCP tool arguments, or per-turn token costs.
- **Our OSS Tracing Pipeline:**
  - **Auto-Instrumentation:** `openinference-instrumentation-google-adk` (`GoogleADKInstrumentor`) captures ADK reasoning loops, prompts, responses, and tool spans automatically.
  - **Cross-Service W3C `traceparent` Propagation:** `HTTPXClientInstrumentor` + Starlette middleware stitches `travel-agent` → `currency-agent` (A2A) → `currency-mcp-server` (MCP) into one single waterfall trace.
  - **Arize Phoenix on Cloud Run (`${P}-phoenix`):** Pre-built `arizephoenix/phoenix:latest` deployed in ~15s behind Cloud Run IAM.
- **Production Cloud Run + Phoenix Auth Pattern:**
  - Set `PHOENIX_ENABLE_AUTH=false` (Cloud Run IAM enforces auth at the perimeter) and export OTLP traces using **`X-Serverless-Authorization: Bearer <oidc-token>`** so Cloud Run validates and strips the header without colliding with Phoenix's `Authorization` parser.
- **Token, Latency & Cost Telemetry:** Structured JSON logs + OTel span attributes track `latency_ms`, `prompt_tokens`, `completion_tokens`, and `estimated_cost_usd` per model turn.

---

## Slide 12: Lab 4 — Defense-in-Depth OSS Guardrails (Presidio + ShieldGemma 2B)
- **Portable Code-Level Guardrails via ADK Lifecycle Callbacks (Zero Proprietary AI Firewalls):**
  1. **`before_model_callback` — Loop Cap:** Enforces `MAX_MODEL_CALLS` per session to stop infinite reasoning or delegation loops.
  2. **`before_model_callback` — Microsoft Presidio PII Redaction:** Scans and masks `EMAIL_ADDRESS`, `CREDIT_CARD`, `PHONE_NUMBER`, and `US_SSN` locally in ~15 ms (tiny 12 MB `en_core_web_sm` spaCy model — zero PyTorch bloat in participant containers!) *before* prompts reach Gemma 4.
  3. **`before_model_callback` — ShieldGemma 2B Safety & Prompt-Injection Judge:** Calls `shieldgemma:2b` co-hosted on the shared Ollama GPU to evaluate prompts against Dangerous Content & Prompt Injection policies. Violating prompts are blocked cleanly before any LLM generation or tool execution.
  4. **`after_model_callback` — Output Scrub & Telemetry:** Redacts any residual PII in model outputs and records latency/token/cost metrics onto the active OTel span.

---

## Slide 13: Lab 4 — Error Recovery & Chaos Testing in Action
- **Real Systems Fail:** Upstream FX APIs rate-limit, downstream MCP servers go down, and remote A2A agents time out.
- **Resilience Pattern:** ADK `on_tool_error_callback` catches tool and remote-agent failures, tags the OpenTelemetry span with `error.graceful_fallback=true`, and returns structured guidance instead of raising unhandled 500s.
- **Live Chaos Test (`SIMULATE_OUTAGE=true` on MCP):**
  - User asks: *"What is the weather in Tokyo and how much is 200 USD in EUR?"*
  - Result: `travel_agent` still delivers the live Tokyo weather forecast & packing advice, and politely explains that the live FX provider is temporarily unreachable — **zero crashes, zero hallucinated exchange rates.**

---

## Slide 14: Operating Open Models on Cloud Run GPU (Platform & Cost Sizing)
- **Co-Hosting Two Open Models on 1× NVIDIA L4 (24 GB VRAM):**
  - `gemma4:e4b` (Q4_K_M, ~6.5 GB) + `shieldgemma:2b` (Q4_K_M, ~1.7 GB) = **~8.2 GB total**, leaving **~15.8 GB VRAM** for parallel KV cache slots (`OLLAMA_MAX_LOADED_MODELS=2`, `OLLAMA_NUM_PARALLEL=4..6`, `OLLAMA_KEEP_ALIVE=-1`).
  - **Measured Speed on Cloud Run L4:** ~138 tokens/sec generation; multi-turn MCP tool loops finish in ~6–15s!
- **Cold-Start & Autoscaling Best Practices:**
  - Bake weights into the container image during Cloud Build (no runtime model downloads).
  - Keep **Artifact Registry and Cloud Run GPU in the exact same region** (e.g., `europe-west4`) so autoscaled instances boot fast without cross-region image pulls.
  - For a **40-person live workshop:** Scale `--min-instances=2 --max-instances=4` during class (12–24 parallel GPU slots), then `./scale-workshop.sh down` (`--min-instances=0`) immediately after class for $0 idle GPU billing.
- **Shared-Project Isolation:** Strict `${PARTICIPANT_ID}-` prefixing on all Cloud Run services and Service Accounts (`<= 30` chars) safely isolates 40+ developers in one GCP project.

---

## Slide 15: Key Takeaways & Production Upgrade Path
- **What You Built Today:** A complete 3-tier, IAM-secured, dynamically discovered, OTel-traced, guardrail-protected multi-agent system running on open models and Cloud Run.
- **5 Production Habits to Take Back to Work:**
  1. Keep core agent code vendor-neutral behind an OpenAI-compatible model adapter (`LiteLlm`).
  2. Never expose internal MCP or A2A services publicly — use per-service Service Accounts, OIDC tokens, and scoped tool authorization.
  3. Replace hardcoded URLs with dynamic A2A discovery (Consul + Agent Cards).
  4. Ship OpenTelemetry tracing (Arize Phoenix), PII redaction (Presidio), open-weights safety checks (ShieldGemma), and loop budgets from day one.
  5. Chaos-test your downstream tool dependencies so partial outages degrade gracefully.
- **Next Steps for Enterprise Production:**
  - Back Arize Phoenix with Cloud SQL (PostgreSQL) via `PHOENIX_SQL_DATABASE_URL`
  - Upgrade Consul from single-node dev mode to a multi-node HA cluster
  - Add automated ADK evaluation suites in CI/CD before promoting prompt or model upgrades
