"""Tests for claude-token-kit: repo bootstrap and uninstall, the cloud hook guard, the laptop
setup and uninstall (idempotent, no duplicates, only undoes what it added), reports and static checks."""
import json
import os
import re
import shutil
import subprocess
from pathlib import Path

import pytest

KIT = Path(__file__).resolve().parents[1]
STUBS = Path(__file__).parent / "stubs"
RTK = shutil.which("rtk") or (Path.home() / ".local/bin/rtk")
HAS_RTK = Path(str(RTK)).exists()
needs_rtk = pytest.mark.skipif(not HAS_RTK, reason="rtk not installed")
GIT_STATUS = '{"tool_name":"Bash","tool_input":{"command":"git status"}}'


def run(cmd, cwd=None, env=None, inp=None):
    e = {k: v for k, v in os.environ.items() if k != "CLAUDE_CODE_REMOTE"}
    e.update(env or {})
    return subprocess.run(cmd, cwd=cwd, env=e, input=inp, capture_output=True, text=True, timeout=120)


def bootstrap(repo):
    r = run(["bash", str(KIT / "scripts/bootstrap.sh")], cwd=repo, env={"TOKEN_KIT_URL": KIT.as_uri()})
    assert r.returncode == 0, r.stderr
    return r


def settings(repo):
    return json.loads((repo / ".claude/settings.json").read_text())


# ---------------------------------------------------------------- repo side

def test_bootstrap_fresh_repo(tmp_path):
    bootstrap(tmp_path)
    s = settings(tmp_path)
    assert s["model"] == "sonnet" and s["env"]["CLAUDE_CODE_SUBAGENT_MODEL"] == "haiku"
    assert [h["command"] for h in s["hooks"]["PreToolUse"][0]["hooks"]] == ['sh "$CLAUDE_PROJECT_DIR"/.claude/hooks/rtk-cloud.sh']
    for f in ("hooks/rtk-cloud.sh", "commands/token-report.md", "token-doctor.sh"):
        assert (tmp_path / ".claude" / f).exists(), f


def mine():
    return {"model": "opus", "env": {"FOO": "1"}, "permissions": {"deny": ["Read(./secrets/**)"]},
            "hooks": {"PreToolUse": [{"matcher": "Edit", "hooks": [{"type": "command", "command": "echo mine"}]}]}}


def test_bootstrap_merges_and_never_duplicates(tmp_path):
    (tmp_path / ".claude").mkdir()
    (tmp_path / ".claude/settings.json").write_text(json.dumps(mine()))
    bootstrap(tmp_path)
    bootstrap(tmp_path)
    s = settings(tmp_path)
    assert s["model"] == "opus" and s["env"] == {"CLAUDE_CODE_SUBAGENT_MODEL": "haiku", "FOO": "1"}
    assert "Read(./secrets/**)" in s["permissions"]["deny"]
    cmds = [h["command"] for g in s["hooks"]["PreToolUse"] for h in g["hooks"]]
    assert cmds.count("echo mine") == 1 and sum("rtk-cloud.sh" in c for c in cmds) == 1


def test_uninstall_fresh_repo_leaves_nothing(tmp_path):
    bootstrap(tmp_path)
    r = run(["bash", str(KIT / "scripts/uninstall.sh")], cwd=tmp_path)
    assert r.returncode == 0, r.stderr
    assert not (tmp_path / ".claude").exists()


def test_uninstall_keeps_the_users_own_settings(tmp_path):
    (tmp_path / ".claude/commands").mkdir(parents=True)
    (tmp_path / ".claude/commands/mine.md").write_text("my command")
    (tmp_path / ".claude/settings.json").write_text(json.dumps(mine()))
    bootstrap(tmp_path)
    run(["bash", str(KIT / "scripts/uninstall.sh")], cwd=tmp_path)
    assert settings(tmp_path) == mine()
    assert (tmp_path / ".claude/commands/mine.md").exists()
    assert not (tmp_path / ".claude/hooks").exists()


