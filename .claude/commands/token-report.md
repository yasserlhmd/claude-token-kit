---
description: Token savings and context bloat for this session
allowed-tools: Bash(sh:*), Bash(bash:*)
---

!`sh -c 'command -v rtk >/dev/null && rtk gain --daily 2>/dev/null | tail -n 6 || echo "rtk: not installed"; echo "remote: ${CLAUDE_CODE_REMOTE:-false} | subagents: ${CLAUDE_CODE_SUBAGENT_MODEL:-default}"; echo "== Doctor =="; bash .claude/token-doctor.sh' 2>&1`

Summarize the output in at most 5 lines: RTK savings in this session, then every [fix] line in plain words with the biggest first. Remind me that real plan limits are in Settings > Usage, and that /usage and /context show what fills this session. Run nothing else.
