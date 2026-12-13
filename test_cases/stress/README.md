# 压测说明
压测：不适用。本仓库是 Sunshine 的 macOS 定制分支，只在本机 127.0.0.1 上为 DeskLink 提供串流服务，没有新增或改动面向多用户的对外接口、写操作或批量导入导出；性能指标以 `docs/modules/macos-capture.md` 规定的串流延迟中位数与 P95 测量代替，结果记入 DeskLink 仓库的 `docs/notes.md`。

`/api/desklink/privacy-mode`(2026-12-12 新增)压测：不适用。该接口只由本机 desk-link 服务调用，每个会话在开始与结束时各调用一次，另在 Sunshine 启动与切换显示器后各调用一次，没有并发调用方；处理只解析一个布尔字段并写入内存中的原子变量，不读写文件。认证、CSRF 与错误请求由 `tests/unit/test_confighttp.cpp` 覆盖。
