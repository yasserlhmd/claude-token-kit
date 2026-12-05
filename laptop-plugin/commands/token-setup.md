---
description: Install token savers (safe to re-run); add --uninstall to remove them
argument-hint: "[--uninstall]"
allowed-tools: Bash(bash:*)
---

Run this once, then reply in at most 8 short lines:

!`bash "${CLAUDE_PLUGIN_ROOT}/scripts/setup.sh" "$ARGUMENTS" 2>&1 | tail -n 60`

From the output above, list only: what was installed, what was skipped, and every [warn] line with its fix. If any line says "needs sudo", tell me the exact terminal command. End with: "Restart Claude Code, then run /usage and press f." Do not re-run the script or explore files.
