# PIN 审批异步等待回归用例
> 对应代码：`src/confighttp.cpp` 的 `savePin`，`src/nvhttp.cpp` 的 `submit_pin` / `expire_pin_submission`
> 自动化测试位置：`tests/unit/test_confighttp.cpp` 的 `ConfigHttpPinApprovalTest`，由 `make check` 通过 `scripts/test.sh` 运行
> 根因：`POST /api/pin` 在管理服务器唯一的处理线程上同步等待 Moonlight 握手，最长到 `ping_timeout`，期间其他管理请求全部排队
> 状态：修复前 PA-001 失败(并行 GET 耗时 3001ms，上限 500ms)，修复后全部通过

| 测试编号 | 优先级 | 测试用例 | 预计结果 |
| -------- | ------ | -------- | -------- |
| PA-001 | P0 | PIN 等待握手期间并行发 `GET /api/pin` 与 `DELETE /api/pin` | 两个请求都在 500ms 内返回 200，握手完成后 `POST /api/pin` 返回 `status=true` |
| PA-002 | P0 | 握手失败 | `POST /api/pin` 返回 `status=false`，等待对象释放 |
| PA-003 | P0 | 等待期间配对会话过期或被移除 | 500ms 内返回 `status=false`，等待对象释放 |
| PA-004 | P0 | 握手超过 `ping_timeout` | 返回 `status=false`，会话已移除，等待期间并行请求 500ms 内返回 |
| PA-005 | P0 | 等待期间停止管理服务器 | 等待对象随服务器释放，之后到达的握手结果被安全忽略 |
