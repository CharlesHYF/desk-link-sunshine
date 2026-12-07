# macOS 防窥模式预研与最小实现（macos-privacy）
> 模块职责：为 DeskLink 串流提供 macOS 被控端防窥，被控端屏幕对旁人不可见，控制端仍看到真实桌面
> 负责人：Claude Sonnet 5.5（子任务 T1）
> 需求来源：DeskLink `docs/prd.md` 3.10 防窥模式；关联 `docs/modules/macos-capture.md`
> 关联代码：`src/platform/macos/desklink_privacy.h`、`src/platform/macos/desklink_privacy.cpp`、`src/platform/macos/desklink_privacy_overlay.mm`、`src/platform/macos/sc_capture.mm`、`src/platform/macos/display.mm`
> 关联测试：`tests/unit/platform/macos/test_desklink_privacy.cpp`、`tests/unit/test_config.cpp`
> 状态：预研完成，推荐方案 B 的最小实现已放在配置开关后(默认关闭)

## 结论
推荐方案 B：物理屏上覆盖全屏黑色遮罩窗口，ScreenCaptureKit 抓屏时用 `SCContentFilter` 排除该窗口。理由：只用公开接口，没有私有接口风险；不改变显示器布局，断开或进程崩溃后物理屏自动恢复；本机实测排除生效。方案 A(CGVirtualDisplay 私有接口)可行但依赖私有接口，作为后续备选，不做实现。

## 实测环境
- 机型与系统：Apple M5，macOS 26.5.1(25F80)，单个内置显示器。
- 权限：运行实测程序的终端已授予屏幕录制权限，未授予辅助功能权限。
- 原型代码：`tools/macos-privacy-spike/`，每项各跑 6 秒，屏幕基本静止。
- 只在 macOS 26 上实测；macOS 14、15 没有可用机器，兼容性一栏标注为未验证。

## 方案对比
| 项目 | 方案 A：CGVirtualDisplay 虚拟屏 | 方案 B：遮罩窗口加排除 |
| ---- | ------------------------------- | ---------------------- |
| 可行性 | 已验证：创建并应用 1920x1080@60 设置耗时 208 ms，系统显示器数量 1 变 2，ScreenCaptureKit 能枚举并抓取该屏 | 已验证：遮罩出现在可共享窗口列表中，加入排除列表后抓到的画面平均亮度 199.3(桌面)，不排除时为 0.6(全黑) |
| 所需权限 | 本机运行未提示额外权限；抓取需屏幕录制权限。签名与沙盒环境下是否需要额外 entitlement：未验证 | 屏幕录制权限(串流本来就需要)；创建窗口不需要额外权限 |
| 接口性质 | 私有接口，类声明需手写，Apple 可随系统升级改动或移除 | 公开接口：NSWindow、SCContentFilter |
| 系统版本 | macOS 26 已验证；13、14、15：未验证 | `SCContentFilter` 的 `excludingWindows` 初始化器为公开接口；本分支 SCCapture 只在 macOS 14 及以上启用，防窥以 14 为下限；macOS 13 只走 AVFoundation，无法排除窗口，视为不支持；14、15 未验证，26 已验证 |
| 帧率与延迟 | 抓取 53 帧/6 秒，帧间隔中位数 17.8 ms，P95 655 ms(静止屏幕只在内容变化时出帧，非性能上限) | 基线 78 帧、中位数 17.4 ms、P95 333 ms；遮罩加排除 68 帧、中位数 17.7 ms、P95 403 ms；P95 受静止屏幕影响，两者差异不能归因于方案，未做带运动内容的对照 |
| 断开后恢复 | 释放虚拟屏对象后显示器数量回到 1(已验证)；进程崩溃时由系统回收，未验证 | 关闭遮罩窗口即恢复；进程崩溃窗口随进程消失，未验证 |
| 物理屏熄灭或镜像关闭 | 未验证：改动显示器布局会改变用户桌面，本次未做 | 不需要，物理屏始终被遮罩覆盖 |
| 失败模式 | 私有接口变更导致创建失败；虚拟屏分辨率与控制端不一致需重建；用户桌面布局被改动 | 遮罩不在可共享列表时控制端会看到黑屏；主线程没有运行 RunLoop 时无法创建窗口；遮罩期间本机键鼠对话框会被盖住 |
| 对输入注入的影响 | 需把注入坐标映射到虚拟屏，未验证 | 遮罩设置 `ignoresMouseEvents = YES`，让点击穿透到下层窗口；注入点击是否穿透：未验证(本机无辅助功能权限，实测事件未投递) |

## 实测数据
遮罩原型(`desklink_overlay_exclude_spike.mm`)输出：

```ascii
baseline(no overlay) frames=78 fps=14.7 dt_p50=17.4ms dt_p95=333.1ms avgLuma=199.1
overlay+exclude      frames=68 fps=12.1 dt_p50=17.7ms dt_p95=402.5ms avgLuma=199.3
overlay,no exclude   frames=49 fps=56.9 dt_p50=17.4ms dt_p95=19.4ms  avgLuma=0.6
```

虚拟屏原型(`desklink_virtual_display_spike.mm`)输出：

```ascii
applySettings=1 displayID=10 create+apply=208ms
active displays after=2 isActive=1 mirror=0 bounds={{1710, 0}, {1920, 1080}}
SCK sees virtual display=1 (total 2)
virtual capture frames=53 fps=9.0 dt_p50=17.8ms dt_p95=655.4ms
active displays after release=1
```

