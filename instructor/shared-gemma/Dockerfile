# Multi-model Ollama container for Google Cloud Run GPU (NVIDIA L4)
# Bakes BOTH Gemma 4 (primary agent LLM) and ShieldGemma 2B (Lab 4 guardrail judge)
# directly into the image so Cloud Run cold starts never download weights at runtime.

FROM ollama/ollama:latest

ARG MODEL_TAG=gemma4:e4b
ARG GUARD_MODEL_TAG=shieldgemma:2b

ENV OLLAMA_HOST=0.0.0.0:8080
ENV OLLAMA_MODELS=/root/.ollama/models
ENV OLLAMA_KEEP_ALIVE=-1
ENV OLLAMA_NUM_PARALLEL=4
ENV OLLAMA_MAX_LOADED_MODELS=2
ENV OLLAMA_FLASH_ATTENTION=1

# Start Ollama briefly during image build to pull and cache both models
RUN set -e; \
    ollama serve > /tmp/ollama-build.log 2>&1 & \
    SERVER_PID=$!; \
    for i in $(seq 1 30); do \
      if ollama list >/dev/null 2>&1; then break; fi; \
      sleep 1; \
    done; \
    echo "Pulling primary model: ${MODEL_TAG}"; \
    ollama pull "${MODEL_TAG}"; \
    if [ -n "${GUARD_MODEL_TAG}" ]; then \
      echo "Pulling guardrail model: ${GUARD_MODEL_TAG}"; \
      ollama pull "${GUARD_MODEL_TAG}"; \
    fi; \
    kill "${SERVER_PID}" || true; \
    wait "${SERVER_PID}" || true; \
    rm -f /tmp/ollama-build.log

EXPOSE 8080

ENTRYPOINT ["/bin/ollama"]
CMD ["serve"]
