# -*- coding: utf-8 -*-
"""
独立验证证据校验脚本 check_verification.py 的单元测试，覆盖通过路径与各失败分支
创建日期：2026-12-07
修改日期：2026-12-11
"""

import importlib.util
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from typing import Any
from unittest import mock

from test_git_env_isolation import build_isolated_git_env

REPO_ROOT = Path(__file__).resolve().parents[2]
SCRIPT_PATH = REPO_ROOT / ".github" / "scripts" / "check_verification.py"
NOTES_REF = "refs/notes/charles-coding-verify"

GIT_IDENTITY_ENV = {
    "GIT_AUTHOR_NAME": "tester",
    "GIT_AUTHOR_EMAIL": "tester@example.com",
    "GIT_COMMITTER_NAME": "tester",
    "GIT_COMMITTER_EMAIL": "tester@example.com",
}


def load_script_module() -> Any:
    """
    按文件路径加载被测脚本，因为 .github/scripts 不是 Python 包
    """
    spec = importlib.util.spec_from_file_location("check_verification", SCRIPT_PATH)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


check_verification = load_script_module()


def build_passing_note(sha: str, role: str = "task-verifier") -> dict[str, Any]:
    """
    组装一份满足 check_common 全部条件的证据
    """
    return {
        "role": role,
        "verified_sha": sha,
        "verdict": "pass",
        "ci": {"exit_code": 0},
        "verifier": {"agent_id": "verifier-1"},
        "author": {"agent_id": "author-1"},
        "commands": [],
        "findings": [],
    }


class CheckCommonTest(unittest.TestCase):
    """
    check_common 的每个失败条件都应产生一条问题，通过时不产生问题
    """

    sha = "a" * 40

    def collect_problems(self, note: dict[str, Any]) -> list[str]:
        problems: list[str] = []
        check_verification.check_common(note, self.sha, "task-verifier", problems)
        return problems

    def test_passing_note_has_no_problems(self) -> None:
        self.assertEqual(self.collect_problems(build_passing_note(self.sha)), [])

    def test_wrong_role_is_reported(self) -> None:
        note = build_passing_note(self.sha, role="pr-reviewer")
        problems = self.collect_problems(note)
        self.assertEqual(len(problems), 1)
        self.assertIn("证据角色", problems[0])

    def test_sha_mismatch_is_reported(self) -> None:
        note = build_passing_note("b" * 40)
        problems = self.collect_problems(note)
        self.assertEqual(len(problems), 1)
        self.assertIn("不一致", problems[0])

    def test_failed_verdict_is_reported(self) -> None:
        note = build_passing_note(self.sha)
        note["verdict"] = "fail"
        problems = self.collect_problems(note)
        self.assertEqual(len(problems), 1)
        self.assertIn("证据结论", problems[0])

    def test_nonzero_ci_exit_code_is_reported(self) -> None:
        note = build_passing_note(self.sha)
        note["ci"] = {"exit_code": 2}
        problems = self.collect_problems(note)
        self.assertEqual(len(problems), 1)
        self.assertIn("退出码", problems[0])

    def test_missing_ci_section_is_reported(self) -> None:
        note = build_passing_note(self.sha)
        del note["ci"]
        self.assertEqual(len(self.collect_problems(note)), 1)

    def test_missing_verifier_is_reported(self) -> None:
        note = build_passing_note(self.sha)
        note["verifier"] = {}
        problems = self.collect_problems(note)
        self.assertEqual(len(problems), 1)
        self.assertIn("验证者身份", problems[0])

    def test_replayed_command_with_conflicting_result_is_reported(self) -> None:
        note = build_passing_note(self.sha)
        note["commands"] = [{"cmd": "make verify", "replayed": True, "exit_code": 1, "claimed_exit": 0}]
        problems = self.collect_problems(note)
        self.assertEqual(len(problems), 1)
        self.assertIn("make verify", problems[0])

    def test_replayed_command_with_matching_result_passes(self) -> None:
        note = build_passing_note(self.sha)
        note["commands"] = [{"cmd": "make verify", "replayed": True, "exit_code": 0, "claimed_exit": 0}]
        self.assertEqual(self.collect_problems(note), [])

    def test_unreplayed_command_is_not_compared(self) -> None:
        note = build_passing_note(self.sha)
        note["commands"] = [{"cmd": "make verify", "replayed": False, "exit_code": 1, "claimed_exit": 0}]
        self.assertEqual(self.collect_problems(note), [])

    def test_blocking_finding_is_reported_and_minor_is_ignored(self) -> None:
        note = build_passing_note(self.sha)
        note["findings"] = [{"severity": "blocking"}, {"severity": "minor"}, {"severity": "blocking"}]
        problems = self.collect_problems(note)
        self.assertEqual(len(problems), 1)
        self.assertIn("2 条 blocking", problems[0])


