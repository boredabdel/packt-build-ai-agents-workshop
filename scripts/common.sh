#!/usr/bin/env bash
# Shared helper functions sourced by all lab deploy scripts.
# Enforces strict PARTICIPANT_ID prefixing so all participants safely share one GCP project.

load_workshop_env() {
  local repo_root="$1"
  if [[ -f "${repo_root}/.env.workshop" ]]; then
    # shellcheck disable=SC1091
    source "${repo_root}/.env.workshop"
  fi

  : "${PARTICIPANT_ID:?Set PARTICIPANT_ID in .env.workshop (e.g. export PARTICIPANT_ID=alice)}"
  : "${PROJECT_ID:?Set PROJECT_ID in .env.workshop}"
  : "${REGION:?Set REGION in .env.workshop}"

  if [[ ! "$PARTICIPANT_ID" =~ ^[a-z][a-z0-9]{1,9}$ ]] || [[ "$PARTICIPANT_ID" == "changeme" ]]; then
    echo "ERROR: PARTICIPANT_ID='${PARTICIPANT_ID}' is invalid."
    echo "       Must be 2-10 lowercase alphanumeric characters starting with a letter (e.g. alice, dev04)."
    exit 1
  fi

  export P="${PARTICIPANT_ID}"
  export AR_REPO="${AR_REPO:-workshop-agents}"
  export CLOUD_LLM_MODEL="${CLOUD_LLM_MODEL:-gemma4:e4b}"
  export GUARD_MODEL="${GUARD_MODEL:-shieldgemma:2b}"
  export GEMMA_SERVICE_NAME="${GEMMA_SERVICE_NAME:-shared-gemma4-ollama}"

  if [[ -z "${GEMMA_SERVICE_URL:-}" ]]; then
    GEMMA_SERVICE_URL="$(gcloud run services describe "${GEMMA_SERVICE_NAME}" \
      --project="${PROJECT_ID}" \
      --region="${REGION}" \
      --format='value(status.url)' 2>/dev/null || true)"
    export GEMMA_SERVICE_URL
  fi

  if [[ -z "${GEMMA_SERVICE_URL:-}" ]]; then
    echo "ERROR: GEMMA_SERVICE_URL is not set and '${GEMMA_SERVICE_NAME}' was not found in ${PROJECT_ID}/${REGION}."
    echo "       Ask the instructor for GEMMA_SERVICE_URL and add it to .env.workshop."
    exit 1
  fi
}

ensure_sa() {
  local sa_id="$1"
  local display_name="$2"
  local sa_email="${sa_id}@${PROJECT_ID}.iam.gserviceaccount.com"

  if ! gcloud iam service-accounts describe "${sa_email}" --project="${PROJECT_ID}" >/dev/null 2>&1; then
    echo "Creating Service Account: ${sa_email}"
    gcloud iam service-accounts create "${sa_id}" \
      --project="${PROJECT_ID}" \
      --display-name="${display_name}" \
      --quiet
    # Brief wait for IAM propagation on newly created Service Accounts
    sleep 4
  else
    echo "Service Account exists: ${sa_email}"
  fi
}

grant_invoker() {
  local service_name="$1"
  local member="$2"
  echo "Granting roles/run.invoker on '${service_name}' to ${member}"
  gcloud run services add-iam-policy-binding "${service_name}" \
    --project="${PROJECT_ID}" \
    --region="${REGION}" \
    --member="${member}" \
    --role="roles/run.invoker" \
    --quiet >/dev/null
}

get_service_url() {
  local service_name="$1"
  gcloud run services describe "${service_name}" \
    --project="${PROJECT_ID}" \
    --region="${REGION}" \
    --format='value(status.url)'
}
