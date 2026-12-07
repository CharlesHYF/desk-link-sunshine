# macOS 延迟测量辅助工具
`desklink_motion_window.mm` 打开全屏运动画面，避免静止屏幕只在内容变化时出帧；不参与 CMake 构建，由 `scripts/desklink_latency_bench.sh` 编译并启动。测量方法与判定规则见 `docs/modules/macos-capture.md`。

手动编译与运行：

```bash
clang++ -std=c++17 -fobjc-arc -framework Cocoa -framework QuartzCore desklink_motion_window.mm -o desklink_motion_window
./desklink_motion_window 30
```

参数为存活秒数，省略或为 0 表示一直运行直到被终止。运行期间物理屏被全屏窗口覆盖，窗口忽略鼠标事件。

完整测量：

```bash
make check
DESKLINK_LATENCY_BENCH=1 scripts/desklink_latency_bench.sh <标签>
```
