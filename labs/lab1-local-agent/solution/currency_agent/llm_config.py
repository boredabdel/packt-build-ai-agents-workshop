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

    # Always route via LiteLLM's OpenAI-compatible adapter so both
    # LM Studio (localhost:1234/v1) and Ollama (Cloud Run /v1) work identically.
    litellm_model = model_name if model_name.startswith("openai/") else f"openai/{model_name}"

    return LiteLlm(
        model=litellm_model,
        api_base=api_base,
        api_key=api_key,
    )
