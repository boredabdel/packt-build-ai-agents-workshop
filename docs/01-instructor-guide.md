# Instructor / Facilitator Guide & Runbook

This runbook covers everything needed to prepare, facilitate, troubleshoot, and tear down the 4-hour **Build AI Agents: From Local to Production Cloud** workshop for up to **~40 participants** in a **single shared GCP project** (`workshops-playground`).

---

## 1. Timeline & Pacing (4 Hours = 240 Minutes)

| Block | Duration | Focus | Checkpoint |
|---|---|---|---|
| **0. Kickoff & Architecture** | 15 min | Portability Principle, 3-tier topology (`currency-mcp-server` → `currency-agent` → `travel-agent`), assign/verify `PARTICIPANT_ID` | Everyone has `source .env.workshop` working |
| **1. Lab 1 — Local Agent** | 45 min | ADK + LiteLLM + LM Studio + Gemma 4 (`currency-agent` with local FX tool & session state, `adk web`) | Agent answers FX questions locally with zero cloud calls *(low-RAM fallback: point at shared Gemma 4)* |
| **Break 1** | 10 min | — | Instructor shares `PROJECT_ID`, `REGION`, and `GEMMA_SERVICE_URL` in chat |
| **2. Lab 2 — Cloud Run + Secure MCP + IAM** | 50 min | Extract `currency-mcp-server`, switch LLM to shared Gemma 4 (env vars only!), deploy both with `--no-allow-unauthenticated`, dedicated SAs, OIDC tokens, dynamic scope elevation (`currency:elevated`) | Unauth MCP returns `403`; `${P}-currency-agent` completes standard FX & bulk treasury quote (~6–10s) |
| **Break 2** | 10 min | — | Anyone behind can deploy `labs/lab2-cloud-mcp-iam/solution` to catch up instantly |
| **3. Lab 3 — Multi-Agent A2A + Consul Discovery** | 60 min | Deploy `${P}-consul`, expose `${P}-currency-agent` via `to_a2a()` + Consul registration, build & deploy `${P}-travel-agent` (`weather_agent` + Consul-discovered `RemoteA2aAgent` wrapped in `AgentTool`) | `travel-agent` answers combined Tokyo weather + 500 USD → JPY briefing across Cloud Run |
| **4. Lab 4 — Production Observability & Guardrails** | 40 min | Deploy `${P}-phoenix` (`PHOENIX_ENABLE_AUTH=false`), enable OTel/OpenInference (`X-Serverless-Authorization`), add **Microsoft Presidio** (PII) + **ShieldGemma 2B** (safety) callbacks, run `test-guardrails-and-chaos.sh` + `SIMULATE_OUTAGE=true` chaos test | Live traces visible in Arize Phoenix; PII scrubbed; hacking prompt blocked; weather works during MCP outage |
| **5. Wrap-up & Teardown** | 10 min | Recap, Q&A, every participant runs `./scripts/teardown-participant.sh` | Clean project; instructor runs `./scale-workshop.sh down` |

---

## 2. Shared GCP Project Strategy & Naming Convention

Because all ~40 participants deploy into **one shared GCP project**, every deploy script sources [scripts/common.sh](../scripts/common.sh) and enforces a strict `PARTICIPANT_ID` prefix (`^[a-z][a-z0-9]{1,9}$`, 2–10 lowercase alphanumeric chars starting with a letter, e.g., `alice`, `u07`, `abdel`).

