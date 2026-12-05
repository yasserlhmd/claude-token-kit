#!/bin/sh
# RTK rewrite for Claude Code CLOUD sessions only.
# On a laptop the global hook from `rtk init -g` already runs, so this exits
# immediately there and RTK never runs twice. Fails open: if RTK is missing or
# errors, the command runs unchanged.
[ "${CLAUDE_CODE_REMOTE:-}" = "true" ] || exit 0
RTK="$(command -v rtk 2>/dev/null || true)"
[ -z "$RTK" ] && [ -x "$HOME/.local/bin/rtk" ] && RTK="$HOME/.local/bin/rtk"
[ -n "$RTK" ] || exit 0
out="$("$RTK" hook claude 2>/dev/null)" || exit 0
printf '%s' "$out"
exit 0
