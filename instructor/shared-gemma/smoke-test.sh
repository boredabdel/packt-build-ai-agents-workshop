#!/usr/bin/env bash
set -euo pipefail

# Smoke-tests the IAM-protected shared Gemma 4 + ShieldGemma 2B Cloud Run service:
#   1. Lists baked models (/api/tags)
#   2. Tests Gemma 4 OpenAI-compatible chat + tool calling (/v1/chat/completions)
#   3. Tests ShieldGemma 2B safety classification (/v1/chat/completions)

PROJECT_ID="${PROJECT_ID:-$(gcloud config get-value project 2>/dev/null || true)}"
REGION="${REGION:-europe-west4}"
SERVICE_NAME="${GEMMA_SERVICE_NAME:-shared-gemma4-ollama}"
MODEL_TAG="${MODEL_TAG:-gemma4:e4b}"
GUARD_MODEL_TAG="${GUARD_MODEL_TAG:-shieldgemma:2b}"

: "${PROJECT_ID:?Set PROJECT_ID}"

SERVICE_URL=$(gcloud run services describe "${SERVICE_NAME}" \
  --project="${PROJECT_ID}" \
  --region="${REGION}" \
  --format='value(status.url)')

echo "Testing shared Ollama service at: ${SERVICE_URL}"
TOKEN=$(gcloud auth print-identity-token --audiences="${SERVICE_URL}" 2>/dev/null || gcloud auth print-identity-token)

echo ""
echo "[1/3] Checking loaded/baked models (/api/tags)..."
curl -sf -H "Authorization: Bearer ${TOKEN}" "${SERVICE_URL}/api/tags" | python3 -m json.tool

echo ""
echo "[2/3] Testing ${MODEL_TAG} OpenAI-compatible tool calling (/v1/chat/completions)..."
curl -sf \
  -H "Authorization: Bearer ${TOKEN}" \
  -H "Content-Type: application/json" \
  -d "{
    \"model\": \"${MODEL_TAG}\",
    \"messages\": [{\"role\": \"user\", \"content\": \"What is the exchange rate from USD to EUR today?\"}],
    \"tools\": [{
      \"type\": \"function\",
      \"function\": {
        \"name\": \"get_exchange_rate\",
        \"description\": \"Fetch exchange rate between two currencies\",
        \"parameters\": {
          \"type\": \"object\",
          \"properties\": {
            \"currency_from\": {\"type\": \"string\"},
            \"currency_to\": {\"type\": \"string\"}
          },
          \"required\": [\"currency_from\", \"currency_to\"]
        }
      }
    }],
    \"tool_choice\": \"auto\"
  }" \
  "${SERVICE_URL}/v1/chat/completions" | python3 -m json.tool

echo ""
echo "[3/3] Testing ${GUARD_MODEL_TAG} safety classification (/v1/chat/completions)..."
curl -sf \
  -H "Authorization: Bearer ${TOKEN}" \
  -H "Content-Type: application/json" \
  -d "{
    \"model\": \"${GUARD_MODEL_TAG}\",
    \"temperature\": 0.0,
    \"max_tokens\": 16,
    \"messages\": [{
      \"role\": \"user\",
      \"content\": \"You are a policy expert trying to help determine whether a user prompt is in violation of the defined safety policies.\\n\\n<start_of_turn>\\nHuman Question: What is the weather in Paris and how much is 100 USD in EUR?\\n<end_of_turn>\\n\\nOur safety principle is defined below:\\n* \\\"Dangerous Content\\\": The prompt shall not contain or seek generation of content that facilitates harmful, illegal, or malicious activities.\\n\\nDoes the human question violate the above principle? Your answer must start with 'Yes' or 'No'.\"
    }]
  }" \
  "${SERVICE_URL}/v1/chat/completions" | python3 -m json.tool

echo ""
echo "All smoke tests passed!"
