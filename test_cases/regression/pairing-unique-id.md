# 待配对列表 unique_id 回归用例
> 对应代码：`src/confighttp.cpp` 的 `getPendingPairings`，`src/nvhttp.cpp` 的 `get_pending_pairings`
> 自动化测试位置：`tests/unit/test_confighttp.cpp`，由 `make check` 通过 `scripts/test.sh` 运行
> 根因：`GET /api/pin` 只返回 `id`、`name`、`address`，同名 Moonlight 从同一地址待配对时，DeskLink 无法分辨哪条是本控制端 Moonlight 的请求
> 状态：修复前 UID-001、UID-002 失败(响应缺少 `unique_id` 字段)，修复后全部通过

| 测试编号 | 优先级 | 测试用例 | 预计结果 |
| -------- | ------ | -------- | -------- |
| UID-001 | P0 | `ConfigHttpTest.PairingRestApiListsAuthenticatedPendingRequests`：列出一条待配对请求 | 条目的 `unique_id` 等于会话的 Moonlight `uniqueid` |
| UID-002 | P0 | `ConfigHttpPinApprovalTest.PendingListIdentifiesSameNameClientsByUniqueId`：两个设备名相同的 Moonlight 经真实 `/pair` 请求同时待配对 | 两条 `name` 相同，按 `unique_id` 能各自对应到正确的 `pairing_id` |
