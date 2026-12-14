# Build AI Agents: From Local to Production Cloud

A hands-on, 4-hour engineering workshop teaching how to build vendor-neutral AI agents locally with open models and evolve them incrementally into a secure, observable, multi-agent system on **Google Cloud Run** — using **open standards and open-source tools** throughout.

> **Architecture Principle:** The only cloud-specific runtime used in this workshop is **Google Cloud Run** (with standard IAM & Service Accounts). Everything else — **ADK**, **LiteLLM**, **LM Studio**, **Ollama**, **Gemma 4**, **ShieldGemma**, **MCP**, **A2A**, **HashiCorp Consul**, **Microsoft Presidio**, **OpenTelemetry**, and **Arize Phoenix** — is open-source and portable.

---

## Architecture Overview

Every lab builds directly on the previous lab's codebase, evolving a single local agent into a 3-tier multi-agent architecture inspired by Google's MCP + A2A + ADK codelabs:

```mermaid
flowchart LR
    User["User / ADK Web UI"] --> Travel["${P}-travel-agent\n(ADK Orchestrator + in-process weather_agent)\n+ Presidio & ShieldGemma Guardrails"]
    Travel -- "1. Discover A2A Card\n(Cloud Run IAM)" --> Consul["${P}-consul\n(HashiCorp Consul)"]
    Travel -- "2. Authenticated A2A\n(OIDC Token)" --> Currency["${P}-currency-agent\n(ADK + to_a2a())"]
    Currency -- "3. Authenticated MCP\n(Streamable HTTP + Scope)" --> MCP["${P}-currency-mcp-server\n(FastMCP + Frankfurter API)"]
    Travel -- "LLM & Safety\n(Cloud Run IAM)" --> Ollama["shared-gemma4-ollama\n(Gemma 4 + ShieldGemma 2B on L4 GPU)"]
    Currency -- "LLM\n(Cloud Run IAM)" --> Ollama
    Travel -. "OTel / OpenInference" .-> Phoenix["${P}-phoenix\n(Arize Phoenix)"]
    Currency -. "OTel / OpenInference" .-> Phoenix
    MCP -. "OTel Traces" .-> Phoenix
```

*(Every participant deploys into a shared GCP project using a unique `PARTICIPANT_ID` prefix `${P}` so all Cloud Run services and Service Accounts stay completely isolated.)*

---

## Workshop Curriculum (4 Hours)

| Module | Time | What You Build | Link |
|---|---|---|---|
| **Pre-Flight** | Before class | Install LM Studio + Gemma 4, Python 3.11+, `uv`, `gcloud` | [Prerequisites](docs/00-prerequisites.md) |
| **Lab 1** | 45 min | Local `currency-agent` with ADK + LiteLLM + LM Studio (zero cloud) | [Lab 1 Guide](labs/lab1-local-agent/README.md) |
| **Lab 2** | 50 min | Move to Cloud Run + shared Gemma 4 + secured `currency-mcp-server` + IAM & scoped tools | [Lab 2 Guide](labs/lab2-cloud-mcp-iam/README.md) |
| **Lab 3** | 75 min | Expose `currency-agent` over A2A, register in **HashiCorp Consul**, build & deploy `travel-agent` (with `weather_agent`) | [Lab 3 Guide](labs/lab3-multi-agent-a2a/README.md) |
| **Lab 4** | 45 min | Add **Arize Phoenix** (OpenTelemetry) tracing, token/cost tracking, **Presidio + ShieldGemma** guardrails & chaos recovery | [Lab 4 Guide](labs/lab4-production-observability/README.md) |
| **Teardown** | 10 min | Clean up your prefixed Cloud Run services & Service Accounts | [Teardown Script](scripts/teardown-participant.sh) |

---

## Repository Structure

```text
.
├── README.md                              # This file
├── workshopdescription.md                 # Official workshop syllabus
├── docs/
│   ├── 00-prerequisites.md                # Participant & instructor setup checklist
│   ├── 01-instructor-guide.md             # Instructor runbook, pacing & shared GCP setup
│   └── architecture.md                    # Deep-dive architecture & lab-by-lab evolution
├── instructor/
│   └── shared-gemma/                      # Scripts to deploy shared Gemma 4 + ShieldGemma 2B on Cloud Run GPU
├── labs/
│   ├── lab1-local-agent/                  # Lab 1: starter/ + solution/ + README.md
│   ├── lab2-cloud-mcp-iam/                # Lab 2: starter/ + solution/ + scripts/deploy.sh
│   ├── lab3-multi-agent-a2a/              # Lab 3: starter/ + solution/ + scripts/deploy.sh
│   └── lab4-production-observability/     # Lab 4: starter/ + solution/ + scripts/deploy.sh
├── scripts/
│   ├── env.sh.example                     # Participant environment template (PARTICIPANT_ID, PROJECT_ID, ...)
│   ├── check-prereqs.sh                   # Automated local readiness check
│   └── teardown-participant.sh            # Deletes ONLY your prefixed resources in the shared GCP project
└── slides/
    └── notebooklm-source.md               # Structured slide deck source for NotebookLM
```

---

## Quick Start for Participants

1. **Before the workshop:** Complete [docs/00-prerequisites.md](docs/00-prerequisites.md) and run:
   ```bash
   ./scripts/check-prereqs.sh
   ```
2. **At the start of the workshop:** Configure your unique prefix:
   ```bash
   cp scripts/env.sh.example .env.workshop
   # Edit .env.workshop with your PARTICIPANT_ID, PROJECT_ID, REGION, and GEMMA_SERVICE_URL
   source .env.workshop
   ```
3. **Start Lab 1:** Open [labs/lab1-local-agent/README.md](labs/lab1-local-agent/README.md).

## Quick Start for Instructors

See [docs/01-instructor-guide.md](docs/01-instructor-guide.md) and [instructor/shared-gemma/README.md](instructor/shared-gemma/README.md) to deploy the shared **Gemma 4 + ShieldGemma 2B** Ollama Cloud Run GPU instance and prepare the shared GCP project.
