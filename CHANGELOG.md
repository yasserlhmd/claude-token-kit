# Changelog

## 1.3.0

- **Doctor.** `token-doctor.sh` (in repos as `.claude/token-doctor.sh`, on laptops inside the plugin) names concrete fixes and changes nothing. Its biggest check measures each plugin's always-on cost with `claude plugin details` and names the heaviest ones; on the maintainer's account 37 plugins added about 67,000 tokens to every session, half of it from two plugins. Costs are cached for a day, so reports stay fast (about 3 seconds warm).
- **Savings over time.** `/token-report` shows the last 7 days from RTK's own history next to Claude usage per day and the prompt-cache share, without storing anything new.
- Fixed: plugin counts came from counting output lines (149 instead of 37); they now use `claude plugin list --json`. The context-mode check uses JSON too.
- Fixed: no false "low cache share" warning when there is no usage data yet.
- Tests: 20 (doctor checks one by one, cost ranking and cache reuse, false-alarm guard, report sections, identical doctor copies).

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
