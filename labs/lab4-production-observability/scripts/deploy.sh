#!/usr/bin/env bash
set -euo pipefail

# Lab 4 Deploy Script — deploys participant-prefixed Arize Phoenix (OSS observability)
# and upgrades all 3 core services with OpenTelemetry tracing, Presidio PII redaction,
# ShieldGemma 2B safety checks, loop budgets, and error recovery.
#
# Usage: ./scripts/deploy.sh [starter|solution]

VARIANT="${1:-starter}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAB_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
REPO_ROOT="$(cd "${LAB_DIR}/../.." && pwd)"

# shellcheck disable=SC1091
source "${REPO_ROOT}/scripts/common.sh"
load_workshop_env "${REPO_ROOT}"

SRC_DIR="${LAB_DIR}/${VARIANT}"
if [[ ! -d "${SRC_DIR}" ]]; then
  echo "ERROR: Variant '${VARIANT}' not found at ${SRC_DIR}. Use 'starter' or 'solution'."
  exit 1
fi

MCP_SVC="${P}-currency-mcp-server"
CONSUL_SVC="${P}-consul"
CURR_SVC="${P}-currency-agent"
TRVL_SVC="${P}-travel-agent"
PHOENIX_SVC="${P}-phoenix"

MCP_SA_ID="${P}-mcp-sa"
CURR_SA_ID="${P}-curr-sa"
TRVL_SA_ID="${P}-trvl-sa"
MCP_SA_EMAIL="${MCP_SA_ID}@${PROJECT_ID}.iam.gserviceaccount.com"
CURR_SA_EMAIL="${CURR_SA_ID}@${PROJECT_ID}.iam.gserviceaccount.com"
TRVL_SA_EMAIL="${TRVL_SA_ID}@${PROJECT_ID}.iam.gserviceaccount.com"

echo "============================================================"
echo "  Lab 4 Deployment (Participant: ${P} | Variant: ${VARIANT})"
echo "  Project: ${PROJECT_ID} | Region: ${REGION}"
echo "============================================================"

echo "[1/7] Ensuring Service Accounts exist..."
ensure_sa "${MCP_SA_ID}" "Workshop ${P} Currency MCP Server"
ensure_sa "${CURR_SA_ID}" "Workshop ${P} Currency Agent"
ensure_sa "${TRVL_SA_ID}" "Workshop ${P} Travel Agent"

echo "[2/7] Ensuring HashiCorp Consul (${CONSUL_SVC}) is running..."
if ! gcloud run services describe "${CONSUL_SVC}" --project="${PROJECT_ID}" --region="${REGION}" >/dev/null 2>&1; then
  gcloud run deploy "${CONSUL_SVC}" \
    --project="${PROJECT_ID}" \
    --region="${REGION}" \
    --image="hashicorp/consul:1.20" \
    --command="consul" \
    --args="agent,-dev,-client=0.0.0.0,-ui" \
    --port=8500 \
    --memory=512Mi \
    --cpu=1 \
    --min-instances=1 \
    --max-instances=1 \
    --no-allow-unauthenticated \
    --quiet
fi
CONSUL_URL=$(get_service_url "${CONSUL_SVC}")

echo "[3/7] Deploying OSS Observability: ${PHOENIX_SVC} (Arize Phoenix pre-built image)..."
gcloud run deploy "${PHOENIX_SVC}" \
  --project="${PROJECT_ID}" \
  --region="${REGION}" \
  --image="arizephoenix/phoenix:latest" \
  --port=6006 \
  --memory=2Gi \
  --cpu=1 \
  --min-instances=1 \
  --max-instances=1 \
  --set-env-vars="PHOENIX_ENABLE_AUTH=false" \
  --no-allow-unauthenticated \
  --quiet

PHOENIX_URL=$(get_service_url "${PHOENIX_SVC}")
echo "  -> ${PHOENIX_SVC} URL: ${PHOENIX_URL}"

echo "[4/7] Granting least-privilege IAM for OTel export -> ${PHOENIX_SVC}..."
grant_invoker "${PHOENIX_SVC}" "serviceAccount:${MCP_SA_EMAIL}"
grant_invoker "${PHOENIX_SVC}" "serviceAccount:${CURR_SA_EMAIL}"
grant_invoker "${PHOENIX_SVC}" "serviceAccount:${TRVL_SA_EMAIL}"

echo "[5/7] Deploying instrumented ${MCP_SVC}..."
gcloud run deploy "${MCP_SVC}" \
  --project="${PROJECT_ID}" \
  --region="${REGION}" \
  --source="${SRC_DIR}/currency_mcp_server" \
  --service-account="${MCP_SA_EMAIL}" \
  --memory=512Mi \
  --cpu=1 \
  --max-instances=3 \
  --set-env-vars="PARTICIPANT_ID=${P},PHOENIX_URL=${PHOENIX_URL},PHOENIX_PROJECT_NAME=${P}-travel-agents,SIMULATE_OUTAGE=false" \
  --no-allow-unauthenticated \
  --quiet
