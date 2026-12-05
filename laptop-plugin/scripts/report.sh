#!/usr/bin/env bash
# Compact token-usage report: current block, savings over time, always-loaded context, doctor. Read-only.
set -uo pipefail
exec 2>&1
have() { command -v "$1" >/dev/null 2>&1; }
HERE="$(cd "$(dirname "$0")" && pwd)"
S="$HOME/.claude/settings.json"
SINCE="$(date -d '6 days ago' +%Y%m%d 2>/dev/null || date -v-6d +%Y%m%d)"
CC() { if have ccusage; then ccusage "$@"; else return 1; fi; }   # no npx: never fetch unpinned code

DOCTOR="$(bash "$HERE/doctor.sh")"   # first: it builds the plugin cost cache shown below

echo "== Current 5-hour block =="
CC blocks --active 2>/dev/null | tail -n 12 || echo "ccusage not installed (run /token-setup)"

echo; echo "== Savings over time (last 7 days) =="
if have rtk && rtk gain >/dev/null 2>&1 && have jq; then
  rtk gain --all --format json 2>/dev/null | jq -r --arg since "$SINCE" '
    ([.daily[]? | select((.date | gsub("-"; "")) >= $since)]) as $d
    | "RTK saved per day (tokens kept out of Claude):",
      ($d[] | "  \(.date)  \(.saved_tokens) saved of \(.input_tokens) (\(.savings_pct | floor)%) in \(.commands) commands"),
      (if ($d | length) == 0 then "  nothing yet: RTK counts once Claude runs shell commands" else
       "  7-day total: \([$d[].saved_tokens] | add) tokens saved" end),
      "  since install: \(.summary.total_saved) tokens saved in \(.summary.total_commands) commands"' 2>/dev/null \
    || echo "RTK history unavailable"
else
  echo "rtk not installed (run /token-setup)"
fi
if have jq; then
  CC daily --json --since "$SINCE" 2>/dev/null | jq -r '
    "Claude usage per day (all tokens, incl. cache):",
    (.daily[]? | "  \(.date)  \(.totalTokens) tokens"),
    (.totals | if . and (((.inputTokens // 0) + (.cacheReadTokens // 0)) > 100000) then "  cache share: \(((.cacheReadTokens // 0) * 100 / (((.inputTokens // 0) + (.cacheReadTokens // 0) + (.cacheCreationTokens // 0)) + 0.0001)) | round)% of input came from the prompt cache (higher is cheaper)" else empty end)' 2>/dev/null \
    || echo "Claude usage history unavailable"
fi

echo; echo "== Always-loaded context =="
[ -f "$HOME/.claude/CLAUDE.md" ] && echo "global CLAUDE.md: $(wc -l < "$HOME/.claude/CLAUDE.md") lines (target < 200)"
[ -f CLAUDE.md ] && echo "./CLAUDE.md: $(wc -l < CLAUDE.md) lines"
if [ -f "$S" ] && have jq; then
  echo "model: $(jq -r '.model // "default"' "$S")  |  subagents: $(jq -r '.env.CLAUDE_CODE_SUBAGENT_MODEL // "default"' "$S")  |  PreToolUse hooks: $(jq '[.hooks.PreToolUse[]?] | length' "$S")"
fi
if have claude; then
  echo "MCP servers: $(claude mcp list 2>/dev/null | grep -c ':' || true)  |  plugins enabled: $(claude plugin list --json 2>/dev/null | jq '[.[]? | select(.enabled != false)] | length' 2>/dev/null || echo '?')"
fi
if [ -f "$HOME/.claude/token-kit.json" ] && have jq; then
  echo "token-kit added: $(jq -r '(.added // []) | join(", ")' "$HOME/.claude/token-kit.json")"
fi

ctx="$HOME/.claude/token-kit-context-$(printf '%s' "$PWD" | cksum | cut -d' ' -f1).txt"
if [ -s "$ctx" ]; then
  echo "measured at session start (/context): $(grep -E '^\| (Skills|Custom agents|MCP tools|Memory files) \|' "$ctx" | awk -F'|' '{gsub(/^ +| +$/,"",$2); gsub(/ /,"",$3); printf "%s%s %s", (NR>1?", ":""), $2, $3}')"
  echo "heaviest plugins (tokens per session):"
  awk -F'|' '/\| Plugin/ { n=$2; gsub(/^ +| +$/,"",n); split(n,a,":"); t=$4; gsub(/[ ~<]/,"",t); m=1; if (t ~ /k$/) {sub(/k$/,"",t); m=1000}; s[a[1]]+=t*m } END { for (p in s) printf "%d\t%s\n", s[p], p }' "$ctx" | sort -rn | head -5 | awk -F'\t' '{printf "  %6d  %s\n", $1, $2}'
fi

echo; echo "== Doctor =="
echo "$DOCTOR"
exit 0