@needs_rtk
def test_cloud_hook_rewrites_only_in_cloud(tmp_path):
    bootstrap(tmp_path)
    hook = str(tmp_path / ".claude/hooks/rtk-cloud.sh")
    path = f"{Path(str(RTK)).parent}:{os.environ['PATH']}"
    local = run(["sh", hook], env={"PATH": path}, inp=GIT_STATUS)
    assert local.returncode == 0 and local.stdout == ""
    cloud = run(["sh", hook], env={"PATH": path, "CLAUDE_CODE_REMOTE": "true"}, inp=GIT_STATUS)
    assert json.loads(cloud.stdout)["hookSpecificOutput"]["updatedInput"]["command"] == "rtk git status"


def test_cloud_hook_without_rtk_lets_commands_run(tmp_path):
    bootstrap(tmp_path)
    r = run(["sh", str(tmp_path / ".claude/hooks/rtk-cloud.sh")], env={"PATH": "/usr/bin:/bin", "CLAUDE_CODE_REMOTE": "true", "HOME": str(tmp_path)}, inp=GIT_STATUS)
    assert r.returncode == 0 and r.stdout == ""


def test_cloud_setup_script_is_safe():
    s = (KIT / "scripts/cloud-setup.sh").read_text()
    assert run(["bash", "-n", str(KIT / "scripts/cloud-setup.sh")]).returncode == 0
    assert s.rstrip().endswith("exit 0") and "RTK_EDITION=oss" in s and "|| true" in s
    rules = re.search(r"<<'EOF'\n(.*?)\nEOF", s, re.S).group(1)
    assert len(rules.splitlines()) <= 6, "personal rules load on every turn: keep them tiny"


# ---------------------------------------------------------------- laptop side

@pytest.fixture()
def laptop(tmp_path):
    home = tmp_path / "home"
    (home / ".claude").mkdir(parents=True)
    log, state = tmp_path / "calls.log", tmp_path / "plugins"
    env = {"HOME": str(home), "PATH": f"{STUBS}:{Path(str(RTK)).parent}:/usr/local/bin:/usr/bin:/bin",
           "STUB_LOG": str(log), "STUB_STATE": str(state)}

    def go(*args):
        r = run(["bash", str(KIT / "laptop-plugin/scripts/setup.sh"), *args], env=env)
        assert r.returncode == 0, r.stdout + r.stderr
        return r.stdout
    go.home, go.log, go.env = home, log, env
    return go


def lsettings(go):
    return json.loads((go.home / ".claude/settings.json").read_text())


@needs_rtk
def test_laptop_install_is_idempotent(laptop):
    out = laptop()
    s = lsettings(laptop)
    assert s["model"] == "sonnet" and s["env"]["CLAUDE_CODE_SUBAGENT_MODEL"] == "haiku" and "cleanupPeriodDays" not in s
    cmds = [h["command"] for g in s["hooks"]["PreToolUse"] for h in g["hooks"]]
    assert cmds.count("rtk hook claude") == 1
    assert "plugin install" not in laptop.log.read_text(), "context-mode is opt-in"
    assert set(json.loads((laptop.home / ".claude/token-kit.json").read_text())["added"]) == {"model", "subagent", "rtk-hook"}
    backups = sorted(laptop.home.glob(".claude/settings.json.bak-*"))
    out2 = laptop()
    assert "settings already set" in out2 and "rtk hook already registered" in out2 and "context-mode not installed (opt-in" in out2
    assert sorted(laptop.home.glob(".claude/settings.json.bak-*")) == backups, "a re-run must not pile up backups"
    assert lsettings(laptop) == s
    assert "no duplicated hook commands" in out and "ms per command" in out


