#!/usr/bin/env bash
set -euo pipefail

# Grants workshop participants (a Google Group or individual user accounts) the IAM roles
# needed to deploy their prefixed services into the shared GCP project and invoke shared-gemma4-ollama.
#
# Usage:
#   ./setup-project-iam.sh "group:workshop-attendees@example.com"
#   ./setup-project-iam.sh "user:alice@example.com" "user:bob@example.com"

if [[ "$#" -lt 1 ]]; then
  echo "Usage: $0 <member> [<member> ...]"
  echo "  Examples:"
  echo "    $0 group:workshop@example.com"
  echo "    $0 user:alice@example.com user:bob@example.com"
  exit 1
fi

PROJECT_ID="${PROJECT_ID:-$(gcloud config get-value project 2>/dev/null || true)}"
REGION="${REGION:-europe-west4}"
SERVICE_NAME="${GEMMA_SERVICE_NAME:-shared-gemma4-ollama}"

: "${PROJECT_ID:?Set PROJECT_ID}"

PROJECT_ROLES=(
  "roles/run.admin"
  "roles/iam.serviceAccountAdmin"
  "roles/iam.serviceAccountUser"
  "roles/cloudbuild.builds.editor"
  "roles/artifactregistry.writer"
  "roles/logging.viewer"
  "roles/storage.admin"
  "roles/serviceusage.serviceUsageConsumer"
)

for MEMBER in "$@"; do
  echo "------------------------------------------------------------"
  echo "Granting workshop roles to: ${MEMBER}"
  echo "------------------------------------------------------------"
  for ROLE in "${PROJECT_ROLES[@]}"; do
    echo "  + Project role: ${ROLE}"
    gcloud projects add-iam-policy-binding "${PROJECT_ID}" \
      --member="${MEMBER}" \
      --role="${ROLE}" \
      --quiet >/dev/null
  done

  if gcloud run services describe "${SERVICE_NAME}" --project="${PROJECT_ID}" --region="${REGION}" >/dev/null 2>&1; then
    echo "  + Cloud Run invoker on ${SERVICE_NAME}"
    gcloud run services add-iam-policy-binding "${SERVICE_NAME}" \
      --project="${PROJECT_ID}" \
      --region="${REGION}" \
      --member="${MEMBER}" \
      --role="roles/run.invoker" \
      --quiet >/dev/null
  fi
done

echo ""
echo "IAM setup complete for all specified members."
