# Changelog

## 1.2.0

- **Uninstall everywhere.** `scripts/uninstall.sh` removes the kit from a repo and keeps your own settings, hooks and commands. The laptop setup records what it adds in `~/.claude/token-kit.json`, and `setup.sh --uninstall` removes only those things.
- **Test suite and CI.** 12 unit and end-to-end tests with a fake Claude CLI and the real RTK; GitHub Actions on every push and weekly.
- Fixed: re-running the laptop setup no longer rewrites settings.json (and adds a backup) when only the formatting differs.
- Fixed: the cloud hook finds RTK in `$HOME/.local/bin` instead of a hardcoded `/root` path.
- Fixed: the laptop report no longer ends with an error code when the kit is not installed.
- Reports now point to `/usage` (breakdown by skill, plugin and MCP server) and `claude plugin details` (a plugin's always-on cost), and count installed plugins.
- System packages install with pacman, apt or Homebrew, and never wait for a password.

## 1.1.0

- Laptop plugin installs RTK from its prebuilt release (pinned fallback), registers the hook without prompting, and drops claude-monitor (one usage gauge).

## 1.0.0

- First version: cloud RTK hook, lean settings, bootstrap, cloud setup script, laptop plugin.
