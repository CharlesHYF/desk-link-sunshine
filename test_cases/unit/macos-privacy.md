# macOS 防窥模式测试用例
> 对应模块文档：`docs/modules/macos-privacy.md`
> 自动化测试位置：`tests/unit/test_desklink_privacy.cpp`、`tests/unit/test_confighttp.cpp`、`tests/unit/platform/macos/test_desklink_main_loop.mm`、`tests/unit/test_config.cpp`，由 `make check` 运行

| 测试编号 | 优先级 | 测试用例 | 前置条件 | 输入内容 | 预计结果 | 实际结果 | 是否通过 | 备注 |
| -------- | ------ | -------- | -------- | -------- | -------- | -------- | -------- | ---- |
| MP-001 | P0 | 开关默认关闭 | 未加载配置 | 读取 `config::video` | `desklink_privacy_mode` 为假，提示文字为空 | 2026-12-07 本机 `make ci-local`：通过 | Pass | `ConfigDefaultsTest.DisablesDeskLinkPrivacyModeByDefault` |
| MP-002 | P0 | 配置解析 | 临时配置文件 | `enabled` 与 `disabled`，自定义提示文字 | 开关与文字被正确解析 | 2026-12-07 本机 `make ci-local`：通过 | Pass | `ConfigPersistenceTest.ParsesDeskLinkPrivacyOptions` |
| MP-003 | P0 | 开关关闭不启用遮罩 | - | 开关关，系统 15 与 11 | 返回 `disabled` | 2026-12-07 本机 `make ci-local`：通过 | Pass | `DisabledSwitchNeverEnablesOverlay` |
| MP-004 | P0 | 支持的系统启用遮罩 | - | 开关开，系统 14、15、26 | 返回 `enable_overlay` | 2026-12-07 本机 `make ci-local`：通过 | Pass | `EnabledSwitchOnSupportedVersionsShowsOverlay` |
| MP-005 | P0 | 过旧系统降级 | - | 开关开，系统 13 与 0 | 返回 `fallback_unprotected` | 2026-12-07 本机 `make ci-local`：通过 | Pass | `EnabledSwitchOnOldVersionFallsBackUnprotected` |
| MP-006 | P1 | 空白提示文字用默认文案 | - | 空串与纯空白 | 返回内置文案 | 2026-12-07 本机 `make ci-local`：通过 | Pass | `EmptyOrBlankTextUsesDefault` |
| MP-007 | P1 | 自定义提示文字原样保留 | - | 前后带空格的文字 | 原样返回 | 2026-12-07 本机 `make ci-local`：通过 | Pass | `ConfiguredTextIsKeptVerbatim` |
| MP-008 | P0 | 只排除本进程遮罩窗口 | 窗口列表含他人同名窗口与本进程其他窗口 | 5 个窗口快照 | 只返回本进程且标题匹配的窗口编号 | 2026-12-07 本机 `make ci-local`：通过 | Pass | `SelectsOnlyOwnOverlayWindows` |
| MP-009 | P1 | 无遮罩窗口时筛选为空 | - | 空列表、无匹配列表 | 返回空 | 2026-12-07 本机 `make ci-local`：通过 | Pass | `NoOverlayWindowYieldsEmptySelection` |
| MP-010 | P0 | 最低系统版本与 SCCapture 一致 | - | 开关开，系统 13 | 最低版本常量为 14，返回 `fallback_unprotected` | 2026-12-07 本机 `make ci-local`：通过 | Pass | `MinimumSupportedVersionMatchesScreenCaptureKitCapture` |
| MP-011 | P0 | AVFoundation 回落时防窥失效判定 | - | 开关与后端能否排除窗口的四种组合 | 只有开关开且后端不能排除时判定失效 | 2026-12-07 本机 `make ci-local`：通过 | Pass | `PrivacyIsBypassedWhenBackendCannotExcludeOverlay` |
| MP-012 | P1 | 查找重试 | - | 第 3 次成功、5 次全失败 | 成功时停止重试；全失败共尝试 5 次、等待 4 次后返回假 | 2026-12-07 本机 `make ci-local`：通过 | Pass | `RetryLookupStopsAtFirstSuccess`、`RetryLookupGivesUpAfterMaxAttempts` |
| MP-013 | P0 | 显示遮罩与同屏幂等、换屏重建 | 桩主线程 | 同一显示器显示两次，再换显示器 | 同屏只创建一次；换屏销毁旧遮罩并创建新遮罩 | 2026-12-07 本机 `make ci-local`：通过 | Pass | `ShowCreatesOverlayOnMainThread`、`ShowOnSameDisplayKeepsExistingOverlay`、`ShowOnOtherDisplayRecreatesOverlay` |
| MP-014 | P0 | 主线程超时后任务被取消 | 桩主线程不执行任务 | 显示遮罩超时，之后主线程恢复执行排队任务 | 返回假；恢复后不创建遮罩，状态为未显示 | 2026-12-07 本机 `make ci-local`：通过 | Pass | `UnresponsiveMainThreadFailsShowWithoutBlockingForever`、`TimedOutShowIsCancelledAndNeverCreatesOverlayLater` |
| MP-015 | P1 | 主线程稍晚响应仍能显示 | 另一线程延迟执行任务 | 超时内主线程响应 | 返回真并创建遮罩 | 2026-12-07 本机 `make ci-local`：通过 | Pass | `ShowWaitsForMainThreadThatRespondsLate` |
| MP-016 | P0 | 遮罩未显示时隐藏不访问主线程 | 桩主线程 | 未显示时调用立即隐藏与延迟隐藏 | 不投递任何任务，不阻塞 | 2026-12-07 本机 `make ci-local`：通过 | Pass | `HideWhenNotVisibleNeverTouchesMainThread` |
| MP-017 | P0 | 立即隐藏与延迟隐藏 | 桩主线程 | 显示后立即隐藏；显示后延迟隐藏 | 立即隐藏销毁窗口；延迟隐藏立即返回，宽限任务执行后才销毁 | 2026-12-07 本机 `make ci-local`：通过 | Pass | `HideNowDestroysVisibleOverlay`、`ScheduledHideReturnsImmediatelyAndHidesAfterGrace` |
| MP-018 | P0 | 抓屏重建期间遮罩保持 | 桩主线程 | 延迟隐藏排队后宽限内再次显示 | 宽限任务执行后遮罩仍显示，没有销毁 | 2026-12-07 本机 `make ci-local`：通过 | Pass | `ReinitKeepsOverlayWhenNewSessionShowsWithinGrace`、`StaleScheduledHideDoesNotCancelLaterHide` |
| MP-019 | P1 | 立即隐藏在主线程迟到时仍执行 | 桩主线程暂不执行 | 隐藏超时后主线程恢复 | 排队的隐藏任务仍执行，遮罩被销毁 | 2026-12-07 本机 `make ci-local`：通过 | Pass | `HideNowStaysQueuedWhenMainThreadIsLate` |
| MP-020 | P0 | 会话开关默认关闭 | 新进程 | 读取会话开关 | 为假 | 2026-12-12 本机 `scripts/test.sh`：通过 | Pass | `DeskLinkPrivacySessionTest.SessionSwitchIsOffByDefault` |
| MP-021 | P0 | 配置或会话开关任一为真即防窥 | - | 四种组合 | 只有两者都关时不防窥 | 2026-12-12 本机 `scripts/test.sh`：通过 | Pass | `ConfigOrSessionSwitchRequestsPrivacy` |
| MP-022 | P0 | 关闭会话开关立即隐藏 | 登记隐藏回调 | 打开后关闭 | 关闭时调用一次回调，打开不调用 | 2026-12-12 本机 `scripts/test.sh`：通过 | Pass | `DisablingSessionSwitchHidesOverlayImmediately` |
| MP-023 | P1 | 未登记回调时关闭不出错 | 未登记回调 | 关闭会话开关 | 不崩溃，开关为假 | 2026-12-12 本机 `scripts/test.sh`：通过 | Pass | `DisablingWithoutRegisteredHandlerDoesNothing`，边界 |
| MP-024 | P0 | 关闭会话开关移除控制器已显示的遮罩 | 桩主线程，遮罩已显示 | 关闭会话开关 | 遮罩立即销毁，不等宽限 | 2026-12-12 本机 `scripts/test.sh`：通过 | Pass | `DisablingSessionSwitchHidesOverlayShownByController` |
| MP-025 | P0 | 请求解析 | - | `{"enabled":true}`、`{"enabled":false}` | 返回对应布尔值 | 2026-12-12 本机 `scripts/test.sh`：通过 | Pass | `DeskLinkPrivacyRequestTest.ParsesBooleanEnabledField` |
| MP-026 | P1 | 错误请求 | - | 非 JSON、数组、缺字段、字符串或数字类型 | 返回空 | 2026-12-12 本机 `scripts/test.sh`：通过 | Pass | `RejectsMalformedRequests`，异常 |
| MP-027 | P0 | 接口认证与 CSRF | 已设置管理员凭据 | 无凭据 GET 与 POST、带跨站 Origin 的 POST | 401 与 400，开关不变 | 2026-12-12 本机 `scripts/test.sh`：通过 | Pass | `ConfigHttpTest.DeskLinkPrivacyModeRequiresAuthenticationAndCsrf`，异常 |
| MP-028 | P0 | 接口设置与读取 | 带凭据 | POST 打开、GET、POST 关闭 | 返回值与开关一致 | 2026-12-12 本机 `scripts/test.sh`：通过 | Pass | `DeskLinkPrivacyModeSetsAndReportsSessionSwitch` |
| MP-029 | P1 | 接口拒绝错误请求 | 带凭据 | 非 JSON、`enabled` 为字符串 | 400，开关不变 | 2026-12-12 本机 `scripts/test.sh`：通过 | Pass | `DeskLinkPrivacyModeRejectsMalformedRequests`，异常 |
| MP-030 | P0 | 托盘关闭时主队列任务执行 | 主线程运行测试 | 投递主队列任务后运行事件循环 | 3 秒内执行任务后退出；换成单纯等待时失败 | 2026-12-12 本机 `scripts/test.sh`：通过 | Pass | `DeskLinkMainLoopTest.RunsMainQueueTasksUntilStopped`，复现测试 |
| MP-031 | P1 | 空闲时不忙等 | 主线程运行测试 | 运行 600 毫秒 | 退出条件检查不超过 10 次 | 2026-12-12 本机 `scripts/test.sh`：通过 | Pass | `WaitsWithoutBusyLoopWhenIdle` |
| MP-032 | P0 | 创建 NSApplication 后主队列任务仍执行 | 主线程运行测试，已创建 NSApplication | 投递主队列任务后运行事件循环 | 3 秒内执行任务并退出 | 2026-12-12 本机 `scripts/test.sh`：通过 | Pass | `RunsMainQueueTasksAfterApplicationIsCreated` |
| MP-101 | P0 | 遮罩排除生效(手工) | 屏幕录制权限 | 运行 `tools/macos-privacy-spike` 遮罩原型 | 排除时画面为桌面，不排除时全黑 | 2026-12-07 macOS 26.5.1：平均亮度 199.3 对 0.6 | Pass | 非自动化 |
| MP-102 | P1 | macOS 14、15 兼容(手工) | 对应系统机器 | 同 MP-101 | 排除生效 | 无可用机器 | 未验证 | - |
| MP-103 | P0 | DeskLink 部署下两台真机防窥(手工) | DeskLink 被控端开启防窥模式 | 按 DeskLink `test_cases/desktop/manual/privacy_mode.md` | 物理屏全部遮挡，控制端画面完整，断开后恢复 | 待用户实机执行 | 未验证 | - |
