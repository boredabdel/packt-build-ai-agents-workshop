#!/usr/bin/env bash
set -euo pipefail

# Cleans up ONLY the Cloud Run services and Service Accounts belonging to PARTICIPANT_ID.
# Safe to run in a shared GCP project.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

if [[ -f "${REPO_ROOT}/.env.workshop" ]]; then
  # shellcheck disable=SC1091
  source "${REPO_ROOT}/.env.workshop"
fi

: "${PARTICIPANT_ID:?Set PARTICIPANT_ID (e.g. export PARTICIPANT_ID=alice)}"
: "${PROJECT_ID:?Set PROJECT_ID}"
: "${REGION:?Set REGION}"

if [[ ! "$PARTICIPANT_ID" =~ ^[a-z][a-z0-9]{1,9}$ ]] || [[ "$PARTICIPANT_ID" == "changeme" ]]; then
  echo "ERROR: PARTICIPANT_ID must be 2-10 lowercase alphanumeric characters starting with a letter (not 'changeme')."
  exit 1
fi

P="${PARTICIPANT_ID}"
echo "============================================================"
echo "  Teardown for Participant: ${P}"
echo "  Project: ${PROJECT_ID} | Region: ${REGION}"
echo "============================================================"

SERVICES=(
  "${P}-travel-agent"
  "${P}-currency-agent"
  "${P}-currency-mcp-server"
  "${P}-consul"
  "${P}-phoenix"
)

for SVC in "${SERVICES[@]}"; do
  if gcloud run services describe "$SVC" --project="$PROJECT_ID" --region="$REGION" >/dev/null 2>&1; then
    echo "Deleting Cloud Run service: ${SVC}"
    gcloud run services delete "$SVC" --project="$PROJECT_ID" --region="$REGION" --quiet
  else
    echo "Skipping Cloud Run service (not found): ${SVC}"
  fi
done

# Remove IAM bindings on shared-gemma4-ollama if present
GEMMA_SVC="${GEMMA_SERVICE_NAME:-shared-gemma4-ollama}"
SAS=(
  "${P}-trvl-sa"
  "${P}-curr-sa"
  "${P}-mcp-sa"
)

for SA_ID in "${SAS[@]}"; do
  SA_EMAIL="${SA_ID}@${PROJECT_ID}.iam.gserviceaccount.com"
  gcloud run services remove-iam-policy-binding "$GEMMA_SVC" \
    --project="$PROJECT_ID" \
    --region="$REGION" \
    --member="serviceAccount:${SA_EMAIL}" \
    --role="roles/run.invoker" \
    --quiet >/dev/null 2>&1 || true

  if gcloud iam service-accounts describe "$SA_EMAIL" --project="$PROJECT_ID" >/dev/null 2>&1; then
    echo "Deleting Service Account: ${SA_EMAIL}"
    gcloud iam service-accounts delete "$SA_EMAIL" --project="$PROJECT_ID" --quiet
  else
    echo "Skipping Service Account (not found): ${SA_EMAIL}"
  fi
done

echo ""
echo "Teardown complete for participant '${P}'."
