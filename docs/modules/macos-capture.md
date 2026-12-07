# macOS 抓屏与编码延迟优化（macos-capture）
> 模块职责：在 DeskLink 的 Sunshine 分支里逐项检查并优化 macOS 被控端从抓屏、编码到输入注入的延迟
> 负责人：Claude Opus 5.5
> 需求来源：DeskLink `docs/prd.md` 3.12 macOS 被控端延迟优化；防窥模式路线 B 见 3.10
> 关联代码：`src/platform/macos/sc_capture.mm`、`src/platform/macos/vt_encoder.mm`、`src/platform/macos/display.mm`、`src/platform/macos/input.cpp`、`src/platform/macos/desklink_latency_stats.cpp`、`src/platform/macos/desklink_vt_session.cpp`、`scripts/desklink_latency_bench.sh`、`tools/macos-latency-bench/`
> 关联测试：`tests/unit/platform/macos/test_desklink_vt_session.mm`、`tests/unit/platform/macos/test_vt_encoder.mm`、`tests/unit/platform/macos/test_sc_capture_loop.mm`、`tests/unit/platform/macos/test_desklink_latency_stats.cpp`、`tests/unit/platform/macos/test_desklink_latency_bench.mm`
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
会话建立时用 `VTSessionCopyProperty` 读取 `kVTCompressionPropertyKey_UsingHardwareAcceleratedVideoEncoder`，经 `desklink::vt::verify_hardware_encoder` 判定；值为 false 或读取失败按不可用处理，`init_encoder` 返回 false。唯一例外见下方"实测结论"：低延迟码控会话不支持该属性，改由 `verify_hardware_session` 以创建时的硬件要求判定。上游已在 `create_session` 设置 `RequireHardwareAcceleratedVideoEncoder`(`vt_encoder.mm:251`)，VideoToolbox 不会静默回落软件编码，本项是创建后的二次核验。

### 入参与返回
- 入参：已创建且完成属性设置的 `VTCompressionSessionRef`、编码类型。
- 返回：`verify_session` 返回硬件编码是否可用；日志是唯一的报告渠道，不新增管理接口(已在 decisions 定为固定日志关键字)。
- 可用时 info 日志 `DESKLINK_HW_ENCODER codec=<h264|hevc>`；低延迟码控会话读不到属性、靠创建时硬件要求判定时，行尾追加 ` verified_by=require_spec`。
- 不可用时 error 日志 `DESKLINK_HW_ENCODER_UNAVAILABLE codec=<h264|hevc> status=<OSStatus>`，status 为属性读取的返回码，读取成功但值为 false 时为 0。

### 异常场景
- 机型不支持所选编码格式的硬件编码：`VTCompressionSessionCreate` 因 `RequireHardwareAcceleratedVideoEncoder` 失败，`init_encoder` 返回 false，不回落软件编码。
- 会话创建成功但属性读回 false 或读取失败：输出不可用日志，`init_encoder` 返回 false。

### 实测结论
- 实测机 Apple M5、macOS 26.5.1，探针程序分别以标准码控与低延迟码控创建 H.264、HEVC 硬件会话并读取属性。
- 标准码控会话：`UsingHardwareAcceleratedVideoEncoder` 读取成功，值为 true。
- 低延迟码控会话(Apple Silicon 上 H.264 与 HEVC 的实际路径，见 `try_low_latency`)：读取返回 -12900(`kVTPropertyNotSupportedErr`)，该属性不在会话的支持属性字典里，创建后与 `PrepareToEncodeFrames` 后都一样。
- 若按"读取失败即不可用"处理，本机所有低延迟会话都会被拒绝，因此 `verify_hardware_session` 规定：读取成功时以值为准；仅当读取返回 -12900 且会话创建时设置了 `RequireHardwareAcceleratedVideoEncoder`(VideoToolbox 没有硬件编码器时创建本身会失败)才按可用处理；值为 false 或其他读取错误仍按不可用，`init_encoder` 返回 false。
- 低延迟路径上"读回 true"无法实现，是对子任务验收口径的偏离，已在测试里按此区分，需负责人确认。
- 保留结论：M1 属正确性项，测量见测量表，延迟无回归，保留。

