# Workshop Prerequisites: Build AI Agents — From Local to Production Cloud

Please complete these steps **at least 24 hours before the workshop** so we don't spend live session time downloading large model weights, CLIs, or Python packages.

---

## 1. Google Account for Shared Cloud Access (Action Required Ahead of Time)

We will use a **shared Google Cloud project** during the workshop for Cloud Run deployments, shared Gemma 4 GPU inference, service discovery, and observability — **you do not need your own GCP billing account.**

- Make sure you know which **Google email address** you registered with.
- If you registered with a non-Google email address, **reply to the workshop organizer with your Google account email** ahead of time so we can grant your account permissions before class starts.

---

## 2. Hardware, OS & Network Requirements

- **Operating System:** macOS (Apple Silicon recommended), Linux, or Windows 11.
  - **Windows users:** Please install **WSL2 (Ubuntu)** (recommended) or **Git Bash** so you can run the workshop `.sh` deployment and verification scripts smoothly.
- **RAM:** **16 GB recommended** (8 GB minimum for smaller Gemma 4 variants; see the cloud GPU fallback note in Section 4).
- **Disk Space:** At least **10 GB free** (for LM Studio, Gemma 4 GGUF weights, and Python packages).
- **Browser:** Any modern browser (Chrome, Firefox, Edge, Safari) for `adk web`, HashiCorp Consul UI, and Arize Phoenix UI.
- **Network / Corporate VPN:** Ensure outbound HTTPS access to `github.com`, `pypi.org`, `*.googleapis.com`, and `*.run.app`. If you use a corporate laptop with a strict VPN/proxy, test `git`, `uv`, and `gcloud` ahead of time.

---

## 3. Install Required CLI & Developer Tools

Please install and verify every tool below:

### 3.1. Core Command-Line Utilities (`git`, `curl`, `jq`)
- **`git`** — required to clone the workshop repository.
  - Verify: `git --version`
- **`curl`** — required to test LM Studio, MCP, A2A Agent Cards, Consul, and Cloud Run endpoints.
  - Verify: `curl --version`
- **`jq`** — used to inspect and pretty-print JSON payloads (LM Studio models, A2A Agent Cards, Consul service metadata, ADK responses).
  - **macOS:** `brew install jq`
  - **Ubuntu / Debian / WSL2:** `sudo apt-get update && sudo apt-get install -y git curl jq`
  - **Windows (PowerShell):** `winget install jqlang.jq`
  - Verify: `jq --version`

### 3.2. Python 3.11 or 3.12 & `uv` (Package Manager)
- **Python 3.11+** (3.11 or 3.12 recommended): `python3 --version`
- **`uv`** (fast Python environment & package manager):
  - **macOS / Linux / WSL2:**
    ```bash
    curl -LsSf https://astral.sh/uv/install.sh | sh
    ```
  - **Windows (PowerShell):**
    ```powershell
    powershell -ExecutionPolicy ByPass -c "irm https://astral.sh/uv/install.ps1 | iex"
    ```
  - Verify: `uv --version`

### 3.3. Google Cloud CLI (`gcloud`) (Required for Labs 2–4)
1. Install from: [https://cloud.google.com/sdk/docs/install](https://cloud.google.com/sdk/docs/install)
2. Verify installation: `gcloud --version`
3. Log in with the **same Google account** you shared for workshop access:
   ```bash
   gcloud auth login
   gcloud auth application-default login
   ```
4. Once the instructor shares the workshop `PROJECT_ID` and `REGION` at the start of class, you will set:
   ```bash
   gcloud config set project YOUR_WORKSHOP_PROJECT_ID
   gcloud config set run/region YOUR_WORKSHOP_REGION
   ```

### 3.4. Code Editor & Optional Tools
- **Code Editor:** VS Code, Cursor, PyCharm, or your preferred editor.
- **Docker *(Optional)*:** Not required for Cloud Run (all container builds run remotely in Google Cloud Build). Only needed if you want to run HashiCorp Consul locally on your laptop during Lab 3's optional local test.

---

## 4. LM Studio + Open Gemma 4 Model (For Lab 1 Local Agent)

1. Download and install **[LM Studio](https://lmstudio.ai/)**.
2. Open LM Studio → **Discover (Search)** tab and download a **Gemma 4** GGUF model ahead of time:
   - **Recommended (16 GB+ RAM):** `gemma-4-e4b-it` (4-bit quantized, ~4–5 GB)
   - **Lightweight fallback (8–16 GB RAM):** `gemma-4-e2b-it` (or `gemma-3-4b-it`)
3. Load the model in LM Studio and ensure **Tool / Function Calling** is enabled (Gemma 4 supports native tool calling).
4. Open the **Developer (Local Server)** tab and click **Start Server** on port `1234`.
5. Verify the OpenAI-compatible local server responds and note the exact model `id`:
   ```bash
   curl -s http://localhost:1234/v1/models | jq
   ```

> **Low-RAM Laptop Fallback:** If your laptop does not have enough RAM or disk space to run Gemma 4 locally, you will still be able to complete Lab 1 by pointing your local agent at the shared Gemma 4 GPU endpoint we host on Google Cloud!

---

## 5. Pre-Install Python Libraries & Verify ADK

Create a working folder and pre-install the workshop Python packages before the session so your local `uv` package cache is warmed and `adk` is verified:

```bash
mkdir packt-workshop-agents && cd packt-workshop-agents
uv venv --python 3.12
source .venv/bin/activate   # On Windows PowerShell: .venv\Scripts\Activate.ps1

uv pip install \
  "google-adk[a2a,mcp]>=1.14.0" \
  "mcp>=1.9.0,<2.0.0" \
  litellm \
  httpx \
  google-auth \
  requests \
  uvicorn \
  python-dotenv \
  opentelemetry-sdk \
  opentelemetry-exporter-otlp-proto-http \
  opentelemetry-instrumentation-httpx \
  openinference-instrumentation-google-adk

# Verify the ADK CLI works
adk --version
```

---

## Quick Checklist Before Joining the Live Session

- [ ] Google account email confirmed with the workshop organizer
- [ ] `git`, `curl`, `jq`, and Bash (or WSL2 / Git Bash on Windows) installed
- [ ] Python 3.11/3.12 and `uv` installed
- [ ] `gcloud` CLI installed and logged in (`gcloud auth login` + `gcloud auth application-default login`)
- [ ] LM Studio installed, Gemma 4 downloaded & tested on `http://localhost:1234/v1` (or planning to use the cloud fallback)
- [ ] Python libraries pre-installed with `uv` and `adk --version` verified
