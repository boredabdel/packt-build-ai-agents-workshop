# Lab 2: Move to Cloud Run with Secure MCP Tools & IAM

**Duration:** ~50 minutes  
**Builds on:** Lab 1 (`currency-agent`)  
**Goal:** Extract your currency tool into an independent **MCP Server**, switch `currency-agent` from LM Studio to the instructor's shared **Gemma 4 on Cloud Run** (with zero agent logic rewrite), and secure all service-to-service communication using **least-privilege Service Accounts, Cloud Run IAM OIDC tokens, and dynamic scope elevation**.

---

## What You Will Deploy (Prefixed with `${PARTICIPANT_ID}`)

| Service | Cloud Run Name | Service Account | Auth |
|---|---|---|---|
| Currency MCP Server | `${P}-currency-mcp-server` | `${P}-mcp-sa` | `--no-allow-unauthenticated` (only `${P}-curr-sa` can invoke) |
| Currency Agent | `${P}-currency-agent` | `${P}-curr-sa` | `--no-allow-unauthenticated` (calls MCP + `shared-gemma4-ollama` via OIDC) |

---

## Step 1: Configure Your Participant Environment

From the repository root:
```bash
cp scripts/env.sh.example .env.workshop
# Edit .env.workshop with your unique PARTICIPANT_ID (2-10 lowercase alphanumeric chars),
# plus PROJECT_ID, REGION, and GEMMA_SERVICE_URL from the instructor.
source .env.workshop
```

---

## Step 2: Complete the `TODO`s in `labs/lab2-cloud-mcp-iam/starter/`

Inspect the two sub-projects inside `starter/`:
1. **`currency_mcp_server/server.py`**
   - Standard MCP tool: `get_exchange_rate` (requires `currency:read`).
   - Privileged MCP tool: `get_treasury_bulk_quote` (requires `X-Tool-Scope: currency:elevated`).
   - Complete the `# TODO` inside `get_treasury_bulk_quote` to enforce scope elevation via `CURRENT_TOOL_SCOPE.get()`.
2. **`currency_agent/agent.py`**
   - Complete the `# TODO` inside `mcp_header_provider` to attach:
     - `Authorization: Bearer <OIDC token>` (via `get_cloud_run_id_token(MCP_SERVER_URL)`)
     - `X-Tool-Scope` from `readonly_context.state.get("tool_scope", "currency:read")`
   - Attach `McpToolset(connection_params=StreamableHTTPConnectionParams(url=...), header_provider=mcp_header_provider)` to `root_agent`.

*(Tip: Compare against `../solution/` at any time if you get stuck.)*

---

## Step 3: Test Locally First (Still Using LM Studio!)

Before deploying to Cloud Run, verify your MCP server + agent locally in two terminals:

**Terminal 1 — Start Currency MCP Server:**
```bash
cd labs/lab2-cloud-mcp-iam/starter/currency_mcp_server
uv sync
uv run python server.py
# Listens on http://localhost:8081/mcp
```

**Terminal 2 — Start Currency Agent (pointing at LM Studio + local MCP):**
```bash
cd labs/lab2-cloud-mcp-iam/starter/currency_agent
uv sync
export LLM_API_BASE="http://localhost:1234/v1"
export LLM_MODEL="google/gemma-4-e4b"
export LLM_AUTH_MODE="none"
export MCP_SERVER_URL="http://localhost:8081/mcp"
uv run adk web
```

Test both a standard conversion and a privileged bulk treasury quote (> $10,000) to see dynamic scope elevation in action!

---

## Step 4: Deploy Both Services to Cloud Run with Least-Privilege IAM

```bash
cd labs/lab2-cloud-mcp-iam
./scripts/deploy.sh starter
# (Or run `./scripts/deploy.sh solution` to deploy the reference checkpoint)
```

Notice what `deploy.sh` does automatically:
1. Creates dedicated Service Accounts `${P}-mcp-sa` and `${P}-curr-sa`.
2. Deploys `${P}-currency-mcp-server` with `--no-allow-unauthenticated`.
3. Grants **only** `${P}-curr-sa` `roles/run.invoker` on `${P}-currency-mcp-server` and `shared-gemma4-ollama`.
4. Deploys `${P}-currency-agent` pointing `LLM_API_BASE=${GEMMA_SERVICE_URL}/v1` and `LLM_AUTH_MODE=cloud_run_iam` — **zero changes to agent logic!**

---

## Step 5: Verify Authenticated Access on Cloud Run

1. **Prove unauthenticated requests are blocked (should return `403`):**
   ```bash
   MCP_URL=$(gcloud run services describe "${PARTICIPANT_ID}-currency-mcp-server" --region="$REGION" --format='value(status.url)')
   curl -i "${MCP_URL}/mcp"
   ```
2. **Open your Cloud Run Currency Agent securely using `gcloud run services proxy`:**
   ```bash
   gcloud run services proxy "${PARTICIPANT_ID}-currency-agent" \
     --project="${PROJECT_ID}" \
     --region="${REGION}" \
     --port=8080
   ```
3. Visit **`http://localhost:8080`** in your browser and test:
   - *"Convert 150 USD to EUR."* → calls `${P}-currency-mcp-server` via OIDC + `shared-gemma4-ollama`!
   - *"I need a bulk treasury quote for 50,000 USD to GBP for our conference hotel deposit."* → triggers dynamic scope elevation (`request_elevated_scope` → `X-Tool-Scope: currency:elevated`)!

---

## Checkpoint Before Moving to Lab 3
- [ ] `${P}-currency-mcp-server` rejects unauthenticated traffic (`403`)
- [ ] `${P}-currency-agent` runs on Cloud Run backed by `shared-gemma4-ollama`
- [ ] Standard FX lookup and elevated bulk quote both work end-to-end

👉 **Next:** [Lab 3 — Multi-Agent Network with A2A & HashiCorp Consul Discovery](../lab3-multi-agent-a2a/README.md)
