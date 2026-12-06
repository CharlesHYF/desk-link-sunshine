# workflow 清单检查测试用例
> 对应脚本：`scripts/ci-local.sh` 的 `check_workflows`(`bash scripts/ci-local.sh workflows`)
> 自动化测试位置：`tests/scripts/test_workflow_inventory.sh`，由 `make check` 通过 `scripts/test.sh` 运行
> 状态：已实现，用例在临时 git 仓库中构造 `.github/workflows` 后执行检查

| 测试编号 | 优先级 | 测试用例 | 预计结果 |
| -------- | ------ | -------- | -------- |
| WI-001 | P0 | 目录只含 `verify.yml`、`independent-verification.yml`、`ci-macos.yml`，`ci-macos.yml` 只有 `workflow_call` 触发 | 检查通过，退出码 0 |
| WI-002 | P0 | 目录新增清单外的 `ci-linux.yml` | 检查失败，输出点名 `ci-linux.yml` |
| WI-003 | P0 | `ci-macos.yml` 在 `workflow_call` 之外增加 `push`、`pull_request`、`schedule`、`workflow_dispatch` 之一 | 每种触发方式各自检查失败，输出提示触发方式 |
| WI-004 | P1 | `ci-macos.yml` 没有 `workflow_call` | 检查失败 |
