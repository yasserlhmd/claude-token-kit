#!/bin/bash
# Add the token kit to the current repo. Safe to re-run: merges, never duplicates.
# Usage (in any repo, cloud or laptop):
#   curl -fsSL https://raw.githubusercontent.com/yasserlhmd/claude-token-kit/main/scripts/bootstrap.sh | bash
set -euo pipefail
KIT="${TOKEN_KIT_URL:-https://raw.githubusercontent.com/yasserlhmd/claude-token-kit/main}"
command -v jq >/dev/null || { echo "jq is required"; exit 1; }

mkdir -p .claude/hooks .claude/commands
curl -fsSL "$KIT/.claude/hooks/rtk-cloud.sh" -o .claude/hooks/rtk-cloud.sh
chmod +x .claude/hooks/rtk-cloud.sh
curl -fsSL "$KIT/.claude/token-doctor.sh" -o .claude/token-doctor.sh
[ -e .claude/commands/token-report.md ] || curl -fsSL "$KIT/.claude/commands/token-report.md" -o .claude/commands/token-report.md

kit_settings="$(curl -fsSL "$KIT/.claude/settings.json")"
if [ ! -s .claude/settings.json ]; then
  printf '%s\n' "$kit_settings" > .claude/settings.json
  echo "created .claude/settings.json"
else
  tmp="$(mktemp)"
  jq --argjson kit "$kit_settings" '
    (if .model == null then .model = $kit.model else . end)
    | .env = ($kit.env + (.env // {}))
    | .permissions.deny = (((.permissions.deny // []) + $kit.permissions.deny) | unique)
    | .hooks.PreToolUse = (
        (.hooks.PreToolUse // []) as $cur
        | if ([$cur[]?.hooks[]?.command] | any(test("rtk-cloud.sh|rtk hook claude")))
          then $cur else $cur + $kit.hooks.PreToolUse end)
  ' .claude/settings.json > "$tmp" && jq empty "$tmp" && mv "$tmp" .claude/settings.json
  echo "merged kit into existing .claude/settings.json"
fi
echo "done: commit .claude/ to enable it in cloud sessions"