### Sunshine 层回落结论
VideoToolbox 初始化失败后，Sunshine 会回落 libx264，配置 `encoder=videotoolbox` 不能阻止回落：
- 编码器列表末尾是软件编码器：`&videotoolbox, &software`(`src/video.cpp:1619-1621`)，软件编码器使用 libx264(`src/video.cpp:1361`)。
- 配置了 `encoder` 时，探测到同名编码器验证失败就把它从列表删除(`src/video.cpp:3727-3729`)，只记录 "Couldn't find any working encoder matching"(`src/video.cpp:3744`)。
- 随后 `chosen_encoder` 仍为空，进入"继续尝试剩余编码器"循环(`src/video.cpp:3794-3815`)，验证通过的 `software` 会被选中。
- 因此 `encoder=videotoolbox` 只能提高 VideoToolbox 的优先级，不能禁止回落；要禁止回落只能改 `video.cpp`，本任务不改。DeskLink 侧需在日志中发现 `DESKLINK_HW_ENCODER_UNAVAILABLE` 后提示用户，并可检查实际选中的编码器名称。

### vt_encoder.mm 改动登记
- 新增 `#include "src/platform/macos/desklink_vt_session.h"`。
- `init()` 末尾 `return true` 改为 `return desklink::vt::verify_session(session, codec, low_latency)`(M1 与 M2 的日志共用此调用点)。
- M2 曾在 `AllowFrameReordering` 设置之后加 `MaxFrameDelayCount=0`，因编码器拒绝且无效果已回退，`vt_encoder.mm` 里没有该设置。

## M2 实时与低延迟码控
### 功能描述
核验 `RealTime`、`AllowFrameReordering` 与低延迟码控在 H.264 与 HEVC 下都生效，会话创建后输出一行 `DESKLINK_VT_SESSION codec=<h264|hevc> realtime=<true|false|unknown> reorder=<...> max_frame_delay=<数值|unknown> low_latency_rc=<true|false>`，由 `desklink::vt::build_low_latency_report` 读取、`build_low_latency_log_line` 组装。

### 入参与返回
- 入参：已创建的压缩会话，会话是否以低延迟码控创建。
- 返回：低延迟属性报告；读取失败的字段在日志中写 `unknown`，不影响会话。

### vt_realtime 默认值
- 默认启用：`config.cpp` 默认值结构的第一项为 1(`src/config.cpp:758-759`)，配置页默认 `"enabled"`(`src_assets/common/assets/web/configs/config_tabs.json:156`)。
- `vt_realtime` 由 `rt_from_view` 解析(`src/config.cpp:543-549`，读取处 `src/config.cpp:1745`)：只有 `disabled`、`off`、`0` 解析为 0，其他文本(含未设置)都是 1。
- 本任务不改默认配置，DeskLink 无需额外下发。

### MaxFrameDelayCount 结论：回退
- 实测(Apple M5、macOS 26.5.1)：对标准与低延迟码控的 H.264、HEVC 会话，`VTSessionSetProperty(MaxFrameDelayCount)` 设 0、1、3、-1 全部返回 -12900(`kVTPropertyNotSupportedErr`)，连标准码控默认读到的 3 也无法写回；低延迟码控会话读取该属性同样返回 -12900。
- 该属性在这套编码器上只读或不受支持，设置没有效果，只会每次会话多一条 warning，因此按"无改善则回退"撤销 `vt_encoder.mm` 里的设置，只保留读取报告(低延迟会话显示 `unknown`)。
- 测量表中改动前后差异在噪声范围内，也印证改动无效果。

### 实测结论
- 实际会话读回：`RealTime=true`、`AllowFrameReordering=false`，H.264 与 HEVC 一致，低延迟码控均为启用，对应测试 `DeskLinkVtSession.Real*`。
- 标准码控会话的 `AllowFrameReordering` 默认值为 true，上游在创建后显式设为 false(`vt_encoder.mm:76`)，设置生效。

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

