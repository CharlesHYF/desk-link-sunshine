# macOS 抓屏与编码延迟优化（macos-capture）
> 模块职责：在 DeskLink 的 Sunshine 分支里逐项检查并优化 macOS 被控端从抓屏、编码到输入注入的延迟
> 负责人：Claude Opus 5.5
> 需求来源：DeskLink `docs/prd.md` 3.12 macOS 被控端延迟优化；防窥模式路线 B 见 3.10
> 关联代码：`src/platform/macos/sc_capture.mm`、`src/platform/macos/vt_encoder.mm`、`src/platform/macos/display.mm`、`src/platform/macos/input.cpp`
> 关联测试：`tests/unit/platform/macos/test_vt_encoder.mm`、`tests/unit/platform/macos/test_sc_capture_loop.mm`
> 状态：规划中，尚未开始编码；每个优化项开工前先补全本文件对应小节并评审

## 总体要求
每个优化项都要有优化前后在同一硬件、同一网络、同一档位下的测量数据：串流延迟中位数与 P95，各采样不少于 3 分钟。测量结果写进 DeskLink 仓库的 `docs/notes.md`，本文件只记录做法与结论。

改动尽量放在独立的新文件或清晰命名的函数里，减少对上游文件的改动行数，方便合并上游版本；能回馈上游的改动单独整理成上游 PR。

## 优化项一览
| 编号 | 优化项 | 目标 | 上游现状(基线提交 90a05dca) |
| ---- | ------ | ---- | ---------------------------- |
| M1 | 硬件编码 | 确认 VideoToolbox 使用硬件编码器，不回落到软件编码；不支持硬件编码的机型给出提示 | 编码器规格设置了 `RequireHardwareAcceleratedVideoEncoder`(`vt_encoder.mm:251`)，回落路径与提示待查 |
| M2 | 实时与低延迟码控 | 开启实时编码与低延迟码率控制，关闭会产生排队的帧重排 | `RealTime` 由配置项 `vt_realtime` 控制(`vt_encoder.mm:75`)；`AllowFrameReordering` 已关闭(`vt_encoder.mm:76`)；`EnableLowLatencyRateControl` 已设置(`vt_encoder.mm:253`) |
| M3 | 帧节奏 | 抓屏与编码节奏对齐显示刷新，避免成批送帧 | ScreenCaptureKit 的 `minimumFrameInterval` 取目标间隔的 0.9 倍(`sc_capture.mm:272`)，抓屏循环见 `sc_capture_loop.cpp` |
| M4 | 防 App Nap | 被控期间以"用户发起 + 延迟敏感"活动声明阻止系统节流 | `src/` 下未找到 `beginActivityWithOptions` 或 `NSActivityLatencyCritical` 调用 |
| M5 | 保持显示唤醒 | 被控期间阻止显示器休眠与系统睡眠 | `src/` 下未找到 `IOPMAssertionCreateWithName` 调用 |
| M6 | 输入注入 | 检查键鼠注入路径的延迟与丢事件问题 | 注入实现见 `input.cpp`，基于 `CGEventCreate` 与事件投递 |

## M1 硬件编码
### 功能描述
会话建立时确认 VideoToolbox 选中的是硬件编码器；硬件编码不可用时不静默回落软件编码，而是记录日志并向 desk-link 服务报告，由 DeskLink 界面提示用户。

### 入参与返回
待评审：报告方式(日志关键字或管理接口字段)需与 DeskLink 的 desk-link 服务一起确定。

### 异常场景
- 机型不支持所选编码格式的硬件编码：返回明确错误，不回落软件编码。

## M2 实时与低延迟码控
### 功能描述
确认 DeskLink 下发的配置开启 `vt_realtime`，并核验低延迟码控在 H.264 与 HEVC 下都生效。

## M3 帧节奏
### 功能描述
测量抓屏回调到编码提交的间隔分布，确认没有成批送帧；必要时按显示器刷新率调整 `minimumFrameInterval` 与抓屏循环的等待策略。

## M4 防 App Nap
### 功能描述
串流会话开始时以 `NSActivityUserInitiated` 与 `NSActivityLatencyCritical` 声明活动，会话结束时结束声明。

## M5 保持显示唤醒
### 功能描述
串流会话期间持有阻止显示器休眠与系统睡眠的电源断言，会话结束或进程退出时释放。

## M6 输入注入
### 功能描述
测量控制端输入到被控端事件投递的耗时，检查高频鼠标移动时是否丢事件或合并过度。

## 与防窥模式的关系
防窥模式路线 B(遮罩窗口)需要在 ScreenCaptureKit 的内容过滤里排除遮罩窗口，改动落在 `sc_capture.mm` 的过滤器组装处。路线 B 已选定并实现最小版本，见 `docs/modules/macos-privacy.md`。
