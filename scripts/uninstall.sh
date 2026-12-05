#!/bin/bash
# Remove the token kit from the current repo. Leaves your own settings, hooks and files alone.
# Usage: bash scripts/uninstall.sh   (or curl -fsSL .../scripts/uninstall.sh | bash)
set -euo pipefail
command -v jq >/dev/null || { echo "jq is required"; exit 1; }

rm -f .claude/hooks/rtk-cloud.sh .claude/token-doctor.sh
rmdir .claude/hooks 2>/dev/null || true
if [ -f .claude/commands/token-report.md ] && grep -q "Token savings and context bloat" .claude/commands/token-report.md; then
  rm -f .claude/commands/token-report.md
fi
rmdir .claude/commands 2>/dev/null || true

if [ -f .claude/settings.json ]; then
  tmp="$(mktemp)"
  jq '
    (if .model == "sonnet" then del(.model) else . end)
    | (if .env.CLAUDE_CODE_SUBAGENT_MODEL == "haiku" then del(.env.CLAUDE_CODE_SUBAGENT_MODEL) else . end)
    | (if .env == {} then del(.env) else . end)
    | (if .permissions.deny then .permissions.deny -= ["Read(./node_modules/**)","Read(./dist/**)","Read(./build/**)","Read(./.next/**)","Read(./.venv/**)","Read(./coverage/**)"] else . end)
    | (if .permissions.deny == [] then del(.permissions.deny) else . end)
    | (if .permissions == {} then del(.permissions) else . end)
    | (if .hooks.PreToolUse then .hooks.PreToolUse |= map(.hooks |= map(select((.command // "") | test("rtk-cloud.sh") | not)) | select(.hooks | length > 0)) else . end)
    | (if .hooks.PreToolUse == [] then del(.hooks.PreToolUse) else . end)
    | (if .hooks == {} then del(.hooks) else . end)
  ' .claude/settings.json > "$tmp"
  if [ "$(jq -c . "$tmp")" = "{}" ]; then rm -f .claude/settings.json "$tmp"; echo "removed .claude/settings.json (nothing else was in it)"
  else mv "$tmp" .claude/settings.json; echo "removed the kit's keys from .claude/settings.json"; fi
fi
rmdir .claude 2>/dev/null || true
echo "done: commit the changes to remove the kit from cloud sessions"
