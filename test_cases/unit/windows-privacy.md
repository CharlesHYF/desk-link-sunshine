# Windows 防窥遮罩测试用例
> 对应模块文档：`docs/modules/windows-privacy.md`
> 自动化测试位置：平台无关逻辑见 `test_cases/unit/macos-privacy.md` MP-013 至 MP-031(`tests/unit/test_desklink_privacy.cpp`、`tests/unit/test_confighttp.cpp`)；Windows 窗口代码本机无法编译与运行，下列用例为 Windows 构建与真机手工验证

| 测试编号 | 优先级 | 测试用例 | 前置条件 | 输入内容 | 预计结果 | 实际结果 | 是否通过 | 备注 |
| -------- | ------ | -------- | -------- | -------- | -------- | -------- | -------- | ---- |
| WP-001 | P0 | Windows 构建通过 | GitHub windows-2022 | 上游 `ci-windows.yml` 构建与单元测试 | 编译、链接与 test_sunshine 通过 | 待负责人在 GitHub 构建 | 未验证 | 本机没有 MinGW 工具链 |
| WP-002 | P0 | 排除抓屏(原型) | Windows 虚拟机，交互会话 | 遮罩设置 `WDA_EXCLUDEFROMCAPTURE` 后用 DDA、BitBlt 抓屏 | 抓到下层画面，看不到遮罩 | 2026-12-12 虚拟机原型：三种抓屏平均亮度 255.0 | Pass | 原型未在 Sunshine 进程内运行 |
| WP-003 | P0 | 输入穿透(原型) | 同上 | 带 `WS_EX_TRANSPARENT` 的遮罩下模拟点击 | 点击落到下层窗口 | 2026-12-12 虚拟机原型：下层 1 次、遮罩 0 次 | Pass | - |
| WP-004 | P0 | 进程结束后恢复(原型) | 同上 | `TerminateProcess` 结束遮罩进程 | 300 ms 内抓到无遮罩画面 | 2026-12-12 虚拟机原型：16.7 至 218 ms | Pass | 上限为 50 ms 采样 |
| WP-005 | P0 | 两台真机防窥 | DeskLink 被控端开启防窥模式 | 按 DeskLink `test_cases/desktop/manual/privacy_mode.md` | 物理屏全部遮挡，控制端画面完整，断开后恢复 | 待用户实机执行 | 未验证 | - |
| WP-006 | P1 | 旧系统降级 | Windows 10 2004 以前版本 | 开启防窥后连接 | 日志记录无法排除，物理屏不遮挡，控制端画面正常 | 无可用机器 | 未验证 | 异常 |
