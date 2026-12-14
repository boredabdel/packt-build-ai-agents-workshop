#!/usr/bin/env bash
set -euo pipefail

# Lab 3 Deploy Script — deploys participant-prefixed HashiCorp Consul, upgrades
# ${P}-currency-agent to an A2A server registered in Consul, and deploys ${P}-travel-agent
# with least-privilege IAM.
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

MCP_SA_ID="${P}-mcp-sa"
CURR_SA_ID="${P}-curr-sa"
TRVL_SA_ID="${P}-trvl-sa"
CURR_SA_EMAIL="${CURR_SA_ID}@${PROJECT_ID}.iam.gserviceaccount.com"
TRVL_SA_EMAIL="${TRVL_SA_ID}@${PROJECT_ID}.iam.gserviceaccount.com"

echo "============================================================"
echo "  Lab 3 Deployment (Participant: ${P} | Variant: ${VARIANT})"
echo "  Project: ${PROJECT_ID} | Region: ${REGION}"
echo "============================================================"

# Ensure Lab 2 MCP server exists
if ! gcloud run services describe "${MCP_SVC}" --project="${PROJECT_ID}" --region="${REGION}" >/dev/null 2>&1; then
  echo "Lab 2 MCP server '${MCP_SVC}' not found — deploying Lab 2 solution first..."
  "${REPO_ROOT}/labs/lab2-cloud-mcp-iam/scripts/deploy.sh" solution
fi
MCP_URL=$(get_service_url "${MCP_SVC}")

echo "[1/6] Ensuring Service Accounts exist..."
ensure_sa "${MCP_SA_ID}" "Workshop ${P} Currency MCP Server"
ensure_sa "${CURR_SA_ID}" "Workshop ${P} Currency Agent"
ensure_sa "${TRVL_SA_ID}" "Workshop ${P} Travel Agent"

echo "[2/6] Deploying OSS Service Discovery: ${CONSUL_SVC} (HashiCorp Consul pre-built image)..."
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

CONSUL_URL=$(get_service_url "${CONSUL_SVC}")
echo "  -> ${CONSUL_SVC} URL: ${CONSUL_URL}"

echo "[3/6] Granting least-privilege IAM for ${CURR_SA_ID}..."
grant_invoker "${MCP_SVC}" "serviceAccount:${CURR_SA_EMAIL}"
grant_invoker "${CONSUL_SVC}" "serviceAccount:${CURR_SA_EMAIL}"
grant_invoker "${GEMMA_SERVICE_NAME}" "serviceAccount:${CURR_SA_EMAIL}"

echo "[4/6] Deploying ${CURR_SVC} as an A2A server..."
gcloud run deploy "${CURR_SVC}" \
  --project="${PROJECT_ID}" \
  --region="${REGION}" \
  --source="${SRC_DIR}/currency_agent" \
  --service-account="${CURR_SA_EMAIL}" \
  --memory=1Gi \
  --cpu=1 \
  --max-instances=3 \
  --timeout=180 \
  --set-env-vars="PARTICIPANT_ID=${P},LLM_API_BASE=${GEMMA_SERVICE_URL}/v1,LLM_MODEL=${CLOUD_LLM_MODEL},LLM_AUTH_MODE=cloud_run_iam,MCP_SERVER_URL=${MCP_URL}/mcp,CONSUL_URL=${CONSUL_URL}" \
  --no-allow-unauthenticated \
  --quiet

CURR_URL=$(get_service_url "${CURR_SVC}")
echo "  -> Updating ${CURR_SVC} PUBLIC_URL=${CURR_URL} so A2A Agent Card advertises its live HTTPS URL..."
gcloud run services update "${CURR_SVC}" \
  --project="${PROJECT_ID}" \
  --region="${REGION}" \
  --update-env-vars="PUBLIC_URL=${CURR_URL}" \
  --quiet >/dev/null

# Trigger startup & Consul registration by fetching the Agent Card once
ACTIVE_USER=$(gcloud auth list --filter=status:ACTIVE --format="value(account)" | head -n 1 || true)
if [[ -n "${ACTIVE_USER}" ]]; then
  grant_invoker "${CURR_SVC}" "user:${ACTIVE_USER}"
  grant_invoker "${CONSUL_SVC}" "user:${ACTIVE_USER}"
fi
CURR_TOKEN=$(gcloud auth print-identity-token --audiences="${CURR_URL}" 2>/dev/null || gcloud auth print-identity-token)
curl -sf -H "Authorization: Bearer ${CURR_TOKEN}" "${CURR_URL}/.well-known/agent-card.json" >/dev/null || true

echo "[5/6] Granting least-privilege IAM for ${TRVL_SA_ID} (NOTE: NO direct access to ${MCP_SVC})..."
grant_invoker "${CURR_SVC}" "serviceAccount:${TRVL_SA_EMAIL}"
grant_invoker "${CONSUL_SVC}" "serviceAccount:${TRVL_SA_EMAIL}"
grant_invoker "${GEMMA_SERVICE_NAME}" "serviceAccount:${TRVL_SA_EMAIL}"

echo "[6/6] Deploying ${TRVL_SVC} (Travel Orchestrator + in-process weather_agent + Consul discovery)..."
gcloud run deploy "${TRVL_SVC}" \
  --project="${PROJECT_ID}" \
  --region="${REGION}" \
  --source="${SRC_DIR}/travel_agent" \
  --service-account="${TRVL_SA_EMAIL}" \
  --memory=1Gi \
  --cpu=1 \
  --max-instances=3 \
  --timeout=180 \
  --set-env-vars="PARTICIPANT_ID=${P},LLM_API_BASE=${GEMMA_SERVICE_URL}/v1,LLM_MODEL=${CLOUD_LLM_MODEL},LLM_AUTH_MODE=cloud_run_iam,CONSUL_URL=${CONSUL_URL},CURRENCY_AGENT_URL=${CURR_URL}" \
  --no-allow-unauthenticated \
  --quiet

TRVL_URL=$(get_service_url "${TRVL_SVC}")
if [[ -n "${ACTIVE_USER}" ]]; then
  grant_invoker "${TRVL_SVC}" "user:${ACTIVE_USER}"
fi

echo ""
echo "============================================================"
echo "  Lab 3 Deployed Successfully! (4 Cloud Run Services)"
echo "============================================================"
echo "  Consul Discovery: ${CONSUL_URL}"
echo "  Currency MCP:     ${MCP_URL}"
echo "  Currency A2A:     ${CURR_URL}"
echo "  Travel Agent:     ${TRVL_URL}"
echo ""
echo "Inspect Consul UI:"
echo "  gcloud run services proxy ${CONSUL_SVC} --project=${PROJECT_ID} --region=${REGION} --port=8500"
echo "Open Travel Agent Web UI:"
echo "  gcloud run services proxy ${TRVL_SVC} --project=${PROJECT_ID} --region=${REGION} --port=8080"
echo "============================================================"
