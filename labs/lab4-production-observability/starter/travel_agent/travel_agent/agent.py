"""Lab 4 Starter: Hardened Travel Orchestrator with OTel, Presidio, ShieldGemma, and Recovery."""

import httpx
from dotenv import load_dotenv
from google.adk.agents import Agent
from google.adk.agents.remote_a2a_agent import RemoteA2aAgent
from google.adk.tools.agent_tool import AgentTool

from .discovery import discover_a2a_agent_card
from .guardrails import guardrail_after_model, guardrail_before_model, handle_tool_error
from .llm_config import CloudRunIAMAuth, create_llm
from .telemetry import init_telemetry
from .weather_agent import weather_agent

load_dotenv()
init_telemetry("travel-agent")

currency_card_url = discover_a2a_agent_card("currency-agent")

currency_remote_agent = RemoteA2aAgent(
    name="currency_agent",
    description="Remote specialist agent for currency exchange rates, conversions, and treasury FX quotes.",
    agent_card=currency_card_url,
    httpx_client=httpx.AsyncClient(auth=CloudRunIAMAuth(currency_card_url), timeout=30.0),
)

TRAVEL_INSTRUCTION = """You are a helpful, production-hardened Travel Planning Orchestrator.
You coordinate two specialist sub-agents:
1. `weather_agent` — delegate any weather or packing questions here.
2. `currency_agent` — delegate any currency exchange rate, conversion, or FX quote questions here.

When a user asks a multi-part question (e.g., both weather AND currency), delegate to each
relevant specialist and combine their answers into a single clear travel briefing.
If one specialist is temporarily unavailable, still present the results from the available
specialist and politely explain which service was unreachable.
"""

# TODO (Lab 4 - Step 1):
# Attach `before_model_callback=guardrail_before_model`,
# `after_model_callback=guardrail_after_model`, and
# `on_tool_error_callback=handle_tool_error` to `root_agent`.
root_agent = Agent(
    name="travel_agent",
    model=create_llm(),
    description="Production travel orchestrator with weather sub-agent, remote A2A currency agent, guardrails, and telemetry.",
    instruction=TRAVEL_INSTRUCTION,
    tools=[AgentTool(agent=weather_agent), AgentTool(agent=currency_remote_agent)],
)