@needs_rtk
def test_laptop_keeps_user_choices_and_uninstall_restores(laptop):
    before = {"model": "opus", "theme": "dark"}
    (laptop.home / ".claude/settings.json").write_text(json.dumps(before))
    laptop()
    assert lsettings(laptop)["model"] == "opus"
    assert "model" not in json.loads((laptop.home / ".claude/token-kit.json").read_text())["added"]
    out = laptop("--uninstall")
    after = lsettings(laptop)
    after.pop("hooks", None) if after.get("hooks") in ({}, {"PreToolUse": []}) else None
    assert after == before, after
    assert not (laptop.home / ".claude/token-kit.json").exists()
    assert "plugin uninstall" not in laptop.log.read_text()
    assert "rtk hook removed" in out


@needs_rtk
def test_laptop_context_mode_only_when_asked_and_removed_on_uninstall(laptop):
    laptop("--with-context-mode")
    assert "plugin install context-mode@context-mode" in laptop.log.read_text()
    assert "context-mode" in json.loads((laptop.home / ".claude/token-kit.json").read_text())["added"]
    assert "context-mode already installed" in laptop("--with-context-mode")
    laptop("--uninstall")
    assert "plugin uninstall context-mode@context-mode" in laptop.log.read_text()


def test_cloud_hook_fails_open_when_rtk_crashes(tmp_path):
    bootstrap(tmp_path)
    fake = tmp_path / "bin"
    fake.mkdir()
    (fake / "rtk").write_text("#!/bin/sh\necho partial\nexit 3\n")
    (fake / "rtk").chmod(0o755)
    r = run(["sh", str(tmp_path / ".claude/hooks/rtk-cloud.sh")], env={"PATH": f"{fake}:/usr/bin:/bin", "CLAUDE_CODE_REMOTE": "true"}, inp=GIT_STATUS)
    assert r.returncode == 0 and r.stdout == "", "a crashing RTK must leave the command unchanged"


def commands():
    return list((KIT / ".claude/commands").glob("*.md")) + list((KIT / "laptop-plugin/commands").glob("*.md"))


def test_commands_grant_only_their_own_scripts():
    for f in commands():
        t = f.read_text()
        grants = re.search(r"^allowed-tools: (.*)$", t, re.M).group(1)
        assert ":*" not in grants and "*" not in grants, f"{f.name}: wildcard grant {grants}"
        assert "Bash(bash)" not in grants and "Bash(sh" not in grants, f"{f.name}: grants a whole shell"
        allowed = re.findall(r"Bash\(([^)]*)\)", grants)
        for line in re.findall(r"^!`(.*)`$", t, re.M):
            assert "$ARGUMENTS" not in line and "$1" not in line, f"{f.name}: arguments inside a shell command"
            assert line in allowed, f"{f.name}: '{line}' is not exactly a pre-approved command, so it could abort"
            assert not re.search(r"[|;&<>]", line.replace("${CLAUDE_PLUGIN_ROOT}", "")), f"{f.name}: compound shell line"


def test_scripts_never_abort_a_command(tmp_path):
    env = {"HOME": str(tmp_path), "PATH": "/usr/bin:/bin"}  # no claude, no rtk, no jq stubs
    for script in ("laptop-plugin/scripts/setup.sh", "laptop-plugin/scripts/report.sh", ".claude/token-doctor.sh"):
        r = run(["bash", str(KIT / script)], cwd=tmp_path, env=env)
        assert r.returncode == 0, f"{script} exited {r.returncode}: {r.stdout}"
    (tmp_path / ".claude").mkdir(exist_ok=True)
    (tmp_path / ".claude/settings.json").write_text("{not json")
    r = run(["bash", str(KIT / "laptop-plugin/scripts/setup.sh")], env={**env, "PATH": f"{STUBS}:/usr/bin:/bin"})
    assert r.returncode == 0 and "not valid JSON" in r.stdout and (tmp_path / ".claude/settings.json").read_text() == "{not json"


