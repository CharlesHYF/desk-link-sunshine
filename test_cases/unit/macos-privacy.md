# macOS 防窥模式测试用例
> 对应模块文档：`docs/modules/macos-privacy.md`
> 自动化测试位置：`tests/unit/platform/macos/test_desklink_privacy.cpp`、`tests/unit/test_config.cpp`，由 `make check` 运行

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
| MP-101 | P0 | 遮罩排除生效(手工) | 屏幕录制权限 | 运行 `tools/macos-privacy-spike` 遮罩原型 | 排除时画面为桌面，不排除时全黑 | 2026-12-07 macOS 26.5.1：平均亮度 199.3 对 0.6 | Pass | 非自动化 |
| MP-102 | P1 | macOS 14、15 兼容(手工) | 对应系统机器 | 同 MP-101 | 排除生效 | 无可用机器 | 未验证 | - |