## 测量方法
### 功能描述
提供可重复的本机测量工具，每个优化项改动前后各测一次，比较抓屏到编码完成的耗时分布。工具不改动上游文件，抓屏与编码调用真实的 `platf::display(mem_type_e::videotoolbox)` 与 `vt_encode_device_t`，但线程模型与串流会话不同：工具在抓屏回调内同步执行 `convert` 与 `encode_frame`，详见下方"与串流路径的差异"。

### 用法
```bash
make check
DESKLINK_LATENCY_BENCH=1 scripts/desklink_latency_bench.sh <标签>
```
- `make check` 先完成构建，脚本要求 `cmake-build-ci/tests/test_sunshine` 已存在，否则报错退出。
- 脚本编译并启动 `tools/macos-latency-bench/desklink_motion_window.mm`(全屏运动画面)，运行 `DeskLinkLatencyBench.CaptureToEncoded`，结束后关闭运动画面，输出一行 Markdown 表格行，把它追加到本文件末尾的测量表。
- 也可用 `make latency-bench LABEL=<标签>`。
- 运行期间物理屏被全屏窗口覆盖；终端需已授予屏幕录制权限。

### 参数
| 环境变量 | 默认值 | 说明 |
| -------- | ------ | ---- |
| `DESKLINK_LATENCY_BENCH` | 未设置 | 必须为 `1`，否则用例显示 SKIPPED，保证 CI 与 `make check` 不受影响 |
| `DESKLINK_LATENCY_SECONDS` | 180 | 采样时长，取值 1 到 3600；正式测量不少于 180 秒 |
| `DESKLINK_LATENCY_CODEC` | h264 | `h264` 或 `hevc` |
| `DESKLINK_LATENCY_WIDTH` / `DESKLINK_LATENCY_HEIGHT` | 1920 / 1080 | 编码分辨率 |
| `DESKLINK_LATENCY_FPS` | 60 | 目标帧率 |

非法值直接 FAIL 并打印原因；屏幕录制权限缺失或无法创建硬件编码会话时 SKIPPED 并输出原因，不算通过的测量。

### 指标定义
- 抓屏到编码完成：`encode_frame` 返回非空数据时的 `steady_clock::now()` 减去该帧 `img_t::frame_timestamp`(由抓屏帧的呈现时间回推，含 ScreenCaptureKit 内部排队)，统计 p50、p95、最小、最大、均值。
- 帧间隔：相邻两个真实抓屏帧的 `frame_timestamp` 之差，反映抓屏节奏是否均匀。
- 重复帧数：抓屏回调中 `frame_captured=false` 的次数(超时未收到新帧)；重复帧不编码，不计入耗时样本。编码失败次数单独记录。
- 百分位用 nearest-rank：升序排序后取下标 `ceil(p/100*n)-1`；负值样本拒收并计数。

### 与串流路径的差异
VideoToolbox 编码器带 `PARALLEL_ENCODING` 标志(`src/video.cpp:1599`)，串流会话走 `capture_async`(`src/video.cpp:3280-3281`)：抓屏线程只把图像放入 `images` 队列(`src/video.cpp:1933`)，由 `encode_run` 在独立线程里编码。本工具不是这条路径，而是在抓屏回调内同步编码，差异如下：
- 没有抓屏线程到编码线程的队列交接，队列等待与线程唤醒耗时不在测量值里。
- 编码期间阻塞 ScreenCaptureKit 的抓屏回调，帧间隔与丢帧(重复帧)的表现可能与串流不同。
- 因此测量值只反映抓屏回调到编码完成的下限，不能当作串流端到端数值。
- 只改线程、队列或帧交接方式的优化项(M3 帧节奏中涉及这部分的改动)，本工具无法测量，需另行提供异步路径的测量后再判定。
- 抓屏实现、编码参数、码控与电源策略类改动的前后对比仍然有效，因为两次测量的差异路径相同。

