# Changelog

## 1.3.1

- **Correction: plugin costs are now measured, not projected.** 1.3.0 ranked plugins with `claude plugin details`, whose projection overstates the real cost (about 67,000 tokens projected against about 15,700 measured on the same account). The doctor now reads `/context` from a real session start, which reflects Claude Code's trimmed skill list and gives the true per-plugin share. Measured once a day per project.
- Tested and documented: project settings (`enabledPlugins: false`) do not switch off plugins synced from claude.ai; only the account setting does.
- Why the kit does not switch plugins on and off per prompt: the skill list loads at session start, skill bodies already load only when a prompt needs them, and changing tools mid-session breaks the prompt cache, which costs more than it saves.

## 1.3.0

- **Doctor.** `token-doctor.sh` (in repos as `.claude/token-doctor.sh`, on laptops inside the plugin) names concrete fixes and changes nothing. It ranks plugins by their always-on cost (see 1.3.1: projections were replaced by measurements). Costs are cached for a day, so reports stay fast (about 3 seconds warm).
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
