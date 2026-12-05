#!/usr/bin/env bash
# Compact token-usage report. Read-only, no installs.
set -uo pipefail
have() { command -v "$1" >/dev/null 2>&1; }
S="$HOME/.claude/settings.json"

echo "== Current 5-hour block =="
if have ccusage; then ccusage blocks --active 2>/dev/null | tail -n 15
else npx -y ccusage@latest blocks --active 2>/dev/null | tail -n 15 || echo "ccusage unavailable"; fi

echo; echo "== Last 7 days =="
if have ccusage; then ccusage daily --since "$(date -d '7 days ago' +%Y%m%d)" 2>/dev/null | tail -n 14; fi

echo; echo "== RTK savings =="
if have rtk && rtk --help 2>&1 | grep -qi gain; then rtk gain 2>/dev/null | head -n 15
else echo "rtk not installed (run /token-setup)"; fi

echo; echo "== Always-loaded context =="
[ -f "$HOME/.claude/CLAUDE.md" ] && echo "global CLAUDE.md: $(wc -l < "$HOME/.claude/CLAUDE.md") lines (target < 200)"
[ -f CLAUDE.md ] && echo "./CLAUDE.md: $(wc -l < CLAUDE.md) lines"
if [ -f "$S" ] && have jq; then
  echo "model: $(jq -r '.model // "default"' "$S")  |  subagents: $(jq -r '.env.CLAUDE_CODE_SUBAGENT_MODEL // "default"' "$S")"
  echo "PreToolUse hooks: $(jq '[.hooks.PreToolUse[]?] | length' "$S")"
fi
have claude && echo "MCP servers configured: $(claude mcp list 2>/dev/null | grep -c ':' || echo '?')"
if have claude; then
  plugins=$(claude plugin list 2>/dev/null | grep -c . || true)
  echo "plugins installed: ${plugins:-?} (each adds its skill descriptions to every request)"
fi
if [ -f "$HOME/.claude/token-kit.json" ] && have jq; then
  echo "token-kit added: $(jq -r '(.added // []) | join(", ")' "$HOME/.claude/token-kit.json")"
fi
exit 0
