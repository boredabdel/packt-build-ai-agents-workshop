#!/usr/bin/env bash
set -euo pipefail

# Deploys the shared Gemma 4 + ShieldGemma 2B Ollama service on Cloud Run GPU (NVIDIA L4)
# Protected with Cloud Run IAM (--no-allow-unauthenticated).

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

PROJECT_ID="${PROJECT_ID:-$(gcloud config get-value project 2>/dev/null || true)}"
REGION="${REGION:-europe-west4}"
AR_REPO="${AR_REPO:-workshop-agents}"
SERVICE_NAME="${GEMMA_SERVICE_NAME:-shared-gemma4-ollama}"
MODEL_TAG="${MODEL_TAG:-gemma4:e4b}"
GUARD_MODEL_TAG="${GUARD_MODEL_TAG:-shieldgemma:2b}"
MAX_INSTANCES="${MAX_INSTANCES:-4}"
MIN_INSTANCES="${MIN_INSTANCES:-0}"
CONCURRENCY="${CONCURRENCY:-8}"

: "${PROJECT_ID:?Set PROJECT_ID (e.g. export PROJECT_ID=my-workshop-project)}"

IMAGE="${REGION}-docker.pkg.dev/${PROJECT_ID}/${AR_REPO}/${SERVICE_NAME}:latest"

echo "============================================================"
echo "  Deploying Shared Gemma 4 + ShieldGemma 2B on Cloud Run GPU"
echo "============================================================"
echo "  Project:        ${PROJECT_ID}"
echo "  Region:         ${REGION}"
echo "  Service:        ${SERVICE_NAME}"
echo "  Primary Model:  ${MODEL_TAG}"
echo "  Guard Model:    ${GUARD_MODEL_TAG}"
echo "  Image:          ${IMAGE}"
echo "============================================================"

echo "[1/4] Enabling required Google Cloud APIs..."
gcloud services enable \
  run.googleapis.com \
  cloudbuild.googleapis.com \
  artifactregistry.googleapis.com \
  iam.googleapis.com \
  iamcredentials.googleapis.com \
  --project="${PROJECT_ID}"

echo "[2/4] Ensuring Artifact Registry repository '${AR_REPO}' exists..."
if ! gcloud artifacts repositories describe "${AR_REPO}" \
    --project="${PROJECT_ID}" \
    --location="${REGION}" >/dev/null 2>&1; then
  gcloud artifacts repositories create "${AR_REPO}" \
    --project="${PROJECT_ID}" \
    --repository-format=docker \
    --location="${REGION}" \
    --description="Build AI Agents Workshop container images"
fi

if [[ "${SKIP_BUILD:-false}" != "true" ]]; then
  echo "[3/4] Building Ollama image with baked weights via Cloud Build (takes ~10-13 min)..."
  for attempt in 1 2 3 4; do
    if gcloud builds submit "${SCRIPT_DIR}" \
      --project="${PROJECT_ID}" \
      --region="${REGION}" \
      --config="${SCRIPT_DIR}/cloudbuild.yaml" \
      --substitutions="_IMAGE=${IMAGE},_MODEL_TAG=${MODEL_TAG},_GUARD_MODEL_TAG=${GUARD_MODEL_TAG}"; then
      break
    fi
    if [[ "$attempt" -eq 4 ]]; then
      echo "ERROR: Cloud Build submission failed after 4 attempts."
      exit 1
    fi
    echo "Cloud Build submission failed (often API propagation on a fresh project). Retrying in 30s (attempt $((attempt + 1))/4)..."
    sleep 30
  done
else
  echo "[3/4] Skipping Cloud Build (SKIP_BUILD=true), using existing image ${IMAGE}"
fi

echo "[4/4] Deploying '${SERVICE_NAME}' to Cloud Run with NVIDIA L4 GPU (IAM-authenticated)..."
gcloud run deploy "${SERVICE_NAME}" \
  --project="${PROJECT_ID}" \
  --region="${REGION}" \
  --image="${IMAGE}" \
  --port=8080 \
  --cpu=8 \
  --memory=32Gi \
  --gpu=1 \
  --gpu-type=nvidia-l4 \
  --no-gpu-zonal-redundancy \
  --no-cpu-throttling \
  --concurrency="${CONCURRENCY}" \
  --min-instances="${MIN_INSTANCES}" \
  --max-instances="${MAX_INSTANCES}" \
  --timeout=300 \
  --set-env-vars="OLLAMA_NUM_PARALLEL=4,OLLAMA_MAX_LOADED_MODELS=2,OLLAMA_KEEP_ALIVE=-1" \
  --no-allow-unauthenticated \
  --quiet

SERVICE_URL=$(gcloud run services describe "${SERVICE_NAME}" \
  --project="${PROJECT_ID}" \
  --region="${REGION}" \
  --format='value(status.url)')

echo ""
echo "============================================================"
echo "  Shared Gemma 4 Ollama Service Deployed!"
echo "============================================================"
echo "  GEMMA_SERVICE_URL=${SERVICE_URL}"
echo "  Primary Model:     ${MODEL_TAG}"
echo "  Guard Model:       ${GUARD_MODEL_TAG}"
echo ""
echo "Next steps:"
echo "  1. Test the deployment:  ./smoke-test.sh"
echo "  2. Grant class access:   ./setup-project-iam.sh group:your-class@example.com"
echo "  3. Warm GPU before class: ./scale-workshop.sh up"
echo "============================================================"