class GitRepoTestCase(unittest.TestCase):
    """
    在临时 git 仓库里运行的测试基类，setUp 切换工作目录并剔除仓库定位变量，tearDown 恢复并清理
    """

    def setUp(self) -> None:
        self.original_dir = os.getcwd()
        self.repo_holder = tempfile.TemporaryDirectory()
        self.repo_dir = self.repo_holder.name
        # 被测脚本在进程内调用 git 并继承 os.environ，钩子导出的 GIT_DIR 会让它改写真实仓库
        isolated_env = build_isolated_git_env(os.environ)
        isolated_env.update(GIT_IDENTITY_ENV)
        environ_patch = mock.patch.dict(os.environ, isolated_env, clear=True)
        environ_patch.start()
        self.addCleanup(environ_patch.stop)
        os.chdir(self.repo_dir)
        self.run_git("init", "-q", "-b", "master")
        self.run_git("config", "commit.gpgsign", "false")
        self.base_sha = self.commit_file("base.txt", "base")

    def tearDown(self) -> None:
        os.chdir(self.original_dir)
        self.repo_holder.cleanup()

    def run_git(self, *args: str) -> str:
        env = build_isolated_git_env(os.environ)
        return subprocess.run(["git", *args], cwd=self.repo_dir, env=env, capture_output=True, text=True, check=True).stdout.strip()

    def commit_file(self, name: str, content: str) -> str:
        Path(self.repo_dir, name).write_text(content, encoding="utf-8")
        self.run_git("add", name)
        self.run_git("commit", "-q", "-m", f"add {name}")
        return self.run_git("rev-parse", "HEAD")

    def attach_note(self, sha: str, raw_text: str) -> None:
        self.run_git("notes", "--ref", NOTES_REF, "add", "-f", "-m", raw_text, sha)


class ReadNoteTest(GitRepoTestCase):
    """
    read_note 对缺失、损坏与合法证据的处理
    """

    def test_missing_note_returns_none(self) -> None:
        self.assertIsNone(check_verification.read_note(self.base_sha))

    def test_invalid_json_returns_none(self) -> None:
        self.attach_note(self.base_sha, "not json")
        self.assertIsNone(check_verification.read_note(self.base_sha))

    def test_valid_json_is_parsed(self) -> None:
        note = build_passing_note(self.base_sha)
        self.attach_note(self.base_sha, json.dumps(note))
        self.assertEqual(check_verification.read_note(self.base_sha), note)


class CheckPrTest(GitRepoTestCase):
    """
    check_pr 对子任务直接 PR 证据的校验
    """

    def setUp(self) -> None:
        super().setUp()
        self.run_git("checkout", "-q", "-b", "agents/feature/demo-1")
        self.head_sha = self.commit_file("feature.txt", "feature")

    def build_task_note(self) -> dict[str, Any]:
        note = build_passing_note(self.head_sha)
        note["base_sha"] = self.base_sha
        return note

    def test_missing_head_note_is_reported(self) -> None:
        problems: list[str] = []
        checked = check_verification.check_pr(self.base_sha, self.head_sha, problems)
        self.assertEqual(checked, [])
        self.assertEqual(len(problems), 1)
        self.assertIn("缺少 PR 级独立验证证据", problems[0])

    def test_valid_task_note_passes(self) -> None:
        self.attach_note(self.head_sha, json.dumps(self.build_task_note()))
        problems: list[str] = []
        checked = check_verification.check_pr(self.base_sha, self.head_sha, problems)
        self.assertEqual(checked, ["task-pr"])
        self.assertEqual(problems, [])

    def test_wrong_diff_start_is_reported(self) -> None:
        note = self.build_task_note()
        note["base_sha"] = self.head_sha
        self.attach_note(self.head_sha, json.dumps(note))
        problems: list[str] = []
        check_verification.check_pr(self.base_sha, self.head_sha, problems)
        self.assertEqual(len(problems), 1)
        self.assertIn("分叉点", problems[0])

    def test_same_author_and_verifier_is_reported(self) -> None:
        note = self.build_task_note()
        note["author"] = {"agent_id": "verifier-1"}
        self.attach_note(self.head_sha, json.dumps(note))
        problems: list[str] = []
        check_verification.check_pr(self.base_sha, self.head_sha, problems)
        self.assertEqual(len(problems), 1)
        self.assertIn("验证者与作者相同", problems[0])

    def test_missing_author_is_reported(self) -> None:
        note = self.build_task_note()
        note["author"] = {}
        self.attach_note(self.head_sha, json.dumps(note))
        problems: list[str] = []
        check_verification.check_pr(self.base_sha, self.head_sha, problems)
        self.assertEqual(len(problems), 1)

    def test_main_returns_nonzero_without_evidence(self) -> None:
        argv_backup = sys.argv
        sys.argv = ["check_verification.py", "--base", self.base_sha, "--head", self.head_sha]
        try:
            self.assertEqual(check_verification.main(), 1)
        finally:
            sys.argv = argv_backup

    def test_main_returns_zero_with_valid_evidence(self) -> None:
        self.attach_note(self.head_sha, json.dumps(self.build_task_note()))
        argv_backup = sys.argv
        sys.argv = ["check_verification.py", "--base", self.base_sha, "--head", self.head_sha]
        try:
            self.assertEqual(check_verification.main(), 0)
        finally:
            sys.argv = argv_backup


if __name__ == "__main__":
    unittest.main()