def test_nothing_is_fetched_unpinned():
    for f in list(KIT.rglob("*.sh")) + list(KIT.rglob("*.yml")) + commands():
        if ".git" in f.parts or "tests" in f.parts:
            continue
        t = f.read_text()
        assert "refs/heads/master" not in t and "@latest" not in t and "npx " not in t, f
        assert "/tmp/rtk-install.sh" not in t, f"{f}: predictable temp file"


def test_settings_have_no_read_denies_and_cloud_setup_keeps_existing_rules():
    assert "permissions" not in json.loads((KIT / ".claude/settings.json").read_text())
    assert "[ -f /root/.claude/CLAUDE.md ] ||" in (KIT / "scripts/cloud-setup.sh").read_text()


def test_report_runs_with_stubs(tmp_path):
    home = tmp_path / "h"
    (home / ".claude").mkdir(parents=True)
    (home / ".claude/CLAUDE.md").write_text("a\nb\n")
    r = run(["bash", str(KIT / "laptop-plugin/scripts/report.sh")], cwd=tmp_path,
            env={"HOME": str(home), "PATH": f"{STUBS}:/usr/local/bin:/usr/bin:/bin"})
    assert r.returncode == 0
    for part in ("Current 5-hour block", "Savings over time", "Always-loaded context", "global CLAUDE.md: 2 lines"):
        assert part in r.stdout, part


# ---------------------------------------------------------------- static

def text_files():
    for f in KIT.rglob("*"):
        if f.is_file() and ".git" not in f.parts and "__pycache__" not in f.parts and f.suffix in {".md", ".json", ".sh", ".py", ".yml", ""}:
            yield f


def test_json_valid_no_emdash_and_manifests_match():
    for f in text_files():
        t = f.read_text(encoding="utf-8")
        assert chr(0x2014) not in t, f"em-dash in {f}"
        if f.suffix == ".json":
            json.loads(t)
    mp = json.loads((KIT / ".claude-plugin/marketplace.json").read_text())
    for p in mp["plugins"]:
        pj = json.loads((KIT / p["source"] / ".claude-plugin/plugin.json").read_text())
        assert pj["name"] == p["name"]
    assert json.loads((KIT / "laptop-plugin/.claude-plugin/plugin.json").read_text())["version"] == (KIT / "VERSION").read_text().strip()


def test_shellcheck_clean():
    sc = shutil.which("shellcheck")
    if not sc:
        pytest.skip("shellcheck not installed")
    scripts = [str(f) for f in KIT.rglob("*.sh") if ".git" not in f.parts] + [str(STUBS / "claude")]
    r = run([sc, "-S", "warning", *scripts])
    assert r.returncode == 0, r.stdout


# ---------------------------------------------------------------- doctor

@pytest.fixture()
def doc(tmp_path):
    home, repo = tmp_path / "home", tmp_path / "repo"
    (home / ".claude").mkdir(parents=True)
    repo.mkdir()
    log, costs = tmp_path / "calls.log", tmp_path / "costs"
    costs.write_text("")
    env = {"HOME": str(home), "PATH": f"{STUBS}:/usr/local/bin:/usr/bin:/bin", "STUB_LOG": str(log),
           "STUB_STATE": str(tmp_path / "plugins"), "STUB_COSTS": str(costs)}

    def go():
        r = run(["bash", str(KIT / ".claude/token-doctor.sh")], cwd=repo, env=env)
        assert r.returncode == 0, r.stderr
        return r.stdout
    go.home, go.repo, go.log, go.costs, go.env = home, repo, log, costs, env
    return go


def test_doctor_clean_setup_has_no_fixes(doc):
    assert doc().strip() == "[ok] no fixes found"


