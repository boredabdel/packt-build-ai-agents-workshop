#!/usr/bin/env bash
set -euo pipefail

# Lab 2 Deploy Script — deploys participant-prefixed Currency MCP Server + Currency Agent
# with dedicated Service Accounts and least-privilege Cloud Run IAM.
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
CURR_SVC="${P}-currency-agent"
MCP_SA_ID="${P}-mcp-sa"
CURR_SA_ID="${P}-curr-sa"
MCP_SA_EMAIL="${MCP_SA_ID}@${PROJECT_ID}.iam.gserviceaccount.com"
CURR_SA_EMAIL="${CURR_SA_ID}@${PROJECT_ID}.iam.gserviceaccount.com"

echo "============================================================"
echo "  Lab 2 Deployment (Participant: ${P} | Variant: ${VARIANT})"
echo "  Project: ${PROJECT_ID} | Region: ${REGION}"
echo "============================================================"

echo "[1/5] Ensuring least-privilege Service Accounts exist..."
ensure_sa "${MCP_SA_ID}" "Workshop ${P} Currency MCP Server"
ensure_sa "${CURR_SA_ID}" "Workshop ${P} Currency Agent"

echo "[2/5] Deploying ${MCP_SVC} (IAM-authenticated, no public access)..."
gcloud run deploy "${MCP_SVC}" \
  --project="${PROJECT_ID}" \
  --region="${REGION}" \
  --source="${SRC_DIR}/currency_mcp_server" \
  --service-account="${MCP_SA_EMAIL}" \
  --memory=512Mi \
  --cpu=1 \
  --max-instances=3 \
  --no-allow-unauthenticated \
  --quiet

MCP_URL=$(get_service_url "${MCP_SVC}")
echo "  -> ${MCP_SVC} URL: ${MCP_URL}"

echo "[3/5] Binding least-privilege IAM: ${CURR_SA_ID} -> ${MCP_SVC} & ${GEMMA_SERVICE_NAME}..."
grant_invoker "${MCP_SVC}" "serviceAccount:${CURR_SA_EMAIL}"
grant_invoker "${GEMMA_SERVICE_NAME}" "serviceAccount:${CURR_SA_EMAIL}"

echo "[4/5] Deploying ${CURR_SVC} pointing at shared Gemma 4 + secured MCP..."
gcloud run deploy "${CURR_SVC}" \
  --project="${PROJECT_ID}" \
  --region="${REGION}" \
  --source="${SRC_DIR}/currency_agent" \
  --service-account="${CURR_SA_EMAIL}" \
  --memory=1Gi \
  --cpu=1 \
  --max-instances=3 \
  --timeout=180 \
  --set-env-vars="LLM_API_BASE=${GEMMA_SERVICE_URL}/v1,LLM_MODEL=${CLOUD_LLM_MODEL},LLM_AUTH_MODE=cloud_run_iam,MCP_SERVER_URL=${MCP_URL}/mcp" \
  --no-allow-unauthenticated \
  --quiet

CURR_URL=$(get_service_url "${CURR_SVC}")

echo "[5/5] Granting your active gcloud account invoker access to test via Cloud Run proxy..."
ACTIVE_USER=$(gcloud auth list --filter=status:ACTIVE --format="value(account)" | head -n 1 || true)
if [[ -n "${ACTIVE_USER}" ]]; then
  grant_invoker "${CURR_SVC}" "user:${ACTIVE_USER}"
fi

echo ""
echo "============================================================"
echo "  Lab 2 Deployed Successfully!"
echo "============================================================"
echo "  MCP Server:     ${MCP_URL}"
echo "  Currency Agent: ${CURR_URL}"
echo ""
echo "Test securely in your browser via Cloud Run IAM proxy:"
echo "  gcloud run services proxy ${CURR_SVC} --project=${PROJECT_ID} --region=${REGION} --port=8080"
echo "  Then open http://localhost:8080"
echo "============================================================"
