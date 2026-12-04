#!/bin/bash
# Paste this whole file into: Claude app > Code > environment settings > Setup script.
# Runs as root before Claude Code starts. Cached for about 7 days if it ends in < ~5 min.
# Never fails the session: always exits 0.

RTK_PIN="v1.3.0"   # fallback version if the "latest" lookup is blocked

if ! command -v rtk >/dev/null 2>&1 && [ ! -x /root/.local/bin/rtk ]; then
  curl -fsSL https://raw.githubusercontent.com/rtk-ai/rtk/refs/heads/master/install.sh -o /tmp/rtk-install.sh \
    && { RTK_EDITION=oss sh /tmp/rtk-install.sh \
         || RTK_EDITION=oss RTK_VERSION="$RTK_PIN" sh /tmp/rtk-install.sh; } \
    || true
fi
[ -x /root/.local/bin/rtk ] && ln -sf /root/.local/bin/rtk /usr/local/bin/rtk

# Personal rules for every cloud session (kept tiny: it loads on every turn).
mkdir -p /root/.claude
cat > /root/.claude/CLAUDE.md <<'EOF'
- Be terse. No recaps of what you did unless asked.
- Search with rg first, then read only the needed line ranges.
- Send broad searches and log digging to a subagent; return a short summary.
- Never paste long logs or whole files back to me.
EOF

exit 0
