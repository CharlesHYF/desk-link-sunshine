# 校验脚本测试 git 环境隔离回归用例
> 对应代码：`tests/scripts/test_check_verification.py` 的 `GitRepoTestCase`，`tests/scripts/test_workflow_inventory.sh` 的沙箱仓库
> 自动化测试位置：`tests/scripts/test_git_env_isolation.py` 的 `GitEnvIsolationTest`，由 `make check` 通过 `scripts/test.sh` 运行
> 根因：在 linked worktree 中推送时 pre-push 钩子导出 `GIT_DIR`，测试里的 git 子进程与被测脚本继承该变量，临时仓库的 init、config、commit、checkout、notes 全部作用到真实仓库
> 状态：修复前 GI-001 失败(对照仓库出现 tester 提交、notes 引用、`commit.gpgsign=false`、`core.bare=true`)，GI-002 失败(`core.bare=true`)，修复后全部通过

| 测试编号 | 优先级 | 测试用例 | 预计结果 |
| -------- | ------ | -------- | -------- |
| GI-001 | P0 | 父进程 `GIT_DIR` 指向对照仓库的 worktree，运行 `ReadNoteTest` 与 `CheckPrTest` | 用例全部通过，对照仓库的引用、全部提交、config、主工作区与 worktree 的 HEAD 不变 |
| GI-002 | P0 | 父进程 `GIT_DIR` 指向对照仓库的 worktree，运行 `test_workflow_inventory.sh` | 脚本通过，对照仓库的引用、全部提交、config 与 HEAD 不变 |
