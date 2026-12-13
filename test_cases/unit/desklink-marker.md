# DeskLink 交付标记测试用例
> 对应代码：`cmake/packaging/desklink_marker.cmake`、`cmake/scripts/desklink_write_marker.cmake`
> 自动化测试位置：`tests/integration/test_desklink_marker.cpp`，由 `make check` 构建 `test_sunshine` 后运行；Windows 产物由 `build-windows.yml` 的校验步骤检查
> 状态：已实现

| 测试编号 | 优先级 | 测试用例 | 预计结果 |
| -------- | ------ | -------- | -------- |
| DM-001 | P0 | 构建后读取构建树中的 `desklink-sunshine.json` | 文件存在，`source` 为 `desk-link-sunshine`，`commit` 等于源码目录的 `git rev-parse HEAD` |
| DM-002 | P0 | 读取 `features` 字段 | 为数组且含 `async-pin-approval` |
| DM-005 | P0 | 读取 `features` 字段 | 含已合入的 `pairing-unique-id` 与 `privacy-mode`；修复前构建产出的标记只有 `async-pin-approval` |
| DM-003 | P0 | Windows workflow 生成 lite 便携目录 | 含 `sunshine.exe`、`tools/sunshinesvc.exe`、`assets/web` 与标记文件，标记 `commit` 等于 `github.sha` |
| DM-004 | P0 | Windows workflow 核验 lite 便携目录中 `sunshine.exe`、`tools/sunshinesvc.exe` 的 PE 文件格式 | `objdump -f` 输出 `pei-x86-64`，否则构建失败，不上传产物 |
