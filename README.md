# claude-token-kit

![tests](https://github.com/yasserlhmd/claude-token-kit/actions/workflows/tests.yml/badge.svg)

Fewer tokens per Claude Code session, from the phone or the laptop. Nothing overlaps, nothing runs twice, and per-command overhead is about 13 ms (measured).

| Piece | Where | What it saves |
|---|---|---|
| RTK hook (`.claude/hooks/rtk-cloud.sh`) | Cloud sessions | Compacts git, test, build and lint output before Claude reads it |
| `model: sonnet`, subagents on Haiku | Everywhere | Cheaper default models (switch with `/model opus` when needed) |
| Tiny personal rules (setup script) | Cloud sessions | Terse replies, ranged reads, subagents for searches |
| `/token-report` | Everywhere | Savings over the last 7 days (RTK and Claude usage, prompt-cache share), the heaviest plugins by measured always-on tokens, and a doctor that names each fix |
| `token-doctor.sh` | Everywhere | Read-only checks: plugins that add the most tokens to every session (measured with `/context`), MCP `alwaysLoad`, tool search turned off, Opus as default, CLAUDE.md size and `@` imports, more than one output rewriter, low prompt-cache share |
| `laptop-plugin/` (`token-saver`) | Laptop only | `/token-setup` installs RTK (pinned, checksum-verified) and ccusage, sets model defaults; `/token-uninstall` removes only what it added; context-mode is opt-in |

## Phone setup (once)

1. **Connect GitHub** in the Claude app: Code tab, choose a repository, and install the Claude GitHub App on the repos you work in.
2. **Edit the cloud environment** (environment selector > settings icon, or claude.ai/code in the phone browser):
   - **Setup script:** paste all of [`scripts/cloud-setup.sh`](scripts/cloud-setup.sh)
   - **Environment variables:** `CLAUDE_CODE_SUBAGENT_MODEL=haiku`
   - **Network access:** keep the default (Limited, package managers allowed)
3. **Add the kit to a repo:** start a cloud session on that repo and send:
   > Run `curl -fsSL https://raw.githubusercontent.com/yasserlhmd/claude-token-kit/main/scripts/bootstrap.sh | bash`, then commit and push the `.claude/` changes.

   It merges into an existing `.claude/settings.json` and is safe to re-run.
4. **Check it** in a new session: `/token-report`, then `/hooks` (should list the Bash PreToolUse hook).

## Laptop setup (optional)

```bash
claude plugin marketplace add yasserlhmd/claude-token-kit
claude plugin install token-saver@claude-token-kit
```
Restart Claude Code, run `/token-setup`, then `/usage` and press `f`. For sessions that fetch big pages or logs, add context-mode from a terminal: `bash <plugin>/scripts/setup.sh --with-context-mode`.

Do **not** add this plugin to your claude.ai account (Customize > Plugins): it would put its commands into every chat as skills.

## Remove it

Every part can be undone and only removes what the kit added:

- **A repo:** in a cloud session on that repo, send:
  > Run `curl -fsSL https://raw.githubusercontent.com/yasserlhmd/claude-token-kit/main/scripts/uninstall.sh | bash`, then commit and push.

  Your own settings, hooks and commands stay. If you had set `model: sonnet` or one of the kit's read denies yourself, re-add it after.
- **The cloud environment:** clear the Setup script and remove `CLAUDE_CODE_SUBAGENT_MODEL`.
- **A laptop:** run `/token-uninstall` in Claude Code. It reads `~/.claude/token-kit.json`, the list of what it added, and removes only those settings, the RTK hook and context-mode. Binaries stay installed.

## Safety

- Commands only pre-approve their own script, nothing else; no arguments are passed into shell commands.
- RTK's installer and binary are pinned to one release, and the installer refuses binaries whose checksum does not match. Nothing is fetched unpinned (no `@latest`, no `npx`).
- The cloud hook fails open: if RTK is missing or errors, your command runs unchanged.
- No read-deny rules: Claude can still open build output or dependencies when you ask (Grep and Glob already skip gitignored files).
- `model: sonnet` in a repo's settings applies to everyone who works in that repo; leave it out of shared team repos if they prefer another default.
- The doctor runs `claude -p "/context"` once a day per project to measure what loads at session start; it reads, never changes anything.

## What it does not do

It does not switch plugins on and off per prompt. Claude already loads a skill's full instructions only when a prompt needs it; only the short skill list loads at session start, and changing it mid-session would break the prompt cache and cost more. Plugins synced from claude.ai can only be switched off in your account settings (tested: project settings do not affect them).

## Status

The kit is being finished here first. It is not applied to other repos until it is final.

## Tests

`python -m pytest -q tests` (needs `jq`; `rtk` and `shellcheck` for the full run). CI runs the same on every push and weekly. The suite covers bootstrap into fresh and existing settings (no duplicates on re-run), uninstall that keeps your own settings, the cloud-only hook guard, laptop install idempotence (no extra backups on re-run), laptop uninstall back to your original settings, reports, manifests, shellcheck and the no em-dash rule.

## Limits

- Cloud sessions inside a claude.ai Project, and multi-repo sessions, skip repo hooks. Use single-repo sessions for heavy work.
- RTK only rewrites Bash commands; Claude's own Read/Grep tools are not affected.
- Plan limits: Settings > Usage is the only real gauge. Cloud VMs are temporary, so local history tools reset.

## Deliberately not included

Serena, code-review-graph, compression proxies, caveman, hook packs and extra MCP servers: they overlap with RTK or add context on every turn.
