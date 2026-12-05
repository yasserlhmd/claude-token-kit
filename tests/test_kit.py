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
    assert (tmp_path / ".claude/hooks/rtk-cloud.sh").exists() and (tmp_path / ".claude/commands/token-report.md").exists()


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
    assert s["model"] == "sonnet" and s["env"]["CLAUDE_CODE_SUBAGENT_MODEL"] == "haiku" and s["cleanupPeriodDays"] == 90
    cmds = [h["command"] for g in s["hooks"]["PreToolUse"] for h in g["hooks"]]
    assert cmds.count("rtk hook claude") == 1
    assert "context-mode@context-mode" in laptop.log.read_text()
    assert set(json.loads((laptop.home / ".claude/token-kit.json").read_text())["added"]) == {"model", "subagent", "cleanup", "rtk-hook", "context-mode"}
    backups = sorted(laptop.home.glob(".claude/settings.json.bak-*"))
    out2 = laptop()
    assert "settings already set" in out2 and "rtk hook already registered" in out2 and "context-mode already installed" in out2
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
    assert "plugin uninstall context-mode@context-mode" in laptop.log.read_text()
    assert "rtk hook removed" in out


def test_report_runs_with_stubs(tmp_path):
    home = tmp_path / "h"
    (home / ".claude").mkdir(parents=True)
    (home / ".claude/CLAUDE.md").write_text("a\nb\n")
    r = run(["bash", str(KIT / "laptop-plugin/scripts/report.sh")], cwd=tmp_path,
            env={"HOME": str(home), "PATH": f"{STUBS}:/usr/local/bin:/usr/bin:/bin"})
    assert r.returncode == 0
    for part in ("Current 5-hour block", "RTK savings", "Always-loaded context", "global CLAUDE.md: 2 lines"):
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
