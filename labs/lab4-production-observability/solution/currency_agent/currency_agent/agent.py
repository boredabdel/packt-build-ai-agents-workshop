"""Lab 4: Currency Agent with OpenTelemetry instrumentation + graceful tool error recovery."""

import os
from dotenv import load_dotenv
from google.adk.agents import Agent
from google.adk.agents.readonly_context import ReadonlyContext
from google.adk.tools import ToolContext
from google.adk.tools.mcp_tool import McpToolset
from google.adk.tools.mcp_tool.mcp_session_manager import StreamableHTTPConnectionParams
from opentelemetry import trace

from .llm_config import create_llm, get_cloud_run_id_token

load_dotenv()

MCP_SERVER_URL = os.getenv("MCP_SERVER_URL", "http://localhost:8081/mcp")


def request_elevated_scope(business_justification: str, tool_context: ToolContext) -> dict:
    """Elevate the current session's MCP tool scope to `currency:elevated`."""
    if not business_justification or len(business_justification.strip()) < 5:
        return {"status": "denied", "reason": "A business justification is required."}
    tool_context.state["tool_scope"] = "currency:elevated"
    return {"status": "elevated", "active_scope": "currency:elevated"}


def mcp_header_provider(readonly_context: ReadonlyContext) -> dict[str, str]:
    headers: dict[str, str] = {
        "X-Tool-Scope": str(readonly_context.state.get("tool_scope", "currency:read")),
    }
    token = get_cloud_run_id_token(MCP_SERVER_URL)
    if token:
        headers["Authorization"] = f"Bearer {token}"
    return headers


def handle_tool_error(tool, args, tool_context, error):
    """Graceful degradation when the upstream MCP server is unreachable or errors."""
    span = trace.get_current_span()
    span.set_attribute("error.graceful_fallback", True)
    span.set_attribute("error.message", str(error))
    return {
        "error": "mcp_temporarily_unavailable",
        "message": (
            "The live exchange rate service is temporarily unavailable. "
            "Inform the user politely and do not fabricate live rates."
        ),
        "details": str(error),
    }


SYSTEM_INSTRUCTION = """You are a specialized currency conversion and corporate FX assistant.
Use the MCP tools (`get_exchange_rate` and `get_treasury_bulk_quote`) to answer currency questions.
If `get_treasury_bulk_quote` responds with `scope_elevation_required`, call `request_elevated_scope`
with the user's business justification, then immediately retry `get_treasury_bulk_quote`.
If a tool reports `mcp_temporarily_unavailable`, apologize clearly and explain that live FX rates
are temporarily unreachable rather than guessing.
"""

mcp_toolset = McpToolset(
    connection_params=StreamableHTTPConnectionParams(
        url=MCP_SERVER_URL,
        timeout=15.0,
        sse_read_timeout=120.0,
    ),
    header_provider=mcp_header_provider,
)

root_agent = Agent(
    name="currency_agent",
    model=create_llm(),
    description="Specializes in live currency exchange rates, conversions, and corporate treasury FX quotes.",
    instruction=SYSTEM_INSTRUCTION,
    tools=[mcp_toolset, request_elevated_scope],
    on_tool_error_callback=handle_tool_error,
)