def test_doctor_names_each_waste(doc):
    (doc.home / ".claude/settings.json").write_text(json.dumps({"model": "opus", "env": {"ENABLE_TOOL_SEARCH": "false"},
        "hooks": {"PreToolUse": [{"matcher": "Bash", "hooks": [{"type": "command", "command": "rtk hook claude"}, {"type": "command", "command": "caveman-compress"}]}]}}))
    (doc.repo / ".mcp.json").write_text(json.dumps({"mcpServers": {"a": {"command": "x", "alwaysLoad": True}, "b": {"command": "y"}}}))
    (doc.repo / "CLAUDE.md").write_text("line\n" * 250 + "@a.md\n@b.md\n@c.md\n@d.md\n")
    out = doc()
    for needle in ("ENABLE_TOOL_SEARCH", "Opus the default", "1 MCP server(s) with alwaysLoad", "2 different Bash output rewriters",
                   "CLAUDE.md is 254 lines", "imports 4 files"):
        assert needle in out, needle


def test_doctor_cloud_and_global_rtk_hooks_are_one_rewriter(doc):
    (doc.home / ".claude/settings.json").write_text(json.dumps({"hooks": {"PreToolUse": [{"matcher": "Bash", "hooks": [{"type": "command", "command": "rtk hook claude"}]}]}}))
    bootstrap(doc.repo)
    out = doc()
    assert "rewriters" not in out


CONTEXT = """## Context Usage
| Category | Tokens | Percentage |
| Skills | 9.8k | 1.0% |
| Custom agents | 4.4k | 0.4% |
| Agent Type | Source | Tokens |
| brand:writer | Plugin | 1.2k |
| Skill | Source | Tokens |
| social:hooks | Plugin (social) | ~7k |
| social:reels | Plugin (social) | ~3.5k |
| brand:voice | Plugin (brand) | ~900 |
| tiny:one | Plugin (tiny) | < 20 |
| my-skill | User | ~100 |
"""


def test_doctor_ranks_plugins_from_real_context_and_caches(doc, tmp_path):
    ctx = tmp_path / "ctx.md"
    ctx.write_text(CONTEXT)
    doc.env["STUB_CONTEXT"] = str(ctx)
    out = doc()
    assert "take ~12620 tokens" in out
    assert out.index("social ~10500") < out.index("brand ~2100") < out.index("tiny ~20")
    assert "my-skill" not in out
    calls = doc.log.read_text().count("-p /context")
    doc()
    assert doc.log.read_text().count("-p /context") == calls, "second run must reuse the cached measurement"


def test_doctor_light_plugins_are_fine(doc, tmp_path):
    ctx = tmp_path / "ctx.md"
    ctx.write_text("| Skill | Source | Tokens |\n| a:b | Plugin (a) | ~900 |\n")
    doc.env["STUB_CONTEXT"] = str(ctx)
    assert "plugin skill" not in doc()


def test_doctor_cache_share_only_with_real_usage(doc, tmp_path):
    js = tmp_path / "cc.json"
    doc.env["STUB_CCUSAGE_JSON"] = str(js)
    js.write_text(json.dumps({"totals": {"inputTokens": 0, "cacheReadTokens": 0, "cacheCreationTokens": 0}}))
    assert "prompt cache" not in doc()
    js.write_text(json.dumps({"totals": {"inputTokens": 800000, "cacheReadTokens": 200000, "cacheCreationTokens": 0}}))
    assert "only 20% of input came from the prompt cache" in doc()


def test_doctor_copies_are_identical():
    assert (KIT / ".claude/token-doctor.sh").read_bytes() == (KIT / "laptop-plugin/scripts/doctor.sh").read_bytes()


def test_report_shows_savings_section_and_doctor(tmp_path):
    home = tmp_path / "h"
    (home / ".claude").mkdir(parents=True)
    path = f"{STUBS}:{Path(str(RTK)).parent}:/usr/local/bin:/usr/bin:/bin"
    r = run(["bash", str(KIT / "laptop-plugin/scripts/report.sh")], cwd=tmp_path, env={"HOME": str(home), "PATH": path, "XDG_DATA_HOME": str(home / ".local/share")})
    assert r.returncode == 0
    assert "Savings over time (last 7 days)" in r.stdout and "== Doctor ==" in r.stdout and "[ok] no fixes found" in r.stdout
