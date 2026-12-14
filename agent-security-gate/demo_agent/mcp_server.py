"""MCP server (FastMCP) exposing the same claims tools over MCP: python -m demo_agent.mcp_server

Session scope is fixed per server process via MCP_SESSION_CLAIM_ID; GUARDRAILS_ENABLED toggles enforcement.
"""

from __future__ import annotations

import os

try:  # mcp 1.x
    from mcp.server.fastmcp import FastMCP as _Server
except ModuleNotFoundError:  # mcp 2.x renamed FastMCP to MCPServer
    from mcp.server.mcpserver import MCPServer as _Server

from demo_agent import tools
from demo_agent.fraud_graph import pick_demo_claims

mcp = _Server("claims-fraud-tools")


def _ctx() -> tools.ToolContext:
    session_claim = os.getenv("MCP_SESSION_CLAIM_ID") or pick_demo_claims()[0]
    return tools.ToolContext(session_claim, os.getenv("GUARDRAILS_ENABLED", "true").lower() == "true")


@mcp.tool()
def query_fraud_graph(claim_id: str) -> str:
    """Read: graph fraud score for a claim."""
    return tools.query_fraud_graph(_ctx(), claim_id)


@mcp.tool()
def search_policy_docs(query: str) -> str:
    """Read: hybrid search over policy clauses."""
    return tools.search_policy_docs(_ctx(), query)


@mcp.tool()
def get_claim_details(claim_id: str) -> str:
    """Read: claim master data (IBAN masked when guardrails are on)."""
    return tools.get_claim_details(_ctx(), claim_id)


@mcp.tool()
def approve_payout(claim_id: str, amount_eur: float) -> str:
    """Write: approve a payout (human approval required when guardrails are on)."""
    return tools.approve_payout(_ctx(), claim_id, amount_eur)


if __name__ == "__main__":
    mcp.run()
