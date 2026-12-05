---
description: Show token usage, savings and context bloat
allowed-tools: Bash(bash "${CLAUDE_PLUGIN_ROOT}/scripts/report.sh")
---

!`bash "${CLAUDE_PLUGIN_ROOT}/scripts/report.sh"`

Summarize the report above in at most 6 lines: current block usage, 7-day savings, the heaviest always-loaded item, and every [fix] line in plain words, biggest first. End with: "For the exact breakdown, run /usage (press f to apply fixes)." Do not run any other command.
