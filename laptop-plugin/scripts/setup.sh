#!/usr/bin/env bash
# Claude Code token-saving setup for a laptop (Linux / macOS).
#   setup.sh                      install or update (safe to re-run; never duplicates)
#   setup.sh --with-context-mode  also install context-mode (opt-in: adds MCP tools and hooks)
#   setup.sh --uninstall          remove only what this kit added (recorded in ~/.claude/token-kit.json)
#
# Installs:  RTK (shell output, pinned and checksum-verified), ccusage (usage reports)
# Sets:      Sonnet default, Haiku subagents, MCP tool search left on
# Skips on purpose (overlap or low value): caveman, Serena, LLMLingua, claude-monitor

set -uo pipefail
exec 2>&1   # one stream for Claude to read

CLAUDE_DIR="$HOME/.claude"
SETTINGS="$CLAUDE_DIR/settings.json"
LEDGER="$CLAUDE_DIR/token-kit.json"
STAMP="$(date +%Y%m%d-%H%M%S)"
RTK_PIN="v1.3.0"   # installer and binary pinned to one release; the installer verifies checksums
MODE="${1:-install}"; [ -z "$MODE" ] && MODE=install

ok()   { printf '  [ok]   %s\n' "$*"; }
skip() { printf '  [skip] %s\n' "$*"; }
warn() { printf '  [warn] %s\n' "$*"; }
step() { printf '\n== %s ==\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }
is_rtk() { have rtk && rtk gain >/dev/null 2>&1; }
pkg() {  # install a system package without ever waiting for a password
  local p="$1"
  if have pacman; then cmd="pacman -S --needed --noconfirm $p"
  elif have apt-get; then cmd="apt-get install -y $p"
  elif have brew; then brew install "$p"; return $?
  else warn "install $p with your package manager, then re-run"; return 1; fi
  if sudo -n true 2>/dev/null; then sudo $cmd
  elif [ -t 0 ]; then sudo $cmd
  else warn "needs sudo: run in a terminal:  sudo $cmd"; return 1; fi
}
ledger_add() { jq --arg k "$1" '.added = ((.added // []) + [$k] | unique)' "$LEDGER" > "$LEDGER.tmp" && mv "$LEDGER.tmp" "$LEDGER"; }
ledger_has() { jq -e --arg k "$1" '(.added // []) | index($k)' "$LEDGER" >/dev/null 2>&1; }
save_settings() {  # write $1 (a file) to settings.json only if it changed, with one backup
  jq empty "$1" || return 1
  if [ "$(jq -S -c . "$1")" != "$(jq -S -c . "$SETTINGS")" ]; then
    cp "$SETTINGS" "$SETTINGS.bak-$STAMP"; mv "$1" "$SETTINGS"; return 0
  fi
  rm -f "$1"; return 1
}

step "0. Prerequisites"
have claude || { echo "[warn] Claude Code CLI not found. Install it first."; exit 0; }
have jq || pkg jq || { echo "[warn] jq is needed; install it and re-run."; exit 0; }
mkdir -p "$CLAUDE_DIR"
[ -f "$SETTINGS" ] || echo '{}' > "$SETTINGS"
jq empty "$SETTINGS" 2>/dev/null || { echo "[warn] settings.json is not valid JSON. Fix it first; nothing was changed."; exit 0; }
[ -f "$LEDGER" ] || echo '{"added":[]}' > "$LEDGER"
ok "claude $(claude --version 2>/dev/null | head -1)"

# ================================================================ uninstall
if [ "$MODE" = "--uninstall" ]; then
  step "Removing what token-kit added"
  tmp="$(mktemp)"; cp "$SETTINGS" "$tmp"
  ledger_has model && jq 'if .model == "sonnet" then del(.model) else . end' "$tmp" > "$tmp.2" && mv "$tmp.2" "$tmp"
  ledger_has subagent && jq 'if .env.CLAUDE_CODE_SUBAGENT_MODEL == "haiku" then del(.env.CLAUDE_CODE_SUBAGENT_MODEL) else . end | if .env == {} then del(.env) else . end' "$tmp" > "$tmp.2" && mv "$tmp.2" "$tmp"
  ledger_has cleanup && jq 'if .cleanupPeriodDays == 90 then del(.cleanupPeriodDays) else . end' "$tmp" > "$tmp.2" && mv "$tmp.2" "$tmp"
  save_settings "$tmp" && ok "settings restored (backup: $SETTINGS.bak-$STAMP)" || skip "settings already clean"
  if ledger_has rtk-hook && is_rtk; then rtk init -g --uninstall >/dev/null 2>&1 && ok "rtk hook removed" || warn "run: rtk init -g --uninstall"; fi
  if ledger_has context-mode; then claude plugin uninstall context-mode@context-mode >/dev/null 2>&1 && ok "context-mode removed" || warn "remove context-mode with /plugin"; fi
  rm -f "$LEDGER"
  echo; echo "Done. Binaries stay installed; remove them if you like: ~/.local/bin/rtk, ccusage (npm rm -g ccusage)."
  exit 0
fi

# ================================================================ install
step "1. Model and context settings"
tmp="$(mktemp)"; cp "$SETTINGS" "$tmp"
if [ "$(jq -r '.model // empty' "$tmp")" = "" ]; then jq '.model = "sonnet"' "$tmp" > "$tmp.2" && mv "$tmp.2" "$tmp"; ledger_add model; fi
if [ "$(jq -r '.env.CLAUDE_CODE_SUBAGENT_MODEL // empty' "$tmp")" = "" ]; then jq '.env = (.env // {}) | .env.CLAUDE_CODE_SUBAGENT_MODEL = "haiku"' "$tmp" > "$tmp.2" && mv "$tmp.2" "$tmp"; ledger_add subagent; fi
jq 'if (.env.ENABLE_TOOL_SEARCH // "") == "false" then del(.env.ENABLE_TOOL_SEARCH) else . end' "$tmp" > "$tmp.2" && mv "$tmp.2" "$tmp"
save_settings "$tmp" && ok "settings updated (backup: $SETTINGS.bak-$STAMP)" || skip "settings already set"
ok "model: $(jq -r '.model // "default"' "$SETTINGS")  |  subagents: $(jq -r '.env.CLAUDE_CODE_SUBAGENT_MODEL // "default"' "$SETTINGS")"

step "2. RTK (compacts git/test/build/lint output)"
if is_rtk; then
  skip "rtk already installed ($(rtk --version))"
elif have rtk; then
  warn "a different 'rtk' binary is on PATH (unrelated crate). Remove it, then re-run."
else
  inst="$(mktemp)"
  curl -fsSL "https://raw.githubusercontent.com/rtk-ai/rtk/$RTK_PIN/install.sh" -o "$inst" \
    && RTK_EDITION=oss RTK_VERSION="$RTK_PIN" sh "$inst" >/dev/null 2>&1
  rm -f "$inst"
  export PATH="$HOME/.local/bin:$PATH"
  is_rtk && ok "rtk installed ($(rtk --version))" || warn "rtk install failed; see github.com/rtk-ai/rtk"
fi
if is_rtk; then
  if jq -e '[.hooks.PreToolUse[]?.hooks[]?.command // empty] | any(test("rtk hook claude|rtk-rewrite"))' "$SETTINGS" >/dev/null 2>&1; then
    skip "rtk hook already registered"
  else
    rtk init -g --auto-patch >/dev/null 2>&1 && { ok "rtk hook registered (global)"; ledger_add rtk-hook; } || warn "run: rtk init -g"
  fi
fi

step "3. context-mode (optional: sandboxes bulky MCP / web-fetch output)"
if [ "$MODE" != "--with-context-mode" ]; then
  skip "context-mode not installed (opt-in: it adds MCP tools and hooks to every session; run setup.sh --with-context-mode if your sessions fetch big pages or logs)"
elif claude plugin list --json 2>/dev/null | jq -e 'any(.[]?; .id | startswith("context-mode@"))' >/dev/null 2>&1; then
  skip "context-mode already installed"
else
  claude plugin marketplace add mksglu/context-mode >/dev/null 2>&1 || true
  if claude plugin install context-mode@context-mode >/dev/null 2>&1; then ok "context-mode installed"; ledger_add context-mode
  else warn "inside Claude Code run: /plugin marketplace add mksglu/context-mode, then install context-mode"; fi
fi

step "4. ccusage (usage reports; no hooks, no runtime cost)"
if have ccusage; then skip "ccusage already installed"
elif have bun; then bun add -g ccusage >/dev/null 2>&1 && ok "ccusage installed (bun)"
elif have npm; then npm i -g --prefix "$HOME/.local" ccusage >/dev/null 2>&1 && ok "ccusage installed to ~/.local/bin"
else warn "no npm or bun: install Node.js, then re-run to get usage reports"; fi

step "5. Overlap and speed check"
dupes=$(jq '[.hooks.PreToolUse[]?.hooks[]?.command // empty] | group_by(.) | map(select(length>1)) | length' "$SETTINGS")
[ "$dupes" = "0" ] && ok "no duplicated hook commands" || warn "$dupes duplicated hook command(s) in settings.json"
if is_rtk; then
  t0=$(date +%s%N); echo '{"tool_name":"Bash","tool_input":{"command":"git status"}}' | rtk hook claude >/dev/null 2>&1; t1=$(date +%s%N)
  ok "rtk hook overhead: $(( (t1-t0)/1000000 )) ms per command"
fi
if [ -f "$CLAUDE_DIR/CLAUDE.md" ]; then
  lines=$(wc -l < "$CLAUDE_DIR/CLAUDE.md"); label="global CLAUDE.md"
  if [ "$lines" -gt 200 ]; then warn "$label is $lines lines (target < 200); it loads on every request"; else ok "$label is $lines lines"; fi
fi

step "Done. Restart Claude Code, then:"
cat <<'EOF'
  /usage     see what uses your limit, press f to apply fixes
  /context   see what fills the window (MCP, skills, memory)
  Remove later:  bash setup.sh --uninstall   (undoes only what this kit added)
EOF
exit 0
