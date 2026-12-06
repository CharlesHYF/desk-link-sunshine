# 独立验证证据校验脚本测试用例
> 对应脚本：`.github/scripts/check_verification.py`
> 自动化测试位置：`tests/scripts/test_check_verification.py`，由 `make check` 通过 `scripts/test.sh` 运行
> 状态：已实现，2026-12-07 本机实跑 21 个用例全部通过

| 测试编号 | 优先级 | 测试用例 | 预计结果 |
| -------- | ------ | -------- | -------- |
| CV-001 | P0 | 证据满足全部条件 | `check_common` 不产生问题 |
| CV-002 | P0 | 角色、绑定提交、结论、CI 退出码、验证者身份任一不符 | 每项各产生一条问题 |
| CV-003 | P0 | 重放结果与声称结果不一致、存在 blocking 问题 | 产生问题；未重放的命令与非 blocking 问题不计入 |
| CV-004 | P1 | 证据缺失或不是合法 JSON | `read_note` 返回 None |
| CV-005 | P0 | PR 头提交没有证据 | `check_pr` 报告缺少 PR 级证据 |
| CV-006 | P0 | 子任务证据的 diff 起点不是分叉点，或作者与验证者相同、作者缺失 | 产生问题 |
| CV-007 | P0 | 证据合法 | `check_pr` 返回 task-pr 且无问题，`main` 返回 0；无证据时返回 1 |
