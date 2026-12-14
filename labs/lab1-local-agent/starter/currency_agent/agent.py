"""Lab 1: Local Currency Agent built with Google ADK + LiteLLM + LM Studio."""

from dotenv import load_dotenv
from google.adk.agents import Agent

from .llm_config import create_llm
from .tools import get_exchange_rate, save_preferred_currency

load_dotenv()

SYSTEM_INSTRUCTION = """You are a helpful, precise currency conversion assistant.
Use the `get_exchange_rate` tool whenever the user asks about currency exchange rates or conversions.
Use `save_preferred_currency` whenever the user tells you their preferred or home currency.
Always show the exchange rate used and the calculated amount clearly.
If the user asks about topics unrelated to currency conversion, politely explain that you only handle currency questions.
"""

# TODO (Lab 1 - Step 3):
# Create `root_agent` using ADK's `Agent` class:
#   - name="currency_agent"
#   - model=create_llm()
#   - description="Answers currency exchange rate and conversion questions."
#   - instruction=SYSTEM_INSTRUCTION
#   - tools=[get_exchange_rate, save_preferred_currency]
root_agent = Agent(
    name="currency_agent",
    model=create_llm(),
    description="Answers currency exchange rate and conversion questions.",
    instruction=SYSTEM_INSTRUCTION,
    tools=[],  # <-- TODO: register get_exchange_rate and save_preferred_currency
)
