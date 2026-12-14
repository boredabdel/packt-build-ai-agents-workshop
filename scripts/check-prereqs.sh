#!/usr/bin/env bash
set -euo pipefail

PASS=0
WARN=0
FAIL=0

pass() { echo "[PASS] $1"; PASS=$((PASS + 1)); }
warn() { echo "[WARN] $1"; WARN=$((WARN + 1)); }
fail() { echo "[FAIL] $1"; FAIL=$((FAIL + 1)); }

echo "============================================================"
echo "  Build AI Agents Workshop — Local Pre-Flight Check"
echo "============================================================"
echo ""

# 1. Python 3.11+
if command -v python3 >/dev/null 2>&1; then
  PY_VER=$(python3 -c 'import sys; print(f"{sys.version_info.major}.{sys.version_info.minor}")')
  PY_OK=$(python3 -c 'import sys; print(1 if sys.version_info >= (3, 11) else 0)')
  if [[ "$PY_OK" == "1" ]]; then
    pass "Python $PY_VER detected (>= 3.11)"
  else
    fail "Python $PY_VER detected — please install Python 3.11 or 3.12"
  fi
else
  fail "python3 not found — please install Python 3.11+"
fi

# 2. uv
if command -v uv >/dev/null 2>&1; then
  pass "uv detected ($(uv --version))"
else
  fail "uv not found — install via: curl -LsSf https://astral.sh/uv/install.sh | sh"
fi

# 3. git, curl, jq
for tool in git curl jq; do
  if command -v "$tool" >/dev/null 2>&1; then
    pass "$tool detected"
  else
    fail "$tool not found — please install $tool (see WORKSHOP_PREREQUISITES.md)"
  fi
done

# 3b. ADK CLI (optional check if venv is activated or .venv exists)
if command -v adk >/dev/null 2>&1; then
  pass "adk CLI detected ($(adk --version 2>/dev/null || echo 'ok'))"
elif [[ -x ".venv/bin/adk" ]]; then
  pass "adk CLI detected in .venv ($(.venv/bin/adk --version 2>/dev/null || echo 'ok'))"
else
  warn "adk CLI not yet installed — run Section 5 of WORKSHOP_PREREQUISITES.md to pre-install Python libraries"
fi

# 4. LM Studio local server
LM_URL="${LOCAL_LLM_API_BASE:-http://localhost:1234/v1}"
if MODELS_JSON=$(curl -sf --max-time 3 "${LM_URL}/models" 2>/dev/null); then
  pass "LM Studio server is reachable at ${LM_URL}"
  if echo "$MODELS_JSON" | grep -qi "gemma"; then
    pass "Gemma model detected in LM Studio"
  else
    warn "LM Studio is running, but no Gemma model appeared in /v1/models — make sure Gemma 4 is loaded"
  fi
else
  warn "LM Studio server not reachable at ${LM_URL} — open LM Studio, load Gemma 4, and start the local server before Lab 1"
fi

# 5. gcloud CLI & auth
if command -v gcloud >/dev/null 2>&1; then
  pass "gcloud CLI detected ($(gcloud --version | head -n 1))"
  ACTIVE_ACCT=$(gcloud auth list --filter=status:ACTIVE --format="value(account)" 2>/dev/null || true)
  if [[ -n "$ACTIVE_ACCT" ]]; then
    pass "gcloud authenticated as ${ACTIVE_ACCT}"
  else
    warn "gcloud not logged in yet — run 'gcloud auth login' before Lab 2"
  fi
else
  fail "gcloud CLI not found — required for Labs 2-4: https://cloud.google.com/sdk/docs/install"
fi

echo ""
echo "------------------------------------------------------------"
echo "Summary: ${PASS} passed, ${WARN} warnings, ${FAIL} failed"
echo "------------------------------------------------------------"

if [[ "$FAIL" -gt 0 ]]; then
  echo "Please resolve the [FAIL] items above before the workshop."
  exit 1
fi
