# macOS 抓屏与编码延迟优化测试用例
> 对应模块文档：`docs/modules/macos-capture.md`
> 自动化测试位置：`tests/unit/platform/macos/`，由 `make check` 构建并运行 `test_sunshine`
> 状态：测量工具用例已实跑；各优化项用例待对应优化项实现后填写

## 基线回归
| 测试编号 | 优先级 | 测试用例 | 前置条件 | 输入内容 | 预计结果 | 实际结果 | 是否通过 | 备注 |
| -------- | ------ | -------- | -------- | -------- | -------- | -------- | -------- | ---- |
| MC-000 | P0 | 上游 macOS 单元测试全部通过 | 按 `scripts/test.sh` 完成构建，Homebrew `ffmpeg` 未 link | `./test_sunshine` | 全部用例通过，没有失败 | 2026-12-05 本机(macOS 26.5.1、Apple clang 21)：890 个用例 882 通过、8 跳过、0 失败 | Pass | Homebrew `ffmpeg` 已 link 时 HEVC 的 `test_cbs` 用例因头文件版本不一致失败，见 AGENTS.md 10.3 |

## 测量工具
| 测试编号 | 优先级 | 测试用例 | 前置条件 | 输入内容 | 预计结果 | 实际结果 | 是否通过 | 备注 |
| -------- | ------ | -------- | -------- | -------- | -------- | -------- | -------- | ---- |
| MC-010 | P0 | 统计库覆盖空样本、单样本、1 到 100 毫秒、负值样本与单行格式 | 按 `scripts/test.sh` 完成构建 | `./test_sunshine --gtest_filter='DeskLinkLatencyStats.*'` | 空样本返回 nullopt；单样本 p50 等于 p95；1 到 100 毫秒 p50=50、p95=95；负值被拒收并计数；单行文本字段齐全且保留两位小数 | 2026-12-07 本机：`make check` 全量运行 916 个用例通过，含 DeskLinkLatencyStats 7 个用例 | Pass | 测试文件 `tests/unit/platform/macos/test_desklink_latency_stats.cpp` |
| MC-011 | P0 | 未设置 DESKLINK_LATENCY_BENCH 时基准用例跳过 | 无 | `make check` | `DeskLinkLatencyBench.CaptureToEncoded` 显示 SKIPPED，其余用例全绿 | 2026-12-07 本机：该用例 SKIPPED，916 通过、0 失败 | Pass | CI 与 `make check` 不受影响 |
| MC-012 | P0 | 10 秒冒烟测量输出表格行 | 终端已授予屏幕录制权限，已完成 `make check` | `DESKLINK_LATENCY_BENCH=1 DESKLINK_LATENCY_SECONDS=10 scripts/desklink_latency_bench.sh smoke` | 输出一行 Markdown 表格行，含抓屏到编码与帧间隔的 p50 与 p95，运动画面程序已关闭 | 2026-12-07 本机(Apple M5、macOS 26.5.1)：595 帧，抓屏到编码 5.50 / 9.07 ms，帧间隔 16.71 / 18.33 ms，重复帧 2，退出码 0，辅助程序已退出 | Pass | 原始输出见交付说明 |
| MC-013 | P0 | 同参数连续两次 180 秒基线 | 同 MC-012 | `DESKLINK_LATENCY_BENCH=1 scripts/desklink_latency_bench.sh 基线-第1次` 与第 2 次 | 两次各输出一行，用于确定噪声范围 | 2026-12-07 本机：抓屏到编码 p50 5.30 与 5.23 ms，p95 7.83 与 8.58 ms；帧间隔 p50 16.72 与 16.75 ms，p95 18.18 与 18.77 ms | Pass | 数据已写入 `docs/modules/macos-capture.md` 测量表 |
| MC-014 | P1 | 非法环境变量直接失败 | 同 MC-012 | `DESKLINK_LATENCY_CODEC=vp9` 与 `DESKLINK_LATENCY_SECONDS=abc` 各运行一次 | 用例 FAILED 并打印不合法原因，不开始抓屏 | 2026-12-07 本机：两次均 FAILED，原因分别为 "DESKLINK_LATENCY_CODEC=vp9 不合法，应为 h264 或 hevc" 与 "DESKLINK_LATENCY_SECONDS=abc 不合法，应为 1 到 3600 的整数"，耗时 0 ms | Pass | - |
| MC-015 | P1 | 缺少构建产物或标签时脚本报错退出 | 无 | `SUNSHINE_BUILD_DIR=nonexistent scripts/desklink_latency_bench.sh x` 与不带参数运行 | 前者提示先跑 make check 并退出码 1；后者打印用法并退出码 2 | 2026-12-07 本机：前者输出 "找不到 nonexistent/tests/test_sunshine，请先运行 make check 完成构建。" 退出码 1；后者输出用法，退出码 2 | Pass | - |
| MC-016 | P1 | 屏幕录制权限缺失时跳过并输出原因 | 终端未授予屏幕录制权限 | `DESKLINK_LATENCY_BENCH=1 ./test_sunshine --gtest_filter='DeskLinkLatencyBench.*'` | 用例 SKIPPED，结果文件含 DESKLINK_LATENCY_SKIP 原因行，脚本不输出表格行 | 未验证：本机终端已授予权限，没有撤销权限的环境 | - | 逻辑见 `test_desklink_latency_bench.mm` 的 `report_skip_reason` |
| MC-017 | P1 | 百分位边界与汇总不消耗样本 | 按 `scripts/test.sh` 完成构建 | `./test_sunshine --gtest_filter='DeskLinkLatencyStats.*'` | 2 个样本 p50 取小值、p95 取大值；20 个样本 p95 取第 19 个；21 个样本 p95 取第 20 个、p50 取第 11 个；重复值百分位相等；多次汇总不清空样本 | 2026-12-07 本机：`make check` 全量运行 921 个用例通过、0 失败，DeskLinkLatencyStats 共 12 个用例全部 OK | Pass | 新增 5 个用例 |

