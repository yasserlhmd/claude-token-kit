# claude-token-kit

Fewer tokens per Claude Code session, from the phone or the laptop. Nothing overlaps, nothing runs twice, and per-command overhead is about 13 ms (measured).

| Piece | Where | What it saves |
|---|---|---|
| RTK hook (`.claude/hooks/rtk-cloud.sh`) | Cloud sessions | Compacts git, test, build and lint output before Claude reads it |
| `model: sonnet`, subagents on Haiku | Everywhere | Cheaper default models (switch with `/model opus` when needed) |
| Read denies (`node_modules`, `dist`, `build`...) | Everywhere | Keeps Claude out of generated files |
| Tiny personal rules (setup script) | Cloud sessions | Terse replies, ranged reads, subagents for searches |
| `/token-report` | Everywhere | RTK savings, CLAUDE.md size, hook and MCP counts |
| `laptop-plugin/` (`token-saver`) | Laptop only | `/token-setup` installs RTK globally, context-mode, ccusage |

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
Restart Claude Code, run `/token-setup`, then `/usage` and press `f`.

Do **not** add this plugin to your claude.ai account (Customize > Plugins): it would put its commands into every chat as skills.

## Limits

- Cloud sessions inside a claude.ai Project, and multi-repo sessions, skip repo hooks. Use single-repo sessions for heavy work.
- RTK only rewrites Bash commands; Claude's own Read/Grep tools are not affected.
- Plan limits: Settings > Usage is the only real gauge. Cloud VMs are temporary, so local history tools reset.

## Deliberately not included

Serena, code-review-graph, compression proxies, caveman, hook packs and extra MCP servers: they overlap with RTK or add context on every turn.
