# 配对 PIN 审批接口（pairing-approval）
> 模块职责：让 DeskLink 通过管理接口列出待配对的 Moonlight 请求，并把 PIN 只提交给本控制端 Moonlight 发起的那一条
> 负责人：Claude Opus 5.5
> 需求来源：DeskLink 连接码直连自动配对；2026-12-11 Mac 现场 `POST /api/pin` 阻塞管理接口 13.7s 导致权限查询超时
> 关联代码：`src/confighttp.cpp` 的 `getPendingPairings` / `cancelPairing` / `savePin`，`src/nvhttp.cpp` 的 `submit_pin` / `complete_pairing` / `expire_pin_submission` / `get_pending_pairings`
> 关联测试：`tests/unit/test_confighttp.cpp` 的 `ConfigHttpTest.Pairing*` 与 `ConfigHttpPinApprovalTest`；用例说明见 `test_cases/regression/pin-approval-async-wait.md`、`test_cases/regression/pairing-unique-id.md`
> 状态：已实现

## 接口
三个接口都要求管理账号认证；`POST` 与 `DELETE` 另需同源或 CSRF 令牌，非浏览器请求不带 `Origin` / `Referer` 时放行。

### GET /api/pin
列出仍在等待 PIN 的配对请求，按到期时间升序。已提交 PIN、正在握手的请求不在列表里。

| 字段 | 说明 |
| ---- | ---- |
| `id` | 32 位十六进制 `pairing_id`，每个配对会话随机生成，提交 PIN 与取消都用它定位会话 |
| `name` | Moonlight 上报的设备名，不可信，可能重名 |
| `address` | 发起请求的网络地址 |
| `unique_id` | Moonlight 请求里的 `uniqueid`。moonlight-qt v6.2.0 对非 NVIDIA 主机发送本机安装的真实 ID(`IdentityManager::getUniqueId`)，对 GFE 主机才发固定占位值 `0123456789ABCDEF` |

DeskLink 用 `unique_id` 从列表里找出本控制端 Moonlight 的请求，再用该条的 `id` 提交 PIN；同名客户端或同一地址的多个请求因此不会被认错。

### POST /api/pin
请求体 `{"pairing_id","pin","name"}`。`pin` 为 4 位数字，`name` 非空且不超过上限。响应在 Moonlight 完成握手、握手失败、会话被移除或 `ping_timeout` 到期时返回 `{"status":true|false}`，等待期间不占用管理服务器的处理线程，其他管理请求照常返回。

- `pairing_id` 不存在、已过期、已被取消或已提交过 PIN 时立即返回 `status=false`，不会落到其他会话。
- 同一 `pairing_id` 并发提交两次时只启动一次握手，另一次立即返回 `false`。
- 不接受 `unique_id` 参数：`pairing_id` 已唯一指向一个会话，会话被替换后旧 `pairing_id` 立即失效，再按 `unique_id` 校验不会增加可靠性。

### DELETE /api/pin
请求体 `{"pairing_id"}`。只取消仍在等待 PIN 的请求，Moonlight 收到 400；对已提交 PIN、正在握手的请求返回 `status=false`，不中断握手。

## 等待与释放
- `savePin` 为每次等待创建一个等待对象，持有 `POST /api/pin` 响应与挂在管理服务器 io_context 上的截止 `steady_timer`；结果回调保存在配对完成对象里，只持有等待对象的弱引用。
- 握手成功、失败、会话移除、截止到期、Moonlight 用同一 `uniqueid` 重试时，等待对象、响应对象、截止计时器与配对完成对象全部释放；管理服务器停止时等待对象随 io_context 释放，之后到达的握手结果被忽略。

## 已知缺口
- 没有撤回已提交 PIN 的接口：已提交的握手只能等 Moonlight 完成、失败、重试或 `ping_timeout` 到期。
- Moonlight 握手失败后发送的 `unpair` 不会立即结束等待，仍由截止时间结束。
- 若 Moonlight 把本机当作 GFE 主机，`unique_id` 会是固定占位值，多个 Moonlight 之间无法区分；moonlight-qt v6.2.0 只在 serverinfo 的 `state` 含 `MJOLNIR` 时视为 NVIDIA 主机，Sunshine 的 `state` 不含该字样，正常情况下不出现。

## 上游文件改动登记
| 文件 | 改动 |
| ---- | ---- |
| `src/nvhttp.h`、`src/nvhttp.cpp` | `pin()` 拆为 `submit_pin`、`register_pairing_result_callback`、`expire_pin_submission`；`complete_pairing` 在锁外调用一次结果回调；`pending_pairing_t` 增加 `unique_id`；测试辅助增加 `get_pairing_completion` |
| `src/confighttp.h`、`src/confighttp.cpp` | `savePin` 改为异步等待并接收服务器 io_context；`GET /api/pin` 输出 `unique_id`；头文件声明 `getClients`、`unpair` 供测试路由使用 |
| `tests/unit/test_confighttp.cpp` | 新增 `ConfigHttpPinApprovalTest` 与 `unique_id` 断言 |
| `.checkignore` | 加入上述上游文件，保持上游风格以便合并上游版本 |
