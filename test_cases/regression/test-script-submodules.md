# test.sh 子模块初始化回归用例
> 对应脚本：`scripts/test.sh`
> 自动化测试位置：`tests/scripts/test_test_script_submodules.py`，由 `make check` 通过 `scripts/test.sh` 运行
> 根因：新克隆或新 worktree 不含子模块内容，`tests/CMakeLists.txt:20` 找不到 `third-party/lizardbyte-common/third-party/googletest` 导致 CMake 配置失败
> 状态：修复前 2 个用例失败，修复后全部通过

| 测试编号 | 优先级 | 测试用例 | 预计结果 |
| -------- | ------ | -------- | -------- |
| SM-001 | P0 | `.gitmodules` 声明 `third-party/lizardbyte-common` | 声明存在 |
| SM-002 | P0 | `test.sh` 递归初始化 `third-party/lizardbyte-common` | 含 `git submodule update --init --recursive third-party/lizardbyte-common` |
| SM-003 | P0 | 子模块初始化先于原生构建 | `init_submodules` 调用位于 `run_native_tests` 调用之前 |
