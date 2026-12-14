"""Portable Cloud Run IAM + Local OIDC token, httpx.Auth, requests.Auth, and LiteLLM helper."""

import os
import time
from typing import AsyncGenerator
from urllib.parse import urlparse

import httpx
import requests
from google.adk.models.lite_llm import LiteLlm
from google.adk.models.llm_request import LlmRequest
from google.adk.models.llm_response import LlmResponse
from google.auth.transport.requests import Request as GoogleAuthRequest
from google.oauth2 import id_token

_TOKEN_CACHE: dict[str, tuple[str, float]] = {}


def get_cloud_run_audience(url: str) -> str:
    parsed = urlparse(url)
    return f"{parsed.scheme}://{parsed.netloc}"


def get_cloud_run_id_token(target_url: str) -> str | None:
    parsed = urlparse(target_url)
    if parsed.scheme != "https" or parsed.hostname in {"localhost", "127.0.0.1"}:
        return None

    audience = get_cloud_run_audience(target_url)
    now = time.time()
    cached = _TOKEN_CACHE.get(audience)
    if cached and cached[1] > now + 120:
        return cached[0]

    token = id_token.fetch_id_token(GoogleAuthRequest(), audience)
    _TOKEN_CACHE[audience] = (token, now + 3000)
    return token


class CloudRunIAMAuth(httpx.Auth):
    def __init__(self, target_url: str):
        self.target_url = target_url

    def auth_flow(self, request: httpx.Request):
        token = get_cloud_run_id_token(self.target_url)
        if token:
            request.headers["Authorization"] = f"Bearer {token}"
        yield request


class CloudRunRequestsAuth(requests.auth.AuthBase):
    def __init__(self, target_url: str):
        self.target_url = target_url

    def __call__(self, r):
        token = get_cloud_run_id_token(self.target_url)
        if token:
            r.headers["X-Serverless-Authorization"] = f"Bearer {token}"
        return r


class CloudRunLiteLlm(LiteLlm):
    async def generate_content_async(
        self, llm_request: LlmRequest, stream: bool = False
    ) -> AsyncGenerator[LlmResponse, None]:
        if os.getenv("LLM_AUTH_MODE", "none").lower() == "cloud_run_iam":
            api_base = self._additional_args.get("api_base") or os.getenv("LLM_API_BASE", "")
            token = get_cloud_run_id_token(api_base)
            if token:
                headers = dict(self._additional_args.get("extra_headers") or {})
                headers["Authorization"] = f"Bearer {token}"
                self._additional_args["extra_headers"] = headers

        async for response in super().generate_content_async(llm_request, stream=stream):
            yield response


def create_llm() -> LiteLlm:
    api_base = os.getenv("LLM_API_BASE", "http://localhost:1234/v1")
    model_name = os.getenv("LLM_MODEL", "google/gemma-4-e4b")
    api_key = os.getenv("LLM_API_KEY", "not-needed")
    litellm_model = model_name if model_name.startswith("openai/") else f"openai/{model_name}"

    return CloudRunLiteLlm(
        model=litellm_model,
        api_base=api_base,
        api_key=api_key,
    )
