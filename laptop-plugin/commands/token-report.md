---
description: Show token usage, savings and context bloat
allowed-tools: Bash(bash:*)
---

!`bash "${CLAUDE_PLUGIN_ROOT}/scripts/report.sh" 2>&1`

Summarize the report above in at most 6 lines: current block usage, 7-day trend, RTK savings, and the single biggest fix (for example a CLAUDE.md over 200 lines, too many MCP servers or plugins). End with: "For the exact breakdown by skill, plugin and MCP server, run /usage (press f to apply fixes), and `claude plugin details <name>` for a plugin's always-on cost." Do not run any other commands.
