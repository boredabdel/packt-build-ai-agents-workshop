# Instructor Setup: Shared Gemma 4 + ShieldGemma 2B on Cloud Run GPU

This directory contains everything needed to deploy and operate the shared **Ollama** GPU service on **Google Cloud Run** for the entire class.

## Why This Design?
- **Both models baked into one container image:** `gemma4:e4b` (~6.5 GB Q4_K_M, ~138 tok/s on L4) + `shieldgemma:2b` (~1.7 GB Q4_K_M) fit comfortably together on a single **NVIDIA L4 (24 GB VRAM)** with `OLLAMA_MAX_LOADED_MODELS=2` and `OLLAMA_KEEP_ALIVE=-1`.
- **Zero cold-start weight downloads:** Weights are pulled during Cloud Build and stored in Artifact Registry in the **same region** as Cloud Run (`europe-west4` default).
- **Pure Cloud Run IAM security:** Deployed with `--no-allow-unauthenticated` — no shared API keys to leak or rotate. Participant agents authenticate using standard GCP Service Accounts + OIDC Identity Tokens (`roles/run.invoker`).
- **40-Person Auto-Scaling:** Configured with `--min-instances=2 --max-instances=4` during class (12–24 parallel GPU slots) and `--min-instances=0` after class.

---

## Quick Start

```bash
export PROJECT_ID="workshops-playground"
export REGION="europe-west4"        # Any Cloud Run NVIDIA L4 GPU region where you have >=4 L4 quota

# Optional overrides:
# export MODEL_TAG="gemma4:e4b"
# export GUARD_MODEL_TAG="shieldgemma:2b"

# 1. Build & deploy (~12 min on first build; includes automatic Cloud Build propagation retry)
./deploy-gemma.sh

# 2. Verify both models + Gemma 4 tool calling via Cloud Run IAM
./smoke-test.sh

# 3. Grant your workshop class access to the shared GCP project
./setup-project-iam.sh "group:packt-workshop@yourdomain.com"
```

## Day-of-Workshop Operations

```bash
# 15 minutes before class — keep 2 L4 GPUs warm (scales up to 4 on bursts) & pre-load VRAM
./scale-workshop.sh up
./smoke-test.sh

# Immediately after class — scale back to zero to stop GPU billing
./scale-workshop.sh down

# Permanent cleanup after the workshop
./teardown.sh
```

## Sizing Guide by Class Size

| Class Size | Recommended `MODEL_TAG` | `MIN_INSTANCES_UP` | `MAX_INSTANCES_UP` | `OLLAMA_NUM_PARALLEL` |
|---|---|---|---|---|
| Up to 15 | `gemma4:e4b` | `1` | `2` | `4` |
| 15–40 | `gemma4:e4b` | `2` | `4` | `4` |
| 40–60 | `gemma4:e4b` | `3` | `6` | `6` |
| Small demo (<10) | `gemma4:12b` | `1` | `2` | `2` |
