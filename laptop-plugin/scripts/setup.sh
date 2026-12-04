#!/usr/bin/env bash
# Claude Code token-saving setup for Linux (CachyOS / Arch).
# Safe to re-run: every step checks first and skips what is already in place.
# Backs up ~/.claude/settings.json before changing it.
#
# Installs:  RTK (shell output), context-mode (MCP/web output), ccusage (usage reports)
# Sets:      Sonnet as default model, Haiku for subagents, MCP tool search left on
# Skips on purpose (overlap or low value): caveman, Serena, LLMLingua, claude-monitor, extra gauges

set -uo pipefail

CLAUDE_DIR="$HOME/.claude"
SETTINGS="$CLAUDE_DIR/settings.json"
STAMP="$(date +%Y%m%d-%H%M%S)"

ok()   { printf '  [ok]   %s\n' "$*"; }
skip() { printf '  [skip] %s\n' "$*"; }
warn() { printf '  [warn] %s\n' "$*"; }
step() { printf '\n== %s ==\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }
# Non-interactive safe: inside Claude Code there is no password prompt.
pac() {
  if sudo -n true 2>/dev/null; then sudo pacman -S --needed --noconfirm "$@"
  elif [ -t 0 ]; then sudo pacman -S --needed --noconfirm "$@"
  else warn "needs sudo: run in a terminal:  sudo pacman -S --needed $*"; return 1; fi
}

# ---------------------------------------------------------------- 0. checks
step "0. Prerequisites"
have claude || { echo "Claude Code CLI not found. Install it first."; exit 1; }
ok "claude $(claude --version 2>/dev/null | head -1)"

if ! have jq; then
  echo "  jq is needed to edit settings safely."
  pac jq || exit 1
fi
ok "jq present"

mkdir -p "$CLAUDE_DIR"
[ -f "$SETTINGS" ] || echo '{}' > "$SETTINGS"
jq empty "$SETTINGS" 2>/dev/null || { echo "settings.json is not valid JSON. Fix it first."; exit 1; }
cp "$SETTINGS" "$SETTINGS.bak-$STAMP"
ok "backup: $SETTINGS.bak-$STAMP"

# ---------------------------------------------------------------- 1. settings
step "1. Model and context settings"
tmp="$(mktemp)"
jq '
  # Sonnet for everyday work (switch with /model opus only for hard planning)
  (if .model == null then .model = "sonnet" else . end)
  # Haiku for subagents
  | .env = (.env // {})
  | (if .env.CLAUDE_CODE_SUBAGENT_MODEL == null
       then .env.CLAUDE_CODE_SUBAGENT_MODEL = "haiku" else . end)
  # Keep MCP tool search on (only names load at start): remove a forced-off value
  | (if (.env.ENABLE_TOOL_SEARCH // "") == "false" then del(.env.ENABLE_TOOL_SEARCH) else . end)
  # Keep 90 days of transcripts so ccusage has history (default 30)
  | (if .cleanupPeriodDays == null then .cleanupPeriodDays = 90 else . end)
' "$SETTINGS" > "$tmp" && jq empty "$tmp" && mv "$tmp" "$SETTINGS"
ok "model: $(jq -r '.model' "$SETTINGS")  |  subagents: $(jq -r '.env.CLAUDE_CODE_SUBAGENT_MODEL' "$SETTINGS")"
[ "$(jq -r '.model' "$SETTINGS")" != "sonnet" ] && warn "an existing model setting was kept; change with /model if you want Sonnet"

# ---------------------------------------------------------------- 2. RTK
step "2. RTK (compacts git/test/build/lint output)"
is_rtk() { have rtk && rtk gain >/dev/null 2>&1; }
if is_rtk; then
  skip "rtk already installed ($(rtk --version))"
elif have rtk; then
  warn "a different 'rtk' binary is on PATH (unrelated crate). Remove it, then re-run."
else
  curl -fsSL https://raw.githubusercontent.com/rtk-ai/rtk/refs/heads/master/install.sh -o /tmp/rtk-install.sh \
    && { RTK_EDITION=oss sh /tmp/rtk-install.sh || RTK_EDITION=oss RTK_VERSION=v1.3.0 sh /tmp/rtk-install.sh; } >/dev/null 2>&1
  export PATH="$HOME/.local/bin:$PATH"
  is_rtk && ok "rtk installed ($(rtk --version))" || warn "rtk install failed; see github.com/rtk-ai/rtk"
fi
if is_rtk; then
  if jq -e '[.hooks.PreToolUse[]?.hooks[]?.command // empty] | any(test("rtk hook claude|rtk-rewrite"))' "$SETTINGS" >/dev/null 2>&1; then
    skip "rtk hook already registered"
  else
    rtk init -g --auto-patch >/dev/null 2>&1 && ok "rtk hook registered (global)" || warn "run: rtk init -g"
  fi
fi

# ---------------------------------------------------------------- 3. context-mode
step "3. context-mode (sandboxes bulky MCP / web-fetch output)"
if claude plugin list 2>/dev/null | grep -qi 'context-mode'; then
  skip "context-mode plugin already installed"
else
  claude plugin marketplace add mksglu/context-mode >/dev/null 2>&1 || true
  if claude plugin install context-mode@context-mode 2>/dev/null; then
    ok "context-mode installed"
  else
    warn "CLI install failed. Inside Claude Code run:  /plugin marketplace add mksglu/context-mode  then /plugin and install context-mode"
  fi
fi

# ---------------------------------------------------------------- 4. monitors
step "4. Usage monitors (no hooks, zero runtime cost)"
if have ccusage; then
  skip "ccusage already installed"
elif have bun; then
  bun add -g ccusage >/dev/null && ok "ccusage installed (bun)"
elif have npm; then
  npm i -g --prefix "$HOME/.local" ccusage >/dev/null && ok "ccusage installed to ~/.local/bin"
else
  warn "no npm/bun; use: npx ccusage@latest"
fi


# ---------------------------------------------------------------- 5. verify
step "5. Overlap and speed check"
jq empty "$SETTINGS" && ok "settings.json valid"

bash_hooks=$(jq '[.hooks.PreToolUse[]? | select((.matcher // "") | test("Bash"))] | length' "$SETTINGS" 2>/dev/null || echo 0)
dupes=$(jq '[.hooks.PreToolUse[]?.hooks[]?.command // empty] | group_by(.) | map(select(length>1)) | length' "$SETTINGS" 2>/dev/null || echo 0)
[ "$dupes" = "0" ] && ok "no duplicated hook commands" || warn "$dupes duplicated hook command(s) in settings.json"
[ "$bash_hooks" -le 1 ] && ok "one Bash pre-hook in user settings" \
  || warn "$bash_hooks Bash pre-hooks in settings.json; keep only RTK for Bash"

if have rtk && rtk gain >/dev/null 2>&1; then
  t0=$(date +%s%N); rtk git status >/dev/null 2>&1; t1=$(date +%s%N)
  ok "rtk overhead check: $(( (t1-t0)/1000000 )) ms for 'rtk git status'"
fi

if [ -f "$CLAUDE_DIR/CLAUDE.md" ]; then
  lines=$(wc -l < "$CLAUDE_DIR/CLAUDE.md")
  [ "$lines" -gt 200 ] && warn "~/.claude/CLAUDE.md is $lines lines (target < 200). Loaded on every request." \
                       || ok "~/.claude/CLAUDE.md is $lines lines"
fi

step "Done. Restart Claude Code, then inside it:"
cat <<'EOF'
  /usage     apply suggested fixes with  f
  /context   check what fills the window (MCP, skills, memory)
  /mcp       disable servers this project does not need
  /effort    lower it for routine edits

  Track savings:  rtk gain   |   ccusage blocks --active   |   claude plugin details <name>
  Undo settings:  cp ~/.claude/settings.json.bak-<stamp> ~/.claude/settings.json
EOF