## M1 硬件编码
| 测试编号 | 优先级 | 测试用例 | 前置条件 | 输入内容 | 预计结果 | 实际结果 | 是否通过 | 备注 |
| -------- | ------ | -------- | -------- | -------- | -------- | -------- | -------- | ---- |
| MC-101 | P0 | 硬件编码可用时选中硬件编码器 | Apple Silicon 被控端 | 以 H.264 与 HEVC 各建立一次会话 | 日志显示硬件编码器，没有软件编码回落 | 2026-12-07 本机(Apple M5、macOS 26.5.1)：`DeskLinkVtSession.RealH264SessionIsHardwareLowLatency` 与 `RealHevcSessionIsHardwareLowLatency` 通过；低延迟码控会话读不到 UsingHardwareAcceleratedVideoEncoder(-12900)，按创建时硬件要求判定为可用，标准码控探针读到 true | Pass | 低延迟路径无法读回 true，见模块文档 M1 实测结论，待负责人确认 |
| MC-102 | P1 | 硬件编码不可用时报告错误 | 请求机型不支持的编码格式 | 以该格式建立会话 | 会话失败并返回明确错误，不回落软件编码 | 2026-12-07 本机：判定函数用假数据覆盖 false、读取失败、值缺失与其他错误码均返回不可用(`DeskLinkVtSession.VerifyHardware*`)通过；本机所有机型格式都支持硬件编码，没有真机复现创建失败 | Pass | 真机失败路径未验证：缺少不支持硬件编码的机型 |

## M2 实时与低延迟码控
| 测试编号 | 优先级 | 测试用例 | 前置条件 | 输入内容 | 预计结果 | 实际结果 | 是否通过 | 备注 |
| -------- | ------ | -------- | -------- | -------- | -------- | -------- | -------- | ---- |
| MC-201 | P0 | 编码会话属性符合低延迟要求 | `vt_realtime` 开启 | 创建编码会话后读取属性 | `RealTime` 为真，`AllowFrameReordering` 为假 | 2026-12-07 本机：H.264 与 HEVC 真实会话读回 RealTime=true、AllowFrameReordering=false(`DeskLinkVtSession.Real*` 通过)；MaxFrameDelayCount 被编码器拒绝(-12900)，已回退 | Pass | 测试在 `test_desklink_vt_session.mm`，无法创建硬件会话时 SKIPPED |

## M3 至 M6
| 测试编号 | 优先级 | 测试用例 | 前置条件 | 输入内容 | 预计结果 | 实际结果 | 是否通过 | 备注 |
| -------- | ------ | -------- | -------- | -------- | -------- | -------- | -------- | ---- |
| MC-301 | P1 | 抓屏送帧间隔均匀 | 60 Hz 显示器，60 fps 会话 | 采样 3 分钟送帧时间戳 | 间隔 P95 不超过 1.2 个刷新周期(20 ms) | 未改动代码(M3 试改已回退)：p50 16.69 / p95 18.14 ms(1.09 个周期)，重复帧 0；另有两次基线 p95 18.18 与 18.77 ms | 通过 | 阈值由 1.5 个周期修正为 1.2 个周期，依据三次 60 fps 未改动测量 p95 在 18.14 到 18.77 ms；120Hz 显示器未实测 |
| MC-302 | P1 | 帧节奏纯函数与等待时长传递 | 无 | 运行 `DeskLinkFramePacing.*` 与 `SCCaptureLoop.PollIntervalIsPassedToWaitFrame` | 60fps@60Hz、120fps@60Hz(按 60 计算)、60fps@120Hz、刷新率 0、帧率 0 与负数结果正确；wait_frame 收到传入的等待时长 | 8 个用例全部通过 | 通过 | 实跑 `test_sunshine --gtest_filter='DeskLinkFramePacing.*:SCCaptureLoop.*'`，16 个用例通过 |
| MC-401 | P1 | 会话期间不被 App Nap 节流 | 被控端应用切到后台 | 串流 3 分钟 | 帧率与延迟不随前后台切换下降 | 待实测 | - | - |
| MC-501 | P1 | 会话期间显示器不休眠 | 系统显示器休眠时间设为 1 分钟 | 串流 3 分钟不操作被控端 | 显示器保持唤醒，会话结束后恢复原设置 | 待实测 | - | - |
| MC-601 | P2 | 高频鼠标移动不丢事件 | 终端已授予输入监控权限，libvirtualhid 虚拟鼠标可用，已完成 `make check` | `DESKLINK_INPUT_BENCH=1 DESKLINK_INPUT_OUTPUT=/tmp/desklink_input.txt ./test_sunshine --gtest_filter='DeskLinkInputBench.*'` | 被控端收到的事件数与发送数一致 | 2026-12-07 本机(Apple M5、macOS 26.5.1)：1000 Hz 发送 30 秒，发送 30000、接收 30000，位移绝对值总和 60000 与 60000，调用耗时 p50 0.35 / p95 2.63 ms；未设置 DESKLINK_INPUT_BENCH 时用例 SKIPPED | Pass | 缺少权限或 virtualhid 不可用时 SKIPPED 并写出原因；运行说明见 `tools/macos-latency-bench/desklink_input_bench.md` |
