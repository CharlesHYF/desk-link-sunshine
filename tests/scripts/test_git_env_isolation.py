# -*- coding: utf-8 -*-
"""
校验脚本测试在父进程带有 GIT_DIR 时只操作临时仓库，不改动 GIT_DIR 指向的仓库
创建日期：2026-12-11
修改日期：2026-12-11
"""

import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

TESTS_DIR = Path(__file__).resolve().parent
REPO_ROOT = TESTS_DIR.parents[1]

# git rev-parse --local-env-vars 不列出、但同样会改变仓库定位的变量
EXTRA_REPO_LOCATING_ENV_NAMES = (
    "GIT_NAMESPACE",
    "GIT_CEILING_DIRECTORIES",
    "GIT_DISCOVERY_ACROSS_FILESYSTEM",
    "GIT_QUARANTINE_PATH",
)
REPO_CONFIG_ENV_PREFIXES = (
    "GIT_CONFIG_KEY_",
    "GIT_CONFIG_VALUE_",
)
GUARD_IDENTITY_ENV = {
    "GIT_AUTHOR_NAME": "guard",
    "GIT_AUTHOR_EMAIL": "guard@example.com",
    "GIT_COMMITTER_NAME": "guard",
    "GIT_COMMITTER_EMAIL": "guard@example.com",
}


def list_repo_locating_env_names() -> set[str]:
    """
    获取会让 git 子进程改用其他仓库的环境变量名，git 钩子会导出其中的 GIT_DIR
    """
    proc = subprocess.run(["git", "rev-parse", "--local-env-vars"], capture_output=True, text=True, check=True)
    names = set(EXTRA_REPO_LOCATING_ENV_NAMES)
    for line in proc.stdout.split():
        names.add(line)
    return names


REPO_LOCATING_ENV_NAMES = list_repo_locating_env_names()


def build_isolated_git_env(base_env: dict[str, str] | os._Environ) -> dict[str, str]:
    """
    组装剔除全部仓库定位变量的环境，git 子进程只按工作目录查找仓库
    """
    isolated_env: dict[str, str] = {}
    for key, value in base_env.items():
        if key in REPO_LOCATING_ENV_NAMES:
            continue

        if key.startswith(REPO_CONFIG_ENV_PREFIXES):
            continue

        isolated_env[key] = value
    return isolated_env


class GitEnvIsolationTest(unittest.TestCase):
    """
    模拟在 linked worktree 中推送时钩子导出的 GIT_DIR，运行会建临时仓库的测试后核对对照仓库的引用、配置与 HEAD
    """

    maxDiff = None

    def setUp(self) -> None:
        guard_holder = tempfile.TemporaryDirectory()
        self.addCleanup(guard_holder.cleanup)
        self.guard_dir = str(Path(guard_holder.name, "main"))
        self.guard_common_dir = Path(self.guard_dir, ".git")
        Path(self.guard_dir).mkdir()
        self.run_guard_git("init", "-q", "-b", "master")
        self.run_guard_git("commit", "-q", "--allow-empty", "-m", "guard base")
        self.run_guard_git("worktree", "add", "-q", "-b", "agents/feature/guard-1", str(Path(guard_holder.name, "worktree")))
        self.guard_worktree_git_dir = self.guard_common_dir / "worktrees" / "worktree"

    def run_guard_git(self, *args: str) -> str:
        env = build_isolated_git_env(os.environ)
        env.update(GUARD_IDENTITY_ENV)
        return subprocess.run(["git", *args], cwd=self.guard_dir, env=env, capture_output=True, text=True, check=True).stdout

    def snapshot_guard_repo(self) -> dict[str, str]:
        """
        记录对照仓库的引用、全部提交、配置文件、主工作区与 worktree 的 HEAD 文件内容
        """
        return {
            "refs": self.run_guard_git("for-each-ref", "--format=%(refname) %(objectname)"),
            "commits": self.run_guard_git("log", "--all", "--format=%H %an %s"),
            "config": (self.guard_common_dir / "config").read_text(encoding="utf-8"),
            "head": (self.guard_common_dir / "HEAD").read_text(encoding="utf-8"),
            "worktree_head": (self.guard_worktree_git_dir / "HEAD").read_text(encoding="utf-8"),
        }

    def run_with_guard_git_dir(self, command: list[str], cwd: Path) -> subprocess.CompletedProcess[str]:
        env = build_isolated_git_env(os.environ)
        env["GIT_DIR"] = str(self.guard_worktree_git_dir)
        return subprocess.run(command, cwd=cwd, env=env, capture_output=True, text=True)

    def test_python_git_tests_keep_parent_git_dir_unchanged(self) -> None:
        before = self.snapshot_guard_repo()
        command = [
            sys.executable,
            "-m",
            "unittest",
            "test_check_verification.ReadNoteTest",
            "test_check_verification.CheckPrTest",
        ]
        proc = self.run_with_guard_git_dir(command, TESTS_DIR)
        self.assertEqual(self.snapshot_guard_repo(), before)
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)

    def test_workflow_inventory_test_keeps_parent_git_dir_unchanged(self) -> None:
        before = self.snapshot_guard_repo()
        proc = self.run_with_guard_git_dir(["bash", str(TESTS_DIR / "test_workflow_inventory.sh")], REPO_ROOT)
        self.assertEqual(self.snapshot_guard_repo(), before)
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)


if __name__ == "__main__":
    unittest.main()
