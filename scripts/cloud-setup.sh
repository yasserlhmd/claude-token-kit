#!/bin/bash
# Paste this whole file into: Claude app > Code > environment settings > Setup script.
# Runs as root before Claude Code starts. Cached for about 7 days if it ends in < ~5 min.
# Never fails the session: always exits 0.

RTK_PIN="v1.3.0"   # installer and binary pinned to one release; the installer verifies checksums

if ! command -v rtk >/dev/null 2>&1 && [ ! -x /root/.local/bin/rtk ]; then
  inst="$(mktemp)"
  curl -fsSL "https://raw.githubusercontent.com/rtk-ai/rtk/$RTK_PIN/install.sh" -o "$inst" \
    && RTK_EDITION=oss RTK_VERSION="$RTK_PIN" sh "$inst" || true
  rm -f "$inst"
fi
[ -x /root/.local/bin/rtk ] && ln -sf /root/.local/bin/rtk /usr/local/bin/rtk

# Personal rules for every cloud session (kept tiny: it loads on every turn).
mkdir -p /root/.claude
[ -f /root/.claude/CLAUDE.md ] || cat > /root/.claude/CLAUDE.md <<'EOF'
- Be terse. No recaps of what you did unless asked.
- Search with rg first, then read only the needed line ranges.
- Send broad searches and log digging to a subagent; return a short summary.
- Never paste long logs or whole files back to me.
EOF

exit 0
