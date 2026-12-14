# Workshop Prerequisites

Please complete **Part A (Participants)** at least 24 hours before the workshop so we don't spend live session time downloading model weights, CLIs, or Python packages. *(A standalone attendee-only handout is also available in [WORKSHOP_PREREQUISITES.md](../WORKSHOP_PREREQUISITES.md).)*

---

## Part A: Participant Prerequisites

### 1. Google Account for Shared Cloud Access
We will use a **shared Google Cloud project** during the workshop for Cloud Run deployments, shared Gemma 4 GPU inference, service discovery, and observability — **no personal GCP billing account is required.**
- Make sure you know which **Google email address** you registered with (or reply to the organizer with your Google account email if you registered with a non-Google address) so permissions can be granted ahead of time.

### 2. Hardware, OS & Network
- **OS:** macOS (Apple Silicon recommended), Linux, or Windows 11 (**WSL2** recommended, or **Git Bash**, to run `.sh` scripts).
- **RAM:** **16 GB recommended** (8 GB minimum for `gemma-4-e2b`).
- **Free Disk Space:** At least **10 GB free** (for LM Studio, Gemma 4 GGUF weights, and Python packages).
- **Network:** Outbound HTTPS access to `github.com`, `pypi.org`, `*.googleapis.com`, and `*.run.app`.

### 3. Required CLI & Developer Tools
- **`git`:** `git --version`
- **`curl`:** `curl --version`
- **`jq`:** `jq --version` (`brew install jq` on macOS, `sudo apt-get install -y jq` on Ubuntu/WSL2, `winget install jqlang.jq` on Windows)
- **Python 3.11 or 3.12:** `python3 --version`
- **`uv` (Python package & environment manager):**
  - macOS / Linux / WSL2: `curl -LsSf https://astral.sh/uv/install.sh | sh`
  - Windows (PowerShell): `powershell -ExecutionPolicy ByPass -c "irm https://astral.sh/uv/install.ps1 | iex"`
  - Verify: `uv --version`
- **Google Cloud CLI (`gcloud`):** [Install guide](https://cloud.google.com/sdk/docs/install), then log in:
  ```bash
  gcloud auth login
  gcloud auth application-default login
  ```
- **Code Editor:** VS Code, Cursor, PyCharm, or preferred editor.
- **Docker *(Optional)*:** Only needed if running Consul locally in Lab 3 (Cloud Run builds run remotely in Cloud Build).

### 4. LM Studio + Open Gemma 4 Model (Lab 1 Local Agent)
1. Download and install **[LM Studio](https://lmstudio.ai/)**.
2. Search for and download **Gemma 4** ahead of time:
   - **Recommended (16 GB+ RAM):** `gemma-4-e4b-it` (4-bit quantized, ~4–5 GB)
   - **Lightweight fallback (8–16 GB RAM):** `gemma-4-e2b-it` (or `gemma-3-4b-it`)
3. Load the model, verify **Tool Calling** is enabled, and start the **Developer (Local Server)** on **`http://localhost:1234`**.
4. Verify and note your model ID:
   ```bash
   curl -s http://localhost:1234/v1/models | jq
   ```
> *Low-RAM fallback:* If your laptop cannot run Gemma 4 locally, you can still complete Lab 1 using the shared Gemma 4 GPU endpoint hosted on Google Cloud.

### 5. Clone the Repo, Pre-Install Libraries & Run Pre-Flight Check
```bash
git clone <YOUR_REPO_URL> packt-workshop
cd packt-workshop

uv venv --python 3.12
source .venv/bin/activate   # Windows PowerShell: .venv\Scripts\Activate.ps1
uv pip install \
  "google-adk[a2a,mcp]>=1.14.0" \
  "mcp>=1.9.0,<2.0.0" \
  litellm httpx google-auth requests uvicorn python-dotenv \
  opentelemetry-sdk opentelemetry-exporter-otlp-proto-http \
  opentelemetry-instrumentation-httpx openinference-instrumentation-google-adk

adk --version
./scripts/check-prereqs.sh
```
Make sure every required check shows `[PASS]` before the live session starts!

---

## Part B: Instructor Prerequisites

Before the workshop day, the instructor needs:

1. **A Dedicated GCP Project with Billing Enabled** (easy to audit and clean up afterward).
2. **Cloud Run GPU Quota (NVIDIA L4, Non-Zonal Redundancy):**
   - Verify at least **4 NVIDIA L4 GPUs** in your target Cloud Run GPU region (e.g., `europe-west4` or `us-central1`) so a 40-person class can autoscale smoothly across 2–4 GPU instances.
   - Keep **Artifact Registry and Cloud Run in the exact same region** so autoscaled GPU instances boot fast without cross-region image pulls.
3. **APIs Enabled** (automated by `instructor/shared-gemma/deploy-gemma.sh`):
   - `run.googleapis.com`, `cloudbuild.googleapis.com`, `artifactregistry.googleapis.com`, `iam.googleapis.com`, `iamcredentials.googleapis.com`.
4. **Participant IAM Access to the Shared GCP Project:**
   - Collect participants' Google account emails (or add them to a Workshop Google Group).
   - Run `instructor/shared-gemma/setup-project-iam.sh` to grant the workshop roles and `roles/run.invoker` on `shared-gemma4-ollama`.
5. **Pre-deployed Shared Gemma 4 + ShieldGemma 2B Service:**
   - Run `PROJECT_ID=... REGION=europe-west4 ./instructor/shared-gemma/deploy-gemma.sh` at least 1 day before class and verify with `./smoke-test.sh`.
   - 15 minutes before class, run `./scale-workshop.sh up` (`--min-instances=2 --max-instances=4` recommended for ~40 attendees).
   - Immediately after class, run `./scale-workshop.sh down` (`--min-instances=0`) or `./teardown.sh` to stop GPU billing.
