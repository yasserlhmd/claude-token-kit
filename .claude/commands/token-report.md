---
description: Token savings and context bloat for this session
allowed-tools: Bash(sh:*)
---

!`sh -c 'command -v rtk >/dev/null && rtk gain 2>/dev/null | head -n 12 || echo "rtk: not installed"; echo; [ -f CLAUDE.md ] && echo "CLAUDE.md: $(wc -l < CLAUDE.md) lines (target < 60)"; [ -f .claude/settings.json ] && command -v jq >/dev/null && echo "model: $(jq -r ".model // \"default\"" .claude/settings.json) | hooks: $(jq "[.hooks[]?[]?] | length" .claude/settings.json)"; [ -f .mcp.json ] && command -v jq >/dev/null && echo "MCP servers in repo: $(jq ".mcpServers | length" .mcp.json)"; echo "remote: ${CLAUDE_CODE_REMOTE:-false} | subagents: ${CLAUDE_CODE_SUBAGENT_MODEL:-default}"' 2>&1`

Summarize the output in at most 5 lines and name the single biggest fix. Remind me that real plan limits are in Settings > Usage, and that /usage and /context show what fills this session. Run nothing else.
