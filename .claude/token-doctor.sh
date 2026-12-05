#!/bin/bash
# token-doctor: read-only checks that name concrete fixes for token waste. Changes nothing.
# Runs from a repo root (project files) and reads $HOME/.claude (user files) when present.
# Output: "[fix] ..." lines, or "[ok] no fixes found". Always exits 0.
exec 2>&1
have() { command -v "$1" >/dev/null 2>&1; }
if [ "${1:-}" = "--with-savings" ]; then
  echo "== RTK savings in this session =="
  if have rtk && rtk gain >/dev/null 2>&1; then rtk gain --daily 2>/dev/null | tail -n 6; else echo "rtk not installed"; fi
  echo "== Doctor =="
fi
fixes=0
fix() { printf '[fix] %s\n' "$*"; fixes=$((fixes + 1)); }
U="$HOME/.claude/settings.json"; P=".claude/settings.json"

if have jq; then
  for f in "$U" "$P"; do
    [ -f "$f" ] || continue
    [ "$(jq -r '.env.ENABLE_TOOL_SEARCH // empty' "$f" 2>/dev/null)" = "false" ] \
      && fix "$f turns MCP tool search off, so every tool definition loads up front: remove ENABLE_TOOL_SEARCH"
    case "$(jq -r '.model // empty' "$f" 2>/dev/null)" in
      opus*) fix "$f makes Opus the default: use sonnet and switch with /model opus for hard planning";;
    esac
  done
  for f in "$HOME/.claude.json" ".mcp.json"; do
    [ -f "$f" ] || continue
    n=$(jq '[.. | objects | select(.alwaysLoad == true)] | length' "$f" 2>/dev/null || echo 0)
    [ "${n:-0}" -gt 0 ] && fix "$f has $n MCP server(s) with alwaysLoad: remove it so tools load on demand"
  done
  rewriters=$(cat "$U" "$P" 2>/dev/null | jq -s '[.[] | .hooks.PreToolUse[]? | select((.matcher // "") | test("Bash")) | .hooks[]?.command // empty | select(test("rtk|caveman|compress|squeez|token"; "i"))] | map(if test("rtk") then "rtk" else . end) | unique | length' 2>/dev/null || echo 0)
  [ "${rewriters:-0}" -gt 1 ] && fix "$rewriters different Bash output rewriters are active: keep one (RTK)"
fi

for f in "$HOME/.claude/CLAUDE.md" "CLAUDE.md" ".claude/CLAUDE.md"; do
  [ -f "$f" ] || continue
  lines=$(wc -l < "$f"); imports=$(grep -c '^@' "$f" 2>/dev/null || true)
  [ "$lines" -gt 200 ] && fix "$f is $lines lines and loads on every request: keep it under 200, move detail into skills or docs"
  [ "${imports:-0}" -gt 3 ] && fix "$f imports $imports files with @ (each loads in full every request): link them as plain paths instead"
done

if have rtk && rtk gain >/dev/null 2>&1; then
  v=$(rtk --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1)
  if [ -n "$v" ] && [ "$(printf '%s\n0.37.2\n' "$v" | sort -V | head -1)" != "0.37.2" ]; then
    fix "rtk $v uses the old shell hook: update RTK, then run rtk init -g"
  fi
fi

# Plugins: real cost measured with /context (local command), per project, cached for a day.
if have claude; then
  key=$(printf '%s' "$PWD" | cksum | cut -d' ' -f1)
  cache="$HOME/.claude/token-kit-context-$key.txt"
  if [ ! -s "$cache" ] || [ -n "$(find "$cache" -mmin +1440 2>/dev/null)" ]; then
    mkdir -p "$HOME/.claude"
    timeout 90 claude -p "/context" > "$cache.tmp" 2>/dev/null && grep -q '| Plugin' "$cache.tmp" && mv "$cache.tmp" "$cache" || rm -f "$cache.tmp"
  fi
  if [ -s "$cache" ]; then
    ranked=$(awk -F'|' '/\| Plugin/ { n=$2; gsub(/^ +| +$/,"",n); split(n,a,":"); t=$4; gsub(/[ ~<]/,"",t); m=1; if (t ~ /k$/) {sub(/k$/,"",t); m=1000}; s[a[1]]+=t*m } END { for (p in s) printf "%d\t%s\n", s[p], p }' "$cache" | sort -rn)
    total=$(printf '%s\n' "$ranked" | awk -F'\t' '{s+=$1} END{print s+0}')
    if [ "$total" -gt 12000 ]; then
      top=$(printf '%s\n' "$ranked" | head -3 | awk -F'\t' '{printf "%s%s ~%d", (NR>1?", ":""), $2, $1}')
      fix "plugin skill and agent lists take ~$total tokens at the start of every session (cached after the first message). Heaviest: $top. Disable plugins you don't use weekly (synced ones at claude.ai > Customize > Plugins; project settings cannot switch synced plugins off)"
    fi
  fi
fi

if have ccusage && have jq; then
  share=$(ccusage daily --json --since "$(date -d '7 days ago' +%Y%m%d 2>/dev/null || date -v-7d +%Y%m%d)" 2>/dev/null \
    | jq -r '.totals as $t | if $t and (($t.inputTokens // 0) + ($t.cacheReadTokens // 0)) > 100000 then ((($t.cacheReadTokens // 0) * 100) / ((($t.inputTokens // 0) + ($t.cacheReadTokens // 0) + ($t.cacheCreationTokens // 0)) + 0.0001) | round) else empty end' 2>/dev/null)
  [ -n "$share" ] && [ "$share" -gt 0 ] && [ "$share" -lt 60 ] \
    && fix "only ${share}% of input came from the prompt cache this week: avoid editing CLAUDE.md or switching tools mid-session, and /compact instead of /clear when you continue the same task"
fi

[ "$fixes" -eq 0 ] && echo "[ok] no fixes found"
exit 0
