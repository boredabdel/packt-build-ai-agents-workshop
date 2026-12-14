# Lab 1: Bootstrap a Local Agent (Zero Cloud Dependencies)

**Duration:** ~45 minutes  
**Goal:** Build and run a working **Currency Agent** completely locally on your laptop using **Google ADK**, the **LiteLLM connector**, **LM Studio**, and an open **Gemma 4** model — with **no cloud account or API keys required**.

---

## What You Will Learn
1. **Agent Anatomy:** System instructions, tools ("skills"), and session memory (`ToolContext.state`).
2. **The Portability Principle:** Wiring ADK to any OpenAI-compatible model endpoint via `LiteLlm` so moving to Cloud Run in Lab 2 requires **zero agent code changes**.
3. **Interactive Debugging:** Running and inspecting tool calls with `adk web` and a Python test harness.

---

## Step 1: Verify LM Studio Is Running Gemma 4

1. Open **LM Studio**, load your **Gemma 4** model (e.g., `gemma-4-e4b-it` or `gemma-4-e2b-it`), and click **Start Server** on the **Developer** tab.
2. Confirm the server responds and copy the exact model `id`:
   ```bash
   curl -s http://localhost:1234/v1/models | python3 -m json.tool
   ```

---

## Step 2: Set Up Your Lab 1 Workspace

```bash
cd labs/lab1-local-agent/starter
cp .env.example .env
```

Edit `.env` and set `LLM_MODEL` to the exact model ID returned by LM Studio:
```env
LLM_API_BASE=http://localhost:1234/v1
LLM_MODEL=google/gemma-4-e4b
LLM_API_KEY=lm-studio
```

Install dependencies with `uv`:
```bash
uv sync
```

---

## Step 3: Complete the `TODO`s in `starter/`

Open these two files and implement the marked `# TODO` sections (refer to `../solution/` if you get stuck):

1. **`currency_agent/llm_config.py`**
   - Return a `LiteLlm` instance configured from `LLM_MODEL`, `LLM_API_BASE`, and `LLM_API_KEY`.
   - Notice the `openai/` prefix in `LiteLlm(model=f"openai/{model_name}", ...)`: this tells LiteLLM to speak the standard OpenAI `/v1/chat/completions` protocol, which **both LM Studio (local)** and **Ollama (Cloud Run)** implement natively!
2. **`currency_agent/agent.py`**
   - Wire `root_agent = Agent(...)` with:
     - `model=create_llm()`
     - Clear system instructions restricting the agent to currency conversion and remembering user preferences
     - Both tools: `get_exchange_rate` and `save_preferred_currency`

---

## Step 4: Test Your Local Agent

### Option A — Automated CLI Smoke Test
```bash
uv run python test_agent.py
```
You should see the agent:
1. Call `get_exchange_rate(currency_from="USD", currency_to="EUR")`
2. Remember your preferred currency in session state across turns (`save_preferred_currency`)

### Option B — ADK Web UI (Recommended!)
```bash
uv run adk web
```
Open **`http://localhost:8000`**, select `currency_agent`, and try these prompts:
1. *"What is the exchange rate from USD to EUR today?"*
2. *"Convert 250 GBP to JPY."*
3. *"Remember that my home currency is EUR. Now tell me how much 100 USD is in my home currency."*

Inspect the **Events / Trace** tab in `adk web` to see the exact tool calls, arguments, and session state mutations happening locally on your laptop!

---

## Checkpoint Before Moving to Lab 2
- [ ] `currency_agent` runs locally via LM Studio with zero cloud dependencies
- [ ] Tool calls (`get_exchange_rate`, `save_preferred_currency`) execute cleanly
- [ ] Session state persists across conversation turns

👉 **Next:** [Lab 2 — Move to Cloud Run with Secure MCP Tools & IAM](../lab2-cloud-mcp-iam/README.md)
