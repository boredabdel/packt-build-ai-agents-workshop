#!/usr/bin/env bash
set -euo pipefail

# Helper script for the instructor to grant a specific participant's Service Accounts
# roles/run.invoker on shared-gemma4-ollama (useful if participants have restricted IAM).
#
# Usage:
#   ./grant-participant-access.sh alice bob dev03

if [[ "$#" -lt 1 ]]; then
  echo "Usage: $0 <participant_id> [<participant_id> ...]"
  exit 1
fi

PROJECT_ID="${PROJECT_ID:-$(gcloud config get-value project 2>/dev/null || true)}"
REGION="${REGION:-europe-west4}"
SERVICE_NAME="${GEMMA_SERVICE_NAME:-shared-gemma4-ollama}"

: "${PROJECT_ID:?Set PROJECT_ID}"

for P in "$@"; do
  for SA_SUFFIX in "curr-sa" "trvl-sa"; do
    SA_EMAIL="${P}-${SA_SUFFIX}@${PROJECT_ID}.iam.gserviceaccount.com"
    echo "Granting roles/run.invoker on '${SERVICE_NAME}' to serviceAccount:${SA_EMAIL}"
    gcloud run services add-iam-policy-binding "${SERVICE_NAME}" \
      --project="${PROJECT_ID}" \
      --region="${REGION}" \
      --member="serviceAccount:${SA_EMAIL}" \
      --role="roles/run.invoker" \
      --quiet >/dev/null
  done
done

echo "Done!"