### Per-Participant Resources (5 Cloud Run Services + 3 Service Accounts)
| Resource Type | Name Pattern | Max Length | Notes |
|---|---|---|---|
| Cloud Run (Lab 2) | `${P}-currency-mcp-server` | 30 chars | FastMCP (`mcp<2`, `enable_dns_rebinding_protection=False`) |
| Cloud Run (Lab 2–3) | `${P}-currency-agent` | 25 chars | A2A v1.0 server (`to_a2a()`) registered in Consul |
| Cloud Run (Lab 3) | `${P}-consul` | 17 chars | Pre-built `hashicorp/consul:1.20` (~15s deploy, no build) |
| Cloud Run (Lab 3–4) | `${P}-travel-agent` | 23 chars | Root orchestrator (`AgentTool` for `weather_agent` + `currency_agent`) |
| Cloud Run (Lab 4) | `${P}-phoenix` | 18 chars | Pre-built `arizephoenix/phoenix:latest` (`PHOENIX_ENABLE_AUTH=false`) |
| Service Account (MCP) | `${P}-mcp-sa` | 17 chars *(GCP max: 30)* | Identity for `${P}-currency-mcp-server` |
| Service Account (Currency) | `${P}-curr-sa` | 18 chars *(GCP max: 30)* | Invokes MCP, Consul, Phoenix, `shared-gemma4-ollama` |
| Service Account (Travel) | `${P}-trvl-sa` | 18 chars *(GCP max: 30)* | Invokes Currency A2A, Consul, Phoenix, `shared-gemma4-ollama` (**NO direct MCP access**) |

### Shared Instructor Resource (1 Cloud Run GPU Service)
- **`shared-gemma4-ollama`** in **`europe-west4`** (NVIDIA L4 24 GB VRAM, `8 vCPU`, `32 GiB RAM`, `--no-gpu-zonal-redundancy`, `--no-cpu-throttling`, `--no-allow-unauthenticated`).
- Bakes **both** models into the container image via Cloud Build:
  - `gemma4:e4b` (~6.5 GB Q4_K_M, native `tools` + `thinking`, ~138 tok/s on L4)
  - `shieldgemma:2b` (~1.7 GB Q4_K_M, safety & prompt-injection judge for Lab 4)
- Both stay resident in VRAM simultaneously (`OLLAMA_MAX_LOADED_MODELS=2`, `OLLAMA_KEEP_ALIVE=-1`, `OLLAMA_NUM_PARALLEL=4`).
- **Same-Region Rule:** Always keep Artifact Registry (`workshop-agents`) and Cloud Run GPU in the **exact same region** (`europe-west4`) so autoscaled GPU instances start fast without cross-region image pulls.

---

## 3. Attendee GCP IAM Permissions (Shared Project)

Grant every attendee (ideally via a single Google Group, e.g. `group:packt-workshop@yourdomain.com`, or individual `user:` emails) these exact roles using [setup-project-iam.sh](../instructor/shared-gemma/setup-project-iam.sh):

| Scope | IAM Role | Why Attendees Need It |
|---|---|---|
| **Project** | `roles/run.admin` | Deploy their 5 prefixed Cloud Run services & bind `roles/run.invoker` between their SAs |
| **Project** | `roles/iam.serviceAccountAdmin` | Create & delete their 3 prefixed Service Accounts (`${P}-mcp-sa`, `${P}-curr-sa`, `${P}-trvl-sa`) |
| **Project** | `roles/iam.serviceAccountUser` | Attach their Service Accounts to their Cloud Run services (`--service-account=...`) |
| **Project** | `roles/cloudbuild.builds.editor` | Trigger Cloud Build remotely via `gcloud run deploy --source` |
| **Project** | `roles/artifactregistry.writer` | Push container images built by `--source` into `cloud-run-source-deploy` |
| **Project** | `roles/storage.objectAdmin` | Upload source tarballs to the Cloud Build GCS staging bucket |
| **Project** | `roles/logging.viewer` | Inspect their Cloud Run logs (Presidio redaction, ShieldGemma blocks, cost telemetry) |
| **Service (`shared-gemma4-ollama`)** | `roles/run.invoker` | Test `shared-gemma4-ollama` directly (and fallback for Lab 1 on low-RAM laptops) |

> **Important:** Remind attendees to run `./scripts/teardown-participant.sh` at the end — it strictly deletes only services and Service Accounts matching their own `PARTICIPANT_ID`.

---

## 4. Pre-Workshop Setup Checklist (Day Before)