### 改善判定规则
1. 同一台机器、同一分辨率与帧率、同一编码格式、同一显示器，改动前后各测一次，每次不少于 180 秒。
2. 噪声范围取下方测量表中同参数两次基线的 p50 之差与 p95 之差，各自取绝对值。
3. 抓屏到编码完成的 p50 与 p95 之中，任一项的下降量大于对应噪声范围，且另一项没有增加超过对应噪声范围，判定为改善。
4. 任一项增加量大于对应噪声范围，判定为变差，需回退或说明原因。
5. 其余情况判定为无明显变化，不计为改善。
6. 判定规则由本任务提出，待负责人评审后补进 decisions。

## 与防窥模式的关系
防窥模式路线 B(遮罩窗口)需要在 ScreenCaptureKit 的内容过滤里排除遮罩窗口，改动落在 `sc_capture.mm` 的过滤器组装处。路线 B 已选定并实现最小版本，见 `docs/modules/macos-privacy.md`。

## 测量表
每次测量由 `scripts/desklink_latency_bench.sh` 输出一行，后续任务只在表格末尾追加行。耗时单位毫秒，列为 p50 / p95。两行基线为同参数连续跑两次，p50 之差 0.07 ms，p95 之差 0.75 ms，即当前噪声范围；基线提交号为测量工具合入前的 89be477e，测量期间屏幕由运动画面程序持续出帧。

| 日期 | 提交号 | 标签 | 机型与系统 | 编码格式 | 分辨率与帧率 | 时长 | 帧数 | 抓屏到编码 p50 / p95 | 帧间隔 p50 / p95 | 重复帧数 |
| ---- | ------ | ---- | ---------- | -------- | ------------ | ---- | ---- | -------------------- | ---------------- | -------- |
| 2026-12-07 | 89be477e | 基线-第1次 | Apple M5 / macOS 26.5.1 | h264 | 1920x1080@60 | 180 秒 | 10709 | 5.30 / 7.83 | 16.72 / 18.18 | 41 |
| 2026-12-07 | 89be477e | 基线-第2次 | Apple M5 / macOS 26.5.1 | h264 | 1920x1080@60 | 180 秒 | 10725 | 5.23 / 8.58 | 16.75 / 18.77 | 15 |
| 2026-12-07 | 2bb8d88e | M1M2改动前 | Apple M5 / macOS 26.5.1 | h264 | 1920x1080@60 | 180 秒 | 10792 | 5.03 / 6.58 | 16.65 / 17.97 | 1 |
| 2026-12-07 | 2bb8d88e | M1M2改动后 | Apple M5 / macOS 26.5.1 | h264 | 1920x1080@60 | 180 秒 | 10797 | 5.08 / 6.18 | 16.67 / 18.18 | 0 |
| 2026-12-07 | 2bb8d88e | M1M2改动前 | Apple M5 / macOS 26.5.1 | hevc | 1920x1080@60 | 180 秒 | 10718 | 5.55 / 8.04 | 16.67 / 18.50 | 42 |
| 2026-12-07 | 2bb8d88e | M1M2改动后 | Apple M5 / macOS 26.5.1 | hevc | 1920x1080@60 | 180 秒 | 10794 | 5.43 / 7.86 | 16.66 / 17.99 | 2 |

T2(M1、M2)的四行：提交号 2bb8d88e 为改动基线，"改动后"为同提交加未提交的 T2 改动，H.264 与 HEVC 各前后一次。按改善判定规则，H.264 的 p50 差 +0.05 ms、p95 差 -0.40 ms，均在噪声范围(0.07 / 0.75 ms)内；HEVC 的 p50 差 -0.12 ms、p95 差 -0.18 ms，没有同参数两次基线，沿用 H.264 噪声范围，判定为无明显变化。M1 无延迟回归，保留；M2 的 MaxFrameDelayCount 无效，已回退。
