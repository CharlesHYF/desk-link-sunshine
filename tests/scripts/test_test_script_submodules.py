# -*- coding: utf-8 -*-
"""
scripts/test.sh 在新克隆或新 worktree 中初始化子模块的回归测试
创建日期：2026-12-07
修改日期：2026-12-07
"""

import re
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
TEST_SCRIPT_PATH = REPO_ROOT / "scripts" / "test.sh"
GITMODULES_PATH = REPO_ROOT / ".gitmodules"
SUBMODULE_PATH = "third-party/lizardbyte-common"


class TestScriptSubmodulesTest(unittest.TestCase):
    """
    校验 test.sh 在原生构建前初始化 lizardbyte-common 子模块
    """

    def setUp(self) -> None:
        self.script_text = TEST_SCRIPT_PATH.read_text(encoding="utf-8")

    def test_submodule_is_declared(self) -> None:
        """
        被初始化的子模块必须在 .gitmodules 中声明
        """
        gitmodules_text = GITMODULES_PATH.read_text(encoding="utf-8")

        self.assertIn(f"path = {SUBMODULE_PATH}", gitmodules_text)

    def test_script_initializes_submodule_recursively(self) -> None:
        """
        googletest 位于 lizardbyte-common 的嵌套子模块中，必须递归初始化
        """
        pattern = rf"git submodule update --init --recursive {re.escape(SUBMODULE_PATH)}"

        self.assertRegex(self.script_text, pattern)

    def test_submodules_are_initialized_before_native_build(self) -> None:
        """
        初始化子模块的调用必须先于原生构建调用
        """
        init_index = self.script_text.rfind("\ninit_submodules\n")
        native_index = self.script_text.rfind("\nrun_native_tests\n")

        self.assertGreater(init_index, -1)
        self.assertGreater(native_index, init_index)


if __name__ == "__main__":
    unittest.main()