```bash
cd instructor/shared-gemma

export PROJECT_ID="workshops-playground"
export REGION="europe-west4"

# 1. Deploy shared Gemma 4 + ShieldGemma 2B on Cloud Run GPU (same-region AR + Cloud Run!)
#    (If already deployed, skip straight to step 2.)
./deploy-gemma.sh

# 2. Smoke-test both gemma4:e4b (with tool calling) and shieldgemma:2b via Cloud Run IAM
./smoke-test.sh

# 3. Grant workshop attendees access to the shared GCP project
#    Recommended: add attendees to a Google Group and run once:
./setup-project-iam.sh "group:packt-workshop@yourdomain.com"
#    Or pass individual Google emails:
# ./setup-project-iam.sh "user:alice@gmail.com" "user:bob@gmail.com"
```

### Workshop Day — 15 Minutes Before Class
```bash
cd instructor/shared-gemma
export PROJECT_ID="workshops-playground"
export REGION="europe-west4"

# Warm 2 NVIDIA L4 GPUs (scales up to 4 GPUs on bursts for 40 attendees!)
./scale-workshop.sh up

# Run smoke-test once to pre-load BOTH gemma4:e4b and shieldgemma:2b into VRAM
./smoke-test.sh
```

Share these values in workshop chat at the start of Lab 2:
```bash
export PROJECT_ID="workshops-playground"
export REGION="europe-west4"
export GEMMA_SERVICE_URL="https://shared-gemma4-ollama-7f2jb33xsa-ez.a.run.app"
export CLOUD_LLM_MODEL="gemma4:e4b"
export GUARD_MODEL="shieldgemma:2b"
```

### Workshop Day — Immediately After Class
```bash
cd instructor/shared-gemma
export PROJECT_ID="workshops-playground"
export REGION="europe-west4"

# Scale GPU back to zero immediately to stop GPU billing
./scale-workshop.sh down

# Optional: verify no leftover participant services remain
gcloud run services list --project="${PROJECT_ID}" --region="${REGION}"

# Permanent cleanup once the workshop series ends:
# ./teardown.sh
```

---

## 5. Live-Workshop Troubleshooting Cheat Sheet

| Symptom | Root Cause | Fast Fix |
|---|---|---|
| LM Studio returns 404 or no tool call in Lab 1 | Wrong `LLM_MODEL` string or local server stopped | Run `curl -s http://localhost:1234/v1/models \| jq` and copy exact `id` into `.env`; confirm tool calling is enabled |
| First Cloud Run LLM call takes 2–3 minutes | GPU instance cold-loaded model weights from container disk into VRAM | Always run `./scale-workshop.sh up` + `./smoke-test.sh` **15 min before class** so weights are already resident in VRAM! |
| `403 Forbidden` calling `shared-gemma4-ollama` | Participant's SA missing `roles/run.invoker` on `shared-gemma4-ollama` | Run `instructor/shared-gemma/grant-participant-access.sh <PARTICIPANT_ID>` |
| `PARTICIPANT_ID` rejected by deploy script | Contains uppercase, hyphens, underscores, or >10 chars | Use 2–10 lowercase alphanumeric chars starting with a letter (e.g. `alice`, `dev04`) |
| `401 Invalid token` from Arize Phoenix | `PHOENIX_ENABLE_AUTH` enabled or `Authorization` header forwarded | Already fixed in Lab 4 (`PHOENIX_ENABLE_AUTH=false` + `X-Serverless-Authorization` in OTLP exporter); verify with `gcloud run services describe ${P}-phoenix` |
| `421 Misdirected Request` from MCP server | `FastMCP` default localhost DNS rebinding check | Already fixed in Labs 2 & 4 (`host="0.0.0.0"`, `TransportSecuritySettings(enable_dns_rebinding_protection=False)`) |
| Consul / Phoenix / Agent UI returns `403` in browser | Services are `--no-allow-unauthenticated` by design | Always open UIs via `gcloud run services proxy <service> --project=$PROJECT_ID --region=$REGION --port=<port>` |
| Attendee falls behind between labs | Missed edits in an earlier lab | Every lab has a complete, tested `solution/` folder — run `./scripts/deploy.sh solution` to catch up cleanly in ~3 minutes |
