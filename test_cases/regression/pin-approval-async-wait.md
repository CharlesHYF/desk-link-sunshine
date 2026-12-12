# PIN 审批异步等待回归用例
> 对应代码：`src/confighttp.cpp` 的 `savePin`，`src/nvhttp.cpp` 的 `submit_pin` / `expire_pin_submission`
> 自动化测试位置：`tests/unit/test_confighttp.cpp` 的 `ConfigHttpPinApprovalTest`，由 `make check` 通过 `scripts/test.sh` 运行
> 根因：`POST /api/pin` 在管理服务器唯一的处理线程上同步等待 Moonlight 握手，最长到 `ping_timeout`，期间其他管理请求全部排队
> 状态：修复前 PA-001 失败(并行 GET 耗时 3001ms，上限 500ms)，修复后全部通过；PA-006 至 PA-011 为补充覆盖，首次运行即通过，未发现新缺陷

| 测试编号 | 优先级 | 测试用例 | 预计结果 |
| -------- | ------ | -------- | -------- |
| PA-001 | P0 | PIN 等待握手期间并行发 `GET /api/pin` 与 `DELETE /api/pin` | 两个请求都在 500ms 内返回 200，握手完成后 `POST /api/pin` 返回 `status=true` |
| PA-002 | P0 | 握手失败 | `POST /api/pin` 返回 `status=false`，等待对象释放 |
| PA-003 | P0 | 等待期间配对会话过期或被移除 | 500ms 内返回 `status=false`，等待对象释放 |
| PA-004 | P0 | 握手超过 `ping_timeout` | 返回 `status=false`，会话已移除，等待期间并行请求 500ms 内返回 |
| PA-005 | P0 | 等待期间停止管理服务器 | 等待对象与 `POST /api/pin` 响应随服务器释放，之后到达的握手结果被安全忽略，配对完成对象随会话释放 |
| PA-006 | P0 | PIN 等待期间依次发 DeskLink 用到的 `GET /api/pin`、`GET /api/clients/list`、`GET /api/permissions`、`POST /api/clients/unpair` 与 `DELETE /api/pin` | 每个请求 500ms 内返回 200 且结果正常；对已提交 PIN 的请求 `DELETE` 返回 `status=false`，对仍在等待 PIN 的请求返回 `status=true` |
| PA-007 | P0 | 两个设备名相同、uniqueid 不同的 Moonlight 同时待配对，只对其中一个提交 PIN | 只有目标请求收到证书并完成配对，另一个仍挂起且留在待配对列表；之后它可用另一个 PIN 独立完成 |
| PA-008 | P0 | 两个 `POST /api/pin` 同时提交同一 `pairing_id` | 只启动一次握手，只存在一个等待对象，最终恰好一个返回 `status=true` |
| PA-009 | P0 | 旧 PIN 请求超时后 Moonlight 重试，再用旧 `pairing_id` 提交 PIN | 旧 `pairing_id` 500ms 内返回 `status=false`，重试请求仍挂起，之后用新 PIN 配对成功 |
| PA-010 | P0 | 已提交 PIN 的请求在握手中被同一 Moonlight 重试替换 | 旧 `POST /api/pin` 500ms 内返回 `status=false`；旧截止时间过后重试请求仍挂起且留在待配对列表 |
| PA-011 | P0 | 操作员 `DELETE /api/pin` 取消请求后 Moonlight 重试 | Moonlight 收到 400，旧 `pairing_id` 提交 PIN 返回 `status=false`，重试请求用新 PIN 配对成功 |

## 释放检查
PA-001 至 PA-011 结束时均检查三项：等待对象计数归零(含其 `steady_timer`)、`POST /api/pin` 响应对象的弱引用失效、配对完成对象的弱引用失效(结果回调保存在完成对象里，随之释放)。把 `finish_pin_approval` 里的 `deadline_timer.cancel()` 去掉后，7 个用例因释放检查超时失败，说明检查能发现泄漏。

## 已知缺口
- Sunshine 没有撤回已提交 PIN 的接口：`DELETE /api/pin` 只取消仍在等待 PIN 的请求，`POST /api/clients/unpair` 只删除已配对客户端，已提交的握手只能等 Moonlight 完成、失败、重试或 `ping_timeout` 到期。
- PIN 按 `pairing_id` 定位会话，不会落到其他请求；但 `GET /api/pin` 只返回 `id`、`name`、`address`，同名客户端从同一地址发起时 DeskLink 无法分辨哪条是本控制端 Moonlight 的请求。