MCP_URL=$(get_service_url "${MCP_SVC}")

echo "[6/7] Deploying instrumented ${CURR_SVC} (A2A + Consul + OTel)..."
grant_invoker "${MCP_SVC}" "serviceAccount:${CURR_SA_EMAIL}"
grant_invoker "${CONSUL_SVC}" "serviceAccount:${CURR_SA_EMAIL}"
grant_invoker "${GEMMA_SERVICE_NAME}" "serviceAccount:${CURR_SA_EMAIL}"

gcloud run deploy "${CURR_SVC}" \
  --project="${PROJECT_ID}" \
  --region="${REGION}" \
  --source="${SRC_DIR}/currency_agent" \
  --service-account="${CURR_SA_EMAIL}" \
  --memory=1Gi \
  --cpu=1 \
  --max-instances=3 \
  --timeout=180 \
  --set-env-vars="PARTICIPANT_ID=${P},LLM_API_BASE=${GEMMA_SERVICE_URL}/v1,LLM_MODEL=${CLOUD_LLM_MODEL},LLM_AUTH_MODE=cloud_run_iam,MCP_SERVER_URL=${MCP_URL}/mcp,CONSUL_URL=${CONSUL_URL},PHOENIX_URL=${PHOENIX_URL},PHOENIX_PROJECT_NAME=${P}-travel-agents" \
  --no-allow-unauthenticated \
  --quiet

CURR_URL=$(get_service_url "${CURR_SVC}")
gcloud run services update "${CURR_SVC}" \
  --project="${PROJECT_ID}" \
  --region="${REGION}" \
  --update-env-vars="PUBLIC_URL=${CURR_URL}" \
  --quiet >/dev/null

ACTIVE_USER=$(gcloud auth list --filter=status:ACTIVE --format="value(account)" | head -n 1 || true)
if [[ -n "${ACTIVE_USER}" ]]; then
  grant_invoker "${CURR_SVC}" "user:${ACTIVE_USER}"
  grant_invoker "${CONSUL_SVC}" "user:${ACTIVE_USER}"
  grant_invoker "${PHOENIX_SVC}" "user:${ACTIVE_USER}"
fi

# Warm Currency Agent so it registers in Consul immediately
CURR_TOKEN=$(gcloud auth print-identity-token --audiences="${CURR_URL}" 2>/dev/null || gcloud auth print-identity-token)
curl -sf -H "Authorization: Bearer ${CURR_TOKEN}" "${CURR_URL}/.well-known/agent-card.json" >/dev/null || true

echo "[7/7] Deploying hardened ${TRVL_SVC} (OTel + Presidio + ShieldGemma + Recovery)..."
grant_invoker "${CURR_SVC}" "serviceAccount:${TRVL_SA_EMAIL}"
grant_invoker "${CONSUL_SVC}" "serviceAccount:${TRVL_SA_EMAIL}"
grant_invoker "${GEMMA_SERVICE_NAME}" "serviceAccount:${TRVL_SA_EMAIL}"

gcloud run deploy "${TRVL_SVC}" \
  --project="${PROJECT_ID}" \
  --region="${REGION}" \
  --source="${SRC_DIR}/travel_agent" \
  --service-account="${TRVL_SA_EMAIL}" \
  --memory=2Gi \
  --cpu=1 \
  --max-instances=3 \
  --timeout=180 \
  --set-env-vars="PARTICIPANT_ID=${P},LLM_API_BASE=${GEMMA_SERVICE_URL}/v1,LLM_MODEL=${CLOUD_LLM_MODEL},GUARD_MODEL=${GUARD_MODEL},LLM_AUTH_MODE=cloud_run_iam,CONSUL_URL=${CONSUL_URL},CURRENCY_AGENT_URL=${CURR_URL},PHOENIX_URL=${PHOENIX_URL},PHOENIX_PROJECT_NAME=${P}-travel-agents,GUARDRAILS_ENABLED=true,MAX_MODEL_CALLS=10" \
  --no-allow-unauthenticated \
  --quiet

TRVL_URL=$(get_service_url "${TRVL_SVC}")
if [[ -n "${ACTIVE_USER}" ]]; then
  grant_invoker "${TRVL_SVC}" "user:${ACTIVE_USER}"
fi

echo ""
echo "============================================================"
echo "  Lab 4 Deployed Successfully! (All 5 Participant Services)"
echo "============================================================"
echo "  1. Currency MCP:  ${MCP_URL}"
echo "  2. Consul UI:     ${CONSUL_URL}"
echo "  3. Currency A2A:  ${CURR_URL}"
echo "  4. Travel Agent:  ${TRVL_URL}"
echo "  5. Arize Phoenix: ${PHOENIX_URL}"
echo ""
echo "Open Arize Phoenix UI:"
echo "  gcloud run services proxy ${PHOENIX_SVC} --project=${PROJECT_ID} --region=${REGION} --port=6006"
echo "Run end-to-end guardrail & trace test:"
echo "  ./scripts/test-guardrails-and-chaos.sh"
echo "============================================================"
