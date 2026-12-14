"""Vendor-neutral LLM factory for ADK using LiteLLM.

Works with LM Studio locally (Lab 1) and Ollama on Cloud Run (Labs 2-4)
via the standard OpenAI-compatible /v1 API.
"""

import os
from google.adk.models.lite_llm import LiteLlm


def create_llm() -> LiteLlm:
    api_base = os.getenv("LLM_API_BASE", "http://localhost:1234/v1")
    model_name = os.getenv("LLM_MODEL", "google/gemma-4-e4b")
    api_key = os.getenv("LLM_API_KEY", "lm-studio")

    # TODO (Lab 1 - Step 3):
    # Return a LiteLlm instance targeting the OpenAI-compatible /v1 endpoint.
    # Hint: Prefix model_name with "openai/" unless it already contains a provider prefix
    # (or pass f"openai/{model_name}" so LiteLLM routes to api_base cleanly).
    raise NotImplementedError("Complete create_llm() in currency_agent/llm_config.py")
