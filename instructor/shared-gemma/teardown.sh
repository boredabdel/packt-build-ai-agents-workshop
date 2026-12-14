#!/usr/bin/env bash
set -euo pipefail

# Completely removes the shared Gemma 4 Cloud Run service and its container image.

PROJECT_ID="${PROJECT_ID:-$(gcloud config get-value project 2>/dev/null || true)}"
REGION="${REGION:-europe-west4}"
AR_REPO="${AR_REPO:-workshop-agents}"
SERVICE_NAME="${GEMMA_SERVICE_NAME:-shared-gemma4-ollama}"

: "${PROJECT_ID:?Set PROJECT_ID}"

echo "Deleting Cloud Run service '${SERVICE_NAME}' in ${PROJECT_ID}/${REGION}..."
gcloud run services delete "${SERVICE_NAME}" \
  --project="${PROJECT_ID}" \
  --region="${REGION}" \
  --quiet || true

IMAGE_PATH="${REGION}-docker.pkg.dev/${PROJECT_ID}/${AR_REPO}/${SERVICE_NAME}"
echo "Deleting Artifact Registry image '${IMAGE_PATH}'..."
gcloud artifacts docker images delete "${IMAGE_PATH}" \
  --project="${PROJECT_ID}" \
  --delete-tags \
  --quiet || true

echo "Teardown complete."
