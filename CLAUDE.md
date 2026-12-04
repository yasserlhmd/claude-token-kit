# claude-token-kit

Template that makes Claude Code sessions use fewer tokens, on laptop and in cloud (phone) sessions.

- `.claude/` : files copied into other repos by `scripts/bootstrap.sh`
- `scripts/cloud-setup.sh` : pasted into the cloud environment Setup script
- `laptop-plugin/` : `token-saver` plugin for a local machine only

Rules for edits here:
- Keep every file small; anything loaded per turn costs tokens in every repo.
- No new hooks, skills or MCP servers without a measured saving.
- `rtk-cloud.sh` must stay guarded by `CLAUDE_CODE_REMOTE` so RTK never runs twice.
- Never use the em-dash character.
