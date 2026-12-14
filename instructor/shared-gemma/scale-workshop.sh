#!/usr/bin/env bash
set -euo pipefail

# Keeps GPU warm during the live 4-hour workshop ('up') and scales back to zero afterward ('down').

ACTION="${1:-}"
PROJECT_ID="${PROJECT_ID:-$(gcloud config get-value project 2>/dev/null || true)}"
REGION="${REGION:-europe-west4}"
SERVICE_NAME="${GEMMA_SERVICE_NAME:-shared-gemma4-ollama}"
MIN_INSTANCES_UP="${MIN_INSTANCES_UP:-2}"
MAX_INSTANCES_UP="${MAX_INSTANCES_UP:-3}"

: "${PROJECT_ID:?Set PROJECT_ID}"

case "$ACTION" in
  up)
    echo "Scaling '${SERVICE_NAME}' UP (--min-instances=${MIN_INSTANCES_UP}, --max-instances=${MAX_INSTANCES_UP}) for live workshop..."
    gcloud run services update "${SERVICE_NAME}" \
      --project="${PROJECT_ID}" \
      --region="${REGION}" \
      --min-instances="${MIN_INSTANCES_UP}" \
      --max-instances="${MAX_INSTANCES_UP}" \
      --quiet
    echo "Done! Run ./smoke-test.sh to confirm warm response latency."
    ;;
  down)
    echo "Scaling '${SERVICE_NAME}' DOWN (--min-instances=0) to stop idle GPU billing..."
    gcloud run services update "${SERVICE_NAME}" \
      --project="${PROJECT_ID}" \
      --region="${REGION}" \
      --min-instances=0 \
      --quiet
    echo "Done! Service will scale to zero when idle."
    ;;
  *)
    echo "Usage: $0 {up|down}"
    exit 1
    ;;
esac
