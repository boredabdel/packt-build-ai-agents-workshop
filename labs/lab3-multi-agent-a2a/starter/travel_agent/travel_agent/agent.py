"""Lab 3 Starter: Travel Orchestrator Agent coordinating local weather_agent + remote A2A currency_agent."""

import httpx
from dotenv import load_dotenv
from google.adk.agents import Agent
from google.adk.agents.remote_a2a_agent import RemoteA2aAgent
from google.adk.tools.agent_tool import AgentTool

from .discovery import discover_a2a_agent_card
from .llm_config import CloudRunIAMAuth, create_llm
from .weather_agent import weather_agent

load_dotenv()

currency_card_url = discover_a2a_agent_card("currency-agent")

# TODO (Lab 3 - Step 1):
# Instantiate `currency_remote_agent` using RemoteA2aAgent:
#   - name="currency_agent"
#   - description="Remote specialist agent for currency exchange rates, conversions, and treasury FX quotes."
#   - agent_card=currency_card_url
#   - httpx_client=httpx.AsyncClient(auth=CloudRunIAMAuth(currency_card_url), timeout=60.0)
currency_remote_agent = RemoteA2aAgent(
    name="currency_agent",
    description="Remote specialist agent for currency exchange rates, conversions, and treasury FX quotes.",
    agent_card=currency_card_url,
    httpx_client=httpx.AsyncClient(auth=CloudRunIAMAuth(currency_card_url), timeout=60.0),
)

TRAVEL_INSTRUCTION = """You are a helpful Travel Planning Orchestrator.
You coordinate two specialist sub-agents:
1. `weather_agent` — delegate any weather or packing questions here.
2. `currency_agent` — delegate any currency exchange rate, conversion, or FX quote questions here.

When a user asks a multi-part question (e.g., both weather AND currency), delegate to each
relevant specialist and combine their answers into a single clear travel briefing.
"""

# TODO (Lab 3 - Step 1):
# Wrap BOTH `weather_agent` and `currency_remote_agent` with `AgentTool(agent=...)`
# in `tools=[...]` so the orchestrator can invoke both specialists and synthesize one briefing.
root_agent = Agent(
    name="travel_agent",
    model=create_llm(),
    description="Travel assistant orchestrating local weather intelligence and remote A2A currency conversion.",
    instruction=TRAVEL_INSTRUCTION,
    tools=[AgentTool(agent=weather_agent)],  # <-- TODO: add AgentTool(agent=currency_remote_agent)
)
