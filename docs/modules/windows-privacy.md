# Windows 防窥遮罩（windows-privacy）
> 模块职责：DeskLink 串流期间在 Windows 被控端全部物理显示器上显示黑色遮罩，遮罩不进入抓屏画面
> 负责人：Claude Opus 5.5
> 需求来源：DeskLink `docs/prd.md` 3.10 防窥模式，选型见 DeskLink `docs/decisions.md` 69
> 关联代码：`src/platform/windows/desklink_privacy_overlay.h`、`src/platform/windows/desklink_privacy_overlay.cpp`、`src/platform/windows/display_base.cpp`、`src/desklink_privacy.*`
> 关联测试：`tests/unit/test_desklink_privacy.cpp`(平台无关逻辑)；Windows 窗口代码没有本机可运行的测试
> 状态：已实现，本机无法编译与运行，依赖 GitHub windows-2022 构建，实机效果待两台真机确认

## 功能描述
配置 `desklink_privacy_mode` 或会话开关(`/api/desklink/privacy-mode`，见 `macos-privacy.md` 运行时接口)为真时，`display_base_t::capture` 开始抓屏前显示遮罩，抓屏结束时排队 5 秒后移除；会话开关关闭时立即移除。遮罩为每个显示器一个全屏黑色窗口，中间显示提示文字，鼠标与键盘穿过遮罩作用到下层窗口。

## 原型测量(2026-12-12)
Windows 虚拟机 10.0.26300 ARM64，Microsoft Basic Render Driver，单显示器 1024x768，交互会话 1；原型为独立进程，未在 Sunshine 进程内运行。

| 项目 | 结果 |
| ---- | ---- |
| 不设排除时抓屏 | DDA、BitBlt、BitBlt+CAPTUREBLT 平均亮度 31.4(黑色 86.3%)，遮罩被抓到 |
| 设置 `WDA_EXCLUDEFROMCAPTURE` 后抓屏 | 三种方式平均亮度 255.0，与无遮罩的白色背景一致；`SetWindowDisplayAffinity` 返回 1，读回 0x11 |
| 输入穿透 | 带 `WS_EX_TRANSPARENT` 时点击 1 次落到下层、遮罩 0 次；不带该样式时遮罩收到点击 |
| 进程被结束后恢复 | DDA 首个无遮罩帧 16.7 至 31.4 ms，BitBlt 43.3 至 76.1 ms，50 ms 采样上限 46.5 至 218 ms |
| 创建并显示 | 3.0 至 9.8 ms |
| 抓屏性能 | 有无排除遮罩帧率与单帧耗时没有可测差异 |

## 流程
```ascii
display_base_t::capture 开始
  |
  v
is_privacy_requested(配置, 会话开关)? --否--> 照常抓屏
  | 是
  v
overlay_controller_t::show --投递--> 遮罩线程: 每个显示器 CreateWindowExW
                                         -> SetWindowDisplayAffinity(0x11)
                                            失败: 销毁该窗口并记录错误
                                         -> ShowWindow(SW_SHOWNOACTIVATE) + HWND_TOPMOST
  |
抓屏结束(fail_guard) --> schedule_hide: 5 秒后销毁，期间重新开始抓屏则保留
会话开关关闭 --> hide_now: 立即销毁
```

## 实现要点
- 遮罩线程：`overlay_thread_t` 启动一个分离线程，用 `MsgWaitForMultipleObjects` 同时等待窗口消息与任务事件，`post_after` 按到期时间执行延迟任务；控制器的主线程钩子都映射到这个线程，复用 `overlay_controller_t` 的 3 秒超时与 5 秒宽限。
- 窗口样式：`WS_POPUP`，扩展样式 `WS_EX_TOPMOST | WS_EX_LAYERED | WS_EX_TRANSPARENT | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE`，`SetLayeredWindowAttributes` 不透明度 255；`WM_NCHITTEST` 返回 `HTTRANSPARENT`，`WM_MOUSEACTIVATE` 返回 `MA_NOACTIVATE`，不抢焦点、不出现在任务栏。
- 绘制：`WM_PAINT` 填充黑色，用 48 号 "Microsoft YaHei UI" 白色居中绘制提示文字，文字取 `desklink_privacy_text`，空值用内置文案。
- 排除失败：`SetWindowDisplayAffinity` 失败(Windows 10 2004 以前不支持 `WDA_EXCLUDEFROMCAPTURE`)时销毁该窗口，控制端不会看到黑屏，物理屏不遮挡。
- 显示器：`EnumDisplayMonitors` 枚举全部显示器，进程已是每显示器 DPI 感知，窗口坐标为物理像素。
- 进程退出：窗口属于 Sunshine 进程，进程退出或崩溃时系统回收窗口。

## 已知限制
- 安全桌面(UAC 提示、锁屏、Ctrl+Alt+Del)与遮罩不在同一桌面，安全桌面显示时物理屏可见其内容。
- 硬件鼠标指针显示在遮罩之上。
- 其他同为置顶的窗口(部分输入法候选框、系统通知)可能显示在遮罩之上。
- 抓屏期间新接入的显示器本次不覆盖。

## 验证
- 本机为 macOS，没有 MinGW 工具链，Windows 源码不能本机编译或运行；平台无关逻辑由 `tests/unit/test_desklink_privacy.cpp` 在 macOS 运行覆盖。
- 编译由负责人在 GitHub windows-2022 runner 上验证；实机效果按 DeskLink `test_cases/desktop/manual/privacy_mode.md` 在两台真机确认。

## 上游文件改动登记
| 文件 | 改动 |
| ---- | ---- |
| `src/platform/windows/display_base.cpp` | 引入 `desklink_privacy_overlay.h`；`capture` 开始抓屏前显示遮罩，`fail_guard` 在返回时排队移除 |
| `cmake/compile_definitions/windows.cmake` | 增加两个新文件，链接 `gdi32` |