说明：静止屏幕下 ScreenCaptureKit 只在内容变化时投递帧，fps 与 P95 不代表编码链路能力；第三行 fps 较高的原因未查明。串流延迟中位数与 P95 的正式对比按 `macos-capture.md` 总体要求在 DeskLink 联调时测量。

## 私有接口风险与降级(方案 A)
- 风险：`CGVirtualDisplay`、`CGVirtualDisplayDescriptor`、`CGVirtualDisplaySettings`、`CGVirtualDisplayMode` 无公开头文件与文档，系统升级后可能改变或移除；使用私有接口的应用可能无法通过 App Store 审核(DeskLink 非 App Store 分发，该风险只影响未来上架)。
- 降级：创建返回空或设置应用失败时，记录错误并回落到方案 B；方案 A 不作为唯一防窥手段。
- 本次不实现方案 A，原型保留在 `tools/macos-privacy-spike/` 供后续评估。

## 最小实现(方案 B)
### 功能描述
配置 `desklink_privacy_mode = enabled` 后，抓屏开始前在被抓取的物理显示器上显示全屏黑色遮罩(带提示文字)，并把遮罩窗口加入 `SCContentFilter` 的排除列表；会话对象销毁后经宽限期移除遮罩。需要 macOS 14 及以上、ScreenCaptureKit 抓屏、系统托盘开启。默认关闭，关闭时抓屏行为与上游一致。

### 入参
| 配置项 | 类型 | 默认值 | 说明 |
| ------ | ---- | ------ | ---- |
| `desklink_privacy_mode` | 布尔 | `disabled` | 防窥开关 |
| `desklink_privacy_text` | 字符串 | 空 | 遮罩提示文字，空值或纯空白使用内置文案 |

### 流程
```ascii
+------------------+     +------------------+     +------------------+
| captureVideo     | --> | 判定 decide_     | --> | 主线程创建遮罩   |
| (sc_capture.mm)  |     | action           |     | 窗口并置顶       |
+------------------+     +------------------+     +------------------+
                                  |                        |
                                  | 关闭或版本过低         v
                                  v                +------------------+
                         +------------------+      | 获取可共享窗口   |
                         | 不防窥，照常串流 |      | 筛选遮罩并排除   |
                         +------------------+      +------------------+
                                                           |
                                                           | 找不到遮罩(重试 5 次)
                                                           v
                                                   +------------------+
                                                   | 隐藏遮罩并降级   |
                                                   +------------------+
```

### 异常与降级
- 系统低于 macOS 14，或 SCCapture 不可用、启动抓屏流失败后回落到 AVFoundation：AVFoundation 无法排除窗口，不显示遮罩，记录错误并照常串流；回落时若遮罩仍在显示则立即隐藏，避免控制端看到黑屏。
- 3 秒内主线程没有响应：该次显示任务被取消，之后主线程恢复也不会再创建遮罩，记录错误并照常串流。主线程只有在启用系统托盘(`system_tray`)时才运行事件循环，托盘关闭时防窥无法生效，每次开始抓屏会等待 3 秒后降级。
- 遮罩显示后 5 次(间隔 0.2 秒)仍找不到遮罩窗口：立即隐藏遮罩并照常串流，避免控制端只看到黑屏。
- 抓屏重建(`capture_e::reinit`、切换显示器)会销毁并重新创建 SCCapture：销毁时不立即隐藏遮罩，而是排队 5 秒宽限后隐藏；新会话在宽限内开始抓屏会取消这次隐藏，重建期间物理屏内容不暴露。宽限内目标显示器变化时，销毁旧遮罩并在新显示器上重建。
- 会话结束后 5 秒内无新会话：遮罩被移除，物理屏恢复。
- 开关关闭时：销毁 SCCapture 不访问主线程，不阻塞抓屏线程，行为与上游一致。
- 降级时串流没有防窥保护，由 desk-link 服务读取日志提示用户，具体上报方式待与 DeskLink 确定。

### 代码结构
- `desklink_privacy.*`：不依赖 AppKit 的纯逻辑。`overlay_controller_t` 管理遮罩的显示、立即隐藏与宽限隐藏，平台能力(主线程判断、主队列投递、窗口创建销毁)由 `platform_hooks_t` 注入，测试中用桩替换。
- `desklink_privacy_overlay.mm`：用 AppKit 与 GCD 实现 `platform_hooks_t`，并组装 `SCContentFilter` 排除列表。

### 上游文件改动登记
| 文件 | 改动 |
| ---- | ---- |
| `src/platform/macos/sc_capture.mm` | 引入 `desklink_privacy_overlay.h`；`captureVideo` 构建过滤器前显示遮罩；`excludingWindows:` 改为遮罩排除列表；`dealloc` 排队宽限后隐藏遮罩 |
| `src/platform/macos/display.mm` | 引入 `desklink_privacy_overlay.h`；回落到 AVFoundation 前调用 `desklink_privacy_report_unprotected_capture` |
| `src/config.h`、`src/config.cpp` | `video_t` 增加 `desklink_privacy_mode`、`desklink_privacy_text` 及解析 |
| `cmake/compile_definitions/macos.cmake` | 增加 4 个新文件 |
| `docs/configuration.md` | 增加两个配置项说明 |

### 待确认
- 注入的鼠标点击是否穿透遮罩：本机无辅助功能权限，需在 DeskLink 联调时实测。
- 多显示器：当前只遮罩被抓取的那一块显示器。
- 本机用户在遮罩期间如何临时恢复(例如快捷键)：属产品决策，待 DeskLink 3.10 确定。
